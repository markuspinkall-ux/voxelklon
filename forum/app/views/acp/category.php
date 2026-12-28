<div class="page-head"><div><p class="muted small"><a href="<?= acp_url('structure') ?>">Kategorien &amp; Foren</a></p><h1><?= e($title) ?></h1></div></div>
<?= error_list($errors) ?>
<section class="card narrow-wide">
  <form class="card-pad form" method="post" action="<?= acp_url('category', ['id' => $cat['id']]) ?>">
    <?= csrf_field() ?>
    <label class="field">Name<input type="text" name="title" value="<?= e($cat['title']) ?>" maxlength="120" required autofocus></label>
    <label class="field">Beschreibung<input type="text" name="description" value="<?= e($cat['description']) ?>" maxlength="255"></label>
    <label class="field field-sm">Position<input type="number" name="sort_order" value="<?= (int)$cat['sort_order'] ?>"></label>
    <div class="form-actions"><a class="btn" href="<?= acp_url('structure') ?>">Abbrechen</a><button class="btn btn-primary" type="submit">Speichern</button></div>
  </form>
  <?php if ($cat['id']): ?>
    <form class="card-pad danger-zone" method="post" action="<?= acp_url('structure') ?>" data-confirm="Kategorie mit ALLEN Foren, Themen und Beiträgen löschen?"><?= csrf_field() ?><input type="hidden" name="do" value="delete_category"><input type="hidden" name="id" value="<?= (int)$cat['id'] ?>"><button class="btn btn-danger" type="submit">Kategorie löschen</button></form>
  <?php endif; ?>
</section>
