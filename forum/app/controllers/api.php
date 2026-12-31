<?php
declare(strict_types=1);

/**
 * Schnittstelle für Spiele: registrieren, einloggen und einem Spielserver beweisen, wer man ist.
 *
 * Aufruf: POST index.php?p=api&do=…  mit JSON, Antwort immer JSON: {"ok": true, …} oder {"ok": false, "code", "fehler"}
 *   info         → registrierung, min, max
 *   registrieren   username, email, password, terms  → token, konto (oder „hinweis“, wenn noch etwas fehlt)
 *   einloggen      username (oder E-Mail), password  → token, konto
 *   ich            token → konto
 *   ausloggen      token
 *   ticket         token → ticket, gilt einmal und eine Minute. Nur das Ticket geht an den Spielserver
 *   pruefen        ticket → konto (ruft der Spielserver auf)
 * Forum und Verwaltung im Spiel stehen in api_spiel.php.
 *
 * Token und Tickets liegen nur als Prüfsumme in der Datenbank. Es gibt weder Sitzung noch Cookie, und
 * application/json ist Pflicht: Fremde Webseiten können den Browser eines Mitglieds so nichts aufrufen lassen.
 */
const API_TICKET_SECONDS = 60;
const API_TOKEN_DAYS = 365;      // so lange ohne Benutzung, dann muss man sich neu anmelden

function page_api(): void
{
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    header('X-Content-Type-Options: nosniff');
    $actions = ['info' => 'api_info', 'registrieren' => 'api_register', 'einloggen' => 'api_login', 'ich' => 'api_me',
        'ausloggen' => 'api_logout', 'ticket' => 'api_ticket', 'pruefen' => 'api_check',
        'foren' => 'api_forums', 'themen' => 'api_threads', 'thema' => 'api_posts', 'bild' => 'api_image', 'schreiben' => 'api_new_thread', 'antworten' => 'api_reply',
        'stand' => 'api_state', 'loeschen' => 'api_delete', 'mitglieder' => 'api_members', 'rang' => 'api_rank', 'sperren' => 'api_ban', 'entsperren' => 'api_unban',
        'protokoll' => 'api_log', 'konten' => 'api_accounts', 'konto_loeschen' => 'api_account_delete', 'vorab_release' => 'api_early_release'];
    $handler = $actions[(string)($_GET['do'] ?? '')] ?? null;
    if ($handler === null) {
        api_fail('unbekannt', 'Diese Funktion gibt es nicht.', 404);
    }
    if (!is_post() || !str_starts_with(strtolower((string)($_SERVER['CONTENT_TYPE'] ?? '')), 'application/json')) {
        api_fail('anfrage', 'Nur POST mit JSON ist erlaubt.', 400);
    }
    $in = json_decode((string)file_get_contents('php://input', false, null, 0, $handler === 'api_new_thread' ? 1_000_000 : 65536), true);   // ein neues Thema kann ein Bild mitbringen
    if (!is_array($in)) {
        api_fail('anfrage', 'Die Anfrage ist kein gültiges JSON.', 400);
    }
    api_tables();
    bans_expire();
    $handler($in);
}

function api_send(array $data, int $status = 200): never
{
    http_response_code($status);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_INVALID_UTF8_SUBSTITUTE);
    exit;
}

function api_ok(array $data = []): never
{
    api_send(['ok' => true] + $data);
}

function api_fail(string $code, string $text, int $status = 422): never
{
    api_send(['ok' => false, 'code' => $code, 'fehler' => $text], $status);
}

function api_text(array $in, string $key): string
{
    return is_string($in[$key] ?? null) ? $in[$key] : '';
}

/** Legt die Tabellen beim ersten Aufruf an, damit ein vorhandenes Forum nach dem Update nichts einrichten muss. */
function api_tables(): void
{
    static $done = false;
    if ($done) {
        return;
    }
    q('CREATE TABLE IF NOT EXISTS api_tokens (
         token_hash CHAR(64) NOT NULL PRIMARY KEY,
         user_id INT UNSIGNED NOT NULL,
         used_at INT UNSIGNED NOT NULL,
         KEY idx_api_tokens_user (user_id),
         CONSTRAINT fk_api_tokens_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    q('CREATE TABLE IF NOT EXISTS api_tickets (
         ticket_hash CHAR(64) NOT NULL PRIMARY KEY,
         user_id INT UNSIGNED NOT NULL,
         expires_at INT UNSIGNED NOT NULL,
         CONSTRAINT fk_api_tickets_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    q('CREATE TABLE IF NOT EXISTS api_tries (
         id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
         who CHAR(64) NOT NULL,
         at INT UNSIGNED NOT NULL,
         KEY idx_api_tries (who, at)
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    $done = true;
}

/* ---------- Bremse gegen Ausprobieren ---------- */

/** Adressen und Namen stehen nur als Prüfsumme in der Tabelle. */
function api_who(string $kind, string $value): string
{
    return hash_hmac('sha256', $kind . '|' . mb_strtolower($value), csrf_secret());
}

function api_note(string $who): void
{
    q('INSERT INTO api_tries (who, at) VALUES (?, ?)', [$who, time()]);
}

function api_limit(string $who, int $most, int $seconds): void
{
    if (random_int(1, 50) === 1) {
        q('DELETE FROM api_tries WHERE at < ?', [time() - 86400]);
    }
    if ((int)q('SELECT COUNT(*) FROM api_tries WHERE who = ? AND at > ?', [$who, time() - $seconds])->fetchColumn() >= $most) {
        api_fail('zu_oft', 'Zu viele Versuche. Bitte warte eine Weile.', 429);
    }
}

/* ---------- Konten ---------- */

function api_account(array $u): array
{
    return ['id' => (int)$u['id'], 'name' => $u['username'], 'rolle' => $u['is_admin'] ? 'admin' : ($u['is_moderator'] ? 'moderator' : 'mitglied')];
}

/** Bricht ab, wenn das Konto gerade nicht spielen darf. */
function api_allowed(array $u): void
{
    $why = account_blocked($u);
    if ($why !== null) {
        api_fail($u['status'] === 'banned' || $u['is_banned'] ? 'gesperrt' : 'wartet', $why, 403);
    }
}

const API_USER = 'SELECT u.*, g.is_admin, g.is_moderator, g.is_banned FROM users u JOIN usergroups g ON g.id = u.group_id ';

function api_issue(int $userId): string
{
    $token = bin2hex(random_bytes(32));
    q('DELETE FROM api_tokens WHERE used_at < ?', [time() - API_TOKEN_DAYS * 86400]);
    q('INSERT INTO api_tokens (token_hash, user_id, used_at) VALUES (?, ?, ?)', [hash('sha256', $token), $userId, time()]);
    return $token;
}

function api_user(array $in): array
{
    $hash = hash('sha256', api_text($in, 'token'));
    $u = q(API_USER . 'JOIN api_tokens t ON t.user_id = u.id WHERE t.token_hash = ? AND t.used_at > ?', [$hash, time() - API_TOKEN_DAYS * 86400])->fetch();
    if (!$u) {
        api_fail('abgemeldet', 'Du bist nicht mehr angemeldet. Bitte logge dich neu ein.', 401);
    }
    api_allowed($u);
    q('UPDATE api_tokens SET used_at = ? WHERE token_hash = ?', [time(), $hash]);
    return $u;
}

/** Beendet alle Anmeldungen in Spielen, zum Beispiel nach einem neuen Passwort. */
function api_logout_everywhere(int $userId): void
{
    api_tables();
    q('DELETE FROM api_tokens WHERE user_id = ?', [$userId]);
    q('DELETE FROM api_tickets WHERE user_id = ?', [$userId]);
}

/* ---------- Funktionen ---------- */

function api_info(array $in): never
{
    api_ok(['api_version' => 2, 'funktionen' => ['konto_loeschen', 'vorab_release'], 'registrierung' => setting('allow_registration') === '1', 'min' => (int)setting('username_min', '3'), 'max' => (int)setting('username_max', '24')]);
}

function api_register(array $in): never
{
    if (setting('allow_registration') !== '1') {
        api_fail('geschlossen', 'Neue Registrierungen sind im Moment nicht möglich.', 403);
    }
    // Statt der Sicherheitsfrage der Webseite: nur wenige neue Konten je Anschluss
    $made = api_who('neu', client_ip());
    $tried = api_who('neu-versuch', client_ip());
    api_limit($made, 5, 86400);
    api_limit($tried, 40, 3600);
    api_note($tried);
    $name = trim(api_text($in, 'username'));
    $email = trim(api_text($in, 'email'));
    $password = api_text($in, 'password');
    $errors = account_errors($name, $email, $password);
    if (($in['terms'] ?? false) !== true) {
        $errors[] = 'Bitte akzeptiere die Nutzungsbedingungen.';
    }
    if ($errors) {
        api_fail('eingabe', implode("\n", $errors));
    }
    $u = create_account($name, $email, $password);
    if ($u === null) {
        api_fail('eingabe', 'Diesen Benutzernamen oder diese E-Mail-Adresse gibt es schon.');
    }
    api_note($made);
    if ($u['status'] !== 'active') {
        api_ok(['hinweis' => $u['status'] === 'pending_email' ? 'Wir haben dir eine E-Mail mit einem Bestätigungslink geschickt. Danach kannst du dich einloggen.'
            : 'Dein Konto wird vom Team geprüft und dann freigeschaltet. Danach kannst du dich einloggen.']);
    }
    api_ok(['token' => api_issue($u['id']), 'konto' => ['id' => $u['id'], 'name' => $name, 'rolle' => 'mitglied']]);
}

function api_login(array $in): never
{
    $name = trim(api_text($in, 'username'));
    $password = api_text($in, 'password');
    $limits = [[api_who('ip', client_ip()), 30], [api_who('ip-name', client_ip() . '|' . $name), 8], [api_who('name', $name), 60]];
    foreach ($limits as [$who, $most]) {
        api_limit($who, $most, 900);
    }
    $u = q(API_USER . 'WHERE u.username = ? OR u.email = ?', [$name, $name])->fetch();
    if (!$u) {
        password_hash($password, PASSWORD_DEFAULT);   // dauert so lange wie das Prüfen, sonst verrät die Zeit, welche Namen es gibt
    }
    if (!$u || !password_verify($password, $u['password_hash'])) {
        foreach ($limits as [$who]) {
            api_note($who);
        }
        api_fail('falsch', 'Benutzername oder Passwort ist falsch.', 401);
    }
    api_allowed($u);
    refresh_password_hash($u, $password);
    q('UPDATE users SET last_active_at = NOW() WHERE id = ?', [$u['id']]);
    api_ok(['token' => api_issue((int)$u['id']), 'konto' => api_account($u)]);
}

function api_me(array $in): never
{
    api_ok(['konto' => api_account(api_user($in))]);
}

function api_logout(array $in): never
{
    q('DELETE FROM api_tokens WHERE token_hash = ?', [hash('sha256', api_text($in, 'token'))]);
    api_ok();
}

function api_ticket(array $in): never
{
    $u = api_user($in);
    $ticket = bin2hex(random_bytes(32));
    q('DELETE FROM api_tickets WHERE expires_at < ?', [time()]);
    q('INSERT INTO api_tickets (ticket_hash, user_id, expires_at) VALUES (?, ?, ?)', [hash('sha256', $ticket), $u['id'], time() + API_TICKET_SECONDS]);
    api_ok(['ticket' => $ticket]);
}

function api_check(array $in): never
{
    $hash = hash('sha256', api_text($in, 'ticket'));
    $u = q(API_USER . 'JOIN api_tickets t ON t.user_id = u.id WHERE t.ticket_hash = ? AND t.expires_at >= ?', [$hash, time()])->fetch();
    // Nur wer das Ticket wirklich löscht, bekommt die Antwort: So gilt es auch bei zwei gleichzeitigen Anfragen einmal
    if (q('DELETE FROM api_tickets WHERE ticket_hash = ?', [$hash])->rowCount() !== 1 || !$u) {
        api_fail('ticket', 'Diese Anmeldung ist abgelaufen. Bitte versuche es noch einmal.', 401);
    }
    api_allowed($u);
    if (!empty($in['preview']) && (!function_exists('early_allowed') || !early_allowed($u))) {
        api_fail('vorab', 'Dieser Testserver ist nur für Administratoren und aktive Patreon-Mitglieder.', 403);
    }
    q('UPDATE users SET last_active_at = NOW() WHERE id = ?', [$u['id']]);
    api_ok(['konto' => api_account($u), 'preview_allowed' => !empty($in['preview'])]);
}
