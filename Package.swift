// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "StructuredFields",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "StructuredFields", targets: ["StructuredFields"]),
    ],
    targets: [
        .target(
            name: "StructuredFields",
            path: "Sources/StructuredFields"
        ),
        .executableTarget(
            name: "Benchmark",
            dependencies: ["StructuredFields"],
            path: "Benchmarks/Benchmark"
        ),
        .testTarget(
            name: "StructuredFieldsTests",
            dependencies: ["StructuredFields"],
            path: "Tests/StructuredFieldsTests"
        ),
        .testTarget(
            name: "ConformanceTests",
            dependencies: ["StructuredFields"],
            path: "Tests/Conformance",
            resources: [
                .copy("structured-field-tests"),
                .copy("expected-to-fail.json"),
            ]
        ),
        .testTarget(
            name: "FuzzTests",
            dependencies: ["StructuredFields"],
            path: "Tests/FuzzTests"
        ),
    ]
)
