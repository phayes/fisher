use super::{PlannedTest, RunError, TestOutcome, TestPlan, TestReport};
use anyhow::{Context, Result, bail, ensure};
use rayon::prelude::*;
use std::sync::Arc;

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
    /// Tests run in parallel on the global rayon thread pool, and this call
    /// blocks until they finish. Run it on a worker thread if your application
    /// must remain responsive. Outcomes are reported in plan order.
    ///
    /// ```no_run
    /// use crate::test::{Runner, RunError, TestPlan};
    ///
    /// fn check(runner: &Runner, plan: &TestPlan) -> Result<bool, RunError> {
    ///     let report = runner.run(plan)?;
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
    pub fn run(&self, plan: &TestPlan) -> std::result::Result<TestReport, RunError> {
        // Tests that share a shader source and overrides run as one batch;
        // batches run in parallel.
        let batches: Vec<_> = plan
            .tests()
            .chunk_by(|a, b| Arc::ptr_eq(&a.wgsl, &b.wgsl) && a.constants == b.constants)
            .collect();
        let results: Vec<_> = batches
            .into_par_iter()
            .map(|batch| pollster::block_on(self.run_batch(batch)))
            .collect();

        // Report outcomes in plan order, up to the first test that could not finish.
        let mut report = TestReport::default();
        for (outcomes, stop) in results {
            report.outcomes.extend(outcomes);
            if let Some((test, error)) = stop {
                return Err(RunError {
                    test: Some(test.id().clone()),
                    completed: report,
                    diagnostic: format!("{error:#}"),
                });
            }
        }
        Ok(report)
    }

    /// Runs tests that share one shader source and set of overrides.
    ///
    /// Returns outcomes for the leading tests that finished. If a test could
    /// not finish, also returns it with its error; later tests do not run.
    async fn run_batch<'a>(
        &self,
        batch: &'a [PlannedTest],
    ) -> (Vec<TestOutcome>, Option<(&'a PlannedTest, anyhow::Error)>) {
        // Dispatch only the tests before the first one the device cannot support.
        let mut stop = None;
        let mut runnable = batch.len();
        for (index, test) in batch.iter().enumerate() {
            if let Err(error) = self.check_limits(test) {
                stop = Some((index, error));
                runnable = index;
                break;
            }
        }
        let dispatches: Vec<_> = batch[..runnable]
            .iter()
            .map(|test| Dispatch {
                entry_point: test.entry_point(),
                workgroup_size: test.workgroup_size(),
                slots: test.slots(),
            })
            .collect();

        // An execution error always precedes the limit failure, so it takes its place.
        let mut slots = Vec::new();
        if let Some(first) = batch.first()
            && !dispatches.is_empty()
        {
            let (results, error) = self
                .execute(first.wgsl(), first.constants(), &dispatches)
                .await;
            slots = results;
            if error.is_some() {
                stop = error;
            }
        }
        let outcomes = batch
            .iter()
            .zip(&slots)
            .map(|(test, slots)| super::report::evaluate(test, slots))
            .collect();
        (outcomes, stop.map(|(index, error)| (&batch[index], error)))
    }

    /// Runs each dispatch as one workgroup of `wgsl`, each with its own zeroed
    /// result buffer, and submits them together.
    ///
    /// Returns the result slots of the leading dispatches that ran, in order.
    /// If a dispatch cannot run, also returns its index and the error; it and
    /// later dispatches do not run. A failure that affects the whole shader or
    /// submission is reported at index 0 with no results.
    async fn execute(
        &self,
        wgsl: &str,
        constants: &[(String, f64)],
        dispatches: &[Dispatch<'_>],
    ) -> (Vec<Vec<u32>>, Option<(usize, anyhow::Error)>) {
        let constants: Vec<_> = constants
            .iter()
            .map(|(key, value)| (key.as_str(), *value))
            .collect();

        // Compile the shader once for every dispatch.
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let module = self
            .device
            .create_shader_module(wgpu::ShaderModuleDescriptor {
                label: None,
                source: wgpu::ShaderSource::Wgsl(wgsl.into()),
            });
        if let Some(error) = scope.pop().await {
            return (
                Vec::new(),
                Some((0, anyhow::anyhow!("GPU rejected the test harness: {error}"))),
            );
        }

        // Prepare every dispatch in parallel, then keep those before the
        // first one the GPU rejects.
        let attempts: Vec<_> = dispatches
            .par_iter()
            .map(|dispatch| pollster::block_on(self.prepare(&module, &constants, dispatch)))
            .collect();
        let mut prepared = Vec::new();
        let mut stop = None;
        for (index, attempt) in attempts.into_iter().enumerate() {
            match attempt {
                Ok(ready) => prepared.push(ready),
                Err(error) => {
                    stop = Some((index, error));
                    break;
                }
            }
        }

        match self.submit(&prepared) {
            Ok(results) => (results, stop),
            Err(error) => (Vec::new(), Some((0, error))),
        }
    }

    /// Creates the pipeline, bind group, and buffers for one dispatch of
    /// `module`. Returns an error if the dispatch exceeds device limits or the
    /// GPU rejects the pipeline.
    async fn prepare(
        &self,
        module: &wgpu::ShaderModule,
        constants: &[(&str, f64)],
        dispatch: &Dispatch<'_>,
    ) -> Result<Prepared> {
        // Check the dispatch against device limits.
        let size = (dispatch.slots * size_of::<u32>()) as u64;
        let limits = self.device.limits();
        ensure!(
            dispatch.workgroup_size <= limits.max_compute_invocations_per_workgroup
                && dispatch.workgroup_size <= limits.max_compute_workgroup_size_x,
            "workgroup size {} exceeds device limits",
            dispatch.workgroup_size
        );
        ensure!(
            size <= limits.max_buffer_size && size <= limits.max_storage_buffer_binding_size,
            "test result buffer exceeds device limits"
        );

        // Build the pipeline, turning validation errors into a Result.
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
        let pipeline = self
            .device
            .create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
                label: Some(dispatch.entry_point),
                layout: None,
                module,
                entry_point: Some(dispatch.entry_point),
                compilation_options: wgpu::PipelineCompilationOptions {
                    constants,
                    ..Default::default()
                },
                cache: None,
            });
        if let Some(error) = scope.pop().await {
            bail!("GPU rejected the test harness: {error}");
        }

        // Create the buffers and bind group; only query the layout after
        // pipeline validation has succeeded.
        let scope = self.device.push_error_scope(wgpu::ErrorFilter::Validation);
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
        if let Some(error) = scope.pop().await {
            bail!("GPU rejected the test harness: {error}");
        }
        Ok(Prepared {
            pipeline,
            bind_group,
            results,
            readback,
            size,
        })
    }

    /// Dispatches each prepared pipeline as one workgroup in a single
    /// submission, waits for it, and returns each dispatch's result slots in order.
    fn submit(&self, prepared: &[Prepared]) -> Result<Vec<Vec<u32>>> {
        if prepared.is_empty() {
            return Ok(Vec::new());
        }

        // Dispatch one workgroup per pipeline and copy each result buffer back.
        let mut encoder = self.device.create_command_encoder(&Default::default());
        {
            let mut pass = encoder.begin_compute_pass(&Default::default());
            for ready in prepared {
                pass.set_pipeline(&ready.pipeline);
                pass.set_bind_group(0, &ready.bind_group, &[]);
                pass.dispatch_workgroups(1, 1, 1);
            }
        }
        for ready in prepared {
            encoder.copy_buffer_to_buffer(&ready.results, 0, &ready.readback, 0, ready.size);
        }
        let submission = self.queue.submit([encoder.finish()]);

        // Map every readback buffer and wait for this submission only.
        let (sender, receiver) = std::sync::mpsc::channel();
        for ready in prepared {
            let sender = sender.clone();
            ready
                .readback
                .map_async(wgpu::MapMode::Read, .., move |result| {
                    let _ = sender.send(result);
                });
        }
        drop(sender);
        self.device.poll(wgpu::PollType::Wait {
            submission_index: Some(submission),
            timeout: None,
        })?;
        for _ in prepared {
            receiver.recv()??;
        }

        // Decode the slots.
        prepared
            .iter()
            .map(|ready| {
                let bytes = ready.readback.get_mapped_range(..)?;
                Ok(bytes
                    .as_chunks::<4>()
                    .0
                    .iter()
                    .map(|&chunk| u32::from_le_bytes(chunk))
                    .collect())
            })
            .collect()
    }
}

/// One compute entry point to run as a single workgroup.
struct Dispatch<'a> {
    /// Entry point name in the shader source.
    entry_point: &'a str,
    /// Invocations in the workgroup, checked against device limits.
    workgroup_size: u32,
    /// Number of `u32` result slots the entry point writes.
    slots: usize,
}

/// GPU objects for one dispatch, ready to submit.
struct Prepared {
    pipeline: wgpu::ComputePipeline,
    bind_group: wgpu::BindGroup,
    results: wgpu::Buffer,
    readback: wgpu::Buffer,
    /// Size of each buffer in bytes.
    size: u64,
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
            "nibe_gpu".parse().unwrap(),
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
                            .mangle(&"nibe_gpu::workgroup".parse().unwrap(), name),
                        f64::from(value),
                    )
                })
                .collect();
                let size = x * y * z;
                let dispatch = Dispatch {
                    entry_point: "main",
                    workgroup_size: size,
                    slots: size as usize,
                };
                let (results, error) = runner.execute(&wgsl, &constants, &[dispatch]).await;
                assert!(error.is_none(), "{:?}", error.map(|(_, e)| e));
                assert_eq!(results, vec![vec![size * (size - 1) / 2; size as usize]]);
            }
        });
    }
}
