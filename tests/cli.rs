use std::{
    fs,
    path::Path,
    process::{Command, Output},
};
use tempfile::TempDir;

fn fixture() -> TempDir {
    let temp = tempfile::tempdir().unwrap();
    let source = Path::new(env!("CARGO_MANIFEST_DIR"));
    for name in [
        "Cargo.toml",
        "wesl.toml",
        "src/types.toml",
        "src/shaders/math/integer.wesl.j2",
        "src/shaders/compute/reduce.wesl.j2",
        "tests/shaders/integer.wesl",
        "tests/shaders/reduce.wesl",
    ] {
        let destination = temp.path().join(name);
        fs::create_dir_all(destination.parent().unwrap()).unwrap();
        fs::copy(source.join(name), destination).unwrap();
    }
    temp
}

fn run(root: &Path, args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_fisher"))
        .current_dir(root)
        .args(args)
        .output()
        .unwrap()
}

fn success(output: Output) {
    assert!(
        output.status.success(),
        "stdout: {}\nstderr: {}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    );
}

#[test]
fn generation_is_deterministic_and_removes_stale_files() {
    let repo = fixture();
    success(run(repo.path(), &["generate"]));
    let generated = repo.path().join("shaders/math/integer.wesl");
    let content = fs::read(&generated).unwrap();
    let modified = fs::metadata(&generated).unwrap().modified().unwrap();
    fs::write(repo.path().join("shaders/obsolete.wesl"), "stale").unwrap();
    success(run(&repo.path().join("src/shaders/math"), &["generate"]));
    assert_eq!(content, fs::read(&generated).unwrap());
    assert_eq!(
        modified,
        fs::metadata(&generated).unwrap().modified().unwrap()
    );
    assert!(!repo.path().join("shaders/obsolete.wesl").exists());
    success(run(repo.path(), &["check"]));
}

#[test]
fn freshness_checks_do_not_mutate_sources_and_packaging_fails_closed() {
    let repo = fixture();
    success(run(repo.path(), &["generate"]));
    for target in ["cargo", "npm"] {
        let output = run(repo.path(), &["package", target]);
        assert!(!output.status.success());
        assert!(String::from_utf8_lossy(&output.stderr).contains("not implemented"));
        assert!(!repo.path().join("dist").exists());
    }
    let generated = repo.path().join("shaders/math/integer.wesl");
    fs::write(&generated, "stale").unwrap();
    for args in [
        vec!["check"],
        vec!["package", "cargo"],
        vec!["package", "npm"],
    ] {
        let output = run(repo.path(), &args);
        assert!(!output.status.success());
        assert!(String::from_utf8_lossy(&output.stderr).contains("stale"));
        assert_eq!(fs::read_to_string(&generated).unwrap(), "stale");
    }
}

#[test]
fn undefined_template_variables_leave_outputs_intact() {
    let repo = fixture();
    success(run(repo.path(), &["generate"]));
    let generated = repo.path().join("shaders/math/integer.wesl");
    let original = fs::read(&generated).unwrap();
    fs::write(
        repo.path().join("src/shaders/broken.wesl.j2"),
        "{{ missing }}",
    )
    .unwrap();
    assert!(!run(repo.path(), &["generate"]).status.success());
    assert_eq!(original, fs::read(generated).unwrap());
    assert!(!repo.path().join("shaders/broken.wesl").exists());
}

#[test]
fn includes_are_root_relative_and_not_emitted() {
    let repo = fixture();
    fs::write(repo.path().join("src/shaders/shared.j2"), "// included\r\n").unwrap();
    fs::write(
        repo.path().join("src/shaders/math/example.wesl.j2"),
        "{% include 'shared.j2' %}",
    )
    .unwrap();
    success(run(repo.path(), &["generate"]));
    let generated = fs::read_to_string(repo.path().join("shaders/math/example.wesl")).unwrap();
    assert!(generated.contains("// included\n"));
    assert!(!generated.contains('\r'));
    assert!(!repo.path().join("shaders/shared").exists());
}

#[test]
fn invalid_and_duplicate_types_are_rejected() {
    for invalid in [
        "bits = 16",
        "lanes = 0",
        "wgsl = \"wrong\"",
        "zero = \"wrong\"",
    ] {
        let repo = fixture();
        let path = repo.path().join("src/types.toml");
        let source = fs::read_to_string(&path).unwrap();
        let key = invalid.split(" = ").next().unwrap();
        let old = source
            .lines()
            .find(|line| line.starts_with(&format!("{key} =")))
            .unwrap();
        fs::write(path, source.replacen(old, invalid, 1)).unwrap();
        assert!(
            !run(repo.path(), &["generate"]).status.success(),
            "accepted {invalid}"
        );
    }
    let repo = fixture();
    let path = repo.path().join("src/types.toml");
    let source = fs::read_to_string(&path).unwrap();
    fs::write(path, format!("{source}\n[types.f32]\nwgsl = \"f32\"\n")).unwrap();
    assert!(!run(repo.path(), &["generate"]).status.success());
}

#[test]
fn invalid_shader_fails_validation() {
    let repo = fixture();
    success(run(repo.path(), &["generate"]));
    fs::write(
        repo.path().join("tests/shaders/invalid.wesl"),
        "@compute @workgroup_size(1) fn main() { let x: u32 = vec2f(1.0); }",
    )
    .unwrap();
    assert!(!run(repo.path(), &["check"]).status.success());
}

#[test]
fn help_works_outside_repository_and_commands_fail_clearly() {
    let outside = tempfile::tempdir().unwrap();
    success(run(outside.path(), &["--help"]));
    let output = run(outside.path(), &["generate"]);
    assert!(!output.status.success());
    assert!(String::from_utf8_lossy(&output.stderr).contains("not inside a Fisher repository"));
}

#[cfg(unix)]
#[test]
fn symlinks_cannot_redirect_generated_writes() {
    let repo = fixture();
    let outside = tempfile::tempdir().unwrap();
    std::os::unix::fs::symlink(outside.path(), repo.path().join("shaders")).unwrap();
    assert!(!run(repo.path(), &["generate"]).status.success());
    assert_eq!(fs::read_dir(outside.path()).unwrap().count(), 0);
}
