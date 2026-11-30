use anyhow::{Context, Result, bail, ensure};
use naga::{ScalarKind, TypeInner};
use std::{collections::BTreeSet, fmt::Write as _, path::Path};
use wesl::Mangler;

use crate::generate::{self, Templates};
use crate::shader::{self, Keep, Linker};

/// Pipeline configurations exercised by every workgroup test. Kept out of Jinja.
const WORKGROUP_SIZES: &[u32] = &[1, 2, 3, 7, 8, 31, 32, 64, 127, 128, 255, 256];

/// Renders the library and every `.test.wesl.j2` template, then runs each
/// test function on the GPU and prints a pass/fail report.
///
/// A test is a function in a test module whose name starts with `test_`. It
/// returns `bool`, a `vecN<bool>`, an `f32`/`i32`/`u32` scalar or vector, or an
/// f32 matrix. Each component of the result is one assertion: `true` or exactly
/// `1` passes, anything else fails.
///
/// A test with no arguments runs once. A workgroup test takes one `u32`
/// lane argument and runs once per configuration in WORKGROUP_SIZES.
/// Every lane's assertions must pass, including in a one-lane workgroup.
///
/// Fails if a module does not compile, a test has an unsupported signature,
/// no GPU adapter is available, or any test fails.
pub fn run(root: &Path) -> Result<()> {
    // Compile every test module before touching the GPU, so shader errors
    // are reported even on machines without one.
    let library = generate::render(root, Templates::Library)?;
    let suites = compile(root, library.path())?;

    // Run each module's tests, one dispatch per workgroup size, and report.
    let gpu = Gpu::new()?;
    let (mut passed, mut failed) = (0, 0);
    for suite in &suites {
        let results = gpu
            .run(
                &suite.wgsl,
                &suite.entry_points(),
                &suite.constants,
                suite.slots(),
            )
            .with_context(|| format!("running tests in {}", suite.name))?;
        println!("{}", suite.name);
        let mut offset = 0;
        for case in &suite.cases {
            let slots = &results[offset..offset + case.slots()];
            offset += case.slots();
            match case.failures(slots) {
                None => {
                    passed += 1;
                    println!("  PASS {}", case.name);
                }
                Some(report) => {
                    failed += 1;
                    println!("  FAIL {} ({report})", case.name);
                }
            }
        }
    }
    println!("{passed} passed, {failed} failed.");
    ensure!(failed == 0, "{failed} test(s) failed");
    Ok(())
}

/// Renders, compiles and Naga-validates every `.test.wesl.j2` template with
/// its harness and pipeline overrides, without running anything. Returns the
/// number of test/configuration pairs.
///
/// `library` is the directory that `fisher::...` imports resolve against, such
/// as a verified-fresh `shaders/` tree. Needs no GPU. Fails for the same compile
/// and signature problems as [`run`].
pub fn validate(root: &Path, library: &Path) -> Result<usize> {
    Ok(compile(root, library)?
        .iter()
        .map(|suite| suite.cases.len())
        .sum())
}

/// Renders the test templates and compiles every test module against `library`.
fn compile(root: &Path, library: &Path) -> Result<Vec<Suite>> {
    let tests = generate::render(root, Templates::Tests)?;
    let linker = Linker::new(library, tests.path(), Keep::All)?;
    let mut suites = Vec::new();
    for path in generate::files(tests.path())? {
        suites.extend(Suite::compile(&linker, &path)?);
    }
    Ok(suites)
}

/// One test-module configuration, compiled to WGSL together with its harness.
struct Suite {
    name: String,
    cases: Vec<Case>,
    wgsl: String,
    constants: Vec<(String, f64)>,
}

impl Suite {
    /// Links the test module at `path` (relative to the rendered tests) and
    /// appends the harness entry points. `linker` must keep every declaration,
    /// so tests are not stripped and keep their names.
    fn compile(linker: &Linker, path: &Path) -> Result<Vec<Self>> {
        let name = path.with_extension("").to_string_lossy().replace('\\', "/");
        let linked = linker.link(path)?;
        let cases =
            discover(&shader::parse(&linked)?).with_context(|| format!("in test module {name}"))?;
        ensure!(
            !cases.is_empty(),
            "test module {name} has no test_ functions"
        );

        let mut suites = Vec::new();
        for (takes_lane, size) in
            std::iter::once((false, 1)).chain(WORKGROUP_SIZES.iter().map(|&size| (true, size)))
        {
            let cases: Vec<_> = cases
                .iter()
                .filter(|case| case.takes_lane == takes_lane)
                .cloned()
                .map(|mut case| {
                    case.workgroup_size = size;
                    case
                })
                .collect();
            if cases.is_empty() {
                continue;
            }
            let name = if takes_lane {
                format!("{name} [workgroup_size={size}]")
            } else {
                format!("{name} [invocation]")
            };
            let wgsl = format!("{linked}\n{}", harness(&cases));
            let module = shader::validate(&wgsl).with_context(|| format!("in {name}"))?;
            let key = wesl::mangler::EscapeMangler
                .mangle(&"fisher::compute_config".parse()?, "WORKGROUP_SIZE");
            let constants: Vec<_> = module
                .overrides
                .iter()
                .filter(|(_, value)| value.name.as_deref() == Some(&key))
                .map(|_| (key.clone(), f64::from(size)))
                .collect();
            // Validate the actual pipeline configuration, not just unresolved WGSL.
            let info = naga::valid::Validator::new(
                naga::valid::ValidationFlags::all(),
                naga::valid::Capabilities::empty(),
            )
            .validate(&module)?;
            let values = constants.iter().cloned().collect();
            naga::back::pipeline_constants::process_overrides(
                &module,
                &info,
                Some((naga::ShaderStage::Compute, &entry_point(size))),
                &values,
            )
            .with_context(|| format!("specializing {name}"))?;
            suites.push(Self {
                name,
                cases,
                wgsl,
                constants,
            });
        }
        Ok(suites)
    }

    /// Total number of result slots the harness writes for this module.
    fn slots(&self) -> usize {
        self.cases.iter().map(Case::slots).sum()
    }

    /// The harness entry point for each workgroup size, with that size.
    fn entry_points(&self) -> Vec<(String, u32)> {
        workgroup_sizes(&self.cases)
            .into_iter()
            .map(|size| (entry_point(size), size))
            .collect()
    }
}

/// A discovered test function, the shape of its result, and how many lanes
/// run it.
#[derive(Clone)]
struct Case {
    name: String,
    shape: Shape,
    takes_lane: bool,
    /// 1 for a test without arguments; the workgroup size for a workgroup test.
    workgroup_size: u32,
}

impl Case {
    /// Result slots for this test: every assertion of every lane, lane-major.
    fn slots(&self) -> usize {
        self.workgroup_size as usize * self.shape.assertions()
    }

    /// Describes which assertions failed in `slots`, or `None` if all passed.
    fn failures(&self, slots: &[u32]) -> Option<String> {
        let count = self.shape.assertions();
        let mut assertions = BTreeSet::new();
        let mut lanes = Vec::new();
        for (lane, lane_slots) in slots.chunks(count).enumerate() {
            let failed: Vec<_> = (0..count).filter(|&i| lane_slots[i] != 1).collect();
            if !failed.is_empty() {
                assertions.extend(failed);
                lanes.push(lane);
            }
        }
        if lanes.is_empty() {
            return None;
        }
        let mut report = format!(
            "failed assertions {:?} of {count}",
            Vec::from_iter(assertions)
        );
        if self.workgroup_size > 1 {
            // Long lane lists are cut short; the count says how many failed.
            let shown: Vec<_> = lanes.iter().take(8).map(usize::to_string).collect();
            let more = if lanes.len() > 8 { ", …" } else { "" };
            write!(
                report,
                " in {} of {} lanes: [{}{more}]",
                lanes.len(),
                self.workgroup_size,
                shown.join(", ")
            )
            .unwrap();
        }
        Some(report)
    }
}

/// The shape of a test result. Each component is one assertion; matrices are
/// numbered in column-major order.
#[derive(Clone, Debug, PartialEq)]
enum Shape {
    Scalar(Mask),
    Vector(Mask, usize),
    Matrix { columns: usize, rows: usize },
}

/// How a result component is read as pass/fail.
#[derive(Clone, Debug, PartialEq)]
enum Mask {
    /// Passes when `true`.
    Bool,
    /// Passes when exactly equal to this WGSL literal for 1.
    One(&'static str),
}

impl Shape {
    fn assertions(&self) -> usize {
        match self {
            Shape::Scalar(_) => 1,
            Shape::Vector(_, size) => *size,
            Shape::Matrix { columns, rows } => columns * rows,
        }
    }
}

/// Finds every `test_` function in the module's own declarations, in source order.
///
/// Fails if a test has an unsupported signature or return type.
fn discover(module: &naga::Module) -> Result<Vec<Case>> {
    let mut cases = Vec::new();
    for (_, function) in module.functions.iter() {
        let Some(name) = function.name.as_deref().filter(|n| n.starts_with("test_")) else {
            continue;
        };
        let takes_lane = match function.arguments.as_slice() {
            [] => false,
            [lane] if module.types[lane.ty].inner == TypeInner::Scalar(naga::Scalar::U32) => true,
            _ => bail!(
                "{name}: test functions take no arguments, or one `lane: u32` argument for \
                 workgroup tests"
            ),
        };
        let result = function
            .result
            .as_ref()
            .with_context(|| format!("{name}: test functions must return a result"))?;
        let shape = shape(&module.types[result.ty].inner)
            .with_context(|| format!("{name}: unsupported test return type"))?;
        cases.push(Case {
            name: name.to_owned(),
            shape,
            takes_lane,
            workgroup_size: 1,
        });
    }
    Ok(cases)
}

fn shape(ty: &TypeInner) -> Result<Shape> {
    let mask = |scalar: &naga::Scalar| -> Result<Mask> {
        Ok(match (scalar.kind, scalar.width) {
            (ScalarKind::Bool, _) => Mask::Bool,
            (ScalarKind::Float, 4) => Mask::One("1.0"),
            (ScalarKind::Sint, 4) => Mask::One("1i"),
            (ScalarKind::Uint, 4) => Mask::One("1u"),
            _ => bail!("expected bool, f32, i32 or u32 components"),
        })
    };
    Ok(match ty {
        TypeInner::Scalar(scalar) => Shape::Scalar(mask(scalar)?),
        TypeInner::Vector { size, scalar } => Shape::Vector(mask(scalar)?, *size as usize),
        TypeInner::Matrix {
            columns,
            rows,
            scalar,
        } if mask(scalar)? == Mask::One("1.0") => Shape::Matrix {
            columns: *columns as usize,
            rows: *rows as usize,
        },
        _ => bail!("expected bool, a scalar, a vector or an f32 matrix"),
    })
}

/// The distinct workgroup sizes the tests need, smallest first.
fn workgroup_sizes(cases: &[Case]) -> BTreeSet<u32> {
    cases.iter().map(|case| case.workgroup_size).collect()
}

fn entry_point(size: u32) -> String {
    format!("fisher_harness_main_{size}")
}

/// Builds one compute entry point per workgroup size. Each calls every test
/// of that size on every lane and writes each assertion to
/// `fisher_harness_results` as 1 (pass) or 0 (fail).
fn harness(cases: &[Case]) -> String {
    // Each test's first slot; slots are laid out in test order.
    let offsets: Vec<usize> = cases
        .iter()
        .scan(0, |next, case| {
            let offset = *next;
            *next += case.slots();
            Some(offset)
        })
        .collect();

    let mut wgsl = String::from(
        "@group(0) @binding(0) var<storage, read_write> fisher_harness_results: array<u32>;\n",
    );
    for size in workgroup_sizes(cases) {
        writeln!(
            wgsl,
            "\n@compute @workgroup_size({size})\n\
             fn {}(@builtin(local_invocation_index) fisher_harness_lane: u32) {{",
            entry_point(size)
        )
        .unwrap();
        for (case, offset) in cases.iter().zip(&offsets) {
            if case.workgroup_size != size {
                continue;
            }
            // Compare against 1 in the result's own type before converting, so a
            // value like 1.5 cannot truncate to a pass.
            let check = |access: String, mask: &Mask| match mask {
                Mask::Bool => access,
                Mask::One(one) => format!("{access} == {one}"),
            };
            let checks: Vec<_> = match &case.shape {
                Shape::Scalar(mask) => vec![check("result".into(), mask)],
                Shape::Vector(mask, size) => (0..*size)
                    .map(|i| check(format!("result[{i}]"), mask))
                    .collect(),
                Shape::Matrix { columns, rows } => (0..*columns)
                    .flat_map(|c| (0..*rows).map(move |r| format!("result[{c}][{r}] == 1.0")))
                    .collect(),
            };
            let argument = if case.takes_lane {
                "fisher_harness_lane"
            } else {
                ""
            };
            writeln!(
                wgsl,
                "    {{\n        let result = {}({argument});\n        \
                 let base = {offset}u + fisher_harness_lane * {}u;",
                case.name,
                checks.len()
            )
            .unwrap();
            for (i, check) in checks.iter().enumerate() {
                writeln!(
                    wgsl,
                    "        fisher_harness_results[base + {i}u] = select(0u, 1u, {check});"
                )
                .unwrap();
            }
            wgsl.push_str("    }\n");
        }
        wgsl.push_str("}\n");
    }
    wgsl
}

/// A GPU device used to run test harnesses.
struct Gpu {
    device: wgpu::Device,
    queue: wgpu::Queue,
}

impl Gpu {
    /// Opens the default GPU adapter. Fails if none is available.
    fn new() -> Result<Self> {
        let instance = wgpu::Instance::default();
        let adapter =
            pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions::default()))
                .context("GPU tests NOT RUN: no GPU adapter available")?;
        let (device, queue) =
            pollster::block_on(adapter.request_device(&wgpu::DeviceDescriptor::default()))
                .context("GPU tests NOT RUN: could not open the GPU device")?;
        Ok(Self { device, queue })
    }

    /// Runs each `(entry point, workgroup size)` from `wgsl` as one workgroup
    /// and returns the `count` result slots they share.
    fn run(
        &self,
        wgsl: &str,
        entry_points: &[(String, u32)],
        constants: &[(String, f64)],
        count: usize,
    ) -> Result<Vec<u32>> {
        let size = (count * size_of::<u32>()) as u64;
        let limits = self.device.limits();
        for (_, size) in entry_points {
            ensure!(
                *size <= limits.max_compute_invocations_per_workgroup
                    && *size <= limits.max_compute_workgroup_size_x,
                "workgroup size {size} exceeds device limits"
            );
        }
        ensure!(
            size <= limits.max_buffer_size && size <= limits.max_storage_buffer_binding_size,
            "test result buffer exceeds device limits"
        );
        let constants: Vec<_> = constants
            .iter()
            .map(|(key, value)| (key.as_str(), *value))
            .collect();

        // Build a pipeline per entry point, turning validation errors into a Result.
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let module = self
            .device
            .create_shader_module(wgpu::ShaderModuleDescriptor {
                label: None,
                source: wgpu::ShaderSource::Wgsl(wgsl.into()),
            });
        let results = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: None,
            size,
            usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_SRC,
            mapped_at_creation: false,
        });
        let readback = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: None,
            size,
            usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let pipelines: Vec<_> = entry_points
            .iter()
            .map(|(entry_point, _)| {
                let pipeline =
                    self.device
                        .create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
                            label: Some(entry_point),
                            layout: None,
                            module: &module,
                            entry_point: Some(entry_point),
                            compilation_options: wgpu::PipelineCompilationOptions {
                                constants: &constants,
                                ..Default::default()
                            },
                            cache: None,
                        });
                // Automatic layouts differ per pipeline, so each needs its own bind group.
                let bind_group = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                    label: None,
                    layout: &pipeline.get_bind_group_layout(0),
                    entries: &[wgpu::BindGroupEntry {
                        binding: 0,
                        resource: results.as_entire_binding(),
                    }],
                });
                (pipeline, bind_group)
            })
            .collect();
        if let Some(error) = pollster::block_on(scope.pop()) {
            bail!("GPU rejected the test harness: {error}");
        }

        // Dispatch one workgroup per entry point and copy the results back.
        let mut encoder = self.device.create_command_encoder(&Default::default());
        {
            let mut pass = encoder.begin_compute_pass(&Default::default());
            for (pipeline, bind_group) in &pipelines {
                pass.set_pipeline(pipeline);
                pass.set_bind_group(0, bind_group, &[]);
                pass.dispatch_workgroups(1, 1, 1);
            }
        }
        encoder.copy_buffer_to_buffer(&results, 0, &readback, 0, size);
        self.queue.submit([encoder.finish()]);

        // Map the readback buffer and decode the slots.
        let (sender, receiver) = std::sync::mpsc::channel();
        readback.map_async(wgpu::MapMode::Read, .., move |result| {
            let _ = sender.send(result);
        });
        self.device.poll(wgpu::PollType::wait_indefinitely())?;
        receiver.recv()??;
        let bytes = readback.get_mapped_range(..)?;
        Ok(bytes
            .as_chunks::<4>()
            .0
            .iter()
            .map(|&chunk| u32::from_le_bytes(chunk))
            .collect())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cases(source: &str) -> Result<Vec<Case>> {
        discover(&shader::parse(source)?)
    }

    #[test]
    fn suites_separate_invocations_and_specialize_every_workgroup_size() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR"));
        let library = generate::render(root, Templates::Library).unwrap();
        let package = tempfile::tempdir().unwrap();
        let path = package.path().join("mixed.wesl");
        std::fs::write(
            &path,
            "import fisher::compute_config::WORKGROUP_SIZE;
            fn test_single() -> bool { return true; }
            fn test_lanes(lane: u32) -> bool { return lane < WORKGROUP_SIZE; }",
        )
        .unwrap();
        let linker = Linker::new(library.path(), package.path(), Keep::All).unwrap();
        let suites = Suite::compile(&linker, Path::new("mixed.wesl")).unwrap();
        assert_eq!(suites.len(), 1 + WORKGROUP_SIZES.len());
        assert!(!suites[0].cases[0].takes_lane);
        assert_eq!(suites[0].slots(), 1);
        for (suite, &size) in suites[1..].iter().zip(WORKGROUP_SIZES) {
            assert_eq!(suite.cases.len(), 1);
            assert!(suite.cases[0].takes_lane);
            assert_eq!(suite.slots(), size as usize);
            assert_eq!(suite.constants.len(), 1);
            assert_eq!(suite.constants[0].1, f64::from(size));
            assert!(
                suite
                    .wgsl
                    .contains("let result = test_lanes(fisher_harness_lane)")
            );
            assert!(!suite.wgsl.contains("let result = test_single()"));
        }
        // Unresolved validation accepts this module; specializing size 3 must fail.
        std::fs::write(
            &path,
            "import fisher::compute_config::require_power_of_two_workgroup;
            fn test_requires_power_of_two(lane: u32) -> bool {
                require_power_of_two_workgroup(); return true;
            }",
        )
        .unwrap();
        let error = Suite::compile(&linker, Path::new("mixed.wesl"))
            .err()
            .unwrap();
        assert!(format!("{error:#}").contains("specializing mixed [workgroup_size=3]"));
    }

    #[test]
    #[ignore = "requires a GPU adapter"]
    fn dimensional_reduction_runs_on_every_lane() {
        let root = Path::new(env!("CARGO_MANIFEST_DIR"));
        let library = generate::render(root, Templates::Library).unwrap();
        let linker =
            Linker::new(library.path(), &root.join("tests/shaders"), Keep::Reachable).unwrap();
        let wgsl = linker
            .link(Path::new("reduce_sum_dimensional.wesl"))
            .unwrap();
        let gpu = Gpu::new().unwrap();
        for (x, y, z) in [(1, 1, 1), (3, 7, 1), (2, 3, 5), (8, 4, 1)] {
            let constants: Vec<_> = [
                ("WORKGROUP_SIZE_X", x),
                ("WORKGROUP_SIZE_Y", y),
                ("WORKGROUP_SIZE_Z", z),
            ]
            .into_iter()
            .map(|(name, value)| {
                (
                    wesl::mangler::EscapeMangler
                        .mangle(&"fisher::compute_config".parse().unwrap(), name),
                    f64::from(value),
                )
            })
            .collect();
            let size = x * y * z;
            let results = gpu
                .run(&wgsl, &[("main".into(), size)], &constants, size as usize)
                .unwrap();
            assert_eq!(results, vec![size * (size - 1) / 2; size as usize]);
        }
    }

    #[test]
    fn discovers_supported_result_shapes() {
        let found = cases(
            "fn helper() -> bool { return true; }
             fn test_bool() -> bool { return true; }
             fn test_mask() -> vec3<bool> { return vec3(true); }
             fn test_float() -> f32 { return 1.0; }
             fn test_ints() -> vec2i { return vec2i(1); }
             fn test_matrix() -> mat2x3f { return mat2x3f(); }",
        )
        .unwrap();
        let shapes: Vec<_> = found.iter().map(|c| (c.name.as_str(), &c.shape)).collect();
        assert_eq!(
            shapes,
            [
                ("test_bool", &Shape::Scalar(Mask::Bool)),
                ("test_mask", &Shape::Vector(Mask::Bool, 3)),
                ("test_float", &Shape::Scalar(Mask::One("1.0"))),
                ("test_ints", &Shape::Vector(Mask::One("1i"), 2)),
                (
                    "test_matrix",
                    &Shape::Matrix {
                        columns: 2,
                        rows: 3
                    }
                ),
            ]
        );
        assert!(found.iter().all(|c| c.workgroup_size == 1));
    }

    #[test]
    fn discovers_workgroup_tests_by_signature() {
        let found = cases(
            "fn test_sum(lane: u32) -> bool { return true; }
             fn test_mask_u32(lane: u32) -> vec2<bool> { return vec2(true); }
             fn test_scalar() -> bool { return true; }",
        )
        .unwrap();
        assert!(found[0].takes_lane && found[1].takes_lane);
        assert!(!found[2].takes_lane);
        let wgsl = format!(
            "fn test_sum(lane: u32) -> bool {{ return lane == 0u; }}\n{}",
            harness(&found[..1])
        );
        assert!(wgsl.contains("test_sum(fisher_harness_lane)"));
        shader::validate(&wgsl).unwrap();
    }

    #[test]
    fn rejects_unsupported_test_signatures() {
        for source in [
            "fn test_float_arg_64(x: f32) -> bool { return x == 1.0; }",
            "fn test_two_args_64(a: u32, b: u32) -> bool { return a == b; }",
            "fn test_nothing() {}",
            "struct S { x: u32 } fn test_struct() -> S { return S(1u); }",
            "fn test_array() -> array<u32, 2> { return array(1u, 1u); }",
        ] {
            assert!(cases(source).is_err(), "accepted {source}");
        }
    }

    #[test]
    fn harness_checks_every_component_and_validates() {
        let source = "fn test_a() -> bool { return true; }
                      fn test_b() -> vec2f { return vec2f(1.0); }
                      fn test_c() -> mat2x2f { return mat2x2f(); }
                      fn test_d_4(lane: u32) -> vec2<bool> { return vec2(lane < 4u); }";
        let mut found = cases(source).unwrap();
        found[3].workgroup_size = 4;
        let wgsl = format!("{source}\n{}", harness(&found));
        assert_eq!(wgsl.matches("fisher_harness_results[").count(), 9);
        assert!(wgsl.contains("select(0u, 1u, result[1] == 1.0)"));
        assert!(wgsl.contains("select(0u, 1u, result[1][1] == 1.0)"));
        assert!(wgsl.contains("@compute @workgroup_size(1)\nfn fisher_harness_main_1("));
        assert!(wgsl.contains("@compute @workgroup_size(4)\nfn fisher_harness_main_4("));
        assert!(wgsl.contains("let result = test_d_4(fisher_harness_lane);"));
        // test_d_4 starts after the 1 + 2 + 4 slots of the single-lane tests.
        assert!(wgsl.contains("let base = 7u + fisher_harness_lane * 2u;"));
        shader::validate(&wgsl).unwrap();
    }

    #[test]
    fn reports_failures_by_assertion_and_lane() {
        let mut found = cases(
            "fn test_single() -> vec3<bool> { return vec3(true); }
             fn test_lanes_16(lane: u32) -> bool { return true; }",
        )
        .unwrap();
        assert_eq!(
            found[0].failures(&[1, 0, 1]).unwrap(),
            "failed assertions [1] of 3"
        );
        assert_eq!(found[0].failures(&[1, 1, 1]), None);
        found[1].workgroup_size = 16;
        let mut lanes = vec![1; 16];
        for lane in [1, 3, 5, 7, 9, 11, 13, 15, 2] {
            lanes[lane] = 0;
        }
        assert_eq!(
            found[1].failures(&lanes).unwrap(),
            "failed assertions [0] of 1 in 9 of 16 lanes: [1, 2, 3, 5, 7, 9, 11, 13, …]"
        );
    }
}
