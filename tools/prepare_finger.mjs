// Holt den dicken Finger aus „Severed Fingers“: ein Finger statt vier, Texturen verkleinert.
//   node prepare_finger.mjs <severed_fingers_-_horror_game_asset.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, textureCompress, prune, getBounds } from '@gltf-transform/functions';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(src);
await doc.transform(dedup(), flatten());
const scene = doc.getRoot().listScenes()[0];
for (const n of doc.getRoot().listNodes()) if (n.getMesh() && !n.getName().startsWith('finger_low')) n.dispose();
const b = getBounds(scene);
const shift = doc.createNode('finger').setTranslation([-(b.min[0] + b.max[0]) / 2, -b.min[1], -(b.min[2] + b.max[2]) / 2]);
for (const n of scene.listChildren()) { scene.removeChild(n); shift.addChild(n); }
scene.addChild(shift);
for (const e of doc.getRoot().listExtensionsUsed()) e.dispose();
for (const m of doc.getRoot().listMaterials()) m.setMetallicFactor(0);
await doc.transform(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [1024, 1024], quality: 88 }), prune());
await io.write(`${out}/finger.glb`, doc);
console.log(getBounds(scene));
