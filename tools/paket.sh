#!/bin/sh
# Baut Linux- und Windows-Fassung und packt sie nach build/paket/.
# Die Linux-Fassung ist zugleich der Server (--headless -- --server).
set -e
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
mkdir -p build && touch build/.gdignore
rm -rf build/linux build/windows build/paket
mkdir -p build/linux/Hofwacht/server build/windows/Hofwacht build/paket
"$G" --headless --path . --export-release Linux build/linux/Hofwacht/Hofwacht.x86_64
"$G" --headless --path . --export-release Windows build/windows/Hofwacht/Hofwacht.exe
cp server.js index.html start.sh install.sh build/linux/Hofwacht/server/
cp ui/lizenzen.txt build/linux/Hofwacht/LIZENZEN.txt
cp ui/lizenzen.txt build/windows/Hofwacht/LIZENZEN.txt
tar -czf build/paket/hofwacht-linux.tar.gz -C build/linux/Hofwacht .
(cd build/windows && zip -qr ../paket/hofwacht-windows.zip Hofwacht)
(cd build/paket && sha256sum hofwacht-linux.tar.gz hofwacht-windows.zip > SHA256SUMS)
ls -la build/paket
