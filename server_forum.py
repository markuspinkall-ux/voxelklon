#!/usr/bin/env python3
"""Forum und Konten von Hijacked Ship auf einem Gibeon OS Server einrichten oder aktualisieren.

    curl -fsSLo hs-forum.py https://raw.githubusercontent.com/markuspinkall-ux/voxelklon/main/server_forum.py
    sudo python3 hs-forum.py

Beim ersten Mal entsteht unter der Adresse aus ui/forum.txt ein eigenes Forum mit eigener Datenbank, und du legst
das Admin-Konto an. Jeder weitere Aufruf bringt nur die Dateien auf den neuesten Stand, Konten und Beiträge bleiben.
Andere Foren und Webseiten auf dem Server fasst dieses Programm nicht an. Der Shop kennt es nicht, deshalb trifft
dort „Aktualisieren“ oder „Entfernen“ beim Klassik Neo Forum dieses Forum nicht.
"""
import getpass
import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

ADRESSE, PFAD = "creaos.duckdns.org", "hijacked-ship"
ANWENDUNG = {"id": "hijacked-ship-forum", "beschreibbar": ["app/storage/sessions"]}
GESPERRT = ["/app/*", "/install/*", "/config.php", "/.git*"]
RELEASES = "https://api.github.com/repos/markuspinkall-ux/voxelklon/releases?per_page=30"
PAKET = "hijacked-ship-forum.tar.gz"


def hole(url):
    anfrage = urllib.request.Request(url, headers={"User-Agent": "hijacked-ship"})
    with urllib.request.urlopen(anfrage, timeout=60) as r:
        return r.read()


def paket():
    """Das Forum aus der neuesten veröffentlichten Version, geprüft mit ihrer Prüfsumme."""
    if len(sys.argv) > 1:   # zum Testen: ein Paket auf diesem Rechner
        with open(sys.argv[1], "rb") as f:
            return f.read()
    fertig = []
    for r in json.loads(hole(RELEASES)):
        dateien = {a["name"]: a["browser_download_url"] for a in r["assets"]}
        if re.fullmatch(r"v\d+\.\d+\.\d+", r["tag_name"]) and not r["draft"] and not r["prerelease"] and PAKET in dateien:
            fertig.append(([int(x) for x in r["tag_name"][1:].split(".")], r["tag_name"], dateien))
    if not fertig:
        sys.exit("Es gibt noch keine Version von Hijacked Ship mit Forum.")
    _, version, dateien = max(fertig, key=lambda x: x[0])
    print(f"Lade das Forum aus {version} …")
    inhalt = hole(dateien[PAKET])
    summen = dict(z.split()[::-1] for z in hole(dateien["SHA256SUMS"]).decode().splitlines() if z.strip())
    if summen.get(PAKET, summen.get("*" + PAKET)) != hashlib.sha256(inhalt).hexdigest():
        sys.exit("Die Prüfsumme stimmt nicht, es wurde nichts geändert. Bitte versuche es noch einmal.")
    return inhalt


def pruefe_api(adresse):
    """Prüft die tatsächlich ausgelieferte API, nicht nur die kopierten Dateien.
    Enthält keine Zugangsdaten, ändert keine Konten.
    """
    url = "https://" + adresse.rstrip("/") + "/index.php?p=api&do=info"
    try:
        req = urllib.request.Request(url, data=b"{}", headers={"User-Agent": "hijacked-ship", "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=15) as r:
            info = json.load(r)
        if info.get("ok") and "konto_loeschen" in info.get("funktionen", []):
            print("Forum-API bestätigt: Kontolöschung verfügbar.")
            return
        print("WARNUNG: Die ausgelieferte API kennt Kontolöschung noch nicht. Prüfe den Webpfad und den PHP-OPcache (PHP-FPM ggf. neu laden).")
    except (OSError, ValueError) as fehler:
        print(f"WARNUNG: Die öffentliche Forum-API konnte nicht geprüft werden: {fehler}")
    print(f"Prüfadresse: {url}")


def frage_admin():
    print("\nLege jetzt dein Admin-Konto an. Es gilt im Spiel und im Forum von Hijacked Ship.\n"
          "Den Benutzernamen sehen alle, nimm also nicht deinen echten Namen, wenn du das nicht willst.\n")
    while True:
        name = input("Benutzername: ").strip()
        if 3 <= len(name) <= 24 and re.fullmatch(r"[\w.\- ]+", name):
            break
        print("Bitte 3 bis 24 Zeichen, nur Buchstaben, Ziffern, Leerzeichen und _ . -")
    while True:
        email = input("E-Mail: ").strip()
        if re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
            break
        print("Das ist keine gültige E-Mail-Adresse.")
    while True:
        passwort = getpass.getpass("Passwort (mindestens 8 Zeichen, bleibt beim Tippen unsichtbar): ")
        if len(passwort) < 8:
            print("Das Passwort ist zu kurz.")
        elif getpass.getpass("Passwort wiederholen: ") == passwort:
            return {"name": name, "email": email, "pass": passwort}
        else:
            print("Die beiden Passwörter stimmen nicht überein.")


def main():
    if os.geteuid() != 0:
        sys.exit("Bitte mit sudo starten.")
    sys.path.insert(0, os.environ.get("GIBEON_CENTER", "/usr/lib/gibeon-center"))
    try:
        from gibeon_center import anwendungen, db, sites, util
    except ImportError:
        sys.exit("Hier läuft kein Gibeon OS Server Center. Das Programm gehört auf deinen Server.")

    def uebertrage(quelle, ordner):
        shutil.copytree(quelle, ordner, dirs_exist_ok=True)   # config.php und Sitzungen sind nicht im Paket
        sites._besitzer(ordner)
        anwendungen.php_ordner(ANWENDUNG, ordner)
        util.web_kennzeichnen(ordner)

    seiten = sites.lade()
    da = next((s for s in seiten if s.get("anwendung") == ANWENDUNG["id"]), None)
    eltern = next((s for s in seiten if ADRESSE in [s["adresse"], *s.get("domains", [])] and sites.unterordner_moeglich(s)), None)
    if not da and not eltern:
        sys.exit(f"Im Server Center gibt es keine Webseite {ADRESSE}, unter der das Forum liegen kann.")
    with tempfile.TemporaryDirectory() as quelle:
        with tarfile.open(fileobj=io.BytesIO(paket())) as t:
            t.extractall(quelle, filter="data")
        os.chmod(quelle, 0o755)
        if da:
            uebertrage(quelle, sites._ordner(da["name"]))
            print(f"Forum-Dateien nach {sites._ordner(da['name'])} kopiert.")
            pruefe_api(da['adresse'])
            return
        admin = frage_admin()
        s = sites.anlegen({"art": "php", "eltern": eltern["name"], "pfad": PFAD, "datenbank": True,
                           "anwendung": ANWENDUNG["id"], "gesperrt": GESPERRT})
        ordner = sites._ordner(s["name"])
        try:
            uebertrage(quelle, ordner)
            d = s["datenbank"]
            angaben = {"db": {"name": d["name"], "user": d["benutzer"], "pass": d["passwort"]}, "admin": admin}
            p = subprocess.run(["php", os.path.join(ordner, "install", "einrichten.php")], input=json.dumps(angaben),
                               capture_output=True, text=True, timeout=300)
            if p.returncode != 0:
                raise RuntimeError(p.stderr.strip() or p.stdout.strip())
            sites._besitzer(ordner)
            anwendungen.php_ordner(ANWENDUNG, ordner)
            util.web_kennzeichnen(ordner)
        except BaseException:
            # nur das eben Angelegte wieder entfernen, beim nächsten Aufruf beginnt es von vorn
            sites.loeschen(s["name"], dateien_loeschen=True)
            db.loesche_datenbank(s["datenbank"]["name"])
            db.loesche_benutzer(s["datenbank"]["benutzer"])
            raise
    pruefe_api(s["adresse"])
    print(f"\nFertig. Dein Forum: https://{s['adresse']}/\nLogge dich dort und im Spiel als „{admin['name']}“ ein.")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("\nAbgebrochen.")
    except Exception as fehler:  # noqa: BLE001
        sys.exit(f"\nDas hat nicht geklappt: {getattr(fehler, 'meldung', fehler)}")
