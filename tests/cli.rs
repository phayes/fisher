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
        "src/shaders/compute_config.wesl.j2",
        "src/shaders/scratch.wesl.j2",
        "tests/shaders/compute_config.wesl",
        "tests/shaders/compute_config_dimensional.wesl",
        "tests/shaders/reduce_sum_dimensional.wesl",
        "src/shaders/math/integer/division.wesl.j2",
        "src/shaders/math/integer/div_ceil.test.wesl.j2",
        "src/shaders/math/float/comparison.wesl.j2",
        "src/shaders/math/float/comparison.test.wesl.j2",
        "src/shaders/math/reduction/workgroup.wesl.j2",
        "src/shaders/math/reduction/workgroup.test.wesl.j2",
        "src/shaders/testing/f32_bits.j2",
        "src/shaders/testing/long_division.j2",
        "src/shaders/identity.j2",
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
    let generated = repo.path().join("shaders/math/integer/division.wesl");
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
    let mut math: Vec<_> = fs::read_dir(repo.path().join("shaders/math/integer"))
        .unwrap()
        .map(|entry| entry.unwrap().file_name())
        .collect();
    math.sort();
    assert_eq!(
        math,
        ["division.wesl"],
        "test templates must not be generated into shaders/"
    );
    success(run(repo.path(), &["check"]));
}

#[test]
fn check_and_test_reject_unsupported_signatures_without_a_gpu() {
    let repo = fixture();
    success(run(repo.path(), &["generate"]));
    for (body, message) in [
        (
            "fn test_missing() -> bool { return true; }",
            "test_missing: test functions require @expects(...)",
        ),
        (
            "fn test_missing_vector() -> vec2<bool> { return vec2(true); }",
            "test_missing_vector: test functions require @expects(...)",
        ),
        (
            "@expects(true) fn test_args(x: f32) -> bool { return x == 1.0; }",
            "test functions take no arguments, or one `lane: u32` argument",
        ),
        (
            "@expects(true) fn test_two_args(a: u32, b: u32) -> bool { return a == b; }",
            "test functions take no arguments, or one `lane: u32` argument",
        ),
        (
            "struct S { x: u32 }\n@expects(1u) fn test_struct() -> S { return S(1u); }",
            "unsupported test return type",
        ),
        (
            "fn helper() -> bool { return true; }",
            "has no test_ functions",
        ),
    ] {
        fs::write(repo.path().join("src/shaders/math/bad.test.wesl.j2"), body).unwrap();
        for command in ["check", "test"] {
            let output = run(repo.path(), &[command]);
            assert!(!output.status.success(), "{command} accepted {body}");
            let stderr = String::from_utf8_lossy(&output.stderr);
            assert!(stderr.contains(message), "{command} {body}: {stderr}");
        }
    }
}

#[test]
fn check_validates_test_templates_without_running_them() {
    let repo = fixture();
    success(run(repo.path(), &["generate"]));
    // A failing assertion still compiles, so check passes; a type error does not.
    let failing = repo.path().join("src/shaders/math/failing.test.wesl.j2");
    fs::write(
        &failing,
        "@expects(true) fn test_fails() -> bool { return false; }",
    )
    .unwrap();
    success(run(repo.path(), &["check"]));
    fs::write(
        &failing,
        "@expects(true) fn test_broken() -> bool { return 1u; }",
    )
    .unwrap();
    assert!(!run(repo.path(), &["check"]).status.success());
}

#[test]
fn test_runs_every_assertion_on_the_gpu() {
    let repo = fixture();
    success(run(repo.path(), &["test"]));
    fs::write(
        repo.path().join("src/shaders/math/mixed.test.wesl.j2"),
        "import fisher::compute_config::WORKGROUP_SIZE;
         @expects(mat2x2f(vec2f(1.0), vec2f(1.0)))
         fn test_pass_matrix() -> mat2x2f { return mat2x2f(vec2f(1.0), vec2f(1.0)); }
         @expects(vec3<bool>(true)) fn test_fail_mask() -> vec3<bool> { return vec3(true, false, true); }
         @expects(vec2f(1.0))
         fn test_fail_truncated() -> vec2f { return vec2f(1.0, 1.5); }
         @expects(1i)
         fn test_fail_int() -> i32 { return 2i; }
         @expects(true) fn test_pass_every_lane(lane: u32) -> bool { return lane < WORKGROUP_SIZE; }
         @expects(vec2<bool>(true)) fn test_fail_odd_lanes(lane: u32) -> vec2<bool> {
             return vec2(true, lane % 2u == 0u);
         }",
    )
    .unwrap();
    // Passing tests are listed only with `-v`.
    let output = run(repo.path(), &["test", "-v"]);
    assert!(!output.status.success());
    let stdout = String::from_utf8_lossy(&output.stdout);
    for line in [
        "PASS test_pass_matrix",
        "FAIL test_fail_mask (failed assertions [1] of 3)",
        "FAIL test_fail_truncated (failed assertions [1] of 2)",
        "FAIL test_fail_int (failed assertions [0] of 1)",
        "PASS test_pass_every_lane",
        "FAIL test_fail_odd_lanes (failed assertions [1] of 2 in 4 of 8 lanes: [1, 3, 5, 7])",
    ] {
        assert!(stdout.contains(line), "missing {line:?} in:\n{stdout}");
    }
    let sizes: Vec<u32> = stdout
        .lines()
        .filter_map(|line| line.strip_prefix("package::math::mixed [workgroup_size="))
        .map(|size| size.strip_suffix(']').unwrap().parse().unwrap())
        .collect();
    assert!(sizes.contains(&1) && sizes.contains(&256), "{stdout}");
    assert_eq!(
        stdout.matches("PASS test_pass_every_lane").count(),
        sizes.len(),
        "every lane must pass at every selected size: {stdout}"
    );
    // Three invocation-local failures, plus one odd-lane failure at each size > 1.
    let failures = 3 + sizes.iter().filter(|&&size| size > 1).count();
    assert!(
        stdout.contains(&format!(" passed, {failures} failed.")),
        "{stdout}"
    );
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
    let generated = repo.path().join("shaders/math/integer/division.wesl");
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
    let generated = repo.path().join("shaders/math/integer/division.wesl");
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
    fs::create_dir_all(repo.path().join("tests/shaders")).unwrap();
    fs::write(
        repo.path().join("tests/shaders/invalid.wesl"),
        "@compute @workgroup_size(1) fn main() { let x: u32 = vec2f(1.0); }",
    )
    .unwrap();
    assert!(!run(repo.path(), &["check"]).status.success());
}

// Read every file under `dir`, returning relative paths and contents sorted by path.
fn wgsl_files(dir: &Path) -> Vec<(String, String)> {
    let mut files: Vec<_> = walkdir::WalkDir::new(dir)
        .into_iter()
        .map(|entry| entry.unwrap())
        .filter(|entry| entry.file_type().is_file())
        .map(|entry| {
            let relative = entry.path().strip_prefix(dir).unwrap();
            (
                relative.to_string_lossy().replace('\\', "/"),
                fs::read_to_string(entry.path()).unwrap(),
            )
        })
        .collect();
    files.sort();
    files
}

#[test]
fn emit_wgsl_writes_every_module_fixture_and_test_in_both_modes() {
    let repo = fixture();
    let out = repo.path().join("out");
    let output = run(repo.path(), &["emit-wgsl", "out"]);
    assert!(String::from_utf8_lossy(&output.stdout).contains("Wrote 24 WGSL file(s)"));
    success(output);

    // Expect five library modules, three consumer fixtures, and four test
    // modules in each mode. `div_ceil` tests include both single-invocation tests
    // and tests with a `lane` argument, so they produce one module of each kind.
    let files = wgsl_files(&out);
    let names: Vec<&str> = files.iter().map(|(name, _)| name.as_str()).collect();
    let per_mode = [
        "fixtures/compute_config.wgsl",
        "fixtures/compute_config_dimensional.wgsl",
        "fixtures/reduce_sum_dimensional.wgsl",
        "library/compute_config.wgsl",
        "library/math/float/comparison.wgsl",
        "library/math/integer/division.wgsl",
        "library/math/reduction/workgroup.wgsl",
        "library/scratch.wgsl",
        "tests/math/float/comparison.invocation.wgsl",
        "tests/math/integer/div_ceil.invocation.wgsl",
        "tests/math/integer/div_ceil.workgroup_size=64.wgsl",
        "tests/math/reduction/workgroup.workgroup_size=64.wgsl",
    ];
    let expected: Vec<String> = ["plain", "subgroups"]
        .iter()
        .flat_map(|mode| per_mode.iter().map(move |name| format!("{mode}/{name}")))
        .collect();
    assert_eq!(names, expected);

    // Enabling subgroups must include the subgroup reduction builtin and its
    // subgroup inputs; disabling subgroups must exclude both.
    let content = |name: &str| &files.iter().find(|(file, _)| file == name).unwrap().1;
    let reduction = "library/math/reduction/workgroup.wgsl";
    assert!(!content(&format!("plain/{reduction}")).contains("subgroupAdd("));
    assert!(content(&format!("subgroups/{reduction}")).contains("subgroupAdd("));
    let fixture = "fixtures/reduce_sum_dimensional.wgsl";
    assert!(!content(&format!("plain/{fixture}")).contains("@builtin(num_subgroups)"));
    assert!(content(&format!("subgroups/{fixture}")).contains("@builtin(num_subgroups)"));

    // Check the functions that start shader execution: the reduction fixture
    // has one, and the library has none. Workgroup test entry points use size 64;
    // tests without a workgroup argument use size 1.
    assert_eq!(
        content(&format!("plain/{fixture}"))
            .matches("@compute")
            .count(),
        1
    );
    assert!(!content(&format!("plain/{reduction}")).contains("@compute"));
    let tests = content("plain/tests/math/reduction/workgroup.workgroup_size=64.wgsl");
    assert!(tests.contains("@compute @workgroup_size(64)"));
    assert_eq!(
        tests.matches("@compute").count(),
        tests.matches("@compute @workgroup_size(64)").count()
    );
    assert!(tests.contains("fn test_reduce_sum_lane_indices_u32("));
    assert!(
        content("plain/tests/math/integer/div_ceil.invocation.wgsl")
            .contains("@compute @workgroup_size(1)")
    );

    // Repeating the command preserves file names. Declaration order can vary
    // when imports are resolved, so compare names rather than file contents.
    success(run(repo.path(), &["emit-wgsl", "out"]));
    let again = wgsl_files(&out);
    let names_again: Vec<&str> = again.iter().map(|(name, _)| name.as_str()).collect();
    assert_eq!(names_again, expected);
}

#[test]
fn emit_wgsl_fails_when_a_shader_does_not_link() {
    let repo = fixture();
    fs::write(
        repo.path().join("tests/shaders/missing_import.wesl"),
        "import fisher::no_such_module::nothing;\n@compute @workgroup_size(1) fn main() { nothing(); }",
    )
    .unwrap();
    let output = run(repo.path(), &["emit-wgsl", "out"]);
    assert!(!output.status.success());
    assert!(String::from_utf8_lossy(&output.stderr).contains("missing_import"));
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
fn symlinks_cannot_redirect_emitted_writes() {
    use std::os::unix::fs::symlink;
    // Try a symbolic link at each kind of output path: the output directory,
    // a nested directory, and a shader file. Each points outside the output tree.
    for case in ["output directory", "inner directory", "file"] {
        let repo = fixture();
        let outside = tempfile::tempdir().unwrap();
        let out = repo.path().join("out");
        let target = outside.path().join("target.wgsl");
        match case {
            "output directory" => symlink(outside.path(), &out).unwrap(),
            "inner directory" => {
                fs::create_dir_all(out.join("plain")).unwrap();
                symlink(outside.path(), out.join("plain/library")).unwrap();
            }
            _ => {
                fs::create_dir_all(out.join("plain/library")).unwrap();
                fs::write(&target, "untouched").unwrap();
                symlink(&target, out.join("plain/library/scratch.wgsl")).unwrap();
            }
        }
        let output = run(repo.path(), &["emit-wgsl", "out"]);
        assert!(!output.status.success(), "{case}");
        assert!(
            String::from_utf8_lossy(&output.stderr).contains("symlinks are not supported"),
            "{case}"
        );

        // Check that the outside directory is unchanged, including the existing
        // file in the file-link case, and that no `subgroups` directory was created.
        let outside_files: Vec<_> = fs::read_dir(outside.path())
            .unwrap()
            .map(|entry| entry.unwrap().file_name())
            .collect();
        if case == "file" {
            assert_eq!(outside_files, ["target.wgsl"], "{case}");
            assert_eq!(fs::read_to_string(&target).unwrap(), "untouched", "{case}");
        } else {
            assert!(outside_files.is_empty(), "{case}");
        }
        assert!(!out.join("subgroups").exists(), "{case}");
    }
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
