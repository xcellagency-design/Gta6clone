#!/usr/bin/env bash
# Render shots in parallel: tests/shots.sh OUT_DIR shot [shot ...]   (needs a display or Xvfb)
cd "$(dirname "$0")/.."; O="$1"; shift; G="${GODOT:-godot}"; mkdir -p "$O"
E=$("$G" --headless --path . --import 2>&1 | grep -E -A1 "SCRIPT ERROR|SHADER ERROR"); [ -n "$E" ] && { echo "$E" | head -12; exit 1; }
one() { timeout "${SHOT_TIMEOUT:-170}" ${XV:-xvfb-run -a -s "-screen 0 1600x900x24"} "$G" --path . --audio-driver Dummy --fixed-fps 60 --resolution "${RES:-1280x720}" res://tests/capture.tscn -- out="$O" shot="$1" quality="${QUALITY:-1}" ${CAR:+car=$CAR} >"$O/$1.log" 2>&1; grep -hE '^shot|ERROR|WARNING|   at' "$O/$1.log" | sort | uniq -c | head -${LINES_MAX:-14}; }
export -f one; export O G; printf '%s\n' "$@" | xargs -P "${JOBS:-2}" -I{} bash -c 'one {}'
