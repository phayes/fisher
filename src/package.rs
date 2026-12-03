use anyhow::{Context, Result, bail, ensure};
use minijinja::{AutoEscape, Environment, UndefinedBehavior, context};
use serde::Serialize;
use std::{
    collections::BTreeMap,
    fs,
    path::{Path, PathBuf},
    process::Command,
};

use crate::cli::PackageTarget;

use crate::LIBRARY_PACKAGE as PACKAGE_NAME;

/// License files copied into both packages.
const LICENSE_FILES: &[&str] = &["LICENSE-MIT", "LICENSE-APACHE"];

/// README shipped in both packages.
const README: &str = include_str!("package/README.md");

/// Templates for the generated package files, by name.
const TEMPLATES: &[(&str, &str)] = &[
    ("metadata.j2", include_str!("package/metadata.j2")),
    ("Cargo.toml.j2", include_str!("package/Cargo.toml.j2")),
    ("lib.rs.j2", include_str!("package/lib.rs.j2")),
    ("package.json.j2", include_str!("package/package.json.j2")),
    ("wesl.toml.j2", include_str!("package/wesl.toml.j2")),
];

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
#[derive(Serialize)]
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

/// Renders the package template `name` with the variables in `extra`, plus the
/// package `name` and its `licenses`.
fn render(name: &str, extra: minijinja::Value) -> Result<String> {
    let mut env = Environment::new();
    env.set_undefined_behavior(UndefinedBehavior::Strict);
    env.set_keep_trailing_newline(true);
    // The templates write TOML, JSON, and Rust, so nothing is escaped.
    env.set_auto_escape_callback(|_| AutoEscape::None);
    for (template, source) in TEMPLATES {
        env.add_template(template, source)?;
    }
    let context = context! {
        name => PACKAGE_NAME,
        licenses => LICENSE_FILES,
        ..extra
    };
    env.get_template(name)?
        .render(context)
        .with_context(|| format!("rendering src/package/{name}"))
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
    fs::write(
        stage.join("Cargo.toml"),
        render("Cargo.toml.j2", minijinja::Value::from_serialize(metadata))?,
    )?;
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
            .join(format!(
                "target/package/{PACKAGE_NAME}-{}.crate",
                metadata.version
            ))
            .display()
    );
    println!(
        "To publish to crates.io, run:\n\n    cargo publish --manifest-path {}\n",
        shell_quote(&stage.join("Cargo.toml"))
    );
    Ok(())
}

/// One WESL module, as `lib.rs.j2` reads it.
#[derive(Default, Serialize)]
struct Module {
    /// The module's source file relative to `shaders/`, using `/`, if it has one.
    source: Option<String>,
    /// Submodules by name.
    children: BTreeMap<String, Module>,
}

impl Module {
    /// Builds the package's root module from `modules`, given as paths relative
    /// to the library root. A file and a directory with the same stem are the
    /// same module. Fails if a module name is not a Rust identifier.
    fn tree(modules: &[PathBuf]) -> Result<Self> {
        let mut root = Self::default();
        for module in modules {
            let mut node = &mut root;
            for component in module.with_extension("").components() {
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
            node.source = Some(module.to_str().unwrap().replace('\\', "/"));
        }
        Ok(root)
    }
}

/// Renders `src/lib.rs` for the Cargo package. It exposes
/// `<name>::<name>::PACKAGE` and reads each module's source with `include_str!`
/// from the staged `shaders/`. Fails if a module name is not a Rust identifier.
fn cargo_lib(modules: &[PathBuf]) -> Result<String> {
    let root = Module::tree(modules)?;
    render("lib.rs.j2", context! { root })
}

// ---------------------------------------------------------------------------
// npm

/// Stages the npm package in `out/npm`, bundles it with `wesl-packager`, and
/// archives it into `out` with `npm pack`.
fn npm(root: &Path, metadata: &Metadata, modules: &[PathBuf], out: &Path) -> Result<()> {
    require_node()?;
    let stage = out.join("npm");

    // Stage the shaders and manifests. package.json must already export
    // `./*` so the packager can resolve imports between Nibe's own modules.
    fresh_dir(&stage)?;
    stage_common(root, modules, &stage)?;
    // wesl-js cannot parse visibility keywords and treats every declaration as
    // public, so removing them leaves the npm sources meaning the same thing.
    for module in modules {
        let path = stage.join("shaders").join(module);
        let source = fs::read_to_string(&path)?;
        fs::write(&path, strip_visibility(&source))?;
    }
    let metadata_value = minijinja::Value::from_serialize(metadata);
    fs::write(
        stage.join("package.json"),
        render("package.json.j2", metadata_value.clone())?,
    )?;
    fs::write(
        stage.join("wesl.toml"),
        render("wesl.toml.j2", metadata_value)?,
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
    let archive = out.join(format!("{PACKAGE_NAME}-{}.tgz", metadata.version));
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

/// Returns `source` with the `public` and `private` keywords removed from every
/// declaration and import, leaving the rest of each line unchanged. Lines that
/// start with a comment are left alone.
fn strip_visibility(source: &str) -> String {
    const DECLARATIONS: &[&str] = &[
        "fn", "struct", "const", "override", "var", "alias", "import",
    ];
    let mut out = String::with_capacity(source.len());
    for line in source.split_inclusive('\n') {
        if line.trim_start().starts_with("//") {
            out.push_str(line);
            continue;
        }

        // Copy the line, skipping each keyword that starts a word and is
        // followed by a space and a declaration keyword.
        let mut rest = line;
        let mut at_word_start = true;
        while !rest.is_empty() {
            let keyword = ["public ", "private "]
                .into_iter()
                .find(|keyword| rest.starts_with(keyword));
            if let Some(keyword) = keyword.filter(|_| at_word_start) {
                let after = &rest[keyword.len()..];
                let declares = DECLARATIONS.iter().any(|declaration| {
                    after.strip_prefix(declaration).is_some_and(|tail| {
                        !tail.starts_with(|c: char| c.is_ascii_alphanumeric() || c == '_')
                    })
                });
                if declares {
                    rest = after;
                    continue;
                }
            }
            let c = rest.chars().next().unwrap();
            at_word_start = !(c.is_ascii_alphanumeric() || c == '_');
            out.push(c);
            rest = &rest[c.len_utf8()..];
        }
    }
    out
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
        let body = lib.split_once("pub mod nibe_gpu {\n").unwrap().1;
        let expected = r#"    /// The Nibe package. Add it to `wesl::CompileOptions::dependencies`, or
    /// register it with `add_package` on a `wesl` resolver.
    pub static PACKAGE: wesl::package::StaticPackage = wesl::package::StaticPackage {
        crate_name: "nibe_gpu",
        root: &MODULE,
        dependencies: &[],
    };

    /// Source of the WESL module `nibe_gpu`.
    pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
        name: "nibe_gpu",
        source: "",
        submodules: &[&r#math::MODULE, &r#workgroup::MODULE],
    };

    /// The WESL module `nibe_gpu::math`.
    pub mod r#math {
        /// Source of the WESL module `nibe_gpu::math`.
        pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
            name: "math",
            source: "",
            submodules: &[&r#float::MODULE, &r#integer::MODULE],
        };

        /// The WESL module `nibe_gpu::math::float`.
        pub mod r#float {
            /// Source of the WESL module `nibe_gpu::math::float`.
            pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
                name: "float",
                source: "",
                submodules: &[&r#comparison::MODULE],
            };

            /// The WESL module `nibe_gpu::math::float::comparison`.
            pub mod r#comparison {
                /// Source of the WESL module `nibe_gpu::math::float::comparison`.
                pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
                    name: "comparison",
                    source: include_str!("../shaders/math/float/comparison.wesl"),
                    submodules: &[],
                };
            }
        }

        /// The WESL module `nibe_gpu::math::integer`.
        pub mod r#integer {
            /// Source of the WESL module `nibe_gpu::math::integer`.
            pub static MODULE: wesl::package::StaticPackageModule = wesl::package::StaticPackageModule {
                name: "integer",
                source: include_str!("../shaders/math/integer.wesl"),
                submodules: &[],
            };
        }
    }

    /// The WESL module `nibe_gpu::workgroup`.
    pub mod r#workgroup {
        /// Source of the WESL module `nibe_gpu::workgroup`.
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
    fn strip_visibility_removes_keywords_from_declarations_only() {
        let source = "//! A public domain note: public fn in prose stays.\n\
            public import nibe_gpu::workgroup::{WORKGROUP_SIZE, WorkgroupContext};\n\
            @if(subgroups)\n\
            public import nibe_gpu::bits::mask;\n\
            /// Keep public fn here too.\n\
            public struct Pair { republic: u32, public_count: u32 }\n\
            @must_use public fn f(publicity: u32) -> u32 { return publicity; } // public fn\n\
            public const LIMIT = 3u;\n\
            public override SIZE: u32 = 1u;\n\
            public var<workgroup> scratch: array<u32, 4>;\n\
            private alias Index = u32;\n\
            fn public_helper() {}\n";
        let expected = "//! A public domain note: public fn in prose stays.\n\
            import nibe_gpu::workgroup::{WORKGROUP_SIZE, WorkgroupContext};\n\
            @if(subgroups)\n\
            import nibe_gpu::bits::mask;\n\
            /// Keep public fn here too.\n\
            struct Pair { republic: u32, public_count: u32 }\n\
            @must_use fn f(publicity: u32) -> u32 { return publicity; } // fn\n\
            const LIMIT = 3u;\n\
            override SIZE: u32 = 1u;\n\
            var<workgroup> scratch: array<u32, 4>;\n\
            alias Index = u32;\n\
            fn public_helper() {}\n";
        assert_eq!(strip_visibility(source), expected);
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
