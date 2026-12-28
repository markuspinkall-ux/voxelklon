<?php
/** @var string $content */
$u = current_user();
$board = setting('board_name', 'Hijacked Ship');
$page = $_GET['p'] ?? 'home';
?>
<!doctype html>
<html lang="de" data-theme="light">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?= e(($title ?? '') !== '' ? $title . ' – ' . $board : $board) ?></title>
<link rel="stylesheet" href="assets/css/fonts.css?v=<?= APP_VERSION ?>">
<link rel="stylesheet" href="assets/css/style.css?v=<?= APP_VERSION ?>">
<link rel="stylesheet" href="assets/css/schiff.css?v=<?= APP_VERSION ?>">
<script src="assets/js/app.js?v=<?= APP_VERSION ?>" defer></script>
</head>
<body>
<div class="framed-note" hidden>Das Forum ist hier in eine andere Seite eingebettet – so kann sich der Browser keine Anmeldung merken.
  <a href="<?= e((($_SERVER['HTTPS'] ?? '') === 'on' ? 'https' : 'http') . '://' . ($_SERVER['HTTP_HOST'] ?? '') . ($_SERVER['REQUEST_URI'] ?? '')) ?>" target="_top">Forum direkt öffnen</a></div>
<script>
/* In einer fremden Seite eingebettet (z. B. Domain-Weiterleitung mit „Maskierung“/Frame)? Dann gelten
   Cookies als Drittanbieter-Cookies und keine Anmeldung hält. Hinweis zeigen und – wo der Browser es
   erlaubt – das Forum gleich direkt öffnen. */
if (window.top !== window.self) {
  document.currentScript.previousElementSibling.hidden = false;
  try { window.top.location.href = window.location.href; } catch (e) { /* Browser verbietet es – Hinweis bleibt */ }
}
</script>
<a class="skip" href="#main">Zum Inhalt springen</a>
<?php
  // Impressum und Datenschutz stehen auf der Webseite, unter der das Forum liegt
  $site = website_link();
  $siteBase = $site !== null ? rtrim($site, '/') . '/' : null;
  $brand = setting('brand_name', 'Hijacked Ship') ?: $board;
  $sub = ['home' => 'Übersicht', 'newposts' => 'Neue Beiträge', 'members' => 'Mitglieder', 'search' => 'Suche'];
  if ($u) { $sub['messages'] = 'Nachrichten'; }
?>
<header class="sitebar">
  <div class="wrap sitebar-inner">
    <a class="site-brand" href="<?= url() ?>">
      <img src="assets/img/symbol.png" width="32" height="32" alt="">
      <span><?= e($brand) ?></span>
    </a>
    <nav class="site-nav" aria-label="Hauptnavigation">
      <a href="<?= url() ?>" aria-current="page">Forum</a>
    </nav>
    <div class="site-actions">
      <?php if ($u): ?>
        <?php if ($u['is_admin']): ?><a class="btn btn-ghost-light" href="<?= url('acp') ?>">ACP</a><?php endif; ?>
        <?php $pnNeu = pn_ungelesen((int)$u['id']); ?>
        <a class="pn-bell" href="<?= url('messages') ?>" aria-label="Nachrichten<?= $pnNeu ? ' – ' . $pnNeu . ' ungelesen' : '' ?>"<?= in_array($page, ['messages', 'message', 'newmessage'], true) ? ' aria-current="page"' : '' ?>>
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="3"/><path d="m4 7 8 6 8-6"/></svg>
          <?php if ($pnNeu): ?><span class="pn-count"><?= $pnNeu > 99 ? '99+' : $pnNeu ?></span><?php endif; ?>
        </a>
        <details class="usermenu">
          <summary><?= avatar($u['username'], 'sm', (int)$u['id']) ?><span class="usermenu-name"><?= e($u['username']) ?></span></summary>
          <div class="usermenu-panel">
            <a href="<?= url('profile', ['id' => $u['id']]) ?>">Mein Profil</a>
            <a href="<?= url('messages') ?>">Nachrichten</a>
            <a href="<?= url('settings') ?>">Mein Konto</a>
            <form method="post" action="<?= url('logout') ?>"><?= csrf_field() ?><button type="submit">Abmelden</button></form>
          </div>
        </details>
      <?php else: ?>
        <a class="btn btn-ghost-light" href="<?= url('login') ?>">Anmelden</a>
      <?php endif; ?>
      <a class="btn btn-download" href="https://github.com/markuspinkall-ux/voxelklon/releases">
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 4v11m0 0-4.5-4.5M12 15l4.5-4.5M5 20h14"/></svg>Spiel laden</a>
      <?php if (!$u): ?>
        <a class="btn btn-primary" href="<?= url('register') ?>">Registrieren</a>
      <?php endif; ?>
    </div>
  </div>
  <?php if ($page !== 'home'): ?>
  <div class="subbar">
    <nav class="wrap subbar-inner" aria-label="Forum">
      <span class="subbar-title">Forum</span>
      <?php foreach ($sub as $p => $label): ?>
        <a href="<?= url($p) ?>"<?= $page === $p ? ' aria-current="page"' : '' ?>><?= e($label) ?></a>
      <?php endforeach; ?>
    </nav>
  </div>
  <?php endif; ?>
</header>

<main id="main" class="wrap main">
  <?php foreach (take_flashes() as $f): ?>
    <div class="alert alert-<?= e($f['type']) ?>" role="status"><?= e($f['msg']) ?></div>
  <?php endforeach; ?>
  <?= $content ?>
</main>

<footer class="sitefoot">
  <div class="wrap sitefoot-inner">
    <strong><?= e($brand) ?></strong>
    <a href="https://github.com/markuspinkall-ux/voxelklon/releases">Spiel laden</a>
    <a href="<?= url() ?>">Forum</a>
    <span class="sitefoot-space"></span>
    <?php if ($siteBase !== null): ?>
      <a href="<?= e($siteBase . 'impressum.html') ?>">Impressum</a>
      <a href="<?= e($siteBase . 'datenschutz.html') ?>">Datenschutz</a>
    <?php endif; ?>
    <span class="muted small">Forum <?= APP_VERSION ?></span>
  </div>
</footer>
</body>
</html>
