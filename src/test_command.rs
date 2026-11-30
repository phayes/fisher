//! Fisher repository setup and terminal presentation for the reusable test API.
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

pub fn compile(root: &Path, library: &Path) -> Result<TestPlan> {
    let tests = generate::render(root, Templates::Tests)?;
    let mut resolver = Router::new();
    resolver.mount_resolver("fisher".parse()?, FileResolver::new(library));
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
    let key =
        wesl::mangler::EscapeMangler.mangle(&"fisher::compute_config".parse()?, "WORKGROUP_SIZE");
    let configuration = |name: String, size| {
        let mut config = Configuration::new(name, size);
        config.constants.insert(key.clone(), f64::from(size));
        config
    };
    let options = CompileOptions {
        invocation: configuration("invocation".into(), 1),
        workgroups: WORKGROUP_SIZES
            .iter()
            .map(|&size| configuration(format!("workgroup_size={size}"), size))
            .collect(),
        ..Default::default()
    };
    Ok(test::compile(
        &TestInput {
            resolver: &resolver,
            modules,
        },
        &options,
    )?)
}

pub fn run(root: &Path) -> Result<()> {
    let library = generate::render(root, Templates::Library)?;
    let plan = compile(root, library.path())?;
    let report = pollster::block_on(async {
        let runner = test::Runner::new().await?;
        runner.run(&plan).await
    });
    let report = match report {
        Ok(report) => report,
        Err(error) => {
            print_report(&error.completed);
            return Err(error.into());
        }
    };
    print_report(&report);
    ensure!(report.is_success(), "{} test(s) failed", report.failed());
    Ok(())
}

fn print_report(report: &TestReport) {
    let mut previous = None;
    for result in &report.outcomes {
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
