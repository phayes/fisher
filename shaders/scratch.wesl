// Generated from src/shaders/scratch.wesl.j2. Do not edit.
//! Workgroup scratch memory private to Taadle's collective implementations.
//!
//! Each size class has two independent banks, a and b: `scratch_1a` and `scratch_1b`
//! hold one 32-bit word per invocation, `scratch_2a` and `scratch_2b` hold two, and
//! `scratch_4a` and `scratch_4b` hold four. Every array has `WORKGROUP_SIZE` elements.
//! Three-word values use the four-word class because `vec3<u32>` has a 16-byte
//! array stride. Store other 32-bit types with `bitcast` to preserve their bits.
//!
//! Implementations choose banks internally according to simultaneously live state
//! in their call graph. Leaf collectives use a; a parent retaining state while
//! calling an a-bank collective uses b. Helpers intentionally operating on their
//! parent's state share its bank. Sequential calls can reuse a bank after its
//! final read and workgroup barrier; call depth alone does not require a new bank.
//! A function must not retain state in any bank an independent callee uses,
//! including transitively. Barriers do not preserve overwritten contents.
//!
//! Every scratch owner initializes the elements it reads, documents its layout,
//! synchronizes cross-invocation accesses, and ends every scratch-using path with
//! a workgroup barrier after the last read. Helpers sharing the owner's state may
//! rely on its barriers. A per-invocation stage uses `ctx.index`;
//! a subgroup stage elects one writer per `ctx.subgroup_id` and reads only the
//! `num_subgroups`-element prefix. Public functions declare exact banks with
//! `@scratch`, including those used by callees. Validation checks these declarations,
//! not ownership lifetimes. Application code must use its own workgroup storage.
//!
//! Each retained bank costs `4 * words * WORKGROUP_SIZE` bytes. An entry point pays
//! only for banks it statically uses, regardless of the number of functions or
//! value types sharing them. Two live banks of the same class cost two arrays.

import taadle::compute_config::WORKGROUP_SIZE;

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
