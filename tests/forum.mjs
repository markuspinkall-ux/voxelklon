// Nachgestelltes Forum für tests/konto.sh: dieselbe Schnittstelle wie app/controllers/api.php im Klassik Neo Forum,
// alles nur im Speicher. Aufruf: node tests/forum.mjs <Port>
import http from 'http'; import crypto from 'crypto';
const users = [], tokens = new Map(), tickets = new Map(), key = () => crypto.randomBytes(32).toString('hex');
const no = (code, fehler) => ({ ok: false, code, fehler });
const konto = u => ({ id: u.id, name: u.name, rolle: u.id === 1 ? 'admin' : 'mitglied' });
const enter = u => { const token = key(); tokens.set(token, u); return { ok: true, token, konto: konto(u) }; };
const find = n => users.find(u => [u.name, u.email].includes(n));
const mine = (d, f) => tokens.has(d.token) ? f(tokens.get(d.token)) : no('abgemeldet', 'Du bist nicht mehr angemeldet.');
const api = {
  info: () => ({ ok: true, registrierung: true, min: 3, max: 24 }),
  registrieren(d) {
    if (find(d.username) || find(d.email)) return no('eingabe', 'Dieser Benutzername ist schon vergeben.');
    if (d.password.length < 8 || !d.terms) return no('eingabe', 'Das Passwort muss mindestens 8 Zeichen lang sein.');
    users.push({ id: users.length + 1, name: d.username, email: d.email, password: d.password });
    return enter(users.at(-1));
  },
  einloggen: d => find(d.username)?.password === d.password ? enter(find(d.username)) : no('falsch', 'Benutzername oder Passwort ist falsch.'),
  ich: d => mine(d, u => ({ ok: true, konto: konto(u) })),
  ausloggen: d => { tokens.delete(d.token); return { ok: true }; },
  ticket: d => mine(d, u => { const ticket = key(); tickets.set(ticket, u); return { ok: true, ticket }; }),
  pruefen(d) { const u = tickets.get(d.ticket); tickets.delete(d.ticket); return u ? { ok: true, konto: konto(u) } : no('ticket', 'Diese Anmeldung ist abgelaufen.'); },
};
http.createServer((q, r) => {
  let body = '';
  q.on('data', d => body += d).on('end', () => {
    const f = q.url.startsWith('/forum/index.php?p=api&do=') && api[q.url.split('do=')[1]];
    r.setHeader('Content-Type', 'application/json');
    r.end(JSON.stringify(f ? f(JSON.parse(body)) : no('unbekannt', 'Diese Funktion gibt es nicht.')));
  });
}).listen(Number(process.argv[2]), '127.0.0.1');
