<?php $statusLabel = ['active' => 'Aktiv', 'pending_email' => 'Wartet auf E-Mail', 'pending_admin' => 'Wartet auf Freischaltung', 'banned' => 'Gesperrt']; ?>
<div class="page-head"><div><p class="muted small">Benutzer</p><h1>Benutzer <span class="muted">(<?= fmt_num($total) ?>)</span></h1></div></div>
<div class="filterbar">
  <form class="search-pill" method="get" action="index.php" role="search">
    <input type="hidden" name="p" value="acp"><input type="hidden" name="s" value="users"><input type="hidden" name="f" value="<?= e($filter) ?>">
    <label class="sr-only" for="u-q">Name oder E-Mail</label>
    <input id="u-q" type="search" name="q" value="<?= e($term) ?>" placeholder="Name oder E-Mail …">
  </form>
  <div class="seg">
    <?php foreach (['all' => 'Alle', 'pending' => 'Wartet auf Freigabe', 'team' => 'Team', 'banned' => 'Gesperrt'] as $k => $l): ?>
      <a href="<?= acp_url('users', ['f' => $k]) ?>"<?= $filter === $k ? ' aria-current="true"' : '' ?>><?= $l ?></a>
    <?php endforeach; ?>
  </div>
</div>
<form method="post" action="<?= acp_url('users') ?>" class="card">
  <?= csrf_field() ?><input type="hidden" name="do" value="bulk"><input type="hidden" name="f" value="<?= e($filter) ?>">
  <div class="bulkbar">
    <span>Ausgewählte:</span>
    <button class="btn btn-sm" name="action" value="activate">Freischalten</button>
    <button class="btn btn-sm btn-danger" name="action" value="ban" data-confirm-btn="Ausgewählte Benutzer sperren?">Sperren</button>
  </div>
  <div class="table-scroll"><table class="forum-table">
    <thead><tr><th class="col-check"><input type="checkbox" data-check-all aria-label="Alle auswählen"></th><th>Benutzer</th><th>Gruppe</th><th>Status</th><th class="num">Beiträge</th><th>Registriert</th><th class="right"><span class="sr-only">Aktionen</span></th></tr></thead>
    <tbody>
    <?php if (!$users): ?><tr><td></td><td colspan="6" class="muted">Keine Benutzer gefunden.</td></tr><?php endif; ?>
    <?php foreach ($users as $x): ?>
      <tr>
        <td class="col-check"><input type="checkbox" name="ids[]" value="<?= (int)$x['id'] ?>" aria-label="<?= e($x['username']) ?> auswählen"></td>
        <td><div class="lastpost"><?= avatar($x['username'], 'sm', (int)$x['id']) ?><div><strong><?= e($x['username']) ?></strong><div class="muted small"><?= e($x['email']) ?></div></div></div></td>
        <td><?= e($x['group_title']) ?></td>
        <td><span class="pill pill-status-<?= e($x['status']) ?>"><?= e($statusLabel[$x['status']]) ?></span></td>
        <td class="num"><?= fmt_num($x['post_count']) ?></td>
        <td class="muted"><?= date('d.m.Y', strtotime($x['created_at'])) ?></td>
        <td class="right"><a class="btn btn-sm" href="<?= acp_url('user', ['id' => $x['id']]) ?>">Bearbeiten</a></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</form>
<?= pager($pg, fn($i) => acp_url('users', ['f' => $filter, 'q' => $term, 'page' => $i])) ?>
