<?php
declare(strict_types=1);

const MOD_PERMISSIONS = [
    'edit_posts' => 'Beiträge bearbeiten',
    'delete_posts' => 'Beiträge löschen',
    'move_threads' => 'Themen verschieben',
    'close_pin' => 'Themen schließen & anpinnen',
    'approve_posts' => 'Beiträge freischalten',
    'warn_users' => 'Benutzer verwarnen',
    'ban_users' => 'Benutzer sperren',
    'view_ips' => 'IP-Adressen einsehen',
    'all_forums' => 'In allen Foren moderieren',
];

function current_user(): ?array
{
    static $user = false;
    if ($user !== false) {
        return $user;
    }
    $user = null;
    if (!empty($_SESSION['uid'])) {
        $user = q('SELECT u.*, g.title AS group_title, g.is_admin, g.is_supermod, g.is_moderator, g.can_post, g.is_banned, g.name_color
                   FROM users u JOIN usergroups g ON g.id = u.group_id WHERE u.id = ?', [$_SESSION['uid']])->fetch() ?: null;
        if ($user === null) {
            unset($_SESSION['uid']);
        } elseif (!$user['last_active_at'] || strtotime($user['last_active_at']) < time() - 60) {
            q('UPDATE users SET last_active_at = NOW() WHERE id = ?', [$user['id']]);
        }
    }
    return $user;
}

function login_user(int $id): void
{
    session_regenerate_id(true);
    $_SESSION['uid'] = $id;
}

function logout_user(): void
{
    $_SESSION = [];
    session_regenerate_id(true);
}

function require_login(): array
{
    $u = current_user();
    if (!$u) {
        flash('info', 'Bitte melde dich zuerst an.');
        redirect(url('login', ['back' => $_SERVER['REQUEST_URI'] ?? '']));
    }
    return $u;
}

function is_admin(): bool
{
    return (bool)(current_user()['is_admin'] ?? false);
}

function require_admin(): array
{
    $u = require_login();
    if (!$u['is_admin']) {
        forbidden('Das Admin-Kontrollzentrum ist nur für Administratoren.');
    }
    return $u;
}

function can_post(): bool
{
    $u = current_user();
    return $u && $u['can_post'] && !$u['is_banned'] && $u['status'] === 'active';
}

/** Darf der aktuelle Benutzer das Forum sehen? */
function can_view_forum(array $forum): bool
{
    $u = current_user();
    return match ($forum['visibility']) {
        'all' => true,
        'members' => $u !== null && $u['status'] === 'active',
        'staff' => $u !== null && ($u['is_admin'] || $u['is_moderator']),
        default => false,
    };
}

/** Prüft ein Moderationsrecht für ein bestimmtes Forum. Admins dürfen alles. */
function can_moderate(int $forumId, string $permission): bool
{
    $u = current_user();
    if (!$u) {
        return false;
    }
    if ($u['is_admin']) {
        return true;
    }
    if (!$u['is_moderator']) {
        return false;
    }
    static $perms = [];
    if (!isset($perms[$u['group_id']])) {
        $perms[$u['group_id']] = q('SELECT permission, allowed FROM group_permissions WHERE group_id = ?', [$u['group_id']])->fetchAll(PDO::FETCH_KEY_PAIR);
    }
    $p = $perms[$u['group_id']];
    if (empty($p[$permission])) {
        return false;
    }
    if (!empty($p['all_forums'])) {
        return true;
    }
    return is_forum_moderator($u['id'], $forumId);
}

/** Moderator des Forums oder eines übergeordneten Forums (Unterforen erben). */
function is_forum_moderator(int $userId, int $forumId): bool
{
    $seen = [];
    while ($forumId && !isset($seen[$forumId])) {
        $seen[$forumId] = true;
        if (q('SELECT 1 FROM forum_moderators WHERE forum_id = ? AND user_id = ?', [$forumId, $userId])->fetchColumn()) {
            return true;
        }
        $forumId = (int)q('SELECT parent_id FROM forums WHERE id = ?', [$forumId])->fetchColumn();
    }
    return false;
}

/** Rang eines Benutzers: manuell vergebener Rang, sonst nach Beitragszahl. */
function user_rank(array $user): ?array
{
    static $ranks = null;
    if ($ranks === null) {
        $ranks = q('SELECT * FROM ranks ORDER BY min_posts DESC')->fetchAll();
    }
    if (!empty($user['rank_id'])) {
        foreach ($ranks as $r) {
            if ((int)$r['id'] === (int)$user['rank_id']) {
                return $r;
            }
        }
    }
    foreach ($ranks as $r) {
        if (!$r['is_manual'] && (int)$user['post_count'] >= (int)$r['min_posts']) {
            return $r;
        }
    }
    return null;
}

/** Titel unter dem Benutzernamen: eigener Titel > Team-Gruppe > Rang. */
function user_title(array $user): string
{
    if (!empty($user['custom_title'])) {
        return $user['custom_title'];
    }
    if (!empty($user['is_admin'])) {
        return 'Administrator';
    }
    if (!empty($user['is_supermod'])) {
        return 'Super-Moderator';
    }
    if (!empty($user['is_moderator'])) {
        return 'Moderator';
    }
    return user_rank($user)['title'] ?? '';
}
