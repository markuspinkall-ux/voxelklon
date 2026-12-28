#!/bin/sh
# Baut Linux- und Windows-Fassung und packt sie nach build/paket/.
#   hijacked-ship-windows.zip, hijacked-ship-linux.tar.gz   für Spieler
#   destroy-all-linux.tar.gz                                für den Spielserver: dieselbe Linux-Fassung mit Serverprogramm.
#   hijacked-ship-forum.tar.gz                             Forum und Konten, eingerichtet mit server_forum.py
# Der alte Name muss bleiben, denn unter ihm suchen vorhandene Server ihr Update.
set -e
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
mkdir -p build && touch build/.gdignore
rm -rf build/linux build/windows build/server build/paket
mkdir -p build/linux/HijackedShip build/windows/HijackedShip build/server/server build/paket
"$G" --headless --path . --export-release Linux build/linux/HijackedShip/HijackedShip.x86_64
"$G" --headless --path . --export-release Windows build/windows/HijackedShip/HijackedShip.exe
for z in build/linux/HijackedShip build/windows/HijackedShip build/server; do cp ui/lizenzen.txt "$z/LIZENZEN.txt"; done
cp build/linux/HijackedShip/HijackedShip.x86_64 build/server/DestroyAll.x86_64
cp server.js index.html start.sh install.sh build/server/server/
tar -czf build/paket/hijacked-ship-linux.tar.gz -C build/linux/HijackedShip .
tar -czf build/paket/destroy-all-linux.tar.gz -C build/server .
tar -czf build/paket/hijacked-ship-forum.tar.gz --exclude=.gdignore --exclude=config.php --exclude=app/storage -C forum .
(cd build/windows && zip -qr ../paket/hijacked-ship-windows.zip HijackedShip)
(cd build/paket && sha256sum -- *.tar.gz *.zip > SHA256SUMS)
ls -la build/paket
