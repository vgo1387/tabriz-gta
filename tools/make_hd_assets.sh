#!/usr/bin/env bash
# Rebuilds the runtime HD assets in assets/hd from the Poly Haven 4K sources.
# Godot never imports these files (assets/hd/.gdignore); scripts/city.gd decodes them at runtime.
#
# Sources (Poly Haven, CC0):
#   https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/<set>/<set>_Color.jpg
#   ... _NormalGL.jpg, _Roughness.jpg
#   https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/kloofendal_48d_partly_cloudy_4k.hdr
#
# Notes:
#   - 1K is used instead of 4K to keep VRAM low on Intel HD 620 (about 100 MB total).
#   - JPEG must be 4:2:0 (yuvj420p). Godot 4.3 jpegd fails on 4:4:4 JPEGs.
#   - The HDR header is rewritten because Godot warns about GAMMA/PRIMARIES/SOFTWARE keys.
set -euo pipefail
FFMPEG="${FFMPEG:-ffmpeg}"
HD="$(cd "$(dirname "$0")/.." && pwd)/assets/hd"
SETS="Asphalt026C_4K-JPG Bricks075A_4K-JPG Concrete034_4K-JPG Plaster001_4K-JPG Tiles101_4K-JPG"
mkdir -p "$HD/1k" "$HD/src"
for set in $SETS; do
  for map in Color NormalGL Roughness; do
    name="${set}_${map}.jpg"
    curl -fsSL -o "$HD/src/$name" "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/4k/$set/$name"
    "$FFMPEG" -loglevel error -y -i "$HD/src/$name" -vf "scale=1024:1024:flags=lanczos" -pix_fmt yuvj420p -q:v 3 "$HD/1k/$name"
  done
done
curl -fsSL -o "$HD/src/sky_4k.hdr" "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/4k/kloofendal_48d_partly_cloudy_4k.hdr"
"$FFMPEG" -loglevel error -y -i "$HD/src/sky_4k.hdr" -vf "scale=2048:1024:flags=lanczos" -pix_fmt gbrpf32le "$HD/sky_2k_raw.hdr"
python3 - "$HD/sky_2k_raw.hdr" "$HD/sky_2k.hdr" <<'PY'
import sys
src, dst = sys.argv[1], sys.argv[2]
d = open(src, 'rb').read()
i = d.index(b'\n\n')
head = [l for l in d[:i].decode('latin1').split('\n') if l.startswith('#?') or l.startswith('FORMAT=')]
res_end = d.index(b'\n', i + 2)
res = d[i + 2:res_end].decode('latin1')
open(dst, 'wb').write(('\n'.join(head) + '\n\n' + res + '\n').encode('latin1') + d[res_end + 1:])
PY
rm -f "$HD/sky_2k_raw.hdr"
rm -rf "$HD/src"
