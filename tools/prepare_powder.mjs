// Schwarzpulver-Felsen im Stollen: 1 m breit, steht auf y = 0. „Boulder 01“ von Poly Haven (CC0), entfärbt. Den dunklen Ton gibt Mine.rock.
//   node prepare_powder.mjs <boulder_01_1k.gltf> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, weld, simplify, prune, normals, textureCompress, getBounds, transformMesh } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot();
await d.transform(dedup(), flatten());
const b = getBounds(root.listScenes()[0]), k = 1 / Math.max(b.max[0] - b.min[0], b.max[2] - b.min[2]);
for (const n of root.listNodes()) {
	if (!n.getMesh()) continue;
	transformMesh(n.getMesh(), n.getWorldMatrix());
	transformMesh(n.getMesh(), [k, 0, 0, 0, 0, k, 0, 0, 0, 0, k, 0, -(b.min[0] + b.max[0]) / 2 * k, -b.min[1] * k, -(b.min[2] + b.max[2]) / 2 * k, 1]);
	n.setMatrix([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}
let all = 0;
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) all += p.getIndices().getCount() / 3;
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) p.setAttribute('NORMAL', null).setAttribute('TANGENT', null);   // sonst lässt sich nichts vereinfachen
await d.transform(weld(), simplify({ simplifier: MeshoptSimplifier, ratio: 3600 / all, error: 0.3 }), normals(), textureCompress({ encoder: sharp, resize: [1024, 1024], quality: 86 }), weld(), prune());
for (const m of root.listMaterials()) {
	const t = m.getBaseColorTexture();
	t.setImage(new Uint8Array(await sharp(Buffer.from(t.getImage())).modulate({ saturation: 0.25 }).jpeg({ quality: 86 }).toBuffer()));
}
root.getAsset().generator = 'prepare_powder.mjs (bearbeitet)';
root.getAsset().extras = { author: 'Poly Haven', license: 'CC0', source: 'https://polyhaven.com/a/boulder_01', title: 'Boulder 01' };
await io.write(`${out}/powder_rock.glb`, d);
all = 0;
for (const m of root.listMeshes()) for (const p of m.listPrimitives()) all += p.getIndices().getCount() / 3;
console.log(getBounds(root.listScenes()[0]), all, 'Dreiecke');
