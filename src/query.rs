use minijinja::{Environment, Error, ErrorKind, Value, value::Kwargs};

use crate::types::{Kind, Registry};

/// Registers the `types(...)` template function.
///
/// `types()` returns every registered type in name order. Keyword arguments
/// narrow the result to types whose property equals the given value:
///
/// - `kind`: `"float"` or `"integer"`
/// - `signed`: `true` or `false`
/// - `lanes`: `1` for scalars, `2`–`4` for vectors
///
/// For example, `types(kind="integer", signed=false)` returns the unsigned
/// integer scalars and vectors. Rendering fails if an argument name or value
/// is not recognized, or if no type matches.
pub fn register(env: &mut Environment<'_>, registry: &Registry) {
    let registry = registry.clone();
    env.add_function("types", move |kwargs: Kwargs| {
        // Read the filters; unknown argument names are rejected.
        let kind = kwargs
            .get::<Option<&str>>("kind")?
            .map(parse_kind)
            .transpose()?;
        let signed: Option<bool> = kwargs.get("signed")?;
        let lanes: Option<u8> = kwargs.get("lanes")?;
        kwargs.assert_all_used()?;

        // Keep the registry's name order so generated output is stable.
        let matches: Vec<_> = registry
            .ordered()
            .into_iter()
            .filter(|t| kind.as_ref().is_none_or(|k| &t.properties.kind == k))
            .filter(|t| signed.is_none_or(|s| t.properties.signed == s))
            .filter(|t| lanes.is_none_or(|l| t.properties.lanes == l))
            .collect();
        if matches.is_empty() {
            return Err(invalid("query matched no registered types"));
        }
        Ok(Value::from_serialize(matches))
    });
}

fn parse_kind(kind: &str) -> Result<Kind, Error> {
    match kind {
        "float" => Ok(Kind::Float),
        "integer" => Ok(Kind::Integer),
        _ => Err(invalid(&format!(
            "unknown kind {kind:?}; expected \"float\" or \"integer\""
        ))),
    }
}

fn invalid(message: &str) -> Error {
    Error::new(ErrorKind::InvalidOperation, format!("types: {message}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn render(expression: &str) -> Result<String, Error> {
        let registry: Registry = toml::from_str(include_str!("types.toml")).unwrap();
        let mut env = Environment::new();
        env.set_undefined_behavior(minijinja::UndefinedBehavior::Strict);
        register(&mut env, &registry);
        env.render_str(
            &format!("{{% for t in {expression} %}}{{{{ t.name }}}} {{% endfor %}}"),
            (),
        )
    }

    #[test]
    fn filters_by_properties_in_name_order() {
        for (expression, expected) in [
            (
                "types()",
                "f32 i32 u32 vec2f vec2i vec2u vec3f vec3i vec3u vec4f vec4i vec4u ",
            ),
            (
                "types(kind=\"integer\", signed=false)",
                "u32 vec2u vec3u vec4u ",
            ),
            ("types(lanes=1)", "f32 i32 u32 "),
            ("types(kind=\"float\", lanes=3)", "vec3f "),
            ("types(signed=true, lanes=2)", "vec2f vec2i "),
        ] {
            assert_eq!(render(expression).unwrap(), expected, "{expression}");
        }
    }

    #[test]
    fn rejects_unknown_filters_values_and_empty_results() {
        for expression in [
            "types(kind=\"interger\")",
            "types(kind=1)",
            "types(signed=\"no\")",
            "types(lanes=\"1\")",
            "types(width=32)",
            "types(kind=\"float\", signed=false)",
            "types(lanes=5)",
            "types(\"u32\")",
        ] {
            assert!(render(expression).is_err(), "accepted {expression}");
        }
    }
}
