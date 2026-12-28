<div class="page-head">
  <div><?= crumbs([['title' => 'Nachrichten']]) ?><h1>Nachrichten</h1><p class="muted">Private Unterhaltungen – nur du und dein Gegenüber könnt sie lesen.</p></div>
  <a class="btn btn-download" href="<?= url('newmessage') ?>">Neue Nachricht</a>
</div>
<section class="card pn-list">
  <?php foreach ($convs as $c): ?>
    <a class="pn-row<?= $c['unread'] ? ' is-unread' : '' ?>" href="<?= url('message', ['id' => $c['id']]) ?>">
      <?= avatar($c['other_name'], '', (int)$c['other_id']) ?>
      <span class="pn-row-main">
        <span class="pn-row-top"><strong><?= e($c['other_name']) ?></strong><span class="muted small"><?= fmt_date($c['last_message_at']) ?></span></span>
        <span class="pn-row-text"><?= (int)$c['last_sender'] !== (int)current_user()['id'] ? '' : 'Du: ' ?><?= e(excerpt((string)$c['last_body'], 110)) ?></span>
      </span>
      <?php if ($c['unread']): ?><span class="pill">NEU</span><?php endif; ?>
    </a>
  <?php endforeach; ?>
  <?php if (!$convs): ?>
    <div class="empty">Noch keine Nachrichten. Schreib jemandem über <a href="<?= url('newmessage') ?>">Neue Nachricht</a> oder über den Knopf im Profil eines Mitglieds.</div>
  <?php endif; ?>
</section>
