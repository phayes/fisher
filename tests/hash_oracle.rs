//! Oracle tests for `nibe_gpu::hash`: each hash runs on the GPU over edge values and
//! a deterministic pseudo-random batch, and every result must match a
//! third-party Rust crate bit for bit.
//!
//! Only functions that an established crate computes exactly are covered:
//! - `xxhash32_u32` to `xxhash32_vec4u`, against `twox-hash`'s `XxHash32`.
//! - `fmix32_u32`, against `murmur3`'s MurmurHash3 x86 32-bit hash.
//!
//! `pcg_u32` and `lowbias32_u32` have no such crate and are not covered here.

#[path = "../src/test/mod.rs"]
pub mod shader_test;

use shader_test::{CompileOptions, Configuration, ScalarValue, TestInput};
use std::{fmt::Write, path::Path};
use twox_hash::XxHash32;
use wesl::resolver::{FileResolver, Router, VirtualResolver};

/// Invocations per workgroup; each lane checks every `LANES`-th case.
const LANES: u32 = 64;

/// Number of pseudo-random inputs per function, on top of the edge values.
const RANDOM_INPUTS: usize = 1024;

/// Returned by a lane whose cases all match.
const NO_MISMATCH: u32 = u32::MAX;

/// One Nibe hash under test: its name, input lane count and oracle.
struct Subject {
    function: &'static str,
    lanes: usize,
    oracle: fn(&[u32]) -> u32,
}

const SUBJECTS: &[Subject] = &[
    Subject {
        function: "xxhash32_u32",
        lanes: 1,
        oracle: xxhash32_oracle,
    },
    Subject {
        function: "xxhash32_vec2u",
        lanes: 2,
        oracle: xxhash32_oracle,
    },
    Subject {
        function: "xxhash32_vec3u",
        lanes: 3,
        oracle: xxhash32_oracle,
    },
    Subject {
        function: "xxhash32_vec4u",
        lanes: 4,
        oracle: xxhash32_oracle,
    },
    Subject {
        function: "fmix32_u32",
        lanes: 1,
        oracle: fmix32_oracle,
    },
];

/// Returns the expected `xxhash32_*` result for the components in `words`.
///
/// Nibe's xxHash32 is Jarzynski and Olano's GPU form, which leaves out
/// xxHash32's length term. It equals the reference `XXH32` under this mapping:
/// - one word `p`: `XXH32` of four zero bytes with seed `p - 4`;
/// - N > 1 words: `XXH32` of the first N-1 words as little-endian bytes, with
///   the last word minus the byte length as the seed.
fn xxhash32_oracle(words: &[u32]) -> u32 {
    let (last, leading) = words.split_last().expect("at least one word");
    let data: Vec<u8> = if leading.is_empty() {
        vec![0; 4]
    } else {
        leading.iter().flat_map(|word| word.to_le_bytes()).collect()
    };
    let length = u32::try_from(data.len()).expect("short input");
    XxHash32::oneshot(last.wrapping_sub(length), &data)
}

/// Returns the expected `fmix32_u32` result for `words[0]`.
///
/// MurmurHash3's x86 32-bit hash of empty input with seed `s` is `fmix32(s)`:
/// there are no blocks or tail to mix in, and the length is zero.
fn fmix32_oracle(words: &[u32]) -> u32 {
    murmur3::murmur3_32_of_slice(&[], words[0])
}

/// Returns the inputs for a function taking `lanes` words: splatted edge
/// values, every single-bit input, then `RANDOM_INPUTS` pseudo-random inputs.
fn inputs(lanes: usize) -> Vec<Vec<u32>> {
    // Edge values in every component.
    let mut cases: Vec<Vec<u32>> = [0, 1, u32::MAX, 0x8000_0000]
        .into_iter()
        .map(|value| vec![value; lanes])
        .collect();

    // One set bit in one component, for every component and bit.
    for component in 0..lanes {
        for bit in 0..32 {
            let mut case = vec![0; lanes];
            case[component] = 1 << bit;
            cases.push(case);
        }
    }

    // A fixed linear congruential sequence (Numerical Recipes constants).
    let mut state = 0x2545_f491_u32;
    for _ in 0..RANDOM_INPUTS {
        let case = (0..lanes)
            .map(|_| {
                state = state.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                state
            })
            .collect();
        cases.push(case);
    }
    cases
}

/// Returns the WGSL spelling of `words` as a `u32` or `vecNu` value.
fn wgsl_value(words: &[u32]) -> String {
    let parts: Vec<String> = words.iter().map(|word| format!("{word}u")).collect();
    match words.len() {
        1 => parts[0].clone(),
        lanes => format!("vec{lanes}u({})", parts.join(", ")),
    }
}

/// Returns a test module that checks `subject` on every case in `cases`, each
/// an input with its expected hash. The test returns, per lane, the index of
/// the first mismatching case that lane checks, or `NO_MISMATCH`.
fn test_module(subject: &Subject, cases: &[(Vec<u32>, u32)]) -> String {
    let count = cases.len();
    let ty = if subject.lanes == 1 {
        "u32".to_owned()
    } else {
        format!("vec{}u", subject.lanes)
    };
    let inputs: Vec<String> = cases.iter().map(|(input, _)| wgsl_value(input)).collect();
    let expected: Vec<String> = cases.iter().map(|(_, hash)| format!("{hash}u")).collect();
    let function = subject.function;

    let mut source = String::new();
    writeln!(source, "import nibe_gpu::hash::vector::{function};").unwrap();
    writeln!(
        source,
        "var<private> inputs: array<{ty}, {count}> = array<{ty}, {count}>({});",
        inputs.join(", ")
    )
    .unwrap();
    writeln!(
        source,
        "var<private> expected: array<u32, {count}> = array<u32, {count}>({});",
        expected.join(", ")
    )
    .unwrap();
    writeln!(
        source,
        "@expects({NO_MISMATCH}u)
        fn test_{function}_matches_oracle(lane: u32) -> u32 {{
            for (var i = lane; i < {count}u; i += {LANES}u) {{
                if {function}(inputs[i]) != expected[i] {{
                    return i;
                }}
            }}
            return {NO_MISMATCH}u;
        }}"
    )
    .unwrap();
    source
}

#[test]
fn hashes_match_third_party_oracles() {
    // Build each function's cases and its test module.
    let mut tests = VirtualResolver::new();
    let mut modules = Vec::new();
    let mut all_cases = Vec::new();
    for subject in SUBJECTS {
        let cases: Vec<(Vec<u32>, u32)> = inputs(subject.lanes)
            .into_iter()
            .map(|input| {
                let hash = (subject.oracle)(&input);
                (input, hash)
            })
            .collect();
        let path: wesl::syntax::ModulePath =
            format!("package::{}", subject.function).parse().unwrap();
        tests.add_module(path.clone(), test_module(subject, &cases).into());
        modules.push(path);
        all_cases.push(cases);
    }

    // Compile against the committed library and run on the GPU.
    let library = Path::new(env!("CARGO_MANIFEST_DIR")).join("shaders");
    let mut resolver = Router::new();
    resolver.mount_resolver("nibe_gpu".parse().unwrap(), FileResolver::new(library));
    resolver.mount_resolver("package".parse().unwrap(), tests);
    let options = CompileOptions {
        workgroups: vec![Configuration::new(format!("workgroup_size={LANES}"), LANES)],
        ..Default::default()
    };
    let plan = shader_test::compile(
        &TestInput {
            resolver: &resolver,
            modules,
        },
        &options,
    )
    .unwrap();
    assert_eq!(plan.tests().len(), SUBJECTS.len());
    let report = pollster::block_on(async {
        shader_test::Runner::new()
            .await
            .unwrap()
            .run(&plan)
            .await
            .unwrap()
    });

    // Name the input, oracle hash and lane of every mismatch.
    let mut mismatches = String::new();
    for outcome in &report.outcomes {
        // Each lane checks every `LANES`-th case, so fewer lanes would skip cases.
        assert_eq!(outcome.actual.len(), LANES as usize);
        let index = SUBJECTS
            .iter()
            .position(|subject| outcome.id.module.ends_with(subject.function))
            .unwrap();
        for failure in &outcome.failures {
            let ScalarValue::U32(case) = failure.actual else {
                panic!("unexpected result {:?}", failure.actual);
            };
            let (input, hash) = &all_cases[index][case as usize];
            writeln!(
                mismatches,
                "{}({}) != {hash} (oracle), lane {}",
                SUBJECTS[index].function,
                wgsl_value(input),
                failure.lane
            )
            .unwrap();
        }
    }
    assert!(report.is_success(), "oracle mismatches:\n{mismatches}");
    assert_eq!(report.passed(), SUBJECTS.len());
}

#[test]
fn oracle_mappings_reproduce_known_answers() {
    // `XXH32` of empty input, from the xxHash sanity-check table
    // (Cyan4973/xxHash, `cli/xsum_sanity_check.c`).
    assert_eq!(XxHash32::oneshot(0, b""), 0x02CC_5D05);
    assert_eq!(XxHash32::oneshot(0x9E37_79B1, b""), 0x36B7_8AE7);

    // The xxHash32 mapping: results of a host C transcription of the
    // "xxHash32 (1 → 1)" and "(multibyte)" listings in the supplement to
    // Jarzynski and Olano, JCGT 9(3), 2020, as used in
    // `src/shaders/hash/vector.test.wesl.j2`. No published vectors exist for
    // these forms.
    assert_eq!(xxhash32_oracle(&[0]), 878_055_299);
    assert_eq!(xxhash32_oracle(&[3_735_928_559]), 2_885_598_944);
    assert_eq!(xxhash32_oracle(&[12_345, 3_735_928_559]), 3_809_811_525);
    assert_eq!(xxhash32_oracle(&[1, 2, 3]), 243_197_822);
    assert_eq!(
        xxhash32_oracle(&[12_345, 3_735_928_559, 7, 42]),
        2_224_691_553
    );

    // The fmix32 mapping: values of smhasher's `fmix32`, as used in
    // `src/shaders/hash/vector.test.wesl.j2`.
    assert_eq!(fmix32_oracle(&[1]), 1_364_076_727);
    assert_eq!(fmix32_oracle(&[u32::MAX]), 2_180_083_513);
    assert_eq!(fmix32_oracle(&[12_345]), 1_011_272_156);
}
