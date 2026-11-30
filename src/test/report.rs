use super::{PlannedTest, TestId};
use std::fmt;

/// A decoded shader scalar. Float equality is numeric: +0 == -0, NaN != NaN.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum ScalarValue {
    Bool(bool),
    I32(i32),
    U32(u32),
    F32(f32),
}

impl fmt::Display for ScalarValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Bool(v) => write!(f, "{v}"),
            Self::I32(v) => write!(f, "{v}i"),
            Self::U32(v) => write!(f, "{v}u"),
            Self::F32(v) => write!(f, "{v:?}f"),
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ValueShape {
    Scalar,
    Vector(usize),
    Matrix { columns: usize, rows: usize },
}

/// Components are in vector order or matrix column-major order.
#[derive(Clone, Debug, PartialEq)]
pub struct Value {
    pub shape: ValueShape,
    pub components: Vec<ScalarValue>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Component {
    Scalar,
    Vector(usize),
    Matrix { column: usize, row: usize },
}

#[derive(Clone, Debug, PartialEq)]
pub struct Failure {
    pub lane: u32,
    pub component: Component,
    pub actual: ScalarValue,
    pub expected: ScalarValue,
}

#[derive(Clone, Debug)]
pub struct TestOutcome {
    pub id: TestId,
    pub expected: Value,
    /// One complete returned value per lane, including successful lanes.
    pub actual: Vec<Value>,
    pub failures: Vec<Failure>,
}
impl TestOutcome {
    pub fn passed(&self) -> bool {
        self.failures.is_empty()
    }
}

#[derive(Clone, Debug, Default)]
pub struct TestReport {
    pub outcomes: Vec<TestOutcome>,
}
impl TestReport {
    pub fn passed(&self) -> usize {
        self.outcomes.iter().filter(|r| r.passed()).count()
    }
    pub fn failed(&self) -> usize {
        self.outcomes.len() - self.passed()
    }
    pub fn is_success(&self) -> bool {
        self.failed() == 0
    }
}

pub(super) fn evaluate(test: &PlannedTest, slots: &[u32]) -> TestOutcome {
    assert_eq!(
        slots.len(),
        test.slots(),
        "readback size must match the compiled plan"
    );
    let mut actual = Vec::new();
    let mut failures = Vec::new();
    for (lane, words) in slots
        .chunks_exact(test.expected.components.len())
        .enumerate()
    {
        let mut components = Vec::new();
        for (index, (&word, &expected)) in words.iter().zip(&test.expected.components).enumerate() {
            let value = match expected {
                ScalarValue::Bool(_) => ScalarValue::Bool(word != 0),
                ScalarValue::I32(_) => ScalarValue::I32(word as i32),
                ScalarValue::U32(_) => ScalarValue::U32(word),
                ScalarValue::F32(_) => ScalarValue::F32(f32::from_bits(word)),
            };
            components.push(value);
            if value != expected {
                let component = match test.expected.shape {
                    ValueShape::Scalar => Component::Scalar,
                    ValueShape::Vector(_) => Component::Vector(index),
                    ValueShape::Matrix { rows, .. } => Component::Matrix {
                        column: index / rows,
                        row: index % rows,
                    },
                };
                failures.push(Failure {
                    lane: lane as u32,
                    component,
                    actual: value,
                    expected,
                });
            }
        }
        actual.push(Value {
            shape: test.expected.shape.clone(),
            components,
        });
    }
    TestOutcome {
        id: test.id.clone(),
        expected: test.expected.clone(),
        actual,
        failures,
    }
}

#[cfg(test)]
mod tests {
    use super::super::{CompileOptions, TestInput, compile};
    use super::*;
    use wesl::resolver::VirtualResolver;

    #[test]
    fn float_comparison_is_numeric_and_preserves_actual_bits() {
        let mut resolver = VirtualResolver::new();
        resolver.add_module(
            "package::test".parse().unwrap(),
            "@expects(vec3f(0.0, 1.0, 0.0)) fn test_values() -> vec3f { return vec3f(); }".into(),
        );
        let plan = compile(
            &TestInput {
                resolver: &resolver,
                modules: vec!["package::test".parse().unwrap()],
            },
            &CompileOptions::default(),
        )
        .unwrap();
        let report = evaluate(
            &plan.tests()[0],
            &[(-0.0f32).to_bits(), 1.5f32.to_bits(), f32::NAN.to_bits()],
        );
        assert_eq!(report.failures.len(), 2);
        assert_eq!(report.failures[0].component, Component::Vector(1));
        assert_eq!(report.failures[0].actual, ScalarValue::F32(1.5));
        assert!(matches!(report.failures[1].actual, ScalarValue::F32(v) if v.is_nan()));
        assert!(
            matches!(report.actual[0].components[0], ScalarValue::F32(v) if v.to_bits() == (-0.0f32).to_bits())
        );
    }
}
