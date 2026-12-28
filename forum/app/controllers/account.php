<?php
declare(strict_types=1);

function safe_back(string $back): string
{
    // Nur relative Ziele innerhalb des Forums zulassen
    return (str_starts_with($back, 'index.php') || str_starts_with($back, '/')) && !str_starts_with($back, '//') ? $back : url();
}

/** Warum sich dieses Konto gerade nicht anmelden darf, oder null. */
function account_blocked(array $u): ?string
{
    return match (true) {
        $u['status'] === 'pending_email' => 'Bitte bestätige zuerst deine E-Mail-Adresse über den Link, den wir dir geschickt haben.',
        $u['status'] === 'pending_admin' => 'Dein Konto wartet noch auf die Freischaltung durch das Team.',
        $u['status'] === 'banned' || (bool)$u['is_banned'] => ban_text((int)$u['id']),
        default => null,
    };
}

function refresh_password_hash(array $u, string $password): void
{
    if (password_needs_rehash($u['password_hash'], PASSWORD_DEFAULT)) {
        q('UPDATE users SET password_hash = ? WHERE id = ?', [password_hash($password, PASSWORD_DEFAULT), $u['id']]);
    }
}

/** Prüft die Angaben für ein neues Konto, für die Webseite und für Spiele gleich. */
function account_errors(string $name, string $email, string $password): array
{
    $min = (int)setting('username_min', '3');
    $max = (int)setting('username_max', '24');
    $len = mb_strlen($name);
    $errors = [];
    if ($len < $min || $len > $max) {
        $errors[] = "Der Benutzername muss zwischen $min und $max Zeichen lang sein.";
    } elseif (!preg_match('/^[\p{L}\p{N}_.\- ]+$/u', $name)) {
        $errors[] = 'Der Benutzername darf nur Buchstaben, Zahlen, Leerzeichen sowie _ . - enthalten.';
    }
    if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 190) {
        $errors[] = 'Bitte gib eine gültige E-Mail-Adresse an.';
    }
    if (mb_strlen($password) < 8) {
        $errors[] = 'Das Passwort muss mindestens 8 Zeichen lang sein.';
    }
    if (!$errors) {
        if (q('SELECT 1 FROM users WHERE username = ?', [$name])->fetchColumn()) {
            $errors[] = 'Dieser Benutzername ist schon vergeben.';
        }
        if (q('SELECT 1 FROM users WHERE email = ?', [$email])->fetchColumn()) {
            $errors[] = 'Mit dieser E-Mail-Adresse gibt es schon ein Konto.';
        }
    }
    return $errors;
}

/** Legt ein Konto an und gibt id und status zurück, oder null, wenn jemand im selben Moment schneller war. */
function create_account(string $name, string $email, string $password): ?array
{
    $needEmail = setting('require_email_verification') === '1';
    $status = $needEmail ? 'pending_email' : (setting('approval_mode', 'auto') === 'manual' ? 'pending_admin' : 'active');
    $token = $needEmail ? bin2hex(random_bytes(32)) : null;
    try {
        q('INSERT INTO users (username, email, password_hash, group_id, status, activation_token) VALUES (?, ?, ?, ?, ?, ?)',
            [$name, $email, password_hash($password, PASSWORD_DEFAULT), $status === 'active' ? 4 : 5, $status, $token]);
    } catch (PDOException $e) {
        if ($e->getCode() !== '23000') {
            throw $e;
        }
        return null;
    }
    $id = (int)db()->lastInsertId();
    if ($needEmail) {
        send_activation_mail($email, $name, $token);
    }
    return ['id' => $id, 'status' => $status];
}

function page_login(): void
{
    if (current_user()) {
        redirect(url());
    }
    $errors = [];
    $name = input('username');
    if (is_post()) {
        require_post(true);
        $_SESSION['login_tries'] = ($_SESSION['login_tries'] ?? 0) + 1;
        if ($_SESSION['login_tries'] > 8) {
            $errors[] = 'Zu viele Versuche. Bitte warte einen Moment und lade die Seite neu.';
            if (($_SESSION['login_lock'] ??= time()) < time() - 300) {
                unset($_SESSION['login_tries'], $_SESSION['login_lock']);
            }
        } else {
            bans_expire();
            $u = q('SELECT u.*, g.is_banned FROM users u JOIN usergroups g ON g.id = u.group_id WHERE u.username = ? OR u.email = ?', [$name, $name])->fetch();
            if (!$u || !password_verify((string)($_POST['password'] ?? ''), $u['password_hash'])) {
                $errors[] = 'Benutzername oder Passwort ist falsch.';
            } elseif (($why = account_blocked($u)) !== null) {
                $errors[] = $why;
            } else {
                refresh_password_hash($u, (string)$_POST['password']);
                unset($_SESSION['login_tries'], $_SESSION['login_lock']);
                $_SESSION['last_visit'] = $u['last_active_at'] ?? date('Y-m-d H:i:s');
                login_user((int)$u['id']);
                flash('success', 'Willkommen zurück, ' . $u['username'] . '!');
                redirect(safe_back(input('back')));
            }
        }
    }
    view('login', ['title' => 'Anmelden', 'errors' => $errors, 'username' => $name, 'back' => input('back')]);
}

function action_logout(): void
{
    require_post();
    logout_user();
    flash('success', 'Du bist jetzt abgemeldet.');
    redirect(url());
}

function page_register(): void
{
    if (current_user()) {
        redirect(url());
    }
    if (setting('allow_registration') !== '1') {
        view('message', ['title' => 'Registrierung geschlossen', 'message' => 'Neue Registrierungen sind im Moment nicht möglich.']);
        return;
    }
    $min = (int)setting('username_min', '3');
    $max = (int)setting('username_max', '24');
    $errors = [];
    $f = ['username' => input('username'), 'email' => input('email')];
    if (is_post()) {
        require_post(true);
        $pw = (string)($_POST['password'] ?? '');
        $pw2 = (string)($_POST['password2'] ?? '');
        $errors = account_errors($f['username'], $f['email'], $pw);
        if (mb_strlen($pw) >= 8 && $pw !== $pw2) {
            $errors[] = 'Die beiden Passwörter stimmen nicht überein.';
        }
        if (empty($_POST['terms'])) {
            $errors[] = 'Bitte akzeptiere die Nutzungsbedingungen.';
        }
        if (!hash_equals((string)($_SESSION['reg_answer'] ?? ''), mb_strtolower(input('human')))) {
            $errors[] = 'Die Sicherheitsfrage wurde falsch beantwortet.';
        }
        $new = $errors ? null : create_account($f['username'], $f['email'], $pw);
        if (!$errors && $new === null) {
            $errors[] = 'Diesen Benutzernamen oder diese E-Mail-Adresse gibt es schon.';
        }
        if ($new !== null) {
            $status = $new['status'];
            unset($_SESSION['reg_answer']);
            if ($status === 'pending_email') {
                view('message', ['title' => 'Fast geschafft', 'message' => 'Wir haben dir eine E-Mail mit einem Bestätigungslink an ' . $f['email'] . ' geschickt. Nach der Bestätigung kannst du dich anmelden.']);
                return;
            }
            if ($status === 'pending_admin') {
                view('message', ['title' => 'Registrierung eingegangen', 'message' => 'Danke! Dein Konto wird vom Team geprüft und dann freigeschaltet.']);
                return;
            }
            login_user($new['id']);
            flash('success', 'Willkommen an Bord, ' . $f['username'] . '!');
            redirect(url());
        }
    }
    // Einfache Sicherheitsfrage gegen Bots
    $a = random_int(2, 9);
    $b = random_int(1, 9);
    $_SESSION['reg_answer'] = (string)($a + $b);
    view('register', ['title' => 'Registrieren', 'errors' => $errors, 'f' => $f, 'question' => "Wie viel ist $a plus $b?", 'min' => $min, 'max' => $max]);
}

function send_activation_mail(string $email, string $username, string $token): void
{
    $scheme = (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off') ? 'https' : 'http';
    $base = $scheme . '://' . ($_SERVER['HTTP_HOST'] ?? 'localhost') . rtrim(dirname($_SERVER['SCRIPT_NAME'] ?? '/'), '/');
    $link = $base . '/' . url('activate', ['token' => $token]);
    $board = setting('board_name', 'Hijacked Ship');
    $body = "Hallo $username,\n\nbitte bestätige deine Registrierung bei $board über diesen Link:\n$link\n\nFalls du dich nicht registriert hast, kannst du diese E-Mail ignorieren.";
    $from = $GLOBALS['config']['mail_from'] ?? ('noreply@' . ($_SERVER['HTTP_HOST'] ?? 'localhost'));
    @mail($email, "=?UTF-8?B?" . base64_encode("Registrierung bei $board bestätigen") . "?=", $body,
        "From: $from\r\nContent-Type: text/plain; charset=UTF-8");
}

function page_activate(): void
{
    $token = input('token');
    $u = strlen($token) === 64 ? q('SELECT * FROM users WHERE activation_token = ? AND status = "pending_email"', [$token])->fetch() : null;
    if (!$u) {
        view('message', ['title' => 'Link ungültig', 'message' => 'Dieser Bestätigungslink ist ungültig oder wurde schon benutzt.']);
        return;
    }
    $manual = setting('approval_mode', 'auto') === 'manual';
    q('UPDATE users SET status = ?, group_id = ?, activation_token = NULL WHERE id = ?', [$manual ? 'pending_admin' : 'active', $manual ? 5 : 4, $u['id']]);
    view('message', ['title' => 'E-Mail bestätigt', 'message' => $manual ? 'Danke! Dein Konto wird jetzt noch vom Team freigeschaltet.' : 'Danke! Du kannst dich jetzt anmelden.']);
}

function page_user_settings(): void
{
    $u = require_login();
    $errors = [];
    $canTitle = $u['is_admin'] || $u['is_moderator'] || (int)$u['post_count'] >= (int)setting('custom_title_min_posts', '250');
    if (is_post()) {
        require_post();
        $email = input('email');
        if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
            $errors[] = 'Bitte gib eine gültige E-Mail-Adresse an.';
        } elseif (q('SELECT 1 FROM users WHERE email = ? AND id <> ?', [$email, $u['id']])->fetchColumn()) {
            $errors[] = 'Diese E-Mail-Adresse wird schon verwendet.';
        }
        $new = (string)($_POST['new_password'] ?? '');
        if ($new !== '') {
            if (!password_verify((string)($_POST['current_password'] ?? ''), $u['password_hash'])) {
                $errors[] = 'Das aktuelle Passwort ist falsch.';
            } elseif (mb_strlen($new) < 8) {
                $errors[] = 'Das neue Passwort muss mindestens 8 Zeichen lang sein.';
            }
        }
        $title = mb_substr(input('custom_title'), 0, 60);
        if (!$errors) {
            q('UPDATE users SET email = ? WHERE id = ?', [$email, $u['id']]);
            if ($canTitle) {
                q('UPDATE users SET custom_title = ? WHERE id = ?', [$title !== '' ? $title : null, $u['id']]);
            }
            if ($new !== '') {
                q('UPDATE users SET password_hash = ? WHERE id = ?', [password_hash($new, PASSWORD_DEFAULT), $u['id']]);
                api_logout_everywhere((int)$u['id']);
            }
            flash('success', 'Einstellungen gespeichert.');
            redirect(url('settings'));
        }
    }
    view('user_settings', ['title' => 'Mein Konto', 'u' => $u, 'errors' => $errors, 'canTitle' => $canTitle]);
}


/** Profilbild ausliefern (öffentlich, wie die Kürzel-Avatare; lange zwischenspeicherbar dank ?v=Stand). */
function page_avatar(): void
{
    $id = input_int('id');
    try {
        $r = q('SELECT bild, geaendert FROM avatars WHERE user_id = ?', [$id])->fetch();
    } catch (PDOException $e) {
        $r = false;
    }
    if (!$r) {
        http_response_code(404);
        exit;
    }
    $etag = '"av' . $id . '-' . $r['geaendert'] . '"';
    header('Content-Type: image/jpeg');
    header('X-Content-Type-Options: nosniff');
    header('Cache-Control: public, max-age=31536000, immutable');
    header('ETag: ' . $etag);
    if (($_SERVER['HTTP_IF_NONE_MATCH'] ?? '') === $etag) {
        http_response_code(304);
        exit;
    }
    header('Content-Length: ' . strlen($r['bild']));
    echo $r['bild'];
    exit;
}

/** Eigenes Profilbild hochladen/entfernen; Admins und Moderatoren dürfen fremde entfernen. */
function action_avatar_upload(): void
{
    $u = require_login();
    require_post();
    avatar_tabelle();
    $ziel = (int)($_POST['user_id'] ?? $u['id']);
    $fremd = $ziel !== (int)$u['id'];
    if ($fremd && !($u['is_admin'] || $u['is_moderator'])) {
        forbidden();
    }
    $zurueck = $fremd ? url('profile', ['id' => $ziel]) : url('settings');
    if (isset($_POST['entfernen'])) {
        q('DELETE FROM avatars WHERE user_id = ?', [$ziel]);
        flash('success', 'Profilbild entfernt.');
        redirect($zurueck);
    }
    if ($fremd) {
        forbidden();
    }
    $bild = avatar_aufbereiten($_FILES['avatar'] ?? []);
    if (str_starts_with($bild, '!')) {
        flash('error', substr($bild, 1));
        redirect($zurueck);
    }
    q('REPLACE INTO avatars (user_id, bild, geaendert) VALUES (?, ?, ?)', [$ziel, $bild, time()]);
    flash('success', 'Dein neues Profilbild ist gespeichert.');
    redirect($zurueck);
}
