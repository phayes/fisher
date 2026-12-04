use super::{
    CompileError, CompileOptions, PlannedTest, ScalarValue, TestId, TestInput, TestPlan, Value,
    ValueShape, expectation,
};
use anyhow::{Context, Result, ensure};
use rayon::prelude::*;
use std::{
    collections::{BTreeMap, BTreeSet},
    fmt::Write,
    sync::Arc,
};
use wesl::syntax::{Attribute, ExpressionNode, GlobalDeclaration};

/// Compiles the requested test modules into a plan without using a GPU.
///
/// Supply sources and imports through [`TestInput::resolver`], and choose
/// workgroup sizes and features with [`CompileOptions`]. See the
/// [module example](super#compiling-and-running-from-rust) for setup.
///
/// Returns [`CompileError`] for invalid sources, signatures, expectations, or
/// configurations. The module list must be nonempty and contain no duplicates;
/// each module must contain a test. Device limits are checked later by [`super::Runner`].
pub fn compile(input: &TestInput<'_>, options: &CompileOptions) -> Result<TestPlan, CompileError> {
    validate_options(input, options).map_err(|e| CompileError {
        module: None,
        diagnostic: format!("{e:#}"),
    })?;
    let mut compiler_options = wesl::CompileOptions {
        keep_main: true,
        ..Default::default()
    };
    for (name, &enabled) in &options.features {
        compiler_options.features.set(name, enabled);
    }
    let compiler = wesl::Compiler::new_with_resolver(compiler_options, input.resolver);
    let error = |name: String, e: anyhow::Error| CompileError {
        module: Some(name),
        diagnostic: format!("{e:#}"),
    };

    // Combine each module with its imports, stopping at the first error.
    // Use one thread because source resolvers need not support concurrent calls.
    let mut linked = Vec::new();
    let mut link_error = None;
    for path in &input.modules {
        let name = path.to_string();
        match link(&compiler, path) {
            Ok((syntax, roots)) => linked.push((name, syntax, roots)),
            Err(e) => {
                link_error = Some(error(name, e));
                break;
            }
        }
    }

    // Check the linked shaders and apply each test configuration in parallel.
    // Report the first error in input order so the result is consistent
    // regardless of which task finishes first.
    let compiled: Vec<_> = linked
        .into_par_iter()
        .map(|(name, syntax, roots)| {
            let result = compile_module(syntax, &name, &roots, options);
            result.map_err(|e| error(name, e))
        })
        .collect();
    let mut tests = Vec::new();
    for result in compiled {
        tests.extend(result?);
    }
    if let Some(e) = link_error {
        return Err(e);
    }
    Ok(TestPlan { tests })
}

// Combine a test module with its imports into one parsed shader. Also return
// each function's name and byte range in the original test module, excluding
// imported functions, so tests can be identified and located in their source.
fn link<R: wesl::resolver::Resolver>(
    compiler: &wesl::Compiler<R>,
    path: &wesl::syntax::ModulePath,
) -> Result<(
    wesl::syntax::TranslationUnit,
    BTreeMap<String, std::ops::Range<usize>>,
)> {
    let linked = compiler
        .compile_module(path)
        .map_err(|e| anyhow::anyhow!("{e}"))?;
    let root = &linked
        .modules
        .first()
        .context("missing root module")?
        .syntax;
    let roots = root
        .global_declarations
        .iter()
        .filter_map(|decl| {
            if let GlobalDeclaration::Function(f) = decl.node() {
                Some((f.ident.to_string(), decl.span().range()))
            } else {
                None
            }
        })
        .collect();
    Ok((linked.syntax, roots))
}

fn validate_options(input: &TestInput<'_>, options: &CompileOptions) -> Result<()> {
    ensure!(!input.modules.is_empty(), "no test modules supplied");
    let mut modules = BTreeSet::new();
    for module in &input.modules {
        ensure!(
            modules.insert(module.to_string()),
            "duplicate test module {module}"
        );
    }
    ensure!(
        options.invocation.workgroup_size == 1,
        "invocation configuration must have workgroup size 1"
    );
    let mut names = BTreeSet::new();
    for config in std::iter::once(&options.invocation).chain(&options.workgroups) {
        ensure!(
            !config.name.is_empty() && names.insert(&config.name),
            "configuration names must be nonempty and unique"
        );
        ensure!(config.workgroup_size > 0, "workgroup size must be positive");
        ensure!(
            config.constants.values().all(|v| v.is_finite()),
            "pipeline overrides must be finite"
        );
    }
    Ok(())
}

struct Case {
    name: String,
    argument: Argument,
    expected: Value,
}

enum Argument {
    None,
    Lane,
    Context { ty: String, lane: String },
}

impl Argument {
    fn is_workgroup(&self) -> bool {
        !matches!(self, Self::None)
    }
}

// Accept entry-point input structs without depending on a particular library's
// context name or module path.
fn context_argument(module: &naga::Module, ty: naga::Handle<naga::Type>) -> Result<Argument> {
    let naga::TypeInner::Struct { members, .. } = &module.types[ty].inner else {
        anyhow::bail!("expected a builtin context struct");
    };
    ensure!(
        members
            .iter()
            .all(|m| matches!(m.binding, Some(naga::Binding::BuiltIn(_)))),
        "every context member must have a builtin attribute"
    );
    let lane = members
        .iter()
        .find(|m| m.binding == Some(naga::Binding::BuiltIn(naga::BuiltIn::LocalInvocationIndex)))
        .context("context requires a local_invocation_index member")?;
    Ok(Argument::Context {
        ty: module.types[ty]
            .name
            .clone()
            .context("context must have a type name")?,
        lane: lane.name.clone().context("context lane must have a name")?,
    })
}

fn compile_module(
    mut syntax: wesl::syntax::TranslationUnit,
    module_name: &str,
    roots: &BTreeMap<String, std::ops::Range<usize>>,
    options: &CompileOptions,
) -> Result<Vec<PlannedTest>> {
    let mut expectations: BTreeMap<String, ExpressionNode> = BTreeMap::new();
    for declaration in &mut syntax.global_declarations {
        if let GlobalDeclaration::Function(function) = declaration.node_mut() {
            let name = function.ident.to_string();
            // The main module retains original names; imported functions are mangled.
            for attr in &function.attributes {
                if let Attribute::Custom(custom) = attr.node()
                    && custom.name == "expects"
                {
                    ensure!(
                        !roots.contains_key(&name) || name.starts_with("test_"),
                        "{name}: @expects is only allowed on test_ functions"
                    );
                    // Imported annotated helpers may remain reachable. Consume
                    // their metadata, but do not discover them as root tests.
                    let args = custom.arguments.as_deref().unwrap_or_default();
                    ensure!(
                        args.len() == 1,
                        "{name}: @expects requires exactly one expression at bytes {}..{}",
                        attr.span().start,
                        attr.span().end
                    );
                    expectation::check_expression(&args[0]).with_context(|| {
                        format!(
                            "{name}: @expects at bytes {}..{}",
                            attr.span().start,
                            attr.span().end
                        )
                    })?;
                    ensure!(
                        expectations.insert(name.clone(), args[0].clone()).is_none(),
                        "{name}: duplicate @expects"
                    );
                }
            }
            function
                .attributes
                .retain(|a| !matches!(a.node(), Attribute::Custom(c) if c.name == "expects"));
        }
    }
    let linked = syntax.to_string();
    let module = parse(&linked)?;
    // Reject resource bindings rather than colliding with the harness's binding.
    ensure!(
        module
            .global_variables
            .iter()
            .all(|(_, v)| v.binding.is_none()),
        "test modules cannot declare resource bindings"
    );
    ensure!(
        module.entry_points.is_empty(),
        "test modules cannot declare shader entry points"
    );
    let mut cases = Vec::new();
    for (_, function) in module.functions.iter() {
        let Some(name) = function
            .name
            .as_deref()
            .filter(|n| n.starts_with("test_") && roots.contains_key(*n))
        else {
            continue;
        };
        let argument = match function.arguments.as_slice() {
            [] => Argument::None,
            [arg] if module.types[arg.ty].inner == naga::TypeInner::Scalar(naga::Scalar::U32) => {
                Argument::Lane
            }
            [arg] if matches!(module.types[arg.ty].inner, naga::TypeInner::Struct { .. }) => {
                context_argument(&module, arg.ty)
                    .with_context(|| format!("{name}: invalid test context"))?
            }
            _ => anyhow::bail!(
                "{name}: test functions take no arguments, or one `lane: u32` argument, or one builtin context struct"
            ),
        };
        let result = function
            .result
            .as_ref()
            .with_context(|| format!("{name}: test functions must return a result"))?;
        let ty = &module.types[result.ty].inner;
        expectation::shape(ty).with_context(|| format!("{name}: unsupported test return type"))?;
        let expression = expectations
            .get(name)
            .with_context(|| format!("{name}: test functions require @expects(...)"))?;
        let expected = expectation::expected(ty, expression)
            .with_context(|| format!("{name}: invalid expectation"))?;
        cases.push(Case {
            name: name.into(),
            argument,
            expected,
        });
    }
    ensure!(
        !cases.is_empty(),
        "test module {module_name} has no test_ functions"
    );
    ensure!(
        !options.workgroups.is_empty() || cases.iter().all(|c| !c.argument.is_workgroup()),
        "workgroup tests require at least one configuration"
    );
    let mut tests = Vec::new();
    for (takes_lane, config) in std::iter::once((false, &options.invocation))
        .chain(options.workgroups.iter().map(|c| (true, c)))
    {
        let selected: Vec<_> = cases
            .iter()
            .filter(|c| c.argument.is_workgroup() == takes_lane)
            .collect();
        if selected.is_empty() {
            continue;
        }
        let harness = harness(&selected, config.workgroup_size, &linked);
        let wgsl: Arc<str> = format!("{linked}\n{harness}").into();
        let module = parse(&wgsl)?;
        let info = validate_with_subgroups(&module, options.enable_subgroups)?;
        let constants: Vec<_> = config
            .constants
            .iter()
            .filter(|(key, _)| {
                module.overrides.iter().any(|(_, value)| {
                    value.id.map(|id| id.to_string()).as_ref() == Some(key)
                        || (value.id.is_none() && value.name.as_ref() == Some(key))
                })
            })
            .map(|(k, &v)| (k.clone(), v))
            .collect();
        let values = constants.iter().cloned().collect();
        for (index, case) in selected.iter().enumerate() {
            let entry_point = entry_point(index, &linked);
            let (specialized, specialized_info) =
                naga::back::pipeline_constants::process_overrides(
                    &module,
                    &info,
                    Some((naga::ShaderStage::Compute, &entry_point)),
                    &values,
                )
                .with_context(|| {
                    format!(
                        "specializing {module_name}::{} [{}]",
                        case.name, config.name
                    )
                })?;
            let entry_index = specialized
                .entry_points
                .iter()
                .position(|entry| entry.name == entry_point)
                .context("missing specialized entry point")?;
            let usage = specialized_info.get_entry_point(entry_index);
            let mut layouter = naga::proc::Layouter::default();
            layouter.update(specialized.to_ctx())?;
            let workgroup_storage_bytes = specialized
                .global_variables
                .iter()
                .filter(|(handle, variable)| {
                    variable.space == naga::AddressSpace::WorkGroup && !usage[*handle].is_empty()
                })
                // WebGPU accounts for each variable rounded up to 16 bytes.
                .map(|(_, variable)| u64::from(layouter[variable.ty].size).div_ceil(16) * 16)
                .sum();
            tests.push(PlannedTest {
                id: TestId {
                    module: module_name.into(),
                    function: case.name.clone(),
                    configuration: config.name.clone(),
                },
                source_range: roots[&case.name].clone(),
                workgroup_size: config.workgroup_size,
                workgroup_storage_bytes,
                enable_subgroups: options.enable_subgroups,
                expected: case.expected.clone(),
                wgsl: wgsl.clone(),
                entry_point,
                constants: constants.clone(),
            });
        }
    }
    Ok(tests)
}

// Choose a prefix absent from the linked source to avoid collisions with user
// declarations, including parameters and local variables.
fn prefix(linked: &str) -> String {
    let mut prefix = "nibe_test_harness_".to_owned();
    while linked.contains(&prefix) {
        prefix.push('x');
    }
    prefix
}
fn entry_point(index: usize, linked: &str) -> String {
    format!("{}main_{index}", prefix(linked))
}

fn harness(cases: &[&Case], size: u32, linked: &str) -> String {
    let p = prefix(linked);
    let mut source =
        format!("@group(0) @binding(0) var<storage, read_write> {p}results: array<u32>;\n");
    for (index, case) in cases.iter().enumerate() {
        let (parameters, argument, lane) = match &case.argument {
            Argument::Context { ty, lane } => (
                format!("{p}ctx: {ty}"),
                format!("{p}ctx"),
                format!("{p}ctx.{lane}"),
            ),
            kind => (
                format!("@builtin(local_invocation_index) {p}lane: u32"),
                if matches!(kind, Argument::Lane) {
                    format!("{p}lane")
                } else {
                    String::new()
                },
                format!("{p}lane"),
            ),
        };
        writeln!(source, "@compute @workgroup_size({size}) fn {}({parameters}) {{\nlet {p}result = {}({argument});", entry_point(index, linked), case.name).unwrap();
        for (i, scalar) in case.expected.components.iter().enumerate() {
            let access = match case.expected.shape {
                ValueShape::Scalar => format!("{p}result"),
                ValueShape::Vector(_) => format!("{p}result[{i}]"),
                ValueShape::Matrix { rows, .. } => format!("{p}result[{}][{}]", i / rows, i % rows),
            };
            let encoded = match scalar {
                ScalarValue::Bool(_) => format!("select(0u, 1u, {access})"),
                ScalarValue::U32(_) => access,
                ScalarValue::I32(_) | ScalarValue::F32(_) => format!("bitcast<u32>({access})"),
            };
            writeln!(
                source,
                "{p}results[{lane} * {}u + {i}u] = {encoded};",
                case.expected.components.len()
            )
            .unwrap();
        }
        source.push_str("}\n");
    }
    source
}

/// Parses WGSL, returning an annotated source diagnostic on failure.
pub(super) fn parse(source: &str) -> Result<naga::Module> {
    naga::front::wgsl::parse_str(source)
        .map_err(|e| anyhow::anyhow!("{}", e.emit_to_string(source)))
}
/// Validates a parsed module without optional GPU capabilities.
pub(super) fn validate(module: &naga::Module) -> Result<naga::valid::ModuleInfo> {
    validate_with_subgroups(module, false)
}

fn validate_with_subgroups(
    module: &naga::Module,
    subgroups: bool,
) -> Result<naga::valid::ModuleInfo> {
    let capabilities = if subgroups {
        naga::valid::Capabilities::SUBGROUP
    } else {
        naga::valid::Capabilities::empty()
    };
    naga::valid::Validator::new(naga::valid::ValidationFlags::all(), capabilities)
        .validate(module)
        .context("Naga validation failed")
}
