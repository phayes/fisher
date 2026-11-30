// Import the public module as a client, with no sibling Fisher modules. This
// guards the extraction boundary without adding a separate library crate yet.
#[path = "../src/test/mod.rs"]
pub mod shader_test;

use shader_test::{
    CompileOptions, Component, Configuration, ScalarValue as S, TestInput, ValueShape,
};
use wesl::resolver::VirtualResolver;

fn compile(source: &str) -> Result<shader_test::TestPlan, shader_test::CompileError> {
    compile_with(source, &CompileOptions::default())
}

fn compile_with(
    source: &str,
    options: &CompileOptions,
) -> Result<shader_test::TestPlan, shader_test::CompileError> {
    let mut resolver = VirtualResolver::new();
    let path: wesl::syntax::ModulePath = "package::tests".parse().unwrap();
    resolver.add_module(path.clone(), source.to_owned().into());
    shader_test::compile(
        &TestInput {
            resolver: &resolver,
            modules: vec![path],
        },
        options,
    )
}

#[test]
fn api_compiles_typed_expectations_without_a_repository_or_gpu() {
    let plan = compile(
        "
        @expects(vec2<bool>(true)) fn test_predicate() -> vec2<bool> { return vec2(true); }
        @expects(false) fn test_false() -> bool { return false; }
        @expects(4) fn test_abstract() -> u32 { return 4u; }
        @expects(-2147483648) fn test_min() -> i32 { return -2147483648; }
        @expects(4294967295u) fn test_max() -> u32 { return 4294967295u; }
        @expects(vec3(1.0, 2.0, 3.0)) fn test_vector() -> vec3f { return vec3f(); }
        @expects(mat2x3f(vec3f(1, 2, 3), vec3f(4, 5, 6)))
        fn test_matrix() -> mat2x3f { return mat2x3f(); }
        @expects(vec2i()) fn test_zero() -> vec2i { return vec2i(); }
        @expects(vec4u(7)) fn test_splat() -> vec4u { return vec4u(7); }
    ",
    )
    .unwrap();
    assert_eq!(plan.tests().len(), 9);
    let find = |name| {
        plan.tests()
            .iter()
            .find(|t| t.id().function == name)
            .unwrap()
    };
    assert_eq!(
        find("test_false").expected().components,
        vec![S::Bool(false)]
    );
    assert_eq!(find("test_abstract").expected().components, vec![S::U32(4)]);
    assert_eq!(
        find("test_min").expected().components,
        vec![S::I32(i32::MIN)]
    );
    assert_eq!(
        find("test_max").expected().components,
        vec![S::U32(u32::MAX)]
    );
    assert_eq!(
        find("test_matrix").expected().shape,
        ValueShape::Matrix {
            columns: 2,
            rows: 3
        }
    );
    assert_eq!(
        find("test_matrix").expected().components,
        (1..=6).map(|v| S::F32(v as f32)).collect::<Vec<_>>()
    );
    assert_eq!(find("test_zero").expected().components, vec![S::I32(0); 2]);
    assert_eq!(find("test_splat").expected().components, vec![S::U32(7); 4]);
    assert!(plan.tests().iter().all(|t| !t.wgsl().contains("@expects")));
}

#[test]
fn invalid_expectations_and_signatures_fail_during_compilation() {
    for source in [
        "fn test_numeric() -> u32 { return 1u; }",
        "@expects() fn test_bad() -> bool { return true; }",
        "@expects(true, false) fn test_bad() -> bool { return true; }",
        "@expects(true) @expects(true) fn test_bad() -> bool { return true; }",
        "@expects(true) fn helper() -> bool { return true; } @expects(true) fn test_ok() -> bool { return helper(); }",
        "@expects(1u) fn test_bad() -> vec2u { return vec2u(1); }",
        "@expects(vec3u(1)) fn test_bad() -> vec2u { return vec2u(1); }",
        "@expects(1i) fn test_bad() -> u32 { return 1u; }",
        "@expects(4294967296) fn test_bad() -> u32 { return 1u; }",
        "@expects(1 + 2) fn test_bad() -> u32 { return 3u; }",
        "@expects(abs(-1)) fn test_bad() -> i32 { return 1i; }",
        "const value = 1u; @expects(value) fn test_bad() -> u32 { return 1u; }",
        "@expects(lane) fn test_bad(lane: u32) -> u32 { return lane; }",
        "fn test_bad(x: f32) -> bool { return true; }",
        "fn test_bad(x: u32, y: u32) -> bool { return true; }",
        "fn test_bad() {}",
        "struct S { x: u32 } @expects(1u) fn test_bad() -> S { return S(1u); }",
        "fn helper() -> bool { return true; }",
    ] {
        let error = compile(source).unwrap_err();
        assert_eq!(error.module.as_deref(), Some("package::tests"));
    }
}

#[test]
fn every_result_type_requires_an_expectation() {
    for (ty, value) in [
        ("bool", "true"),
        ("bool", "false"),
        ("vec2<bool>", "vec2(true)"),
        ("u32", "1u"),
        ("vec2f", "vec2f(1.0)"),
        ("mat2x2f", "mat2x2f()"),
    ] {
        for arguments in ["", "lane: u32"] {
            let source = format!("fn test_missing({arguments}) -> {ty} {{ return {value}; }}");
            let error = compile(&source).unwrap_err();
            assert_eq!(error.module.as_deref(), Some("package::tests"));
            assert!(
                error
                    .diagnostic
                    .contains("test_missing: test functions require @expects(...)"),
                "{error}"
            );
        }
    }
}

#[test]
fn configurations_are_explicit_and_specialized_before_execution() {
    let mut options = CompileOptions {
        workgroups: [1, 3, 8]
            .into_iter()
            .map(|size| {
                let mut c = Configuration::new(format!("size={size}"), size);
                c.constants.insert("SIZE".into(), size as f64);
                c
            })
            .collect(),
        ..Default::default()
    };
    let source = "override SIZE: u32; var<workgroup> scratch: array<u32, SIZE>;
        @expects(true) fn test_single() -> bool { return true; }
        @expects(true) fn test_lanes(lane: u32) -> bool { scratch[lane] = lane; workgroupBarrier(); return scratch[lane] == lane; }";
    let plan = compile_with(source, &options).unwrap();
    assert_eq!(plan.tests().len(), 4);
    for (test, size) in plan.tests()[1..].iter().zip([1, 3, 8]) {
        assert_eq!(test.workgroup_size(), size);
        assert_eq!(test.constants(), &[("SIZE".into(), size as f64)]);
    }
    options.workgroups[1].constants.insert("SIZE".into(), 0.0);
    let error = compile_with(source, &options).unwrap_err();
    assert!(
        error
            .to_string()
            .contains("specializing package::tests::test_lanes [size=3]")
    );
    options.workgroups.clear();
    assert!(compile_with(source, &options).is_err());
}

#[test]
fn imported_tests_are_not_discovered_and_attributes_survive_linking() {
    let mut resolver = VirtualResolver::new();
    resolver.add_module(
        "package::helper".parse().unwrap(),
        "@expects(7u) fn test_helper() -> u32 { return 7u; }".into(),
    );
    resolver.add_module("package::root".parse().unwrap(), "import package::helper::test_helper; @expects(7u) fn test_root() -> u32 { return test_helper(); }".into());
    let plan = shader_test::compile(
        &TestInput {
            resolver: &resolver,
            modules: vec!["package::root".parse().unwrap()],
        },
        &CompileOptions::default(),
    )
    .unwrap();
    assert_eq!(plan.tests().len(), 1);
    assert_eq!(plan.tests()[0].id().function, "test_root");
}

#[test]
fn conditional_tests_and_harness_names_do_not_collide() {
    let source = "fn fisher_test_harness_main_0() -> bool { return true; }
        @if(extra) @expects(3u) fn test_extra() -> u32 { return 3u; }
        @expects(true) fn test_base() -> bool { return fisher_test_harness_main_0(); }";
    assert_eq!(compile(source).unwrap().tests().len(), 1);
    let mut options = CompileOptions::default();
    options.features.insert("extra".into(), true);
    assert_eq!(compile_with(source, &options).unwrap().tests().len(), 2);
}

#[test]
fn plan_retains_original_function_ranges_and_rejects_ambiguous_inputs() {
    let source = "// original source\n@expects(1u) fn test_one() -> u32 { return 1u; }";
    let plan = compile(source).unwrap();
    assert!(source[plan.tests()[0].source_range()].contains("fn test_one"));
    let mut options = CompileOptions::default();
    options.workgroups[0].name = options.invocation.name.clone();
    assert!(compile_with(source, &options).unwrap_err().module.is_none());
    options = CompileOptions::default();
    options.workgroups[0].workgroup_size = 0;
    assert!(compile_with(source, &options).is_err());
    let resolver = VirtualResolver::new();
    for modules in [vec![], vec!["package::a".parse().unwrap(); 2]] {
        assert!(
            shader_test::compile(
                &TestInput {
                    resolver: &resolver,
                    modules
                },
                &CompileOptions::default()
            )
            .unwrap_err()
            .module
            .is_none()
        );
    }
}

#[test]
#[ignore = "requires a GPU adapter"]
fn gpu_reports_values_and_isolates_private_and_workgroup_state() {
    let source = "var<private> private_state: u32;
        var<workgroup> shared_state: u32;
        @expects(9u) fn test_write() -> u32 { private_state = 9u; shared_state = 9u; return private_state; }
        @expects(vec2u(0)) fn test_fresh() -> vec2u { return vec2u(private_state, shared_state); }
        @expects(vec2f(1.0)) fn test_float() -> vec2f { return vec2f(1.0, 1.5); }
        @expects(false) fn test_false() -> bool { return false; }
        @expects(-2i) fn test_signed() -> i32 { return -2i; }
        @expects(4294967295u) fn test_unsigned() -> u32 { return 4294967295u; }
        @expects(mat2x3f(vec3f(1,2,3),vec3f(4,5,6))) fn test_matrix() -> mat2x3f { return mat2x3f(vec3f(1,2,3),vec3f(4,9,6)); }
        @expects(vec2u(0)) fn test_lane(lane: u32) -> vec2u { return vec2u(0u, lane % 2u); }";
    let options = CompileOptions {
        workgroups: vec![Configuration::new("four", 4)],
        ..Default::default()
    };
    let plan = compile_with(source, &options).unwrap();
    let report = pollster::block_on(async {
        shader_test::Runner::new()
            .await
            .unwrap()
            .run(&plan)
            .await
            .unwrap()
    });
    assert_eq!(report.passed(), 5);
    assert_eq!(report.failed(), 3);
    assert!(!report.is_success());
    let float = report
        .outcomes
        .iter()
        .find(|o| o.id.function == "test_float")
        .unwrap();
    assert_eq!(float.failures[0].actual, S::F32(1.5));
    let matrix = report
        .outcomes
        .iter()
        .find(|o| o.id.function == "test_matrix")
        .unwrap();
    assert_eq!(
        matrix.failures[0].component,
        Component::Matrix { column: 1, row: 1 }
    );
    assert_eq!(matrix.failures[0].expected, S::F32(5.0));
    let lanes = report
        .outcomes
        .iter()
        .find(|o| o.id.function == "test_lane")
        .unwrap();
    assert_eq!(lanes.actual.len(), 4);
    assert_eq!(
        lanes.failures.iter().map(|f| f.lane).collect::<Vec<_>>(),
        vec![1, 3]
    );
}

#[test]
fn builtin_context_is_forwarded_without_library_specific_names() {
    // Compilation-only fixture: the expectation is deliberately not a GPU
    // correctness assertion. Check feature gating and harness wiring below.
    let source = "struct Inputs {
        @builtin(local_invocation_index) index: u32,
        @if(subgroups) @builtin(subgroup_id) group: u32,
        @if(subgroups) @builtin(num_subgroups) count: u32,
    }
    @expects(0u) fn test_context(input: Inputs) -> u32 {
        @if(subgroups) { return input.group + input.count + subgroupAdd(input.index); }
        @if(!subgroups) { return input.index; }
    }";
    for enabled in [false, true] {
        let options = CompileOptions {
            workgroups: vec![Configuration::new("seven", 7)],
            features: [("subgroups".to_owned(), enabled)].into(),
            enable_subgroups: enabled,
            ..Default::default()
        };
        let plan = compile_with(source, &options).unwrap();
        assert_eq!(plan.tests().len(), 1);
        let test = &plan.tests()[0];
        assert_eq!(test.workgroup_size(), 7);
        assert!(test.wgsl().contains("ctx.index * 1u"));
        assert_eq!(test.wgsl().contains("@builtin(subgroup_id)"), enabled);
        if enabled {
            let disabled = CompileOptions {
                enable_subgroups: false,
                ..options
            };
            assert!(compile_with(source, &disabled).is_err());
        }
    }
}

#[test]
fn context_requires_builtins_and_a_local_index() {
    for members in [
        "index: u32",
        "@builtin(subgroup_id) group: u32",
        "@builtin(local_invocation_index) index: u32, other: u32",
        "@builtin(local_invocation_index) a: u32, @builtin(local_invocation_index) b: u32",
    ] {
        let source = format!(
            "struct Inputs {{ {members} }} @expects(true) fn test_bad(ctx: Inputs) -> bool {{ return true; }}"
        );
        assert!(compile(&source).is_err(), "accepted {members}");
    }
}
