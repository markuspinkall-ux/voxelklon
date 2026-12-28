<?php
$current = input('s', 'dashboard');
$alias = ['user' => 'users', 'forum' => 'structure', 'category' => 'structure'];
$current = $alias[$current] ?? $current;
?>
<!doctype html>
<html lang="de" data-theme="light">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?= e($title) ?> – Admin-Kontrollzentrum</title>
<link rel="stylesheet" href="assets/css/fonts.css?v=<?= APP_VERSION ?>">
<link rel="stylesheet" href="assets/css/style.css?v=<?= APP_VERSION ?>">
<link rel="stylesheet" href="assets/css/schiff.css?v=<?= APP_VERSION ?>">
<script src="assets/js/app.js?v=<?= APP_VERSION ?>" defer></script>
</head>
<body class="acp">
<header class="topbar">
  <div class="topbar-inner acp-top">
    <a class="brand" href="<?= url('acp') ?>"><span class="brand-mark" aria-hidden="true"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 5h16v11H8l-4 4z"/></svg></span><?= e(setting('board_name', 'Hijacked Ship')) ?> <span class="brand-sub">Admin-Kontrollzentrum</span></a>
    <div class="topbar-actions">
      <a class="btn btn-ghost-light" href="<?= url() ?>">Zum Forum</a>
    </div>
  </div>
</header>
<div class="acp-shell">
  <nav class="acp-nav" aria-label="ACP-Navigation">
    <?php foreach (ACP_NAV as $group => $items): ?>
      <div class="acp-nav-group">
        <div class="acp-nav-title"><?= e($group) ?></div>
        <?php foreach ($items as $key => $label): ?>
          <a href="<?= acp_url($key) ?>"<?= $current === $key ? ' aria-current="page"' : '' ?>><?= e($label) ?><?php if ($key === 'pending' && $pendingCount): ?><span class="count"><?= (int)$pendingCount ?></span><?php endif; ?></a>
        <?php endforeach; ?>
      </div>
    <?php endforeach; ?>
  </nav>
  <main class="acp-main" id="main">
    <?php foreach (take_flashes() as $f): ?><div class="alert alert-<?= e($f['type']) ?>" role="status"><?= e($f['msg']) ?></div><?php endforeach; ?>
    <?= $content ?>
  </main>
</div>
</body>
</html>
