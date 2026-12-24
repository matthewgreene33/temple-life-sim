#!/usr/bin/env bash
# Assembles the combat demo as its own tiny Godot project, so it imports in seconds and can be
# exported without the rest of the game.   demo/build.sh <out-folder>
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:?usage: demo/build.sh <out-folder>}"
mkdir -p "$out/assets/generated/disciples"
cp -r "$root/scripts" "$root/shaders" "$root/demo" "$out/"
cp -r "$root/assets/generated/palettes" "$root/assets/generated/sfx" "$out/assets/generated/"
for body in average_m broad_m; do
	cp -r "$root/assets/generated/disciples/$body" "$out/assets/generated/disciples/"
done
find "$out" -name '*.import' -delete
cat > "$out/project.godot" <<'CFG'
config_version=5

[application]
config/name="Temple Life Sim - combat demo"
run/main_scene="res://demo/combat_demo.tscn"

[display]
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="canvas_items"
window/stretch/aspect="keep"

[rendering]
renderer/rendering_method="gl_compatibility"
textures/canvas_textures/default_texture_filter=0
CFG
