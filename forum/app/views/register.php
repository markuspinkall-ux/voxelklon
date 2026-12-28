<section class="card narrow">
  <div class="card-band"><h1 class="band-title">Registrieren</h1><span class="band-sub">Kostenlos und in einer Minute erledigt</span></div>
  <form class="card-pad form" method="post" action="<?= url('register') ?>">
    <?= error_list($errors) ?>
    <?= csrf_field() ?>
    <label class="field">Benutzername<input type="text" name="username" value="<?= e($f['username']) ?>" minlength="<?= (int)$min ?>" maxlength="<?= (int)$max ?>" autocomplete="username" required autofocus><small class="muted"><?= (int)$min ?> bis <?= (int)$max ?> Zeichen, sichtbar für alle</small></label>
    <label class="field">E-Mail-Adresse<input type="email" name="email" value="<?= e($f['email']) ?>" autocomplete="email" required><small class="muted">Wird nicht öffentlich angezeigt</small></label>
    <div class="field-row">
      <label class="field">Passwort<input type="password" name="password" minlength="8" autocomplete="new-password" required></label>
      <label class="field">Passwort wiederholen<input type="password" name="password2" minlength="8" autocomplete="new-password" required></label>
    </div>
    <label class="field">Sicherheitsfrage: <?= e($question) ?><input type="text" name="human" inputmode="numeric" autocomplete="off" required></label>
    <label class="check"><input type="checkbox" name="terms" value="1" required> Ich akzeptiere die Nutzungsbedingungen und die Datenschutzerklärung.</label>
    <div class="form-actions"><button class="btn btn-primary btn-block" type="submit">Konto erstellen</button></div>
    <p class="muted center">Schon registriert? <a href="<?= url('login') ?>">Anmelden</a></p>
  </form>
</section>
