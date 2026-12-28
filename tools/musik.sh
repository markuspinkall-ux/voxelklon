#!/bin/sh
# Die Lizenz von Pixabay erlaubt die Musik im Spiel, aber nicht als einzelne Datei zum Herunterladen. Das Repository ist
# öffentlich, deshalb liegt sie dort verschlüsselt. Der Schlüssel steht in der Umgebungsvariablen MUSIK_KEY, auf GitHub als Secret.
#   tools/musik.sh         packt die Musik für Menü und Spiel aus. Ohne Schlüssel entsteht das Spiel ohne Musik.
#   tools/musik.sh packen  verschlüsselt beide Dateien neu
set -e
cd "$(dirname "$0")/../ui"
export MUSIK_KEY="$(printf %s "$MUSIK_KEY" | tr -d '[:space:]')"   # beim Kopieren rutscht leicht ein Zeilenumbruch mit
if [ -z "$MUSIK_KEY" ]; then
	if [ -n "$MUSIK_PFLICHT" ]; then echo "::error::MUSIK_KEY fehlt, ohne Musik wird nichts veröffentlicht."; exit 1; fi
	echo "::warning::MUSIK_KEY fehlt, das Spiel entsteht ohne Musik."
	exit 0
fi
for f in musik.mp3 spielmusik.ogg; do   # Menü, Spiel
	if [ "$1" = packen ]; then
		openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:MUSIK_KEY -in $f -out $f.enc
	else
		openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:MUSIK_KEY -in $f.enc -out $f.neu
		mv $f.neu $f
		echo "$f ausgepackt."
	fi
done
