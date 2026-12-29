// Nachgestelltes Forum für tests/konto.sh: dieselbe Schnittstelle wie forum/app/controllers/api.php,
// alles nur im Speicher. Aufruf: node tests/forum.mjs <Port>
import http from 'http'; import crypto from 'crypto';
let nextUser = 1;
const users = [], threads = [], log = [], tokens = new Map(), tickets = new Map(), key = () => crypto.randomBytes(32).toString('hex');
const no = (code, fehler) => ({ ok: false, code, fehler });
const konto = u => ({ id: u.id, name: u.name, rolle: u.id === 1 ? 'admin' : u.mod ? 'moderator' : 'mitglied' });
const enter = u => { const token = key(); tokens.set(token, u); return { ok: true, token, konto: konto(u) }; };
const find = n => users.find(u => [u.name, u.email].includes(n));
const mine = (d, f) => !tokens.has(d.token) ? no('abgemeldet', 'Du bist nicht mehr angemeldet.')
  : tokens.get(d.token).ban ? no('gesperrt', 'Dieses Konto ist gesperrt. Grund: ' + tokens.get(d.token).ban) : f(tokens.get(d.token));
const now = () => Date.now() / 1000 | 0;
threads.push({ id: 1, forum: 1, titel: 'Version 9.9.9: Test', von: 'Hijacked Ship', zeit: now(), fest: false, zu: false, stand: '',
  posts: [{ id: 1, von: 'Hijacked Ship', rolle: 'mitglied', zeit: now(), text: 'Neu\n• Papageien', bild: false, wartet: false }] });
const chief = (d, f) => mine(d, me => me.id !== 1 ? no('rechte', 'Dafür fehlen dir die Rechte.') : f(users.find(u => u.id === d.konto)));
const api = {
  info: () => ({ ok: true, registrierung: true, min: 3, max: 24 }),
  registrieren(d) {
    if (find(d.username) || find(d.email)) return no('eingabe', 'Dieser Benutzername ist schon vergeben.');
    if (d.password.length < 8 || !d.terms) return no('eingabe', 'Das Passwort muss mindestens 8 Zeichen lang sein.');
    users.push({ id: nextUser++, name: d.username, email: d.email, password: d.password });
    return enter(users.at(-1));
  },
  einloggen: d => find(d.username)?.ban ? no('gesperrt', 'Dieses Konto ist gesperrt. Grund: ' + find(d.username).ban) : find(d.username)?.password === d.password ? enter(find(d.username)) : no('falsch', 'Benutzername oder Passwort ist falsch.'),
  ich: d => mine(d, u => ({ ok: true, konto: konto(u) })),
  ausloggen: d => { tokens.delete(d.token); return { ok: true }; },
  ticket: d => mine(d, u => { const ticket = key(); tickets.set(ticket, u); return { ok: true, ticket }; }),
  pruefen(d) { const u = tickets.get(d.ticket); tickets.delete(d.ticket); return u ? { ok: true, konto: konto(u) } : no('ticket', 'Diese Anmeldung ist abgelaufen.'); },
  foren: d => mine(d, () => ({ ok: true, neu: { id: 1, titel: threads[0].titel, zeit: now() }, foren: [[1, 'Ankündigungen', false], [2, 'Fehler melden', true]].map(([id, titel, fehler]) => ({ id, titel, text: '', fehler, schreiben: fehler })) })),
  themen: d => mine(d, () => ({ ok: true, seite: 1, seiten: 1, themen: threads.filter(t => t.forum === d.forum).map(t => ({ ...t, antworten: t.posts.length - 1 })) })),
  thema: d => mine(d, u => ({ ok: true, seite: 1, seiten: 1, thema: { ...threads[d.thema - 1], schreiben: true, moderieren: u.id === 1, loeschen: u.id === 1 }, beitraege: threads[d.thema - 1].posts })),
  schreiben: d => mine(d, u => {
    if (d.titel.length < 3) return no('eingabe', 'Der Titel muss zwischen 3 und 160 Zeichen lang sein.');
    threads.push({ id: threads.length + 1, forum: d.forum, titel: d.titel, von: u.name, zeit: now(), fest: false, zu: false, stand: '', posts: [] });
    api.antworten({ ...d, thema: threads.length });
    return { ok: true, thema: threads.length };
  }),
  antworten: d => mine(d, u => { threads[d.thema - 1].posts.push({ id: 1, von: u.name, rolle: konto(u).rolle, zeit: now(), text: d.text, bild: false, wartet: false }); return { ok: true }; }),
  stand: d => mine(d, () => { threads[d.thema - 1].stand = d.stand; return { ok: true }; }),
  mitglieder: d => mine(d, () => ({ ok: true, seite: 1, seiten: 1, tage: 0, mitglieder: users.filter(u => d.filter !== 'gesperrt' || u.ban)
    .filter(u => !d.suche || u.name.includes(d.suche) || d.ids.includes(u.id)).map(u => ({ ...konto(u), zuletzt: now(), gesperrt: !!u.ban, bis: 0, grund: u.ban || '', sperrer: '',
      darf_loeschen: u.id > 1 && tokens.get(d.token)?.id === 1, darf_rang: u.id > 1 && !u.ban, darf_sperren: u.id > 1 && !u.ban, darf_entsperren: !!u.ban })) })),
  rang: d => chief(d, u => { u.mod = d.moderator; log.unshift({ zeit: now(), von: 'Chef', was: u.name + ' Rang' }); return { ok: true }; }),
  sperren: d => chief(d, u => { u.ban = d.grund || 'keiner'; log.unshift({ zeit: now(), von: 'Chef', was: u.name + ' gesperrt' }); return { ok: true }; }),
  entsperren: d => chief(d, u => { u.ban = ''; return { ok: true }; }),
  protokoll: d => mine(d, () => ({ ok: true, seite: 1, seiten: 1, eintraege: log })),
  konto_loeschen: d => chief(d, u => {
    if (!u || u.id === 1 || d.bestaetigung !== u.name) return no('eingabe', 'Dieses Konto darf nicht gelöscht werden.');
    for (const [k,v] of tokens) if (v === u) tokens.delete(k);
    for (const [k,v] of tickets) if (v === u) tickets.delete(k);
    users.splice(users.indexOf(u), 1);
    log.unshift({ zeit: now(), von: 'Chef', was: 'Spielerkonto #' + u.id + ' gelöscht' });
    return { ok: true };
  }),
  konten: d => ({ ok: true, konten: d.ids.map(id => { const u = users.find(v => v.id === id); return u ? { ...konto(u), gesperrt: !!u.ban } : { id, name: '', rolle: '', gesperrt: true, geloescht: true }; }) }),
};
http.createServer((q, r) => {
  let body = '';
  q.on('data', d => body += d).on('end', () => {
    const f = q.url.startsWith('/forum/index.php?p=api&do=') && api[q.url.split('do=')[1]];
    r.setHeader('Content-Type', 'application/json');
    r.end(JSON.stringify(f ? f(JSON.parse(body)) : no('unbekannt', 'Diese Funktion gibt es nicht.')));
  });
}).listen(Number(process.argv[2]), '127.0.0.1');
