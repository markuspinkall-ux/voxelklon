#!/bin/sh
# Startet einen Server und zwei Mitspieler ohne Grafik und spielt eine kurze Partie.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25001}"; T="$(mktemp -d)"
godot --headless --path . -- --server --port="$P" --prep=60 --pause=5 --waves=1 --password=geheim > "$T/server" 2>&1 & S=$!
sleep 3
for n in A B; do
  timeout 120 godot --headless --path . -- --join="127.0.0.1:$P" --password=geheim --name=$n --bot=res://tests/netz.gd > "$T/$n" 2>&1 &
  eval "$n=$!"
done
timeout 60 godot --headless --path . -- --join="127.0.0.1:$P" --password=falsch --name=C --expect=Passwort --bot=res://tests/netz.gd > "$T/C" 2>&1; c=$?
wait "$A"; a=$?; wait "$B"; b=$?
kill "$S"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T/A" "$T/B" "$T/C" "$T/server"
# Beide müssen dieselbe Karte sehen
[ "$(grep PRUEFSUMME "$T/A")" = "$(grep PRUEFSUMME "$T/B")" ] || { echo "FEHLER  Karten unterscheiden sich"; exit 1; }
! grep -q "SCRIPT ERROR" "$T/A" "$T/B" "$T/server" && [ $((a + b + c)) -eq 0 ]
