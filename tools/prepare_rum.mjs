// Rumflasche mit Korken, ohne Etikett: 0,32 m hoch, steht auf y = 0.
//   node prepare_rum.mjs <bottle_of_brazilian_rum.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, weld, simplify, textureCompress, prune, getBounds, transformMesh } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot(), extras = { ...root.getAsset().extras };
await d.transform(dedup(), flatten());
for (const n of root.listNodes()) if (n.getName().includes('etykieta') || n.getMesh()?.listPrimitives()[0].getMaterial().getName() === 'defaultMat.001') n.dispose();
const b = getBounds(root.listScenes()[0]), k = 0.32 / (b.max[1] - b.min[1]);
const fit = [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, -(b.min[0] + b.max[0]) / 2 * k, -b.min[1] * k, -(b.min[2] + b.max[2]) / 2 * k, 1];
for (const n of root.listNodes()) {
	if (!n.getMesh()) continue;
	transformMesh(n.getMesh(), n.getWorldMatrix());
	transformMesh(n.getMesh(), fit);
	n.setMatrix([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}
const [flasche, korken] = ['defaultMat', 'defaultMat.002'].map((s) => root.listMaterials().find((m) => m.getName() === s));
// Etikett und Siegel sind auch in die Textur der Flasche gebacken: schlichtes grünbraunes Glas
flasche.setBaseColorTexture(null).setBaseColorFactor([0.045, 0.06, 0.012, 0.86]).setMetallicFactor(0).setRoughnessFactor(0.1).setDoubleSided(false);
korken.setRoughnessFactor(0.9).setDoubleSided(false);
await d.transform(prune(), weld(), simplify({ simplifier: MeshoptSimplifier, ratio: 0.09, error: 0.01 }), textureCompress({ encoder: sharp, resize: [512, 512] }), prune());
root.getAsset().generator = 'prepare_rum.mjs (bearbeitet)';
root.getAsset().extras = extras;
await io.write(`${out}/rum.glb`, d);
let n = 0;
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) n += p.getIndices().getCount() / 3;
console.log(getBounds(root.listScenes()[0]), n, 'Dreiecke');
