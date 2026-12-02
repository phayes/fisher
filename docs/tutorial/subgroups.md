# Subgroups

GPUs run the lanes of a workgroup in smaller groups, called
*subgroups*. Lanes in a subgroup can share values directly, without going
through workgroup memory. Many devices let shaders use this.

You don't change your shader to use subgroups. Keep taking a
`WorkgroupContext` and passing `ctx` to Nibe's collectives. When the host turns
subgroups on, those collectives switch to subgroup operations and usually run
faster.

## Turn subgroups on

Nibe marks its subgroup code with WESL conditional compilation, using
`@if(subgroups)`. To use it:

1. Set the WESL feature flag `subgroups` to true in your linker.
2. Enable the device's subgroups feature.

The flag picks code at link time. It does not check the hardware. Only turn it
on when the device supports subgroups, and link without it otherwise.

### Rust with wgpu

```rust
use anyhow::ensure;

// Link with the `subgroups` flag. `resolver` finds your shaders and Nibe's.
let mut options = wesl::CompileOptions::default();
options.features.set("subgroups", true);
let compiler = wesl::Compiler::new_with_resolver(options, resolver);
let linked = compiler.compile_module(&"package::main".parse()?)
    .map_err(|error| anyhow::anyhow!("{error}"))?;

// Request the device feature.
ensure!(adapter.features().contains(wgpu::Features::SUBGROUP),
    "adapter does not support subgroups");
let (device, queue) = adapter.request_device(&wgpu::DeviceDescriptor {
    required_features: wgpu::Features::SUBGROUP,
    ..Default::default()
}).await?;
```

### TypeScript with WebGPU

```ts
import { link } from "wesl";

// Check for support in the device and in WGSL.
if (!adapter.features.has("subgroups")
    || !navigator.gpu.wgslLanguageFeatures.has("subgroup_id")) {
  throw new Error("subgroups are not supported");
}
const device = await adapter.requestDevice({ requiredFeatures: ["subgroups"] });

// Link with the `subgroups` flag.
const linked = await link({ weslSrc, libs, conditions: { subgroups: true } });

// Browsers need the `enable` directive at the top of the shader.
const module = device.createShaderModule({
  code: "enable subgroups;\n" + linked.dest,
});
```

## Subgroup context

With `subgroups` on, `WorkgroupContext` gains three fields:

- `subgroup_id`: which subgroup this lane is in.
- `num_subgroups`: how many subgroups the workgroup has.
- `subgroup_size`: the lanes per subgroup. The hardware picks it. It is a
  power of two from 4 to 128.

Collectives use these to combine values within each subgroup first. You don't
set any of them.

## Limits

- When using subgroups, use a one-dimensional workgroup. Multi-dimensional
  workgroups are not supported with subgroups.
- Floating-point sums may add values in a different order in each mode, so
  `f32` results can differ between modes.
- wgpu 30's shader compiler, Naga, rejects `enable subgroups;`, so only the
  browser example adds it. See [gfx-rs/wgpu#8202](https://github.com/gfx-rs/wgpu/issues/8202).

The [compute configuration](../compute_config.md#workgroupcontext-and-subgroups)
guide has the full details.
