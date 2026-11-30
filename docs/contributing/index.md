# Contributing to Fisher

Fisher is a portable WESL library of reusable shader functions. A contribution
should give callers a useful operation, a clear account of when it is safe to
use, and tests that exercise its promises. The library is independent of any
engine or host GPU API.

Start with the [principles](principles.md): ten short rules that the rest of
the guide elaborates.

This guide covers the development workflow. For details, read:

- [Writing shader templates](templates.md) for module organization, type
  specialization, and template helpers.
- [Writing shader contracts](contracts.md) for execution, resources, and
  numerical correctness.
- [Writing tests](testing.md) for shader tests, expectations, and GPU execution.
- [Architecture](architecture.md) for the generator, validator, and Rust test
  runner.
- [Compute configuration](../compute_config.md) for shared workgroup and
  subgroup settings and host integration examples.

## Work from the source templates

Author shaders in `src/shaders/`. Each library template ends in `.wesl.j2`;
its generated WESL is committed under `shaders/`. Even a module that needs no
substitutions belongs in a template. Never edit generated files directly.

For example, `src/shaders/math/integer/division.wesl.j2` produces
`shaders/math/integer/division.wesl`. Its functions are imported as
`fisher::math::integer::division::div_ceil_u32`, with other suffixes for other types.
The module also contains floor and Euclidean division. Tests live beside the
template in family-specific files such as `div_ceil.test.wesl.j2` and are excluded
from the generated library.

Use Rust and Cargo to build the tooling. Run commands from the repository root
or a directory beneath it; Fisher discovers the root automatically. Dependencies
are pinned in `Cargo.lock`, and generation does not require Python.

```sh
cargo run --locked -- generate
cargo run --locked -- check
cargo run --locked -- doc
cargo run --locked -- test
```

`generate` updates the committed shaders. `check` rejects stale output and
compiles shader tests and consumer fixtures without a GPU. `doc` renders the
current library templates into the Markdown reference under
`docs/lib/`. Regenerate that reference when public contracts or variants change.
`test` executes the shader tests and requires a GPU. It renders the current templates itself, so
it can run before generation. See [writing tests](testing.md) for interpreting
results, including a run where no GPU is available.

## Add or change a function

Start by deciding what the function promises. Identify its supported types,
input domain, result, execution scope, and any resources it uses. Write those
promises as public documentation alongside the implementation, following the
[contract guide](contracts.md).

Choose a domain/topic/module path, or domain/module for fundamental operations
that belong directly under a domain. Group related operations by purpose,
without requiring direct dependencies or shared tests. Specialize only for types
where the operation makes sense. Keep shared type facts in `src/types.toml`;
keep decisions about which types an operation supports in its template. The
[template guide](templates.md) explains the naming rules and available helpers.

Add tests that call every specialization you introduce. Cover ordinary use and
the boundaries of the documented contract, including integer overflow or
collective participation where relevant. An unused import is not enough:
linking can remove unused code before validation. Use consumer fixtures under
`tests/shaders/` when you need resource bindings or an entry point that the
shader test format cannot express. See [writing tests](testing.md) for the
supported test forms.

Regenerate, inspect the WESL diff, and check that the public comments still
make sense after substitution. Commit the templates, tests, and generated
library together.

## Compose algorithms that use scratch

Shared scratch is internal to Fisher. Leaf collectives use bank a; a parent
that needs its own state to survive those calls uses bank b. Assign banks by
simultaneous lifetimes, including transitive callees, rather than call depth.
We currently provide two banks per size class and can add c and further banks
when needed. Follow [internal bank ownership](contracts.md#internal-bank-ownership-and-nested-calls),
including exact `@scratch` declarations and tests that verify parent state
survives nested calls. Public callers do not select banks.

## Check your change

Before submitting code changes, run the same checks as CI:

```sh
cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
cargo run --locked -- check
cargo run --locked -- test
```

`cargo test` and `fisher test` both need a GPU adapter. CI runs them on Mesa's
lavapipe software Vulkan driver; on Linux, install `mesa-vulkan-drivers` and
set `WGPU_BACKEND=vulkan` to reproduce that run. Compilation checks do not
replace GPU correctness tests. Report which checks ran
and any that could not run. If a correct test fails because of a platform
defect, keep it and [record the known issue](contracts.md#record-known-issues-in-two-places)
on the function and on the [known issues](../known_issues.md) page. When making portability claims, identify the
adapters and backends actually tested.

Keep documentation about the current behavior. Fisher is in greenfield
development: update examples and contracts when behavior changes instead of
adding migration notes. Planned work belongs in the [roadmap](../dev/roadmap.md).

## Reuse code with its provenance intact

Original Fisher code, templates, and generated shaders use `MIT OR Apache-2.0`.
Before porting an implementation, check its license and any upstream notices,
confirm that its terms permit the contribution, and preserve required
attribution. A compatible algorithm still needs a general API: remove
application-specific bindings, ownership rules, and assumptions, then document
and test the resulting contract.
