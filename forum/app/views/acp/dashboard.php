<div class="page-head"><div><p class="muted small">Übersicht</p><h1>Dashboard</h1></div></div>
<div class="tiles">
  <div class="tile"><span>Mitglieder</span><strong><?= fmt_num($stats['members']) ?></strong><em>+<?= fmt_num($stats['new_members']) ?> in 7 Tagen</em></div>
  <div class="tile"><span>Themen</span><strong><?= fmt_num($stats['threads']) ?></strong></div>
  <div class="tile"><span>Beiträge</span><strong><?= fmt_num($stats['posts']) ?></strong><em>+<?= fmt_num($stats['new_posts']) ?> in 7 Tagen</em></div>
  <div class="tile"><span>Warten auf Freigabe</span><strong><?= fmt_num($pendingCount) ?></strong><?php if ($pendingCount): ?><a href="<?= acp_url('pending') ?>">Jetzt prüfen</a><?php endif; ?></div>
</div>
<section class="card">
  <div class="card-band"><h2>Neueste Mitglieder</h2></div>
  <ul class="list">
    <?php foreach ($latestUsers as $lu): ?>
      <li><a href="<?= acp_url('user', ['id' => $lu['id']]) ?>"><?= e($lu['username']) ?></a><span class="muted small"><?= fmt_date($lu['created_at']) ?> · <?= e(['active' => 'Aktiv', 'pending_email' => 'Wartet auf E-Mail', 'pending_admin' => 'Wartet auf Freischaltung', 'banned' => 'Gesperrt'][$lu['status']]) ?></span></li>
    <?php endforeach; ?>
  </ul>
</section>
