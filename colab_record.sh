#!/bin/bash
# after any Colab reset: rebuilds the environment, runs the game and records a video
set -e
apt-get -qq install -y unzip xvfb ffmpeg >/dev/null 2>&1
wget -q https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip -O /content/g.zip
unzip -oq /content/g.zip -d /content/godot && chmod +x /content/godot/*
rm -rf /content/tabriz-gta
git clone -q --depth 1 https://github.com/vgo1387/tabriz-gta.git /content/tabriz-gta
/content/godot/Godot_v4.8-stable_linux.x86_64 --headless --path /content/tabriz-gta --import 2>&1 | tail -3 || true
cd /content/tabriz-gta
timeout 240 xvfb-run -a -s "-screen 0 1280x720x24" /content/godot/Godot_v4.8-stable_linux.x86_64 --path /content/tabriz-gta --rendering-method gl_compatibility --write-movie /content/out.avi --fixed-fps 30 --quit-after 300 --resolution 1280x720 2>&1 | tail -12 || true
ffmpeg -y -loglevel error -i /content/out.avi -c:v libx264 -pix_fmt yuv420p -crf 23 -preset veryfast /content/tabriz_colab.mp4
curl -s -H "Authorization: Bearer $GOFILE_TOKEN" -F "file=@/content/tabriz_colab.mp4" https://upload.gofile.io/uploadfile
