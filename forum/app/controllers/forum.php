<?php
declare(strict_types=1);

/* ================= Daten-Helfer ================= */

function get_forum(int $id): ?array
{
    return q('SELECT f.*, c.title AS category_title FROM forums f JOIN categories c ON c.id = f.category_id WHERE f.id = ?', [$id])->fetch() ?: null;
}

function forum_descendants(int $id): array
{
    $ids = [$id];
    $queue = [$id];
    while ($queue) {
        $children = q('SELECT id FROM forums WHERE parent_id = ?', [array_shift($queue)])->fetchAll(PDO::FETCH_COLUMN);
        foreach ($children as $c) {
            $ids[] = (int)$c;
            $queue[] = (int)$c;
        }
    }
    return $ids;
}

function forum_breadcrumbs(array $forum): array
{
    $trail = [];
    $f = $forum;
    $guard = 0;
    while ($f && $guard++ < 10) {
        array_unshift($trail, ['title' => $f['title'], 'url' => url('forum', ['id' => $f['id']])]);
        $f = $f['parent_id'] ? get_forum((int)$f['parent_id']) : null;
    }
    array_unshift($trail, ['title' => $forum['category_title'], 'url' => url() . '#cat-' . $forum['category_id']]);
    return $trail;
}

/** Zähler eines Themas neu berechnen. */
function recount_thread(int $threadId): void
{
    $s = q('SELECT COUNT(*) AS n, MAX(id) AS last_id FROM posts WHERE thread_id = ? AND is_approved = 1', [$threadId])->fetch();
    $last = $s['last_id'] ? q('SELECT user_id, created_at FROM posts WHERE id = ?', [$s['last_id']])->fetch() : null;
    q('UPDATE threads SET reply_count = ?, last_post_at = COALESCE(?, created_at), last_post_user_id = ? WHERE id = ?',
        [max(0, (int)$s['n'] - 1), $last['created_at'] ?? null, $last['user_id'] ?? null, $threadId]);
}

/** Zähler eines Forums (inkl. Unterforen) und aller übergeordneten Foren neu berechnen. */
function recount_forum(int $forumId): void
{
    $guard = 0;
    while ($forumId && $guard++ < 10) {
        $ids = forum_descendants($forumId);
        $in = implode(',', array_fill(0, count($ids), '?'));
        $threads = (int)q("SELECT COUNT(*) FROM threads WHERE forum_id IN ($in)", $ids)->fetchColumn();
        $p = q("SELECT COUNT(*) AS n, MAX(p.id) AS last_id FROM posts p JOIN threads t ON t.id = p.thread_id
                WHERE t.forum_id IN ($in) AND p.is_approved = 1", $ids)->fetch();
        q('UPDATE forums SET thread_count = ?, post_count = ?, last_post_id = ? WHERE id = ?', [$threads, (int)$p['n'], $p['last_id'], $forumId]);
        $forumId = (int)q('SELECT parent_id FROM forums WHERE id = ?', [$forumId])->fetchColumn();
    }
}

function recount_user(int $userId): void
{
    q('UPDATE users SET post_count = (SELECT COUNT(*) FROM posts WHERE user_id = ? AND is_approved = 1) WHERE id = ?', [$userId, $userId]);
}

/** Kategorien mit ihren (sichtbaren) Hauptforen, Unterforen und letztem Beitrag. */
function load_board_index(): array
{
    $cats = q('SELECT * FROM categories ORDER BY sort_order, id')->fetchAll();
    $forums = q('SELECT f.*, p.created_at AS last_at, p.thread_id AS last_thread_id, t.title AS last_thread_title,
                        u.username AS last_user, u.id AS last_user_id
                 FROM forums f
                 LEFT JOIN posts p ON p.id = f.last_post_id
                 LEFT JOIN threads t ON t.id = p.thread_id
                 LEFT JOIN users u ON u.id = p.user_id
                 ORDER BY f.sort_order, f.id')->fetchAll();
    $byParent = [];
    foreach ($forums as $f) {
        if (!can_view_forum($f)) {
            continue;
        }
        $byParent[(int)$f['parent_id']][] = $f;
    }
    foreach ($cats as &$c) {
        $c['forums'] = [];
        foreach ($byParent[0] ?? [] as $f) {
            if ((int)$f['category_id'] === (int)$c['id']) {
                $f['subforums'] = $byParent[(int)$f['id']] ?? [];
                $c['forums'][] = $f;
            }
        }
    }
    unset($c);
    return array_values(array_filter($cats, fn($c) => $c['forums'] || is_admin()));
}

function forum_is_new(array $forum): bool
{
    $u = current_user();
    if (!$u || empty($forum['last_at'])) {
        return false;
    }
    $since = $_SESSION['last_visit'] ?? $u['last_active_at'] ?? null;
    return $since && strtotime($forum['last_at']) > strtotime($since);
}

/* ================= Seiten ================= */

function page_home(): void
{
    if (!isset($_SESSION['last_visit']) && current_user()) {
        $_SESSION['last_visit'] = current_user()['last_active_at'] ?? date('Y-m-d H:i:s');
    }
    $online = q("SELECT u.id, u.username, g.name_color FROM users u JOIN usergroups g ON g.id = u.group_id
                 WHERE u.last_active_at > NOW() - INTERVAL 15 MINUTE ORDER BY u.username")->fetchAll();
    $stats = q('SELECT (SELECT COUNT(*) FROM threads) AS threads, (SELECT COUNT(*) FROM posts WHERE is_approved = 1) AS posts,
                       (SELECT COUNT(*) FROM users WHERE status = "active" AND password_hash <> "") AS members')->fetch();
    $newest = q('SELECT id, username FROM users WHERE status = "active" AND password_hash <> "" ORDER BY id DESC LIMIT 1')->fetch();
    view('home', [
        'title' => 'Forum',
        'news' => home_announcement(),
        'cats' => load_board_index(),
        'online' => $online,
        'stats' => $stats,
        'newest' => $newest,
    ]);
}

/** Neueste Ankündigung für den Kasten oben auf der Startseite. */
function home_announcement(): ?array
{
    $forum = q('SELECT * FROM forums WHERE title = ? ORDER BY id LIMIT 1', ['Ankündigungen'])->fetch();
    if (!$forum || !can_view_forum($forum)) {
        return null;
    }
    $t = q('SELECT t.id, t.title, t.created_at, UNIX_TIMESTAMP(t.created_at) AS at, t.reply_count, u.username, p.body
            FROM threads t JOIN users u ON u.id = t.user_id
            JOIN posts p ON p.id = (SELECT MIN(id) FROM posts WHERE thread_id = t.id)
            WHERE t.forum_id = ? ORDER BY t.created_at DESC LIMIT 1', [$forum['id']])->fetch();
    if (!$t) {
        return null;
    }
    // Kurztext: die Listenpunkte des Beitrags oder sonst der Anfang des Textes, ohne BBCode
    preg_match_all('~\[\*\]([^\n\[]+)~', $t['body'], $m);
    $text = $m[1] ? implode(' · ', array_map('trim', array_slice($m[1], 0, 3)))
                  : trim(preg_replace('~\[/?[a-z*]+(=[^\]]*)?\]~i', '', $t['body']));
    $t['excerpt'] = mb_strimwidth(preg_replace('~\s+~', ' ', $text), 0, 170, '…');
    $t['headline'] = $t['title'];
    return $t;
}

function page_forum(): void
{
    $forum = get_forum(input_int('id')) ?? not_found('Dieses Forum gibt es nicht.');
    if (!can_view_forum($forum)) {
        forbidden('Dieses Forum ist nur für Mitglieder oder das Team sichtbar.');
    }
    $subforums = array_filter(
        q('SELECT f.*, p.created_at AS last_at, t.title AS last_thread_title, p.thread_id AS last_thread_id, u.username AS last_user, u.id AS last_user_id
           FROM forums f LEFT JOIN posts p ON p.id = f.last_post_id LEFT JOIN threads t ON t.id = p.thread_id LEFT JOIN users u ON u.id = p.user_id
           WHERE f.parent_id = ? ORDER BY f.sort_order, f.id', [$forum['id']])->fetchAll(),
        'can_view_forum'
    );
    $per = (int)setting('threads_per_page', '25');
    $total = (int)q('SELECT COUNT(*) FROM threads WHERE forum_id = ?', [$forum['id']])->fetchColumn();
    $pg = paginate($total, $per, input_int('page', 1));
    $threads = q("SELECT t.*, u.username, lu.username AS last_username
                  FROM threads t JOIN users u ON u.id = t.user_id LEFT JOIN users lu ON lu.id = t.last_post_user_id
                  WHERE t.forum_id = ? ORDER BY t.is_pinned DESC, t.last_post_at DESC LIMIT {$pg['per']} OFFSET {$pg['offset']}",
        [$forum['id']])->fetchAll();
    $mods = q('SELECT u.id, u.username FROM forum_moderators m JOIN users u ON u.id = m.user_id WHERE m.forum_id = ? ORDER BY u.username', [$forum['id']])->fetchAll();
    view('forum', [
        'title' => $forum['title'],
        'forum' => $forum,
        'crumbs' => forum_breadcrumbs($forum),
        'subforums' => $subforums,
        'threads' => $threads,
        'states' => thread_states(array_column($threads, 'id')),
        'pg' => $pg,
        'mods' => $mods,
    ]);
}

function get_thread(int $id): ?array
{
    return q('SELECT * FROM threads WHERE id = ?', [$id])->fetch() ?: null;
}

function page_thread(): void
{
    $thread = get_thread(input_int('id')) ?? not_found('Dieses Thema gibt es nicht (mehr).');
    $forum = get_forum((int)$thread['forum_id']);
    if (!can_view_forum($forum)) {
        forbidden();
    }
    $u = current_user();
    $isMod = can_moderate((int)$forum['id'], 'approve_posts');
    $visible = $isMod ? '1=1' : '(p.is_approved = 1 OR p.user_id = ' . (int)($u['id'] ?? 0) . ')';

    $per = (int)setting('posts_per_page', '15');
    $total = (int)q("SELECT COUNT(*) FROM posts p WHERE p.thread_id = ? AND $visible", [$thread['id']])->fetchColumn();
    $page = input('page') === 'last' ? PHP_INT_MAX : input_int('page', 1);
    $pg = paginate($total, $per, $page);
    $posts = q("SELECT p.*, u.username, u.post_count, u.created_at AS user_since, u.custom_title, u.rank_id, u.group_id,
                       g.title AS group_title, g.is_admin, g.is_supermod, g.is_moderator, g.name_color
                FROM posts p JOIN users u ON u.id = p.user_id JOIN usergroups g ON g.id = u.group_id
                WHERE p.thread_id = ? AND $visible ORDER BY p.id LIMIT {$pg['per']} OFFSET {$pg['offset']}",
        [$thread['id']])->fetchAll();

    if (!isset($_SESSION['viewed'][$thread['id']])) {
        $_SESSION['viewed'][$thread['id']] = 1;
        q('UPDATE threads SET view_count = view_count + 1 WHERE id = ?', [$thread['id']]);
    }
    $quote = '';
    if ($qid = input_int('quote')) {
        $qp = q('SELECT p.body, u.username FROM posts p JOIN users u ON u.id = p.user_id WHERE p.id = ? AND p.thread_id = ?', [$qid, $thread['id']])->fetch();
        if ($qp) {
            $quote = '[quote=' . $qp['username'] . ']' . $qp['body'] . "[/quote]\n";
        }
    }
    $allForums = can_moderate((int)$forum['id'], 'move_threads')
        ? q('SELECT id, title, parent_id FROM forums ORDER BY category_id, sort_order, id')->fetchAll() : [];
    view('thread', [
        'title' => $thread['title'],
        'thread' => $thread,
        'forum' => $forum,
        'crumbs' => array_merge(forum_breadcrumbs($forum)),
        'posts' => $posts,
        'pg' => $pg,
        'quote' => $quote,
        'state' => thread_states([$thread['id']])[$thread['id']] ?? '',
        'images' => posts_with_image(array_column($posts, 'id')),
        'allForums' => $allForums,
    ]);
}

function validate_post_body(string $body): ?string
{
    if (mb_strlen($body) < 2) {
        return 'Der Beitrag ist zu kurz.';
    }
    if (mb_strlen($body) > 50000) {
        return 'Der Beitrag ist zu lang (höchstens 50.000 Zeichen).';
    }
    return null;
}

function thread_title_error(string $title): ?string
{
    return mb_strlen($title) < 3 || mb_strlen($title) > 160 ? 'Der Titel muss zwischen 3 und 160 Zeichen lang sein.' : null;
}

/** Legt ein geprüftes Thema an und gibt [Thema, Beitrag, sichtbar] zurück. */
function create_thread(array $forum, array $u, string $title, string $body): array
{
    $approved = (!$forum['moderate_posts'] || can_moderate((int)$forum['id'], 'approve_posts')) ? 1 : 0;
    db()->beginTransaction();
    q('INSERT INTO threads (forum_id, user_id, title, last_post_user_id) VALUES (?, ?, ?, ?)', [$forum['id'], $u['id'], $title, $u['id']]);
    $tid = (int)db()->lastInsertId();
    q('INSERT INTO posts (thread_id, user_id, body, ip, is_approved) VALUES (?, ?, ?, ?, ?)', [$tid, $u['id'], $body, client_ip(), $approved]);
    $pid = (int)db()->lastInsertId();
    db()->commit();
    recount_thread($tid);
    recount_forum((int)$forum['id']);
    recount_user((int)$u['id']);
    return [$tid, $pid, (bool)$approved];
}

/** Hängt eine geprüfte Antwort an und gibt [Beitrag, sichtbar] zurück. */
function create_reply(array $thread, array $forum, array $u, string $body): array
{
    $approved = (!$forum['moderate_posts'] || can_moderate((int)$forum['id'], 'approve_posts')) ? 1 : 0;
    q('INSERT INTO posts (thread_id, user_id, body, ip, is_approved) VALUES (?, ?, ?, ?, ?)', [$thread['id'], $u['id'], $body, client_ip(), $approved]);
    $pid = (int)db()->lastInsertId();
    recount_thread((int)$thread['id']);
    recount_forum((int)$forum['id']);
    recount_user((int)$u['id']);
    return [$pid, (bool)$approved];
}

/** Löscht einen Beitrag, beim ersten das ganze Thema. Sagt, ob es das ganze Thema war. */
function delete_post(array $post, array $thread, array $forum): bool
{
    $whole = (int)q('SELECT MIN(id) FROM posts WHERE thread_id = ?', [$thread['id']])->fetchColumn() === (int)$post['id'];
    $authors = $whole ? q('SELECT DISTINCT user_id FROM posts WHERE thread_id = ?', [$thread['id']])->fetchAll(PDO::FETCH_COLUMN) : [$post['user_id']];
    if ($whole) {
        q('DELETE FROM threads WHERE id = ?', [$thread['id']]);
    } else {
        q('DELETE FROM posts WHERE id = ?', [$post['id']]);
        recount_thread((int)$thread['id']);
    }
    recount_forum((int)$forum['id']);
    foreach ($authors as $a) {
        recount_user((int)$a);
    }
    return $whole;
}

function page_new_thread(): void
{
    $u = require_login();
    if (!input_int('forum')) {
        // „Neues Thema“ auf der Startseite: erst das Forum wählen
        $ziele = [];
        foreach (load_board_index() as $cat) {
            foreach ($cat['forums'] as $f) {
                if ($f['allow_threads'] && can_post()) {
                    $ziele[] = $f + ['cat' => $cat['title']];
                }
            }
        }
        view('pick_forum', ['title' => 'Neues Thema', 'ziele' => $ziele]);
        return;
    }
    $forum = get_forum(input_int('forum')) ?? not_found();
    if (!can_view_forum($forum)) {
        forbidden();
    }
    if (!can_post() || (!$forum['allow_threads'] && !can_moderate((int)$forum['id'], 'close_pin'))) {
        forbidden('In diesem Forum kannst du keine neuen Themen erstellen.');
    }
    $errors = [];
    $titleIn = input('title');
    $body = input('body');
    if (is_post()) {
        require_post();
        $errors = array_filter([thread_title_error($titleIn), validate_post_body($body)]);
        if (!$errors) {
            [$tid, , $approved] = create_thread($forum, $u, $titleIn, $body);
            flash('success', $approved ? 'Dein Thema wurde erstellt.' : 'Dein Thema wurde erstellt und wird nach Prüfung durch das Team sichtbar.');
            redirect(url('thread', ['id' => $tid]));
        }
    }
    view('post_form', [
        'title' => 'Neues Thema',
        'heading' => 'Neues Thema in „' . $forum['title'] . '“',
        'crumbs' => forum_breadcrumbs($forum),
        'action' => url('newthread', ['forum' => $forum['id']]),
        'withTitle' => true,
        'titleValue' => $titleIn,
        'body' => $body,
        'errors' => $errors,
        'submit' => 'Thema erstellen',
    ]);
}

function action_reply(): void
{
    $u = require_login();
    require_post();
    $thread = get_thread(input_int('thread')) ?? not_found();
    $forum = get_forum((int)$thread['forum_id']);
    if (!can_view_forum($forum) || !can_post()) {
        forbidden();
    }
    if ($thread['is_closed'] && !can_moderate((int)$forum['id'], 'close_pin')) {
        forbidden('Dieses Thema ist geschlossen.');
    }
    $body = input('body');
    if ($err = validate_post_body($body)) {
        flash('error', $err);
        redirect(url('thread', ['id' => $thread['id'], 'page' => 'last']) . '#reply');
    }
    [$pid, $approved] = create_reply($thread, $forum, $u, $body);
    if (!$approved) {
        flash('info', 'Deine Antwort wird nach Prüfung durch das Team sichtbar.');
    }
    redirect(url('thread', ['id' => $thread['id'], 'page' => 'last']) . '#post-' . $pid);
}

function get_post_ctx(int $postId): array
{
    $post = q('SELECT * FROM posts WHERE id = ?', [$postId])->fetch() ?: not_found('Diesen Beitrag gibt es nicht.');
    $thread = get_thread((int)$post['thread_id']);
    $forum = get_forum((int)$thread['forum_id']);
    return [$post, $thread, $forum];
}

function page_edit_post(): void
{
    $u = require_login();
    [$post, $thread, $forum] = get_post_ctx(input_int('id'));
    $own = (int)$post['user_id'] === (int)$u['id'] && !$thread['is_closed'];
    if (!$own && !can_moderate((int)$forum['id'], 'edit_posts')) {
        forbidden('Du kannst diesen Beitrag nicht bearbeiten.');
    }
    $isFirst = (int)q('SELECT MIN(id) FROM posts WHERE thread_id = ?', [$thread['id']])->fetchColumn() === (int)$post['id'];
    $errors = [];
    $body = is_post() ? input('body') : $post['body'];
    $titleIn = is_post() ? input('title') : $thread['title'];
    if (is_post()) {
        require_post();
        if ($err = validate_post_body($body)) {
            $errors[] = $err;
        }
        if ($isFirst && (mb_strlen($titleIn) < 3 || mb_strlen($titleIn) > 160)) {
            $errors[] = 'Der Titel muss zwischen 3 und 160 Zeichen lang sein.';
        }
        if (!$errors) {
            q('UPDATE posts SET body = ?, edited_at = NOW() WHERE id = ?', [$body, $post['id']]);
            if ($isFirst) {
                q('UPDATE threads SET title = ? WHERE id = ?', [$titleIn, $thread['id']]);
            }
            flash('success', 'Beitrag gespeichert.');
            redirect(url('thread', ['id' => $thread['id']]) . '#post-' . $post['id']);
        }
    }
    view('post_form', [
        'title' => 'Beitrag bearbeiten',
        'heading' => 'Beitrag bearbeiten',
        'crumbs' => array_merge(forum_breadcrumbs($forum), [['title' => $thread['title'], 'url' => url('thread', ['id' => $thread['id']])]]),
        'action' => url('editpost', ['id' => $post['id']]),
        'withTitle' => $isFirst,
        'titleValue' => $titleIn,
        'body' => $body,
        'errors' => $errors,
        'submit' => 'Speichern',
    ]);
}

function action_delete_post(): void
{
    require_login();
    require_post();
    [$post, $thread, $forum] = get_post_ctx(input_int('id'));
    if (!can_moderate((int)$forum['id'], 'delete_posts')) {
        forbidden();
    }
    if (delete_post($post, $thread, $forum)) {
        mod_log('Thema gelöscht: „' . $thread['title'] . '“');
        flash('success', 'Das Thema wurde gelöscht.');
        redirect(url('forum', ['id' => $forum['id']]));
    }
    mod_log('Beitrag gelöscht in „' . $thread['title'] . '“');
    flash('success', 'Der Beitrag wurde gelöscht.');
    redirect(url('thread', ['id' => $thread['id']]));
}

function action_approve_post(): void
{
    require_login();
    require_post();
    [$post, $thread, $forum] = get_post_ctx(input_int('id'));
    if (!can_moderate((int)$forum['id'], 'approve_posts')) {
        forbidden();
    }
    q('UPDATE posts SET is_approved = 1 WHERE id = ?', [$post['id']]);
    recount_thread((int)$thread['id']);
    recount_forum((int)$forum['id']);
    recount_user((int)$post['user_id']);
    flash('success', 'Beitrag freigeschaltet.');
    redirect(url('thread', ['id' => $thread['id']]) . '#post-' . $post['id']);
}

function action_mod_thread(): void
{
    require_login();
    require_post();
    $thread = get_thread(input_int('id')) ?? not_found();
    $fid = (int)$thread['forum_id'];
    $do = input('do');
    $need = ['pin' => 'close_pin', 'unpin' => 'close_pin', 'close' => 'close_pin', 'open' => 'close_pin', 'state' => 'close_pin', 'move' => 'move_threads', 'delete' => 'delete_posts'][$do] ?? null;
    if ($need === null || !can_moderate($fid, $need)) {
        forbidden();
    }
    switch ($do) {
        case 'pin':
        case 'unpin':
            q('UPDATE threads SET is_pinned = ? WHERE id = ?', [$do === 'pin' ? 1 : 0, $thread['id']]);
            flash('success', $do === 'pin' ? 'Thema angepinnt.' : 'Thema nicht mehr angepinnt.');
            break;
        case 'close':
        case 'open':
            q('UPDATE threads SET is_closed = ? WHERE id = ?', [$do === 'close' ? 1 : 0, $thread['id']]);
            flash('success', $do === 'close' ? 'Thema geschlossen.' : 'Thema wieder geöffnet.');
            break;
        case 'state':
            set_thread_state((int)$thread['id'], input('state'));
            flash('success', 'Bearbeitungsstand gespeichert.');
            break;
        case 'move':
            $target = get_forum(input_int('target')) ?? not_found('Zielforum nicht gefunden.');
            q('UPDATE threads SET forum_id = ? WHERE id = ?', [$target['id'], $thread['id']]);
            recount_forum($fid);
            recount_forum((int)$target['id']);
            flash('success', 'Thema nach „' . $target['title'] . '“ verschoben.');
            break;
        case 'delete':
            $authors = q('SELECT DISTINCT user_id FROM posts WHERE thread_id = ?', [$thread['id']])->fetchAll(PDO::FETCH_COLUMN);
            q('DELETE FROM threads WHERE id = ?', [$thread['id']]);
            recount_forum($fid);
            foreach ($authors as $a) {
                recount_user((int)$a);
            }
            flash('success', 'Thema gelöscht.');
            mod_log('Thema gelöscht: „' . $thread['title'] . '“');
            redirect(url('forum', ['id' => $fid]));
    }
    redirect(url('thread', ['id' => $thread['id']]));
}

/* ================= Mitglieder, Suche ================= */

function page_members(): void
{
    $per = 30;
    $total = (int)q('SELECT COUNT(*) FROM users WHERE status = "active"')->fetchColumn();
    $pg = paginate($total, $per, input_int('page', 1));
    $sort = input('sort') === 'posts' ? 'u.post_count DESC' : 'u.username ASC';
    $users = q("SELECT u.*, g.title AS group_title, g.is_admin, g.is_moderator, g.name_color FROM users u JOIN usergroups g ON g.id = u.group_id
                WHERE u.status = 'active' ORDER BY $sort LIMIT {$pg['per']} OFFSET {$pg['offset']}")->fetchAll();
    view('members', ['title' => 'Mitgliederliste', 'users' => $users, 'pg' => $pg]);
}

function page_profile(): void
{
    $user = q('SELECT u.*, g.title AS group_title, g.is_admin, g.is_moderator, g.name_color FROM users u JOIN usergroups g ON g.id = u.group_id WHERE u.id = ?',
        [input_int('id')])->fetch() ?: not_found('Dieses Mitglied gibt es nicht.');
    $recent = q('SELECT t.id, t.title, t.forum_id, f.visibility, p.created_at FROM posts p JOIN threads t ON t.id = p.thread_id JOIN forums f ON f.id = t.forum_id
                 WHERE p.user_id = ? AND p.is_approved = 1 ORDER BY p.id DESC LIMIT 20', [$user['id']])->fetchAll();
    $recent = array_slice(array_filter($recent, fn($r) => can_view_forum($r)), 0, 8);
    view('profile', ['title' => $user['username'], 'user' => $user, 'recent' => $recent]);
}

function thread_list_query(string $where, array $params, int $limit = 50): array
{
    $rows = q("SELECT t.*, f.title AS forum_title, f.visibility, u.username, lu.username AS last_username
               FROM threads t JOIN forums f ON f.id = t.forum_id JOIN users u ON u.id = t.user_id LEFT JOIN users lu ON lu.id = t.last_post_user_id
               WHERE $where ORDER BY t.last_post_at DESC LIMIT $limit", $params)->fetchAll();
    return array_values(array_filter($rows, 'can_view_forum'));
}

function page_new_posts(): void
{
    $since = current_user() ? ($_SESSION['last_visit'] ?? date('Y-m-d H:i:s', strtotime('-1 day'))) : date('Y-m-d H:i:s', strtotime('-1 day'));
    $threads = thread_list_query('t.last_post_at > ?', [$since]);
    view('thread_list', ['title' => 'Neue Beiträge', 'heading' => 'Neue Beiträge', 'sub' => 'Seit ' . fmt_date($since), 'threads' => $threads]);
}

function page_search(): void
{
    $term = input('q');
    $threads = [];
    if (mb_strlen($term) >= 3) {
        $like = '%' . addcslashes($term, '%_\\') . '%';
        $threads = thread_list_query('(t.title LIKE ? OR t.id IN (SELECT thread_id FROM posts WHERE body LIKE ? AND is_approved = 1))', [$like, $like]);
    }
    view('thread_list', ['title' => 'Suche', 'heading' => 'Suche', 'sub' => $term !== '' ? count($threads) . ' Treffer für „' . $term . '“' : '', 'threads' => $threads, 'searchTerm' => $term, 'showSearch' => true]);
}
