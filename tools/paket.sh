#!/bin/sh
# Baut Linux- und Windows-Fassung und packt sie nach build/paket/.
# Die Linux-Fassung ist zugleich der Server (--headless -- --server).
set -e
cd "$(dirname "$0")/.."
G="${GODOT:-godot}"
mkdir -p build && touch build/.gdignore
rm -rf build/linux build/windows build/paket
mkdir -p build/linux/DestroyAll/server build/windows/DestroyAll build/paket
"$G" --headless --path . --export-release Linux build/linux/DestroyAll/DestroyAll.x86_64
"$G" --headless --path . --export-release Windows build/windows/DestroyAll/DestroyAll.exe
cp server.js index.html start.sh install.sh build/linux/DestroyAll/server/
cp ui/lizenzen.txt build/linux/DestroyAll/LIZENZEN.txt
cp ui/lizenzen.txt build/windows/DestroyAll/LIZENZEN.txt
tar -czf build/paket/destroy-all-linux.tar.gz -C build/linux/DestroyAll .
(cd build/windows && zip -qr ../paket/destroy-all-windows.zip DestroyAll)
(cd build/paket && sha256sum destroy-all-linux.tar.gz destroy-all-windows.zip > SHA256SUMS)
ls -la build/paket
