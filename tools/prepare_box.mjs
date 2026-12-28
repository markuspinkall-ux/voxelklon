// Holzkiste zum Selberbauen: 1 m lang, längs auf x, das Schloss schaut nach +z, steht auf y = 0.
//   node prepare_box.mjs <wooden_chest.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { textureCompress, prune, dedup, clearNodeTransform, flatten } from '@gltf-transform/functions';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot(), extras = { ...root.getAsset().extras };
await d.transform(dedup(), flatten());
for (const n of root.listNodes()) if (n.getMesh()) clearNodeTransform(n);
const p = root.listMeshes()[0].listPrimitives()[0], pos = p.getAttribute('POSITION');
const lo = pos.getMin([]), hi = pos.getMax([]), s = 1 / (hi[2] - lo[2]);
const mid = [0, 1, 2].map((a) => (lo[a] + hi[a]) / 2);
for (const k of ['POSITION', 'NORMAL', 'TANGENT']) {
	const a = p.getAttribute(k);
	if (!a) continue;
	for (let i = 0; i < a.getCount(); i++) {
		const v = a.getElement(i, []);
		a.setElement(i, k === 'POSITION' ? [-(v[2] - mid[2]) * s, (v[1] - lo[1]) * s, (v[0] - mid[0]) * s] : [-v[2], v[1], v[0], ...v.slice(3)]);
	}
}
await d.transform(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [1024, 1024], quality: 86 }), prune());
root.getAsset().generator = 'prepare_box.mjs (bearbeitet)';
root.getAsset().extras = extras;
await io.write(`${out}/box.glb`, d);
console.log(pos.getMin([]), pos.getMax([]), p.getIndices().getCount() / 3, 'Dreiecke');
