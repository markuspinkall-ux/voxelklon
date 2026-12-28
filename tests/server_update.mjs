// Prüft server.js mit einem nachgestellten GitHub: Erstinstallation, Spiel läuft, Update wartet auf Spieler,
// Update wird eingespielt, falsche Prüfsumme wird abgelehnt. Aufruf nach tools/paket.sh: node tests/server_update.mjs
// Mit ALT=<Ordner> beginnt der Test mit einem älteren Serverprogramm aus diesem Ordner.
import http from 'http'; import fs from 'fs'; import os from 'os'; import path from 'path'; import { spawn } from 'child_process';
const root = path.resolve(import.meta.dirname, '..'), paket = path.join(root, 'build/paket');
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'destroy-all-')), PORT = 25100 + Math.floor(Math.random() * 500), GH = PORT + 1000;
let tags = ['v0.1.0'], fails = 0;
const check = (ok, t) => { console.log((ok ? 'ok      ' : 'FEHLER  ') + t); if (!ok) fails++; };
http.createServer((q, r) => {
  if (q.url.startsWith('/repos/')) return r.end(JSON.stringify(tags.map(t => ({ tag_name: t, draft: false, prerelease: false, assets: ['destroy-all-linux.tar.gz', 'SHA256SUMS'].map(n => ({ name: n, browser_download_url: `http://127.0.0.1:${GH}/dl/${t}/${n}` })) })).concat([{ tag_name: 'latest', prerelease: true, assets: [] }])));
  const [, , t, n] = q.url.split('/');
  if (t === 'v0.1.2' && n === 'SHA256SUMS') return r.end('0'.repeat(64) + '  destroy-all-linux.tar.gz\n');
  fs.createReadStream(path.join(paket, n)).pipe(r);
}).listen(GH);
for (const f of ['server.js', 'index.html', 'start.sh', 'install.sh']) fs.copyFileSync(path.join(process.env.ALT || root, f), path.join(dir, f));
fs.appendFileSync(path.join(dir, 'server.js'), '\n// alt\n');   // damit sich das Serverprogramm selbst erneuert
let out = '', stop = false, child;
const run = () => { child = spawn('node', ['server.js'], { cwd: dir, env: { ...process.env, PORT, DESTROY_ALL_API: `http://127.0.0.1:${GH}`, DESTROY_ALL_PRUEFEN: '2', HIJACKED_SHIP_FORUM: 'aus' } }); for (const s of [child.stdout, child.stderr]) s.on('data', d => out += d); child.on('close', () => { if (!stop) setTimeout(run, 300); }); };
run();
const status = async () => { try { return await (await fetch(`http://127.0.0.1:${PORT}/status`)).json(); } catch { return {}; } };
const until = async (f, s) => { const e = Date.now() + s * 1000; while (Date.now() < e) { if (f(await status())) return true; await new Promise(r => setTimeout(r, 200)); } return false; };
check(await until(s => s.laeuft && s.version === 'v0.1.0' && s.spiel.phase === 'Gestrandet', 30), 'Erstinstallation, Spielserver läuft');
check(!fs.readFileSync(path.join(dir, 'server.js'), 'utf8').includes('// alt'), 'Serverprogramm hat sich selbst erneuert');
check((await (await fetch(`http://127.0.0.1:${PORT}/`)).text()).includes('Hijacked Ship'), 'Statusseite');
fs.writeFileSync(path.join(dir, 'data/server.cfg'), fs.readFileSync(path.join(dir, 'data/server.cfg'), 'utf8') + '; eigene Zeile\n');
const c = spawn('godot', ['--headless', '--path', root, '--', `--join=127.0.0.1:${PORT}`, '--name=Anna'], { stdio: 'ignore' });
check(await until(s => s.spiel?.spieler?.includes('Anna'), 25), 'Spielerin über Netzwerk beigetreten');
tags.push('v0.1.1');
check(await until(s => s.neueste === 'v0.1.1', 10), 'Update gefunden');
await new Promise(r => setTimeout(r, 5000));
let s = await status();
check(s.version === 'v0.1.0' && s.spiel.spieler.includes('Anna'), 'Update wartet, solange gespielt wird');
c.kill('SIGKILL');
check(await until(s => s.laeuft && s.version === 'v0.1.1' && s.spiel.phase, 60), 'Update eingespielt, nachdem alle weg sind');
check(fs.readFileSync(path.join(dir, 'data/server.cfg'), 'utf8').includes('eigene Zeile'), 'Einstellungen bleiben erhalten');
tags.push('v0.1.2');
await until(() => /Prüfsumme von v0.1.2 stimmt nicht/.test(out), 15);
s = await status();
check(/Prüfsumme von v0.1.2 stimmt nicht/.test(out) && s.version === 'v0.1.1' && s.laeuft, 'Beschädigtes Update wird abgelehnt, Server läuft weiter');
stop = true; child.kill('SIGTERM');
await new Promise(r => child.on('close', r));
if (fails) console.log(out);
fs.rmSync(dir, { recursive: true, force: true });
console.log(fails ? `${fails} Fehler` : 'alles bestanden');
process.exit(fails ? 1 : 0);
