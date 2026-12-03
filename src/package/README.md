# Nibe

A general-purpose GPU compute shader library built with [WESL](https://wesl-lang.dev/).
Nibe provides reusable algorithms, data structures and computational primitives
that you import into your own WESL shaders as `nibe_gpu::...`.

```wesl
import nibe_gpu::math::interpolation::smootherstep_f32;
```

See [the Nibe book](https://phayes.github.io/nibe/) for tutorials and
[the library reference](https://phayes.github.io/nibe/lib/) for every module.

## Rust

Add `nibe_gpu` and `wesl` to your dependencies (or build dependencies, when you
link shaders in `build.rs`), then add Nibe to the compiler's packages:

```rust,no_run
let mut compiler = wesl::Compiler::default();
compiler.options.dependencies.push(&nibe_gpu::nibe_gpu::PACKAGE);
let wgsl = compiler.compile("src/shaders/main.wesl").unwrap().to_string();
```

## JavaScript

Install `nibe_gpu` next to the [`wesl`](https://www.npmjs.com/package/wesl)
tooling. A bundler using `wesl-plugin` finds the Nibe modules your shaders
import. Each module is published as its own bundle, `nibe_gpu/<module path>`, such
as `nibe_gpu/math/interpolation`.

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT) at your option. Some modules port third-party code;
their notices are in the module sources.
