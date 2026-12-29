#!/bin/sh
# Startet einen Server und zwei Bündnisse vor der Seemonster-Zone. A hat ein bewaffnetes Schiff, B wartet.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25291}"; T="${T:-$(mktemp -d)}"; mkdir -p "$T"
export XDG_DATA_HOME="$T/daten"   # eigene Spielstände, die echten bleiben unberührt
godot --headless --path . -- --server --port="$P" --schiff --zone --seed=7 > "$T/server" 2>&1 & S=$!
sleep 3
zuerst() { i=0; while ! grep -q "^Beigetreten" "$T/server" && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done; }
for n in A B; do
	XDG_DATA_HOME="$T/$n.d" timeout 230 godot --headless --path . -- --join="127.0.0.1:$P" --name="$n" --bot=res://tests/seemonster_netz.gd > "$T/$n" 2>&1 &
	[ $n = A ] && a=$! || b=$!
	zuerst
done
r=0
wait $a || r=1; wait $b || r=1
kill "$S"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T"/A "$T"/B "$T"/server
! grep -q "SCRIPT ERROR" "$T"/A "$T"/B "$T"/server && [ $r -eq 0 ]
