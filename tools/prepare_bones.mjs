// Biegt das Skelett in zwei Haltungen: liegend und an einen Baum gelehnt sitzend.
// Das Modell hat kein Gerüst, aber jeder Knochen ist ein eigenes Stück. Jedes Stück wandert als Ganzes mit seinem Gelenk.
//   node prepare_bones.mjs <human_skeleton_asset.glb> <models>
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS, KHRMaterialsSpecular } from '@gltf-transform/extensions';
import { dedup, flatten, textureCompress, prune, clearNodeTransform, getBounds } from '@gltf-transform/functions';
import sharp from 'sharp';

const [src, out] = process.argv.slice(2);
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const rad = (g) => (g * Math.PI) / 180;
const rot = (axis, g) => {
  const c = Math.cos(rad(g)), s = Math.sin(rad(g));
  return axis === 'x' ? [[1, 0, 0], [0, c, -s], [0, s, c]] : axis === 'y' ? [[c, 0, s], [0, 1, 0], [-s, 0, c]] : [[c, -s, 0], [s, c, 0], [0, 0, 1]];
};
const mul = (m, v) => m.map((r) => r[0] * v[0] + r[1] * v[1] + r[2] * v[2]);
const turn = (list, v) => list.reduce((p, [axis, g]) => mul(rot(axis, g), p), v);
// Gelenke des stehenden Skeletts, s: linke (1) oder rechte (-1) Seite
const JOINT = { neck: [0, 1.76, -0.05], hip: (s) => [0.1 * s, 0.99, 0], knee: (s) => [0.13 * s, 0.52, 0.02], shoulder: (s) => [0.2 * s, 1.56, -0.05], elbow: (s) => [0.54 * s, 1.565, -0.09], root: [0, 0.98, 0] };

const POSES = {
  bones_tree: {
    root: [['x', -14]], neck: [['z', 11], ['x', 30]], lift: 0.115,
    hip: { 1: [['x', -78], ['y', 14]], '-1': [['x', -112], ['y', -9]] }, knee: { 1: [['x', 0]], '-1': [['x', 78]] },
    shoulder: { 1: [['z', -70], ['x', 6]], '-1': [['z', 74], ['x', -30]] }, elbow: { 1: [['y', -34]], '-1': [['y', 48], ['z', -20]] },
  },
  bones: {
    root: [['x', -90], ['z', 6]], neck: [['y', 34], ['x', 6]], lift: 0.015, foot: 58,
    hip: { 1: [['z', 9]], '-1': [['z', -16]] }, knee: { 1: [['z', -4]], '-1': [['z', 26]] },
    shoulder: { 1: [['z', -48]], '-1': [['z', 22]] }, elbow: { 1: [['z', 62]], '-1': [['z', -38]] },
  },
};

for (const [name, pose] of Object.entries(POSES)) {
  const doc = await io.read(src);
  await doc.transform(dedup(), flatten());
  for (const n of doc.getRoot().listNodes()) if (n.getMesh()) clearNodeTransform(n);
  const seen = new Set();
  for (const n of doc.getRoot().listNodes()) {
    if (!n.getMesh()) continue;
    for (const p of n.getMesh().listPrimitives()) {
      const pos = p.getAttribute('POSITION'), nor = p.getAttribute('NORMAL'), tan = p.getAttribute('TANGENT'), idx = p.getIndices();
      if (seen.has(pos)) continue;
      seen.add(pos);
      const count = pos.getCount();
      const up = Array.from({ length: count }, (_, i) => i);
      const find = (i) => { while (up[i] !== i) i = up[i] = up[up[i]]; return i; };
      const same = new Map();
      for (let i = 0; i < count; i++) {
        const k = pos.getElement(i, []).map((v) => v.toFixed(4)).join();
        if (same.has(k)) up[find(i)] = find(same.get(k)); else same.set(k, i);
      }
      for (let i = 0; i < idx.getCount(); i += 3) for (const k of [1, 2]) up[find(idx.getScalar(i + k))] = find(idx.getScalar(i));
      const box = new Map();
      for (let i = 0; i < count; i++) {
        const v = pos.getElement(i, []), b = box.get(find(i)) ?? { lo: [9, 9, 9], hi: [-9, -9, -9] };
        for (const a of [0, 1, 2]) { b.lo[a] = Math.min(b.lo[a], v[a]); b.hi[a] = Math.max(b.hi[a], v[a]); }
        box.set(find(i), b);
      }
      // Kette von Gelenken je Stück, vom äußersten zum Rumpf
      const chain = new Map();
      for (const [k, b] of box) {
        const c = b.lo.map((v, a) => (v + b.hi[a]) / 2), s = c[0] > 0 ? 1 : -1, list = [];
        if (c[1] > 1.72 && Math.abs(c[0]) < 0.1) list.push([JOINT.neck, pose.neck]);
        else if (Math.abs(c[0]) > 0.5) list.push([JOINT.elbow(s), pose.elbow[s]], [JOINT.shoulder(s), pose.shoulder[s]]);
        else if (Math.abs(c[0]) > 0.25) list.push([JOINT.shoulder(s), pose.shoulder[s]]);
        else if (c[1] < 0.5) list.push(...(c[1] < 0.06 && pose.foot ? [[[0.13 * s, 0.05, -0.03], [['y', pose.foot * s]]]] : []), [JOINT.knee(s), pose.knee[s]], [JOINT.hip(s), pose.hip[s]]);
        else if (c[1] < 0.88) list.push([JOINT.hip(s), pose.hip[s]]);
        list.push([JOINT.root, pose.root]);
        chain.set(k, list);
      }
      for (let i = 0; i < count; i++) {
        let v = pos.getElement(i, []), m = nor.getElement(i, []), t = tan?.getElement(i, []);
        for (const [j, r] of chain.get(find(i))) {
          v = turn(r, v.map((x, a) => x - j[a])).map((x, a) => x + j[a]);
          m = turn(r, m);
          if (t) t = [...turn(r, t.slice(0, 3)), t[3]];
        }
        pos.setElement(i, [v[0], v[1] - JOINT.root[1] + pose.lift, v[2]]);
        nor.setElement(i, m);
        if (t) tan.setElement(i, t);
      }
    }
  }
  for (const m of doc.getRoot().listMaterials()) { m.setExtension('KHR_materials_specular', null); m.setBaseColorFactor([0.62, 0.53, 0.38, 1]).setRoughnessFactor(0.9).setMetallicFactor(0); m.setMetallicRoughnessTexture(null); }
  await doc.transform(textureCompress({ encoder: sharp, targetFormat: 'jpeg', resize: [1024, 1024], quality: 88 }), prune());
  await io.write(`${out}/${name}.glb`, doc);
  console.log(name, getBounds(doc.getRoot().listScenes()[0]));
}
