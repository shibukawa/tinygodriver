#!/usr/bin/env bash
# Run `tinygo test` over the repository's packages.
#
#   scripts/tinygo-test.sh [package ...]     default: every package with tests
#
# Two phases. The test binaries are built first, TINYGO_TEST_JOBS at a time
# (default: the number of CPUs), because building is nearly all of the time
# and much of a TinyGo build, LLVM's whole-program optimization and the link,
# runs on one core. Then they run one at a time, because the tests listen on
# fixed port ranges and two packages running concurrently collide
# (rule:tinygo-test-constraints).
#
# Each binary gets a wall-clock limit, TINYGO_TEST_TIMEOUT seconds (default
# 300), because a hung TinyGo test binary ignores SIGALRM and never ends on its
# own; the script kills it with SIGKILL and reports the package as hung.
#
# Tests run with -test.v, and the output is printed only for a package that
# fails or hangs, with the passing tests left out. A crash in TinyGo is often a
# bare SIGSEGV with no message, and a hang prints nothing at all, so the last
# "=== RUN" line is how such a package names the test that died.
#
# TINYGO_TEST_SHARD=k/n runs only the k-th of n interleaved slices of the
# package list, so CI can spread the build over several runners.
#
# Exits non-zero when any package fails to build, fails or hangs, after
# running all of them.
set -u

cd "$(dirname "$0")/.."
for tool in tinygo jq perl; do
	if ! command -v "$tool" >/dev/null 2>&1; then
		echo "tinygo-test.sh: $tool is not on PATH" >&2
		exit 2
	fi
done
limit=${TINYGO_TEST_TIMEOUT:-300}
jobs=${TINYGO_TEST_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}
root=$(pwd)

# tinygo list, not go list: it applies TinyGo's build tags, so a package whose
# tests are all //go:build !tinygo counts as having none. It only speaks JSON.
if [ $# -gt 0 ]; then
	dirs=$(tinygo list -json "$@" | jq -r '.Dir')
else
	# A package without test files has nothing to run.
	dirs=$(tinygo list -json ./... |
		jq -r 'select((.TestGoFiles // []) + (.XTestGoFiles // []) | length > 0) | .Dir')
fi
shard=${TINYGO_TEST_SHARD:-1/1}
shard_k=${shard%/*}
shard_n=${shard#*/}
pkgs=()
i=0
for d in $dirs; do
	if [ $((i % shard_n)) -eq $((shard_k - 1)) ]; then
		rel=${d#"$root"}
		pkgs+=(".${rel:-}")
	fi
	i=$((i + 1))
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export work

# bin names a package's test binary in the work directory.
bin() { echo "$work/$(echo "$1" | tr /. __).test"; }
export -f bin

# show prints a failed package's output without the tests that passed.
show() {
	grep -Ev '^ *--- PASS' "$1" | sed 's/^/      /'
}

echo "shard $shard: building ${#pkgs[@]} test binaries, $jobs at a time"
start=$(date +%s)
printf '%s\n' "${pkgs[@]}" | xargs -P "$jobs" -I{} bash -c '
	b=$(bin "{}")
	if tinygo test -c -o "$b" "{}" >"$b.build" 2>&1; then
		echo "built {}"
	else
		echo "BUILD FAILED {}"
	fi
'
echo "built in $(($(date +%s) - start))s"

failed=()
for pkg in "${pkgs[@]}"; do
	b=$(bin "$pkg")
	if [ ! -x "$b" ]; then
		echo "FAIL  $pkg (build)"
		show "$b.build"
		failed+=("$pkg (build)")
		continue
	fi

	start=$(date +%s)
	# go test runs a package's tests in its own directory, for testdata. SIGPIPE
	# is put back to its default first: a process inherits an ignored signal,
	# and the GitHub runner starts its steps with SIGPIPE ignored, which would
	# hide exactly the death netdev's TestSendToClosedPeerFails is there to
	# catch. A binary run by tinygo test in CI did die of SIGPIPE, so this keeps
	# that behaviour; bash cannot undo an ignore it was started with, so perl
	# does it.
	(cd "$pkg" && exec perl -e '$SIG{PIPE} = "DEFAULT"; exec @ARGV or die "exec: $!"' "$b" -test.v) >"$b.out" 2>&1 &
	pid=$!
	status=
	while :; do
		if ! kill -0 "$pid" 2>/dev/null; then
			wait "$pid"
			status=$?
			break
		fi
		if [ $(($(date +%s) - start)) -ge "$limit" ]; then
			kill -KILL "$pid" 2>/dev/null
			wait "$pid" 2>/dev/null
			status=hung
			break
		fi
		sleep 0.2
	done
	took=$(($(date +%s) - start))

	case "$status" in
	0)
		echo "ok    $pkg (${took}s)"
		;;
	hung)
		echo "HUNG  $pkg after ${limit}s"
		show "$b.out"
		failed+=("$pkg (hung)")
		;;
	*)
		echo "FAIL  $pkg (${took}s, exit $status)"
		show "$b.out"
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
