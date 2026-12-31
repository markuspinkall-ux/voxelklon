# Patreon-Vorabzugang (ab 0.22.0)

Die erste Version mit dieser Funktion muss **öffentlich** erscheinen. Erst danach
die Vorabfreigabe einschalten, weil die bisherigen Clients und Server noch keine
geschützten Downloads unterstützen.

## Einrichtung (nur durch den Betreiber, niemals Schlüssel ins Repo kopieren)

1. Patreon OAuth-Client unter https://www.patreon.com/portal/registration/register anlegen.
   Callback exakt: `https://creaos.duckdns.org/hijacked-ship/index.php?p=patreon`.
   Die Kampagnen-ID der eigenen Patreon-Seite ermitteln. Kein Passwort oder Token
   an Spieler weitergeben. Mitglieder verknüpfen in den Forum-Kontoeinstellungen
   ihre eigene Patreon-Identität. Nur aktive bezahlte Mitgliedschaften dieser
   Kampagne und Spieladministratoren bekommen Vorabzugriff.
2. Das Forum auf 0.9.0 aktualisieren. In seiner bestehenden, nicht öffentlich
   erreichbaren `config.php` den folgenden Eintrag zum zurückgegebenen Array
   hinzufügen. Tatsächliche Werte ausschließlich auf dem Server hinterlegen.
   PHP benötigt curl und sodium. Die Verschlüsselungskennung dauerhaft sichern.

   ```php
   'early_access' => [
       'public_url' => 'https://creaos.duckdns.org/hijacked-ship',
       'client_id' => 'PATREON_CLIENT_ID',
       'client_secret' => 'PATREON_CLIENT_SECRET',
       'campaign_id' => 'PATREON_CAMPAIGN_ID',
       'storage_key' => 'GENERATE_INDEPENDENT_RANDOM_KEY',
       'github_token' => 'GITHUB_TOKEN_WITH_DRAFT_RELEASE_ACCESS',
   ],
   ```

   Zufälligen Schlüssel lokal mit `openssl rand -hex 32` erzeugen.
   GitHub-Token auf genau dieses Repository beschränken; Zugriff auf
   Release-Entwürfe erfordert entsprechende Repository-Berechtigungen.
3. Spielserver nach dem öffentlichen 0.22.0-Update konfigurieren. Als root
   eine geschützte systemd-EnvironmentFile mit Modus 0600 erstellen, darin
   `HS_GITHUB_TOKEN=...` setzen. Über `sudo systemctl edit
   gibeon-spiel-hijacked-ship` die Datei als `EnvironmentFile=` unter
   `[Service]` hinzufügen. Dienst danach neu starten. UDP-Port 24681 wie
   den Hauptport 24680 freigeben. Vorabserver erhält eine eigene Welt und
   einen eigenen Status; die reguläre Welt wird nicht kopiert oder verändert.
4. Im GitHub-Repository unter Settings → Secrets and variables → Actions
   ein Secret `HS_EARLY_ARTIFACT_KEY` (eigenständiger zufälliger Schlüssel,
   mindestens 32 Zeichen) anlegen. Erst wenn die vorige Einrichtung getestet
   ist, die Repository-Variable `HS_EARLY_ACCESS` auf `true` setzen.

## Ablauf

Nach erfolgreichen Builds und Tests werden alle Releasepakete als Entwurf
hochgeladen. Erst dann beginnt die zweistündige Frist. Die GitHub-Actions-Artefakte
sind verschlüsselt, solange die Einstellung aktiv ist. Berechtigte Accounts
erhalten über das Forum zeitlich begrenzte Downloadlinks. Vorabprogramme landen
in einem separaten Installationsordner und starten auf UDP-Port 24681. Für
reguläre Spieler bleibt die letzte öffentliche Version verfügbar. Nach Ablauf
wird der Entwurf veröffentlicht; das bestehende automatische Serverupdate
übernimmt die öffentliche Version, sobald niemand mehr spielt.

Die Vorschauwelt ist nur eine Testwelt, Spielfortschritt wird nicht übertragen.
Der Quellcode bleibt öffentlich und berechtigte Spieler können heruntergeladene
Dateien weitergeben; das System ist kein DRM. Ein Ausfall von Patreon, Forum oder
GitHub darf keinen nicht berechtigten Vorabzugang gewähren. Die erste öffentliche
Installation und ein echter Patreon-OAuth-Login müssen vor Aktivierung geprüft
werden.
