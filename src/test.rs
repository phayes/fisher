use anyhow::{Context, Result, bail, ensure};
use naga::{ScalarKind, TypeInner};
use std::{collections::BTreeSet, fmt::Write as _, path::Path};

use crate::generate::{self, Templates};
use crate::shader::{self, Keep, Linker};

/// The largest workgroup a test may ask for. This is WebGPU's default limit on
/// invocations per workgroup, so every conforming GPU supports it.
const MAX_WORKGROUP_SIZE: u32 = 256;

/// Renders the library and every `.test.wesl.j2` template, then runs each
/// test function on the GPU and prints a pass/fail report.
///
/// A test is a function in a test module whose name starts with `test_`. It
/// returns `bool`, a `vecN<bool>`, an `f32`/`i32`/`u32` scalar or vector, or an
/// f32 matrix. Each component of the result is one assertion: `true` or exactly
/// `1` passes, anything else fails.
///
/// A test with no arguments runs once. A workgroup test takes one `u32`
/// argument, its lane (`local_invocation_index`), and its name ends in `_N`,
/// the workgroup size, such as `test_reduce_sum_u32_64(lane: u32)`. It runs on
/// every lane of one workgroup of that size, and passes only if every lane's
/// assertions pass.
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
            .run(&suite.wgsl, &suite.entry_points(), suite.slots())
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
/// its harness, without running anything, and returns the number of tests found.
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
    generate::files(tests.path())?
        .into_iter()
        .map(|path| Suite::compile(&linker, &path))
        .collect()
}

/// One rendered test module, compiled to WGSL together with its harness.
struct Suite {
    name: String,
    cases: Vec<Case>,
    wgsl: String,
}

impl Suite {
    /// Links the test module at `path` (relative to the rendered tests) and
    /// appends the harness entry points. `linker` must keep every declaration,
    /// so tests are not stripped and keep their names.
    fn compile(linker: &Linker, path: &Path) -> Result<Self> {
        let name = path.with_extension("").to_string_lossy().replace('\\', "/");
        let linked = linker.link(path)?;

        // Find the tests, then append and validate the harness.
        let cases =
            discover(&shader::parse(&linked)?).with_context(|| format!("in test module {name}"))?;
        ensure!(
            !cases.is_empty(),
            "test module {name} has no test_ functions"
        );
        let wgsl = format!("{linked}\n{}", harness(&cases));
        shader::validate(&wgsl).with_context(|| format!("in test module {name}"))?;
        Ok(Self { name, cases, wgsl })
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
struct Case {
    name: String,
    shape: Shape,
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
#[derive(Debug, PartialEq)]
enum Shape {
    Scalar(Mask),
    Vector(Mask, usize),
    Matrix { columns: usize, rows: usize },
}

/// How a result component is read as pass/fail.
#[derive(Debug, PartialEq)]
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
        let workgroup_size = match function.arguments.as_slice() {
            [] => 1,
            [lane] if module.types[lane.ty].inner == TypeInner::Scalar(naga::Scalar::U32) => {
                workgroup_size(name)?
            }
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
            workgroup_size,
        });
    }
    Ok(cases)
}

/// Reads the workgroup size from a workgroup test's `_N` name suffix.
fn workgroup_size(name: &str) -> Result<u32> {
    let size = name
        .rsplit_once('_')
        .map(|(_, suffix)| suffix)
        .filter(|suffix| !suffix.is_empty() && suffix.bytes().all(|b| b.is_ascii_digit()))
        .and_then(|suffix| suffix.parse::<u32>().ok())
        .with_context(|| {
            format!(
                "{name}: workgroup test names must end in _N, the workgroup size, \
                 such as test_reduce_sum_u32_64"
            )
        })?;
    ensure!(
        (1..=MAX_WORKGROUP_SIZE).contains(&size),
        "{name}: workgroup size {size} must be between 1 and {MAX_WORKGROUP_SIZE}"
    );
    Ok(size)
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
            let argument = if case.workgroup_size > 1 {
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
    fn run(&self, wgsl: &str, entry_points: &[(String, u32)], count: usize) -> Result<Vec<u32>> {
        let size = (count * size_of::<u32>()) as u64;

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
                            compilation_options: Default::default(),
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
    fn discovers_workgroup_sizes_from_name_suffixes() {
        let found = cases(
            "fn test_sum_64(lane: u32) -> bool { return lane < 64u; }
             fn test_mask_u32_256(lane: u32) -> vec2<bool> { return vec2(lane < 256u); }
             fn test_single_1(lane: u32) -> bool { return lane == 0u; }",
        )
        .unwrap();
        let sizes: Vec<_> = found
            .iter()
            .map(|c| (c.name.as_str(), c.workgroup_size, c.slots()))
            .collect();
        assert_eq!(
            sizes,
            [
                ("test_sum_64", 64, 64),
                ("test_mask_u32_256", 256, 512),
                ("test_single_1", 1, 1)
            ]
        );
    }

    #[test]
    fn rejects_unsupported_test_signatures() {
        for source in [
            "fn test_float_arg_64(x: f32) -> bool { return x == 1.0; }",
            "fn test_two_args_64(a: u32, b: u32) -> bool { return a == b; }",
            "fn test_no_size(lane: u32) -> bool { return lane == 0u; }",
            "fn test_size_u32(lane: u32) -> bool { return lane == 0u; }",
            "fn test_too_big_512(lane: u32) -> bool { return lane == 0u; }",
            "fn test_zero_0(lane: u32) -> bool { return lane == 0u; }",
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
        let found = cases(source).unwrap();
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
        let found = cases(
            "fn test_single() -> vec3<bool> { return vec3(true); }
             fn test_lanes_16(lane: u32) -> bool { return true; }",
        )
        .unwrap();
        assert_eq!(
            found[0].failures(&[1, 0, 1]).unwrap(),
            "failed assertions [1] of 3"
        );
        assert_eq!(found[0].failures(&[1, 1, 1]), None);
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
