//! Compile and run WESL tests with typed expectations and per-lane failure reports.
//!
//! Supply test modules through a WESL resolver, call [`compile()`] without a GPU,
//! then execute the resulting [`TestPlan`] with a [`Runner`]. The API accepts
//! ordinary WESL sources; it does not require templates or a repository layout.
//! It currently lives in the Nibe binary, so the Rust examples below use
//! `crate::test` from within that crate.
//!
//! # Writing shader tests
//!
//! Name test functions with a `test_` prefix and give each one an
//! `@expects(...)` attribute. Helpers use other names and have no expectation.
//! Every module listed in [`TestInput::modules`] must contain at least one test.
//! Imported functions are callable helpers, not additional discovered tests.
//!
//! ```wesl
//! fn round_up(value: u32, multiple: u32) -> u32 {
//!     return ((value + multiple - 1u) / multiple) * multiple;
//! }
//!
//! @expects(12u)
//! fn test_round_up() -> u32 {
//!     return round_up(10u, 3u);
//! }
//!
//! @expects(vec2<bool>(true))
//! fn test_round_up_boundaries() -> vec2<bool> {
//!     return vec2(round_up(0u, 3u) == 0u, round_up(9u, 3u) == 9u);
//! }
//! ```
//!
//! Return the actual value when possible so failures show both expected and
//! received values. Boolean vectors let you check several predicates while
//! keeping each failed comparison visible in the report.
//!
//! Tests may return `bool`, `i32`, `u32`, `f32`, vectors of those types, or f32
//! matrices. Arrays, structs, and functions without a result are unsupported.
//! The expectation must match the return type and shape: `@expects(vec2u(4u))`
//! expects two fours, while `@expects(4u)` expects a scalar. Matrix constructors
//! list columns.
//!
//! `@expects` accepts one expression containing literals and scalar, vector, or
//! matrix constructors. Named constants, arithmetic, and ordinary function calls
//! are unsupported in the attribute. Return a boolean predicate when computing
//! the expected result requires an expression.
//!
//! # Floating-point comparisons
//!
//! Expectations use exact equality: positive and negative zero compare equal,
//! and NaN never matches. For an approximate result, return a comparison using a
//! tolerance chosen for the calculation:
//!
//! ```wesl
//! @expects(true)
//! fn test_square_root() -> bool {
//!     return abs(sqrt(2.0) - 1.41421356) <= 0.000001;
//! }
//! ```
//!
//! An absolute tolerance bounds the difference directly; a relative tolerance
//! scales it by the larger magnitude. Combine them when values may approach
//! zero. Choose independent reference values or a closed-form result, rather
//! than calculating the expectation with the function under test. Exercise
//! ordinary inputs and contract boundaries; a faulty implementation should be
//! able to make the test fail.
//!
//! # Workgroup tests
//!
//! A test with no arguments runs once using [`CompileOptions::invocation`]. A
//! test with one `u32` argument runs on every lane for each configuration in
//! [`CompileOptions::workgroups`]. The argument is the zero-based local invocation
//! index, and every lane must match the same expectation.
//!
//! A test can instead take one struct whose members all have builtin attributes,
//! including `@builtin(local_invocation_index)`. It receives the actual builtin
//! values, so the struct's name and member names are up to you.
//!
//! ```wesl
//! var<workgroup> shared_value: u32;
//!
//! fn broadcast_first(value: u32, lane: u32) -> u32 {
//!     if lane == 0u {
//!         shared_value = value;
//!     }
//!     workgroupBarrier();
//!     return shared_value;
//! }
//!
//! @expects(7u)
//! fn test_broadcast(lane: u32) -> u32 {
//!     return broadcast_first(lane + 7u, lane);
//! }
//! ```
//!
//! Choose configurations that include size one and odd sizes. All lanes must
//! reach collective operations and barriers in uniform control flow; do not
//! put a collective inside `if lane == 0u`. Each test starts with fresh private
//! and workgroup state. Test scratch reuse by calling operations repeatedly
//! within one test, rather than depending on a previous test's state.
//!
//! Write ordinary functions, not shader entry points. Test modules and their
//! linked dependencies cannot declare resource bindings. For subgroup tests,
//! set [`CompileOptions::enable_subgroups`] and enable any WESL conditional flags
//! separately through [`CompileOptions::features`]. The execution device must
//! have `wgpu::Features::SUBGROUP` enabled.
//!
//! # Compiling and running from Rust
//!
//! This example supplies an in-memory module. A file resolver can supply files
//! instead, and a WESL router can make library imports available to the tests.
//!
//! ```no_run
//! use crate::test::{compile, CompileOptions, Runner, TestInput};
//! use wesl::resolver::VirtualResolver;
//!
//! # fn main() -> Result<(), Box<dyn std::error::Error>> {
//! let mut resolver = VirtualResolver::new();
//! let module = "package::arithmetic".parse()?;
//! resolver.add_module(module, r#"
//!     @expects(12u)
//!     fn test_round_up() -> u32 {
//!         return ((10u + 3u - 1u) / 3u) * 3u;
//!     }
//! "#.into());
//! let input = TestInput {
//!     resolver: &resolver,
//!     modules: vec!["package::arithmetic".parse()?],
//! };
//! let plan = compile(&input, &CompileOptions::default())?;
//! // Select a GPU and run the compiled tests, waiting for their results.
//! let report = pollster::block_on(Runner::new())?.run(&plan)?;
//! // Execution can succeed even when a test returns an unexpected value.
//! assert!(report.is_success(), "{report:#?}");
//! # Ok(())
//! # }
//! ```
//!
//! Compilation checks test signatures, expectations, and shader validity; it
//! does not establish GPU correctness. [`Runner::new`] returns an error when no
//! adapter is available. Use [`Runner::from_device`] to select your own device.
//!
//! # Reading results
//!
//! An assertion mismatch appears in [`TestOutcome::failures`]; it does not stop
//! later tests. Each [`Failure`] identifies the lane, scalar/vector/matrix
//! component, and expected and actual values. Lane and component indices start
//! at zero. Matrix components use column and row coordinates.
//!
//! [`CompileError`] means a plan could not be built. [`RunError`] means execution
//! could not finish and includes the completed results in [`RunError::completed`].
//! An empty report is successful by definition, so inspect the outcomes when
//! reporting coverage. If you filter a plan with [`TestPlan::retain`], report the
//! omitted configurations separately; skipped tests do not establish correctness.

mod compile;
mod expectation;
mod gpu;
mod report;

pub use compile::compile;
pub use gpu::Runner;
pub use report::{Component, Failure, ScalarValue, TestOutcome, TestReport, Value, ValueShape};

use std::{collections::BTreeMap, fmt, sync::Arc};
use wesl::{resolver::Resolver, syntax::ModulePath};

/// Sources to compile as tests. See the [module guide](self) for a complete example.
pub struct TestInput<'a> {
    /// Resolves the test modules and all their imports.
    pub resolver: &'a dyn Resolver,
    /// Nonempty list of distinct module paths in discovery order.
    pub modules: Vec<ModulePath>,
}

/// A named workgroup size and its pipeline override values.
///
/// ```
/// use crate::test::Configuration;
///
/// let mut config = Configuration::new("eight lanes", 8);
/// config.constants.insert("SIZE".into(), 8.0);
/// ```
#[derive(Clone, Debug)]
pub struct Configuration {
    /// Nonempty label, unique across the invocation and workgroup configurations.
    pub name: String,
    /// Number of invocations in the X dimension; must be greater than zero.
    pub workgroup_size: u32,
    /// Finite pipeline override values keyed by linked WGSL name or numeric `@id`.
    /// Absent overrides are ignored. Set size-dependent overrides explicitly;
    /// `workgroup_size` does not set them for you.
    pub constants: BTreeMap<String, f64>,
}

impl Configuration {
    /// Creates a configuration with no overrides. [`compile()`] validates it.
    pub fn new(name: impl Into<String>, workgroup_size: u32) -> Self {
        Self {
            name: name.into(),
            workgroup_size,
            constants: BTreeMap::new(),
        }
    }
}

/// Selects execution configurations, WESL features, and subgroup support.
///
/// The default runs both no-argument and workgroup tests at size one, with
/// no overrides or enabled features. Supply more sizes to cover workgroup behavior:
///
/// ```
/// use crate::test::{CompileOptions, Configuration};
///
/// let options = CompileOptions {
///     workgroups: [1, 3, 8].into_iter()
///         .map(|size| Configuration::new(format!("size={size}"), size))
///         .collect(),
///     ..Default::default()
/// };
/// ```
#[derive(Clone, Debug)]
pub struct CompileOptions {
    /// No-argument tests run once with this configuration (size must be 1).
    pub invocation: Configuration,
    /// Configurations for tests taking a lane index or builtin struct.
    /// Must be nonempty when such tests are present.
    pub workgroups: Vec<Configuration>,
    /// WESL conditional-compilation flags, such as `("subgroups", true)`.
    pub features: BTreeMap<String, bool>,
    /// Allows subgroup operations and requires `wgpu::Features::SUBGROUP` on
    /// the device. Does not set any WESL conditional-compilation flags.
    pub enable_subgroups: bool,
}

impl Default for CompileOptions {
    fn default() -> Self {
        Self {
            invocation: Configuration::new("invocation", 1),
            workgroups: vec![Configuration::new("workgroup_size=1", 1)],
            features: BTreeMap::new(),
            enable_subgroups: false,
        }
    }
}

/// Identifies one test function under one execution configuration.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TestId {
    /// WESL module path, such as `package::arithmetic`.
    pub module: String,
    /// Original `test_` function name.
    pub function: String,
    /// Label from [`Configuration::name`].
    pub configuration: String,
}

/// A test ready to run at one configuration, obtained from [`TestPlan::tests`].
/// Inspect its identity, expected result, or resource needs before execution.
#[derive(Clone, Debug)]
pub struct PlannedTest {
    id: TestId,
    source_range: std::ops::Range<usize>,
    workgroup_size: u32,
    workgroup_storage_bytes: u64,
    enable_subgroups: bool,
    expected: Value,
    wgsl: Arc<str>,
    entry_point: String,
    constants: Vec<(String, f64)>,
}

impl PlannedTest {
    /// Identifies the source function and configuration for reporting.
    pub fn id(&self) -> &TestId {
        &self.id
    }
    /// Byte range of the original WESL function declaration in `id().module`.
    pub fn source_range(&self) -> std::ops::Range<usize> {
        self.source_range.clone()
    }
    /// Number of lanes that will execute this test.
    pub fn workgroup_size(&self) -> u32 {
        self.workgroup_size
    }
    /// Workgroup storage used by this entry point after override specialization.
    pub fn workgroup_storage_bytes(&self) -> u64 {
        self.workgroup_storage_bytes
    }
    /// Expected return value for each lane.
    pub fn expected(&self) -> &Value {
        &self.expected
    }
    /// Linked WGSL source, including the generated compute entry point.
    pub fn wgsl(&self) -> &str {
        &self.wgsl
    }
    /// Compute entry point to use when creating a pipeline from [`Self::wgsl`].
    pub fn entry_point(&self) -> &str {
        &self.entry_point
    }
    /// Pipeline overrides present in this shader, keyed by name or numeric `@id`.
    pub fn constants(&self) -> &[(String, f64)] {
        &self.constants
    }
    fn slots(&self) -> usize {
        self.workgroup_size as usize * self.expected.components.len()
    }
}

/// Validated tests returned by [`compile()`], ready for [`Runner::run`].
/// Building or inspecting a plan needs no GPU.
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

    /// Tests in execution order, including each selected configuration.
    pub fn tests(&self) -> &[PlannedTest] {
        &self.tests
    }
}

/// An input or shader compilation failure, distinct from an assertion failure.
#[derive(Debug)]
pub struct CompileError {
    /// Module that failed, or `None` for invalid inputs or configurations.
    pub module: Option<String>,
    /// Human-readable explanation of the compilation failure.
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

/// Failure to initialize the GPU or finish executing a plan.
/// Check [`Self::completed`] for results produced before the error.
#[derive(Debug)]
pub struct RunError {
    /// Test that could not finish, or `None` if GPU initialization failed.
    pub test: Option<TestId>,
    /// Results completed before the error; excludes the test that could not finish.
    pub completed: TestReport,
    /// Human-readable explanation of the initialization or execution failure.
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
