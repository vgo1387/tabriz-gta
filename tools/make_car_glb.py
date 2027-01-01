#!/usr/bin/env python3
"""Builds a sedan car model in code and writes a .glb (glTF 2.0 binary).

No external libraries. All parts are generated from profile curves and boxes.
Coordinate system: Y up, front of the car at -Z, ground at y = 0, units = meters.

Usage: python3 tools/make_car_glb.py [out.glb]
"""
import json
import math
import os
import struct
import sys

# ---------------------------------------------------------------- materials
MATS = {
    "Paint":     {"color": (0.60, 0.045, 0.035, 1.0), "metallic": 0.55, "roughness": 0.26},
    "Glass":     {"color": (0.025, 0.04, 0.055, 1.0), "metallic": 0.35, "roughness": 0.06},
    "Trim":      {"color": (0.020, 0.020, 0.024, 1.0), "metallic": 0.0, "roughness": 0.72},
    "Chrome":    {"color": (0.82, 0.84, 0.87, 1.0), "metallic": 1.0, "roughness": 0.12},
    "Headlight": {"color": (0.88, 0.90, 0.94, 1.0), "metallic": 0.0, "roughness": 0.15,
                  "emissive": (0.75, 0.80, 0.95)},
    "Taillight": {"color": (0.55, 0.02, 0.02, 1.0), "metallic": 0.0, "roughness": 0.2,
                  "emissive": (0.65, 0.02, 0.01)},
    "Tyre":      {"color": (0.020, 0.020, 0.023, 1.0), "metallic": 0.0, "roughness": 0.93},
    "Rim":       {"color": (0.72, 0.74, 0.77, 1.0), "metallic": 0.9, "roughness": 0.22},
    "Disc":      {"color": (0.09, 0.09, 0.10, 1.0), "metallic": 0.5, "roughness": 0.55},
    "Plate":     {"color": (0.88, 0.88, 0.86, 1.0), "metallic": 0.0, "roughness": 0.5},
}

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
    """R = Ry(yaw) * Rx(pitch) * Rz(roll)."""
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

def add_cyl_x(part, mat, center, radius, x0, x1, seg=20, cap0=False, cap1=False):
    """Cylinder along the X axis. x0/x1 are local offsets from center."""
    cx, cy, cz = center
    ring0 = []
    ring1 = []
    nrm = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        d = (0.0, math.cos(a), math.sin(a))
        ring0.append((cx + x0, cy + d[1] * radius, cz + d[2] * radius))
        ring1.append((cx + x1, cy + d[1] * radius, cz + d[2] * radius))
        nrm.append(d)
    for i in range(seg):
        j = (i + 1) % seg
        # outward normal check against the axis line
        p = [ring0[i], ring1[i], ring1[j], ring0[j]]
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        ref = (cx, cy, cz)
        n = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
        if dot(n, sub(c, ref)) < 0.0:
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

def add_cyl_z(part, mat, center, radius, z0, z1, seg=14):
    cx, cy, cz = center
    ring0 = []
    ring1 = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        u = (math.cos(a), math.sin(a), 0.0)
        ring0.append((cx + u[0] * radius, cy + u[1] * radius, cz + z0))
        ring1.append((cx + u[0] * radius, cy + u[1] * radius, cz + z1))
    for i in range(seg):
        j = (i + 1) % seg
        p = [ring0[i], ring0[j], ring1[j], ring1[i]]
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        n = norm(cross(sub(p[1], p[0]), sub(p[2], p[0])))
        if dot(n, sub(c, (cx, cy, cz))) < 0.0:
            p = [p[0], p[3], p[2], p[1]]
        part.quad_flat(mat, p[0], p[1], p[2], p[3], (cx, cy, cz))
    # rear cap (z1, facing +Z)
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
    """Flat disc in the YZ plane facing +X (sign=1) or -X (sign=-1)."""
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

# ---------------------------------------------------------------- car body profile
# Top profile keys: (z, y_top, y_shoulder, half_width_side, half_width_top)
TOP_KEYS = [
    (-2.18, 0.66, 0.62, 0.60, 0.50),
    (-2.10, 0.73, 0.68, 0.76, 0.66),
    (-1.95, 0.79, 0.74, 0.88, 0.78),
    (-1.60, 0.86, 0.80, 0.91, 0.83),
    (-1.20, 0.91, 0.85, 0.91, 0.84),
    (-0.90, 0.95, 0.89, 0.91, 0.84),
    (-0.64, 0.99, 0.92, 0.91, 0.82),
    (-0.50, 1.06, 0.94, 0.91, 0.80),
    (-0.20, 1.30, 0.97, 0.91, 0.74),
    (0.06, 1.44, 1.00, 0.91, 0.68),
    (0.30, 1.47, 1.00, 0.91, 0.68),
    (0.38, 1.47, 1.00, 0.91, 0.68),
    (0.62, 1.47, 1.00, 0.91, 0.68),
    (0.92, 1.45, 1.00, 0.91, 0.68),
    (1.10, 1.36, 0.99, 0.91, 0.72),
    (1.45, 1.08, 0.96, 0.91, 0.80),
    (1.80, 1.00, 0.95, 0.91, 0.82),
    (2.02, 0.95, 0.90, 0.88, 0.80),
    (2.14, 0.86, 0.82, 0.78, 0.70),
    (2.18, 0.74, 0.72, 0.62, 0.54),
]

# Bottom profile keys: (z, y_bottom). The bottom follows the wheel arches.
BOT_KEYS = [
    (-2.18, 0.40), (-2.06, 0.30), (-1.88, 0.24), (-1.74, 0.25),
    (-1.68, 0.40), (-1.60, 0.58), (-1.50, 0.68), (-1.38, 0.72),
    (-1.26, 0.68), (-1.16, 0.58), (-1.08, 0.40), (-1.02, 0.25),
    (-0.86, 0.22), (0.86, 0.22), (1.02, 0.25), (1.10, 0.40),
    (1.18, 0.58), (1.28, 0.68), (1.34, 0.72), (1.40, 0.68),
    (1.50, 0.58), (1.58, 0.40), (1.64, 0.25), (1.80, 0.24),
    (2.02, 0.28), (2.14, 0.34), (2.18, 0.42),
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
    """Closed 12-point ring for a section at z. Right half then left half."""
    yt, ysh, ws, wt = lerp_keys(TOP_KEYS, z)
    (yb,) = lerp_keys(BOT_KEYS, z)
    wb = ws * 0.82
    c = (ws, min(yb + 0.05, ysh - 0.02), z)
    A = (0.0, yb, z)
    B = (wb, yb, z)
    D = (ws, ysh, z)
    E = (wt, yt - 0.035, z)
    F = (0.85 * wt, yt - 0.006, z)
    G = (0.0, yt, z)
    return [A, B, c, D, E, F, G,
            (-F[0], F[1], z), (-E[0], E[1], z), (-D[0], D[1], z), (-c[0], c[1], z), (-B[0], B[1], z)]

def face_mat(zm, j):
    if j in (0, 11):
        return "Trim"
    if j in (5, 6) and ((-0.50 <= zm <= 0.06) or (0.92 <= zm <= 1.45)):
        return "Glass"
    if j in (3, 8) and ((-0.44 <= zm <= 0.30) or (0.38 <= zm <= 0.92)):
        return "Glass"
    if j in (4, 7) and (-2.18 <= zm <= -1.98):
        return "Headlight"
    return "Paint"

def build_body():
    part = Part()
    zs = sorted(set([k[0] for k in TOP_KEYS] + [k[0] for k in BOT_KEYS]))
    rings = [ring(z) for z in zs]
    nz = len(zs)
    nr = 12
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
            # keep winding consistent with the outward normal
            fn = norm(cross(sub(p[1], p[0]), sub(p[3], p[0])))
            if dot(fn, n[0]) < 0.0:
                p = [p[0], p[3], p[2], p[1]]
                n = [n[0], n[3], n[2], n[1]]
            part.quad(mat, p, n)

    # end caps (front faces -Z, rear faces +Z)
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

def add_details(part):
    # grille and chrome bar
    add_box(part, "Trim", (0.0, 0.53, -2.145), (0.86, 0.19, 0.10))
    add_box(part, "Chrome", (0.0, 0.635, -2.15), (0.90, 0.028, 0.07))
    # lower front intake
    add_box(part, "Trim", (0.0, 0.37, -2.10), (1.05, 0.09, 0.12))
    # front fog lights
    for s in (-1.0, 1.0):
        add_box(part, "Headlight", (s * 0.55, 0.45, -2.135), (0.12, 0.06, 0.10))
    # front plate
    add_box(part, "Plate", (0.0, 0.44, -2.175), (0.40, 0.09, 0.03))
    # rear lamps, light bar and diffuser
    for s in (-1.0, 1.0):
        add_box(part, "Taillight", (s * 0.555, 0.845, 2.100), (0.40, 0.095, 0.22), yaw=s * 0.22)
    add_box(part, "Taillight", (0.0, 0.845, 2.150), (0.74, 0.045, 0.05))
    add_box(part, "Trim", (0.0, 0.33, 2.10), (1.10, 0.085, 0.10))
    add_box(part, "Plate", (0.0, 0.58, 2.170), (0.44, 0.105, 0.03))
    # exhaust pipe
    add_cyl_z(part, "Chrome", (0.46, 0.285, 2.10), 0.035, 0.0, 0.10)
    # side mirrors, handles and skirts
    for s in (-1.0, 1.0):
        add_box(part, "Paint", (s * 0.965, 1.035, -0.42), (0.17, 0.085, 0.13), yaw=s * 0.25)
        add_box(part, "Glass", (s * 0.965, 1.035, -0.352), (0.125, 0.062, 0.02), yaw=s * 0.25)
        add_box(part, "Chrome", (s * 0.918, 0.87, -0.05), (0.025, 0.032, 0.15))
        add_box(part, "Chrome", (s * 0.918, 0.87, 0.57), (0.025, 0.032, 0.15))
        add_box(part, "Trim", (s * 0.915, 0.24, 0.0), (0.035, 0.075, 1.95))
    # roof antenna fin
    add_box(part, "Paint", (0.0, 1.475, 0.78), (0.045, 0.05, 0.16))

# ---------------------------------------------------------------- wheel
WHEEL_RADIUS = 0.335
WHEEL_WIDTH = 0.225
WHEEL_X = 0.81
AXLE_FRONT_Z = -1.38
AXLE_REAR_Z = 1.34

def build_wheel():
    part = Part()
    seg = 28
    # tyre cross-section profile (x, radius), closed loop
    prof = [
        (0.112, 0.290), (0.086, 0.332), (0.0, 0.338), (-0.086, 0.332),
        (-0.112, 0.290), (-0.104, 0.228), (0.104, 0.228),
    ]
    np_ = len(prof)
    grid = []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        row = []
        for (x, r) in prof:
            row.append((x, r * math.cos(a), r * math.sin(a)))
        grid.append(row)
    acc = [[(0.0, 0.0, 0.0)] * np_ for _ in range(seg)]

    def tnorm(i, k):
        i2 = (i + 1) % seg
        k2 = (k + 1) % np_
        p = [grid[i][k], grid[i][k2], grid[i2][k2], grid[i2][k]]
        n = norm(cross(sub(p[1], p[0]), sub(p[3], p[0])))
        c = mul(add(add(p[0], p[1]), add(p[2], p[3])), 0.25)
        a = 2.0 * math.pi * (i + 0.5) / seg
        ref = (0.0, 0.285 * math.cos(a), 0.285 * math.sin(a))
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

    # rim: lip band, backing disc, spokes, hub (outer face at +X)
    add_cyl_x(part, "Rim", (0, 0, 0), 0.212, 0.070, 0.110, seg=24)
    add_disc_x(part, "Disc", (0, 0, 0), 0.190, 0.072, 1.0, seg=24)
    add_cyl_x(part, "Rim", (0, 0, 0), 0.060, 0.070, 0.116, seg=16, cap1=True)
    for k in range(5):
        ang = 2.0 * math.pi * k / 5.0
        add_box(part, "Rim", (0.093, 0.0, 0.0), (0.036, 0.055, 0.150), pitch=ang)
        # shift the spoke outward along its own radial direction
        # (box centered at hub; move its vertices by rotating a radial offset)
    # move spokes out: rebuild as boxes at radius 0.12 using rotation about X
    # (simple approach: remove the previous centered spokes by adding the real ones)
    return part

def build_wheel_fixed():
    part = Part()
    seg = 28
    prof = [
        (0.112, 0.290), (0.086, 0.332), (0.0, 0.338), (-0.086, 0.332),
        (-0.112, 0.290), (-0.104, 0.228), (0.104, 0.228),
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
        ref = (0.0, 0.285 * math.cos(a), 0.285 * math.sin(a))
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

    # rim lip band + backing disc + hub
    add_cyl_x(part, "Rim", (0, 0, 0), 0.212, 0.070, 0.110, seg=24)
    add_disc_x(part, "Disc", (0, 0, 0), 0.190, 0.072, 1.0, seg=24)
    add_cyl_x(part, "Rim", (0, 0, 0), 0.060, 0.070, 0.116, seg=16, cap1=True)
    # five spokes: a box rotated around the X axis, then pushed out to radius 0.125
    for k in range(5):
        ang = 2.0 * math.pi * k / 5.0
        R = rot_matrix(pitch=ang)
        radial = mat_vec(R, (0.0, 0.0, 1.0))
        center = add((0.095, 0.0, 0.0), mul(radial, 0.122))
        add_box(part, "Rim", center, (0.030, 0.052, 0.135), pitch=ang)
    return part

# ---------------------------------------------------------------- GLB export
def export_glb(out_path):
    body = build_body()
    wheel = build_wheel_fixed()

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

    def q_yaw_pi():
        return [0.0, 1.0, 0.0, 0.0]

    nodes = [
        {"name": "TabrizCar", "children": [1, 2, 3, 4, 5]},
        {"name": "Body", "mesh": 0},
        {"name": "Wheel_FL", "mesh": 1, "translation": [-WHEEL_X, WHEEL_RADIUS, AXLE_FRONT_Z], "rotation": q_yaw_pi()},
        {"name": "Wheel_FR", "mesh": 1, "translation": [WHEEL_X, WHEEL_RADIUS, AXLE_FRONT_Z]},
        {"name": "Wheel_RL", "mesh": 1, "translation": [-WHEEL_X, WHEEL_RADIUS, AXLE_REAR_Z], "rotation": q_yaw_pi()},
        {"name": "Wheel_RR", "mesh": 1, "translation": [WHEEL_X, WHEEL_RADIUS, AXLE_REAR_Z]},
    ]

    while len(buf) % 4 != 0:
        buf.append(0)
    gltf = {
        "asset": {"version": "2.0", "generator": "tabriz-gta make_car_glb.py"},
        "scene": 0,
        "scenes": [{"name": "TabrizCar", "nodes": [0]}],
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
    out = sys.argv[1] if len(sys.argv) > 1 else "car_model/tabriz_car.glb"
    d = os.path.dirname(out)
    if d and not os.path.isdir(d):
        os.makedirs(d)
    export_glb(out)
