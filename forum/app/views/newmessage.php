<div class="page-head"><div><?= crumbs([['title' => 'Nachrichten', 'url' => url('messages')], ['title' => 'Neue Nachricht']]) ?><h1>Neue Nachricht</h1></div></div>
<?= error_list($errors) ?>
<form class="card card-pad form narrow-wide" method="post" action="<?= url('newmessage') ?>">
  <?= csrf_field() ?>
  <label class="field"><span>An</span>
    <input type="text" name="to" value="<?= e($to) ?>" required maxlength="40" list="pn-namen" autocomplete="off" placeholder="Benutzername"<?= $to === '' ? ' autofocus' : '' ?>>
  </label>
  <datalist id="pn-namen">
    <?php foreach (q('SELECT username FROM users WHERE status = "active" AND id <> ? ORDER BY last_active_at DESC LIMIT 200', [current_user()['id']])->fetchAll() as $n): ?><option value="<?= e($n['username']) ?>"><?php endforeach; ?>
  </datalist>
  <div class="field"><span>Nachricht</span><?= editor('body', $text, 6, $to !== '') ?></div>
  <div class="form-actions"><button class="btn btn-download" type="submit">Senden</button><a class="btn" href="<?= url('messages') ?>">Abbrechen</a></div>
</form>
