# City Building Progress

## Current state (v2)

Verified with: `~/tools/Godot_v4.3-stable_linux.x86_64 --headless --path . --quit-after 20` -> exit 0, 0 errors, 0 warnings (about 2.5 s).

### 1. Import problem: fixed
Root cause of the `--import` segfault and the "No loader found for resource" errors:
- The repo had hand-written `.import` files with a fake uid (`uid://example1234`) and a committed `.godot/` cache.
  Godot followed the remap to a missing `.ctex` and crashed with SIGSEGV (also on `load()`).
- The 4K texture sets in `assets/hd` had no `.import` files, so `--import` had to decode about 240 MB of 4K JPGs.

Fix (no import step needed any more):
- Deleted the fake `*.import` files, the committed `.godot/` folder and the unused `.blend/.usdc/.mtlx/.tres/NormalDX/Displacement` files.
- Added `.gitignore` (`.godot/`, `build/`, `*.log`).
- `assets/hd/.gdignore` stops Godot from importing the HD assets.
- Textures are now decoded at runtime in `scripts/city.gd` (`FileAccess.get_file_as_bytes` -> `Image.load_jpg_from_buffer` -> `ImageTexture`), so no `.import` or `.godot` cache is required at all.
- Textures are pre-scaled once to 1024x1024 (`assets/hd/1k/*.jpg`, baseline 4:2:0 JPG because Godot 4.3 `jpegd` cannot decode 4:4:4) and the HDRI to 2048x1024 (`assets/hd/sky_2k.hdr`) with ffmpeg. This keeps VRAM low for Intel HD 620. The conversion is documented in `tools/make_hd_assets.sh`.
- `export_presets.cfg` now packs the raw assets (`include_filter="*.json, *.jpg, *.hdr"`).
- `--import` also runs clean now (exit 0, about 8 s, creates no `.import` files).

Notes:
- The previously committed `assets/hd/sky_4k.hdr` was already the right Poly Haven file (same md5 as `kloofendal_48d_partly_cloudy_4k.hdr`). It was replaced by the 2K version.
- Headless-only engine quirk: the dummy renderer prints `Parameter "m" is null` (mesh_get_surface_count) for meshes alive at shutdown. `scripts/main.gd::_exit_tree()` drops mesh references before exit, so headless runs are clean.

### 2. City detail added
- Roads: PBR asphalt (normal + roughness), dashed yellow center line, white edge lines, concrete sidewalks.
- Buildings: 7 wall variants (brick / plaster / concrete / glazed tile in different tones) with PBR textures, dark shop band on the ground floor, glowing shop sign strips, 37,738 real window quads on upper floors, 4 roof tones, and one concave collision mesh (26,752 triangles) so the car cannot drive through buildings.
- Ground: grass plane + invisible drivable floor at y = 0.
- Street props (`scripts/props.gd`, all MultiMesh): 3,968 street lamps (pole + arm + glowing head), 6,488 trees, 1,600 parked cars in 10 paint colours, 320 billboards.
- Traffic (`scripts/traffic.gd`): 90 moving cars that follow the OSM road polylines on the right side of the road.
- Landmarks (`scripts/landmarks.gd`, primitive models + name labels): Saat Tower, Arg-e Alishah, Blue Mosque, Tabriz Bazaar, Maqbaratoshoara, Qari Bridge, Azerbaijan Museum, Constitution House, Jameh Mosque.
  Anchors for Arg, Blue Mosque, Jameh Mosque, Museum and Constitution House come from OSM names in the data. Saat Tower, Bazaar, Maqbaratoshoara and Qari Bridge use approximate coordinates and need a check on screen.
- Graphics: HDRI sky (kloofendal_48d_partly_cloudy) as sky and reflections, ACES tonemap, glow, SSR, SSAO, SDFGI, volumetric fog, 2-split sun shadows.
- Car: visible wheels added; visual meshes moved to a sibling node (`CarVisual`) because a `MeshInstance3D` under `VehicleBody3D` triggers a dummy-renderer error in headless runs.
- Controls: WASD / arrows drive, Space brake, F exit/enter car, C camera (chase / hood / cinematic), F1 graphics high/low, R reset car.

### 3. Still open / next
- Not tested on a real GPU: headless only on this server, so look, shadows, SSR/SDFGI and frame rate on Intel HD 620 are unverified.
- No lighting on the street lamps at night yet (no day/night cycle, lamps are emissive only).
- Buildings are simple prisms: no roofs detail (parapets, AC units), no awnings, no balconies.
- Landmarks are stylized, not accurate models; positions listed above need a visual check.
- OSM data covers central Tabriz only (about 6.5 x 4.9 km); El Goli and the outer ring are not in the map.
- No engine sound yet; car physics still the simple arcade version (no gears, drift or handbrake).
- Windows build (`build/TabrizGTA.exe`) must be re-exported with Godot 4.3 export templates; not done in this round.
