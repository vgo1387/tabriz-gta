#!/usr/bin/env python3
"""Builds a GLB from the real Audi RS6 OBJ meshes (Real Driving Sim 6.1.1).

Each of the 20 OBJ pieces keeps its own name and material, placed with the
pos/rot/scale from rds_cars.json. Root scale 0.0091 and a -90 deg X rotation
put the car in Godot space (Y up, front = -Z). Wheels come from the procedural
wheel builder (wheelbase 2.92 m, tyre 275/35 R21).

Usage: python3 tools/make_rs6_real_glb.py [out.glb] [paint r,g,b]
"""
import json
import math
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(__file__))
import make_rs6_glb as M

OBJ_DIR = "/tmp/rs6obj/export_cars/Audi_RS6_2020_exterior"
RDS_SCALE = 0.0091

# Children from rds_cars.json ("Audi RS6 2020_exterior"). pos/rot/scale in mesh (cm) space.
CHILDREN = [
    ("Add", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("Body", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("Chassis", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("glass_far", (0.0,-232.1185,56.5224), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("glass_stop", (0.0,241.4213,76.8283), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("high_beam", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("iInt", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("led_blink_bk_left", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("led_blink_bk_right", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("led_blink_fr_left", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("led_blink_fr_right", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("led_reverse_light", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("leds", (0.0037,-232.6998,57.5031), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("low_beam", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("Mirrors", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("pozitii", (0.0,245.8538,76.2775), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    # rear_brake_light skipped: it is a flat full-width red plane that reads as a
    # thick red line sticking out of the rear lights in the preview.

    ("Rearlights", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
    ("Steer", (-43.5419,-53.6456,79.6744), (0.1259,0.0,0.0,0.992), (1.0,1.0,1.0)),
    ("windscreen", (0.0,0.0,0.0), (0.0,0.0,0.0,1.0), (1.0,1.0,1.0)),
]

def mat_for(name):
    l = name.lower()
    if "glass" in l or "windscreen" in l:
        return "Glass"
    if "steer" in l or "iint" in l:
        return "Interior"
    if "chassis" in l:
        return "Trim"
    if "led_blink" in l:
        return "Amber"
    if "led_reverse" in l:
        return "Headlight"
    if "rear" in l and ("light" in l or "brake" in l):
        # Rearlights, rear_brake_light
        if "reverse" in l:
            return "Headlight"
        return "Taillight"
    if "rearlights" in l:
        return "Taillight"
    if ("led" in l or "low_beam" in l or "high_beam" in l or "pozitii" in l):
        return "Headlight"
    return "Paint"

def parse_obj(path):
    verts = []
    norms = []
    # faces: list of (vi_list, ni_list)
    faces = []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("v "):
                p = line.split()
                verts.append((float(p[1]), float(p[2]), float(p[3])))
            elif line.startswith("vn "):
                p = line.split()
                norms.append((float(p[1]), float(p[2]), float(p[3])))
            elif line.startswith("f "):
                toks = line.split()[1:]
                vi = []
                ni = []
                for t in toks:
                    parts = t.split("/")
                    idx_v = int(parts[0])
                    if len(parts) >= 3 and parts[2] != "":
                        idx_n = int(parts[2])
                    elif len(parts) == 2 and parts[1] != "":
                        idx_n = int(parts[1])
                    else:
                        idx_n = idx_v
                    vi.append(idx_v)
                    ni.append(idx_n)
                faces.append((vi, ni))
    # Build unique vertex list keyed by (vi, ni)
    key_to_i = {}
    out_verts = []
    out_norms = []
    out_faces = []  # list of triangle index triples
    for (vi_list, ni_list) in faces:
        # triangulate fan
        for k in range(1, len(vi_list) - 1):
            tri_vi = [vi_list[0], vi_list[k], vi_list[k+1]]
            tri_ni = [ni_list[0], ni_list[k], ni_list[k+1]]
            tri_idx = []
            for v, n in zip(tri_vi, tri_ni):
                key = (v, n)
                if key not in key_to_i:
                    key_to_i[key] = len(out_verts)
                    # OBJ 1-based, negative not handled
                    vv = verts[v-1 if v > 0 else len(verts)+v]
                    if n != 0:
                        nn = norms[n-1 if n > 0 else len(norms)+n]
                    else:
                        nn = (0.0, 0.0, 0.0)
                    out_verts.append(vv)
                    out_norms.append(nn)
                tri_idx.append(key_to_i[key])
            out_faces.append(tuple(tri_idx))
    # If normals missing/zero, compute flat normals
    # Check if any normal is zero
    has_zero = any((abs(n[0]) + abs(n[1]) + abs(n[2]) < 1e-12) for n in out_norms)
    if has_zero or len(norms) == 0:
        # recompute per-vertex normals by accumulating face normals
        acc = [(0.0,0.0,0.0) for _ in out_verts]
        for (a,b,c) in out_faces:
            pa, pb, pc = out_verts[a], out_verts[b], out_verts[c]
            e1 = (pb[0]-pa[0], pb[1]-pa[1], pb[2]-pa[2])
            e2 = (pc[0]-pa[0], pc[1]-pa[1], pc[2]-pa[2])
            fn = (e1[1]*e2[2]-e1[2]*e2[1], e1[2]*e2[0]-e1[0]*e2[2], e1[0]*e2[1]-e1[1]*e2[0])
            for idx in (a,b,c):
                acc[idx] = (acc[idx][0]+fn[0], acc[idx][1]+fn[1], acc[idx][2]+fn[2])
        new_norms = []
        for n in acc:
            l = math.sqrt(n[0]*n[0]+n[1]*n[1]+n[2]*n[2])
            if l < 1e-12:
                new_norms.append((0.0,1.0,0.0))
            else:
                new_norms.append((n[0]/l, n[1]/l, n[2]/l))
        out_norms = new_norms
    # flatten indices
    idx_flat = []
    for tri in out_faces:
        idx_flat.extend(tri)
    return out_verts, out_norms, idx_flat

print("PARSER OK")

def add_view(buf, buffer_views, data, target):
    while len(buf) % 4 != 0:
        buf.append(0)
    off = len(buf)
    buf.extend(data)
    buffer_views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": target})
    return len(buffer_views) - 1

def add_accessor(buf, buffer_views, accessors, values, comp_type, typ, count, with_bounds=False):
    ncomp = {"SCALAR": 1, "VEC3": 3}[typ]
    fmt = {5126: "f", 5125: "I"}[comp_type]
    data = b"".join(struct.pack("<" + fmt * ncomp, *v) if ncomp > 1 else struct.pack("<" + fmt, v)
                    for v in values)
    bv = add_view(buf, buffer_views, data, 34962 if typ == "VEC3" else 34963)
    acc = {"bufferView": bv, "componentType": comp_type, "count": count, "type": typ}
    if with_bounds:
        mn = [min(v[i] for v in values) for i in range(ncomp)]
        mx = [max(v[i] for v in values) for i in range(ncomp)]
        acc["min"] = mn
        acc["max"] = mx
    accessors.append(acc)
    return len(accessors) - 1

def mat_id(materials, mat_index, name):
    if name not in mat_index:
        m = M.MATS[name]
        g = {"name": name, "pbrMetallicRoughness": {
            "baseColorFactor": list(m["color"]),
            "metallicFactor": m.get("metallic", 0.0),
            "roughnessFactor": m.get("roughness", 0.5)}}
        if "emissive" in m:
            g["emissiveFactor"] = list(m["emissive"])
        if m["color"][3] < 0.999:
            g["alphaMode"] = "BLEND"
        mat_index[name] = len(materials)
        materials.append(g)
    return mat_index[name]

def add_mesh(buf, buffer_views, accessors, materials, mat_index, primitives):
    # primitives: list of (mat_name, verts, norms, idxs)
    prims = []
    for (mat_name, verts, norms, idxs) in primitives:
        if not idxs:
            continue
        a_p = add_accessor(buf, buffer_views, accessors, verts, 5126, "VEC3", len(verts), with_bounds=True)
        a_n = add_accessor(buf, buffer_views, accessors, norms, 5126, "VEC3", len(norms))
        a_i = add_accessor(buf, buffer_views, accessors, idxs, 5125, "SCALAR", len(idxs))
        prims.append({"attributes": {"POSITION": a_p, "NORMAL": a_n}, "indices": a_i,
                      "material": mat_id(materials, mat_index, mat_name)})
    return {"primitives": prims}

def build_part_meshes(obj_dir):
    meshes = []  # list of (name, mesh_dict, transform)
    part_mesh_indices = []
    # We'll fill mesh index after creating gltf meshes list; do two-pass.
    return meshes

def part_to_prims(part):
    prims = []
    for mat_name in sorted(part.pos.keys()):
        P = part.pos[mat_name]
        N = part.nrm[mat_name]
        I = part.idx[mat_name]
        if not I:
            continue
        prims.append((mat_name, P, N, I))
    return prims

def export_glb(out_path, paint=None):
    if paint is not None:
        M.MATS["Paint"]["color"] = (paint[0], paint[1], paint[2], 1.0)

    buf = bytearray()
    buffer_views = []
    accessors = []
    materials = []
    mat_index = {}
    meshes = []   # gltf mesh dicts
    nodes = []    # gltf node dicts

    # Root node placeholder (index 0)
    nodes.append({"name": "RS6Real", "children": []})

    child_node_indices = []

    # OBJ parts
    for (name, pos, rot, scale) in CHILDREN:
        path = os.path.join(OBJ_DIR, name + ".obj")
        if not os.path.exists(path):
            print("MISSING", path)
            continue
        verts, norms, idxs = parse_obj(path)
        mname = mat_for(name)
        mesh = add_mesh(buf, buffer_views, accessors, materials, mat_index,
                        [(mname, verts, norms, idxs)])
        mi = len(meshes)
        meshes.append(mesh)
        ni = len(nodes)
        # Bake root transform (rot -90 X, scale RDS_SCALE) into the node.
        x, y, z = [float(v) for v in pos]
        nx, ny, nz = x * RDS_SCALE, z * RDS_SCALE, -y * RDS_SCALE
        # rotation: root quat [-0.7071,0,0,0.7071] * child quat
        import math
        # convert child rot (xyzw) to baked: q_root * q_child
        qx, qy, qz, qw = [float(v) for v in rot]
        # q_root = (-0.7071, 0, 0, 0.7071)
        rx, ry, rz, rw = -0.70710678, 0.0, 0.0, 0.70710678
        bx = rw*qx + rx*qw + ry*qz - rz*qy
        by = rw*qy - rx*qz + ry*qw + rz*qx
        bz = rw*qz + rx*qy - ry*qx + rz*qw
        bw = rw*qw - rx*qx - ry*qy - rz*qz
        node = {"name": name, "mesh": mi,
                "translation": [nx, ny, nz],
                "rotation": [bx, by, bz, bw],
                "scale": [float(v)*RDS_SCALE for v in scale]}
        nodes.append(node)
        child_node_indices.append(ni)

    # Wheel
    wheel_part = M.build_wheel()
    wheel_prims = part_to_prims(wheel_part)
    wheel_mesh = add_mesh(buf, buffer_views, accessors, materials, mat_index, wheel_prims)
    wheel_mi = len(meshes)
    meshes.append(wheel_mesh)

    # Wheel transforms (in cm pre-transform)
    WHEEL_X = 0.83 / RDS_SCALE
    AXLE_FRONT = 1.46 / RDS_SCALE
    AXLE_REAR = -1.46 / RDS_SCALE  # note: game Z +1.46 -> cm Y -1.46/RDS? recompute below
    # Recompute carefully: game front Z=-1.46 => cm Y = +1.46/RDS. game rear Z=+1.46 => cm Y = -1.46/RDS.
    FRONT_Y = 1.46 / RDS_SCALE
    REAR_Y = -1.46 / RDS_SCALE
    WHEEL_Z = 0.355 / RDS_SCALE
    wheel_defs = [
        ("Wheel_FL", (-WHEEL_X, FRONT_Y, WHEEL_Z), [0.0, 1.0, 0.0, 0.0]),
        ("Wheel_FR", (WHEEL_X, FRONT_Y, WHEEL_Z), [0.0, 0.0, 0.0, 1.0]),
        ("Wheel_RL", (-WHEEL_X, REAR_Y, WHEEL_Z), [0.0, 1.0, 0.0, 0.0]),
        ("Wheel_RR", (WHEEL_X, REAR_Y, WHEEL_Z), [0.0, 0.0, 0.0, 1.0]),
    ]
    inv = 1.0 / RDS_SCALE
    for (wn, pos, rot) in wheel_defs:
        ni = len(nodes)
        x, y, z = [float(v) for v in pos]
        nx, ny, nz = x * RDS_SCALE, z * RDS_SCALE, -y * RDS_SCALE
        qx, qy, qz, qw = [float(v) for v in rot]
        rx, ry, rz, rw = -0.70710678, 0.0, 0.0, 0.70710678
        bx = rw*qx + rx*qw + ry*qz - rz*qy
        by = rw*qy - rx*qz + ry*qw + rz*qx
        bz = rw*qz + rx*qy - ry*qx + rz*qw
        bw = rw*qw - rx*qx - ry*qy - rz*qz
        node = {"name": wn, "mesh": wheel_mi,
                "translation": [nx, ny, nz],
                "rotation": [bx, by, bz, bw],
                "scale": [1.0, 1.0, 1.0]}
        nodes.append(node)
        child_node_indices.append(ni)

    nodes[0]["children"] = child_node_indices

    while len(buf) % 4 != 0:
        buf.append(0)
    gltf = {
        "asset": {"version": "2.0", "generator": "tabriz-gta make_rs6_real_glb.py (real RDS OBJ meshes)"},
        "scene": 0,
        "scenes": [{"name": "RS6Real", "nodes": [0]}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(buf)}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(js) % 4 != 0:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(buf)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<I4s", len(js), b"JSON"))
        f.write(js)
        f.write(struct.pack("<I4s", len(buf), b"BIN\x00"))
        f.write(bytes(buf))

    tris = 0
    for m in meshes:
        for prim in m["primitives"]:
            # count from accessors? skip; estimate from idx accessor count/3
            pass
    print("Wrote %s: %d bytes, parts: %d, materials: %d"
          % (out_path, total, len(CHILDREN), len(materials)))

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "car_model/rs6_real.glb"
    paint = None
    if len(sys.argv) > 2:
        p = [float(x) for x in sys.argv[2].split(",")]
        paint = (p[0], p[1], p[2])
    d = os.path.dirname(out)
    if d and not os.path.isdir(d):
        os.makedirs(d)
    export_glb(out, paint)
