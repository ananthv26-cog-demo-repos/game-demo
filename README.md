# SF 2084 — Hyperrealistic Sci-Fi / Cyberpunk San Francisco in Godot 4

### Free roam

Run `godot --path .` with Godot 4.4.1. Start outside Breakwater at Crissy Field.
Walk straight through the automatic doors. **E** talks to a nearby person or
opens the counter menu at the center of the bar. Buy a cold brew, drink it,
or confirm a theft. **I** opens the wardrobe. Headlands Supply is next door.
Purchases and cash persist. Residents remember encounters for this session.

Hold **↑** to walk forward. **↓** backs up and **←/→**
move sideways. **WASD** also works. **Shift** sprints, **Space** jumps and
**Ctrl/C** crouches. **Left-click** or press **J** to turn and step into a punch
at the nearest person within 2.5 m, even behind you. Watch the
upper-right search timer and break drone sightlines to avoid a fine.
**M** opens the city map and pauses play. **V** changes the camera,
**B** looks back, **Esc** releases the mouse and click recaptures it.
Hold the **left mouse button** and drag to look around. Moving the pointer
alone leaves the view steady unless you're aiming with the right button.

Cross the plaza toward the bay. Use **F** at a parked EV's side door.
Drive with the **arrow keys** or **WASD**, hold **↓** or **S** to stop (**Space** handbrakes).
Press **F** once to brake and get out. If overturned, press **R** when stopped to
flip upright, or **F** to climb out. Follow the trail north to the beach and swim to a marked launch.
**F** boards, **↑/↓** or **W/S** throttle, **←/→** or **A/D** steer, **Shift** boosts and **Space**
brakes. Stop and press **F** to dock or swim. No mission is required.

Replay the route with an isolated save using `godot --path . --fixed-fps 60 --script res://tests/free_roam.gd`.
It aims the camera and sends gameplay inputs, including stationary **B** in the EV.
The full West Beach hike and swim are continuous; only normal vehicle boarding and exit change possession.
Add `--write-movie /tmp/roam.avi` before `--script` for simulation-time footage,
then optionally convert with `ffmpeg -i /tmp/roam.avi -c:v libx264 -pix_fmt yuv420p /tmp/roam.mp4`.

For a 10-second populated Crissy Field showcase, run from an imported checkout
on a GPU-backed display (on a T4 sandbox, `DISPLAY=:0`):

```sh
DISPLAY=:0 python3 tools/crissy_showcase.py ~/crissy-showcase.mp4
```

This uses the Breakwater EV test's normal gameplay inputs with traffic and
pedestrians enabled. Godot Movie Maker renders at a fixed simulation rate,
independent of wall-clock FPS. The tool trims to the first 600 drive frames,
keeps audio, uses NVENC or libx264, and checks the output's 1080p/60 FPS format
and frame count. Upload the MP4 itself rather than screen-recording its playback.

### Milestone 1: Street photo mode

Run `godot --path . scenes/test/lookdev_sf_dusk.tscn`. This is a lighting and camera test street:
the EV is parked, not drivable. There is no character or free roam in this scene.

**V** cycles six views. Hold **W/S** to zoom, tap **A/D** for weather,
**Space** for shake, **H** for a clean frame, **F9** for live camera readings,
and **Esc** to reset the view. These controls are specific to the test scene.

For remote photo tuning, use `godot --path . scenes/test/lookdev_sf_dusk.tscn -- --tuning-lab`.
F9 toggles the readout only; it never opens a network port. Run
`python3 tools/tuning_lab_cli.py state` and `python3 tools/tuning_lab_cli.py capture shot.png`
to record settings and a PNG. Capture reports the one-based rendered frame number.
Run `bash tools/run_tests.sh` for the headless suite.

### Listening tour

Use headphones. From the starting view, listen for a cable car uphill on
the left and bass from the roof on the right. Press **V** four times for
the transit shelter: the rain hits metal instead of pavement. Press **V**
again for the rooftop mix. **A/D** fades out the rain in dry weather.
The bell and music are off-screen sound sources, not playable events.

Record a 24-second stereo tour directly from Godot's Master bus:

```sh
godot --headless --path . --script res://tools/capture_street_audio.gd -- /tmp/street.wav
```

Six Ogg loops ship with the project, including the patrol drone's motor and
sensor sweep. To rebuild them, download Ylmir's rain archive from
[the credits](assets/CREDITS.md#street-audio) and run
`python3 tools/render_street_audio.py "Rain OGG.zip"` with NumPy, SciPy and
ffmpeg (libvorbis). No synthesis dependencies are needed to play the game.

### City framework

Run `godot --path . scenes/world/atlas_preview.tscn` for the separate district atlas
and base terrain. Click a district to zoom, drag to pan, scroll to zoom, click to
pin, and right-click to clear. **M** toggles the map. This is the shared layer,
not the populated free-roam scene. See the [district integration guide](scenes/world/README.md).

### Pacific Heights

Run `godot --path . scenes/world/districts/golden_gate_marina/bay_walk.tscn`
for a walk along Broadway at golden hour. Append `-- --night` for the evening
lamps. Follow the pergolas past the fountain to the public overlook, or
walk through the estate gates and press **E** near a resident to talk.
The gardens are open; the houses are private. The shared atlas marks the
entrance as **Pacific Heights · Bay Walk**.

### Replay a visual regression

Run these from an imported checkout with a display (or prefix with `xvfb-run -a` on Linux).
Replay launches its own Godot 4.4.1 process at a fixed 60 Hz; it doesn't need the HTTP
server or change your running game. Use a **new** output directory for each run.

```sh
python3 tools/tuning_lab_cli.py replay tools/street_replay.json ../before
# Change a material or lighting implementation, then repeat:
python3 tools/tuning_lab_cli.py replay tools/street_replay.json ../after --baseline ../before
```

The street route looks down at wet asphalt, approaches a sign at eye height, then retraces
the path facing back. Review matching numbered PNGs **in sequence**: do reflections move
across the curb, is lettering readable before and after the approach, do shadows and
color spill stay attached to surfaces? For a controlled A/B, add `--without ssil`,
`--without sdfgi`, `--without ssao` or `--without ssr` to one run. These only disable the
named environment effects, not baked light, custom shaders or planar mirrors.

Copy the JSON to inspect another scene. Set `scene` to its `res://` path, a process RNG
`seed`, fixed `exposure` and vertical `fov` (degrees with the default keep-height camera).
Omit `preset` to keep the scene lighting. The Lab reuses the scene camera for reflections
and supplies a perspective camera or the shared environment if missing. This replays
camera motion, **not** controller inputs, collisions or player-triggered streaming.

- `path`: named world-space `position` and `target` in meters. After the first view,
  `frames` sets ticks to reach the next pose (default 1). `stride` samples every N ticks
  (default 1) plus endpoints. The return pass uses the same samples with yaw turned 180°.
- `probes`: put `position` on a doorway or visibility seam and `direction` along the crossing.
  As in [Afterlight](https://developers.openai.com/blog/building-afterlight-with-astra),
  each pair straddles the boundary by 10 µm total, then repeats facing out. Increase
  `gap_m` if world coordinates round the two positions together. Probes stop simulation
  time, TAA and fog reprojection. Disable any scene-specific grain or wall-clock motion.

Either list can be omitted. Use at most 3,600 ticks including returns and probes.

`manifest.json` records the route, renderer, actual dimensions, effect states, poses,
zero-based ticks, one-based draw numbers and comparison results. Match hardware and
`--resolution` (default `1920x1080`). Missing or mismatched baseline samples fail the run.
Each probe pair and each frame against a baseline must stay within `--max-rmse` (default
2 on 8-bit RGB); larger differences exit nonzero but keep the evidence. Calibrate against
an unchanged run first. A changed image is a review cue, not a verdict on realism.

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
