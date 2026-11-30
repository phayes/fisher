mod check;
mod cli;
#[cfg(test)]
mod compute_config_tests;
mod generate;
mod literal;
mod package;
mod query;
mod repository;
mod shader;
pub mod test;
mod test_command;
mod types;

use clap::Parser;
use cli::{Cli, Command};

fn main() -> anyhow::Result<()> {
    let cli = Cli::parse();
    let root = repository::discover(&std::env::current_dir()?)?;
    match cli.command {
        Command::Generate => generate::run(&root),
        Command::Check => check::run(&root),
        Command::Test => test_command::run(&root),
        Command::Package { target } => package::run(&root, target),
    }
}
