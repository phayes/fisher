// The pattern from Dawn's MetalMulShiftModOverflowBug test: an overflowing
// multiply, a shift, then division by a constant. inp[0] = 0x10004 (65540).
// Expected 2 and 2; correct on macOS 26.7.3.
//
// Run: ./run dawn_pattern.metal probe "65540" 2
#include <metal_stdlib>
kernel void probe(device const uint *inp [[buffer(0)]],
                  device uint *out [[buffer(1)]]) {
    uint input = inp[0];
    out[0] = ((input * input) >> 16u) % 3u;
    out[1] = ((input * input) >> 16u) / 3u;
}
