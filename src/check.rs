use anyhow::{Context, Result, ensure};
use std::path::Path;

use crate::shader::{self, Keep, Linker};

pub fn run(root: &Path) -> Result<()> {
    // Once shaders/ matches a fresh render, it can stand in for one below.
    crate::generate::check(root)?;
    let library = root.join("shaders");
    let fixtures = root.join("tests/shaders");
    let linker = Linker::new(&library, &fixtures, Keep::Reachable)?;
    let mut count = 0;
    for fixture in crate::generate::files(&fixtures)?
        .iter()
        .filter(|p| p.extension().is_some_and(|ext| ext == "wesl"))
    {
        let wgsl = linker.link(fixture)?;
        shader::validate(&wgsl).with_context(|| format!("in {}", fixture.display()))?;
        count += 1;
    }
    ensure!(count > 0, "no downstream shader fixtures found");
    let tests = crate::test::validate(root, &library)?;
    println!(
        "Generated sources are fresh. {count} downstream shader fixture(s) and {tests} GPU test(s) compiled and validated."
    );
    Ok(())
}
