#!/usr/bin/env python3
import json, struct, os, sys, math
import numpy as np

def load_glb(path):
    with open(path, "rb") as f:
        magic, version, length = struct.unpack("<4sII", f.read(12))
        assert magic == b"glTF", magic
        # chunk 0 JSON
        cl, ct = struct.unpack("<I4s", f.read(8))
        js = f.read(cl)
        while len(js) % 4: 
            # already padded
            pass
        # read padding? chunk length includes padding? glTF spec: chunk data is padded to 4 bytes; chunkLength is data length WITHOUT padding
        # Actually chunkLength is length of chunkData. Padding not counted. Need skip padding to next 4 boundary.
        pos = f.tell()
        if pos % 4:
            f.seek(4 - (pos % 4), 1)
        # chunk 1 BIN
        cl2, ct2 = struct.unpack("<I4s", f.read(8))
        binbuf = f.read(cl2)
        gltf = json.loads(js.decode("utf-8"))
    return gltf, binbuf

def accessor_data(gltf, binbuf, acc_idx):
    acc = gltf["accessors"][acc_idx]
    bv = gltf["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    cnt = acc["count"]
    ctype = acc["componentType"]
    typ = acc["type"]
    # component sizes
    comp_size = {5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}[ctype]
    ncomp = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4,"MAT4":16}[typ]
    stride = bv.get("byteStride", comp_size * ncomp)
    # read
    fmt_char = {5120:"b",5121:"B",5122:"h",5123:"H",5125:"I",5126:"f"}[ctype]
    import struct as s
    out = []
    for i in range(cnt):
        base = off + i * stride
        vals = s.unpack_from("<" + fmt_char * ncomp, binbuf, base)
        out.append(vals if ncomp>1 else vals[0])
    return np.array(out), acc

def bbox_of_glb(path):
    gltf, binbuf = load_glb(path)
    # gather all meshes referenced by nodes (scene)
    nodes = gltf.get("nodes", [])
    meshes = gltf.get("meshes", [])
    # compute per-mesh bbox in local mesh space
    mesh_bboxes = []
    for mi, m in enumerate(meshes):
        mn = [1e9,1e9,1e9]; mx = [-1e9,-1e9,-1e9]
        for prim in m.get("primitives", []):
            acc_idx = prim["attributes"]["POSITION"]
            arr, acc = accessor_data(gltf, binbuf, acc_idx)
            for v in arr:
                for k in range(3):
                    mn[k]=min(mn[k], float(v[k])); mx[k]=max(mx[k], float(v[k]))
        mesh_bboxes.append((mn, mx))
    # overall bbox across all meshes (ignoring transforms) 
    allmn = [1e9,1e9,1e9]; allmx = [-1e9,-1e9,-1e9]
    for mn, mx in mesh_bboxes:
        for k in range(3):
            allmn[k]=min(allmn[k], mn[k]); allmx[k]=max(allmx[k], mx[k])
    size = [allmx[k]-allmn[k] for k in range(3)]
    mats = gltf.get("materials", [])
    texs = gltf.get("textures", [])
    imgs = gltf.get("images", [])
    print("FILE:", path)
    print("  nodes:", len(nodes), "meshes:", len(meshes), "materials:", len(mats), "textures:", len(texs), "images:", len(imgs))
    print("  bbox min:", [round(x,3) for x in allmn], "max:", [round(x,3) for x in allmx])
    print("  size (x,y,z):", [round(x,3) for x in size])
    # materials names
    for i, m in enumerate(mats):
        name = m.get("name","?")
        pbr = m.get("pbrMetallicRoughness", {})
        bc = pbr.get("baseColorFactor")
        tex = pbr.get("baseColorTexture")
        print("   mat", i, name, "color", bc, "tex", tex)
    # check if any textures embedded (images with bufferView)
    for i, im in enumerate(imgs):
        print("   img", i, im.get("name"), "mime", im.get("mimeType"), "bv" , im.get("bufferView"))
    print()

if __name__ == "__main__":
    paths = sys.argv[1:]
    if not paths:
        print("usage: inspect_glb.py <file.glb> ...")
        sys.exit(1)
    for p in paths:
        try:
            bbox_of_glb(p)
        except Exception as e:
            print("ERR", p, repr(e))