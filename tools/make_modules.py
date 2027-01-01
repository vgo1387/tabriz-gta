#!/usr/bin/env python3
"""Build modular single-floor building modules as GLB files + sample previews."""
import json, math, os, struct, sys
import numpy as np

BASE = "/workspace/chats/74531e11fcbf22df37cefaa2/tabriz-gta"
OUTDIR = BASE + "/assets/modules"

# ---------- vectors ----------
def add(a,b): return (a[0]+b[0],a[1]+b[1],a[2]+b[2])
def sub(a,b): return (a[0]-b[0],a[1]-b[1],a[2]-b[2])
def mul(a,s): return (a[0]*s,a[1]*s,a[2]*s)
def dot(a,b): return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def length(a): return math.sqrt(dot(a,a))
def norm(a):
    l=length(a); return (0.0,0.0,0.0) if l<1e-12 else (a[0]/l,a[1]/l,a[2]/l)
def rot_matrix(yaw=0.0,pitch=0.0,roll=0.0):
    cy,sy=math.cos(yaw),math.sin(yaw); cx,sx=math.cos(pitch),math.sin(pitch); cz,sz=math.cos(roll),math.sin(roll)
    Ry=[[cy,0.0,sy],[0.0,1.0,0.0],[-sy,0.0,cy]]
    Rx=[[1.0,0.0,0.0],[0.0,cx,-sx],[0.0,sx,cx]]
    Rz=[[cz,-sz,0.0],[sz,cz,0.0],[0.0,0.0,1.0]]
    def mm(A,B): return [[sum(A[i][k]*B[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    return mm(Ry,mm(Rx,Rz))
def mat_vec(R,v): return (R[0][0]*v[0]+R[0][1]*v[1]+R[0][2]*v[2],R[1][0]*v[0]+R[1][1]*v[1]+R[1][2]*v[2],R[2][0]*v[0]+R[2][1]*v[1]+R[2][2]*v[2])

# ---------- Part ----------
class Part:
    def __init__(self):
        self.pos={}; self.nrm={}; self.idx={}
    def add(self,mat,pts,nrms,tris):
        P=self.pos.setdefault(mat,[]); N=self.nrm.setdefault(mat,[]); I=self.idx.setdefault(mat,[])
        base=len(P); P.extend(pts); N.extend(nrms)
        for t in tris: I.extend((base+t[0],base+t[1],base+t[2]))
    def quad(self,mat,p,n): self.add(mat,p,n,[(0,1,2),(0,2,3)])
    def tri(self,mat,p,n): self.add(mat,p,n,[(0,1,2)])
    def quad_flat(self,mat,p0,p1,p2,p3,ref):
        pts=[p0,p1,p2,p3]
        c=mul(add(add(p0,p1),add(p2,p3)),0.25)
        n=norm(cross(sub(p1,p0),sub(p2,p0)))
        if dot(n,sub(c,ref))<0.0:
            pts=[p0,p3,p2,p1]; n=mul(n,-1.0)
        self.quad(mat,pts,[n,n,n,n])

def add_box(part,mat,center,size,yaw=0.0,pitch=0.0,roll=0.0):
    R=rot_matrix(yaw,pitch,roll)
    hx,hy,hz=size[0]*0.5,size[1]*0.5,size[2]*0.5
    faces=[[(1,-1,-1),(1,1,-1),(1,1,1),(1,-1,1)],[(-1,-1,-1),(-1,-1,1),(-1,1,1),(-1,1,-1)],[(-1,1,-1),(-1,1,1),(1,1,1),(1,1,-1)],[(-1,-1,-1),(1,-1,-1),(1,-1,1),(-1,-1,1)],[(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)],[(-1,-1,-1),(-1,1,-1),(1,1,-1),(1,-1,-1)]]
    for f in faces:
        pts=[]
        for s in f:
            v=mat_vec(R,(s[0]*hx,s[1]*hy,s[2]*hz)); pts.append(add(center,v))
        part.quad_flat(mat,pts[0],pts[1],pts[2],pts[3],center)

def add_cyl_y(part,mat,center,radius,y0,y1,seg=12):
    # cylinder along Y
    cx,cy,cz=center
    r0=[]; r1=[]
    for i in range(seg):
        a=2*math.pi*i/seg
        r0.append((cx+math.cos(a)*radius, cy+y0, cz+math.sin(a)*radius))
        r1.append((cx+math.cos(a)*radius, cy+y1, cz+math.sin(a)*radius))
    for i in range(seg):
        j=(i+1)%seg
        p=[r0[i],r0[j],r1[j],r1[i]]
        c=mul(add(add(p[0],p[1]),add(p[2],p[3])),0.25)
        n=norm(cross(sub(p[1],p[0]),sub(p[2],p[0])))
        if dot(n,sub(c,(cx,cy,cz)))<0.0: p=[p[0],p[3],p[2],p[1]]
        part.quad_flat(mat,p[0],p[1],p[2],p[3],(cx,cy,cz))
    # caps
    for ring,y,sign in ((r0,y0,-1.0),(r1,y1,1.0)):
        nn=(0.0,sign,0.0); cp=(cx,cy+y,cz)
        for i in range(seg):
            j=(i+1)%seg
            pp=[cp,ring[i],ring[j]]
            nrm=norm(cross(sub(pp[1],pp[0]),sub(pp[2],pp[0])))
            if dot(nrm,nn)<0.0: pp=[cp,ring[j],ring[i]]
            part.tri(mat,pp,[nn,nn,nn])

# ---------- materials ----------
MATS = {
 "Concrete": {"color":(0.55,0.55,0.58,1.0),"metallic":0.0,"roughness":0.85},
 "Brick":    {"color":(0.62,0.40,0.30,1.0),"metallic":0.0,"roughness":0.9},
 "Plaster":  {"color":(0.85,0.82,0.76,1.0),"metallic":0.0,"roughness":0.75},
 "Glass":    {"color":(0.12,0.18,0.25,0.55),"metallic":0.1,"roughness":0.05},
 "Frame":    {"color":(0.25,0.22,0.20,1.0),"metallic":0.2,"roughness":0.6},
 "Wood":     {"color":(0.45,0.30,0.18,1.0),"metallic":0.0,"roughness":0.7},
 "Metal":    {"color":(0.60,0.62,0.65,1.0),"metallic":0.9,"roughness":0.3},
 "Iron":     {"color":(0.18,0.18,0.20,1.0),"metallic":0.8,"roughness":0.5},
 "Sign":     {"color":(0.92,0.90,0.85,1.0),"metallic":0.0,"roughness":0.5},
 "Awning":   {"color":(0.75,0.25,0.20,1.0),"metallic":0.0,"roughness":0.6},
 "Curtain":  {"color":(0.70,0.60,0.45,1.0),"metallic":0.0,"roughness":0.8},
 "AC":       {"color":(0.80,0.80,0.82,1.0),"metallic":0.3,"roughness":0.5},
 "Pipe":     {"color":(0.50,0.50,0.52,1.0),"metallic":0.6,"roughness":0.4},
 "Roof":     {"color":(0.40,0.38,0.36,1.0),"metallic":0.0,"roughness":0.9},
}

W=4.0; H=3.2; D=4.0  # module dims
T=0.2  # wall thickness

# ---------- common shell ----------
def shell(part, wall_mat="Plaster", floor_mat="Concrete"):
    # floor slab
    add_box(part, floor_mat, (W/2, 0.075, D/2), (W, 0.15, D))
    # ceiling slab
    add_box(part, floor_mat, (W/2, H-0.1, D/2), (W, 0.2, D))
    # back wall
    add_box(part, wall_mat, (W/2, H/2, D-T/2), (W, H, T))
    # left wall
    add_box(part, wall_mat, (T/2, H/2, D/2), (T, H, D))
    # right wall
    add_box(part, wall_mat, (W-T/2, H/2, D/2), (T, H, D))

def window_frame(part, cx, cy, cz, ww, wh, wall_normal_z=True):
    # frame as 4 thin boxes around opening, glass pane slightly in front
    # assume wall at z=cz, opening centered (cx,cy), size ww x wh
    fr = 0.06
    # left/right/top/bottom frame bars
    add_box(part, "Frame", (cx-ww/2-fr/2, cy, cz), (fr, wh+2*fr, 0.12))
    add_box(part, "Frame", (cx+ww/2+fr/2, cy, cz), (fr, wh+2*fr, 0.12))
    add_box(part, "Frame", (cx, cy+wh/2+fr/2, cz), (ww+2*fr, fr, 0.12))
    add_box(part, "Frame", (cx, cy-wh/2-fr/2, cz), (ww+2*fr, fr, 0.12))
    # sill
    add_box(part, "Frame", (cx, cy-wh/2-0.05, cz-0.08), (ww+0.15, 0.08, 0.2))
    # glass
    add_box(part, "Glass", (cx, cy, cz-0.02), (ww, wh, 0.03))

def guard_bars(part, cx, cy, cz, ww, wh):
    n = int(ww/0.15)
    for i in range(n+1):
        x = cx - ww/2 + i*(ww/n)
        add_box(part, "Iron", (x, cy, cz-0.03), (0.02, wh, 0.02))
    # top/bottom horizontal
    add_box(part, "Iron", (cx, cy+wh/2, cz-0.03), (ww, 0.02, 0.02))
    add_box(part, "Iron", (cx, cy-wh/2, cz-0.03), (ww, 0.02, 0.02))

# ---------- module builders ----------
def mod_ground_shop():
    part = Part()
    shell(part, "Concrete", "Concrete")
    # front wall split around storefront
    # left pillar
    add_box(part, "Concrete", (0.35, H/2, T/2), (0.7, H, T))
    # right pillar
    add_box(part, "Concrete", (W-0.35, H/2, T/2), (0.7, H, T))
    # top lintel
    add_box(part, "Concrete", (W/2, 2.7, T/2), (W, 1.0, T))
    # bottom sill band
    add_box(part, "Concrete", (W/2, 0.15, T/2), (W, 0.3, T))
    # glass storefront
    add_box(part, "Glass", (W/2, 1.35, -0.02), (3.0, 2.1, 0.04))
    # frame around glass
    fr=0.05
    add_box(part, "Frame", (W/2-1.5-fr/2, 1.35, -0.02), (fr, 2.1+2*fr, 0.06))
    add_box(part, "Frame", (W/2+1.5+fr/2, 1.35, -0.02), (fr, 2.1+2*fr, 0.06))
    add_box(part, "Frame", (W/2, 1.35+1.05+fr/2, -0.02), (3.0+2*fr, fr, 0.06))
    add_box(part, "Frame", (W/2, 1.35-1.05-fr/2, -0.02), (3.0+2*fr, fr, 0.06))
    # door
    add_box(part, "Wood", (0.7, 1.05, -0.04), (0.85, 2.1, 0.06))
    add_box(part, "Glass", (0.7, 1.2, -0.02), (0.6, 1.4, 0.02))
    # handle
    add_box(part, "Metal", (1.05, 1.0, -0.08), (0.04, 0.12, 0.06))
    # awning (slanted)
    add_box(part, "Awning", (W/2, 2.45, -0.5), (3.6, 0.08, 1.0), pitch=-0.35)
    # sign board
    add_box(part, "Sign", (W/2, 2.95, -0.12), (3.0, 0.4, 0.12))
    # light above door
    add_box(part, "Glass", (0.7, 2.25, -0.08), (0.9, 0.06, 0.06))
    return part

def mod_res_window():
    part = Part()
    shell(part, "Brick", "Concrete")
    # belt course mid height
    add_box(part, "Concrete", (W/2, 1.6, -0.02), (W, 0.12, 0.08))
    # front window centered
    window_frame(part, W/2, 1.9, T/2, 1.2, 1.2)
    guard_bars(part, W/2, 1.9, T/2, 1.2, 1.2)
    # cornice top
    add_box(part, "Concrete", (W/2, 3.05, -0.05), (W+0.1, 0.15, 0.15))
    return part

def mod_res_balcony():
    part = Part()
    shell(part, "Plaster", "Concrete")
    # belt course
    add_box(part, "Concrete", (W/2, 1.6, -0.02), (W, 0.12, 0.08))
    # door to balcony
    add_box(part, "Wood", (W/2, 1.1, T/2), (0.9, 2.2, T))
    add_box(part, "Glass", (W/2, 1.2, -0.01), (0.7, 1.6, 0.03))
    # balcony slab protruding
    add_box(part, "Concrete", (W/2, 0.18, -0.45), (W-0.4, 0.12, 1.1))
    # railing posts
    for i in range(7):
        x = 0.3 + i*0.6
        add_box(part, "Iron", (x, 0.75, -0.95), (0.04, 1.0, 0.04))
    # top rail
    add_box(part, "Iron", (W/2, 1.25, -0.95), (W-0.4, 0.05, 0.05))
    # mid rail
    add_box(part, "Iron", (W/2, 0.95, -0.95), (W-0.4, 0.03, 0.03))
    # side rails
    for s in (0.3, W-0.3):
        add_box(part, "Iron", (s, 0.75, -0.45), (0.04, 1.0, 0.9))
    # cornice
    add_box(part, "Concrete", (W/2, 3.05, -0.05), (W+0.1, 0.15, 0.15))
    return part

def mod_res_detail():
    part = Part()
    shell(part, "Brick", "Concrete")
    add_box(part, "Concrete", (W/2, 1.6, -0.02), (W, 0.12, 0.08))
    window_frame(part, W/2, 1.9, T/2, 1.2, 1.2)
    # curtain (plane inside)
    add_box(part, "Curtain", (W/2, 1.9, 0.15), (1.0, 1.1, 0.02))
    # AC unit
    add_box(part, "AC", (W-0.9, 2.3, -0.15), (0.6, 0.35, 0.25))
    add_box(part, "AC", (W-0.9, 2.3, -0.02), (0.55, 0.3, 0.05))
    # grill lines
    for i in range(4):
        add_box(part, "Frame", (W-0.9, 2.22+i*0.06, -0.28), (0.5, 0.02, 0.02))
    # vertical pipe
    add_cyl_y(part, "Pipe", (0.4, 0, 0.6), 0.05, 0.0, H)
    # pipe brackets
    for y in (1.0, 2.0, 3.0):
        add_box(part, "Metal", (0.4, y, 0.6+0.08), (0.12, 0.04, 0.04))
    # antenna on roof
    add_box(part, "Metal", (W/2, H+0.05, D/2), (0.04, 0.6, 0.04))
    add_box(part, "Metal", (W/2, H+0.35, D/2), (0.4, 0.03, 0.03))
    # small satellite dish
    add_box(part, "Metal", (W-0.6, H+0.1, D-0.6), (0.35, 0.05, 0.35))
    # cornice
    add_box(part, "Concrete", (W/2, 3.05, -0.05), (W+0.1, 0.15, 0.15))
    return part

def mod_roof():
    part = Part()
    shell(part, "Concrete", "Roof")
    # thicker roof slab
    add_box(part, "Roof", (W/2, H-0.05, D/2), (W+0.1, 0.1, D+0.1))
    # parapet walls
    add_box(part, "Roof", (W/2, H-0.25, 0.05), (W+0.2, 0.4, 0.12))
    add_box(part, "Roof", (W/2, H-0.25, D-0.05), (W+0.2, 0.4, 0.12))
    add_box(part, "Roof", (0.05, H-0.25, D/2), (0.12, 0.4, D))
    add_box(part, "Roof", (W-0.05, H-0.25, D/2), (0.12, 0.4, D))
    # water tank
    add_box(part, "Metal", (W/2, H+0.3, D/2), (1.2, 0.6, 1.2))
    return part

# ---------- GLB export ----------
def export_part_glb(part, out_path, name):
    buf = bytearray()
    buffer_views = []
    accessors = []
    materials = []
    mat_index = {}
    def add_view(data, target):
        while len(buf) % 4 != 0: buf.append(0)
        off = len(buf); buf.extend(data)
        buffer_views.append({"buffer":0,"byteOffset":off,"byteLength":len(data),"target":target})
        return len(buffer_views)-1
    def add_accessor(values, comp_type, typ, count, with_bounds=False):
        ncomp = {"SCALAR":1,"VEC3":3}[typ]
        fmt = {5126:"f",5125:"I"}[comp_type]
        if ncomp > 1:
            data = b"".join(struct.pack("<"+"f"*ncomp, *v) for v in values)
        else:
            data = b"".join(struct.pack("<I", v) for v in values)
        bv = add_view(data, 34962 if typ=="VEC3" else 34963)
        acc = {"bufferView":bv,"componentType":comp_type,"count":count,"type":typ}
        if with_bounds:
            mn=[min(v[i] for v in values) for i in range(ncomp)]
            mx=[max(v[i] for v in values) for i in range(ncomp)]
            acc["min"]=mn; acc["max"]=mx
        accessors.append(acc)
        return len(accessors)-1
    def mat_id(name):
        if name not in mat_index:
            m=MATS[name]
            g={"name":name,"pbrMetallicRoughness":{"baseColorFactor":list(m["color"]),"metallicFactor":m.get("metallic",0.0),"roughnessFactor":m.get("roughness",0.5)}}
            if "emissive" in m: g["emissiveFactor"]=list(m["emissive"])
            mat_index[name]=len(materials); materials.append(g)
        return mat_index[name]
    def add_part_mesh(part, name):
        prims=[]
        for mat_name in sorted(part.pos.keys()):
            P=part.pos[mat_name]; N=part.nrm[mat_name]; I=part.idx[mat_name]
            if not I: continue
            a_p=add_accessor(P,5126,"VEC3",len(P),with_bounds=True)
            a_n=add_accessor(N,5126,"VEC3",len(N))
            a_i=add_accessor(I,5125,"SCALAR",len(I))
            prims.append({"attributes":{"POSITION":a_p,"NORMAL":a_n},"indices":a_i,"material":mat_id(mat_name)})
        return {"name":name,"primitives":prims}
    meshes=[add_part_mesh(part,name)]
    nodes=[{"name":name,"mesh":0}]
    while len(buf)%4!=0: buf.append(0)
    gltf={"asset":{"version":"2.0","generator":"tabriz-gta make_modules.py"},"scene":0,"scenes":[{"name":name,"nodes":[0]}],"nodes":nodes,"meshes":meshes,"materials":materials,"accessors":accessors,"bufferViews":buffer_views,"buffers":[{"byteLength":len(buf)}]}
    js=json.dumps(gltf,separators=(",",":")).encode("utf-8")
    while len(js)%4!=0: js+=b" "
    total=12+8+len(js)+8+len(buf)
    with open(out_path,"wb") as f:
        f.write(struct.pack("<4sII",b"glTF",2,total))
        f.write(struct.pack("<I4s",len(js),b"JSON"))
        f.write(js)
        f.write(struct.pack("<I4s",len(buf),b"BIN\x00"))
        f.write(bytes(buf))
    tris=sum(len(part.idx[k])//3 for k in part.idx)
    print("Wrote %s: %d bytes, tris=%d, mats=%d"%(out_path,total,tris,len(materials)))

def main_export():
    os.makedirs(OUTDIR, exist_ok=True)
    builders = {
     "mod_ground_shop": mod_ground_shop,
     "mod_res_window": mod_res_window,
     "mod_res_balcony": mod_res_balcony,
     "mod_res_detail": mod_res_detail,
     "mod_roof": mod_roof,
    }
    for name, fn in builders.items():
        part = fn()
        export_part_glb(part, os.path.join(OUTDIR, name+".glb"), name)
    print("Modules exported.")

def render_samples():
    shop = mod_ground_shop()
    rw = mod_res_window()
    rb = mod_res_balcony()
    rd = mod_res_detail()
    roof = mod_roof()
    # 1 floor
    tris = part_to_tris(rw)
    render_scene(tris, BASE+"/preview_mod_1floor.png", eye=(7,4,9), target=(2,1.6,2))
    # 2 floors: shop + residential
    tris = part_to_tris(shop) + part_to_tris(rw, ty=H)
    render_scene(tris, BASE+"/preview_mod_2floor.png", eye=(7,5,9), target=(2,3.2,2))
    # 4 floors: shop + 3 residential + roof
    tris = (part_to_tris(shop) + part_to_tris(rw,ty=H) + part_to_tris(rb,ty=2*H)
            + part_to_tris(rd,ty=3*H) + part_to_tris(roof,ty=4*H))
    render_scene(tris, BASE+"/preview_mod_4floor.png", eye=(9,8,12), target=(2,6.4,2))
    # two buildings side by side
    tris = (part_to_tris(shop) + part_to_tris(rw,ty=H)
            + part_to_tris(shop,tx=5.0) + part_to_tris(rb,tx=5.0,ty=H))
    render_scene(tris, BASE+"/preview_mod_twobldg.png", eye=(9,6,14), target=(4.5,3.2,2))
    # close-up facade of shop
    tris = part_to_tris(shop)
    render_scene(tris, BASE+"/preview_mod_facade.png", eye=(2,1.6,-6), target=(2,1.6,2), fov=40)
    print("Samples rendered.")

# ---------- rendering helpers ----------
def part_to_tris(part, tx=0.0, ty=0.0, tz=0.0):
    tris=[]
    for mat_name in part.pos.keys():
        P=part.pos[mat_name]; I=part.idx[mat_name]
        col=MATS[mat_name]["color"][:3]
        for k in range(0,len(I),3):
            a=P[I[k]]; b=P[I[k+1]]; c=P[I[k+2]]
            tris.append(((a[0]+tx,a[1]+ty,a[2]+tz),
                        (b[0]+tx,b[1]+ty,b[2]+tz),
                        (c[0]+tx,c[1]+ty,c[2]+tz), col))
    return tris

def write_png(path, arr):
    h,w,_=arr.shape
    raw=b""
    for y in range(h):
        raw += b"\x00" + arr[y].tobytes()
    def chunk(typ,data):
        return struct.pack(">I",len(data))+typ+data+struct.pack(">I",zlib.crc32(typ+data)&0xffffffff)
    import zlib
    sig=b"\x89PNG\r\n\x1a\n"
    ihdr=struct.pack(">IIBBBBB",w,h,8,2,0,0,0)
    idat=zlib.compress(raw,9)
    with open(path,"wb") as f:
        f.write(sig); f.write(chunk(b"IHDR",ihdr)); f.write(chunk(b"IDAT",idat)); f.write(chunk(b"IEND",b""))

# need zlib
import zlib

def render_scene(tris, out_path, W=960, H=720, eye=None, target=None, fov=55.0):
    if eye is None: eye=(9.0,5.5,11.0)
    if target is None: target=(2.0,1.6,2.0)
    # view matrix (lookAt)
    import math as _m
    up=(0.0,1.0,0.0)
    f=norm(sub(target,eye))
    if abs(dot(f,up)) > 0.99:
        up=(0.0,0.0,1.0)
    s=norm(cross(f,up))
    u=cross(s,f)
    # camera basis
    # world->camera
    def dot3(a,b): return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
    # transform point to camera space
    def to_cam(p):
        v=sub(p,eye)
        return (dot3(v,s), dot3(v,u), -dot3(v,f))  # z forward positive? we'll use -dot for right-handed
    # Actually let's define z = dot(v,f) (forward positive), camera looks +z? We'll project with z>0.
    def to_cam2(p):
        v=sub(p,eye)
        return (dot3(v,s), dot3(v,u), dot3(v,f))
    aspect=W/H
    fovr=_m.radians(fov)
    fproj=1.0/_m.tan(fovr/2.0)
    # depth buffer
    zbuf=np.full((H,W), 1e9, dtype=np.float64)
    cbuf=np.zeros((H,W,3), dtype=np.float64)
    cbuf[:]= (0.18,0.20,0.24)  # background
    light=norm((0.4,0.9,0.5))
    ambient=0.32
    for tri in tris:
        v0,v1,v2,col=tri[0],tri[1],tri[2],tri[3]
        # face normal
        n=norm(cross(sub(v1,v0),sub(v2,v0)))
        diff=max(0.0,dot(n,light))
        shade=ambient+(1.0-ambient)*diff*0.85
        shcol=(col[0]*shade, col[1]*shade, col[2]*shade)
        # camera space
        c0=to_cam2(v0); c1=to_cam2(v1); c2=to_cam2(v2)
        # skip if any behind camera
        if c0[2]<=1.5 or c1[2]<=1.5 or c2[2]<=1.5:
            continue
        # project
        def proj(c):
            x=c[0]*fproj/(aspect*c[2]); 
            y=c[1]*fproj/c[2]
            # ndc to screen
            sx=(x*0.5+0.5)*W
            sy=(1.0-(y*0.5+0.5))*H
            return (sx,sy,c[2])
        p0=proj(c0); p1=proj(c1); p2=proj(c2)
        # skip triangles that project to an absurdly large area (near-plane blow-up)
        _area = abs((p1[0]-p0[0])*(p2[1]-p0[1])-(p2[0]-p0[0])*(p1[1]-p0[1]))/2.0
        if _area > W*H:
            continue
        # bounding box
        xs=[p0[0],p1[0],p2[0]]; ys=[p0[1],p1[1],p2[1]]
        minx=max(0,int(_m.floor(min(xs)))); maxx=min(W-1,int(_m.ceil(max(xs))))
        miny=max(0,int(_m.floor(min(ys)))); maxy=min(H-1,int(_m.ceil(max(ys))))
        if minx>maxx or miny>maxy: continue
        if (maxx-minx) > W or (maxy-miny) > H:
            continue
        # barycentric
        def edge(ax,ay,bx,by,px,py): return (px-ax)*(by-ay)-(py-ay)*(bx-ax)
        area=edge(p0[0],p0[1],p1[0],p1[1],p2[0],p2[1])
        if abs(area)<1e-9: continue
        for y in range(miny,maxy+1):
            for x in range(minx,maxx+1):
                px=x+0.5; py=y+0.5
                w0=edge(p1[0],p1[1],p2[0],p2[1],px,py)
                w1=edge(p2[0],p2[1],p0[0],p0[1],px,py)
                w2=edge(p0[0],p0[1],p1[0],p1[1],px,py)
                if (w0>=0 and w1>=0 and w2>=0) or (w0<=0 and w1<=0 and w2<=0):
                    b0=w0/area; b1=w1/area; b2=w2/area
                    depth=b0*p0[2]+b1*p1[2]+b2*p2[2]
                    if depth < zbuf[y,x]:
                        zbuf[y,x]=depth
                        cbuf[y,x]=shcol
    # write png
    arr=(np.clip(cbuf,0,1)*255).astype(np.uint8)
    write_png(out_path,arr)
    print("Rendered", out_path)

if __name__ == "__main__":
    main_export()
    render_samples()
