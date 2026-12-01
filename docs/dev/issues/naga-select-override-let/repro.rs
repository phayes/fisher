// Standalone reproduction for Naga 30.0.2. Build it as `src/main.rs` of a binary
// crate whose `Cargo.toml` has:
//
//     [dependencies]
//     naga = { version = "=30.0.2", features = ["wgsl-in"] }
//
// Each case wraps a function body in a module with one override `W`, validates
// it, then specializes `W` with `process_overrides`. Observed output:
//
//     A original shape: ERR ... ExpressionAlreadyInScope(...)
//     B reject only: ok
//     C reject, no other let: ERR ... ExpressionAlreadyInScope(...)
//     D accept true: ok
//     E used twice: ERR ... ExpressionAlreadyInScope(...)
//     F inlined: ok

use naga::valid::{Capabilities, ValidationFlags, Validator};

fn run(name: &str, body: &str) {
    let src = format!(
        "@id(0) override W: u32 = 4u;\n\
         @group(0) @binding(0) var<storage, read_write> out: array<u32, 8>;\n\
         fn f(lane: u32) -> vec4<bool> {{\n{body}\n}}\n\
         @compute @workgroup_size(1) fn main() {{ let r = f(out[7]); out[0] = u32(all(r)); }}"
    );
    let module = naga::front::wgsl::parse_str(&src).unwrap();
    let mut validator = Validator::new(ValidationFlags::all(), Capabilities::all());
    let info = validator.validate(&module).unwrap();
    let mut constants = naga::back::PipelineConstants::default();
    constants.insert("0".to_string(), 64.0);
    match naga::back::pipeline_constants::process_overrides(&module, &info, None, &constants) {
        Ok(_) => println!("{name}: ok"),
        Err(e) => println!("{name}: ERR {e:?}"),
    }
}

fn main() {
    run(
        "A original shape",
        "let a = out[1]; let b = out[2]; let evens = (W + 1u) / 2u; let one_bin = 15u == 0u;
         return vec4((a == 3u * W) & (b == 0u), (a == evens) & (b == 0u),
                     a == select(0u, evens, one_bin), b == select(evens, 0u, one_bin));",
    );
    run(
        "B reject only",
        "let b = out[2]; let evens = (W + 1u) / 2u; let one_bin = 15u == 0u;
         return vec4(b == select(evens, 0u, one_bin));",
    );
    run(
        "C reject, no other let",
        "let evens = (W + 1u) / 2u; let one_bin = 15u == 0u;
         return vec4(out[2] == select(evens, 0u, one_bin));",
    );
    run(
        "D accept true",
        "let evens = (W + 1u) / 2u; let one_bin = 0u == 0u;
         return vec4(out[2] == select(0u, evens, one_bin));",
    );
    run(
        "E used twice",
        "let evens = (W + 1u) / 2u; let one_bin = 15u == 0u;
         return vec4(out[2] == evens, out[2] == select(evens, 0u, one_bin), true, true);",
    );
    run(
        "F inlined",
        "let one_bin = 15u == 0u;
         return vec4(out[2] == select((W + 1u) / 2u, 0u, one_bin));",
    );
}
