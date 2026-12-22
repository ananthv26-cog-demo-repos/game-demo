# Third-person shoreline test

Run `godot --path . scenes/player/bay_test.tscn -- --tuning-lab`. The main photo scene is unchanged.
WASD moves relative to the view. Hold the left mouse button and drag to turn the camera.
Shift sprints or swims faster, Ctrl/C crouches,
Space jumps. V cycles follow, shoulder and wide. Hold B to look back. Esc releases the cursor;
click to recapture in this test scene.

Walk forward down the ramp, swim right to the pier and hold toward its edge while
tapping Space to push up. Swim back up the ramp for a walk-out exit.

```sh
python3 tools/tuning_lab_cli.py tune --json '{"camera":{"preset":"shoulder","pitch":-8,"yaw":25,"distance":3.2,"fov":59,"shake":0.45,"motion_blur":0.25}}'
```

Angles are degrees, distance is meters. Settings are base values before speed and
water adjustments. Setting shake also previews one impulse.

Instance `player.tscn` with its origin at ground level; the host scene owns mouse capture.
Use a layer-7 (bit 64) Area3D in group `swimmable` with its origin on the waterline,
extending down below the swimmer. For possession call `set_controls_enabled(false)`,
hide the player, disable collisions and switch cameras; reverse on exit and call
`set_controls_enabled(true)` to restore the camera. The wardrobe can call
`set_outfit(id)` to change the rig; purchases and permissions belong to that module.

## ARC-12 pulse sidearm

Start Free Roam with `godot --path .`. The ARC-12 starts loaded on your belt.
On foot, click **left mouse** to punch or hold **right mouse** to draw and aim
in first person. While aiming, tap **left mouse** for a single pulse
or hold for sustained fire. **R** recharges the 12-shot cell; stay aimed until it finishes.
An amber X confirms a hit on a resident. Cover stops the pulse. Residents may flee
or report shots to patrols in scenes with a wanted system.

Hits use the resident's height and the shot's offset from the body centerline.
Head hits take a resident down immediately. Torso hits stagger (40 damage),
arm hits break a counterattack (20), and leg hits cause a five-second limp (25).
Blood spray comes from the point of contact; nearby surface marks fade.

Release **right mouse** to return to your previous third-person view and melee controls.
Swimming, climbing, hitching and driving put the sidearm away.

## Climbing

Run `godot --path . --script res://tests/wall_grip_test.gd -- --play` to try the west
loft in isolation. E opens the gear counter at spawn. Buy the Climbing Suit, then
equip it separately. Esc closes the shop. I reopens the wardrobe.

Walk into a vertical wall holding W + Space. Keep Space down to hang, use W/S
to climb or descend and A/D to move sideways. Continue up to pull onto a clear
roof. Release Space or change back to everyday clothes to drop. Only static
layer-1 walls with room for both hands provide grip; no route markers required.

## Gull Express

Outside Breakwater at Crissy Field or on Marina Boulevard at Divisadero, listen for
the orange freighter and press **G** under its glowing rail. **Space** lets go at
any time. Watch for **Drop onto roof**, or stay on for the next building.
You can catch another pass from the roof. No special outfit is needed.
