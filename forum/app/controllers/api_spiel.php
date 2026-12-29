<?php
declare(strict_types=1);

/**
 * Forum und Verwaltung im Spiel. Alle Funktionen brauchen „token“ und benutzen dieselben Rechte wie die Webseite.
 *   foren                                    → foren, rechte
 *   themen         forum, seite              → themen, seiten
 *   thema          thema, seite (0 = letzte) → thema, beitraege, seite, seiten
 *   bild           beitrag                   → bild (JPEG, Base64)
 *   schreiben      forum, titel, text, bild  → thema
 *   antworten      thema, text
 *   stand          thema, stand, zu          (Moderation)
 *   loeschen       beitrag                   (Moderation, beim ersten Beitrag das ganze Thema)
 *   mitglieder     filter, suche, ids, seite (Moderation) → mitglieder, seiten
 *   rang           konto, moderator          (nur Admin)
 *   sperren        konto, tage (0 = dauerhaft), grund
 *   konto_loeschen konto, bestaetigung       (nur Admin, Kontodaten endgültig entfernen)
 *   entsperren     konto
 *   protokoll      seite                     → eintraege, seiten
 * Ohne token, für den Spielserver:
 *   konten         ids → konten: Rang und Sperre der Konten, die gerade spielen
 */
const THREAD_STATES = ['geplant' => 'Geplant', 'in_arbeit' => 'In Arbeit', 'behoben' => 'Behoben', 'abgelehnt' => 'Kommt nicht'];
const MOD_BAN_DAYS = 7;          // länger dürfen nur Admins sperren
const POST_IMAGE_WIDE = 1280;

/** Tabellen, die es im ersten Forum noch nicht gab. Sie entstehen beim ersten Gebrauch. */
function game_tables(): void
{
    static $done = false;
    if ($done) {
        return;
    }
    q('CREATE TABLE IF NOT EXISTS account_bans (
         user_id INT UNSIGNED NOT NULL PRIMARY KEY,
         ends_at INT UNSIGNED NULL,
         reason VARCHAR(200) NOT NULL DEFAULT "",
         by_user INT UNSIGNED NOT NULL,
         CONSTRAINT fk_account_bans_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    q('CREATE TABLE IF NOT EXISTS mod_log (
         id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
         at INT UNSIGNED NOT NULL,
         by_name VARCHAR(60) NOT NULL,
         what VARCHAR(400) NOT NULL
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');
    q('CREATE TABLE IF NOT EXISTS post_images (
         post_id INT UNSIGNED NOT NULL PRIMARY KEY,
         image MEDIUMBLOB NOT NULL,
         CONSTRAINT fk_post_images_post FOREIGN KEY (post_id) REFERENCES posts(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    q('CREATE TABLE IF NOT EXISTS thread_states (
         thread_id INT UNSIGNED NOT NULL PRIMARY KEY,
         state VARCHAR(20) NOT NULL,
         CONSTRAINT fk_thread_states_thread FOREIGN KEY (thread_id) REFERENCES threads(id) ON DELETE CASCADE
       ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
    $done = true;
}

/* ---------- Bearbeitungsstand und Bilder, auch für die Webseite ---------- */

/** thread_id → Stand */
function thread_states(array $threadIds): array
{
    if (!$threadIds) {
        return [];
    }
    game_tables();
    return q('SELECT thread_id, state FROM thread_states WHERE thread_id IN (' . implode(',', array_map('intval', $threadIds)) . ')')->fetchAll(PDO::FETCH_KEY_PAIR);
}

function set_thread_state(int $threadId, string $state): void
{
    game_tables();
    if (isset(THREAD_STATES[$state])) {
        q('REPLACE INTO thread_states (thread_id, state) VALUES (?, ?)', [$threadId, $state]);
    } else {
        q('DELETE FROM thread_states WHERE thread_id = ?', [$threadId]);
    }
}

/** Welche dieser Beiträge haben ein Bild? post_id → true */
function posts_with_image(array $postIds): array
{
    if (!$postIds) {
        return [];
    }
    game_tables();
    return array_fill_keys(q('SELECT post_id FROM post_images WHERE post_id IN (' . implode(',', array_map('intval', $postIds)) . ')')->fetchAll(PDO::FETCH_COLUMN), true);
}

/** Bild eines Beitrags, wenn der aktuelle Benutzer den Beitrag sehen darf. */
function post_image(int $postId): ?string
{
    game_tables();
    $r = q('SELECT i.image, p.is_approved, p.user_id, f.id AS fid, f.visibility FROM post_images i JOIN posts p ON p.id = i.post_id
            JOIN threads t ON t.id = p.thread_id JOIN forums f ON f.id = t.forum_id WHERE i.post_id = ?', [$postId])->fetch();
    if (!$r || !can_view_forum($r)) {
        return null;
    }
    $own = (int)$r['user_id'] === (int)(current_user()['id'] ?? 0);
    return $r['is_approved'] || $own || can_moderate((int)$r['fid'], 'approve_posts') ? $r['image'] : null;
}

function page_post_image(): void
{
    $image = post_image(input_int('id'));
    if ($image === null) {
        http_response_code(404);
        exit;
    }
    header('Content-Type: image/jpeg');
    header('X-Content-Type-Options: nosniff');
    header('Cache-Control: private, max-age=86400');
    echo $image;
    exit;
}

/** Prüft das Bild und schreibt es neu, damit nur Bildpunkte in der Datenbank landen. */
function clean_image(string $base64): ?string
{
    $raw = base64_decode($base64, true);
    $info = $raw ? @getimagesizefromstring($raw) : false;
    if (!$info || $info[2] !== IMAGETYPE_JPEG || $info[0] * $info[1] > 9_000_000 || !function_exists('imagecreatefromstring')) {
        return null;
    }
    $image = @imagecreatefromstring($raw);
    if ($image && $info[0] > POST_IMAGE_WIDE) {
        $image = imagescale($image, POST_IMAGE_WIDE);
    }
    if (!$image) {
        return null;
    }
    ob_start();
    imagejpeg($image, null, 82);
    return (string)ob_get_clean();
}

/* ---------- Sperren und Protokoll, auch für das Admin-Kontrollzentrum ---------- */

function mod_log(string $what): void
{
    game_tables();
    q('INSERT INTO mod_log (at, by_name, what) VALUES (?, ?, ?)', [time(), current_user()['username'] ?? '?', mb_substr($what, 0, 400)]);
}

/** Hebt abgelaufene Sperren auf und löscht Protokolleinträge nach einem Jahr. */
function bans_expire(): void
{
    game_tables();
    q('DELETE FROM mod_log WHERE at < ?', [time() - 365 * 86400]);
    foreach (q('SELECT user_id FROM account_bans WHERE ends_at IS NOT NULL AND ends_at <= ?', [time()])->fetchAll(PDO::FETCH_COLUMN) as $id) {
        ban_lift((int)$id);
    }
}

function ban_lift(int $userId): void
{
    game_tables();
    q("UPDATE users SET status = 'active', group_id = 4 WHERE id = ? AND status = 'banned'", [$userId]);
    q('DELETE FROM account_bans WHERE user_id = ?', [$userId]);
}

function ban_set(int $userId, ?int $endsAt, string $reason): void
{
    game_tables();
    q('DELETE FROM forum_moderators WHERE user_id = ?', [$userId]);
    q("UPDATE users SET status = 'banned', group_id = 6 WHERE id = ?", [$userId]);
    q('REPLACE INTO account_bans (user_id, ends_at, reason, by_user) VALUES (?, ?, ?, ?)', [$userId, $endsAt, $reason, (int)current_user()['id']]);
}

/** „Dieses Konto ist gesperrt bis … Grund: …“ */
function ban_text(int $userId): string
{
    game_tables();
    $b = q('SELECT ends_at, reason FROM account_bans WHERE user_id = ?', [$userId])->fetch();
    return 'Dieses Konto ist gesperrt' . ($b && $b['ends_at'] ? ' bis ' . date('d.m.Y, H:i', (int)$b['ends_at']) . ' Uhr' : '') . '.' . ($b && $b['reason'] !== '' ? ' Grund: ' . $b['reason'] : '');
}

/* ---------- Hilfen ---------- */

function api_int(array $in, string $key, int $default = 0): int
{
    return is_int($in[$key] ?? null) || is_float($in[$key] ?? null) ? (int)$in[$key] : $default;
}

/** Wer fragt? Danach gelten current_user() und alle Rechte der Webseite. */
function api_member(array $in): array
{
    $_SESSION['uid'] = (int)api_user($in)['id'];
    return current_user();
}

function api_staff(array $in): array
{
    $u = api_member($in);
    if (!$u['is_admin'] && !$u['is_moderator']) {
        api_fail('rechte', 'Dafür fehlen dir die Rechte.', 403);
    }
    return $u;
}

function api_forum(int $id): array
{
    $forum = get_forum($id);
    if (!$forum || !can_view_forum($forum)) {
        api_fail('fehlt', 'Diesen Bereich gibt es nicht mehr.', 404);
    }
    return $forum;
}

/** [Thema, Forum] */
function api_thread(int $id): array
{
    $thread = get_thread($id);
    if (!$thread) {
        api_fail('fehlt', 'Dieses Thema gibt es nicht mehr.', 404);
    }
    return [$thread, api_forum((int)$thread['forum_id'])];
}

/** Beitrag ohne BBCode, das Spiel zeigt reinen Text. */
function api_plain(string $text): string
{
    $text = str_replace("\r\n", "\n", $text);
    $text = preg_replace('~\[quote=(?:")?([^\]"]{1,40})(?:")?\](.*?)\[/quote\]\s*~is', "„$2“ ($1)\n", $text);
    $text = preg_replace('~\[quote\](.*?)\[/quote\]\s*~is', "„$1“\n", $text);
    $text = preg_replace('~\[url=(https?://[^\]\s]+)\](.*?)\[/url\]~i', '$2 ($1)', $text);
    $text = preg_replace('~\s*\[\*\]\s*~', "\n• ", $text);
    return trim(preg_replace(['~\[/?(b|i|u|s|code|list|url|img|quote)\]~i', '~\n{3,}~'], ['', "\n\n"], $text));
}

function api_pages(int $total, int $per, int $page): array
{
    return paginate($total, $per, $page === 0 ? PHP_INT_MAX : max(1, $page));
}

/* ---------- Forum ---------- */

function api_forums(array $in): never
{
    $u = api_member($in);
    $list = [];
    foreach (load_board_index() as $cat) {
        foreach ($cat['forums'] as $f) {
            $list[] = ['id' => (int)$f['id'], 'titel' => $f['title'], 'text' => $f['description'], 'fehler' => str_contains(mb_strtolower($f['title']), 'fehler'),
                'schreiben' => can_post() && ($f['allow_threads'] || can_moderate((int)$f['id'], 'close_pin'))];
        }
    }
    $news = home_announcement();
    api_ok(['foren' => $list, 'konto' => api_account($u), 'neu' => $news ? ['id' => (int)$news['id'], 'titel' => $news['title'], 'zeit' => (int)$news['at']] : null]);
}

function api_threads(array $in): never
{
    api_member($in);
    $forum = api_forum(api_int($in, 'forum'));
    $pg = api_pages((int)q('SELECT COUNT(*) FROM threads WHERE forum_id = ?', [$forum['id']])->fetchColumn(), 20, api_int($in, 'seite', 1));
    $rows = q("SELECT t.id, t.title, t.is_pinned, t.is_closed, t.reply_count, UNIX_TIMESTAMP(t.last_post_at) AS at, u.username
               FROM threads t JOIN users u ON u.id = t.user_id WHERE t.forum_id = ?
               ORDER BY t.is_pinned DESC, t.last_post_at DESC LIMIT {$pg['per']} OFFSET {$pg['offset']}", [$forum['id']])->fetchAll();
    $states = thread_states(array_column($rows, 'id'));
    api_ok(['themen' => array_map(fn($t) => ['id' => (int)$t['id'], 'titel' => $t['title'], 'von' => $t['username'], 'zeit' => (int)$t['at'], 'antworten' => (int)$t['reply_count'],
        'fest' => (bool)$t['is_pinned'], 'zu' => (bool)$t['is_closed'], 'stand' => $states[$t['id']] ?? ''], $rows), 'seite' => $pg['page'], 'seiten' => $pg['pages']]);
}

function api_posts(array $in): never
{
    $u = api_member($in);
    [$thread, $forum] = api_thread(api_int($in, 'thema'));
    $fid = (int)$forum['id'];
    $visible = can_moderate($fid, 'approve_posts') ? '1=1' : '(p.is_approved = 1 OR p.user_id = ' . (int)$u['id'] . ')';
    $pg = api_pages((int)q("SELECT COUNT(*) FROM posts p WHERE p.thread_id = ? AND $visible", [$thread['id']])->fetchColumn(), 15, api_int($in, 'seite', 1));
    $rows = q("SELECT p.id, p.body, p.is_approved, UNIX_TIMESTAMP(p.created_at) AS at, u.username, g.is_admin, g.is_moderator
               FROM posts p JOIN users u ON u.id = p.user_id JOIN usergroups g ON g.id = u.group_id
               WHERE p.thread_id = ? AND $visible ORDER BY p.id LIMIT {$pg['per']} OFFSET {$pg['offset']}", [$thread['id']])->fetchAll();
    $images = posts_with_image(array_column($rows, 'id'));
    $moderate = can_moderate($fid, 'close_pin');
    api_ok([
        'thema' => ['id' => (int)$thread['id'], 'forum' => $fid, 'titel' => $thread['title'], 'zu' => (bool)$thread['is_closed'], 'stand' => thread_states([$thread['id']])[$thread['id']] ?? '',
            'schreiben' => can_post() && (!$thread['is_closed'] || $moderate), 'moderieren' => $moderate, 'loeschen' => can_moderate($fid, 'delete_posts')],
        'beitraege' => array_map(fn($p) => ['id' => (int)$p['id'], 'von' => $p['username'], 'rolle' => $p['is_admin'] ? 'admin' : ($p['is_moderator'] ? 'moderator' : 'mitglied'),
            'zeit' => (int)$p['at'], 'text' => api_plain($p['body']), 'bild' => isset($images[$p['id']]), 'wartet' => !$p['is_approved']], $rows),
        'seite' => $pg['page'], 'seiten' => $pg['pages'],
    ]);
}

function api_image(array $in): never
{
    api_member($in);
    $image = post_image(api_int($in, 'beitrag'));
    if ($image === null) {
        api_fail('fehlt', 'Dieses Bild gibt es nicht mehr.', 404);
    }
    api_ok(['bild' => base64_encode($image)]);
}

function api_new_thread(array $in): never
{
    $u = api_member($in);
    $forum = api_forum(api_int($in, 'forum'));
    if (!can_post() || (!$forum['allow_threads'] && !can_moderate((int)$forum['id'], 'close_pin'))) {
        api_fail('rechte', 'In diesem Bereich kannst du nichts Neues schreiben.', 403);
    }
    $title = trim(api_text($in, 'titel'));
    $body = trim(api_text($in, 'text'));
    $wrong = array_filter([thread_title_error($title), validate_post_body($body)]);
    if ($wrong) {
        api_fail('eingabe', implode("\n", $wrong));
    }
    $who = api_who('thema', (string)$u['id']);
    api_limit($who, 10, 3600);
    $image = api_text($in, 'bild');
    $image = $image !== '' ? clean_image($image) : null;
    [$tid, $pid] = create_thread($forum, $u, $title, $body);
    api_note($who);
    if ($image !== null) {
        q('INSERT INTO post_images (post_id, image) VALUES (?, ?)', [$pid, $image]);
    }
    api_ok(['thema' => $tid, 'bild' => $image !== null]);
}

function api_reply(array $in): never
{
    $u = api_member($in);
    [$thread, $forum] = api_thread(api_int($in, 'thema'));
    if (!can_post() || ($thread['is_closed'] && !can_moderate((int)$forum['id'], 'close_pin'))) {
        api_fail('rechte', 'Dieses Thema ist geschlossen.', 403);
    }
    $body = trim(api_text($in, 'text'));
    if ($wrong = validate_post_body($body)) {
        api_fail('eingabe', $wrong);
    }
    $who = api_who('antwort', (string)$u['id']);
    api_limit($who, 40, 3600);
    create_reply($thread, $forum, $u, $body);
    api_note($who);
    api_ok();
}

function api_state(array $in): never
{
    api_member($in);
    [$thread, $forum] = api_thread(api_int($in, 'thema'));
    if (!can_moderate((int)$forum['id'], 'close_pin')) {
        api_fail('rechte', 'Dafür fehlen dir die Rechte.', 403);
    }
    if (isset($in['stand'])) {
        set_thread_state((int)$thread['id'], api_text($in, 'stand'));
    }
    if (is_bool($in['zu'] ?? null)) {
        q('UPDATE threads SET is_closed = ? WHERE id = ?', [(int)$in['zu'], $thread['id']]);
    }
    api_ok();
}

function api_delete(array $in): never
{
    api_member($in);
    $post = q('SELECT * FROM posts WHERE id = ?', [api_int($in, 'beitrag')])->fetch();
    if (!$post) {
        api_fail('fehlt', 'Diesen Beitrag gibt es nicht mehr.', 404);
    }
    [$thread, $forum] = api_thread((int)$post['thread_id']);
    if (!can_moderate((int)$forum['id'], 'delete_posts')) {
        api_fail('rechte', 'Dafür fehlen dir die Rechte.', 403);
    }
    $whole = delete_post($post, $thread, $forum);
    mod_log(($whole ? 'Thema gelöscht: „' : 'Beitrag gelöscht in „') . $thread['title'] . '“');
    api_ok(['ganz' => $whole]);
}

/* ---------- Verwaltung ---------- */

/** Das Konto, um das es geht, wenn $me etwas daran ändern darf. */
function api_target(array $in, array $me): array
{
    $t = q(API_USER . 'WHERE u.id = ?', [api_int($in, 'konto')])->fetch();
    if (!$t) {
        api_fail('fehlt', 'Dieses Konto gibt es nicht mehr.', 404);
    }
    if ((int)$t['id'] === (int)$me['id'] || $t['is_admin'] || (!$me['is_admin'] && $t['is_moderator'])) {
        api_fail('rechte', 'Bei diesem Konto kannst du nichts ändern.', 403);
    }
    return $t;
}

function api_members(array $in): never
{
    $me = api_staff($in);
    $where = "u.password_hash <> '' AND " . match (api_text($in, 'filter')) {   // ohne das Konto für Ankündigungen
        'moderatoren' => 'g.is_moderator = 1',
        'gesperrt' => "u.status = 'banned'",
        default => '1=1',
    };
    $params = [];
    $term = trim(api_text($in, 'suche'));
    if ($term !== '') {   // das Spiel schickt in „ids“ Konten mit, deren Charakter so heißt
        $ids = array_slice(array_map('intval', array_filter(is_array($in['ids'] ?? null) ? $in['ids'] : [], 'is_numeric')), 0, 50);
        $where .= ' AND (u.username LIKE ?' . ($ids ? ' OR u.id IN (' . implode(',', $ids) . ')' : '') . ')';
        $params[] = '%' . addcslashes($term, '%_\\') . '%';
    }
    $pg = api_pages((int)q("SELECT COUNT(*) FROM users u JOIN usergroups g ON g.id = u.group_id WHERE $where", $params)->fetchColumn(), 20, api_int($in, 'seite', 1));
    $rows = q("SELECT u.id, u.username, u.status, UNIX_TIMESTAMP(u.last_active_at) AS seen, g.is_admin, g.is_moderator, b.ends_at, b.reason, b.by_user, bu.username AS by_name
               FROM users u JOIN usergroups g ON g.id = u.group_id LEFT JOIN account_bans b ON b.user_id = u.id LEFT JOIN users bu ON bu.id = b.by_user
               WHERE $where ORDER BY g.is_admin DESC, g.is_moderator DESC, u.last_active_at DESC, u.id LIMIT {$pg['per']} OFFSET {$pg['offset']}", $params)->fetchAll();
    $list = [];
    foreach ($rows as $r) {
        $banned = $r['status'] === 'banned';
        $other = (int)$r['id'] !== (int)$me['id'] && !$r['is_admin'];
        $list[] = ['id' => (int)$r['id'], 'name' => $r['username'], 'rolle' => $r['is_admin'] ? 'admin' : ($r['is_moderator'] ? 'moderator' : 'mitglied'), 'zuletzt' => (int)$r['seen'],
            'gesperrt' => $banned, 'bis' => (int)$r['ends_at'], 'grund' => $banned ? (string)$r['reason'] : '', 'sperrer' => $banned ? (string)$r['by_name'] : '',
            'darf_rang' => $me['is_admin'] && $other && $r['status'] === 'active',
            'darf_loeschen' => (bool)$me['is_admin'] && $other,
            'darf_sperren' => $other && !$banned && ($me['is_admin'] || !$r['is_moderator']),
            'darf_entsperren' => $banned && ($me['is_admin'] || (int)$r['by_user'] === (int)$me['id'])];
    }
    api_ok(['mitglieder' => $list, 'seite' => $pg['page'], 'seiten' => $pg['pages'], 'tage' => $me['is_admin'] ? 0 : MOD_BAN_DAYS]);
}

/** Kontodaten endgültig entfernen. Öffentliche Beiträge bleiben unter einem nicht anmeldbaren Ersatzautor.
 *  Kein Admin und kein technisches Konto darf gelöscht werden. Die ID des ursprünglichen Kontos wird nie wiederverwendet.
 */
function delete_player_account(int $id, int $actor, string $confirmation): void
{
    // DDL (CREATE TABLE IF NOT EXISTS) darf nicht innerhalb der Transaktion ausgeführt werden.
    game_tables();
    api_tables();
    $pdo = db();
    $pdo->beginTransaction();
    try {
        $me = q(API_USER . 'WHERE u.id = ? FOR UPDATE', [$actor])->fetch();
        $target = q(API_USER . 'WHERE u.id = ? FOR UPDATE', [$id])->fetch();
        if (!$me || !$me['is_admin'] || $me['status'] !== 'active' || !$target || $id === $actor || $target['is_admin'] || $target['password_hash'] === '') {
            throw new DomainException('Dieses Konto darf nicht gelöscht werden.');
        }
        if ($confirmation !== $target['username']) {
            throw new DomainException('Gib zur Bestätigung den genauen Benutzernamen ein.');
        }
        $posts = (int)q('SELECT COUNT(*) FROM posts WHERE user_id = ?', [$id])->fetchColumn();
        $threads = (int)q('SELECT COUNT(*) FROM threads WHERE user_id = ?', [$id])->fetchColumn();
        if ($posts > 0 || $threads > 0) {
            // Der Name mit # ist für normale Registrierungen nicht zulässig. Keine echten Zugangsdaten speichern.
            $alias = 'Gelöschtes Konto #' . $id;
            $email = 'deleted-' . bin2hex(random_bytes(16)) . '@invalid.example';
            q("INSERT INTO users (username,email,password_hash,group_id,status,post_count) VALUES (?,?,'',6,'banned',?)", [$alias, $email, $posts]);
            $replacement = (int)$pdo->lastInsertId();
            q('UPDATE posts SET user_id = ?, ip = NULL WHERE user_id = ?', [$replacement, $id]);
            q('UPDATE threads SET user_id = ? WHERE user_id = ?', [$replacement, $id]);
            q('UPDATE threads SET last_post_user_id = ? WHERE last_post_user_id = ?', [$replacement, $id]);
        } else {
            q('UPDATE threads SET last_post_user_id = NULL WHERE last_post_user_id = ?', [$id]);
        }
        // Fremdschlüssel löschen Token, Tickets, Avatar, private Nachrichten und Moderatorenrechte mit.
        q('DELETE FROM users WHERE id = ?', [$id]);
        mod_log('Spielerkonto #' . $id . ' gelöscht');
        $pdo->commit();
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }
}

function api_account_delete(array $in): never
{
    $me = api_staff($in);
    if (!$me['is_admin']) {
        api_fail('rechte', 'Konten darf nur ein Admin löschen.', 403);
    }
    try {
        delete_player_account(api_int($in, 'konto'), (int)$me['id'], api_text($in, 'bestaetigung'));
    } catch (DomainException $e) {
        api_fail('eingabe', $e->getMessage(), 422);
    }
    api_ok();
}

function api_rank(array $in): never
{
    $me = api_staff($in);
    if (!$me['is_admin']) {
        api_fail('rechte', 'Ränge vergibt nur der Admin.', 403);
    }
    $t = api_target($in, $me);
    if ($t['status'] !== 'active') {
        api_fail('eingabe', 'Dieses Konto ist gesperrt oder noch nicht freigeschaltet.');
    }
    $up = ($in['moderator'] ?? null) === true;
    q('DELETE FROM forum_moderators WHERE user_id = ?', [$t['id']]);
    if ($up) {
        q('INSERT INTO forum_moderators (forum_id, user_id) SELECT id, ? FROM forums', [$t['id']]);
    }
    q('UPDATE users SET group_id = ? WHERE id = ?', [$up ? 3 : 4, $t['id']]);
    mod_log($t['username'] . ($up ? ' ist jetzt Moderator' : ' ist kein Moderator mehr'));
    api_ok();
}

function api_ban(array $in): never
{
    $me = api_staff($in);
    $t = api_target($in, $me);
    $days = api_int($in, 'tage', -1);
    if ($days < 0 || $days > 3650) {
        api_fail('eingabe', 'Wähle aus, wie lange die Sperre dauert.');
    }
    if (!$me['is_admin'] && ($days === 0 || $days > MOD_BAN_DAYS)) {
        api_fail('rechte', 'Moderatoren können höchstens ' . MOD_BAN_DAYS . ' Tage sperren.', 403);
    }
    if ($t['status'] === 'banned' && !$me['is_admin']) {
        api_fail('eingabe', 'Dieses Konto ist schon gesperrt.');
    }
    $reason = mb_substr(trim(preg_replace('~\s+~u', ' ', api_text($in, 'grund')) ?? ''), 0, 200);
    ban_set((int)$t['id'], $days ? time() + $days * 86400 : null, $reason);
    mod_log($t['username'] . ' gesperrt, ' . ($days ? $days . ($days === 1 ? ' Tag' : ' Tage') : 'dauerhaft') . ($reason !== '' ? '. Grund: ' . $reason : ''));
    api_ok();
}

function api_unban(array $in): never
{
    $me = api_staff($in);
    $t = api_target($in, $me);
    if ($t['status'] !== 'banned') {
        api_fail('eingabe', 'Dieses Konto ist nicht gesperrt.');
    }
    if (!$me['is_admin'] && (int)q('SELECT by_user FROM account_bans WHERE user_id = ?', [$t['id']])->fetchColumn() !== (int)$me['id']) {
        api_fail('rechte', 'Moderatoren können nur eigene Sperren aufheben.', 403);
    }
    ban_lift((int)$t['id']);
    mod_log($t['username'] . ' entsperrt');
    api_ok();
}

function api_log(array $in): never
{
    api_staff($in);
    $pg = api_pages((int)q('SELECT COUNT(*) FROM mod_log')->fetchColumn(), 30, api_int($in, 'seite', 1));
    $rows = q("SELECT at, by_name, what FROM mod_log ORDER BY id DESC LIMIT {$pg['per']} OFFSET {$pg['offset']}")->fetchAll();
    api_ok(['eintraege' => array_map(fn($r) => ['zeit' => (int)$r['at'], 'von' => $r['by_name'], 'was' => $r['what']], $rows), 'seite' => $pg['page'], 'seiten' => $pg['pages']]);
}

/** Der Spielserver fragt regelmäßig, ob jemand gesperrt wurde, der gerade spielt. */
function api_accounts(array $in): never
{
    $ids = array_slice(array_map('intval', array_filter(is_array($in['ids'] ?? null) ? $in['ids'] : [], 'is_numeric')), 0, 100);
    $list = [];
    if ($ids) {
        foreach (q(API_USER . 'WHERE u.id IN (' . implode(',', $ids) . ')')->fetchAll() as $u) {
            $list[] = api_account($u) + ['gesperrt' => account_blocked($u) !== null];
        }
    }
    // Nur eine erfolgreiche Datenbankantwort darf dem Spielserver ein fehlendes Konto melden.
    $found = array_column($list, 'id');
    foreach ($ids as $id) {
        if ($id > 0 && !in_array($id, $found, true)) {
            $list[] = ['id' => $id, 'name' => '', 'rolle' => '', 'gesperrt' => true, 'geloescht' => true];
        }
    }
    api_ok(['konten' => $list]);
}
