<?php
declare(strict_types=1);

/**
 * Private Nachrichten: Unterhaltungen zwischen zwei Mitgliedern.
 * Nur die beiden Beteiligten sehen sie – auch Admins nicht (kein Lesen im ACP).
 * Löscht einer die Unterhaltung, verschwindet sie nur bei ihm; schreibt der andere wieder, taucht sie neu auf.
 */

const PN_MAX_LEN = 10000;
const PN_PRO_STUNDE = 40;

function pn_tabellen(): void
{
    static $da = false;
    if ($da) {
        return;
    }
    q('CREATE TABLE IF NOT EXISTS pm_conversations (
         id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
         user_a INT UNSIGNED NOT NULL,
         user_b INT UNSIGNED NOT NULL,
         last_message_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
         last_message_id INT UNSIGNED NOT NULL DEFAULT 0,
         read_a INT UNSIGNED NOT NULL DEFAULT 0, read_b INT UNSIGNED NOT NULL DEFAULT 0,
         hidden_a INT UNSIGNED NOT NULL DEFAULT 0, hidden_b INT UNSIGNED NOT NULL DEFAULT 0,
         UNIQUE KEY uq_pm_pair (user_a, user_b),
         KEY idx_pm_b (user_b),
         CONSTRAINT fk_pm_a FOREIGN KEY (user_a) REFERENCES users(id) ON DELETE CASCADE,
         CONSTRAINT fk_pm_b FOREIGN KEY (user_b) REFERENCES users(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    q('CREATE TABLE IF NOT EXISTS pm_messages (
         id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
         conversation_id INT UNSIGNED NOT NULL,
         sender_id INT UNSIGNED NOT NULL,
         body MEDIUMTEXT NOT NULL,
         created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
         KEY idx_pm_conv (conversation_id, id),
         KEY idx_pm_sender (sender_id, created_at),
         CONSTRAINT fk_pmm_conv FOREIGN KEY (conversation_id) REFERENCES pm_conversations(id) ON DELETE CASCADE,
         CONSTRAINT fk_pmm_sender FOREIGN KEY (sender_id) REFERENCES users(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    $da = true;
}

/** Seite der Unterhaltung für den Benutzer: 'a' oder 'b'. */
function pn_seite(array $c, int $uid): ?string
{
    return (int)$c['user_a'] === $uid ? 'a' : ((int)$c['user_b'] === $uid ? 'b' : null);
}

/** Ungelesene Unterhaltungen (für die Kopfleiste) – ohne Tabelle einfach 0. */
function pn_ungelesen(int $uid): int
{
    static $n = null;
    if ($n !== null) {
        return $n;
    }
    try {
        // „gelesen“ und „gelöscht“ merken sich die Nummer der letzten Nachricht – nicht die Uhrzeit (sekundengenau zu grob)
        $n = (int)q('SELECT COUNT(*) FROM pm_conversations c
                     WHERE (c.user_a = ? AND EXISTS (SELECT 1 FROM pm_messages m WHERE m.conversation_id = c.id AND m.sender_id <> ?
                                                     AND m.id > c.read_a AND m.id > c.hidden_a))
                        OR (c.user_b = ? AND EXISTS (SELECT 1 FROM pm_messages m WHERE m.conversation_id = c.id AND m.sender_id <> ?
                                                     AND m.id > c.read_b AND m.id > c.hidden_b))',
            [$uid, $uid, $uid, $uid])->fetchColumn();
    } catch (PDOException $e) {
        $n = 0;
    }
    return $n;
}

/** Nachricht in die Unterhaltung mit $an schreiben (legt sie bei Bedarf an). Gibt die Unterhaltungs-ID zurück. */
function pn_senden(array $von, array $an, string $text): int
{
    pn_tabellen();
    [$a, $b] = (int)$von['id'] < (int)$an['id'] ? [(int)$von['id'], (int)$an['id']] : [(int)$an['id'], (int)$von['id']];
    db()->beginTransaction();
    q('INSERT INTO pm_conversations (user_a, user_b) VALUES (?, ?) ON DUPLICATE KEY UPDATE id = LAST_INSERT_ID(id)', [$a, $b]);
    $cid = (int)db()->lastInsertId();
    q('INSERT INTO pm_messages (conversation_id, sender_id, body) VALUES (?, ?, ?)', [$cid, $von['id'], $text]);
    $mid = (int)db()->lastInsertId();
    $seite = (int)$von['id'] === $a ? 'a' : 'b';
    q("UPDATE pm_conversations SET last_message_at = NOW(), last_message_id = ?, read_$seite = ? WHERE id = ?", [$mid, $mid, $cid]);
    db()->commit();
    return $cid;
}

/** Prüft Text und Empfänger; gibt eine Fehlerliste zurück. */
function pn_pruefen(array $von, ?array $an, string $text): array
{
    $err = [];
    if (!can_post()) {
        $err[] = 'Du kannst gerade keine Nachrichten schreiben.';
    }
    if (!$an || $an['status'] !== 'active') {
        $err[] = 'Dieses Mitglied gibt es nicht (mehr).';
    } elseif ((int)$an['id'] === (int)$von['id']) {
        $err[] = 'Du kannst dir nicht selbst schreiben.';
    }
    if (trim($text) === '') {
        $err[] = 'Bitte schreib eine Nachricht.';
    } elseif (mb_strlen($text) > PN_MAX_LEN) {
        $err[] = 'Die Nachricht ist zu lang (höchstens ' . fmt_num(PN_MAX_LEN) . ' Zeichen).';
    }
    if (!$err) {
        pn_tabellen();
        $zuletzt = (int)q('SELECT COUNT(*) FROM pm_messages WHERE sender_id = ? AND created_at > NOW() - INTERVAL 1 HOUR', [$von['id']])->fetchColumn();
        if ($zuletzt >= PN_PRO_STUNDE && !$von['is_admin']) {
            $err[] = 'Du hast in der letzten Stunde sehr viele Nachrichten geschrieben. Bitte warte etwas.';
        }
    }
    return $err;
}

function page_messages(): void
{
    $u = require_login();
    pn_tabellen();
    $uid = (int)$u['id'];
    $rows = q('SELECT c.*, o.id AS other_id, o.username AS other_name,
                      (SELECT m.body FROM pm_messages m WHERE m.conversation_id = c.id ORDER BY m.id DESC LIMIT 1) AS last_body,
                      (SELECT m.sender_id FROM pm_messages m WHERE m.conversation_id = c.id ORDER BY m.id DESC LIMIT 1) AS last_sender
               FROM pm_conversations c
               JOIN users o ON o.id = IF(c.user_a = ?, c.user_b, c.user_a)
               WHERE (c.user_a = ? AND c.hidden_a < c.last_message_id)
                  OR (c.user_b = ? AND c.hidden_b < c.last_message_id)
               ORDER BY c.last_message_at DESC LIMIT 200', [$uid, $uid, $uid])->fetchAll();
    foreach ($rows as &$r) {
        $s = pn_seite($r, $uid);
        $r['unread'] = (int)$r['last_sender'] !== $uid && (int)$r['read_' . $s] < (int)$r['last_message_id'];
    }
    unset($r);
    view('messages', ['title' => 'Nachrichten', 'convs' => $rows]);
}

function page_message(): void
{
    $u = require_login();
    pn_tabellen();
    $c = q('SELECT * FROM pm_conversations WHERE id = ?', [input_int('id')])->fetch();
    $s = $c ? pn_seite($c, (int)$u['id']) : null;
    if (!$s) {
        not_found('Diese Unterhaltung gibt es nicht.');
    }
    $other = q('SELECT id, username, status FROM users WHERE id = ?', [$s === 'a' ? $c['user_b'] : $c['user_a']])->fetch();
    $errors = [];
    $text = '';
    if (is_post()) {
        require_post();
        if (isset($_POST['loeschen'])) {
            q("UPDATE pm_conversations SET hidden_$s = last_message_id WHERE id = ?", [$c['id']]);
            flash('success', 'Die Unterhaltung ist bei dir gelöscht.');
            redirect(url('messages'));
        }
        $text = input('body');
        $errors = pn_pruefen($u, $other ?: null, $text);
        if (!$errors) {
            pn_senden($u, $other, $text);
            redirect(url('message', ['id' => $c['id']]) . '#neu');
        }
    }
    $msgs = q('SELECT m.*, u.username FROM pm_messages m JOIN users u ON u.id = m.sender_id
               WHERE m.conversation_id = ? AND m.id > ? ORDER BY m.id', [$c['id'], (int)$c['hidden_' . $s]])->fetchAll();
    q("UPDATE pm_conversations SET read_$s = last_message_id WHERE id = ?", [$c['id']]);
    view('message', ['title' => 'Nachrichten mit ' . ($other['username'] ?? '?'), 'conv' => $c, 'other' => $other,
                     'msgs' => $msgs, 'errors' => $errors, 'text' => $text, 'me' => $u]);
}

function page_new_message(): void
{
    $u = require_login();
    $errors = [];
    $to = input('to');
    $an = null;
    if (input_int('id')) {
        $an = q('SELECT id, username, status FROM users WHERE id = ?', [input_int('id')])->fetch() ?: null;
        $to = $an['username'] ?? '';
    }
    $text = '';
    if (is_post()) {
        require_post();
        $to = trim(input('to'));
        $text = input('body');
        $an = q('SELECT id, username, status FROM users WHERE username = ?', [$to])->fetch() ?: null;
        $errors = pn_pruefen($u, $an, $text);
        if (!$errors) {
            $cid = pn_senden($u, $an, $text);
            flash('success', 'Nachricht an ' . $an['username'] . ' gesendet.');
            redirect(url('message', ['id' => $cid]) . '#neu');
        }
    }
    view('newmessage', ['title' => 'Neue Nachricht', 'to' => $to, 'text' => $text, 'errors' => $errors]);
}
