#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "macOS と Xcode Command Line Tools が必要です。" >&2
    exit 1
fi

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
test_build_dir="$(mktemp -d "${TMPDIR:-/tmp}/golf-persistence-tests.XXXXXX")"
trap 'rm -rf "$test_build_dir"' EXIT

xcrun --sdk macosx swiftc -parse-as-library \
    -target "$(uname -m)-apple-macosx14.0" \
    "$project_dir/GolfOlympics/Player.swift" \
    "$project_dir/GolfOlympics/Medal.swift" \
    "$project_dir/GolfOlympics/HoleResult.swift" \
    "$project_dir/GolfOlympics/AppSettings.swift" \
    "$project_dir/GolfOlympics/GameSession.swift" \
    "$project_dir/Tests/ActiveSessionPersistenceTests.swift" \
    -o "$test_build_dir/persistence-tests"

"$test_build_dir/persistence-tests"
