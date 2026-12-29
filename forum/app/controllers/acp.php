<?php
declare(strict_types=1);

const ACP_NAV = [
    'Übersicht' => ['dashboard' => 'Dashboard', 'pending' => 'Freischaltungen'],
    'Forenstruktur' => ['structure' => 'Kategorien & Foren'],
    'Benutzer' => ['users' => 'Benutzer', 'team' => 'Moderatoren & Ränge'],
    'System' => ['settings' => 'Einstellungen'],
];

function page_acp(): void
{
    require_admin();
    $s = input('s', 'dashboard');
    $fn = 'acp_' . $s;
    if (!array_key_exists($s, array_merge(...array_values(ACP_NAV))) && $s !== 'user' && $s !== 'forum' && $s !== 'category') {
        not_found();
    }
    if (is_post()) {
        require_post();
    }
    $fn();
}

function acp_view(string $name, array $data): void
{
    $data['pendingCount'] = (int)q("SELECT COUNT(*) FROM users WHERE status IN ('pending_admin','pending_email')")->fetchColumn()
        + (int)q('SELECT COUNT(*) FROM posts WHERE is_approved = 0')->fetchColumn();
    view('acp/' . $name, $data, 'acp/layout');
}

function acp_url(string $s, array $params = []): string
{
    return url('acp', array_merge(['s' => $s], $params));
}

/* ---------- Dashboard ---------- */
function acp_dashboard(): void
{
    $stats = q("SELECT (SELECT COUNT(*) FROM users WHERE status='active') AS members,
                       (SELECT COUNT(*) FROM threads) AS threads,
                       (SELECT COUNT(*) FROM posts WHERE is_approved = 1) AS posts,
                       (SELECT COUNT(*) FROM users WHERE created_at > NOW() - INTERVAL 7 DAY) AS new_members,
                       (SELECT COUNT(*) FROM posts WHERE created_at > NOW() - INTERVAL 7 DAY) AS new_posts")->fetch();
    $latestUsers = q('SELECT id, username, status, created_at FROM users ORDER BY id DESC LIMIT 6')->fetchAll();
    acp_view('dashboard', ['title' => 'Dashboard', 'stats' => $stats, 'latestUsers' => $latestUsers]);
}

/* ---------- Freischaltungen ---------- */
function acp_pending(): void
{
    if (is_post()) {
        $id = input_int('id');
        switch (input('do')) {
            case 'approve_user':
                q("UPDATE users SET status = 'active', group_id = 4, activation_token = NULL WHERE id = ? AND status IN ('pending_admin','pending_email')", [$id]);
                flash('success', 'Benutzer freigeschaltet.');
                break;
            case 'reject_user':
                q("DELETE FROM users WHERE id = ? AND status IN ('pending_admin','pending_email') AND post_count = 0", [$id]);
                flash('success', 'Registrierung abgelehnt und entfernt.');
                break;
            case 'approve_post':
                $p = q('SELECT p.user_id, t.id AS tid, t.forum_id FROM posts p JOIN threads t ON t.id = p.thread_id WHERE p.id = ?', [$id])->fetch();
                if ($p) {
                    q('UPDATE posts SET is_approved = 1 WHERE id = ?', [$id]);
                    recount_thread((int)$p['tid']);
                    recount_forum((int)$p['forum_id']);
                    recount_user((int)$p['user_id']);
                    flash('success', 'Beitrag freigeschaltet.');
                }
                break;
        }
        redirect(acp_url('pending'));
    }
    $users = q("SELECT * FROM users WHERE status IN ('pending_admin','pending_email') ORDER BY id")->fetchAll();
    $posts = q('SELECT p.id, p.body, p.created_at, u.username, t.title, t.id AS thread_id FROM posts p JOIN users u ON u.id = p.user_id JOIN threads t ON t.id = p.thread_id
                WHERE p.is_approved = 0 ORDER BY p.id')->fetchAll();
    acp_view('pending', ['title' => 'Freischaltungen', 'users' => $users, 'posts' => $posts]);
}

/* ---------- Kategorien & Foren ---------- */
function acp_structure(): void
{
    if (is_post()) {
        $do = input('do');
        if ($do === 'order') {
            foreach ((array)($_POST['order'] ?? []) as $key => $val) {
                [$type, $id] = array_pad(explode(':', (string)$key), 2, 0);
                $table = $type === 'c' ? 'categories' : 'forums';
                q("UPDATE $table SET sort_order = ? WHERE id = ?", [(int)$val, (int)$id]);
            }
            flash('success', 'Reihenfolge gespeichert.');
        } elseif ($do === 'delete_category') {
            q('DELETE FROM categories WHERE id = ?', [input_int('id')]);
            flash('success', 'Kategorie mit allen Foren gelöscht.');
        } elseif ($do === 'delete_forum') {
            $f = get_forum(input_int('id'));
            if ($f) {
                q('DELETE FROM forums WHERE id = ?', [$f['id']]);
                if ($f['parent_id']) {
                    recount_forum((int)$f['parent_id']);
                }
                foreach (q('SELECT id FROM users')->fetchAll(PDO::FETCH_COLUMN) as $uid) {
                    recount_user((int)$uid);
                }
                flash('success', 'Forum „' . $f['title'] . '“ gelöscht.');
            }
        }
        redirect(acp_url('structure'));
    }
    $cats = q('SELECT * FROM categories ORDER BY sort_order, id')->fetchAll();
    $forums = q('SELECT f.*, (SELECT GROUP_CONCAT(u.username ORDER BY u.username SEPARATOR ", ") FROM forum_moderators m JOIN users u ON u.id = m.user_id WHERE m.forum_id = f.id) AS mods
                 FROM forums f ORDER BY f.sort_order, f.id')->fetchAll();
    acp_view('structure', ['title' => 'Kategorien & Foren', 'cats' => $cats, 'tree' => build_forum_tree($forums)]);
}

/** Foren je Kategorie als flache, eingerückte Liste. */
function build_forum_tree(array $forums): array
{
    $byParent = [];
    foreach ($forums as $f) {
        $byParent[(int)$f['parent_id']][] = $f;
    }
    $out = [];
    $walk = function (int $parent, int $depth) use (&$walk, &$out, $byParent) {
        foreach ($byParent[$parent] ?? [] as $f) {
            $f['depth'] = $depth;
            $out[(int)$f['category_id']][] = $f;
            $walk((int)$f['id'], $depth + 1);
        }
    };
    $walk(0, 0);
    return $out;
}

function acp_category(): void
{
    $id = input_int('id');
    $cat = $id ? (q('SELECT * FROM categories WHERE id = ?', [$id])->fetch() ?: not_found()) : ['id' => 0, 'title' => '', 'description' => '', 'sort_order' => 0];
    $errors = [];
    if (is_post()) {
        $cat['title'] = mb_substr(input('title'), 0, 120);
        $cat['description'] = mb_substr(input('description'), 0, 255);
        $cat['sort_order'] = input_int('sort_order');
        if ($cat['title'] === '') {
            $errors[] = 'Bitte gib einen Namen an.';
        }
        if (!$errors) {
            if ($id) {
                q('UPDATE categories SET title = ?, description = ?, sort_order = ? WHERE id = ?', [$cat['title'], $cat['description'], $cat['sort_order'], $id]);
            } else {
                q('INSERT INTO categories (title, description, sort_order) VALUES (?, ?, ?)', [$cat['title'], $cat['description'], $cat['sort_order']]);
            }
            flash('success', 'Kategorie gespeichert.');
            redirect(acp_url('structure'));
        }
    }
    acp_view('category', ['title' => $id ? 'Kategorie bearbeiten' : 'Kategorie anlegen', 'cat' => $cat, 'errors' => $errors]);
}

function acp_forum(): void
{
    $id = input_int('id');
    $forum = $id ? (get_forum($id) ?? not_found()) : [
        'id' => 0, 'category_id' => input_int('category'), 'parent_id' => null, 'title' => '', 'description' => '', 'sort_order' => 0,
        'visibility' => 'all', 'allow_threads' => 1, 'moderate_posts' => 0,
    ];
    $errors = [];
    if (is_post()) {
        $parent = input_int('parent_id') ?: null;
        $forum = array_merge($forum, [
            'title' => mb_substr(input('title'), 0, 120),
            'description' => mb_substr(input('description'), 0, 255),
            'category_id' => input_int('category_id'),
            'parent_id' => $parent,
            'sort_order' => input_int('sort_order'),
            'visibility' => in_array(input('visibility'), ['all', 'members', 'staff'], true) ? input('visibility') : 'all',
            'allow_threads' => isset($_POST['allow_threads']) ? 1 : 0,
            'moderate_posts' => isset($_POST['moderate_posts']) ? 1 : 0,
        ]);
        if ($forum['title'] === '') {
            $errors[] = 'Bitte gib einen Namen an.';
        }
        if ($parent) {
            $p = get_forum($parent);
            if (!$p || ($id && in_array($parent, forum_descendants($id), true))) {
                $errors[] = 'Dieses übergeordnete Forum ist nicht möglich.';
            } else {
                $forum['category_id'] = (int)$p['category_id'];
            }
        }
        if (!q('SELECT 1 FROM categories WHERE id = ?', [$forum['category_id']])->fetchColumn()) {
            $errors[] = 'Bitte wähle eine Kategorie.';
        }
        if (!$errors) {
            $vals = [$forum['category_id'], $forum['parent_id'], $forum['title'], $forum['description'], $forum['sort_order'], $forum['visibility'], $forum['allow_threads'], $forum['moderate_posts']];
            if ($id) {
                $oldParent = (int)q('SELECT parent_id FROM forums WHERE id = ?', [$id])->fetchColumn();
                q('UPDATE forums SET category_id = ?, parent_id = ?, title = ?, description = ?, sort_order = ?, visibility = ?, allow_threads = ?, moderate_posts = ? WHERE id = ?', [...$vals, $id]);
                q('UPDATE forums SET category_id = ? WHERE id IN (' . implode(',', array_map('intval', forum_descendants($id))) . ')', [$forum['category_id']]);
                recount_forum($id);
                if ($oldParent) {
                    recount_forum($oldParent);
                }
            } else {
                q('INSERT INTO forums (category_id, parent_id, title, description, sort_order, visibility, allow_threads, moderate_posts) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', $vals);
            }
            flash('success', 'Forum gespeichert.');
            redirect(acp_url('structure'));
        }
    }
    $cats = q('SELECT id, title FROM categories ORDER BY sort_order, id')->fetchAll();
    $all = q('SELECT id, title, parent_id, category_id FROM forums ORDER BY sort_order, id')->fetchAll();
    $exclude = $id ? forum_descendants($id) : [];
    $parents = array_filter($all, fn($f) => !in_array((int)$f['id'], $exclude, true));
    acp_view('forum', ['title' => $id ? 'Forum bearbeiten' : 'Forum anlegen', 'forum' => $forum, 'errors' => $errors, 'cats' => $cats, 'parents' => $parents]);
}

/* ---------- Benutzer ---------- */
function acp_users(): void
{
    if (is_post() && input('do') === 'bulk') {
        $ids = array_map('intval', (array)($_POST['ids'] ?? []));
        $me = (int)current_user()['id'];
        $ids = array_values(array_filter($ids, fn($i) => $i !== $me));
        if ($ids) {
            $ids = array_map('intval', q("SELECT id FROM users WHERE password_hash <> '' AND id IN (" . implode(',', $ids) . ")")->fetchAll(PDO::FETCH_COLUMN));
        }
        if ($ids) {
            $in = implode(',', $ids);
            game_tables();
            $action = input('action');
            if ($action === 'activate' || $action === 'ban') {
                $names = q("SELECT username FROM users WHERE id IN ($in)" . ($action === 'ban' ? ' AND group_id <> 1' : ''))->fetchAll(PDO::FETCH_COLUMN);
                q("DELETE FROM account_bans WHERE user_id IN ($in)");
                mod_log(implode(', ', $names) . ($action === 'ban' ? ' gesperrt, dauerhaft' : ' freigeschaltet'));
            }
            match ($action) {
                'activate' => q("UPDATE users SET status = 'active', group_id = IF(group_id IN (5,6), 4, group_id), activation_token = NULL WHERE id IN ($in)"),
                'ban' => q("UPDATE users SET status = 'banned', group_id = 6 WHERE id IN ($in) AND group_id <> 1"),
                default => null,
            };
            flash('success', count($ids) . ' Benutzer aktualisiert.');
        }
        redirect(acp_url('users', ['f' => input('f')]));
    }
    $filter = input('f', 'all');
    $where = match ($filter) {
        'pending' => "u.status IN ('pending_admin','pending_email')",
        'team' => 'g.is_moderator = 1',
        'banned' => "u.status = 'banned'",
        default => '1=1',
    };
    $where = "u.password_hash <> '' AND ($where)";
    $params = [];
    if (($term = input('q')) !== '') {
        $where .= ' AND (u.username LIKE ? OR u.email LIKE ?)';
        $params = ['%' . $term . '%', '%' . $term . '%'];
    }
    $total = (int)q("SELECT COUNT(*) FROM users u JOIN usergroups g ON g.id = u.group_id WHERE $where", $params)->fetchColumn();
    $pg = paginate($total, 30, input_int('page', 1));
    $users = q("SELECT u.*, g.title AS group_title FROM users u JOIN usergroups g ON g.id = u.group_id WHERE $where ORDER BY u.id DESC LIMIT {$pg['per']} OFFSET {$pg['offset']}", $params)->fetchAll();
    acp_view('users', ['title' => 'Benutzer', 'users' => $users, 'filter' => $filter, 'term' => $term, 'pg' => $pg, 'total' => $total]);
}

function acp_user(): void
{
    $user = q("SELECT * FROM users WHERE id = ? AND password_hash <> ''", [input_int('id')])->fetch() ?: not_found();
    $errors = [];
    if (is_post()) {
        if (input('do') === 'delete') {
            try {
                delete_player_account((int)$user['id'], (int)current_user()['id'], input('bestaetigung'));
                flash('success', 'Spielerkonto gelöscht.');
                redirect(acp_url('users'));
            } catch (DomainException $e) {
                $errors[] = $e->getMessage();
            }
        } else {
            $group = input_int('group_id');
            $status = in_array(input('status'), ['active', 'pending_email', 'pending_admin', 'banned'], true) ? input('status') : $user['status'];
            if ((int)$user['id'] === (int)current_user()['id'] && ($group !== 1 || $status !== 'active')) {
                $errors[] = 'Du kannst dir selbst nicht die Admin-Rechte entziehen oder dich sperren.';
            }
            $email = input('email');
            if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
                $errors[] = 'Ungültige E-Mail-Adresse.';
            }
            if (!$errors) {
                if ($status !== $user['status'] || $group !== (int)$user['group_id']) {
                    if ($status !== $user['status']) {
                        game_tables();
                        q('DELETE FROM account_bans WHERE user_id = ?', [$user['id']]);
                    }
                    $title = q('SELECT title FROM usergroups WHERE id = ?', [$group])->fetchColumn();
                    mod_log($user['username'] . ($status === 'banned' ? ' gesperrt, dauerhaft' : ($user['status'] === 'banned' ? ' entsperrt' : '')) . ', Gruppe: ' . $title);
                }
                q('UPDATE users SET email = ?, group_id = ?, rank_id = ?, custom_title = ?, status = ? WHERE id = ?', [
                    $email, $group, input_int('rank_id') ?: null, input('custom_title') !== '' ? mb_substr(input('custom_title'), 0, 60) : null, $status, $user['id'],
                ]);
                if (($pw = (string)($_POST['new_password'] ?? '')) !== '') {
                    q('UPDATE users SET password_hash = ? WHERE id = ?', [password_hash($pw, PASSWORD_DEFAULT), $user['id']]);
                    api_logout_everywhere((int)$user['id']);
                }
                flash('success', 'Benutzer gespeichert.');
                redirect(acp_url('user', ['id' => $user['id']]));
            }
        }
    }
    acp_view('user', [
        'title' => 'Benutzer: ' . $user['username'],
        'user' => $user,
        'errors' => $errors,
        'groups' => q('SELECT id, title FROM usergroups ORDER BY id')->fetchAll(),
        'ranks' => q('SELECT * FROM ranks ORDER BY is_manual DESC, min_posts')->fetchAll(),
    ]);
}

/* ---------- Moderatoren, Rechte & Ränge ---------- */
function acp_team(): void
{
    if (is_post()) {
        switch (input('do')) {
            case 'add_mod':
                $u = q('SELECT id, group_id FROM users WHERE username = ?', [input('username')])->fetch();
                $fid = input_int('forum_id');
                if (!$u || !get_forum($fid)) {
                    flash('error', 'Benutzer oder Forum nicht gefunden.');
                    break;
                }
                q('INSERT IGNORE INTO forum_moderators (forum_id, user_id) VALUES (?, ?)', [$fid, $u['id']]);
                if ((int)$u['group_id'] === 4) {
                    q('UPDATE users SET group_id = 3 WHERE id = ?', [$u['id']]);
                }
                mod_log(input('username') . ' moderiert jetzt „' . get_forum($fid)['title'] . '“');
                flash('success', input('username') . ' moderiert jetzt dieses Forum.');
                break;
            case 'remove_mod':
                $uid = input_int('user_id');
                q('DELETE FROM forum_moderators WHERE forum_id = ? AND user_id = ?', [input_int('forum_id'), $uid]);
                if (!q('SELECT 1 FROM forum_moderators WHERE user_id = ?', [$uid])->fetchColumn()) {
                    q('UPDATE users SET group_id = 4 WHERE id = ? AND group_id = 3', [$uid]);
                }
                mod_log((string)q('SELECT username FROM users WHERE id = ?', [$uid])->fetchColumn() . ' moderiert „' . (get_forum(input_int('forum_id'))['title'] ?? '?') . '“ nicht mehr');
                flash('success', 'Moderator entfernt.');
                break;
            case 'perms':
                foreach ([2, 3] as $gid) {
                    foreach (array_keys(MOD_PERMISSIONS) as $perm) {
                        $allowed = !empty($_POST['perm'][$gid][$perm]) ? 1 : 0;
                        q('INSERT INTO group_permissions (group_id, permission, allowed) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE allowed = VALUES(allowed)', [$gid, $perm, $allowed]);
                    }
                }
                flash('success', 'Rechte gespeichert.');
                break;
            case 'save_rank':
                $title = mb_substr(input('title'), 0, 60);
                if ($title === '') {
                    flash('error', 'Bitte gib einen Namen für den Rang an.');
                    break;
                }
                $vals = [$title, max(0, input_int('min_posts')), min(5, max(0, input_int('stars'))), isset($_POST['is_manual']) ? 1 : 0];
                if ($rid = input_int('rank_id')) {
                    q('UPDATE ranks SET title = ?, min_posts = ?, stars = ?, is_manual = ? WHERE id = ?', [...$vals, $rid]);
                } else {
                    q('INSERT INTO ranks (title, min_posts, stars, is_manual) VALUES (?, ?, ?, ?)', $vals);
                }
                flash('success', 'Rang gespeichert.');
                break;
            case 'delete_rank':
                q('DELETE FROM ranks WHERE id = ?', [input_int('rank_id')]);
                flash('success', 'Rang gelöscht.');
                break;
            case 'title_setting':
                set_setting('custom_title_min_posts', (string)max(0, input_int('custom_title_min_posts')));
                flash('success', 'Gespeichert.');
                break;
        }
        redirect(acp_url('team'));
    }
    $forums = q('SELECT id, title, parent_id, category_id FROM forums ORDER BY sort_order, id')->fetchAll();
    $tree = build_forum_tree($forums);
    $flat = [];
    foreach (q('SELECT id FROM categories ORDER BY sort_order, id')->fetchAll(PDO::FETCH_COLUMN) as $cid) {
        foreach ($tree[(int)$cid] ?? [] as $f) {
            $flat[] = $f;
        }
    }
    $mods = [];
    foreach (q('SELECT m.forum_id, u.id, u.username FROM forum_moderators m JOIN users u ON u.id = m.user_id ORDER BY u.username')->fetchAll() as $m) {
        $mods[(int)$m['forum_id']][] = $m;
    }
    $perms = [];
    foreach (q('SELECT group_id, permission, allowed FROM group_permissions')->fetchAll() as $p) {
        $perms[(int)$p['group_id']][$p['permission']] = (int)$p['allowed'];
    }
    $ranks = q('SELECT r.*, (SELECT COUNT(*) FROM users u WHERE u.rank_id = r.id) AS manual_count FROM ranks r ORDER BY r.is_manual DESC, r.min_posts')->fetchAll();
    acp_view('team', ['title' => 'Moderatoren & Ränge', 'forums' => $flat, 'mods' => $mods, 'perms' => $perms, 'ranks' => $ranks]);
}

/* ---------- Einstellungen ---------- */
function acp_settings(): void
{
    $fields = ['board_name', 'board_description', 'news_on', 'allow_registration', 'require_email_verification', 'approval_mode', 'username_min', 'username_max', 'posts_per_page', 'threads_per_page', 'website_url', 'brand_name', 'hero_title1', 'hero_title2', 'hero_text'];
    if (is_post()) {
        foreach ($fields as $f) {
            $v = input($f);
            $v = match ($f) {
                'news_on', 'allow_registration', 'require_email_verification' => $v === '1' ? '1' : '0',
                'approval_mode' => in_array($v, ['auto', 'manual'], true) ? $v : 'auto',
                'brand_name', 'hero_title1', 'hero_title2' => mb_substr(trim($v), 0, 80),
                'hero_text' => mb_substr(trim($v), 0, 300),
                'website_url' => preg_match('~^(aus|/\S*|https?://\S+)?$~i', trim($v)) ? mb_substr(trim($v), 0, 200) : '',
                'username_min' => (string)min(20, max(1, (int)$v)),
                'username_max' => (string)min(32, max(3, (int)$v)),
                'posts_per_page', 'threads_per_page' => (string)min(100, max(5, (int)$v)),
                default => mb_substr($v, 0, 200),
            };
            set_setting($f, $v);
        }
        flash('success', 'Einstellungen gespeichert.');
        redirect(acp_url('settings'));
    }
    $vals = [];
    foreach ($fields as $f) {
        $vals[$f] = setting($f, '');
    }
    $vals['news_on'] = setting('news_on', '1');
    $vals['news_status'] = setting('news_status', 'noch nicht');
    $vals['brand_name'] = setting('brand_name', 'Hijacked Ship');
    $vals['hero_title1'] = setting('hero_title1', 'Willkommen an Bord.');
    $vals['hero_title2'] = setting('hero_title2', 'Gemeinsam gestrandet.');
    $vals['hero_text'] = setting('hero_text', 'Fehler melden, Verbesserungen vorschlagen und eine Mannschaft finden.');
    acp_view('settings', ['title' => 'Einstellungen', 'v' => $vals]);
}
