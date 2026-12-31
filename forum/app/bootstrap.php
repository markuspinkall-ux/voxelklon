<?php
declare(strict_types=1);

const APP_ROOT = __DIR__ . '/..';
const APP_VERSION = '0.9.0';   // wie das Spiel, siehe project.godot

$configFile = APP_ROOT . '/config.php';
if (!is_file($configFile)) {
    http_response_code(503);
    exit('Das Forum ist noch nicht eingerichtet.');
}
$GLOBALS['config'] = require $configFile;

date_default_timezone_set($GLOBALS['config']['timezone'] ?? 'Europe/Berlin');
mb_internal_encoding('UTF-8');

session_name('hs_session');
// Cookie nur für den Ordner des Forums (z. B. /forum/) – stört keine andere Anwendung derselben Seite
$cookiePath = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'] ?? '/')), '/') . '/';
session_set_cookie_params([
    'lifetime' => 0,
    'path' => $cookiePath,
    'httponly' => true,
    'samesite' => 'Lax',
    'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
]);
// Sitzungen: der Standard-Ordner von PHP ist auf manchen Servern für php-fpm nicht beschreibbar –
// dann startet keine Sitzung, der Browser bekommt kein Cookie und keine Anmeldung klappt
// („CSRF-Prüfung fehlgeschlagen“). Darum nacheinander: eigener Ordner im Forum (app/ ist von außen
// gesperrt), der PHP-Standard, der temporäre Ordner.
ini_set('session.gc_maxlifetime', '86400');
$kandidaten = [__DIR__ . '/storage/sessions', (string)session_save_path(), rtrim(sys_get_temp_dir(), '/') . '/kn-sessions'];
$GLOBALS['session_ok'] = false;
if (($_GET['p'] ?? '') === 'api') {
    $kandidaten = [];   // die Schnittstelle für Spiele kommt ohne Sitzung und Cookie aus
}
foreach ($kandidaten as $dir) {
    if ($dir === '') {
        continue;
    }
    if (!is_dir($dir)) {
        @mkdir($dir, 0700, true);
    }
    if (!is_dir($dir) || !is_writable($dir)) {
        continue;
    }
    session_save_path($dir);
    if (@session_start()) {
        $GLOBALS['session_ok'] = true;
        break;
    }
}
if (!$GLOBALS['session_ok'] && session_status() !== PHP_SESSION_ACTIVE) {
    $_SESSION = [];
}

require __DIR__ . '/helpers.php';
require __DIR__ . '/auth.php';
require __DIR__ . '/bbcode.php';
require __DIR__ . '/views/partials.php';

/* ---------- Datenbank ---------- */
function db(): PDO
{
    static $pdo = null;
    if ($pdo === null) {
        $c = $GLOBALS['config']['db'];
        $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4', $c['host'], $c['port'] ?? 3306, $c['name']);
        $pdo = new PDO($dsn, $c['user'], $c['pass'], [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
    }
    return $pdo;
}

function q(string $sql, array $params = []): PDOStatement
{
    $st = db()->prepare($sql);
    $st->execute($params);
    return $st;
}

function setting(string $name, ?string $default = null): ?string
{
    static $cache = null;
    if ($cache === null) {
        $cache = [];
        foreach (q('SELECT name, value FROM settings')->fetchAll() as $row) {
            $cache[$row['name']] = $row['value'];
        }
    }
    return $cache[$name] ?? $default;
}

function set_setting(string $name, string $value): void
{
    q('INSERT INTO settings (name, value) VALUES (?, ?) ON DUPLICATE KEY UPDATE value = VALUES(value)', [$name, $value]);
}
