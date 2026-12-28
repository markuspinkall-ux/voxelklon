// Tintenfläschchen ohne Feder
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { dedup, flatten, prune, getBounds } from '@gltf-transform/functions';
const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(src);
await doc.transform(dedup(), flatten());
const scene = doc.getRoot().listScenes()[0];
for (const n of doc.getRoot().listNodes()) if (n.getMesh() && n.getMesh().listPrimitives()[0].getMaterial().getName() === 'aiStandardSurface5SG') n.dispose();
const b = getBounds(scene), k = 0.13 / (b.max[0] - b.min[0]);
const root = doc.createNode('ink').setScale([k, k, k]).setTranslation([-(b.min[0] + b.max[0]) / 2 * k, -b.min[1] * k, -(b.min[2] + b.max[2]) / 2 * k]);
for (const n of scene.listChildren()) { scene.removeChild(n); root.addChild(n); }
scene.addChild(root);
for (const e of doc.getRoot().listExtensionsUsed()) e.dispose();
for (const m of doc.getRoot().listMaterials()) {
  const glas = m.getName() === 'aiStandardSurface1SG';
  console.log(m.getName(), m.getBaseColorFactor(), m.getMetallicFactor(), m.getRoughnessFactor(), !!m.getBaseColorTexture());
  m.setBaseColorTexture(null).setMetallicRoughnessTexture(null).setMetallicFactor(0).setRoughnessFactor(glas ? 0.15 : 0.55).setBaseColorFactor(glas ? [0.55, 0.7, 0.68, 0.16] : [0.004, 0.005, 0.02, 1]).setAlphaMode(glas ? 'BLEND' : 'OPAQUE').setDoubleSided(!glas);
}
await doc.transform(prune());
await io.write(out, doc);
console.log(getBounds(scene));
