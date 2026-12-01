// language: metal3.1
#include <metal_stdlib>
#include <simd/simd.h>

using metal::uint;

struct OnlineStats_vec4f {
    uint count;
    char _pad1[12];
    metal::float4 mean;
    metal::float4 m2_;
};
struct type_2 {
    metal::float4 inner[8];
};

OnlineStats_vec4f online_stats_init_vec4f(
) {
    return OnlineStats_vec4f {0u, {}, metal::float4(0.0), metal::float4(0.0)};
}

OnlineStats_vec4f online_stats_push_vec4f(
    OnlineStats_vec4f stats,
    metal::float4 value
) {
    if (stats.count == 0u) {
        return OnlineStats_vec4f {1u, {}, value, metal::float4(0.0)};
    }
    uint count = stats.count + 1u;
    metal::float4 delta = value - stats.mean;
    metal::float4 mean = stats.mean + (delta / metal::float4(static_cast<float>(count)));
    metal::float4 m2_ = stats.m2_ + (delta * (value - mean));
    return OnlineStats_vec4f {count, {}, mean, m2_};
}

OnlineStats_vec4f online_stats_merge_vec4f(
    OnlineStats_vec4f a,
    OnlineStats_vec4f b
) {
    if (a.count == 0u) {
        return b;
    }
    if (b.count == 0u) {
        return a;
    }
    uint count_1 = a.count + b.count;
    float weight_b = static_cast<float>(b.count) / static_cast<float>(count_1);
    metal::float4 delta_1 = b.mean - a.mean;
    metal::float4 mean_1 = a.mean + (delta_1 * weight_b);
    metal::float4 m2_1 = (a.m2_ + b.m2_) + ((delta_1 * delta_1) * (static_cast<float>(a.count) * weight_b));
    return OnlineStats_vec4f {count_1, {}, mean_1, m2_1};
}

OnlineStats_vec4f push_samples(
    OnlineStats_vec4f stats_1,
    type_2 samples,
    uint start,
    uint end
) {
    type_2 local = {};
    OnlineStats_vec4f result = {};
    uint i = {};
    local = samples;
    result = stats_1;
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
            OnlineStats_vec4f _e9 = result;
            uint _e10 = i;
            metal::float4 _e12 = local.inner[metal::min(unsigned(_e10), 7u)];
            OnlineStats_vec4f _e13 = online_stats_push_vec4f(_e9, _e12);
            result = _e13;
        }
    }
    OnlineStats_vec4f _e17 = result;
    return _e17;
}

OnlineStats_vec4f over(
    type_2 samples_1,
    uint start_1,
    uint end_1
) {
    OnlineStats_vec4f _e3 = online_stats_init_vec4f();
    OnlineStats_vec4f _e4 = push_samples(_e3, samples_1, start_1, end_1);
    return _e4;
}

type_2 data(
) {
    return type_2 {{metal::float4(2.0, -2.0, 101.0, 1.0), metal::float4(4.0, -4.0, 102.0, 5.0), metal::float4(4.0, -4.0, 102.0, 5.0), metal::float4(4.0, -4.0, 102.0, 5.0), metal::float4(5.0, -5.0, 102.5, 7.0), metal::float4(5.0, -5.0, 102.5, 7.0), metal::float4(7.0, -7.0, 103.5, 11.0), metal::float4(9.0, -9.0, 104.5, 15.0)}};
}

[[max_total_threads_per_threadgroup(1)]] kernel void main_(
  device metal::float4& out [[user(fake0)]]
) {
    type_2 _e0 = data();
    OnlineStats_vec4f _e4 = over(_e0, 0u, 3u);
    OnlineStats_vec4f _e7 = over(_e0, 3u, 6u);
    OnlineStats_vec4f _e8 = online_stats_merge_vec4f(_e4, _e7);
    OnlineStats_vec4f _e11 = push_samples(_e8, _e0, 6u, 8u);
    out = _e11.mean;
    return;
}

