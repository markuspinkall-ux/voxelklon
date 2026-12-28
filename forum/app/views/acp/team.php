<div class="page-head"><div><p class="muted small">Benutzer</p><h1>Moderatoren, Rechte &amp; Ränge</h1><p class="muted lead">Moderatoren werden pro Forum eingesetzt und gelten auch für dessen Unterforen. Was sie dürfen, legen die Gruppenrechte fest. Ränge vergibt das Forum automatisch nach Beitragszahl, Team-Ränge weist du im Benutzerprofil zu.</p></div></div>
<div class="two-col">
  <section class="card">
    <div class="card-band"><h2>Moderatoren pro Forum</h2></div>
    <form class="card-pad inline-form" method="post" action="<?= acp_url('team') ?>">
      <?= csrf_field() ?><input type="hidden" name="do" value="add_mod">
      <label class="field">Benutzername<input type="text" name="username" required></label>
      <label class="field">Forum<select name="forum_id"><?php foreach ($forums as $f): ?><option value="<?= (int)$f['id'] ?>"><?= str_repeat('— ', (int)$f['depth']) . e($f['title']) ?></option><?php endforeach; ?></select></label>
      <button class="btn btn-primary" type="submit">Hinzufügen</button>
    </form>
    <ul class="list">
      <?php foreach ($forums as $f): ?>
        <li class="list-wide">
          <strong style="padding-left:<?= (int)$f['depth'] * 18 ?>px"><?= $f['depth'] ? '↳ ' : '' ?><?= e($f['title']) ?></strong>
          <div class="chips">
            <?php foreach ($mods[(int)$f['id']] ?? [] as $m): ?>
              <form class="chip chip-user" method="post" action="<?= acp_url('team') ?>"><?= csrf_field() ?><input type="hidden" name="do" value="remove_mod"><input type="hidden" name="forum_id" value="<?= (int)$f['id'] ?>"><input type="hidden" name="user_id" value="<?= (int)$m['id'] ?>"><?= e($m['username']) ?><button class="chip-x" aria-label="<?= e($m['username']) ?> entfernen">×</button></form>
            <?php endforeach; ?>
            <?php if (empty($mods[(int)$f['id']])): ?><span class="muted small"><?= $f['depth'] ? 'erbt vom übergeordneten Forum' : 'keine' ?></span><?php endif; ?>
          </div>
        </li>
      <?php endforeach; ?>
    </ul>
  </section>
  <section class="card">
    <div class="card-band"><h2>Rechte der Team-Gruppen</h2></div>
    <form method="post" action="<?= acp_url('team') ?>">
      <?= csrf_field() ?><input type="hidden" name="do" value="perms">
      <div class="table-scroll"><table class="forum-table">
        <thead><tr><th>Recht</th><th class="center">Super-Mod.</th><th class="center">Moderator</th></tr></thead>
        <tbody>
        <?php foreach (MOD_PERMISSIONS as $key => $label): ?>
          <tr><td><?= e($label) ?></td>
            <?php foreach ([2, 3] as $gid): ?><td class="center"><input type="checkbox" name="perm[<?= $gid ?>][<?= e($key) ?>]" value="1"<?= !empty($perms[$gid][$key]) ? ' checked' : '' ?> aria-label="<?= e($label) ?> für <?= $gid === 2 ? 'Super-Moderatoren' : 'Moderatoren' ?>"></td><?php endforeach; ?>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table></div>
      <div class="card-pad form-actions"><span class="muted small">Administratoren dürfen immer alles.</span><button class="btn btn-primary" type="submit">Rechte speichern</button></div>
    </form>
  </section>
</div>
<section class="card">
  <div class="card-band"><h2>Ränge</h2></div>
  <div class="table-scroll"><table class="forum-table">
    <thead><tr><th>Name</th><th>Ab Beiträgen</th><th>Sterne</th><th>Team-Rang (nur manuell)</th><th class="num">Manuell vergeben</th><th class="right"><span class="sr-only">Aktionen</span></th></tr></thead>
    <tbody>
    <?php foreach ($ranks as $r): ?>
      <tr>
        <td><input form="rank-<?= (int)$r['id'] ?>" type="text" name="title" value="<?= e($r['title']) ?>" maxlength="60" aria-label="Name"></td>
        <td><input form="rank-<?= (int)$r['id'] ?>" type="number" name="min_posts" value="<?= (int)$r['min_posts'] ?>" min="0" aria-label="Ab Beiträgen"></td>
        <td><input form="rank-<?= (int)$r['id'] ?>" type="number" name="stars" value="<?= (int)$r['stars'] ?>" min="0" max="5" aria-label="Sterne"></td>
        <td class="center"><input form="rank-<?= (int)$r['id'] ?>" type="checkbox" name="is_manual" value="1"<?= $r['is_manual'] ? ' checked' : '' ?> aria-label="Team-Rang"></td>
        <td class="num"><?= fmt_num($r['manual_count']) ?></td>
        <td class="right nowrap">
          <form id="rank-<?= (int)$r['id'] ?>" class="inline" method="post" action="<?= acp_url('team') ?>"><?= csrf_field() ?><input type="hidden" name="do" value="save_rank"><input type="hidden" name="rank_id" value="<?= (int)$r['id'] ?>"><button class="btn btn-sm">Speichern</button></form>
          <form class="inline" method="post" action="<?= acp_url('team') ?>" data-confirm="Rang „<?= e($r['title']) ?>“ löschen?"><?= csrf_field() ?><input type="hidden" name="do" value="delete_rank"><input type="hidden" name="rank_id" value="<?= (int)$r['id'] ?>"><button class="btn btn-sm btn-danger">Löschen</button></form>
        </td>
      </tr>
    <?php endforeach; ?>
      <tr class="row-new">
        <td><input form="rank-new" type="text" name="title" placeholder="Neuer Rang" maxlength="60" aria-label="Name des neuen Rangs"></td>
        <td><input form="rank-new" type="number" name="min_posts" value="0" min="0" aria-label="Ab Beiträgen"></td>
        <td><input form="rank-new" type="number" name="stars" value="0" min="0" max="5" aria-label="Sterne"></td>
        <td class="center"><input form="rank-new" type="checkbox" name="is_manual" value="1" aria-label="Team-Rang"></td>
        <td></td>
        <td class="right"><form id="rank-new" method="post" action="<?= acp_url('team') ?>"><?= csrf_field() ?><input type="hidden" name="do" value="save_rank"><button class="btn btn-sm btn-primary">+ Anlegen</button></form></td>
      </tr>
    </tbody>
  </table></div>
  <form class="card-pad inline-form" method="post" action="<?= acp_url('team') ?>">
    <?= csrf_field() ?><input type="hidden" name="do" value="title_setting">
    <label class="field">Eigener Benutzertitel erlaubt ab<input type="number" name="custom_title_min_posts" value="<?= (int)setting('custom_title_min_posts', '250') ?>" min="0"></label>
    <span class="muted small">Beiträgen (Team immer)</span>
    <button class="btn" type="submit">Speichern</button>
  </form>
</section>
