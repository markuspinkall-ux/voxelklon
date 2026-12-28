#!/bin/sh
# Prüft das Update im Spiel mit nachgestellten Releases. Aufruf nach tools/paket.sh. Auch für Windows (Git Bash).
cd "$(dirname "$0")/.." || exit 1
case "$(uname)" in Linux) win=;; *) win=1;; esac
PY=python3; command -v python3 >/dev/null || PY=python
T="$PWD/build/update-test"; P="${PAKET:-$PWD/build/paket}"; PORT="${1:-25950}"
rm -rf "$T"; mkdir -p "$T/web" "$T/spiel" "$T/daten"; touch "$PWD/build/.gdignore"
if [ $win ]; then N=hijacked-ship-windows.zip; X="$T/spiel/HijackedShip/HijackedShip.exe"; $PY -m zipfile -e "$P/$N" "$T/spiel"
else N=hijacked-ship-linux.tar.gz; X="$T/spiel/HijackedShip.x86_64"; tar xzf "$P/$N" -C "$T/spiel"; export XDG_DATA_HOME="$T/daten"; fi
[ -f "$X" ] || { echo "FEHLER  Paket ließ sich nicht entpacken"; exit 1; }
r=0
pruefe() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; r=1; tail -5 "$T/aus"; fi; }
release() { # Version, Datei
  cp "$2" "$T/web/$N"; (cd "$T/web" && sha256sum -- "$N" > SHA256SUMS)
  U="http://127.0.0.1:$PORT"
  echo "{\"tag_name\":\"$1\",\"assets\":[{\"name\":\"$N\",\"browser_download_url\":\"$U/$N\"},{\"name\":\"SHA256SUMS\",\"browser_download_url\":\"$U/SHA256SUMS\"}]}" > "$T/web/neu.json"
}
# Das Windows-Programm schreibt nichts in die Konsole, deshalb über eine Protokolldatei
lauf() {
  rm -f "$T/aus"; A="http://127.0.0.1:$PORT/neu.json"
  if [ $win ]; then
    EXE="$(cygpath -w "$X")" LOG="$(cygpath -w "$T")\\aus" powershell -NoProfile -Command "\$p = Start-Process \$env:EXE -PassThru -ArgumentList '--headless','--log-file',\$env:LOG,'--','--update-jetzt=$1','--update-api=$A'; \$null = \$p.Handle; if (-not \$p.WaitForExit(60000)) { \$p.Kill(); 'haengt' }; 'Ende mit ' + \$p.ExitCode; exit \$p.ExitCode"
  else "$X" --headless --log-file "$T/aus" -- "--update-jetzt=$1" "--update-api=$A" >/dev/null 2>&1; fi
}
(cd "$T/web" && exec $PY -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) & S=$!
sleep 2
if [ "$CI" ]; then   # nur dort gibt es sicher Internet
  lauf verbindung; c=$?
  pruefe "Verbindung zu GitHub: $(grep antwortet "$T/aus")" '[ $c = 0 ] && grep -q antwortet "$T/aus"'
fi
release v0.0.1 "$P/$N"; lauf
pruefe "Eine ältere Version wird nicht angeboten" 'grep -q "nichts Neues" "$T/aus" && [ ! -e "$X.alt" ]'
release v9.9.9 "$P/$N"; echo "0000000000000000000000000000000000000000000000000000000000000000  $N" > "$T/web/SHA256SUMS"; lauf
pruefe "Beschädigter Download wird abgelehnt, das Programm bleibt" 'grep -q "beschädigt" "$T/aus" && [ ! -e "$X.alt" ] && [ ! -e "$X.neu" ]'
release v9.9.9 "$P/$N"; lauf
pruefe "Neue Version geladen und eingesetzt" 'grep -q "^Aktualisiert" "$T/aus" && [ -s "$X" ] && [ -s "$X.alt" ] && [ ! -e "$X.neu" ]'
release v0.0.1 "$P/$N"; lauf
pruefe "Neues Programm startet und räumt das alte weg" 'grep -q "nichts Neues" "$T/aus" && [ ! -e "$X.alt" ]'
if [ ! $win ]; then
  mkdir "$T/falsch"; printf '#!/bin/sh\necho gestartet > "%s/lief"\n' "$T" > "$T/falsch/HijackedShip.x86_64"; chmod 644 "$T/falsch/HijackedShip.x86_64"
  tar czf "$T/klein.tar.gz" -C "$T/falsch" .
  release v9.9.9 "$T/klein.tar.gz"; lauf neustart; sleep 2
  pruefe "Das Spiel startet danach von selbst neu" '[ -f "$T/lief" ]'
fi
kill $S
rm -rf "$T" 2>/dev/null
exit $r
