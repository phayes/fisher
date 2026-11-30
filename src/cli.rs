use clap::{Parser, Subcommand};

#[derive(Parser)]
#[command(name = "fisher", version, about = "WESL standard library tooling")]
pub struct Cli {
    #[command(subcommand)]
    pub command: Command,
}

#[derive(Subcommand)]
pub enum Command {
    /// Render the templates into shaders/.
    Generate,
    /// Generate Markdown API reference documentation in docs/lib/.
    Doc,
    /// Check that shaders/ matches the templates, then compile each shader in
    /// tests/shaders and check it with Naga (no GPU needed).
    Check,
    /// Render the library and the .test.wesl.j2 templates, then run every
    /// test_ function on the GPU (fails if no GPU is available).
    Test,
    /// Package consumer libraries (reserved; not implemented yet).
    Package {
        #[command(subcommand)]
        target: PackageTarget,
    },
}

#[derive(Clone, Copy, Subcommand)]
pub enum PackageTarget {
    Cargo,
    Npm,
}
