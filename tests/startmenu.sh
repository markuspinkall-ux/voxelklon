#!/bin/sh
# Prüft den Eintrag im Startmenü mit der fertigen Linux-Fassung. Aufruf nach tools/paket.sh.
cd "$(dirname "$0")/.." || exit 1
T="$PWD/build/startmenu-test"
rm -rf "$T"
A="$T/Mein \$Spiel \"neu\""; B="$T/neu"
mkdir -p "$A" "$B" "$T/daten/applications"
cp build/linux/HijackedShip/HijackedShip.x86_64 "$A/"
export XDG_DATA_HOME="$T/daten"
E="$T/daten/applications/hijacked-ship.desktop"
ALT="$T/daten/applications/destroy-all.desktop"; ASYM="$T/daten/icons/hicolor/256x256/apps/destroy-all.png"
mkdir -p "$(dirname "$ASYM")"; echo alt > "$ASYM"; echo "[Desktop Entry]" > "$ALT"   # Vorgänger, muss verschwinden
echo "[Desktop Entry]" > "$E"   # von Hand angelegter Eintrag, muss ersetzt werden
fehler=0
pruefe() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fehler=1; fi; }
"$A/HijackedShip.x86_64" --headless -- --startmenu >/dev/null 2>&1
pruefe "Eintrag ersetzt den von Destroy All, nur einer da" '[ "$(ls "$T/daten/applications" | wc -l)" = 1 ] && [ ! -e "$ALT" ] && [ ! -e "$ASYM" ] && grep -q "^Name=Hijacked Ship$" "$E"'
pruefe "Symbol liegt bereit" 'file "$(sed -n "s/^Icon=//p" "$E")" | grep -q "PNG image data, 256 x 256"'
if command -v desktop-file-validate >/dev/null; then pruefe "Eintrag ist gültig" 'desktop-file-validate "$E"'; fi
if command -v gio >/dev/null; then
  mv "$A/HijackedShip.x86_64" "$B/"
  printf '#!/bin/sh\necho gestartet > "%s/lief"\n' "$T" > "$A/HijackedShip.x86_64"; chmod +x "$A/HijackedShip.x86_64"
  gio launch "$E"; sleep 2
  pruefe "Eintrag startet das Programm trotz Sonderzeichen im Ordner" '[ -f "$T/lief" ]'
else mv "$A/HijackedShip.x86_64" "$B/"; fi
"$B/HijackedShip.x86_64" --headless -- --startmenu >/dev/null 2>&1
pruefe "Nach dem Verschieben zeigt er auf den neuen Ordner" 'grep -qF "Exec=\"$B/HijackedShip.x86_64\"" "$E"'
"$B/HijackedShip.x86_64" --headless -- --startmenu=aus >/dev/null 2>&1
pruefe "Abschalten entfernt Eintrag und Symbol" '[ ! -e "$E" ] && [ ! -e "$T/daten/icons/hicolor/256x256/apps/hijacked-ship.png" ]'
"$B/HijackedShip.x86_64" --headless -- --server --port=25999 >/dev/null 2>&1 & p=$!
sleep 4; kill $p
pruefe "Der Server legt keinen Eintrag an" '[ ! -e "$E" ]'
if command -v xvfb-run >/dev/null; then
  "$B/HijackedShip.x86_64" --headless -- --startmenu >/dev/null 2>&1; rm "$E"
  timeout 15 xvfb-run -a "$B/HijackedShip.x86_64" --rendering-method gl_compatibility --audio-driver Dummy -- --join=127.0.0.1:1 >"$T/start.txt" 2>&1
  pruefe "Normaler Start legt ihn von selbst an" '[ -f "$E" ] && ! grep "SCRIPT ERROR" "$T/start.txt"'
fi
rm -rf "$T"
exit $fehler
