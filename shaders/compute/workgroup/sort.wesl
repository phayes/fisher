// Generated from src/shaders/compute/workgroup/sort.wesl.j2. Do not edit.
//! Workgroup collectives that place each lane's key in stable sorted order.
//!
//! Two families compute the same kinds of rank at different costs.
//!
//! Radix functions sort one key bit per round:
//!
//! - `sort_rank_u32`: the lane's position when every lane's `u32` key is sorted.
//! - `sort_rank_bits_u32`: the same, comparing only a key's low bits, for keys known
//!   to be small.
//! - `bucket_rank_16`, `bucket_rank_256`, `bucket_rank_lanes`: for keys below 16,
//!   256 or `WORKGROUP_SIZE`, where the key's bucket starts and the lane's rank
//!   among lanes with the same key; each returns a `BucketRank`.
//!
//! Counting functions compare every pair of keys:
//!
//! - `count_sort_rank_u32`: the same position as `sort_rank_u32`.
//! - `count_bucket_rank_u32`: a `BucketRank` for any `u32` key, with each distinct
//!   key as its own bucket.
//!
//! `BucketRank` holds a lane's bucket `start` and its `rank` within the bucket.
//! Ranks are stable: lanes with equal keys keep their `ctx.index` order.
//!
//! Which to use:
//!
//! - The counting functions take 2 workgroup barriers, and each lane loads all
//!   `WORKGROUP_SIZE` keys: `WORKGROUP_SIZE * WORKGROUP_SIZE` loads per workgroup.
//! - The radix functions take about `2 * ceil(log2(WORKGROUP_SIZE)) + 4` barriers per
//!   key bit, 2 more for the first few bits of a full `u32` key: about 524 for a
//!   full `u32` key at 64 lanes. With `subgroups`, on a GPU that numbers subgroup
//!   lanes in `ctx.index` order, they take about 6 per key bit: about 204 for a
//!   full `u32` key.
//! - Counting cost grows with the square of `WORKGROUP_SIZE`; radix cost grows with
//!   the number of key bits.
//!
//! Measured on one Apple M1 Max with Metal (other devices may differ). Without
//! `subgroups`:
//!
//! - `count_sort_rank_u32` beat `sort_rank_u32` at 32 to 256 lanes, by about 5 times
//!   at 64 lanes and 1.8 times at 256. At 1024 lanes it took 1.8 times as long.
//! - The largest workgroup where counting still won grows with the radix key bits:
//!   64 lanes for 6 bits (a tie), 128 for 10 bits (a tie), 128 for 16 bits and 256
//!   for 32 bits.
//! - `count_bucket_rank_u32` against `bucket_rank_16` won at 32 lanes, tied at 64,
//!   and lost from 128 lanes up.
//!
//! With `subgroups`, the radix functions ran 1.3 to 2 times faster and the counting
//! functions were unchanged:
//!
//! - `count_sort_rank_u32` beat `sort_rank_u32` at 32 to 256 lanes, by about 4 times
//!   at 64 lanes and narrowly at 256. At 1024 lanes it took 3.5 times as long.
//! - The largest workgroup where counting still won: 32 lanes for 6 bits, 64 for
//!   10 bits, 128 for 16 bits (a tie) and 256 for 32 bits (narrowly).
//! - `count_bucket_rank_u32` against `bucket_rank_16` won at 32 lanes and lost from
//!   64 lanes up.
//!
//! This entry point is the scatter step of one radix-sort pass over 4-bit digits.
//! Another pass has already stored in `digit_offsets` where each digit's keys
//! begin in `sorted`:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute_config::WorkgroupContext;
//! import fisher::compute::workgroup::sort::bucket_rank_16;
//!
//! @group(0) @binding(0) var<storage, read> keys: array<u32>;
//! @group(0) @binding(1) var<storage, read> digit_offsets: array<u32, 16>;
//! @group(0) @binding(2) var<storage, read_write> sorted: array<u32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     // Lanes past the end of `keys` pass digit `16`, which ranks after every digit.
//!     let in_range = ctx.index < arrayLength(&keys);
//!     var key = 0u;
//!     var digit = 16u;
//!     if in_range {
//!         key = keys[ctx.index];
//!         digit = key & 15u;
//!     }
//!     // Every lane calls `bucket_rank_16`; only lanes with a key write one.
//!     let placed = bucket_rank_16(digit, ctx);
//!     if in_range {
//!         sorted[digit_offsets[digit] + placed.rank] = key;
//!     }
//! }
//! ```
//!
//! - Dispatch one workgroup. Only the first `WORKGROUP_SIZE` keys are ranked.
//! - Every lane must call each function, in the same order, passing its entry
//!   point's `ctx`.
//! - `start + rank` is the lane's position when the workgroup's keys are sorted.
//! - To sort a workgroup's keys, write each to its rank:
//!   `sorted[sort_rank_u32(key, ctx)] = key`. Lanes without a key pass
//!   `4294967295u` and skip the write. When they come after every lane with a
//!   key, as at the end of the input, they rank last.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::compute::workgroup::allocate::allocate_ranges_ordered;
import fisher::compute::workgroup::histogram::{histogram_16, histogram_256, histogram_lanes};
import fisher::scratch::scratch_1a;

/// Where a lane's key falls among the workgroup's keys sorted by bucket.
public struct BucketRank {
    /// The number of lanes whose key is in a lower bucket: where this lane's bucket
    /// starts in sorted order.
    start: u32,
    /// The number of lanes before this one in `ctx.index` order with a key in the
    /// same bucket.
    rank: u32,
}

// Returns this lane's position after a stable sort of every lane's `value`,
// comparing only its low `passes` bits. Pass the same `passes` on every lane,
// from workgroup-uniform values.
//
// Cost per pass: one `allocate_ranges_ordered` (an inclusive scan, about
// `2 * ceil(log2(WORKGROUP_SIZE))` barriers, or 2 on the scan's subgroup path, and
// a broadcast, 2) and one one-word exchange (2), or two (4) while the key bits
// still to sort and the origin don't fit in one word together. The last pass
// returns destinations with one exchange instead.
//
// Each pass splits on one bit, lowest first: lanes whose bit is clear keep their
// order at the front, the rest follow in order. Lanes hold the key and its origin
// lane for the position equal to `ctx.index`, moving them between passes; the
// last pass sends each destination back to the lane it came from. All exchanges
// go through `scratch_1a`, which `allocate_ranges_ordered` has released, and each
// ends with a barrier after its last read.
fn split_sort_destination(value: u32, passes: u32, ctx: WorkgroupContext) -> u32 {
    let position = ctx.index;
    // Bits that hold any lane index, at least one.
    let origin_bits = 32u - countLeadingZeros(WORKGROUP_SIZE);
    let origin_mask = (1u << origin_bits) - 1u;
    var key = value;
    var origin = position;
    var destination = position;
    for(var bit = 0u; bit < passes; bit++) {
        // Lanes with the bit set go after every lane with it clear.
        let one = (key >> bit) & 1u;
        let ones = allocate_ranges_ordered(one, ctx);
        let zeros_total = WORKGROUP_SIZE - ones.total;
        destination = select(position - ones.offset, zeros_total + ones.offset, one == 1u);

        // Move the key and its origin to their new position for the next pass.
        // Later passes read only the key bits above `bit`; when those and the
        // origin fit in one word, move them together. The choice depends only
        // on uniform values, so every lane makes the same exchanges.
        if bit + 1u < passes {
            let remaining = passes - (bit + 1u);
            if remaining + origin_bits <= 32u {
                // Key bits from `passes` up may be lost or kept; no pass reads them.
                let high = key >> (bit + 1u);
                let packed = exchange((high << origin_bits) | origin, destination, position);
                origin = packed & origin_mask;
                key = (packed >> origin_bits) << (bit + 1u);
            } else {
                key = exchange(key, destination, position);
                origin = exchange(origin, destination, position);
            }
        }
    }

    // Return each destination to the lane that passed its value.
    scratch_1a[origin] = destination;
    workgroupBarrier();
    let result = scratch_1a[position];
    workgroupBarrier();
    return result;
}

// Sends `word` to slot `destination` and returns the word sent to slot
// `position`. Every lane must call it with distinct destinations covering every
// position. Uses `scratch_1a` and ends with a barrier after its read.
//
// TODO: Exchange key and origin together through `scratch_2a` once Apple fixes
// the torn two-word exchange in its Metal compiler. To check a macOS release, run
// the reproductions in docs/dev/issues/metal-vec2-threadgroup-exchange/; they must
// pass. Then remove the entry from docs/known_issues.md.
fn exchange(word: u32, destination: u32, position: u32) -> u32 {
    scratch_1a[destination] = word;
    workgroupBarrier();
    let received = scratch_1a[position];
    workgroupBarrier();
    return received;
}

/// Returns where this lane's `key` falls when the workgroup's keys are sorted
/// into buckets `0` to `15`, keeping lanes with equal keys in
/// `ctx.index` order.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - call it only after every read of the previous `histogram_16_begin` count.
///
/// Keys of `16` or more share one overflow bucket after every other
/// bucket:
///
/// - Its `start` is the number of lanes with a key below `16`.
/// - Its lanes rank in `ctx.index` order, whatever their key. For example, keys
///   `16` and `4294967295u` share the bucket.
/// - Pass such a key from inactive lanes and skip their writes, as the module
///   example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Cost: 5 rounds of about `2 * ceil(log2(WORKGROUP_SIZE)) + 4` workgroup
/// barriers each, about 80 in all for 64 lanes. With `subgroups`, on a GPU
/// that numbers subgroup lanes in `ctx.index` order, each round takes about 6,
/// about 30 in all. One lane also steps through all 16
/// buckets once while the others wait; with `subgroups`, one subgroup does, a
/// subgroup's width of buckets at a time.
///
/// For small workgroups, `count_bucket_rank_u32` needs only 2 barriers and
/// `WORKGROUP_SIZE` loads per lane, and keeps every key in its own bucket.
///
/// Also uses the 64-byte workgroup variable of `histogram_16` and
/// the 16-byte variable of `broadcast`. With `subgroups`, also uses the variables
/// of the workgroup scans and of `histogram_16_finish`, which count as
/// 16 bytes each toward the device's workgroup storage limit.
///
/// @scratch 1a
public fn bucket_rank_16(key: u32, ctx: WorkgroupContext) -> BucketRank {
    require_workgroup_config();
    // The bucket starts where the histogram's range for the key starts; keys past
    // the last bucket get the number of counted lanes. The histogram's lane `0`
    // walks every bucket once to turn counts into starts.
    let start = histogram_16(key, key, ctx).start;
    // Sorting with every overflow key clamped to `16` gives each lane its
    // position; the rank is how far it lies past the bucket's start.
    let position = split_sort_destination(min(key, 16u), 5u, ctx);
    return BucketRank(start, position - start);
}

/// Returns where this lane's `key` falls when the workgroup's keys are sorted
/// into buckets `0` to `255`, keeping lanes with equal keys in
/// `ctx.index` order.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - call it only after every read of the previous `histogram_256_begin` count.
///
/// Keys of `256` or more share one overflow bucket after every other
/// bucket:
///
/// - Its `start` is the number of lanes with a key below `256`.
/// - Its lanes rank in `ctx.index` order, whatever their key. For example, keys
///   `256` and `4294967295u` share the bucket.
/// - Pass such a key from inactive lanes and skip their writes, as the module
///   example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Cost: 9 rounds of about `2 * ceil(log2(WORKGROUP_SIZE)) + 4` workgroup
/// barriers each, about 144 in all for 64 lanes. With `subgroups`, on a GPU
/// that numbers subgroup lanes in `ctx.index` order, each round takes about 6,
/// about 54 in all. One lane also steps through all 256
/// buckets once while the others wait; with `subgroups`, one subgroup does, a
/// subgroup's width of buckets at a time.
///
/// For small workgroups, `count_bucket_rank_u32` needs only 2 barriers and
/// `WORKGROUP_SIZE` loads per lane, and keeps every key in its own bucket.
///
/// Also uses the 1024-byte workgroup variable of `histogram_256` and
/// the 16-byte variable of `broadcast`. With `subgroups`, also uses the variables
/// of the workgroup scans and of `histogram_256_finish`, which count as
/// 16 bytes each toward the device's workgroup storage limit.
///
/// @scratch 1a
public fn bucket_rank_256(key: u32, ctx: WorkgroupContext) -> BucketRank {
    require_workgroup_config();
    // The bucket starts where the histogram's range for the key starts; keys past
    // the last bucket get the number of counted lanes. The histogram's lane `0`
    // walks every bucket once to turn counts into starts.
    let start = histogram_256(key, key, ctx).start;
    // Sorting with every overflow key clamped to `256` gives each lane its
    // position; the rank is how far it lies past the bucket's start.
    let position = split_sort_destination(min(key, 256u), 9u, ctx);
    return BucketRank(start, position - start);
}

/// Returns where this lane's `key` falls when the workgroup's keys are sorted
/// into buckets `0` to `WORKGROUP_SIZE - 1`, keeping lanes with equal keys in
/// `ctx.index` order.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - call it only after every read of the previous `histogram_lanes_begin` count.
///
/// Keys of `WORKGROUP_SIZE` or more share one overflow bucket after every other
/// bucket:
///
/// - Its `start` is the number of lanes with a key below `WORKGROUP_SIZE`.
/// - Its lanes rank in `ctx.index` order, whatever their key. For example, keys
///   `WORKGROUP_SIZE` and `4294967295u` share the bucket.
/// - Pass such a key from inactive lanes and skip their writes, as the module
///   example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Cost: one round per bit of `WORKGROUP_SIZE` (7 rounds for 64 lanes). Each round
/// takes about `2 * ceil(log2(WORKGROUP_SIZE)) + 4` workgroup barriers, about 112 in
/// all for 64 lanes. With `subgroups`, on a GPU that numbers subgroup lanes in
/// `ctx.index` order, each round takes about 6, about 42 in all. One lane also
/// steps through all `WORKGROUP_SIZE` buckets once while the others wait; with
/// `subgroups`, one subgroup does, a subgroup's width of buckets at a time.
///
/// For small workgroups, `count_bucket_rank_u32` needs only 2 barriers and
/// `WORKGROUP_SIZE` loads per lane, and keeps every key in its own bucket.
///
/// Also uses the workgroup variable of `histogram_lanes` (`4 * WORKGROUP_SIZE`
/// bytes) and the 16-byte variable of `broadcast`. With the scratch bank, the total
/// is `8 * WORKGROUP_SIZE + 16` bytes, rounding each variable up to a multiple of
/// 16 bytes toward the device's workgroup storage limit. With `subgroups`, the
/// variables of the workgroup scans and of `histogram_lanes_finish` add 16 bytes
/// each.
///
/// @scratch 1a
public fn bucket_rank_lanes(key: u32, ctx: WorkgroupContext) -> BucketRank {
    require_workgroup_config();
    // The bucket starts where the histogram's range for the key starts; keys past
    // the last bucket get the number of counted lanes. The histogram's lane `0`
    // walks every bucket once to turn counts into starts.
    let start = histogram_lanes(key, key, ctx).start;
    // Sorting with every overflow key clamped to `WORKGROUP_SIZE` gives each lane its
    // position; the rank is how far it lies past the bucket's start.
    let position = split_sort_destination(
            min(key, WORKGROUP_SIZE),
            32u - countLeadingZeros(WORKGROUP_SIZE),
            ctx,
        );
    return BucketRank(start, position - start);
}

/// Returns this lane's position when every lane's `key` is sorted in ascending
/// order, keeping lanes with equal keys in `ctx.index` order.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`.
///
/// Inactive lanes still call it. Pass `4294967295u` from them and skip their
/// writes; when they follow every active lane, they rank last.
///
/// Every lane gets a different position from `0` to `WORKGROUP_SIZE - 1`.
/// Results are not workgroup-uniform.
///
/// Cost: 32 rounds, one per key bit, of about `2 * ceil(log2(WORKGROUP_SIZE)) + 4`
/// workgroup barriers each, 2 more in the first few rounds: about 524 in all for
/// 64 lanes. With `subgroups`, on a GPU that numbers subgroup lanes in `ctx.index`
/// order, each round takes about 6, about 204 in all. For small workgroups, `count_sort_rank_u32` returns the same
/// position with only 2 barriers and `WORKGROUP_SIZE` loads per lane.
///
/// Also uses the 16-byte workgroup variable of `broadcast`. With `subgroups`, also
/// uses the workgroup scans' variable, which counts as 16 bytes toward the
/// device's workgroup storage limit.
///
/// @scratch 1a
public fn sort_rank_u32(key: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    return split_sort_destination(key, 32u, ctx);
}

/// Returns this lane's position when every lane's `key` is sorted in ascending
/// order of its low `bits` bits, keeping lanes with equal low bits in `ctx.index`
/// order. Use it in place of `sort_rank_u32` when keys are known to fit in fewer
/// bits; its cost grows with `bits`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `bits` on every lane, as a workgroup-uniform value such as a
///   constant, an override or a `workgroupUniformLoad` result. Shader creation
///   fails for a value WGSL can't prove uniform.
///
/// Bits of `key` at position `bits` and above are ignored: keys that differ only
/// there count as equal and keep `ctx.index` order. A `bits` of `0` returns
/// `ctx.index`; a `bits` above `32` sorts on all 32.
///
/// Inactive lanes still call it. Pass a key with every low bit set from them and
/// skip their writes; when they follow every active lane, they rank last.
///
/// Every lane gets a different position from `0` to `WORKGROUP_SIZE - 1`.
/// Results are not workgroup-uniform.
///
/// Cost: `min(bits, 32)` rounds, one per key bit, of about
/// `2 * ceil(log2(WORKGROUP_SIZE)) + 4` workgroup barriers each, plus 2 more: about
/// 16 per bit for 64 lanes. With `subgroups`, on a GPU that numbers subgroup lanes
/// in `ctx.index` order, each round takes about 6. Rounds take 2 barriers more
/// while more than `31 - floor(log2(WORKGROUP_SIZE))` key bits remain to sort, 25
/// at 64 lanes. For small workgroups,
/// `count_sort_rank_u32` needs only 2 barriers and `WORKGROUP_SIZE` loads per
/// lane. It compares all 32 bits, so clear the bits above `bits` first to get the
/// same result.
///
/// Also uses the 16-byte workgroup variable of `broadcast`. With `subgroups`, also
/// uses the workgroup scans' variable, which counts as 16 bytes toward the
/// device's workgroup storage limit.
///
/// @scratch 1a
public fn sort_rank_bits_u32(key: u32, bits: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    // Shift amounts wrap at 32 in WGSL, so stop at the key's width.
    return split_sort_destination(key, min(bits, 32u), ctx);
}

// Returns, for this lane's `key`, the number of lanes with a smaller key as
// `start` and the number of lanes before this one with an equal key as `rank`.
// With `distinct_keys`, skips the equal keys and returns a `rank` of `0`.
//
// Each lane stores its key in `scratch_1a`, then reads every slot. Neither loop
// has an early exit or a barrier, so `distinct_keys` may differ between lanes and
// the release barrier stays in uniform control flow. The branch sits outside the
// loops so the distinct-keys loop does only one comparison per slot.
fn count_lanes_before(key: u32, distinct_keys: bool, ctx: WorkgroupContext) -> BucketRank {
    let lane = ctx.index;
    scratch_1a[lane] = key;
    workgroupBarrier();

    var smaller = 0u;
    var equal_before = 0u;
    if distinct_keys {
        // Count the smaller keys only.
        for(var other = 0u; other < WORKGROUP_SIZE; other++) {
            smaller += select(0u, 1u, scratch_1a[other] < key);
        }
    } else {
        // Count the smaller keys, and the equal keys in lower lanes.
        for(var other = 0u; other < WORKGROUP_SIZE; other++) {
            let other_key = scratch_1a[other];
            smaller += select(0u, 1u, other_key < key);
            equal_before += select(0u, 1u, other_key == key && other < lane);
        }
    }
    workgroupBarrier();
    return BucketRank(smaller, equal_before);
}

/// Returns this lane's position when every lane's `key` is sorted in ascending
/// order, keeping lanes with equal keys in `ctx.index` order. Gives the same
/// result as `sort_rank_u32`, at a cost that suits small workgroups. For large
/// workgroups use `sort_rank_u32`, or `sort_rank_bits_u32` for keys that fit in a
/// few bits; see the module introduction.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`.
///
/// Pass `distinct_keys` as `true` only when no two lanes pass the same key; with
/// `true` and equal keys, the result is undefined. Pass the same value on every
/// lane.
///
/// Every lane gets a different position from `0` to `WORKGROUP_SIZE - 1`.
/// Results are not workgroup-uniform.
///
/// Inactive lanes still call it. Pass `4294967295u` from them and skip their
/// writes; when they follow every active lane, they rank last. With
/// `distinct_keys` as `true`, give them distinct keys above every active key
/// instead, such as `4294967295u - ctx.index`.
///
/// Cost: 2 workgroup barriers, and `WORKGROUP_SIZE` workgroup loads per lane.
/// With `distinct_keys` as `true`, it ran about 20% faster in our measurements on
/// one Apple M1 Max, at 32 to 256 lanes.
///
/// @scratch 1a
public fn count_sort_rank_u32(key: u32, distinct_keys: bool, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let counted = count_lanes_before(key, distinct_keys, ctx);
    return counted.start + counted.rank;
}

/// Returns where this lane's `key` falls when the workgroup's keys are sorted,
/// with every distinct key as its own bucket and lanes with equal keys in
/// `ctx.index` order.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`.
///
/// The result's fields:
///
/// - `start` is the number of lanes with a smaller key.
/// - `rank` is the number of lanes before this one in `ctx.index` order with an
///   equal key.
/// - `start + rank` is the position `count_sort_rank_u32` returns with
///   `distinct_keys` as `false`.
///
/// It has no distinct-keys option: with distinct keys, `rank` is always `0` and
/// `start` is the position `count_sort_rank_u32` returns.
///
/// Any `u32` key works. `bucket_rank_16`, `bucket_rank_256` and `bucket_rank_lanes`
/// return the same result for keys below their bucket count, but pool larger keys
/// into one overflow bucket ranked in lane order. Here those keys stay apart: keys
/// `16` and `4294967295u` get different starts.
///
/// Inactive lanes still call it. Pass `4294967295u` from them and skip their
/// writes. They share a bucket with any active lane holding that key; when they
/// follow every active lane, they rank after it.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Cost: 2 workgroup barriers, and `WORKGROUP_SIZE` workgroup loads per lane. For
/// large workgroups with keys below 16 or 256, `bucket_rank_16` or `bucket_rank_256`
/// may cost less; see the module introduction.
///
/// @scratch 1a
public fn count_bucket_rank_u32(key: u32, ctx: WorkgroupContext) -> BucketRank {
    require_workgroup_config();
    return count_lanes_before(key, false, ctx);
}
