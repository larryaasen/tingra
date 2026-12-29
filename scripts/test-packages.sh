#!/usr/bin/env bash
#
#  test-packages.sh
#  Tingra
#
#  Runs `swift test` in every Swift package of the monorepo (each
#  packages/<Name> with a Tests/ folder, and apps/tingra-cli), or only in the
#  ones named, and reports which passed. Packages are found on disk rather
#  than listed here, so a new package is tested without editing this script.
#  Every package runs even after one does not pass; the script exits nonzero
#  if any did, after printing each such package's full test output.
#
#  The app (apps/tingra-app) is an Xcode project and is not covered: test it
#  with `xcodebuild test`. Neither are the streaming integration tests
#  (scripts/integration-test.sh).
#
#  With --ci each package is also held warning-clean and its line coverage is
#  appended to the given lcov file. CI runs this, on one runner, so everything
#  is built in a temporary folder that already holds the compiled plug-in kit
#  and event bus, which nearly every package would otherwise compile again.
#
#  Usage:
#    scripts/test-packages.sh                       # every package
#    scripts/test-packages.sh TingraHost tingra-cli  # only these, by folder name
#    scripts/test-packages.sh --ci coverage.lcov     # as CI runs them
#
#  Created by Larry Aasen on 2026-11-22.
#  Copyright © 2026 Larry Aasen.
#  SPDX-License-Identifier: MIT
#

set -euo pipefail

# The lcov file --ci writes, as an absolute path; empty without --ci.
coverage=""
if [[ "${1:-}" == "--ci" ]]; then
    if [[ $# -lt 2 ]]; then
        echo "error: --ci needs the path of the lcov file to write." >&2
        exit 2
    fi
    coverage="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
    shift 2
fi

cd "$(dirname "$0")/.."

# Every Swift package with a test target, as a path from the repository root.
all_packages=()
for manifest in packages/*/Package.swift apps/*/Package.swift; do
    dir=$(dirname "$manifest")
    [[ -d "$dir/Tests" ]] && all_packages+=("$dir")
done

# The packages to test: all of them, or those whose folder names were given.
packages=()
if [[ $# -eq 0 ]]; then
    packages=("${all_packages[@]}")
else
    for name in "$@"; do
        match=""
        for dir in "${all_packages[@]}"; do
            [[ "$(basename "$dir")" == "$name" ]] && match="$dir"
        done
        if [[ -z "$match" ]]; then
            echo "error: no Swift package with tests named '$name'. Choose from:" >&2
            for dir in "${all_packages[@]}"; do echo "  $(basename "$dir")" >&2; done
            exit 2
        fi
        packages+=("$match")
    done
fi

# Each package's test output goes to its own log, shown only if it did not pass.
logs=$(mktemp -d "${TMPDIR:-/tmp}/tingra-test-packages.XXXXXX")
trap 'rm -rf "$logs"' EXIT
logs=$(cd "$logs" && pwd)

# --ci only: the folder every package builds in, and the prebuilt kits it
# starts from. The path stays the same for every package, since compiled
# output is reused only at the path it was built at.
scratch="$logs/ci/.build"
kits="$logs/ci/kits"

# Seconds one package's tests may run before they count as hung. Well past any
# package's run, which takes seconds.
test_limit=300

# Compiles the plug-in kit and event bus once, for the packages that declare
# them to start from. Without it they only build slower, so an error here is
# left for the kit's own turn to report.
prebuild_kits() {
    mkdir -p "$logs/ci"
    if (cd packages/TingraPlugInKit && swift build --enable-code-coverage --scratch-path "$scratch") \
        > "$logs/kits.log" 2>&1; then
        mv "$scratch" "$kits"
    fi
}

# Resets the build folder for the package in the current folder. It never
# keeps another package's modules: the compiler would find them there, and an
# import missing from Package.swift would build. So only a package declaring
# the plug-in kit starts from the prebuilt kits; any other starts empty.
reset_scratch() {
    rm -rf "$scratch"
    if [[ -d "$kits" ]] && grep -qE '"\.\./(\.\./packages/)?TingraPlugInKit"' Package.swift; then
        cp -cRp "$kits" "$scratch"
    fi
}

# Runs the built tests of the package in the current folder. Past test_limit
# it samples every test process, to name the call each is stuck in, then ends
# them. Under a pseudo-terminal (`script`) output streams line by line; into a
# pipe a hung run's output would be lost.
run_built_tests() {
    script -q /dev/null swift test --skip-build --enable-code-coverage --scratch-path "$scratch" < /dev/null &
    local tests=$! status=0
    (
        # Ended early, once the tests finish, it must not go on to report a hang.
        sleep "$test_limit" > /dev/null 2>&1 || exit 0
        echo "error: the tests are still running after $test_limit s; sampling them, then ending them."
        for pid in $(pgrep -f "$scratch.*xctest"); do
            ps -o pid=,etime=,command= -p "$pid"
            sample "$pid" 2 -mayDie -file "$logs/sample.txt" > /dev/null 2>&1 && cat "$logs/sample.txt"
        done
        pkill -KILL -f "$scratch"
        kill -KILL "$tests"
    ) &
    local watchdog=$!
    wait "$tests" || status=$?
    pkill -P "$watchdog" 2> /dev/null || true
    kill "$watchdog" 2> /dev/null || true
    wait "$watchdog" 2> /dev/null || true
    return "$status"
}

# Appends the coverage of the package in the current folder to the lcov file,
# limited to its own Sources/: code its tests reach in another package counts
# only in that package's report. A package's code is linked statically into its
# test bundle, which is the object llvm-cov reads.
export_coverage() {
    local bin objects=() bundle
    bin=$(swift build --show-bin-path --scratch-path "$scratch") || return 1
    for bundle in "$bin"/*.xctest; do
        objects+=(-object "$bundle/Contents/MacOS/$(basename "$bundle" .xctest)")
    done
    xcrun llvm-cov export -format=lcov -instr-profile "$bin/codecov/default.profdata" \
        "${objects[@]}" -sources "$PWD/Sources" >> "$coverage"
}

# Builds, tests, and measures the package in the given folder, as CI does.
# Warnings in dependency checkouts, which land under .build/, are not ours.
ci_test_package() {
    cd "$1" || return 1
    reset_scratch || return 1
    swift build --build-tests --enable-code-coverage --scratch-path "$scratch" 2>&1 | tee "$logs/build.log" || return 1
    if grep "warning:" "$logs/build.log" | grep -v "/.build/"; then
        echo "error: swift build produced warnings (listed above)"
        return 1
    fi
    run_built_tests || return 1
    export_coverage
}

if [[ -n "$coverage" ]]; then
    : > "$coverage"
    prebuild_kits
fi

not_passed=()
for dir in "${packages[@]}"; do
    name=$(basename "$dir")
    start=$SECONDS
    if [[ -n "$coverage" ]]; then
        # Streamed rather than held in a log, folded into one group per
        # package on GitHub, with the result on a line of its own below it.
        echo "::group::$name"
        status=0
        (ci_test_package "$dir") 2>&1 || status=$?
        echo "::endgroup::"
        if [[ $status -eq 0 ]]; then
            echo "$name passed ($((SECONDS - start)) s)"
        else
            echo "::error::$name did not pass ($((SECONDS - start)) s); its output is in the group above"
            not_passed+=("$name")
        fi
        continue
    fi
    printf '%-28s ' "$name"
    if (cd "$dir" && swift test) > "$logs/$name.log" 2>&1; then
        echo "passed ($((SECONDS - start)) s)"
    else
        echo "DID NOT PASS ($((SECONDS - start)) s)"
        not_passed+=("$name")
    fi
done

if [[ ${#not_passed[@]} -eq 0 ]]; then
    echo "All ${#packages[@]} packages passed."
    exit 0
fi

for name in "${not_passed[@]}"; do
    [[ -n "$coverage" ]] && break  # already streamed above
    echo
    echo "==================== $name ===================="
    cat "$logs/$name.log"
done
echo
echo "error: ${#not_passed[@]} of ${#packages[@]} packages did not pass: ${not_passed[*]}" >&2
exit 1
