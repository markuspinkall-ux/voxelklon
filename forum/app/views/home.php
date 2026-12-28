<?php
/** Startseite des Forums. Der obere Teil ($held) steht im Kopf der Seite, siehe layout.php. */
$u = current_user();
$heroTitle1 = setting('hero_title1', 'Willkommen an Bord.') ?: 'Willkommen an Bord.';
$heroTitle2 = setting('hero_title2', 'Gemeinsam gestrandet.') ?: 'Gemeinsam gestrandet.';
$heroText = setting('hero_text', 'Fehler melden, Verbesserungen vorschlagen und eine Mannschaft finden.');
ob_start();
?>
  <div class="wrap inhalt">
    <img class="logo" src="assets/img/logo.webp" alt="Hijacked Ship" width="720" height="707">
    <h1><?= e($heroTitle1) ?><br><?= e($heroTitle2) ?></h1>
    <?php if ($heroText !== ''): ?><p><?= e($heroText) ?></p><?php endif; ?>
    <div class="knoepfe">
      <?php if ($u): ?>
        <a class="knopf" href="<?= url('newthread') ?>">Neues Thema</a>
      <?php elseif (setting('allow_registration') === '1'): ?>
        <a class="knopf" href="<?= url('register') ?>">Kostenlos registrieren<small>Dasselbe Konto wie im Spiel</small></a>
      <?php endif; ?>
      <form class="suche" method="get" action="index.php" role="search">
        <input type="hidden" name="p" value="search">
        <label class="sr-only" for="home-q">Im Forum suchen</label>
        <input id="home-q" type="search" name="q" placeholder="Im Forum suchen">
        <button type="submit">Suchen</button>
      </form>
    </div>
  </div>
<?php $held = ob_get_clean(); ?>
<section class="strand">
  <div class="wrap">
    <?php if (!$cats): ?>
      <p>Es gibt noch keine Foren.<?php if (is_admin()): ?> <a href="<?= url('acp', ['s' => 'structure']) ?>">In der Verwaltung anlegen</a><?php endif; ?></p>
    <?php endif; ?>
    <?php foreach ($cats as $cat): if (!$cat['forums']) continue; ?>
      <section class="gruppe" id="cat-<?= (int)$cat['id'] ?>">
        <div class="gruppe-kopf"><h2><?= e($cat['title']) ?></h2><?php if ($cat['description'] !== ''): ?><p><?= e($cat['description']) ?></p><?php endif; ?></div>
        <ul class="bretter">
          <?php foreach ($cat['forums'] as $f): ?>
            <li>
              <div class="brett">
                <h3><a href="<?= url('forum', ['id' => $f['id']]) ?>"><?= e($f['title']) ?></a>
                  <?php if ($f['allow_threads'] && forum_is_new($f)): ?><span class="pill">Neu</span><?php endif; ?>
                  <?php if (!$f['allow_threads']): ?><span class="pill pill-muted">Geschlossen</span><?php endif; ?>
                  <?php if ($f['visibility'] !== 'all'): ?><span class="pill pill-muted"><?= $f['visibility'] === 'staff' ? 'Team' : 'Mitglieder' ?></span><?php endif; ?></h3>
                <?php if ($f['description'] !== ''): ?><p><?= e($f['description']) ?></p><?php endif; ?>
              </div>
              <div class="zuletzt">
                <?php if ($f['last_at']): ?>
                  <a href="<?= url('thread', ['id' => $f['last_thread_id'], 'page' => 'last']) ?>"><?= e(mb_strimwidth($f['last_thread_title'], 0, 46, '…')) ?></a>
                  <span><?= e($f['last_user'] ?? '') ?>, <?= fmt_date($f['last_at']) ?></span>
                <?php else: ?><span>Noch keine Beiträge</span><?php endif; ?>
              </div>
              <div class="anzahl"><b><?= fmt_num($f['thread_count']) ?></b> <?= (int)$f['thread_count'] === 1 ? 'Thema' : 'Themen' ?></div>
            </li>
          <?php endforeach; ?>
        </ul>
      </section>
    <?php endforeach; ?>
  </div>
</section>

<svg class="brandung" style="background:#0d6a80;margin-top:-1px" viewBox="0 0 1200 90" preserveAspectRatio="none" aria-hidden="true"><path fill="#fff" fill-opacity=".6" d="M0 0h1200v44c-150 34-280 38-450 12S400 30 250 56 60 74 0 60z"/><path fill="#f2dfb2" d="M0 0h1200v26c-150 34-280 38-450 12S400 12 250 38 60 56 0 42z"/></svg>

<section class="lagune">
  <div class="wrap paar">
    <?php if ($news): ?>
      <div>
        <h2><?= e($news['headline']) ?></h2>
        <p><?= e($news['excerpt']) ?></p>
        <p class="leise"><?= e($news['username']) ?>, <?= fmt_date($news['created_at']) ?></p>
        <a class="knopf" href="<?= url('thread', ['id' => $news['id']]) ?>">Ankündigung lesen</a>
      </div>
    <?php endif; ?>
    <div>
      <ul class="material">
        <li><b><?= fmt_num($stats['members']) ?></b><?= (int)$stats['members'] === 1 ? 'Mitglied' : 'Mitglieder' ?></li>
        <li><b><?= fmt_num($stats['threads']) ?></b><?= (int)$stats['threads'] === 1 ? 'Thema' : 'Themen' ?></li>
        <li><b><?= fmt_num($stats['posts']) ?></b><?= (int)$stats['posts'] === 1 ? 'Beitrag' : 'Beiträge' ?></li>
      </ul>
      <p>Gerade online: <?php if (!$online): ?>niemand<?php endif; ?><?= implode(', ', array_map(fn($o) => '<a href="' . url('profile', ['id' => $o['id']]) . '">' . e($o['username']) . '</a>', $online)) ?></p>
      <?php if ($newest): ?><p>Neu dabei: <a href="<?= url('profile', ['id' => $newest['id']]) ?>"><?= e($newest['username']) ?></a></p><?php endif; ?>
    </div>
  </div>
</section>
