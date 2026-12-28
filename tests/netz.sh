#!/bin/sh
# Startet einen Server und Mitspieler ohne Grafik: sammeln, bauen, jagen, Serverneustart mit Spielstand.
# Daneben prüft ein weiterer Mitspieler, ob er einen Serverausfall von selbst übersteht.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25001}"; Q=$((P + 1)); T="${T:-$(mktemp -d)}"
export XDG_DATA_HOME="$T/daten"   # eigene Spielstände, die echten bleiben unberührt
spieler() { n=$1; q=$2; b=$3; shift 3; XDG_DATA_HOME="$T/$n.d" timeout 100 godot --headless --path . -- --join="127.0.0.1:$q" --name="$n" "$@" --bot="res://tests/$b.gd" > "$T/$n$X" 2>&1; }
haupt() { godot --headless --path . -- --server --port="$P" --password=geheim >> "$T/server" 2>&1 & S=$!; }
server() { XDG_DATA_HOME="$T/daten2" godot --headless --path . -- --server --port="$Q" > "$T/server2" 2>&1 & S2=$!; }
# A kommt zuerst und bekommt die Insel in der Mitte, darauf bauen die Prüfungen auf
zuerst() { i=0; while ! grep -q "^Beigetreten" "$T/server" && [ $i -lt 300 ]; do sleep 0.1; i=$((i + 1)); done; }
: > "$T/V"   # muss es schon geben, wenn warte zum ersten Mal hineinsieht
warte() { i=0; while [ "$(grep -c "^SERVER" "$T/V")" -lt "$1" ] && [ $i -lt 700 ]; do sleep 0.1; i=$((i + 1)); done; }
haupt; sleep 3
spieler A "$P" netz --password=geheim & a=$!
zuerst
spieler B "$P" netz --password=geheim & b=$!
spieler C "$P" netz --password=falsch --expect=Passwort & c=$!
spieler V "$Q" verbindung --ohne & v=$!
r=0
( : ) ; warte 1; server; warte 2; kill -9 "$S2"; warte 3; server
for n in $a $b $c $v; do wait "$n" || r=1; done
# Neustart wie beim Update: der Stand muss danach noch da sein
kill "$S"; wait "$S" 2>/dev/null; haupt; sleep 3
X=2 spieler A "$P" netz --password=geheim --zurueck || r=1
kill "$S" "$S2"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T"/A "$T"/A2 "$T"/B "$T"/C "$T"/V "$T"/server "$T"/server2
# Beide müssen dieselbe Insel sehen
[ "$(grep PRUEFSUMME "$T/A")" = "$(grep PRUEFSUMME "$T/B")" ] || { echo "FEHLER  Inseln unterscheiden sich"; exit 1; }
! grep -q "SCRIPT ERROR" "$T"/A "$T"/A2 "$T"/B "$T"/C "$T"/V "$T"/server "$T"/server2 && [ $r -eq 0 ]
