import Metal
let path = CommandLine.arguments[1]
let src = try! String(contentsOfFile: path, encoding: .utf8).replacingOccurrences(of: "[[user(fake0)]]", with: "[[buffer(0)]]")
let device = MTLCreateSystemDefaultDevice()!
for fast in [true, false] {
    let opts = MTLCompileOptions()
    opts.mathMode = fast ? .fast : .safe
    let lib = try! device.makeLibrary(source: src, options: opts)
    let fn = lib.makeFunction(name: "main_")!
    let pso = try! device.makeComputePipelineState(function: fn)
    let buf = device.makeBuffer(length: 16, options: .storageModeShared)!
    let q = device.makeCommandQueue()!, cb = q.makeCommandBuffer()!, enc = cb.makeComputeCommandEncoder()!
    enc.setComputePipelineState(pso); enc.setBuffer(buf, offset: 0, index: 0)
    enc.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
    enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
    let p = buf.contents().bindMemory(to: Float.self, capacity: 4)
    print(fast ? "fast math:" : "safe math:", p[0], p[1], p[2], p[3])
}
print(device.name, ProcessInfo.processInfo.operatingSystemVersionString)
