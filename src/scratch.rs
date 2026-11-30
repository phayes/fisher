//! Fisher's shared workgroup scratch size classes and their `@scratch` doc tag.
use anyhow::{Result, ensure};
use minijinja::{Environment, Error, ErrorKind, value::Rest};
use wesl::Mangler;

/// Words per invocation of each class declared in `fisher::scratch`, in
/// ascending order. Class `N` is the workgroup array named `scratch_N`.
pub const CLASSES: [u32; 3] = [1, 2, 4];

/// Checks a function's scratch classes: at least one, each a member of
/// [`CLASSES`], none repeated. Returns a description of the first problem.
pub fn validate(classes: &[u32]) -> Result<()> {
    ensure!(
        !classes.is_empty(),
        "at least one scratch class is required"
    );
    for (index, class) in classes.iter().enumerate() {
        ensure!(
            CLASSES.contains(class),
            "unknown scratch class {class}; classes are {CLASSES:?}"
        );
        ensure!(
            !classes[..index].contains(class),
            "duplicate scratch class {class}"
        );
    }
    Ok(())
}

/// Registers the `scratch(...)` template function. `{{ scratch(1, 2) }}` emits
/// the doc line `/// @scratch 1 2`; invalid class lists fail the render.
pub fn register(env: &mut Environment<'_>) {
    env.add_function("scratch", |classes: Rest<u32>| {
        validate(&classes).map_err(|error| {
            Error::new(ErrorKind::InvalidOperation, format!("scratch: {error}"))
        })?;
        let list: Vec<_> = classes.iter().map(u32::to_string).collect();
        Ok(format!("/// @scratch {}", list.join(" ")))
    });
}

/// Parses the classes after `@scratch` in a doc tag, such as `"1 2"`, and
/// validates them as [`validate`] does.
pub fn parse_tag(value: &str) -> Result<Vec<u32>> {
    let classes = value
        .split_whitespace()
        .map(|word| {
            word.parse()
                .map_err(|_| anyhow::anyhow!("invalid scratch class {word:?}"))
        })
        .collect::<Result<Vec<u32>>>()?;
    validate(&classes)?;
    Ok(classes)
}

/// The reference-documentation sentence for a function using `classes`, which
/// must already be valid.
pub fn sentence(classes: &[u32]) -> String {
    let words: u32 = classes.iter().sum();
    let bytes = words * 4;
    let plural = if words == 1 { "word" } else { "words" };
    let arrays: Vec<_> = classes
        .iter()
        .map(|class| format!("`fisher::scratch::scratch_{class}`"))
        .collect();
    format!(
        "**Workgroup scratch:** {words} {plural} ({bytes} bytes) per invocation, \
         {bytes} × `WORKGROUP_SIZE` bytes per workgroup. \
         Shared with other Fisher collectives ({}).",
        arrays.join(", ")
    )
}

/// Returns the class of a global variable in linked WGSL when its name is the
/// default-mangled name of `fisher::scratch::scratch_N` for a known class.
pub fn linked_class(name: &str) -> Option<u32> {
    let module = "fisher::scratch".parse().ok()?;
    CLASSES.into_iter().find(|class| {
        wesl::mangler::EscapeMangler.mangle(&module, &format!("scratch_{class}")) == name
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn emits_one_tag_for_one_or_more_classes() {
        let mut env = Environment::new();
        register(&mut env);
        let actual = env
            .render_str(
                "{{ scratch(1) }}\n{{ scratch(1, 2) }}\n{{ scratch(4, 1) }}",
                (),
            )
            .unwrap();
        assert_eq!(actual, "/// @scratch 1\n/// @scratch 1 2\n/// @scratch 4 1");
    }

    #[test]
    fn rejects_unknown_repeated_or_missing_classes() {
        for source in [
            "{{ scratch() }}",
            "{{ scratch(3) }}",
            "{{ scratch(0) }}",
            "{{ scratch(8) }}",
            "{{ scratch(1, 1) }}",
            "{{ scratch(2, 4, 2) }}",
            "{{ scratch('1') }}",
            "{{ scratch(-1) }}",
        ] {
            let mut env = Environment::new();
            register(&mut env);
            assert!(env.render_str(source, ()).is_err(), "{source}");
        }
    }

    #[test]
    fn parses_tags_like_the_helper_validates_them() {
        assert_eq!(parse_tag("1").unwrap(), [1]);
        assert_eq!(parse_tag("1 2").unwrap(), [1, 2]);
        for value in ["", "3", "1 1", "x", "1,2"] {
            assert!(parse_tag(value).is_err(), "{value:?}");
        }
    }

    #[test]
    fn sentence_sums_words_and_lists_arrays() {
        assert_eq!(
            sentence(&[1]),
            "**Workgroup scratch:** 1 word (4 bytes) per invocation, 4 × `WORKGROUP_SIZE` bytes \
             per workgroup. Shared with other Fisher collectives (`fisher::scratch::scratch_1`)."
        );
        assert_eq!(
            sentence(&[1, 2]),
            "**Workgroup scratch:** 3 words (12 bytes) per invocation, 12 × `WORKGROUP_SIZE` bytes \
             per workgroup. Shared with other Fisher collectives (`fisher::scratch::scratch_1`, \
             `fisher::scratch::scratch_2`)."
        );
    }

    #[test]
    fn recognizes_only_linked_scratch_globals() {
        let module = "fisher::scratch".parse().unwrap();
        let mangled = wesl::mangler::EscapeMangler.mangle(&module, "scratch_2");
        assert_eq!(linked_class(&mangled), Some(2));
        let other = wesl::mangler::EscapeMangler.mangle(&module, "scratch_3");
        assert_eq!(linked_class(&other), None);
        assert_eq!(linked_class("scratch_1"), None);
    }
}
