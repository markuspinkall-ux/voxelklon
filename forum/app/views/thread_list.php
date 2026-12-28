<div class="page-head">
  <div><?= crumbs([['title' => $heading]]) ?><h1><?= e($heading) ?></h1><?php if ($sub !== ''): ?><p class="muted lead"><?= e($sub) ?></p><?php endif; ?></div>
  <?php if (!empty($showSearch)): ?>
    <form class="search-pill" method="get" action="index.php" role="search">
      <input type="hidden" name="p" value="search">
      <label class="sr-only" for="s-q">Suchbegriff</label>
      <input id="s-q" type="search" name="q" value="<?= e($searchTerm ?? '') ?>" placeholder="Mindestens 3 Zeichen …" minlength="3" autofocus>
      <button class="btn btn-primary btn-sm" type="submit">Suchen</button>
    </form>
  <?php endif; ?>
</div>
<section class="card">
  <div class="table-scroll">
    <table class="forum-table">
      <thead><tr><th>Thema</th><th>Forum</th><th class="num">Antworten</th><th class="col-last">Letzter Beitrag</th></tr></thead>
      <tbody>
      <?php if (!$threads): ?><tr><td colspan="4" class="muted"><?= !empty($showSearch) && ($searchTerm ?? '') === '' ? 'Gib einen Suchbegriff ein.' : 'Keine Themen gefunden.' ?></td></tr><?php endif; ?>
      <?php foreach ($threads as $t): ?>
        <tr>
          <td><a class="forum-title" href="<?= url('thread', ['id' => $t['id']]) ?>"><?= e($t['title']) ?></a><div class="muted small">von <?= user_link((int)$t['user_id'], $t['username']) ?></div></td>
          <td><a href="<?= url('forum', ['id' => $t['forum_id']]) ?>"><?= e($t['forum_title']) ?></a></td>
          <td class="num"><?= fmt_num($t['reply_count']) ?></td>
          <td class="col-last"><a class="small" href="<?= url('thread', ['id' => $t['id'], 'page' => 'last']) ?>"><?= fmt_date($t['last_post_at']) ?></a><div class="muted small">von <?= user_link((int)$t['last_post_user_id'], $t['last_username']) ?></div></td>
        </tr>
      <?php endforeach; ?>
      </tbody>
    </table>
  </div>
</section>
