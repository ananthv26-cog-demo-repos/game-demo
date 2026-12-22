#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT:-godot}"
"$godot_bin" --headless --import --path .
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/interiors.gd
"$godot_bin" --headless --path . --script res://tests/test_sf_world.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/broadway_signals.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/lane_clearance.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/marina_traffic.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/helicopter.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/soma_mission.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/residents.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/vehicle_test.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/chispa_approach.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/chispa_approach.gd -- --impact
"$godot_bin" --headless --path . --script res://tests/play_hud_test.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/bay_travel.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/east_crissy.gd
"$godot_bin" --headless --path . --script res://tests/run_tests.gd
"$godot_bin" --headless --path . --script res://tests/economy_test.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/player_test.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/sidearm.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/wall_grip_test.gd
"$godot_bin" --headless --path . --script res://tests/outfit_switch_test.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/test_melee.gd
"$godot_bin" --headless --path . --fixed-fps 60 --script res://tests/crissy_drive.gd -- --showcase
python3 -B -m unittest discover -s tests -p test_crissy_showcase.py
