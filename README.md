# SF 2084 — Hyperrealistic Sci-Fi / Cyberpunk San Francisco in Godot 4

### Milestone 1: Street photo mode

Run `godot --path .` with Godot 4.4.1. This is a lighting and camera test street:
the EV is parked, not drivable. There is no character or free roam in this scene.

**V** cycles four views. Hold **W/S** to zoom, tap **A/D** for weather,
**Space** for shake, **H** for a clean frame, **F9** for live camera readings,
and **Esc** to reset the view. These controls are specific to the test scene.

For remote tuning, launch a debug build with `godot --path . -- --tuning-lab`.
F9 toggles the readout only; it never opens a network port. Run
`python3 tools/tuning_lab_cli.py state` and `python3 tools/tuning_lab_cli.py capture shot.png`
to record settings and a PNG. Capture reports the one-based rendered frame number.
Run `bash tools/run_tests.sh` for the headless suite.

### City framework

Run `godot --path . scenes/world/atlas_preview.tscn` for the separate district atlas
and base terrain. Click a district to zoom, drag to pan, scroll to zoom, click to
pin, and right-click to clear. **M** toggles the map. This is the shared layer,
not the populated free-roam scene. See the [district integration guide](scenes/world/README.md).

### Fog Line — standalone street patrol

Run `godot --path . res://scripts/core/missions/patrol_demo.tscn`. Press **E**
to take the alarmed drive. Use the mouse to look, **WASD** to move and **Shift**
to sprint downhill. Lose the patrol, cross through traffic and press **E** at
the cyan relay before time runs out. **Esc** resets the demo; **H** hides its HUD.

In free roam, instance `scripts/core/traffic/street_director.gd` on one Node3D
with the `sf_world` and `player` groups present. The director sets up the
Embarcadero loop and Ferry Building run. Additional lanes use
`add_route(points, car_count, drone_count)` with ordered world-space points.
Report each incident once via
`get_tree().call_group(&"wanted", &"report_crime", kind, position, witnessed)`.
Kinds: `assault`, `killing`, `theft`, `vehicle_theft`. If not already witnessed,
the director checks drone sight and calls `can_witness(position)` on NPCs.
