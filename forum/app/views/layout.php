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
<link rel="icon" type="image/png" href="assets/img/symbol.png">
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
  // Das Forum ist ein Teil der Webseite des Spiels: gleicher Kopf, gleiche Schriften, gleicher Fuß.
  // Impressum und Datenschutz stehen auf der Webseite, unter der das Forum liegt
  $site = website_link();
  $siteBase = $site !== null ? rtrim($site, '/') . '/' : null;
  $spielseite = $siteBase !== null ? $siteBase . 'spiele/hijacked-ship/' : 'https://github.com/markuspinkall-ux/voxelklon/releases';
  $laden = $siteBase !== null ? $spielseite . '#laden' : $spielseite;
  $start = $page === 'home';
  $sub = ['home' => 'Übersicht', 'newposts' => 'Neue Beiträge', 'members' => 'Mitglieder', 'search' => 'Suche'];
  $pnNeu = $u ? pn_ungelesen((int)$u['id']) : 0;
?>
<header class="held<?= $start ? ' held-start' : '' ?>">
  <div class="wrap leiste">
    <a class="marke" href="<?= e($spielseite) ?>">
      <?php if (!$start): ?><img src="assets/img/logo.webp" width="720" height="707" alt=""><?php endif; ?>
      <span>Zur Spielseite</span>
    </a>
    <nav class="wege" aria-label="Forum">
      <?php foreach ($sub as $p => $label): ?>
        <a href="<?= url($p) ?>"<?= $page === $p ? ' aria-current="page"' : '' ?>><?= e($label) ?></a>
      <?php endforeach; ?>
      <?php if ($u): ?><a href="<?= url('messages') ?>"<?= in_array($page, ['messages', 'message', 'newmessage'], true) ? ' aria-current="page"' : '' ?>>Nachrichten<?php if ($pnNeu): ?> <span class="zahl"><?= $pnNeu > 99 ? '99+' : $pnNeu ?><span class="sr-only"> ungelesen</span></span><?php endif; ?></a><?php endif; ?>
    </nav>
    <div class="konto">
      <?php if ($u): ?>
        <details class="usermenu">
          <summary><?= avatar($u['username'], 'sm', (int)$u['id']) ?><span class="usermenu-name"><?= e($u['username']) ?></span></summary>
          <div class="usermenu-panel">
            <a href="<?= url('profile', ['id' => $u['id']]) ?>">Mein Profil</a>
            <a href="<?= url('settings') ?>">Mein Konto</a>
            <?php if ($u['is_admin']): ?><a href="<?= url('acp') ?>">Verwaltung</a><?php endif; ?>
            <form method="post" action="<?= url('logout') ?>"><?= csrf_field() ?><button type="submit">Abmelden</button></form>
          </div>
        </details>
      <?php else: ?>
        <a class="knopf-tief" href="<?= url('login') ?>">Anmelden</a>
      <?php endif; ?>
    </div>
  </div>
  <?= $held ?? '' ?>
  <svg class="brandung" viewBox="0 0 1200 90" preserveAspectRatio="none" aria-hidden="true"><path fill="#fff" fill-opacity=".55" d="M0 52C160 8 300 14 470 42s330 34 480 2 190-24 250-8v54H0z"/><path fill="#f2dfb2" d="M0 66C170 26 310 30 480 56s330 30 480 4 180-16 240-4v34H0z"/></svg>
</header>

<main id="main" class="<?= $start ? 'start' : 'wrap main' ?>">
  <?php foreach (take_flashes() as $f): ?>
    <div class="alert alert-<?= e($f['type']) ?><?= $start ? ' wrap' : '' ?>" role="status"><?= e($f['msg']) ?></div>
  <?php endforeach; ?>
  <?= $content ?>
</main>

<footer class="fuss">
  <div class="wrap">
    <span>Forum von Hijacked Ship, Version <?= APP_VERSION ?></span>
    <a href="<?= e($spielseite) ?>">Spielseite</a><a href="<?= e($laden) ?>">Spiel laden</a>
    <?php if ($siteBase !== null): ?><a href="<?= e($siteBase) ?>">Gibeon OS</a><a href="<?= e($siteBase . 'impressum.html') ?>">Impressum</a><a href="<?= e($siteBase . 'datenschutz.html') ?>">Datenschutz</a><?php endif; ?>
  </div>
</footer>
</body>
</html>
