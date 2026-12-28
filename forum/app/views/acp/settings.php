<?php $yn = fn($name) => '<div class="seg seg-radio"><label><input type="radio" name="' . $name . '" value="1"' . ($v[$name] === '1' ? ' checked' : '') . '> Ja</label><label><input type="radio" name="' . $name . '" value="0"' . ($v[$name] !== '1' ? ' checked' : '') . '> Nein</label></div>'; ?>
<div class="page-head"><div><p class="muted small">System</p><h1>Einstellungen</h1></div></div>
<form method="post" action="<?= acp_url('settings') ?>">
  <?= csrf_field() ?>
  <section class="card">
    <div class="card-band"><h2>Allgemein</h2></div>
    <div class="opt"><div><strong>Name des Forums</strong></div><input type="text" name="board_name" value="<?= e($v['board_name']) ?>" maxlength="80" aria-label="Name des Forums"></div>
    <div class="opt"><div><strong>Untertitel</strong><p class="muted small">Erscheint in der Fußzeile.</p></div><input type="text" name="board_description" value="<?= e($v['board_description']) ?>" maxlength="200" aria-label="Untertitel"></div>
    <div class="opt"><div><strong>Name in der Kopfleiste</strong><p class="muted small">Wie auf der Webseite, z. B. „Hijacked Ship“.</p></div><input type="text" name="brand_name" value="<?= e($v['brand_name']) ?>" maxlength="80" aria-label="Name in der Kopfleiste"></div>
    <div class="opt"><div><strong>Startseite: Überschrift</strong><p class="muted small">Zwei Zeilen, die zweite in Indigo.</p></div><div class="stack"><input type="text" name="hero_title1" value="<?= e($v['hero_title1']) ?>" maxlength="80" aria-label="Überschrift, erste Zeile"><input type="text" name="hero_title2" value="<?= e($v['hero_title2']) ?>" maxlength="80" aria-label="Überschrift, zweite Zeile"></div></div>
    <div class="opt"><div><strong>Startseite: Text darunter</strong></div><textarea name="hero_text" maxlength="300" rows="2" aria-label="Text unter der Überschrift"><?= e($v['hero_text']) ?></textarea></div>
    <div class="opt"><div><strong>Webseite</strong><p class="muted small">Impressum und Datenschutz führen dorthin. Leer = automatisch (liegt das Forum in einem Unterordner wie /forum, ist es die Hauptseite). Sonst eine Adresse wie https://example.org – oder „aus“.</p></div><input type="text" name="website_url" value="<?= e($v['website_url']) ?>" maxlength="200" placeholder="automatisch" aria-label="Adresse der Webseite"></div>
    <div class="opt"><div><strong>Neue Versionen automatisch ankündigen</strong><p class="muted small">Schreibt jede neue Version des Spiels unter „Ankündigungen“. Zuletzt geprüft: <?= e($v['news_status']) ?></p></div><?= $yn('news_on') ?></div>
    <div class="opt"><div><strong>Themen pro Seite</strong></div><input type="number" name="threads_per_page" value="<?= (int)$v['threads_per_page'] ?>" min="5" max="100" aria-label="Themen pro Seite"></div>
    <div class="opt"><div><strong>Beiträge pro Seite</strong></div><input type="number" name="posts_per_page" value="<?= (int)$v['posts_per_page'] ?>" min="5" max="100" aria-label="Beiträge pro Seite"></div>
  </section>
  <section class="card">
    <div class="card-band"><h2>Registrierung</h2></div>
    <div class="opt"><div><strong>Neue Registrierungen erlauben</strong><p class="muted small">Bei „Nein“ kann sich niemand neu anmelden. Bestehende Konten bleiben aktiv.</p></div><?= $yn('allow_registration') ?></div>
    <div class="opt"><div><strong>E-Mail-Bestätigung erforderlich</strong><p class="muted small">Neue Konten erhalten einen Aktivierungslink. Dafür muss dein Server E-Mails versenden können.</p></div><?= $yn('require_email_verification') ?></div>
    <div class="opt"><div><strong>Freischaltung neuer Konten</strong><p class="muted small">Ob das Team neue Konten zusätzlich prüfen muss.</p></div>
      <select name="approval_mode" aria-label="Freischaltung neuer Konten"><option value="auto"<?= $v['approval_mode'] === 'auto' ? ' selected' : '' ?>>Automatisch</option><option value="manual"<?= $v['approval_mode'] === 'manual' ? ' selected' : '' ?>>Manuell durch das Team</option></select></div>
    <div class="opt"><div><strong>Länge des Benutzernamens</strong></div><div class="inline-form"><input type="number" name="username_min" value="<?= (int)$v['username_min'] ?>" min="1" max="20" aria-label="Minimale Länge"> bis <input type="number" name="username_max" value="<?= (int)$v['username_max'] ?>" min="3" max="32" aria-label="Maximale Länge"> Zeichen</div></div>
  </section>
  <div class="form-actions"><button class="btn btn-primary" type="submit">Einstellungen speichern</button></div>
</form>
