#!/bin/sh
# Die Lizenz von Pixabay erlaubt die Musik im Spiel, aber nicht als einzelne Datei zum Herunterladen. Das Repository ist
# öffentlich, deshalb liegt sie dort verschlüsselt. Der Schlüssel steht in der Umgebungsvariablen MUSIK_KEY, auf GitHub als Secret.
#   tools/musik.sh         packt ui/spielmusik.ogg aus. Ohne Schlüssel entsteht das Spiel ohne diese Musik.
#   tools/musik.sh packen  verschlüsselt ui/spielmusik.ogg neu
set -e
cd "$(dirname "$0")/../ui"
export MUSIK_KEY="$(printf %s "$MUSIK_KEY" | tr -d '[:space:]')"   # beim Kopieren rutscht leicht ein Zeilenumbruch mit
if [ -z "$MUSIK_KEY" ]; then
	if [ -n "$MUSIK_PFLICHT" ]; then echo "::error::MUSIK_KEY fehlt, ohne Musik wird nichts veröffentlicht."; exit 1; fi
	echo "::warning::MUSIK_KEY fehlt, das Spiel entsteht ohne Musik im Spiel."
elif [ "$1" = packen ]; then
	openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass env:MUSIK_KEY -in spielmusik.ogg -out spielmusik.ogg.enc
else
	openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:MUSIK_KEY -in spielmusik.ogg.enc -out spielmusik.ogg.neu
	mv spielmusik.ogg.neu spielmusik.ogg
	echo "Musik im Spiel ausgepackt."
fi
