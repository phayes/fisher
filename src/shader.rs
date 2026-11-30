use anyhow::{Context, Result};
use std::path::Path;
use wesl::resolver::{FileResolver, Router};

/// Which declarations of the linked module end up in the WGSL output.
#[derive(Clone, Copy)]
pub enum Keep {
    /// Only entry points and what they use; everything else is removed.
    Reachable,
    /// Every declaration of the linked module, under its original name, plus
    /// what those declarations use.
    All,
}

/// Links WESL modules that import the Fisher library into plain WGSL.
pub struct Linker {
    compiler: wesl::Compiler<Router>,
}

impl Linker {
    /// Creates a linker where `fisher::...` imports come from `library` and
    /// `package::...` imports come from `package`.
    pub fn new(library: &Path, package: &Path, keep: Keep) -> Result<Self> {
        Self::with_features(library, package, keep, &[])
    }

    /// Creates a linker with explicit WESL conditional-compilation flags.
    pub fn with_features(
        library: &Path,
        package: &Path,
        keep: Keep,
        features: &[(&str, bool)],
    ) -> Result<Self> {
        let mut router = Router::new();
        router.mount_resolver("fisher".parse()?, FileResolver::new(library));
        router.mount_resolver("package".parse()?, FileResolver::new(package));
        let mut options = wesl::CompileOptions {
            keep_main: matches!(keep, Keep::All),
            ..Default::default()
        };
        for &(name, enabled) in features {
            options.features.set(name, enabled);
        }
        Ok(Self {
            compiler: wesl::Compiler::new_with_resolver(options, router),
        })
    }

    /// Links the module at `path`, relative to the package directory (for
    /// example `math/div_ceil.wesl`), and returns the WGSL source.
    ///
    /// Fails with the WESL compiler's diagnostic if the module or one of its
    /// imports does not compile.
    pub fn link(&self, path: &Path) -> Result<String> {
        let module = format!(
            "package::{}",
            path.with_extension("")
                .to_string_lossy()
                .replace(['/', '\\'], "::")
        );
        let linked = self
            .compiler
            .compile_module(&module.parse()?)
            .map_err(|e| anyhow::anyhow!("{e}"))
            .with_context(|| format!("WESL compilation failed for {}", path.display()))?;
        Ok(linked.syntax.to_string())
    }
}

/// Parses WGSL source with Naga, without validating it.
///
/// Fails with Naga's annotated diagnostic if the source does not parse.
pub fn parse(wgsl: &str) -> Result<naga::Module> {
    naga::front::wgsl::parse_str(wgsl).map_err(|e| anyhow::anyhow!("{}", e.emit_to_string(wgsl)))
}

/// Parses and fully validates WGSL source with Naga, allowing no optional GPU
/// capabilities, and returns the parsed module.
///
/// Fails if the source does not parse or does not pass validation.
pub fn validate(wgsl: &str) -> Result<naga::Module> {
    let module = parse(wgsl)?;
    naga::valid::Validator::new(
        naga::valid::ValidationFlags::all(),
        naga::valid::Capabilities::empty(),
    )
    .validate(&module)
    .context("Naga validation failed")?;
    Ok(module)
}
