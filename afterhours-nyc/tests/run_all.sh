#!/usr/bin/env bash
# Runs every headless suite, a few processes at a time. Usage: tests/run_all.sh [filter]
cd "$(dirname "$0")/.."; G="${GODOT:-godot}"; export BENCH_OUT="${BENCH_OUT:-$PWD/builds/bench}"; mkdir -p "$BENCH_OUT"; LOG="$(mktemp -d)"
JOBS=("60 unit" "120 visual" "60 world cover valley_stream" "60 world cover proving_ground" "0 world stream 45" "0 world stream 67" "60 traffic flow 90" "60 traffic crash" "60 traffic people" "60 game controls" "60 game cost" "60 game race shakedown" "60 game race central_run" "60 game race sunrise_loop" "120 vehicle rest" "120 vehicle accel" "120 vehicle topspeed" "120 vehicle brake" "120 vehicle skidpad" "120 vehicle slalom" "120 vehicle drift" "120 vehicle suspension" "120 vehicle slope" "120 vehicle wall" "120 vehicle reverse" "120 vehicle layouts" "30 vehicle fps" "60 vehicle fps" "120 vehicle fps")
run() { set -- $1; f=$1; shift; o="$LOG/$f-$(echo "$*" | tr ' ' '-').log"; timeout 170 "$G" --headless $([ "$f" = 0 ] || echo --fixed-fps "$f") --path . res://tests/runner.tscn -- "$@" >"$o" 2>&1; echo $? >"$o.rc"; }
export -f run; export G LOG
printf '%s\n' "${JOBS[@]}" | grep -E "${1:-.}" | xargs -d '\n' -P 4 -I{} bash -c 'run "{}"'
bad=0; for r in "$LOG"/*.rc; do l="${r%.rc}"; grep -hE '^\[|FAIL|SCRIPT ERROR|END|STREAM|RACE|stuck' "$l"; [ -n "$VERBOSE" ] && grep -h '  ok' "$l"; [ "$(cat "$r")" = 0 ] && ! grep -q 'SCRIPT ERROR' "$l" || { bad=$((bad+1)); echo "^^ $(basename "$l") rc=$(cat "$r")"; }; done
e=$(grep -h '  END' "$LOG"/*fps.log 2>/dev/null | sort -u | wc -l); [ "$e" -gt 1 ] && { echo "FAIL frame-rate dependence: end states differ"; bad=$((bad+1)); }
echo "suites failed: $bad   logs: $LOG"; exit $bad
