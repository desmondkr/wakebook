// SPDX-License-Identifier: GPL-3.0-or-later
// The MacBook at the top of the page. Scrolling closes it, puts it to sleep, wakes it up and takes it apart.
import * as THREE from './vendor/three.module.min.js';

const story = document.querySelector('.story'), stage = story.querySelector('.stage'), canvas = stage.querySelector('canvas');
const chapters = [...story.querySelectorAll('.chapter')], labels = [...stage.querySelectorAll('.label')];
const calm = matchMedia('(prefers-reduced-motion: reduce)');
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x)), mix = (a, b, t) => a + (b - a) * t;
const smooth = t => t * t * (3 - 2 * t);

// One line per chapter. lid: 1 is open. az, el: camera angles in degrees. focus: the part that stays, the others fade out.
const KEYS = [
  { lid: 1, apart: 0, night: 0, sun: 1.33, az: -28, el: 13, dist: 11.6, y: .55, focus: null },
  { lid: 0, apart: 0, night: 1, sun: -.25, az: -14, el: 12, dist: 10.8, y: .1, focus: null },
  { lid: 0, apart: 0, night: 0, sun: 1, az: 0, el: 5, dist: 10.8, y: .55, focus: null },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: -34, el: 15, dist: 15.6, y: .42, focus: null },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: -24, el: 34, dist: 9.5, y: -.9, z: .4, focus: 'battery' },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: 18, el: 40, dist: 9, y: -.38, z: -.64, focus: 'chip' },
  { lid: 0, apart: 1, night: 1, sun: -.25, az: 32, el: 26, dist: 8.8, x: .1, y: -.24, z: -.64, focus: 'wifi' },
];

let renderer;
try { renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true }); } catch { /* The drawing stays. */ }
if (renderer && CanvasRenderingContext2D.prototype.roundRect) try { start(); } catch (e) { document.documentElement.classList.remove('gl'); console.error(e); }
else document.documentElement.classList.remove('gl');

function start() {
  document.documentElement.classList.add('gl');
  renderer.localClippingEnabled = true;
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.shadowMap.enabled = true;
  const scene = new THREE.Scene(), camera = new THREE.PerspectiveCamera(24, 1, 2, 60);

  // Light panels that the metal reflects.
  const studio = new THREE.Scene();
  studio.background = new THREE.Color(0x8b919c);
  for (const [x, y, z, w, h, power] of [[0, 7, 1, 9, 6, 3.4], [-8, 3, 3, 4, 6, 2.6], [8, 2, 0, 3, 6, 1.6], [0, -1, 9, 12, 4, 2.2], [0, -5, 3, 10, 8, 1], [0, 3, -9, 10, 3, 1.8]]) {
    const panel = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(power, power, power), side: THREE.DoubleSide }));
    panel.position.set(x, y, z); panel.lookAt(0, 0, 0); studio.add(panel);
  }
  const reflect = () => { scene.environment = new THREE.PMREMGenerator(renderer).fromScene(studio, .04).texture; };
  reflect(); canvas.addEventListener('webglcontextrestored', () => { reflect(); pose = ''; wake(); });
  const key = new THREE.DirectionalLight(0xffffff, 1.5); key.position.set(-2.5, 7, 3.5); key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048); key.shadow.autoUpdate = false; key.shadow.radius = 5; key.shadow.bias = -.0004; key.shadow.normalBias = .012;
  Object.assign(key.shadow.camera, { left: -2.6, right: 2.6, top: 3, bottom: -3, near: 2, far: 14 }); scene.add(key);
  const rim = new THREE.DirectionalLight(0xffffff, 0); rim.position.set(1.5, 1.2, -6); scene.add(rim);

  // One unit is 10 cm. Width, depth and thickness follow a 13 inch MacBook Air: 30.4 x 21.5 cm, closed 1.1 cm.
  const W = 3.04, D = 2.15, H = .076, LID = .036;
  const mac = new THREE.Group(); scene.add(mac);
  const parts = {};
  const metal = (color, roughness = .34, metalness = .9) => new THREE.MeshStandardMaterial({ color, roughness, metalness });
  const matt = (color, roughness = .6) => new THREE.MeshStandardMaterial({ color, roughness, metalness: 0 });

  /** A flat slab with round corners and softly rounded edges, bottom at y = 0. Exact normals, so no facets show. */
  function slab(w, d, h, r, top = .006, low = top) {
    const corner = w > .5 ? 14 : 5, soft = w > .5 ? 6 : 2, ring = [], position = [], normal = [], uv = [], index = [];
    for (const [k, x, z] of [[0, 1, 1], [1, -1, 1], [2, -1, -1], [3, 1, -1]]) for (let i = 0; i <= corner; i++) {
      const a = (k + i / corner) * Math.PI / 2; ring.push([x * (w / 2 - r), z * (d / 2 - r), Math.cos(a), Math.sin(a)]);
    }
    const profile = [];
    for (let i = 0; i <= soft; i++) { const a = (i / soft - 1) * Math.PI / 2; profile.push([r - low + low * Math.cos(a), low + low * Math.sin(a), Math.cos(a), Math.sin(a)]); }
    for (let i = 0; i <= soft; i++) { const a = i / soft * Math.PI / 2; profile.push([r - top + top * Math.cos(a), h - top + top * Math.sin(a), Math.cos(a), Math.sin(a)]); }
    const put = (x, y, z, a, b, c) => { position.push(x, y, z); normal.push(a, b, c); uv.push(x / w + .5, .5 - z / d); };
    for (const [out, y, flat, up] of profile) for (const [x, z, c, s] of ring) put(x + c * out, y, z + s * out, c * flat, up, s * flat);
    const n = ring.length, last = (profile.length - 1) * n;
    for (let j = 0; j < profile.length - 1; j++) for (let i = 0; i < n; i++) {
      const a = j * n + i, b = j * n + (i + 1) % n; index.push(a, a + n, b, b, a + n, b + n);
    }
    put(0, 0, 0, 0, -1, 0); put(0, h, 0, 0, 1, 0);
    const c = position.length / 3;
    for (let i = 0; i < n; i++) { const k = (i + 1) % n; index.push(c - 2, i, k, c - 1, last + k, last + i); }
    const g = new THREE.BufferGeometry(); g.setIndex(index);
    g.setAttribute('position', new THREE.Float32BufferAttribute(position, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    return g;
  }
  function part(name, lift, parent = mac) {
    const g = new THREE.Group(); g.name = name; g.userData.lift = lift; parent.add(g); parts[name] = g; return g;
  }
  function add(group, geometry, material, x = 0, y = 0, z = 0) {
    const m = new THREE.Mesh(geometry, material); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; group.add(m); return m;
  }
  function paint(w, h, draw) {
    const c = document.createElement('canvas'); c.width = w; c.height = h; draw(c.getContext('2d'), w, h);
    const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = renderer.capabilities.getMaxAnisotropy(); return t;
  }
  /** A picture lying flat, facing up. */
  function sheet(group, w, d, map, y, z, x = 0, material = new THREE.MeshStandardMaterial({ map, transparent: true, roughness: .6, metalness: 0 })) {
    const m = add(group, new THREE.PlaneGeometry(w, d), material, x, y, z); m.rotation.x = -Math.PI / 2; m.castShadow = false; return m;
  }

  /** A flat inset with a thin outline. Painted, because an edge this fine would break into dashes. */
  function inlay(group, w, d, r, y, z, fill, line) {
    sheet(group, w, d, paint(2048, Math.round(2048 * d / w), (c, a, b) => {
      const k = a / w; c.beginPath(); c.roundRect(5, 5, a - 10, b - 10, r * k); c.fillStyle = fill; c.fill(); c.lineWidth = 5; c.strokeStyle = line; c.stroke();
    }), y, z);
  }

  const silver = 0xd3d7de;
  // Bottom plate. Closed, it lies inside the case, so no seam shows.
  const bottom = part('bottom', -1.5);
  add(bottom, slab(W - .05, D - .05, .014, .12, .005), metal(silver), 0, .002);
  inlay(bottom, W - .2, D - .2, .08, .0166, 0, 'rgba(70,80,102,.22)', 'rgba(240,244,252,.45)');
  for (const x of [-1.3, 1.3]) for (const z of [-.88, .88]) add(bottom, new THREE.CylinderGeometry(.016, .016, .003, 24), metal(0x6d7480, .4), x, .0175, z);

  // Battery: four cells, two of them full
  const battery = part('battery', -.95), glow = new THREE.MeshStandardMaterial({ color: 0xffb938, emissive: 0xffa412, emissiveIntensity: .2, roughness: .42, metalness: 0 });
  add(battery, slab(2.76, 1.12, .006, .05, .002), metal(0x8d97aa, .5, .7), 0, .014, .4);
  [-1.02, -.34, .34, 1.02].forEach((x, i) => {
    add(battery, slab(.64, 1.03, .036, .045, .01), matt(0x1d2330, .42), x, .02, .4);
    add(battery, slab(.54, .93, .0025, .025, .001), i < 2 ? glow : matt(0x4a5672, .5), x, .0555, .4);
  });

  // Logic board
  const board = part('board', -.42);
  const traces = paint(2048, 480, (c, w, h) => {
    c.fillStyle = '#1d4a8a'; c.fillRect(0, 0, w, h); c.lineWidth = 2; c.strokeStyle = 'rgba(150,195,250,.5)';
    for (let i = 0; i < 90; i++) {
      const x = (i * 211) % w, y = 14 + (i * 67) % (h - 28), l = 70 + (i * 83) % 230, k = (i % 2 ? 1 : -1) * (14 + (i * 7) % 22);
      for (let n = 0; n < 3; n++) { c.beginPath(); c.moveTo(x, y + n * 7); c.lineTo(x + l, y + n * 7); c.lineTo(x + l + Math.abs(k), y + k + n * 7); c.lineTo(x + l + 150, y + k + n * 7); c.stroke(); }
      c.fillStyle = 'rgba(226,190,110,.85)'; c.beginPath(); c.arc(x, y, 3.2, 0, 7); c.fill();
    }
  });
  const bz = -.64;
  add(board, slab(2.7, .62, .01, .045, .003), matt(0x1d4a8a, .5), 0, .03, bz);
  sheet(board, 2.66, .58, traces, .0403, bz);
  const package_ = matt(0x12151c, .38);
  for (const [x, z, w, d] of [[-1.08, -.1, .26, .19], [-1.08, .13, .26, .17], [-.72, -.14, .16, .16], [.42, -.12, .25, .2], [.42, .14, .25, .2], [.76, .02, .17, .34]]) add(board, slab(w, d, .018, .01, .004), package_, x, .04, bz + z);
  const tiny = [metal(0xc9ccd2, .4), matt(0x9a7b4a, .5)];
  for (let i = 0; i < 44; i++) add(board, slab(.022, .012, .008, .002, .001), tiny[i % 2], -.62 + (i % 22) * .042 - (i > 21 ? .02 : 0), .04, bz + (i < 22 ? -.262 : .262));
  const chip = part('chip', -.42);
  add(chip, slab(.52, .4, .014, .02, .004), metal(0xb9bfca, .4), -.13, .04, bz);
  const die = new THREE.MeshStandardMaterial({ color: 0x1b202b, emissive: 0xff9a00, emissiveIntensity: 0, roughness: .25, metalness: .2 });
  add(chip, slab(.27, .27, .01, .012, .003), die, -.2, .054, bz);
  for (const z of [-.085, .085]) add(chip, slab(.11, .14, .01, .008, .003), package_, .04, .054, bz + z);
  const wifi = part('wifi', -.42), signal = new THREE.MeshStandardMaterial({ color: 0xd3d7de, emissive: 0xff9a00, emissiveIntensity: 0, roughness: .35, metalness: .7 });
  add(wifi, slab(.24, .24, .02, .016, .005), signal, 1.12, .04, bz);
  const waves = [];
  for (let i = 0; i < 3; i++) {
    const m = new THREE.MeshBasicMaterial({ color: 0xffc24d, transparent: true, opacity: 0, toneMapped: false, depthWrite: false });
    const arc = add(wifi, new THREE.TorusGeometry(.2 + i * .15, .016, 10, 64, Math.PI / 2), m, 1.12, .1, bz); arc.rotation.z = Math.PI / 4; arc.castShadow = false; arc.userData.free = true; waves.push(m);
    for (const e of [0, Math.PI / 2]) { const cap = new THREE.Mesh(new THREE.SphereGeometry(.016, 12, 8), m); cap.position.set(Math.cos(e) * (.2 + i * .15), Math.sin(e) * (.2 + i * .15), 0); arc.add(cap); }
  }

  // The case, one piece of aluminium with keyboard, trackpad and ports
  const deck = part('deck', .45);
  add(deck, slab(W, D, H, .115, .006, .012), metal(silver));
  const german = document.documentElement.lang === 'de';
  const rows = [
    [['esc', 1.5], ...Array.from({ length: 12 }, (_, i) => ['F' + (i + 1), 1]), ['', 1]],
    [...(german ? '^1234567890ß´' : '`1234567890-=').split('').map(k => [k, 1]), ['⌫', 1.5]],
    [['⇥', 1.5], ...(german ? 'QWERTZUIOPÜ+#' : 'QWERTYUIOP[]\\').split('').map(k => [k, 1])],
    [['⇪', 1.75], ...(german ? 'ASDFGHJKLÖÄ' : "ASDFGHJKL;'").split('').map(k => [k, 1]), ['⏎', 1.75]],
    [['⇧', german ? 1.25 : 2.25], ...(german ? '<YXCVBNM,.-' : 'ZXCVBNM,./').split('').map(k => [k, 1]), ['⇧', 2.25]],
    [['fn', 1], ['⌃', 1], ['⌥', 1], ['⌘', 1.25], ['', 5], ['⌘', 1.25], ['⌥', 1]],
  ];
  const px = .1888, pz = .178, left = -14.5 * px / 2, first = -.935, gap = .023, keys = [];
  rows.forEach((r, j) => { let x = left; for (const [name, u] of r) { keys.push([x + u * px / 2, first + (j + .5) * pz, u * px - gap, pz - gap, name]); x += u * px; } });
  const half = (pz - gap) / 2 - .003, ax = left + 11.5 * px, az = first + 5 * pz + gap / 2;
  for (const [i, low, name] of [[0, 1, '◂'], [1, 0, '▴'], [1, 1, '▾'], [2, 1, '▸']]) keys.push([ax + (i + .5) * px, az + half / 2 + low * (half + .006), px - gap, half, name]);
  const cap = matt(0x15181e, .55), well = matt(0x07080b, .9);
  for (const [x, z, w, d] of keys) {
    add(deck, slab(w + .009, d + .009, .0012, .02, .0004), well, x, H, z).castShadow = false;
    add(deck, slab(w, d, .0035, .017, .0012), cap, x, H + .0006, z).castShadow = false;
  }
  sheet(deck, 14.5 * px, 6 * pz, paint(2048, Math.round(2048 * 6 * pz / (14.5 * px)), (c, w) => {
    const s = w / (14.5 * px); c.fillStyle = 'rgba(255,255,255,.86)'; c.textAlign = 'center'; c.textBaseline = 'middle';
    for (const [x, z, , d, name] of keys) { c.font = `500 ${name.length > 1 ? 23 : d < .1 ? 24 : 40}px system-ui, sans-serif`; c.fillText(name, (x - left) * s, (z - first) * s); }
  }), H + .0045, first + 3 * pz);
  inlay(deck, 1.3, .79, .03, H + .0006, .578, 'rgba(110,122,146,.10)', 'rgba(62,72,94,.5)');
  const hole = (w, h, z, side) => {
    const s = new THREE.Shape(), r = h / 2, x = w / 2 - r; s.absarc(x, 0, r, -Math.PI / 2, Math.PI / 2); s.absarc(-x, 0, r, Math.PI / 2, Math.PI * 1.5);
    const m = add(deck, new THREE.ShapeGeometry(s, 12), matt(0x14171d, .8), side * (W / 2 + .0006), .044, z); m.rotation.y = side * Math.PI / 2; m.castShadow = false;
  };
  hole(.17, .03, -.83, -1); hole(.09, .03, -.62, -1); hole(.09, .03, -.45, -1); hole(.036, .036, -.8, 1);

  // Lid with display. Its origin is the hinge at the back edge.
  const hinge = new THREE.Group(); hinge.position.set(0, H, -D / 2 + .006); mac.add(hinge);
  const bar = add(deck, new THREE.CylinderGeometry(.02, .02, 2.6, 24), matt(0x14171d, .7), 0, H - .016, -D / 2 + .014); bar.rotation.z = Math.PI / 2;
  const display = part('display', 1.35, hinge), lid = part('lid', 2.05, hinge), mid = D / 2 - .006;
  add(lid, slab(W, D, LID - .006, .115, .011, .002), metal(silver), 0, .006, mid);
  add(display, slab(W - .012, D - .012, .01, .109, .002), matt(0x07080b, .4), 0, .003, mid);
  inlay(display, W - .07, D - .07, .08, .0136, mid, '#333d52', '#66738f');
  const picture = new THREE.MeshBasicMaterial({ color: 0xffffff, toneMapped: false });
  const screen = add(display, new THREE.PlaneGeometry(2.91, 1.8915), picture, 0, .0024, 1.125); screen.rotation.x = Math.PI / 2; screen.castShadow = screen.receiveShadow = false;

  const panel = new Image(), show = ready => {
    picture.map?.dispose(); picture.map = paint(2560, 1664, (c, w, h) => {
      // A morning in the hills. The corners stay black like the glass around them.
      c.fillStyle = '#07080b'; c.fillRect(0, 0, w, h); c.save(); c.beginPath(); c.roundRect(0, 0, w, h, [52, 52, 0, 0]); c.clip();
      const g = c.createLinearGradient(0, 0, 0, h * .78); g.addColorStop(0, '#1b3363'); g.addColorStop(.5, '#5b7fb8'); g.addColorStop(.82, '#f3c99a'); g.addColorStop(1, '#ffd98f'); c.fillStyle = g; c.fillRect(0, 0, w, h);
      [['#8c98bb', .6, .055, 1.1, .4], ['#5f73a3', .67, .06, 1.7, 2.1], ['#3a5186', .76, .05, 2.3, 4], ['#213864', .86, .045, 1.5, 5.4], ['#142548', .95, .03, 2.1, 1]].forEach(([color, y, a, f, p]) => {
        c.fillStyle = color; c.beginPath(); c.moveTo(0, h);
        for (let x = 0; x <= w; x += 16) { const t = x / w * Math.PI * 2; c.lineTo(x, h * (y - a * (Math.sin(t * f + p) * .6 + Math.sin(t * f * 2.3 + p * 1.7) * .28 + Math.sin(t * f * 5.1 + p) * .07))); }
        c.lineTo(w, h); c.fill();
      });
      c.fillStyle = 'rgba(255,255,255,.78)'; c.fillRect(0, 0, w, 62); c.fillStyle = '#07080b'; c.beginPath(); c.roundRect(w / 2 - 150, -30, 300, 88, 20); c.fill();
      c.fillStyle = '#10182a'; c.textBaseline = 'middle'; c.font = '700 32px system-ui, sans-serif'; c.fillText('Finder', 60, 32);
      c.font = '500 32px system-ui, sans-serif'; c.textAlign = 'right'; c.fillText(german ? '07:30' : '7:30', w - 50, 32); c.fillText(german ? '50 %' : '50%', w - 200, 32);
      const sx = w - 312, sy = 42; c.beginPath(); c.arc(sx, sy, 10, Math.PI, 0); c.fill(); c.lineWidth = 4; c.lineCap = 'round'; c.strokeStyle = '#10182a';
      for (let a = 0; a <= 180; a += 45) { const r = a * Math.PI / 180; c.beginPath(); c.moveTo(sx + 16 * Math.cos(r), sy - 16 * Math.sin(r)); c.lineTo(sx + 22 * Math.cos(r), sy - 22 * Math.sin(r)); c.stroke(); }
      c.beginPath(); c.moveTo(sx - 22, sy + 6); c.lineTo(sx + 22, sy + 6); c.stroke();
      if (!ready) return c.restore();
      const ih = 1390, iw = ih * panel.width / panel.height, x = w - iw - 70, y = 84;
      c.shadowColor = 'rgba(10,18,40,.45)'; c.shadowBlur = 70; c.shadowOffsetY = 26; c.beginPath(); c.roundRect(x, y, iw, ih, 44); c.fillStyle = '#ececec'; c.fill(); c.shadowColor = 'transparent';
      c.save(); c.clip(); c.drawImage(panel, x, y, iw, ih); c.restore();
      // The screenshot was taken with the lid closed. Here it is open.
      const k = iw / 700, vx = x + (german ? 175 : 240) * k; c.fillStyle = '#ececec'; c.fillRect(vx - 4, y + 388 * k, 160 * k, 40 * k);
      c.fillStyle = '#262626'; c.textAlign = 'left'; c.textBaseline = 'alphabetic'; c.font = `400 ${26 * k}px system-ui, sans-serif`; c.fillText(german ? 'offen' : 'open', vx, y + 417 * k);
      c.restore();
    });
    picture.needsUpdate = true;
  };
  show(false); panel.onload = () => { show(true); wake(); };
  panel.onerror = () => { panel.onerror = null; panel.src = canvas.dataset.panel + '.png'; };
  panel.src = canvas.dataset.panel + '.avif';

  // The sun always faces the viewer and is cut off at the height of the Mac, like in the app icon.
  const horizon = new THREE.Plane(new THREE.Vector3(0, 1, 0), 0), sun = new THREE.Group(); scene.add(sun);
  const gold = new THREE.MeshBasicMaterial({ color: 0xffc24d, clippingPlanes: [horizon], toneMapped: false });
  sun.add(new THREE.Mesh(new THREE.CircleGeometry(1.05, 64), gold));
  const rays = new THREE.Group(); sun.add(rays);
  for (let a = 15; a < 360; a += 30) {
    const ray = new THREE.Mesh(new THREE.CapsuleGeometry(.13, .5, 6, 12), gold), r = a * Math.PI / 180;
    ray.position.set(Math.cos(r) * 1.72, Math.sin(r) * 1.72, 0); ray.rotation.z = r - Math.PI / 2; rays.add(ray);
  }

  // A soft light behind the Mac: warm at dusk and dawn, cool at night
  const halo = new THREE.Mesh(new THREE.PlaneGeometry(11, 11), new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, toneMapped: false, dithering: true, map: paint(512, 512, c => {
    const g = c.createRadialGradient(256, 256, 0, 256, 256, 256);
    for (let i = 0; i <= 12; i++) g.addColorStop(i / 12, `rgba(255,255,255,${(Math.cos(i / 12 * Math.PI) + 1) / 2})`);
    c.fillStyle = g; c.fillRect(0, 0, 512, 512);
  }) }));
  const cool = new THREE.Color(0x4a72c4), warm = new THREE.Color(0xffb680); halo.renderOrder = -2; scene.add(halo);

  // Shadow on the ground: dark right under the edge, soft further out
  const shade = new THREE.Mesh(new THREE.PlaneGeometry(5, 5), new THREE.MeshBasicMaterial({ transparent: true, depthWrite: false, toneMapped: false, map: paint(1024, 1024, c => {
    const w = W / 5 * 1024, d = D / 5 * 1024;
    for (const [blur, alpha, grow, down] of [[150, .34, -10, 22], [54, .3, -6, 8], [14, .5, -8, 2]]) {
      c.shadowColor = `rgba(20,36,72,${alpha})`; c.shadowBlur = blur; c.shadowOffsetX = 3000; c.shadowOffsetY = down;
      c.beginPath(); c.roundRect(512 - w / 2 - grow / 2 - 3000, 512 - d / 2 - grow / 2, w + grow, d + grow, 40); c.fillStyle = '#000'; c.fill();
    }
  }) }));
  shade.rotation.x = -Math.PI / 2; shade.position.y = -.012; shade.renderOrder = -1; scene.add(shade);

  // Join the pieces of a part that share a material: a handful of draw calls instead of hundreds.
  // Each part gets its own copy of the material, so it can fade on its own.
  const special = [glow, die, signal, picture];
  for (const g of Object.values(parts)) {
    const groups = new Map();
    for (const m of g.children.filter(m => m.isMesh && !m.userData.free && !m.material.transparent && m.material !== picture)) {
      const id = m.material.uuid + m.castShadow; if (!groups.has(id)) groups.set(id, []); groups.get(id).push(m);
    }
    for (const pieces of groups.values()) {
      const data = { position: [], normal: [], uv: [] }, index = [];
      for (const m of pieces) {
        m.updateMatrix(); const q = m.geometry.clone().applyMatrix4(m.matrix), start = data.position.length / 3;
        for (const k in data) for (const x of q.attributes[k].array) data[k].push(x);
        for (const x of q.index.array) index.push(x + start);
        g.remove(m);
      }
      const q = new THREE.BufferGeometry(); q.setIndex(index);
      for (const k in data) q.setAttribute(k, new THREE.Float32BufferAttribute(data[k], k === 'uv' ? 2 : 3));
      const { material, castShadow } = pieces[0];
      add(g, q, special.includes(material) ? material : material.clone()).castShadow = castShadow;
    }
    // Drawn from the inside out, prints right after the part they lie on. The depth buffer does the rest.
    const order = { bottom: 0, battery: 1, board: 2, chip: 3, wifi: 3, deck: 4, display: 5, lid: 6 }[g.name];
    for (const m of g.children) if (m.isMesh) { m.userData.print = m.material.transparent; m.userData.casts = m.castShadow; m.renderOrder = order + m.userData.print * .5; m.material.transparent = true; }
  }

  const day = new THREE.Color(0xcfe3f7), dusk = new THREE.Color(0x7186c8), dark = new THREE.Color(0x17294d), sky = new THREE.Color();
  let width, height, target = 0, now = -1, last = 0, frame = 0, visible = true, narrow = false, ratio = 0, pose = '';

  function measure() {
    const w = stage.clientWidth, h = stage.clientHeight, dense = Math.max(1, Math.min(devicePixelRatio, 2, Math.sqrt(7e6 / (w * h))));
    if (w === width && h === height && dense === ratio) return;
    width = w; height = h; ratio = dense; narrow = width < 832;
    renderer.setPixelRatio(ratio); renderer.setSize(width, height, false);
    camera.aspect = width / height; read(); now = -1;
    cancelAnimationFrame(frame); draw(performance.now()); // Resizing clears the picture, so draw at once.
  }
  function read() {
    const middle = innerHeight / 2; target = 0;
    chapters.forEach((c, i) => {
      const r = c.getBoundingClientRect(), d = (r.top + r.height / 2 - middle) / r.height;
      if (d < .5) target = clamp(i - d, 0, KEYS.length - 1);
      // The first text is there from the start, the last one leaves with the scene.
      const seen = (i === 0 && d > 0) || (i === chapters.length - 1 && d < 0) ? 1 : 1 - clamp((Math.abs(d) - (narrow ? i ? .22 : .06 : .28)) / .14);
      c.firstElementChild.style.opacity = seen;
    });
  }
  const at = new THREE.Vector3(), up = new THREE.Vector3(), dir = new THREE.Vector3();

  function draw(time) {
    frame = 0;
    const step = Math.min((time - last) / 1000, .05); last = time;
    if (now < 0 || calm.matches) now = calm.matches ? Math.round(target) : target; else now += (target - now) * (1 - Math.exp(-step * 7));
    if (Math.abs(target - now) < .0005) now = target;
    const i = Math.min(Math.floor(now), KEYS.length - 2), t = smooth(clamp((now - i - .15) / .7)), a = KEYS[i], b = KEYS[i + 1];
    const v = k => mix(a[k] ?? 0, b[k] ?? 0, t), apart = v('apart'), night = v('night'), open = v('lid');

    hinge.rotation.x = -open * 1.92;
    for (const [name, g] of Object.entries(parts)) {
      // The layers leave one after the other, from the outside in.
      const order = { lid: 0, bottom: 0, display: .12, battery: .12, deck: .24 }[name] ?? .3;
      g.position.y = g.userData.lift * smooth(clamp((apart - order) / .7)) * (1 - open);
      const lit = k => !k || (k === 'battery' ? name === k : ['board', 'chip', 'wifi'].includes(name)) ? 1 : 0;
      const see = mix(lit(a.focus), lit(b.focus), t);
      for (const m of g.children) {
        if (!m.isMesh || m.userData.free) continue;
        m.visible = see > .004; m.material.opacity = see; m.material.depthWrite = see > .5 && !m.userData.print; m.castShadow = m.userData.casts && see > .5;
      }
    }
    const on = k => mix(a.focus === k, b.focus === k, t);
    glow.emissiveIntensity = .2; die.emissiveIntensity = (.5 * apart + on('chip') * .8) * (1 - on('wifi')); signal.color.setHex(0xd3d7de).lerp(gold.color, on('wifi')); signal.metalness = .7 * (1 - on('wifi')); signal.emissiveIntensity = on('wifi') * .25;
    waves.forEach((m, n) => { m.opacity = clamp(on('wifi') * 3.4 - n * .9) * .95; m.visible = m.opacity > 0; });
    picture.color.setScalar(mix(.04, 1, open));

    // Camera. On a wide window the Mac stands right of the text, on a phone above it.
    const focused = (a.focus ? 1 - t : 0) + (b.focus ? t : 0), named = apart * (1 - focused);
    const tight = clamp((1360 - width) / 1360); // room for the names in a small window
    const az = v('az') * Math.PI / 180, el = v('el') * Math.PI / 180, dist = v('dist') * Math.max(1, narrow ? (.78 / camera.aspect + .1) * (1 + open * .44 + named * .2 + focused * .2) : 1.5 / camera.aspect) * (narrow ? 1 : 1 + named * tight * .5);
    at.set(v('x'), v('y'), v('z')); dir.set(Math.sin(az) * Math.cos(el), Math.sin(el), Math.cos(az) * Math.cos(el));
    camera.position.copy(at).addScaledVector(dir, dist); camera.lookAt(at);
    camera.setViewOffset(width, height, narrow ? width * .17 * named : -width * (.225 - named * tight * .22), narrow ? height * (.2 + open * .02 + focused * .05) : 0, width, height); camera.updateMatrixWorld();

    up.set(0, 1, 0).applyQuaternion(camera.quaternion);
    const between = 4 * night * (1 - night);
    halo.quaternion.copy(camera.quaternion); halo.position.copy(at).addScaledVector(dir, -4); halo.material.color.lerpColors(cool, warm, between); halo.material.opacity = Math.max(night * .5, between * .75);
    horizon.setFromNormalAndCoplanarPoint(up, at.set(0, .1, 0));
    sun.quaternion.copy(camera.quaternion);
    const high = b.sun < a.sun ? mix(a.sun, b.sun, smooth(clamp(t * 2.2))) : v('sun'), scale = mix(1.22, 1, clamp(high));
    sun.position.set(0, .1, 0).addScaledVector(dir, -2.6).addScaledVector(up, (high - 1) * 1.9 + .06); sun.scale.setScalar(scale); sun.visible = high > -.2;
    rays.rotation.z = Math.round(high) === 1 && t === 1 ? 0 : (1 - high) * .5;
    for (const ray of rays.children) {
      const angle = ray.rotation.z + rays.rotation.z + Math.PI / 2, low = (high - 1) * 1.9 + .06 + scale * (Math.sin(angle) * 1.72 - Math.abs(Math.sin(angle)) * .25 - .13);
      ray.scale.setScalar(Math.max(.001, smooth(clamp(low / .2))));
    }
    rim.intensity = (1 - night) * .25 + apart * .5; key.shadow.intensity = 1 - apart;
    if (apart < 1 && pose !== (pose = `${open} ${apart}`)) key.shadow.needsUpdate = true; key.intensity = mix(1.5, 1.05, night); scene.environmentIntensity = mix(1, .6, night) + apart * .15;
    shade.material.opacity = clamp(1 - apart * 5) * mix(.9, .95, night); shade.material.color.setScalar(mix(1, .2, night)); shade.visible = apart < .2;

    if (night < .5) sky.lerpColors(day, dusk, night * 2); else sky.lerpColors(dusk, dark, night * 2 - 1); story.style.backgroundColor = stage.style.backgroundColor = '#' + sky.getHexString();
    story.classList.toggle('night', night > .5);

    // Names of the parts, attached to the right edge of each layer
    const show = clamp((apart - .8) * 5) * (1 - clamp(focused * 3));
    const spots = labels.map(l => {
      const [x, y, z] = l.dataset.at.split(',').map(Number);
      at.set(x, y, z); parts[l.dataset.part].localToWorld(at); at.project(camera); return [(at.x + 1) / 2 * width, (1 - at.y) / 2 * height];
    });
    const edge = Math.min(Math.max(...spots.map(p => p[0])) + (narrow ? 22 : 44), width - 16 - Math.max(...labels.map(l => l.offsetWidth)));
    labels.forEach((l, n) => {
      const [x, y] = spots[n]; l.style.transform = `translate(${edge}px, ${y}px)`; l.style.setProperty('--line', `${Math.max(0, edge - x - 10)}px`);
      l.style.opacity = show; l.style.visibility = show < .02 ? 'hidden' : 'visible';
    });
    renderer.render(scene, camera); canvas.classList.add('ready');
    if (now !== target && !calm.matches) wake();
  }
  function wake() { if (!frame && visible) frame = requestAnimationFrame(draw); }

  addEventListener('scroll', () => { read(); wake(); }, { passive: true });
  new ResizeObserver(measure).observe(stage);
  new IntersectionObserver(([e]) => { visible = e.isIntersecting; if (visible) wake(); }).observe(story);
  measure();
}
