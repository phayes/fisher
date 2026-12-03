use anyhow::{Context, Result};
use std::path::Path;
use wesl::resolver::{FileResolver, Router};

/// Resolves Nibe and package imports and compiles WESL modules to WGSL.
///
/// ```no_run
/// use crate::shader::{Linker, validate};
/// use std::path::Path;
///
/// # fn main() -> anyhow::Result<()> {
/// let linker = Linker::new(Path::new("shaders"), Path::new("tests/shaders"))?;
/// let wgsl = linker.link(Path::new("workgroup.wesl"))?;
/// validate(&wgsl)?;
/// # Ok(())
/// # }
/// ```
pub struct Linker {
    compiler: wesl::Compiler<Router>,
}

impl Linker {
    /// Creates a linker where `nibe_gpu::...` imports come from `library` and
    /// `package::...` imports come from `package`.
    pub fn new(library: &Path, package: &Path) -> Result<Self> {
        Self::with_features(library, package, &[])
    }

    /// Creates a linker with the same import roots as [`Self::new`] and explicit
    /// WESL flags, such as `&[("subgroups", true)]` for `@if(subgroups)`.
    pub fn with_features(
        library: &Path,
        package: &Path,
        features: &[(&str, bool)],
    ) -> Result<Self> {
        Self::with_options(library, package, features, false)
    }

    /// Creates a linker for inspecting library APIs, including unused functions.
    /// Both import roots resolve to `library`. Linking keeps all declarations in
    /// the requested module and only used declarations from its imports.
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
        router.mount_resolver(crate::LIBRARY_PACKAGE.parse()?, FileResolver::new(library));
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

/// Parses and validates WGSL without optional GPU capabilities.
/// Returns the module, or an error for invalid source.
pub fn validate(wgsl: &str) -> Result<naga::Module> {
    validate_with(wgsl, naga::valid::Capabilities::empty()).map(|(module, _)| module)
}

/// Parses and validates WGSL with the allowed optional GPU capabilities.
/// Returns the module and analysis, including each function's global usage.
/// Returns an error for invalid source or use of a disallowed capability.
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
