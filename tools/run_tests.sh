#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT:-godot}"
"$godot_bin" --headless --import --path .
"$godot_bin" --headless --fixed-fps 60 --path . --script res://tests/vehicle_test.gd
"$godot_bin" --headless --path . --script res://tests/run_tests.gd
"$godot_bin" --headless --path . --script res://tests/outfit_switch_test.gd
