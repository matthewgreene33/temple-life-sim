#!/usr/bin/env bash
# Headless checks: import the project, parse every script, run the tests.
# Fails if any step fails OR if Godot printed any script/engine error.
#   GODOT=/path/to/godot tests/run.sh [--filter=season]
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
status=0

echo "== Import"
timeout 1200 "$GODOT" --headless --path . --import 2>&1 | tee -a "$LOG" || status=1

echo "== Parse scripts"
MANIFEST="$(mktemp)"
git ls-files '*.gd' | grep -vE '^tests/(run_tests|check_scripts)\.gd$' > "$MANIFEST"
if [ "${PARSE_ISOLATED:-0}" = 1 ]; then
  # Optional independent-process check for diagnosing cached/global dependencies.
  while IFS= read -r f; do
    out="$(timeout 60 "$GODOT" --headless --path . --check-only --script "res://$f" 2>&1)" || { echo "PARSE FAIL $f"; status=1; }
    echo "$out" | grep -v '^Godot Engine' | grep -v '^$' | tee -a "$LOG"
  done < "$MANIFEST"
else
  # Loading every tracked GDScript compiles it without running its instance.
  # Avoid hundreds of repeated engine startups in the ordinary gate.
  timeout 1200 "$GODOT" --headless --path . -s res://tests/check_scripts.gd -- --manifest="$MANIFEST" 2>&1 | tee -a "$LOG" || status=1
fi
rm -f "$MANIFEST"

echo "== Boot the main scene for 600 frames"
timeout 300 "$GODOT" --headless --path . --quit-after 600 2>&1 | tee -a "$LOG" || status=1

echo "== Tests"
timeout 2700 "$GODOT" --headless --path . -s res://tests/run_tests.gd -- "$@" 2>&1 | tee -a "$LOG"
[ "${PIPESTATUS[0]}" -eq 0 ] || status=1

if grep -qE 'SCRIPT ERROR|^ERROR:|Parse Error|Failed to load script' "$LOG"; then
  echo
  echo "Godot reported errors:"
  grep -nE -A2 'SCRIPT ERROR|^ERROR:|Parse Error|Failed to load script' "$LOG" | head -60
  status=1
fi
rm -f "$LOG"
[ $status -eq 0 ] && echo "ALL CHECKS PASSED" || echo "CHECKS FAILED"
exit $status
