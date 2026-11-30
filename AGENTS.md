# Agent instructions

Before working in this repository, read [the contributor guide](docs/contributing/index.md)
and follow its workflow. Read the linked guides relevant to your task:

- [Architecture](docs/contributing/architecture.md) for CLI and tooling changes.
- [Templates](docs/contributing/templates.md), [contracts](docs/contributing/contracts.md),
  and [testing](docs/contributing/testing.md) for shader changes.
- [Compute configuration](docs/compute_config.md) for workgroup or subgroup changes.

Edit shader sources in `src/shaders/`, never generated `shaders/` files directly.
Regenerate and include the corresponding output when templates change. Run the
checks required by the contributor guide and report any checks that could not run.

Consult [the roadmap](docs/dev/roadmap.md) when planning work; it describes planned
features, not necessarily current behavior.
