<div class="page-head">
  <div><?= crumbs([['title' => 'Nachrichten', 'url' => url('messages')], ['title' => $other['username'] ?? '?']]) ?>
    <h1 class="pn-head"><?= avatar($other['username'] ?? '?', 'sm', (int)($other['id'] ?? 0)) ?><a href="<?= url('profile', ['id' => $other['id'] ?? 0]) ?>"><?= e($other['username'] ?? '?') ?></a></h1></div>
  <form method="post" onsubmit="return confirm('Unterhaltung bei dir löschen? Dein Gegenüber behält sie.')">
    <?= csrf_field() ?><button class="btn" type="submit" name="loeschen" value="1">Unterhaltung löschen</button>
  </form>
</div>
<section class="pn-chat">
  <?php foreach ($msgs as $i => $m): $mine = (int)$m['sender_id'] === (int)$me['id']; ?>
    <article class="pn-msg<?= $mine ? ' is-mine' : '' ?>"<?= $i === count($msgs) - 1 ? ' id="neu"' : '' ?>>
      <?php if (!$mine): ?><?= avatar($m['username'], 'sm', (int)$m['sender_id']) ?><?php endif; ?>
      <div class="pn-bubble">
        <div class="post-body"><?= bbcode($m['body']) ?></div>
        <div class="pn-time"><?= $mine ? 'Du' : e($m['username']) ?> · <?= fmt_date($m['created_at']) ?></div>
      </div>
    </article>
  <?php endforeach; ?>
  <?php if (!$msgs): ?><div class="card empty">Hier steht noch nichts – schreib die erste Nachricht.</div><?php endif; ?>
</section>
<?php if ($other && $other['status'] === 'active' && can_post()): ?>
  <?= error_list($errors) ?>
  <form class="card card-pad form" method="post" action="<?= url('message', ['id' => $conv['id']]) ?>">
    <?= csrf_field() ?>
    <label class="sr-only" for="body">Antwort</label>
    <?= editor('body', $text, 4) ?>
    <div class="form-actions"><button class="btn btn-download" type="submit">Senden</button></div>
  </form>
<?php else: ?>
  <div class="card empty">Auf diese Unterhaltung kannst du nicht mehr antworten.</div>
<?php endif; ?>
