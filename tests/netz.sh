#!/bin/sh
# Startet einen Server und Mitspieler ohne Grafik und spielt eine kurze Partie.
# Daneben prüft ein weiterer Mitspieler, ob er einen Serverausfall von selbst übersteht.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25001}"; Q=$((P + 1)); T="$(mktemp -d)"
spieler() { timeout 150 godot --headless --path . -- --join="127.0.0.1:$2" --name="$1" "$3" --bot="res://tests/$4.gd" > "$T/$1" 2>&1; }
server() { godot --headless --path . -- --server --port="$Q" > "$T/server2" 2>&1 & S2=$!; }
warte() { i=0; while [ "$(grep -c "^SERVER" "$T/V" 2>/dev/null)" -lt "$1" ] && [ $i -lt 700 ]; do sleep 0.1; i=$((i + 1)); done; }
godot --headless --path . -- --server --port="$P" --prep=60 --pause=5 --waves=1 --password=geheim > "$T/server" 2>&1 & S=$!
sleep 3
spieler A "$P" --password=geheim netz & a=$!
spieler B "$P" --password=geheim netz & b=$!
timeout 60 godot --headless --path . -- --join="127.0.0.1:$P" --password=falsch --name=C --expect=Passwort --bot=res://tests/netz.gd > "$T/C" 2>&1 & c=$!
spieler V "$Q" --ohne verbindung & v=$!
warte 1; server
warte 2; kill -9 "$S2"
warte 3; server
r=0
for n in $a $b $c $v; do wait "$n" || r=1; done
kill "$S" "$S2"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T/A" "$T/B" "$T/C" "$T/V" "$T/server" "$T/server2"
# Beide müssen dieselbe Karte sehen
[ "$(grep PRUEFSUMME "$T/A")" = "$(grep PRUEFSUMME "$T/B")" ] || { echo "FEHLER  Karten unterscheiden sich"; exit 1; }
! grep -q "SCRIPT ERROR" "$T/A" "$T/B" "$T/C" "$T/V" "$T/server" "$T/server2" && [ $r -eq 0 ]
