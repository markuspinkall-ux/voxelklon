<?php
declare(strict_types=1);
require __DIR__ . '/../forum/app/controllers/early.php';
function check(bool $ok, string $msg): void {
    if (!$ok) throw new RuntimeException($msg);
    echo "OK: $msg\n";
}
$identity = ['data'=>['id'=>'a','relationships'=>['memberships'=>['data'=>[['type'=>'member','id'=>'m']]]]], 'included'=>[
    ['type'=>'member','id'=>'m','relationships'=>['campaign'=>['data'=>['id'=>'ship']]],
     'attributes'=>['patron_status'=>'active_patron','currently_entitled_amount_cents'=>100]]
]];
check(early_entitled($identity, 'ship'), 'active paid member of exact campaign');
check(!early_entitled($identity, 'other'), 'unrelated campaign denied');
$identity['included'][0]['attributes']['currently_entitled_amount_cents'] = 0;
check(!early_entitled($identity, 'ship'), 'free member denied');
$identity['included'][0]['attributes']['currently_entitled_amount_cents'] = 100;
$identity['included'][0]['attributes']['patron_status'] = 'declined_patron';
check(!early_entitled($identity, 'ship'), 'declined member denied');
$identity['included'][0]['attributes']['patron_status'] = 'active_patron';
$identity['data']['relationships']['memberships']['data'] = [];
check(!early_entitled($identity, 'ship'), 'unrelated included member denied');
check(!early_entitled(null, 'ship'), 'failed lookup denied');
$GLOBALS['config'] = ['early_access' => ['storage_key' => str_repeat('a',64)]];
if (function_exists('sodium_crypto_secretbox')) {
    $payload = ['access_token'=>'example','refresh_token'=>'example2'];
    $encrypted = early_encrypt($payload);
    check(early_decrypt($encrypted) === $payload, 'encrypted credential roundtrip');
    $raw = base64_decode($encrypted);
    $raw[strlen($raw)-1] = chr(ord($raw[strlen($raw)-1]) ^ 1);
    check(early_decrypt(base64_encode($raw)) === null, 'tampered credential denied');
}
