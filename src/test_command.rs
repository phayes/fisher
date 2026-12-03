//! Nibe repository setup and terminal presentation for the reusable test API.
use crate::{
    generate::{self, Templates},
    test::{self, CompileOptions, Component, Configuration, TestInput, TestPlan, TestReport},
};
use anyhow::{Result, ensure};
use std::{collections::BTreeSet, path::Path};
use wesl::{
    Mangler,
    resolver::{FileResolver, Router},
};

const WORKGROUP_SIZES: &[u32] = &[1, 2, 3, 7, 8, 31, 32, 64, 127, 128, 255, 256];

/// Compiles repository tests at the baseline workgroup sizes without subgroups.
/// `library` supplies generated WESL for `nibe_gpu::` imports; `root` supplies test
/// templates. Requires no GPU and does not execute assertions.
pub fn compile(root: &Path, library: &Path) -> Result<TestPlan> {
    compile_mode(root, library, WORKGROUP_SIZES, false)
}

const OPTIONAL_WORKGROUP_SIZES: &[u32] = &[257, 511, 512, 1023, 1024];

fn workgroup_sizes(limits: &wgpu::Limits) -> Vec<u32> {
    WORKGROUP_SIZES
        .iter()
        .copied()
        .chain(OPTIONAL_WORKGROUP_SIZES.iter().copied().filter(|&size| {
            size <= limits.max_compute_invocations_per_workgroup
                && size <= limits.max_compute_workgroup_size_x
        }))
        .collect()
}

/// Compiles the baseline tests with subgroup features enabled.
/// Accepts the same paths as [`compile`] and requires no GPU.
pub fn compile_subgroups(root: &Path, library: &Path) -> Result<TestPlan> {
    compile_mode(root, library, WORKGROUP_SIZES, true)
}

/// Returns a compiled test plan for the requested workgroup `sizes`.
///
/// As in [`compile`], `root` supplies test templates and `library` supplies
/// generated WESL for `nibe_gpu::` imports. Each size is the number of invocations
/// per workgroup and must be positive and unique. At least one size is required
/// if any test takes a workgroup argument. Tests without one compile once at
/// size 1, independently of `sizes`.
///
/// `subgroups` enables both the WESL `subgroups` feature and validation of
/// subgroup operations. Compilation requires no GPU and does not run assertions.
pub fn compile_mode(
    root: &Path,
    library: &Path,
    sizes: &[u32],
    subgroups: bool,
) -> Result<TestPlan> {
    let tests = generate::render(root, Templates::Tests)?;
    let mut resolver = Router::new();
    resolver.mount_resolver(crate::LIBRARY_PACKAGE.parse()?, FileResolver::new(library));
    resolver.mount_resolver("package".parse()?, FileResolver::new(tests.path()));
    let modules = generate::files(tests.path())?
        .iter()
        .map(|path| {
            format!(
                "package::{}",
                path.with_extension("")
                    .to_string_lossy()
                    .replace(['/', '\\'], "::")
            )
            .parse()
        })
        .collect::<std::result::Result<Vec<_>, _>>()?;
    let key = wesl::mangler::EscapeMangler.mangle(
        &format!("{}::workgroup", crate::LIBRARY_PACKAGE).parse()?,
        "WORKGROUP_SIZE",
    );
    let configuration = |name: String, size| {
        let mut config = Configuration::new(name, size);
        config.constants.insert(key.clone(), f64::from(size));
        config
    };
    let options = CompileOptions {
        invocation: configuration("invocation".into(), 1),
        workgroups: sizes
            .iter()
            .map(|&size| configuration(format!("workgroup_size={size}"), size))
            .collect(),
        features: [("subgroups".to_owned(), subgroups)].into(),
        enable_subgroups: subgroups,
    };
    Ok(test::compile(
        &TestInput {
            resolver: &resolver,
            modules,
        },
        &options,
    )?)
}

/// Renders and runs the repository's shader tests, printing failures, skips,
/// and totals. Passing tests are listed only when `verbose` is true.
///
/// When `filters` is non-empty, only tests whose name (see [`test_name`])
/// contains at least one filter run; the whole suite still compiles. Matching
/// nothing is not an error.
///
/// Returns an error for failed assertions, compilation or execution errors, or
/// an unavailable GPU. Unsupported optional configurations are reported as skipped.
pub fn run(root: &Path, filters: &[String], verbose: bool) -> Result<()> {
    let library = generate::render(root, Templates::Library)?;
    let plan = compile(root, library.path())?;
    let subgroup_plan = compile_subgroups(root, library.path())?;
    // Compile the portable suite before adapter discovery, so missing hardware
    // cannot hide source errors. Larger configurations are adapter-dependent.
    let runner = pollster::block_on(test::Runner::new())?;
    if let Some(info) = runner.adapter_info() {
        println!("GPU: {} ({:?})", info.name, info.backend);
    }
    let sizes = workgroup_sizes(&runner.limits());
    for size in OPTIONAL_WORKGROUP_SIZES {
        if !sizes.contains(size) {
            println!("SKIP workgroup_size={size}: exceeds device invocation or X-dimension limit");
        }
    }
    for (subgroups, plan) in [(false, plan), (true, subgroup_plan)] {
        if subgroups && !runner.supports_subgroups() {
            println!("SKIP subgroups=true: adapter does not support SUBGROUP");
            continue;
        }
        println!("Subgroups enabled: {subgroups}");
        let mut plan = if sizes.as_slice() == WORKGROUP_SIZES {
            plan
        } else {
            compile_mode(root, library.path(), &sizes, subgroups)?
        };
        if !filters.is_empty() {
            let before = plan.tests().len();
            plan.retain(|test| matches_filters(test.id(), filters));
            println!(
                "{} test/configuration(s) filtered out.",
                before - plan.tests().len()
            );
        }
        let omitted = omit_unsupported_optional(&mut plan, |test| runner.check_limits(test));
        for (id, diagnostic) in &omitted {
            println!(
                "SKIP {}::{} [{}]: {diagnostic}",
                id.module, id.function, id.configuration
            );
        }
        if !omitted.is_empty() {
            println!(
                "{} optional test/configuration(s) omitted due to device resource limits.",
                omitted.len()
            );
        }
        let report = pollster::block_on(runner.run(&plan));
        let report = match report {
            Ok(report) => report,
            Err(error) => {
                print_report(&error.completed, verbose);
                return Err(error.into());
            }
        };
        print_report(&report, verbose);
        let executed: BTreeSet<_> = report
            .outcomes
            .iter()
            .filter_map(|outcome| outcome.id.configuration.strip_prefix("workgroup_size="))
            .filter_map(|size| size.parse::<u32>().ok())
            .collect();
        println!("Executed workgroup sizes: {executed:?}");
        ensure!(report.is_success(), "{} test(s) failed", report.failed());
    }
    Ok(())
}

/// Returns the name that test filters match against: the module path without
/// its `package::` root, then the function, such as `hash::integer::test_pcg_zero`.
fn test_name(id: &test::TestId) -> String {
    let module = id.module.strip_prefix("package::").unwrap_or(&id.module);
    format!("{module}::{}", id.function)
}

/// Returns true when [`test_name`] of `id` contains any of `filters`, or when
/// `filters` is empty.
fn matches_filters(id: &test::TestId, filters: &[String]) -> bool {
    let name = test_name(id);
    filters.is_empty() || filters.iter().any(|filter| name.contains(filter.as_str()))
}

fn omit_unsupported_optional(
    plan: &mut TestPlan,
    mut check: impl FnMut(&test::PlannedTest) -> Result<()>,
) -> Vec<(test::TestId, String)> {
    let mut omitted = Vec::new();
    plan.retain(|test| {
        if test.workgroup_size() > 256
            && let Err(error) = check(test)
        {
            omitted.push((test.id().clone(), format!("{error:#}")));
            return false;
        }
        // Mandatory cases remain in the plan so execution reports their errors.
        true
    });
    omitted
}

/// Prints failed outcomes under their module/configuration header, then totals.
/// With `verbose`, passing outcomes are printed too; otherwise a header appears
/// only for groups that contain a failure.
fn print_report(report: &TestReport, verbose: bool) {
    let mut previous = None;
    for result in &report.outcomes {
        if result.passed() && !verbose {
            continue;
        }
        let group = (&result.id.module, &result.id.configuration);
        if previous != Some(group) {
            println!("{} [{}]", result.id.module, result.id.configuration);
            previous = Some(group);
        }
        if result.passed() {
            println!("  PASS {}", result.id.function);
            continue;
        }
        let indices: BTreeSet<_> = result
            .failures
            .iter()
            .map(|f| match f.component {
                Component::Scalar => 0,
                Component::Vector(i) => i,
                Component::Matrix { column, row } => match result.expected.shape {
                    test::ValueShape::Matrix { rows, .. } => column * rows + row,
                    _ => unreachable!(),
                },
            })
            .collect();
        let mut summary = format!(
            "failed assertions {:?} of {}",
            Vec::from_iter(indices),
            result.expected.components.len()
        );
        if result.actual.len() > 1 {
            let lanes: BTreeSet<_> = result.failures.iter().map(|f| f.lane).collect();
            let shown = lanes
                .iter()
                .take(8)
                .map(u32::to_string)
                .collect::<Vec<_>>()
                .join(", ");
            let more = if lanes.len() > 8 { ", …" } else { "" };
            summary.push_str(&format!(
                " in {} of {} lanes: [{shown}{more}]",
                lanes.len(),
                result.actual.len()
            ));
        }
        println!("  FAIL {} ({summary})", result.id.function);
        for failure in result.failures.iter().take(8) {
            println!(
                "    lane {} {:?}: expected {}, received {}",
                failure.lane, failure.component, failure.expected, failure.actual
            );
        }
        if result.failures.len() > 8 {
            println!("    … {} more mismatches", result.failures.len() - 8);
        }
    }
    println!("{} passed, {} failed.", report.passed(), report.failed());
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unsupported_optional_cases_are_reported_but_baseline_remains_mandatory() {
        let mut resolver = wesl::resolver::VirtualResolver::new();
        resolver.add_module(
            "package::tests".parse().unwrap(),
            "@expects(true) fn test_lane(lane: u32) -> bool { return lane >= 0u; }"
                .to_owned()
                .into(),
        );
        let mut plan = test::compile(
            &TestInput {
                resolver: &resolver,
                modules: vec!["package::tests".parse().unwrap()],
            },
            &CompileOptions {
                workgroups: vec![
                    Configuration::new("baseline", 256),
                    Configuration::new("optional", 257),
                ],
                ..Default::default()
            },
        )
        .unwrap();
        let omitted = omit_unsupported_optional(&mut plan, |_| anyhow::bail!("scratch limit"));
        assert_eq!(plan.tests().len(), 1);
        assert_eq!(plan.tests()[0].id().configuration, "baseline");
        assert_eq!(omitted.len(), 1);
        assert_eq!(omitted[0].0.configuration, "optional");
        assert_eq!(omitted[0].1, "scratch limit");
    }

    #[test]
    fn filters_match_substrings_of_the_package_relative_name() {
        let id = test::TestId {
            module: "package::stats::online".into(),
            function: "test_mean".into(),
            configuration: "workgroup_size=1".into(),
        };
        let matches = |filters: &[&str]| {
            matches_filters(
                &id,
                &filters.iter().map(|f| f.to_string()).collect::<Vec<_>>(),
            )
        };
        assert!(matches(&[]));
        assert!(matches(&["stats::online"]));
        assert!(matches(&["stats::online::test_mean"]));
        assert!(matches(&["online::test_me"]));
        assert!(matches(&["hash", "test_mean"]));
        // The `package::` root and configuration label are not part of the name.
        assert!(!matches(&["package::stats"]));
        assert!(!matches(&["workgroup_size"]));
        assert!(!matches(&["hash", "geom"]));
    }

    #[test]
    fn optional_sizes_follow_both_device_limits() {
        let mut limits = wgpu::Limits::default();
        assert_eq!(workgroup_sizes(&limits), WORKGROUP_SIZES);
        limits.max_compute_invocations_per_workgroup = 1024;
        limits.max_compute_workgroup_size_x = 512;
        assert_eq!(
            &workgroup_sizes(&limits)[WORKGROUP_SIZES.len()..],
            &[257, 511, 512]
        );
        limits.max_compute_workgroup_size_x = 1024;
        assert_eq!(
            &workgroup_sizes(&limits)[WORKGROUP_SIZES.len()..],
            OPTIONAL_WORKGROUP_SIZES
        );
        limits.max_compute_invocations_per_workgroup = 300;
        assert_eq!(&workgroup_sizes(&limits)[WORKGROUP_SIZES.len()..], &[257]);
        limits.max_compute_invocations_per_workgroup = 128;
        // Baseline requirements remain mandatory, never silently dropped.
        assert_eq!(workgroup_sizes(&limits), WORKGROUP_SIZES);
    }
}
