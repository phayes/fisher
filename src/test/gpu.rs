use super::{PlannedTest, RunError, TestPlan, TestReport};
use anyhow::{Context, Result, bail, ensure};

/// Runs compiled tests on a GPU and returns typed results.
///
/// Use [`Self::new`] for automatic adapter selection or [`Self::from_device`]
/// to reuse an application's device. Reuse the runner across plans to avoid
/// reopening the device. See [`Self::run`] for result handling.
pub struct Runner {
    device: wgpu::Device,
    queue: wgpu::Queue,
    adapter_info: Option<wgpu::AdapterInfo>,
}

impl Runner {
    /// Creates a runner from a device and its matching queue.
    ///
    /// Enable `wgpu::Features::SUBGROUP` on the device if your plans require it.
    /// This runner cannot report adapter details through [`Self::adapter_info`].
    pub fn from_device(device: wgpu::Device, queue: wgpu::Queue) -> Self {
        Self {
            device,
            queue,
            adapter_info: None,
        }
    }

    /// Limits enabled on this device, including caller-owned devices.
    pub fn limits(&self) -> wgpu::Limits {
        self.device.limits()
    }

    /// Whether the execution device has subgroup support enabled.
    pub fn supports_subgroups(&self) -> bool {
        self.device.features().contains(wgpu::Features::SUBGROUP)
    }

    /// Adapter details when the runner created the device itself.
    pub fn adapter_info(&self) -> Option<&wgpu::AdapterInfo> {
        self.adapter_info.as_ref()
    }

    /// Checks whether the device supports the test's subgroup and resource needs.
    ///
    /// Returns an error for unsupported subgroups or exceeded dispatch, workgroup
    /// storage, or result-buffer limits. No GPU work is submitted; pipeline
    /// creation during [`Self::run`] may still reject other shader requirements.
    pub fn check_limits(&self, test: &PlannedTest) -> Result<()> {
        ensure!(
            !test.enable_subgroups || self.supports_subgroups(),
            "GPU test requires the SUBGROUP device feature"
        );
        check_test_limits(test, &self.device.limits())
    }

    /// Opens a device with the adapter's compute and buffer limits, enabling
    /// `wgpu::Features::SUBGROUP` when supported.
    ///
    /// Set `WGPU_BACKEND` (for example `vulkan`, `metal`, `dx12` or `gl`) to
    /// limit which backends are searched, and `WGPU_POWER_PREF` (`low` or
    /// `high`) to prefer an integrated or discrete GPU. Fails if no adapter is
    /// available on the allowed backends.
    /// Use [`Self::from_device`] for custom adapter selection, features, or limits.
    /// Device creation failures also return [`RunError`].
    pub async fn new() -> std::result::Result<Self, RunError> {
        Self::open().await.map_err(|e| RunError {
            test: None,
            completed: TestReport::default(),
            diagnostic: format!("{e:#}"),
        })
    }

    async fn open() -> Result<Self> {
        let instance =
            wgpu::Instance::new(wgpu::InstanceDescriptor::new_without_display_handle_from_env());
        let adapter = instance
            .request_adapter(&wgpu::RequestAdapterOptions {
                power_preference: wgpu::PowerPreference::from_env().unwrap_or_default(),
                ..Default::default()
            })
            .await
            .context("GPU tests NOT RUN: no GPU adapter available")?;
        let info = adapter.get_info();
        let (device, queue) = adapter
            .request_device(&wgpu::DeviceDescriptor {
                required_limits: compute_limits(&adapter.limits()),
                required_features: adapter.features() & wgpu::Features::SUBGROUP,
                ..Default::default()
            })
            .await
            .context("GPU tests NOT RUN: could not open the GPU device")?;
        Ok(Self {
            device,
            queue,
            adapter_info: Some(info),
        })
    }

    /// Runs the plan and returns values and assertion failures for every test.
    ///
    /// Assertion failures do not stop execution or return `Err`; check
    /// [`TestReport::is_success`]. An execution error stops the run and returns
    /// [`RunError`] with the completed results. Each test starts with fresh
    /// private and workgroup state.
    ///
    /// This call can block while waiting for the GPU. Run it on a worker thread
    /// if your application must remain responsive.
    ///
    /// ```no_run
    /// use crate::test::{Runner, RunError, TestPlan};
    ///
    /// async fn check(runner: &Runner, plan: &TestPlan) -> Result<bool, RunError> {
    ///     let report = runner.run(plan).await?;
    ///     for outcome in &report.outcomes {
    ///         for failure in &outcome.failures {
    ///             eprintln!("{:?}, lane {}, {:?}: expected {}, received {}",
    ///                 outcome.id, failure.lane, failure.component,
    ///                 failure.expected, failure.actual);
    ///         }
    ///     }
    ///     Ok(report.is_success())
    /// }
    /// ```
    pub async fn run(&self, plan: &TestPlan) -> std::result::Result<TestReport, RunError> {
        // Each test gets a separate dispatch and fresh buffers in execute().
        let mut report = TestReport::default();
        for test in plan.tests() {
            let result = match self.check_limits(test) {
                Err(error) => Err(error),
                Ok(()) => {
                    self.execute(
                        test.wgsl(),
                        &[(test.entry_point().to_owned(), test.workgroup_size())],
                        test.constants(),
                        test.slots(),
                    )
                    .await
                }
            };
            match result {
                Ok(slots) => report.outcomes.push(super::report::evaluate(test, &slots)),
                Err(error) => {
                    return Err(RunError {
                        test: Some(test.id().clone()),
                        completed: report,
                        diagnostic: format!("{error:#}"),
                    });
                }
            }
        }
        Ok(report)
    }

    /// Runs each `(entry point, workgroup size)` from `wgsl` as one workgroup
    /// and returns the `count` result slots they share.
    async fn execute(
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
        let mut pipelines = Vec::new();
        for (entry_point, _) in entry_points {
            let pipeline = self
                .device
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
            pipelines.push(pipeline);
        }
        if let Some(error) = scope.pop().await {
            bail!("GPU rejected the test harness: {error}");
        }
        // Only query layouts after pipeline validation has succeeded.
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let pipelines: Vec<_> = pipelines
            .into_iter()
            .map(|pipeline| {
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
        if let Some(error) = scope.pop().await {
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

// Request only the capabilities the runner uses, preserving defaults elsewhere.
fn compute_limits(adapter: &wgpu::Limits) -> wgpu::Limits {
    wgpu::Limits {
        max_compute_invocations_per_workgroup: adapter.max_compute_invocations_per_workgroup,
        max_compute_workgroup_size_x: adapter.max_compute_workgroup_size_x,
        max_compute_workgroup_storage_size: adapter.max_compute_workgroup_storage_size,
        max_buffer_size: adapter.max_buffer_size,
        max_storage_buffer_binding_size: adapter.max_storage_buffer_binding_size,
        ..Default::default()
    }
}

fn check_test_limits(test: &PlannedTest, limits: &wgpu::Limits) -> Result<()> {
    ensure!(
        test.workgroup_size() <= limits.max_compute_invocations_per_workgroup
            && test.workgroup_size() <= limits.max_compute_workgroup_size_x,
        "workgroup size {} exceeds device limits",
        test.workgroup_size()
    );
    ensure!(
        test.workgroup_storage_bytes() <= u64::from(limits.max_compute_workgroup_storage_size),
        "workgroup storage requires {} bytes, device supports {}",
        test.workgroup_storage_bytes(),
        limits.max_compute_workgroup_storage_size
    );
    let bytes = u64::try_from(test.slots())?
        .checked_mul(4)
        .context("test result buffer size overflow")?;
    ensure!(
        bytes <= limits.max_buffer_size && bytes <= limits.max_storage_buffer_binding_size,
        "test result buffer requires {bytes} bytes, exceeding device limits"
    );
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use wesl::{
        Mangler,
        resolver::{FileResolver, Router},
    };

    fn resource_test() -> PlannedTest {
        use super::super::{CompileOptions, Configuration, TestInput};
        let mut resolver = wesl::resolver::VirtualResolver::new();
        let path = "package::resources".parse().unwrap();
        resolver.add_module(
            path,
            r#"
            override count: u32 = 1u;
            var<workgroup> first: array<u32, count>;
            var<workgroup> second: array<u32, count>;
            var<workgroup> unused: array<u32, 100000>;
            @expects(vec2u(1u, 2u))
            fn test_scratch(lane: u32) -> vec2u {
                first[lane] = 1u;
                second[lane] = 2u;
                workgroupBarrier();
                return vec2u(first[lane], second[lane]);
            }
        "#
            .to_owned()
            .into(),
        );
        let mut config = Configuration::new("large", 257);
        config.constants.insert("count".into(), 257.0);
        let plan = super::super::compile(
            &TestInput {
                resolver: &resolver,
                modules: vec!["package::resources".parse().unwrap()],
            },
            &CompileOptions {
                workgroups: vec![config],
                ..Default::default()
            },
        )
        .unwrap();
        plan.tests()[0].clone()
    }

    #[test]
    fn specialized_scratch_and_result_limits_are_checked_without_a_gpu() {
        let test = resource_test();
        // Each live array is independently rounded to the WebGPU 16-byte unit;
        // dead globals do not contribute, and override sizes are resolved.
        assert_eq!(test.workgroup_storage_bytes(), 2080);
        let mut limits = wgpu::Limits {
            max_compute_invocations_per_workgroup: 257,
            max_compute_workgroup_size_x: 257,
            max_compute_workgroup_storage_size: 2080,
            max_buffer_size: 2056,
            max_storage_buffer_binding_size: 2056,
            ..Default::default()
        };
        check_test_limits(&test, &limits).unwrap();
        limits.max_compute_workgroup_storage_size = 2079;
        assert!(
            check_test_limits(&test, &limits)
                .unwrap_err()
                .to_string()
                .contains("workgroup storage")
        );
        limits.max_compute_workgroup_storage_size = 2080;
        limits.max_buffer_size = 2055;
        assert!(
            check_test_limits(&test, &limits)
                .unwrap_err()
                .to_string()
                .contains("result buffer")
        );
        limits.max_buffer_size = 2056;
        limits.max_storage_buffer_binding_size = 2055;
        assert!(
            check_test_limits(&test, &limits)
                .unwrap_err()
                .to_string()
                .contains("result buffer")
        );
        limits.max_storage_buffer_binding_size = 2056;
        limits.max_compute_workgroup_size_x = 256;
        assert!(
            check_test_limits(&test, &limits)
                .unwrap_err()
                .to_string()
                .contains("workgroup size")
        );
        limits.max_compute_workgroup_size_x = 257;
        limits.max_compute_invocations_per_workgroup = 256;
        assert!(
            check_test_limits(&test, &limits)
                .unwrap_err()
                .to_string()
                .contains("workgroup size")
        );
    }

    #[test]
    fn device_request_enables_adapter_compute_resources() {
        let adapter = wgpu::Limits {
            max_compute_invocations_per_workgroup: 1024,
            max_compute_workgroup_size_x: 1024,
            max_compute_workgroup_storage_size: 32768,
            max_buffer_size: 1 << 30,
            max_storage_buffer_binding_size: 1 << 29,
            ..Default::default()
        };
        // Every copied field differs from its default, so a dropped copy fails.
        let defaults = wgpu::Limits::default();
        assert_ne!(adapter.max_buffer_size, defaults.max_buffer_size);
        assert_ne!(
            adapter.max_storage_buffer_binding_size,
            defaults.max_storage_buffer_binding_size
        );
        let requested = compute_limits(&adapter);
        assert_eq!(requested.max_compute_invocations_per_workgroup, 1024);
        assert_eq!(requested.max_compute_workgroup_size_x, 1024);
        assert_eq!(requested.max_compute_workgroup_storage_size, 32768);
        assert_eq!(requested.max_buffer_size, adapter.max_buffer_size);
        assert_eq!(
            requested.max_storage_buffer_binding_size,
            adapter.max_storage_buffer_binding_size
        );
    }

    // Keep coverage of real 2D/3D dispatches alongside the public API's current
    // one-dimensional lane tests. This exercises the same readback backend.
    #[test]
    fn dimensional_reduction_runs_on_every_lane() {
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
        let mut resolver = Router::new();
        resolver.mount_resolver(
            "taadle".parse().unwrap(),
            FileResolver::new(root.join("shaders")),
        );
        resolver.mount_resolver(
            "package".parse().unwrap(),
            FileResolver::new(root.join("tests/shaders")),
        );
        let compiler = wesl::Compiler::new_with_resolver(Default::default(), resolver);
        let wgsl = compiler
            .compile_module(&"package::reduce_sum_dimensional".parse().unwrap())
            .unwrap()
            .syntax
            .to_string();
        pollster::block_on(async {
            let runner = Runner::new().await.unwrap();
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
                            .mangle(&"taadle::compute_config".parse().unwrap(), name),
                        f64::from(value),
                    )
                })
                .collect();
                let size = x * y * z;
                let results = runner
                    .execute(&wgsl, &[("main".into(), size)], &constants, size as usize)
                    .await
                    .unwrap();
                assert_eq!(results, vec![size * (size - 1) / 2; size as usize]);
            }
        });
    }
}
