#!/usr/bin/env python3
"""Tiny software renderer for a .glb file. No external libraries.

Usage: python3 tools/render_car_preview.py car_model/tabriz_car.glb car_model
Writes preview_front34.png, preview_side.png, preview_rear34.png, preview_top34.png
"""
import json
import math
import os
import struct
import sys
import zlib

def v_add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def v_sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def v_mul(a, s): return (a[0] * s, a[1] * s, a[2] * s)
def v_dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def v_cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def v_norm(a):
    l = math.sqrt(v_dot(a, a))
    return (0.0, 0.0, 0.0) if l < 1e-12 else (a[0] / l, a[1] / l, a[2] / l)

def write_png(path, w, h, rgb):
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    raw = bytearray()
    stride = w * 3
    for y in range(h):
        raw.append(0)
        raw.extend(rgb[y * stride:(y + 1) * stride])
    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

def load_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF", "not a GLB file"
    off = 12
    jlen = struct.unpack_from("<I", data, off)[0]
    off += 8
    js = json.loads(data[off:off + jlen].decode("utf-8"))
    off += jlen
    blen = struct.unpack_from("<I", data, off)[0]
    off += 8
    return js, data[off:off + blen]

def read_accessor(js, bin_data, idx):
    acc = js["accessors"][idx]
    bv = js["bufferViews"][acc["bufferView"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    count = acc["count"]
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    fmt = {5126: "f", 5123: "H", 5125: "I", 5121: "B"}[acc["componentType"]]
    size = struct.calcsize(fmt) * ncomp
    stride = bv.get("byteStride", size) or size
    out = []
    for i in range(count):
        vals = struct.unpack_from("<" + fmt * ncomp, bin_data, off + i * stride)
        out.append(vals if ncomp > 1 else vals[0])
    return out

def quat_matrix(q):
    x, y, z, w = q
    return [
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ]

def mat_mul(A, B):
    return [[sum(A[i][k] * B[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

def mat_vec(R, v):
    return (R[0][0] * v[0] + R[0][1] * v[1] + R[0][2] * v[2],
            R[1][0] * v[0] + R[1][1] * v[1] + R[1][2] * v[2],
            R[2][0] * v[0] + R[2][1] * v[1] + R[2][2] * v[2])

def collect_triangles(path):
    js, bin_data = load_glb(path)
    mats = []
    for m in js.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        cf = pbr.get("baseColorFactor", [0.8, 0.8, 0.8, 1.0])
        c = cf[:3]
        alpha = cf[3] if len(cf) > 3 and m.get("alphaMode") == "BLEND" else 1.0
        e = m.get("emissiveFactor", [0.0, 0.0, 0.0])
        mats.append((c, e, alpha))
    tris = []

    def visit(ni, M, R, t):
        node = js["nodes"][ni]
        Rn = quat_matrix(node.get("rotation", [0, 0, 0, 1]))
        Tn = tuple(node.get("translation", [0, 0, 0]))
        Sn = tuple(node.get("scale", [1.0, 1.0, 1.0]))
        # linear part including scale
        Mn_node = [[Rn[i][j] * Sn[j] for j in range(3)] for i in range(3)]
        Mn = mat_mul(M, Mn_node)
        Rn_cum = mat_mul(R, Rn)
        tn = v_add(t, mat_vec(M, Tn))
        if "mesh" in node:
            for prim in js["meshes"][node["mesh"]]["primitives"]:
                P = read_accessor(js, bin_data, prim["attributes"]["POSITION"])
                N = read_accessor(js, bin_data, prim["attributes"]["NORMAL"])
                I = read_accessor(js, bin_data, prim["indices"])
                if "material" in prim:
                    col, emi, alpha = mats[prim["material"]]
                else:
                    col, emi, alpha = (0.8, 0.8, 0.8), (0, 0, 0), 1.0
                WP = [v_add(mat_vec(Mn, p), tn) for p in P]
                WN = [v_norm(mat_vec(Rn_cum, n)) for n in N]
                for k in range(0, len(I) - 2, 3):
                    a, b, c = I[k], I[k + 1], I[k + 2]
                    tris.append((WP[a], WP[b], WP[c], WN[a], WN[b], WN[c], col, emi, alpha))
        for ch in node.get("children", []):
            visit(ch, Mn, Rn_cum, tn)

    I3 = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]
    for root in js["scenes"][js.get("scene", 0)]["nodes"]:
        visit(root, I3, I3, (0.0, 0.0, 0.0))
    return tris

L1 = v_norm((0.45, 0.85, -0.42))
L2 = v_norm((-0.55, 0.35, 0.55))

def shade(n, view_dir, col, emi):
    if v_dot(n, view_dir) < 0.0:
        n = v_mul(n, -1.0)
    d1 = max(0.0, v_dot(n, L1))
    d2 = max(0.0, v_dot(n, L2))
    k = 0.30 + 0.85 * d1 + 0.18 * d2
    return (
        min(255, int((col[0] * k + emi[0] * 0.95) * 255)),
        min(255, int((col[1] * k + emi[1] * 0.95) * 255)),
        min(255, int((col[2] * k + emi[2] * 0.95) * 255)),
    )

def render(tris, eye, target, W, H, fov_deg=30.0):
    f = v_norm(v_sub(target, eye))
    r = v_norm(v_cross(f, (0.0, 1.0, 0.0)))
    u = v_cross(r, f)
    focal = (H * 0.5) / math.tan(math.radians(fov_deg) * 0.5)
    img = bytearray(W * H * 3)
    zbuf = [1e9] * (W * H)
    hw = W * 0.5
    hh = H * 0.5
    # background: sky + ground plane with a soft shadow under the car
    for y in range(H):
        dy = -(y + 0.5 - hh) / focal
        for x in range(W):
            dx = (x + 0.5 - hw) / focal
            d = v_norm(v_add(v_add(v_mul(r, dx), f), v_mul(u, dy)))
            if d[1] < -0.0005:
                t = -eye[1] / d[1]
                if t < 90.0:
                    gx = eye[0] + d[0] * t
                    gz = eye[2] + d[2] * t
                    c = 198.0 if (int(math.floor(gx / 2.0)) + int(math.floor(gz / 2.0))) % 2 == 0 else 188.0
                    e = (gx / 2.45) ** 2 + ((gz + 0.1) / 1.55) ** 2
                    if e < 1.0:
                        c *= 0.50 + 0.50 * e
                    i = (y * W + x) * 3
                    img[i] = int(c)
                    img[i + 1] = int(c)
                    img[i + 2] = int(c + 3)
                    continue
            k = max(0.0, min(1.0, d[1] * 2.2))
            i = (y * W + x) * 3
            img[i] = int(150 + 72 * k)
            img[i + 1] = int(190 + 34 * k)
            img[i + 2] = int(230 + 14 * k)

    def raster(tri, blend):
        p0, p1, p2, n0, n1, n2, col, emi, alpha = tri
        cam = []
        for p, n in ((p0, n0), (p1, n1), (p2, n2)):
            dv = v_sub(p, eye)
            zc = v_dot(dv, f)
            if zc < 0.15:
                return
            cam.append((v_dot(dv, r) * focal / zc + hw, -v_dot(dv, u) * focal / zc + hh, zc,
                        v_norm(v_sub(eye, p)), n))
        (x0, y0, z0, vd0, nn0), (x1, y1, z1, vd1, nn1), (x2, y2, z2, vd2, nn2) = cam
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(area) < 1e-7:
            return
        c0 = shade(nn0, vd0, col, emi)
        c1 = shade(nn1, vd1, col, emi)
        c2 = shade(nn2, vd2, col, emi)
        minx = max(0, int(math.floor(min(x0, x1, x2))))
        maxx = min(W - 1, int(math.ceil(max(x0, x1, x2))))
        miny = max(0, int(math.floor(min(y0, y1, y2))))
        maxy = min(H - 1, int(math.ceil(max(y0, y1, y2))))
        inv = 1.0 / area
        ia = 1.0 - alpha
        for py in range(miny, maxy + 1):
            fy = py + 0.5
            for px in range(minx, maxx + 1):
                fx = px + 0.5
                w0 = ((x1 - fx) * (y2 - fy) - (x2 - fx) * (y1 - fy)) * inv
                w1 = ((x2 - fx) * (y0 - fy) - (x0 - fx) * (y2 - fy)) * inv
                w2 = 1.0 - w0 - w1
                if w0 < -1e-5 or w1 < -1e-5 or w2 < -1e-5:
                    continue
                z = w0 * z0 + w1 * z1 + w2 * z2
                idx = py * W + px
                if z >= zbuf[idx]:
                    continue
                if not blend:
                    zbuf[idx] = z
                    i = idx * 3
                    img[i] = min(255, int(w0 * c0[0] + w1 * c1[0] + w2 * c2[0]))
                    img[i + 1] = min(255, int(w0 * c0[1] + w1 * c1[1] + w2 * c2[1]))
                    img[i + 2] = min(255, int(w0 * c0[2] + w1 * c1[2] + w2 * c2[2]))
                else:
                    i = idx * 3
                    img[i] = min(255, int(alpha * (w0 * c0[0] + w1 * c1[0] + w2 * c2[0]) + ia * img[i]))
                    img[i + 1] = min(255, int(alpha * (w0 * c0[1] + w1 * c1[1] + w2 * c2[1]) + ia * img[i + 1]))
                    img[i + 2] = min(255, int(alpha * (w0 * c0[2] + w1 * c1[2] + w2 * c2[2]) + ia * img[i + 2]))

    for tri in tris:
        if tri[8] >= 0.999:
            raster(tri, False)
    trans = [t for t in tris if t[8] < 0.999]
    if trans:
        def depth(t):
            c = v_mul(v_add(v_add(t[0], t[1]), t[2]), 1.0 / 3.0)
            return v_dot(v_sub(c, eye), f)
        trans.sort(key=depth, reverse=True)
        for tri in trans:
            raster(tri, True)
    return img

def main():
    glb = sys.argv[1] if len(sys.argv) > 1 else "car_model/tabriz_car.glb"
    out_dir = sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(glb) or "."
    tris = collect_triangles(glb)
    W, H = 880, 540
    views = [
        ("front34", (3.9, 1.75, -5.0), (0.0, 0.68, 0.0)),
        ("side", (7.2, 1.35, 0.15), (0.0, 0.70, 0.0)),
        ("rear34", (-3.9, 1.85, 5.0), (0.0, 0.68, 0.0)),
        ("top34", (3.4, 3.6, -4.4), (0.0, 0.60, 0.0)),
    ]
    for name, eye, target in views:
        img = render(tris, eye, target, W, H)
        p = os.path.join(out_dir, "preview_%s.png" % name)
        write_png(p, W, H, img)
        print("rendered", p)
    print("triangles:", len(tris))

if __name__ == "__main__":
    main()
