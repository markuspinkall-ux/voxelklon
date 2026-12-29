<div class="page-head"><div><p class="muted small"><a href="<?= acp_url('users') ?>">Benutzer</a></p><h1><?= e($user['username']) ?></h1></div><a class="btn" href="<?= url('profile', ['id' => $user['id']]) ?>">Profil ansehen</a></div>
<?= error_list($errors) ?>
<section class="card narrow-wide">
  <form class="card-pad form" method="post" action="<?= acp_url('user', ['id' => $user['id']]) ?>">
    <?= csrf_field() ?>
    <label class="field">E-Mail-Adresse<input type="email" name="email" value="<?= e($user['email']) ?>" required></label>
    <div class="field-row">
      <label class="field">Benutzergruppe
        <select name="group_id"><?php foreach ($groups as $g): ?><option value="<?= (int)$g['id'] ?>"<?= (int)$g['id'] === (int)$user['group_id'] ? ' selected' : '' ?>><?= e($g['title']) ?></option><?php endforeach; ?></select>
      </label>
      <label class="field">Status
        <select name="status"><?php foreach (['active' => 'Aktiv', 'pending_email' => 'Wartet auf E-Mail', 'pending_admin' => 'Wartet auf Freischaltung', 'banned' => 'Gesperrt'] as $k => $l): ?><option value="<?= $k ?>"<?= $user['status'] === $k ? ' selected' : '' ?>><?= $l ?></option><?php endforeach; ?></select>
      </label>
    </div>
    <div class="field-row">
      <label class="field">Rang
        <select name="rank_id"><option value="0">Automatisch nach Beiträgen</option><?php foreach ($ranks as $r): ?><option value="<?= (int)$r['id'] ?>"<?= (int)$r['id'] === (int)$user['rank_id'] ? ' selected' : '' ?>><?= e($r['title']) ?><?= $r['is_manual'] ? ' (Team-Rang)' : ' (ab ' . fmt_num($r['min_posts']) . ')' ?></option><?php endforeach; ?></select>
      </label>
      <label class="field">Eigener Titel<input type="text" name="custom_title" value="<?= e($user['custom_title']) ?>" maxlength="60" placeholder="leer = Rang anzeigen"></label>
    </div>
    <label class="field">Neues Passwort setzen<input type="password" name="new_password" minlength="8" autocomplete="new-password" placeholder="leer lassen = unverändert"></label>
    <p class="muted small">Registriert am <?= date('d.m.Y H:i', strtotime($user['created_at'])) ?> · <?= fmt_num($user['post_count']) ?> Beiträge</p>
    <div class="form-actions"><a class="btn" href="<?= acp_url('users') ?>">Zurück</a><button class="btn btn-primary" type="submit">Speichern</button></div>
  </form>
  <?php if ((int)$user['id'] !== (int)current_user()['id'] && !q('SELECT is_admin FROM usergroups WHERE id = ?', [$user['group_id']])->fetchColumn()): ?>
  <form class="card-pad danger-zone" method="post" action="<?= acp_url('user', ['id' => $user['id']]) ?>" data-confirm="Spielerkonto endgültig löschen?">
    <?= csrf_field() ?><input type="hidden" name="do" value="delete">
    <p>Kontodaten, Profilbild und private Nachrichten werden endgültig gelöscht. Öffentliche Beiträge bleiben anonymisiert erhalten; die Spielwelt bleibt bestehen.</p>
    <label class="field">Zur Bestätigung Benutzername eingeben<input type="text" name="bestaetigung" required maxlength="32" autocomplete="off"></label>
    <button class="btn btn-danger" type="submit">Spielerkonto endgültig löschen</button>
  </form>
  <?php endif; ?>
</section>
