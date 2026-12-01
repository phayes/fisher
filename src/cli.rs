use clap::{Parser, Subcommand};
use std::path::PathBuf;

/// Arguments for the `fisher` command. Parse with [`Parser::parse`].
#[derive(Parser)]
#[command(name = "fisher", version, about = "WESL standard library tooling")]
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
    Check,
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
    /// Package consumer libraries (reserved; not implemented yet).
    Package {
        /// Distribution format to validate before reporting packaging status.
        #[command(subcommand)]
        target: PackageTarget,
    },
}

/// Reserved distribution formats; neither currently produces a package.
#[derive(Clone, Copy, Subcommand)]
pub enum PackageTarget {
    /// Rust/Cargo distribution.
    Cargo,
    /// JavaScript/npm distribution.
    Npm,
}
