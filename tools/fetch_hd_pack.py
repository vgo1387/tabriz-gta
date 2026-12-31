#!/usr/bin/env python3
"""Download and prepare the HD asset pack for Tabriz GTA.

Sources (all CC0):
- ambientCG 4K-JPG PBR materials  https://ambientcg.com
- Poly Haven 8K HDRI sky          https://polyhaven.com

Layout:
  assets/hd/4k/<Set>/<Set>_{Color,NormalGL,Roughness,AmbientOcclusion}.jpg  (masters, used by Ultra)
  assets/hd/1k/<Set>/<Set>_{Color,NormalGL,Roughness,AmbientOcclusion}.jpg  (runtime High / Low)
  assets/hd/sky/sky_2k.hdr, sky_8k.hdr

Commands:
  fetch_hd_pack.py dl [target_bytes]   download sets in priority order up to target_bytes of masters
  fetch_hd_pack.py low                 create the 1K runtime copies from the 4K masters
  fetch_hd_pack.py zip <out.zip>       build the release zip (stored, no compression)
  fetch_hd_pack.py status              show current sizes
"""
import concurrent.futures
import os
import shutil
import subprocess
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HD = os.path.join(ROOT, "assets", "hd")
DIR4 = os.path.join(HD, "4k")
DIR1 = os.path.join(HD, "1k")
SKY = os.path.join(HD, "sky")
TMP = "/tmp/tabriz_hd"
FFMPEG = "/opt/freebuff/ffmpeg/bin/ffmpeg"
if not os.path.exists(FFMPEG):
    FFMPEG = "ffmpeg"

# Order matters: the list is consumed top to bottom until the byte target is reached.
SETS = [
    # facades (modern + older Tabriz look)
    "Facade001", "Facade021A", "Facade022A", "Facade024A", "Facade018A",
    # brick walls
    "Bricks075A", "Bricks084", "Bricks003", "Bricks094", "Bricks085",
    # plaster walls
    "Plaster001", "Plaster002", "Plaster007",
    # concrete
    "Concrete034", "Concrete036", "Concrete048",
    # glazed tiles
    "Tiles040", "Tiles074", "Tiles107", "Tiles078",
    # road surfaces
    "Asphalt026C", "Asphalt019", "Road006",
    # sidewalks / paving
    "PavingStones136", "PavingStones138",
    # roofs
    "RoofingTiles013A", "RoofingTiles006", "RoofingTiles001",
    # metal / wood / marble / signs
    "Metal032", "Metal049A",
    "Wood049", "Wood092",
    "Marble014", "Travertine009",
    "Sign027A", "Sign028A",
    "Rock030", "Sign032A", "Grass004", "Ground003", "Tiles093",
]

KEEP_MAPS = ["Color", "NormalGL", "Roughness", "AmbientOcclusion", "Opacity"]
URL = "https://ambientcg.com/get?file={}_4K-JPG.zip"

SKY_URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/8k/kloofendal_48d_partly_cloudy_8k.hdr"


def set_size(path):
    total = 0
    if not os.path.isdir(path):
        return 0
    for root, _dirs, files in os.walk(path):
        for f in files:
            total += os.path.getsize(os.path.join(root, f))
    return total


def download_zip(asset_id):
    os.makedirs(TMP, exist_ok=True)
    zpath = os.path.join(TMP, asset_id + ".zip")
    if not os.path.exists(zpath):
        tmp = zpath + ".part"
        req = urllib.request.Request(URL.format(asset_id), headers={"User-Agent": "tabriz-gta-pack/1.0"})
        with urllib.request.urlopen(req, timeout=180) as r, open(tmp, "wb") as f:
            shutil.copyfileobj(r, f, 1024 * 256)
        os.replace(tmp, zpath)
    return zpath


def extract_maps(asset_id, zpath):
    out = os.path.join(DIR4, asset_id)
    if os.path.isdir(out) and os.path.exists(os.path.join(out, asset_id + "_Color.jpg")):
        return True
    os.makedirs(out, exist_ok=True)
    found = 0
    with zipfile.ZipFile(zpath) as z:
        for name in z.namelist():
            base = os.path.basename(name)
            if not base.lower().endswith(".jpg"):
                continue
            for m in KEEP_MAPS:
                if base.endswith("_" + m + ".jpg"):
                    dst = os.path.join(out, asset_id + "_" + m + ".jpg")
                    with z.open(name) as src, open(dst, "wb") as w:
                        shutil.copyfileobj(src, w)
                    found += 1
                    break
    return found > 0


def cmd_dl(target):
    todo = [s for s in SETS if not os.path.exists(os.path.join(DIR4, s, s + "_Color.jpg"))]
    print("sets to download:", len(todo), "current 4k bytes:", set_size(DIR4), "target:", target)
    i = 0
    while i < len(todo) and set_size(DIR4) < target:
        batch = todo[i:i + 4]
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            paths = list(ex.map(download_zip, batch))
        for aid, zp in zip(batch, paths):
            ok = extract_maps(aid, zp)
            os.remove(zp)
            print(("ok   " if ok else "FAIL ") + aid, "masters:", set_size(DIR4) // 1000000, "MB", flush=True)
        i += 4
    print("done. 4k total:", set_size(DIR4))


def fetch_sky():
    os.makedirs(SKY, exist_ok=True)
    for name, url in (("sky_8k.hdr", SKY_URL),):
        dst = os.path.join(SKY, name)
        if os.path.exists(dst):
            continue
        req = urllib.request.Request(url, headers={"User-Agent": "tabriz-gta-pack/1.0"})
        with urllib.request.urlopen(req, timeout=300) as r, open(dst + ".part", "wb") as f:
            shutil.copyfileobj(r, f, 1024 * 256)
        os.replace(dst + ".part", dst)
        print("sky", name, os.path.getsize(dst) // 1000000, "MB")
    # keep the small 2K sky next to the 8K master
    old = os.path.join(HD, "sky_2k.hdr")
    dst2 = os.path.join(SKY, "sky_2k.hdr")
    if os.path.exists(old) and not os.path.exists(dst2):
        shutil.move(old, dst2)


def cmd_low():
    os.makedirs(DIR1, exist_ok=True)
    if not os.path.isdir(DIR4):
        print("no 4k masters")
        return
    n = 0
    for aid in sorted(os.listdir(DIR4)):
        src_dir = os.path.join(DIR4, aid)
        dst_dir = os.path.join(DIR1, aid)
        os.makedirs(dst_dir, exist_ok=True)
        for f in sorted(os.listdir(src_dir)):
            if not f.endswith(".jpg"):
                continue
            src = os.path.join(src_dir, f)
            dst = os.path.join(dst_dir, f)
            if os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
                continue
            subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", src,
                            "-vf", "scale=1024:1024:flags=lanczos", "-q:v", "3",
                            "-pix_fmt", "yuvj420p", dst], check=True)
            n += 1
    print("1k files created:", n, "1k total MB:", set_size(DIR1) // 1000000)


def cmd_zip(out_path):
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    if os.path.exists(out_path):
        os.remove(out_path)
    # stored (no compression): JPG/HDR files do not shrink, keeps the zip fast to build
    subprocess.run(["zip", "-0", "-r", "-q", out_path, "assets/hd/4k", "assets/hd/1k",
                    "assets/hd/sky", "assets/hd/.gdignore"], cwd=ROOT, check=True)
    print("zip:", out_path, os.path.getsize(out_path), "bytes", os.path.getsize(out_path) / 1e9, "GB")


def cmd_status():
    for d in (DIR4, DIR1, SKY):
        print(d, set_size(d) // 1000000, "MB")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "dl":
        fetch_sky()
        cmd_dl(int(sys.argv[2]) if len(sys.argv) > 2 else 1_900_000_000)
    elif cmd == "low":
        cmd_low()
    elif cmd == "zip":
        cmd_zip(sys.argv[2])
    else:
        cmd_status()
