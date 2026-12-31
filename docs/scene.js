// SPDX-License-Identifier: GPL-3.0-or-later
// The MacBook at the top of the page. Scrolling closes it, puts it to sleep, wakes it up and takes it apart.
import * as THREE from './vendor/three.module.min.js';

const story = document.querySelector('.story'), stage = story.querySelector('.stage'), canvas = stage.querySelector('canvas');
const chapters = [...story.querySelectorAll('.chapter')], labels = [...stage.querySelectorAll('.label')];
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, t) => a + (b - a) * t;
const smooth = t => t * t * (3 - 2 * t);

// One line per chapter. lid: 1 is open. az, el: camera angles in degrees. focus: the part that stays lit.
const KEYS = [
  { lid: 1, apart: 0, night: 0, sun: 1.5, az: -28, el: 13, dist: 9.2, y: .55, focus: null },
  { lid: 0, apart: 0, night: 1, sun: -.25, az: -14, el: 12, dist: 8.6, y: .1, focus: null },
  { lid: 0, apart: 0, night: 0, sun: 1, az: 0, el: 5, dist: 8.6, y: .55, focus: null },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: -34, el: 18, dist: 11.6, y: .3, focus: null },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: -20, el: 44, dist: 8.6, y: -.8, focus: 'battery' },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: 20, el: 42, dist: 7.6, y: -.2, focus: 'chip' },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: 40, el: 30, dist: 7.8, y: -.1, focus: 'wifi' },
];

let renderer;
try { renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true }); } catch { /* The drawing stays. */ }
if (renderer) start();

function start() {
  document.documentElement.classList.add('gl');
  renderer.localClippingEnabled = true;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(30, 1, .1, 60);

  // Light panels that the metal reflects.
  const studio = new THREE.Scene();
  studio.background = new THREE.Color(0x3a4256);
  for (const [x, y, z, w, h, power] of [[0, 6, 0, 7, 7, 5], [-7, 2, 2, 3, 5, 3.5], [7, 2, -1, 2, 5, 3], [0, 1, 8, 9, 1.4, 2.2]]) {
    const panel = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(power, power, power), side: THREE.DoubleSide }));
    panel.position.set(x, y, z); panel.lookAt(0, 0, 0); studio.add(panel);
  }
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(studio, .03).texture;
  const key = new THREE.DirectionalLight(0xffffff, 1.6); key.position.set(-3, 6, 4); scene.add(key);
  const rim = new THREE.DirectionalLight(0xffc24d, 0); rim.position.set(1, 2, -6); scene.add(rim);

  const mac = new THREE.Group(); scene.add(mac);
  const parts = {};
  const W = 3.04, D = 2.12;
  const metal = (color, rough = .36, metalness = .85) => new THREE.MeshStandardMaterial({ color, roughness: rough, metalness });

  /** A flat slab with round corners, lying on the xz plane with its bottom at y = 0. */
  function slab(w, d, h, r, bevel = .012) {
    const x = w / 2 - bevel, z = d / 2 - bevel, s = new THREE.Shape(); r = Math.min(r, x, z);
    s.moveTo(-x + r, -z); s.lineTo(x - r, -z); s.absarc(x - r, -z + r, r, -Math.PI / 2, 0); s.lineTo(x, z - r); s.absarc(x - r, z - r, r, 0, Math.PI / 2);
    s.lineTo(-x + r, z); s.absarc(-x + r, z - r, r, Math.PI / 2, Math.PI); s.lineTo(-x, -z + r); s.absarc(-x + r, -z + r, r, Math.PI, Math.PI * 1.5);
    const g = new THREE.ExtrudeGeometry(s, { depth: Math.max(h - 2 * bevel, .001), bevelEnabled: bevel > 0, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 3, curveSegments: 10 });
    g.translate(0, 0, bevel); g.rotateX(-Math.PI / 2); return g;
  }
  function part(name, lift, parent = mac) {
    const g = new THREE.Group(); g.userData = { lift, lit: 1 }; parent.add(g); parts[name] = g; return g;
  }
  function add(group, geometry, material, x = 0, y = 0, z = 0) {
    const m = new THREE.Mesh(geometry, material); m.position.set(x, y, z); group.add(m); return m;
  }
  function paint(w, h, draw) {
    const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d'), w, h);
    const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; return t;
  }

  // Bottom plate, thin and slightly smaller than the case above it
  const silver = 0xc3c9d4;
  const bottom = part('bottom', -1.5);
  add(bottom, slab(W - .07, D - .07, .03, .13, .01), metal(silver));
  add(bottom, slab(W - .16, D - .16, .012, .1, .002), metal(0x7f8796, .6), 0, .022);
  for (const x of [-1.3, 1.3]) for (const z of [-.86, .86]) add(bottom, new THREE.CylinderGeometry(.075, .075, .025, 24), metal(0x20242c, .9, 0), x, -.012, z);

  // Battery: six cells, half of them full
  const battery = part('battery', -.95), glow = new THREE.MeshStandardMaterial({ color: 0xffa826, emissive: 0xff8a00, emissiveIntensity: .3, roughness: .55 });
  add(battery, slab(2.74, 1.12, .012, .06, .003), metal(0x394254, .7, .3), 0, .056, .38);
  [-1.13, -.68, -.23, .23, .68, 1.13].forEach((x, i) => {
    add(battery, slab(.41, 1.02, .05, .05, .01), metal(0x1b2130, .45, .3), x, .066, .38);
    if (i < 3) add(battery, slab(.33, .92, .012, .035, .004), glow, x, .114, .38);
    else add(battery, slab(.33, .92, .006, .035, .002), metal(0x2c3548, .6, .2), x, .114, .38);
  });

  // Logic board
  const board = part('board', -.4);
  const traces = paint(1024, 256, (c, w, h) => {
    c.fillStyle = '#1b3a63'; c.fillRect(0, 0, w, h); c.strokeStyle = '#3f6ea8'; c.lineWidth = 2;
    for (let i = 0; i < 46; i++) {
      const y = 8 + (i * 53) % (h - 16), x = (i * 137) % w, l = 60 + (i * 71) % 190, k = i % 2 ? 26 : -26;
      c.beginPath(); c.moveTo(x, y); c.lineTo(x + l, y); c.lineTo(x + l + Math.abs(k), y + k); c.lineTo(x + l + 120, y + k); c.stroke();
      c.fillStyle = '#c9a24a'; c.beginPath(); c.arc(x, y, 4, 0, 7); c.fill();
    }
  });
  add(board, slab(2.7, .62, .022, .05, .004), metal(0x1b3a63, .55, .25), 0, .062, -.62);
  const top = add(board, new THREE.PlaneGeometry(2.64, .56), new THREE.MeshStandardMaterial({ map: traces, roughness: .5, metalness: .3 }), 0, .0855, -.62); top.rotation.x = -Math.PI / 2;
  for (const [x, z, w, d] of [[-1.05, -.7, .3, .2], [-1.02, -.46, .2, .14], [.5, -.5, .24, .18], [.5, -.75, .24, .18], [.82, -.62, .16, .3]]) add(board, slab(w, d, .03, .015, .004), metal(0x161a22, .4, .3), x, .085, z);
  for (let i = 0; i < 26; i++) add(board, slab(.035, .02, .015, .004, .002), metal(0xb9a06a, .4), -.72 + (i % 13) * .035, .085, i < 13 ? -.86 : -.4);
  const chip = part('chip', -.4);
  add(chip, slab(.5, .42, .03, .02, .004), metal(0x9aa3b3, .35), -.12, .086, -.62);
  const die = new THREE.MeshStandardMaterial({ color: 0x20283a, emissive: 0xffa51f, emissiveIntensity: 0, roughness: .3, metalness: .5 });
  add(chip, slab(.3, .26, .016, .012, .003), die, -.12, .115, -.62);
  const wifi = part('wifi', -.4), signal = new THREE.MeshStandardMaterial({ color: 0xc3c9d4, emissive: 0xffa51f, emissiveIntensity: 0, roughness: .4, metalness: .6 });
  add(wifi, slab(.24, .24, .035, .02, .004), signal, 1.12, .086, -.62);
  const waves = [];
  for (let i = 0; i < 3; i++) {
    const m = new THREE.MeshBasicMaterial({ color: 0xffc24d, transparent: true, opacity: 0, toneMapped: false, side: THREE.DoubleSide });
    const ring = add(wifi, new THREE.TorusGeometry(.26 + i * .17, .018, 8, 48, Math.PI / 2), m, 1.12, .17, -.62); ring.rotation.z = Math.PI / 4; ring.userData.free = true; waves.push(m);
  }

  // The case with the keyboard. Closed, it hides battery and board.
  const deck = part('deck', .45);
  add(deck, slab(W, D, .143, .16, .02), metal(silver), 0, .027);
  add(deck, slab(2.62, .98, .004, .05, .001), metal(0x1a1e27, .8, .1), 0, .1685, -.34);
  const caps = [];
  const row = (z, d, widths) => { const gap = .032, total = widths.reduce((a, b) => a + b, 0), unit = (2.56 - gap * (widths.length - 1)) / total; let x = -1.28;
    for (const w of widths) { caps.push([x + w * unit / 2, z, w * unit, d]); x += w * unit + gap; } };
  row(-.765, .085, Array(14).fill(1));
  row(-.625, .135, [...Array(13).fill(1), 1.5]); row(-.46, .135, [1.5, ...Array(13).fill(1)]);
  row(-.295, .135, [1.75, ...Array(11).fill(1), 1.75]); row(-.13, .135, [2.25, ...Array(10).fill(1), 2.25]); row(.04, .14, [1, 1, 1, 1.25, 5, 1.25, 1, 1, 1, 1]);
  const capMat = metal(0x0f1218, .62, .1);
  for (const [x, z, w, d] of caps) add(deck, slab(w, d, .014, .022, .003), capMat, x, .171, z);
  add(deck, slab(1.24, .74, .004, .05, .001), metal(0xaab1be, .3), 0, .1685, .6);

  // Lid with display. Its origin is the hinge.
  const hinge = new THREE.Group(); hinge.position.set(0, .178, -D / 2 + .05); mac.add(hinge);
  const display = part('display', 1.15, hinge), lid = part('lid', 1.75, hinge);
  add(lid, slab(W, D, .045, .16), metal(silver), 0, .022, D / 2 - .05);
  add(display, slab(W - .03, D - .03, .02, .15, .004), metal(0x0b0d12, .25, .3), 0, .002, D / 2 - .05);
  const picture = new THREE.MeshBasicMaterial({ color: 0xffffff, toneMapped: false });
  const screen = add(display, new THREE.PlaneGeometry(W - .17, D - .19), picture, 0, .0005, D / 2 - .04); screen.rotation.x = Math.PI / 2;
  const add2 = add(display, new THREE.PlaneGeometry(W - .5, D - .5), new THREE.MeshStandardMaterial({ color: 0x2a3550, roughness: .35, metalness: .4 }), 0, .0235, D / 2 - .05); add2.rotation.x = -Math.PI / 2;

  const panel = new Image();
  panel.onload = () => {
    picture.map = paint(1740, 1170, (c, w, h) => {
      c.fillStyle = '#17294d'; c.fillRect(0, 0, w, h);
      c.fillStyle = '#ffc24d'; c.beginPath(); c.arc(w * .36, h * .8, 250, Math.PI, 0); c.fill();
      c.strokeStyle = '#ffc24d'; c.lineWidth = 58; c.lineCap = 'round';
      for (let a = 15; a <= 165; a += 30) { const r = a * Math.PI / 180, x = w * .36, y = h * .8; c.beginPath(); c.moveTo(x + 345 * Math.cos(r), y - 345 * Math.sin(r)); c.lineTo(x + 465 * Math.cos(r), y - 465 * Math.sin(r)); c.stroke(); }
      c.fillStyle = '#0f1d39'; c.fillRect(0, h * .8, w, h * .2);
      c.fillStyle = 'rgba(255,255,255,.9)'; c.fillRect(0, 0, w, 44);
      c.fillStyle = '#17294d'; c.font = '600 26px system-ui'; c.fillText('Wakebook', 34, 31); c.textAlign = 'right'; c.fillText('50%', w - 40, 31);
      const ih = 1050, iw = ih * panel.width / panel.height * .98, x = w - iw - 30, y = 62;
      c.beginPath(); c.roundRect(x, y, iw, ih, 30); c.fillStyle = '#fff'; c.fill(); c.save(); c.clip(); c.drawImage(panel, x, y, iw, ih); c.restore();
    });
    picture.needsUpdate = true; wake();
  };
  panel.src = canvas.dataset.panel;

  // The sun always faces the viewer and is cut off at the height of the Mac, like in the app icon.
  const horizon = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0), sun = new THREE.Group(); scene.add(sun);
  const gold = new THREE.MeshBasicMaterial({ color: 0xffc24d, clippingPlanes: [horizon], toneMapped: false });
  sun.add(new THREE.Mesh(new THREE.CircleGeometry(1.05, 64), gold));
  const rays = new THREE.Group(); sun.add(rays);
  for (let a = 15; a < 360; a += 30) {
    const ray = new THREE.Mesh(new THREE.CapsuleGeometry(.13, .5, 6, 12), gold), r = a * Math.PI / 180;
    ray.position.set(Math.cos(r) * 1.72, Math.sin(r) * 1.72, 0); ray.rotation.z = r - Math.PI / 2; rays.add(ray);
  }

  // Soft shadow under the Mac
  const shade = new THREE.Mesh(new THREE.PlaneGeometry(4.5, 3.4), new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, map: paint(256, 256, (c, w) => {
    const g = c.createRadialGradient(w / 2, w / 2, 0, w / 2, w / 2, w / 2); g.addColorStop(0, 'rgba(15,28,56,.55)'); g.addColorStop(.55, 'rgba(15,28,56,.25)'); g.addColorStop(1, 'rgba(15,28,56,0)');
    c.fillStyle = g; c.fillRect(0, 0, w, w); }) }));
  shade.rotation.x = -Math.PI / 2; shade.position.y = -.03; scene.add(shade);

  // Every mesh gets its own material, so a part can fade on its own.
  for (const g of Object.values(parts)) g.traverse(m => { if (m.isMesh && !m.userData.free && ![glow, die, signal, picture].includes(m.material)) m.material = m.material.clone(); });

  const day = new THREE.Color(0xcfe3f7), dark = new THREE.Color(0x17294d), sky = new THREE.Color();
  let width, height, target = 0, now = -1, last = 0, frame = 0, visible = true, narrow = false;

  function measure() {
    width = stage.clientWidth; height = stage.clientHeight; narrow = width < 832;
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2)); renderer.setSize(width, height, false);
    camera.aspect = width / height; read(); now = -1; wake();
  }
  function read() {
    const middle = innerHeight / 2; target = 0;
    chapters.forEach((c, i) => {
      const r = c.getBoundingClientRect(), d = (r.top + r.height / 2 - middle) / r.height;
      if (d < .5) target = clamp(i - d, 0, KEYS.length - 1);
      // The first text is there from the start, the last one leaves with the scene.
      const seen = i === 0 && d > 0 ? 1 : 1 - clamp((Math.abs(d) - .22) / .24);
      c.firstElementChild.style.opacity = seen; c.firstElementChild.style.visibility = seen < .02 ? 'hidden' : '';
    });
  }
  const at = new THREE.Vector3(), up = new THREE.Vector3(), dir = new THREE.Vector3();

  function draw(time) {
    frame = 0;
    const step = Math.min((time - last) / 1000, .05); last = time;
    if (now < 0 || calm.matches) now = calm.matches ? Math.round(target) : target; else now += (target - now) * (1 - Math.exp(-step * 7));
    if (Math.abs(target - now) < .0005) now = target;
    const i = Math.min(Math.floor(now), KEYS.length - 2), t = smooth(clamp((now - i - .15) / .7)), a = KEYS[i], b = KEYS[i + 1];
    const v = k => mix(a[k], b[k], t), apart = v('apart'), night = v('night'), open = v('lid');

    hinge.rotation.x = -open * 1.92;
    for (const [name, g] of Object.entries(parts)) {
      // The layers leave one after the other, from the outside in.
      const order = { lid: 0, bottom: 0, display: .12, battery: .12, deck: .24 }[name] ?? .3;
      g.position.y = g.userData.lift * smooth(clamp((apart - order) / .7)) * (1 - open);
      const lit = k => !k || k === name || (k === 'chip' || k === 'wifi') && name === 'board' ? 1 : .07;
      const see = mix(lit(a.focus), lit(b.focus), t);
      g.traverse(m => { if (!m.isMesh || m.userData.free) return; const ghost = see < .99; if (m.material.transparent !== ghost) { m.material.transparent = ghost; m.material.needsUpdate = true; } m.material.opacity = see; m.material.depthWrite = see > .5; });
    }
    const on = k => mix(a.focus === k, b.focus === k, t);
    glow.emissiveIntensity = .28 + on('battery') * .3; die.emissiveIntensity = .5 * apart + on('chip') * 1.3; signal.emissiveIntensity = on('wifi') * .8;
    waves.forEach((m, n) => { m.opacity = clamp(on('wifi') * 3.4 - n * .9) * .95; });
    picture.color.setScalar(mix(.04, 1, open));

    // Camera. On a wide window the Mac stands right of the text, on a phone above it.
    const focused = (a.focus ? 1 - t : 0) + (b.focus ? t : 0), named = apart * (1 - focused);
    const tight = clamp((1360 - width) / 1360); // room for the names in a small window
    const az = v('az') * Math.PI / 180, el = v('el') * Math.PI / 180, dist = v('dist') * Math.max(1, narrow ? (.78 / camera.aspect + .1) * (1 + open * .22 + named * .2) : 1.5 / camera.aspect) * (narrow ? 1 : 1 + named * tight * .5);
    at.set(0, v('y'), 0); dir.set(Math.sin(az) * Math.cos(el), Math.sin(el), Math.cos(az) * Math.cos(el));
    camera.position.copy(at).addScaledVector(dir, dist); camera.lookAt(at);
    camera.setViewOffset(width, height, narrow ? width * .17 * named : -width * (.225 - named * tight * .22), narrow ? height * (.2 + open * .075 + focused * .05) : 0, width, height); camera.updateMatrixWorld();

    up.set(0, 1, 0).applyQuaternion(camera.quaternion);
    horizon.setFromNormalAndCoplanarPoint(up, at.set(0, .14, 0));
    sun.quaternion.copy(camera.quaternion);
    const high = v('sun'), scale = mix(1.22, 1, clamp(high));
    sun.position.set(0, .14, 0).addScaledVector(dir, -2.6).addScaledVector(up, (high - 1) * 1.9 + .06); sun.scale.setScalar(scale); sun.visible = high > -.2;
    rays.rotation.z = calm.matches ? 0 : Math.round(high) === 1 && t === 1 ? 0 : (1 - high) * .5;
    rim.intensity = (1 - night) * .9 + apart * 1.1; key.intensity = mix(1.7, .9, night); scene.environmentIntensity = mix(1, .62, night) + apart * .2;
    shade.material.opacity = (1 - apart) * mix(.9, .7, night); shade.visible = apart < .98;

    sky.lerpColors(day, dark, night); story.style.backgroundColor = stage.style.backgroundColor = '#' + sky.getHexString();
    story.classList.toggle('night', night > .5);

    // Names of the parts, attached to the right edge of each layer
    const show = clamp((apart - .8) * 5) * (1 - clamp(focused * 3));
    for (const l of labels) {
      const g = parts[l.dataset.part], [x, y, z] = l.dataset.at.split(',').map(Number);
      at.set(x, y, z); g.localToWorld(at); at.project(camera);
      l.style.transform = `translate(${(at.x + 1) / 2 * width}px, ${(1 - at.y) / 2 * height}px)`; l.style.opacity = show; l.style.visibility = show < .02 ? 'hidden' : 'visible';
    }
    renderer.render(scene, camera);
    if (now !== target && !calm.matches) wake();
  }
  function wake() { if (!frame && visible) frame = requestAnimationFrame(draw); }

  addEventListener('scroll', () => { read(); wake(); }, { passive: true });
  new ResizeObserver(measure).observe(stage);
  new IntersectionObserver(([e]) => { visible = e.isIntersecting; if (visible) wake(); }).observe(story);
  measure();
}
