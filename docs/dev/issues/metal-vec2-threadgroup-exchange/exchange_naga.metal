// language: metal3.1
#include <metal_stdlib>
#include <simd/simd.h>

using metal::uint;

struct type_2 {
    metal::uint2 inner[31];
};
constant uint N = 31u;

struct main_Input {
};
[[max_total_threads_per_threadgroup(31)]] kernel void main_(
  uint position [[thread_index_in_threadgroup]]
, threadgroup type_2& pairs
, device type_2& out [[user(fake0)]]
) {
    if (position == 0u) {
        pairs = {};
    }
    metal::threadgroup_barrier(metal::mem_flags::mem_threadgroup);
    uint destination = (position == 0u) ? 30u : (position - 1u);
    pairs.inner[metal::min(unsigned(destination), 30u)] = metal::uint2(100u + position, position);
    metal::threadgroup_barrier(metal::mem_flags::mem_threadgroup);
    metal::uint2 _e16 = pairs.inner[metal::min(unsigned(position), 30u)];
    out.inner[metal::min(unsigned(position), 30u)] = _e16;
    return;
}
