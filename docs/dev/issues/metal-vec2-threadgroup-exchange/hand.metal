// Hand-written equivalent of the exchange. Compile with N and VARIANT defined:
//   0: threadgroup uint2 array passed as a kernel argument (as Naga writes it)
//   1: threadgroup uint2 array declared inside the kernel
//   2: as 0, but storing .x and .y separately
//   3: threadgroup uint4 array argument, using .xy
//   4: as 0, with no index clamp
#include <metal_stdlib>
using namespace metal;

#if VARIANT == 3
struct Pairs { uint4 inner[N]; };
#else
struct Pairs { uint2 inner[N]; };
#endif
struct Out { uint2 inner[N]; };

#ifdef MAX_THREADS
[[max_total_threads_per_threadgroup(N)]]
#endif
kernel void main_(
    uint position [[thread_index_in_threadgroup]]
#if VARIANT != 1
    , threadgroup Pairs& pairs [[threadgroup(0)]]
#endif
    , device Out& out [[buffer(0)]]
) {
#if VARIANT == 1
    threadgroup Pairs pairs;
#endif
#if VARIANT == 6
    // Two one-word arrays instead of one two-word array.
    threadgroup uint xs[N];
    threadgroup uint ys[N];
    uint target = (position == 0u) ? (N - 1u) : (position - 1u);
    xs[min(target, N - 1u)] = 100u + position;
    ys[min(target, N - 1u)] = position;
    threadgroup_barrier(mem_flags::mem_threadgroup);
    out.inner[min(position, N - 1u)] = uint2(xs[min(position, N - 1u)], ys[min(position, N - 1u)]);
    return;
#endif
    uint destination = (position == 0u) ? (N - 1u) : (position - 1u);
#if VARIANT == 2
    pairs.inner[min(destination, N - 1u)].x = 100u + position;
    pairs.inner[min(destination, N - 1u)].y = position;
#elif VARIANT == 3
    pairs.inner[min(destination, N - 1u)] = uint4(100u + position, position, 0u, 0u);
#elif VARIANT == 4
    pairs.inner[destination] = uint2(100u + position, position);
#elif VARIANT == 5
    // Each lane writes its own slot; reads below still see the moved layout.
    pairs.inner[min(position, N - 1u)] = uint2(100u + position, position);
#else
    pairs.inner[min(destination, N - 1u)] = uint2(100u + position, position);
#endif
    threadgroup_barrier(mem_flags::mem_threadgroup);
#if VARIANT == 3
    out.inner[min(position, N - 1u)] = pairs.inner[min(position, N - 1u)].xy;
#elif VARIANT == 4
    out.inner[position] = pairs.inner[position];
#elif VARIANT == 5
    // Read the slot the exchange would have filled: the next lane's.
    uint origin = (position == N - 1u) ? 0u : position + 1u;
    out.inner[min(position, N - 1u)] = pairs.inner[min(origin, N - 1u)];
#else
    out.inner[min(position, N - 1u)] = pairs.inner[min(position, N - 1u)];
#endif
}
