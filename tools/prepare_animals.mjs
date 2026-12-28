// Tiere mit Skelett und Bewegungen verkleinern: node prepare_animals.mjs <Quellordner> <models-Ordner>
// Braucht @gltf-transform/core, extensions, functions, meshoptimizer und sharp.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, simplify, prune, resample, dedup, textureCompress } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
// keep: Bewegungen aus der Vorlage und ihre neuen Namen
const list = [
	{ from: 'crab_walking.glb', to: 'crab', keep: { 'Take 001': 'walk' }, ratio: 0.8, tex: 512 },
	{ from: 'snake.glb', to: 'snake', keep: { SnakeArmatureAction: 'move' }, ratio: 0.03, tex: 1024 },
	{ from: 'crocodile.glb', to: 'crocodile', keep: { 'Crocodile-Running_Running': 'run', 'Crocodile-Idle_Idle': 'idle', 'Crocodile-SleepLoop_SleepLoop': 'sleep', 'Crocodile-Bite_Bite': 'bite', 'Crocodile-Die_Die': 'die' }, ratio: 1, tex: 1024 },
];
await MeshoptSimplifier.ready;
for (const e of list) {
	const doc = await io.read(`${src}/${e.from}`);
	const root = doc.getRoot();
	for (const a of root.listAnimations()) {
		const name = e.keep[a.getName()];
		if (name) a.setName(name); else a.dispose();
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
