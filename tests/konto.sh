#!/bin/sh
# Konten: als Gast spielen, registrieren, den Stand übernehmen, keinen Namen doppelt, auf einem zweiten Rechner weiterspielen, abmelden.
# Mit FORUM=<Adresse> gegen ein echtes, leeres Forum (Ordner forum) statt des nachgestellten.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25041}"; T="${T:-$(mktemp -d)}"; r=0
if [ -z "$FORUM" ]; then node tests/forum.mjs $((P + 1)) & F=$!; FORUM="http://127.0.0.1:$((P + 1))/forum"; fi
server() { XDG_DATA_HOME="$T/server.d" godot --headless --path . -- --server --port="$P" --forum="$1" >> "$T/server" 2>&1 & S=$!; sleep 4; }
spieler() { XDG_DATA_HOME="$T/$1.d" timeout 150 godot --headless --path . -- --adresse="127.0.0.1:$P" --bot=res://tests/konto.gd --forum="$FORUM" --schritt="$2" > "$T/$2" 2>&1; }
# Mit --join träte das Spiel sofort bei, --adresse bleibt im Menü
server aus
spieler A gast || r=1
kill "$S"; wait "$S" 2>/dev/null
server "$FORUM"
spieler C falsch || r=1
spieler A neu & a=$!
i=0; while ! grep -q "SCHRITT drin" "$T/neu" 2>/dev/null && [ $i -lt 80 ]; do sleep 1; i=$((i + 1)); done
spieler C doppelt || r=1
spieler B umzug || r=1
wait $a || r=1
spieler C stoerer & c=$!
spieler B chef || r=1
wait $c || r=1
kill "$S" $F
[ -f "$(find "$T/server.d" -name 'insel_server.dat')" ] || { echo "FEHLER  kein Spielstand"; r=1; }
set -- "$T/gast" "$T/falsch" "$T/neu" "$T/doppelt" "$T/umzug" "$T/chef" "$T/stoerer" "$T/server"
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$@"
! grep -q "SCRIPT ERROR" "$@" && [ $r -eq 0 ]
