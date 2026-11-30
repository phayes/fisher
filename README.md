<p align="center">
  <img src="misc/logo_256.png" alt="Fisher logo" width="256" height="256">
</p>

# Fisher

Fisher is an experiment in creating a WESL basic toolkit / library

```sh
cargo run --locked -- generate
cargo run --locked -- check
cargo run --locked -- doc
cargo run --locked -- test   # needs a GPU
cargo test
```

See the [compute configuration guide](docs/compute_config.md) for shared workgroup and subgroup configuration.
See the [contributor guide](docs/contributing/index.md) for the development workflow and shader standards.
See [writing tests](docs/contributing/testing.md) for `fisher test`, `@expects`, and workgroup tests.

See the [generated library reference](docs/lib/README.md) for function contracts and signatures.

Build the full documentation book from the repository root:

```sh
cargo install mdbook --version 0.5.4 --locked # once
cargo run --locked -- doc
mdbook build --open
```

The rendered book is written to `target/book/` and is not committed. Type tabs
support mouse and keyboard navigation; links to individual variants reveal
the matching tab. Without JavaScript, and when printing, all variants remain
visible. Use `mdbook serve --open` for a local preview with automatic rebuilds.
