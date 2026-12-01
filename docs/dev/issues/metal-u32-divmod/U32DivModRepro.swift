// Reproduction for an Apple GPU shader compiler defect: uint `/` and `%` return
// wrong values when the dividend is a compile-time constant from 4294967168
// (0xFFFFFF80) upward and the divisor is read from a buffer at run time.
//
// Build and run (no arguments):
//   swiftc U32DivModRepro.swift -o U32DivModRepro && ./U32DivModRepro
//
// The program compiles the kernel below with each MTLMathMode, runs it with
// one thread, and prints expected and observed values. Exit status 1 means at
// least one value was wrong.

import Foundation
import Metal

let source = """
#include <metal_stdlib>
// inp = { 1, 3, 4294967291 }. All divisors and the control dividend are read
// from the buffer, so the compiler cannot fold them.
kernel void probe(device const uint *inp [[buffer(0)]],
                  device uint *out [[buffer(1)]]) {
    uint one = inp[0];
    uint three = inp[1];
    out[0] = 4294967291u / one;     // constant dividend
    out[1] = 4294967291u / three;   // constant dividend
    out[2] = 4294967291u % three;   // constant dividend
    out[3] = 4294967168u / three;   // lowest affected constant (0xFFFFFF80)
    out[4] = 4294967167u / three;   // one below the range: correct
    out[5] = inp[2] / three;        // same dividend loaded at run time: correct
}
"""

let labels = [
    "4294967291u / 1 (1 from buffer)",
    "4294967291u / 3 (3 from buffer)",
    "4294967291u % 3 (3 from buffer)",
    "4294967168u / 3 (3 from buffer)",
    "4294967167u / 3 (3 from buffer)",
    "4294967291 from buffer / 3",
]
let expected: [UInt32] = [
    4294967291, 1431655763, 2, 4294967168 / 3, 4294967167 / 3, 1431655763,
]

let device = MTLCreateSystemDefaultDevice()!
let os = ProcessInfo.processInfo.operatingSystemVersionString
print("Device: \(device.name)\nOS: macOS \(os)\n")

var anyWrong = false
for (modeName, mode) in [("fast", MTLMathMode.fast), ("relaxed", .relaxed), ("safe", .safe)] {
    // Compile with this math mode and build the pipeline.
    let options = MTLCompileOptions()
    options.mathMode = mode
    let library = try! device.makeLibrary(source: source, options: options)
    let pipeline = try! device.makeComputePipelineState(
        function: library.makeFunction(name: "probe")!)

    // Bind the input and output buffers and dispatch one thread.
    let input: [UInt32] = [1, 3, 4294967291]
    let inBuf = device.makeBuffer(bytes: input, length: 12, options: .storageModeShared)!
    let outBuf = device.makeBuffer(length: 4 * expected.count, options: .storageModeShared)!
    let queue = device.makeCommandQueue()!
    let cmd = queue.makeCommandBuffer()!
    let enc = cmd.makeComputeCommandEncoder()!
    enc.setComputePipelineState(pipeline)
    enc.setBuffer(inBuf, offset: 0, index: 0)
    enc.setBuffer(outBuf, offset: 0, index: 1)
    enc.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1),
                             threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    // Print expected and observed values.
    print("MTLMathMode.\(modeName):")
    let out = outBuf.contents().bindMemory(to: UInt32.self, capacity: expected.count)
    for i in 0..<expected.count {
        let ok = out[i] == expected[i]
        anyWrong = anyWrong || !ok
        let pad = labels[i].padding(toLength: 34, withPad: " ", startingAt: 0)
        print("  \(pad) expected \(expected[i]), observed \(out[i])\(ok ? "" : "   WRONG")")
    }
    print("")
}
exit(anyWrong ? 1 : 0)
