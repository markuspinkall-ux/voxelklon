// Macht aus der Engelstrompete (137.000 Dreiecke) einen Strauch in drei Stufen für nah, mittel und fern.
// Weniger, dafür größere Blätter ergeben dasselbe Bild. Alle Stufen teilen sich eine Textur und damit einen Zeichenaufruf.
//   node prepare_plants.mjs <trumpet.glb> <models>
import { NodeIO, Document } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
await MeshoptSimplifier.ready;
const doc = await io.read(src);

// Platz jeder Textur im gemeinsamen Bild: x, y, Breite, Höhe
const SIZE = 1024;
const PLACE = { leaf_01: [0, 0, 256, 512], leaf_02: [256, 0, 256, 512], leaf_03: [512, 0, 256, 512], flower_01: [0, 512, 256, 512], flower_02: [256, 512, 256, 512], bark: [512, 512, 128, 512], twig: [640, 512, 128, 512] };
const LEVELS = [
	{ leaves: 900, grow: 1.55, cuts: 2, flowers: 85, petals: 24, wood: 0.04 },
	{ leaves: 430, grow: 2.15, cuts: 1, flowers: 50, petals: 12, wood: 0.012 },
	{ leaves: 150, grow: 3.5, cuts: 1, flowers: 16, petals: 8, wood: 0 },
];

let seed = 7;
const rand = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
const mix = (list) => { for (let i = list.length - 1; i > 0; i--) { const k = Math.floor(rand() * (i + 1)); [list[i], list[k]] = [list[k], list[i]]; } return list; };

/** Zerlegt ein Netz in zusammenhängende Stücke: je Stück Ecken [x, y, z, u, v] und Dreiecke */
function pieces(node) {
	const p = node.getMesh().listPrimitives()[0], m = node.getWorldMatrix();
	const pos = p.getAttribute('POSITION'), uv = p.getAttribute('TEXCOORD_0'), idx = p.getIndices(), n = pos.getCount();
	const pts = Array.from({ length: n }, (_, i) => { const [x, y, z] = pos.getElement(i, []); return [0, 1, 2].map((r) => m[r] * x + m[4 + r] * y + m[8 + r] * z + m[12 + r]).concat(uv.getElement(i, [])); });
	const up = pts.map((_, i) => i), find = (i) => { while (up[i] !== i) i = up[i] = up[up[i]]; return i; }, same = new Map();
	pts.forEach((v, i) => { const k = v.slice(0, 3).map((a) => a.toFixed(4)).join(); if (same.has(k)) up[find(i)] = find(same.get(k)); else same.set(k, i); });
	for (let i = 0; i < idx.getCount(); i += 3) for (const k of [1, 2]) up[find(idx.getScalar(i + k))] = find(idx.getScalar(i));
	const all = new Map();
	for (let i = 0; i < idx.getCount(); i += 3) {
		const root = find(idx.getScalar(i));
		if (!all.has(root)) all.set(root, { pts: [], tris: [], at: new Map() });
		const c = all.get(root);
		for (let k = 0; k < 3; k++) {
			const v = pts[idx.getScalar(i + k)], key = v.map((a) => a.toFixed(4)).join();
			if (!c.at.has(key)) { c.at.set(key, c.pts.length); c.pts.push(v); }
			c.tris.push(c.at.get(key));
		}
	}
	return [...all.values()];
}

const parts = {};
for (const n of doc.getRoot().listNodes()) if (n.getMesh()) parts[n.getMesh().listPrimitives()[0].getMaterial().getName().replace('Brugmansia_', '')] = pieces(n);

const thin = (piece, want) => {
	const flat = new Float32Array(piece.pts.flatMap((v) => v.slice(0, 3)));
	const [tris] = MeshoptSimplifier.simplify(new Uint32Array(piece.tris), flat, 3, Math.min(piece.tris.length, Math.max(Math.round(want) * 3, 12)), 1.0, []);
	return { pts: piece.pts, tris: [...tris] };
};

const MID = [0, 2.1, 0];
function build(level) {
	const P = [], N = [], T = [], C = [], I = [];
	const corner = (v, n, name) => {
		const [x, y, w, h] = PLACE[name];
		const out = [v[0] - MID[0], (v[1] - MID[1]) * 1.3, v[2] - MID[2]], len = Math.hypot(...out) || 1;
		// Beleuchtet wird der Strauch als runder Busch, nicht jedes Blatt für sich. Innen ist er dunkler
		const soft = [0, 1, 2].map((a) => n[a] * 0.35 + (out[a] / len) * 0.75 + (a === 1 ? 0.35 : 0)), l = Math.hypot(...soft) || 1;
		const shade = Math.min(1, 0.32 + 0.68 * Math.min(1, len / 2.6) ** 1.5) * Math.min(1, 0.55 + v[1] * 0.16);
		P.push(v[0], v[1], v[2]); N.push(...soft.map((a) => a / l)); C.push(shade, shade, shade, 1);
		T.push((x + 1 + Math.min(1, Math.max(0, v[3])) * (w - 2)) / SIZE, (y + 1 + Math.min(1, Math.max(0, v[4])) * (h - 2)) / SIZE);
		return P.length / 3 - 1;
	};
	const cross = (a, b, c) => { const u = [0, 1, 2].map((k) => b[k] - a[k]), w = [0, 1, 2].map((k) => c[k] - a[k]); const n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]], l = Math.hypot(...n) || 1; return n.map((k) => k / l); };
	const all = ['leaf_01', 'leaf_02', 'leaf_03'].flatMap((k) => parts[k].map((c) => [k, c]));
	for (const [name, c] of mix(all).slice(0, level.leaves)) {
		const at = (u, v) => c.pts.reduce((a, b) => (Math.hypot(a[3] - u, a[4] - v) < Math.hypot(b[3] - u, b[4] - v) ? a : b));
		const stem = at(0.5, 0), rows = level.cuts === 2 ? [0, 0.5, 1] : [0, 1], ids = [];
		const n = cross(at(0, 0.5), at(1, 0.5), at(0.5, 1)).map((k, i, a) => (a[1] < 0 ? -k : k));
		for (const v of rows) for (const u of [0, 1]) { const q = at(u, v); ids.push(corner([0, 1, 2].map((k) => stem[k] + (q[k] - stem[k]) * level.grow).concat([u, v]), n, name)); }
		for (let r = 0; r + 1 < rows.length; r++) I.push(ids[r * 2], ids[r * 2 + 2], ids[r * 2 + 1], ids[r * 2 + 1], ids[r * 2 + 2], ids[r * 2 + 3]);
	}
	const solid = (c, name, tile) => {
		const top = c.pts.reduce((a, b) => (a[1] > b[1] ? a : b)), big = tile ? 1.35 : 1;
		for (let i = 0; i < c.tris.length; i += 3) {
			const v = [0, 1, 2].map((k) => c.pts[c.tris[i + k]]), n = cross(...v);
			const base = tile ? Math.floor((v[0][3] + v[1][3] + v[2][3]) / 3) : 0;   // die Blüte besteht aus fünf gleichen Bahnen
			I.push(...v.map((q) => corner([0, 1, 2].map((k) => top[k] + (q[k] - top[k]) * big).concat([q[3] - base, name === 'bark' ? 1 + q[4] / 3.63 : q[4]]), n, name)));
		}
	};
	const blooms = ['flower_01', 'flower_02'].flatMap((k) => parts[k].map((c) => [k, c]));
	for (const [name, c] of mix(blooms).slice(0, level.flowers)) solid(thin(c, level.petals), name, true);
	if (level.wood) for (const name of ['bark', 'twig']) for (const c of parts[name].sort((a, b) => b.tris.length - a.tris.length).slice(0, name === 'bark' ? 90 : 60 * (level.wood > 0.02))) solid(thin(c, Math.max(6, (c.tris.length / 3) * level.wood * 2)), name, false);
	return { P, N, T, C, I };
}

// Gemeinsames Bild. Hinter die Ränder der Blätter kommt Blattfarbe, sonst haben sie in der Ferne helle Säume
const atlas_raw = Buffer.alloc(SIZE * SIZE * 4);
for (let i = 0; i < atlas_raw.length; i += 4) atlas_raw.set([90, 106, 42, 0], i);
for (const m of doc.getRoot().listMaterials()) {
	const spot = PLACE[m.getName().replace('Brugmansia_', '')];
	if (!spot) continue;
	const [left, top, w, h] = spot;
	const px = await sharp(m.getBaseColorTexture().getImage()).resize(w, h, { fit: 'fill' }).ensureAlpha().raw().toBuffer();
	const sum = [0, 0, 0, 0];
	for (let i = 0; i < px.length; i += 4) if (px[i + 3] > 200) { sum[3]++; for (const k of [0, 1, 2]) sum[k] += px[i + k]; }
	for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
		const i = (y * w + x) * 4, to = ((top + y) * SIZE + left + x) * 4, a = px[i + 3] / 255;
		for (const k of [0, 1, 2]) atlas_raw[to + k] = Math.round(px[i + k] * a + (sum[k] / sum[3]) * (1 - a));
		atlas_raw[to + 3] = px[i + 3];
	}
}
const atlas = await sharp(atlas_raw, { raw: { width: SIZE, height: SIZE, channels: 4 } }).png().toBuffer();

const made = new Document(), buffer = made.createBuffer(), scene = made.createScene('bush');
const tex = made.createTexture('bush').setImage(new Uint8Array(atlas)).setMimeType('image/png');
const mat = made.createMaterial('bush').setBaseColorTexture(tex).setAlphaMode('MASK').setDoubleSided(true).setRoughnessFactor(0.9).setMetallicFactor(0);
LEVELS.forEach((level, i) => {
	const g = build(level);
	const acc = (type, data) => made.createAccessor().setType(type).setArray(data).setBuffer(buffer);
	const prim = made.createPrimitive().setMaterial(mat).setIndices(acc('SCALAR', new Uint32Array(g.I))).setAttribute('POSITION', acc('VEC3', new Float32Array(g.P)))
		.setAttribute('NORMAL', acc('VEC3', new Float32Array(g.N))).setAttribute('TEXCOORD_0', acc('VEC2', new Float32Array(g.T))).setAttribute('COLOR_0', acc('VEC4', new Float32Array(g.C)));
	scene.addChild(made.createNode('bush' + i).setMesh(made.createMesh('bush' + i).addPrimitive(prim)));
	console.log('bush' + i, g.I.length / 3, 'Dreiecke');
});
made.getRoot().getAsset().extras = { ...doc.getRoot().getAsset().extras };
made.getRoot().getAsset().generator = 'prepare_plants.mjs (bearbeitet)';
await io.write(`${out}/bush.glb`, made);
