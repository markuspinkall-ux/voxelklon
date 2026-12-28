<?php
/** Startseite des Forums. */
$u = current_user();
$forumIcon = function (string $title): string {
    $t = mb_strtolower($title);
    $d = match (true) {
        str_contains($t, 'ankündig') || str_contains($t, 'news') => '<path d="M3 11l15-6v14L3 13z"/><path d="M8 13v5"/>',
        str_contains($t, 'hilfe') || str_contains($t, 'frage') || str_contains($t, 'support') => '<circle cx="12" cy="12" r="9"/><path d="M9.5 9a2.5 2.5 0 1 1 3.5 2.3c-.7.3-1 .9-1 1.7M12 17h.01"/>',
        str_contains($t, 'idee') || str_contains($t, 'wunsch') || str_contains($t, 'vorschl') => '<path d="M9 18h6M10 21h4M12 3a6 6 0 0 0-4 10.5c.7.7 1 1.5 1 2.5h6c0-1 .3-1.8 1-2.5A6 6 0 0 0 12 3z"/>',
        str_contains($t, 'vorstell') => '<circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"/>',
        str_contains($t, 'spiel') || str_contains($t, 'gaming') => '<path d="M6 9h12a4 4 0 0 1 0 8c-1.5 0-2.5-1-3.5-2h-5C8.5 16 7.5 17 6 17a4 4 0 0 1 0-8z"/><path d="M8 11v4M6 13h4"/>',
        default => '<path d="M4 5h16v11H8l-4 4z"/>',
    };
    return '<span class="fcard-icon" aria-hidden="true"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">' . $d . '</svg></span>';
};
$heroTitle1 = setting('hero_title1', 'Willkommen an Bord.') ?: 'Willkommen an Bord.';
$heroTitle2 = setting('hero_title2', 'Gemeinsam gestrandet.') ?: 'Gestrandet, aber nicht allein.';
$heroText = setting('hero_text', 'Fehler melden, Verbesserungen vorschlagen und eine Mannschaft finden.');
?>
<section class="hero">
  <div class="hero-text">
    <span class="hero-badge"><b>Forum</b> <?= fmt_num($stats['members']) ?> Mitglieder · <?= count($online) ?> gerade online</span>
    <h1><?= e($heroTitle1) ?><br><span><?= e($heroTitle2) ?></span></h1>
    <?php if ($heroText !== ''): ?><p><?= e($heroText) ?></p><?php endif; ?>
  </div>
  <div class="hero-side">
    <form class="search-pill hero-search" method="get" action="index.php" role="search">
      <input type="hidden" name="p" value="search">
      <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>
      <label class="sr-only" for="home-q">Im Forum suchen</label>
      <input id="home-q" type="search" name="q" placeholder="Im Forum suchen …">
    </form>
    <div class="hero-buttons">
      <?php if ($u): ?>
        <a class="btn btn-download" href="<?= url('newthread') ?>">Neues Thema</a>
      <?php elseif (setting('allow_registration') === '1'): ?>
        <a class="btn btn-download" href="<?= url('register') ?>">Kostenlos registrieren</a>
      <?php endif; ?>
      <a class="btn btn-ghost-light" href="<?= url('newposts') ?>">Neue Beiträge</a>
      <a class="btn btn-ghost-light" href="<?= url('members') ?>">Mitglieder</a>
    </div>
  </div>
</section>

<?php if ($news): ?>
  <a class="news-card" href="<?= url('thread', ['id' => $news['id']]) ?>">
    <span class="news-planet" aria-hidden="true"></span>
    <span class="news-body">
      <span class="news-kicker">Neueste Ankündigung · <?= fmt_date($news['created_at']) ?></span>
      <strong><?= e($news['headline']) ?></strong>
      <span class="news-text"><?= e($news['excerpt']) ?> · von <?= e($news['username']) ?></span>
    </span>
    <span class="news-go"><?= (int)$news['reply_count'] > 0 ? fmt_num($news['reply_count']) . ' Antworten · ' : '' ?>Lesen und mitreden</span>
  </a>
<?php endif; ?>

<?php if (!$cats): ?>
  <div class="card empty">Es gibt noch keine Foren.<?php if (is_admin()): ?> <a href="<?= url('acp', ['s' => 'structure']) ?>">Im ACP anlegen</a><?php endif; ?></div>
<?php endif; ?>

<?php foreach ($cats as $cat): if (!$cat['forums']) continue; ?>
  <section class="fgroup" id="cat-<?= (int)$cat['id'] ?>">
    <?php if (count($cats) > 1): ?>
      <div class="fgroup-head"><h2><?= e($cat['title']) ?></h2><?php if ($cat['description'] !== ''): ?><span class="muted"><?= e($cat['description']) ?></span><?php endif; ?></div>
    <?php endif; ?>
    <div class="fcards">
      <?php foreach ($cat['forums'] as $f): $state = !$f['allow_threads'] ? 'closed' : (forum_is_new($f) ? 'new' : 'old'); ?>
        <a class="fcard<?= $state === 'new' ? ' is-new' : '' ?>" href="<?= url('forum', ['id' => $f['id']]) ?>">
          <span class="fcard-top"><?= $forumIcon($f['title']) ?>
            <?php if ($state === 'new'): ?><span class="pill">NEU</span><?php endif; ?>
            <?php if ($state === 'closed'): ?><span class="pill pill-muted">Geschlossen</span><?php endif; ?>
            <?php if ($f['visibility'] !== 'all'): ?><span class="pill pill-muted"><?= $f['visibility'] === 'staff' ? 'Team' : 'Mitglieder' ?></span><?php endif; ?>
          </span>
          <strong><?= e($f['title']) ?></strong>
          <?php if ($f['description'] !== ''): ?><span class="fcard-desc"><?= e($f['description']) ?></span><?php endif; ?>
          <?php if ($f['last_at']): ?>
            <span class="fcard-last"><?= avatar($f['last_user'] ?? '?', 'sm', (int)($f['last_user_id'] ?? 0)) ?>
              <span><b><?= e(mb_strimwidth($f['last_thread_title'], 0, 40, '…')) ?></b><br><?= e($f['last_user'] ?? '') ?> · <?= fmt_date($f['last_at']) ?></span></span>
          <?php endif; ?>
          <span class="fcard-meta"><?= fmt_num($f['thread_count']) ?> Themen · <?= fmt_num($f['post_count']) ?> Beiträge</span>
        </a>
      <?php endforeach; ?>
    </div>
  </section>
<?php endforeach; ?>

<section class="home-stats">
  <div class="home-online">
    <strong>Wer ist online?</strong>
    <?php foreach ($online as $o): ?><a class="chip chip-user" href="<?= url('profile', ['id' => $o['id']]) ?>"<?= $o['name_color'] ? ' style="color:' . e($o['name_color']) . '"' : '' ?>><?= e($o['username']) ?></a><?php endforeach; ?>
    <?php if (!$online): ?><span class="muted">Gerade ist niemand angemeldet.</span><?php endif; ?>
  </div>
  <div class="home-numbers">
    <span><b><?= fmt_num($stats['threads']) ?></b> Themen</span>
    <span><b><?= fmt_num($stats['posts']) ?></b> Beiträge</span>
    <span><b><?= fmt_num($stats['members']) ?></b> Mitglieder</span>
    <?php if ($newest): ?><span>Neu dabei: <?= user_link((int)$newest['id'], $newest['username']) ?></span><?php endif; ?>
  </div>
</section>
