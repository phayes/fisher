// Generated from src/shaders/scratch.wesl.j2. Do not edit.
//! Workgroup scratch memory shared by Fisher's workgroup collectives.
//!
//! Collectives such as reductions need a little workgroup memory to exchange
//! values between invocations. Instead of each function declaring its own
//! array, every Fisher collective borrows one of these shared arrays. A shader
//! pays only for the arrays its entry point actually uses, however many
//! collectives or value types it calls.
//!
//! Each array is a size class measured in 32-bit words per invocation:
//! scratch_1 holds one word, scratch_2 two, and scratch_4 four. Every array has
//! WORKGROUP_SIZE elements. A per-invocation stage writes element ctx.index;
//! a subgroup stage elects one writer per ctx.subgroup_id and uses only the
//! num_subgroups-element prefix. Each algorithm documents its layout and
//! synchronizes changes between stages. Values of other 32-bit types use bitcast,
//! which preserves their bits exactly. There is no three-word class; three-word
//! values use scratch_4.
//!
//! Using an array costs 4 * words * WORKGROUP_SIZE bytes of workgroup memory.
//! An entry point that uses both scratch_1 and scratch_2 pays for both.
//!
//! These arrays are for Fisher collectives. Application code that writes to
//! them can corrupt a collective running in the same workgroup. Every Fisher
//! function that uses scratch names its class, ends with a workgroup barrier,
//! and retains no live state across calls, so collectives can be called
//! one after another.

import fisher::compute_config::WORKGROUP_SIZE;

/// One 32-bit word per invocation: 4 * WORKGROUP_SIZE bytes.
public var<workgroup> scratch_1: array<u32, WORKGROUP_SIZE>;

/// Two 32-bit words per invocation: 8 * WORKGROUP_SIZE bytes.
public var<workgroup> scratch_2: array<vec2<u32>, WORKGROUP_SIZE>;

/// Four 32-bit words per invocation: 16 * WORKGROUP_SIZE bytes.
public var<workgroup> scratch_4: array<vec4<u32>, WORKGROUP_SIZE>;
