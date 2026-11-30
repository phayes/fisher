// Generated from src/shaders/compute_config.wesl.j2. Do not edit.
//! Shared workgroup and subgroup configuration for compute shaders.
//!
//! Import from fisher::compute_config so your entry point and the libraries it
//! calls agree on one configuration. Libraries can size workgroup scratch arrays
//! and declare algorithm requirements without knowing your application's entry
//! point or maintaining their own copies of configuration constants.
//!
//! Choose one workgroup mode when creating the pipeline:
//! - Scalar: use @workgroup_size(WORKGROUP_SIZE) and supply WORKGROUP_SIZE.
//!   For example, 128 selects a one-dimensional workgroup of 128 invocations.
//! - Dimensional: use @workgroup_size(WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y,
//!   WORKGROUP_SIZE_Z), supply X, and optionally supply Y and Z (default: 1).
//!   WORKGROUP_SIZE is then derived as X * Y * Z; do not also override it.
//!   For example, X = 16 and Y = 8 gives 128 invocations.
//!
//! X defaults to zero so missing workgroup configuration fails pipeline creation
//! when the entry point uses these dimensions. Scalar mode leaves X at zero;
//! libraries that need dimensional metadata must require dimensional mode.
//! All imports must resolve to the same module instance, and the host must keep
//! the entry point's dimensions consistent with the chosen configuration mode.
//!
//! Call require_workgroup_config(), require_dimensional_config(),
//! require_power_of_two_workgroup(), or
//! require_subgroup_config() in any function that needs the corresponding
//! guarantee. A reachable call makes the requirement apply at pipeline creation,
//! even inside a runtime branch. Unused helpers impose no requirements. Repeated
//! calls are safe; valid checks have no observable runtime effect and are
//! expected to be optimized away, though backend code elimination is not proven.
//!
//! Subgroup declarations are available only with the WESL subgroups feature.
//! SUBGROUP_SIZE has no default and is needed only when statically used. Supplying
//! it does not select a hardware subgroup size. The application must arrange any
//! required subgroup size control and enforce hardware limits and divisibility.
//!
//! Re-export host-configurable values from the entry point with public import.
//! WESL 0.6 still mangles imported override names, so host pipeline constants must
//! use the actual linked names. Never supply the internal valid_* overrides:
//! overriding them bypasses the requirement checks.
//!
//! Values are fixed at pipeline creation; changing them requires a new pipeline.
//! We expect to extract this module into a small standalone compute_config
//! package, shared as a foundation by independent compute libraries. Today its
//! import path is fisher::compute_config. See docs/compute_config.md for a guide.

/// Workgroup width in dimensional mode. The host must supply a positive value.
/// The zero default deliberately rejects missing dimensional configuration.
public override WORKGROUP_SIZE_X: u32 = 0u;

/// Workgroup height in dimensional mode. Defaults to one.
public override WORKGROUP_SIZE_Y: u32 = 1u;

/// Workgroup depth in dimensional mode. Defaults to one.
public override WORKGROUP_SIZE_Z: u32 = 1u;

/// Total invocations per workgroup. Supply this directly in scalar mode.
/// In dimensional mode, leave it unset so it derives the total from X, Y and Z.
public override WORKGROUP_SIZE: u32 =
    WORKGROUP_SIZE_X * WORKGROUP_SIZE_Y * WORKGROUP_SIZE_Z;

/// Subgroup size required by the algorithm, with no default.
/// Available with the WESL subgroups feature. Required only when statically
/// used; it does not configure the hardware size.
@if(subgroups)
public override SUBGROUP_SIZE: u32;

// Internal validation values. Keep division in override initializers: Naga 30
// does not reject division by zero in the equivalent function-body expression.
// The host must never set these overrides; doing so bypasses the requirements.
// Unreferenced requirements are removed by the linker.
override valid_workgroup: u32 = 1u / u32(WORKGROUP_SIZE > 0u);
override valid_dimensions: u32 = 1u / u32(WORKGROUP_SIZE_X > 0u);
override valid_power_of_two_workgroup: u32 = 1u / u32(
    WORKGROUP_SIZE > 0u &&
    (WORKGROUP_SIZE & (WORKGROUP_SIZE - 1u)) == 0u
);
@if(subgroups)
override valid_subgroup: u32 = 1u / u32(SUBGROUP_SIZE > 0u);

/// Require a positive WORKGROUP_SIZE, in either configuration mode.
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// A reachable call rejects missing or zero configuration at pipeline creation,
/// even when the entry point does not use WORKGROUP_SIZE in its attributes.
public fn require_workgroup_config() {
    _ = valid_workgroup;
}

/// Require dimensional configuration: WORKGROUP_SIZE_X must be positive.
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Call in any function that needs X/Y/Z metadata, including internal helpers.
/// A reachable call rejects scalar-only configuration at pipeline creation.
public fn require_dimensional_config() {
    _ = valid_dimensions;
}

/// Require a positive power-of-two WORKGROUP_SIZE, in either configuration mode.
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// A reachable call rejects an incompatible total at pipeline creation.
public fn require_power_of_two_workgroup() {
    _ = valid_power_of_two_workgroup;
}

/// Require a supplied, positive SUBGROUP_SIZE at pipeline creation.
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Available only with the WESL subgroups feature.
/// Hardware support, size control, power-of-two and divisibility requirements
/// remain the consumer's responsibility.
@if(subgroups)
public fn require_subgroup_config() {
    _ = valid_subgroup;
}
