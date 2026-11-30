use anyhow::{Context, Result};
use std::path::Path;
use wesl::resolver::{FileResolver, Router};

/// Links WESL modules that import the Fisher library into plain WGSL.
pub struct Linker {
    compiler: wesl::Compiler<Router>,
}

impl Linker {
    /// Creates a linker where `fisher::...` imports come from `library` and
    /// `package::...` imports come from `package`.
    pub fn new(library: &Path, package: &Path) -> Result<Self> {
        Self::with_features(library, package, &[])
    }

    /// Creates a linker with explicit WESL conditional-compilation flags.
    pub fn with_features(
        library: &Path,
        package: &Path,
        features: &[(&str, bool)],
    ) -> Result<Self> {
        Self::with_options(library, package, features, false)
    }

    /// Creates a linker for analyzing the library itself: `package::...` also
    /// resolves to `library`, and [`Linker::link`] keeps every declaration of
    /// the linked module, not only what entry points reach. Declarations it
    /// imports from other modules are kept only when used.
    pub fn for_library(library: &Path, features: &[(&str, bool)]) -> Result<Self> {
        Self::with_options(library, library, features, true)
    }

    fn with_options(
        library: &Path,
        package: &Path,
        features: &[(&str, bool)],
        keep_main: bool,
    ) -> Result<Self> {
        let mut router = Router::new();
        router.mount_resolver("fisher".parse()?, FileResolver::new(library));
        router.mount_resolver("package".parse()?, FileResolver::new(package));
        let mut options = wesl::CompileOptions {
            keep_main,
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
    /// example `math/integer/division.wesl`), and returns the WGSL source.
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
    validate_with(wgsl, naga::valid::Capabilities::empty()).map(|(module, _)| module)
}

/// Parses and fully validates WGSL source with Naga, allowing the given
/// optional GPU capabilities. Returns the module with Naga's analysis of it,
/// which records the globals each function uses, including through calls.
///
/// Fails if the source does not parse or does not pass validation.
pub fn validate_with(
    wgsl: &str,
    capabilities: naga::valid::Capabilities,
) -> Result<(naga::Module, naga::valid::ModuleInfo)> {
    let module = parse(wgsl)?;
    let info = naga::valid::Validator::new(naga::valid::ValidationFlags::all(), capabilities)
        .validate(&module)
        .context("Naga validation failed")?;
    Ok((module, info))
}
