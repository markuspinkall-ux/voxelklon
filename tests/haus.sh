#!/bin/sh
# Hausbau auf einem Server: A passt ein Wandstück ein, B sieht nach einem Neustart des Servers genau dieselbe Form.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25091}"; T="${T:-$(mktemp -d)}"; mkdir -p "$T"
export XDG_DATA_HOME="$T/daten"   # eigene Spielstände, die echten bleiben unberührt
r=0
for n in A B; do
	godot --headless --path . -- --server --port="$P" --seed=7 --bot=res://tests/haus_netz.gd $z > "$T/server$n" 2>&1 & S=$!
	sleep 3
	XDG_DATA_HOME="$T/$n.d" timeout 100 godot --headless --path . -- --join="127.0.0.1:$P" --name="$n" --bot=res://tests/haus_netz.gd > "$T/$n" 2>&1 || r=1
	kill "$S"; wait "$S" 2>/dev/null
	z="--zurueck"
done
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T"/A "$T"/B "$T"/serverA "$T"/serverB
[ -n "$(grep FORM "$T/A")" ] && [ "$(grep FORM "$T/A")" = "$(grep FORM "$T/B")" ] || { echo "FEHLER  A und B sehen verschiedene Formen"; exit 1; }
! grep -q "SCRIPT ERROR" "$T"/A "$T"/B "$T"/serverA "$T"/serverB && [ $r -eq 0 ]
