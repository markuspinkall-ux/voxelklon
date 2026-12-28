#!/bin/sh
# Startet einen Server und zwei Mitspieler: A erlegt den Kraken, hisst eine eigene Flagge, B sieht sie und kommt ins Bündnis.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25081}"; T="${T:-$(mktemp -d)}"; mkdir -p "$T"
export XDG_DATA_HOME="$T/daten"   # eigene Spielstände, die echten bleiben unberührt
godot --headless --path . -- --server --port="$P" --seed=7 > "$T/server" 2>&1 & S=$!
sleep 3
w=""
for n in A B; do
	XDG_DATA_HOME="$T/$n.d" timeout 170 godot --headless --path . -- --join="127.0.0.1:$P" --name="$n" --bot=res://tests/flagge.gd > "$T/$n" 2>&1 &
	w="$w $!"
	i=0; while ! grep -q "^Beigetreten" "$T/server" && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
done
r=0
for i in $w; do wait "$i" || r=1; done
kill "$S"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T"/A "$T"/B "$T"/server
! grep -q "SCRIPT ERROR" "$T"/A "$T"/B "$T"/server && [ $r -eq 0 ]
