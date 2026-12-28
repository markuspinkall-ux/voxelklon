<div class="page-head"><div><p class="muted small"><a href="<?= acp_url('structure') ?>">Kategorien &amp; Foren</a></p><h1><?= e($title) ?></h1></div></div>
<?= error_list($errors) ?>
<section class="card narrow-wide">
  <form class="card-pad form" method="post" action="<?= acp_url('forum', ['id' => $forum['id']]) ?>">
    <?= csrf_field() ?>
    <label class="field">Name<input type="text" name="title" value="<?= e($forum['title']) ?>" maxlength="120" required autofocus></label>
    <label class="field">Beschreibung<textarea name="description" rows="2" maxlength="255"><?= e($forum['description']) ?></textarea></label>
    <div class="field-row">
      <label class="field">Kategorie
        <select name="category_id"><?php foreach ($cats as $c): ?><option value="<?= (int)$c['id'] ?>"<?= (int)$c['id'] === (int)$forum['category_id'] ? ' selected' : '' ?>><?= e($c['title']) ?></option><?php endforeach; ?></select>
      </label>
      <label class="field">Übergeordnetes Forum
        <select name="parent_id"><option value="0">– keins (Hauptforum) –</option><?php foreach ($parents as $p): ?><option value="<?= (int)$p['id'] ?>"<?= (int)$p['id'] === (int)$forum['parent_id'] ? ' selected' : '' ?>><?= e($p['title']) ?></option><?php endforeach; ?></select>
        <small class="muted">Bei einem Unterforum gilt die Kategorie des übergeordneten Forums.</small>
      </label>
    </div>
    <div class="field-row">
      <label class="field">Sichtbar für
        <select name="visibility"><?php foreach (['all' => 'Alle (auch Gäste)', 'members' => 'Nur Mitglieder', 'staff' => 'Nur Team'] as $k => $l): ?><option value="<?= $k ?>"<?= $forum['visibility'] === $k ? ' selected' : '' ?>><?= $l ?></option><?php endforeach; ?></select>
      </label>
      <label class="field field-sm">Position<input type="number" name="sort_order" value="<?= (int)$forum['sort_order'] ?>"></label>
    </div>
    <label class="check"><input type="checkbox" name="allow_threads" value="1"<?= $forum['allow_threads'] ? ' checked' : '' ?>> Mitglieder dürfen neue Themen erstellen</label>
    <label class="check"><input type="checkbox" name="moderate_posts" value="1"<?= $forum['moderate_posts'] ? ' checked' : '' ?>> Neue Beiträge erst nach Freigabe durch das Team anzeigen</label>
    <div class="form-actions"><a class="btn" href="<?= acp_url('structure') ?>">Abbrechen</a><button class="btn btn-primary" type="submit">Speichern</button></div>
  </form>
</section>
