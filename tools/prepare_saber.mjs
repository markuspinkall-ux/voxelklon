// Säbel: 0,9 m lang, Knauf bei y = 0, Klinge nach oben, Schneide nach -z.
//   node prepare_saber.mjs <pirate_saber.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { textureCompress, prune, dedup, flatten } from '@gltf-transform/functions';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot(), extras = { ...root.getAsset().extras };
await d.transform(dedup(), flatten());
const p = root.listMeshes()[0].listPrimitives()[0];
for (const n of root.listNodes()) if (n.getMesh()) n.setMatrix([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
for (const k of ['POSITION', 'NORMAL', 'TANGENT']) {
	const a = p.getAttribute(k);
	if (!a) continue;
	for (let i = 0; i < a.getCount(); i++) {
		const v = a.getElement(i, []);
		a.setElement(i, k === 'POSITION' ? [-v[1] * 0.45, (v[0] + 1) * 0.45, v[2] * 0.45] : [-v[1], v[0], v[2], ...v.slice(3)]);
	}
}
await d.transform(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [1024, 1024], quality: 86 }), prune());
for (const e of root.listExtensionsUsed()) e.dispose();
root.getAsset().generator = 'prepare_saber.mjs (bearbeitet)';
root.getAsset().extras = extras;
await io.write(`${out}/saber.glb`, d);
const pos = p.getAttribute('POSITION');
console.log(pos.getMin([]), pos.getMax([]), p.getIndices().getCount() / 3, 'Dreiecke');
