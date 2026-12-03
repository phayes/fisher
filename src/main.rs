//! Generate, document, validate, and test the Nibe WESL shader library.
//!
//! Run `nibe --help` for commands. The reusable shader test API is in [`mod@test`].

mod check;
mod cli;
mod doc;
mod emit;
mod generate;
mod literal;
mod package;
mod query;
mod repository;
mod scratch;
mod shader;
pub mod test;
mod test_command;
mod tint;
mod types;
mod variant;
#[cfg(test)]
mod workgroup_tests;

use clap::Parser;
use cli::{Cli, Command};

/// The library's package name: shaders import it as `nibe_gpu::...`, and it is
/// published under this name on crates.io and npm.
const LIBRARY_PACKAGE: &str = "nibe_gpu";

fn main() -> anyhow::Result<()> {
    let cli = Cli::parse();
    let root = repository::discover(&std::env::current_dir()?)?;
    match cli.command {
        Command::Generate => generate::run(&root),
        Command::Doc => doc::run(&root),
        Command::Check { tint } => {
            // Reject an unusable Tint before the slower Naga checks run.
            let tint = tint.map(tint::Tint::new).transpose()?;
            check::run(&root)?;
            match tint {
                Some(tint) => tint.check(&root),
                None => Ok(()),
            }
        }
        Command::Test { filters, verbose } => test_command::run(&root, &filters, verbose),
        Command::EmitWgsl { dir } => emit::command(&root, &dir),
        Command::Package { target } => package::run(&root, target),
    }
}
