use clap::{Parser, Subcommand};
use std::path::PathBuf;

/// Arguments for the `nibe` command. Parse with [`Parser::parse`].
#[derive(Parser)]
#[command(name = "nibe", version, about = "WESL standard library tooling")]
pub struct Cli {
    /// Operation to perform in the discovered repository.
    #[command(subcommand)]
    pub command: Command,
}

/// Operations available from the command line.
#[derive(Subcommand)]
pub enum Command {
    /// Render the templates into shaders/.
    Generate,
    /// Generate Markdown API reference documentation in docs/lib/.
    Doc,
    /// Check generated sources, scratch contracts, shader tests, and consumer
    /// fixtures without a GPU.
    Check {
        /// Also compile every exported shader with Tint, the WGSL compiler in
        /// Chrome and Dawn, which rejects some shaders Naga accepts. Give the
        /// path to a `tint` executable built from Dawn, or omit it to run
        /// `tint` from PATH.
        #[arg(long, value_name = "PATH", num_args = 0..=1, default_missing_value = "tint")]
        tint: Option<PathBuf>,
    },
    /// Run shader tests from the current templates. Requires a GPU adapter.
    /// Prints failures, skips, and totals; passing tests are listed only with
    /// `--verbose`.
    Test {
        /// Run only tests whose name contains one of these strings, as in
        /// `cargo test`. A name is the module path under `src/shaders/`
        /// followed by the function, such as `hash::integer::test_pcg_zero`.
        /// With no filters, every test runs.
        filters: Vec<String>,
        /// Also list every passing test.
        #[arg(short, long)]
        verbose: bool,
    },
    /// Export every library module, consumer fixture, and shader test as WGSL
    /// with imports resolved, ready for another shader compiler to check.
    /// Includes versions with and without subgroup operations, which let smaller
    /// groups of shader invocations cooperate. Requires no GPU.
    EmitWgsl {
        /// Output directory, created if missing. Relative paths start from the
        /// current directory. Use a new or empty directory: matching files are
        /// overwritten, but other files are left in place.
        dir: PathBuf,
    },
    /// Check the library, then build the `nibe` WESL package for Cargo or npm
    /// under target/nibe-package/. Nothing is published; the command prints
    /// how to publish the result.
    Package {
        /// Package manager to build for.
        #[command(subcommand)]
        target: PackageTarget,
    },
}

/// Package managers `nibe package` can build for.
#[derive(Clone, Copy, Subcommand)]
pub enum PackageTarget {
    /// Build a crate that exposes the shaders to the Rust `wesl` crate, and
    /// archive it with `cargo package`.
    Cargo,
    /// Bundle the shaders with wesl-packager and archive them with `npm pack`.
    /// Needs Node.js 20 or later and network access for `npx`.
    Npm,
}
