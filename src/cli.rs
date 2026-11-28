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
    /// Check that shaders/ matches the templates, then compile each shader in
    /// tests/shaders and check it with Naga (no GPU needed).
    Check,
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
