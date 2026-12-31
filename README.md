# Hijacked Ship

Piraten-Überlebensspiel in der Ich-Perspektive mit Godot 4.7, allein oder als Bündnis mit bis zu 6 Spielern.
Ihr strandet auf einer einsamen Insel und habt nur eine Pistole mit einer Kugel und die Blaupause für einen Einmaster.
Alles andere erntet, jagt und baut ihr selbst, bis das Schiff fertig ist. Dann segelt ihr selbst zu 30 unbewohnten Inseln.

## Spielen

Paket aus dem [neuesten Release](https://github.com/markuspinkall-ux/voxelklon/releases/latest) in einen festen Ordner entpacken:
`hijacked-ship-windows.zip` mit `HijackedShip.exe` oder `hijacked-ship-linux.tar.gz` mit `HijackedShip.x86_64`.
Beim ersten Start trägt sich das Spiel ins Startmenü ein und ersetzt dort den Vorgänger „Destroy All“.
Nach dem Verschieben des Ordners einmal von Hand starten. Abschalten: Einstellungen, „Im Startmenü anzeigen“.

Unter Linux im Terminal, auch zum Aktualisieren:

```sh
mkdir -p ~/HijackedShip && cd ~/HijackedShip
curl -fL https://github.com/markuspinkall-ux/voxelklon/releases/latest/download/hijacked-ship-linux.tar.gz | tar xz
./HijackedShip.x86_64
```

Ab 0.2.1 meldet das Spiel neue Versionen im Startbildschirm und während des Spiels. **Jetzt aktualisieren** lädt die neue
Fassung, prüft sie und tauscht das Programm im selben Ordner aus. Spielstände und Einstellungen bleiben erhalten.

`destroy-all-linux.tar.gz` ist nur für den Spielserver.

## Steuerung

| Taste | Wirkung |
|---|---|
| W A S D, Umschalt, Leertaste | laufen, rennen, springen, im Wasser auftauchen |
| Strg | abtauchen. Unter Wasser schwimmt man dahin, wohin man schaut |
| Linke Maus | schlagen, ernten, stechen, schießen, bauen |
| Rechte Maus | essen und trinken, mit Erde ein Loch zuschütten, durchs Fernglas schauen, Schatzkarte ansehen, mit Tinte die Flagge gestalten |
| E | aufheben, benutzen, braten, schlafen, am Schiff bauen, an und von Bord gehen |
| W, S, A, D am Steuer | Segel setzen, einholen und rückwärts, lenken |
| F an Bord | Steuer übernehmen oder loslassen |
| G am Steuer | Breitseite, wenn man allein an Bord ist |
| M | Seekarte, sobald der Einmaster fertig ist |
| Tab oder I | Rucksack und Handwerk |
| C | Ausrüstung: zwei Waffen, zwei Werkzeuge |
| 1 bis 4 (auch Nummernblock) | Nur zugewiesene Ausrüstung (1–2 Waffen, 3–4 Werkzeuge); unbelegte Tasten ohne Funktion |
| Mausrad | Schnellleiste (außer im Baumodus) |
| Q | Gegenstand fallen lassen |
| B | Hausbau: 1 bis 9 wählt das Teil, R dreht, Taste 0 reißt ab und gibt alle Rohstoffe zurück |
| J, N | Einladung in ein Bündnis ansehen oder ablehnen, an der roten Linie in die Seemonster-Zone fahren oder nicht |
| F1, Esc | Hilfe, Pause |

## Handwerk

Der Rucksack (Tab) zeigt rechts alle Gegenstände mit den nötigen Rohstoffen und wie viele du davon hast. Reicht es, stellt ein Klick den Gegenstand her und legt ihn in den Rucksack. Umschalt und Klick macht so viele wie möglich.

| Ergebnis | Zutaten |
|---|---|
| Seil | 3 Gras |
| Speer | Stein, Seil, Bambus |
| Spitzhacke | 2 Steine, Seil, Bambus |
| Fischerboot | 5 Holz, Seil |
| Lagerfeuer | 3 Holz, Feuerstein (mit der Spitzhacke aus einem Steinhaufen) |
| Tisch | 5 Holz, Seil |
| Hängematte | 10 Gras |
| Holzkiste | 15 Holz, 3 Erz |

- **Essen:** Krabben und Fische brauchen auf dem Feuer 10 Sekunden. Gebraten füllen sie Hunger und Wasser. Dazu gibt es Kokosnüsse und eine Quelle, der Krug nimmt Wasser mit.
- **Meer:** Fische erwischt man nur mit dem Speer. Die Luft reicht für 35 Sekunden. Weiße Haie greifen Schwimmer an, ein Stich vertreibt sie, töten kann sie nur die Harpune. Im tiefen Wasser lauert ein Krake: Vor jedem Schlag holt er aus, nach acht Speerhieben ist er tot und gibt ein Fläschchen Tinte. Delfine, der Blauwal und die Meeresschildkröten an den Riffen sind friedlich. Rund um jede Insel liegen sechs große Korallenriffe mit Fischschwärmen.
- **Fischerboot:** schnell gebaut, trägt drei Leute und schützt vor Haien. W und S rudern, A und D lenken, E steigt ein und aus, X packt es ein. Es fährt nur in Küstennähe, außer der eigene Einmaster liegt woanders: Dann kommt man damit übers offene Meer zu ihm. Karte und Radar zeigen, wo er liegt.
- **Haus:** Der erste Boden steht frei, Wände, Türen, Fenster, Treppen, Decken, Dächer und Giebel rasten daran ein. Steinwände verstärken fertige Holzwände: Sie kosten gesammelte Steine, und die Holzwand dahinter lässt sich erst abreißen, wenn der Stein weg ist. Hohe und halbhohe Steinwände haben je ein eigenes Feld (8 und 9). **Lücken:** Wer mit Wand, Boden oder Dach auf ein Loch zielt, bekommt ein Passstück in genau dieser Form, bezahlt wird nach Fläche. Verwinkelte Löcher brauchen mehrere Klicks.
- **Hängematte:** hängt zwischen zwei Wänden, die sich gegenüberstehen und höchstens 4,5 m auseinander sind. Wer darin schläft, wacht nach dem Tod dort auf. Fehlt sie, geht es am Strand weiter.
- **Holzkiste:** 18 Fächer für alles aus dem Rucksack. Sie steht an Land oder unter Deck (dort bis zu acht) und geht mit dem Schiff unter. E öffnet sie, X packt sie leer wieder ein.
- **Kaputt schlagen:** Alles Gebaute zerbricht nach genug Schlägen, eigenes und fremdes, Risse zeigen den Schaden. Mit der Spitzhacke: Hängematte 3, Lagerfeuer 4, Tisch 6, Holzwand, Tür, Holzkiste und Fischerboot 8, Lehm 14, Schmelzofen 16, Steinwand 24. Anderes Werkzeug braucht dreimal so lange und hilft nicht gegen Lehm, Stein und Ofen. Die Hälfte der Rohstoffe bleibt übrig, der Inhalt einer Kiste fällt heraus. Zwei Minuten nach dem letzten Schlag ist der Schaden vergessen.
- **Schatztruhen:** enthalten Gold, Holz und Seile, manchmal weiteres Baumaterial und ganz selten ein Fernglas. Später tauchen neue auf.
- **Einmaster:** das erste große Schiff, zusammen 104 Holz, 36 Seile und 30 Palmblätter. Tisch aufstellen, Blaupause darauf ausbreiten, am Strand den Bauplatz abstecken und Material bringen. Wer als Erster an Bord geht, steht am Steuer, alle anderen fahren mit und können sich an Deck bewegen.
- **An Bord:** Auf dem Achterdeck übernimmt E das Steuer, nochmal E lässt es los. Das Schiff hält dann Kurs, und alle laufen frei umher: unter Deck, in die Koje des Kapitäns und die Wanten hinauf in den Ausguck. Vorn am Bug wirft E den Anker und holt ihn ein, im Ausguck holt F die Segel ein. An der Reling geht es von Bord.
- **Gefecht:** Unter Deck stehen sechs Kanonenplätze (je 4 Schwarzpulver, 2 Feuerstein, 10 Stein), eine Werkbank (1 Pulver, 1 Feuerstein, 2 Stein, 1 Seil ergeben 3 Kugeln) und eine Vorratskiste. E feuert die Kanone vor dir, allein am Steuer feuert G die ganze Seite. Auf offener See greifen Piraten mit schwarzen Segeln Schiffe an, die mindestens eine Kanone haben. Ein Treffer schlägt ein Leck, 2 Holz dichten es ab. Läuft der Laderaum voll, sinkt das Schiff mit Kanonen und Ladung, wer an Bord ist, wacht an der Hängematte auf. Die Blaupause bleibt.
- **Schmelzofen:** 12 Stein, 2 Schwarzpulver, 2 Feuerstein. Nur daneben entstehen der Spaten (3 Stein, 1 Bambus) und der Eimer (5 Erz aus den hellen Steinhaufen). Der Spaten sticht Erde aus dem Grasboden, der Eimer holt Wasser am Meer oder an der Quelle (E, auch wenn er im Rucksack steckt): zum Trinken, zum Aufbewahren oder mit 4 Erde für 4 Lehm. Lehm in die Hand nehmen und eine Holzwand anklicken verputzt sie, bei einer offenen Stelle am Haus entsteht eine Lehmwand.
- **Löcher:** Jeder Spatenstich senkt den Boden, bis 2,40 m tief, alle sehen es, und es bleibt gespeichert. Die Ränder sind begehbar. Beim tiefen Graben können selten auch ohne Schatzkarte vergrabene Truhen entdeckt werden; jede Fundstelle gibt es nur einmal pro Welt. Rechtsklick mit Erde in der Hand schüttet das Loch wieder zu. Neben Häusern, Bäumen, Truhen, Quelle und Stollen geht es nicht tiefer.
- **Fundstücke:** Auf jeder Insel liegt ein Skelett im Sand oder sitzt an einer Palme. Mit E durchsucht man es einmal, manchmal hält es einen Säbel fest, sonst liegen Münzen dabei. In den Truhen steckt Arnis Wurstfinger. Rum gibt es in Truhen und Kisten, danach ist sechs Sekunden lang alles verschwommen.
- **Säbel und Patronen:** Der Säbel (6 Erz, 2 Holz, 1 Seil, am Schmelzofen) trifft härter als der Speer. Eine Patrone braucht eine Bleikugel (3 Erz, am Schmelzofen), 2 Schwarzpulver und Papier (4 Palmblätter und ein Eimer Wasser ergeben 2). R lädt die leere Pistole in vier Sekunden nach.
- **Harpune:** 8 Erz, 3 Holz, 1 Bambus und 2 Seile, am Schmelzofen. Sie schießt 35 m weit, auch unter Wasser, vom Boot und vom Strand. Der Pfeil hängt am Seil und kommt von selbst zurück, nach drei Sekunden ist sie wieder bereit, Munition braucht sie nicht. Zwei Treffer erlegen einen Hai und bringen ein Haifischsteak direkt in den Rucksack. Gebraten füllt es Hunger und Durst um je 40 %. Danach dauert es einen Spieltag, bis neue Haie kommen. Fische und Krake trifft sie auch, Delfine und Wal nicht.
- **Schatzkarten:** 1 Tinte und 1 Papier ergeben eine Karte. Sie zeigt eine vergrabene Truhe auf einer der zwölf nächsten unbewohnten Inseln, der Umriss, die Hügel und die eingezeichneten Palmen stimmen. Rechtsklick rollt sie auf, auf der Insel zeigt ein Pfeil, wo man steht. Beim roten Kreuz legen fünf Spatenstiche die Truhe frei. Ein Bündnis sucht immer nur eine Truhe zurzeit: Weitere Karten zeigen dieselbe, bis sie gefunden ist.
- **Eigene Flagge:** Tinte in die Hand nehmen und rechts klicken, oder Esc, Flagge gestalten. Zwölf Farben, acht Zeichen, der Name und ein Pinsel zum Malen. Hissen kostet 1 Tinte. Dort lässt sich auch das Bündnis umbenennen, das ist kostenlos. Die Flagge weht neben der Hängematte oder dem Haus, ohne Basis am Strand. Versetzen: den Mast ansehen und E drücken, Stelle anklicken, R dreht. Sie darf auf dem Boden, auf einem offenen Hausboden oder auf dem Dach stehen.
- **Fässer und Kisten:** Was am Strand und vor dem Stollen steht, lässt sich mit ein paar Schlägen öffnen. Darin stecken zwei verschiedene Rohstoffe, manchmal auch Schwarzpulver.
- **Ablegen:** Mit Q Abgelegtes bleibt liegen, bis es jemand mit E aufhebt. An Bord kommt es in die Vorratskiste.
- **Stollen:** Auf jeder Heimatinsel und manchen anderen führt ein Gang in den Hügel. Mit fünf Schlägen der Spitzhacke löst man dort Schwarzpulver aus der Wand, es liegt auch in jeder zweiten Truhe.
- **Muscheln:** wachsen im flachen Wasser, E sammelt sie, auf dem Feuer werden sie gar.
- **Wetter:** Klar, bewölkt, Regen und Gewitter wechseln sich ab, für alle Mitspieler gleich.
- **Tiere:** Auf jeder Insel leben Schlangen (zwei Schläge, ein Biss kostet ein Drittel des Lebens), manchmal auch ein Nilkrokodil (sieben Speerhiebe). Ob eins da ist, wird für jede Insel an jedem Spieltag neu ausgelost, mit 45 % Wahrscheinlichkeit. Hat es am neuen Tag kein Los, geht es ins Meer und taucht ab. Eine erlegte Schlange ersetzt nach ein paar Minuten eine neue. Im Haus ist man vor ihnen sicher. In den Palmen sitzen Aras, rufen und fliegen von Krone zu Krone.
- **Konto:** Unter „Registrieren“ legt ihr mit E-Mail, Benutzername und Passwort ein Konto an, es gilt auch im Forum von Hijacked Ship. Der Name eures Charakters steht über der Figur, ihr könnt ihn unter „Charakter“ ändern. Jeden gibt es auf dem Server nur einmal. Ihr bleibt angemeldet, bis ihr euch abmeldet. Das Solospiel geht ohne Konto.
- **Weltchat:** Im Onlinespiel öffnet T den Chat. Enter sendet an alle Spieler, Esc schließt ihn. Die letzten 60 Nachrichten bleiben bis zum Neustart des Servers erhalten.
- **Konten löschen:** Administratoren finden die Funktion unter Esc → Verwaltung (auch im Startmenü). Der exakte Kontoname muss zur Bestätigung eingegeben werden. Kontodaten und private Nachrichten werden gelöscht, öffentliche Beiträge behalten einen anonymen Autor und die Welt bleibt unverändert.
- **Forum:** Wer eingeloggt ist, liest und schreibt das Forum direkt im Spiel, im Startmenü oder unter Esc. Zu einer Fehlermeldung kommen auf Wunsch ein Bild vom Spiel, die Version und der Ort.
- **Verwaltung:** Der Admin ernennt im Startmenü oder unter Esc Moderatoren und sperrt oder entsperrt Konten. Moderatoren sperren höchstens 7 Tage und heben nur eigene Sperren auf. Wer gerade spielt, fliegt nach wenigen Sekunden raus.
- **Charakter:** Unter „Charakter“ im Startmenü wählt ihr Name, Figur, Hautton, Hut und Weste. Mitspieler sehen euch so, der Name steht über der Figur.
- **Seefahrt:** 30 unbewohnte Inseln liegen rund um die Heimat, jede mit eigenem Namen, Bewuchs, Truhen und Tieren. Ein Radar zeigt sie, sobald der Einmaster fertig ist. Die Heimatinsel und alle besuchten Inseln bleiben, wie ihr sie verlassen habt.

## Bündnisse

Auf dem Server beginnt jeder allein auf einer eigenen Insel. Unter Esc, Bündnis stehen alle, die gerade online sind: jemanden auswählen, einen Namen vorschlagen, einladen. Ist niemand online, gibt es niemanden einzuladen. Wer eingeladen wird, sieht mit J, was sich ändert, und nimmt an oder lehnt ab. Wer annimmt, zieht mit dem Rucksack auf die Insel des anderen. Dort weht dann die Flagge des Bündnisses, auch auf der Seekarte. Ein Bündnis hat bis zu 6 Mitglieder.

- **Eigene Insel:** Wer allein war und annimmt, bringt seine Insel samt Bauten und Schiff in das Bündnis ein. Beim Verlassen bekommt er beides zurück. Wer nichts mitgebracht hat, beginnt auf einer neuen Insel.
- **Platz:** Es gibt 8 Heimatinseln. Sind alle vergeben, beginnt man auf einer der größeren unbewohnten Inseln, die noch niemand betreten hat.
- **Klauen:** Auf fremden Inseln darf man alles mitnehmen, auch wenn die Besitzer nicht da sind.
- **Fremde Häuser:** Türen sind für andere verschlossen. Mit der Spitzhacke bricht Holz nach 8 Schlägen, eine Steinwand nach 24, siehe „Kaputt schlagen“. Die Hälfte der Rohstoffe ist Beute, anwesende Besitzer werden gewarnt.
- **Einmaster:** Jedes Bündnis baut sein eigenes Schiff, andere kommen nicht an Bord.

## Server auf Gibeon OS Server

Wer den Server schon für „Destroy All“ eingerichtet hat, muss nichts tun: Er spielt das neue Spiel als Update ein,
Ordner, Dienst und Port bleiben gleich. Deshalb heißen Paket, Dienst und Ordner dort weiter `destroy-all`.

Neu einrichten:

1. Im Server Center unter **Shop** Node.js installieren.
2. Unter **System › Befehl ausführen** das Spiel eintragen. Der Befehl ergänzt eine vorhandene Liste:
   ```sh
   python3 -c "import json,os; p='/var/srv/sites/gibeon-spiele.json'; d=json.load(open(p)) if os.path.exists(p) else {}; d['destroy-all']={'name':'Hijacked Ship','repo':'markuspinkall-ux/voxelklon','port':24680}; json.dump(d,open(p,'w'),indent=1)"
   ```
3. Im Shop erscheint **Hijacked Ship**: installieren.
4. Der Shop öffnet nur TCP, das Spiel braucht UDP. Einmal ausführen:
   ```sh
   firewall-cmd --permanent --add-port=24680/udp && firewall-cmd --reload
   ```
5. Für Freunde außerhalb des Heimnetzes im Router Port **24680 (UDP)** auf den Server weiterleiten.

Das Spiel verbindet sich beim Start von selbst mit dem Server aus [ui/server.txt](ui/server.txt) (`creaos.duckdns.org`).

Die Statusseite unter `http://<Server>:24680` zeigt Version und Spieler und bietet das Spiel zum Laden an.
Das Programm sucht alle 10 Minuten nach einer neuen Version und spielt sie ein, sobald niemand spielt.
Spiel und Server müssen dieselbe Version haben, sonst nennt das Spiel beide Nummern.

Passwort und Spielerzahl stehen in `/var/srv/sites/destroy-all/data/server.cfg`. Danach
`systemctl restart gibeon-spiel-destroy-all`. Die Insel samt Häusern, Schiff und Rucksäcken wird jede Minute gespeichert
(`data/home`) und übersteht Neustarts und Updates. Spieler erkennt der Server an einer zufälligen Kennung auf ihrem
Rechner, nicht am Namen. Sobald das Forum aus [ui/forum.txt](ui/forum.txt) antwortet, braucht man zum Mitspielen ein Konto
dieses Forums. Beim ersten Einloggen übernimmt das Konto den Stand, der ohne Konto auf diesem Rechner entstanden ist.

**Neue Version ankündigen:** Zu jeder Versionsnummer gehört ein Eintrag in [neuerungen.json](neuerungen.json) mit `neu`, `verbessert` und
`behoben`, sonst schlägt die Prüfung auf GitHub fehl. Das Forum trägt ihn von selbst unter „Ankündigungen“ ein, sobald die Version erschienen ist.

**Forum einrichten:** Das Forum liegt im Ordner [forum](forum) (PHP und MariaDB) und hat eigene Konten, getrennt von anderen Foren.
Auf einem Gibeon OS Server legen diese beiden Befehle es an und fragen nach dem Admin-Konto. Noch einmal ausgeführt aktualisieren sie es:

```sh
curl -fsSLo hs-forum.py https://raw.githubusercontent.com/markuspinkall-ux/voxelklon/main/server_forum.py
sudo python3 hs-forum.py
```

Im Spiel: **Esc → Konten & Verwaltung → Löschen**. Nur Administratoren dürfen andere Nicht-Admin-Konten löschen; der exakte Benutzername bestätigt die Löschung.

Für neue Funktionen der Konto-API (z. B. Konten löschen ab 0.19.0) nach dem Release auch das Forum mit den beiden Befehlen oben aktualisieren; der Spielserver-Updater tauscht nur das Spiel aus.

**Salzlakefass:** 12 Holz, 3 Erz, 2 Seile und ein Eimer Salzwasser ergeben ein Fass mit 20 Fächern (Eimer zurück). An Land oder unter Deck aufstellen. Nur Lebensmittel dürfen hinein; alte Lebensmittel aus normalen Kisten bleiben entnehmbar.

**Server Reset:** Im Esc-Menü nur für Server-Admins, Bestätigung durch Eingabe von `SERVER RESET`. Der Server sichert den Spielstand neben der Originaldatei, baut die Standardwelt neu auf und startet neu. Spielerbauten, Schiffe, Weltänderungen, abgelegte Gegenstände und Inhalte der Weltlager gehen verloren. Konten, Ränge, Bündnisse, Charakterinventare und Weltzeit bleiben. Charaktere erscheinen wieder am Lager.

In `server.cfg` nennt `forum="…"` ein anderes Forum, `forum="aus"` schaltet Konten ab. Auf einem normalen Fedora richtet `sudo sh install.sh` alles ein.

## Entwickeln

```sh
godot --path .                                   # spielen
godot --headless --path . -- --server            # Server
godot --headless --path . --fixed-fps 60 -- --solo --frisch --bot=res://tests/runden.gd   # ganze Kette, ohne Spielstände anzufassen
sh tests/netz.sh                                 # Server und Mitspieler
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/an_bord.gd   # zu Fuß durch den Einmaster
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/tiere.gd   # Schlangen und Krokodile
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/papageien.gd   # Papageien
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/gefecht.gd   # Kanonen, Lecks, feindliches Schiff
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/riff.gd      # Riffe und Schildkröten
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/stollen.gd   # Stollen und alte Spielstände
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/ofen.gd      # Schmelzofen, Lehm, Skelette, Wurstfinger
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/saebel.gd   # Säbel, Patronen, Rum
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/kiste.gd  # Holzkiste, kaputt schlagen
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/wellen.gd  # Seegang, Brecher, Schwimmen
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/brecher.gd  # Folgen der Brecher
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/seemonster.gd  # Seemonster-Zone und Riesenkrake
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --zone --bot=res://tests/seemonster_allein.gd  # Kampf allein, alter Spielstand
sh tests/seemonster.sh                           # zwei Bündnisse, eins kämpft, eins wartet
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/krake.gd  # Krake und Tinte
godot --headless --path . --fixed-fps 60 -- --solo --frisch --seed=7 --schiff --bot=res://tests/harpune.gd  # Harpune und Haifischsteak
xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/schatz.gd  # Schatzkarte, Flagge gestalten, Spielstände
xvfb-run godot --path . --rendering-method gl_compatibility --fixed-fps 60 -- --solo --frisch --seed=7 --bot=res://tests/versetzen.gd  # Flagge versetzen
sh tests/flagge.sh                               # eine gestaltete Flagge kommt beim Mitspieler an
sh tests/konto.sh                                # Registrieren, Einloggen, Spielstand übernehmen, Forum und Verwaltung im Spiel, mit nachgestelltem Forum
sh tests/schiff.sh                               # zu zweit auf dem Einmaster zur nächsten Insel
sh tests/gefecht.sh                              # zu zweit im Gefecht
sh tests/buendnis.sh                             # drei Mitspieler: einladen, umziehen, verlassen
sh tests/update.sh                               # Update im Spiel, nach tools/paket.sh
./tools/paket.sh                                 # Pakete nach build/paket/
```

Alle Spielwerte und Rezepte stehen in `scripts/catalog.gd`. Eine neue Version entsteht, wenn `config/version` in
`project.godot` erhöht und nach `main` übernommen wird.

Der Server entscheidet über Insel, Rucksäcke, Tiere und Schiff. Eine Insel ist ein `Game` mit eigenem Spielstand. Sie gehört
einem Bündnis (`owner_of`), Spieler und Bauteile tragen dessen Nummer (`crew`). Wer allein spielt, ist ein Bündnis mit einem
Mitglied. Darauf bauen Kapern und Meutern später auf. Die unbewohnten Inseln entstehen aus einer Zahl im
Spielstand (`Isles`). Sie schlafen, solange kein Spieler in der Nähe ist, und werden im Hintergrund aufgebaut.

Die Musik für Menü und Spiel liegt verschlüsselt im Repository, weil ihre Lizenz sie nur als Teil des Spiels erlaubt, siehe `tools/musik.sh`.
Ohne den Schlüssel `MUSIK_KEY` entsteht das Spiel ohne Musik.

Zum Ausprobieren stellt `-- --solo --schiff` einen fertigen Einmaster an den Strand.

Modelle liegen in `models/`. Fremde Modelle bereitet `tools/prepare_models.mjs` auf, eigene erzeugt `tools/make_models.gd`,
die Symbole zeichnet `tools/make_icons.gd`. Urheber und Lizenzen: [ui/lizenzen.txt](ui/lizenzen.txt).

### Neue Bar- und Tiermodelle im Editor
Vor dem ersten Godot-Import nach einem Git-Checkout einmal `python3 tools/unpack_new_assets.py` ausführen. Die vom Projekt bereitgestellten 3D-Modelle und die Bodentextur werden aus dem geprüften Archiv rekonstruiert. Die automatischen Builds tun dies selbst.
