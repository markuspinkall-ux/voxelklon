// Hijacked Ship: Spielserver für Gibeon OS Server (Shop im Server Center) und andere Linux-Rechner.
// Holt das fertige Spiel aus den GitHub-Releases, startet es ohne Grafik, zeigt eine Statusseite
// und spielt neue Versionen ein, sobald niemand spielt. Braucht nur Node.js 18 oder neuer.
'use strict';
const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { spawn, execFileSync } = require('child_process');

const PORT = Number(process.env.PORT) || 24680;          // Statusseite: TCP, Spiel: UDP
const REPO = process.env.GITHUB_REPO || 'markuspinkall-ux/voxelklon';
const API = process.env.DESTROY_ALL_API || 'https://api.github.com';
const PRUEFEN = (Number(process.env.DESTROY_ALL_PRUEFEN) || 600) * 1000;
const HIER = __dirname;
const DATA = path.join(HIER, 'data');
const SPIELE = path.join(DATA, 'spiel');
const CFG = path.join(DATA, 'server.cfg');
const STATUS = path.join(DATA, 'status.json');
const VERSION = path.join(DATA, 'version.json');
const VORAB = path.join(DATA, 'vorab');
const PREVIEW_PORT = Number(process.env.HS_PREVIEW_PORT) || PORT + 1;
const GITHUB_TOKEN = process.env.HS_GITHUB_TOKEN || '';
// Diese Namen stammen vom Vorgänger „Destroy All“. Daran erkennen vorhandene Server ihr Update, deshalb bleiben sie.
const PAKET = 'destroy-all-linux.tar.gz', PROGRAMM = 'DestroyAll.x86_64';
const EIGENE = ['server.js', 'index.html', 'start.sh', 'install.sh'];

const lese = (p, sonst) => { try { return JSON.parse(fs.readFileSync(p, 'utf8')); } catch { return sonst; } };
const log = (...t) => console.log(new Date().toISOString().slice(0, 19).replace('T', ' '), ...t);
const schreibe = (p, inhalt, modus) => { fs.writeFileSync(p + '.neu', inhalt, { mode: modus }); fs.renameSync(p + '.neu', p); };

let preview = null, previewVersion = '', previewBusy = false;
let kind = null, start = 0, abstuerze = 0, beendet = false, wartet = null, meldung = 'Startet', neueste = null, beschaeftigt = false;

function vergleiche(a, b) {
  const [x, y] = [a, b].map(v => String(v).replace(/^v/, '').split('.').map(Number));
  for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0);
  return 0;
}

async function hole(url, secret = false, accept = '') {
  const headers = { 'User-Agent': 'destroy-all-server', Accept: accept || (url.startsWith(API) ? 'application/vnd.github+json' : '*/*') };
  if (secret) {
    if (!url.startsWith('https://api.github.com/') || API !== 'https://api.github.com') throw new Error('Vorab-API muss GitHub HTTPS sein');
    headers.Authorization = 'Bearer ' + GITHUB_TOKEN;
  }
  const r = await fetch(url, { headers, signal: AbortSignal.timeout(600000) });
  if (!r.ok) throw new Error(`${r.status} bei ${new URL(url).pathname}`);
  return r;
}

async function sucheRelease() {
  const liste = await (await hole(`${API}/repos/${REPO}/releases?per_page=30`)).json();
  const passend = liste.filter(r => !r.draft && !r.prerelease && /^v\d+\.\d+\.\d+$/.test(r.tag_name) && r.assets.some(a => a.name === PAKET));
  passend.sort((a, b) => vergleiche(b.tag_name, a.tag_name));
  return passend[0] || null;
}

async function installiere(rel, ordner = SPIELE, secret = false) {
  const v = rel.tag_name, datei = n => rel.assets.find(a => a.name === n);
  const asset = n => {
    const a = datei(n);
    if (!a) throw new Error('Paket fehlt: ' + n);
    return secret ? hole(`${API}/repos/${REPO}/releases/assets/${a.id}`, true, 'application/octet-stream') : hole(a.browser_download_url);
  };
  if (!datei('SHA256SUMS')) throw new Error(`Prüfsummen fehlen in ${v}`);
  log(`Lade ${v} …`);
  const summen = await (await asset('SHA256SUMS')).text();
  const soll = summen.split('\n').map(z => z.trim().split(/\s+\*?/)).find(z => z[1] === PAKET)?.[0];
  const inhalt = Buffer.from(await (await asset(PAKET)).arrayBuffer());
  if (!soll || crypto.createHash('sha256').update(inhalt).digest('hex') !== soll) throw new Error(`Prüfsumme von ${v} stimmt nicht`);
  const ziel = path.join(ordner, v), tmp = ziel + '.neu', archiv = path.join(ordner, PAKET);
  fs.mkdirSync(ordner, { recursive: true });
  fs.rmSync(tmp, { recursive: true, force: true });
  fs.mkdirSync(tmp, { recursive: true });
  fs.writeFileSync(archiv, inhalt);
  execFileSync('tar', ['-xzf', archiv, '-C', tmp, '--no-same-owner']);
  fs.unlinkSync(archiv);
  fs.chmodSync(path.join(tmp, PROGRAMM), 0o755);
  fs.rmSync(ziel, { recursive: true, force: true });
  fs.renameSync(tmp, ziel);
  log(`${v} liegt bereit.`);
}

function programm(v) { return path.join(SPIELE, v, PROGRAMM); }
function spieler() { return kind ? (lese(STATUS, {}).spieler || []).length : 0; }

function starteSpiel() {
  const v = lese(VERSION, {}).version;
  if (!v || !fs.existsSync(programm(v)) || kind || beendet) return;
  fs.rmSync(STATUS, { force: true });
  start = Date.now();
  meldung = `Läuft mit ${v}`;
  log(`Starte ${v} auf UDP-Port ${PORT}`);
  const childEnv = { ...process.env, HOME: path.join(DATA, 'home') };
  delete childEnv.HS_GITHUB_TOKEN;
  kind = spawn(programm(v), ['--headless', '--', '--server', `--config=${CFG}`, `--port=${PORT}`, `--status-file=${STATUS}`],
    { stdio: ['ignore', 'inherit', 'inherit'], env: childEnv });
  kind.on('error', e => log('Start fehlgeschlagen:', e.message));
  kind.on('close', code => {
    kind = null;
    if (beendet) return process.exit(0);
    if (wartet) { const f = wartet; wartet = null; return f(); }
    if (code === 75) { abstuerze = 0; meldung = "Neustart nach Server Reset"; log(meldung); setTimeout(starteSpiel, 1000); return; }
    abstuerze = Date.now() - start < 30000 ? abstuerze + 1 : 0;
    log(`Spielserver beendet (Code ${code}).`);
    const info = lese(VERSION, {});
    if (abstuerze >= 3 && info.vorher && fs.existsSync(programm(info.vorher))) {
      log(`${info.version} startet nicht, zurück zu ${info.vorher}.`);
      schreibe(VERSION, JSON.stringify({ ...info, version: info.vorher, vorher: null, kaputt: info.version }));
      abstuerze = 0;
    }
    meldung = 'Neustart nach einem Fehler';
    setTimeout(starteSpiel, Math.min(2000 * (abstuerze + 1), 30000));
  });
}

function halteAn() {
  return new Promise(fertig => { if (!kind) return fertig(); wartet = fertig; kind.kill('SIGTERM'); const k = kind; setTimeout(() => k.kill('SIGKILL'), 5000).unref(); });
}

async function aktualisiere() {
  if (beschaeftigt || beendet) return;
  beschaeftigt = true;
  try {
    const rel = await sucheRelease(), info = lese(VERSION, {});
    if (!rel) { if (!info.version) meldung = 'Noch keine Version veröffentlicht'; return; }
    neueste = rel.tag_name;
    if (neueste === info.kaputt || (info.version && vergleiche(neueste, info.version) <= 0)) return;
    if (!fs.existsSync(programm(neueste))) await installiere(rel);
    if (spieler() > 0) { log(`${neueste} wird eingespielt, sobald niemand mehr spielt.`); return; }
    await halteAn();
    // „sha“ zeigt das Server Center als Version an
    schreibe(VERSION, JSON.stringify({ sha: neueste, version: neueste, vorher: info.version || null }));
    abstuerze = 0;
    log(`Aktualisiert auf ${neueste}.`);
    for (const d of fs.readdirSync(SPIELE)) if (d !== neueste && d !== info.version) fs.rmSync(path.join(SPIELE, d), { recursive: true, force: true });
    if (ersetzeMich(neueste)) { log('Serverprogramm erneuert, Neustart.'); await stopPreview(); process.exit(0); }
  } catch (e) {
    log('Update nicht möglich:', e.message);
    if (!lese(VERSION, {}).version) meldung = 'Spiel konnte nicht geladen werden: ' + e.message;
  } finally {
    beschaeftigt = false;
    starteSpiel();
  }
}

// A separate, disposable test world on another UDP port. The public world's
// version, files, saves, status and restart logic are never changed by it.
async function stopPreview() {
  const child = preview;
  if (!child) return;
  await new Promise(resolve => {
    child.once('close', resolve);
    child.kill('SIGTERM');
    setTimeout(() => child.kill('SIGKILL'), 5000).unref();
  });
}
async function aktualisiereVorab() {
  if (!GITHUB_TOKEN || previewBusy || beendet || PREVIEW_PORT < 1 || PREVIEW_PORT > 65535 || PREVIEW_PORT === PORT) return;
  previewBusy = true;
  try {
    const list = await (await hole(`${API}/repos/${REPO}/releases?per_page=30`, true)).json();
    const now = Math.floor(Date.now() / 1000);
    const rel = list.filter(r => r.draft && /^v\d+\.\d+\.\d+$/.test(r.tag_name)
      && Number((r.body || '').match(/HS_EARLY_READY=(\d{10})/)?.[1] || 0) > now
      && r.assets.some(a => a.name === PAKET) && r.assets.some(a => a.name === 'SHA256SUMS'))
      .sort((a,b) => vergleiche(b.tag_name,a.tag_name))[0];
    if (!rel) { await stopPreview(); previewVersion = ''; return; }
    if (preview && previewVersion === rel.tag_name) return;
    const bin = path.join(VORAB, 'pakete', rel.tag_name, PROGRAMM);
    if (!fs.existsSync(bin)) await installiere(rel, path.join(VORAB, 'pakete'), true);
    if (beendet || Math.floor(Date.now()/1000) >= Number(rel.body.match(/HS_EARLY_READY=(\d{10})/)[1])) return;
    await stopPreview();
    if (beendet) return;
    // New separate world per release; no copied production save.
    const home = path.join(VORAB, 'welten', rel.tag_name);
    fs.mkdirSync(home, { recursive: true, mode: 0o700 });
    const env = { ...process.env, HOME: home, XDG_DATA_HOME: path.join(home, 'data') };
    delete env.HS_GITHUB_TOKEN;
    preview = spawn(bin, ['--headless', '--', '--server', '--preview-server', `--config=${CFG}`, `--port=${PREVIEW_PORT}`, `--status-file=${path.join(home, 'status.json')}`],
      { stdio: ['ignore', 'inherit', 'inherit'], env });
    previewVersion = rel.tag_name;
    preview.on('error', e => log('Vorabserver:', e.message));
    preview.on('close', () => { preview = null; });
    log(`Vorabserver ${previewVersion} auf UDP-Port ${PREVIEW_PORT}`);
  } catch (e) { log('Vorabserver nicht verfügbar:', e.message); }
  finally { previewBusy = false; }
}

// Auch dieses Programm kommt mit dem Paket. Systemd oder start.sh startet es danach neu.
function ersetzeMich(v) {
  let neu = false;
  for (const n of EIGENE) {
    const q = path.join(SPIELE, v, 'server', n), z = path.join(HIER, n);
    if (!fs.existsSync(q)) continue;
    const a = fs.readFileSync(q);
    if (fs.existsSync(z) && a.equals(fs.readFileSync(z))) continue;
    schreibe(z, a, n.endsWith('.sh') ? 0o755 : 0o644);
    if (n === 'server.js') neu = true;
  }
  return neu;
}

http.createServer((req, res) => {
  const url = (req.url || '/').split('?')[0];
  const kopf = { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' };
  if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405, kopf); return res.end(); }
  if (url === '/') {
    res.writeHead(200, { ...kopf, 'Content-Type': 'text/html; charset=utf-8' });
    return res.end(fs.readFileSync(path.join(HIER, 'index.html')));
  }
  if (url === '/status') {
    const s = kind ? lese(STATUS, {}) : {}, v = lese(VERSION, {}).version || null;
    res.writeHead(200, { ...kopf, 'Content-Type': 'application/json; charset=utf-8' });
    return res.end(JSON.stringify({ laeuft: !!kind, meldung, version: v, neueste, port: PORT, spiel: s,
      laden: v ? { windows: `https://github.com/${REPO}/releases/download/${v}/hijacked-ship-windows.zip`, linux: `https://github.com/${REPO}/releases/download/${v}/hijacked-ship-linux.tar.gz` } : null }));
  }
  res.writeHead(404, kopf); res.end('Nicht gefunden');
}).listen(PORT, () => log(`Statusseite auf Port ${PORT} (TCP)`));

for (const s of ['SIGTERM', 'SIGINT']) process.on(s, () => { beendet = true; if (preview) preview.kill('SIGTERM'); if (kind) kind.kill('SIGTERM'); else process.exit(0); setTimeout(() => process.exit(0), 5000).unref(); });

for (const d of [DATA, SPIELE, path.join(DATA, 'home')]) fs.mkdirSync(d, { recursive: true });
if (!fs.existsSync(CFG)) fs.writeFileSync(CFG, `; Einstellungen des Spielservers. Änderungen gelten nach einem Neustart des Dienstes.

[server]
name="Hijacked Ship"
; Leer lassen für einen offenen Server
password=""
; Spieler insgesamt, höchstens 48. Je Bündnis sind es bis zu 6
max_players=24
; Mitspielen geht nur mit einem Konto dieses Forums. Leer: das eingebaute, "aus": ohne Konten
forum=""
`, { mode: 0o600 });
starteSpiel();
aktualisiere();
setInterval(aktualisiere, PRUEFEN);
if (GITHUB_TOKEN) { aktualisiereVorab(); setInterval(aktualisiereVorab, 60000); }
