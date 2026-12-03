use anyhow::{Context, Result, bail, ensure};
use std::{fs, path::Path};

use crate::shader::{self, Linker};

/// WESL feature-flag combinations the library is analyzed under, so functions
/// behind `@if(...)` are checked too.
const FEATURE_SETS: &[&[(&str, bool)]] = &[&[], &[("subgroups", true)]];

/// Checks generated sources, scratch contracts, consumer fixtures, and shader tests.
/// Uses `root` as the repository root and returns an error on the first failure.
/// No GPU is needed; successful compilation does not establish test correctness.
pub fn run(root: &Path) -> Result<()> {
    // Once shaders/ matches a fresh render, it can stand in for one below.
    crate::generate::check(root)?;
    let library = root.join("shaders");
    let registry = crate::types::Registry::load(&root.join("src/types.toml"))?;
    let scratch_functions = check_scratch_tags(&library, &crate::variant::type_names(&registry))?;
    let fixtures = root.join("tests/shaders");
    let linker = Linker::new(&library, &fixtures)?;
    let mut count = 0;
    for fixture in crate::generate::files(&fixtures)?
        .iter()
        .filter(|p| p.extension().is_some_and(|ext| ext == "wesl"))
    {
        let wgsl = linker.link(fixture)?;
        shader::validate(&wgsl).with_context(|| format!("in {}", fixture.display()))?;
        count += 1;
    }
    let tests = crate::test_command::compile(root, &library)?.tests().len()
        + crate::test_command::compile_subgroups(root, &library)?
            .tests()
            .len();
    println!(
        "Generated sources are fresh. {scratch_functions} public function(s) match their @scratch tags. \
         {count} downstream shader fixture(s) and {tests} GPU test(s) compiled and validated."
    );
    Ok(())
}

/// Checks that every public function in the generated `library` carries an
/// `@scratch` tag listing exactly the `nibe_gpu::collectives::scratch` banks it uses,
/// directly or through calls. `names` lists the registered type names that
/// `@variant` tags may use. Returns how many public functions were checked.
///
/// Fails on the first mismatch, on invalid doc tags, or if a module does not
/// link and validate.
fn check_scratch_tags(library: &Path, names: &[String]) -> Result<usize> {
    let linkers = FEATURE_SETS
        .iter()
        .map(|features| Linker::for_library(library, features))
        .collect::<Result<Vec<_>>>()?;
    let mut checked = 0;
    for path in crate::generate::files(library)?
        .iter()
        .filter(|p| p.extension().is_some_and(|ext| ext == "wesl"))
    {
        let module_path = path.with_extension("").to_string_lossy().replace('\\', "/");
        let source = fs::read_to_string(library.join(path))?;
        let documented = crate::doc::parse_module(&module_path, &source, names)
            .with_context(|| format!("documenting {module_path}"))?;
        if documented.functions.is_empty() {
            continue;
        }

        // Analyze the module under each feature set; @if can remove functions.
        // All capabilities are allowed: this checks scratch use, not portability.
        let mut analyses = Vec::new();
        for linker in &linkers {
            let wgsl = linker.link(path)?;
            let analysis = shader::validate_with(&wgsl, naga::valid::Capabilities::all())
                .with_context(|| format!("analyzing {module_path}"))?;
            analyses.push(analysis);
        }

        for function in &documented.functions {
            let mut found = false;
            for (module, info) in &analyses {
                let Some(used) = scratch_banks_used(module, info, &function.name) else {
                    continue;
                };
                found = true;
                let mut tagged = function.scratch.clone();
                tagged.sort_unstable();
                if used != tagged {
                    bail!(
                        "{module_path}::{}: uses scratch banks {used:?} but its @scratch tag \
                         lists {tagged:?}; tag it with {{{{ scratch(...) }}}} listing exactly \
                         the banks it uses",
                        function.name
                    );
                }
            }
            ensure!(
                found,
                "{module_path}::{} is missing from the linked module under every feature set",
                function.name
            );
            checked += 1;
        }
    }
    Ok(checked)
}

/// Returns the sorted scratch banks the named function uses, directly or
/// through calls, or `None` if the module has no function with that name.
fn scratch_banks_used(
    module: &naga::Module,
    info: &naga::valid::ModuleInfo,
    function: &str,
) -> Option<Vec<String>> {
    let (handle, _) = module
        .functions
        .iter()
        .find(|(_, f)| f.name.as_deref() == Some(function))?;
    let mut banks: Vec<_> = module
        .global_variables
        .iter()
        .filter(|(global, variable)| {
            variable.space == naga::AddressSpace::WorkGroup && !info[handle][*global].is_empty()
        })
        .filter_map(|(_, variable)| crate::scratch::linked_bank(variable.name.as_deref()?))
        .collect();
    banks.sort_unstable();
    Some(banks)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::generate;

    // Renders the real library, adds `math/sample.wesl`, and checks its tags.
    fn check_sample(sample: &str) -> Result<usize> {
        let root = Path::new(env!("CARGO_MANIFEST_DIR"));
        let library = generate::render(root, generate::Templates::Library)?;
        fs::create_dir_all(library.path().join("math"))?;
        fs::write(library.path().join("math/sample.wesl"), sample)?;
        let registry = crate::types::Registry::load(&root.join("src/types.toml"))?;
        check_scratch_tags(library.path(), &crate::variant::type_names(&registry))
    }

    const HEADER: &str = "import nibe_gpu::collectives::scratch::{scratch_1a, scratch_1b};\n";

    #[test]
    fn accepts_tags_matching_direct_and_transitive_use() {
        let sample = format!(
            "{HEADER}
            fn store(lane: u32) {{ scratch_1b[lane] = lane; }}
            /// @scratch 1a
            public fn direct(lane: u32) {{ scratch_1a[lane] = lane; workgroupBarrier(); }}
            /// @scratch 1a 1b
            public fn through_call(lane: u32) {{ store(lane); scratch_1a[lane] = lane; workgroupBarrier(); }}
            public fn none() {{ }}"
        );
        // The rest of the library is checked too, including the reductions.
        assert!(check_sample(&sample).unwrap() > 3);
    }

    #[test]
    fn rejects_scratch_use_without_a_matching_tag() {
        for function in [
            "public fn f(lane: u32) { scratch_1a[lane] = lane; workgroupBarrier(); }",
            "fn helper(lane: u32) { scratch_1b[lane] = lane; }
             /// @scratch 1a
             public fn f(lane: u32) { helper(lane); scratch_1a[lane] = lane; }",
        ] {
            let error = format!(
                "{:#}",
                check_sample(&format!("{HEADER}{function}")).unwrap_err()
            );
            assert!(
                error.contains("math/sample::f: uses scratch banks"),
                "{error}"
            );
        }
    }

    #[test]
    fn rejects_tags_for_banks_the_function_does_not_use() {
        for function in [
            "/// @scratch 1b\npublic fn f() { }",
            "/// @scratch 1a\npublic fn f(lane: u32) { scratch_1b[lane] = lane; }",
            "fn helper(lane: u32) { scratch_1b[lane] = lane; }
             /// @scratch 1a\npublic fn f(lane: u32) { helper(lane); }",
            "/// @scratch 1a 1b\npublic fn f(lane: u32) { scratch_1a[lane] = lane; }",
        ] {
            let error = format!(
                "{:#}",
                check_sample(&format!("{HEADER}{function}")).unwrap_err()
            );
            assert!(
                error.contains("math/sample::f: uses scratch banks"),
                "{error}"
            );
        }
    }
}
