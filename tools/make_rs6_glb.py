#!/usr/bin/env python3
"""Builds a station-wagon car (Audi RS6 Avant proportions) from the RDS car data.

Numbers come from rds_cars.json (Real Driving Sim 6.1.1, "Audi RS6 2020_exterior"):
the part bounding boxes and light positions define the size, axis roles and part places.
  - length along the source Y axis (front = -Y), width along X, height along Z
  - root scale 0.0091 (mesh units are centimetres); converted to metres here
  - output coordinate system: Y up, front = -Z, ground at y = 0
Wheels use the RS6 wheelbase (2.92 m) and tyre size (275/35 R21 -> r = 0.355 m).

Usage: python3 tools/make_rs6_glb.py [out.glb] [paint r,g,b]
"""
import json
import math
import os
import struct
import sys

# ---------------------------------------------------------------- materials
MATS = {
    "Paint":     {"color": (0.40, 0.42, 0.45, 1.0), "metallic": 0.75, "roughness": 0.22},
    "Glass":     {"color": (0.02, 0.03, 0.04, 0.38), "metallic": 0.4, "roughness": 0.05},
    "Trim":      {"color": (0.022, 0.022, 0.025, 1.0), "metallic": 0.0, "roughness": 0.7},
    "Gloss":     {"color": (0.012, 0.012, 0.014, 1.0), "metallic": 0.3, "roughness": 0.10},
    "Chrome":    {"color": (0.84, 0.86, 0.89, 1.0), "metallic": 1.0, "roughness": 0.08},
    "Headlight": {"color": (0.90, 0.92, 0.96, 1.0), "metallic": 0.0, "roughness": 0.12, "emissive": (0.80, 0.86, 1.0)},
    "Taillight": {"color": (0.55, 0.015, 0.012, 1.0), "metallic": 0.0, "roughness": 0.18, "emissive": (0.70, 0.02, 0.01)},
    "Amber":     {"color": (0.9, 0.4, 0.05, 1.0), "metallic": 0.0, "roughness": 0.2, "emissive": (0.6, 0.25, 0.02)},
    "Tyre":      {"color": (0.020, 0.020, 0.023, 1.0), "metallic": 0.0, "roughness": 0.93},
    "Rim":       {"color": (0.60, 0.62, 0.65, 1.0), "metallic": 0.95, "roughness": 0.2},
    "RimDark":   {"color": (0.09, 0.095, 0.105, 1.0), "metallic": 0.6, "roughness": 0.4},
    "Disc":      {"color": (0.38, 0.38, 0.40, 1.0), "metallic": 0.8, "roughness": 0.45},
    "Plate":     {"color": (0.90, 0.90, 0.88, 1.0), "metallic": 0.0, "roughness": 0.5},
    "Interior":  {"color": (0.032, 0.032, 0.036, 1.0), "metallic": 0.0, "roughness": 0.85},
    "Red":       {"color": (0.75, 0.04, 0.04, 1.0), "metallic": 0.2, "roughness": 0.3},
}

# ---------------------------------------------------------------- numbers from rds_cars.json
# "Audi RS6 2020_exterior", scale 0.0091. Source: (x, y, z) = (width, length, height).
RDS_SCALE = 0.0091
RS6 = {
    "Body":        {"center": [0.0, 2.412, 71.603], "extent": [113.931, 274.75, 71.895]},
    "Chassis":     {"center": [0.0, -4.045, 31.991], "extent": [113.931, 273.117, 32.283]},
    "windscreen":  {"center": [0.0, 53.848, 111.38], "extent": [86.73, 186.353, 25.074]},
    "Mirrors":     {"center": [0.0, -57.059, 95.101], "extent": [113.32, 5.063, 7.351]},
    "Steer":       {"center": [-43.5419, -53.6456, 79.6744], "extent": [22.393, 2.787, 21.656]},
    "low_beam":    {"center": [0.0, -227.665, 61.01], "extent": [97.313, 4.325, 2.475]},
    "high_beam":   {"center": [0.0, -239.441, 59.799], "extent": [87.502, 4.083, 2.192]},
    "leds":        {"center": [0.0037, -232.6998, 57.5031], "extent": [101.546, 20.66, 4.487]},
    "led_blink_fl": {"center": [85.388, -233.993, 52.902], "extent": [15.182, 15.343, 2.587]},
    "Rearlights":  {"center": [0.0, 240.512, 76.828], "extent": [91.287, 21.579, 10.293]},
    "led_blink_bl": {"center": [-61.772, 250.354, 82.253], "extent": [22.023, 9.587, 2.038]},
    "led_reverse": {"center": [0.013, 252.608, 77.716], "extent": [72.736, 1.246, 0.812]},
    "rear_brake":  {"center": [0.0, 247.1683, 76.2775], "extent": [86.814, 13.738, 6.728]},
    "iInt":        {"center": [-1.319, 53.848, 82.312], "extent": [90.539, 186.353, 54.029]},
}

def rds_pos(name):
    """Source point -> game point (X, Y up, Z with front = -Z)."""
    c = RS6[name]["center"]
    return (c[0] * RDS_SCALE, c[2] * RDS_SCALE, c[1] * RDS_SCALE)

def rds_ext(name):
    e = RS6[name]["extent"]
    return (e[0] * RDS_SCALE, e[2] * RDS_SCALE, e[1] * RDS_SCALE)

# Length: front -2.50 m to rear +2.50 m. Wheelbase 2.92 m, tyre 275/35 R21.
WHEEL_R = 0.355
WHEEL_W = 0.275
WHEEL_X = 0.83
AXLE_FRONT_Z = -1.46
AXLE_REAR_Z = 1.46

# ---------------------------------------------------------------- vectors
def add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def mul(a, s): return (a[0] * s, a[1] * s, a[2] * s)
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def length(a): return math.sqrt(dot(a, a))
def norm(a):
    l = length(a)
    return (0.0, 0.0, 0.0) if l < 1e-12 else (a[0] / l, a[1] / l, a[2] / l)

def mat_mul(A, B):
    return [[sum(A[i][k] * B[k][j] for k in range(3)) for j in range(3)] for i in range(3)]

def mat_vec(R, v):
    return (R[0][0] * v[0] + R[0][1] * v[1] + R[0][2] * v[2],
            R[1][0] * v[0] + R[1][1] * v[1] + R[1][2] * v[2],
            R[2][0] * v[0] + R[2][1] * v[1] + R[2][2] * v[2])

def rot_matrix(yaw=0.0, pitch=0.0, roll=0.0):
    cy, sy = math.cos(yaw), math.sin(yaw)
    cx, sx = math.cos(pitch), math.sin(pitch)
    cz, sz = math.cos(roll), math.sin(roll)
    Ry = [[cy, 0.0, sy], [0.0, 1.0, 0.0], [-sy, 0.0, cy]]
    Rx = [[1.0, 0.0, 0.0], [0.0, cx, -sx], [0.0, sx, cx]]
    Rz = [[cz, -sz, 0.0], [sz, cz, 0.0], [0.0, 0.0, 1.0]]
    return mat_mul(Ry, mat_mul(Rx, Rz))

# ---------------------------------------------------------------- mesh builder
class Part:
    def __init__(self):
        self.pos = {}
        self.nrm = {}
        self.idx = {}

    def add(self, mat, pts, nrms, tris):
        P = self.pos.setdefault(mat, [])
        N = self.nrm.setdefault(mat, [])
        I = self.idx.setdefault(mat, [])
        base = len(P)
        P.extend(pts)
        N.extend(nrms)
        for t in tris:
            I.extend((base + t[0], base + t[1], base + t[2]))

    def quad(self, mat, p, n):
        self.add(mat, p, n, [(0, 1, 2), (0, 2, 3)])

    def tri(self, mat, p, n):
        self.add(mat, p, n, [(0, 1, 2)])

    def quad_flat(self, mat, p0, p1, p2, p3, ref):
        pts = [p0, p1, p2, p3]
        c = mul(add(add(p0, p1), add(p2, p3)), 0.25)
        n = norm(cross(sub(p1, p0), sub(p2, p0)))
        if dot(n, sub(c, ref)) < 0.0:
            pts = [p0, p3, p2, p1]
            n = mul(n, -1.0)
        self.quad(mat, pts, [n, n, n, n])

def add_box(part, mat, center, size, yaw=0.0, pitch=0.0, roll=0.0):
    R = rot_matrix(yaw, pitch, roll)
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    faces = [
        [(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)],
        [(-1, -1, -1), (-1, -1, 1), (-1, 1, 1), (-1, 1, -1)],
        [(-1, 1, -1), (-1, 1, 1), (1, 1, 1), (1, 1, -1)],
        [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)],
        [(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)],
        [(-1, -1, -1), (-1, 1, -1), (1, 1, -1), (1, -1, -1)],
    ]
    for f in faces:
        pts = []
        for s in f:
            v = mat_vec(R, (s[0] * hx, s[1] * hy, s[2] * hz))
            pts.append(add(center, v))
        part.quad_flat(mat, pts[0], pts[1], pts[2], pts[3], center)

def add_cyl_x(part, mat, center, radius, x0, x1, seg=24, cap0=False, cap1=False):
    cx, cy, cz = center
    ring0, ring1, nrm = [], [], []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        d = (0.0, math.cos(a), math.sin(a))
        ring0.append((cx + x0, cy + d[1] * radius, cz + d[2] * radius))
        ring1.append((cx + x1, cy + d[1] * radius, cz + d[2] * radius))
        nrm.append(d)
    for i in range(seg):
        j = (i + 1) % seg
        p = [ring0[i], ring1[i], ring1[j], ring0[j]]
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        n = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
        if dot(n, sub(c, (cx, cy, cz))) < 0.0:
            p = [p[0], p[3], p[2], p[1]]
        part.quad(mat, p, [nrm[i], nrm[i], nrm[j], nrm[j]])
    for is_cap, ring, x, sign in ((cap0, ring0, x0, -1.0), (cap1, ring1, x1, 1.0)):
        if not is_cap:
            continue
        n = (sign, 0.0, 0.0)
        cp = (cx + x, cy, cz)
        for i in range(seg):
            j = (i + 1) % seg
            p = [cp, ring[i], ring[j]]
            nn = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
            if dot(nn, n) < 0.0:
                p = [cp, ring[j], ring[i]]
            part.tri(mat, p, [n, n, n])

def add_cyl_z(part, mat, center, radius, z0, z1, seg=16, cap=False, rx=1.0, ry=1.0):
    """Cylinder along Z. rx/ry squash the circle (oval exhaust tips)."""
    cx, cy, cz = center
    ring0, ring1 = [], []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ring0.append((cx + math.cos(a) * radius * rx, cy + math.sin(a) * radius * ry, cz + z0))
        ring1.append((cx + math.cos(a) * radius * rx, cy + math.sin(a) * radius * ry, cz + z1))
    for i in range(seg):
        j = (i + 1) % seg
        p = [ring0[i], ring0[j], ring1[j], ring1[i]]
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        n = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
        if dot(n, sub(c, (cx, cy, cz))) < 0.0:
            p = [p[0], p[3], p[2], p[1]]
        part.quad_flat(mat, p[0], p[1], p[2], p[3], (cx, cy, cz))
    if cap:
        n = (0.0, 0.0, 1.0)
        cp = (cx, cy, cz + z1)
        for i in range(seg):
            j = (i + 1) % seg
            p = [cp, ring1[i], ring1[j]]
            nn = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
            if dot(nn, n) < 0.0:
                p = [cp, ring1[j], ring1[i]]
            part.tri(mat, p, [n, n, n])

def add_disc_x(part, mat, center, radius, x, sign, seg=24):
    cx, cy, cz = center
    n = (sign, 0.0, 0.0)
    cp = (cx + x, cy, cz)
    ring = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ring.append((cx + x, cy + math.cos(a) * radius, cz + math.sin(a) * radius))
    for i in range(seg):
        j = (i + 1) % seg
        p = [cp, ring[i], ring[j]]
        nn = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
        if dot(nn, n) < 0.0:
            p = [cp, ring[j], ring[i]]
        part.tri(mat, p, [n, n, n])

def add_torus(part, mat, center, R, r, pitch=0.0, seg=24, tube=8):
    """Ring in the wheel-like plane (YZ), then rotated by pitch around X."""
    Rp = rot_matrix(pitch=pitch)
    pts = []
    nrms = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        ringp, ringn = [], []
        for k in range(tube):
            b = 2.0 * math.pi * k / tube
            cb, sb = math.cos(b), math.sin(b)
            local = (sb * r, ca * (R + cb * r), sa * (R + cb * r))
            nr = (sb * 0.9, ca * cb, sa * cb)
            ringp.append(add(center, mat_vec(Rp, local)))
            ringn.append(norm(mat_vec(Rp, nr)))
        pts.append(ringp)
        nrms.append(ringn)
    for i in range(seg):
        i2 = (i + 1) % seg
        for k in range(tube):
            k2 = (k + 1) % tube
            p = [pts[i][k], pts[i][k2], pts[i2][k2], pts[i2][k]]
            n = [nrms[i][k], nrms[i][k2], nrms[i2][k2], nrms[i2][k]]
            c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
            fn = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
            if dot(fn, sub(c, center)) < 0.0:
                p = [p[0], p[3], p[2], p[1]]
                n = [n[0], n[3], n[2], n[1]]
            part.quad(mat, p, n)

# ---------------------------------------------------------------- body profile (RS6 Avant)
# Top keys: (z, y_top, y_shoulder, half_width_side, half_width_top)
TOP_KEYS = [
    (-2.50, 0.66, 0.60, 0.70, 0.60),
    (-2.44, 0.76, 0.70, 0.85, 0.74),
    (-2.34, 0.84, 0.78, 0.94, 0.82),
    (-2.10, 0.89, 0.83, 0.995, 0.87),
    (-1.70, 0.93, 0.87, 1.015, 0.88),
    (-1.20, 0.97, 0.91, 1.02, 0.89),
    (-0.82, 1.01, 0.95, 1.02, 0.88),
    (-0.64, 1.10, 0.97, 1.02, 0.86),
    (-0.30, 1.31, 0.99, 1.02, 0.80),
    (0.02, 1.44, 1.00, 1.02, 0.74),
    (0.60, 1.47, 1.00, 1.02, 0.72),
    (1.20, 1.46, 1.00, 1.02, 0.72),
    (1.75, 1.42, 0.99, 1.02, 0.72),
    (2.05, 1.33, 0.98, 1.02, 0.74),
    (2.32, 1.10, 0.96, 1.01, 0.80),
    (2.46, 0.92, 0.88, 0.95, 0.80),
    (2.50, 0.80, 0.76, 0.82, 0.68),
]

# Bottom keys: (z, y_bottom). Follows the wheel arches (front axle z=-1.46, rear z=1.46).
BOT_KEYS = [
    (-2.50, 0.40), (-2.30, 0.28), (-1.95, 0.22), (-1.88, 0.24),
    (-1.82, 0.45), (-1.72, 0.66), (-1.60, 0.73), (-1.46, 0.775),
    (-1.32, 0.73), (-1.20, 0.66), (-1.10, 0.45), (-1.04, 0.24),
    (-0.95, 0.20), (1.00, 0.20), (1.10, 0.24), (1.16, 0.45),
    (1.26, 0.66), (1.38, 0.73), (1.46, 0.775), (1.56, 0.73),
    (1.68, 0.66), (1.78, 0.45), (1.84, 0.24), (1.92, 0.22),
    (2.25, 0.26), (2.42, 0.34), (2.50, 0.42),
]

def lerp_keys(keys, z):
    if z <= keys[0][0]:
        return keys[0][1:]
    if z >= keys[-1][0]:
        return keys[-1][1:]
    for i in range(len(keys) - 1):
        z0, z1 = keys[i][0], keys[i + 1][0]
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0) if z1 > z0 else 0.0
            return tuple(a + (b - a) * t for a, b in zip(keys[i][1:], keys[i + 1][1:]))
    return keys[-1][1:]

def ring(z):
    """Closed 16-point ring at z (8 per side). Right half then left half."""
    yt, ysh, ws, wt = lerp_keys(TOP_KEYS, z)
    (yb,) = lerp_keys(BOT_KEYS, z)
    wb = ws * 0.80
    h = ysh - yb
    r0 = (0.0, yb, z)
    r1 = (0.55 * wb, yb, z)
    r2 = (wb, yb + 0.02, z)
    r3 = (ws * 0.985, yb + 0.30 * h, z)
    r4 = (ws, yb + 0.62 * h, z)
    r5 = (ws, ysh, z)
    r6 = (wt, yt - 0.045, z)
    r7 = (0.86 * wt, yt - 0.008, z)
    r8 = (0.0, yt, z)
    right = [r0, r1, r2, r3, r4, r5, r6, r7, r8]
    left = [(-p[0], p[1], z) for p in reversed(right[1:8])]
    return right + left

# Glass zones (z ranges) and face columns.
SIDE_WINDOWS = [(-0.52, 0.40), (0.50, 1.10), (1.20, 1.92)]
TOP_GLASS = [(-0.64, 0.02), (2.05, 2.32)]

def face_mat(zm, j):
    if j in (0, 15):
        return "Trim"
    if j in (5, 10):
        for (a, b) in SIDE_WINDOWS:
            if a <= zm <= b:
                return "Glass"
    if j in (7, 8):
        for (a, b) in TOP_GLASS:
            if a <= zm <= b:
                return "Glass"
    return "Paint"

def build_body():
    part = Part()
    zs = sorted(set([k[0] for k in TOP_KEYS] + [k[0] for k in BOT_KEYS]))
    rings = [ring(z) for z in zs]
    nz = len(zs)
    nr = 16
    acc = [[(0.0, 0.0, 0.0)] * nr for _ in range(nz)]

    def quad_points(i, j):
        j2 = (j + 1) % nr
        return [rings[i][j], rings[i + 1][j], rings[i + 1][j2], rings[i][j2]]

    def quad_normal(i, j):
        p = quad_points(i, j)
        n = norm(cross(sub(p[1], p[0]), sub(p[3], p[0])))
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        ref = (0.0, 0.75, 0.5 * (zs[i] + zs[i + 1]))
        if dot(n, sub(c, ref)) < 0.0:
            n = mul(n, -1.0)
        return n

    for i in range(nz - 1):
        for j in range(nr):
            n = quad_normal(i, j)
            j2 = (j + 1) % nr
            acc[i][j] = add(acc[i][j], n)
            acc[i + 1][j] = add(acc[i + 1][j], n)
            acc[i + 1][j2] = add(acc[i + 1][j2], n)
            acc[i][j2] = add(acc[i][j2], n)

    for i in range(nz - 1):
        zm = 0.5 * (zs[i] + zs[i + 1])
        for j in range(nr):
            mat = face_mat(zm, j)
            j2 = (j + 1) % nr
            p = [rings[i][j], rings[i + 1][j], rings[i + 1][j2], rings[i][j2]]
            n = [norm(acc[i][j]), norm(acc[i + 1][j]), norm(acc[i + 1][j2]), norm(acc[i][j2])]
            fn = norm(cross(sub(p[1], p[0]), sub(p[3], p[0])))
            if dot(fn, n[0]) < 0.0:
                p = [p[0], p[3], p[2], p[1]]
                n = [n[0], n[3], n[2], n[1]]
            part.quad(mat, p, n)

    for i, sign in ((0, -1.0), (nz - 1, 1.0)):
        r = rings[i]
        z = zs[i]
        yt, ysh, ws, wt = lerp_keys(TOP_KEYS, z)
        (yb,) = lerp_keys(BOT_KEYS, z)
        center = (0.0, 0.5 * (yb + yt), z)
        n = (0.0, 0.0, sign)
        for j in range(nr):
            j2 = (j + 1) % nr
            p = [center, r[j], r[j2]]
            fn = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
            if dot(fn, n) < 0.0:
                p = [center, r[j2], r[j]]
            part.tri("Paint", p, [n, n, n])

    add_details(part)
    return part

def add_light_pair(part, mat, center, size, yaw=0.24, pitch=0.0):
    """Left/right pair of light boxes (centre x is mirrored)."""
    for s in (-1.0, 1.0):
        c = (s * center[0], center[1], center[2])
        add_box(part, mat, c, size, yaw=s * yaw, pitch=pitch)

def add_details(part):
    # ---- from rds_cars.json: light positions (x,z) and widths
    lb = rds_pos("low_beam")        # (0, 0.555, -2.072) front low beam line
    hb = rds_pos("high_beam")       # (0, 0.544, -2.179) front high beam line
    leds = rds_ext("leds")          # front LED strip size
    rl = rds_pos("Rearlights")      # (0, 0.699, 2.189)
    # Headlights: slim matrix LED clusters on both front corners + DRL blade.
    add_light_pair(part, "Headlight", (0.60, 0.625, -2.435), (0.46, 0.085, 0.12), yaw=0.42, pitch=-0.12)
    add_light_pair(part, "Headlight", (0.64, 0.648, -2.462), (0.40, 0.030, 0.045), yaw=0.42, pitch=-0.12)
    # Front indicators (led_blink_fr at |x| 0.777, z 0.481).
    add_light_pair(part, "Amber", (0.80, 0.475, -2.385), (0.12, 0.075, 0.14), yaw=0.55)
    # Grille (RS6 single-frame) + lower intakes + front plate.
    add_box(part, "Gloss", (0.0, 0.545, -2.455), (0.96, 0.33, 0.12))
    add_box(part, "Chrome", (0.0, 0.715, -2.47), (0.98, 0.022, 0.05))
    add_box(part, "Chrome", (0.0, 0.375, -2.47), (0.98, 0.022, 0.05))
    for k in range(4):
        add_box(part, "Chrome", (0.0, 0.42 + k * 0.055, -2.505), (0.74, 0.012, 0.02))
    add_box(part, "Plate", (0.0, 0.355, -2.465), (0.42, 0.085, 0.04))
    for s in (-1.0, 1.0):
        add_box(part, "Gloss", (s * 0.60, 0.36, -2.43), (0.30, 0.14, 0.08), yaw=s * 0.40)
    # Front splitter lip.
    add_box(part, "Trim", (0.0, 0.335, -2.44), (1.25, 0.04, 0.14))

    # ---- rear lamps: horizontal clusters (Rearlights z centre 0.699, half width 0.83)
    add_light_pair(part, "Taillight", (0.50, 0.715, 2.425), (0.60, 0.135, 0.15), yaw=0.10)
    add_box(part, "Taillight", (0.0, 0.745, 2.455), (0.52, 0.050, 0.055))
    # rear brake strip and reverse lights (led_reverse z 0.707, half width 0.66)
    add_box(part, "Taillight", (0.0, 0.788, 2.405), (1.36, 0.022, 0.04))
    add_light_pair(part, "Plate", (0.29, 0.672, 2.465), (0.30, 0.032, 0.035), yaw=0.06)
    # rear indicators (led_blink_bk at |x| 0.562, z 0.748)
    add_light_pair(part, "Amber", (0.56, 0.782, 2.385), (0.19, 0.055, 0.05), yaw=0.10)
    # rear plate, diffuser, exhausts
    add_box(part, "Plate", (0.0, 0.615, 2.488), (0.46, 0.105, 0.03))
    add_box(part, "Trim", (0.0, 0.405, 2.46), (1.25, 0.085, 0.10))
    for s in (-1.0, 1.0):
        add_cyl_z(part, "Chrome", (s * 0.50, 0.435, 2.45), 0.070, 0.0, 0.065, seg=18, cap=True, rx=1.25, ry=0.75)

    # ---- mirrors (Mirrors centre y = -0.519 m, z = 0.865 m, x half = 1.031 m)
    mir = rds_pos("Mirrors")
    for s in (-1.0, 1.0):
        add_box(part, "Paint", (s * (mir[0] - 0.01), mir[1], mir[2]), (0.21, 0.105, 0.15), yaw=s * 0.22)
        add_box(part, "Gloss", (s * (mir[0] - 0.01), mir[1], mir[2] + 0.078), (0.17, 0.085, 0.015), yaw=s * 0.22)
        add_box(part, "Trim", (s * 0.925, mir[1] - 0.035, mir[2]), (0.10, 0.035, 0.06))

    # ---- roof rails (slim), rear spoiler
    for s in (-1.0, 1.0):
        add_box(part, "Chrome", (s * 0.66, 1.468, 0.92), (0.028, 0.022, 1.56))
    add_box(part, "Paint", (0.0, 1.432, 1.96), (1.18, 0.04, 0.16), pitch=0.14)
    # wipers
    for s in (-1.0, 1.0):
        add_box(part, "Trim", (s * 0.30, 1.025, -0.60), (0.55, 0.015, 0.025), yaw=s * 0.25, pitch=0.55)

    # ---- side details: beltline chrome, handles, skirts, fender vents
    for s in (-1.0, 1.0):
        add_box(part, "Chrome", (s * 1.028, 0.995, 0.45), (0.014, 0.018, 2.32))
        add_box(part, "Chrome", (s * 1.032, 0.905, -0.08), (0.03, 0.028, 0.17))
        add_box(part, "Chrome", (s * 1.032, 0.905, 0.64), (0.03, 0.028, 0.17))
        add_box(part, "Trim", (s * 1.005, 0.205, 0.0), (0.055, 0.09, 2.0))
        add_box(part, "Gloss", (s * 0.99, 0.70, -1.03), (0.05, 0.09, 0.22))
        # wheel arch lips
        for az in (AXLE_FRONT_Z, AXLE_REAR_Z):
            add_arch_trim(part, s, az)

    # ---- interior (seen through the glass): dash, seats, steering wheel at RDS position
    add_box(part, "Interior", (0.0, 0.86, -0.68), (1.58, 0.14, 0.50))
    add_box(part, "Trim", (0.0, 0.92, -0.40), (1.50, 0.05, 0.10))
    add_box(part, "Interior", (0.0, 0.42, -0.05), (1.62, 0.22, 3.05))   # floor / tunnel
    for s in (-1.0, 1.0):
        add_box(part, "Interior", (s * 0.40, 0.60, -0.02), (0.50, 0.12, 0.52))    # cushion
        add_box(part, "Interior", (s * 0.40, 0.88, 0.22), (0.50, 0.58, 0.13), pitch=-0.14)  # back rest
        add_box(part, "Interior", (s * 0.40, 1.20, 0.31), (0.26, 0.16, 0.10))    # head rest
    add_box(part, "Interior", (0.0, 0.60, 0.95), (1.48, 0.12, 0.52))             # rear bench
    add_box(part, "Interior", (0.0, 0.88, 1.20), (1.48, 0.54, 0.13), pitch=-0.16)
    add_box(part, "Interior", (0.0, 1.18, 1.30), (1.20, 0.14, 0.10))
    st = rds_pos("Steer")
    add_torus(part, "Interior", (st[0], st[1], st[2]), 0.185, 0.020, pitch=0.42)
    add_box(part, "Interior", (st[0], st[1], st[2]), (0.10, 0.09, 0.05), pitch=0.42)
    for dsg in (-1.0, 1.0):
        add_box(part, "Interior", (st[0] + dsg * 0.09, st[1] - 0.005, st[2] - 0.015), (0.15, 0.028, 0.035), pitch=0.42)
    add_box(part, "Interior", (st[0], st[1] - 0.09, st[2] + 0.04), (0.028, 0.15, 0.035), pitch=0.42)
    add_box(part, "Interior", (st[0], st[1] - 0.015, st[2] + 0.16), (0.07, 0.07, 0.28))   # steering column
    # rear view mirror
    add_box(part, "Trim", (0.0, 1.335, -0.34), (0.22, 0.055, 0.03))
    add_box(part, "Trim", (0.0, 1.395, -0.36), (0.025, 0.10, 0.025))

def add_arch_trim(part, side, axle_z):
    """Thin dark lip following the wheel arch (arc on the side of the car)."""
    rad = 0.405
    n = 10
    prev = None
    for i in range(n + 1):
        a = math.pi * (i / float(n))
        z = axle_z + math.cos(a) * rad
        y = 0.355 + math.sin(a) * rad
        # outer side face point and inner point
        p_out = (side * 1.045, y, z)
        cur = p_out
        if prev is not None:
            # a thin quad between the two arc points, 3 cm wide inboard
            a0 = (side * 1.03, prev[1], prev[2])
            b0 = (side * 1.03, cur[1], cur[2])
            ref = (side * 0.9, 0.55, axle_z)
            part.quad_flat("Trim", prev, cur, b0, a0, ref)
        prev = cur

# ---------------------------------------------------------------- wheel
def build_wheel():
    part = Part()
    seg = 32
    tread = 0.125
    # tyre cross-section (x, radius): rounded shoulders
    prof = [
        (tread - 0.03, 0.300), (tread - 0.01, 0.338), (tread, 0.350), (0.06, 0.355),
        (0.0, 0.356), (-0.06, 0.355), (-tread, 0.350), (-(tread - 0.01), 0.338),
        (-(tread - 0.03), 0.300), (-(tread - 0.01), 0.252), (tread - 0.01, 0.252),
    ]
    np_ = len(prof)
    grid = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        grid.append([(x, r * math.cos(a), r * math.sin(a)) for (x, r) in prof])
    acc = [[(0.0, 0.0, 0.0)] * np_ for _ in range(seg)]

    def tnorm(i, k):
        i2 = (i + 1) % seg
        k2 = (k + 1) % np_
        p = [grid[i][k], grid[i][k2], grid[i2][k2], grid[i2][k]]
        n = norm(cross(sub(p[1], p[0]), sub(p[3], p[0])))
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        a = 2.0 * math.pi * (i + 0.5) / seg
        ref = (0.0, 0.30 * math.cos(a), 0.30 * math.sin(a))
        if dot(n, sub(c, ref)) < 0.0:
            n = mul(n, -1.0)
        return n

    for i in range(seg):
        for k in range(np_):
            n = tnorm(i, k)
            i2 = (i + 1) % seg
            k2 = (k + 1) % np_
            acc[i][k] = add(acc[i][k], n)
            acc[i][k2] = add(acc[i][k2], n)
            acc[i2][k2] = add(acc[i2][k2], n)
            acc[i2][k] = add(acc[i2][k], n)
    for i in range(seg):
        i2 = (i + 1) % seg
        for k in range(np_):
            k2 = (k + 1) % np_
            p = [grid[i][k], grid[i][k2], grid[i2][k2], grid[i2][k]]
            n = [norm(acc[i][k]), norm(acc[i][k2]), norm(acc[i2][k2]), norm(acc[i2][k])]
            fn = norm(cross(sub(p[1], p[0]), sub(p[3], p[0])))
            if dot(fn, n[0]) < 0.0:
                p = [p[0], p[3], p[2], p[1]]
                n = [n[0], n[3], n[2], n[1]]
            part.quad("Tyre", p, n)

    # rim: dark barrel behind, bright lip, brake disc, 5 double spokes, centre cap
    add_disc_x(part, "RimDark", (0, 0, 0), 0.245, 0.050, 1.0, seg=28)
    add_cyl_x(part, "Rim", (0, 0, 0), 0.248, 0.090, 0.118, seg=28)
    add_disc_x(part, "RimDark", (0, 0, 0), 0.236, 0.100, 1.0, seg=28)
    add_disc_x(part, "Disc", (0, 0, 0), 0.195, 0.108, 1.0, seg=24)
    add_cyl_x(part, "Rim", (0, 0, 0), 0.070, 0.100, 0.128, seg=18, cap1=True)
    add_cyl_x(part, "Red", (0, 0, 0), 0.030, 0.126, 0.131, seg=12, cap1=True)
    for k in range(5):
        ang = 2.0 * math.pi * k / 5.0
        for da in (-0.16, 0.16):
            a = ang + da
            R = rot_matrix(pitch=a)
            radial = mat_vec(R, (0.0, 0.0, 1.0))
            center = add((0.112, 0.0, 0.0), mul(radial, 0.155))
            add_box(part, "Rim", center, (0.030, 0.040, 0.165), pitch=a)
    return part

# ---------------------------------------------------------------- GLB export
def export_glb(out_path, paint=None):
    body = build_body()
    wheel = build_wheel()
    if paint is not None:
        MATS["Paint"]["color"] = (paint[0], paint[1], paint[2], 1.0)

    buf = bytearray()
    buffer_views = []
    accessors = []
    materials = []
    mat_index = {}

    def add_view(data, target):
        while len(buf) % 4 != 0:
            buf.append(0)
        off = len(buf)
        buf.extend(data)
        buffer_views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": target})
        return len(buffer_views) - 1

    def add_accessor(values, comp_type, typ, count, with_bounds=False):
        ncomp = {"SCALAR": 1, "VEC3": 3}[typ]
        fmt = {5126: "f", 5125: "I"}[comp_type]
        data = b"".join(struct.pack("<" + fmt * ncomp, *v) if ncomp > 1 else struct.pack("<" + fmt, v)
                        for v in values)
        bv = add_view(data, 34962 if typ == "VEC3" else 34963)
        acc = {"bufferView": bv, "componentType": comp_type, "count": count, "type": typ}
        if with_bounds:
            mn = [min(v[i] for v in values) for i in range(ncomp)]
            mx = [max(v[i] for v in values) for i in range(ncomp)]
            acc["min"] = mn
            acc["max"] = mx
        accessors.append(acc)
        return len(accessors) - 1

    def mat_id(name):
        if name not in mat_index:
            m = MATS[name]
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

    def add_part_mesh(part, name):
        prims = []
        for mat_name in sorted(part.pos.keys()):
            P = part.pos[mat_name]
            N = part.nrm[mat_name]
            I = part.idx[mat_name]
            if not I:
                continue
            a_p = add_accessor(P, 5126, "VEC3", len(P), with_bounds=True)
            a_n = add_accessor(N, 5126, "VEC3", len(N))
            a_i = add_accessor(I, 5125, "SCALAR", len(I))
            prims.append({"attributes": {"POSITION": a_p, "NORMAL": a_n}, "indices": a_i, "material": mat_id(mat_name)})
        return {"name": name, "primitives": prims}

    meshes = [add_part_mesh(body, "Body"), add_part_mesh(wheel, "Wheel")]
    q_pi = [0.0, 1.0, 0.0, 0.0]
    nodes = [
        {"name": "RS6Avant", "children": [1, 2, 3, 4, 5]},
        {"name": "Body", "mesh": 0},
        {"name": "Wheel_FL", "mesh": 1, "translation": [-WHEEL_X, WHEEL_R, AXLE_FRONT_Z], "rotation": q_pi},
        {"name": "Wheel_FR", "mesh": 1, "translation": [WHEEL_X, WHEEL_R, AXLE_FRONT_Z]},
        {"name": "Wheel_RL", "mesh": 1, "translation": [-WHEEL_X, WHEEL_R, AXLE_REAR_Z], "rotation": q_pi},
        {"name": "Wheel_RR", "mesh": 1, "translation": [WHEEL_X, WHEEL_R, AXLE_REAR_Z]},
    ]
    while len(buf) % 4 != 0:
        buf.append(0)
    gltf = {
        "asset": {"version": "2.0", "generator": "tabriz-gta make_rs6_glb.py (sizes from rds_cars.json Audi RS6)"},
        "scene": 0,
        "scenes": [{"name": "RS6Avant", "nodes": [0]}],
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
    for part in (body, wheel):
        for k in part.idx:
            tris += len(part.idx[k]) // 3
    print("Wrote %s: %d bytes, body+wheel triangles: %d, materials: %d"
          % (out_path, total, tris, len(materials)))

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "car_model/rs6_avant.glb"
    paint = None
    if len(sys.argv) > 2:
        p = [float(x) for x in sys.argv[2].split(",")]
        paint = (p[0], p[1], p[2])
    d = os.path.dirname(out)
    if d and not os.path.isdir(d):
        os.makedirs(d)
    export_glb(out, paint)
