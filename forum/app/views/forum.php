<div class="page-head">
  <div>
    <?= crumbs(array_slice($crumbs, 0, -1)) ?>
    <h1><?= e($forum['title']) ?></h1>
    <?php if ($forum['description'] !== ''): ?><p class="muted lead"><?= e($forum['description']) ?></p><?php endif; ?>
    <?php if ($mods): ?><p class="muted small">Moderation: <?= implode(', ', array_map(fn($m) => user_link((int)$m['id'], $m['username']), $mods)) ?></p><?php endif; ?>
  </div>
  <?php if (can_post() && ($forum['allow_threads'] || can_moderate((int)$forum['id'], 'close_pin'))): ?>
    <a class="btn btn-primary" href="<?= url('newthread', ['forum' => $forum['id']]) ?>">+ Neues Thema</a>
  <?php elseif (!current_user() && $forum['allow_threads']): ?>
    <a class="btn" href="<?= url('login') ?>">Anmelden, um zu schreiben</a>
  <?php endif; ?>
</div>

<?php if ($subforums): ?>
  <section class="card category">
    <div class="card-band"><h2>Unterforen</h2></div>
    <div class="table-scroll">
      <table class="forum-table">
        <thead><tr><th class="col-icon"><span class="sr-only">Status</span></th><th>Forum</th><th class="num">Themen</th><th class="num">Beiträge</th><th class="col-last">Letzter Beitrag</th></tr></thead>
        <tbody>
        <?php foreach ($subforums as $f): ?>
          <tr>
            <td class="col-icon"><?= forum_icon(!$f['allow_threads'] ? 'closed' : (forum_is_new($f) ? 'new' : 'old')) ?></td>
            <td><a class="forum-title" href="<?= url('forum', ['id' => $f['id']]) ?>"><?= e($f['title']) ?></a><div class="muted desc"><?= e($f['description']) ?></div></td>
            <td class="num"><?= fmt_num($f['thread_count']) ?></td>
            <td class="num"><?= fmt_num($f['post_count']) ?></td>
            <td class="col-last">
              <?php if ($f['last_at']): ?>
                <a class="lastpost-title" href="<?= url('thread', ['id' => $f['last_thread_id'], 'page' => 'last']) ?>"><?= e(mb_strimwidth($f['last_thread_title'], 0, 42, '…')) ?></a>
                <div class="muted small">von <?= user_link((int)$f['last_user_id'], $f['last_user']) ?> · <?= fmt_date($f['last_at']) ?></div>
              <?php else: ?><span class="muted small">Noch keine Beiträge</span><?php endif; ?>
            </td>
          </tr>
        <?php endforeach; ?>
        </tbody>
      </table>
    </div>
  </section>
<?php endif; ?>

<section class="card category">
  <div class="card-band"><h2>Themen</h2></div>
  <div class="table-scroll">
    <table class="forum-table">
      <thead><tr><th class="col-icon"><span class="sr-only">Status</span></th><th>Thema</th><th class="num">Antworten</th><th class="num">Aufrufe</th><th class="col-last">Letzter Beitrag</th></tr></thead>
      <tbody>
      <?php if (!$threads): ?>
        <tr><td></td><td colspan="4" class="muted">Hier gibt es noch keine Themen. Starte das erste!</td></tr>
      <?php endif; ?>
      <?php foreach ($threads as $t): ?>
        <tr<?= $t['is_pinned'] ? ' class="is-pinned"' : '' ?>>
          <td class="col-icon"><?= forum_icon($t['is_closed'] ? 'closed' : (current_user() && isset($_SESSION['last_visit']) && strtotime($t['last_post_at']) > strtotime($_SESSION['last_visit']) ? 'new' : 'old')) ?></td>
          <td>
            <?php if ($t['is_pinned']): ?><span class="pill">Angepinnt</span><?php endif; ?>
            <?php if ($t['is_closed']): ?><span class="pill pill-muted">Geschlossen</span><?php endif; ?>
            <?php if (isset($states[$t['id']])): ?><span class="pill pill-stand is-<?= e($states[$t['id']]) ?>"><?= e(THREAD_STATES[$states[$t['id']]]) ?></span><?php endif; ?>
            <a class="forum-title" href="<?= url('thread', ['id' => $t['id']]) ?>"><?= e($t['title']) ?></a>
            <div class="muted small">von <?= user_link((int)$t['user_id'], $t['username']) ?> · <?= fmt_date($t['created_at']) ?></div>
          </td>
          <td class="num"><?= fmt_num($t['reply_count']) ?></td>
          <td class="num"><?= fmt_num($t['view_count']) ?></td>
          <td class="col-last">
            <a class="small" href="<?= url('thread', ['id' => $t['id'], 'page' => 'last']) ?>"><?= fmt_date($t['last_post_at']) ?></a>
            <div class="muted small">von <?= user_link((int)$t['last_post_user_id'], $t['last_username']) ?></div>
          </td>
        </tr>
      <?php endforeach; ?>
      </tbody>
    </table>
  </div>
</section>
<?= pager($pg, fn($i) => url('forum', ['id' => $forum['id'], 'page' => $i])) ?>
