# Shared compute configuration

`compute_config` is a minimal, dependency-free WESL module providing a shared pipeline configuration and runtime invocation contract for portable compute libraries. Independent libraries can use the same workgroup and subgroup configuration without depending on the application's package name or entry point.

`compute_config` gives an entry point and its libraries a shared workgroup and
subgroup context. The application sets workgroup sizes at pipeline creation;
libraries use them to size scratch memory and declare algorithm requirements.
`WorkgroupContext` carries actual invocation and subgroup IDs from the entry
point to library functions.

Import it from `fisher::compute_config`. We expect to extract it into a small,
dependency-free package that independent compute libraries can share. All
configuration imports must resolve to the same module instance.

## Shader Authors

Connect your entry point’s workgroup dimensions to the shared configuration and
expose the values the host can set. This keeps your shader and its libraries
using the same sizes as the host tunes each pipeline.

Choose one mode per pipeline. Changing its values requires a new pipeline.

For a one-dimensional workgroup, use `WORKGROUP_SIZE`:

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main() {
    // Call your compute routines here.
}
```

### Explicit dimensions

For a workgroup with a shape, use the three dimensions:

```wesl
public import fisher::compute_config::{
    WORKGROUP_SIZE_X,
    WORKGROUP_SIZE_Y,
    WORKGROUP_SIZE_Z
};

@compute @workgroup_size(
    WORKGROUP_SIZE_X,
    WORKGROUP_SIZE_Y,
    WORKGROUP_SIZE_Z
)
fn main() {
    // Call your compute routines here.
}
```

In **dimensional mode**, supply X and optionally Y/Z, which default to one.
For example, X = 16 and Y = 8 gives 128 invocations. Leave `WORKGROUP_SIZE` unset
so it derives the total as X × Y × Z.

## Library Authors

Use the shared values for scratch memory and algorithm sizing, and declare
requirements with the validation helpers. Your library can then adapt to the
application’s configuration and reject incompatible settings at pipeline creation.

A library that only needs the total can work with either mode:

```wesl
import fisher::compute_config::WORKGROUP_SIZE;

var<workgroup> scratch: array<f32, WORKGROUP_SIZE>;
```

Fisher's own collectives do not declare arrays like this. They share the
one-, two-, and four-word size classes in `fisher::scratch`, each sized by
`WORKGROUP_SIZE`, with independent **A**/**B** banks. An entry point pays for each
bank it uses once, however many Fisher collectives it calls. See
[synchronization and scratch reuse](contributing/collectives.md#synchronize-access-and-reuse)
for the rules every scratch user follows.

Libraries that need X/Y/Z should call `require_dimensional_config()`.
Expose host-configurable values through `public import` in the entry point;
libraries use ordinary imports.

### Declare what an algorithm requires

The module provides three helpers:

- `require_workgroup_config()`: positive total, in either mode.
- `require_dimensional_config()`: positive X, rejecting scalar-only configuration.
- `require_power_of_two_workgroup()`: positive, power-of-two total.

Call helpers wherever their guarantees are needed:

```wesl
import fisher::compute_config::{
    require_dimensional_config,
    require_power_of_two_workgroup
};

public fn process_tile() {
    require_dimensional_config();
    require_power_of_two_workgroup();
    // Process the tile.
}
```

A statically reachable call makes its requirement apply at pipeline creation,
even inside a runtime branch. Unused helpers impose no requirements. Repeated
and nested calls are safe.

Valid checks have no observable runtime effect and are expected to be optimized
away. Zero runtime instructions has not been verified across GPU backends.

## WorkgroupContext and subgroups

Use `WorkgroupContext` as a compute entry-point parameter and pass it unchanged
to Fisher's workgroup collectives. The implementation supplies its builtin
members; the application does not construct subgroup IDs or counts.

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::math::reduction::workgroup::reduce_sum_u32;

@group(0) @binding(0) var<storage, read_write> output: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    output[ctx.index] = reduce_sum_u32(1u, ctx);
}
```

The same entry point works in both link modes:

- With `subgroups` disabled (the default), the context contains only `index`,
  supplied by `local_invocation_index`. Reductions use a workgroup tree and
  support scalar and multidimensional workgroups.
- With `subgroups` enabled, the context also contains `subgroup_id`,
  `num_subgroups` and `subgroup_size`, supplied by those builtins. Reductions use subgroup arithmetic
  first, then combine the partial results. The pinned Naga 30
  toolchain requires one-dimensional workgroups for this context.

Set `options.features.set("subgroups", true)` in the Rust linker and enable
`wgpu::Features::SUBGROUP` on the device. Set the flag consistently across the
linked shader. The flag chooses code at link time; it does not detect hardware.
Unsupported devices must use the disabled mode. For browser WebGPU, also check
`navigator.gpu.wgslLanguageFeatures.has("subgroup_id")`, enable the device's
`"subgroups"` feature, and emit `enable subgroups;` in the linked WGSL.

No subgroup-size pipeline override is needed. Hardware chooses the subgroup
size, and reductions support partial subgroups and workgroups smaller than a
subgroup. `ctx.subgroup_size` reports that size: a power of two from 4 to 128,
the same throughout a dispatch. The last subgroup of a workgroup may have fewer
active invocations.

Do not derive subgroup IDs from `ctx.index`. WGSL defines no relationship
between subgroup IDs and `local_invocation_index`. Collectives that need lanes
in `ctx.index` order, such as the workgroup sum scans, check the layout at run time
and fall back to their workgroup path when it does not match.

`ctx.num_subgroups` counts the workgroup's subgroups;
all invocations must reach a workgroup collective in uniform control flow, so
all those subgroups participate. Logical padding contributes an identity value.

Both modes use `scratch_1a`, still allocated with `WORKGROUP_SIZE` elements.
A parent collective can retain state in `scratch_1b` across a reduction call.
The subgroup path writes one partial per subgroup into the prefix indexed by
`subgroup_id`, then reads only `num_subgroups` partials. Unused capacity is not
read. Workgroups of up to 128 invocations combine the partials in a tree; larger
ones have each subgroup read every partial, a subgroup's width at a time. Any positive count works, including
counts larger than a subgroup. Every scratch read finishes before the final reuse
barrier. Even a workgroup with one invocation uses scratch storage and barriers.
Floating-point operations may run in a different order in each mode, so their
results can differ.

Every invocation receives the same reduction result, and WGSL's uniformity
analysis accepts it as workgroup-uniform, so it can control a branch or loop
that calls more collectives.

With `subgroups`, reductions also use two 4-byte variables of private workgroup
storage per entry point, separate from `fisher::scratch` banks. The workgroup sum
scans, and the collectives built on them, use another 4-byte variable. WebGPU
rounds each workgroup variable up to a multiple of 16 bytes when it checks the
device's `maxComputeWorkgroupStorageSize` limit, so count each as 16 bytes.

See the [Rust subgroup example](#setting-up-subgroups-in-rust).

## Host Applications

Choose configuration values supported by the device, supply them at pipeline
creation, and dispatch workgroups using those same sizes. One configuration then
controls the shader and its libraries without separate settings for each library.

Use the linker's mapped names for pipeline constants. WESL 0.6 mangles imported
overrides even with `public import`; the examples use its default `EscapeMangler`.

### Rust with wgpu

Pipeline creation and dispatch share one `WORKGROUP_SIZE` constant. This wgpu 30
example writes each invocation's index, skipping excess lanes in the last workgroup:

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;

@group(0) @binding(0)
var<storage, read_write> output: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= arrayLength(&output) {
        return;
    }
    output[id.x] = id.x;
}
```

```rust
use anyhow::{Result, ensure};
use wesl::{Mangler, mangler::EscapeMangler};

const WORKGROUP_SIZE: u32 = 128;

fn create_compute_pipeline(
    device: &wgpu::Device,
    linked_wgsl: &str,
) -> wgpu::ComputePipeline {
    // Use the declaration's defining module, not the entry point's module.
    let config_module = "fisher::compute_config".parse().unwrap();
    let workgroup_size = EscapeMangler.mangle(&config_module, "WORKGROUP_SIZE");
    let constants = [(workgroup_size.as_str(), f64::from(WORKGROUP_SIZE))];

    let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("compute shader"),
        source: wgpu::ShaderSource::Wgsl(linked_wgsl.into()),
    });

    device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
        label: Some("128-lane compute pipeline"),
        layout: None,
        module: &shader,
        entry_point: Some("main"),
        compilation_options: wgpu::PipelineCompilationOptions {
            constants: &constants,
            ..Default::default()
        },
        cache: None,
    })
}

fn launch_compute(
    device: &wgpu::Device,
    queue: &wgpu::Queue,
    pipeline: &wgpu::ComputePipeline,
    element_count: u32,
) -> Result<Option<wgpu::Buffer>> {
    // No work and no zero-length storage buffer for an empty input.
    if element_count == 0 {
        return Ok(None);
    }

    let workgroup_count = element_count.div_ceil(WORKGROUP_SIZE);
    let byte_size = u64::from(element_count) * 4;
    let limits = device.limits();
    ensure!(workgroup_count <= limits.max_compute_workgroups_per_dimension,
        "dispatch is too large; split the workload into batches");
    ensure!(byte_size <= limits.max_buffer_size
        && byte_size <= u64::from(limits.max_storage_buffer_binding_size),
        "output exceeds the device's buffer limits");

    let output = device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("compute output"),
        size: byte_size,
        usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_SRC,
        mapped_at_creation: false,
    });
    let bind_group = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("compute output binding"),
        layout: &pipeline.get_bind_group_layout(0),
        entries: &[wgpu::BindGroupEntry {
            binding: 0,
            resource: output.as_entire_binding(),
        }],
    });
    let mut encoder = device.create_command_encoder(&Default::default());
    {
        let mut pass = encoder.begin_compute_pass(&Default::default());
        pass.set_pipeline(pipeline);
        pass.set_bind_group(0, &bind_group, &[]);
        pass.dispatch_workgroups(workgroup_count, 1, 1);
    }
    queue.submit([encoder.finish()]);
    Ok(Some(output))
}
```

Use both functions with the same device and its queue:

```rust
let pipeline = create_compute_pipeline(&device, &linked_wgsl);
let output = launch_compute(&device, &queue, &pipeline, 1_000)?;
```

For 1,000 elements, this submits eight workgroups of 128 invocations; the bounds
check skips 24 excess lanes. Dispatch must use the same size as pipeline creation.
Algorithms with workgroup collectives must keep inactive lanes participating
instead of returning early.

For the dimensional entry point, replace the scalar constant setup with:

```rust
let config_module = "fisher::compute_config".parse().unwrap();
let size_x = EscapeMangler.mangle(&config_module, "WORKGROUP_SIZE_X");
let size_y = EscapeMangler.mangle(&config_module, "WORKGROUP_SIZE_Y");
let constants = [(size_x.as_str(), 16.0), (size_y.as_str(), 8.0)];
```

Z defaults to one and the total derives to 128. Adapt the shader indexing and
dispatch counts to the dimensions; the launch example above is one-dimensional.

### Setting up subgroups in Rust

The example enables the WESL `subgroups` flag and the device's
`wgpu::Features::SUBGROUP`. It accepts implementation-selected subgroup sizes.

Save this entry point as `app_shaders/main.wesl`. Every invocation writes the
sum across the whole workgroup (128) into the output buffer:

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::math::reduction::workgroup::reduce_sum_u32;

@group(0) @binding(0)
var<storage, read_write> output: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    output[ctx.index] = reduce_sum_u32(1u, ctx);
}
```

For native wgpu 30, omit `enable subgroups;`: its parser rejects the directive,
although subgroup operations are supported.

The host function takes Fisher's `shaders/` and your `app_shaders/` directories,
checks the adapter, and creates the pipeline.

```rust
use anyhow::{Context, Result, ensure};
use std::path::Path;
use wesl::{Mangler, mangler::EscapeMangler, resolver::{FileResolver, Router}};

async fn create_subgroup_pipeline(
    fisher_shaders: &Path,
    app_shaders: &Path,
) -> Result<(wgpu::Device, wgpu::Queue, wgpu::ComputePipeline)> {
    let workgroup_size = 128u32;

    let instance = wgpu::Instance::default();
    let adapter = instance
        .request_adapter(&wgpu::RequestAdapterOptions::default())
        .await
        .context("no GPU adapter available")?;
    ensure!(adapter.features().contains(wgpu::Features::SUBGROUP), "adapter does not support subgroup operations");

    let limits = adapter.limits();
    ensure!(
        workgroup_size <= limits.max_compute_workgroup_size_x
            && workgroup_size <= limits.max_compute_invocations_per_workgroup,
        "adapter cannot run a 128-invocation workgroup"
    );

    let (device, queue) = adapter.request_device(&wgpu::DeviceDescriptor {
        label: Some("subgroup device"),
        required_features: wgpu::Features::SUBGROUP,
        ..Default::default()
    }).await?;

    let mut resolver = Router::new();
    resolver.mount_resolver("fisher".parse()?, FileResolver::new(fisher_shaders));
    resolver.mount_resolver("package".parse()?, FileResolver::new(app_shaders));
    let mut options = wesl::CompileOptions::default();
    options.features.set("subgroups", true);
    let compiler = wesl::Compiler::new_with_resolver(options, resolver);
    let linked = compiler.compile_module(&"package::main".parse()?)
        .map_err(|error| anyhow::anyhow!("{error}"))?;
    let wgsl = linked.syntax.to_string();

    let config_module = "fisher::compute_config".parse()?;
    let workgroup_key = EscapeMangler.mangle(&config_module, "WORKGROUP_SIZE");
    let constants = [(workgroup_key.as_str(), f64::from(workgroup_size))];

    let scope = device.push_error_scope(wgpu::ErrorFilter::Validation);
    let module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some("subgroup shader"),
        source: wgpu::ShaderSource::Wgsl(wgsl.into()),
    });
    let pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
        label: Some("subgroup reduction pipeline"),
        layout: None,
        module: &module,
        entry_point: Some("main"),
        compilation_options: wgpu::PipelineCompilationOptions {
            constants: &constants,
            ..Default::default()
        },
        cache: None,
    });
    if let Some(error) = scope.pop().await {
        anyhow::bail!("subgroup pipeline validation failed: {error}");
    }
    Ok((device, queue, pipeline))
}
```

Call it from synchronous Rust with:

```rust
let (device, queue, pipeline) = pollster::block_on(create_subgroup_pipeline(
    Path::new("shaders"),
    Path::new("app_shaders"),
))?;
```

Bind an output buffer of at least 512 bytes at group 0, binding 0, and dispatch
one workgroup. The function checks the selected adapter; it does not search for
a matching one. Leave internal `valid_*` overrides unset so validation applies.

### Error signaling

An invalid requirement produces a division-by-zero error at pipeline creation.
Check for a positive total, positive X when dimensions are required, a
power-of-two total where required. Subgroup hardware support is a device feature
requirement, not a pipeline constant check.
