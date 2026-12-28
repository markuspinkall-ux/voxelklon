<div class="page-head"><div><p class="muted small">Übersicht</p><h1>Freischaltungen</h1></div></div>
<section class="card">
  <div class="card-band"><h2>Registrierungen</h2><span class="band-sub"><?= count($users) ?> offen</span></div>
  <div class="table-scroll"><table class="forum-table">
    <thead><tr><th>Benutzer</th><th>E-Mail</th><th>Status</th><th>Registriert</th><th class="right"><span class="sr-only">Aktionen</span></th></tr></thead>
    <tbody>
    <?php if (!$users): ?><tr><td colspan="5" class="muted">Keine offenen Registrierungen.</td></tr><?php endif; ?>
    <?php foreach ($users as $pu): ?>
      <tr>
        <td><strong><?= e($pu['username']) ?></strong></td><td><?= e($pu['email']) ?></td>
        <td><span class="pill pill-warn"><?= $pu['status'] === 'pending_email' ? 'Wartet auf E-Mail' : 'Wartet auf Freischaltung' ?></span></td>
        <td class="muted"><?= fmt_date($pu['created_at']) ?></td>
        <td class="right nowrap">
          <form class="inline" method="post" action="<?= acp_url('pending') ?>"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$pu['id'] ?>"><button class="btn btn-sm btn-primary" name="do" value="approve_user">Freischalten</button></form>
          <form class="inline" method="post" action="<?= acp_url('pending') ?>" data-confirm="Registrierung ablehnen und löschen?"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$pu['id'] ?>"><button class="btn btn-sm btn-danger" name="do" value="reject_user">Ablehnen</button></form>
        </td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</section>
<section class="card">
  <div class="card-band"><h2>Beiträge</h2><span class="band-sub"><?= count($posts) ?> offen</span></div>
  <ul class="list">
    <?php if (!$posts): ?><li class="muted">Keine Beiträge warten auf Freigabe.</li><?php endif; ?>
    <?php foreach ($posts as $pp): ?>
      <li class="list-wide">
        <div><a href="<?= url('thread', ['id' => $pp['thread_id']]) ?>#post-<?= (int)$pp['id'] ?>"><?= e($pp['title']) ?></a> <span class="muted small">von <?= e($pp['username']) ?> · <?= fmt_date($pp['created_at']) ?></span><div class="muted small"><?= e(excerpt($pp['body'])) ?></div></div>
        <form method="post" action="<?= acp_url('pending') ?>"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$pp['id'] ?>"><button class="btn btn-sm btn-primary" name="do" value="approve_post">Freischalten</button></form>
      </li>
    <?php endforeach; ?>
  </ul>
</section>
