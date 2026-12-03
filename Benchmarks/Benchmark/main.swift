import Foundation
import StructuredFields

// Benchmark: parse and serialize a 20-member Dictionary (each entry an Item
// with Parameters) a fixed number of times. Prints total and per-operation
// times. The iteration count defaults to 100,000 and can be overridden with
// the BENCHMARK_ITERATIONS environment variable (used by the quick mode in
// scripts/check.sh for fast local iteration).

let defaultIterations = 100_000
let iterations = Int(ProcessInfo.processInfo.environment["BENCHMARK_ITERATIONS"] ?? "") ?? defaultIterations

// Build a 20-member Dictionary; each entry is an Item with three parameters.
var entries: [(key: String, value: Member)] = []
for i in 0..<20 {
    let params = Parameters(entries: [
        ("a", .integer(i)),
        ("b", .string("v\(i)")),
        ("c", .boolean(true)),
    ])!
    entries.append((key: "k\(i)",
                    value: .item(Item(value: .integer(i), parameters: params))))
}
let dictionary = Dictionary(entries: entries)!
let wire = dictionary.serialize()

// Warm up.
_ = try! Parser().parseDictionary(wire)

let start = DispatchTime.now()
for _ in 0..<iterations {
    // The wire form is valid (we just serialized it), so the parse cannot
    // fail; try! keeps the hot loop free of error-handling overhead.
    let d = try! Parser().parseDictionary(wire)
    _ = d.serialize()
}
let end = DispatchTime.now()

let totalNs = end.uptimeNanoseconds - start.uptimeNanoseconds
let perOpNs = totalNs / UInt64(iterations)
let totalMs = Double(totalNs) / 1_000_000
let perOpUs = Double(perOpNs) / 1_000

print("benchmark: dictionary-20-with-parameters")
print("iterations: \(iterations)")
print("wire-length: \(wire.count) bytes")
print("total: \(String(format: "%.3f", totalMs)) ms")
print("per-op: \(String(format: "%.3f", perOpUs)) us")
