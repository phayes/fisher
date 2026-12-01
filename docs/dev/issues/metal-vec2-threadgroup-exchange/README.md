# Metal: torn two-word read after a workgroup exchange

Apple's Metal shader compiler can return a wrong second word when lanes exchange
`vec2<u32>` values through workgroup memory, in a workgroup of 17 to 31
invocations. One lane writes a two-word value to another lane's slot, all lanes
pass a barrier, and the owner of the slot reads the first word correctly but the
second word wrong.

The Metal source Naga generates is valid. Hand-written Metal fails the same way
when it carries the `[[max_total_threads_per_threadgroup(N)]]` attribute, which
Naga writes on every compute entry point. Without the attribute it is correct. So
this is a defect in Apple's compiler, not in Naga or wgpu.

## Status

- **Last reproduced:** 2026-12-01, Apple M1 Max, macOS 26.7.3 (25G342).
- **Fix version:** none known.
- **Reported:** not yet, to Apple or upstream.
- **Effect on Fisher:** `bucket_rank_*` and `sort_rank_u32` in
  `compute::workgroup::sort` exchange each lane's key and original lane between
  passes. They exchange them one word at
  a time through a one-word bank instead of one two-word bank, which is not affected (see
  [Workaround](#workaround)). No public function is affected.

## The pattern

[`exchange.wgsl`](exchange.wgsl), with `N = 31`:

```wgsl
var<workgroup> pairs: array<vec2<u32>, N>;

@compute @workgroup_size(N)
fn main(@builtin(local_invocation_index) position: u32) {
    // Lane 0 moves to the last slot; every other lane moves down one slot.
    let destination = select(position - 1u, N - 1u, position == 0u);
    pairs[destination] = vec2u(100u + position, position);
    workgroupBarrier();
    out[position] = pairs[position];
}
```

Lane 16 should read `(117, 17)`, written by lane 17. It reads `(117, 0)` through
wgpu, and `(117, <garbage>)` in hand-written Metal without zero-initialised
workgroup memory. Every other lane is correct. It happens on nearly every run.

[`exchange_naga.metal`](exchange_naga.metal) is the Metal source Naga 30.0.2
writes for it, with wgpu's options (index clamping, zero-initialised workgroup
memory). The relevant lines:

```metal
struct type_2 {
    metal::uint2 inner[31];
};
[[max_total_threads_per_threadgroup(31)]] kernel void main_(
  uint position [[thread_index_in_threadgroup]]
, threadgroup type_2& pairs
...
    uint destination = (position == 0u) ? 30u : (position - 1u);
    pairs.inner[metal::min(unsigned(destination), 30u)] = metal::uint2(100u + position, position);
    metal::threadgroup_barrier(metal::mem_flags::mem_threadgroup);
    metal::uint2 _e16 = pairs.inner[metal::min(unsigned(position), 30u)];
```

The array is `uint2` with 8-byte elements, passed as a `threadgroup` argument
that wgpu sizes to 256 bytes (248 rounded up to 16).

## Reproduce

[`run.swift`](run.swift) compiles a Metal file, runs it 20 times as one
threadgroup of `N` threads, and counts lanes whose value differs from the
exchange's result. It needs Xcode's command-line tools; wgpu and Naga are not
involved. It sizes the `threadgroup` argument as wgpu does.

```sh
cd docs/dev/issues/metal-vec2-threadgroup-exchange
xcrun swiftc -O run.swift -o run
./run exchange_naga.metal 31
./run exchange_naga_no_max_threads.metal 31
MAX_THREADS=1 ./run hand.metal 31 0
./run hand.metal 31 0
```

[`workaround.wgsl.in`](workaround.wgsl.in) is the workaround's shape with the size
left as `@N@`. Replace it, convert the WGSL to Metal with
[`naga_to_msl.rs`](naga_to_msl.rs), which uses Naga 30.0.2 with wgpu's options
(index clamping, zero-initialised workgroup memory), and run the result the same
way. The same converter produced `exchange_naga.metal` from `exchange.wgsl`.

With a third argument, `run` compiles [`hand.metal`](hand.metal) with the macros
`N` and `VARIANT`, and with `MAX_THREADS` set it adds the attribute. Delete the
built `run` binary afterwards; it is not part of the repository.

To check through wgpu, copy
[`fisher_test_probe.test.wesl.j2`](fisher_test_probe.test.wesl.j2) into
`src/shaders/` and run `cargo run --locked -- test -v fisher_test_probe`. It fails
at 31 invocations on the affected machine, with WESL `subgroups` disabled and
enabled. Remove the copy afterwards.

## Results

Measured on macOS 26.7.3 with `run.swift`, 20 runs each.

| Source | Workgroup sizes | Result |
| --- | --- | --- |
| `exchange_naga.metal` regenerated per size | each of 18 to 31 | wrong at lane 16 in 18 to 20 of 20 runs |
| same | each of 1 to 17 and 32 to 40; 47, 48, 62 to 65, 127, 255 | correct |
| same, without zero-initialised workgroup memory | 30, 31 | wrong |
| `exchange_naga_no_max_threads.metal` (attribute removed) | 18, 31 | correct |
| `hand.metal` without the attribute, variants 0 to 4 | 18, 31, 32 | correct |
| `hand.metal` with the attribute, variant 0 | each of 17 to 31 | wrong; at 17 in about half the runs |
| same | each of 1 to 16 and 32 to 40; 63 to 65 | correct |
| `hand.metal` with the attribute, variants 1, 2, 4 | 17, 18, 24, 31 | wrong |
| `hand.metal` with the attribute, variant 3 (`uint4` array) | 17, 18, 24, 31 | correct |
| `hand.metal` with the attribute, variant 5 (each lane writes its own slot) | 17, 18, 24, 31 | correct |
| `hand.metal` with the attribute, variant 6 (two `uint` arrays) | 17, 18, 24, 31 | correct |
| `workaround.wgsl.in` through Naga (the shape Fisher uses) | each of 1 to 40; 63 to 65 | correct |

`hand.metal` variants: 0 is Naga's shape; 1 declares the array inside the kernel;
2 stores `.x` and `.y` separately; 3 uses a `uint4` array; 4 drops the index
clamp; 5 writes each lane's own slot and reads the next lane's; 6 uses two `uint`
arrays.

What the results establish:

- **The attribute is needed.** Every failing source has
  `[[max_total_threads_per_threadgroup(N)]]` with `N` from 17 to 31; removing it
  fixes Naga's own output.
- **Element size matters.** `uint2` elements fail; `uint` and `uint4` do not.
- **Writing another lane's slot matters.** Lanes that write their own slot read
  their neighbours' values correctly.
- **Not needed:** the index clamp, zero-initialisation, passing the array as an
  argument, storing the vector in one statement.

Why Fisher's earlier tests missed it: no library function used a two-word bank,
and the one test helper that does (`check_ranges` in
`src/shaders/compute/workgroup/allocate.test.wesl.j2`) writes each lane's own
slot. Fisher's baseline sizes include only one size in the affected range, 31.

## Workaround

Exchange two-word values one word at a time through one-word workgroup arrays.
Fisher's `bucket_rank_*` and `sort_rank_u32` exchange the key, then the original
lane, through `scratch_1a`, at the cost of two more barriers per pass. To retire the
workaround, run both reproductions above on a new macOS release; if they pass,
`compute::workgroup::sort` can go back to one `scratch_2a` exchange, and the
entry in [known issues](../../../known_issues.md) can go.
