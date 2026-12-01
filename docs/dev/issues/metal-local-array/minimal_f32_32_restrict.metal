// language: metal3.1
#include <metal_stdlib>
#include <simd/simd.h>

using metal::uint;

struct type_2 {
    float inner[32];
};
struct S {
    uint count;
    float mean;
};

type_2 data(
) {
    return type_2 {{2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0}};
}

S push(
    S s,
    float v
) {
    uint c = s.count + 1u;
    return S {c, s.mean + ((v - s.mean) / static_cast<float>(c))};
}

S over(
    S s0_,
    uint start,
    uint end
) {
    type_2 local = {};
    S r = {};
    uint i = {};
    type_2 _e3 = data();
    local = _e3;
    r = s0_;
    i = start;
    uint2 loop_bound = uint2(4294967295u);
    bool loop_init = true;
    while(true) {
        if (metal::all(loop_bound == uint2(0u))) { break; }
        loop_bound -= uint2(loop_bound.y == 0u, 1u);
        if (!loop_init) {
            uint _e15 = i;
            i = _e15 + 1u;
        }
        loop_init = false;
        uint _e7 = i;
        if (_e7 < end) {
        } else {
            break;
        }
        {
            S _e9 = r;
            uint _e10 = i;
            float _e12 = local.inner[metal::min(unsigned(_e10), 31u)];
            S _e13 = push(_e9, _e12);
            r = _e13;
        }
    }
    S _e17 = r;
    return _e17;
}

[[max_total_threads_per_threadgroup(1)]] kernel void main_(
  device metal::float4& out [[user(fake0)]]
) {
    S _e5 = over(S {0u, 0.0}, 0u, 3u);
    S _e11 = over(S {0u, 0.0}, 3u, 6u);
    S _e29 = over(S {6u, _e5.mean + ((_e11.mean - _e5.mean) * (static_cast<float>(_e11.count) / static_cast<float>(_e5.count + _e11.count)))}, 6u, 8u);
    float m = _e29.mean;
    out = metal::float4(m, 0.0, 0.0, 0.0);
    return;
}

