// language: metal4.0
#include <metal_stdlib>
#include <simd/simd.h>

using metal::uint;

struct type_1 {
    uint inner[16];
};
struct type_2 {
    uint inner[64];
};
uint naga_div(uint lhs, uint rhs) {
    return lhs / metal::select(rhs, 1u, rhs == 0u);
}


[[max_total_threads_per_threadgroup(1)]] kernel void main_(
  device type_1 const& inp [[buffer(0)]]
, device type_2& out [[buffer(1)]]
) {
    uint d = inp.inner[0];
    out.inner[0] = naga_div(4294967291u, d);
    return;
}
