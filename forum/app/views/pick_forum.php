<div class="page-head"><div><?= crumbs([['title' => 'Neues Thema']]) ?><h1>Neues Thema</h1><p class="muted">In welchem Bereich möchtest du schreiben?</p></div></div>
<div class="fcards">
  <?php foreach ($ziele as $f): ?>
    <a class="fcard" href="<?= url('newthread', ['forum' => $f['id']]) ?>">
      <span class="muted small"><?= e($f['cat']) ?></span>
      <strong><?= e($f['title']) ?></strong>
      <?php if ($f['description'] !== ''): ?><span class="fcard-desc"><?= e($f['description']) ?></span><?php endif; ?>
    </a>
  <?php endforeach; ?>
  <?php if (!$ziele): ?><div class="card empty">Gerade gibt es kein Forum, in dem du ein Thema erstellen kannst.</div><?php endif; ?>
</div>
