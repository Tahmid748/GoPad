#!/usr/bin/env bash
# Runs the tests that need no window. Set GODOT to your Godot 4.8 executable.
set -u

GODOT=${GODOT:-godot}
APP=$(cd "$(dirname "$0")/.." && pwd)
command -v cygpath >/dev/null && APP=$(cygpath -m "$APP")
failed=0

for test in blocks nodes shape unwrap; do
	output=$("$GODOT" --headless --path "$APP" -s "res://tests/test_$test.gd" 2>&1)
	if grep -qE "fails=0|, 0 failed" <<<"$output"; then
		echo "ok      test_$test.gd"
	else
		echo "FAILED  test_$test.gd"
		grep -E "FAIL|SCRIPT ERROR|DONE|failed" <<<"$output" | head -20
		failed=1
	fi
done
exit $failed
