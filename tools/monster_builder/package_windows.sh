#!/usr/bin/env bash
# Assemble the Windows Monster Builder folder (no Python install needed on the player's PC).
#   tools/monster_builder/package_windows.sh OUT_DIR PYTHON_DIR DLL_DIR
# PYTHON_DIR: the "tools" folder of the nuget "python" package (3.12, Windows x64) with numpy, scipy,
#             pillow and threadpoolctl Windows wheels unzipped into Lib/site-packages, plus wgpu,
#             cffi, pycparser and rendercanvas for the GPU Serpent renderer (without them it uses the CPU).
# DLL_DIR:    the engines' raymarch.c files cross-compiled with x86_64-w64-mingw32-gcc, named the way
#             each engine looks for them (tortoise_raymarch_<sha1[:12]>_0.so, mantis_raymarch_<sha1[:12]>_0.so,
#             and the cats' and apes' ape_raymarch_<sha1[:12]>.so).
set -euo pipefail
OUT=$1; PY=$2; DLL=$3
REPO=$(cd "$(dirname "$0")/../.." && pwd)
MB="$OUT/MonsterBuilder"
rm -rf "$MB"; mkdir -p "$MB/app/engines" "$MB/app/dll"
cp -r "$PY" "$MB/python"
cp "$REPO"/tools/monster_builder/{monster_builder.py,animals.py,chimera.py,add_battle_depth.py,season_beasts.py,creatures.py,chimera_parts.py,toy.py,fastpool.py,featured_chimeras.json,ui.html,toy.js,person.png,game_data.json} "$MB/app/"
cp "$DLL"/*.so "$MB/app/dll/"
mkdir -p "$MB/app/perf"; cp "$REPO"/tools/monster_builder/perf/*.py "$MB/app/perf/"
# "Benchmark.bat": times this PC and writes MonsterBuilder/app/benchmark.json.
printf '@echo off\r\ncd /d "%%~dp0MonsterBuilder\\app"\r\n"..\\python\\python.exe" perf\\bench.py\r\npause\r\n' > "$OUT/Benchmark.bat"
copy_engine() { cp -r "$1" "$MB/app/engines/$2"; find "$MB/app/engines/$2" -name __pycache__ -prune -exec rm -rf {} +; }
copy_engine "$REPO/docs/art/tortoise/rim_finished" tortoise
copy_engine "$REPO/docs/art/mantis/restored" mantis
copy_engine "$REPO/tools/monster_builder/engines/serpent" serpent
copy_engine "$REPO/docs/art/tiger" tiger
copy_engine "$REPO/docs/art/ape" ape
copy_engine "$REPO/docs/art/crane" crane
rm -rf "$MB/app/engines/crane/review"
cp -r "$REPO/tools/monster_builder/shared_materials" "$MB/app/"
find "$MB/app/shared_materials" -name __pycache__ -prune -exec rm -rf {} +
# The exact Windows Serpent renderer is checked in with its matching C source.
test -f "$MB/app/engines/serpent/reference/raymarch.dll"
mkdir -p "$MB/app/engines/palettes"
cp "$REPO"/assets/generated/palettes/palettes.{png,json} "$MB/app/engines/palettes/"
# "Monster Builder.exe": a small launcher for the Python above (needs mingw-w64 to build).
x86_64-w64-mingw32-gcc -O2 -municode -s "$REPO/tools/monster_builder/launcher.c" -o "$OUT/Monster Builder.exe"
echo "Monster Builder packaged in $MB"

