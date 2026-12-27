# Destroy All

Koop-Ego-Shooter mit Basisbau in Godot 4.7. Ihr startet in einer Kirchenruine auf einer jedes Mal neuen Karte,
sammelt Rohstoffe und Waffen, baut die Ruine aus und verteidigt nachts den Generator gegen Ausserirdische.

Ablauf: Warteraum, 30 Minuten Vorbereitung, 5 Wellen mit je 3 Minuten Pause. Verloren ist die Partie, wenn der
Generator zerstört ist oder alle gleichzeitig gefallen sind. Danach beginnt eine neue Runde auf einer neuen Karte.

## Spielen

Paket aus dem [neuesten Release](https://github.com/markuspinkall-ux/voxelklon/releases/latest) in einen festen Ordner entpacken und
`DestroyAll.exe` (Windows) oder `DestroyAll.x86_64` (Linux) starten. Beim ersten Start trägt sich das Spiel ins
Startmenü ein, eine Installation braucht es nicht. Nach dem Verschieben des Ordners einmal von Hand starten, dann stimmt
der Eintrag wieder. Abschalten: Einstellungen, „Im Startmenü anzeigen“.

Unter Linux im Terminal, auch zum Aktualisieren:

```sh
mkdir -p ~/DestroyAll && cd ~/DestroyAll
curl -fL https://github.com/markuspinkall-ux/voxelklon/releases/latest/download/destroy-all-linux.tar.gz | tar xz
./DestroyAll.x86_64
```

`install.sh` gehört zum Spielserver und wird zum Spielen nicht gebraucht.

## Steuerung

| Taste | Wirkung |
|---|---|
| W A S D, Umschalt, Leertaste | laufen, rennen, springen |
| Linke Maus | schießen, hacken, bauen |
| R | nachladen, im Baumodus drehen |
| 1 bis 7, Mausrad | Waffe, im Baumodus Bauteil |
| E | aufheben, Tor öffnen |
| B oder Q | Baumodus |
| X | Bauteil abreißen |
| F | Taschenlampe |
| G | bereit. Sind alle bereit, beginnt die nächste Phase sofort |
| F1, Esc | Hilfe, Menü |

Mit der Spitzhacke baut man Bäume und Steinhaufen ab, schlachtet Autowracks aus und repariert Wände. Rohstoffe teilen sich alle.
Gefundene Wandteile stehen frei oder werden an einer vorhandenen Wand angebracht. Ein gefundener Raketenturm wird im Baumodus aufgestellt und schießt von selbst.

## Server auf Gibeon OS Server

1. Im Server Center unter **Shop** Node.js installieren.
2. Unter **System › Befehl ausführen** das Spiel eintragen. Der Befehl ergänzt eine vorhandene Liste:
   ```sh
   python3 -c "import json,os; p='/var/srv/sites/gibeon-spiele.json'; d=json.load(open(p)) if os.path.exists(p) else {}; d['destroy-all']={'name':'Destroy All','repo':'markuspinkall-ux/voxelklon','port':24680}; json.dump(d,open(p,'w'),indent=1)"
   ```
3. Im Shop erscheint **Destroy All**: installieren.
4. Der Shop öffnet nur TCP, das Spiel braucht UDP. Einmal ausführen:
   ```sh
   firewall-cmd --permanent --add-port=24680/udp && firewall-cmd --reload
   ```
5. Für Freunde ausserhalb des Heimnetzes im Router Port **24680 (UDP)** auf den Server weiterleiten.

Das Spiel verbindet sich beim Start von selbst mit dem Server aus [ui/server.txt](ui/server.txt) (`creaos.duckdns.org`).
Antwortet er nicht, versucht es das Spiel weiter. Zum Testen lässt sich in den Einstellungen ein anderer Server eintragen,
zum Beispiel die Adresse im Heimnetz.

Die Statusseite unter `http://<Server>:24680` zeigt Version und Spieler und bietet das Spiel zum Laden an.
Das Programm sucht alle 10 Minuten nach einer neuen Version und spielt sie ein, sobald niemand spielt.
Spiel und Server müssen dieselbe Version haben, sonst nennt das Spiel beide Nummern.

Passwort, Spielerzahl und Zeiten stehen in `/var/srv/sites/destroy-all/data/server.cfg`. Danach
`systemctl restart gibeon-spiel-destroy-all`. Auf einem normalen Fedora richtet `sudo sh install.sh` alles ein.

## Entwickeln

```sh
godot --path .                                   # spielen
godot --headless --path . -- --server --prep=60  # Server, Vorbereitung in Sekunden
godot --headless --path . --fixed-fps 60 -- --solo --bot=res://tests/runden.gd
sh tests/netz.sh                                 # Server und zwei Mitspieler
./tools/paket.sh                                 # Linux und Windows nach build/paket/
```

Alle Spielwerte stehen in `scripts/catalog.gd`. Eine neue Version entsteht, wenn `config/version` in
`project.godot` erhöht und nach `main` übernommen wird.

Modelle liegen in `models/`. Fremde Modelle bereitet `tools/prepare_models.mjs` auf (Boden weg, weniger Dreiecke,
kleinere Texturen, Kollisionsnetz), eigene erzeugt `tools/make_models.gd`. Urheber und Lizenzen: [ui/lizenzen.txt](ui/lizenzen.txt).
