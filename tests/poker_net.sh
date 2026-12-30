#!/bin/sh
set -u
cd "$(dirname "$0")/.." || exit 1
T="${T:-$(mktemp -d)}"
P="${1:-25283}"
echo "Logs: $T"
pids=""
cleanup(){ for n in $pids; do kill "$n" 2>/dev/null || true; done; }
trap cleanup EXIT INT TERM
XDG_DATA_HOME="$T/server-data" timeout 220 godot --headless --path . -- --server --forum=aus --frisch --port="$P" --seed=7 --bot=res://tests/poker_net.gd > "$T/server" 2>&1 &
s=$!; pids="$s"
sleep 2
for n in A B C D; do
  if [ "$n" = A ] && [ "${POKER_GRAPHICAL:-0}" = 1 ]; then
    XDG_DATA_HOME="$T/$n-data" timeout 215 godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 1280x720 --max-fps 20 -- --join="127.0.0.1:$P" --name="$n" --shot="$T/poker.png" --bot=res://tests/poker_net.gd > "$T/$n" 2>&1 &
  else
    XDG_DATA_HOME="$T/$n-data" timeout 215 godot --headless --path . -- --join="127.0.0.1:$P" --name="$n" --bot=res://tests/poker_net.gd > "$T/$n" 2>&1 &
  fi
  pids="$pids $!"
  sleep .5
done
r=0
for n in $pids; do wait "$n" || r=1; done
grep -hE '^ok |^FEHLER|^ERGEBNIS|SCRIPT ERROR|Parse Error' "$T"/server "$T"/A "$T"/B "$T"/C "$T"/D || true
! grep -qE 'SCRIPT ERROR|Parse Error|^FEHLER' "$T"/server "$T"/A "$T"/B "$T"/C "$T"/D && [ "$r" -eq 0 ]
