<?php
/* Kleine wiederverwendbare Bausteine für die Views. */

function crumbs(array $items): string
{
    $html = '<nav class="crumbs" aria-label="Brotkrumen"><a href="' . url() . '">' . e(setting('board_name', 'Hijacked Ship')) . '</a>';
    foreach ($items as $c) {
        $html .= ' <span aria-hidden="true">›</span> ' . (!empty($c['url']) ? '<a href="' . e($c['url']) . '">' . e($c['title']) . '</a>' : '<span>' . e($c['title']) . '</span>');
    }
    return $html . '</nav>';
}

function pager(array $pg, callable $urlFor): string
{
    if ($pg['pages'] <= 1) {
        return '';
    }
    $html = '<nav class="pager" aria-label="Seiten"><span class="pager-info">Seite ' . $pg['page'] . ' von ' . $pg['pages'] . '</span>';
    $from = max(1, $pg['page'] - 2);
    $to = min($pg['pages'], $pg['page'] + 2);
    if ($pg['page'] > 1) {
        $html .= '<a href="' . e($urlFor($pg['page'] - 1)) . '" aria-label="Vorherige Seite">‹</a>';
    }
    if ($from > 1) {
        $html .= '<a href="' . e($urlFor(1)) . '">1</a>' . ($from > 2 ? '<span class="pager-gap">…</span>' : '');
    }
    for ($i = $from; $i <= $to; $i++) {
        $html .= $i === $pg['page'] ? '<span class="current" aria-current="page">' . $i . '</span>' : '<a href="' . e($urlFor($i)) . '">' . $i . '</a>';
    }
    if ($to < $pg['pages']) {
        $html .= ($to < $pg['pages'] - 1 ? '<span class="pager-gap">…</span>' : '') . '<a href="' . e($urlFor($pg['pages'])) . '">' . $pg['pages'] . '</a>';
    }
    if ($pg['page'] < $pg['pages']) {
        $html .= '<a href="' . e($urlFor($pg['page'] + 1)) . '" aria-label="Nächste Seite">›</a>';
    }
    return $html . '</nav>';
}

function user_link(?int $id, ?string $name, ?string $color = null): string
{
    if (!$id || $name === null) {
        return '<span class="muted">Gelöschter Benutzer</span>';
    }
    $style = $color ? ' style="color:' . e($color) . '"' : '';
    return '<a class="user-link" href="' . url('profile', ['id' => $id]) . '"' . $style . '>' . e($name) . '</a>';
}

/** Profilbild: hochgeladenes Bild, sonst Kürzel auf Farbe. $id = Benutzer-ID (0 = nur Kürzel). */
function avatar(string $name, string $size = '', int $id = 0): string
{
    $stand = $id ? avatar_stand($id) : null;
    if ($stand) {
        return '<img class="avatar avatar-bild ' . e($size) . '" src="' . e(url('avatar', ['id' => $id, 'v' => $stand]))
            . '" alt="" loading="lazy" decoding="async">';
    }
    return '<span class="avatar ' . e($size) . '" style="background:' . e(avatar_color($name)) . '" aria-hidden="true">' . e(initials($name)) . '</span>';
}

function forum_icon(string $state): string
{
    $labels = ['new' => 'Neue Beiträge', 'old' => 'Keine neuen Beiträge', 'closed' => 'Geschlossen'];
    return '<span class="forum-icon is-' . e($state) . '" role="img" aria-label="' . e($labels[$state]) . '">'
        . '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 5h16v11H8l-4 4z"/></svg></span>';
}

function editor(string $name, string $value, int $rows = 8, bool $autofocus = false): string
{
    $tools = [['b', 'B', 'Fett'], ['i', 'I', 'Kursiv'], ['u', 'U', 'Unterstrichen'], ['quote', 'Zitat', 'Zitat'], ['code', 'Code', 'Code'], ['url', 'Link', 'Link'], ['img', 'Bild', 'Bild (URL)']];
    $html = '<div class="editor"><div class="editor-tools" role="toolbar" aria-label="Formatierung">';
    foreach ($tools as [$tag, $label, $aria]) {
        $html .= '<button type="button" data-bb="' . $tag . '" aria-label="' . e($aria) . '">' . e($label) . '</button>';
    }
    $html .= '</div><label class="sr-only" for="ed-' . e($name) . '">Nachricht</label><textarea id="ed-' . e($name) . '" name="' . e($name) . '" rows="' . $rows . '" required' . ($autofocus ? ' autofocus' : '') . '>' . e($value) . '</textarea></div>';
    return $html;
}

function error_list(array $errors): string
{
    if (!$errors) {
        return '';
    }
    $html = '<div class="alert alert-error" role="alert"><ul>';
    foreach ($errors as $err) {
        $html .= '<li>' . e($err) . '</li>';
    }
    return $html . '</ul></div>';
}

function rank_badge(array $user): string
{
    $title = user_title($user);
    $rank = user_rank($user);
    $stars = $rank && empty($user['is_admin']) && empty($user['is_moderator']) ? str_repeat('★', (int)$rank['stars']) : '';
    $cls = !empty($user['is_admin']) ? 'is-admin' : (!empty($user['is_moderator']) ? 'is-mod' : '');
    return $title !== '' ? '<span class="rank ' . $cls . '">' . ($stars ? '<span class="stars" aria-hidden="true">' . $stars . '</span>' : '') . e($title) . '</span>' : '';
}
