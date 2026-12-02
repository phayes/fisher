//! Check exported WGSL with Tint, the WGSL compiler in Chrome and Dawn.
//!
//! [`Tint`] implements `nibe check --tint`. It needs a `tint` executable built
//! from Dawn; no GPU or browser is needed. Tint rejects some shaders that Naga
//! accepts, mainly barriers that not every invocation reaches.

use crate::{emit, generate};
use anyhow::{Context, Result, bail};
use std::{
    fs,
    io::ErrorKind,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

/// Directive Tint requires before subgroup operations. Naga does not accept
/// it yet, so `nibe emit-wgsl` leaves it out.
const SUBGROUPS_DIRECTIVE: &str = "enable subgroups;\n";

/// A shader Tint must accept: every invocation reaches the barrier. Used to
/// confirm the executable compiles valid WGSL with the flags Nibe passes.
const UNIFORM_BARRIER: &str = "\
fn f(x: u32) { if x > 0u { } workgroupBarrier(); }
@compute @workgroup_size(1)
fn main(@builtin(local_invocation_index) i: u32) { f(i); }
";

/// A shader Tint must reject: the barrier runs only for some invocations.
/// Used to confirm the executable really performs Tint's uniformity analysis.
const NON_UNIFORM_BARRIER: &str = "\
fn f(x: u32) { if x > 0u { workgroupBarrier(); } }
@compute @workgroup_size(1)
fn main(@builtin(local_invocation_index) i: u32) { f(i); }
";

/// A `tint` executable that has passed a quick check that it behaves like Tint.
pub struct Tint {
    path: PathBuf,
}

impl Tint {
    /// Prepares to check with the Tint executable at `path`, a path or a
    /// command name looked up on `PATH`. Runs it on two small shaders.
    ///
    /// Returns an error if it cannot be run, if it rejects a valid shader, or
    /// if it accepts a shader with a barrier that only some invocations reach.
    /// In either of the last two cases its results cannot be trusted.
    pub fn new(path: PathBuf) -> Result<Self> {
        let work = tempfile::tempdir()?;

        // A valid shader must compile, which also catches unsupported flags.
        let valid = work.path().join("uniform.wgsl");
        fs::write(&valid, UNIFORM_BARRIER)?;
        if let Some(errors) = compile(&path, &valid)? {
            bail!(
                "{} could not compile a valid shader, so its results cannot be \
                 trusted:\n{errors}",
                path.display()
            );
        }

        // An invalid shader must be rejected.
        let invalid = work.path().join("non_uniform.wgsl");
        fs::write(&invalid, NON_UNIFORM_BARRIER)?;
        if compile(&path, &invalid)?.is_none() {
            bail!(
                "{} accepted a shader with a barrier that only some invocations reach; \
                 it does not behave like Tint, so its results cannot be trusted",
                path.display()
            );
        }
        Ok(Self { path })
    }

    /// Compiles every shader `nibe emit-wgsl` writes for repository `root`,
    /// and prints Tint's diagnostics. Files exported with the `subgroups`
    /// feature get `enable subgroups;` added first.
    ///
    /// Returns an error if exporting fails, if Tint cannot be run, or if Tint
    /// rejects any exported shader. Warnings on accepted shaders are printed
    /// without failing.
    pub fn check(&self, root: &Path) -> Result<()> {
        // Export the shaders, adding the subgroups directive where Tint needs it.
        let work = tempfile::tempdir()?;
        let out = work.path().join("wgsl");
        emit::run(root, &out)?;
        let files: Vec<_> = generate::files(&out)?
            .into_iter()
            .filter(|path| path.extension().is_some_and(|ext| ext == "wgsl"))
            .collect();
        for path in files.iter().filter(|p| p.starts_with(emit::SUBGROUPS_DIR)) {
            let file = out.join(path);
            let wgsl = fs::read_to_string(&file)?;
            fs::write(&file, format!("{SUBGROUPS_DIRECTIVE}{wgsl}"))?;
        }

        // Compile each file, printing diagnostics as they arrive.
        let mut rejected = 0;
        for path in &files {
            if let Some(errors) = compile(&self.path, &out.join(path))? {
                rejected += 1;
                eprintln!("error: Tint rejected {}:\n{errors}", path.display());
            }
        }
        if rejected > 0 {
            bail!(
                "Tint rejected {rejected} of {} exported shader(s); line numbers refer to \
                 `nibe emit-wgsl` output, plus one line for `enable subgroups;` under {}/",
                files.len(),
                emit::SUBGROUPS_DIR
            );
        }
        println!(
            "Tint ({}) compiled {} exported shader(s).",
            self.path.display(),
            files.len()
        );
        Ok(())
    }
}

/// Compiles `file` with `tint`. Returns `None` if Tint accepts it, or its
/// diagnostics if it rejects it. Warnings on an accepted file are printed.
/// Fails if `tint` cannot be started.
fn compile(tint: &Path, file: &Path) -> Result<Option<String>> {
    let output = Command::new(tint)
        .arg("--format")
        .arg("wgsl")
        .arg(file)
        .stdout(Stdio::null())
        .output()
        .map_err(|error| match error.kind() {
            ErrorKind::NotFound => anyhow::anyhow!(
                "Tint executable {} not found; build the `tint` target from Dawn \
                 (https://dawn.googlesource.com/dawn) and put it on PATH, or pass \
                 --tint <PATH>",
                tint.display()
            ),
            _ => anyhow::Error::new(error),
        })
        .with_context(|| format!("could not run {}", tint.display()))?;
    let diagnostics = String::from_utf8_lossy(&output.stderr).into_owned();
    if output.status.success() {
        if !diagnostics.trim().is_empty() {
            eprintln!(
                "warning: Tint reported on {}:\n{diagnostics}",
                file.display()
            );
        }
        Ok(None)
    } else {
        Ok(Some(diagnostics))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn root() -> &'static Path {
        Path::new(env!("CARGO_MANIFEST_DIR"))
    }

    // Write an executable shell script named `tint` into `dir`.
    #[cfg(unix)]
    fn fake_tint(dir: &Path, script: &str) -> PathBuf {
        use std::os::unix::fs::PermissionsExt;
        let path = dir.join("tint");
        fs::write(&path, format!("#!/bin/sh\n{script}\n")).unwrap();
        fs::set_permissions(&path, fs::Permissions::from_mode(0o755)).unwrap();
        path
    }

    #[test]
    fn missing_executable_names_the_path_and_how_to_get_tint() {
        let error = Tint::new("/nonexistent/tint".into()).err().unwrap();
        let message = format!("{error:#}");
        assert!(message.contains("/nonexistent/tint"), "{message}");
        assert!(message.contains("--tint <PATH>"), "{message}");
    }

    // A stand-in that accepts every shader must fail the control check.
    #[cfg(unix)]
    #[test]
    fn executable_accepting_everything_is_rejected() {
        let dir = tempfile::tempdir().unwrap();
        let fake = fake_tint(dir.path(), "exit 0");
        let error = Tint::new(fake).err().unwrap();
        let message = format!("{error:#}");
        assert!(
            message.contains("accepted a shader with a barrier"),
            "{message}"
        );
    }

    // A stand-in that rejects every shader, as a wrong flag or a broken build
    // would, must fail the valid-shader control and show its output.
    #[cfg(unix)]
    #[test]
    fn executable_rejecting_everything_is_rejected() {
        let dir = tempfile::tempdir().unwrap();
        let fake = fake_tint(dir.path(), "echo 'unknown flag' >&2\nexit 1");
        let error = Tint::new(fake).err().unwrap();
        let message = format!("{error:#}");
        assert!(
            message.contains("could not compile a valid shader"),
            "{message}"
        );
        assert!(message.contains("unknown flag"), "{message}");
    }

    // A stand-in that passes both controls but rejects every exported shader
    // must make the check fail. Its third argument is the shader file.
    #[cfg(unix)]
    #[test]
    fn rejected_shaders_fail_the_check() {
        let dir = tempfile::tempdir().unwrap();
        let fake = fake_tint(
            dir.path(),
            "case \"$3\" in */uniform.wgsl) exit 0;; esac\necho 'error: rejected' >&2\nexit 1",
        );
        let error = Tint::new(fake).unwrap().check(root()).unwrap_err();
        assert!(format!("{error:#}").contains("Tint rejected"), "{error:#}");
    }
}
