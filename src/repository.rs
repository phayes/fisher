use anyhow::{Context, Result, bail};
use std::path::{Path, PathBuf};

/// Finds the nearest Taadle repository at `start` or one of its ancestors.
/// Returns its canonical path, or an error if the path cannot be resolved or
/// no ancestor contains the required manifests, type registry, and shader sources.
pub fn discover(start: &Path) -> Result<PathBuf> {
    let start = start
        .canonicalize()
        .context("cannot resolve working directory")?;
    for root in start.ancestors() {
        if root.join("Cargo.toml").is_file()
            && root.join("src/types.toml").is_file()
            && root.join("src/shaders").is_dir()
            && root.join("wesl.toml").is_file()
        {
            return Ok(root.to_owned());
        }
    }
    bail!("not inside a Taadle repository (expected src/types.toml, src/shaders and wesl.toml)")
}
