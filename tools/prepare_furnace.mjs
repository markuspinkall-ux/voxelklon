// Bereitet Schmelzofen, Eimer und Erzhaufen für das Spiel vor: drehen, verkleinern, vereinfachen.
// Aufruf in einem Ordner mit @gltf-transform/core, extensions, functions, meshoptimizer und sharp:
//   node prepare_furnace.mjs <Ordner mit furnace.glb, bucket.glb, dirty_stones_pile.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, join, weld, simplify, textureCompress, prune, getBounds } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
await MeshoptSimplifier.ready;
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);

// size: Breite in Metern, turn: Drehung um die Hochachse, ratio: Anteil der Dreiecke, sink: so tief steckt es im Boden
const JOBS = {
  furnace: { file: 'furnace.glb', scale: 0.7, turn: -Math.PI / 2, ratio: 1, px: 1024, sink: 0 },
  bucket: { file: 'bucket.glb', scale: 0.19, turn: 0.4, ratio: 0.4, px: 512, sink: 0 },
  ore_pile: { file: 'dirty_stones_pile.glb', scale: 0.17, turn: 0, ratio: 0.025, px: 1024, sink: 0.12 },
};
for (const [name, j] of Object.entries(JOBS)) {
  const doc = await io.read(`${src}/${j.file}`);
  const steps = [dedup(), flatten(), weld()];
  if (j.ratio < 1) steps.push(simplify({ simplifier: MeshoptSimplifier, ratio: j.ratio, error: 0.03 }));
  steps.push(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [j.px, j.px], quality: 88 }), join(), prune());
  await doc.transform(...steps);
  const scene = doc.getRoot().listScenes()[0];
  const b = getBounds(scene);
  const mid = name === 'furnace' ? [0, 0, 0] : [(b.min[0] + b.max[0]) / 2, b.min[1], (b.min[2] + b.max[2]) / 2];
  const root = doc.createNode(name).setScale([j.scale, j.scale, j.scale]).setRotation([0, Math.sin(j.turn / 2), 0, Math.cos(j.turn / 2)]);
  const shift = doc.createNode('mitte').setTranslation(mid.map((v) => -v));
  for (const n of scene.listChildren()) { scene.removeChild(n); shift.addChild(n); }
  root.addChild(shift).setTranslation([0, -j.sink, 0]);
  scene.addChild(root);
  for (const m of doc.getRoot().listMaterials()) m.setDoubleSided(name !== 'furnace' ? m.getDoubleSided() : true);
  await io.write(`${out}/${name}.glb`, doc);
  console.log(name, getBounds(scene), doc.getRoot().listMeshes().flatMap((m) => m.listPrimitives()).map((p) => p.getIndices().getCount() / 3));
}
