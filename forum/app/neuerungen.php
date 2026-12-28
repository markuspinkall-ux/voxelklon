<?php
declare(strict_types=1);

/**
 * Kündigt jede neue Version des Spiels im Forum an: neue Funktionen, Verbesserungen und behobene Fehler.
 *
 * Die Texte stehen in neuerungen.json im Repository des Spiels. Ein Eintrag erscheint erst, wenn es seine Version
 * auch zum Herunterladen gibt. Ändert sich ein Text später, ändert sich der Beitrag mit. Gelöschte kommen nicht wieder.
 * Läuft von selbst nach einem Aufruf des Forums, höchstens alle 10 Minuten. Der Spielserver fragt das Forum ständig,
 * deshalb braucht es dafür keinen Besucher.
 */

const NEWS_SOURCE = 'https://raw.githubusercontent.com/markuspinkall-ux/voxelklon/main/neuerungen.json';
const NEWS_RELEASES = 'https://api.github.com/repos/markuspinkall-ux/voxelklon/releases?per_page=100';
const NEWS_INTERVAL = 600;
const NEWS_AUTHOR = 'Hijacked Ship';

function news_tick(): void
{
    try {
        $last = (string)setting('news_checked', '0');
        if (setting('news_on', '1') !== '1' || time() - (int)$last < NEWS_INTERVAL) {
            return;
        }
        // Nur ein Aufruf gleichzeitig: Wer den Zeitstempel weiterschreibt, darf prüfen
        q('INSERT IGNORE INTO settings (name, value) VALUES ("news_checked", "0")');
        if (q('UPDATE settings SET value = ? WHERE name = "news_checked" AND value = ?', [(string)time(), $last])->rowCount() !== 1) {
            return;
        }
        session_write_close();
        if (function_exists('fastcgi_finish_request')) {
            fastcgi_finish_request();   // die Seite ist fertig, niemand wartet auf GitHub
        }
        set_setting('news_status', date('d.m.Y, H:i') . ' Uhr: ' . news_run());
    } catch (Throwable $e) {
        error_log('Neuerungen: ' . $e->getMessage());
    }
}

/** Trägt ein, was fehlt, und sagt, was geschehen ist. */
function news_run(): string
{
    $forum = q('SELECT * FROM forums WHERE title = "Ankündigungen" ORDER BY id LIMIT 1')->fetch();
    if (!$forum) {
        return 'Es gibt keinen Bereich „Ankündigungen“.';
    }
    $entries = news_fetch(NEWS_SOURCE);
    if ($entries === null) {
        return 'Die Neuerungen waren nicht erreichbar.';
    }
    $entries = array_values(array_filter($entries, fn($e) => is_array($e) && preg_match('/^\d+\.\d+\.\d+$/', (string)($e['version'] ?? ''))));
    usort($entries, fn($a, $b) => version_compare($a['version'], $b['version']));
    $seen = json_decode((string)setting('news_seen', '[]'), true) ?: [];
    $open = array_filter($entries, fn($e) => ($seen[$e['version']]['h'] ?? '') !== news_hash($e));
    if (!$open) {
        return 'Alles angekündigt.';
    }
    $released = [];
    foreach (news_fetch(NEWS_RELEASES) ?? [] as $r) {
        if (is_array($r) && !($r['draft'] ?? true) && !($r['prerelease'] ?? true)) {
            $released[ltrim((string)$r['tag_name'], 'v')] = strtotime((string)$r['published_at']) ?: time();
        }
    }
    $new = $changed = 0;
    $author = null;
    foreach ($open as $e) {
        $v = $e['version'];
        $known = $seen[$v] ?? null;
        if ($known) {
            $post = q('SELECT id, thread_id FROM posts WHERE id = ?', [(int)$known['p']])->fetch();
            if ($post) {
                q('UPDATE posts SET body = ?, edited_at = NOW() WHERE id = ?', [news_body($e), $post['id']]);
                q('UPDATE threads SET title = ? WHERE id = ?', [news_title($e), $post['thread_id']]);
                $changed++;
            }
            $seen[$v]['h'] = news_hash($e);
            continue;
        }
        if (!isset($released[$v])) {
            continue;   // noch nicht erschienen
        }
        $author ??= news_author();
        db()->beginTransaction();
        q('INSERT INTO threads (forum_id, user_id, title, created_at) VALUES (?, ?, ?, FROM_UNIXTIME(?))', [$forum['id'], $author, news_title($e), $released[$v]]);
        $tid = (int)db()->lastInsertId();
        q('INSERT INTO posts (thread_id, user_id, body, created_at) VALUES (?, ?, ?, FROM_UNIXTIME(?))', [$tid, $author, news_body($e), $released[$v]]);
        $seen[$v] = ['h' => news_hash($e), 'p' => (int)db()->lastInsertId()];
        set_setting('news_seen', json_encode($seen));
        db()->commit();
        recount_thread($tid);
        $new++;
    }
    set_setting('news_seen', json_encode($seen));
    if ($new) {
        recount_forum((int)$forum['id']);
        recount_user($author);
    }
    return $new || $changed ? "$new neu angekündigt, $changed geändert." : 'Wartet, bis die nächste Version erschienen ist.';
}

function news_fetch(string $url): ?array
{
    $raw = @file_get_contents($url, false, stream_context_create(['http' => ['timeout' => 8, 'user_agent' => 'Hijacked-Ship-Forum/' . APP_VERSION]]));
    $data = is_string($raw) ? json_decode($raw, true) : null;
    return is_array($data) ? $data : null;
}

function news_title(array $e): string
{
    return mb_strimwidth('Version ' . $e['version'] . (!empty($e['titel']) ? ': ' . $e['titel'] : ''), 0, 160, '…');
}

function news_body(array $e): string
{
    $out = [];
    foreach (['neu' => 'Neu', 'verbessert' => 'Verbessert', 'behoben' => 'Behoben'] as $k => $label) {
        $items = array_filter((array)($e[$k] ?? []), 'is_string');
        if ($items) {
            $out[] = "[b]{$label}[/b]\n[list]\n" . implode("\n", array_map(fn($i) => '[*]' . $i, $items)) . "\n[/list]";
        }
    }
    return implode("\n", $out);
}

function news_hash(array $e): string
{
    return sha1(news_title($e) . "\n" . news_body($e));
}

/** Eigenes Konto für die Ankündigungen. Ohne Passwort, einloggen kann sich damit niemand. */
function news_author(): int
{
    $id = (int)setting('news_author', '0');
    if ($id && q('SELECT 1 FROM users WHERE id = ?', [$id])->fetchColumn()) {
        return $id;
    }
    $name = NEWS_AUTHOR;
    for ($n = 2; q('SELECT 1 FROM users WHERE username = ?', [$name])->fetchColumn(); $n++) {
        $name = NEWS_AUTHOR . ' ' . $n;   // den Namen hat schon ein Mitglied
    }
    q('INSERT INTO users (username, email, password_hash, group_id, status, custom_title) VALUES (?, ?, "", 4, "active", "Neuigkeiten")', [$name, bin2hex(random_bytes(8)) . '@ankuendigungen.invalid']);
    $id = (int)db()->lastInsertId();
    set_setting('news_author', (string)$id);
    // Ab jetzt eröffnet hier nur noch das Team Themen, antworten dürfen alle
    q('UPDATE forums SET allow_threads = 0 WHERE title = "Ankündigungen"');
    return $id;
}
