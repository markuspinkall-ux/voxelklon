// Harpune: 1,15 m lang, Lauf nach -z, oben +y, Ursprung am Griff in der Mitte des Laufs. Der Pfeil ist ein eigener
// Knoten „bolt“, damit er einzeln fliegt: Ursprung an der Spitze, Schaft nach +z.
//   node prepare_harpoon.mjs <harpoon_rifle.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { flatten, textureCompress, prune, getBounds, transformMesh, joinPrimitives } from '@gltf-transform/functions';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const d = await io.read(src), root = d.getRoot(), scene = root.listScenes()[0];
const extras = { ...root.getAsset().extras };
await d.transform(flatten());
const k = 1.4, mid = [0.0247, -0.0425], grip = -0.19, tip = 0.3954;   // Maße der Vorlage, dort zeigt der Lauf nach +z
const parts = { gun: [], bolt: [] };
for (const n of root.listNodes()) {
	const m = n.getMesh();
	if (!m) continue;
	const bolt = m.listPrimitives()[0].getMaterial().getName() === 'Harpoon';
	transformMesh(m, n.getWorldMatrix());
	transformMesh(m, [-k, 0, 0, 0, 0, k, 0, 0, 0, 0, -k, 0, mid[0] * k, -mid[1] * k, (bolt ? tip : grip) * k, 1]);
	parts[bolt ? 'bolt' : 'gun'].push(...m.listPrimitives());
	n.dispose();
}
for (const [name, prims] of Object.entries(parts)) {
	const n = d.createNode(name).setMesh(d.createMesh(name).addPrimitive(prims.length > 1 ? joinPrimitives(prims) : prims[0]));
	if (name === 'bolt') n.setTranslation([0, 0, (grip - tip) * k]);
	scene.addChild(n);
}
await d.transform(prune(),
	textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [1024, 1024], quality: 86 }));
const steel = root.listMaterials().find(m => m.getName() === 'Harpoon');   // der Pfeil ist klein
for (const x of [steel.getBaseColorTexture(), steel.getMetallicRoughnessTexture(), steel.getNormalTexture()])
	x.setImage(new Uint8Array(await sharp(Buffer.from(x.getImage())).resize(512, 512).jpeg({ quality: 86 }).toBuffer()));
for (const e of root.listExtensionsUsed()) e.dispose();
root.getAsset().generator = 'prepare_harpoon.mjs (bearbeitet)';
root.getAsset().extras = extras;
await io.write(`${out}/harpoon.glb`, d);
let n = 0;
for (const x of root.listNodes()) if (x.getMesh()) {
	const b = getBounds(x);
	n += x.getMesh().listPrimitives()[0].getIndices().getCount() / 3;
	console.log(x.getName(), b.min, b.max);
}
console.log(n, 'Dreiecke');
