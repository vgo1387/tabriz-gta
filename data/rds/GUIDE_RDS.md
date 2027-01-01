# Real Driving Sim 6.1.1 — extracted car data (downloaded and extracted on the BUFFY server)

Source: Real Driving Sim 6.1.1 APK (Farsroid link), 619 MB, Unity game. APK unpacked; game data is `assets/bin/Data/data.unity3d` (566 MB Unity AssetBundle).
Extracted on server: `/mnt/archil/buffy/work/rds/`.
- `rds_cars.json` (565 KB): hierarchy of 136 real car model roots (Audi, BMW, Ferrari, Lamborghini, Dodge, Jeep, Lexus, and more) with local position, rotation, scale, mesh name and mesh bounding box for every part.
- `audi_rs6_obj.zip`: 21 OBJ mesh parts of the Audi RS6 2020 exterior exported from the game (Body, Chassis, glass_far, glass_stop, low_beam, high_beam, leds, led_blink*, Mirrors, Steer, windscreen, etc.).
- `wheels.json`: wheel nodes (`wheel_fl`, `wheel_fr`, `wheel_rl`, `wheel_rr`) positions and scales found across the game (3055 entries).
- `rds.apk`: the original APK (619 MB), kept on the server; `ext/` is the unpacked Data folder.

## How the game stores cars (important)

Every car is a prefab built from separate parts, not one mesh. A car root like `Audi RS6 2020_exterior` has children such as:
- `Body` — the shell
- `Chassis` — underbody
- `windscreen`, `glass_stop`, `glass_far` — glass pieces
- `low_beam`, `high_beam`, `Rearlights`, `led_blink_fr_left/right`, `led_blink_bk_left/right`, `led_reverse_light`, `leds`, `pozitii`, `rear_brake_light` — light parts
- `Mirrors` — side mirrors
- `Steer` — steering wheel
- `Add` — extra details
Children can have their own children (up to 6 levels in the JSON). Each node has:
- `pos`: local position [x, y, z] in the parent space
- `rot`: local rotation quaternion [x, y, z, w]
- `scale`: local scale [x, y, z]
- `mesh`: mesh name
- `bbox_center`, `bbox_extent`: mesh bounding box (center and half-size) in mesh space

Root transforms use a model scale of about 0.0091 (the mesh vertices are in centimetre-like units; e.g. RS6 Body vertices go from -250 to +245 along one axis, so about 4.95 m long after 0.0091 scale). Multiply local positions by the root scale to get metres.

Coordinate convention in these Unity models: max length is along local Y (front around +240, rear around -250 in mesh units), width around local X (about -34..+34 for the body, wheels at about +-0.8 m), height along local Z. Convert to the game's Y-up with your own axis swap (Unity Y-up: length = Z after conversion).

Lights parts: low_beam and high_beam are the headlights, Rearlights/led_blink_bk*/pozitii/rear_brake_light are tail lights, led_blink_fr_* are front indicators, led_reverse_light is the reverse light. The positions of the light GOs tell you where each light sits.

Wheels are separate nodes: `wheel_fl`, `wheel_fr`, `wheel_rl`, `wheel_rr` (front left/right, rear left/right) with position and scale; left wheels often have negative scale on one axis. Example Range Rover Evoque Coupe 2012: rear wheels at x +-0.8312, y -0.4301, z -1.4086.

## What we exported

- All 136 car part trees with transforms and bounding boxes: `rds_cars.json`.
- One complete exterior car as OBJ parts: Audi RS6 2020 (21 files in `audi_rs6_obj.zip`). Vertices are in mesh units; scale by 0.0091 and swap axes to metres.

More models can be exported from `data.unity3d` with UnityPy (already installed): load the bundle, read Mesh objects and call `mesh.export()` for OBJ. Textures (1243 Texture2D) and materials (1691) are in the same bundle too.
The game also has 78 WheelColliders (physics wheel settings for cars), 153k GameObjects (city, buildings, signs, traffic lights, props) and 6126 meshes.

## Suggestions for Tabriz GTA

- Use the RS6 layout as the template: build a car body from parts (Body, glass, 4 wheels, lights, mirrors, steering wheel) and place each part using the `pos`/`rot`/`scale` from the JSON instead of guessing.
- Read the light positions from the JSON so headlights and tail lights sit on the actual corners of the car.
- If the model details look good enough, export more real cars from the bundle to OBJ and convert to GLB with gltfpack, then texture with the game's own textures (Texture2D objects).
- License note: Real Driving Sim is a commercial game. Use its data only as a measurement/layout reference; do not copy its assets into a released build.
