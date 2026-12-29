// Riesenkrake der ersten Seemonster-Zone: node prepare_giant.mjs <kraken_v2.glb> <models/giant.glb>
// Aufruf in einem Ordner mit @gltf-transform/core, extensions, functions und sharp.
// Aus fünf groben Gelenken je Arm werden sechzehn feine, damit sich die Arme weich um ein Schiff legen. Alle Gelenke stehen
// für sich, ohne Eltern: Giant setzt sie im Spiel frei auf eine Kurve. Je Gelenk zeigt z zur Spitze und y vom Saugnapf weg.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { prune, dedup } from '@gltf-transform/functions';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const SCALE = 0.062;      // aus der Vorlage in Meter, Spannweite rund 100 m
const LIFT = 20;          // dieser Punkt der Vorlage liegt auf der Wasserlinie
const N = 16;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(src);
const root = doc.getRoot();
const add = (a, b, k = 1) => a.map((v, i) => v + b[i] * k);
const sub = (a, b) => a.map((v, i) => v - b[i]);
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const len = (a) => Math.hypot(...a);
const norm = (a) => a.map((v) => v / len(a));
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];

// Ruhelage der Gelenke aus ihren Bindematrizen
const skin = root.listSkins()[0];
const joints = skin.listJoints();
const names = joints.map((j) => j.getName().replace(/_\d+$/, ''));
const place = (m) => {
	const [a, b, c, , d, e, f, , g, h, i, , x, y, z] = m;
	const det = a * (e * i - f * h) - d * (b * i - c * h) + g * (b * f - c * e);
	const [X, Y, Z] = [-x, -y, -z];
	return [(X * (e * i - f * h) - d * (Y * i - Z * h) + g * (Y * f - Z * e)) / det, (a * (Y * i - Z * h) - X * (b * i - c * h) + g * (b * Z - c * Y)) / det, (a * (e * Z - f * Y) - d * (b * Z - c * Y) + X * (b * f - c * e)) / det];
};
const metre = (p) => [p[0] * SCALE, (p[1] - LIFT) * SCALE, p[2] * SCALE];
const rest = joints.map((_, i) => metre(place(skin.getInverseBindMatrices().getElement(i, []))));

const mesh = root.listMeshes()[0];
const prim = mesh.listPrimitives()[0];
const get = (n) => prim.getAttribute(n);
const count = get('POSITION').getCount();
const pos = Array.from({ length: count }, (_, i) => metre(get('POSITION').getElement(i, [])));
const J = Array.from({ length: count }, (_, i) => get('JOINTS_0').getElement(i, []));
const W = Array.from({ length: count }, (_, i) => get('WEIGHTS_0').getElement(i, []));

// Die Arme reihum, vorn rechts beginnend
const ARMS = ['l1', 'l2', 'l3', 'l4', 'r4', 'r3', 'r2', 'r1'];
const armOf = names.map((n) => ARMS.indexOf(n.slice(0, 2)));
const bones = [{ name: 'body', at: rest[1] }];
// Der Mantel hinter den Augen: Die Vorlage sagt nur, was zum Kopf gehört, verteilt wird es neu der Länge nach
const HEAD = [[0, 70, 20], [0, 105, -70], [0, 130, -150], [0, 140, -225]].map(metre);
const isHead = names.map((n) => n.startsWith('head') || n === 'joint1');
HEAD.forEach((at, i) => bones.push({ name: `head${i}`, at }));
const arms = ARMS.map((a, k) => {
	const list = names.map((n, i) => (armOf[i] === k ? i : -1)).filter((i) => i >= 0);
	const pts = list.map((i) => rest[i]);
	const last = pts[4], way = norm(sub(pts[4], pts[3]));
	let tip = 0;
	for (let i = 0; i < count; i++) if (J[i].some((j, q) => j === list[4] && W[i][q] > 0.5)) tip = Math.max(tip, dot(sub(pos[i], last), way));
	pts.push(add(last, way, tip));
	// Kurve durch die Gelenke (Catmull-Rom), dann in gleich lange Stücke geteilt
	const P = [add(pts[0], sub(pts[1], pts[0]), -1), ...pts, add(pts[5], way, tip)];
	const fine = [];
	for (let s = 1; s < P.length - 2; s++) for (let q = 0; q < 40; q++) {
		const t = q / 40;
		fine.push(P[s].map((_, c) => 0.5 * (2 * P[s][c] + (P[s + 1][c] - P[s - 1][c]) * t + (2 * P[s - 1][c] - 5 * P[s][c] + 4 * P[s + 1][c] - P[s + 2][c]) * t * t + (3 * P[s][c] - P[s - 1][c] - 3 * P[s + 1][c] + P[s + 2][c]) * t ** 3)));
	}
	fine.push(pts[5]);
	const way_ = [0];
	for (let i = 1; i < fine.length; i++) way_.push(way_[i - 1] + len(sub(fine[i], fine[i - 1])));
	const total = way_.at(-1);
	const first = bones.length;
	for (let i = 0; i < N; i++) {
		const d = (total * i) / N;
		const q = Math.min(way_.findIndex((v) => v >= d), fine.length - 2);
		const z = norm(sub(fine[Math.min(q + 4, fine.length - 1)], fine[Math.max(q - 4, 0)]));
		const x = norm(cross([0, 1, 0], z));
		bones.push({ name: `arm${k}_${i}`, at: fine[q], x, y: cross(z, x), z });
	}
	console.log(`Arm ${k}: ${total.toFixed(1)} m, Ansatz ${pts[0].map((v) => v.toFixed(1))}`);
	return { fine, way: way_, total, first };
});

// Neue Gewichte: der Anteil eines Arms verteilt sich auf die beiden nächsten seiner Gelenke
const jo = new Uint8Array(count * 4), we = new Float32Array(count * 4), uv1 = new Float32Array(count * 2), uv2 = new Float32Array(count * 2);
for (let i = 0; i < count; i++) {
	const w = {}, arm = {};
	J[i].forEach((j, q) => {
		if (W[i][q] <= 0) return;
		if (armOf[j] >= 0) arm[armOf[j]] = (arm[armOf[j]] ?? 0) + W[i][q];
		else if (isHead[j]) {
			const way = norm(sub(HEAD[3], HEAD[0]));
			const t = Math.min(Math.max((dot(sub(pos[i], HEAD[0]), way) / len(sub(HEAD[3], HEAD[0]))) * 3, 0), 2.999);
			const n = Math.floor(t);
			w[1 + n] = (w[1 + n] ?? 0) + W[i][q] * (1 - t + n);
			w[2 + n] = (w[2 + n] ?? 0) + W[i][q] * (t - n);
		} else w[0] = (w[0] ?? 0) + W[i][q];
	});
	let along = 0;
	for (const [k, v] of Object.entries(arm)) {
		const a = arms[k];
		let best = 0, near = 1e9;
		a.fine.forEach((p, q) => { const d = len(sub(p, pos[i])); if (d < near) { near = d; best = q; } });
		const t = Math.min((a.way[best] / a.total) * N, N - 1.001);
		const n = Math.floor(t), f = t - n;
		w[a.first + n] = (w[a.first + n] ?? 0) + v * (1 - f);
		w[a.first + n + 1] = (w[a.first + n + 1] ?? 0) + v * f;
		along = Math.max(along, v > 0.4 ? a.way[best] / a.total : 0);
	}
	const top = Object.entries(w).sort((a, b) => b[1] - a[1]).slice(0, 4);
	const sum = top.reduce((s, e) => s + e[1], 0);
	top.forEach(([b, v], q) => { jo[i * 4 + q] = +b; we[i * 4 + q] = v / sum; });
	uv1.set([pos[i][0], pos[i][2]], i * 2);      // Ort in Ruhelage, damit die Haut beim Biegen nicht verrutscht
	uv2.set([pos[i][1], along], i * 2);
}
const buffer = root.listBuffers()[0];
const acc = (type, array) => doc.createAccessor().setBuffer(buffer).setType(type).setArray(array);
prim.setAttribute('POSITION', acc('VEC3', new Float32Array(pos.flat())));
prim.setAttribute('JOINTS_0', acc('VEC4', jo)).setAttribute('WEIGHTS_0', acc('VEC4', we));
prim.setAttribute('TEXCOORD_1', acc('VEC2', uv1)).setAttribute('TEXCOORD_2', acc('VEC2', uv2));

// Alte Knochen, Knoten und Bewegung weg, neue Gelenke hin
for (const a of root.listAnimations()) a.dispose();
for (const n of root.listNodes()) n.dispose();
skin.dispose();
const scene = root.listScenes()[0];
const base = doc.createNode('giant');
scene.addChild(base);
const rig = doc.createSkin('rig');
const ibm = new Float32Array(bones.length * 16);
bones.forEach((b, i) => {
	const x = b.x ?? [1, 0, 0], y = b.y ?? [0, 1, 0], z = b.z ?? [0, 0, 1];
	const n = doc.createNode(b.name).setMatrix([...x, 0, ...y, 0, ...z, 0, ...b.at, 1]);
	base.addChild(n);
	rig.addJoint(n);
	ibm.set([x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, -dot(x, b.at), -dot(y, b.at), -dot(z, b.at), 1], i * 16);
});
rig.setSkeleton(base).setInverseBindMatrices(acc('MAT4', ibm));
base.addChild(doc.createNode('skin').setMesh(mesh).setSkin(rig));

// Farben: rosa Saugnäpfe werden blasses Fleisch, das Ganze dunkler und weniger bunt
const [skinTex, eyeTex] = root.listTextures();
const raw = await sharp(Buffer.from(skinTex.getImage())).raw().toBuffer({ resolveWithObject: true });
const px = raw.data;
for (let i = 0; i < px.length; i += 3) {
	let [r, g, b] = [px[i], px[i + 1], px[i + 2]];
	const pink = Math.min(1, Math.max(0, (Math.min(r, b + 60) - g - 45) / 60));
	const grey = r * 0.35 + g * 0.45 + b * 0.2;
	const pale = [grey * 1.12 + 22, grey * 0.98 + 12, grey * 0.84 + 6];
	const own = [grey + (r - grey) * 0.72 + 4, grey + (g - grey) * 0.7, grey + (b - grey) * 0.55];
	[r, g, b] = own.map((v, c) => v * 0.86 * (1 - pink) + pale[c] * pink);
	px[i] = r; px[i + 1] = g; px[i + 2] = b;
}
skinTex.setImage(await sharp(px, { raw: raw.info }).jpeg({ quality: 90 }).toBuffer()).setMimeType('image/jpeg').setName('giant');
// Augen: rot die Iris, grün eine quer liegende Pupille wie bei echten Kraken
const SIZE = 1024;
const glow = await sharp(Buffer.from(eyeTex.getImage())).resize(SIZE).removeAlpha().raw().toBuffer();
const lit = Buffer.alloc(SIZE * SIZE * 3);
for (const half of [0, 1]) {   // zwei Augen, links und rechts der Lücke zwischen ihnen
	let n = 0, cx = 0, cy = 0;
	for (let y = SIZE >> 1; y < SIZE; y++) for (let x = 0; x < SIZE; x++) if (glow[(y * SIZE + x) * 3] > 110 && (x > SIZE * 0.81) === !!half) { n++; cx += x; cy += y; }
	cx /= n; cy /= n;
	const r = Math.sqrt(n / Math.PI);
	for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) {
		const dx = (x - cx) / r, dy = (y - cy) / r, o = (y * SIZE + x) * 3;
		if (Math.hypot(dx, dy) > 1.5) continue;
		lit[o] = 255 * Math.min(1, Math.max(0, (1.1 - Math.hypot(dx, dy)) * 5));
		lit[o + 1] = 255 * Math.min(1, Math.max(0, (1 - Math.hypot(dx / 0.62, dy / 0.27)) * 3 + 0.5));
	}
	console.log('Auge', cx / SIZE, cy / SIZE, r);
}
eyeTex.setImage(await sharp(lit, { raw: { width: SIZE, height: SIZE, channels: 3 } }).png().toBuffer()).setMimeType('image/png').setName('giant_eyes');
const mat = prim.getMaterial();
mat.setExtension('KHR_materials_unlit', null);
const extras = { ...root.getAsset().extras };
await doc.transform(prune({ keepAttributes: true }), dedup());
root.getAsset().generator = 'prepare_giant.mjs (bearbeitet)';
root.getAsset().extras = extras;
await io.write(out, doc);
console.log(prim.getIndices().getCount() / 3, 'Dreiecke,', bones.length, 'Gelenke');
