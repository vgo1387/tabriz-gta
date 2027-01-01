#!/usr/bin/env python3
import json, struct, os, sys, math
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from inspect_glb import load_glb, accessor_data

BASE = "/workspace/chats/74531e11fcbf22df37cefaa2/tabriz-gta"
OUT = BASE + "/preview_real_city.png"

def glb_triangles(path, scale=1.0, offset=(0.0,0.0,0.0), color_override=None):
    gltf, binbuf = load_glb(path)
    meshes = gltf.get("meshes", [])
    mats = gltf.get("materials", [])
    tris = []
    for m in meshes:
        for prim in m.get("primitives", []):
            pos_idx = prim["attributes"]["POSITION"]
            arr, _ = accessor_data(gltf, binbuf, pos_idx)
            # indices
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
            # build triangles
            for k in range(0, len(idxs), 3):
                a = arr[idxs[k]]; b = arr[idxs[k+1]]; c = arr[idxs[k+2]]
                def T(v):
                    return (v[0]*scale + offset[0], v[1]*scale + offset[1], v[2]*scale + offset[2])
                tris.append((T(a), T(b), T(c), col))
    return tris

# scene: ground + 3 buildings
tris = []
# ground plane
for i in range(-5, 6):
    for j in range(-5, 6):
        x0 = i*8.0; z0 = j*8.0
        tris.append(((x0,0,z0),(x0+8,0,z0),(x0,0,z0+8),(0.35,0.5,0.3)))
        tris.append(((x0+8,0,z0),(x0+8,0,z0+8),(x0,0,z0+8),(0.35,0.5,0.3)))

# Vinish brick (metres) at left
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/brick-apartment-building.glb", 1.0, (-30.0, 0, 0))
# Vinish modern at center
tris += glb_triangles(BASE+"/assets/buildings/real/vinish/modern-apartment-building.glb", 1.0, (0.0, 0, 0))
# Mint (scale up) at right
tris += glb_triangles(BASE+"/assets/buildings/real/mint/modern-apartment-building.glb", 10.5, (40.0, 0.967*10.5, 0))

# software render (reuse make_modules render_scene)
import importlib.util
spec = importlib.util.spec_from_file_location("mm", BASE+"/tools/make_modules.py")
mm = importlib.util.module_from_spec(spec)
# avoid running main_export/render_samples on import
src = open(BASE+"/tools/make_modules.py").read()
# exec only up to render_scene definition? Instead exec full but guard main
exec(compile(src, "mm", "exec"), {"__name__": "not_main"})

render_scene = None
# find render_scene in globals
ns = {}
exec(compile(src, "mm", "exec"), ns)
render_scene = ns["render_scene"]
render_scene(tris, OUT, W=1280, H=720, eye=(60, 40, 80), target=(5, 15, 0), fov=55.0)
print("Rendered", OUT)
