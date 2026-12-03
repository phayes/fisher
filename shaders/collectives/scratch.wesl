// Generated from src/shaders/collectives/scratch.wesl.j2. Do not edit.
//! Workgroup scratch memory private to Nibe's collective implementations.
//!
//! Each size class has two independent banks, a and b: `scratch_1a` and `scratch_1b`
//! hold one 32-bit word per invocation, `scratch_2a` and `scratch_2b` hold two, and
//! `scratch_4a` and `scratch_4b` hold four. Every array has `WORKGROUP_SIZE` elements.
//! Three-word values use the four-word class because `vec3<u32>` has a 16-byte
//! array stride.
//!
//! Application code must use its own workgroup storage.
//!
//! Each retained bank costs `4 * words * WORKGROUP_SIZE` bytes. An entry point pays
//! only for banks it statically uses, regardless of the number of functions or
//! value types sharing them. Two live banks of the same class cost two arrays.

import nibe_gpu::workgroup::WORKGROUP_SIZE;

/// Bank a: 1 32-bit word per invocation, `4 * WORKGROUP_SIZE` bytes.
public var<workgroup> scratch_1a: array<u32, WORKGROUP_SIZE>;

/// Bank b: 1 32-bit word per invocation, `4 * WORKGROUP_SIZE` bytes.
public var<workgroup> scratch_1b: array<u32, WORKGROUP_SIZE>;

/// Bank a: 2 32-bit words per invocation, `8 * WORKGROUP_SIZE` bytes.
public var<workgroup> scratch_2a: array<vec2<u32>, WORKGROUP_SIZE>;

/// Bank b: 2 32-bit words per invocation, `8 * WORKGROUP_SIZE` bytes.
public var<workgroup> scratch_2b: array<vec2<u32>, WORKGROUP_SIZE>;

/// Bank a: 4 32-bit words per invocation, `16 * WORKGROUP_SIZE` bytes.
public var<workgroup> scratch_4a: array<vec4<u32>, WORKGROUP_SIZE>;

/// Bank b: 4 32-bit words per invocation, `16 * WORKGROUP_SIZE` bytes.
public var<workgroup> scratch_4b: array<vec4<u32>, WORKGROUP_SIZE>;
