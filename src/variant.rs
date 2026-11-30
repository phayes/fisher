use minijinja::{Environment, Error, ErrorKind, Value, value::Kwargs};
use std::{collections::BTreeSet, sync::Mutex};

use crate::types::Registry;

/// Type names accepted by `@variant`: registered scalars/vectors, then matrices.
pub fn type_names(registry: &Registry) -> Vec<String> {
    registry
        .ordered()
        .into_iter()
        .map(|t| t.name.to_owned())
        .chain(registry.matrices().into_iter().map(|m| m.name))
        .collect()
}

/// Whether `name` starts with an ASCII letter or underscore and contains only
/// ASCII letters, digits, or underscores. Does not check WGSL reserved words.
pub fn identifier(name: &str) -> bool {
    let mut chars = name.chars();
    chars
        .next()
        .is_some_and(|c| c.is_ascii_alphabetic() || c == '_')
        && chars.all(|c| c.is_ascii_alphanumeric() || c == '_')
}

/// Registers `variant(family, type=...)` to emit function documentation tags.
/// For example, `{{ variant("square", type="f32") }}` emits `@family square`
/// and `@variant type=f32` doc lines. `type` also accepts a template type record.
/// Invalid names and duplicate family/type pairs fail rendering; use a fresh
/// registration for each independent render that repeats those pairs.
pub fn register(env: &mut Environment<'_>, registry: &Registry) {
    let names = type_names(registry);
    let seen = Mutex::new(BTreeSet::new());
    env.add_function("variant", move |family: String, kwargs: Kwargs| {
        let ty: Value = kwargs.get("type")?;
        kwargs.assert_all_used()?;
        let name = if let Some(name) = ty.as_str() {
            name.to_owned()
        } else {
            ty.get_attr("name")?
                .as_str()
                .ok_or_else(|| invalid("type must be a registered name or type record"))?
                .to_owned()
        };
        if !identifier(&family) {
            return Err(invalid("family must be an identifier"));
        }
        if !names.contains(&name) {
            return Err(invalid(&format!("unknown type {name:?}")));
        }
        if !seen.lock().unwrap().insert((family.clone(), name.clone())) {
            return Err(invalid(&format!("duplicate variant {family} type={name}")));
        }
        Ok(format!("/// @family {family}\n/// @variant type={name}"))
    });
}

fn invalid(message: &str) -> Error {
    Error::new(ErrorKind::InvalidOperation, format!("variant: {message}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_records_names_and_matrices() {
        let registry: Registry = toml::from_str(include_str!("types.toml")).unwrap();
        let mut env = Environment::new();
        register(&mut env, &registry);
        let actual = env.render_str(
            "{{ variant('foo', type=t) }}\n{{ variant('foo', type='u32') }}\n{{ variant('foo', type=m) }}",
            minijinja::context! { t => registry.by_name()["f32"], m => &registry.matrices()[0] },
        ).unwrap();
        assert_eq!(
            actual,
            "/// @family foo\n/// @variant type=f32\n/// @family foo\n/// @variant type=u32\n/// @family foo\n/// @variant type=mat2x2f"
        );
    }

    #[test]
    fn rejects_invalid_metadata_and_duplicates() {
        let registry: Registry = toml::from_str(include_str!("types.toml")).unwrap();
        for source in [
            "{{ variant('foo', typo='u32') }}",
            "{{ variant('foo', type='vec8u') }}",
            "{{ variant('foo', type='u32', size=32) }}",
            "{{ variant('bad family', type='u32') }}",
            "{{ variant('foo') }}",
            "{{ variant('foo', type='u32') }}{{ variant('foo', type='u32') }}",
        ] {
            let mut env = Environment::new();
            register(&mut env, &registry);
            assert!(env.render_str(source, ()).is_err(), "{source}");
        }
    }
}
