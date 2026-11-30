use clap::{Parser, Subcommand};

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
    Test,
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
