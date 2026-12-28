#!/bin/sh
# Startet einen Server und drei Mitspieler in zwei Bündnissen: gründen, anfragen, plündern, wechseln.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25061}"; T="${T:-$(mktemp -d)}"; mkdir -p "$T"
export XDG_DATA_HOME="$T/daten"   # eigene Spielstände, die echten bleiben unberührt
godot --headless --path . -- --server --port="$P" --seed=7 > "$T/server" 2>&1 & S=$!
sleep 3
w=""
for n in A B C; do
	XDG_DATA_HOME="$T/$n.d" timeout 110 godot --headless --path . -- --join="127.0.0.1:$P" --name="$n" --bot=res://tests/buendnis.gd > "$T/$n" 2>&1 &
	w="$w $!"
done
r=0
for i in $w; do wait "$i" || r=1; done
kill "$S"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T"/A "$T"/B "$T"/C "$T"/server
! grep -q "SCRIPT ERROR" "$T"/A "$T"/B "$T"/C "$T"/server && [ $r -eq 0 ]
