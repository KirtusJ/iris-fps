# ![Iris](.github/brand/iris-fps.svg)

A single-player first-person expedition. Carry your momentum across Weir’s broken upper walk, or drop into the channel to recharge before the climb to the crown.

[Download Weir for Windows x64](https://github.com/KirtusJ/iris-fps/releases/tag/playtest-weir-2026-11-30) · [Playtest films and measurements](docs/playtests/README.md) · [Design library](#design-library) · [Iris Online](https://github.com/KirtusJ/iris-online)

## Weir

Start on the southern terrace with a charged placeholder scanner. Find the southern relay by its single pale band, then the northern relay by its two bands. Get a clear view of each relay and press **E** within nine metres. The pulse stops at the first obstruction. The HUD counts how many are awake. Each pulse spends one charge. Blue floor pads refill it, including after a miss. Activate both relays and walk through the northern crown to finish.

The placeholder railgun rests on the blue rack ahead of the starting position. Approach, face the rack and press **F** to take it. It sits low on the right of the first-person view and has unlimited ammunition for playtesting. Left-click sends a pale-blue line from between its twin guides toward the point under your aim. The line ends at the nearest world surface or placeholder or at 45 metres in clear space. Each press fires once, with half a second of recovery. E operates the relay scanner independently.

One enemy placeholder stands on the west overlook. The other patrols across the bright terminal dais behind the eastern crown upright. Both use the slate body and pale rim, with a wider inward edge at distance. The upright cuts off the outline and stops the railgun trace. R returns the patrol to its starting end.

On this feature branch the white rack to your left on the starting terrace holds a second weapon, the placeholder pin gun. Face either rack and press **F**. The last weapon collected becomes active. Once you carry both, press **Q** to switch. Left-click fires once per press. Aim ahead of a crossing target with the pin. Its pale point travels at 24 m/s for up to 36 metres, and the first surface it meets stops it. One pin hit disables the crown emitter. The pin has unlimited test ammunition and a 0.9-second recovery. Switching weapons preserves the recovery and any pin already in flight. **R** clears shots in flight and returns both weapons to their racks.

The lower-channel rack holds one complete field suit. Face it and press **F** to put it on. The first test set has a sealed helmet, a straight plated jacket, covered gloves and boots, and pale bands across dark joints. Look down while running or jumping to see the armored legs follow your stride. The suit has one equipped state and regional hitboxes. **R** returns the complete suit and the railgun to their racks.

The upper walk crosses a gap. A fall leads to a lower channel with a recharge pad and striped recovery stairs. The west overlook is an optional quiet detour. There is no time limit. **R** restarts the expedition. The scanner and stationary relay proxies are provisional.

**Spillway** remains available as the original movement test. Enter `LoadLevel spillway` in the game console to visit it, or `LoadLevel weir` to return.

### Expedition playtest

On this branch, the moving crown placeholder can fire back. Inside 11 metres, watch for **CROWN CHARGING**. Its amber pulse aims at the spot where it first saw you. Move off that line during the 0.85-second charge, break sight behind an upright, or land two railgun hits to disable it. The west overlook placeholder stays passive.

Iris starts with 100 health. The full field suit supplies 40 protection. Each pulse takes up to 25 points, spending protection first. The HUD shows both pools. The suit stays fitted when its protection runs out. Losing the last point of health returns you to the southern terrace and resets the expedition. These encounter settings are provisional. The Windows release linked above predates this branch.

To replay the damage checks, run `python tools/air_scene.py prepare ../weir-contact-test --damage`, then build and launch the scratch project with its own `tools/play.py`. A passing run writes `WEIR_DAMAGE_COMPLETE` to the game log. [Encounter measurements](docs/playtests/Weir-contact-damage.json)

To check the pin in the live scene, prepare a scratch project with `python tools/air_scene.py prepare ../weir-pin-test --pin`. Build and launch it the same way. The fixture checks the racks, weapon switching, patrol crossings, cover, range and reset. A passing run writes `WEIR_PIN_COMPLETE` to the game log.

From the approach to the crown, a shot fired directly at the crossing patrol missed and struck the sill behind it. Shooting ahead on the same bearing hit the patrol after 0.47 seconds of flight. A separate shot into the upright stopped after 3.85 metres. [Packaged playtest measurements](docs/playtests/Weir-pin.json)

To replay the route, run `python tools/air_scene.py prepare ../weir-test --expedition` from this checkout. Build and launch that scratch project with its own `tools/play.py`. The driver sends ordinary input actions and reads the live PhysX capsule and mission state. Look for `WEIR_ROUTE_COMPLETE` in the game log. The first pass spends a charge on a miss, takes the lower stairs, visits the west overlook and reaches the crown. The second pass turns and uses the scanner in flight, lands on the upper walk, then restarts.

## Controls

Walk with WASD, look with the mouse or arrow keys, and jump with Space. R returns you to spawn.

Jump while moving and turn your view. Holding or releasing the takeoff direction carries you along the original line. For a curved jump, release W, press D in the air and sweep the mouse right. Mirror it with A and a left sweep. Release the strafe to coast while aiming anywhere. For a correction toward a fixed heading, press W or S in the air. Hold **Left Shift** to brake and release it to carry the remaining speed.

Walking speed is **5 m/s**. Keep moving along your landing line and tap Space again near touchdown to chain jumps. A well-aligned straight link adds up to **0.4 m/s** until you reach **6.2 m/s**. Air strafing can take you to **7.4 m/s**. A fresh jump press has 120 ms of leeway on either side of touchdown. You can release all directions to carry your speed through a quick landing jump. Waiting on the ground restores ordinary ground control.

To replay the chain, run `python tools/air_scene.py prepare ../hop-test --hops`, build and launch the disposable project, and look for `HOP_SCENE_COMPLETE` in the game log. The route measures five takeoffs in the west channel, then checks braking, wall contact, held Space and standing jumps.

In three single-jump PhysX trials from about one metre before the deck edge, the capsule first touched down 1.33 m inside the receiving ledge. From about 2.5 m before the edge, 4 m/s dropped Iris into the channel, 5 m/s caught the lip, and 6 m/s cleared it by 0.70 m. A quarter-turn of the camera and release of forward followed every takeoff.

## Run from source

Install the O3DE 26.10 prebuilt SDK for Windows x64 or Linux x86-64, register the engine and install its Python dependencies. With Python 3, CMake 3.24 or newer, Ninja and a Vulkan-capable graphics driver available, run the following from this checkout.

```sh
python tools/play.py --engine "/path/to/O3DE"
```

The first run prepares the launcher and processes the assets. Use `--launch-only` for subsequent runs with the same build and assets. Open `Levels/Weir/Weir.prefab` in the O3DE Editor to edit the expedition or `Levels/Spillway/Spillway.prefab` for the movement test.

## Validation

Run `python tools/check_layout.py` to check the scene, colliders and input bindings. Run `lua tools/controller.test` from the project root to check the controller, including steering, braking and reset. The Windows package workflow produces a standalone playtest. Open `O3DE.GameLauncher.exe` from the extracted package to play.

### Repeat the live physics test

Create a separate test project from this checkout, then launch it with the SDK. Use a new directory in the first command.

```sh
python tools/air_scene.py prepare ../momentum-test
python ../momentum-test/tools/play.py --engine "/path/to/O3DE"
```

Keep the game window free of player input while the six jumps run. When `IRIS_MOTION_DONE` appears in the test project's `user/log/Game.log`, close the launcher and check the recorded capsule positions.

```sh
python tools/air_scene.py check ../momentum-test/user/log/Game.log
```

The test sends actions through the engine input bus and samples the PhysX capsule, ground contact and camera direction. It checks a straight jump, a camera turn with forward held, release to coast, steering on a fresh press, airborne braking and movement after landing. The playable build uses the regular controller.

## Playtest archive

The [Weir playtest archive](docs/playtests/README.md) contains the expedition footage, recorded inputs, and timing evidence for the Linked Jumps film.

## Design library

Start with [Iris Game Philosophy](docs/design/Iris%20-%20Game%20Philosophy.pdf) for campaign movement and equipment. The [design library](docs/design) keeps the volumes together so their relative PDF links resolve in a local checkout. The [findings companion](docs/design/Iris%20-%20Findings%20and%20Worked%20Examples.pdf) holds worked examples and playtest measurements. The [complete PDF bundle](docs/design/Iris%20and%20Iris%20Online%20Design%20Library.zip) and the [editable lore document](docs/design/Iris%20Lore%20and%20Continuity.docx) are also available here.
