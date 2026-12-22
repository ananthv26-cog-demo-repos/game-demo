#!/usr/bin/env bash
set -euo pipefail

# Reproduce a runtime error that aborts a helper but lets the suite quit cleanly.
project=$(mktemp -d)
trap 'rm -rf "$project"' EXIT
mkdir "$project/tools" "$project/tests"
cp "$(dirname -- "${BASH_SOURCE[0]}")/run_tests.sh" "$project/tools/"
echo 'config_version=5' > "$project/project.godot"
echo default > "$project/tests/regression.headless"
cat > "$project/tests/regression.gd" <<'GDSCRIPT'
extends SceneTree

func _initialize() -> void:
	check_steering()
	print("Caller reached quit(0)")
	quit(0)

func check_steering() -> void:
	var wheels := []
	print(wheels[0])
	print("Unreachable assertion")
GDSCRIPT

status=0
bash "$project/tools/run_tests.sh" > "$project/output" 2>&1 || status=$?
if ! grep -Fq 'SCRIPT ERROR:' "$project/output" ||
        ! grep -Fq 'Caller reached quit(0)' "$project/output" ||
        grep -Fq 'Unreachable assertion' "$project/output" || (( status != 1 )); then
    cat "$project/output"
    echo "Expected the runner to reject a skipped assertion; got status $status" >&2
    exit 1
fi
echo "PASS: runner rejected the script error despite quit(0)."
