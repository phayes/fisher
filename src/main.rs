//! Generate, document, validate, and test the Taadle WESL shader library.
//!
//! Run `taadle --help` for commands. The reusable shader test API is in [`mod@test`].

mod check;
mod cli;
#[cfg(test)]
mod compute_config_tests;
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
mod types;
mod variant;

use clap::Parser;
use cli::{Cli, Command};

fn main() -> anyhow::Result<()> {
    let cli = Cli::parse();
    let root = repository::discover(&std::env::current_dir()?)?;
    match cli.command {
        Command::Generate => generate::run(&root),
        Command::Doc => doc::run(&root),
        Command::Check => check::run(&root),
        Command::Test { filters, verbose } => test_command::run(&root, &filters, verbose),
        Command::EmitWgsl { dir } => emit::command(&root, &dir),
        Command::Package { target } => package::run(&root, target),
    }
}
