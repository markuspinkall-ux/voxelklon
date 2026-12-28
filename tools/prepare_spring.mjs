// Moosfelsen für die Quelle verkleinern: node prepare_spring.mjs <rock_moss_set_01.gltf> <models-Ordner>
// Sechs Felsen (rock01 bis rock06) mit gemeinsamer 4K-Textur, jeder um seinen Mittelpunkt.
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, simplify, prune, textureCompress } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src);
for (const n of d.getRoot().listNodes()) if (n.getMesh()) {
	n.setName(n.getName().replace('rock_moss_set_01_', '')).setTranslation([0, 0, 0]);
	n.getMesh().listPrimitives().forEach(p => p.setAttribute('TANGENT', null));
}
for (const m of d.getRoot().listMaterials()) m.setMetallicRoughnessTexture(null).setRoughnessFactor(0.85).setMetallicFactor(0);
await d.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio: 0.14, error: 0.02 }),
	textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [4096, 4096], quality: 82 }), prune());
d.getRoot().getAsset().generator = 'prepare_spring.mjs (bearbeitet)';
d.getRoot().getAsset().extras = { author: 'Poly Haven (rock_moss_set_01)', license: 'CC0', source: 'https://polyhaven.com/a/rock_moss_set_01' };
await io.write(`${out}/moss.glb`, d);
for (const m of d.getRoot().listMeshes()) console.log(m.getName(), m.listPrimitives().reduce((n, p) => n + p.getIndices().getCount() / 3, 0));
