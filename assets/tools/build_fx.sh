#!/usr/bin/env bash
# Hit effects for the combat view, rendered from pixelfx (MIT, https://github.com/patch-gg/pixelfx).
#   PIXELFX=/path/to/pixelfx assets/tools/build_fx.sh
# Writes assets/generated/fx/<name>.png (sprite grid) + <name>.json (frame size, count, columns, fps, pivot).
set -euo pipefail
cd "$(dirname "$0")/../.."
DEST="$PWD/assets/generated/fx"
TMP="$(mktemp -d)"
cd "${PIXELFX:?set PIXELFX to a pixelfx checkout}"
pal() { node -e "import('./src/core/color.js').then(m=>console.log(JSON.stringify({palette:m.PAL['$1']})))"; }
fx() {  # name effect-id options
  node tools/render.mjs "$2" --sheet --fps 20 --bg none --opts "$3" --out "$TMP/$1" >/dev/null
  python3 - "$TMP/$1/$2" "$(basename "$2")" "$DEST/$1" <<'PY'
import json, shutil, sys
src, base, dest = sys.argv[1:]
m = json.load(open(f"{src}/{base}.json"))["meta"]["pixelfx"]
shutil.copy(f"{src}/{base}.png", dest + ".png")
json.dump({"effect": m["id"], "fps": m["fps"], "frames": m["frames"], "size": m["frameSize"],
           "pivot": m["pivot"], "columns": m["columns"]}, open(dest + ".json", "w"), indent=1)
PY
}
fx bruise   impacts/blunt-hit   '{}'
fx cut      impacts/hit-spark   "$(pal metal)"
fx burn     impacts/hit-spark   "$(pal fire)"
fx jade     impacts/hit-spark   "$(pal heal)"
fx chill    impacts/crit-hit    "$(pal ice)"
fx internal impacts/crit-hit    "$(pal arcane)"
fx crit     impacts/crit-hit    '{}'
fx thunder  lightning/zap-hit   '{}'
fx poison   nature/acid-splash  '{}'
fx drain    shadow/life-steal   '{}'
fx parry    impacts/parry       '{}'
fx slash    melee/sword-slash   '{}'
cp LICENSE "$DEST/PIXELFX_LICENSE.txt"
rm -rf "$TMP"
