# Performance

Benchmark: parse and serialize a 20-member `StructuredFieldDictionary`, where each entry is
an `StructuredFieldItem` carrying three `StructuredFieldParameters`. The wire form is 418 bytes.

Run with `scripts/check.sh` (100,000 iterations) or
`BENCHMARK_ITERATIONS=1000 swift run -c release Benchmark` (quick mode).

## Results

| Date       | Iterations | Total      | Per-op    | Platform          |
|------------|-----------:|------------|-----------|-------------------|
| 2026-12-03 |      100000 | 1828.716 ms | 18.287 us | Apple Silicon (arm64), macOS |
