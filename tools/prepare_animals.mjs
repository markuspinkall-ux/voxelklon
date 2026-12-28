// Tiere mit Skelett und Bewegungen verkleinern: node prepare_animals.mjs <Quellordner> <models-Ordner>
// Braucht @gltf-transform/core, extensions, functions, meshoptimizer und sharp.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, simplify, prune, resample, dedup, textureCompress, joinPrimitives } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
// keep: Bewegungen aus der Vorlage und ihre neuen Namen
const list = [
	{ from: 'crab_walking.glb', to: 'crab', keep: { 'Take 001': 'walk' }, ratio: 0.8, tex: 512 },
	{ from: 'snake.glb', to: 'snake', keep: { SnakeArmatureAction: 'move' }, ratio: 0.03, tex: 1024 },
	{ from: 'nile_crocodile.glb', to: 'crocodile', keep: { Walk_HighWalk: 'run', Idle_Blink_Nictitating: 'idle', Idle_Bask_Gape: 'sleep', Swim: 'swim', Bite_Lunge: 'bite', Death_Roll: 'die' }, drop: 'Nictitating', body: 'Nile_Crocodile_Body', ratio: 0.13, tex: 2048 },
	{ from: 'lurker.glb', to: 'kraken', keep: { 'Armature|Idle_1': 'idle', 'Armature|Swim_Forward': 'swim', 'Armature|Attack_Heavy': 'attack', 'Armature|Die': 'die' }, ratio: 1, tex: 1024 },
	{ from: 'great_white_shark.glb', to: 'shark', keep: { 'Shark_Armature|Swim': 'swim', 'Shark_Armature|Bite': 'bite' }, ratio: 1, tex: 1024 },
];
await MeshoptSimplifier.ready;
for (const e of list) {
	const doc = await io.read(`${src}/${e.from}`);
	const root = doc.getRoot();
	for (const a of root.listAnimations()) {
		const name = e.keep[a.getName()];
		if (name) a.setName(name); else a.dispose();
	}
	// drop: Teile, die im Spiel niemand sieht. body: große Körper sind in der Vorlage in zwei Stücke geteilt, sonst reißt die Naht beim Vereinfachen
	const parts = root.listNodes().filter((n) => n.getMesh());
	const mat = (n) => n.getMesh().listPrimitives()[0].getMaterial().getName();
	if (e.drop) for (const n of parts) if (mat(n).includes(e.drop)) n.dispose();
	if (e.body) {
		const [a, ...rest] = parts.filter((n) => !n.isDisposed() && mat(n) === e.body);
		const all = [a, ...rest].flatMap((n) => n.getMesh().listPrimitives());
		const whole = joinPrimitives(all);
		for (const q of a.getMesh().listPrimitives()) a.getMesh().removePrimitive(q);
		a.getMesh().addPrimitive(whole);
		for (const n of rest) n.dispose();
	}
	const steps = [dedup(), resample(), prune(), weld()];
	if (e.ratio < 1) steps.push(simplify({ simplifier: MeshoptSimplifier, ratio: e.ratio, error: 0.02 }));
	steps.push(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [e.tex, e.tex], quality: 88 }), prune());
	await doc.transform(...steps);
	const extras = { ...root.getAsset().extras };
	root.getAsset().generator = 'prepare_animals.mjs (bearbeitet)';
	root.getAsset().extras = extras;
	await io.write(`${out}/${e.to}.glb`, doc);
	console.log(e.to, root.listMeshes().flatMap(m => m.listPrimitives()).reduce((n, p) => n + p.getIndices().getCount() / 3, 0), 'Dreiecke');
}
