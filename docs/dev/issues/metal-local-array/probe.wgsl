struct OnlineStats_vec4f {
    count: u32,
    mean: vec4f,
    m2: vec4f,
}
@must_use fn online_stats_init_vec4f() -> OnlineStats_vec4f {
    return OnlineStats_vec4f(0u, vec4f(0.0), vec4f(0.0));
}
fn online_stats_push_vec4f(stats: OnlineStats_vec4f, value: vec4f) -> OnlineStats_vec4f {
    // The first sample is the mean exactly, with no spread.
    if stats.count == 0u {
        return OnlineStats_vec4f(1u, value, vec4f(0.0));
    }

    // Move the mean towards `value` by its share of the new count, then add
    // the product of the deviations from the old and new means.
    let count = stats.count + 1u;
    let delta = value - stats.mean;
    let mean = stats.mean + delta / f32(count);
    let m2 = stats.m2 + delta * (value - mean);
    return OnlineStats_vec4f(count, mean, m2);
}
fn online_stats_merge_vec4f(
    a: OnlineStats_vec4f,
    b: OnlineStats_vec4f,
) -> OnlineStats_vec4f {
    // An empty side contributes nothing, whatever its other fields hold.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Shift the mean by `b`'s share of the combined count, and add the spread
    // between the two means, weighted by `a.count * b.count / count`.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let mean = a.mean + delta * weight_b;
    let m2 = a.m2 + b.m2 + delta * delta * (f32(a.count) * weight_b);
    return OnlineStats_vec4f(count, mean, m2);
}

@group(0) @binding(0) var<storage, read_write> out: vec4f;

fn push_samples(stats: OnlineStats_vec4f, samples: array<vec4f, 8>, start: u32, end: u32) -> OnlineStats_vec4f {
    var local = samples;
    var result = stats;
    for (var i = start; i < end; i++) {
        result = online_stats_push_vec4f(result, local[i]);
    }
    return result;
}

fn over(samples: array<vec4f, 8>, start: u32, end: u32) -> OnlineStats_vec4f {
    return push_samples(online_stats_init_vec4f(), samples, start, end);
}

fn data() -> array<vec4f, 8> {
    return array<vec4f, 8>(
        vec4f(2.0, -2.0, 101.0, 1.0), vec4f(4.0, -4.0, 102.0, 5.0), vec4f(4.0, -4.0, 102.0, 5.0), vec4f(4.0, -4.0, 102.0, 5.0),
        vec4f(5.0, -5.0, 102.5, 7.0), vec4f(5.0, -5.0, 102.5, 7.0), vec4f(7.0, -7.0, 103.5, 11.0), vec4f(9.0, -9.0, 104.5, 15.0));
}

@compute @workgroup_size(1)
fn main() {
    let s = data();
    out = push_samples(online_stats_merge_vec4f(over(s, 0u, 3u), over(s, 3u, 6u)), s, 6u, 8u).mean;
}
