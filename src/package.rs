use anyhow::{Context, Result, bail, ensure};
use std::{
    collections::BTreeMap,
    fmt::Write as _,
    fs,
    path::{Path, PathBuf},
    process::Command,
};

use crate::cli::PackageTarget;

/// Short description written into both package manifests.
const DESCRIPTION: &str = "A general-purpose GPU compute shader library built with WESL";

/// License files copied into both packages.
const LICENSE_FILES: &[&str] = &["LICENSE-MIT", "LICENSE-APACHE"];

/// README shipped in both packages.
const README: &str = include_str!("package/README.md");

/// `wesl` crate requirement for the Cargo package.
const WESL_CRATE: &str = "0.6";

/// `wesl-packager` release used to build the npm bundles.
const WESL_PACKAGER: &str = "wesl-packager@0.7.30";

/// Oldest Node.js major version that runs [`WESL_PACKAGER`].
const MIN_NODE_MAJOR: u32 = 20;

/// Checks the repository, then builds the `target` package from the committed
/// `shaders/` tree.
///
/// Stages the package under `target/nibe-package/<cargo|npm>/`, replacing any
/// earlier staging there, then archives it with `cargo package` or `npm pack`.
/// The Cargo archive lands in the staged crate's `target/package/`; the npm
/// archive lands in `target/nibe-package/`. Nothing is published; the command
/// ends by printing the command that publishes the package.
///
/// Fails if the check fails or the archive tool fails. The npm package needs
/// Node.js 20 or later on `PATH` and network access for `npx`.
pub fn run(root: &Path, target: PackageTarget) -> Result<()> {
    crate::check::run(root)?;
    let metadata = Metadata::load(root)?;
    let modules = library_modules(&root.join("shaders"))?;
    let out = root.join("target/nibe-package");
    match target {
        PackageTarget::Cargo => cargo(root, &metadata, &modules, &out.join("cargo")),
        PackageTarget::Npm => npm(root, &metadata, &modules, &out),
    }
}

/// Facts about the release shared by both package manifests.
struct Metadata {
    /// Package version, from `version` in the repository's `Cargo.toml`.
    version: String,
    /// WESL edition, from `edition` in the repository's `wesl.toml`.
    edition: String,
}

impl Metadata {
    fn load(root: &Path) -> Result<Self> {
        let cargo = read_toml(&root.join("Cargo.toml"))?;
        let version = cargo
            .get("package")
            .and_then(|package| package.get("version"))
            .and_then(toml::Value::as_str)
            .context("Cargo.toml has no package.version")?
            .to_owned();
        // The version is written unescaped into JSON and TOML.
        ensure!(
            !version.is_empty()
                && version
                    .chars()
                    .all(|c| c.is_ascii_alphanumeric() || matches!(c, '.' | '-' | '+')),
            "Cargo.toml package.version `{version}` is not a plain semantic version"
        );
        let wesl = read_toml(&root.join("wesl.toml"))?;
        let edition = wesl
            .get("edition")
            .and_then(toml::Value::as_str)
            .context("wesl.toml has no edition")?
            .to_owned();
        ensure!(
            edition
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || c == '_'),
            "wesl.toml edition `{edition}` contains unexpected characters"
        );
        Ok(Self { version, edition })
    }
}

fn read_toml(path: &Path) -> Result<toml::Table> {
    let text =
        fs::read_to_string(path).with_context(|| format!("cannot read {}", path.display()))?;
    toml::from_str(&text).with_context(|| format!("cannot parse {}", path.display()))
}

/// Lists the library's `.wesl` files as paths relative to `library`, sorted.
/// Skips hidden files and rejects any other file, since the generator owns the tree.
fn library_modules(library: &Path) -> Result<Vec<PathBuf>> {
    let mut modules = Vec::new();
    for relative in crate::generate::files(library)? {
        let hidden = relative
            .file_name()
            .is_some_and(|name| name.to_string_lossy().starts_with('.'));
        if hidden {
            continue;
        }
        ensure!(
            relative.extension().is_some_and(|ext| ext == "wesl"),
            "unexpected non-WESL file in the generated library: {}",
            library.join(&relative).display()
        );
        modules.push(relative);
    }
    modules.sort();
    ensure!(
        !modules.is_empty(),
        "the generated library in {} is empty",
        library.display()
    );
    Ok(modules)
}

/// Removes `dir` if present and recreates it empty.
fn fresh_dir(dir: &Path) -> Result<()> {
    if dir.exists() {
        fs::remove_dir_all(dir).with_context(|| format!("cannot remove {}", dir.display()))?;
    }
    fs::create_dir_all(dir).with_context(|| format!("cannot create {}", dir.display()))
}

/// Copies each module from `root/shaders/` into `stage/shaders/`, plus the
/// license files and README into `stage/`.
fn stage_common(root: &Path, modules: &[PathBuf], stage: &Path) -> Result<()> {
    for module in modules {
        let destination = stage.join("shaders").join(module);
        fs::create_dir_all(destination.parent().unwrap())?;
        fs::copy(root.join("shaders").join(module), &destination)
            .with_context(|| format!("cannot copy {}", module.display()))?;
    }
    for license in LICENSE_FILES {
        fs::copy(root.join(license), stage.join(license))
            .with_context(|| format!("cannot copy {license}"))?;
    }
    fs::write(stage.join("README.md"), README)?;
    Ok(())
}

/// Runs `command`, failing with `what` in the message if it cannot start or exits nonzero.
fn run_command(command: &mut Command, what: &str) -> Result<()> {
    let status = command
        .status()
        .with_context(|| format!("cannot run {what}"))?;
    ensure!(status.success(), "{what} failed ({status})");
    Ok(())
}

// ---------------------------------------------------------------------------
// Cargo

/// Stages the `nibe` crate in `stage` and archives it with `cargo package`.
fn cargo(root: &Path, metadata: &Metadata, modules: &[PathBuf], stage: &Path) -> Result<()> {
    // Stage the shaders, manifest, and generated library source.
    fresh_dir(stage)?;
    stage_common(root, modules, stage)?;
    fs::write(stage.join("Cargo.toml"), cargo_manifest(metadata))?;
    fs::create_dir_all(stage.join("src"))?;
    fs::write(stage.join("src/lib.rs"), cargo_lib(modules)?)?;

    // Archive and verify the crate.
    run_command(
        Command::new("cargo")
            .arg("package")
            .arg("--manifest-path")
            .arg(stage.join("Cargo.toml")),
        "cargo package",
    )?;
    // `cargo publish` takes the staged crate, not the archive.
    println!(
        "Packaged {} WESL module(s) into {}",
        modules.len(),
        stage
            .join(format!("target/package/nibe-{}.crate", metadata.version))
            .display()
    );
    println!(
        "To publish to crates.io, run:\n\n    cargo publish --manifest-path {}\n",
        shell_quote(&stage.join("Cargo.toml"))
    );
    Ok(())
}

fn cargo_manifest(metadata: &Metadata) -> String {
    format!(
        r#"[package]
name = "nibe"
version = "{version}"
edition = "2024"
license = "MIT OR Apache-2.0"
description = "{DESCRIPTION}"
readme = "README.md"
keywords = ["wesl", "wgsl", "shader", "gpu", "compute"]
categories = ["graphics", "rendering"]
include = ["/src", "/shaders", "/README.md", "/LICENSE-MIT", "/LICENSE-APACHE"]

[dependencies]
wesl = "{WESL_CRATE}"
"#,
        version = metadata.version,
    )
}

/// One node of the WESL module tree: a module's own source file, if any, and
/// its submodules by name.
#[derive(Default)]
struct ModuleNode {
    source: Option<PathBuf>,
    children: BTreeMap<String, ModuleNode>,
}

impl ModuleNode {
    /// Builds the tree for `modules`, given as paths relative to the library root.
    fn tree(modules: &[PathBuf]) -> Result<Self> {
        let mut root = Self::default();
        for module in modules {
            let mut node = &mut root;
            let module_path = module.with_extension("");
            for component in module_path.components() {
                let name = component
                    .as_os_str()
                    .to_str()
                    .with_context(|| format!("module path is not UTF-8: {}", module.display()))?;
                ensure!(
                    !name.is_empty()
                        && !name.starts_with(|c: char| c.is_ascii_digit())
                        && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '_'),
                    "module name `{name}` in {} is not a Rust identifier",
                    module.display()
                );
                node = node.children.entry(name.to_owned()).or_default();
            }
            node.source = Some(module.clone());
        }
        Ok(root)
    }
}

/// Renders `src/lib.rs` for the Cargo package. It exposes `nibe::nibe::PACKAGE`,
/// the shape the `wesl` crate's package generator gives dependency crates, and
/// reads each module's source with `include_str!` from the staged `shaders/`.
fn cargo_lib(modules: &[PathBuf]) -> Result<String> {
    let tree = ModuleNode::tree(modules)?;
    let mut out = String::new();

    // Crate docs and the package root.
    out.push_str(
        "//! The Nibe WESL shader library, packaged for the Rust [`wesl`] crate.\n\
         //!\n\
         //! Add [`nibe::nibe::PACKAGE`](nibe::PACKAGE) to the compiler's dependencies, then import Nibe\n\
         //! modules from your shaders as `nibe::...`:\n\
         //!\n\
         //! ```no_run\n\
         //! let mut compiler = wesl::Compiler::default();\n\
         //! compiler.options.dependencies.push(&nibe::nibe::PACKAGE);\n\
         //! let wgsl = compiler.compile(\"src/shaders/main.wesl\").unwrap().to_string();\n\
         //! ```\n\
         \n\
         // Generated by `nibe package cargo`. Do not edit.\n\
         \n\
         /// The `nibe` WESL package and its module tree.\n\
         pub mod nibe {\n\
         \x20   /// The Nibe package. Add it to `wesl::CompileOptions::dependencies`, or\n\
         \x20   /// register it with `add_package` on a `wesl` resolver.\n\
         \x20   pub static PACKAGE: wesl::package::StaticPackage = wesl::package::StaticPackage {\n\
         \x20       crate_name: \"nibe\",\n\
         \x20       root: &MODULE,\n\
         \x20       dependencies: &[],\n\
         \x20   };\n\n",
    );
    write_module(&mut out, "nibe", &tree, &[], 1)?;
    out.push_str("}\n");
    Ok(out)
}

/// Appends the `MODULE` static for `node` and a nested `mod` for each child.
/// `path` is the module path below `nibe`; `depth` is the indentation level.
fn write_module(
    out: &mut String,
    name: &str,
    node: &ModuleNode,
    path: &[&str],
    depth: usize,
) -> Result<()> {
    let indent = "    ".repeat(depth);
    let wesl_path = std::iter::once("nibe")
        .chain(path.iter().copied())
        .collect::<Vec<_>>()
        .join("::");

    // This module's own source and submodule list.
    let source = match &node.source {
        // `src/lib.rs` is one level below the staged `shaders/`.
        Some(file) => format!(
            "include_str!(\"../shaders/{}\")",
            file.to_str().unwrap().replace('\\', "/")
        ),
        None => "\"\"".to_owned(),
    };
    let submodules = node
        .children
        .keys()
        .map(|child| format!("&r#{child}::MODULE"))
        .collect::<Vec<_>>()
        .join(", ");
    writeln!(out, "{indent}/// Source of the WESL module `{wesl_path}`.")?;
    writeln!(
        out,
        "{indent}pub static MODULE: wesl::package::StaticPackageModule = \
         wesl::package::StaticPackageModule {{"
    )?;
    writeln!(out, "{indent}    name: \"{name}\",")?;
    writeln!(out, "{indent}    source: {source},")?;
    writeln!(out, "{indent}    submodules: &[{submodules}],")?;
    writeln!(out, "{indent}}};")?;

    // One nested Rust module per submodule.
    for (child, child_node) in &node.children {
        let child_path = path
            .iter()
            .copied()
            .chain([child.as_str()])
            .collect::<Vec<_>>();
        writeln!(out)?;
        writeln!(out, "{indent}/// The WESL module `{wesl_path}::{child}`.")?;
        writeln!(out, "{indent}pub mod r#{child} {{")?;
        write_module(out, child, child_node, &child_path, depth + 1)?;
        writeln!(out, "{indent}}}")?;
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// npm

/// Stages the `nibe` npm package in `out/npm`, bundles it with
/// `wesl-packager`, and archives it into `out` with `npm pack`.
fn npm(root: &Path, metadata: &Metadata, modules: &[PathBuf], out: &Path) -> Result<()> {
    require_node()?;
    let stage = out.join("npm");

    // Stage the shaders and manifests. package.json must already export
    // `./*` so the packager can resolve imports between Nibe's own modules.
    fresh_dir(&stage)?;
    stage_common(root, modules, &stage)?;
    fs::write(stage.join("package.json"), npm_manifest(metadata))?;
    fs::write(
        stage.join("wesl.toml"),
        format!(
            "edition = \"{}\"\npackage-manager = \"npm\"\nroot = \"shaders\"\n",
            metadata.edition
        ),
    )?;

    // Bundle each module, then confirm every module got a bundle.
    run_command(
        Command::new("npx")
            .args(["--yes", WESL_PACKAGER, "--multiBundle"])
            .current_dir(&stage),
        "wesl-packager",
    )?;
    let missing = modules
        .iter()
        .map(|module| {
            stage
                .join("dist")
                .join(module.with_extension(""))
                .join("weslBundle.js")
        })
        .filter(|bundle| !bundle.is_file())
        .collect::<Vec<_>>();
    ensure!(
        missing.is_empty(),
        "wesl-packager wrote no bundle for {} module(s), including {}",
        missing.len(),
        missing
            .first()
            .map(|p| p.display().to_string())
            .unwrap_or_default()
    );

    // Archive the package.
    run_command(
        Command::new("npm")
            .arg("pack")
            .arg("--pack-destination")
            .arg(out)
            .current_dir(&stage),
        "npm pack",
    )?;
    let archive = out.join(format!("nibe-{}.tgz", metadata.version));
    println!(
        "Packaged {} WESL module(s) into {}",
        modules.len(),
        archive.display()
    );
    println!(
        "To publish to npm, run:\n\n    npm publish {}\n",
        shell_quote(&archive)
    );
    Ok(())
}

/// Returns `path` as a POSIX shell word, single-quoted when it contains
/// anything beyond letters, digits, and `/._-+`.
fn shell_quote(path: &Path) -> String {
    let text = path.display().to_string();
    let plain = !text.is_empty()
        && text
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '/' | '.' | '_' | '-' | '+'));
    if plain {
        text
    } else {
        format!("'{}'", text.replace('\'', r"'\''"))
    }
}

fn npm_manifest(metadata: &Metadata) -> String {
    let files = std::iter::once("dist")
        .chain(LICENSE_FILES.iter().copied())
        .chain(["README.md"])
        .map(|file| format!("\"{file}\""))
        .collect::<Vec<_>>()
        .join(", ");
    format!(
        r#"{{
  "name": "nibe",
  "version": "{version}",
  "description": "{DESCRIPTION}",
  "license": "MIT OR Apache-2.0",
  "keywords": ["wesl", "wgsl", "shader", "webgpu", "gpu", "compute"],
  "type": "module",
  "files": [{files}],
  "exports": {{
    "./*": {{
      "types": "./dist/weslBundle.d.ts",
      "import": "./dist/*/weslBundle.js"
    }}
  }}
}}
"#,
        version = metadata.version,
    )
}

/// Fails unless `node` on `PATH` is at least [`MIN_NODE_MAJOR`].
fn require_node() -> Result<()> {
    let output = Command::new("node")
        .arg("--version")
        .output()
        .context("cannot run `node`; npm packaging needs Node.js 20 or later on PATH")?;
    let version = String::from_utf8_lossy(&output.stdout).trim().to_owned();
    let major = version
        .trim_start_matches('v')
        .split('.')
        .next()
        .and_then(|major| major.parse::<u32>().ok());
    match major {
        Some(major) if major >= MIN_NODE_MAJOR => Ok(()),
        _ => bail!(
            "npm packaging needs Node.js {MIN_NODE_MAJOR} or later for {WESL_PACKAGER}; `node --version` reports `{version}`"
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cargo_lib_nests_modules_and_includes_sources() {
        let modules = [
            "workgroup.wesl",
            "math/float/comparison.wesl",
            "math/integer.wesl",
        ]
        .map(PathBuf::from);
        let mut sorted = modules.to_vec();
        sorted.sort();
        let lib = cargo_lib(&sorted).unwrap();
        let body = lib.split_once("pub mod nibe {\n").unwrap().1;
        let expected = r#"    /// The Nibe package. Add it to `wesl::CompileOptions::dependencies`, or
    /// register it with `add_package` on a `wesl` resolver.
    pub static PACKAGE: wesl::package::StaticPackage = wesl::package::StaticPackage {
        crate_name: "nibe",
        root: &MODULE,
        dependencies: &[],
    };

    /// Source of the WESL module `nibe`.
    pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
        name: "nibe",
        source: "",
        submodules: &[&r#math::MODULE, &r#workgroup::MODULE],
    };

    /// The WESL module `nibe::math`.
    pub mod r#math {
        /// Source of the WESL module `nibe::math`.
        pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
            name: "math",
            source: "",
            submodules: &[&r#float::MODULE, &r#integer::MODULE],
        };

        /// The WESL module `nibe::math::float`.
        pub mod r#float {
            /// Source of the WESL module `nibe::math::float`.
            pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
                name: "float",
                source: "",
                submodules: &[&r#comparison::MODULE],
            };

            /// The WESL module `nibe::math::float::comparison`.
            pub mod r#comparison {
                /// Source of the WESL module `nibe::math::float::comparison`.
                pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
                    name: "comparison",
                    source: include_str!("../shaders/math/float/comparison.wesl"),
                    submodules: &[],
                };
            }
        }

        /// The WESL module `nibe::math::integer`.
        pub mod r#integer {
            /// Source of the WESL module `nibe::math::integer`.
            pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
                name: "integer",
                source: include_str!("../shaders/math/integer.wesl"),
                submodules: &[],
            };
        }
    }

    /// The WESL module `nibe::workgroup`.
    pub mod r#workgroup {
        /// Source of the WESL module `nibe::workgroup`.
        pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
            name: "workgroup",
            source: include_str!("../shaders/workgroup.wesl"),
            submodules: &[],
        };
    }
}
"#;
        assert_eq!(body, expected);
    }

    #[test]
    fn cargo_lib_merges_a_module_file_with_its_directory() {
        let modules = ["geom.wesl", "geom/aabb.wesl"].map(PathBuf::from);
        let lib = cargo_lib(&modules).unwrap();
        assert!(lib.contains(
            "name: \"geom\",\n            source: include_str!(\"../shaders/geom.wesl\"),\n            submodules: &[&r#aabb::MODULE],"
        ), "{lib}");
    }

    #[test]
    fn shell_quote_quotes_only_paths_that_need_it() {
        assert_eq!(
            shell_quote(Path::new("/opt/nibe/target/nibe-0.1.0.tgz")),
            "/opt/nibe/target/nibe-0.1.0.tgz"
        );
        assert_eq!(
            shell_quote(Path::new("/my work/nibe.tgz")),
            "'/my work/nibe.tgz'"
        );
        assert_eq!(shell_quote(Path::new("/it's/x")), r"'/it'\''s/x'");
    }

    #[test]
    fn cargo_lib_rejects_names_that_are_not_identifiers() {
        let error = cargo_lib(&[PathBuf::from("math/2d.wesl")]).unwrap_err();
        assert!(error.to_string().contains("`2d`"), "{error}");
    }
}
