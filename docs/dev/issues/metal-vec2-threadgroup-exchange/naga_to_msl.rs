// Converts a WGSL compute shader to MSL with the options wgpu 30.0.2 uses on Metal.
// Usage: naga_to_msl <input.wgsl> [zero_init: 1|0]
//
// To build it, make a new Cargo package outside the repository with this file as
// `src/main.rs` and this dependency:
//
//     naga = { version = "=30.0.2", features = ["wgsl-in", "msl-out"] }
use naga::back::msl;
use naga::proc::{BoundsCheckPolicies, BoundsCheckPolicy};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let source = std::fs::read_to_string(&args[1]).unwrap();
    let zero_init = args.get(2).map(|s| s != "0").unwrap_or(true);
    let module = naga::front::wgsl::parse_str(&source).unwrap_or_else(|e| panic!("{}", e.emit_to_string(&source)));
    let info = naga::valid::Validator::new(naga::valid::ValidationFlags::all(), naga::valid::Capabilities::all())
        .validate(&module)
        .unwrap();
    let policy = BoundsCheckPolicy::Restrict;
    let options = msl::Options {
        lang_version: (3, 1),
        fake_missing_bindings: true,
        bounds_check_policies: BoundsCheckPolicies {
            index: policy,
            buffer: policy,
            image_load: policy,
            binding_array: BoundsCheckPolicy::Unchecked,
        },
        zero_initialize_workgroup_memory: zero_init,
        force_loop_bounding: true,
        ..Default::default()
    };
    let pipeline = msl::PipelineOptions::default();
    let (out, _) = msl::write_string(&module, &info, &options, &pipeline).unwrap();
    print!("{out}");
}
