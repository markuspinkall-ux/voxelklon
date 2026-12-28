<section class="card narrow">
  <div class="card-band"><h1 class="band-title">Anmelden</h1></div>
  <form class="card-pad form" method="post" action="<?= url('login') ?>">
    <?= error_list($errors) ?>
    <?= csrf_field() ?>
    <input type="hidden" name="back" value="<?= e($back) ?>">
    <label class="field">Benutzername oder E-Mail<input type="text" name="username" value="<?= e($username) ?>" autocomplete="username" required autofocus></label>
    <label class="field">Passwort<input type="password" name="password" autocomplete="current-password" required></label>
    <div class="form-actions"><button class="btn btn-primary btn-block" type="submit">Anmelden</button></div>
    <?php if (setting('allow_registration') === '1'): ?><p class="muted center">Noch kein Konto? <a href="<?= url('register') ?>">Jetzt registrieren</a></p><?php endif; ?>
  </form>
</section>
