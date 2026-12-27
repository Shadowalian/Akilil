// The quiet side of Addis Ababa: a lakeside church garden with the city
// across the water. Same town, light and materials as the Service apps' art,
// seen from the other bank. The sky, sun, stars, birds and lanterns are drawn
// by the app (packages/core/lib/src/ui/quiet_city.dart), so they can move.
import * as THREE from 'three';
import { C, add, box, cyl, mat, seeded } from './models.js';

export const TIMES = {
  dawn: { haze: '#ffd0a6', water: 0x9a9ccf, sun: 0xffb98a, sunPos: [-9, 5, 9], power: 3, env: .45, fill: 0x8fa8ff, lights: .5, hill: [0x7b86c9, 0x9d8fc4], grass: 0x6fae7e },
  day: { haze: '#cfeaff', water: 0x5fb0ee, sun: 0xfff3dd, sunPos: [-6, 11, 10], power: 3.1, env: .62, fill: 0xbfdcff, lights: 0, hill: [0x4c9a78, 0x6db08a], grass: 0x86c793 },
  dusk: { haze: '#e8786f', water: 0xa5508f, sun: 0xff8a4a, sunPos: [10, 4, 8], power: 3.4, env: .4, fill: 0x7a6bff, lights: .9, hill: [0x4b3d86, 0x7c4a86], grass: 0x5d9a6c },
  night: { haze: '#16305f', water: 0x0f2658, sun: 0x9db9ff, sunPos: [-7, 9, 9], power: .8, env: .16, fill: 0x3d5cff, lights: 1.6, hill: [0x101f45, 0x18305f], grass: 0x3c7a62 },
};
const flat = (color, extra = {}) => new THREE.MeshStandardMaterial({ color, roughness: .82, ...extra });
const glow = (color, lit, off) => new THREE.MeshStandardMaterial({ color: lit ? color : off, emissive: color, emissiveIntensity: lit * 1.1 });

function tower(g, rnd, lit, [x, z], w, h, d, wall, crown) {
  add(g, box(w, h, d, .05, 2), flat(wall), [x, h / 2, z]);
  add(g, box(w + .06, .07, d + .06, .02, 1), flat(0xffffff), [x, h + .02, z]);
  const rows = Math.round(h / .36), cols = Math.round(w / .3), n = Math.max(2, Math.round(d / .3));
  const dark = flat(0x3a5a8c, { roughness: .12, metalness: .55 }), warm = [0xffd27a, 0xffe6ae, 0xffb95a].map((c) => glow(c, lit, c));
  const win = new THREE.PlaneGeometry(w / cols * .56, h / rows * .5), side = new THREE.PlaneGeometry(d / n * .56, h / rows * .5);
  const pick = () => (lit && rnd() < .32 + lit * .2 ? warm[Math.floor(rnd() * 3)] : dark);
  for (let r = 0; r < rows; r++) {
    for (let c = 0; c < cols; c++) add(g, win, pick(), [x - w / 2 + (c + .5) * w / cols, (r + .62) * h / rows, z + d / 2 + .006]).castShadow = false;
    for (let c = 0; c < n; c++) for (const s of [-1, 1]) add(g, side, pick(), [x + s * (w / 2 + .006), (r + .62) * h / rows, z - d / 2 + (c + .5) * d / n], [0, s * Math.PI / 2, 0]).castShadow = false;
  }
  if (crown === 'tank') { add(g, cyl(.16, .16, .26, 20), flat(0x1d2836), [x + w * .2, h + .2, z]); add(g, box(.3, .16, .3, .03, 1), flat(0xd9dfe7), [x - w * .2, h + .12, z]); }
  if (crown === 'mast') { add(g, cyl(.02, .035, .9, 10), flat(0xe8edf4), [x, h + .5, z]); add(g, new THREE.SphereGeometry(.05, 12, 10), glow(0xff4a3a, .6 + lit * 2, 0xff4a3a), [x, h + .97, z]); }
}

function headquarters(g, lit, [x, z], H = 6.2) {
  const pts = [];
  for (let i = 0; i <= 40; i++) { const t = i / 40; pts.push(new THREE.Vector2(.68 * (t < .62 ? 1 + .06 * Math.sin(t / .62 * Math.PI) : Math.cos((t - .62) / .38 * Math.PI / 2) ** .62), t * H)); }
  add(g, new THREE.LatheGeometry(pts, 48), new THREE.MeshPhysicalMaterial({ color: 0x2c68b8, roughness: .1, metalness: .45, clearcoat: 1, emissive: 0x3f7fe0, emissiveIntensity: lit * .22 }), [x, 0, z]);
  const rib = flat(0xf4f7fb, { emissive: 0xffe2ac, emissiveIntensity: lit * .5 });
  for (let i = 1; i < 20; i++) { const t = i / 21, p = pts[Math.round(t * 40)]; add(g, new THREE.TorusGeometry(p.x + .012, .018, 8, 56), rib, [x, t * H, z], [Math.PI / 2, 0, 0]); }
}

function tree(g, rnd, [x, y, z], s = 1, colors = [0x2f8f57, 0x3ea367, 0x57b276]) {
  add(g, cyl(.03 * s, .05 * s, .34 * s, 8), flat(0x7a5432), [x, y + .15 * s, z]);
  const c = colors[Math.floor(rnd() * colors.length)];
  for (let i = 0; i < 5; i++) add(g, new THREE.IcosahedronGeometry((.17 + rnd() * .09) * s, 3), flat(c), [x + (rnd() - .5) * .26 * s, y + (.4 + rnd() * .22) * s, z + (rnd() - .5) * .26 * s]);
}

/** The church, close enough here for its porch, steps and lit windows. */
function church(lit) {
  const g = new THREE.Group(), wall = flat(0xf6e8cb, { flatShading: true }), trim = flat(0xfffaf0), roof = flat(0x2f8f57, { flatShading: true, roughness: .5 }), gold = mat(C.sun, 'glow');
  for (let i = 0; i < 3; i++) add(g, cyl(1.12 - i * .09, 1.12 - i * .09, .06, 8), trim, [0, .03 + i * .06, 0]);
  add(g, cyl(.7, .72, .66, 8), wall, [0, .5, 0]);
  for (let i = 0; i < 8; i++) {
    const a = i / 8 * 6.283, m = a + .3927; // a: a corner, m: the middle of a wall
    add(g, cyl(.028, .034, .62, 12), trim, [Math.cos(a) * .86, .49, Math.sin(a) * .86]);
    const door = i === 1, k = new THREE.Group(); k.position.set(Math.cos(m) * .652, 0, Math.sin(m) * .652); k.rotation.y = -m + Math.PI / 2; g.add(k);
    add(k, box(door ? .24 : .17, door ? .44 : .3, .03, .02, 1), glow(0xffcf6e, lit, door ? 0x1259c9 : 0x2f6fb0), [0, door ? .4 : .48, .01]);
    add(k, new THREE.CylinderGeometry(door ? .12 : .085, door ? .12 : .085, .03, 20), glow(0xffcf6e, lit, door ? 0x1259c9 : 0x2f6fb0), [0, door ? .62 : .63, .01], [Math.PI / 2, 0, 0]);
  }
  add(g, cyl(.95, .97, .05, 8), trim, [0, .82, 0]);
  add(g, new THREE.ConeGeometry(1.12, .46, 8), roof, [0, 1.07, 0]);
  add(g, cyl(.42, .44, .32, 8), wall, [0, 1.3, 0]);
  for (let i = 0; i < 8; i++) { const m = i / 8 * 6.283 + .3927; add(g, box(.1, .16, .03, .01, 1), glow(0xffcf6e, lit, 0x2f6fb0), [Math.cos(m) * .395, 1.3, Math.sin(m) * .395], [0, -m + Math.PI / 2, 0]); }
  add(g, new THREE.ConeGeometry(.6, .5, 8), roof, [0, 1.71, 0]);
  add(g, new THREE.SphereGeometry(.05, 16, 12), gold, [0, 1.98, 0]); add(g, cyl(.016, .016, .34, 8), gold, [0, 2.14, 0]);
  add(g, box(.2, .035, .035, .01, 1), gold, [0, 2.2, 0]); add(g, box(.11, .03, .03, .01, 1), gold, [0, 2.1, 0]);
  return g;
}

/** Two chairs turned to each other over coffee. */
function conversation() {
  const g = new THREE.Group(), wood = mat(0xb87b3c, 'clay');
  const chair = (x, dir, color) => { const c = new THREE.Group(); c.position.set(x, 0, 0); c.rotation.y = dir; g.add(c);
    add(c, box(.42, .1, .42, .04), mat(color, 'clay'), [0, .27, 0]); add(c, box(.1, .46, .42, .045), mat(color, 'clay'), [-.19, .5, 0], [0, 0, .16]);
    for (const [a, b] of [[-.15, -.15], [-.15, .15], [.15, -.15], [.15, .15]]) add(c, cyl(.017, .013, .24, 8), wood, [a, .12, b]); };
  chair(-.62, -.3, C.blue); chair(.62, Math.PI + .3, C.sun);
  add(g, cyl(.25, .25, .035, 32), wood, [0, .3, .02]); for (let i = 0; i < 3; i++) add(g, cyl(.015, .015, .3, 8), wood, [Math.cos(i * 2.1) * .14, .15, .02 + Math.sin(i * 2.1) * .14]);
  // jebena and two cups
  const clay = mat(0x3a211a, 'clay'); add(g, new THREE.SphereGeometry(.09, 24, 18), clay, [0, .4, 0]); add(g, cyl(.022, .04, .15, 14), clay, [0, .52, 0]); add(g, cyl(.034, .024, .03, 14), clay, [0, .6, 0]);
  add(g, cyl(.012, .02, .12, 10), clay, [.09, .46, 0], [0, 0, -.8]); add(g, new THREE.TorusGeometry(.05, .011, 8, 20), clay, [-.075, .49, 0]);
  for (const s of [-1, 1]) add(g, cyl(.035, .022, .045, 18), mat(0xffffff, 'clay'), [s * .15, .34, .1]);
  return g;
}

export function lantern() {
  const g = new THREE.Group(), frame = mat(C.blueDeep, 'clay'), y0 = .52, R = .46;
  add(g, cyl(.36, .30, .08, 40), frame, [0, .04, 0]);
  // A round paper shade, brightest round the flame, pinched by bamboo hoops.
  const paper = new THREE.SphereGeometry(R, 48, 48), n = paper.attributes.position, col = [], low = new THREE.Color(0xfff3c4), high = new THREE.Color(0xef7f1e);
  for (let i = 0; i < n.count; i++) {
    const y = n.getY(i) / R, k = 1 + .035 * Math.sqrt(Math.abs(Math.sin((y + 1) * Math.PI * 1.5)));
    n.setXYZ(i, n.getX(i) * k, n.getY(i) * .94, n.getZ(i) * k);
    const c = low.clone().lerp(high, Math.min(1, Math.abs(y + .12) * 1.15)); col.push(c.r, c.g, c.b);
  }
  paper.setAttribute('color', new THREE.Float32BufferAttribute(col, 3));
  add(g, paper, new THREE.MeshBasicMaterial({ vertexColors: true }), [0, y0, 0]);
  for (let i = -2; i <= 2; i++) { const y = i / 3, r = Math.sqrt(1 - y * y) * R + .006; add(g, new THREE.TorusGeometry(r, .009, 6, 48), mat(0xc9701a, 'clay'), [0, y0 + y * R * .94, 0], [Math.PI / 2, 0, 0]); }
  add(g, cyl(.15, .17, .08, 32), frame, [0, .97, 0]);
  add(g, new THREE.TorusGeometry(.10, .014, 8, 24), frame, [0, 1.04, 0]);
  return g;
}

const bank = { c: [-1, -1.2, 11.4], r: [15, 2.0, 7.2] };
const ground = (x, z) => bank.c[1] + bank.r[1] * Math.sqrt(Math.max(0, 1 - ((x - bank.c[0]) / bank.r[0]) ** 2 - ((z - bank.c[2]) / bank.r[2]) ** 2));

/** wide adds more town, hills and trees at the sides. layer: 'far' (hills, city, lake), 'near' (the garden bank) or 'all'. */
export function scene(r, time, { layer = 'all', wide = false, fov = 27, look = [.1, 4.05, 0], from = [1.5, 4.9, 27] } = {}) {
  const T = TIMES[time], lit = T.lights, s = new THREE.Scene(), size = r.getSize(new THREE.Vector2()), far = layer !== 'near', near = layer !== 'far';
  if (layer === 'all') s.background = new THREE.Color(T.haze);
  s.fog = new THREE.Fog(new THREE.Color(T.haze), 30, 84);
  s.add(new THREE.HemisphereLight(T.fill, 0x5a6b52, T.env * 3.4));
  const sun = new THREE.DirectionalLight(T.sun, T.power); sun.position.set(...T.sunPos); sun.castShadow = true;
  sun.shadow.mapSize.set(4096, 4096); sun.shadow.radius = 4; sun.shadow.normalBias = .03; Object.assign(sun.shadow.camera, { left: -16, right: 16, top: 16, bottom: -16, far: 60 }); s.add(sun);

  if (far) {
    const town = (g) => {
      const rnd = seeded(29), walls = [0xf4efe6, 0xdfe8f3, 0xf0c9a0, 0xe8a98c, 0xcfdcec, 0xf6e2b8, 0xb9cde6];
      T.hill.forEach((c, k) => { for (let i = 0; i < 11; i++) { const m = add(g, new THREE.SphereGeometry(4.6 + rnd() * 2.4, 40, 24), flat(c), [-34 + i * 6.6 + rnd() * 2, -1.2 - k * .5, -34 + k * 6]); m.scale.set(1.5, .74 + rnd() * .3 - k * .16, 1); m.castShadow = false; } });
      add(g, box(80, .16, 14, .04, 1), flat(time === 'night' ? 0x1c3a3a : 0x8fc49a), [0, .02, -12.6]);
      add(g, box(80, .2, .22, .04, 1), flat(0xe8edf3), [0, .04, -5.6]);
      headquarters(g, lit, [3.3, -8.6]);
      [[-7.6, 2.3, 2, 'tank'], [-6.1, 3.1, 1, 'mast'], [-4.6, 1.9, 3, 0], [-3.2, 2.7, 0, 'tank'], [-1.7, 3.5, 6, 'mast'], [-.2, 2.2, 5, 0], [1.35, 3.0, 2, 'tank'], [5.1, 3.4, 4, 'mast'], [6.6, 2.2, 3, 0], [8.0, 2.9, 0, 'tank'], [9.5, 2.1, 5, 0], [-9.2, 2.8, 4, 0]]
        .forEach(([x, h, w, c], i) => tower(g, rnd, lit, [x, -7.7 - (i % 3) * .35], 1.1 + rnd() * .2, h, 1.1, walls[w], c));
      for (let i = 0; i < 22; i++) tower(g, rnd, lit, [-13 + i * 1.25 + rnd() * .3, -10.6 - rnd() * 3], .85 + rnd() * .4, 1.6 + rnd() * 3.0, .9, walls[Math.floor(rnd() * 7)], rnd() < .35 ? 'tank' : 0);
      for (let i = 0; i < 46; i++) tree(g, rnd, [-14 + i * .62 + rnd() * .25, .08, -6.2 + (rnd() - .5) * .35], .8 + rnd() * .5);
      if (!wide) return;
      const more = seeded(41);
      for (const e of [-1, 1]) {
        for (let i = 0; i < 7; i++) tower(g, more, lit, [e * (10.9 + i * 1.6), -7.7 - (i % 3) * .4], 1.05 + more() * .25, 1.7 + more() * 1.9, 1.1, walls[Math.floor(more() * 7)], ['tank', 'mast', 0][i % 3]);
        for (let i = 0; i < 9; i++) tower(g, more, lit, [e * (14 + i * 1.3), -10.8 - more() * 2.6], .9 + more() * .4, 1.6 + more() * 2.8, .9, walls[Math.floor(more() * 7)], 0);
        for (let i = 0; i < 18; i++) tree(g, more, [e * (14.5 + i * .62), .08, -6.2 + (more() - .5) * .35], .8 + more() * .5);
      }
    };
    const up = new THREE.Group(); town(up); s.add(up);
    // The lake: the town again, upside down, under tinted water.
    const down = new THREE.Group(); town(down); down.scale.y = -1; down.traverse((m) => { m.castShadow = m.receiveShadow = false; }); s.add(down);
    const bed = new THREE.Mesh(new THREE.PlaneGeometry(120, 60), new THREE.MeshBasicMaterial({ color: T.water, fog: false })); bed.rotation.x = -Math.PI / 2; bed.position.y = -9; s.add(bed);
    const wall = new THREE.Mesh(new THREE.PlaneGeometry(200, 40), new THREE.MeshBasicMaterial({ color: T.water, fog: false })); wall.position.set(0, -20.1, -30); s.add(wall);
    const lake = new THREE.Mesh(new THREE.PlaneGeometry(120, 24.4), new THREE.MeshBasicMaterial({ color: T.water, transparent: true, opacity: .6, fog: false })); lake.rotation.x = -Math.PI / 2; lake.position.set(0, 0, 6.6); s.add(lake);
  }
  if (near) {
    const g = new THREE.Group(), rnd = seeded(8); s.add(g);
    const m = add(g, new THREE.SphereGeometry(1, 96, 64), flat(T.grass), bank.c); m.scale.set(...bank.r);
    const at = (x, z) => [x, ground(x, z), z];
    // church and its stone path
    const ch = church(lit); ch.scale.setScalar(1.5); ch.rotation.y = -.2; ch.position.set(-2.3, ground(-2.3, 8.2) - .05, 8.2); g.add(ch);
    [[-1.55, 9.6], [-1.25, 10.05], [-.85, 10.45], [-.35, 10.75], [.2, 10.95], [.75, 11.0]].forEach(([x, z], i) => add(g, cyl(.2, .21, .05, 7), flat(0xe9e4da), [x, ground(x, z) + .015, z], [0, i, 0]));
    // the conversation, under a jacaranda
    const talk = conversation(); talk.scale.setScalar(1.25); talk.position.set(1.55, ground(1.55, 10.2) - .01, 10.2); talk.rotation.y = -.12; g.add(talk);
    const bloom = [0x8d6bd8, 0xa184e6]; const j = new THREE.Group(); g.add(j); const jx = 3.35, jz = 8.8, jy = ground(jx, jz);
    add(j, cyl(.07, .13, 1.5, 12), flat(0x6d4a30), [jx, jy + .7, jz], [0, 0, .06]); add(j, cyl(.04, .07, .8, 10), flat(0x6d4a30), [jx - .3, jy + 1.45, jz], [0, 0, .7]); add(j, cyl(.04, .07, .7, 10), flat(0x6d4a30), [jx + .26, jy + 1.5, jz], [0, 0, -.6]);
    for (let i = 0; i < 60; i++) { const a = rnd() * 6.283, q = Math.sqrt(rnd()); add(j, new THREE.IcosahedronGeometry(.17 + rnd() * .13, 3), flat(bloom[i % 2]), [jx - .05 + Math.cos(a) * q * 1.15, jy + 1.8 + rnd() * .62 - q * .25, jz + Math.sin(a) * q * .6]); }
    for (let i = 0; i < 40; i++) { const x = jx - 1.5 + rnd() * 2.6, z = jz + .1 + rnd() * 1.6; add(g, new THREE.SphereGeometry(.028, 8, 6), flat(bloom[i % 2]), [x, ground(x, z) + .01, z]); }
    // trees and meskel daisies
    [[-4.6, 8.0, 2.0], [-4.0, 9.0, 1.5], [-5.4, 8.9, 2.1], [-3.75, 7.1, 1.6], [-.55, 6.9, 1.3], [.15, 7.3, 1.05], [4.5, 9.4, 1.8], [4.2, 8.0, 1.5], [5.3, 8.4, 2.0], [-6.3, 8.0, 2.2]].forEach(([x, z, k]) => tree(g, rnd, at(x, z), k));
    if (wide) { const more = seeded(17); for (let i = 0; i < 16; i++) { const x = (i % 2 ? 1 : -1) * (6.6 + Math.floor(i / 2) * .95); tree(g, more, at(x, 7.6 + more() * 1.8), 1.5 + more() * .9, i % 5 === 0 ? [0x8d6bd8] : undefined); } }
    for (let i = 0; i < 90; i++) { const x = -4.2 + rnd() * 8.4, z = 9.4 + rnd() * 3.0; if (Math.abs(x - 1.55) < 1 && z < 11.2) continue; add(g, new THREE.SphereGeometry(.03 + rnd() * .02, 10, 8), flat(C.sun, { emissive: C.sun, emissiveIntensity: .15 }), [x, ground(x, z) + .045, z]); }
    // garden lamps
    for (const [x, z] of [[-.75, 9.1], [3.7, 10.4]]) { const y = ground(x, z); add(g, cyl(.018, .026, .95, 8), flat(0x2a3546), [x, y + .47, z]); add(g, new THREE.SphereGeometry(.085, 20, 14), glow(0xffd98a, .1 + lit * 1.6, 0xffe9b8), [x, y + 1.0, z]);
      if (lit > .3) { const l = new THREE.PointLight(0xffc56a, lit * 3.2, 4.5, 1.6); l.position.set(x, y + .95, z + .2); s.add(l); } }
    if (lit > .3) { const l = new THREE.PointLight(0xffc56a, lit * 3, 4, 1.6); l.position.set(-1.7, 1.3, 9.9); s.add(l); }
  }
  const cam = new THREE.PerspectiveCamera(fov, size.x / size.y, .1, 200); cam.position.set(...from); cam.lookAt(...look); cam.updateMatrixWorld();
  r.toneMappingExposure = time === 'night' ? 1.15 : 1; r.render(s, cam);
  // Places on the picture, as fractions, for the app to draw on.
  const f = (x, y, z) => { const p = new THREE.Vector3(x, y, z).project(cam), q = new THREE.Vector3(x + 1, y, z).project(cam); return [(p.x + 1) / 2, (1 - p.y) / 2, (q.x - p.x) / 2].map((v) => +v.toFixed(4)); };
  const lanterns = [[.75, 2.2], [-.35, -1.9], [1.95, -.6], [.7, -3.0], [2.75, 1.3], [-1.3, -3.6], [1.5, 1.0]].map(([x, z]) => f(x, 0, z));
  return { lanterns, steam: f(1.55, ground(1.55, 10.2) + .8, 10.2), shore: f(0, 0, -5.5), horizon: f(0, 0, -23) };
}
