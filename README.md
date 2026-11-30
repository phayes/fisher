# Fisher

Fisher is an experiment in creating a WESL basic toolkit / library

```sh
cargo run --locked -- generate
cargo run --locked -- check
cargo run --locked -- test   # needs a GPU
cargo test
```

See the [compute configuration guide](docs/compute_config.md) for shared workgroup and subgroup configuration.
See [writing tests](docs/testing.md) for `fisher test`, `@expects`, and workgroup tests.
