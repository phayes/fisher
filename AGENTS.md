# Agent instructions

Before working in this repository, read [the contributor guide](docs/contributing/index.md)
and follow its workflow. Start with its [principles](docs/contributing/principles.md),
then read the linked guides relevant to your task:

- [Architecture](docs/contributing/architecture.md) for CLI and tooling changes.
- [Templates](docs/contributing/templates.md), [contracts](docs/contributing/contracts.md),
  the [style guide](docs/contributing/style_guide.md), and
  [testing](docs/contributing/testing.md) for shader changes.
- [Compute configuration](docs/compute_config.md) for workgroup or subgroup changes.

Edit shader sources in `src/shaders/`, never generated `shaders/` files directly.
Regenerate and include the corresponding output when templates change. Run the
checks required by the contributor guide and report any checks that could not run.

Consult [the roadmap](docs/dev/roadmap.md) when planning work; it describes planned
features, not necessarily current behavior.

## Make each test able to fail

A test is only useful if a bug in the code under test would make it fail.
Avoid tests that pass by construction:

- Don't compare a function with the call it delegates to. For example,
  `approx_eq_abs_f32(a, b, tol)` is defined as `approx_eq_f32(a, b, tol, 0.0)`,
  so asserting that the two are equal runs the same code on both sides. Check
  each function against literal values or an independent closed form instead.
- Don't assert facts that WGSL or the GPU already guarantee, such as
  `lane < WORKGROUP_SIZE` or `subgroup_id < num_subgroups`. They hold whether
  or not the library is correct.
- Don't derive the expected value from the result being checked, and don't
  build inputs that leave the asserted property unchanged whatever the code
  does. In Rust tests, for example, comparing a copied field to its source is
  tautological when both hold the same default value.

If you find such a test, replace it with one that checks real behavior, or
remove it when other tests already cover that behavior.
