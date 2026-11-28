// Generated from src/shaders/math/approx_eq.wesl.j2. Do not edit.


// Approximate equality: true where a and b differ by at most epsilon.
// Equal values, including equal infinities, always match; NaN never matches.
// Vectors compare each component separately.
//
// Type: f32
public fn approx_eq_f32(a: f32, b: f32, epsilon: f32) -> bool {
    return (a == b) | (abs(a - b) <= epsilon);
}


// Approximate equality: true where a and b differ by at most epsilon.
// Equal values, including equal infinities, always match; NaN never matches.
// Vectors compare each component separately.
//
// Type: vec2f
public fn approx_eq_vec2f(a: vec2f, b: vec2f, epsilon: f32) -> vec2<bool> {
    return (a == b) | (abs(a - b) <= vec2f(epsilon));
}


// Approximate equality: true where a and b differ by at most epsilon.
// Equal values, including equal infinities, always match; NaN never matches.
// Vectors compare each component separately.
//
// Type: vec3f
public fn approx_eq_vec3f(a: vec3f, b: vec3f, epsilon: f32) -> vec3<bool> {
    return (a == b) | (abs(a - b) <= vec3f(epsilon));
}


// Approximate equality: true where a and b differ by at most epsilon.
// Equal values, including equal infinities, always match; NaN never matches.
// Vectors compare each component separately.
//
// Type: vec4f
public fn approx_eq_vec4f(a: vec4f, b: vec4f, epsilon: f32) -> vec4<bool> {
    return (a == b) | (abs(a - b) <= vec4f(epsilon));
}



// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec2f.
//
// Type: mat2x2f
public fn approx_eq_mat2x2f(a: mat2x2f, b: mat2x2f, epsilon: f32) -> mat2x2f {
    return mat2x2f(

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[0], b[0], epsilon)),

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[1], b[1], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec3f.
//
// Type: mat2x3f
public fn approx_eq_mat2x3f(a: mat2x3f, b: mat2x3f, epsilon: f32) -> mat2x3f {
    return mat2x3f(

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[0], b[0], epsilon)),

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[1], b[1], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec4f.
//
// Type: mat2x4f
public fn approx_eq_mat2x4f(a: mat2x4f, b: mat2x4f, epsilon: f32) -> mat2x4f {
    return mat2x4f(

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[0], b[0], epsilon)),

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[1], b[1], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec2f.
//
// Type: mat3x2f
public fn approx_eq_mat3x2f(a: mat3x2f, b: mat3x2f, epsilon: f32) -> mat3x2f {
    return mat3x2f(

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[0], b[0], epsilon)),

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[1], b[1], epsilon)),

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[2], b[2], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec3f.
//
// Type: mat3x3f
public fn approx_eq_mat3x3f(a: mat3x3f, b: mat3x3f, epsilon: f32) -> mat3x3f {
    return mat3x3f(

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[0], b[0], epsilon)),

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[1], b[1], epsilon)),

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[2], b[2], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec4f.
//
// Type: mat3x4f
public fn approx_eq_mat3x4f(a: mat3x4f, b: mat3x4f, epsilon: f32) -> mat3x4f {
    return mat3x4f(

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[0], b[0], epsilon)),

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[1], b[1], epsilon)),

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[2], b[2], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec2f.
//
// Type: mat4x2f
public fn approx_eq_mat4x2f(a: mat4x2f, b: mat4x2f, epsilon: f32) -> mat4x2f {
    return mat4x2f(

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[0], b[0], epsilon)),

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[1], b[1], epsilon)),

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[2], b[2], epsilon)),

        select(vec2f(0.0), vec2f(1.0), approx_eq_vec2f(a[3], b[3], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec3f.
//
// Type: mat4x3f
public fn approx_eq_mat4x3f(a: mat4x3f, b: mat4x3f, epsilon: f32) -> mat4x3f {
    return mat4x3f(

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[0], b[0], epsilon)),

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[1], b[1], epsilon)),

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[2], b[2], epsilon)),

        select(vec3f(0.0), vec3f(1.0), approx_eq_vec3f(a[3], b[3], epsilon)),

    );
}

// Approximate equality for each matrix element, as a mask: 1.0 where a and b
// differ by at most epsilon, 0.0 elsewhere. Same rules as approx_eq_vec4f.
//
// Type: mat4x4f
public fn approx_eq_mat4x4f(a: mat4x4f, b: mat4x4f, epsilon: f32) -> mat4x4f {
    return mat4x4f(

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[0], b[0], epsilon)),

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[1], b[1], epsilon)),

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[2], b[2], epsilon)),

        select(vec4f(0.0), vec4f(1.0), approx_eq_vec4f(a[3], b[3], epsilon)),

    );
}
