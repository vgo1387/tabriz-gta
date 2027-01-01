import os, urllib.request, zipfile, shutil

BASE = "/workspace/chats/74531e11fcbf22df37cefaa2/tabriz-gta"
ADDONS = os.path.join(BASE, "addons")
UA = {"User-Agent": "Mozilla/5.0"}

items = [
  ("gevp.zip", "https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics/archive/9f5b191499a8cde57cf04ad1c1d8dec3ae248c73.zip"),
  ("active_ragdoll.zip", "https://github.com/DanilKhmyrov/godot-active-ragdoll/archive/dc80ee3e0a3872b22b5439fa9d9c391352406a55.zip"),
  ("shaker.zip", "https://github.com/Eneskp3441/Shaker/archive/c127bcc49416cf1f3fb4dec63aca644b3788def9.zip"),
  ("scatter.zip", "https://github.com/TranquilMarmot/protonscatter/archive/refs/heads/v4.zip"),
  ("trailrenderer.zip", "https://github.com/Hyrdaboo/TrailRenderer/archive/b08e01e2b62e4b19b2ba2cb2731f01011b624eba.zip"),
]

for name, url in items:
    dest = "/tmp/scratchpad/" + name
    if not os.path.exists(dest):
        req = urllib.request.Request(url, headers=UA)
        print("downloading", name)
        with urllib.request.urlopen(req, timeout=300) as r:
            data = r.read()
        with open(dest, "wb") as f:
            f.write(data)
        print("  size", len(data))
    with zipfile.ZipFile(dest) as z:
        for m in z.namelist():
            if "/addons/" in m:
                parts = m.split("/addons/", 1)
                if len(parts) < 2:
                    continue
                rel = parts[1]
                if rel == "":
                    continue
                target = os.path.join(ADDONS, rel)
                if m.endswith("/"):
                    os.makedirs(target, exist_ok=True)
                else:
                    os.makedirs(os.path.dirname(target), exist_ok=True)
                    with z.open(m) as src, open(target, "wb") as dst:
                        shutil.copyfileobj(src, dst)
    print("extracted", name)
print("DONE")
