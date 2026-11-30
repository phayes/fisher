use super::{RunError, TestPlan, TestReport};
use anyhow::{Context, Result, bail, ensure};

/// A GPU device used to run test harnesses.
pub struct Runner {
    device: wgpu::Device,
    queue: wgpu::Queue,
}

impl Runner {
    /// Use a caller-owned device and its queue (they must belong together).
    pub fn from_device(device: wgpu::Device, queue: wgpu::Queue) -> Self {
        Self { device, queue }
    }

    /// Request the default adapter/device. Callers needing adapter selection or
    /// custom limits can use `from_device` instead.
    pub async fn new() -> std::result::Result<Self, RunError> {
        Self::open().await.map_err(|e| RunError {
            test: None,
            completed: TestReport::default(),
            diagnostic: format!("{e:#}"),
        })
    }

    async fn open() -> Result<Self> {
        let instance = wgpu::Instance::default();
        let adapter = instance
            .request_adapter(&wgpu::RequestAdapterOptions::default())
            .await
            .context("GPU tests NOT RUN: no GPU adapter available")?;
        let (device, queue) = adapter
            .request_device(&wgpu::DeviceDescriptor::default())
            .await
            .context("GPU tests NOT RUN: could not open the GPU device")?;
        Ok(Self::from_device(device, queue))
    }

    /// Execute sequentially, retaining typed values and every failed component.
    /// Each test has its own dispatch and buffers. Assertion failures are normal
    /// report data. Execution errors retain the completed part of the report.
    ///
    /// Native readback currently waits on device polling; run this on a worker
    /// thread when integrating with an application that must remain responsive.
    pub async fn run(&self, plan: &TestPlan) -> std::result::Result<TestReport, RunError> {
        let mut report = TestReport::default();
        for test in plan.tests() {
            let result = self
                .execute(
                    test.wgsl(),
                    &[(test.entry_point().to_owned(), test.workgroup_size())],
                    test.constants(),
                    test.slots(),
                )
                .await;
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

#[cfg(test)]
mod tests {
    use super::*;
    use wesl::{
        Mangler,
        resolver::{FileResolver, Router},
    };

    // Keep coverage of real 2D/3D dispatches alongside the public API's current
    // one-dimensional lane tests. This exercises the same readback backend.
    #[test]
    #[ignore = "requires a GPU adapter"]
    fn dimensional_reduction_runs_on_every_lane() {
        let root = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
        let mut resolver = Router::new();
        resolver.mount_resolver(
            "fisher".parse().unwrap(),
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
                            .mangle(&"fisher::compute_config".parse().unwrap(), name),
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
