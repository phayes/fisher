// Runs one kernel from a Metal source file with fast math and with safe math.
//
// Usage: ./run FILE.metal ENTRY "INPUTS" COUNT
//   ENTRY   kernel name (`main_` for Naga output, `probe` for the hand-written files)
//   INPUTS  space-separated u32 values for the input buffer at buffer(0)
//   COUNT   number of u32 outputs to print from the buffer at buffer(1)
import Metal

let args = CommandLine.arguments
let source = try! String(contentsOfFile: args[1], encoding: .utf8)
let entry = args[2]
var input = [UInt32](repeating: 0, count: 16)
for (i, v) in args[3].split(separator: " ").enumerated() { input[i] = UInt32(v)! }
let count = Int(args[4])!

let device = MTLCreateSystemDefaultDevice()!
for (name, mode) in [("fast math", MTLMathMode.fast), ("safe math", .safe)] {
    // Compile and build the pipeline.
    let options = MTLCompileOptions()
    options.mathMode = mode
    let library = try! device.makeLibrary(source: source, options: options)
    let pipeline = try! device.makeComputePipelineState(function: library.makeFunction(name: entry)!)

    // Dispatch one thread with the input and output buffers bound.
    let inBuf = device.makeBuffer(bytes: input, length: 64, options: .storageModeShared)!
    let outBuf = device.makeBuffer(length: 256, options: .storageModeShared)!
    let cb = device.makeCommandQueue()!.makeCommandBuffer()!
    let enc = cb.makeComputeCommandEncoder()!
    enc.setComputePipelineState(pipeline)
    enc.setBuffer(inBuf, offset: 0, index: 0)
    enc.setBuffer(outBuf, offset: 0, index: 1)
    enc.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1),
                             threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()

    let out = outBuf.contents().bindMemory(to: UInt32.self, capacity: 64)
    print("\(name):", (0..<count).map { String(out[$0]) }.joined(separator: " "))
}
print(device.name, ProcessInfo.processInfo.operatingSystemVersionString)
