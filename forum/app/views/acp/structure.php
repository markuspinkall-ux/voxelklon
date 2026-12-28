<?php $visLabel = ['all' => 'Öffentlich', 'members' => 'Nur Mitglieder', 'staff' => 'Nur Team']; ?>
<div class="page-head">
  <div><p class="muted small">Forenstruktur</p><h1>Kategorien &amp; Foren</h1></div>
  <div class="btn-row">
    <a class="btn" href="<?= acp_url('category') ?>">+ Kategorie</a>
    <a class="btn btn-primary" href="<?= acp_url('forum') ?>">+ Forum anlegen</a>
  </div>
</div>
<form method="post" action="<?= acp_url('structure') ?>">
  <?= csrf_field() ?>
  <input type="hidden" name="do" value="order">
  <?php foreach ($cats as $c): ?>
    <section class="card">
      <div class="card-band">
        <label class="order-input"><span class="sr-only">Reihenfolge</span><input type="number" name="order[c:<?= (int)$c['id'] ?>]" value="<?= (int)$c['sort_order'] ?>"></label>
        <h2 class="grow"><?= e($c['title']) ?></h2>
        <span class="band-sub"><?= count($tree[(int)$c['id']] ?? []) ?> Foren</span>
        <a class="band-btn band-btn-text" href="<?= acp_url('category', ['id' => $c['id']]) ?>">Bearbeiten</a>
        <a class="band-btn band-btn-text" href="<?= acp_url('forum', ['category' => $c['id']]) ?>">+ Forum</a>
      </div>
      <div class="table-scroll"><table class="forum-table">
        <thead><tr><th class="col-order">Pos.</th><th>Forum</th><th>Sichtbarkeit</th><th>Moderatoren</th><th class="right"><span class="sr-only">Aktionen</span></th></tr></thead>
        <tbody>
        <?php if (empty($tree[(int)$c['id']])): ?><tr><td></td><td colspan="4" class="muted">Noch keine Foren.</td></tr><?php endif; ?>
        <?php foreach ($tree[(int)$c['id']] ?? [] as $f): ?>
          <tr>
            <td class="col-order"><label><span class="sr-only">Reihenfolge <?= e($f['title']) ?></span><input type="number" name="order[f:<?= (int)$f['id'] ?>]" value="<?= (int)$f['sort_order'] ?>"></label></td>
            <td><div style="padding-left:<?= (int)$f['depth'] * 22 ?>px"><strong><?= $f['depth'] ? '↳ ' : '' ?><?= e($f['title']) ?></strong><div class="muted small"><?= fmt_num($f['thread_count']) ?> Themen · <?= fmt_num($f['post_count']) ?> Beiträge<?= !$f['allow_threads'] ? ' · keine neuen Themen' : '' ?><?= $f['moderate_posts'] ? ' · Beiträge werden geprüft' : '' ?></div></div></td>
            <td><span class="pill pill-vis-<?= e($f['visibility']) ?>"><?= e($visLabel[$f['visibility']]) ?></span></td>
            <td class="muted"><?= e($f['mods'] ?: '–') ?></td>
            <td class="right nowrap">
              <a class="btn btn-sm" href="<?= acp_url('forum', ['id' => $f['id']]) ?>">Bearbeiten</a>
              <button class="btn btn-sm btn-danger" form="del-f-<?= (int)$f['id'] ?>" aria-label="<?= e($f['title']) ?> löschen">Löschen</button>
            </td>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table></div>
    </section>
  <?php endforeach; ?>
  <?php if ($cats): ?><div class="form-actions"><button class="btn btn-primary" type="submit">Reihenfolge speichern</button></div><?php endif; ?>
</form>
<?php foreach ($tree as $list): foreach ($list as $f): ?>
  <form id="del-f-<?= (int)$f['id'] ?>" method="post" action="<?= acp_url('structure') ?>" data-confirm="Forum „<?= e($f['title']) ?>“ mit allen Unterforen, Themen und Beiträgen löschen?"><?= csrf_field() ?><input type="hidden" name="do" value="delete_forum"><input type="hidden" name="id" value="<?= (int)$f['id'] ?>"></form>
<?php endforeach; endforeach; ?>
