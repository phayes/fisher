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
    let linker = shader::Linker::with_features(
        library.path(),
        consumer.path(),
        shader::Keep::Reachable,
        features,
    )?;
    linker.link(Path::new("main.wesl"))
}

fn specialize_with_features(
    source: &str,
    values: &[(&str, f64)],
    features: &[(&str, bool)],
) -> anyhow::Result<naga::Module> {
    let wgsl = link(source, features)?;
    let module = shader::validate(&wgsl)?;
    let info = naga::valid::Validator::new(
        naga::valid::ValidationFlags::all(),
        naga::valid::Capabilities::empty(),
    )
    .validate(&module)?;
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
                                path == "fisher::compute_config".parse().unwrap() && item == name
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
    format!("public import fisher::compute_config::{{WORKGROUP_SIZE, require_dimensional_config, require_power_of_two_workgroup, require_workgroup_config}};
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
    let source = "public import fisher::compute_config::{WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
    import fisher::compute_config::{WORKGROUP_SIZE, require_dimensional_config};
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
        assert_eq!(scratch_elements(&module), expected.into_iter().product());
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
    let source = "public import fisher::compute_config::{WORKGROUP_SIZE, WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
    import fisher::compute_config::require_workgroup_config;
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
fn subgroup_configuration_is_feature_gated() {
    let source = format!(
        "public import fisher::compute_config::SUBGROUP_SIZE;
    import fisher::compute_config::require_subgroup_config;
    {}",
        scalar("require_subgroup_config();")
    );
    assert!(link(&source, &[]).is_err());
    assert!(link(&source, &[("subgroups", false)]).is_err());
    let features = &[("subgroups", true)];
    // Check each gated public declaration independently, too.
    let size_only = "public import fisher::compute_config::SUBGROUP_SIZE;
        @compute @workgroup_size(1) fn main() { _ = SUBGROUP_SIZE; }";
    assert!(link(size_only, &[]).is_err());
    link(size_only, features).unwrap();
    let helper_only = "import fisher::compute_config::require_subgroup_config;
        @compute @workgroup_size(1) fn main() { require_subgroup_config(); }";
    assert!(link(helper_only, &[]).is_err());
    link(helper_only, features).unwrap();
    specialize_with_features(
        &source,
        &[("WORKGROUP_SIZE", 64.0), ("SUBGROUP_SIZE", 32.0)],
        features,
    )
    .unwrap();
    assert!(specialize_with_features(&source, &[("WORKGROUP_SIZE", 64.0)], features).is_err());
    assert!(
        specialize_with_features(
            &source,
            &[("WORKGROUP_SIZE", 64.0), ("SUBGROUP_SIZE", 0.0)],
            features
        )
        .is_err()
    );
    // Enabling the feature alone does not require a subgroup value.
    specialize_with_features(&scalar(""), &[("WORKGROUP_SIZE", 7.0)], features).unwrap();
    // Gate imports and calls in a consumer that supports both paths.
    let conditional = "@if(subgroups) public import fisher::compute_config::SUBGROUP_SIZE;
        @if(subgroups) import fisher::compute_config::require_subgroup_config;
        @compute @workgroup_size(1) fn main() {
            @if(subgroups) require_subgroup_config();
        }";
    let plain = link(conditional, &[]).unwrap();
    assert!(!plain.contains("SUBGROUP_SIZE"));
    assert!(!plain.contains("valid_subgroup"));
    specialize(conditional, &[]).unwrap();
    specialize_with_features(conditional, &[("SUBGROUP_SIZE", 32.0)], features).unwrap();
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
    let source = "public import fisher::compute_config::WORKGROUP_SIZE;
        import fisher::compute::reduce_sum::reduce_sum_u32;
        @group(0) @binding(0) var<storage, read_write> result: u32;
        @compute @workgroup_size(WORKGROUP_SIZE)
        fn main(@builtin(local_invocation_index) lane: u32) {
            let sum = reduce_sum_u32(lane, lane);
            if lane == 0u { result = sum; }
        }";
    for size in [1.0, 7.0, 127.0, 256.0, 1024.0] {
        specialize(source, &[("WORKGROUP_SIZE", size)]).unwrap();
    }
    assert!(specialize(source, &[]).is_err());
    assert!(specialize(source, &[("WORKGROUP_SIZE", 0.0)]).is_err());
}
