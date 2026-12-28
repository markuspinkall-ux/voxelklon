// Musketenkugel: 0,07 m groß, steht auf y = 0.
//   node prepare_bullet.mjs <poly.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, weld, simplify, textureCompress, prune, getBounds, transformMesh } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot();
await d.transform(dedup(), flatten());
const b = getBounds(root.listScenes()[0]), k = 0.07 / (b.max[1] - b.min[1]);
for (const n of root.listNodes()) {
	if (!n.getMesh()) continue;
	transformMesh(n.getMesh(), n.getWorldMatrix());
	transformMesh(n.getMesh(), [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, -(b.min[0] + b.max[0]) / 2 * k, -b.min[1] * k, -(b.min[2] + b.max[2]) / 2 * k, 1]);
	n.setMatrix([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}
await d.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio: 0.04, error: 0.02 }), textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [512, 512], quality: 86 }), prune());
for (const m of root.listMaterials()) {   // die Aufnahme ist rostrot, eine gegossene Kugel ist bleigrau
	const t = m.getBaseColorTexture();
	t.setImage(new Uint8Array(await sharp(Buffer.from(t.getImage())).modulate({ saturation: 0.12 }).linear(0.85, 0).jpeg({ quality: 86 }).toBuffer()));
}
root.getAsset().generator = 'prepare_bullet.mjs (bearbeitet)';
root.getAsset().extras = { author: 'Portland Museum (https://sketchfab.com/portlandmuseum)', license: 'CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/)', source: 'https://sketchfab.com/3d-models/musket-ball-number-29-905552e0aa134c8c889c0a41b250eff6', title: 'Musket Ball number 29 EOA:2022.87.3' };
await io.write(`${out}/bullet.glb`, d);
let n = 0;
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) n += p.getIndices().getCount() / 3;
console.log(getBounds(root.listScenes()[0]), n, 'Dreiecke');
