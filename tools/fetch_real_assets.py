#!/usr/bin/env python3
import json, os, urllib.request, zipfile, shutil, time

BASE = "/workspace/chats/74531e11fcbf22df37cefaa2/tabriz-gta"
UA = {"User-Agent": "Mozilla/5.0"}

MINT_SLUGS = ["abandoned-apartment-building","apartment-building-cutaway","apartment-tower-block","art-deco-apartment-building","brick-apartment-building","egyptian-apartment-building","garden-apartment-complex","hong-kong-apartment-tower","indian-apartment-building","italian-apartment-building","japanese-apartment-building","korean-villa-apartment-building","modern-apartment-building","parisian-apartment-building","residential-building","small-apartment-building","soviet-panel-apartment-block","stucco-apartment-building","turkish-apartment-building"]

POLYHAVEN = ["brick_wall_001","brick_wall_003","byzantine_stone_wall","beige_wall_001","blue_plaster_wall","blue_plaster_weathered","brushed_concrete","anti_slip_concrete","asphalt_01","asphalt_04","brick_pavement","clay_roof_tiles_02","metal_plate","concrete_tile_facade","marble_01"]

def download(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        print("skip (exists):", os.path.basename(dest))
        return True
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(url, headers=UA)
    try:
        with urllib.request.urlopen(req, timeout=180) as r:
            data = r.read()
        with open(dest, "wb") as f:
            f.write(data)
        print("ok", os.path.getsize(dest), os.path.basename(dest))
        return True
    except Exception as e:
        print("FAIL", url, str(e)[:120])
        return False

def main():
    mint_dir = os.path.join(BASE, "assets", "buildings", "real", "mint")
    os.makedirs(mint_dir, exist_ok=True)
    for slug in MINT_SLUGS:
        url = "https://mint.gg/free-3d-models/download/" + slug
        dest = os.path.join(mint_dir, slug + ".glb")
        download(url, dest)
        time.sleep(0.2)

    vinish_dir = os.path.join(BASE, "assets", "buildings", "real", "vinish")
    os.makedirs(vinish_dir, exist_ok=True)
    zip_path = "/tmp/scratchpad/vinish.zip"
    if os.path.exists(zip_path):
        with zipfile.ZipFile(zip_path) as z:
            for name in z.namelist():
                if name.endswith(".glb"):
                    base = os.path.basename(name)
                    out = os.path.join(vinish_dir, base)
                    if not os.path.exists(out):
                        with z.open(name) as src, open(out, "wb") as dst:
                            shutil.copyfileobj(src, dst)
                        print("extracted", base)

    tex_root = os.path.join(BASE, "assets", "textures", "polyhaven")
    os.makedirs(tex_root, exist_ok=True)
    for asset in POLYHAVEN:
        files_url = "https://api.polyhaven.com/files/" + asset
        req = urllib.request.Request(files_url, headers=UA)
        try:
            info = json.load(urllib.request.urlopen(req, timeout=60))
        except Exception as e:
            print("files FAIL", asset, str(e)[:120])
            continue
        adir = os.path.join(tex_root, asset)
        os.makedirs(adir, exist_ok=True)
        mapping = {"Diffuse": "diffuse", "nor_gl": "normal", "Rough": "roughness", "AO": "ao"}
        for ph_key, our_name in mapping.items():
            if ph_key not in info:
                continue
            res = info[ph_key].get("1k", {}) or info[ph_key].get("2k", {})
            jpg = res.get("jpg")
            if not jpg:
                continue
            dest = os.path.join(adir, our_name + ".jpg")
            download(jpg["url"], dest)

    credits = """# Real assets credits

## Mint (CC0)
19 apartment buildings, CC0, from https://mint.gg/free-3d-models/
Downloaded into assets/buildings/real/mint/. No attribution required (CC0).

## Vinish.Dev (CC BY 4.0)
12 apartment buildings, CC BY 4.0.
\"Apartment Buildings\" by vinish.dev (https://vinish.dev/free-3d-models/apartment-buildings/), CC BY 4.0
Downloaded into assets/buildings/real/vinish/. Credit line above must be kept.

## Poly Haven (CC0)
PBR textures (diffuse, normal GL, roughness, AO) from https://polyhaven.com, CC0.
Downloaded into assets/textures/polyhaven/. No attribution required (CC0).
AmbientCG used as backup source (CC0).

## OpenStreetMap
City layout (buildings, roads) from OpenStreetMap contributors, ODbL 1.0.
data/tabriz_city.json, data/tabriz_meta.json.
"""
    with open(os.path.join(BASE, "assets", "CREDITS_REAL_ASSETS.md"), "w") as f:
        f.write(credits)
    print("ALL DONE")

if __name__ == "__main__":
    main()
