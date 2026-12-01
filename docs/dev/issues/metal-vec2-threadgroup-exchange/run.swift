// Runs a Metal compute kernel `main_` as one threadgroup of N threads and reports
// lanes whose output pair differs from the expected exchange result.
// Usage: run <file.metal> <N> [VARIANT]
// With VARIANT, defines the macros N and VARIANT for hand.metal and sizes the
// threadgroup argument for 16-byte elements.
import Metal
let path = CommandLine.arguments[1]
let n = Int(CommandLine.arguments[2])!
let variant = CommandLine.arguments.count > 3 ? Int(CommandLine.arguments[3]) : nil
let src = try! String(contentsOfFile: path, encoding: .utf8)
    .replacingOccurrences(of: "[[user(fake0)]]", with: "[[buffer(0)]]")
let device = MTLCreateSystemDefaultDevice()!
let options = MTLCompileOptions()
if let variant {
    var macros: [String: NSObject] = ["N": NSNumber(value: n), "VARIANT": NSNumber(value: variant)]
    if ProcessInfo.processInfo.environment["MAX_THREADS"] != nil {
        macros["MAX_THREADS"] = NSNumber(value: 1)
    }
    options.preprocessorMacros = macros
}
let lib = try! device.makeLibrary(source: src, options: options)
let pso = try! device.makeComputePipelineState(function: lib.makeFunction(name: "main_")!)
var bad = 0
for _ in 0..<20 {
    let buf = device.makeBuffer(length: 8 * n, options: .storageModeShared)!
    let q = device.makeCommandQueue()!, cb = q.makeCommandBuffer()!, enc = cb.makeComputeCommandEncoder()!
    enc.setComputePipelineState(pso); enc.setBuffer(buf, offset: 0, index: 0)
    // wgpu sizes each threadgroup argument to its WGSL size, rounded up to 16 bytes.
    let element = variant == 3 ? 16 : 8
    if variant != 1 {
        enc.setThreadgroupMemoryLength((element * n + 15) / 16 * 16, index: 0)
    }
    enc.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1),
                             threadsPerThreadgroup: MTLSize(width: n, height: 1, depth: 1))
    enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    let p = buf.contents().bindMemory(to: UInt32.self, capacity: 2 * n)
    for lane in 0..<n {
        let origin = lane == n - 1 ? 0 : lane + 1
        if p[2 * lane] != UInt32(100 + origin) || p[2 * lane + 1] != UInt32(origin) {
            if bad < 5 { print("lane \(lane): got (\(p[2 * lane]), \(p[2 * lane + 1])), expected (\(100 + origin), \(origin))") }
            bad += 1
        }
    }
}
print("N=\(n): \(bad) wrong lane reads in 20 runs;", device.name, ProcessInfo.processInfo.operatingSystemVersionString)
