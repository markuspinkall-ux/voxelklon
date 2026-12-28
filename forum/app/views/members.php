<div class="page-head">
  <div><?= crumbs([['title' => 'Mitgliederliste']]) ?><h1>Mitgliederliste</h1></div>
  <div class="seg">
    <a href="<?= url('members') ?>"<?= input('sort') !== 'posts' ? ' aria-current="true"' : '' ?>>A–Z</a>
    <a href="<?= url('members', ['sort' => 'posts']) ?>"<?= input('sort') === 'posts' ? ' aria-current="true"' : '' ?>>Meiste Beiträge</a>
  </div>
</div>
<section class="card">
  <div class="table-scroll">
    <table class="forum-table">
      <thead><tr><th>Mitglied</th><th>Rang</th><th class="num">Beiträge</th><th>Dabei seit</th></tr></thead>
      <tbody>
      <?php foreach ($users as $m): ?>
        <tr>
          <td><div class="lastpost"><?= avatar($m['username'], 'sm', (int)$m['id']) ?><?= user_link((int)$m['id'], $m['username'], $m['name_color']) ?></div></td>
          <td><?= rank_badge($m) ?></td>
          <td class="num"><?= fmt_num($m['post_count']) ?></td>
          <td class="muted"><?= date('d.m.Y', strtotime($m['created_at'])) ?></td>
        </tr>
      <?php endforeach; ?>
      </tbody>
    </table>
  </div>
</section>
<?= pager($pg, fn($i) => url('members', ['page' => $i, 'sort' => input('sort')])) ?>
