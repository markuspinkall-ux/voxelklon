<div class="page-head"><div><?= crumbs([['title' => 'Mein Konto']]) ?><h1>Mein Konto</h1></div></div>
<?= error_list($errors) ?>
<section class="card narrow-wide avatar-card">
  <form class="card-pad form avatar-form" method="post" action="<?= url('avatarupload') ?>" enctype="multipart/form-data">
    <?= csrf_field() ?>
    <?= avatar($u['username'], 'xl', (int)$u['id']) ?>
    <div class="avatar-felder">
      <strong>Profilbild</strong>
      <small class="muted">JPG, PNG, GIF oder WebP bis 6 MB. Es wird quadratisch zugeschnitten und neben deinen Beiträgen angezeigt.</small>
      <div class="form-actions">
        <label class="btn btn-primary avatar-waehlen">Bild auswählen …
          <input type="file" name="avatar" accept="image/jpeg,image/png,image/gif,image/webp" data-avatar-input hidden>
        </label>
        <?php if (avatar_stand((int)$u['id'])): ?><button class="btn" type="submit" name="entfernen" value="1" formnovalidate>Entfernen</button><?php endif; ?>
      </div>
    </div>
  </form>
</section>
<section class="card narrow-wide">
  <form class="card-pad form" method="post" action="<?= url('settings') ?>">
    <?= csrf_field() ?>
    <label class="field">E-Mail-Adresse<input type="email" name="email" value="<?= e($u['email']) ?>" required></label>
    <label class="field">Benutzertitel
      <input type="text" name="custom_title" value="<?= e($u['custom_title']) ?>" maxlength="60" <?= $canTitle ? '' : 'disabled' ?> placeholder="<?= e(user_title($u)) ?>">
      <small class="muted"><?= $canTitle ? 'Leer lassen, um deinen Rang anzuzeigen.' : 'Ein eigener Titel ist ab ' . fmt_num(setting('custom_title_min_posts', '250')) . ' Beiträgen möglich.' ?></small>
    </label>
    <fieldset class="fieldset">
      <legend>Passwort ändern</legend>
      <div class="field-row">
        <label class="field">Aktuelles Passwort<input type="password" name="current_password" autocomplete="current-password"></label>
        <label class="field">Neues Passwort<input type="password" name="new_password" minlength="8" autocomplete="new-password"></label>
      </div>
    </fieldset>
    <div class="form-actions"><button class="btn btn-primary" type="submit">Speichern</button></div>
  </form>
</section>

<?php if (early_oauth_enabled()): early_tables(); $linked = q('SELECT 1 FROM patreon_links WHERE user_id = ?', [$u['id']])->fetchColumn(); ?>
<section class="card narrow-wide"><div class="card-pad form">
  <h2>Patreon-Vorabzugang</h2>
  <p>Mit einer aktiven bezahlten Mitgliedschaft erhältst du neue Updates zwei Stunden früher.</p>
  <form method="post" action="<?= e(url('patreon')) ?>"><?= csrf_field() ?>
    <button class="btn btn-primary" type="submit"><?= $linked ? 'Patreon erneut verbinden' : 'Patreon-Konto verbinden' ?></button>
    <?php if ($linked): ?><button class="btn" type="submit" name="disconnect" value="1">Verknüpfung entfernen</button><?php endif; ?>
  </form>
</div></section>
<?php endif; ?>
