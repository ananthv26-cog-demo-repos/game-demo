# Wet / dry hill replay

This is a **test track**, not a drive through streamed districts. It loads
`scenes/vehicles/hill_drive.tscn` (Jolt driving, #15) with the street assets
in your checkout. Vehicle audio and the wet asphalt shader are required.
Run from the project root with Godot 4.4.1 and Python 3.9+:

```sh
godot --headless --import --path .
python3 tools/downhill_replay.py check /tmp/hill
python3 tools/downhill_replay.py movie /tmp/hill  # display, GPU and ffmpeg
python3 tools/downhill_replay.py live /tmp/hill   # display and GPU, run alone
```

On a T4 without a window manager, prefix each rendered command with
`xvfb-run -a -s '-screen 0 1920x1080x24'`. Check the printed Vulkan device
and resolution. Each command replaces its own output under the given directory.
Use a new directory to retain an earlier run.

## What stays fixed

Seed 2084, 60 Hz Jolt, chase view, dusk sun, fog and exposure. Only rain,
the wet material switch (including runoff and reflection pass), and wheel
wetness change. The underlying road is a straight 11.5% descent. For this
fixture only, a 15 cm high, 14 m long rounded crest at grade-local z=53 m
uses one mesh for both rendering and Jolt contacts. The reflection plane
and rain impact field remain planar; judge registration off the crest.

After one second to settle, the replay drives the actual EV's throttle,
steering and service brake inputs. It doesn't test possession, keyboard input,
traffic or camera switching. There is no pose playback or steering feedback:
the two trajectories and brake-entry speeds may differ.

| Tick (inclusive) | Input |
| --- | --- |
| 0–149 | 80% throttle from rest, over the crest |
| 150–165 | Coast |
| 166–193 | 70% right |
| 194–227 | 70% left |
| 228–269 | Unwind |
| 270–509 | Full brake to rest and hold |

## Reading the evidence

- All modes write paired per-tick CSVs and a summary. Each row records the
  command and the state where Jolt first applies its forces, one physics
  frame after issuing that input. Positive load means the tire
  supports the car; gap is the largest strut clearance. Slip is the largest
  absolute lateral contact velocity, not a friction coefficient. Lateral
  travel includes recovery. Stop distance sums 3D path segments from brake
  onset to the first sample below 0.15 m/s, with a subsequent hold below
  0.2 m/s. The comparison fails on mismatched commands, missing contacts
  (ray misses), no wet spray/audio response, failure to stop or no wet penalty.
- Movie mode uses Godot Movie Maker at 60 fps, not a real-time recording.
  It trims the lead-in, keeps game audio and extracts matched PNGs from
  the source AVI before deleting it. The summary maps replay ticks to
  source frame numbers. Shader clocks and particle pixels may vary.
- Only live mode summarizes frame time. With vsync off, measure wall-clock
  intervals between process frames in ticks [30, 390), not physics delta or
  movie encoding time. The median and nearest-rank p95 include CPU, GPU
  waits, display and telemetry overhead. They are not GPU timer queries.
