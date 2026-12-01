// repro.metal with Dawn's workaround applied by hand: a zero read while the
// shader runs (inp[3] = 0) is added to every u32 dividend. All values are
// correct on macOS 26.7.3.
//
// Run: ./run workaround.metal probe "1 3 4294967291 0" 6
#include <metal_stdlib>
kernel void probe(device const uint *inp [[buffer(0)]],
                  device uint *out [[buffer(1)]]) {
    uint one = inp[0];
    uint three = inp[1];
    uint zero = inp[3];
    out[0] = (4294967291u + zero) / one;
    out[1] = (4294967291u + zero) / three;
    out[2] = (4294967291u + zero) % three;
    out[3] = (4294967168u + zero) / three;
    out[4] = (4294967167u + zero) / three;
    out[5] = (inp[2] + zero) / three;
}
