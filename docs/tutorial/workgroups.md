# Workgroup configuration

Many Nibe functions need to know about the workgroup they run in. Some need
the workgroup size, for example to size a shared array. Others need to know
which lane is calling them.

The `nibe::compute_config` module helps organize this information in two parts:

- `WORKGROUP_SIZE` is the number of lanes in each workgroup. The host sets it
  when it creates the pipeline, so it can pick the best size for the device.
  Your shader and Nibe's functions all use this one value.
- `WorkgroupContext` describes the current lane, such as its position in the
  workgroup, `ctx.index`. Declare it as a parameter of your entry point, then
  pass it to the Nibe functions that need it.

## Work together in a workgroup

Some Nibe functions are *collectives*. Every lane in the workgroup calls the
function together, and they combine their values. Collectives take the
`WorkgroupContext`. Pass it through unchanged.

This shader sums each block of `WORKGROUP_SIZE` values:

```wesl
public import nibe::compute_config::WORKGROUP_SIZE;
import nibe::compute_config::WorkgroupContext;
import nibe::math::reduction::workgroup::reduce_sum_f32;

@group(0) @binding(0) var<storage, read> values: array<f32>;
@group(0) @binding(1) var<storage, read_write> block_sums: array<f32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext, @builtin(workgroup_id) group: vec3u) {
    let i = group.x * WORKGROUP_SIZE + ctx.index;

    // Lanes past the end add zero instead of returning early.
    var value = 0.0;
    if i < arrayLength(&values) {
        value = values[i];
    }

    let sum = reduce_sum_f32(value, ctx);
    if ctx.index == 0u {
        block_sums[group.x] = sum;
    }
}
```

- `ctx.index` runs from 0 to `WORKGROUP_SIZE - 1`.
- Every lane receives the same `sum`, so one lane writes it.
- Use `public import` for `WORKGROUP_SIZE` in the file with the entry point.
  This lets the host set it.

### Every lane must participate

Every lane must reach each collective call. Don't return early before it, and
don't call it inside a branch that only some lanes take.

Lanes past the end of the buffer must still take part. Pass a value that
leaves the result unchanged, such as zero for a sum.

## Set the size from the host

The host sets `WORKGROUP_SIZE` as a pipeline constant when it creates the
pipeline. Use the same size to work out the dispatch:

- Dispatch `ceil(value_count / WORKGROUP_SIZE)` workgroups.
- Give `block_sums` one element per workgroup.

For example, 1,000 values with a size of 128 need 8 workgroups and 8 sums.

The host must always set it. It has no usable default.

### Rust with wgpu

The Rust `wesl` linker renames imported constants. Ask its mangler for the
linked name:

```rust
use wesl::{Mangler, mangler::EscapeMangler};

const WORKGROUP_SIZE: u32 = 128;

let config_module = "nibe::compute_config".parse()?;
let name = EscapeMangler.mangle(&config_module, "WORKGROUP_SIZE");

let pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
    label: None,
    layout: None,
    module: &module, // the linked shader
    entry_point: Some("main"),
    compilation_options: wgpu::PipelineCompilationOptions {
        constants: &[(name.as_str(), f64::from(WORKGROUP_SIZE))],
        ..Default::default()
    },
    cache: None,
});

// Later, in a compute pass:
pass.dispatch_workgroups(value_count.div_ceil(WORKGROUP_SIZE), 1, 1);
```

### TypeScript with WebGPU

The `wesl` npm linker keeps the name `WORKGROUP_SIZE` by default:

```ts
import { createShaderModule } from "wesl";

const WORKGROUP_SIZE = 128;

const module = createShaderModule(linked, device); // `linked` is from `link()`
const pipeline = device.createComputePipeline({
  layout: "auto",
  compute: { module, entryPoint: "main", constants: { WORKGROUP_SIZE } },
});

// Later, in a compute pass:
pass.dispatchWorkgroups(Math.ceil(valueCount / WORKGROUP_SIZE));
```

The [compute configuration](../compute_config.md) guide has a complete Rust
host example. It also covers two- and three-dimensional workgroups.
