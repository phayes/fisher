// Standalone reproduction for Naga 30.0.2. Build it as `src/main.rs` of a binary
// crate whose `Cargo.toml` has:
//
//     [dependencies]
//     naga = { version = "=30.0.2", features = ["wgsl-in", "spv-out"] }
//
// (`spv-out`, or any other backend feature, makes `pipeline_constants` public.)
// Each case validates a module with one override `W`, then specializes `W` with
// `process_overrides`. Observed output:
//
//     A let struct, field to call: ERR Function [1] 'matches' is invalid
//     B no override use: ok
//     C builtin instead of call: ok
//     D helper function: ok

use naga::valid::{Capabilities, ValidationFlags, Validator};

fn run(name: &str, src: &str) {
    let module = naga::front::wgsl::parse_str(src).unwrap();
    let mut validator = Validator::new(ValidationFlags::all(), Capabilities::all());
    let info = validator.validate(&module).unwrap();
    let mut constants = naga::back::PipelineConstants::default();
    constants.insert("0".to_string(), 64.0);
    match naga::back::pipeline_constants::process_overrides(&module, &info, None, &constants) {
        Ok(_) => println!("{name}: ok"),
        Err(e) => println!("{name}: ERR {e}"),
    }
}

const HEAD: &str = "@id(0) override W: u32 = 4u;
struct Pair { a: u32, b: f32 }
@group(0) @binding(0) var<storage, read_write> out: array<u32, 1>;
fn near(x: f32, y: f32) -> bool { return abs(x - y) < 0.5; }
";

fn main() {
    // A: `let` bound to a constant struct, field passed to a user function.
    run("A let struct, field to call", &format!("{HEAD}
fn matches(actual: Pair) -> bool {{ let want = Pair(5u, 1.0); return near(actual.b, want.b); }}
@compute @workgroup_size(1) fn main() {{ out[0] = u32(matches(Pair(W, 1.0))); }}"));
    // B: the same function, with the override not used anywhere.
    run("B no override use", &format!("{HEAD}
fn matches(actual: Pair) -> bool {{ let want = Pair(5u, 1.0); return near(actual.b, want.b); }}
@compute @workgroup_size(1) fn main() {{ out[0] = u32(matches(Pair(out[0], 1.0))); }}"));
    // C: the field compared with builtins instead of passed to a call.
    run("C builtin instead of call", &format!("{HEAD}
fn matches(actual: Pair) -> bool {{ let want = Pair(5u, 1.0); return abs(actual.b - want.b) < 0.5; }}
@compute @workgroup_size(1) fn main() {{ out[0] = u32(matches(Pair(W, 1.0))); }}"));
    // D: the struct returned by a helper function instead of written as a literal.
    run("D helper function", &format!("{HEAD}
fn want_pair() -> Pair {{ return Pair(5u, 1.0); }}
fn matches(actual: Pair) -> bool {{ let want = want_pair(); return near(actual.b, want.b); }}
@compute @workgroup_size(1) fn main() {{ out[0] = u32(matches(Pair(W, 1.0))); }}"));
}
