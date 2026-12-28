// Verschließt das offene Ende des Stollens mit Fels, der nach hinten ins Dunkle läuft. Das Höhlenmodell hat zwei
// offene Ränder: den Eingang bei z = 0 und das Ende bei x = 12, durch das man unter die Insel sehen konnte.
//   node close_mine.mjs <models/mine.glb>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';

const file = process.argv[2];
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(file), root = doc.getRoot();
if (root.listMaterials().some((m) => m.getName() === 'Ende')) throw new Error('schon verschlossen');
const node = root.listNodes().find((n) => n.getMesh()?.listPrimitives().some((p) => p.getMaterial().getName() === 'Material.001'));
const rock = node.getMesh().listPrimitives().find((p) => p.getMaterial().getName() === 'Material.001');
const pos = rock.getAttribute('POSITION'), idx = rock.getIndices();
const key = new Map(), P = [], id = [];
for (let i = 0; i < pos.getCount(); i++) {
	const v = pos.getElement(i, []), k = v.map((a) => a.toFixed(3)).join();
	if (!key.has(k)) { key.set(k, P.length); P.push(v); }
	id.push(key.get(k));
}
const edges = new Map();
for (let i = 0; i < idx.getCount(); i += 3) for (let k = 0; k < 3; k++) {
	const a = id[idx.getScalar(i + k)], b = id[idx.getScalar(i + ((k + 1) % 3))];
	if (a === b) continue;
	const q = Math.min(a, b) + '_' + Math.max(a, b);
	edges.set(q, [(edges.get(q)?.[0] ?? 0) + 1, a, b]);
}
function border(here) {
	const next = new Map();
	for (const [n, a, b] of edges.values()) if (n === 1 && here(P[a]) && here(P[b])) next.set(b, a);   // Gegenrichtung: so passt die Wicklung zum Fels
	const start = next.keys().next().value, loop = [start];
	for (let x = next.get(start); x !== start && loop.length < 999; x = next.get(x)) loop.push(x);
	if (loop.length !== next.size) throw new Error(`Rand nicht geschlossen: ${loop.length} von ${next.size}`);
	const rim = loop.map((i) => P[i]);
	return [rim, [0, 1, 2].map((a) => rim.reduce((s, v) => s + v[a], 0) / rim.length)];
}
const [rim, mid] = border((v) => v[0] > 11);
let seed = 11;
const rough = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647 - 0.5; };
// Ringe nach hinten: Tiefe, Größe, Helligkeit
const rings = [[0, 1, 1], [0.3, 0.93, 0.45], [0.7, 0.8, 0.12], [1.0, 0.55, 0.02], [1.12, 0.25, 0]].map(([d, s, l]) =>
	rim.map((v) => { const j = d ? 0.09 : 0; return { p: [d ? Math.max(v[0], mid[0]) + d + rough() * j : v[0], mid[1] + (v[1] - mid[1]) * s + rough() * j, mid[2] + (v[2] - mid[2]) * s + rough() * j], l }; }));
const V = [], C = [], I = [];
const add = (e) => { V.push(...e.p); C.push(e.l, e.l, e.l, 1); return V.length / 3 - 1; };
const n = rim.length, at = rings.map((r) => r.map(add)), tip = add({ p: [mid[0] + 1.15, mid[1], mid[2]], l: 0 });
for (let i = 0; i < n; i++) {
	const k = (i + 1) % n;
	for (let r = 0; r + 1 < at.length; r++) I.push(at[r][i], at[r][k], at[r + 1][i], at[r][k], at[r + 1][k], at[r + 1][i]);
	I.push(at.at(-1)[i], at.at(-1)[k], tip);
}
const buffer = root.listBuffers()[0];
const acc = (type, data) => doc.createAccessor().setType(type).setArray(data).setBuffer(buffer);
function build(name, V, I, C) {
	const N = new Float32Array(V.length);
	for (let i = 0; i < I.length; i += 3) {
		const [a, b, c] = [0, 1, 2].map((k) => V.slice(I[i + k] * 3, I[i + k] * 3 + 3));
		const u = [0, 1, 2].map((k) => b[k] - a[k]), w = [0, 1, 2].map((k) => c[k] - a[k]);
		const m = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
		for (const k of [0, 1, 2]) for (const q of [0, 1, 2]) N[I[i + k] * 3 + q] += m[q];
	}
	for (let i = 0; i < N.length; i += 3) { const l = Math.hypot(N[i], N[i + 1], N[i + 2]) || 1; for (const q of [0, 1, 2]) N[i + q] /= l; }
	const mat = doc.createMaterial(name).setMetallicFactor(0).setRoughnessFactor(1).setDoubleSided(true);
	const prim = doc.createPrimitive().setMaterial(mat).setIndices(acc('SCALAR', new Uint16Array(I))).setAttribute('POSITION', acc('VEC3', new Float32Array(V))).setAttribute('NORMAL', acc('VEC3', N));
	if (C) prim.setAttribute('COLOR_0', acc('VEC4', new Float32Array(C)));
	(node.getParentNode() ?? root.listScenes()[0]).addChild(doc.createNode(name).setMatrix(node.getMatrix()).setMesh(doc.createMesh(name).addPrimitive(prim)));
	console.log(name, I.length / 3, 'Dreiecke');
}
build('Ende', V, I, C);
// Am Eingang läuft ein Kragen hinter das Felsgestell, sonst bleiben dort schmale Schlitze
const [door, hub] = border((v) => v[2] > 0);
const V2 = [], I2 = [], m = door.length;
for (const [back, wide] of [[0, 1], [-0.9, 1.4]]) for (const v of door) V2.push(hub[0] + (v[0] - hub[0]) * wide, hub[1] + (v[1] - hub[1]) * wide, v[2] + back);
for (let i = 0; i < m; i++) {
	const k = (i + 1) % m;
	I2.push(i, m + i, k, k, m + i, m + k);
}
build('Kragen', V2, I2);
await io.write(file, doc);
