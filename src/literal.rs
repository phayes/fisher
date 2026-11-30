use minijinja::{Environment, Error, ErrorKind, Value, value::ValueKind};
use std::collections::BTreeMap;

use crate::types::{Kind, Registry, ShaderType};

/// Registers `literal(type, value)` to format WGSL values in templates.
/// `type` accepts a registered name or type record. For example,
/// `{{ literal("vec2u", [3, 4]) }}` emits `vec2u(3u, 4u)`.
/// Vectors accept a scalar splat or a component list; matrices need a list of
/// columns. Unsupported types, shapes, or out-of-range values fail rendering.
pub fn register(env: &mut Environment<'_>, registry: &Registry) {
    let types = registry.types.clone();
    // Each matrix name maps to its column count and its column vector type.
    let matrices: BTreeMap<String, (usize, ShaderType)> = registry
        .matrices()
        .into_iter()
        .map(|m| (m.name, (m.columns as usize, m.column.properties.clone())))
        .collect();
    env.add_function("literal", move |ty: Value, value: Value| {
        let wgsl = if ty.as_str().is_some() {
            ty
        } else {
            ty.get_attr("wgsl")?
        };
        let name = wgsl
            .as_str()
            .ok_or_else(|| invalid("expected a type name or shader type record"))?;
        if let Some(ty) = types.get(name) {
            return format_literal(ty, value);
        }
        // Matrices take a list of columns, each a full list of components.
        if let Some((columns, column)) = matrices.get(name) {
            let columns = components(value, *columns)?
                .into_iter()
                .map(|values| {
                    let values = components(values, column.lanes as usize)?
                        .into_iter()
                        .map(|v| format_scalar(column, v))
                        .collect::<Result<Vec<_>, _>>()?;
                    Ok(format!("{}({})", column.wgsl, values.join(", ")))
                })
                .collect::<Result<Vec<_>, Error>>()?;
            return Ok(format!("{name}({})", columns.join(", ")));
        }
        Err(invalid(
            "unsupported type; use a registered scalar/vector or matCxRf (dimensions 2–4)",
        ))
    });
}

fn invalid(message: &str) -> Error {
    Error::new(ErrorKind::InvalidOperation, format!("literal: {message}"))
}

fn format_literal(ty: &ShaderType, value: Value) -> Result<String, Error> {
    if ty.lanes == 1 {
        return format_scalar(ty, value);
    }
    let elements = if is_list(&value) {
        components(value, ty.lanes as usize)?
            .into_iter()
            .map(|v| format_scalar(ty, v))
            .collect::<Result<Vec<_>, _>>()?
            .join(", ")
    } else {
        format_scalar(ty, value)?
    };
    Ok(format!("{}({elements})", ty.wgsl))
}

fn components(value: Value, count: usize) -> Result<Vec<Value>, Error> {
    // Read at most one extra item, so an over-long iterable is rejected
    // without being consumed in full.
    let items: Vec<_> = if is_list(&value) {
        value.try_iter()?.take(count + 1).collect()
    } else {
        Vec::new()
    };
    if items.len() != count {
        return Err(invalid(&format!(
            "expected a list of exactly {count} components (matrices use columns)"
        )));
    }
    Ok(items)
}

/// Whether `value` is a list, including lazy sequences such as slices and `range()`.
fn is_list(value: &Value) -> bool {
    matches!(value.kind(), ValueKind::Seq | ValueKind::Iterable)
}

fn format_scalar(ty: &ShaderType, value: Value) -> Result<String, Error> {
    if !value.is_number() {
        return Err(invalid("value must be a number"));
    }
    let integer = i128::try_from(value.clone()).ok();
    let number = f64::try_from(value)?;
    if !number.is_finite() {
        return Err(invalid("value must be finite"));
    }
    let scalar = match ty.kind {
        Kind::Integer => {
            let (min, max) = if ty.signed {
                (i32::MIN as f64, i32::MAX as f64)
            } else {
                (0.0, u32::MAX as f64)
            };
            if number.fract() != 0.0 || number < min || number > max {
                return Err(invalid(
                    "value must be an integer in the target type's range",
                ));
            }
            if ty.signed {
                if number == i32::MIN as f64 {
                    // The positive token 2147483648i is invalid even after unary minus.
                    "(-2147483647i - 1i)".to_owned()
                } else {
                    format!("{}i", number as i32)
                }
            } else {
                format!("{}u", number as u32)
            }
        }
        Kind::Float => {
            let rounded = number as f32;
            if number.abs() > f32::MAX as f64 || (number != 0.0 && rounded == 0.0) {
                return Err(invalid("value overflows or underflows f32"));
            }
            // Decimal fractions round to f32; whole-number constants must remain exact.
            if number.fract() == 0.0
                && (rounded as f64 != number
                    || integer.is_some_and(|value| rounded as i128 != value))
            {
                return Err(invalid(
                    "whole-number value cannot be represented exactly as f32",
                ));
            }
            let mut text = rounded.to_string();
            if !text.contains(['.', 'e', 'E']) {
                text.push_str(".0");
            }
            text
        }
    };
    Ok(scalar)
}

#[cfg(test)]
mod tests {
    use super::*;
    use minijinja::context;

    fn render(expression: &str) -> Result<String, Error> {
        let registry: Registry = toml::from_str(include_str!("types.toml")).unwrap();
        let mut env = Environment::new();
        env.set_undefined_behavior(minijinja::UndefinedBehavior::Strict);
        register(&mut env, &registry);
        crate::query::register(&mut env, &registry);
        env.render_str(
            expression,
            context! { named_types => registry.by_name(), matrices => registry.matrices() },
        )
    }

    #[test]
    fn formats_registry_records_and_numeric_boundaries() {
        for (ty, input, expected) in [
            ("u32", "32", "32u"),
            ("i32", "-32", "-32i"),
            ("f32", "32", "32.0"),
            ("vec3u", "32", "vec3u(32u)"),
            ("vec2i", "-4", "vec2i(-4i)"),
            ("vec4f", "0.5", "vec4f(0.5)"),
            ("f32", "0.1", "0.1"),
            ("f32", "-0.0", "-0.0"),
            ("u32", "4294967295", "4294967295u"),
            ("i32", "-2147483648", "(-2147483647i - 1i)"),
            ("i32", "2147483647", "2147483647i"),
        ] {
            let expression = format!("{{{{ literal(named_types.{ty}, {input}) }}}}");
            let result = render(&expression).unwrap();
            assert_eq!(result, expected);
            validate_literal(ty, &result);
        }
        assert_eq!(
            render("{% for t in types() %}{{ literal(t, 2) }};{% endfor %}")
                .unwrap()
                .split(';')
                .filter(|s| !s.is_empty())
                .count(),
            12
        );
    }

    #[test]
    fn formats_vectors_and_column_major_matrices() {
        for (ty, input, expected) in [
            ("vec3u", "[1, 2, 3]", "vec3u(1u, 2u, 3u)"),
            ("vec2i", "[-1, 2]", "vec2i(-1i, 2i)"),
            ("vec4f", "[0.5, 1, 2, 4]", "vec4f(0.5, 1.0, 2.0, 4.0)"),
            (
                "mat2x2f",
                "[[1, 1], [2, 2]]",
                "mat2x2f(vec2f(1.0, 1.0), vec2f(2.0, 2.0))",
            ),
            (
                "mat2x3f",
                "[[1, 2, 3], [4, 5, 6]]",
                "mat2x3f(vec3f(1.0, 2.0, 3.0), vec3f(4.0, 5.0, 6.0))",
            ),
        ] {
            let result = render(&format!("{{{{ literal('{ty}', {input}) }}}}")).unwrap();
            assert_eq!(result, expected);
            validate_literal(ty, &result);
        }
        assert_eq!(
            render("{{ literal(named_types.vec3u, [1, 2, 3]) }}").unwrap(),
            "vec3u(1u, 2u, 3u)"
        );
        assert_eq!(
            render("{{ named_types.u32.mask }} {{ named_types.vec3u.mask }}").unwrap(),
            "bool vec3<bool>"
        );
        // Integer records carry their component range; float records don't.
        assert_eq!(
            render(
                "{{ named_types.i32.min }} {{ named_types.vec2i.max }} \
                 {{ named_types.u32.min }} {{ named_types.vec4u.max }} \
                 {{ literal(named_types.i32, named_types.i32.min) }}"
            )
            .unwrap(),
            "-2147483648 2147483647 0 4294967295 (-2147483647i - 1i)"
        );
        assert!(render("{{ named_types.f32.min }}").is_err());
        // Matrix records list all nine shapes and work as literal() types.
        assert_eq!(
            render("{% for m in matrices %}{{ m.name }}/{{ m.column.name }} {% endfor %}").unwrap(),
            "mat2x2f/vec2f mat2x3f/vec3f mat2x4f/vec4f mat3x2f/vec2f mat3x3f/vec3f \
             mat3x4f/vec4f mat4x2f/vec2f mat4x3f/vec3f mat4x4f/vec4f "
        );
        assert_eq!(
            render("{{ literal(matrices[1], [[1, 2, 3], [4, 5, 6]]) }}").unwrap(),
            "mat2x3f(vec3f(1.0, 2.0, 3.0), vec3f(4.0, 5.0, 6.0))"
        );
        for (expression, expected) in [
            ("literal('vec2f', [1, 2, 3, 4][:2])", "vec2f(1.0, 2.0)"),
            ("literal('vec3u', range(3))", "vec3u(0u, 1u, 2u)"),
            (
                "literal('mat2x2f', [range(2), [3, 4, 5][1:]])",
                "mat2x2f(vec2f(0.0, 1.0), vec2f(4.0, 5.0))",
            ),
        ] {
            assert_eq!(
                render(&format!("{{{{ {expression} }}}}")).unwrap(),
                expected
            );
        }
        for columns in 2..=4 {
            for rows in 2..=4 {
                let ty = format!("mat{columns}x{rows}f");
                let column = format!("[{}]", vec!["0.5"; rows].join(", "));
                let input = format!("[{}]", vec![column; columns].join(", "));
                let result = render(&format!("{{{{ literal('{ty}', {input}) }}}}")).unwrap();
                validate_literal(&ty, &result);
            }
        }
    }

    fn validate_literal(ty: &str, literal: &str) {
        crate::shader::validate(&format!("const value: {ty} = {literal};")).unwrap();
    }

    #[test]
    fn rejects_invalid_values_and_types() {
        for expression in [
            "literal(named_types.u32, -1)",
            "literal(named_types.u32, 4294967296)",
            "literal(named_types.i32, 2147483648)",
            "literal(named_types.i32, -2147483649)",
            "literal(named_types.i32, 1.5)",
            "literal(named_types.f32, 16777217)",
            "literal(named_types.f32, 1e40)",
            "literal(named_types.f32, 1e-50)",
            "literal(named_types.f32, 1e400)",
            "literal(named_types.u32, true)",
            "literal(named_types.u32, '32')",
            "literal(named_types.u32, missing)",
            "literal('vec3u', [1, 2])",
            "literal('vec3u', [1, 2, 3, 4])",
            "literal('vec3u', range(2))",
            "literal('vec3u', range(4))",
            "literal('vec2u', [1, 2, 3][1:2])",
            "literal('vec3u', [1, -2, 3])",
            "literal('u32', [1])",
            "literal('mat2x2f', [[1, 2]])",
            "literal('mat2x2f', [[1, 2], [3]])",
            "literal('mat2x2f', [1, 2])",
            "literal('mat2x2f', 1)",
            "literal('mat2x2f', [[1, 2], [3, '4']])",
            "literal('mat2x2i', [[1, 2], [3, 4]])",
            "literal('mat5x2f', [[1, 2], [3, 4]])",
            "literal('f32', 1152921504606846977)",
            "literal({'wgsl': 'f16'}, 32)",
        ] {
            assert!(
                render(&format!("{{{{ {expression} }}}}")).is_err(),
                "accepted {expression}"
            );
        }
    }
}
