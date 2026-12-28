<div class="page-head"><div><?= crumbs($crumbs) ?><h1><?= e($heading) ?></h1></div></div>
<?= error_list($errors) ?>
<section class="card">
  <form class="card-pad form" method="post" action="<?= e($action) ?>">
    <?= csrf_field() ?>
    <?php if ($withTitle): ?>
      <label class="field">Titel<input type="text" name="title" value="<?= e($titleValue) ?>" maxlength="160" required autofocus></label>
    <?php endif; ?>
    <div class="field"><span>Nachricht</span><?= editor('body', $body, 12, !$withTitle) ?></div>
    <p class="muted small">BBCode: [b]fett[/b], [i]kursiv[/i], [quote]Zitat[/quote], [code]Code[/code], [url]https://…[/url], [img]https://…[/img]</p>
    <div class="form-actions"><a class="btn" href="javascript:history.back()">Abbrechen</a><button class="btn btn-primary" type="submit"><?= e($submit) ?></button></div>
  </form>
</section>
