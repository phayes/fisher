// Generated from src/shaders/geom/delaunay.wesl.j2. Do not edit.
//! Edge-flip test for [Delaunay triangulations](https://en.wikipedia.org/wiki/Delaunay_triangulation) of [triangle meshes](https://en.wikipedia.org/wiki/Triangle_mesh).
//!
//! An edge shared by two triangles is locally Delaunay when the two angles
//! opposite it sum to at most π. `delaunay_flip_needed` reports when that sum
//! exceeds π by more than a tolerance, so replacing the edge with the other
//! diagonal of the two triangles improves the mesh. It uses no trigonometric
//! functions, and the two triangles need not lie in one plane.

// The smallest normal `f32`, 2^-126. Corner parts below it count as zero.
const min_corner_part = 1.1754943508222875e-38;

// Returns the dot product and cross-product length of the edges from `corner`
// to `p` and `q`, scaled so the larger has magnitude 1. Returns zeros when both
// are below 2^-126.
fn corner_parts(corner: vec3f, p: vec3f, q: vec3f) -> vec2f {
    let u = p - corner;
    let v = q - corner;
    let parts = vec2f(dot(u, v), length(cross(u, v)));
    let larger = max(abs(parts.x), parts.y);
    let usable = larger >= min_corner_part;
    return select(vec2f(0.0), parts / select(1.0, larger, usable), usable);
}

/// Returns `true` when the angles at `c` and `d` opposite the edge from `a` to
/// `b` sum to more than π + δ, where `tan_tolerance` is tan(δ).
///
/// `c` and `d` are the third corners of the two triangles that share the edge.
/// Swapping `a` with `b`, or `c` with `d`, gives the same result.
///
/// `tan_tolerance` must be in [0, 1], so δ is at most π/4. For a small δ in
/// radians, passing δ itself is accurate to within δ³/3. A small positive
/// tolerance stops an edge from flipping back and forth between two nearly equal
/// diagonals.
///
/// Returns `false` when `c` or `d` coincides with `a` or `b`, where the angle is
/// undefined. A vertex lying on the edge has an angle of π. When both `c` and `d`
/// lie on the edge, the sum is 2π and the result is `false`.
///
/// Requires edge vectors from `c` and `d` to `a` and `b` whose components are no
/// larger than 2^31, about 2.1e9, in magnitude.
///
/// Rounding can change the result only when the angle sum is within about 2^-18
/// radians, 3.8e-6, of π + δ or of 2π. This holds when every edge component is
/// zero or at least 2^-63, about 1.1e-19, in magnitude, and at each of `c` and
/// `d` the product of the two edge lengths is at least 2^-38, about 3.6e-12.
/// Otherwise underflow can add error.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic. This can change the result only within the rounding
/// margin above. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family delaunay_flip_needed
/// @variant type=vec3f
@must_use
public fn delaunay_flip_needed_vec3f(
    a: vec3f,
    b: vec3f,
    c: vec3f,
    d: vec3f,
    tan_tolerance: f32,
) -> bool {
    // Cosine and sine of each opposite angle, each pair scaled by a positive factor.
    let at_c = corner_parts(c, a, b);
    let at_d = corner_parts(d, a, b);

    // Sine and cosine of the angle sum, scaled by the product of those factors.
    let sum_sine = at_c.y * at_d.x + at_c.x * at_d.y;
    let sum_cosine = at_c.x * at_d.x - at_c.y * at_d.y;

    // A sum in (pi + delta, 2 pi) has a negative sine, and a sine below tan(delta)
    // times its cosine. A degenerate corner makes both zero, so the test fails.
    return sum_sine < min(0.0, tan_tolerance * sum_cosine);
}
