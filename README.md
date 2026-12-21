# SF 2084 — Hyperrealistic Sci-Fi / Cyberpunk San Francisco in Godot 4

### Milestone 1: Street photo mode

Run `godot --path .` with Godot 4.4.1. This is a lighting and camera test street:
the EV is parked, not drivable. There is no character or free roam in this scene.

**V** cycles six views. Hold **W/S** to zoom, tap **A/D** for weather,
**Space** for shake, **H** for a clean frame, **F9** for live camera readings,
and **Esc** to reset the view. These controls are specific to the test scene.

For remote tuning, launch a debug build with `godot --path . -- --tuning-lab`.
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
