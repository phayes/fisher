use anyhow::{Context, Result, bail, ensure};
use naga::{ScalarKind, TypeInner};
use std::{fmt::Write as _, path::Path};

use crate::generate::{self, Templates};
use crate::shader::{self, Keep, Linker};

/// Renders the library and every `.test.wesl.j2` template, then runs each
/// test function on the GPU and prints a pass/fail report.
///
/// A test is a function in a test module whose name starts with `test_`. It
/// takes no arguments and returns `bool`, a `vecN<bool>`, an `f32`/`i32`/`u32`
/// scalar or vector, or an f32 matrix. Each component of the result is one
/// assertion: `true` or exactly `1` passes, anything else fails.
///
/// Fails if a module does not compile, a test has an unsupported signature,
/// no GPU adapter is available, or any test fails.
pub fn run(root: &Path) -> Result<()> {
    // Compile every test module before touching the GPU, so shader errors
    // are reported even on machines without one.
    let library = generate::render(root, Templates::Library)?;
    let suites = compile(root, library.path())?;

    // Run each module's tests in one dispatch and report the results.
    let gpu = Gpu::new()?;
    let (mut passed, mut failed) = (0, 0);
    for suite in &suites {
        let results = gpu
            .run(&suite.wgsl, suite.assertions())
            .with_context(|| format!("running tests in {}", suite.name))?;
        println!("{}", suite.name);
        let mut offset = 0;
        for case in &suite.cases {
            let count = case.shape.assertions();
            let failures: Vec<_> = (0..count)
                .filter(|&index| results[offset + index] != 1)
                .collect();
            offset += count;
            if failures.is_empty() {
                passed += 1;
                println!("  PASS {}", case.name);
            } else {
                failed += 1;
                println!(
                    "  FAIL {} (failed assertions {failures:?} of {count})",
                    case.name
                );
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
    /// appends the harness entry point. `linker` must keep every declaration,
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

    /// Total number of assertion slots the harness writes for this module.
    fn assertions(&self) -> usize {
        self.cases.iter().map(|case| case.shape.assertions()).sum()
    }
}

/// A discovered test function and the shape of its result.
struct Case {
    name: String,
    shape: Shape,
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
/// Fails if a test takes arguments or returns an unsupported type.
fn discover(module: &naga::Module) -> Result<Vec<Case>> {
    let mut cases = Vec::new();
    for (_, function) in module.functions.iter() {
        let Some(name) = function.name.as_deref().filter(|n| n.starts_with("test_")) else {
            continue;
        };
        ensure!(
            function.arguments.is_empty(),
            "{name}: test functions must take no arguments"
        );
        let result = function
            .result
            .as_ref()
            .with_context(|| format!("{name}: test functions must return a result"))?;
        let shape = shape(&module.types[result.ty].inner)
            .with_context(|| format!("{name}: unsupported test return type"))?;
        cases.push(Case {
            name: name.to_owned(),
            shape,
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

/// Builds a compute entry point that calls every test once and writes each
/// assertion to `fisher_harness_results` as 1 (pass) or 0 (fail).
fn harness(cases: &[Case]) -> String {
    let mut wgsl = String::from(
        "@group(0) @binding(0) var<storage, read_write> fisher_harness_results: array<u32>;\n\n\
         @compute @workgroup_size(1)\n\
         fn fisher_harness_main() {\n",
    );
    let mut slot = 0;
    for case in cases {
        // Compare against 1 in the result's own type before converting, so a
        // value like 1.5 cannot truncate to a pass.
        let check = |access: String, mask: &Mask| match mask {
            Mask::Bool => access,
            Mask::One(one) => format!("{access} == {one}"),
        };
        let checks = match &case.shape {
            Shape::Scalar(mask) => vec![check("result".into(), mask)],
            Shape::Vector(mask, size) => (0..*size)
                .map(|i| check(format!("result[{i}]"), mask))
                .collect(),
            Shape::Matrix { columns, rows } => (0..*columns)
                .flat_map(|c| (0..*rows).map(move |r| format!("result[{c}][{r}] == 1.0")))
                .collect(),
        };
        writeln!(wgsl, "    {{\n        let result = {}();", case.name).unwrap();
        for check in checks {
            writeln!(
                wgsl,
                "        fisher_harness_results[{slot}] = select(0u, 1u, {check});"
            )
            .unwrap();
            slot += 1;
        }
        wgsl.push_str("    }\n");
    }
    wgsl.push_str("}\n");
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

    /// Runs `fisher_harness_main` from `wgsl` once and returns its `count`
    /// result slots.
    fn run(&self, wgsl: &str, count: usize) -> Result<Vec<u32>> {
        let size = (count * size_of::<u32>()) as u64;

        // Build the pipeline, turning validation errors into a Result.
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let module = self
            .device
            .create_shader_module(wgpu::ShaderModuleDescriptor {
                label: None,
                source: wgpu::ShaderSource::Wgsl(wgsl.into()),
            });
        let pipeline = self
            .device
            .create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
                label: None,
                layout: None,
                module: &module,
                entry_point: Some("fisher_harness_main"),
                compilation_options: Default::default(),
                cache: None,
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
        let bind_group = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: None,
            layout: &pipeline.get_bind_group_layout(0),
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: results.as_entire_binding(),
            }],
        });
        if let Some(error) = pollster::block_on(scope.pop()) {
            bail!("GPU rejected the test harness: {error}");
        }

        // Dispatch one invocation and copy the results back.
        let mut encoder = self.device.create_command_encoder(&Default::default());
        {
            let mut pass = encoder.begin_compute_pass(&Default::default());
            pass.set_pipeline(&pipeline);
            pass.set_bind_group(0, &bind_group, &[]);
            pass.dispatch_workgroups(1, 1, 1);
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
    }

    #[test]
    fn rejects_unsupported_test_signatures() {
        for source in [
            "fn test_args(x: u32) -> bool { return x == 1u; }",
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
                      fn test_c() -> mat2x2f { return mat2x2f(); }";
        let found = cases(source).unwrap();
        let wgsl = format!("{source}\n{}", harness(&found));
        assert_eq!(wgsl.matches("fisher_harness_results[").count(), 7);
        assert!(wgsl.contains("select(0u, 1u, result[1] == 1.0)"));
        assert!(wgsl.contains("select(0u, 1u, result[1][1] == 1.0)"));
        shader::validate(&wgsl).unwrap();
    }
}
