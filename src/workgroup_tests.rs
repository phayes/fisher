//! Pipeline specialization tests run on the CPU using the same Naga override
//! evaluator used by wgpu. No GPU adapter is needed in CI.
use crate::{generate, shader};
use naga::back::{PipelineConstants, pipeline_constants::process_overrides};
use std::{fs, path::Path};
use wesl::Mangler;

fn specialize(source: &str, values: &[(&str, f64)]) -> anyhow::Result<naga::Module> {
    specialize_with_features(source, values, &[])
}

fn link(source: &str, features: &[(&str, bool)]) -> anyhow::Result<String> {
    let root = Path::new(env!("CARGO_MANIFEST_DIR"));
    let library = generate::render(root, generate::Templates::Library)?;
    let consumer = tempfile::tempdir()?;
    fs::write(consumer.path().join("main.wesl"), source)?;
    let linker = shader::Linker::with_features(library.path(), consumer.path(), features)?;
    linker.link(Path::new("main.wesl"))
}

fn specialize_with_features(
    source: &str,
    values: &[(&str, f64)],
    features: &[(&str, bool)],
) -> anyhow::Result<naga::Module> {
    let wgsl = link(source, features)?;
    let capabilities = if features.contains(&("subgroups", true)) {
        naga::valid::Capabilities::SUBGROUP
    } else {
        naga::valid::Capabilities::empty()
    };
    let (module, info) = shader::validate_with(&wgsl, capabilities)?;
    let mut constants = PipelineConstants::default();
    for &(name, value) in values {
        // WESL 0.6 mangles imported overrides, including public imports.
        // Use the declaration's actual linked name, never assume a host ABI.
        let names: Vec<_> = module
            .overrides
            .iter()
            .filter_map(|(_, o)| {
                o.name.as_deref().filter(|n| {
                    *n == name
                        || wesl::mangler::EscapeMangler
                            .unmangle(n)
                            .is_some_and(|(path, item)| {
                                path == "nibe_gpu::workgroup".parse().unwrap() && item == name
                            })
                })
            })
            .collect();
        anyhow::ensure!(
            names.len() == 1,
            "expected one override for {name}: {names:?}"
        );
        constants.insert(names[0].to_owned(), value);
    }
    let (resolved, _) = process_overrides(
        &module,
        &info,
        Some((naga::ShaderStage::Compute, "main")),
        &constants,
    )?;
    Ok(resolved.into_owned())
}

fn scratch_elements(module: &naga::Module) -> u32 {
    let scratch = module
        .global_variables
        .iter()
        .find(|(_, v)| v.name.as_deref() == Some("scratch"))
        .unwrap()
        .1;
    module.types[scratch.ty].inner.size(module.to_ctx()) / 4
}

fn scalar(body: &str) -> String {
    format!("public import nibe_gpu::workgroup::{{WORKGROUP_SIZE, require_dimensional_config, require_power_of_two_workgroup, require_workgroup_config}};
    var<workgroup> scratch: array<u32, WORKGROUP_SIZE>;
    @compute @workgroup_size(WORKGROUP_SIZE)
    fn main(@builtin(local_invocation_index) lane: u32) {{
        scratch[lane] = lane;
        {body}
    }}")
}

#[test]
fn scalar_sizes_and_missing_configuration() {
    let source = scalar("");
    for size in [1, 7, 32, 64, 127, 256] {
        let module = specialize(&source, &[("WORKGROUP_SIZE", size as f64)]).unwrap();
        assert_eq!(module.entry_points[0].workgroup_size, [size, 1, 1]);
        assert_eq!(scratch_elements(&module), size);
    }
    assert!(specialize(&source, &[]).is_err());
    assert!(specialize(&source, &[("WORKGROUP_SIZE", 0.0)]).is_err());
}

#[test]
fn dimensional_sizes_derive_total_and_default_yz() {
    let source =
        "public import nibe_gpu::workgroup::{WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
    import nibe_gpu::workgroup::{WORKGROUP_SIZE, require_dimensional_config};
    var<workgroup> scratch: array<u32, WORKGROUP_SIZE>;
    @compute @workgroup_size(WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z)
    fn main(@builtin(local_invocation_index) lane: u32) {
        require_dimensional_config();
        scratch[lane] = lane;
    }";
    for (values, expected) in [
        (vec![("WORKGROUP_SIZE_X", 7.0)], [7, 1, 1]),
        (
            vec![("WORKGROUP_SIZE_X", 16.0), ("WORKGROUP_SIZE_Y", 8.0)],
            [16, 8, 1],
        ),
        (
            vec![
                ("WORKGROUP_SIZE_X", 8.0),
                ("WORKGROUP_SIZE_Y", 4.0),
                ("WORKGROUP_SIZE_Z", 4.0),
            ],
            [8, 4, 4],
        ),
    ] {
        let module = specialize(source, &values).unwrap();
        assert_eq!(module.entry_points[0].workgroup_size, expected);
        assert_eq!(
            scratch_elements(&module),
            expected.into_iter().product::<u32>()
        );
    }
    assert!(specialize(source, &[]).is_err());
}

#[test]
fn reachable_requirements_reject_invalid_configurations() {
    assert!(
        specialize(
            &scalar("require_dimensional_config();"),
            &[("WORKGROUP_SIZE", 64.0)]
        )
        .is_err()
    );
    let power_of_two = scalar("require_power_of_two_workgroup();");
    specialize(&power_of_two, &[("WORKGROUP_SIZE", 64.0)]).unwrap();
    assert!(specialize(&power_of_two, &[("WORKGROUP_SIZE", 7.0)]).is_err());
}

#[test]
fn repeated_nested_and_conditional_requirements_are_pipeline_wide() {
    let source = format!(
        "{}
    fn helper() {{ require_power_of_two_workgroup(); }}",
        scalar(
            "helper(); for (var i = 0u; i < 2u; i++) { helper(); require_power_of_two_workgroup(); }"
        )
    );
    specialize(&source, &[("WORKGROUP_SIZE", 32.0)]).unwrap();
    assert!(specialize(&source, &[("WORKGROUP_SIZE", 7.0)]).is_err());
    let conditional = scalar("if lane > 1000u { require_power_of_two_workgroup(); }");
    assert!(specialize(&conditional, &[("WORKGROUP_SIZE", 7.0)]).is_err());
    // Merely importing the helpers must not impose their preconditions.
    specialize(&scalar(""), &[("WORKGROUP_SIZE", 7.0)]).unwrap();
}

#[test]
fn workgroup_requirement_checks_total_without_entry_point_constraint() {
    let source = "public import nibe_gpu::workgroup::{WORKGROUP_SIZE, WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
    import nibe_gpu::workgroup::require_workgroup_config;
    @compute @workgroup_size(1)
    fn main() { require_workgroup_config(); }";
    for size in [1.0, 7.0, 64.0] {
        specialize(source, &[("WORKGROUP_SIZE", size)]).unwrap();
    }
    specialize(
        source,
        &[("WORKGROUP_SIZE_X", 3.0), ("WORKGROUP_SIZE_Y", 5.0)],
    )
    .unwrap();
    assert!(specialize(source, &[]).is_err());
    assert!(specialize(source, &[("WORKGROUP_SIZE", 0.0)]).is_err());
    assert!(
        specialize(
            source,
            &[("WORKGROUP_SIZE_X", 8.0), ("WORKGROUP_SIZE_Y", 0.0)]
        )
        .is_err()
    );
    let unused = source.replace("require_workgroup_config();", "");
    specialize(&unused, &[]).unwrap();
}

#[test]
fn context_fields_and_reductions_follow_the_subgroup_feature() {
    let source = "public import nibe_gpu::workgroup::WORKGROUP_SIZE;
        import nibe_gpu::workgroup::WorkgroupContext;
        import nibe_gpu::collectives::reduce::reduce_sum_u32;
        @group(0) @binding(0) var<storage, read_write> result: array<u32>;
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main(ctx: WorkgroupContext) {
            result[ctx.index] = reduce_sum_u32(ctx.index, ctx);
        }";
    for enabled in [false, true] {
        let features = &[("subgroups", enabled)];
        let linked = link(source, features).unwrap();
        assert_eq!(linked.contains("@builtin(subgroup_id)"), enabled);
        assert_eq!(linked.contains("@builtin(num_subgroups)"), enabled);
        assert_eq!(linked.contains("subgroupAdd"), enabled);
        for size in [1, 7, 32, 127, 256, 1024] {
            let module =
                specialize_with_features(source, &[("WORKGROUP_SIZE", size as f64)], features)
                    .unwrap();
            // With `subgroups`, the reduction adds its two private variables.
            let mut expected = vec![("scratch_1a".to_owned(), size * 4)];
            if enabled {
                expected.extend(reduction_subgroup_variables());
            }
            expected.sort();
            assert_eq!(workgroup_variables(&module), expected);
            assert!(module.overrides.iter().all(|(_, value)| {
                !value
                    .name
                    .as_deref()
                    .unwrap_or_default()
                    .contains("subgroup")
            }));
        }
    }
}

#[test]
fn reduction_specializes_from_scalar_or_dimensional_configuration() {
    let dimensional = include_str!("../tests/shaders/reduce_sum_dimensional.wesl");
    for (x, y, z) in [(1, 1, 1), (3, 7, 1), (2, 3, 5), (8, 4, 1)] {
        let module = specialize(
            dimensional,
            &[
                ("WORKGROUP_SIZE_X", x as f64),
                ("WORKGROUP_SIZE_Y", y as f64),
                ("WORKGROUP_SIZE_Z", z as f64),
            ],
        )
        .unwrap();
        assert_eq!(module.entry_points[0].workgroup_size, [x, y, z]);
        let scratch = module
            .global_variables
            .iter()
            .find(|(_, value)| value.space == naga::AddressSpace::WorkGroup)
            .unwrap()
            .1;
        assert_eq!(
            module.types[scratch.ty].inner.size(module.to_ctx()),
            x * y * z * 4
        );
    }
    assert!(specialize(dimensional, &[]).is_err());
    let source = "public import nibe_gpu::workgroup::WORKGROUP_SIZE;
        import nibe_gpu::workgroup::WorkgroupContext;
        import nibe_gpu::collectives::reduce::reduce_sum_u32;
        @group(0) @binding(0) var<storage, read_write> result: u32;
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main(ctx: WorkgroupContext) {
            let lane = ctx.index;
            let sum = reduce_sum_u32(lane, ctx);
            if lane == 0u { result = sum; }
        }";
    for size in [1.0, 7.0, 127.0, 256.0, 1024.0] {
        specialize(source, &[("WORKGROUP_SIZE", size)]).unwrap();
    }
    assert!(specialize(source, &[]).is_err());
    assert!(specialize(source, &[("WORKGROUP_SIZE", 0.0)]).is_err());
}

// Full names returned by `workgroup_variables` for the reductions' private
// 4-byte workgroup variables, present only with `subgroups`, in sorted order.
const REDUCTION_SUBGROUP_VARIABLES: [&str; 2] = [
    "nibe_gpu::collectives::reduce::subgroup_count",
    "nibe_gpu::collectives::reduce::subgroup_result",
];

// Return the reductions' private workgroup variables with their byte sizes,
// for appending to an expected `workgroup_variables` result.
fn reduction_subgroup_variables() -> impl Iterator<Item = (String, u32)> {
    REDUCTION_SUBGROUP_VARIABLES
        .iter()
        .map(|name| ((*name).to_owned(), 4))
}

// Return names and byte sizes of workgroup variables remaining after linking
// and specialization, sorted by name. Use short names for `nibe_gpu::collectives::scratch`
// banks, such as `scratch_1a`, and full paths for other variables, such as
// `nibe_gpu::collectives::reduce::subgroup_count`.
fn workgroup_variables(module: &naga::Module) -> Vec<(String, u32)> {
    let scratch_module = "nibe_gpu::collectives::scratch".parse().unwrap();
    let mut classes: Vec<_> = module
        .global_variables
        .iter()
        .filter(|(_, variable)| variable.space == naga::AddressSpace::WorkGroup)
        .map(|(_, variable)| {
            let name = variable.name.as_deref().unwrap();
            let item = match wesl::mangler::EscapeMangler.unmangle(name) {
                Some((path, item)) if path == scratch_module => item,
                Some((path, item)) => format!("{path}::{item}"),
                None => panic!("unexpected workgroup variable {name}"),
            };
            (item, module.types[variable.ty].inner.size(module.to_ctx()))
        })
        .collect();
    classes.sort();
    classes
}

#[test]
fn entry_points_retain_only_the_scratch_banks_they_use() {
    // Mixed reduction types and operations all share the one-word class.
    let reductions = "public import nibe_gpu::workgroup::WORKGROUP_SIZE;
        import nibe_gpu::workgroup::WorkgroupContext;
        import nibe_gpu::collectives::reduce::{reduce_sum_f32, reduce_sum_i32, reduce_max_u32};
        @group(0) @binding(0) var<storage, read_write> result: u32;
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main(ctx: WorkgroupContext) {
            let lane = ctx.index;
            let a = bitcast<u32>(reduce_sum_f32(1.0, ctx));
            let b = bitcast<u32>(reduce_sum_i32(1i, ctx));
            let c = reduce_max_u32(lane, ctx);
            if lane == 0u { result = a + b + c; }
        }";
    let module = specialize(reductions, &[("WORKGROUP_SIZE", 7.0)]).unwrap();
    assert_eq!(
        workgroup_variables(&module),
        [("scratch_1a".to_owned(), 28)]
    );
    // The linker itself drops unused classes, before any backend sees them.
    let linked = link(reductions, &[]).unwrap();
    assert!(
        !linked.contains("scratch_1b")
            && !linked.contains("scratch_2")
            && !linked.contains("scratch_4")
    );

    // Using a second class adds only that class.
    let two_classes = "public import nibe_gpu::workgroup::WORKGROUP_SIZE;
        import nibe_gpu::workgroup::WorkgroupContext;
        import nibe_gpu::collectives::reduce::reduce_sum_u32;
        import nibe_gpu::collectives::scratch::scratch_2a;
        @group(0) @binding(0) var<storage, read_write> result: u32;
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main(ctx: WorkgroupContext) {
            let lane = ctx.index;
            scratch_2a[lane] = vec2u(lane);
            workgroupBarrier();
            let sum = reduce_sum_u32(scratch_2a[lane].x, ctx);
            if lane == 0u { result = sum; }
        }";
    let module = specialize(two_classes, &[("WORKGROUP_SIZE", 7.0)]).unwrap();
    assert_eq!(
        workgroup_variables(&module),
        [("scratch_1a".to_owned(), 28), ("scratch_2a".to_owned(), 56)]
    );
}

#[test]
fn nested_collective_retains_both_banks_of_one_class() {
    let source = "public import nibe_gpu::workgroup::WORKGROUP_SIZE;
        import nibe_gpu::workgroup::WorkgroupContext;
        import nibe_gpu::collectives::reduce::reduce_sum_u32;
        import nibe_gpu::collectives::scratch::scratch_1b;
        @group(0) @binding(0) var<storage, read_write> result: array<u32>;
        fn parent(ctx: WorkgroupContext) -> u32 {
            scratch_1b[ctx.index] = 1000u + ctx.index;
            workgroupBarrier();
            let total = reduce_sum_u32(ctx.index, ctx);
            let saved = scratch_1b[(ctx.index + 1u) % WORKGROUP_SIZE];
            workgroupBarrier();
            return total + saved;
        }
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main(ctx: WorkgroupContext) { result[ctx.index] = parent(ctx); }";
    for enabled in [false, true] {
        let module = specialize_with_features(
            source,
            &[("WORKGROUP_SIZE", 7.0)],
            &[("subgroups", enabled)],
        )
        .unwrap();
        // With `subgroups`, the reduction adds its two private variables.
        let mut expected = vec![("scratch_1a".to_owned(), 28), ("scratch_1b".to_owned(), 28)];
        if enabled {
            expected.extend(reduction_subgroup_variables());
        }
        expected.sort();
        assert_eq!(workgroup_variables(&module), expected);
    }
}

#[test]
fn scratch_module_declares_exactly_the_known_banks() {
    // Explicit expected allocations catch missing banks and incorrect strides
    // independently of the metadata used by the documentation and validator.
    let source = "public import nibe_gpu::workgroup::WORKGROUP_SIZE;
        import nibe_gpu::collectives::scratch::{scratch_1a, scratch_1b, scratch_2a, scratch_2b, scratch_4a, scratch_4b};
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main() {
            _ = scratch_1a[0]; _ = scratch_1b[0];
            _ = scratch_2a[0]; _ = scratch_2b[0];
            _ = scratch_4a[0]; _ = scratch_4b[0];
        }";
    let module = specialize(source, &[("WORKGROUP_SIZE", 3.0)]).unwrap();
    let expected = [
        ("scratch_1a", 12),
        ("scratch_1b", 12),
        ("scratch_2a", 24),
        ("scratch_2b", 24),
        ("scratch_4a", 48),
        ("scratch_4b", 48),
    ]
    .map(|(name, bytes)| (name.to_owned(), bytes));
    assert_eq!(workgroup_variables(&module), expected);

    // Linking the module itself keeps every declaration, so an extra allocation
    // cannot hide behind unused-global stripping.
    let root = Path::new(env!("CARGO_MANIFEST_DIR"));
    let library = generate::render(root, generate::Templates::Library).unwrap();
    let linker = shader::Linker::for_library(library.path(), &[]).unwrap();
    let declared =
        shader::parse(&linker.link(Path::new("collectives/scratch.wesl")).unwrap()).unwrap();
    let mut names: Vec<_> = declared
        .global_variables
        .iter()
        .map(|(_, variable)| variable.name.clone().unwrap())
        .collect();
    names.sort();
    assert_eq!(
        names,
        [
            "scratch_1a",
            "scratch_1b",
            "scratch_2a",
            "scratch_2b",
            "scratch_4a",
            "scratch_4b"
        ]
    );
}
