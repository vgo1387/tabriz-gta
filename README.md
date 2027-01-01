# Tabriz GTA
A GTA-style driving game set in real central Tabriz, built with Godot 4.3.

## Run
1. Install Godot 4.3 (standard build, Forward+).
2. Get the HD asset pack: download `TabrizGTA_HD_Assets_v2.zip` from the Releases page (about 2.0 GB) and unzip it in the project root. It creates `assets/hd/`.
3. Open the project with Godot and press Play, or run:
   `godot --path .`

The project does not need the Godot import step. Textures and the HDRI sky are decoded at runtime from `assets/hd`.

## Controls
- W A S D / arrows: drive
- Space: brake
- F: get out / get in
- C: camera (chase / hood / cinematic)
- F1: graphics High / Low / Ultra
- F2: cars GLB / box (default is box; F2 turns the GLB car look on and off)
- R: reset car

## Graphics levels
- Low: 512 px textures, no SDFGI / SSR / SSAO (best for Intel HD 620).
- High (default): 1024 px textures, all effects.
- Ultra: 2048 px textures from the 4K masters and the 8K sky (needs a strong GPU; slower load).

## Addons (all free and open source)
- `addons/godot-jolt` (v0.14.0): Jolt Physics for Godot 4.3. The project uses it as the 3D physics engine (`physics/3d/physics_engine="Jolt Physics"` in `project.godot`).
- `addons/terrain_3d` (v0.9.3a-beta): Terrain3D for mountains and ground. The addon is installed and loads in Godot 4.3. It needs a real graphics card, so it is not used in the headless test yet.
- `addons/effekseer` (1.70e.6): Effekseer particle effects. The addon is installed and loads in Godot 4.3. Effects still need `.efk` files made in the Effekseer editor.
- FastNoiseLite is built into Godot 4.3 (class `FastNoiseLite`). No addon is needed.
- `tools/gltfpack` (meshoptimizer 1.3) is a build-time tool, not an addon. It shrinks GLB files; see the car section.

Open the project in the Godot editor one time after cloning. This registers the addons (`.godot/extension_list.cfg`).

## Car model
`tools/make_car_glb.py` builds a sedan in code and writes a GLB file (body, glass, lights, wheels, 10 materials). `tools/render_car_preview.py` renders preview PNGs without any extra library. `tools/test_car_gltf.gd` loads a GLB at runtime with `GLTFDocument`. gltfpack shrinks the file: `gltfpack -i in.glb -o out.glb -noq -kn` (119 KB -> 60 KB).

The game uses `assets/cars/tabriz_car.glb` (the packed GLB) for the player car, traffic and parked cars. It is loaded at runtime by `scripts/car_model.gd`. Press F2 to switch all cars back to the old box look (`CarModel.USE_GLB = false` in `scripts/car_model.gd` also makes the box look the default).

## Look and effects
- Sun: low golden light (about 16 degrees), gradient sky (deep blue top, warm horizon), thin warm fog and volumetric fog. The image is darker and warmer than the old HDRI sky look.
- Bushes: 9,000 low bushes in clumps on both sides of the roads (`scripts/props.gd`).
- Shop fronts: lit display windows, dark piers, sign boards with the real sign sheets from the HD pack (`Sign027A`, `Sign028A`, `Sign032A`) plus plain colour signs (`scripts/city.gd`).
- Tyre marks: `scripts/skid_marks.gd` stamps dark strips under the rear wheels when the car brakes hard or slides. Old strips fade out. `surface = "asphalt"` (default) or `"sand"` (lighter brown).

## HD asset pack
All textures are CC0 from ambientCG and the sky is CC0 from Poly Haven.
`python3 tools/fetch_hd_pack.py dl 1830000000`, `... low`, `... zip out.zip` rebuilds the pack.
The pack is not stored in git (see `.gitignore`).
