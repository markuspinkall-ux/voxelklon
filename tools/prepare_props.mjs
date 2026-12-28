// Stollen, Felsen, Kanone und Schriftrolle verkleinern: node prepare_props.mjs <Quellordner> <models-Ordner>
// Stollen: Eingang im Ursprung, der Gang läuft nach -z. Felsen: 1 m groß, steht auf y = 0.
// Schriftrolle: 0,55 m lang, die Achse liegt auf x, die Mitte im Ursprung.
// Kanone: 1,6 m lang, steht auf y = 0.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, simplify, flatten, join, prune, dedup, textureCompress, metalRough } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
await MeshoptSimplifier.ready;
const prims = d => d.getRoot().listMeshes().flatMap(m => m.listPrimitives());

function normals(d, p) {
	const P = p.getAttribute('POSITION').getArray(), I = p.getIndices().getArray(), key = new Map(), acc = [];
	const id = [...Array(P.length / 3).keys()].map(i => { const k = [0, 1, 2].map(a => P[i * 3 + a].toFixed(4)).join(); if (!key.has(k)) { key.set(k, acc.length); acc.push([0, 0, 0]); } return key.get(k); });
	for (let t = 0; t < I.length; t += 3) {
		const [a, b, c] = [0, 1, 2].map(k => P.slice(I[t + k] * 3, I[t + k] * 3 + 3));
		const u = [0, 1, 2].map(k => b[k] - a[k]), v = [0, 1, 2].map(k => c[k] - a[k]);
		const n = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]];
		for (let k = 0; k < 3; k++) for (let q = 0; q < 3; q++) acc[id[I[t + k]]][q] += n[q];
	}
	const N = new Float32Array(P.length);
	id.forEach((g, i) => { const n = acc[g], l = Math.hypot(...n) || 1; for (let q = 0; q < 3; q++) N[i * 3 + q] = n[q] / l; });
	p.setAttribute('NORMAL', d.createAccessor().setType('VEC3').setArray(N).setBuffer(d.getRoot().listBuffers()[0]));
}

async function make(from, to, ratio, tex, place) {
	const d = await io.read(`${src}/${from}`);
	const extras = { ...d.getRoot().getAsset().extras };
	await d.transform(metalRough(), dedup(), flatten(), join());
	const big = prims(d).reduce((a, b) => a.getIndices().getCount() > b.getIndices().getCount() ? a : b);
	big.setAttribute('NORMAL', null).setAttribute('TANGENT', null);
	await d.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio, error: 0.03 }));
	for (const n of d.getRoot().listNodes()) if (n.getMesh()) {   // alles in Metern, ohne Drehung im Knoten
		const m = n.getWorldMatrix();
		for (const p of n.getMesh().listPrimitives()) for (const k of ['POSITION', 'NORMAL']) {
			const a = p.getAttribute(k); if (!a) continue;
			const A = new Float32Array(a.getCount() * 3), w = k === 'POSITION' ? 1 : 0;
			for (let i = 0; i < a.getCount(); i++) { const v = a.getElement(i, []); for (let r = 0; r < 3; r++) A[i * 3 + r] = m[r] * v[0] + m[4 + r] * v[1] + m[8 + r] * v[2] + m[12 + r] * w; }
			p.setAttribute(k, d.createAccessor().setType('VEC3').setArray(A).setBuffer(d.getRoot().listBuffers()[0]));
		}
		n.setMatrix([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
	}
	const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
	for (const p of prims(d)) { const A = p.getAttribute('POSITION').getArray(); A.forEach((v, i) => { lo[i % 3] = Math.min(lo[i % 3], v); hi[i % 3] = Math.max(hi[i % 3], v); }); }
	for (const p of prims(d)) {
		for (const k of ['POSITION', 'NORMAL']) { const a = p.getAttribute(k); if (!a) continue; const A = a.getArray(); for (let i = 0; i < A.length; i += 3) A.set(place([A[i], A[i + 1], A[i + 2]], lo, hi, k === 'NORMAL'), i); }
		if (!p.getAttribute('NORMAL')) normals(d, p);
	}
	await d.transform(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [tex, tex], quality: 88 }), prune());
	d.getRoot().getAsset().generator = 'prepare_props.mjs (bearbeitet)';
	d.getRoot().getAsset().extras = extras;
	await io.write(`${out}/${to}.glb`, d);
	console.log(to, prims(d).reduce((n, p) => n + p.getIndices().getCount() / 3, 0), 'Dreiecke', lo, hi);
}
const S = 1.35;
await make('cave.glb', 'mine', 0.05, 2048, ([x, y, z], lo, hi, dir) => dir ? [z, y, -x] : [z * S, (y - 16.25) * S, -(x + 1.2) * S]);
await make('rock.glb', 'ore', 0.05, 2048, ([x, y, z], lo, hi, dir) => { const s = 1 / (hi[0] - lo[0]); return dir ? [x, y, z] : [(x - (lo[0] + hi[0]) / 2) * s, (y - lo[1]) * s, (z - (lo[2] + hi[2]) / 2) * s]; });
await make('pirate_cannon.glb', 'cannon', 0.3, 1024, ([x, y, z], lo, hi, dir) => { const s = 1.6 / Math.max(hi[0] - lo[0], hi[2] - lo[2]); return dir ? [x, y, z] : [(x - (lo[0] + hi[0]) / 2) * s, (y - lo[1]) * s, (z - (lo[2] + hi[2]) / 2) * s]; });
await make('scroll.glb', 'scroll', 1, 1024, ([x, y, z], lo, hi, dir) => { const s = 0.55 / (hi[2] - lo[2]); return dir ? [z, y, -x] : [(z - (lo[2] + hi[2]) / 2) * s, (y - (lo[1] + hi[1]) / 2) * s, -(x - (lo[0] + hi[0]) / 2) * s]; });
