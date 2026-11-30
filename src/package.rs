use anyhow::{Result, bail};
use std::path::Path;

use crate::cli::PackageTarget;

pub fn run(root: &Path, target: PackageTarget) -> Result<()> {
    crate::check::run(root)?;
    let target = match target {
        PackageTarget::Cargo => "Cargo",
        PackageTarget::Npm => "npm",
    };
    bail!(
        "{target} packaging is not implemented in the skeleton; no distribution was created. See docs/dev/roadmap.md for the remaining consumer verification work."
    )
}
