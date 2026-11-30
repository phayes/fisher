//! Reusable WESL correctness tests, independent of Fisher's repository and CLI.
//!
//! Compile explicit modules through a caller-provided WESL resolver, inspect the
//! resulting plan without a GPU, then execute it with a reusable [`Runner`].
//! Every test requires `@expects(...)`, including boolean predicates.
//! Every test/configuration gets its own dispatch and fresh private/workgroup
//! state. This module neither renders templates nor prints or sets exit codes.

mod compile;
mod expectation;
mod gpu;
mod report;

pub use compile::compile;
pub use gpu::Runner;
pub use report::{Component, Failure, ScalarValue, TestOutcome, TestReport, Value, ValueShape};

use std::{collections::BTreeMap, fmt, sync::Arc};
use wesl::{resolver::Resolver, syntax::ModulePath};

/// Explicit roots to discover tests in. Imports are provided by the resolver;
/// imported `test_` functions are helpers, not additional discovered tests.
pub struct TestInput<'a> {
    pub resolver: &'a dyn Resolver,
    pub modules: Vec<ModulePath>,
}

/// One one-dimensional workgroup and its pipeline overrides.
#[derive(Clone, Debug)]
pub struct Configuration {
    pub name: String,
    pub workgroup_size: u32,
    /// Linked WGSL override names (or numeric @id keys), as accepted by wgpu.
    /// Overrides absent from a particular module are ignored.
    pub constants: BTreeMap<String, f64>,
}

impl Configuration {
    pub fn new(name: impl Into<String>, workgroup_size: u32) -> Self {
        Self {
            name: name.into(),
            workgroup_size,
            constants: BTreeMap::new(),
        }
    }
}

/// Compilation policy. No Fisher paths or workgroup-size conventions are implicit.
#[derive(Clone, Debug)]
pub struct CompileOptions {
    /// No-argument tests run once with this configuration (size must be 1).
    pub invocation: Configuration,
    /// Each lane-argument test runs at every configuration. Must not be empty
    /// when lane-argument tests are present.
    pub workgroups: Vec<Configuration>,
    pub features: BTreeMap<String, bool>,
}

impl Default for CompileOptions {
    fn default() -> Self {
        Self {
            invocation: Configuration::new("invocation", 1),
            workgroups: vec![Configuration::new("workgroup_size=1", 1)],
            features: BTreeMap::new(),
        }
    }
}

/// Stable source identity plus execution configuration.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TestId {
    pub module: String,
    pub function: String,
    pub configuration: String,
}

/// A compiled test/configuration. Implementation details cannot be mutated after
/// validation; source and expected values are inspectable through accessors.
#[derive(Clone, Debug)]
pub struct PlannedTest {
    id: TestId,
    source_range: std::ops::Range<usize>,
    workgroup_size: u32,
    workgroup_storage_bytes: u64,
    expected: Value,
    wgsl: Arc<str>,
    entry_point: String,
    constants: Vec<(String, f64)>,
}

impl PlannedTest {
    pub fn id(&self) -> &TestId {
        &self.id
    }
    /// Byte range of the original WESL function declaration in `id().module`.
    pub fn source_range(&self) -> std::ops::Range<usize> {
        self.source_range.clone()
    }
    pub fn workgroup_size(&self) -> u32 {
        self.workgroup_size
    }
    /// Workgroup storage used by this entry point after override specialization.
    pub fn workgroup_storage_bytes(&self) -> u64 {
        self.workgroup_storage_bytes
    }
    pub fn expected(&self) -> &Value {
        &self.expected
    }
    pub fn wgsl(&self) -> &str {
        &self.wgsl
    }
    pub fn entry_point(&self) -> &str {
        &self.entry_point
    }
    pub fn constants(&self) -> &[(String, f64)] {
        &self.constants
    }
    fn slots(&self) -> usize {
        self.workgroup_size as usize * self.expected.components.len()
    }
}

/// Fully compiled and pipeline-specialized tests; creating a plan needs no GPU.
#[derive(Clone, Debug)]
pub struct TestPlan {
    tests: Vec<PlannedTest>,
}

impl TestPlan {
    /// Retain selected tests, preserving their order. Callers that omit optional
    /// configurations should report the omitted coverage separately.
    pub fn retain(&mut self, predicate: impl FnMut(&PlannedTest) -> bool) {
        self.tests.retain(predicate);
    }

    pub fn tests(&self) -> &[PlannedTest] {
        &self.tests
    }
}

/// An input or shader compilation failure, distinct from an assertion failure.
#[derive(Debug)]
pub struct CompileError {
    pub module: Option<String>,
    pub diagnostic: String,
}

impl fmt::Display for CompileError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if let Some(module) = &self.module {
            write!(f, "in test module {module}: ")?;
        }
        f.write_str(&self.diagnostic)
    }
}
impl std::error::Error for CompileError {}

/// GPU initialization/execution failure. Completed results are retained if a
/// later test cannot run; the failed execution itself is never counted as pass.
#[derive(Debug)]
pub struct RunError {
    pub test: Option<TestId>,
    pub completed: TestReport,
    pub diagnostic: String,
}
impl fmt::Display for RunError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if let Some(test) = &self.test {
            write!(
                f,
                "{}::{} [{}]: ",
                test.module, test.function, test.configuration
            )?;
        }
        f.write_str(&self.diagnostic)
    }
}
impl std::error::Error for RunError {}
