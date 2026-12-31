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
- R: reset car

## Graphics levels
- Low: 512 px textures, no SDFGI / SSR / SSAO (best for Intel HD 620).
- High (default): 1024 px textures, all effects.
- Ultra: 2048 px textures from the 4K masters and the 8K sky (needs a strong GPU; slower load).

## HD asset pack
All textures are CC0 from ambientCG and the sky is CC0 from Poly Haven.
`python3 tools/fetch_hd_pack.py dl 1830000000`, `... low`, `... zip out.zip` rebuilds the pack.
The pack is not stored in git (see `.gitignore`).
