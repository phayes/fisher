use anyhow::{Context, Result, ensure};
use minijinja::{Environment, UndefinedBehavior, context};
use std::{
    collections::BTreeMap,
    fs,
    path::{Path, PathBuf},
};
use tempfile::TempDir;
use walkdir::WalkDir;

use crate::types::Registry;

pub fn files(root: &Path) -> Result<Vec<PathBuf>> {
    let mut files = Vec::new();
    if !root.try_exists()? {
        return Ok(files);
    }
    for entry in WalkDir::new(root).follow_links(false).sort_by_file_name() {
        let entry = entry?;
        ensure!(
            !entry.file_type().is_symlink(),
            "symlinks are not supported: {}",
            entry.path().display()
        );
        if entry.file_type().is_file() {
            files.push(entry.path().strip_prefix(root)?.to_owned());
        }
    }
    Ok(files)
}

pub fn render(root: &Path) -> Result<TempDir> {
    let registry = Registry::load(&root.join("src/types.toml"))?;
    let source = root.join("src/shaders");
    let mut env = Environment::new();
    crate::literal::register(&mut env, &registry);
    crate::query::register(&mut env, &registry);
    env.set_undefined_behavior(UndefinedBehavior::Strict);
    env.set_keep_trailing_newline(true);
    let mut outputs = BTreeMap::new();
    for path in files(&source)? {
        let name = path
            .to_str()
            .context("template paths must be UTF-8")?
            .replace('\\', "/");
        if name.ends_with(".j2") {
            let text = fs::read_to_string(source.join(&path))?
                .replace("\r\n", "\n")
                .replace('\r', "\n");
            env.add_template_owned(name.clone(), text)?;
            if let Some(output) = name.strip_suffix(".wesl.j2") {
                ensure!(
                    outputs.insert(format!("{output}.wesl"), name).is_none(),
                    "duplicate output path"
                );
            }
        }
    }
    ensure!(!outputs.is_empty(), "no .wesl.j2 templates found");
    let stage = tempfile::tempdir()?;
    let context = context! {
        named_types => registry.types,
        workgroup_sizes => [32, 64, 128, 256],
    };
    for (output, template) in outputs {
        let rendered = env
            .get_template(&template)?
            .render(&context)
            .with_context(|| format!("rendering {template}"))?;
        let content = format!(
            "// Generated from src/shaders/{template}. Do not edit.\n{}\n",
            rendered.trim_end()
        );
        let destination = stage.path().join(output);
        fs::create_dir_all(destination.parent().unwrap())?;
        fs::write(destination, content)?;
    }
    Ok(stage)
}

pub fn check(root: &Path) -> Result<()> {
    let stage = render(root)?;
    let output = root.join("shaders");
    let expected = files(stage.path())?;
    ensure!(
        expected == files(&output)?,
        "generated file set is stale; run fisher generate"
    );
    for path in expected {
        ensure!(
            fs::read(stage.path().join(&path))? == fs::read(output.join(&path))?,
            "{} is stale; run fisher generate",
            path.display()
        );
    }
    Ok(())
}

pub fn run(root: &Path) -> Result<()> {
    // Finish all rendering and path validation before modifying the output.
    let stage = render(root)?;
    let output = root.join("shaders");
    let existing = files(&output)?;
    let expected = files(stage.path())?;
    for path in &expected {
        let content = fs::read(stage.path().join(path))?;
        let destination = output.join(path);
        if destination.is_file() && fs::read(&destination)? == content {
            continue;
        }
        fs::create_dir_all(destination.parent().unwrap())?;
        fs::write(destination, content)?;
    }
    for path in existing {
        if !expected.contains(&path) {
            fs::remove_file(output.join(path))?;
        }
    }
    println!("Generated {} WESL modules.", expected.len());
    Ok(())
}
