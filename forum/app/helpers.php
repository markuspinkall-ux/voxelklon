<?php
declare(strict_types=1);

function e(?string $s): string
{
    return htmlspecialchars((string)$s, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

/** Baut eine URL zum Front-Controller: url('thread', ['id' => 3]) => index.php?p=thread&id=3 */
function url(string $page = 'home', array $params = []): string
{
    $params = array_merge($page === 'home' ? [] : ['p' => $page], $params);
    return 'index.php' . ($params ? '?' . http_build_query($params) : '');
}

/**
 * „Zur Webseite“-Knopf oben im Forum. Einstellung website_url: leer = automatisch (liegt das Forum in
 * einem Unterordner wie /forum, führt er zur Hauptseite „/“), „aus“ = kein Knopf, sonst die Adresse.
 */
function website_link(): ?string
{
    $v = trim((string)setting('website_url', ''));
    if ($v === 'aus') {
        return null;
    }
    if ($v !== '') {
        return preg_match('~^(https?://|/)~i', $v) ? $v : null;
    }
    $dir = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/')), '/');
    return $dir === '' ? null : '/';
}

function redirect(string $to): never
{
    header('Location: ' . $to);
    exit;
}

function flash(string $type, string $msg): void
{
    $_SESSION['flash'][] = ['type' => $type, 'msg' => $msg];
}

function take_flashes(): array
{
    $f = $_SESSION['flash'] ?? [];
    unset($_SESSION['flash']);
    return $f;
}

function csrf_token(): string
{
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf'];
}

/** Geheimer Schlüssel fürs Forum (einmal erzeugt, liegt in den Einstellungen). */
function csrf_secret(): string
{
    $s = (string)setting('csrf_secret', '');
    if (strlen($s) < 32) {
        $s = bin2hex(random_bytes(32));
        set_setting('csrf_secret', $s);
    }
    return $s;
}

/**
 * Zweites, vom Cookie unabhängiges Prüfzeichen für Anmeldung und Registrierung: signiert und vier
 * Stunden gültig. Manche Umgebungen (Proxys, Browser-Schutzfunktionen) schicken beim Anmelden kein
 * Cookie mit – dann scheiterte die Anmeldung bisher immer an der CSRF-Prüfung.
 */
function guest_token(): string
{
    $t = (string)time();
    return $t . '.' . hash_hmac('sha256', 'kn-gast|' . $t, csrf_secret());
}

function guest_token_ok(string $tok): bool
{
    $teile = explode('.', $tok, 2);
    if (count($teile) !== 2 || !ctype_digit($teile[0])) {
        return false;
    }
    $alter = time() - (int)$teile[0];
    return $alter >= 0 && $alter < 4 * 3600
        && hash_equals(hash_hmac('sha256', 'kn-gast|' . $teile[0], csrf_secret()), $teile[1]);
}

function csrf_field(): string
{
    return '<input type="hidden" name="_csrf" value="' . e(csrf_token()) . '">'
        . '<input type="hidden" name="_gast" value="' . e(guest_token()) . '">';
}

/** $gast: auch das signierte Prüfzeichen gilt (nur für Anmeldung und Registrierung). */
function require_post(bool $gast = false): void
{
    if ($_SERVER['REQUEST_METHOD'] === 'POST' && $gast && guest_token_ok((string)($_POST['_gast'] ?? ''))) {
        return;
    }
    if ($_SERVER['REQUEST_METHOD'] !== 'POST' || !hash_equals(csrf_token(), (string)($_POST['_csrf'] ?? ''))) {
        http_response_code(400);
        // Woran es liegt, gleich mit dazuschreiben – das spart beim Suchen viel Zeit
        if (empty($GLOBALS['session_ok'])) {
            $grund = 'Der Server kann keine Sitzung speichern (kein beschreibbarer Ordner für Sitzungen gefunden).';
        } elseif (empty($_COOKIE[session_name()])) {
            $grund = 'Dein Browser hat das Sitzungs-Cookie nicht mitgeschickt (Cookies für diese Seite erlaubt?).';
        } elseif (!is_writable((string)session_save_path())) {
            $grund = 'Der Server kann die Sitzung nicht speichern (Ordner ' . session_save_path() . ' nicht beschreibbar).';
        } else {
            $grund = 'Die Seite war zu lange offen oder wurde aus dem Zwischenspeicher geladen.';
        }
        exit('Ungültige Anfrage (CSRF-Prüfung fehlgeschlagen). ' . $grund . ' Bitte Seite neu laden.');
    }
}

function is_post(): bool
{
    return $_SERVER['REQUEST_METHOD'] === 'POST';
}

function input(string $key, string $default = ''): string
{
    $v = $_POST[$key] ?? $_GET[$key] ?? $default;
    return is_string($v) ? trim($v) : $default;
}

function input_int(string $key, int $default = 0): int
{
    $v = $_POST[$key] ?? $_GET[$key] ?? null;
    return is_numeric($v) ? (int)$v : $default;
}

function view(string $name, array $data = [], string $layout = 'layout'): void
{
    extract($data, EXTR_SKIP);
    ob_start();
    require APP_ROOT . '/app/views/' . $name . '.php';
    $content = ob_get_clean();
    require APP_ROOT . '/app/views/' . $layout . '.php';
}

function not_found(string $msg = 'Diese Seite gibt es nicht.'): never
{
    http_response_code(404);
    view('message', ['title' => 'Nicht gefunden', 'message' => $msg]);
    exit;
}

function forbidden(string $msg = 'Dafür fehlen dir die Rechte.'): never
{
    http_response_code(403);
    view('message', ['title' => 'Kein Zugriff', 'message' => $msg]);
    exit;
}

function fmt_date(?string $dt): string
{
    if (!$dt) {
        return '';
    }
    $t = strtotime($dt);
    $time = date('H:i', $t);
    if (date('Y-m-d', $t) === date('Y-m-d')) {
        return 'Heute, ' . $time;
    }
    if (date('Y-m-d', $t) === date('Y-m-d', strtotime('-1 day'))) {
        return 'Gestern, ' . $time;
    }
    return date('d.m.Y, H:i', $t);
}

function fmt_num(int|string|null $n): string
{
    return number_format((int)$n, 0, ',', '.');
}

function initials(string $name): string
{
    $clean = preg_replace('/[^\p{L}\p{N}]/u', '', $name) ?: $name;
    return mb_strtoupper(mb_substr($clean, 0, 2));
}

/** Gleichbleibende Avatarfarbe pro Benutzername (Graustufen-Theme mit dezenten Tönen). */
function avatar_color(string $name): string
{
    $palette = ['#3F3F46', '#52525B', '#27272A', '#44403C', '#334155', '#3B3B3B'];
    return $palette[crc32($name) % count($palette)];
}

function paginate(int $total, int $perPage, int $page): array
{
    $pages = max(1, (int)ceil($total / $perPage));
    $page = min(max(1, $page), $pages);
    return ['page' => $page, 'pages' => $pages, 'offset' => ($page - 1) * $perPage, 'per' => $perPage];
}

function client_ip(): string
{
    return substr((string)($_SERVER['REMOTE_ADDR'] ?? ''), 0, 45);
}



/* ---------- Profilbilder (liegen in der Datenbank – so braucht das Forum keinen beschreibbaren Ordner) ---------- */
const AVATAR_PX = 256;
const AVATAR_MAX_BYTES = 6 * 1024 * 1024;

function avatar_tabelle(): void
{
    static $da = false;
    if (!$da) {
        q('CREATE TABLE IF NOT EXISTS avatars (
             user_id INT UNSIGNED NOT NULL PRIMARY KEY,
             bild MEDIUMBLOB NOT NULL,
             geaendert INT UNSIGNED NOT NULL,
             CONSTRAINT fk_avatars_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
           ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
        $da = true;
    }
}

/** Stand (Zeitstempel) des Profilbilds oder null – eine Abfrage je Seite für alle Benutzer. */
function avatar_stand(int $id): ?int
{
    static $alle = null;
    if ($alle === null) {
        try {
            $alle = [];
            foreach (q('SELECT user_id, geaendert FROM avatars')->fetchAll() as $r) {
                $alle[(int)$r['user_id']] = (int)$r['geaendert'];
            }
        } catch (PDOException $e) {
            $alle = [];          // Tabelle gibt es noch nicht
        }
    }
    return $alle[$id] ?? null;
}

/** Hochgeladenes Bild prüfen, quadratisch zuschneiden, verkleinern → JPEG-Bytes oder Fehlermeldung (string mit !). */
function avatar_aufbereiten(array $datei): string
{
    if (($datei['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
        return ($datei['error'] ?? 0) === UPLOAD_ERR_INI_SIZE || ($datei['error'] ?? 0) === UPLOAD_ERR_FORM_SIZE
            ? '!Das Bild ist zu groß (höchstens 6 MB).' : '!Bitte ein Bild auswählen.';
    }
    if ((int)$datei['size'] > AVATAR_MAX_BYTES) {
        return '!Das Bild ist zu groß (höchstens 6 MB).';
    }
    if (!function_exists('imagecreatefromstring')) {
        return '!Auf dem Server fehlt die Bildbearbeitung (PHP-GD).';
    }
    $roh = (string)file_get_contents($datei['tmp_name']);
    $info = @getimagesizefromstring($roh);
    if (!$info || !in_array($info[2], [IMAGETYPE_JPEG, IMAGETYPE_PNG, IMAGETYPE_GIF, IMAGETYPE_WEBP], true)) {
        return '!Erlaubt sind JPG, PNG, GIF und WebP.';
    }
    if ($info[0] * $info[1] > 40_000_000) {
        return '!Das Bild hat zu viele Pixel.';
    }
    $bild = @imagecreatefromstring($roh);
    if (!$bild) {
        return '!Das Bild lässt sich nicht lesen.';
    }
    // Handyfotos: Drehung aus den EXIF-Daten übernehmen
    if ($info[2] === IMAGETYPE_JPEG && function_exists('exif_read_data')) {
        $exif = @exif_read_data($datei['tmp_name']);
        $dreh = ['3' => 180, '6' => -90, '8' => 90][(string)($exif['Orientation'] ?? '')] ?? 0;
        if ($dreh) {
            $bild = imagerotate($bild, $dreh, 0) ?: $bild;
        }
    }
    $w = imagesx($bild);
    $h = imagesy($bild);
    $seite = min($w, $h);
    $ziel = imagecreatetruecolor(AVATAR_PX, AVATAR_PX);
    imagefill($ziel, 0, 0, imagecolorallocate($ziel, 255, 255, 255));   // durchsichtige PNGs auf Weiß
    imagecopyresampled($ziel, $bild, 0, 0, intdiv($w - $seite, 2), intdiv($h - $seite, 2), AVATAR_PX, AVATAR_PX, $seite, $seite);
    ob_start();
    imagejpeg($ziel, null, 88);
    return (string)ob_get_clean();
}
