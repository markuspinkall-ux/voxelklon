#!/bin/sh
# Konten: als Gast spielen, registrieren, den Stand übernehmen, keinen Namen doppelt, auf einem zweiten Rechner weiterspielen, abmelden.
# Mit FORUM=<Adresse> gegen ein echtes, leeres Forum (Ordner forum) statt des nachgestellten.
cd "$(dirname "$0")/.." || exit 1
P="${1:-25041}"; T="${T:-$(mktemp -d)}"; r=0
if [ -z "$FORUM" ]; then node tests/forum.mjs $((P + 1)) & F=$!; FORUM="http://127.0.0.1:$((P + 1))/forum"; fi
server() { XDG_DATA_HOME="$T/server.d" godot --headless --path . -- --server --port="$P" --forum="$1" >> "$T/server" 2>&1 & S=$!; sleep 4; }
spieler() { XDG_DATA_HOME="$T/$1.d" timeout 150 godot --headless --path . -- --bot=res://tests/konto.gd --forum="$FORUM" --schritt="$2" > "$T/$2" 2>&1; }
# Im Menü bleibt --join außen vor, sonst träte das Spiel sofort bei
for n in A B C; do mkdir -p "$T/$n.d/godot/app_userdata/Hijacked Ship"; printf '[s]\n\nserver="127.0.0.1:%s"\n' "$P" > "$T/$n.d/godot/app_userdata/Hijacked Ship/settings.cfg"; done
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
kill "$S" $F
[ -f "$(find "$T/server.d" -name 'insel_server.dat')" ] || { echo "FEHLER  kein Spielstand"; r=1; }
grep -hE "^ok|^FEHLER|^ERGEBNIS|SCRIPT ERROR" "$T/gast" "$T/falsch" "$T/neu" "$T/doppelt" "$T/umzug" "$T/server"
! grep -q "SCRIPT ERROR" "$T/gast" "$T/falsch" "$T/neu" "$T/doppelt" "$T/umzug" "$T/server" && [ $r -eq 0 ]
