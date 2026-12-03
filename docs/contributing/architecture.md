# Nibe architecture

[Contributor guide](index.md)

Nibe separates shader authoring from shader consumption. Contributors write
MiniJinja templates; the Rust CLI generates concrete WESL modules. Applications
import those modules without depending on the CLI, its template engine, or its
GPU test runner.

## Source and generated library

The four main paths are:

- `src/shaders/`: library templates, shader test templates, and shared includes.
- `src/types.toml`: the scalar and vector type registry.
- `shaders/`: generated, committed library modules.
- `src/`: the Rust CLI and supporting tooling.

`wesl.toml` names `shaders/` as the WESL root. Specialization happens offline
by type; workgroup sizes are supplied at pipeline creation through the shared
`nibe_gpu::workgroup` module. See [writing templates](writing_shaders.md) for
module organization and helpers, and [workgroup integration](../workgroup.md)
for the pipeline contract.

The registry holds reusable facts about types. Each template selects the types
its operation supports. This keeps operation-specific rules next to the
algorithm while allowing literal formatting and type queries to share one
validated source of truth.

## CLI and generation

[`src/main.rs`](../../src/main.rs) dispatches the commands defined in
[`src/cli.rs`](../../src/cli.rs). Repository discovery is handled by
[`src/repository.rs`](../../src/repository.rs). Commands find the repository
from the current directory and its ancestors, and return nonzero on failure.

[`src/generate.rs`](../../src/generate.rs) discovers and renders templates.
[`src/types.rs`](../../src/types.rs) loads and validates the registry;
[`src/query.rs`](../../src/query.rs) and
[`src/literal.rs`](../../src/literal.rs) provide template helpers. MiniJinja
runs with strict undefined-variable handling. Each rendered module is then
formatted by wgslfmt, the formatter from wgsl-analyzer, pinned to one commit as
a git dependency. All commands render through this one path, so `generate`,
`check`, `doc`, `test`, and `emit-wgsl` all see the same formatted WESL.

The generator owns the entire output tree. It renders a complete temporary
tree, then updates changed files and removes obsolete ones. Output uses UTF-8
with LF endings and a generated-source header, without timestamps or
machine-specific paths.

Render errors leave existing output untouched; unchanged files retain their
modification times. The final update is not transactional against I/O failures
or concurrent generators. Template and output trees cannot contain symlinks.

## Library documentation

`nibe doc` renders the current library templates and parses the WESL to
extract public constants, struct declarations, and function signatures. It
combines source `///` and `//!` comments with family/type metadata emitted by
the `variant()` template helper, then writes a deterministic Markdown reference
under `docs/lib/`. Each module lists its constants, then its structs, then its
functions. Common paragraphs appear once per family; type-specific paragraphs
remain with their variants.
See [documenting function families](writing_shaders.md#group-variants)
and [documenting structs](writing_shaders.md#document-fields) for authoring
guidance. `book.toml` and `docs/SUMMARY.md` configure mdBook rendering into
`target/book/`. The assets in `docs/assets/` add progressive type
tabs without changing the Markdown output. When changing these assets, check
keyboard navigation, fragment links, and copy controls in a browser. All
variants should remain visible without JavaScript and when printing.

## Validation and GPU execution

[`src/check.rs`](../../src/check.rs) compares generated output with the
committed library and validates consumer fixtures and shader tests without a
GPU. It also links each library module and uses Naga's analysis to confirm
that every public function's `@scratch` tag lists exactly the shared scratch
banks it reaches. [`src/scratch.rs`](../../src/scratch.rs) holds those
banks and the `scratch(...)` template helper. [`src/shader.rs`](../../src/shader.rs)
provides shared WESL linking and Naga validation. Fixtures under `tests/shaders/` exercise entry points,
resource bindings, and consumer imports.

The Rust API in [`src/test/mod.rs`](../../src/test/mod.rs) owns test compilation,
expectation parsing, GPU execution, and structured reports. Its implementation
is split across `compile.rs`, `expectation.rs`, `gpu.rs`, and `report.rs` in
that directory. Tests accept no argument, a lane index, or a builtin input
struct; the harness receives contexts directly as entry-point parameters
and passes them unchanged to tests. Subgroup validation
and device requirements are explicit compile options. Repository checks compile
both subgroup modes, and GPU runs report unsupported subgroup coverage as skipped.
It remains a module in the binary target.

[`src/test_command.rs`](../../src/test_command.rs) is the API's repository-specific
client: it renders Nibe's templates, supplies test configurations, and formats
terminal output. [`tests/test_api.rs`](../../tests/test_api.rs) contains Rust
client examples. For shader authors, [writing tests](testing.md) describes the
supported test format and execution behavior.

[CI](../../.github/workflows/ci.yml) runs formatting, Clippy, Rust tests,
`nibe check`, and `nibe test`. The GPU Rust tests and the shader suite run
on Mesa's lavapipe, a software Vulkan driver that executes on the CPU, selected
with `WGPU_BACKEND=vulkan`. Passing CI establishes correctness on that one
adapter only, not on GPU hardware or other backends.

Branch pushes and pull requests run each workflow only when files it depends
on change; each workflow lists those paths in its `on:` section. Pushing a
release tag such as `v1.0.0` runs every check regardless of what changed.

### Checking with Tint

Naga, which `nibe check` and `nibe test` use, accepts some shaders that
Tint, the WGSL compiler in Chrome and Dawn, rejects. The main case is a barrier
that not every invocation reaches. A second workflow,
[Tint](../../.github/workflows/tint.yml), compiles every
shader with Tint to catch these. It only compiles; it does not run shaders.

- `nibe emit-wgsl <dir>` ([`src/emit.rs`](../../src/emit.rs)) writes linked
  WGSL for every library module, consumer fixture, and shader test. It writes
  each once without the `subgroups` feature, under `plain/`, and once with it,
  under `subgroups/`. Test modules are written for one workgroup size.
- [`tools/tint-check/check.py`](../../tools/tint-check/check.py) compiles each
  file in headless Chrome, using a software adapter, so no GPU is needed. It
  adds the `enable subgroups;` directive to files under `subgroups/`, which
  Tint requires and Naga does not yet accept.

To run it locally, with Python 3.8 or later and Chrome or Chromium installed:

```sh
cargo run --locked -- emit-wgsl target/wgsl
python3 tools/tint-check/check.py target/wgsl
```

Use a new or empty output directory, since leftover files are checked too. Set
`CHROME` to choose the browser executable. The exit status is `0` when every
file compiles, `1` when a shader has an error, and `2` when the check could not
run or cannot be trusted, such as when Chrome or its adapter is missing. A
status of `2` in CI points at the runner, not the shaders.

Library modules have no entry points, so the fixtures and tests are what expose
uniformity errors. Add a fixture under `tests/shaders/` for any pattern that
only Tint can reject.

#### Checking with a local Tint build

`nibe check --tint` ([`src/tint.rs`](../../src/tint.rs)) runs the same
check without Chrome, using a `tint` executable built from
[Dawn](https://dawn.googlesource.com/dawn). It first confirms that the
executable compiles a valid shader and rejects a barrier that only some
invocations reach, and stops if either fails. After the usual `nibe check`, it
exports the WGSL to a temporary directory, adds `enable subgroups;` to the
`subgroups/` files, and compiles each file with `tint --format wgsl`. A Tint
that hangs also hangs the check; there is no timeout.

To build `tint` with CMake, Ninja, Python 3, Go, and a C++20 compiler:

```sh
git clone --depth 1 https://dawn.googlesource.com/dawn
cmake -S dawn -B dawn/out/Release -GNinja -DCMAKE_BUILD_TYPE=Release \
  -DDAWN_FETCH_DEPENDENCIES=ON -DDAWN_BUILD_SAMPLES=OFF -DTINT_BUILD_TESTS=OFF
ninja -C dawn/out/Release tint
```

Then put `dawn/out/Release/tint` on `PATH` and run `nibe check --tint`, or
pass its location with `nibe check --tint <PATH>`. Tint's WGSL support changes
with each Dawn commit, so a local build can disagree with the Chrome release
that CI uses. CI keeps the Chrome-based check above.

## Shader primitives and host coordination

The library exposes reusable operations without fixing an application's
bindings or host GPU API. Invocation-local functions and workgroup collectives
can be composed within a shader. Device-wide algorithms may also need multiple
kernels, temporary buffers, and host scheduling.

Keep that orchestration separate from the portable shader modules. A Rust/wgpu
application and a JavaScript/WebGPU application should be able to coordinate
the same kernels. The [contract guide](contracts.md) explains how to document
execution scope, resources, and synchronization across this boundary.

## Distribution boundary

[`src/package.rs`](../../src/package.rs) builds the `nibe_gpu` WESL package for
each package manager. Both commands first run `nibe check`, then package the
committed `shaders/` tree under `target/nibe-package/`. Neither publishes;
each ends by printing the exact `cargo publish` or `npm publish` command to
run next.
The packages contain only the shaders, so downstream applications need
neither the CLI nor the template engine. Both take their version from
`Cargo.toml` and ship `LICENSE-MIT`, `LICENSE-APACHE`, and the README in
[`src/package/README.md`](../../src/package/README.md). Third-party notices
stay in the module sources, which both packages ship unchanged. The manifests,
the npm `wesl.toml`, and the crate's `src/lib.rs` are rendered from the
MiniJinja templates beside that README; `metadata.j2` holds the description,
license, repository, and homepage both manifests share.

- `nibe package cargo` stages a crate named `nibe_gpu` in
  `target/nibe-package/cargo/` and runs `cargo package`, which also builds it.
  The Rust `wesl` crate does not read dependencies from `wesl.toml`; it links
  only packages registered in code. So the crate's generated `src/lib.rs`
  exposes `nibe_gpu::nibe_gpu::PACKAGE`, a `wesl::package::StaticPackage` whose
  modules read the staged `.wesl` files with `include_str!`. That path matches
  what `wesl`'s package generator emits for dependencies, so another WESL
  crate can depend on Nibe. The crate depends only on `wesl` and has no build
  script.
- `nibe package npm` stages `target/nibe-package/npm/`, runs
  `wesl-packager --multiBundle` through `npx`, and archives the result with
  `npm pack` into `target/nibe-package/`. It needs Node.js 20 or later and
  network access. Each module becomes its own bundle, exported as
  `nibe_gpu/<module path>`. In single-bundle mode, `wesl-packager` 0.7.30 fails on
  the whole library (about 1.4 MB) because its formatter, Biome, ignores the
  output file; smaller subsets bundle fine. `package.json` declares its `./*` export
  before the packager runs, so bundles that import other Nibe modules import
  those modules' bundles. wesl-js 0.7.31 cannot parse `public` or `private`
  and treats every declaration as public, so the staged copy drops those
  keywords from declarations and imports. Comment lines are left unchanged.

Neither package is tested automatically in a clean consumer project. See the
[roadmap](../dev/roadmap.md) for outstanding distribution work.
