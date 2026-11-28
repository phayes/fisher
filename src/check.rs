use anyhow::{Context, Result, ensure};
use std::path::Path;
use wesl::resolver::{FileResolver, Router};

pub fn run(root: &Path) -> Result<()> {
    crate::generate::check(root)?;
    let mut router = Router::new();
    router.mount_resolver("fisher".parse()?, FileResolver::new(root.join("shaders")));
    router.mount_resolver(
        "package".parse()?,
        FileResolver::new(root.join("tests/shaders")),
    );
    let compiler = wesl::Compiler::default().with_resolver(router);
    let fixtures = crate::generate::files(&root.join("tests/shaders"))?;
    let mut count = 0;
    for fixture in fixtures
        .iter()
        .filter(|p| p.extension().is_some_and(|ext| ext == "wesl"))
    {
        let module = format!(
            "package::{}",
            fixture
                .with_extension("")
                .to_string_lossy()
                .replace(['/', '\\'], "::")
        );
        let result = compiler
            .compile_module(&module.parse()?)
            .map_err(|e| anyhow::anyhow!("{e}"))
            .with_context(|| format!("WESL compilation failed for {}", fixture.display()))?;
        let wgsl = result.syntax.to_string();
        let module = naga::front::wgsl::parse_str(&wgsl)
            .map_err(|e| anyhow::anyhow!("{}", e.emit_to_string(&wgsl)))?;
        naga::valid::Validator::new(
            naga::valid::ValidationFlags::all(),
            naga::valid::Capabilities::empty(),
        )
        .validate(&module)
        .context("Naga validation failed")?;
        count += 1;
    }
    ensure!(count > 0, "no downstream shader fixtures found");
    println!(
        "Generated sources are fresh. {count} downstream shader fixture(s) compiled and validated."
    );
    Ok(())
}
