#include <metal_stdlib>
using namespace metal;

struct type_2 {
    float inner[32];
};
struct S {
    uint count;
    float mean;
};

S over(S s0_, uint start, uint end) {
    type_2 local = {{2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0}};
    S r = s0_;
    uint i = start;
    bool loop_init = true;
    while (true) {
        if (!loop_init) {
            i = i + 1u;
        }
        loop_init = false;
        uint _e7 = i;
        if (_e7 < end) {
        } else {
            break;
        }
        uint c = r.count + 1u;
        r = S {c, r.mean + ((local.inner[i] - r.mean) / static_cast<float>(c))};
    }
    return r;
}

kernel void main_(device float4& out [[user(fake0)]]) {
    S a = over(S {0u, 0.0}, 0u, 3u);
    S b = over(S {0u, 0.0}, 3u, 6u);
    S m = over(S {6u, a.mean + ((b.mean - a.mean) * (static_cast<float>(b.count) / static_cast<float>(a.count + b.count)))}, 6u, 8u);
    out = float4(m.mean, a.mean, b.mean, static_cast<float>(b.count));
}
