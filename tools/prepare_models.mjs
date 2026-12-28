// Macht die Originalmodelle von Sketchfab spieltauglich (kleinere Texturen, weniger Dreiecke,
// passender Massstab, Ursprung am Boden). Die Originale liegen nicht im Repository.
//   npm i @gltf-transform/core @gltf-transform/extensions @gltf-transform/functions meshoptimizer sharp
//   node prepare_models.mjs <Ordner mit Originalen> <Zielordner> [Modell,Modell]
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { textureCompress, simplify, weld, prune, dedup, metalRough } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, dst, only] = process.argv.slice(2);
const want = n => !only || only.split(',').includes(n);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
await MeshoptSimplifier.ready;
const tex = (n, f = 'jpeg') => textureCompress({ encoder: sharp, targetFormat: f, resize: [n, n], quality: 86 });
const simp = (ratio, error) => simplify({ simplifier: MeshoptSimplifier, ratio, error });

// --- Matrizen, spaltenweise wie in glTF ---
const mul = (a, b) => { const o = Array(16).fill(0); for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let k = 0; k < 4; k++) o[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k]; return o; };
const apply = (m, p) => [0, 1, 2].map(r => m[r] * p[0] + m[4 + r] * p[1] + m[8 + r] * p[2] + m[12 + r]);
const rotN = (m, p) => { const q = [0, 1, 2].map(r => m[r] * p[0] + m[4 + r] * p[1] + m[8 + r] * p[2]); const l = Math.hypot(...q) || 1; return q.map(x => x / l); };
const inv = (m) => { // affin
  const [a, b, c, , d, e, f, , g, h, i, , x, y, z] = m;
  const A = e * i - f * h, B = f * g - d * i, C = d * h - e * g, det = a * A + b * B + c * C;
  const r = [A, c * h - b * i, b * f - c * e, 0, B, a * i - c * g, c * d - a * f, 0, C, b * g - a * h, a * e - b * d, 0].map(v => v / det);
  return [...r, -(r[0] * x + r[4] * y + r[8] * z), -(r[1] * x + r[5] * y + r[9] * z), -(r[2] * x + r[6] * y + r[10] * z), 1];
};
const tris = d => d.getRoot().listMeshes().flatMap(m => m.listPrimitives()).reduce((s, p) => s + p.getIndices().getCount() / 3, 0);
const strip = d => { for (const m of d.getRoot().listMaterials()) m.setNormalTexture(null); };
const save = async (d, n) => { d.getRoot().getAsset().generator = 'prepare_models.mjs (bearbeitet)'; await io.write(`${dst}/${n}.glb`, d); console.log(n, tris(d), 'Dreiecke'); };

// Statische Geometrie in eine flache Datei schreiben. parts: [{name, prims:[{prim, matrix, keep}], size}]
async function writeStatic(d, name, parts) {
  const buf = d.getRoot().listBuffers()[0], old = d.getRoot().listScenes()[0], oldNodes = old.listChildren();
  for (const part of parts) {
    const mesh = d.createMesh(part.name), done = [];
    for (const { prim, matrix, keep } of part.prims) {
      const P = prim.getAttribute('POSITION'), N = prim.getAttribute('NORMAL'), T = prim.getAttribute('TEXCOORD_0'), I = prim.getIndices().getArray(), C = prim.getAttribute('COLOR_0');
      const map = new Map(), pos = [], nor = [], uv = [], col = [], idx = [];
      for (let i = 0; i < I.length; i += 3) {
        const w = [0, 1, 2].map(k => apply(matrix, P.getElement(I[i + k], [])));
        if (keep && !keep(w)) continue;
        for (let k = 0; k < 3; k++) {
          const v = I[i + k];
          if (!map.has(v)) { map.set(v, pos.length / 3); pos.push(...w[k]); if (N) nor.push(...rotN(matrix, N.getElement(v, []))); if (T) uv.push(...T.getElement(v, [])); if (C) col.push(...C.getElement(v, []).slice(0, 3)); }
          idx.push(map.get(v));
        }
      }
      if (idx.length) done.push({ pos, nor, uv, col, idx, mat: prim.getMaterial() });
    }
    if (part.merge) { // Teile mit gleichem Material zusammenlegen
      const by = new Map();
      for (const q of done) {
        const o = by.get(q.mat); if (!o) { by.set(q.mat, q); continue; }
        const base = o.pos.length / 3;
        for (const k of ['pos', 'nor', 'uv', 'col']) for (const v of q[k]) o[k].push(v);
        for (const i of q.idx) o.idx.push(i + base);
      }
      done.splice(0, done.length, ...by.values());
    }
    const mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
    for (const q of done) for (let i = 0; i < q.pos.length; i++) { mn[i % 3] = Math.min(mn[i % 3], q.pos[i]); mx[i % 3] = Math.max(mx[i % 3], q.pos[i]); }
    // Ursprung: Stamm bei Bäumen, sonst Mitte. Unterkante auf 0.
    if (part.floor !== undefined) mn[1] = part.floor;
    const c = part.origin ? part.origin(done) : [(mn[0] + mx[0]) / 2, 0, (mn[2] + mx[2]) / 2];
    const s = part.scale ? part.scale(mn, mx) : 1;
    for (const q of done) {
      const f = q.pos.map((v, i) => (v - [c[0], mn[1], c[2]][i % 3]) * s);
      const p = d.createPrimitive().setMaterial(q.mat).setIndices(d.createAccessor().setType('SCALAR').setArray(new Uint32Array(q.idx)).setBuffer(buf));
      p.setAttribute('POSITION', d.createAccessor().setType('VEC3').setArray(new Float32Array(f)).setBuffer(buf));
      if (q.nor.length) p.setAttribute('NORMAL', d.createAccessor().setType('VEC3').setArray(new Float32Array(q.nor)).setBuffer(buf));
      if (q.uv.length) p.setAttribute('TEXCOORD_0', d.createAccessor().setType('VEC2').setArray(new Float32Array(q.uv)).setBuffer(buf));
      if (q.col.length) p.setAttribute('COLOR_0', d.createAccessor().setType('VEC3').setArray(new Float32Array(q.col)).setBuffer(buf));
      mesh.addPrimitive(p);
    }
    old.addChild(d.createNode(part.name).setMesh(mesh));
    console.log('  ', part.name, mx.map((v, i) => +((v - mn[i]) * s).toFixed(2)));
  }
  for (const a of d.getRoot().listAnimations()) { for (const x of [...a.listSamplers(), ...a.listChannels()]) x.dispose(); a.dispose(); }
  for (const s of d.getRoot().listSkins()) s.dispose();
  for (const n of oldNodes) n.dispose();
  for (const n of d.getRoot().listNodes()) if (!parts.some(p => p.name === n.getName())) n.dispose();
  await d.transform(prune(), dedup());
}
const meshNodes = d => d.getRoot().listNodes().filter(n => n.getMesh());
const prims = (n, extra = {}) => n.getMesh().listPrimitives().map(prim => ({ prim, matrix: n.getWorldMatrix(), ...extra }));

const rotY = a => { const c = Math.cos(a), s = Math.sin(a); return [c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1]; };
const rotX = a => { const c = Math.cos(a), s = Math.sin(a); return [1, 0, 0, 0, 0, c, s, 0, 0, -s, c, 0, 0, 0, 0, 1]; };
const rotZ = a => { const c = Math.cos(a), s = Math.sin(a); return [c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]; };
const scl = (x, y, z) => [x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0, 0, 0, 0, 1];
const turned = (d, m) => meshNodes(d).flatMap(n => prims(n)).map(p => ({ ...p, matrix: mul(m, p.matrix) }));
const reduce = async (d, goal, error = 0.02) => { await d.transform(weld()); if (tris(d) > goal) await d.transform(simp(goal / tris(d), error)); };
const plain = (d, rough = 0.95) => { strip(d); for (const m of d.getRoot().listMaterials()) { m.setMetallicRoughnessTexture(null).setOcclusionTexture(null).setMetallicFactor(0).setRoughnessFactor(rough); for (const e of m.listExtensions()) m.setExtension(e.extensionName, null); } };
// Farben eines Bildes ändern: f bekommt [r, g, b] von 0 bis 1
const recolor = async (t, n, f) => {
  const { data } = await sharp(t.getImage()).resize(n, n).removeAlpha().raw().toBuffer({ resolveWithObject: true });
  for (let i = 0; i < data.length; i += 3) f([data[i] / 255, data[i + 1] / 255, data[i + 2] / 255]).forEach((v, k) => { data[i + k] = Math.max(0, Math.min(255, v * 255)); });
  t.setImage(new Uint8Array(await sharp(data, { raw: { width: n, height: n, channels: 3 } }).jpeg({ quality: 88 }).toBuffer())).setMimeType('image/jpeg');
};
// Durchsichtige Bildteile bekommen die mittlere Farbe der sichtbaren, sonst wirken Blätter aus der Ferne weiss
const bleed = async d => {
  for (const t of d.getRoot().listTextures()) {
    const { data, info } = await sharp(t.getImage()).ensureAlpha().raw().toBuffer({ resolveWithObject: true }), c = [0, 0, 0]; let n = 0;
    for (let i = 0; i < data.length; i += 4) if (data[i + 3] > 200) { for (let k = 0; k < 3; k++) c[k] += data[i + k]; n++; }
    for (let i = 0; i < data.length; i += 4) { const a = Math.min(1, data[i + 3] / 200); for (let k = 0; k < 3; k++) data[i + k] = data[i + k] * a + c[k] / n * (1 - a); }
    t.setImage(new Uint8Array(await sharp(data, { raw: info }).png().toBuffer())).setMimeType('image/png');
  }
};
// Punkte im selben Rasterfeld verschmelzen und die Textur in Eckpunktfarben umrechnen. Ohne Nähte lässt sich viel stärker vereinfachen.
const fuse = async (d, cell) => {
  const mesh = d.getRoot().listMeshes()[0], p = mesh.listPrimitives()[0], P = p.getAttribute('POSITION').getArray(), I = p.getIndices().getArray(), n = P.length / 3;
  const T = p.getAttribute('TEXCOORD_0')?.getArray(), C = p.getAttribute('COLOR_0')?.getArray(), t = p.getMaterial().getBaseColorTexture(), lin = v => Math.pow(v / 255, 2.2);
  const img = T && await sharp(t.getImage()).removeAlpha().raw().toBuffer({ resolveWithObject: true });
  const X = p.getMaterial().getBaseColorTextureInfo()?.getExtension('KHR_texture_transform'), sx = X ? X.getScale() : [1, 1], ox = X ? X.getOffset() : [0, 0];
  const map = new Map(), id = new Uint32Array(n), pos = [], col = [], cnt = [];
  for (let i = 0; i < n; i++) {
    const v = [P[i * 3], P[i * 3 + 1], P[i * 3 + 2]], key = v.map(x => Math.round(x / cell)).join();
    let k = map.get(key); if (k === undefined) { k = cnt.length; map.set(key, k); cnt.push(0); pos.push(0, 0, 0); col.push(0, 0, 0); }
    let c = C ? [C[i * 3], C[i * 3 + 1], C[i * 3 + 2]] : null;
    if (T) { const { width: w, height: h } = img.info, x = Math.min(w - 1, Math.max(0, Math.floor((T[i * 2] * sx[0] + ox[0]) * w))), y = Math.min(h - 1, Math.max(0, Math.floor((T[i * 2 + 1] * sx[1] + ox[1]) * h))), o = (y * w + x) * 3; c = [0, 1, 2].map(q => lin(img.data[o + q])); }
    for (let q = 0; q < 3; q++) { pos[k * 3 + q] += v[q]; col[k * 3 + q] += c[q]; }
    cnt[k]++; id[i] = k;
  }
  for (let k = 0; k < cnt.length; k++) for (let q = 0; q < 3; q++) { pos[k * 3 + q] /= cnt[k]; col[k * 3 + q] /= cnt[k]; }
  const idx = []; for (let i = 0; i < I.length; i += 3) { const [a, b, c] = [id[I[i]], id[I[i + 1]], id[I[i + 2]]]; if (a !== b && b !== c && a !== c) idx.push(a, b, c); }
  const buf = d.getRoot().listBuffers()[0], A = (y, a) => d.createAccessor().setType(y).setArray(a).setBuffer(buf);
  p.setIndices(A('SCALAR', new Uint32Array(idx))).setAttribute('POSITION', A('VEC3', new Float32Array(pos))).setAttribute('COLOR_0', A('VEC3', new Float32Array(col))).setAttribute('NORMAL', null).setAttribute('TEXCOORD_0', null);
  p.getMaterial().setBaseColorTexture(null);
};
const smooth = d => { // weiche Normalen
  const p = d.getRoot().listMeshes()[0].listPrimitives()[0], P = p.getAttribute('POSITION').getArray(), I = p.getIndices().getArray(), N = new Float32Array(P.length);
  for (let i = 0; i < I.length; i += 3) {
    const [a, b, c] = [I[i] * 3, I[i + 1] * 3, I[i + 2] * 3], u = [0, 1, 2].map(k => P[b + k] - P[a + k]), v = [0, 1, 2].map(k => P[c + k] - P[a + k]);
    const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
    for (const o of [a, b, c]) for (let k = 0; k < 3; k++) N[o + k] += n[k];
  }
  for (let i = 0; i < N.length; i += 3) { const l = Math.hypot(N[i], N[i + 1], N[i + 2]) || 1; for (let k = 0; k < 3; k++) N[i + k] /= l; }
  p.setAttribute('NORMAL', d.createAccessor().setType('VEC3').setArray(N).setBuffer(d.getRoot().listBuffers()[0]));
};
const height = h => (a, b) => h / (b[1] - a[1]);
const longest = l => (a, b) => l / Math.max(b[0] - a[0], b[1] - a[1], b[2] - a[2]);

if (want('bamboo')) { // Bambus: 1,8 Mio. Dreiecke, Wurzelballen fällt weg. "near" und "far" für die Entfernung
  for (const [name, cell, goal, error] of [['bamboo', 0.004, 9000, 0.03], ['bamboo_far', 0.012, 2600, 0.06]]) {
    const d = await io.read(`${src}/bambu_kuning.glb`);
    await writeStatic(d, name, [{ name, merge: true, prims: meshNodes(d).flatMap(n => prims(n)).map(p => ({ ...p, keep: w => w.every(v => v[1] > -0.53) })), scale: height(4.2) }]);
    plain(d);
    for (const m of d.getRoot().listMaterials()) m.setDoubleSided(true);
    await fuse(d, cell);
    await reduce(d, goal, error);
    smooth(d);
    await d.transform(prune());
    await save(d, name);
  }
}
if (want('palm')) {
  const d = await io.read(`${src}/palmeira_palha_lp.glb`);
  await writeStatic(d, 'palm', [{ name: 'palm', prims: meshNodes(d).flatMap(n => prims(n)), scale: height(7.5), origin: q => { let x = 0, z = 0, c = 0; const lo = Math.min(...q.map(e => e.pos.reduce((m, v, i) => i % 3 === 1 ? Math.min(m, v) : m, 1e9))); for (const e of q) for (let i = 0; i < e.pos.length; i += 3) if (e.pos[i + 1] < lo + 25) { x += e.pos[i]; z += e.pos[i + 2]; c++; } return [x / c, 0, z / c]; } }]);
  plain(d);
  for (const m of d.getRoot().listMaterials()) m.setAlphaMode('MASK').setAlphaCutoff(0.35).setDoubleSided(true);
  await d.transform(tex(1024, 'png'), prune());
  await bleed(d);
  await save(d, 'palm');
}
if (want('grass')) {
  const d = await io.read(`${src}/grass.glb`);
  await d.transform(metalRough());
  await writeStatic(d, 'grass', [{ name: 'grass', prims: meshNodes(d).flatMap(n => prims(n)).filter(p => p.prim.getIndices().getCount() > 9), scale: height(1.05) }]);
  plain(d, 1);
  for (const m of d.getRoot().listMaterials()) m.setAlphaMode('MASK').setAlphaCutoff(0.35).setDoubleSided(true);
  await d.transform(tex(512, 'png'), prune());
  await bleed(d);
  await save(d, 'grass');
}
if (want('stone_pile')) {
  const d = await io.read(`${src}/stone_pile01.glb`);
  await writeStatic(d, 'stone_pile', [{ name: 'stone_pile', prims: meshNodes(d).flatMap(n => prims(n)), scale: (a, b) => 2.3 / Math.max(b[0] - a[0], b[2] - a[2]) }]);
  plain(d);
  await reduce(d, 3500);
  await d.transform(tex(1024), prune());
  await save(d, 'stone_pile');
}
if (want('pickaxe')) { // Stiel senkrecht, Spitze nach -Z, Ursprung am Griff
  const d = await io.read(`${src}/pickaxe_-_stone_ageprimal.glb`);
  await writeStatic(d, 'pickaxe', [{ name: 'pickaxe', prims: turned(d, rotX(0.72)), scale: height(0.85) }]);
  plain(d, 0.9);
  await reduce(d, 3000);
  await d.transform(tex(1024), prune());
  await save(d, 'pickaxe');
}
if (want('crab')) { // Farben stecken in den Eckpunkten
  const d = await io.read(`${src}/blue_crab.glb`);
  await writeStatic(d, 'crab', [{ name: 'crab', merge: true, prims: turned(d, rotY(0)), scale: (a, b) => 0.62 / (b[0] - a[0]) }]);
  plain(d, 0.55);
  await fuse(d, 0.0008);
  await reduce(d, 7000, 0.01);
  smooth(d);
  await d.transform(prune());
  await save(d, 'crab');
}
if (want('coconut')) {
  const d = await io.read(`${src}/coconut.glb`);
  await writeStatic(d, 'coconut', [{ name: 'coconut', prims: meshNodes(d).flatMap(n => prims(n)), scale: height(0.24) }]);
  plain(d, 0.8);
  await reduce(d, 700);
  await d.transform(tex(256), prune());
  await save(d, 'coconut');
}
if (want('campfire')) {
  const d = await io.read(`${src}/camp_fire.glb`);
  await writeStatic(d, 'campfire', [{ name: 'campfire', prims: meshNodes(d).flatMap(n => prims(n)), scale: (a, b) => 1.35 / (b[0] - a[0]) }]);
  plain(d);
  await reduce(d, 3500);
  await d.transform(tex(1024), prune());
  await save(d, 'campfire');
}
// Figuren: Sockel weg (Sandscheibe mit Steinen, Steuerrad), Blick nach -Z
for (const [file, name, drop, turn, h] of [['pirate', 'pirate', /^Material\.001$/, Math.PI, 2.35], ['chinese_pirate', 'pirate_b', /^(rock1|lambert1)$/, -Math.PI / 2, 2.3]]) {
  if (!want(name)) continue;
  const d = await io.read(`${src}/${file}.glb`);
  await writeStatic(d, name, [{ name, prims: turned(d, rotY(turn)).filter(p => !drop.test(p.prim.getMaterial().getName())), scale: height(h) }]);
  plain(d, 0.8);
  await reduce(d, 9000, 0.01);
  await d.transform(prune(), tex(1024));
  await save(d, name);
}
if (want('ship')) { // Einmaster aus dem grossen Schiff: nur Grossmast, keine Kanonen, kürzerer Rumpf, helles Holz und Segel
  const d = await io.read(`${src}/pirate_ship.glb`);
  const span = n => { const a = [9, 9, 9], b = [-9, -9, -9]; for (const { prim, matrix } of prims(n)) { const P = prim.getAttribute('POSITION'); for (let i = 0; i < P.getCount(); i++) apply(matrix, P.getElement(i, [])).forEach((v, k) => { a[k] = Math.min(a[k], v); b[k] = Math.max(b[k], v); }); } return [a, b]; };
  const S = scl(4.4, 3.7, 3.1), parts = { keel: [], hull: [], deck: [], mast: [], sail: [] };
  for (const n of meshNodes(d)) {
    const list = prims(n), mat = list[0].prim.getMaterial().getName(), name = n.getName(), [a, b] = span(n);
    if (mat === 'Cannon') continue;
    let to;
    if (mat === 'Material.002') to = a[2] > -0.55 && b[2] < 0 ? 'sail' : null;
    else if (mat === 'Upperr1') to = a[2] > -1.0 && b[2] < -0.02 ? 'mast' : null;
    else if (/^(UnderBoat|FrontPole|Cube\.077)/.test(name)) to = 'keel';
    else if (/^Plane\.001/.test(name)) to = 'hull';
    else to = mat === 'Main' && a[1] > 0.12 && b[2] > -1.8 ? null : 'deck';
    if (to) parts[to].push(...list.map(p => ({ ...p, matrix: mul(S, p.matrix) })));
  }
  const low = -0.93 * 3.7;
  await writeStatic(d, 'ship', Object.entries(parts).map(([name, prims]) => ({ name, merge: true, prims, origin: () => [0, 0, -0.35 * 3.1], floor: low })));
  plain(d, 0.9);
  for (const m of d.getRoot().listMaterials()) {
    const t = m.getBaseColorTexture(); if (!t) continue;
    const cloth = m.getName() === 'Material.002';
    m.setDoubleSided(true);
    await recolor(t, 1024, ([r, g, b]) => { const l = (r + g + b) / 3; if (cloth) { const v = 0.62 + Math.min(0.3, l * 1.6); return [v, v * 0.93, v * 0.78]; } const v = 0.16 + Math.pow(l, 0.75) * 0.85; return [v * 1.12 + (r - l) * 0.6, v * 0.82 + (g - l) * 0.6, v * 0.55 + (b - l) * 0.6]; });
  }
  await d.transform(weld(), prune(), dedup());
  await save(d, 'ship');
}
if (want('pistol')) { // Lauf nach -Z, Ursprung am Griff
  const d = await io.read(`${src}/pirate_gun_optimized_for_games.glb`);
  await writeStatic(d, 'pistol', [{ name: 'pistol', prims: turned(d, rotY(Math.PI / 2)), scale: (a, b) => 0.42 / (b[2] - a[2]) }]);
  strip(d);
  await reduce(d, 5000);
  await d.transform(tex(512), prune());
  await save(d, 'pistol');
}
if (want('pitcher')) {
  const d = await io.read(`${src}/old_pirate_pitcher.glb`);
  await writeStatic(d, 'pitcher', [{ name: 'pitcher', merge: true, prims: meshNodes(d).flatMap(n => prims(n)), scale: height(0.32) }]);
  plain(d, 0.45);
  await reduce(d, 5000, 0.02);
  for (const m of d.getRoot().listMaterials()) if (m.getBaseColorTexture()) await recolor(m.getBaseColorTexture(), 512, c => c.map(v => Math.pow(v, 0.7)));
  await d.transform(prune());
  await save(d, 'pitcher');
}
if (want('coins')) {
  const d = await io.read(`${src}/pirate_gold_coins_-_hand-painted.glb`);
  await writeStatic(d, 'coins', meshNodes(d).slice(0, 1).map(n => ({ name: 'coin', prims: prims(n), scale: longest(0.16) })));
  plain(d, 0.5);
  await d.transform(tex(256), prune());
  await save(d, 'coins');
}
if (want('flotsam')) { // Einzelteile aus der Sammlung „Pirate Ship Assets“, nach ihrer Lage auf dem Tisch getrennt
  const d = await io.read(`${src}/pirate_ship_assets.glb`), all = meshNodes(d).flatMap(n => prims(n));
  const cut = (name, f, scale) => ({ name, merge: true, scale, prims: all.map(p => ({ ...p, keep: w => w.every(v => f(v[0], v[2])) })) });
  await writeStatic(d, 'flotsam', [
    cut('crate', (x, z) => x < -0.33 && z > -1.41 && z < -0.54, longest(1.0)),
    cut('barrel', (x, z) => x > -1.05 && x < -0.2 && z > 1.4 && z < 2.35, height(0.95)),
    cut('rope', (x, z) => x > 0 && z > 1.2 && z < 2.6 && !(x > 0.9 && z > 2.45), longest(0.34)),
    cut('anchor', (x, z) => x > 0.2 && z > 2.45 && (z > 3.9 || x > 0.4) && !(x < 0.7 && z < 2.62), longest(2.2)),
  ]);
  plain(d, 0.85);
  await d.transform(weld(), tex(512), prune(), dedup());
  await save(d, 'flotsam');
}
if (want('house')) { // Bauteile aus der „Rustic Shelter House“: Das Original ist ein einziges Netz ohne Teile.
  // Deshalb werden gute Flächen (Wand, Boden, Dach, Tür, Pfosten) herausgeschnitten, auf ein Raster von 3 m gebracht und zu Bauteilen gefügt.
  const d = await io.read(`${src}/shelter.glb`), root = d.getRoot(), node = meshNodes(d)[0], prim = prims(node)[0].prim, M = node.getWorldMatrix(), mat = prim.getMaterial();
  const P = prim.getAttribute('POSITION'), N = prim.getAttribute('NORMAL'), T = prim.getAttribute('TEXCOORD_0'), I = prim.getIndices().getArray();
  const V = Array.from({ length: P.getCount() }, (_, i) => ({ p: apply(M, P.getElement(i, [])), n: rotN(M, N.getElement(i, [])), t: T.getElement(i, []) }));
  const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
  // Fläche ausschneiden. f: [rechts, oben, aussen], lo/hi in diesen Achsen. Ergebnis hat die Grösse w x h, Vorderseite bei z = 0
  const patch = (f, lo, hi, w, h, { depth = 1, goal = 700, all = false } = {}) => {
    const loc = v => ({ p: f.map(a => dot(a, v.p)), n: f.map(a => dot(a, v.n)), t: v.t }), out = { p: [], n: [], t: [], i: [] };
    const mix = (a, b, k) => ({ p: a.p.map((x, i) => x + (b.p[i] - x) * k), n: a.n.map((x, i) => x + (b.n[i] - x) * k), t: a.t.map((x, i) => x + (b.t[i] - x) * k) });
    for (let i = 0; i < I.length; i += 3) {
      let q = [0, 1, 2].map(k => loc(V[I[i + k]]));
      const u = [0, 1, 2].map(k => q[1].p[k] - q[0].p[k]), v = [0, 1, 2].map(k => q[2].p[k] - q[0].p[k]), nz = u[0] * v[1] - u[1] * v[0];
      if (!all && nz <= 0) continue;
      for (let k = 0; k < 3; k++) for (const [s, c] of [[1, lo[k]], [-1, -hi[k]]]) {
        const r = []; q.forEach((a, j) => { const b = q[(j + 1) % q.length], x = s * a.p[k] - c, y = s * b.p[k] - c; if (x >= 0) r.push(a); if ((x >= 0) !== (y >= 0)) r.push(mix(a, b, x / (x - y))); }); q = r; if (!q.length) break;
      }
      const o = out.p.length / 3; q.forEach(a => { out.p.push(...a.p); out.n.push(...a.n); out.t.push(...a.t); });
      for (let k = 1; k < q.length - 1; k++) out.i.push(o, o + k, o + k + 1);
    }
    const zs = out.p.filter((_, i) => i % 3 === 2).sort((a, b) => a - b), top = zs[Math.floor(zs.length * 0.97)], sx = w / (hi[0] - lo[0]), sy = h / (hi[1] - lo[1]), sz = depth * Math.min(sx, sy);
    for (let i = 0; i < out.p.length; i += 3) { out.p[i] = (out.p[i] - (lo[0] + hi[0]) / 2) * sx; out.p[i + 1] = (out.p[i + 1] - lo[1]) * sy; out.p[i + 2] = all ? (out.p[i + 2] - (lo[2] + hi[2]) / 2) * sz : Math.max(-0.09, Math.min(0.03, (out.p[i + 2] - top) * sz)); }
    // vereinfachen, Ränder bleiben stehen
    const seen = new Map(), same = Array.from({ length: out.p.length / 3 }, (_, i) => { const k = [...out.p.slice(i * 3, i * 3 + 3), ...out.t.slice(i * 2, i * 2 + 2)].map(v => Math.round(v * 5000)).join(); if (!seen.has(k)) seen.set(k, i); return seen.get(k); });
    out.i = out.i.map(i => same[i]);
    const [ix] = MeshoptSimplifier.simplifyWithAttributes(new Uint32Array(out.i), new Float32Array(out.p), 3, new Float32Array(out.t), 2, [1.5, 1.5], null, Math.min(goal * 3, out.i.length), 0.03, []);
    out.i = [...ix]; console.log('   Fläche', out.i.length / 3, 'Tiefe', zs[0]?.toFixed(3), top?.toFixed(3));
    return out;
  };
  const X = [1, 0, 0], Y = [0, 1, 0], Z = [0, 0, 1], neg = a => a.map(v => -v), sl = 41.2 * Math.PI / 180;
  const back = [neg(X), Y, neg(Z)], front = [X, Y, Z], up = [X, neg(Z), Y], slope = [neg(Z), [-Math.cos(sl), Math.sin(sl), 0], [Math.sin(sl), Math.cos(sl), 0]];
  const wall = (x0, x1, w, h, goal) => patch(back, [x0, 0.42, 0.2], [x1, 0.42 + 0.22 * Math.min(1, h / 2.6), 0.5], w, h, { goal });
  const post = patch(front, [0.29, 0.215, -0.06], [0.39, 0.35, 0.01], 0.26, 2.6, { all: true, goal: 160 });
  const at = (x, y, z, r = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]) => mul([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1], r);
  const both = (q, x, y, t = 0.07) => [[q, at(x, y, t)], [q, at(x, y, -t, rotY(Math.PI))]];
  const lie = rotZ(Math.PI / 2);   // Pfosten hinlegen
  const beam = (x, y, z, len, thick = 1) => [post, mul(at(x + len / 2, y, z), mul(lie, scl(thick, len / 2.6, thick)))];
  const pole = (x, y, z, len, thick = 1) => [post, mul(at(x, y, z), scl(thick, len / 2.6, thick))];
  const full = wall(-0.3, 0, 3, 2.6, 700), small = wall(-0.3, -0.215, 0.85, 2.6, 260), strip2 = wall(-0.3, -0.17, 1.3, 0.5, 160), low = wall(-0.3, -0.17, 1.3, 0.95, 260);
  const door = patch(front, [0.142, 0.42, 0.1], [0.232, 0.605, 0.335], 1.24, 2.06, { goal: 500 });
  const floor = patch(up, [-0.1, -0.1, -0.005], [0.26, 0.26, 0.06], 3, 3, { goal: 600, depth: 0.6 }), roof = patch(slope, [-0.24, 0.16, 0.64], [0.1, 0.5, 0.8], 3.1, 4.0, { goal: 1200 });
  const board = patch(up, [-0.1, -0.1, -0.005], [0.26, 0.0, 0.06], 1.35, 0.36, { goal: 40, depth: 0.6 });
  const frame = [pole(-1.5, 0, 0, 2.6), pole(1.5, 0, 0, 2.6), beam(0, 2.55, 0, 3, 0.8)];
  const sides = [...both(small, -1.075, 0), ...both(small, 1.075, 0), ...frame, pole(-0.68, 0, 0, 2.6, 0.7), pole(0.68, 0, 0, 2.6, 0.7)];
  const tilt = Math.atan2(2.1, 3), flat = rotX(-Math.PI / 2);
  const steps = Array.from({ length: 9 }, (_, i) => [board, mul(at(0, (i + 1) * 0.29, 1.53 - i * 0.32), flat)]);
  const parts = {
    h_floor: [[floor, mul(at(0, 0.1, 1.5), flat)], [floor, mul(at(0, -0.06, -1.5), rotX(Math.PI / 2))], beam(0, 0, 1.45, 3, 0.75), beam(0, 0, -1.45, 3, 0.75), [post, mul(rotY(Math.PI / 2), beam(0, 0, 1.45, 3, 0.75)[1])], [post, mul(rotY(Math.PI / 2), beam(0, 0, -1.45, 3, 0.75)[1])]],
    h_stilts: [-1.4, 1.4].flatMap(x => [-1.4, 1.4].map(z => pole(x, -2.4, z, 2.4))),
    h_wall: [...both(full, 0, 0), ...frame],
    h_doorway: [...sides, ...both(strip2, 0, 2.1)],
    Door: [[door, at(0.62, 0, 0.035)], [door, at(0.62, 0, -0.035, rotY(Math.PI))]],
    h_window: [...sides, ...both(low, 0, 0), ...both(strip2, 0, 2.1), beam(0, 0.95, 0, 1.4, 0.6), beam(0, 2.1, 0, 1.4, 0.6),
      // Fensterkreuz aus Leisten. Das Fenster im Original ist nur aufgemalt, hier schaut man hindurch. Ungleich dick, damit an den Kreuzungen nichts flackert
      pole(0, 0.95, 0, 1.15, 0.36), beam(0, 1.34, 0, 1.3, 0.28), beam(0, 1.72, 0, 1.3, 0.28)],
    // Unterkante vorn (+Z), steigt nach hinten auf 2,1 m
    h_roof: (() => { const R = mul(at(0, -0.17, 1.74), rotX(-(Math.PI / 2 - tilt))); return [[roof, mul(R, at(0, 0, 0.09))], [roof, mul(R, mul(at(0, 0, 0), rotY(Math.PI)))], ...[-1.4, 1.4].map(x => [post, mul(R, mul(at(x, 0, 0.02), scl(0.6, 3.95 / 2.6, 0.6)))])]; })(),
    h_stairs: [...steps, ...[-0.68, 0.68].map(x => [post, mul(at(x, 0, 1.5), mul(rotX(-(Math.PI / 2 - Math.atan2(2.6, 2.95))), scl(0.6, 3.9 / 2.6, 0.6)))])],
  };
  // Giebel: Wandfläche schräg beschnitten, hohe Seite bei -X
  const gable = (() => { const g = { p: [], n: [], t: [], i: [] }, q = wall(-0.3, 0, 3, 2.1, 900);
    const line = v => 2.1 * (0.5 - v.p[0] / 3) - v.p[1], get = i => ({ p: q.p.slice(i * 3, i * 3 + 3), n: q.n.slice(i * 3, i * 3 + 3), t: q.t.slice(i * 2, i * 2 + 2) });
    for (let i = 0; i < q.i.length; i += 3) { const s = [0, 1, 2].map(k => get(q.i[i + k])), r = []; s.forEach((a, j) => { const b = s[(j + 1) % 3], x = line(a), y = line(b); if (x >= 0) r.push(a); if ((x >= 0) !== (y >= 0)) { const k = x / (x - y); r.push({ p: a.p.map((v, m) => v + (b.p[m] - v) * k), n: a.n, t: a.t.map((v, m) => v + (b.t[m] - v) * k) }); } });
      const o = g.p.length / 3; r.forEach(a => { g.p.push(...a.p); g.n.push(...a.n); g.t.push(...a.t); }); for (let k = 1; k < r.length - 1; k++) g.i.push(o, o + k, o + k + 1); }
    return g; })();
  // Rückseite: gespiegelt statt gedreht, damit die Schräge passt
  parts.h_gable = [[gable, at(0, 0, 0.07)], [gable, mul(at(0, 0, -0.07), scl(1, 1, -1))], pole(-1.45, 0, 0, 2.1, 0.7), [post, mul(at(1.5, 0, 0), mul(rotZ(Math.PI / 2 - tilt), scl(0.6, 3.66 / 2.6, 0.6)))]];
  const scene = root.listScenes()[0], buf = root.listBuffers()[0], old = scene.listChildren();
  for (const [name, list] of Object.entries(parts)) {
    const p = [], n = [], t = [], idx = [];
    for (const [q, m] of list) {
      const o = p.length / 3, det = m[0] * (m[5] * m[10] - m[6] * m[9]) - m[4] * (m[1] * m[10] - m[2] * m[9]) + m[8] * (m[1] * m[6] - m[2] * m[5]), used = new Map();
      for (let i = 0; i < q.i.length; i += 3) for (const k of det < 0 ? [0, 2, 1] : [0, 1, 2]) { const v = q.i[i + k]; if (!used.has(v)) { used.set(v, o + used.size); p.push(...apply(m, q.p.slice(v * 3, v * 3 + 3))); n.push(...rotN(m, q.n.slice(v * 3, v * 3 + 3))); t.push(q.t[v * 2], q.t[v * 2 + 1]); } idx.push(used.get(v)); }
    }
    const A = (y, a) => d.createAccessor().setType(y).setArray(a).setBuffer(buf);
    scene.addChild(d.createNode(name).setMesh(d.createMesh(name).addPrimitive(d.createPrimitive().setMaterial(mat).setIndices(A('SCALAR', new Uint32Array(idx))).setAttribute('POSITION', A('VEC3', new Float32Array(p))).setAttribute('NORMAL', A('VEC3', new Float32Array(n))).setAttribute('TEXCOORD_0', A('VEC2', new Float32Array(t))))));
    console.log('  ', name, idx.length / 3, 'Dreiecke');
  }
  const kill = n => { n.listChildren().forEach(kill); n.dispose(); }; old.forEach(kill);
  plain(d, 0.95);
  mat.setDoubleSided(true);
  if (mat.getBaseColorTexture()) await recolor(mat.getBaseColorTexture(), 2048, c => c.map(v => Math.pow(v, 0.95)));
  // Scheibe als eigene Fläche, das Aussehen macht Catalog.scene
  const glass = d.createMaterial('glass').setBaseColorFactor([0.8, 0.92, 0.95, 0.15]).setAlphaMode('BLEND').setDoubleSided(true).setRoughnessFactor(0.05).setMetallicFactor(0);
  const G = (y, a) => d.createAccessor().setType(y).setArray(a).setBuffer(buf);
  scene.listChildren().find(n => n.getName() === 'h_window').getMesh().addPrimitive(d.createPrimitive().setMaterial(glass).setIndices(G('SCALAR', new Uint32Array([0, 1, 2, 0, 2, 3])))
    .setAttribute('POSITION', G('VEC3', new Float32Array([-0.64, 0.97, 0, 0.64, 0.97, 0, 0.64, 2.08, 0, -0.64, 2.08, 0]))).setAttribute('NORMAL', G('VEC3', new Float32Array([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1]))));
  await d.transform(weld(), prune(), dedup());
  await save(d, 'house');
}
if (want('desk')) { // nur der Tisch mit Kerze und Büchern, ohne Stuhl, Kettenhemd, Karte und Dolch
  const d = await io.read(`${src}/medieval_study_setup.glb`);
  await writeStatic(d, 'desk', [{ name: 'desk', prims: meshNodes(d).filter(n => /^Study_Setup2_(Table|Ignis|Book4|Aqua|Candle1)/.test(n.getName())).flatMap(n => prims(n)), scale: (a, b) => 1.7 / Math.max(b[0] - a[0], b[2] - a[2]) }]);
  plain(d, 0.9);
  await reduce(d, 6000, 0.01);
  await d.transform(tex(512), prune());
  await save(d, 'desk');
}
// Tiere im Wasser: Skelette fallen weg, das Schwimmen macht ein Shader. Kopf nach -Z, Ursprung in der Mitte
for (const [file, name, turn, len, goal] of [['great_white_shark', 'shark', rotY(Math.PI), 4.2, 3700], ['fish', 'fish', rotY(Math.PI / 2), 0.55, 1200], ['tuna_fish', 'tuna', rotY(Math.PI), 1.3, 3000],
  ['blue_whale', 'whale', rotY(Math.PI), 22, 2500], ['common_dolphin', 'dolphin', rotY(Math.PI), 2.3, 2800]]) {
  if (!want(name)) continue;
  const d = await io.read(`${src}/${file}.glb`);
  // Netze mit Skelett liegen in ihrer Ruhehaltung vor, dafür zählt die Lage des Knotens nicht
  const list = meshNodes(d).filter(n => name !== 'whale' || n.getSkin()).flatMap(n => prims(n).map(p => ({ ...p, matrix: mul(turn, n.getSkin() ? scl(1, 1, 1) : n.getWorldMatrix()) })));
  await writeStatic(d, name, [{ name, merge: true, prims: list.filter(p => name !== 'tuna' || p.prim.getIndices().getCount() > 3000), scale: longest(len) }]);
  plain(d, 0.5);
  await reduce(d, goal, 0.02);
  for (const m of d.getRoot().listMaterials()) m.setDoubleSided(true);
  await d.transform(tex(['shark', 'whale'].includes(name) ? 1024 : 512, ['shark', 'whale', 'dolphin'].includes(name) ? 'jpeg' : 'png'), prune());
  await save(d, name);
}
if (want('skull_big')) { // feinere Fassung für den Startbildschirm
  const d = await io.read(`${src}/pirate_skull.glb`);
  await writeStatic(d, 'skull_big', [{ name: 'skull', prims: meshNodes(d).flatMap(n => prims(n)), scale: height(2) }]);
  for (const m of d.getRoot().listMaterials()) m.setMetallicFactor(0);
  await reduce(d, 14000, 0.01);
  await d.transform(tex(1024), prune());
  await save(d, 'skull_big');
}
// Korallen: jede steht einzeln mit dem Ursprung am Boden
if (want('coral')) {
  const d = await io.read(`${src}/coral.glb`);
  await writeStatic(d, 'coral', [{ name: 'coral', merge: true, prims: meshNodes(d).flatMap(n => prims(n)), scale: height(1.3) }]);
  plain(d); await d.transform(tex(512), prune()); await save(d, 'coral');
}
if (want('coral_piece')) {
  const d = await io.read(`${src}/coral_piece.glb`);
  await writeStatic(d, 'coral_piece', [{ name: 'coral_piece', merge: true, prims: meshNodes(d).flatMap(n => prims(n)), scale: height(1.6) }]);
  plain(d); await reduce(d, 5000);
  await d.transform(tex(512, 'png'), prune()); await save(d, 'coral_piece');
}
if (want('corals')) {
  const d = await io.read(`${src}/corals.glb`);
  await writeStatic(d, 'corals', meshNodes(d).map((n, i) => ({ name: 'c' + i, prims: prims(n), scale: longest([1.2, 0.8, 0.9, 1.1, 0.9, 1.4, 0.9, 1.1][i] ?? 1) })));
  plain(d); await reduce(d, 9000);
  await d.transform(tex(512), prune()); await save(d, 'corals');
}
if (want('coral_tubes')) { // aus „Coral Verzuring Gezond“ nur die gelben Röhren, der Rest steckt schon in „Corals“
  const d = await io.read(`${src}/coral_verzuring_gezond.glb`);
  await writeStatic(d, 'coral_tubes', [{ name: 'coral_tubes', merge: true, prims: meshNodes(d).filter(n => /^Coral3_/.test(n.getName())).flatMap(n => prims(n)), scale: height(1.2) }]);
  plain(d); await reduce(d, 2000);
  await d.transform(tex(512), prune()); await save(d, 'coral_tubes');
}
if (want('coral_brain')) { // Scan mit 368.000 Dreiecken, die weisse Platte fällt weg
  const d = await io.read(`${src}/brain_coral.glb`);
  await writeStatic(d, 'coral_brain', [{ name: 'coral_brain', merge: true, prims: meshNodes(d).flatMap(n => prims(n)).filter(p => p.prim.getMaterial().getBaseColorTexture()), scale: longest(1.1) }]);
  plain(d);
  await fuse(d, 0.012); await reduce(d, 5000, 0.03); smooth(d);
  await d.transform(prune()); await save(d, 'coral_brain');
}
if (want('urchin')) {
  const d = await io.read(`${src}/spined_sea_coral.glb`);
  await writeStatic(d, 'urchin', [{ name: 'urchin', prims: meshNodes(d).flatMap(n => prims(n)), scale: longest(0.5) }]);
  plain(d, 0.6); await d.transform(tex(256), prune()); await save(d, 'urchin');
}
if (want('hammock')) { // hängt entlang X, Haken aussen, tiefster Punkt auf 0. Länge 3 m, das Spiel streckt sie auf den Wandabstand
  const d = await io.read(`${src}/hammock.glb`);
  await writeStatic(d, 'hammock', [{ name: 'hammock', merge: true, prims: meshNodes(d).flatMap(n => prims(n)), scale: (a, b) => 3 / (b[0] - a[0]) }]);
  plain(d); for (const m of d.getRoot().listMaterials()) m.setDoubleSided(true);
  await d.transform(tex(1024), prune()); await save(d, 'hammock');
}
if (want('chest')) { // Truhe und Deckel getrennt, geschnitten an der Fuge zwischen den Goldbändern. Beide Teile behalten denselben Ursprung
  const d = await io.read(`${src}/ornate_medieval_treasure_chest.glb`), seam = 0.075;
  const all = k => ({ prims: meshNodes(d).flatMap(n => prims(n, { keep: w => ((w[0][1] + w[1][1] + w[2][1]) / 3 > seam) === k })), origin: () => [0, 0, 0], floor: -0.4777, scale: () => 0.9 });
  await writeStatic(d, 'chest', [{ name: 'body', ...all(false) }, { name: 'lid', ...all(true) }]);
  plain(d, 0.7); for (const m of d.getRoot().listMaterials()) m.setDoubleSided(true);
  await reduce(d, 6000, 0.01);
  await d.transform(tex(1024), prune()); await save(d, 'chest');
}
if (want('spyglass')) { // die grosse Linse zeigt nach -Z
  const d = await io.read(`${src}/pirate_spyglass.glb`);
  await writeStatic(d, 'spyglass', [{ name: 'spyglass', merge: true, prims: turned(d, rotY(Math.PI)), scale: longest(0.55) }]);
  plain(d, 0.6); await reduce(d, 5000, 0.01);
  await d.transform(tex(512), prune()); await save(d, 'spyglass');
}
if (want('boat')) { // Fischerboot, Bug nach -Z
  const d = await io.read(`${src}/fishing_boat.glb`);
  await writeStatic(d, 'boat', [{ name: 'boat', merge: true, prims: turned(d, rotY(Math.PI)), scale: longest(4.2) }]);
  plain(d); await d.transform(tex(1024), prune()); await save(d, 'boat');
}
if (want('fern')) {
  const d = await io.read(`${src}/plant_bush.glb`);
  await writeStatic(d, 'fern', [{ name: 'fern', prims: meshNodes(d).flatMap(n => prims(n)), scale: (a, b) => 1.7 / (b[0] - a[0]) }]);
  plain(d, 1);
  for (const m of d.getRoot().listMaterials()) m.setAlphaMode('MASK').setAlphaCutoff(0.4).setDoubleSided(true);
  await d.transform(tex(512, 'png'), prune());
  await bleed(d);
  await save(d, 'fern');
}
if (want('wildgrass')) { // aus „Grass“ nur der einzelne Büschel, davon jeder siebte Halm, dafür breiter
  const d = await io.read(`${src}/grass_neu.glb`);
  await d.transform(metalRough(), weld());
  await writeStatic(d, 'wildgrass', [{ name: 'wildgrass', prims: meshNodes(d).filter(n => /^Grass1_/.test(n.getName())).flatMap(n => prims(n)), scale: height(0.9) }]);
  for (const p of d.getRoot().listMeshes().flatMap(m => m.listPrimitives())) {
    const I = p.getIndices().getArray(), P = p.getAttribute('POSITION').getArray(), up = Array.from({ length: P.length / 3 }, (_, i) => i);
    const find = i => { while (up[i] !== i) i = up[i] = up[up[i]]; return i; };
    for (let i = 0; i < I.length; i += 3) { up[find(I[i + 1])] = find(I[i]); up[find(I[i + 2])] = find(I[i]); }
    const no = new Map(), mid = []; for (let i = 0; i < up.length; i++) { const r = find(i); if (!no.has(r)) { no.set(r, no.size); mid.push([0, 0, 0]); } const m = mid[no.get(r)]; m[0] += P[i * 3]; m[1] += P[i * 3 + 2]; m[2]++; }
    const stay = i => no.get(find(i)) % 7 === 0;
    for (let i = 0; i < up.length; i++) { const m = mid[no.get(find(i))]; for (const [k, c] of [[0, m[0] / m[2]], [2, m[1] / m[2]]]) P[i * 3 + k] = c + (P[i * 3 + k] - c) * 1.5; }
    const idx = []; for (let i = 0; i < I.length; i += 3) if (stay(I[i])) idx.push(I[i], I[i + 1], I[i + 2]);
    console.log('   Halme', no.size, 'Dreiecke', idx.length / 3);
    p.getAttribute('POSITION').setArray(P); p.getIndices().setArray(new Uint32Array(idx));
  }
  plain(d, 1);
  for (const m of d.getRoot().listMaterials()) m.setAlphaMode('MASK').setAlphaCutoff(0.3).setDoubleSided(true);
  await d.transform(tex(256, 'png'), prune());
  await bleed(d);
  await save(d, 'wildgrass');
}
if (want('starfish')) {
  const d = await io.read(`${src}/starfish.glb`);
  await writeStatic(d, 'starfish', [{ name: 'starfish', prims: meshNodes(d).flatMap(n => prims(n)), scale: longest(0.4) }]);
  plain(d, 0.8); await reduce(d, 1200, 0.02);
  await d.transform(tex(256), prune()); await save(d, 'starfish');
}
if (want('seahorse')) {
  const d = await io.read(`${src}/seahorse_sf.glb`);
  await writeStatic(d, 'seahorse', [{ name: 'seahorse', merge: true, prims: meshNodes(d).flatMap(n => prims(n)), scale: height(0.45) }]);
  plain(d, 0.7); await reduce(d, 2500, 0.02);
  await d.transform(tex(512), prune()); await save(d, 'seahorse');
}
if (want('mermaid')) { // „Ocean's Blossom“, 978.000 Dreiecke
  const d = await io.read(`${src}/oceans_blossom.glb`);
  await writeStatic(d, 'mermaid', [{ name: 'mermaid', merge: true, prims: meshNodes(d).flatMap(n => prims(n)), scale: height(2.0) }]);
  plain(d, 0.55); await reduce(d, 16000, 0.02);
  await d.transform(tex(1024), prune()); await save(d, 'mermaid');
}
