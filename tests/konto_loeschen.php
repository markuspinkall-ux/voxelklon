<?php
declare(strict_types=1);
// Nur gegen die frische, wegwerfbare MariaDB des CI-Jobs. Kein Produktionszugriff.
if (getenv('HS_TEST_DB') !== 'hijacked_test') {
    throw new RuntimeException('Nur die CI-Testdatenbank hijacked_test ist zulässig.');
}
$port = (int)getenv('HS_TEST_PORT');
if ($port < 1 || $port > 65535) { throw new RuntimeException('CI-Datenbankport fehlt.'); }
$pdo = new PDO('mysql:host=127.0.0.1;port=' . $port . ';dbname=hijacked_test;charset=utf8mb4', 'hijacked_test', (string)getenv('HS_TEST_PASSWORD'), [
    PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
    PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    PDO::ATTR_EMULATE_PREPARES => false,
]);
function db(): PDO { return $GLOBALS['pdo']; }
function q(string $sql, array $params = []): PDOStatement { $st = db()->prepare($sql); $st->execute($params); return $st; }
function current_user(): array { return ['id' => 1, 'username' => 'Admin']; }
function verify(bool $ok, string $label): void {
    if (!$ok) { throw new RuntimeException('FEHLER: ' . $label); }
    echo "ok $label\n";
}
require __DIR__ . '/../forum/app/controllers/api.php';
require __DIR__ . '/../forum/app/controllers/api_spiel.php';
$sql = preg_replace('/^--.*$/m', '', file_get_contents(__DIR__ . '/../forum/install/schema.sql'));
foreach (preg_split('/;\s*\n/', $sql) as $stmt) {
    if (trim($stmt) !== '') { db()->exec($stmt); }
}
foreach ([['Admin',1], ['ZweiterAdmin',1], ['Moderator',3], ['Spieler',4]] as [$name,$group]) {
    q('INSERT INTO users (username,email,password_hash,group_id) VALUES (?,?,?,?)', [$name, $name.'@example.test', password_hash('testpasswort', PASSWORD_DEFAULT), $group]);
}
game_tables();
api_tables();
q("INSERT INTO threads (forum_id,user_id,title,last_post_user_id) VALUES (1,4,'Thema',4)");
q("INSERT INTO posts (thread_id,user_id,body,ip) VALUES (1,4,'Öffentlicher Beitrag','192.0.2.1'),(1,1,'Antwort',NULL)");
q("INSERT INTO pm_conversations (user_a,user_b) VALUES (1,4)");
q("INSERT INTO pm_messages (conversation_id,sender_id,body) VALUES (1,4,'Privat')");
q("INSERT INTO avatars (user_id,bild,geaendert) VALUES (4,'test',1)");
q("INSERT INTO api_tokens (token_hash,user_id,used_at) VALUES (?,4,?)", [str_repeat('a',64), time()]);
q("INSERT INTO api_tickets (ticket_hash,user_id,expires_at) VALUES (?,4,?)", [str_repeat('b',64), time()+60]);
foreach ([[4,3,'Spieler'],[1,1,'Admin'],[2,1,'ZweiterAdmin'],[4,1,'Falsch']] as [$target,$actor,$confirmation]) {
    $rejected = false;
    try { delete_player_account($target,$actor,$confirmation); } catch (DomainException $e) { $rejected = true; }
    verify($rejected, 'unzulässige Löschung abgelehnt');
}
delete_player_account(4,1,'Spieler');
verify(!q('SELECT 1 FROM users WHERE id=4 OR username=? OR email=?', ['Spieler','Spieler@example.test'])->fetchColumn(), 'ursprüngliches Konto entfernt');
foreach (['api_tokens','api_tickets','avatars'] as $table) {
    verify((int)q("SELECT COUNT(*) FROM $table WHERE user_id=4")->fetchColumn() === 0, "$table gelöscht");
}
verify((int)q('SELECT COUNT(*) FROM pm_messages')->fetchColumn() === 0, 'private Nachrichten entfernt');
$p = q('SELECT p.*,u.username,u.password_hash FROM posts p JOIN users u ON u.id=p.user_id WHERE p.id=1')->fetch();
verify($p['body'] === 'Öffentlicher Beitrag' && $p['username'] === 'Gelöschtes Konto #4' && $p['password_hash'] === '' && $p['ip'] === null, 'Beitrag und nicht anmeldbarer Ersatzautor erhalten');
verify((int)q('SELECT user_id FROM posts WHERE id=2')->fetchColumn() === 1, 'Antwort des anderen Mitglieds erhalten');
verify((int)q('SELECT user_id FROM threads WHERE id=1')->fetchColumn() === (int)$p['user_id'], 'Themenautor angepasst');
verify((int)q('SELECT last_post_user_id FROM threads WHERE id=1')->fetchColumn() === (int)$p['user_id'], 'letzter Autor angepasst');
verify((int)q('SELECT COUNT(*) FROM mod_log')->fetchColumn() === 1, 'Löschung protokolliert');
q('INSERT INTO users (username,email,password_hash,group_id) VALUES (?,?,?,4)', ['Spieler','Spieler@example.test',password_hash('neuespasswort',PASSWORD_DEFAULT)]);
verify((int)db()->lastInsertId() !== 4, 'neues Konto bekommt eine neue ID');
echo "ERGEBNIS Konto-Datenbank: 0 Fehler\n";
