mod check;
mod cli;
#[cfg(test)]
mod compute_config_tests;
mod doc;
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
        Command::Test => test_command::run(&root),
        Command::Package { target } => package::run(&root, target),
    }
}
