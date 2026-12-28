<div class="page-head"><div><?= crumbs([['title' => 'Mitglieder', 'url' => url('members')], ['title' => $user['username']]]) ?></div></div>
<div class="profile-grid">
  <section class="card profile-card">
    <?= avatar($user['username'], 'xl', (int)$user['id']) ?>
    <h1 style="<?= $user['name_color'] ? 'color:' . e($user['name_color']) : '' ?>"><?= e($user['username']) ?></h1>
    <?= rank_badge($user) ?>
    <dl class="postbit-stats">
      <div><dt>Beiträge</dt><dd><?= fmt_num($user['post_count']) ?></dd></div>
      <div><dt>Dabei seit</dt><dd><?= date('d.m.Y', strtotime($user['created_at'])) ?></dd></div>
      <div><dt>Gruppe</dt><dd><?= e($user['group_title']) ?></dd></div>
      <div><dt>Zuletzt aktiv</dt><dd><?= $user['last_active_at'] ? fmt_date($user['last_active_at']) : '–' ?></dd></div>
    </dl>
    <?php $cu = current_user(); if ($cu && (int)$cu['id'] !== (int)$user['id'] && $user['status'] === 'active'): ?>
      <a class="btn btn-download" href="<?= url('newmessage', ['id' => $user['id']]) ?>">Nachricht schreiben</a>
    <?php elseif (!$cu): ?>
      <a class="btn" href="<?= url('login') ?>">Anmelden, um eine Nachricht zu schreiben</a>
    <?php endif; ?>
    <?php if ($cu && ($cu['is_admin'] || $cu['is_moderator']) && (int)$cu['id'] !== (int)$user['id'] && avatar_stand((int)$user['id'])): ?>
      <form method="post" action="<?= url('avatarupload') ?>" onsubmit="return confirm('Profilbild dieses Mitglieds entfernen?')">
        <?= csrf_field() ?><input type="hidden" name="user_id" value="<?= (int)$user['id'] ?>">
        <button class="btn btn-sm" type="submit" name="entfernen" value="1">Profilbild entfernen</button>
      </form>
    <?php endif; ?>
    <?php if (is_admin()): ?><a class="btn btn-sm" href="<?= url('acp', ['s' => 'user', 'id' => $user['id']]) ?>">Im ACP bearbeiten</a><?php endif; ?>
  </section>
  <section class="card">
    <div class="card-band"><h2>Letzte Aktivität</h2></div>
    <ul class="list">
      <?php foreach ($recent as $r): ?><li><a href="<?= url('thread', ['id' => $r['id']]) ?>"><?= e($r['title']) ?></a><span class="muted small"><?= fmt_date($r['created_at']) ?></span></li><?php endforeach; ?>
      <?php if (!$recent): ?><li class="muted">Noch keine Beiträge.</li><?php endif; ?>
    </ul>
  </section>
</div>
