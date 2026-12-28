// Figuren mit Skelett (Barbar, Zwerg): weniger Dreiecke, Blick nach -Z, Meter statt Zentimeter,
// dazu eine Ruhehaltung mit hängenden Armen und die Bewegung „idle“. walk und run stammen aus dem Original.
//   npm i @gltf-transform/core @gltf-transform/extensions @gltf-transform/functions meshoptimizer sharp
//   node prepare_figure.mjs <barbarian-rigged.glb> <models/barbarian.glb> <Höhe in m> <Dreiecke>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { textureCompress, simplify, weld, prune, dedup } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out, height, want] = process.argv.slice(2);
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot(), buf = root.listBuffers()[0];

// --- Quaternionen [x, y, z, w] ---
const qmul = (a, b) => [a[3] * b[0] + a[0] * b[3] + a[1] * b[2] - a[2] * b[1], a[3] * b[1] - a[0] * b[2] + a[1] * b[3] + a[2] * b[0], a[3] * b[2] + a[0] * b[1] - a[1] * b[0] + a[2] * b[3], a[3] * b[3] - a[0] * b[0] - a[1] * b[1] - a[2] * b[2]];
const conj = q => [-q[0], -q[1], -q[2], q[3]];
const norm = v => { const l = Math.hypot(...v) || 1; return v.map(x => x / l); };
const rot = (q, v) => qmul(qmul(q, [...v, 0]), conj(q)).slice(0, 3);
const about = (axis, a) => [...norm(axis).map(x => x * Math.sin(a / 2)), Math.cos(a / 2)];
const between = (a, b) => { a = norm(a); b = norm(b); return norm([a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0], 1 + a[0] * b[0] + a[1] * b[1] + a[2] * b[2]]); };

const prim = root.listMeshes()[0].listPrimitives()[0], skin = root.listSkins()[0];
const joints = skin.listJoints(), J = Object.fromEntries(joints.map(j => [j.getName(), j]));
const parent = j => joints.find(p => p.listChildren().includes(j));
const arm = root.listNodes().find(n => n.getName() === 'Armature'), at = arm.getTranslation(), cm = arm.getScale()[0];
const pos = prim.getAttribute('POSITION'), nor = prim.getAttribute('NORMAL');
const s = height / (pos.getMax([])[1] - pos.getMin([])[1]);

// --- Größe und Blickrichtung fest einrechnen: v' = s * (halbe Drehung um y) * v ---
const flip = v => [-v[0] * s, v[1] * s, -v[2] * s];
for (let i = 0; i < pos.getCount(); i++) {
	pos.setElement(i, flip(pos.getElement(i, [])));
	const n = nor.getElement(i, []);
	nor.setElement(i, norm([-n[0], n[1], -n[2]]));
}
const hips = p => flip(p.map((v, i) => v * cm + at[i])), HALF = [0, 1, 0, 0];
// Bindematrix: B' = Knochen in Metern^-1. Aus B = M^-1 mit M = Drehung * cm wird dieselbe Drehung ohne cm.
const ibm = skin.getInverseBindMatrices(), bind = {};
joints.forEach((j, k) => {
	const m = ibm.getElement(k, []), l = Math.hypot(m[0], m[1], m[2]);
	const R = [0, 1, 2].map(c => [0, 1, 2].map(r => m[c * 4 + r] / l)), t = [m[12] / l, m[13] / l, m[14] / l];
	for (const c of [0, 2]) R[c] = R[c].map(x => -x);   // R * Drehung^-1
	ibm.setElement(k, [...R[0], 0, ...R[1], 0, ...R[2], 0, ...t.map(x => x * s), 1]);
	bind[j.getName()] = [0, 1, 2].map(c => -(R[c][0] * t[0] + R[c][1] * t[1] + R[c][2] * t[2]) * s);   // Ort des Gelenks
});
for (const j of joints) {
	const top = !parent(j);
	j.setTranslation(top ? hips(j.getTranslation()) : j.getTranslation().map(v => v * cm * s));
	if (top) j.setRotation(qmul(HALF, j.getRotation()));
}
for (const a of root.listAnimations()) for (const c of a.listChannels()) {
	const o = c.getSampler().getOutput(), top = !parent(c.getTargetNode()), path = c.getTargetPath();
	for (let i = 0; i < o.getCount(); i++) {
		const v = o.getElement(i, []);
		if (path === 'translation') o.setElement(i, top ? hips(v) : v.map(x => x * cm * s));
		if (path === 'rotation' && top) o.setElement(i, qmul(HALF, v));
	}
}
for (const n of root.listNodes()) if (!joints.includes(n)) n.setTranslation([0, 0, 0]).setRotation([0, 0, 0, 1]).setScale([1, 1, 1]);

// --- Ruhehaltung: Arme hängen, Ellbogen leicht gebeugt ---
const world = j => { const p = parent(j), r = j.getRotation(); return p ? qmul(world(p), r) : r; };
const point = (j, child, dir) => {   // dreht j so, dass child in Richtung dir liegt
	const w = world(j), now = rot(w, child.getTranslation()), p = parent(j);
	j.setRotation(norm(qmul(conj(world(p)), qmul(between(now, dir), w))));
};
for (const [side, x] of [['Left', -1], ['Right', 1]]) {   // Blick nach -Z: links ist -x
	point(J[side + 'Arm'], J[side + 'ForeArm'], [x * 0.42, -1, 0.05]);
	point(J[side + 'ForeArm'], J[side + 'Hand'], [x * 0.2, -1, -0.28]);
}
// --- idle: atmen, vier Sekunden ---
const N = 16, times = d.createAccessor().setType('SCALAR').setBuffer(buf).setArray(new Float32Array(N + 1).map((_, i) => i * 4 / N));
const idle = d.createAnimation('idle');
const breathe = { Spine01: [0.012, 0], Spine: [0.016, 0.5], Head: [-0.02, 0.9], LeftArm: [0.02, 0.6], RightArm: [0.02, 0.6] };
for (const j of joints) {
	const r = j.getRotation(), w = world(j), [amp, late] = breathe[j.getName()] ?? [0, 0];
	const local = rot(conj(w), [1, 0, 0]), vals = [];
	for (let i = 0; i <= N; i++) vals.push(...norm(qmul(r, about(local, amp * Math.sin(i / N * 2 * Math.PI - late)))));
	for (const [path, type, arr] of [['rotation', 'VEC4', vals], ['translation', 'VEC3', Array.from({ length: N + 1 }, () => j.getTranslation()).flat()]]) {
		const smp = d.createAnimationSampler().setInput(times).setOutput(d.createAccessor().setType(type).setBuffer(buf).setArray(new Float32Array(arr)));
		idle.addSampler(smp).addChannel(d.createAnimationChannel().setTargetNode(j).setTargetPath(path).setSampler(smp));
	}
}

const mat = prim.getMaterial().setNormalTexture(null).setMetallicRoughnessTexture(null).setMetallicFactor(0).setRoughnessFactor(0.85);
mat.setName('body');
await d.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio: want / (prim.getIndices().getCount() / 3), error: 0.02 }),
	textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [2048, 2048], quality: 86 }), prune({ keepLeaves: true }), dedup());
root.getAsset().generator = 'prepare_figure.mjs (bearbeitet)';
root.getAsset().extras = { license: 'CC0-1.0', source: 'https://grab3d.com' };
await io.write(out, d);
const p2 = prim.getAttribute('POSITION');
console.log(out, prim.getIndices().getCount() / 3, 'Dreiecke', p2.getCount(), 'Punkte', p2.getMin([]), p2.getMax([]), 'Kopf', bind.Head, bind.head_end, 'Bild', root.listTextures().map(t => t.getImage().length));
