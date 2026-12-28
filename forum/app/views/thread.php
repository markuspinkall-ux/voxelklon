<?php
$fid = (int)$forum['id'];
$me = current_user();
$canPin = can_moderate($fid, 'close_pin');
$canMove = can_moderate($fid, 'move_threads');
$canDelete = can_moderate($fid, 'delete_posts');
$canEditAny = can_moderate($fid, 'edit_posts');
$canApprove = can_moderate($fid, 'approve_posts');
$canIps = can_moderate($fid, 'view_ips');
$canReply = can_post() && (!$thread['is_closed'] || $canPin);
$pageUrl = fn($i) => url('thread', ['id' => $thread['id'], 'page' => $i]);
?>
<div class="page-head">
  <div>
    <?= crumbs($crumbs) ?>
    <h1><?= e($thread['title']) ?></h1>
    <div class="meta-row">
      <?php if ($thread['is_pinned']): ?><span class="pill">Angepinnt</span><?php endif; ?>
      <?php if ($thread['is_closed']): ?><span class="pill pill-muted">Geschlossen</span><?php endif; ?>
      <?php if ($state !== ''): ?><span class="pill pill-stand is-<?= e($state) ?>"><?= e(THREAD_STATES[$state]) ?></span><?php endif; ?>
      <span class="muted small"><?= fmt_num($thread['reply_count']) ?> Antworten · <?= fmt_num($thread['view_count']) ?> Aufrufe</span>
    </div>
  </div>
</div>

<div class="toolbar">
  <div class="toolbar-left">
    <?php if ($canReply): ?><a class="btn btn-primary" href="#reply">Antworten</a><?php elseif (!$me): ?><a class="btn" href="<?= url('login') ?>">Anmelden, um zu antworten</a><?php endif; ?>
    <?php if ($canPin || $canMove || $canDelete): ?>
      <details class="dropdown">
        <summary class="btn">Moderation</summary>
        <div class="dropdown-panel">
          <?php if ($canPin): ?>
            <form method="post" action="<?= url('modthread') ?>"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$thread['id'] ?>">
              <button name="do" value="<?= $thread['is_pinned'] ? 'unpin' : 'pin' ?>"><?= $thread['is_pinned'] ? 'Nicht mehr anpinnen' : 'Anpinnen' ?></button>
              <button name="do" value="<?= $thread['is_closed'] ? 'open' : 'close' ?>"><?= $thread['is_closed'] ? 'Thema öffnen' : 'Thema schließen' ?></button>
            </form>
          <?php endif; ?>
          <?php if ($canPin): ?>
            <form method="post" action="<?= url('modthread') ?>" class="move-form"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$thread['id'] ?>"><input type="hidden" name="do" value="state">
              <label for="state">Bearbeitungsstand</label>
              <select id="state" name="state"><option value="">Keiner</option><?php foreach (THREAD_STATES as $k => $label): ?><option value="<?= e($k) ?>"<?= $k === $state ? ' selected' : '' ?>><?= e($label) ?></option><?php endforeach; ?></select>
              <button type="submit">Speichern</button>
            </form>
          <?php endif; ?>
          <?php if ($canMove && $allForums): ?>
            <form method="post" action="<?= url('modthread') ?>" class="move-form"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$thread['id'] ?>"><input type="hidden" name="do" value="move">
              <label for="move-target">Verschieben nach</label>
              <select id="move-target" name="target"><?php foreach ($allForums as $af): ?><option value="<?= (int)$af['id'] ?>"<?= (int)$af['id'] === $fid ? ' selected' : '' ?>><?= $af['parent_id'] ? '↳ ' : '' ?><?= e($af['title']) ?></option><?php endforeach; ?></select>
              <button type="submit">Verschieben</button>
            </form>
          <?php endif; ?>
          <?php if ($canDelete): ?>
            <form method="post" action="<?= url('modthread') ?>" data-confirm="Thema mit allen Beiträgen wirklich löschen?"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$thread['id'] ?>">
              <button name="do" value="delete" class="danger">Thema löschen</button>
            </form>
          <?php endif; ?>
        </div>
      </details>
    <?php endif; ?>
  </div>
  <?= pager($pg, $pageUrl) ?>
</div>

<div class="posts">
<?php foreach ($posts as $i => $p): $no = $pg['offset'] + $i + 1; $own = $me && (int)$me['id'] === (int)$p['user_id']; ?>
  <article class="card post<?= !$p['is_approved'] ? ' is-unapproved' : '' ?>" id="post-<?= (int)$p['id'] ?>">
    <header class="post-head">
      <span><?= fmt_date($p['created_at']) ?><?= $p['edited_at'] ? ' · bearbeitet ' . fmt_date($p['edited_at']) : '' ?></span>
      <span class="post-head-right">
        <?php if (!$p['is_approved']): ?><span class="pill pill-warn">Wartet auf Freigabe</span><?php endif; ?>
        <?php if ($canIps && $p['ip']): ?><span class="muted small">IP <?= e($p['ip']) ?></span><?php endif; ?>
        <a href="#post-<?= (int)$p['id'] ?>">#<?= $no ?></a>
      </span>
    </header>
    <div class="post-body">
      <aside class="postbit">
        <?= avatar($p['username'], 'lg', (int)$p['user_id']) ?>
        <?= user_link((int)$p['user_id'], $p['username'], $p['name_color']) ?>
        <?= rank_badge($p) ?>
        <dl class="postbit-stats">
          <div><dt>Beiträge</dt><dd><?= fmt_num($p['post_count']) ?></dd></div>
          <div><dt>Dabei seit</dt><dd><?= date('m/Y', strtotime($p['user_since'])) ?></dd></div>
        </dl>
      </aside>
      <div class="post-content">
        <div class="bb"><?= bbcode($p['body']) ?></div>
        <?php if (isset($images[$p['id']])): $src = url('postimage', ['id' => $p['id']]); ?><a class="spielbild" href="<?= e($src) ?>"><img src="<?= e($src) ?>" alt="Bild aus dem Spiel" loading="lazy"></a><?php endif; ?>
      </div>
    </div>
    <footer class="post-foot">
      <?php if ($canApprove && !$p['is_approved']): ?>
        <form method="post" action="<?= url('approvepost') ?>"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$p['id'] ?>"><button class="btn btn-sm">Freischalten</button></form>
      <?php endif; ?>
      <?php if ($canReply): ?><a class="btn btn-sm" href="<?= e(url('thread', ['id' => $thread['id'], 'page' => $pg['page'], 'quote' => $p['id']])) ?>#reply">Zitieren</a><?php endif; ?>
      <?php if (($own && !$thread['is_closed']) || $canEditAny): ?><a class="btn btn-sm" href="<?= url('editpost', ['id' => $p['id']]) ?>">Bearbeiten</a><?php endif; ?>
      <?php if ($canDelete): ?>
        <form method="post" action="<?= url('deletepost') ?>" data-confirm="<?= $no === 1 ? 'Das ist der erste Beitrag. Damit wird das ganze Thema gelöscht. Fortfahren?' : 'Beitrag wirklich löschen?' ?>"><?= csrf_field() ?><input type="hidden" name="id" value="<?= (int)$p['id'] ?>"><button class="btn btn-sm btn-danger">Löschen</button></form>
      <?php endif; ?>
    </footer>
  </article>
<?php endforeach; ?>
</div>

<div class="toolbar"><span></span><?= pager($pg, $pageUrl) ?></div>

<?php if ($canReply): ?>
  <section class="card" id="reply">
    <div class="card-band"><h2>Schnellantwort</h2><?php if ($thread['is_closed']): ?><span class="band-sub">Thema ist geschlossen (Team-Antwort)</span><?php endif; ?></div>
    <form class="card-pad" method="post" action="<?= url('reply') ?>">
      <?= csrf_field() ?>
      <input type="hidden" name="thread" value="<?= (int)$thread['id'] ?>">
      <?= editor('body', $quote, 6, $quote !== '') ?>
      <div class="form-actions"><button class="btn btn-primary" type="submit">Antwort senden</button></div>
    </form>
  </section>
<?php elseif ($thread['is_closed']): ?>
  <div class="card empty">Dieses Thema ist geschlossen. Neue Antworten sind nicht möglich.</div>
<?php endif; ?>
