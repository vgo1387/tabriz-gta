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

# scene: ground + buildings
tris = []
for i in range(-6, 7):
    for j in range(-6, 7):
        x0 = i*8.0; z0 = j*8.0
        tris.append(((x0,0,z0),(x0+8,0,z0),(x0,0,z0+8),(0.35,0.5,0.3)))
        tris.append(((x0+8,0,z0),(x0+8,0,z0+8),(x0,0,z0+8),(0.35,0.5,0.3)))

tris += glb_triangles(BASE+"/assets/buildings/real/vinish/brick-apartment-building.glb", 1.0, (-30.0, 0, -20.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/modern-apartment-building.glb", 1.0, (0.0, 0, -10.0))
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/colorful-panel-apartments.glb", 1.0, (30.0, 0, 0.0))
tris += glb_triangles(BASE+"/assets/buildings/real/mint/modern-apartment-building.glb", 10.5, (60.0, 0.967*10.5, 20.0))
tris += glb_triangles(BASE+"/assets/buildings/real/mint/modern-apartment-building.glb", 10.5, (-60.0, 0.967*10.5, 30.0))

import importlib.util
src = open(BASE+"/tools/make_modules.py").read()
ns = {}
exec(compile(src, "mm", "exec"), ns)
render_scene = ns["render_scene"]

# 1. Street view (driver perspective, low angle)
render_scene(tris, OUT_DIR+"/street_view.jpg" if False else OUT_DIR+"/street_view.png",
             W=1280, H=720, eye=(0, 2.5, 0), target=(0, 15, -60), fov=70.0)
print("Rendered street_view")

# 2. Aerial view
render_scene(tris, OUT_DIR+"/aerial_view.png", W=1280, H=720,
             eye=(0, 200, 0), target=(0, 0, 0), fov=60.0)
print("Rendered aerial_view")

# 3. Close-up of buildings
render_scene(tris, OUT_DIR+"/closeup_buildings.png", W=1280, H=720,
             eye=(10, 8, 15), target=(0, 10, -10), fov=50.0)
print("Rendered closeup_buildings")
print("Done")
