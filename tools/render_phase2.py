#!/usr/bin/env python3
import json, struct, os, sys, math
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from inspect_glb import load_glb, accessor_data

BASE = "/workspace/chats/74531e11fcbf22df37cefaa2/tabriz-gta"
OUT_DIR = BASE + "/previews"
os.makedirs(OUT_DIR, exist_ok=True)

def glb_triangles(path, scale=1.0, offset=(0.0,0.0,0.0), color_override=None):
    gltf, binbuf = load_glb(path)
    meshes = gltf.get("meshes", [])
    mats = gltf.get("materials", [])
    tris = []
    for m in meshes:
        for prim in m.get("primitives", []):
            pos_idx = prim["attributes"]["POSITION"]
            arr, _ = accessor_data(gltf, binbuf, pos_idx)
            if "indices" in prim:
                iarr, _ = accessor_data(gltf, binbuf, prim["indices"])
                idxs = [int(x) for x in iarr.flatten()]
            else:
                idxs = list(range(len(arr)))
            mat_i = prim.get("material")
            col = (0.7, 0.68, 0.62)
            if color_override is not None:
                col = color_override
            elif mat_i is not None and mat_i < len(mats):
                mdef = mats[mat_i]
                pbr = mdef.get("pbrMetallicRoughness", {})
                bcf = pbr.get("baseColorFactor")
                if bcf:
                    col = tuple(bcf[:3])
            for k in range(0, len(idxs), 3):
                a = arr[idxs[k]]; b = arr[idxs[k+1]]; c = arr[idxs[k+2]]
                def T(v):
                    return (v[0]*scale + offset[0], v[1]*scale + offset[1], v[2]*scale + offset[2])
                tris.append((T(a), T(b), T(c), col))
    return tris

tris = []

# ground plane
for i in range(-20, 21):
    for j in range(-20, 21):
        x0 = i*8.0; z0 = j*8.0
        tris.append(((x0,0,z0),(x0+8,0,z0),(x0,0,z0+8),(0.35,0.5,0.3)))
        tris.append(((x0+8,0,z0),(x0+8,0,z0+8),(x0,0,z0+8),(0.35,0.5,0.3)))

# Vinish buildings
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/brick-apartment-building.glb", 1.0, (-40.0, 0, -20.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/modern-apartment-building.glb", 1.0, (0.0, 0, -10.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/colorful-panel-apartments.glb", 1.0, (30.0, 0, 0.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/garden-apartments.glb", 1.0, (-20.0, 0, 20.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/concrete-tower-block.glb", 1.0, (50.0, 0, -30.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/balcony-apartment-building.glb", 1.0, (-50.0, 0, 10.0))

# Mint buildings (scaled 10.5x)
tris += glb_triangles(BASE+"/assets/buildings/real/mint/modern-apartment-building.glb", 10.5, (60.0, 0.967*10.5, 20.0))
tris += glb_triangles(BASE+"/assets/buildings/real/mint/italian-apartment-building.glb", 10.5, (-60.0, 0.967*10.5, 30.0))
tris += glb_triangles(BASE+"/assets/buildings/real/mint/turkish-apartment-building.glb", 10.5, (70.0, 0.967*10.5, -10.0))
tris += glb_triangles(BASE+"/assets/buildings/real/mint/japanese-apartment-building.glb", 10.5, (-70.0, 0.967*10.5, -20.0))

# Mint cars (scaled to ~4m length, single mesh)
for cx, cz in [(-10, -5), (5, -8), (15, 3), (-25, 12), (35, -15), (-45, 8), (0, 25), (20, -20)]:
    tris += glb_triangles(BASE+"/assets/vehicles/real/mint/supercar.glb", 2.2, (cx, 0.0, cz))
    tris += glb_triangles(BASE+"/assets/vehicles/real/mint/red-sports-car.glb", 2.2, (cx+3, 0.0, cz+2))
    tris += glb_triangles(BASE+"/assets/vehicles/real/mint/black-suv.glb", 2.2, (cx-3, 0.0, cz-2))

# Vinish car (player car)
tris += glb_triangles(BASE+"/assets/vehicles/real/vinish/realistic-cars/executive-sedan.glb", 1.0, (0, 0, 5))

import importlib.util
src = open(BASE+"/tools/make_modules.py").read()
ns = {}
exec(compile(src, "mm", "exec"), ns)
render_scene = ns["render_scene"]

W = 1024; H = 1024

# 1. Street view (driver perspective, low angle)
render_scene(tris, OUT_DIR+"/street_view.png", W=W, H=H,
             eye=(0, 2.5, 0), target=(0, 15, -60), fov=70.0)
print("Rendered street_view.png")

# 2. Aerial view
render_scene(tris, OUT_DIR+"/aerial_view.png", W=W, H=H,
             eye=(0, 200, 0), target=(0, 0, 0), fov=60.0)
print("Rendered aerial_view.png")

# 3. Close-up of buildings
render_scene(tris, OUT_DIR+"/closeup_buildings.png", W=W, H=H,
             eye=(10, 8, 15), target=(0, 10, -10), fov=50.0)
print("Rendered closeup_buildings.png")
print("Done")
