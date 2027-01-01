import json, struct, zlib, math
import numpy as np

BASE='/workspace/chats/74531e11fcbf22df37cefaa2/tabriz-gta'
city = json.load(open(BASE+'/data/tabriz_city.json'))
meta = json.load(open(BASE+'/data/tabriz_meta.json'))
roads = city['roads']
buildings = city['buildings']

XMIN, XMAX = -8515.0, 14116.0
ZMIN, ZMAX = -6541.0, 7536.0
W, H = 1600, 1200

def to_px(x, z):
    u = int((x - XMIN) / (XMAX - XMIN) * (W - 1))
    v = int((1.0 - (z - ZMIN) / (ZMAX - ZMIN)) * (H - 1))
    return u, v

canvas = np.zeros((H, W, 3), dtype=np.uint8)
canvas[:] = (210, 200, 175)

def in_view(x, z):
    return XMIN <= x <= XMAX and ZMIN <= z <= ZMAX

for r in roads:
    pts = r.get('c', [])
    coords = []
    for p in pts:
        lat = float(p[0]); lon = float(p[1])
        x = (lon - 46.29628) * 87836.0
        z = (38.07412 - lat) * 110205.0
        coords.append((x, z))
    if len(coords) < 2: continue
    tname = r.get('t', '')
    if tname in ('primary','trunk','motorway'): hw = 6.0
    elif tname in ('secondary','tertiary'): hw = 4.5
    else: hw = 3.0
    for i in range(len(coords)-1):
        x0,z0 = coords[i]; x1,z1 = coords[i+1]
        seglen = math.hypot(x1-x0, z1-z0)
        steps = max(1, int(seglen / 2.0))
        for s in range(steps+1):
            t = s / steps
            x = x0 + (x1-x0)*t
            z = z0 + (z1-z0)*t
            if not in_view(x, z): continue
            u, v = to_px(x, z)
            rpx = max(1, int(hw * (W/(XMAX-XMIN)) * 0.5))
            v0 = max(0, v-rpx); v1 = min(H, v+rpx+1)
            u0 = max(0, u-rpx); u1 = min(W, u+rpx+1)
            canvas[v0:v1, u0:u1] = (60, 60, 65)

def pip(px, py, poly):
    inside = False
    j = len(poly)-1
    for i in range(len(poly)):
        xi, yi = poly[i]; xj, yj = poly[j]
        if ((yi > py) != (yj > py)) and (px < (xj-xi)*(py-yi)/(yj-yi)+xi):
            inside = not inside
        j = i
    return inside

for b in buildings:
    pts = b.get('c', [])
    coords = []
    for p in pts:
        lat = float(p[0]); lon = float(p[1])
        x = (lon - 46.29628) * 87836.0
        z = (38.07412 - lat) * 110205.0
        coords.append((x, z))
    if len(coords) < 3: continue
    poly_px = [to_px(x, z) for (x, z) in coords]
    xs = [p[0] for p in poly_px]; ys = [p[1] for p in poly_px]
    minx, maxx = max(0, min(xs)), min(W-1, max(xs))
    miny, maxy = max(0, min(ys)), min(H-1, max(ys))
    levels = 2.0
    lv = b.get('lv')
    if lv is not None:
        try: levels = float(str(lv))
        except: pass
    h = b.get('h')
    if h is not None:
        try: levels = max(1.0, float(str(h).replace('m','').strip()) / 3.0)
        except: pass
    if levels >= 8: color = (180, 150, 120)
    elif levels >= 4: color = (200, 175, 140)
    else: color = (225, 205, 175)
    for y in range(miny, maxy+1):
        for x in range(minx, maxx+1):
            if pip(x, y, poly_px):
                canvas[y, x] = color

# Landmarks from city buildings by name
lm_colors = {
    'ساعت': (220, 40, 40),
    'ارگ': (40, 40, 220),
    'کبود': (40, 180, 40),
    'بازار': (180, 40, 180),
    'ائل': (200, 120, 40),
}
for b in buildings:
    nm = b.get('n')
    if not nm: continue
    s = str(nm)
    col = None
    for key, c in lm_colors.items():
        if key in s:
            col = c
            break
    if col is None: continue
    pts = b.get('c', [])
    xs = []; zs = []
    for p in pts:
        lat = float(p[0]); lon = float(p[1])
        xs.append((lon-46.29628)*87836.0)
        zs.append((38.07412-lat)*110205.0)
    if not xs: continue
    cx = sum(xs)/len(xs); cz = sum(zs)/len(zs)
    if not in_view(cx, cz): continue
    u, v = to_px(cx, cz)
    r = 10
    v0=max(0,v-r); v1=min(H,v+r+1); u0=max(0,u-r); u1=min(W,u+r+1)
    canvas[v0:v1, u0:u1] = col

# Meta: destinations as small dots, squares as larger dots
md = json.load(open(BASE+'/data/tabriz_meta.json'))
type_colors = {
    'bank': (30, 80, 200),
    'pharmacy': (30, 180, 60),
    'place_of_worship': (160, 120, 40),
    'restaurant': (200, 90, 30),
    'fast_food': (200, 90, 30),
    'fuel': (90, 90, 90),
    'school': (120, 60, 180),
    'hospital': (200, 40, 40),
    'cafe': (180, 120, 60),
    'hotel': (60, 160, 180),
    'shop:mall': (180, 60, 120),
}
for ds in md.get('destinations', []):
    x = float(ds.get('x', 0)); z = float(ds.get('z', 0))
    if not in_view(x, z): continue
    u, v = to_px(x, z)
    col = type_colors.get(ds.get('t', ''), (120, 120, 120))
    canvas[v, u] = col
    if v+1 < H and u+1 < W:
        canvas[v+1, u] = col
        canvas[v, u+1] = col
for sq in md.get('squares', []):
    x = float(sq.get('x', 0)); z = float(sq.get('z', 0))
    if not in_view(x, z): continue
    u, v = to_px(x, z)
    r = 4
    v0=max(0,v-r); v1=min(H,v+r+1); u0=max(0,u-r); u1=min(W,u+r+1)
    canvas[v0:v1, u0:u1] = (230, 200, 40)

def write_png(path, arr):
    h, w, _ = arr.shape
    raw = b''
    for y in range(h):
        raw += b'\x00' + arr[y].tobytes()
    def chunk(typ, data):
        return struct.pack(">I", len(data)) + typ + data + struct.pack(">I", zlib.crc32(typ+data) & 0xffffffff)
    sig = b'\x89PNG\r\n\x1a\n'
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    idat = zlib.compress(raw, 9)
    with open(path, 'wb') as f:
        f.write(sig)
        f.write(chunk(b'IHDR', ihdr))
        f.write(chunk(b'IDAT', idat))
        f.write(chunk(b'IEND', b''))

out = BASE+'/preview.png'
write_png(out, canvas)
print('wrote', out)
