#!/bin/sh
# Run exactly what CI runs. Must pass before every push.
#
# Usage:
#   scripts/check.sh          full check (build, test, benchmark at 100,000)
#   scripts/check.sh --quick  quick check (build, test, benchmark at 1,000)
#
# The quick mode runs the same steps but with a small benchmark iteration
# count, for fast local iteration.
set -eu
cd "$(dirname "$0")/.."

iterations=100000
if [ "${1:-}" = "--quick" ]; then
    iterations=1000
fi

swift build
swift test

BENCHMARK_ITERATIONS="$iterations" swift run -c release Benchmark
