// Macht die Originalmodelle von Sketchfab spieltauglich (kleinere Texturen, weniger Dreiecke,
// passender Massstab, Ursprung am Boden). Die Originale liegen nicht im Repository.
//   npm i @gltf-transform/core @gltf-transform/extensions @gltf-transform/functions meshoptimizer sharp
//   node prepare_models.mjs <Ordner mit Originalen> <Zielordner>
import { NodeIO, Document } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { textureCompress, simplify, weld, prune, dedup, metalRough, unpartition, mergeDocuments } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, dst] = process.argv.slice(2);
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
      const P = prim.getAttribute('POSITION'), N = prim.getAttribute('NORMAL'), T = prim.getAttribute('TEXCOORD_0'), I = prim.getIndices().getArray();
      const map = new Map(), pos = [], nor = [], uv = [], idx = [];
      for (let i = 0; i < I.length; i += 3) {
        const w = [0, 1, 2].map(k => apply(matrix, P.getElement(I[i + k], [])));
        if (keep && !keep(w)) continue;
        for (let k = 0; k < 3; k++) {
          const v = I[i + k];
          if (!map.has(v)) { map.set(v, pos.length / 3); pos.push(...w[k]); if (N) nor.push(...rotN(matrix, N.getElement(v, []))); if (T) uv.push(...T.getElement(v, [])); }
          idx.push(map.get(v));
        }
      }
      if (idx.length) done.push({ pos, nor, uv, idx, mat: prim.getMaterial() });
    }
    const mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
    for (const q of done) for (let i = 0; i < q.pos.length; i++) { mn[i % 3] = Math.min(mn[i % 3], q.pos[i]); mx[i % 3] = Math.max(mx[i % 3], q.pos[i]); }
    // Ursprung: Stamm bei Bäumen, sonst Mitte. Unterkante auf 0.
    const c = part.origin ? part.origin(done) : [(mn[0] + mx[0]) / 2, 0, (mn[2] + mx[2]) / 2];
    const s = part.scale ? part.scale(mn, mx) : 1;
    for (const q of done) {
      const f = q.pos.map((v, i) => (v - [c[0], mn[1], c[2]][i % 3]) * s);
      const p = d.createPrimitive().setMaterial(q.mat).setIndices(d.createAccessor().setType('SCALAR').setArray(new Uint32Array(q.idx)).setBuffer(buf));
      p.setAttribute('POSITION', d.createAccessor().setType('VEC3').setArray(new Float32Array(f)).setBuffer(buf));
      if (q.nor.length) p.setAttribute('NORMAL', d.createAccessor().setType('VEC3').setArray(new Float32Array(q.nor)).setBuffer(buf));
      if (q.uv.length) p.setAttribute('TEXCOORD_0', d.createAccessor().setType('VEC2').setArray(new Float32Array(q.uv)).setBuffer(buf));
      mesh.addPrimitive(p);
    }
    old.addChild(d.createNode(part.name).setMesh(mesh));
    console.log('  ', part.name, mx.map((v, i) => +((v - mn[i]) * s).toFixed(2)));
  }
  for (const a of d.getRoot().listAnimations()) a.dispose();
  for (const n of oldNodes) n.dispose();
  for (const n of d.getRoot().listNodes()) if (!parts.some(p => p.name === n.getName())) n.dispose();
  await d.transform(prune(), dedup());
}
const meshNodes = d => d.getRoot().listNodes().filter(n => n.getMesh());
const prims = (n, extra = {}) => n.getMesh().listPrimitives().map(prim => ({ prim, matrix: n.getWorldMatrix(), ...extra }));

// Gebäude als Basis: nur die Mauern behalten, vereinfachen, eigenes Kollisionsnetz dazu.
// turn dreht das Original gerade, center wird zum Ursprung, floor zur Bodenhöhe (alles im gedrehten Original).
// drop(x, y, z, flach) sagt, welche Dreiecke wegfallen: Boden, Umgebung, Bewuchs.
// Fundamente bleiben und verschwinden im Gelände.
async function writeBuilding(file, name, { scale, turn = 0, center, floor, drop, goal, texture }) {
  const c = Math.cos(turn), s = Math.sin(turn), R = [c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1], out = {};
  for (const part of ['view', 'col']) {
    const d = await io.read(`${src}/${file}.glb`);
    let gone = 0, low;
    const keep = w => {
      const a = w[1].map((v, i) => v - w[0][i]), b = w[2].map((v, i) => v - w[0][i]);
      const n = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
      const m = [0, 1, 2].map(k => (w[0][k] + w[1][k] + w[2][k]) / 3);
      const f = drop(m[0], Math.max(w[0][1], w[1][1], w[2][1]), m[2], Math.abs(n[1]) / (Math.hypot(...n) || 1));
      gone += f; return !f;
    };
    await writeStatic(d, name, [{ name: part === 'view' ? name : 'col-colonly', origin: () => [center[0], 0, center[1]], scale: a => { low = a[1]; return scale; },
      prims: meshNodes(d).flatMap(n => prims(n, { keep })).map(p => ({ ...p, matrix: mul(R, p.matrix) })) }]);
    for (const m of d.getRoot().listMaterials()) m.setMetallicRoughnessTexture(null).setMetallicFactor(0).setRoughnessFactor(0.95).setOcclusionTexture(null).setDoubleSided(true);
    if (part === 'col') for (const m of d.getRoot().listMeshes()) for (const p of m.listPrimitives()) { p.setAttribute('NORMAL', null); p.setAttribute('TEXCOORD_0', null); p.setMaterial(null); }
    await d.transform(prune(), weld());
    if (part === 'col') await d.transform(joinPrims());
    const n = tris(d);
    await d.transform(simplify({ simplifier: MeshoptSimplifier, ratio: Math.min(1, (part === 'view' ? goal : 7000) / n), error: part === 'view' ? 0.02 : 0.01 }));
    if (part === 'view') { await cropTextures(d); await d.transform(tex(texture)); }
    for (const node of d.getRoot().listNodes()) if (node.getMesh()) node.setTranslation([0, (low - floor) * scale - 0.04, 0]);
    console.log('  ', part, 'entfernt:', gone, 'Dreiecke, vorher', n, 'übrig', tris(d));
    out[part] = d;
  }
  const d = out.view;
  mergeDocuments(d, out.col);
  const [a, b] = d.getRoot().listScenes();
  for (const n of b.listChildren()) a.addChild(n);
  b.dispose();
  await d.transform(prune(), unpartition());
  await save(d, name);
}
// Texturen auf den Teil zuschneiden, den die übrig gebliebenen Dreiecke benutzen.
async function cropTextures(d) {
  for (const m of d.getRoot().listMaterials()) {
    const uv = d.getRoot().listMeshes().flatMap(q => q.listPrimitives()).filter(p => p.getMaterial() === m).map(p => p.getAttribute('TEXCOORD_0'));
    const lo = [1, 1], hi = [0, 0];
    for (const A of uv) for (let i = 0; i < A.getCount(); i++) A.getElement(i, []).forEach((v, k) => { lo[k] = Math.min(lo[k], v); hi[k] = Math.max(hi[k], v); });
    if (lo[0] < 0 || lo[1] < 0 || hi[0] > 1 || hi[1] > 1 || !uv.length) continue;
    for (let k = 0; k < 2; k++) { lo[k] = Math.max(0, lo[k] - 0.002); hi[k] = Math.min(1, hi[k] + 0.002); }
    console.log('   Textur', m.getName(), 'genutzt', lo.map(v => v.toFixed(2)), hi.map(v => v.toFixed(2)));
    for (const t of new Set([m.getBaseColorTexture(), m.getNormalTexture()].filter(Boolean))) {
      const img = sharp(t.getImage(), { limitInputPixels: false }), { width: w, height: h } = await img.metadata();
      const box = { left: Math.floor(lo[0] * w), top: Math.floor(lo[1] * h), width: Math.floor((hi[0] - lo[0]) * w), height: Math.floor((hi[1] - lo[1]) * h) };
      t.setImage(new Uint8Array(await img.extract(box).jpeg({ quality: 95 }).toBuffer())).setMimeType('image/jpeg');
    }
    for (const A of new Set(uv)) for (let i = 0; i < A.getCount(); i++) A.setElement(i, A.getElement(i, []).map((v, k) => (v - lo[k]) / (hi[k] - lo[k])));
  }
}
const joinPrims = () => d => { // ohne Attribute sind alle Teile gleich, also ein einziges Netz daraus machen
  const buf = d.getRoot().listBuffers()[0], mesh = d.getRoot().listMeshes()[0], pos = [], idx = [], map = new Map();
  for (const p of mesh.listPrimitives()) {
    const P = p.getAttribute('POSITION');
    for (const i of p.getIndices().getArray()) { const v = P.getElement(i, []), k = v.map(x => x.toFixed(4)).join(); if (!map.has(k)) { map.set(k, pos.length / 3); pos.push(...v); } idx.push(map.get(k)); }
    p.dispose();
  }
  mesh.addPrimitive(d.createPrimitive().setIndices(d.createAccessor().setType('SCALAR').setArray(new Uint32Array(idx)).setBuffer(buf)).setAttribute('POSITION', d.createAccessor().setType('VEC3').setArray(new Float32Array(pos)).setBuffer(buf)));
};
{ // Kirchenruine St. Anna. Tür nach +X, Türmitte bei z = 0.5
  const F = -0.3045;
  await writeBuilding('church', 'ruin_church', {
    scale: 17, center: [0, -0.5 / 17], floor: F, goal: 32000, texture: 2048,
    drop: (x, y, z) => y < -0.37 || (y < F + 0.012 && x > -0.45 && x < 0.36 && Math.abs(z) < 0.32),
  });
}
{ // Kirche von Kiltenanlea: 3D-Scan, daraus nur die vier Mauern. Tür nach +Z, Türmitte bei x = 0.5
  const T = Math.atan2(-0.20578, 0.9786), c = Math.cos(T), s = Math.sin(T);   // Mauerecke wird zum Nullpunkt
  const ox = -10.65 * c + -2.15 * s, oz = 10.65 * s + -2.15 * c;
  await writeBuilding('kilt', 'ruin_kiltenanlea', {
    scale: 1.25, turn: T, center: [ox + 10.73 - 0.4, oz + 4.2], floor: 0.15, goal: 45000, texture: 2048,
    drop: (x, y, z, flat) => {
      const u = x - ox, w = z - oz;
      if (u < -0.35 || u > 22 || w < -0.45 || w > 8.75) return true;                  // Umgebung
      if (flat > 0.6 && y < 0.4) return true;                                         // Grasboden an den Mauern
      if (Math.hypot(u - 3.7, w - 3.75) < 0.85) return true;                          // Busch im Innenraum
      const tomb = u < 3.9 && w < 3.4 && y < 1.5, ivy = u > 8 && w < 2.7 && y > 0.7;  // Grabsockel und Efeu gehören zur Mauer
      if (u > 1.6 && u < 19.95 && w > 1.55 && w < 6.85 && !tomb && !ivy) return true; // Innenraum
      return u > 9.9 && u < 11.55 && y < 0.35 && w > 6.8;                             // Türschwelle
    },
  });
}
{ // Stein
  const d = await io.read(`${src}/stone.glb`);
  await writeStatic(d, 'stone', [{ name: 'stone', prims: meshNodes(d).flatMap(n => prims(n)), scale: (a, b) => 1 / (b[0] - a[0]) }]);
  await d.transform(tex(512), weld(), simp(0.3, 0.02));
  await save(d, 'stone');
}
{ // Steinhaufen
  const d = await io.read(`${src}/pile.glb`);
  await writeStatic(d, 'pile', [{ name: 'rock', prims: meshNodes(d).flatMap(n => prims(n)), scale: (a, b) => 2.6 / Math.max(b[0] - a[0], b[2] - a[2]) }]);
  await d.transform(weld(), simp(0.03, 0.03), tex(1024));
  await save(d, 'rock');
}
{ // Wandteile
  const d = await io.read(`${src}/walls.glb`);
  const list = [['woodwall1', 'wall_a'], ['woodwall2', 'wall_b'], ['woodwall3', 'wall_c'], ['woodwall4', 'wall_d']];
  await writeStatic(d, 'found_walls', list.map(([a, b]) => ({ name: b, prims: prims(meshNodes(d).find(n => n.getName().startsWith(a))), scale: () => 0.0042 })));
  await d.transform(tex(1024));
  await save(d, 'found_walls');
}
{ // Drei Bäume, ohne Windanimation
  const d = await io.read(`${src}/tree.glb`);
  await d.transform(metalRough());
  strip(d);
  for (const m of d.getRoot().listMaterials()) {
    m.setMetallicRoughnessTexture(null).setMetallicFactor(0).setRoughnessFactor(1).setOcclusionTexture(null);
    if (m.getAlphaMode() !== 'OPAQUE') m.setAlphaMode('MASK').setAlphaCutoff(0.4);
    m.setDoubleSided(true);
  }
  const all = meshNodes(d).flatMap(n => prims(n));
  const cx = w => (w[0][0] + w[1][0] + w[2][0]) / 3;
  // Stämme finden: unterste Punkte der Rinde
  const bark = all.filter(p => p.prim.getMaterial().getName() === 'Bark');
  const low = [];
  for (const { prim, matrix } of bark) { const P = prim.getAttribute('POSITION'); for (let i = 0; i < P.getCount(); i++) { const w = apply(matrix, P.getElement(i, [])); if (w[1] < 4) low.push(w); } }
  low.sort((a, b) => a[0] - b[0]);
  const groups = [[low[0]]];
  for (const p of low.slice(1)) { const g = groups.at(-1); if (p[0] - g.at(-1)[0] > 20) groups.push([p]); else g.push(p); }
  const trunk = groups.map(g => [0, 1, 2].map(k => g.reduce((s, p) => s + p[k], 0) / g.length));
  console.log('   Stämme', trunk.map(t => t.map(v => +v.toFixed(1))));
  const nearest = x => trunk.reduce((b, t, i) => Math.abs(t[0] - x) < Math.abs(trunk[b][0] - x) ? i : b, 0);
  await writeStatic(d, 'trees', trunk.map((t, i) => ({ name: 'tree_' + 'abc'[i], origin: () => t, scale: (a, b) => [7.5, 6.5, 5.5][i] / (b[1] - a[1]), prims: all.map(p => ({ ...p, keep: w => nearest(cx(w)) === i })) })));
  await d.transform(tex(512, 'png'));
  await save(d, 'trees');
}
{ // Monster
  const d = await io.read(`${src}/monster.glb`);
  d.getRoot().listAnimations()[0].setName('run');
  await d.transform(weld(), simp(0.16, 0.02), tex(1024), prune());
  await save(d, 'monster');
}
{ // Boxer: Pose festhalten und das Skelett auf die benutzten Knochen kürzen
  const d = await io.read(`${src}/boxer.glb`);
  const root = d.getRoot(), anim = root.listAnimations()[0], t = 0;
  for (const c of anim.listChannels()) {
    const s = c.getSampler(), T = s.getInput().getArray(); let i = 0; while (i < T.length - 1 && T[i + 1] <= t) i++;
    const v = s.getOutput().getElement(i, []), n = c.getTargetNode();
    ({ translation: () => n.setTranslation(v), rotation: () => n.setRotation(v), scale: () => n.setScale(v) })[c.getTargetPath()]?.();
  }
  anim.dispose();
  const skin = root.listSkins()[0], joints = skin.listJoints(), ibm = skin.getInverseBindMatrices();
  const skinned = meshNodes(d).filter(n => n.getSkin()), loose = meshNodes(d).filter(n => !n.getSkin());
  const used = new Set();
  for (const n of skinned) for (const p of n.getMesh().listPrimitives()) {
    const J = p.getAttribute('JOINTS_0'), W = p.getAttribute('WEIGHTS_0');
    for (let i = 0; i < J.getCount(); i++) { const j = J.getElement(i, []), w = W.getElement(i, []); w.forEach((x, k) => x > 0 && used.add(j[k])); }
  }
  const short = n => n.getName().replace(/_\d+$/, '');
  const old = [...used].sort((a, b) => a - b), world = new Map(old.map(i => [i, joints[i].getWorldMatrix()])), byName = new Map(old.map(i => [short(joints[i]), i]));
  const at = n => world.get(byName.get(n)).slice(12, 15);
  const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (const n of skinned) for (const p of n.getMesh().listPrimitives()) {
    const P = p.getAttribute('POSITION'), J = p.getAttribute('JOINTS_0'), W = p.getAttribute('WEIGHTS_0');
    for (let i = 0; i < P.getCount(); i++) { const j = J.getElement(i, []), w = W.getElement(i, []), v = P.getElement(i, []), o = [0, 0, 0];
      w.forEach((x, k) => { if (x > 0) { const q = apply(world.get(j[k]), apply(ibm.getElement(j[k], []), v)); q.forEach((y, r) => o[r] += x * y); } });
      o.forEach((y, r) => { lo[r] = Math.min(lo[r], y); hi[r] = Math.max(hi[r], y); }); }
  }
  // Blickrichtung aus Schultern und Hüfte, danach schaut die Figur nach +Z
  const side = [0, 2].map(k => at('DEF-upper_arm.L')[k] - at('DEF-upper_arm.R')[k] + at('DEF-thigh.L')[k] - at('DEF-thigh.R')[k]);
  const yaw = Math.atan2(side[1], side[0]), s = 1.8 / (hi[1] - lo[1]), hip = at('DEF-spine');
  const C = mul([Math.cos(yaw) * s, 0, -Math.sin(yaw) * s, 0, 0, s, 0, 0, Math.sin(yaw) * s, 0, Math.cos(yaw) * s, 0, 0, 0, 0, 1], [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -hip[0], -lo[1], -hip[2], 1]);
  console.log('   Höhe', hi[1] - lo[1], 'Drehung', yaw * 180 / Math.PI, 'Knochen', old.length);
  const scene = root.listScenes()[0], top = d.createNode('boxer').setMatrix(C), fresh = new Map();
  const parentOf = (i) => {
    const n = short(joints[i]);
    const fixed = [[/^DEF-(thigh|pelvis)\.[LR]$/, 'DEF-spine'], [/^DEF-(shoulder|breast)\.[LR]$/, 'DEF-spine.003'], [/^DEF-upper_arm\.L$/, 'DEF-shoulder.L'], [/^DEF-upper_arm\.R$/, 'DEF-shoulder.R'], [/^DEF-(palm|thumb|f_).*\.L/, 'DEF-hand.L'], [/^DEF-(palm|thumb|f_).*\.R/, 'DEF-hand.R']];
    let p = joints[i].getParentNode();
    while (p) { const k = joints.indexOf(p); if (used.has(k)) return k; p = p.getParentNode(); }
    for (const [r, to] of fixed) if (r.test(n) && byName.has(to)) return byName.get(to);
    return n === 'DEF-spine' ? -1 : byName.get('DEF-spine.003');
  };
  for (const i of old) fresh.set(i, d.createNode(short(joints[i])));
  for (const i of old) {
    const p = parentOf(i);
    (p < 0 ? top : fresh.get(p)).addChild(fresh.get(i));
    fresh.get(i).setMatrix(p < 0 ? world.get(i) : mul(inv(world.get(p)), world.get(i)));
  }
  const buf = root.listBuffers()[0], sk = d.createSkin('boxer');
  for (const i of old) sk.addJoint(fresh.get(i));
  sk.setInverseBindMatrices(d.createAccessor().setType('MAT4').setArray(new Float32Array(old.flatMap(i => ibm.getElement(i, [])))).setBuffer(buf));
  const re = new Map(old.map((i, k) => [i, k]));
  for (const n of skinned) for (const p of n.getMesh().listPrimitives()) {
    const J = p.getAttribute('JOINTS_0'), A = new Uint8Array(J.getCount() * 4);
    for (let i = 0; i < J.getCount(); i++) J.getElement(i, []).forEach((x, k) => { A[i * 4 + k] = re.get(x) ?? 0; });
    p.setAttribute('JOINTS_0', d.createAccessor().setType('VEC4').setArray(A).setBuffer(buf));
    for (const a of ['TANGENT', 'TEXCOORD_1', 'TEXCOORD_2', 'TEXCOORD_3']) p.setAttribute(a, null);
  }
  const headI = byName.get('DEF-spine.006');
  const bits = loose.map(n => [n.getMesh(), mul(inv(world.get(headI)), n.getWorldMatrix())]);
  const meshes = skinned.map(n => n.getMesh());
  for (const n of scene.listChildren()) scene.removeChild(n);
  const keep = new Set([top, ...fresh.values()]);
  for (const n of root.listNodes()) if (!keep.has(n)) n.dispose();
  scene.addChild(top);
  meshes.forEach((m, i) => scene.addChild(d.createNode('Body' + i).setMesh(m).setSkin(sk)));
  bits.forEach(([m, M], i) => fresh.get(headI).addChild(d.createNode('Eyes' + i).setMesh(m).setMatrix(M)));
  for (const m of root.listMaterials()) { m.setExtension('KHR_materials_specular', null); m.setRoughnessFactor(Math.max(m.getRoughnessFactor(), 0.75)).setMetallicFactor(0).setMetallicRoughnessTexture(null); }
  skin.dispose();
  await d.transform(prune(), weld(), simp(0.4, 0.01), tex(1024), dedup());
  await save(d, 'boxer');
}
