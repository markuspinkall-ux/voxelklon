#!/bin/sh
cd "$(dirname "$0")/.." || exit 1
T="${T:-$(mktemp -d)}"; P="${1:-25291}"
echo "Logs: $T"
pids=""
cleanup(){ for n in $pids; do kill "$n" 2>/dev/null || true; done; }
trap cleanup EXIT INT TERM
XDG_DATA_HOME="$T/server-data" timeout 100 godot --headless --path . -- --server --forum=aus --frisch --port="$P" --seed=7 --bot=res://tests/admin_animals_net.gd > "$T/server" 2>&1 &
pids="$!"
sleep 2
for n in A B; do
 XDG_DATA_HOME="$T/$n-data" timeout 95 godot --headless --path . -- --join="127.0.0.1:$P" --name="$n" --bot=res://tests/admin_animals_net.gd > "$T/$n" 2>&1 &
 pids="$pids $!"
done
r=0
for n in $pids; do wait "$n" || r=1; done
grep -hE '^ok |^FEHLER|^ERGEBNIS|SCRIPT ERROR' "$T"/server "$T"/A "$T"/B
! grep -qE 'SCRIPT ERROR|^FEHLER' "$T"/server "$T"/A "$T"/B && [ "$r" -eq 0 ]
