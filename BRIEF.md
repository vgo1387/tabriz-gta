# Tabriz GTA: brief

The goal is a game like GTA 6, but set in the real city of Tabriz, Iran. Build it from zero in this folder with Godot 4.3.

Owner's words (Persian): «یه بازی شبیه جی تی ای بسازی ولی در تبریز همه جزییات تبریز رو داشته باشه» and «هدف اینه که جی تی ای 6 در تبریز رو بسازیم». He cares about real geography, real streets and full detail. He hated the previous attempt because the ground looked like a flat map sticker, the city was too small, it lagged, the car slid sideways and the first person camera was bad.

## Non negotiable quality rules
- No flat "map texture" as ground. Build real 3D streets, sidewalks, curbs, buildings with height, windows, doors, shops.
- Real layout of Tabriz from OpenStreetMap: streets, alleys, squares, parks, river, roundabouts, named places. City must feel like a real city, not a small diorama.
- Smooth performance: LOD, MultiMesh or chunking, no per-frame allocations. 30 to 60 fps target on a mid PC.
- Car physics: real wheel grip, no sideways sliding when going straight, proper steering and braking.
- Cameras: good third person chase camera and a proper interior cockpit view (dashboard, steering wheel that turns, windshield frame, mirrors).
- Everything Persian UI. Font Vazirmatn can be downloaded (open source).
- Day and night cycle, sun, street lights, shop signs glowing at night.
- On foot: walking, running, enter and exit car.

## Game features to build in order
1. Project skeleton, main scene, ground and road mesh builder, third person camera, driveable car with good physics, on foot mode and enter/exit.
2. OSM data for Tabriz downloaded once and converted to game streets, sidewalks, buildings (real footprints, heights from tags), parks, river.
3. Landmarks modeled in 3D: Arg-e Alishah, Blue Mosque, Tabriz bazaar, Saat tower, El Goli lake and pavilion, Maqbaratoshoara, Qari bridge, Azerbaijan museum, Constitution house, Golestan garden.
4. City life: traffic cars with simple AI, pedestrians, traffic lights, shops with Persian signs, gas station.
5. Police, wanted level, missions, radio stations, mini map, HUD speedometer.
6. Interiors when possible, day night, weather.

## Environment
- Godot: ~/tools/Godot_v4.3-stable_linux.x86_64 (headless works: --headless --path . --quit-after 5).
- Python 3 with pillow, numpy, requests. Node 24. ffmpeg. Blender.
- Work only in this folder /mnt/archil/buffy/work/tabriz_gta.

## First milestone (do this now, keep it under 3 minutes)
1. project.godot for Godot 4.3 (Forward Plus), main.tscn with main.gd.
2. A testable scene: ground, a street mesh, a car you can drive with solid grip, a chase camera, and an on-foot mode with enter and exit (key F).
3. Run the headless check and fix all script errors. Do not export yet. Do not download huge data yet.
4. End by writing PROGRESS.md with what works and what is next.

## Standing goal (Fereydoun)
- Make the game as heavy and detailed as the hardware allows. No artificial size cap. Dense city, many building types, street furniture, traffic, pedestrians, landmarks, HD PBR textures, HDRI sky, detailed cars, rich audio. Target 30 to 40 GB at the end.
