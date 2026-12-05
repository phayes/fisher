// Generated from src/shaders/colour/luminance.wesl.j2. Do not edit.
//! Measure how bright a linear-light RGB colour is, accounting for the eye's
//! different sensitivity to red, green, and blue.

/// Returns the relative luminance of `rgb`, a linear-light Rec. 709 or sRGB colour.
///
/// Luminance measures light intensity weighted for human vision. Green
/// contributes more than red or blue. White (`vec3f(1.0)`) returns `1`, within
/// rounding error. The ITU-R BT.709 weights are:
///
/// ```math
/// 0.2126 r + 0.7152 g + 0.0722 b
/// ```
///
/// If `rgb` is sRGB-encoded, first convert it to linear light with `srgb_decode`
/// from `colour::transfer`. Applying these weights directly to encoded values
/// gives luma, which is a different brightness measure, not luminance.
///
/// @family luminance
/// @variant type=vec3f
@must_use public fn luminance_vec3f(rgb: vec3f) -> f32 {
    return dot(rgb, vec3f(0.2126, 0.7152, 0.0722));
}
