// Generated from src/shaders/spatial/lbvh.wesl.j2. Do not edit.
//! Find the tree structure of a linear [bounding volume hierarchy](https://en.wikipedia.org/wiki/Bounding_volume_hierarchy) (LBVH) over
//! sorted [Morton codes](https://en.wikipedia.org/wiki/Z-order_curve), one internal node at a time.
//!
//! An LBVH over `count` keys sorted by Morton code (see
//! `nibe_gpu::spatial::morton`) is a [binary tree](https://en.wikipedia.org/wiki/Binary_tree) with `count` leaves, one per
//! key in sorted order, and `count - 1` internal nodes. Internal node `0` is
//! the root. Each internal node can find its own key range and children
//! independently of the others, so one invocation per node can build the
//! whole tree in a single pass without atomics.
//!
//! The codes stay in your buffer. You hold each node's search state in a
//! local variable and do every load, in a loop:
//!
//! 1. Start with `lbvh_search_begin(node, count)`.
//! 2. While `lbvh_search_done` is false, load the code at
//!    `lbvh_search_probe` and pass its `lbvh_common_prefix` with the node's own
//!    code to `lbvh_search_step`. The probe is always a key below `count` and
//!    never the node's own key, so it is always safe to load.
//! 3. Read the node's keys and children with `lbvh_search_result`.
//!
//! The node covers keys `first` to `last`. Its left child covers `first` to
//! `split` and its right child `split + 1` to `last`. A child covering one key
//! is leaf `split` or `split + 1`; otherwise it is internal node `split` or
//! `split + 1`.
//!
//! Use `lbvh_search_begin` with `count` from `2` to $`2^{31}`$, inclusive.
//! For a single key, use leaf `0` as the whole tree: there are no internal
//! nodes, so no search is needed.
//!
//! For 64-bit codes, store each code as `vec2u(low word, high word)` and sort
//! by the high word first, then the low word, both unsigned. The `_64`
//! functions in `nibe_gpu::bits::interleave` already return this layout.
//! Use `lbvh_common_prefix_64` in the search loop; the other steps are unchanged.
//!
//! ```wesl
//! import nibe_gpu::spatial::lbvh::{
//!     lbvh_common_prefix,
//!     lbvh_search_begin,
//!     lbvh_search_done,
//!     lbvh_search_probe,
//!     lbvh_search_result,
//!     lbvh_search_step,
//! };
//!
//! @group(0) @binding(0) var<storage, read> codes: array<u32>;
//! // Per internal node: left child, right child. Leaves are marked by adding
//! // `leaf_flag` to the key index.
//! @group(0) @binding(1) var<storage, read_write> children: array<vec2u>;
//!
//! const leaf_flag = 0x80000000u;
//!
//! fn build_node(node: u32, count: u32) {
//!     let code = codes[node];
//!     var search = lbvh_search_begin(node, count);
//!     while (!lbvh_search_done(search)) {
//!         let other = lbvh_search_probe(search);
//!         search = lbvh_search_step(search, lbvh_common_prefix(code, node, codes[other], other));
//!     }
//!     let range = lbvh_search_result(search);
//!     let left = select(range.split, range.split | leaf_flag, range.split == range.first);
//!     let right = select(range.split + 1u, (range.split + 1u) | leaf_flag, range.split + 1u == range.last);
//!     children[node] = vec2u(left, right);
//! }
//! ```
//!
//! Each search loads at most about `3 * log2(count) + 5` codes. Node bounding
//! boxes are a separate pass, for example bottom-up with `nibe_gpu::geom::box`.

// Provenance: original Nibe code implementing the node search in Figure 4 of
// Tero Karras, "Maximizing Parallelism in the Construction of BVHs, Octrees,
// and k-d Trees" (HPG 2012), as a state machine, so that the caller does every
// load.
//
// Phases, in order. Each phase that needs a code probes one key; probes that
// would fall outside the keys are resolved here as a failed comparison
// (Karras's prefix length of -1), so the caller never loads them.
const phase_next = 0u; // Probe node + 1.
const phase_previous = 1u; // Probe node - 1, then pick the direction.
const phase_grow = 2u; // Double `stride` while the prefix stays above `threshold`.
const phase_range = 3u; // Binary search for the far end of the node's range.
const phase_far_end = 4u; // Probe the far end; its prefix is the split threshold.
const phase_split = 5u; // Binary search for the split.
const phase_done = 6u;

/// The state of one internal node's search, held by the caller. Create it
/// with `lbvh_search_begin`, advance it with `lbvh_search_step`, and read the
/// outcome with `lbvh_search_result`. Don't read or change its fields.
public struct LbvhSearch {
    // The internal node being searched.
    node: u32,

    // Number of keys.
    count: u32,

    // The current phase of the search.
    phase: u32,

    // `1` when probing toward higher keys, `0` toward lower keys.
    forward: u32,

    // The prefix length that a probe must exceed to pass.
    threshold: i32,

    // The prefix length with the next key, kept until the direction is chosen.
    next_prefix: i32,

    // The probe distance being tried.
    stride: u32,

    // The distance to the far end of the node's range found so far.
    length: u32,

    // The distance from the node to its split found so far.
    split_offset: u32,
}

/// An internal node's keys and split: the node covers keys `first` to
/// `last`, its left child `first` to `split`, and its right child
/// `split + 1` to `last`.
public struct LbvhNodeRange {
    /// The node's lowest key.
    first: u32,

    /// The node's highest key.
    last: u32,

    /// The last key of the left child.
    split: u32,
}

/// Returns the length of the common prefix of two sorted keys, from `0` to
/// `63`, the measure that orders the tree.
///
/// Keys are compared by `code`, then by `index` when codes are equal, so
/// duplicate codes still form a tree: equal codes give `32` plus the common
/// prefix of the indices.
///
/// Requires `index_a` and `index_b` to differ. They are the keys' positions in
/// the sorted order.
///
@must_use
public fn lbvh_common_prefix(code_a: u32, index_a: u32, code_b: u32, index_b: u32) -> u32 {
    return select(
            32u + countLeadingZeros(index_a ^ index_b),
            countLeadingZeros(code_a ^ code_b),
            code_a != code_b,
        );
}

/// Returns the number of matching leading bits in two sorted keys with
/// 64-bit codes, from `0` to `95`.
///
/// Each code is a `vec2u(low word, high word)`, as returned by the `_64`
/// functions in `nibe_gpu::bits::interleave`. Compare codes as unsigned
/// numbers: high word first, then low word. When both words match, compare
/// the indices to distinguish keys with duplicate codes. The result is then
/// `64` plus the number of matching leading bits in the indices.
///
/// Requires `index_a` and `index_b` to differ. They are the keys' positions in
/// the sorted order.
///
@must_use
public fn lbvh_common_prefix_64(code_a: vec2u, index_a: u32, code_b: vec2u, index_b: u32) -> u32 {
    let differ = code_a ^ code_b;
    let code_prefix = select(
            32u + countLeadingZeros(differ.x),
            countLeadingZeros(differ.y),
            differ.y != 0u,
        );
    return select(
            64u + countLeadingZeros(index_a ^ index_b),
            code_prefix,
            any(differ != vec2u(0u)),
        );
}

// Returns how many keys lie beyond `node` in the search direction.
fn keys_ahead(search: LbvhSearch) -> u32 {
    return select(search.node, search.count - 1u - search.node, search.forward == 1u);
}

// Returns the distance from the node that the current phase probes, or `0`
// when the probe would fall outside the keys or the phase needs no probe.
fn probe_distance(search: LbvhSearch) -> u32 {
    let ahead = keys_ahead(search);
    var distance = 0u;
    if search.phase == phase_next {
        distance = 1u;
    } else if search.phase == phase_previous {
        distance = select(0u, 1u, search.node > 0u);
    } else if search.phase == phase_grow {
        distance = select(0u, search.stride, search.stride <= ahead);
    } else if search.phase == phase_range {
        let candidate = search.length + search.stride;
        distance = select(0u, candidate, candidate <= ahead);
    } else if search.phase == phase_far_end {
        distance = search.length;
    } else if search.phase == phase_split {
        // A probe at or past the far end can't exceed its prefix.
        let candidate = search.split_offset + search.stride;
        distance = select(0u, candidate, candidate < search.length);
    }
    return distance;
}

// Applies one probe result. `prefix` is -1 for a probe outside the keys.
fn apply_prefix(search: LbvhSearch, prefix: i32) -> LbvhSearch {
    var next = search;
    let passed = prefix > search.threshold;
    if search.phase == phase_next {
        // Look backward for the previous key next.
        next.next_prefix = prefix;
        next.forward = 0u;
        next.phase = phase_previous;
    } else if search.phase == phase_previous {
        // Head toward the neighbour sharing the longer prefix; the other
        // neighbour's prefix bounds the node's range.
        let forward = search.next_prefix > prefix;
        next.forward = select(0u, 1u, forward);
        next.threshold = select(search.next_prefix, prefix, forward);
        next.stride = 2u;
        next.phase = phase_grow;
    } else if search.phase == phase_grow {
        if passed {
            next.stride = search.stride * 2u;
        } else {
            next.stride = search.stride / 2u;
            next.length = 0u;
            next.phase = phase_range;
        }
    } else if search.phase == phase_range {
        next.length = select(search.length, search.length + search.stride, passed);
        next.stride = search.stride / 2u;
        next.phase = select(phase_range, phase_far_end, next.stride == 0u);
    } else if search.phase == phase_far_end {
        next.threshold = prefix;
        next.split_offset = 0u;
        next.stride = (search.length + 1u) / 2u;
        next.phase = phase_split;
    } else if search.phase == phase_split {
        next.split_offset = select(
                search.split_offset,
                search.split_offset + search.stride,
                passed,
            );
        next.stride = (search.stride + 1u) / 2u;
        next.phase = select(phase_split, phase_done, search.stride == 1u);
    }
    return next;
}

// Resolves probes outside the keys until the search needs a code or is done.
fn settle(search: LbvhSearch) -> LbvhSearch {
    var next = search;
    while next.phase != phase_done && probe_distance(next) == 0u {
        next = apply_prefix(next, -1i);
    }
    return next;
}

/// Starts the search for internal node `node` of a tree over `count` keys.
///
/// Requires `count` from `2` to `2^31`, `node` below `count - 1`, and codes
/// sorted in non-decreasing order; duplicate codes are allowed.
///
@must_use public fn lbvh_search_begin(node: u32, count: u32) -> LbvhSearch {
    return settle(LbvhSearch(node, count, phase_next, 1u, 0i, 0i, 0u, 0u, 0u));
}

/// Returns whether `search` has finished, so `lbvh_search_result` is ready.
///
@must_use public fn lbvh_search_done(search: LbvhSearch) -> bool {
    return search.phase == phase_done;
}

/// Returns the key whose code the next `lbvh_search_step` needs: always
/// below `count` and never the node's own key.
///
/// Requires a search that is not done.
///
@must_use public fn lbvh_search_probe(search: LbvhSearch) -> u32 {
    let distance = probe_distance(search);
    return select(search.node - distance, search.node + distance, search.forward == 1u);
}

/// Returns the updated search state after comparing the node's key with
/// the current probe's key.
///
/// Get `probe` from `lbvh_search_probe(search)` and load its code as
/// `probe_code`. Pass `lbvh_common_prefix(code, node, probe_code, probe)` as
/// `prefix`, where `node` is the index passed to `lbvh_search_begin` and
/// `code` is that key's code. For 64-bit codes, use `lbvh_common_prefix_64`
/// with the same arguments. Use the same function for every node of a tree.
///
/// Requires a search that is not done.
///
@must_use public fn lbvh_search_step(search: LbvhSearch, prefix: u32) -> LbvhSearch {
    return settle(apply_prefix(search, i32(prefix)));
}

/// Returns the keys covered by the searched node and where they split
/// between its children.
///
/// Requires a finished search.
///
@must_use public fn lbvh_search_result(search: LbvhSearch) -> LbvhNodeRange {
    if search.forward == 1u {
        let split = search.node + search.split_offset;
        return LbvhNodeRange(search.node, search.node + search.length, split);
    }
    let split = search.node - search.split_offset - 1u;
    return LbvhNodeRange(search.node - search.length, search.node, split);
}
