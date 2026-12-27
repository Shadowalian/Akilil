// Studio: lights an object and frames it on a transparent background.
import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

export function renderer(w, h) {
  const r = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
  r.setSize(w, h); r.setPixelRatio(1);
  r.shadowMap.enabled = true; r.shadowMap.type = THREE.PCFSoftShadowMap;
  r.toneMapping = THREE.NeutralToneMapping; r.toneMappingExposure = .92; // keeps the brand blue blue
  document.body.replaceChildren(r.domElement);
  return r;
}

/** azimuth and elevation in degrees; azimuth 0 looks at the nose. */
export function shoot(r, object, { azimuth = 35, elevation = 16, fov = 22, pad = 1.08, shadow = .34, env = .55 } = {}) {
  const scene = new THREE.Scene();
  const pm = new THREE.PMREMGenerator(r);
  scene.environment = pm.fromScene(new RoomEnvironment(), .03).texture; scene.environmentIntensity = env;
  scene.add(object);
  const key = new THREE.DirectionalLight(0xfff1dc, 2.6); key.position.set(4, 8, 5); key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048); key.shadow.radius = 9; key.shadow.blurSamples = 25; key.shadow.normalBias = .02;
  Object.assign(key.shadow.camera, { left: -5, right: 5, top: 5, bottom: -5 }); scene.add(key);
  const rim = new THREE.DirectionalLight(0x9cc4ff, 1.6); rim.position.set(-6, 4, -5); scene.add(rim);
  const floor = new THREE.Mesh(new THREE.PlaneGeometry(40, 40), new THREE.ShadowMaterial({ opacity: shadow, color: 0x0b1a33 }));
  floor.rotation.x = -Math.PI / 2; floor.receiveShadow = true; scene.add(floor);
  const b = new THREE.Box3().setFromObject(object), c = b.getCenter(new THREE.Vector3()), rad = b.getSize(new THREE.Vector3()).length() / 2;
  const size = r.getSize(new THREE.Vector2()), cam = new THREE.PerspectiveCamera(fov, size.x / size.y, .1, 200);
  const half = Math.tan(fov * Math.PI / 360) * Math.min(1, size.x / size.y), d = rad / Math.sin(Math.atan(half)) * pad;
  const a = azimuth * Math.PI / 180, e = elevation * Math.PI / 180;
  cam.position.set(c.x + d * Math.cos(e) * Math.cos(a), c.y + d * Math.sin(e), c.z + d * Math.cos(e) * Math.sin(a)); cam.lookAt(c);
  r.render(scene, cam);
}
