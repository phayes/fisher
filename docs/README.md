# Nibe documentation

Nibe is a portable WESL library of reusable shader functions, with Rust tools
for generating, validating, testing, and documenting the library.

## Using Nibe

- [Getting started](getting-started.md): a short tutorial, from first shaders
  to workgroup configuration and subgroups.
- [Library reference](lib/README.md): function signatures, supported types,
  numerical behavior, and execution requirements.
- [Compute configuration](compute_config.md): shared workgroup and subgroup
  settings, pipeline requirements, and host integration examples.

## Known issues

[Known issues](known_issues.md) lists platform behavior, such as compiler
defects, that can make a function miss its documented contract, with the
functions each issue affects.

## Contributing

Start with the [contributor guide](contributing/index.md) for the development
workflow. The detailed guides cover [shader templates](contributing/writing_shaders.md),
[contracts](contributing/contracts.md), [style](contributing/style_guide.md),
[tests](contributing/testing.md), and
the [tooling architecture](contributing/architecture.md).

## Development plans

The [roadmap](dev/roadmap.md) tracks planned work. The
[design review](dev/nibe-review.md) provides background on design decisions
and recommendations; consult the current guides and reference for implemented
behavior.
