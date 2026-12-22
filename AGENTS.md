# San Francisco game design system

## Engine and scale

- Use Godot **4.4.1-stable**, the **Forward+** renderer, and Godot's built-in **Jolt Physics** backend. Target a 1920×1080 reference viewport with `canvas_items` stretch and `expand` aspect.
- **1 Godot unit = 1 meter**, +Y up, −Z forward. Import and author at physical scale. Use seconds, m/s and kg for gameplay tuning.
- Verify collision masks at scene boundaries. Use the named layers in `project.godot`; leave unused layers unassigned.

| Layer | Name | Use |
| --- | --- | --- |
| 1 | `world` | City geometry and static collision |
| 2 | `player` | Player body |
| 3 | `vehicle` | Player-drivable bodies |
| 4 | `npc_traffic` | NPC traffic |
| 5 | `police_drone` | Patrol drones |
| 6 | `interactable` | Interactable sensing |
| 7 | `mission_trigger` | Mission volumes |

## Input

Use these Input Map action names; do not read raw gameplay keycodes. Movement and driving share keys: consume only the actions for the current player mode.

| Context | Actions and default keys |
| --- | --- |
| On foot | `move_forward` W/↑, `move_back` S/↓, `move_left` A/←, `move_right` D/→, `sprint` Shift, `jump` Space, `crouch` Ctrl/C, `interact` E |
| Vehicle | `enter_exit_vehicle` F, `vehicle_accelerate` W/↑, `vehicle_brake` S/↓, `vehicle_steer_left` A/←, `vehicle_steer_right` D/→, `vehicle_handbrake` Space, `vehicle_boost` Shift |
| Camera | `camera_toggle_mode` V, `camera_look_back` B |
| UI / tools | `toggle_hud` H, `toggle_minimap` M, `toggle_tuning_lab` F9, `pause` Esc |

## Art direction and assets

- Build a hyperrealistic, techno-optimistic cyberpunk San Francisco. Show lush hills, colorful neighborhoods, bay water, and the Golden Gate's International Orange against warm golden-hour sun and luminous coastal fog. Night shifts to futuristic neon, rain, and wet roads without making every district feel bleak or interchangeable.
- Preserve recognizable geography and silhouettes: Russian Hill grades, FiDi towers, the Embarcadero waterfront, and futuristic takes on the Transamerica Pyramid and Salesforce Tower. Use the owner's skyline, future-city, district map, flying-car, and natural-SF images as reference only, not as shippable assets. Keep the game's title, branding, characters, and fiction original.
- Use dark wet asphalt and SSR, volumetric coastal fog, ACES tonemapping and controlled bloom. Let holographic signage and billboards light towers and megastructures without washing out road markings. Use SSAO, SSIL and SDFGI where the shared WorldEnvironment and T4 budget allow.
- Sleek electric/hover cars have headlights visible in fog. Police hover-drones patrol with searchlights. Use the shared holographic UI theme for the HUD and a district map with readable boundaries, names, landmarks, and points of interest.
- The protagonist and everyday residents wear normal SF streetwear by default, not full mecha suits. Keep the protagonist's silhouette and poses readable in ordinary clothes. Design a wardrobe and gear inventory so players can buy and equip specialized tech outfits, such as an optional suit that enables climbing building walls.
- Source CC0 2K–4K PBR textures (wet asphalt, concrete, brushed titanium and carbon fiber) and night HDRIs from Poly Haven or ambientCG. `tools/fetch_cc0_assets.py` reproduces the smaller foundation lookdev set. Keep base color in sRGB and treat normal, roughness and metallic as data maps.
- Import hero models at `assets/models/<category>/<asset_name>.glb`, with categories `vehicles/`, `drones/`, `characters/`, `props/`, or `landmarks/`. Keep reusable and externalized model textures in `assets/textures/<material>/`, panoramas in `assets/hdri/`, and audio in `assets/audio/`. Keep embedded maps inside their source GLB unless sharing or overriding the material. Check scale, axes, UVs, rig, and materials on import.
- Read `MESHY_API_KEY` or `TRIPO_API_KEY` from the environment when generating hero assets; never commit or log them.
- **Hard QA gate after Milestone 1:** no visible untextured primitives or grey boxes. Every rendered surface uses albedo, normal, roughness and metallic PBR maps; use a zero-metalness map for dielectrics. Invisible collision shapes are not rendered surfaces.

Reuse open-source code and assets when they fit. Allowed licenses are MIT, Apache-2.0, BSD, CC0, and CC-BY. Preserve applicable license text, copyright and notices, and CC-BY attribution. Record each copied asset in a feature-owned [`assets/credits/<feature>.md`](assets/credits/) (not the shared index) and each copied addon or code dependency in `addons/LICENSES.md`, with source URL, version or revision where available, license, and required attribution. Do not import material whose license cannot be verified.

## Game feel and inspection

Keep controls responsive, cameras readable and motion grounded in the hill grades. Evaluate boost/impact/landing shake, camera cuts and motion blur, tire grip/drift and suspension weight, character poses and rigs, and lighting/fog against the same reference shots.

Use `TuningLab` and `tools/tuning_lab_cli.py` for inspection. Start the opt-in local HTTP server with `godot --path . -- --tuning-lab`; it is never enabled in release builds. Keep camera, vehicle, character and environment tuning separate. Record scene, camera preset, seed and timeline/frame alongside comparison shots so they can be reproduced on a T4.

Call `python3 tools/tuning_lab_cli.py state` to inspect fields. Apply grouped JSON with `tune --json`, then use `capture <out.png>` from a rendered run. The foundation camera implements camera-motion blur; future vehicle and character modules can subscribe to `TuningLab.tuning_changed` and read the shared state when they spawn.

## Ownership and layout

| Workstream | Owns |
| --- | --- |
| Districts | Each team owns its own district under `scenes/world/districts/`; city geometry, streets and skyline |
| World map and district framework | District registration, world composition, and district-map UI; consume district IDs without editing district scenes |
| Enterable interiors | `scenes/interiors/`; portal transitions, local layout and indoor spawn markers |
| Third-person / Phantom Camera | `scenes/player/`; controller, rig and follow camera |
| Jolt driving and enter/exit | `scenes/vehicles/`; vehicles and possession handoff |
| Props, rain, HUD and minimap | `scenes/props/`, `scenes/ui/`, `themes/`, `shaders/`; coordinate rain/environment integration with city |
| Traffic, wanted and missions | Separate `traffic/`, `wanted/` and `missions/` subfolders under `scripts/core/` |
| NPC conversation and combat | `scripts/npc/`; interactions and character AI |
| Shops and theft | `scripts/economy/`; shopping and theft gameplay |
| Swimming and boats | `scripts/water/`; swimming, buoyancy and boating |
| Foundation and lab | `scenes/test/`, `scripts/autoload/`, `scripts/lab/`, `tests/` and `tools/`; shared project and export settings |

District IDs and roots are stable:

| District | Folder under `scenes/world/districts/` |
| --- | --- |
| Golden Gate / Marina | `golden_gate_marina/` |
| North Beach / Russian Hill | `north_beach_russian_hill/` |
| Downtown / Embarcadero | `downtown_embarcadero/` |
| SoMa / Mission | `soma_mission/` |

Each district exposes one root scene named after its folder, e.g. `golden_gate_marina/golden_gate_marina.tscn`. Keep district geometry and local props inside that scene tree; coordinate shared map boundaries, road seams and world coordinates with the world map owner.

Put each enterable building layout at `scenes/interiors/<interior_id>.tscn`, using a stable ID such as `north_beach_russian_hill_corner_shop`. Put the exterior door's `Area3D` portal on layer 6 (`interactable`) for explicit entry, or layer 7 (`mission_trigger`) for automatic/mission-gated entry; mask the player layer. Pair the portal with interior arrival and exterior return `Marker3D` nodes. Interiors are separate instanced scenes and must not depend on sibling district node paths.

Place scene-specific scripts beside their scenes. Use lower_snake_case names and track Godot `.uid` sidecars. Integrate features via scenes and signals or a small interface; coordinate changes to `project.godot`, shared resources, autoloads, and other owners' scenes.

## Verification

- Run `bash tools/run_tests.sh` to import and run the headless suite. Headless CI should fail on test errors; macOS and Windows export jobs should publish downloadable artifacts.
- Add a standalone `tests/<feature>.gd` extending `SceneTree`, its `.gd.uid`, and a matching `tests/<feature>.headless` containing `default` or `fixed-60` (for `--fixed-fps 60`). For variants, use one line per run with optional space-separated script arguments after `--`, e.g. `fixed-60 -- --impact`. Each line runs in a separate process, in filename then line order. Call `quit(1)` on failure and `quit(0)` on success. Leave helpers and rendered probes unmarked. Do not register features in `tools/run_tests.sh` or `tests/run_tests.gd`.
- Every milestone requires a T4 GPU QA child session: boot the rendered game and exercise controls, driving and camera as soon as present. Record gameplay and screenshots, grade realism and feel against this guide, and fix blocking issues before the next milestone. Headless tests do not verify rendered behavior.
