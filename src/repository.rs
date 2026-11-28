use anyhow::{Context, Result, bail};
use std::path::{Path, PathBuf};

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
    bail!("not inside a Fisher repository (expected src/types.toml, src/shaders and wesl.toml)")
}
