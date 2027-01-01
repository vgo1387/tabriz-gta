# TORCS 1.3.11 car data pack (downloaded and extracted on the BUFFY server)

Source: official TORCS 1.3.11 all-in-one (open source, GPL) from SourceForge.
Extracted folder: `/mnt/archil/buffy/work/drivesim/torcs-1.3.11/data/cars` (26 MB).
Summary file: `/mnt/archil/buffy/work/drivesim/cars_extracted.json` (42 cars).
This file: the same folder next to the JSON, plus one full example XML (kc-gt40.xml).

## What is inside

`data/cars/models/<model>/` has for each of the 42 cars:

- `<model>.xml` — the full car definition. Every number the game uses to place parts and to drive the car.
- `*.ac` — 3D models in AC3D text format (LOD0 and lower LODs, wheels, parts). 147 `.ac` files in total.
- `*.rgb` — textures (body paint, wheels, gauges, shadow), 158 files.
- `*.acc` — compiled model cache (can ignore).

Categories are in `data/cars/categories/*.xml` (Historic, Track-RWD-GrA/B/C, Track-4WD-GrA/B, Track-FWD-GrA/B, Offroad-4WD/RWD-GrA, stock1, stock2, trb1, trb3, ow1, free).

## How to read the data for building realistic cars

Coordinate system of TORCS XML: **x = forward (length, +x is the nose)**, **y = left (lateral, +y is the left side)**, **z = up (height)**, origin near the centre of the car. Units are metres unless a unit is written.

1. **Overall size**: `<section name="Car">` gives `body length`, `body width`, `body height`, `mass` (kg), `GC height` (centre of gravity), `front-rear weight repartition` (e.g. 0.42 = 42% front), `mass repartition coefficient`, `fuel tank`.
2. **Wheel placement**: wheel centre = (axle xpos, wheel ypos, z).
   - `<section name="Front Axle">` gives `xpos` (front wheel centre x) and `roll center height`.
   - `<section name="Rear Axle">` gives `xpos` (rear wheel centre x).
   - `Front Left Wheel` / `Front Right Wheel` / `Rear Left Wheel` / `Rear Right Wheel` each give `ypos` (lateral centre of that wheel), `rim diameter` (inch), `tire width` (mm), `tire height-width ratio` (%).
   - Tire outer diameter (mm) = rim diameter * 25.4 + 2 * tire width * ratio / 100. Tire outer radius = half of that. Wheel centre height z = ride height (mm) + tire radius.
   - Each wheel also has `inertia`, `ride height` (mm), `toe` (deg), `camber` (deg), `caster` (deg), `stiffness`, `mu`, `dynamic friction`.
   - Example kc-gt40: front axle xpos 1.04, rear axle xpos -1.32, wheel ypos 0.71 / -0.71, rim 15 in, tire 250/55 front, 320/43 rear. So front tire diameter = 15*25.4 + 2*250*0.55 = 656 mm, radius 0.328 m.
3. **Lights and driver**: `<section name="Graphic Objects">` → `Light` sections, each with `type` (head, rear, brake, etc.), `xpos`, `ypos`, `zpos`, `size`. `<section name="Driver">` and `Bonnet` give `xpos`, `ypos`, `zpos` of seats and camera. `graphics` gives which `.acc` LOD is used per distance range.
4. **Wings**: `Front Wing` and `Rear Wing` give `area`, `angle`, `xpos`, `zpos`.
5. **Engine**: `<section name="Engine">`: `revs limiter`, `revs maxi`, `tickover`, `inertia`, and `data points` is the torque curve (rpm -> N.m). This is the engine feel.
6. **Gearbox**: `<section name="Gearbox">` → `gears` sections `r`, `1`..`n` each with `ratio`.
7. **Drivetrain / Steer / Brake System / Anti-Roll Bar / Suspension**: full physics parameters (differential ratio, steering lock, brake balance, springs, dampers).
8. **3D models (.ac)**: AC3D text. In `cars_extracted.json` each model lists its `.ac` files with byte size, vertex count, face count and the first object names inside. Blender imports `.ac` files directly (File > Import > AC3D), so a model can be converted to `.gltf`/`.glb` and its mesh parts (body, wheels, interior) reused. Textures are `.rgb` SGI images, Blender can read them. Wheel meshes are separate in most models and can be placed at the computed wheel centres.

## Suggested use in Tabriz GTA

- Use the XML numbers (dimensions, wheel positions, tire sizes, light positions, driver seat, CG height, weight distribution, torque curve, gear ratios) as the layout table for each new car in the game.
- Build each car from parts (body shell, cabin/glass, 4 wheels, lights, bumpers, mirrors, spoiler, exhaust) placed exactly at these coordinates instead of guessing.
- Use the `.ac` meshes as geometry reference or convert them to glTF for higher detail shapes.
- Use real car names in the XML `title` (e.g. Gt40, Cobra 427, Peugeot 406, Subaru Impreza WRC, Acura NSX).
- License note: TORCS data is GPL; do not copy the files into a closed build without keeping the license in mind; using the numbers as reference is fine.
