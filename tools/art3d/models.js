// Miniature Addis Ababa: vehicles and objects built from simple solids.
// Rendered to PNG by render.py; nothing here ships in the apps.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';

export const C = { blue: 0x1259c9, blueDeep: 0x0b3c8c, white: 0xf7f9fc, sun: 0xffc21a, ink: 0x0e1b2e, glass: 0x0d1726,
  chrome: 0xd5dce6, tyre: 0x14181f, red: 0xd8392b, green: 0x2f8f57, wood: 0xc98a45, cream: 0xffe9b8 };

const mats = {};
export function mat(color, kind = 'paint') {
  const key = color + kind;
  if (mats[key]) return mats[key];
  const p = { paint: { roughness: .34, clearcoat: 1, clearcoatRoughness: .08 }, glass: { roughness: .05, metalness: .3, clearcoat: 1 },
    chrome: { roughness: .16, metalness: 1 }, rubber: { roughness: .85 }, matte: { roughness: .8 }, clay: { roughness: .55, clearcoat: .25, clearcoatRoughness: .5 },
    glow: { emissive: color, emissiveIntensity: 1.1, roughness: .4 } }[kind];
  return (mats[key] = new THREE.MeshPhysicalMaterial({ color, ...p }));
}
export function add(parent, geo, material, [x = 0, y = 0, z = 0] = [], [rx = 0, ry = 0, rz = 0] = []) {
  const m = new THREE.Mesh(geo, material);
  m.position.set(x, y, z); m.rotation.set(rx, ry, rz);
  m.castShadow = m.receiveShadow = true;
  parent.add(m);
  return m;
}
export const box = (w, h, d, r = .06, s = 5) => new RoundedBoxGeometry(w, h, d, s, Math.min(r, w / 2.01, h / 2.01, d / 2.01));
export const cyl = (a, b, h, n = 40) => new THREE.CylinderGeometry(a, b, h, n);

/** Side outline (x forward, y up) pushed out to a width, with soft edges. */
function profile(points, width, bevel = .09, curve = true) {
  const s = new THREE.Shape();
  if (curve) { // round each corner a little
    const n = points.length, r = .1;
    points.forEach(([x, y], i) => {
      const [px, py] = points[(i + n - 1) % n], [nx, ny] = points[(i + 1) % n];
      const a = Math.min(r / Math.hypot(px - x, py - y), .45), b = Math.min(r / Math.hypot(nx - x, ny - y), .45);
      const p1 = [x + (px - x) * a, y + (py - y) * a], p2 = [x + (nx - x) * b, y + (ny - y) * b];
      i === 0 ? s.moveTo(...p1) : s.lineTo(...p1);
      s.quadraticCurveTo(x, y, ...p2);
    });
    s.closePath();
  } else points.forEach(([x, y], i) => (i ? s.lineTo(x, y) : s.moveTo(x, y)));
  const g = new THREE.ExtrudeGeometry(s, { depth: width - bevel * 2, bevelEnabled: true, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 6, curveSegments: 10 });
  g.translate(0, 0, -(width - bevel * 2) / 2);
  return g;
}

function wheel(g, x, z, r = .36, w = .24) {
  const side = Math.sign(z);
  add(g, new THREE.TorusGeometry(r - .1, .1, 18, 40), mat(C.tyre, 'rubber'), [x, r, z]).scale.z = w / .2;
  add(g, cyl(r - .11, r - .11, w * .8), mat(0x2a303a, 'rubber'), [x, r, z], [Math.PI / 2, 0, 0]);
  add(g, cyl(r * .52, r * .52, .05), mat(C.chrome, 'chrome'), [x, r, z + side * w * .44], [Math.PI / 2, 0, 0]);
  add(g, new THREE.SphereGeometry(r * .24, 24, 12), mat(C.chrome, 'chrome'), [x, r, z + side * w * .46]).scale.z = .5;
}

export function taxi() {
  const g = new THREE.Group(), W = 1.62;
  // body
  add(g, profile([[-2.02, .42], [-2.08, .98], [-1.95, 1.1], [-.98, 1.14], [.86, 1.12], [1.96, 1.02], [2.06, .9], [2.04, .42]], W), mat(C.blue));
  add(g, box(4.14, .15, W + .03, .05), mat(C.white), [-.01, .8, 0]);
  add(g, box(3.9, .16, W - .14, .05), mat(C.ink, 'matte'), [0, .37, 0]);
  // cabin: glass block, painted pillars, white roof
  add(g, profile([[-1.2, 1.08], [-.86, 1.62], [.42, 1.62], [.96, 1.08]], W - .2, .06), mat(C.glass, 'glass'));
  add(g, profile([[-.98, 1.6], [-.9, 1.72], [.4, 1.72], [.52, 1.6]], W - .12, .05), mat(C.white));
  for (const z of [-1, 1]) {
    const s = z * (W / 2 - .11);
    add(g, box(.075, .66, .07, .02), mat(C.blue), [.735, 1.34, s], [0, 0, .76]);
    add(g, box(.085, .6, .07, .02), mat(C.blue), [-.13, 1.34, s]);
    add(g, box(.12, .66, .07, .02), mat(C.blue), [-1.05, 1.34, s], [0, 0, -.56]);
    add(g, box(.2, .035, .04, .015), mat(C.chrome, 'chrome'), [.05, 1.0, z * (W / 2 + .015)]);
    add(g, box(.2, .035, .04, .015), mat(C.chrome, 'chrome'), [-.95, 1.0, z * (W / 2 + .015)]);
    add(g, box(.012, .5, .02, .005), mat(C.blueDeep, 'matte'), [-.13, .82, z * (W / 2 + .008)]);
    add(g, box(.012, .5, .02, .005), mat(C.blueDeep, 'matte'), [.86, .82, z * (W / 2 + .008)]);
    add(g, box(.1, .12, .16, .04), mat(C.blue), [.74, 1.18, z * (W / 2 + .1)]);
    // round headlights, the face of a Lada
    add(g, cyl(.17, .17, .1), mat(C.chrome, 'chrome'), [2.08, .84, z * .56], [0, 0, Math.PI / 2]);
    add(g, new THREE.SphereGeometry(.14, 28, 16), mat(0xfff3cf, 'glow'), [2.1, .84, z * .56]).scale.x = .5;
    add(g, box(.05, .22, .2, .03), mat(C.red, 'glow'), [-2.1, .84, z * .62]);
    wheel(g, 1.28, z * .74); wheel(g, -1.28, z * .74);
    add(g, new THREE.TorusGeometry(.43, .05, 10, 30, Math.PI), mat(C.blueDeep), [1.28, .4, z * (W / 2 + .005)]);
    add(g, new THREE.TorusGeometry(.43, .05, 10, 30, Math.PI), mat(C.blueDeep), [-1.28, .4, z * (W / 2 + .005)]);
  }
  add(g, box(.05, .24, .72, .02), mat(C.ink, 'matte'), [2.1, .84, 0]);
  for (let i = 0; i < 4; i++) add(g, box(.06, .025, .7, .01), mat(C.chrome, 'chrome'), [2.12, .76 + i * .055, 0]);
  add(g, box(.16, .15, W + .08, .06), mat(C.chrome, 'chrome'), [2.12, .5, 0]);
  add(g, box(.16, .15, W + .08, .06), mat(C.chrome, 'chrome'), [-2.14, .5, 0]);
  add(g, box(.03, .13, .4, .01), mat(C.white), [2.21, .5, 0]);
  add(g, box(.03, .13, .4, .01), mat(C.white), [-2.23, .5, 0]);
  add(g, box(.34, .2, .72, .06), mat(C.sun, 'glow'), [-.1, 1.88, 0]);
  add(g, box(.36, .05, .5, .02), mat(C.ink, 'matte'), [-.1, 1.88, 0]);
  return g;
}

export function minibus() {
  const g = new THREE.Group(), W = 1.7;
  add(g, profile([[-2.3, .4], [-2.36, 1.3], [-2.3, 2.02], [1.0, 2.04], [1.62, 1.92], [2.24, 1.12], [2.34, .9], [2.3, .4]], W, .11), mat(C.blue));
  add(g, profile([[-2.31, 1.82], [-2.24, 2.1], [1.02, 2.12], [1.62, 1.95], [1.7, 1.82]], W + .02, .08), mat(C.white));
  add(g, box(4.62, .2, W + .03, .05), mat(C.white), [-.02, .86, 0]);
  add(g, box(4.3, .16, W - .14, .05), mat(C.ink, 'matte'), [0, .36, 0]);
  for (const z of [-1, 1]) {
    [[-1.92, .62], [-1.18, .7], [-.38, .72], [.42, .7]].forEach(([x, w]) => add(g, box(w, .5, .04, .07), mat(C.glass, 'glass'), [x, 1.5, z * (W / 2 + .005)]));
    add(g, profile([[.86, 1.25], [.86, 1.74], [1.38, 1.74], [1.72, 1.25]], .04, .015), mat(C.glass, 'glass'), [0, 0, z * (W / 2)]);
    add(g, box(.09, .2, .2, .05), mat(C.ink, 'matte'), [1.84, 1.36, z * (W / 2 + .14)]);
    add(g, box(.1, .2, .3, .05), mat(0xfff3cf, 'glow'), [2.37, .84, z * .6]);
    add(g, box(.05, .34, .16, .04), mat(C.red, 'glow'), [-2.36, .92, z * .7]);
    wheel(g, 1.42, z * .77, .37); wheel(g, -1.42, z * .77, .37);
  }
  add(g, box(.05, .82, W - .28, .08), mat(C.glass, 'glass'), [2.03, 1.56, 0], [0, 0, .655]);
  add(g, box(.04, .5, W - .34, .06), mat(C.glass, 'glass'), [-2.36, 1.52, 0]);
  add(g, box(.05, .16, .74, .03), mat(C.ink, 'matte'), [2.4, .84, 0]);
  add(g, box(.16, .2, W + .06, .07), mat(C.white), [2.38, .5, 0]);
  add(g, box(.16, .2, W + .06, .07), mat(C.white), [-2.36, .5, 0]);
  // roof rack with a sack and a jerrycan
  for (const z of [-.6, .6]) add(g, cyl(.025, .025, 2.4), mat(C.chrome, 'chrome'), [-.9, 2.28, z], [0, 0, Math.PI / 2]);
  for (const x of [-2, -1.2, -.4, .2]) add(g, cyl(.025, .025, 1.2), mat(C.chrome, 'chrome'), [x, 2.24, 0], [Math.PI / 2, 0, 0]);
  add(g, box(.8, .3, .7, .14), mat(0xe9d3a4, 'matte'), [-1.4, 2.42, .05]);
  add(g, box(.34, .42, .3, .07), mat(C.sun), [-.55, 2.48, -.2]);
  return g;
}

export function motorbike() {
  const g = new THREE.Group();
  for (const x of [-.86, .92]) {
    add(g, new THREE.TorusGeometry(.36, .1, 18, 44), mat(C.tyre, 'rubber'), [x, .46, 0]);
    add(g, cyl(.29, .29, .06), mat(C.chrome, 'chrome'), [x, .46, 0], [Math.PI / 2, 0, 0]);
    add(g, cyl(.11, .11, .16), mat(C.ink, 'matte'), [x, .46, 0], [Math.PI / 2, 0, 0]);
    add(g, new THREE.TorusGeometry(.49, .035, 8, 26, 2.2), mat(C.blue), [x, .46, 0], [0, 0, .48]).scale.z = 4;
  }
  add(g, box(.66, .42, .32, .1), mat(0x323b49, 'matte'), [.02, .56, 0]);
  add(g, cyl(.13, .13, .4), mat(C.chrome, 'chrome'), [.12, .58, 0], [Math.PI / 2, 0, 0]);
  add(g, profile([[-.2, .86], [-.14, 1.12], [.42, 1.2], [.62, 1.02], [.5, .82]], .42, .11), mat(C.blue));
  add(g, box(.94, .15, .36, .07), mat(C.ink, 'rubber'), [-.52, 1.0, 0], [0, 0, .06]);
  add(g, profile([[-1.0, .74], [-1.06, .92], [-.2, .92], [-.1, .7]], .32, .06), mat(C.blue));
  for (const z of [-.13, .13]) add(g, cyl(.035, .035, .98), mat(C.chrome, 'chrome'), [.76, .86, z], [0, 0, .36]);
  add(g, cyl(.028, .028, .84), mat(C.ink, 'rubber'), [.56, 1.34, 0], [Math.PI / 2, 0, 0]);
  for (const z of [-1, 1]) { add(g, cyl(.045, .045, .18), mat(C.ink, 'rubber'), [.56, 1.34, z * .42], [Math.PI / 2, 0, 0]);
    add(g, cyl(.015, .015, .26), mat(C.chrome, 'chrome'), [.56, 1.46, z * .3], [z * .3, 0, 0]); add(g, cyl(.08, .08, .03), mat(C.chrome, 'chrome'), [.55, 1.6, z * .34], [0, 0, Math.PI / 2]); }
  add(g, new THREE.SphereGeometry(.17, 28, 18), mat(C.blue), [.76, 1.14, 0]);
  add(g, new THREE.SphereGeometry(.14, 28, 18), mat(0xfff3cf, 'glow'), [.85, 1.14, 0]);
  add(g, cyl(.06, .075, .9), mat(C.chrome, 'chrome'), [-.55, .4, .22], [0, 0, 1.5]);
  // delivery box
  add(g, box(.76, .7, .72, .09), mat(C.sun), [-.86, 1.46, 0]);
  add(g, box(.79, .1, .75, .04), mat(C.ink, 'matte'), [-.86, 1.72, 0]);
  add(g, box(.3, .3, .76, .06), mat(C.white), [-.86, 1.42, 0]);
  return g;
}

/** A mesob table with injera and wot. */
export function food() {
  const g = new THREE.Group();
  const band = [0xd98a35, 0xc2412d, 0xffc21a, 0x2f8f57, 0xd98a35, 0x1259c9, 0xffc21a, 0xc2412d];
  band.forEach((c, i) => { const y = .12 + i * .13, r = .86 - Math.sin(i / 7 * Math.PI) * .3;
    add(g, new THREE.TorusGeometry(r, .085, 14, 60), mat(c, 'clay'), [0, y, 0], [Math.PI / 2, 0, 0]); });
  add(g, cyl(.62, .7, 1), mat(0xb9722c, 'clay'), [0, .56, 0]);
  add(g, cyl(1.62, 1.5, .14, 72), mat(0xc98a45, 'clay'), [0, 1.2, 0]);
  [0xc2412d, 0xffc21a, 0x2f8f57].forEach((c, i) => add(g, new THREE.TorusGeometry(1.62 - i * .02, .05, 12, 80), mat(c, 'clay'), [0, 1.2 + i * .07, 0], [Math.PI / 2, 0, 0]));
  add(g, cyl(1.46, 1.46, .09, 72), mat(0xd9bf95, 'matte'), [0, 1.33, 0]);
  const rnd = seeded(7);
  for (let i = 0; i < 150; i++) { const a = rnd() * 6.283, r = Math.sqrt(rnd()) * 1.4; add(g, cyl(.022, .022, .012, 8), mat(0xb99768, 'matte'), [Math.cos(a) * r, 1.378, Math.sin(a) * r]); }
  const wot = (x, z, r, c, h = .16) => { const m = add(g, new THREE.SphereGeometry(r, 32, 18), mat(c, 'clay'), [x, 1.37, z]); m.scale.y = h / r;
    for (let i = 0; i < 12; i++) { const a = rnd() * 6.283, q = Math.sqrt(rnd()) * r * .8; add(g, new THREE.SphereGeometry(.05 + rnd() * .03, 10, 8), mat(new THREE.Color(c).offsetHSL(0, 0, (rnd() - .4) * .12).getHex(), 'clay'), [x + Math.cos(a) * q, 1.37 + h * .8, z + Math.sin(a) * q]); } };
  wot(0, 0, .44, 0xa9301e, .2);
  [[0xe5a11c], [0x3f8f4d], [0xd9782a], [0x6aa84f], [0xf0d9a8], [0xc2412d]].forEach(([c], i) => { const a = i / 6 * 6.283 + .3; wot(Math.cos(a) * .92, Math.sin(a) * .92, .29, c); });
  const egg = add(g, new THREE.SphereGeometry(.17, 28, 20), mat(0xfffdf6), [.04, 1.6, .06]); egg.scale.set(1.25, .8, 1);
  add(g, new THREE.SphereGeometry(.085, 20, 14), mat(C.sun), [.04, 1.71, .06]).scale.y = .5;
  for (const [a, r] of [[2.3, 1.36], [2.75, 1.38], [3.2, 1.36]]) add(g, cyl(.13, .13, .62), mat(0xe2c99f, 'matte'), [Math.cos(a) * r, 1.46, Math.sin(a) * r], [Math.PI / 2, 0, a + .5]);
  return g;
}

export function grocery() {
  const g = new THREE.Group(), rnd = seeded(3);
  for (let i = 0; i < 9; i++) { const y = .1 + i * .125, r = 1.0 + i * .045; add(g, new THREE.TorusGeometry(r, .07, 12, 70), mat(i % 3 === 1 ? 0xb8742f : 0xdfa250, 'clay'), [0, y, 0], [Math.PI / 2, 0, 0]).scale.set(1.25, .92, 1); }
  for (let i = 0; i < 34; i++) { const a = i / 34 * 6.283; add(g, cyl(.035, .035, 1.12, 10), mat(0xc78538, 'clay'), [Math.cos(a) * 1.24 * 1.19, .6, Math.sin(a) * .93 * 1.19], [Math.sin(a) * .2, 0, -Math.cos(a) * .22]); }
  add(g, cyl(1.12, .98, 1.0, 50), mat(0x9a5c22, 'clay'), [0, .56, 0]).scale.set(1.22, 1, .9);
  add(g, new THREE.TorusGeometry(1.42, .085, 14, 60, Math.PI), mat(0xb8742f, 'clay'), [0, 1.16, 0]).scale.y = .98;
  const ball = (x, y, z, r, c) => { add(g, new THREE.SphereGeometry(r, 32, 22), mat(c), [x, y, z]).scale.y = .88; add(g, cyl(.02, .035, .14, 8), mat(0x3c6b32, 'clay'), [x, y + r * .9, z], [.3, 0, .2]); };
  ball(-.78, 1.3, .32, .34, 0xd8392b); ball(-.3, 1.38, .5, .32, 0xe2482f); ball(.98, 1.28, -.1, .3, 0xd8392b); ball(-.62, 1.32, -.42, .33, 0xf09a27); ball(-.1, 1.42, -.05, .33, 0xf2a52e);
  for (let i = 0; i < 4; i++) { const m = add(g, new THREE.TorusGeometry(.62, .1, 14, 26, 1.5), mat(0xffcf33), [.42, 1.0, .42 - i * .13], [0, .25, .75 - i * .1]); m.scale.z = 1.1; }
  for (let i = 0; i < 26; i++) { const a = rnd() * 6.283, r = rnd() * .3; add(g, new THREE.SphereGeometry(.2 + rnd() * .1, 14, 10), mat(i % 3 ? 0x3f9a4c : 0x5bb565, 'clay'), [.5 + Math.cos(a) * r, 1.62 + rnd() * .3, -.42 + Math.sin(a) * r]).scale.y = .7; }
  for (const [x, z, t] of [[.05, -.55, -.2], [.2, -.62, .12]]) add(g, new THREE.ConeGeometry(.13, 1.1, 24), mat(0xf07f22, 'clay'), [x, 1.6, z], [0, 0, t]);
  add(g, box(.4, .92, .4, .06), mat(C.white), [.72, 1.55, .12], [0, .3, -.12]); add(g, box(.41, .3, .41, .05), mat(C.blue), [.72, 1.5, .12], [0, .3, -.12]);
  return g;
}

export function parcel() {
  const g = new THREE.Group();
  add(g, box(2.3, 1.55, 1.9, .06), mat(0xd9a261, 'clay'), [0, .79, 0]);
  add(g, box(2.32, 1.57, .36, .04), mat(C.blue), [0, .79, 0]);
  add(g, box(.36, 1.575, 1.92, .04), mat(C.blue), [0, .79, 0]);
  for (const s of [-1, 1]) { const m = add(g, new THREE.TorusGeometry(.27, .085, 14, 34), mat(C.sun), [s * .27, 1.78, 0], [.2, 0, s * .5]); m.scale.set(1.15, .8, 1.8); }
  add(g, new THREE.SphereGeometry(.15, 22, 16), mat(C.sun), [0, 1.66, 0]);
  add(g, box(.78, .5, .03, .02), mat(C.white, 'matte'), [.68, .92, .955]);
  [[.55, .16], [.5, .04], [.36, -.08]].forEach(([w, y]) => add(g, box(w, .045, .035, .01), mat(0x93a3b6, 'matte'), [.68 - (.55 - w) / 2, .92 + y, .96]));
  add(g, box(1.1, .72, .95, .05), mat(0xe8bd85, 'clay'), [1.45, .37, 1.05], [0, .35, 0]);
  add(g, box(1.11, .14, .96, .03), mat(C.sun), [1.45, .37, 1.05], [0, .35, 0]);
  return g;
}

export function seeded(s) { return () => ((s = Math.imul(s ^ (s >>> 15), 2246822519) + 0x9e3779b9 | 0) >>> 0) / 4294967296; }
