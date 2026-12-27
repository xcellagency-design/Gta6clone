// Minimal GLB reader for this project's own exports (no textures, no animation).
import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';

/** Flat list of { node, mat, geo } with every node transform applied. */
export function readGlb(u8, keep = () => true) {
  const buf = u8.slice().buffer, dv = new DataView(buf), n = dv.getUint32(12, true), j = JSON.parse(new TextDecoder().decode(new Uint8Array(buf, 20, n))), bin = 20 + n + 8;
  const T = { 5126: Float32Array, 5125: Uint32Array, 5123: Uint16Array, 5121: Uint8Array }, N = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 };
  const acc = (i) => { const a = j.accessors[i], v = j.bufferViews[a.bufferView], C = T[a.componentType], o = bin + (v.byteOffset || 0) + (a.byteOffset || 0), len = a.count * N[a.type]; return new C(buf.slice(o, o + len * C.BYTES_PER_ELEMENT)); };
  const out = [];
  const walk = (i, parent) => {
    const d = j.nodes[i], m = new THREE.Matrix4(); if (d.matrix) m.fromArray(d.matrix); else m.compose(new THREE.Vector3(...(d.translation || [0, 0, 0])), new THREE.Quaternion(...(d.rotation || [0, 0, 0, 1])), new THREE.Vector3(...(d.scale || [1, 1, 1])));
    m.premultiply(parent);
    if (d.mesh !== undefined && keep(d.name)) for (const p of j.meshes[d.mesh].primitives) {
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(acc(p.attributes.POSITION), 3)); g.setAttribute('normal', new THREE.BufferAttribute(acc(p.attributes.NORMAL), 3));
      g.setIndex(new THREE.BufferAttribute(new Uint32Array(acc(p.indices)), 1)); g.applyMatrix4(m); out.push({ node: d.name.replace(/\.\d+$/, ''), mat: j.materials[p.material]?.name || '', geo: g });
    }
    for (const c of d.children || []) walk(c, m);
  };
  for (const r of j.scenes[j.scene || 0].nodes) walk(r, new THREE.Matrix4());
  return out;
}
export const merge = (list) => (list.length ? mergeGeometries(list, false) : new THREE.BufferGeometry());
export function byMaterial(parts) { const m = new Map(); for (const p of parts) { if (!m.has(p.mat)) m.set(p.mat, []); m.get(p.mat).push(p.geo); } return new Map([...m].map(([k, v]) => [k, merge(v)])); }
