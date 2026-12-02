//! Export the repository's shaders as WGSL for checks with other compilers.
//!
//! [`run`] implements `nibe emit-wgsl`, resolving shader imports into files
//! that can be checked independently. `tools/tint-check` checks these files
//! with Tint, Chrome's WGSL compiler, without opening a browser window, and
//! `nibe check --tint` checks them with a locally built `tint` executable. This
//! complements checks with Naga, the shader compiler used by Nibe's Rust tools.

use crate::{
    generate::{self, Templates},
    shader::Linker,
    test_command,
};
use anyhow::{Context, Result};
use std::{
    collections::BTreeSet,
    fs,
    path::{Path, PathBuf},
};

/// Number of invocations (parallel shader calls) per workgroup in emitted
/// workgroup tests. Tests without a workgroup argument use size 1 instead.
///
/// Emission uses one size for compiler checks; it does not check behavior
/// across the range of sizes used by `nibe test`.
pub const TEST_WORKGROUP_SIZE: u32 = 64;

/// Name of the output directory, directly under the output root, that holds
/// the files emitted with the WESL `subgroups` feature enabled.
pub const SUBGROUPS_DIR: &str = "subgroups";

// Output directory names and WESL features for each emitted version.
const MODES: &[(&str, &[(&str, bool)])] =
    &[("plain", &[]), (SUBGROUPS_DIR, &[("subgroups", true)])];

/// Writes the shaders from repository `root` into `out` as WGSL with imports
/// resolved.
///
/// Returns the number of files written. `out` is created if needed. Existing
/// files with the same names are overwritten; other files are left alone, so
/// pass an empty or new directory.
///
/// Output has two directories: `plain` disables the WESL `subgroups` feature;
/// `subgroups` enables it. Subgroups let smaller groups of shader invocations
/// cooperate within a workgroup. Each directory contains:
///
/// - `library/<module>.wgsl`: one library module with all its public functions.
/// - `fixtures/<name>.wgsl`: one consumer fixture from `tests/shaders/`.
/// - `tests/<module>.<configuration>.wgsl`: one GPU test module with its
///   generated entry points (the functions used to start shader execution).
///   The configuration is `invocation`, with workgroup size 1, for tests that
///   take no workgroup argument, and `workgroup_size=64` for the rest.
///
/// Uses the current templates, so `shaders/` need not be up to date. No GPU is
/// needed, and tests are compiled but not executed.
///
/// Unchanged templates produce the same file names on each run. Declaration
/// order can vary, so the files are not suitable for byte-for-byte comparisons.
///
/// Checks `out` and its contents for symbolic links before writing files;
/// a detected link returns an error without writing output. Also returns an
/// error if template rendering, import resolution, Naga validation of test
/// modules, or file access fails. Files written before a later failure remain
/// in `out`.
pub fn run(root: &Path, out: &Path) -> Result<usize> {
    // Check for existing symbolic links before writing: they could redirect
    // output outside `out`. Use the same check as `generate` uses for `shaders/`.
    generate::files(out).with_context(|| format!("cannot write into {}", out.display()))?;
    let library = generate::render(root, Templates::Library)?;
    let fixtures = root.join("tests/shaders");
    let mut written = 0;
    for &(mode, features) in MODES {
        let mode_dir = out.join(mode);

        // Keep public library functions even when no fixture or test calls them.
        let linker = Linker::for_library(library.path(), features)?;
        for path in wesl_files(library.path())? {
            let target = mode_dir.join("library").join(path.with_extension("wgsl"));
            write(&target, &linker.link(&path)?)?;
            written += 1;
        }

        // Resolve fixture imports as for an application using Nibe.
        let linker = Linker::with_features(library.path(), &fixtures, features)?;
        for path in wesl_files(&fixtures)? {
            let target = mode_dir.join("fixtures").join(path.with_extension("wgsl"));
            write(&target, &linker.link(&path)?)?;
            written += 1;
        }

        // Write each test module once per configuration; its tests share the WGSL.
        let subgroups = features.iter().any(|&(name, on)| name == "subgroups" && on);
        let plan =
            test_command::compile_mode(root, library.path(), &[TEST_WORKGROUP_SIZE], subgroups)?;
        let mut seen = BTreeSet::new();
        for test in plan.tests() {
            let id = test.id();
            let module = id.module.trim_start_matches("package::").replace("::", "/");
            let target = mode_dir
                .join("tests")
                .join(format!("{module}.{}.wgsl", id.configuration));
            if seen.insert(target.clone()) {
                write(&target, test.wgsl())?;
                written += 1;
            }
        }
    }
    Ok(written)
}

/// Writes WGSL from repository `root` into `out` and prints the file count.
/// Uses [`run`]'s output layout and returns its errors.
pub fn command(root: &Path, out: &Path) -> Result<()> {
    let written = run(root, out)?;
    println!("Wrote {written} WGSL file(s) to {}.", out.display());
    Ok(())
}

// List `.wesl` paths relative to `dir` in deterministic traversal order.
// A missing directory gives an empty list; symlinks and traversal errors fail.
fn wesl_files(dir: &Path) -> Result<Vec<PathBuf>> {
    Ok(generate::files(dir)?
        .into_iter()
        .filter(|path| path.extension().is_some_and(|ext| ext == "wesl"))
        .collect())
}

// Write `wgsl` to `target`, creating parent directories and replacing any file there.
fn write(target: &Path, wgsl: &str) -> Result<()> {
    if let Some(parent) = target.parent() {
        fs::create_dir_all(parent)
            .with_context(|| format!("could not create {}", parent.display()))?;
    }
    fs::write(target, wgsl).with_context(|| format!("could not write {}", target.display()))
}
