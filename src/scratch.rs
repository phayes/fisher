//! Nibe's shared workgroup scratch banks and their `@scratch` doc tag.
use anyhow::{Result, ensure};
use minijinja::{Environment, Error, ErrorKind, value::Rest};
use wesl::Mangler;

/// Scratch bank names paired with their number of 32-bit words per invocation.
/// Use distinct banks for scratch values whose lifetimes overlap.
pub const ARRAYS: [(&str, u32); 6] = [
    ("1a", 1),
    ("1b", 1),
    ("2a", 2),
    ("2b", 2),
    ("4a", 4),
    ("4b", 4),
];

/// Validates a nonempty list of known, distinct scratch bank names.
/// Returns an error for unknown or repeated names, or an empty list.
pub fn validate(banks: &[String]) -> Result<()> {
    ensure!(!banks.is_empty(), "at least one scratch bank is required");
    for (index, bank) in banks.iter().enumerate() {
        ensure!(
            ARRAYS.iter().any(|(name, _)| name == bank),
            "unknown scratch bank {bank}; expected 1a, 1b, 2a, 2b, 4a, or 4b"
        );
        ensure!(
            !banks[..index].contains(bank),
            "duplicate scratch bank {bank}"
        );
    }
    Ok(())
}

/// Registers the `scratch(...)` template function. `{{ scratch("1a", "2b") }}` emits
/// the doc line `/// @scratch 1a 2b`; invalid bank lists fail the render.
pub fn register(env: &mut Environment<'_>) {
    env.add_function("scratch", |banks: Rest<String>| {
        validate(&banks).map_err(|error| {
            Error::new(ErrorKind::InvalidOperation, format!("scratch: {error}"))
        })?;
        Ok(format!("/// @scratch {}", banks.join(" ")))
    });
}

/// Parses exact bank identifiers after `@scratch`, such as `"1a 1b"`.
pub fn parse_tag(value: &str) -> Result<Vec<String>> {
    let banks: Vec<_> = value.split_whitespace().map(str::to_owned).collect();
    validate(&banks)?;
    Ok(banks)
}

/// Describes the storage cost of already-validated `banks` for the API reference.
/// Panics for unknown bank names. See [`validate`] for accepted names.
pub fn sentence(banks: &[String]) -> String {
    let words: u32 = banks
        .iter()
        .map(|bank| {
            ARRAYS
                .iter()
                .find(|(name, _)| name == bank)
                .expect("validated scratch bank")
                .1
        })
        .sum();
    let bytes = words * 4;
    let plural = if words == 1 { "word" } else { "words" };
    let arrays: Vec<_> = banks
        .iter()
        .map(|bank| format!("`nibe_gpu::collectives::scratch::scratch_{bank}`"))
        .collect();
    format!(
        "**Workgroup scratch:** {words} {plural} ({bytes} bytes) per invocation, \
         {bytes} × `WORKGROUP_SIZE` bytes per workgroup. \
         Shared with other Nibe collectives ({}).",
        arrays.join(", ")
    )
}

/// Returns the scratch bank a linked global belongs to, such as `"1a"`, or
/// `None` for any other global. Recognizes only exact Nibe scratch globals
/// under the default WESL mangler.
pub fn linked_bank(name: &str) -> Option<String> {
    let module = "nibe_gpu::collectives::scratch".parse().ok()?;
    ARRAYS.iter().find_map(|(bank, _)| {
        (wesl::mangler::EscapeMangler.mangle(&module, &format!("scratch_{bank}")) == name)
            .then(|| (*bank).to_owned())
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn emits_exact_banks_including_both_of_one_class() {
        let mut env = Environment::new();
        register(&mut env);
        let actual = env
            .render_str(
                "{{ scratch('1a') }}\n{{ scratch('1a', '1b') }}\n{{ scratch('4b', '2a') }}",
                (),
            )
            .unwrap();
        assert_eq!(
            actual,
            "/// @scratch 1a\n/// @scratch 1a 1b\n/// @scratch 4b 2a"
        );
    }

    #[test]
    fn rejects_unknown_repeated_or_missing_banks() {
        for source in [
            "{{ scratch() }}",
            "{{ scratch('3a') }}",
            "{{ scratch('1c') }}",
            "{{ scratch('1') }}",
            "{{ scratch(1) }}",
            "{{ scratch('1a', '1a') }}",
            "{{ scratch('2a', '4b', '2a') }}",
            "{{ scratch('1A') }}",
        ] {
            let mut env = Environment::new();
            register(&mut env);
            assert!(env.render_str(source, ()).is_err(), "{source}");
        }
    }

    #[test]
    fn parses_exact_bank_tags() {
        assert_eq!(parse_tag("1a").unwrap(), ["1a"]);
        assert_eq!(parse_tag("1a 1b 4b").unwrap(), ["1a", "1b", "4b"]);
        for value in ["", "3a", "1c", "1", "1a 1a", "x", "1a,1b"] {
            assert!(parse_tag(value).is_err(), "{value:?}");
        }
    }

    #[test]
    fn sentence_counts_both_banks_of_the_same_class() {
        assert_eq!(
            sentence(&["1a".into(), "1b".into(), "4b".into()]),
            "**Workgroup scratch:** 6 words (24 bytes) per invocation, 24 × `WORKGROUP_SIZE` bytes \
             per workgroup. Shared with other Nibe collectives (`nibe_gpu::collectives::scratch::scratch_1a`, \
             `nibe_gpu::collectives::scratch::scratch_1b`, `nibe_gpu::collectives::scratch::scratch_4b`)."
        );
    }

    #[test]
    fn recognizes_only_linked_scratch_globals() {
        let module = "nibe_gpu::collectives::scratch".parse().unwrap();
        for bank in ["1a", "1b", "2a", "2b", "4a", "4b"] {
            let mangled = wesl::mangler::EscapeMangler.mangle(&module, &format!("scratch_{bank}"));
            assert_eq!(linked_bank(&mangled).as_deref(), Some(bank));
        }
        for name in ["scratch_1", "scratch_1c", "scratch_3a"] {
            let mangled = wesl::mangler::EscapeMangler.mangle(&module, name);
            assert_eq!(linked_bank(&mangled), None);
        }
        let other_module = "nibe_gpu::other".parse().unwrap();
        assert_eq!(
            linked_bank(&wesl::mangler::EscapeMangler.mangle(&other_module, "scratch_1a")),
            None
        );
        assert_eq!(linked_bank("scratch_1a"), None);
    }
}
