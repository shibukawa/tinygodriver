#!/usr/bin/env bash
# Run `tinygo test` over the repository's packages, one package at a time.
#
#   scripts/tinygo-test.sh [package ...]     default: every package in go.mod
#
# One at a time because the tests listen on fixed port ranges and two packages
# tested concurrently collide (rule:tinygo-test-constraints). Each package gets
# a wall-clock limit, TINYGO_TEST_TIMEOUT seconds (default 300), because a hung
# TinyGo test binary ignores SIGALRM and never ends on its own; the script kills
# it with SIGKILL and reports the package as hung.
#
# Tests run with -v, and the output is printed only for a package that fails
# or hangs, with the passing tests left out. A crash in TinyGo is often a bare
# SIGSEGV with no message, and a hang prints nothing at all, so the last
# "=== RUN" line is how such a package names the test that died.
#
# Exits non-zero when any package fails or hangs, after running all of them.
set -u

cd "$(dirname "$0")/.."
if ! command -v tinygo >/dev/null 2>&1; then
	echo "tinygo-test.sh: tinygo is not on PATH" >&2
	exit 2
fi
limit=${TINYGO_TEST_TIMEOUT:-300}
module=$(go list -m)

if [ $# -gt 0 ]; then
	pkgs=("$@")
else
	pkgs=()
	while read -r p; do
		rel=${p#"$module"}
		pkgs+=(".${rel:-}")
	done < <(go list ./...)
fi

# show prints a failed package's -v output without the tests that passed.
show() {
	grep -Ev '^ *--- PASS' "$1" | sed 's/^/      /'
}

failed=()
out=$(mktemp)
trap 'rm -f "$out"' EXIT
for pkg in "${pkgs[@]}"; do
	pkg=./${pkg#./}
	[ "$pkg" = "./." ] && pkg=.
	start=$(date +%s)
	tinygo test -v "$pkg" >"$out" 2>&1 &
	pid=$!
	status=
	while :; do
		if ! kill -0 "$pid" 2>/dev/null; then
			wait "$pid"
			status=$?
			break
		fi
		if [ $(($(date +%s) - start)) -ge "$limit" ]; then
			# The test binary is a child of tinygo; kill both.
			pkill -KILL -P "$pid" 2>/dev/null
			kill -KILL "$pid" 2>/dev/null
			wait "$pid" 2>/dev/null
			status=hung
			break
		fi
		sleep 1
	done
	took=$(($(date +%s) - start))

	case "$status" in
	0)
		echo "ok    $pkg (${took}s)"
		;;
	hung)
		echo "HUNG  $pkg after ${limit}s"
		show "$out"
		failed+=("$pkg (hung)")
		;;
	*)
		echo "FAIL  $pkg (${took}s)"
		show "$out"
		failed+=("$pkg")
		;;
	esac
done

if [ ${#failed[@]} -gt 0 ]; then
	echo
	echo "tinygo test failed in ${#failed[@]} package(s):"
	printf '  %s\n' "${failed[@]}"
	exit 1
fi
