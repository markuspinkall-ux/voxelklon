<?php
declare(strict_types=1);
// Patreon OAuth and draft release access. All credentials stay on the forum server.
const EARLY_REPO = 'markuspinkall-ux/voxelklon';
const EARLY_PACKAGES = ['hijacked-ship-linux.tar.gz', 'hijacked-ship-windows.zip', 'SHA256SUMS'];

function early_config(): array {
    $c = $GLOBALS['config']['early_access'] ?? [];
    return is_array($c) ? $c : [];
}
function early_enabled(): bool {
    $c = early_config();
    return !empty($c['github_token']) && !empty($c['public_url']) && str_starts_with($c['public_url'], 'https://') && function_exists('curl_init');
}
function early_oauth_enabled(): bool {
    $c = early_config();
    return early_enabled() && !empty($c['client_id']) && !empty($c['client_secret']) && !empty($c['campaign_id'])
        && function_exists('sodium_crypto_secretbox') && strlen((string)($c['storage_key'] ?? '')) >= 32;
}
function early_url(string $page, array $params = []): string {
    return rtrim((string)(early_config()['public_url'] ?? ''), '/') . '/' . url($page, $params);
}
function early_tables(): void {
    q('CREATE TABLE IF NOT EXISTS patreon_links (
        user_id INT UNSIGNED PRIMARY KEY, patreon_id VARCHAR(128) NOT NULL UNIQUE,
        credential TEXT NOT NULL, entitled TINYINT NOT NULL DEFAULT 0, checked_at INT UNSIGNED NOT NULL DEFAULT 0,
        CONSTRAINT fk_patreon_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4');
}
function early_http(string $url, array $headers = [], ?array $form = null): array {
    if (!function_exists('curl_init')) return [0, '', ''];
    $h = curl_init($url);
    $location = ''; $body = '';
    curl_setopt_array($h, [CURLOPT_FOLLOWLOCATION => false,
        CURLOPT_WRITEFUNCTION => function ($h, $chunk) use (&$body) {
            if (strlen($body) + strlen($chunk) > 4 * 1024 * 1024) return 0;
            $body .= $chunk; return strlen($chunk);
        },
        CURLOPT_CONNECTTIMEOUT => 6, CURLOPT_TIMEOUT => 15, CURLOPT_HTTPHEADER => $headers,
        CURLOPT_USERAGENT => 'HijackedShip-EarlyAccess', CURLOPT_HEADERFUNCTION => function ($h, $line) use (&$location) {
            if (stripos($line, 'Location:') === 0) $location = trim(substr($line, 9));
            return strlen($line);
        }]);
    if ($form !== null) {
        curl_setopt($h, CURLOPT_POST, true);
        curl_setopt($h, CURLOPT_POSTFIELDS, http_build_query($form));
    }
    $ok = curl_exec($h);
    $status = (int)curl_getinfo($h, CURLINFO_RESPONSE_CODE);
    curl_close($h);
    return [$ok === false ? 0 : $status, $ok === false ? '' : $body, $location];
}
function early_json(string $url, array $headers = [], ?array $form = null): ?array {
    [$status, $body] = early_http($url, $headers, $form);
    $d = $status === 200 ? json_decode($body, true) : null;
    return is_array($d) ? $d : null;
}
function early_encrypt(array $d): string {
    $nonce = random_bytes(SODIUM_CRYPTO_SECRETBOX_NONCEBYTES);
    return base64_encode($nonce . sodium_crypto_secretbox(json_encode($d, JSON_THROW_ON_ERROR), $nonce, hash('sha256', early_config()['storage_key'], true)));
}
function early_decrypt(string $s): ?array {
    $raw = base64_decode($s, true);
    if ($raw === false || strlen($raw) < SODIUM_CRYPTO_SECRETBOX_NONCEBYTES + SODIUM_CRYPTO_SECRETBOX_MACBYTES) return null;
    $n = SODIUM_CRYPTO_SECRETBOX_NONCEBYTES;
    $plain = sodium_crypto_secretbox_open(substr($raw, $n), substr($raw, 0, $n), hash('sha256', early_config()['storage_key'], true));
    return $plain === false ? null : json_decode($plain, true);
}
function early_token(array $extra): ?array {
    $c = early_config();
    $d = early_json('https://www.patreon.com/api/oauth2/token', ['Content-Type: application/x-www-form-urlencoded'],
        $extra + ['client_id' => $c['client_id'], 'client_secret' => $c['client_secret']]);
    if (!$d || empty($d['access_token'])) return null;
    $d['expires_at'] = time() + max(0, (int)($d['expires_in'] ?? 0));
    return $d;
}
function early_identity(string $token): ?array {
    $query = http_build_query(['include' => 'memberships.campaign', 'fields[member]' => 'patron_status,currently_entitled_amount_cents']);
    return early_json('https://www.patreon.com/api/oauth2/v2/identity?' . $query, ['Authorization: Bearer ' . $token, 'Accept: application/json']);
}
// Check only a paid, active membership in this exact campaign; unrelated memberships and free followers never qualify.
function early_entitled(?array $identity, string $campaign): bool {
    if (!$identity || $campaign === '') return false;
    $members = $identity['data']['relationships']['memberships']['data'] ?? [];
    $ids = array_column(is_array($members) ? $members : [], 'id');
    foreach ($identity['included'] ?? [] as $m) {
        if (($m['type'] ?? '') === 'member' && in_array($m['id'] ?? '', $ids, true)
            && (string)($m['relationships']['campaign']['data']['id'] ?? '') === $campaign
            && ($m['attributes']['patron_status'] ?? '') === 'active_patron'
            && (int)($m['attributes']['currently_entitled_amount_cents'] ?? 0) > 0) return true;
    }
    return false;
}
function early_allowed(array $u, bool $refresh = true): bool {
    if (!early_enabled() || account_blocked($u) !== null) return false;
    if (!empty($u['is_admin'])) return true;
    if (!early_oauth_enabled()) return false;
    early_tables();
    $link = q('SELECT * FROM patreon_links WHERE user_id = ?', [$u['id']])->fetch();
    if (!$link) return false;
    if ((int)$link['checked_at'] >= time() - 300) return (bool)$link['entitled'];
    if (!$refresh) return false;
    // Serialize refresh-token rotation for this account.
    db()->beginTransaction();
    try {
        $link = q('SELECT * FROM patreon_links WHERE user_id = ? FOR UPDATE', [$u['id']])->fetch();
        if (!$link) { db()->commit(); return false; }
        if ((int)$link['checked_at'] >= time() - 300) { db()->commit(); return (bool)$link['entitled']; }
        $token = early_decrypt($link['credential']);
        if (!$token || (int)($token['expires_at'] ?? 0) < time() + 60) {
            $new = !empty($token['refresh_token']) ? early_token(['grant_type' => 'refresh_token', 'refresh_token' => $token['refresh_token']]) : null;
            if ($new && empty($new['refresh_token'])) $new['refresh_token'] = $token['refresh_token'];
            $token = $new;
        }
        $identity = $token ? early_identity($token['access_token']) : null;
        $ok = (string)($identity['data']['id'] ?? '') === (string)$link['patreon_id']
            && early_entitled($identity, (string)early_config()['campaign_id']);
        q('UPDATE patreon_links SET credential = ?, entitled = ?, checked_at = ? WHERE user_id = ?',
            [$token ? early_encrypt($token) : $link['credential'], (int)$ok, time(), $u['id']]);
        db()->commit();
        return $ok;
    } catch (Throwable $e) {
        if (db()->inTransaction()) db()->rollBack();
        return false;
    }
}
function page_patreon(): void {
    $u = require_login();
    if (account_blocked($u) !== null) { http_response_code(403); exit('Dieses Konto ist gesperrt.'); }
    if (!early_oauth_enabled()) { flash('info', 'Patreon-Vorabzugang ist noch nicht eingerichtet.'); redirect(url('settings')); }
    early_tables();
    if (is_post()) {
        require_post();
        if (isset($_POST['disconnect'])) {
            q('DELETE FROM patreon_links WHERE user_id = ?', [$u['id']]);
            flash('success', 'Patreon-Verknüpfung entfernt.'); redirect(url('settings'));
        }
        $_SESSION['patreon_state'] = [bin2hex(random_bytes(32)), (int)$u['id'], time()];
        $c = early_config();
        redirect('https://www.patreon.com/oauth2/authorize?' . http_build_query([
            'response_type' => 'code', 'client_id' => $c['client_id'], 'redirect_uri' => early_url('patreon'),
            'scope' => 'identity', 'state' => $_SESSION['patreon_state'][0]]));
    }
    $state = $_SESSION['patreon_state'] ?? [];
    unset($_SESSION['patreon_state']);
    if (count($state) !== 3 || $state[1] !== (int)$u['id'] || time() - $state[2] > 600
        || !hash_equals($state[0], (string)($_GET['state'] ?? '')) || empty($_GET['code'])) {
        flash('error', 'Patreon-Anmeldung abgebrochen oder abgelaufen.'); redirect(url('settings'));
    }
    $token = early_token(['grant_type' => 'authorization_code', 'code' => (string)$_GET['code'], 'redirect_uri' => early_url('patreon')]);
    $identity = $token ? early_identity($token['access_token']) : null;
    $pid = (string)($identity['data']['id'] ?? '');
    if ($pid === '' || strlen($pid) > 128) { flash('error', 'Patreon konnte nicht überprüft werden.'); redirect(url('settings')); }
    try {
        db()->beginTransaction();
        q('DELETE FROM patreon_links WHERE user_id = ?', [$u['id']]);
        q('INSERT INTO patreon_links (user_id, patreon_id, credential, entitled, checked_at) VALUES (?, ?, ?, ?, ?)',
            [$u['id'], $pid, early_encrypt($token), (int)early_entitled($identity, (string)early_config()['campaign_id']), time()]);
        db()->commit();
        flash('success', 'Patreon verbunden. Der Vorabzugang gilt bei aktiver bezahlter Mitgliedschaft.');
    } catch (Throwable $e) {
        if (db()->inTransaction()) db()->rollBack();
        flash('error', 'Patreon-Konto konnte nicht verbunden werden; möglicherweise ist es bereits verknüpft.');
    }
    redirect(url('settings'));
}
function early_github_headers(string $accept = 'application/vnd.github+json'): array {
    return ['Authorization: Bearer ' . early_config()['github_token'], 'Accept: ' . $accept, 'X-GitHub-Api-Version: 2022-11-28'];
}
function early_release(): ?array {
    $list = early_json('https://api.github.com/repos/' . EARLY_REPO . '/releases?per_page=30', early_github_headers());
    if (!$list) return null;
    $ready = [];
    foreach ($list as $r) {
        if (empty($r['draft']) || !preg_match('/^v\d+\.\d+\.\d+$/D', $r['tag_name'] ?? '')
            || !preg_match('/HS_EARLY_READY=(\d{10})/', $r['body'] ?? '', $m) || (int)$m[1] <= time()) continue;
        $assets = array_column($r['assets'] ?? [], 'id', 'name');
        if (array_diff(EARLY_PACKAGES, array_keys($assets))) continue;
        $ready[] = ['version' => $r['tag_name'], 'public_at' => (int)$m[1], 'assets' => $assets];
    }
    usort($ready, fn($a, $b) => version_compare($b['version'], $a['version']));
    return $ready[0] ?? null;
}
function early_sign(int $uid, int $asset, int $expires): string {
    $data = "$uid.$asset.$expires";
    return $data . '.' . hash_hmac('sha256', 'hs-early-download|' . $data, csrf_secret());
}
function early_download_ticket(string $ticket): ?array {
    if (!preg_match('/^(\d+)\.(\d+)\.(\d+)\.([a-f0-9]{64})$/D', $ticket, $m)) return null;
    $uid = (int)$m[1]; $asset = (int)$m[2]; $expiry = (int)$m[3];
    if ($expiry < time() || $expiry > time() + 900 || !hash_equals(early_sign($uid, $asset, $expiry), $ticket)) return null;
    return [$uid, $asset];
}
function api_early_release(array $in): never {
    $u = api_user($in);
    if (!early_allowed($u)) api_ok(['available' => false]);
    $r = early_release();
    if (!$r) api_ok(['available' => false]);
    $assets = [];
    foreach (EARLY_PACKAGES as $name) {
        $assets[] = ['name' => $name, 'browser_download_url' => early_url('early_download', [
            'ticket' => early_sign((int)$u['id'], (int)$r['assets'][$name], time() + 900)])];
    }
    api_ok(['available' => true, 'tag_name' => $r['version'], 'public_at' => $r['public_at'], 'assets' => $assets]);
}
function page_early_download(): void {
    header('Cache-Control: no-store');
    header('Referrer-Policy: no-referrer');
    header('X-Content-Type-Options: nosniff');
    $ticket = early_enabled() ? early_download_ticket((string)($_GET['ticket'] ?? '')) : null;
    if (!$ticket) { http_response_code(403); exit; }
    [$uid, $asset] = $ticket;
    $u = q(API_USER . 'WHERE u.id = ?', [$uid])->fetch();
    $r = early_release();
    if (!$u || !early_allowed($u) || !$r || !in_array($asset, array_map('intval', array_intersect_key($r['assets'], array_flip(EARLY_PACKAGES))), true)) {
        http_response_code(403); exit;
    }
    // Never relay the GitHub credential. Only the time-limited GitHub asset URL may be returned.
    [$status, $body, $location] = early_http('https://api.github.com/repos/' . EARLY_REPO . '/releases/assets/' . $asset, early_github_headers('application/octet-stream'));
    $host = strtolower((string)parse_url($location, PHP_URL_HOST));
    if ($status === 302 && str_starts_with($location, 'https://') && (str_ends_with($host, '.githubusercontent.com') || $host === 'github.com')) {
        header('Location: ' . $location, true, 302); exit;
    }
    // GitHub sometimes streams small assets such as the checksums directly.
    if ($status === 200 && $asset === (int)$r['assets']['SHA256SUMS']) {
        header('Content-Type: text/plain'); echo $body; exit;
    }
    http_response_code(503);
}
