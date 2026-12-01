// Hand-written Metal reproduction, with controls. No wgpu or Naga involved.
//
// Run: ./run repro.metal probe "1 3 4294967291" 6
//
//          expected      observed (Apple M1 Max, macOS 26.7.3 25G342)
// out[0]   4294967291    4294967294    4294967291u / 1
// out[1]   1431655763    1431655765    4294967291u / 3
// out[2]            2    4294967292    4294967291u % 3
// out[3]   1431655722    1431655765    4294967168u / 3, lowest affected constant
// out[4]   1431655722    1431655722    4294967167u / 3, one below the range
// out[5]   1431655763    1431655763    same dividend read from inp[2], / 3
#include <metal_stdlib>
kernel void probe(device const uint *inp [[buffer(0)]],
                  device uint *out [[buffer(1)]]) {
    uint one = inp[0];
    uint three = inp[1];
    out[0] = 4294967291u / one;
    out[1] = 4294967291u / three;
    out[2] = 4294967291u % three;
    out[3] = 4294967168u / three;
    out[4] = 4294967167u / three;
    out[5] = inp[2] / three;
}
