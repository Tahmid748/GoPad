'use strict';
(() => {
const T = THREE, $ = id => document.getElementById(id), app = $('app'), cv = $('view');
const esc = s => String(s).replace(/[&<>"']/g, c => '&#' + c.charCodeAt(0) + ';');
const ic = n => `<i class="ti ti-${n}" aria-hidden="true"></i>`;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const round = v => Math.round(v * 100) / 100;

/* ---------- Things you can add ---------- */
const mat = (c, e) => new T.MeshPhongMaterial({ color: c, flatShading: true, shininess: 0, emissive: e || 0 });
const part = (g, c, x = 0, y = 0, z = 0, e) => { const m = new T.Mesh(g, mat(c, e)); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; return m; };
const box = (w, h, d) => new T.BoxGeometry(w, h, d), cyl = (a, b, h, n = 12) => new T.CylinderGeometry(a, b, h, n), ico = (r, d = 0) => new T.IcosahedronGeometry(r, d);
const TYPES = {
  cube: { n: 'Cube', cat: 'Shapes', i: 'cube', c: '#e59a5c', solid: 1, mk: c => [part(box(1, 1, 1), c, 0, .5)] },
  ball: { n: 'Ball', cat: 'Shapes', i: 'sphere', c: '#e8604c', solid: 1, mk: c => [part(ico(.5, 2), c, 0, .5)] },
  cylinder: { n: 'Cylinder', cat: 'Shapes', i: 'cylinder', c: '#8f86d8', solid: 1, mk: c => [part(cyl(.5, .5, 1, 18), c, 0, .5)] },
  cone: { n: 'Cone', cat: 'Shapes', i: 'cone', c: '#d8647f', solid: 1, mk: c => [part(cyl(0, .5, 1, 14), c, 0, .5)] },
  grass: { n: 'Grass block', cat: 'Level', i: 'square-rounded', c: '#74b84a', solid: 1, mk: c => [part(box(1, .7, 1), '#9a6b45', 0, .35), part(box(1.02, .3, 1.02), c, 0, .85)] },
  stone: { n: 'Stone block', cat: 'Level', i: 'wall', c: '#a9a49c', solid: 1, mk: c => [part(box(1, 1, 1), c, 0, .5)] },
  crate: { n: 'Crate', cat: 'Level', i: 'package', c: '#c98d4e', solid: 1, mk: c => [part(box(.92, .92, .92), c, 0, .5), ...[[-1, -1], [1, -1], [-1, 1], [1, 1]].flatMap(([a, b]) => [part(box(.14, 1, .14), '#8a5a2c', a * .43, .5, b * .43), part(box(1, .14, .14), '#8a5a2c', 0, .5 + a * .43, b * .43), part(box(.14, .14, 1), '#8a5a2c', a * .43, .5 + b * .43)])] },
  tower: { n: 'Tower', cat: 'Level', i: 'building-castle', c: '#c4574a', solid: 1, mk: c => [part(cyl(.9, 1, 3.6, 10), '#a9a49c', 0, 1.8), part(cyl(1.1, 1.1, .3, 10), '#8f8a83', 0, 3.6), part(cyl(0, 1.2, 1.5, 10), c, 0, 4.5)] },
  tree: { n: 'Tree', cat: 'Nature', i: 'tree', c: '#4f9c4b', mk: c => [part(cyl(.12, .18, .9, 7), '#8a5a35', 0, .45), part(ico(.75), c, 0, 1.45), part(ico(.5), c, .38, 1.95, .1)] },
  pine: { n: 'Pine', cat: 'Nature', i: 'christmas-tree', c: '#3d8062', mk: c => [part(cyl(.12, .16, .5, 7), '#8a5a35', 0, .25), part(cyl(0, .8, 1.1, 8), c, 0, .95), part(cyl(0, .6, .9, 8), c, 0, 1.6), part(cyl(0, .4, .7, 8), c, 0, 2.15)] },
  rock: { n: 'Rock', cat: 'Nature', i: 'mountain', c: '#9b9690', solid: 1, mk: c => [part(new T.DodecahedronGeometry(.5), c, 0, .36), part(new T.DodecahedronGeometry(.28), c, .5, .18, .2)] },
  cloud: { n: 'Cloud', cat: 'Nature', i: 'cloud', c: '#ffffff', b: 'float', mk: c => [part(ico(.6, 1), c, 0, .6), part(ico(.45, 1), c, .65, .5), part(ico(.42, 1), c, -.62, .48)] },
  player: { n: 'Player', cat: 'Characters', i: 'user', c: '#ef5b45', b: 'player', mk: c => [part(cyl(.3, .36, .62, 10), c, 0, .55), part(ico(.34, 1), '#f6cfa6', 0, 1.15), part(cyl(.36, .36, .12, 10), c, 0, 1.36), part(box(.16, .28, .2), '#3c3a4a', -.15, .14), part(box(.16, .28, .2), '#3c3a4a', .15, .14), part(box(.07, .1, .04), '#2a2833', -.12, 1.16, .32), part(box(.07, .1, .04), '#2a2833', .12, 1.16, .32)] },
  slime: { n: 'Slime', cat: 'Characters', i: 'ghost', c: '#a56bd6', b: 'patrol', mk: c => { const m = part(ico(.5, 1), c, 0, .34); m.scale.y = .72; return [m, part(box(.1, .14, .05), '#241a2e', -.15, .42, .45), part(box(.1, .14, .05), '#241a2e', .15, .42, .45)]; } },
  coin: { n: 'Coin', cat: 'Pickups', i: 'coin', c: '#ffc93c', b: 'collect', mk: c => { const m = part(cyl(.34, .34, .1, 16), c, 0, .5, 0, 0x4a3300); m.rotation.x = Math.PI / 2; return [m]; } },
  flag: { n: 'Goal flag', cat: 'Pickups', i: 'flag', c: '#ef5b45', b: 'goal', mk: c => [part(cyl(.05, .05, 2, 7), '#f1ede6', 0, 1), part(box(.85, .5, .05), c, .45, 1.7), part(cyl(.25, .3, .14, 9), '#8f8a83', 0, .07)] },
  lamp: { n: 'Lamp', cat: 'Lights and cameras', i: 'lamp', c: '#ffd98a', mk: c => { const l = new T.PointLight(c, .7, 6); l.position.y = 1.5; return [part(cyl(.05, .08, 1.3, 7), '#4b4650', 0, .65), part(ico(.2, 1), c, 0, 1.45, 0, c), l]; } },
  sun: { n: 'Sun', cat: 'Lights and cameras', i: 'sun', c: '#fff1d6', ed: 1, mk: c => [part(ico(.4, 1), c, 0, .5, 0, '#ffcf55')] },
  camera: { n: 'Camera', cat: 'Lights and cameras', i: 'video', c: '#4b4d57', ed: 1, mk: c => [part(box(.45, .4, .7), c, 0, .5), part(cyl(.26, .16, .3, 10), '#22232a', 0, .5, -.48).rotateX(Math.PI / 2), part(cyl(.17, .17, .1, 12), '#22232a', 0, .8, .15).rotateZ(Math.PI / 2)] }
};
const BEH = {
  none: ['ban', 'None', 'Stays still'], player: ['device-gamepad-2', 'Player movement', 'You control it: move and jump'],
  spin: ['rotate-360', 'Spin', 'Turns around slowly'], float: ['arrows-vertical', 'Float', 'Bobs up and down'],
  patrol: ['arrows-horizontal', 'Patrol', 'Moves side to side'], collect: ['coin', 'Collectible', 'Disappears and adds a coin'],
  goal: ['trophy', 'Goal', 'Reaching it wins the game']
};
const SWATCH = ['#ef5b45', '#e59a5c', '#ffc93c', '#74b84a', '#3d8062', '#4fa8d8', '#8f86d8', '#d8647f', '#f4f1ec', '#55535c'];
const SCRIPTS = {
  player: `extends CharacterBody3D

@export var speed = 5.0
@export var jump_power = 9.0

func _physics_process(delta):
	# Fall when there is no floor
	if not is_on_floor():
		velocity.y -= 22.0 * delta

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_power

	var move = Input.get_vector("left", "right", "forward", "back")
	velocity.x = move.x * speed
	velocity.z = move.y * speed
	move_and_slide()
`,
  spin: `extends Node3D

@export var speed = 1.5

func _process(delta):
	rotate_y(speed * delta)
`,
  float: `extends Node3D

@export var speed = 1.5
var time = 0.0

func _process(delta):
	time += delta
	position.y += sin(time * speed) * 0.01
`,
  patrol: `extends Node3D

@export var speed = 1.0
@export var distance = 1.5
var time = 0.0
@onready var start = position

func _process(delta):
	time += delta
	position.x = start.x + sin(time * speed) * distance
`,
  collect: `extends Area3D

signal collected

func _on_body_entered(body):
	if body.name == "Player":
		collected.emit()
		queue_free()
`,
  goal: `extends Area3D

func _on_body_entered(body):
	if body.name == "Player":
		get_tree().call_group("ui", "show_win")
`,
  none: `extends Node3D

func _ready():
	print("Hello from GoPad")
`
};

/* ---------- Sample games ---------- */
let uid = 1;
const O = (t, x, y, z, more) => ({ id: uid++, t, name: TYPES[t].n, x, y, z, r: 0, sx: 1, sy: 1, sz: 1, c: TYPES[t].c, b: TYPES[t].b || 'none', ...more });
const S = (x, y, z) => ({ sx: x, sy: y, sz: z });
const STARTERS = {
  platformer: { n: 'Platformer', d: 'Run, jump and collect coins', sky: '#8fd0ea', sea: '#3f9fc4', cam: [4, .2, 0, 24, .5, .5], make: () => [
    O('player', -4, 0, 1, { r: 90 }), O('grass', 0, -1, 0, { ...S(12, 1, 9), name: 'Island', lock: 1 }),
    O('tree', -4.5, 0, -2.5), O('tree', -2, 0, -3.5, S(1.3, 1.3, 1.3)), O('pine', 1, 0, -3), O('pine', -5, 0, 3.5, S(.8, .8, .8)), O('rock', 3.5, 0, -2.5, S(1.4, 1.4, 1.4)),
    O('crate', 2.5, 0, 1.5), O('crate', 3.5, 0, 1.5), O('crate', 3, 1, 1.5, { r: 15 }), O('slime', 1.5, 0, 3.4),
    O('coin', -1, 0, 1), O('coin', .5, 0, 1), O('coin', 3, 2, 1.5),
    O('grass', 8, 0, 0, { ...S(2.5, .6, 2.5), name: 'Step 1' }), O('coin', 8, .6, 0),
    O('grass', 11.5, 1, -1, { ...S(2.5, .6, 2.5), name: 'Step 2' }), O('coin', 11.5, 1.6, -1),
    O('stone', 16, 1.5, -1, { ...S(2.5, .5, 2.5), name: 'Moving platform', b: 'patrol' }),
    O('grass', 21, 2, -1, { ...S(4.5, .8, 4.5), name: 'Last island' }), O('flag', 21.5, 2.8, -1), O('pine', 20, 2.8, -2.6),
    O('cloud', 2, 5, -14, S(2, 2, 2)), O('cloud', 17, 4, -13, S(1.6, 1.6, 1.6)), O('sun', -6, 9, 6), O('camera', -8, 3.5, 5, { r: -60, view: 'third' })] },
  first: { n: 'First-person', d: 'Explore a castle through your own eyes', sky: '#f2c9a5', sea: '#7c8f5c', cam: [0, .5, 0, 24, .7, .7], make: () => [
    O('player', 0, 0, 5.5, { r: 180 }), O('stone', 0, -1, 0, { ...S(16, 1, 16), c: '#c9b99b', name: 'Courtyard', lock: 1 }),
    O('stone', 0, 0, -7.5, { ...S(14, 2.6, 1), name: 'Back wall', lock: 1 }), O('stone', -7.5, 0, 0, { ...S(1, 2.6, 14), name: 'Left wall', lock: 1 }), O('stone', 7.5, 0, 0, { ...S(1, 2.6, 14), name: 'Right wall', lock: 1 }),
    O('stone', -4.7, 0, 7.5, { ...S(5, 2.6, 1), name: 'Gate left' }), O('stone', 4.7, 0, 7.5, { ...S(5, 2.6, 1), name: 'Gate right' }),
    O('tower', -7.5, 0, -7.5), O('tower', 7.5, 0, -7.5), O('tower', -7.5, 0, 7.5), O('tower', 7.5, 0, 7.5),
    O('stone', 0, 0, -4.5, { ...S(4, .5, 3), name: 'Stage' }), O('flag', 0, .5, -4.8), O('lamp', -2.5, 0, -2.5), O('lamp', 2.5, 0, -2.5),
    O('crate', -5, 0, 2), O('crate', -5, 0, 3), O('crate', -5, 1, 2.5), O('coin', -5, 2, 2.5), O('coin', 4.5, 0, 0), O('coin', 4.5, 0, 3), O('slime', 3, 0, 1.5),
    O('sun', 8, 10, 7, { c: '#ffe2b8' }), O('camera', 3, 3, 10, { view: 'first' })] },
  blank: { n: 'Blank', d: 'An empty floor to build on', sky: '#cfd6da', sea: null, cam: [0, .5, 0, 14, .6, .5], make: () => [
    O('stone', 0, -1, 0, { ...S(14, 1, 14), c: '#e4e0d8', name: 'Floor', lock: 1 }), O('sun', -5, 9, 5), O('camera', -5, 3, 6, { view: 'third' })] }
};
const mkProject = (kind, name) => ({ id: uid++, kind, name, objs: STARTERS[kind].make(), cam: [...STARTERS[kind].cam], scripts: {} });

/* ---------- State ---------- */
const KEY = 'gopad-proto-1';
let st;
try { st = JSON.parse(localStorage.getItem(KEY)); } catch (e) {}
if (!st || !Array.isArray(st.list)) st = { list: [mkProject('platformer', 'Island run'), mkProject('first', 'Castle walk')], light: false, lefty: false, snap: true, size: '' };
else uid = st.uid || 9999;
let P = null, sel = null, mode = 'Scene', tool = 'Move', tab = 'Objects', all = false, undo = [], redo = [], play = null, hinted = false;
const obj = id => P && P.objs.find(o => o.id === id), cur = () => obj(sel);
let saveT;
function save() {
  $('saved').textContent = 'Saving';
  clearTimeout(saveT);
  saveT = setTimeout(() => { st.uid = uid; let ok = true; try { localStorage.setItem(KEY, JSON.stringify(st)); } catch (e) { ok = false; } $('saved').textContent = ok ? 'Saved' : 'Not saved'; }, 250);
}
const snapS = () => JSON.stringify(P.objs);
function commit(before) { if (before === snapS()) return; undo.push(before); if (undo.length > 100) undo.shift(); redo = []; save(); }
function change(fn) { const b = snapS(); fn(); commit(b); sync(); panels(); }
function step(from, to, word) {
  if (mode !== 'Scene') return;
  if (!from.length) return toast('Nothing to ' + word.toLowerCase());
  to.push(snapS()); P.objs = JSON.parse(from.pop()); if (!cur()) sel = null; save(); sync(); panels(); toast(word === 'Undo' ? 'Undone' : 'Redone');
}
const doUndo = () => step(undo, redo, 'Undo'), doRedo = () => step(redo, undo, 'Redo');
let toastT;
function toast(t, ms = 1600) { $('toast').textContent = t; $('toast').hidden = false; clearTimeout(toastT); toastT = setTimeout(() => $('toast').hidden = true, ms); }

/* ---------- 3D ---------- */
let R;
try { R = new T.WebGLRenderer({ canvas: cv, antialias: true }); } catch (e) { $('loadmsg').textContent = 'This browser cannot show 3D. Turn on graphics acceleration and reload.'; return; }
R.shadowMap.enabled = true; R.shadowMap.type = T.PCFSoftShadowMap; R.setPixelRatio(Math.min(devicePixelRatio || 1, 2));
const cam = new T.PerspectiveCamera(42, 1, .1, 400);
function world(kind) {
  const s = new T.Scene(), d = STARTERS[kind];
  s.background = new T.Color(d.sky); s.fog = new T.Fog(d.sky, 45, 130);
  s.add(new T.HemisphereLight('#ffffff', '#b9a793', .62));
  const sun = new T.DirectionalLight('#fff1d6', .72); sun.castShadow = true; sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -26, right: 26, top: 26, bottom: -26, near: .5, far: 90 }); sun.shadow.bias = -.0006; sun.shadow.normalBias = .03;
  s.add(sun, sun.target); s.userData.sun = sun;
  if (d.sea) { const m = new T.Mesh(new T.PlaneGeometry(400, 400), new T.MeshBasicMaterial({ color: d.sea })); m.rotation.x = -Math.PI / 2; m.position.y = -1.4; s.add(m); }
  return s;
}
function build(o) { const g = new T.Group(); g.add(...TYPES[o.t].mk(o.c)); g.userData.id = o.id; g.traverse(m => m.userData.id = o.id); return g; }
function pose(g, o) { g.position.set(o.x, o.y, o.z); g.rotation.y = o.r * Math.PI / 180; g.scale.set(o.sx, o.sy, o.sz); g.visible = !o.hide; g.traverse(m => { if (m.isMesh && !m.userData.line) m.castShadow = !(o.adv && o.adv.shadow === false) && !TYPES[o.t].ed; }); }
function aimSun(s, objs) { const o = objs.find(o => o.t === 'sun' && !o.hide), l = s.userData.sun; l.intensity = o ? .72 : .12; if (o) { l.color.set(o.c); l.position.set(o.x, Math.max(o.y, 1), o.z).normalize().multiplyScalar(40); l.target.position.set(6, 0, 0); l.position.x += 6; } }
let scene = null, groups = new Map(), grid, dirty = true;
const accent = () => getComputedStyle(app).getPropertyValue('--a').trim();
function dispose(g) { g.traverse(m => { if (m.geometry) m.geometry.dispose(); if (m.material) m.material.dispose(); }); }
function sync() {
  const seen = new Set();
  for (const o of P.objs) {
    seen.add(o.id); const sig = o.t + o.c; let g = groups.get(o.id);
    if (!g || g.userData.sig !== sig) { if (g) { scene.remove(g); dispose(g); } g = build(o); g.userData.sig = sig; scene.add(g); groups.set(o.id, g); }
    pose(g, o);
    const want = o.id === sel && mode === 'Scene', has = g.userData.out;
    if (!want && has) { has.forEach(m => { m.parent.remove(m); m.material.dispose(); }); g.userData.out = null; }
    if (want && !has) {
      const list = [], src = o.t === 'crate' ? [part(box(1, 1, 1), 0, 0, .5)] : g.children.filter(m => m.isMesh); src.forEach(m => {
        const e = new T.Mesh(m.geometry, new T.MeshBasicMaterial({ color: accent(), side: T.BackSide, fog: false }));
        e.position.copy(m.position); e.rotation.copy(m.rotation); m.geometry.computeBoundingBox();
        const d = m.geometry.boundingBox.getSize(new T.Vector3()), f = (a, k) => 1 + .09 / Math.max(.09, a * k);
        e.scale.set(m.scale.x * f(d.x, o.sx), m.scale.y * f(d.y, o.sy), m.scale.z * f(d.z, o.sz)); e.userData.line = true; e.raycast = () => {}; g.add(e); list.push(e);
      }); g.userData.out = list;
    }
  }
  for (const [id, g] of groups) if (!seen.has(id)) { scene.remove(g); dispose(g); groups.delete(id); }
  aimSun(scene, P.objs); dirty = true;
}
function place(c, a) { const [x, y, z, d, yaw, p] = a; c.position.set(x + d * Math.sin(yaw) * Math.cos(p), y + d * Math.sin(p), z + d * Math.cos(yaw) * Math.cos(p)); c.lookAt(x, y, z); }
function resize() {
  const w = app.clientWidth, h = app.clientHeight; if (!w || !h) return;
  const ph = w < 640; if (ph !== app.classList.contains('phone')) { app.classList.toggle('phone', ph); show.L = !ph; show.R = !ph; if (P) panels(); }
  R.setSize(w, h, false); cam.aspect = w / h; cam.fov = w < h ? 58 : 42; cam.updateProjectionMatrix(); dirty = true;
}
let last = 0;
function loop(t) {
  requestAnimationFrame(loop); const dt = Math.min((t - last) / 1000, .033); last = t;
  if (!P || !scene) return;
  if (play) { tick(dt); dirty = true; } else place(cam, P.cam);
  if (dirty) { dirty = false; R.render(scene, cam); }
}

/* ---------- Pictures ---------- */
const TR = new T.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true }), pics = {};
TR.shadowMap.enabled = true;
function pic(t) {
  if (pics[t]) return pics[t];
  const s = new T.Scene(); s.add(new T.HemisphereLight('#fff', '#b9a793', .7)); const l = new T.DirectionalLight('#fff', .65); l.position.set(-3, 6, 5); s.add(l);
  const g = build(O(t, 0, 0, 0)); uid--; s.add(g);
  const b = new T.Box3().setFromObject(g), c = b.getCenter(new T.Vector3()), r = b.getSize(new T.Vector3()).length();
  const k = new T.PerspectiveCamera(30, 4 / 3, .1, 50); place(k, [c.x, c.y, c.z, r * 2.1, .6, .4]);
  TR.setSize(240, 180); TR.render(s, k); dispose(g); return pics[t] = TR.domElement.toDataURL();
}
function cover(p) {
  const s = world(p.kind); p.objs.filter(o => !TYPES[o.t].ed).forEach(o => { const g = build(o); pose(g, o); s.add(g); }); aimSun(s, p.objs);
  const k = new T.PerspectiveCamera(34, 1.5, .1, 400), c = STARTERS[p.kind].cam; place(k, p.kind === 'platformer' ? [3.5, .6, 0, 21, .5, .36] : [c[0], c[1], c[2], c[3], c[4], .5]);
  TR.setSize(660, 440); TR.render(s, k); const u = TR.domElement.toDataURL('image/jpeg', .86); dispose(s); return u;
}

/* ---------- Panels ---------- */
const show = { L: true, R: true }, phone = () => app.classList.contains('phone');
const PARTS = window.GoPadParts, part_ = id => PARTS.find(p => p.id === id && p.mount);
const MODES = [['Scene', 'cube'], ...PARTS.filter(p => p.tab && p.mount).map(p => [p.id, p.icon]), ['Script', 'code'], ['Play', 'player-play']];
const API = { selected: () => { const o = cur(); return o && !TYPES[o.t].ed ? o.t : null; }, object: () => cur(), project: () => P, change, picture: t => pic(t), icon: ic, escape: esc, toast, go: m => setMode(m) };
$('modes').innerHTML = MODES.map(([n, i]) => `<button data-mode="${n}">${ic(i)}${n}</button>`).join('');
function panels() {
  if (!P) return;
  const sc = mode === 'Scene', o = cur(), pl = mode === 'Play';
  $('title').textContent = P.name;
  $('top').hidden = $('bottom').hidden = pl; $('hud').hidden = !pl;
  $('script').hidden = mode !== 'Script'; $('part').hidden = !part_(mode);
  ['undo', 'redo', 'tl', 'tr'].forEach(i => $(i).hidden = !sc);
  $('undo').style.color = undo.length ? '' : 'var(--sub)'; $('redo').style.color = redo.length ? '' : 'var(--sub)';
  $('left').hidden = !sc || !show.L; $('right').hidden = !sc || !show.R || !o;
  $('tl').setAttribute('aria-pressed', show.L); $('tr').setAttribute('aria-pressed', show.R);
  document.querySelectorAll('#modes button').forEach(b => { b.classList.toggle('on', b.dataset.mode === mode); b.setAttribute('aria-pressed', b.dataset.mode === mode); });
  const tb = $('tools'); tb.hidden = !sc || !o || (phone() && (show.L || show.R));
  if (o) tb.innerHTML = o.lock ? `<button data-do="lock">${ic('lock-open')}Unlock to edit</button>`
    : [['Move', 'arrows-move'], ['Lift', 'arrows-vertical'], ['Turn', 'rotate'], ['Size', 'resize']].map(([n, i]) => `<button data-tool="${n}" class="${n === tool ? 'on' : ''}" aria-pressed="${n === tool}">${ic(i)}${n}</button>`).join('') + `<hr><button data-do="dup">${ic('copy')}Copy</button><button data-do="del">${ic('trash')}Delete</button>`;
  drawLeft(); drawRight();
}
function drawLeft() {
  const el = $('left'), y = el.querySelector('.scroll'), top = y ? y.scrollTop : 0;
  el.innerHTML = `<div class="seg">${['Objects', 'Files'].map(n => `<button data-tab="${n}" class="${tab === n ? 'on' : ''}">${n}</button>`).join('')}</div><div class="scroll">` +
    (tab === 'Objects' ? P.objs.map(o => `<div class="row ${o.id === sel ? 'on' : ''}"><button data-sel="${o.id}">${ic(TYPES[o.t].i)}${esc(o.name)}</button>${o.lock ? `<button data-unlock="${o.id}" aria-label="Unlock ${esc(o.name)}">${ic('lock')}</button>` : `<button data-eye="${o.id}" aria-label="${o.hide ? 'Show' : 'Hide'} ${esc(o.name)}">${ic(o.hide ? 'eye-off' : 'eye')}</button>`}</div>`).join('')
      : `<div class="tiles">${['tree', 'pine', 'rock', 'crate', 'tower', 'slime', 'coin', 'flag'].map(tile).join('')}</div>`) +
    `</div>` + (tab === 'Objects' ? `<button class="main wide" data-do="add">${ic('plus')}Add</button>` : `<button class="fill wide" data-do="import">${ic('download')}Import</button>`);
  el.querySelector('.scroll').scrollTop = top;
}
const tile = t => `<button class="tile" data-add="${t}"><img src="${pic(t)}" alt="">${TYPES[t].n}</button>`;
const NUM = { x: [.1, 1], y: [.1, 1], z: [.1, 1], r: [1, 0], sx: [.05, 2], sy: [.05, 2], sz: [.05, 2], mass: [.1, 1], friction: [.01, 2], bounce: [.01, 2] };
const num = (k, l, v) => `<label class="num" data-num="${k}"><span>${l}</span><input id="n-${k}" inputmode="decimal" value="${round(v)}" readonly aria-label="${l}"></label>`;
const ADV = { mass: 1, friction: 1, bounce: 0, shadow: true, collide: true };
const adv = (o, k) => o.adv && k in o.adv ? o.adv[k] : ADV[k];
const getN = (o, k) => k in ADV ? adv(o, k) : o[k];
const setN = (o, k, v) => { if (k in ADV) (o.adv = o.adv || {})[k] = Math.max(0, v); else o[k] = round(k[0] === 's' ? clamp(v, .1, 60) : k === 'r' ? ((v + 180) % 360 + 360) % 360 - 180 : clamp(v, -200, 200)); };
const tog = (k, l, v) => `<label class="tog"><span>${l}</span><input type="checkbox" id="t-${k}" data-tog="${k}" ${v ? 'checked' : ''}></label>`;
function drawRight() {
  const o = cur(), el = $('right'); if (!o) { el.innerHTML = ''; return; }
  const y = el.querySelector('.scroll'), top = y && el.dataset.id == o.id ? y.scrollTop : 0, d = TYPES[o.t]; el.dataset.id = o.id;
  el.innerHTML = `<div class="scroll"><h2>${ic(d.i)}${esc(o.name)}</h2>` +
    `<div class="nums">${num('x', 'Side', o.x)}${num('y', 'Height', o.y)}${num('z', 'Depth', o.z)}</div>` +
    (d.ed ? '' : `<h3>Size</h3><div class="nums">${num('sx', 'Width', o.sx)}${num('sy', 'Tall', o.sy)}${num('sz', 'Deep', o.sz)}</div>`) +
    (o.t === 'camera' ? `<h3>View while playing</h3><div class="seg">${[['third', 'Behind'], ['first', 'First person']].map(([v, n]) => `<button data-view="${v}" class="${o.view === v ? 'on' : ''}">${n}</button>`).join('')}</div>`
      : `<h3>${o.t === 'sun' ? 'Light color' : 'Color'}</h3><div class="sw">${SWATCH.map(c => `<button data-color="${c}" class="${o.c === c ? 'on' : ''}" aria-label="Color ${c}"><i style="background:${c}"></i></button>`).join('')}</div>`) +
    (d.ed ? '' : `<h3>Behavior</h3><button class="opt" data-do="beh">${ic(BEH[o.b][0])}<span>${BEH[o.b][1]}<small>${BEH[o.b][2]}</small></span>${ic('chevron-right')}</button>` +
      `<button class="opt" data-do="shape">${ic('vector-triangle')}Edit shape${ic('chevron-right')}</button><button class="opt" data-do="script">${ic('code')}Edit script${ic('chevron-right')}</button>`) +
    (all ? `<h3>Rotation</h3><div class="nums">${num('r', 'Turn °', o.r)}</div><h3>Rendering</h3>${tog('hide', 'Visible', !o.hide)}${tog('shadow', 'Cast shadow', adv(o, 'shadow'))}<h3>Physics</h3>${tog('collide', 'Blocks the player', adv(o, 'collide'))}<div class="nums">${['mass', 'friction', 'bounce'].map(k => num(k, k[0].toUpperCase() + k.slice(1), adv(o, k))).join('')}</div>` : '') +
    `<button class="fill wide" data-do="all">${all ? 'Show less' : 'Show all'}</button></div>`;
  el.querySelector('.scroll').scrollTop = top;
}
function liveNums() { const o = cur(); if (o) document.querySelectorAll('#right [data-num]').forEach(l => l.querySelector('input').value = round(getN(o, l.dataset.num))); }

/* ---------- Sheets and menus ---------- */
let lastFocus, addAt = null;
function sheet(title, body) {
  closeMenu(); if ($('sheetwrap').hidden) lastFocus = document.activeElement;
  $('sheet').innerHTML = `<header><h2>${title}</h2><button data-do="close" aria-label="Close">${ic('x')}</button></header>${body}`; $('sheet').setAttribute('aria-label', title);
  $('sheetwrap').hidden = false; $('sheet').querySelector('header button').focus({ preventScroll: true });
}
function closeSheet() { $('sheetwrap').hidden = true; addAt = null; if (lastFocus && lastFocus.isConnected) lastFocus.focus({ preventScroll: true }); }
let cat = 'All', q = '';
function addSheet() {
  cat = 'All'; q = '';
  sheet('Add', `<label class="search">${ic('search')}<input id="q" placeholder="Tree, coin, cube" aria-label="Search" autocomplete="off"></label><div class="chips" id="cats"></div><div class="scroll"><div class="tiles" id="tiles"></div></div>`);
  $('q').oninput = e => { q = e.target.value.trim().toLowerCase(); fillAdd(); }; fillAdd();
}
function fillAdd() {
  $('cats').innerHTML = ['All', ...new Set(Object.values(TYPES).map(t => t.cat))].map(c => `<button data-cat="${c}" class="${c === cat ? 'on' : ''}">${c}</button>`).join('');
  const hits = Object.keys(TYPES).filter(k => (cat === 'All' || TYPES[k].cat === cat) && (TYPES[k].n + TYPES[k].cat).toLowerCase().includes(q));
  $('tiles').innerHTML = hits.map(tile).join('') || '<p style="grid-column:1/-1">No matches. Try another word.</p>';
}
function behSheet() { const o = cur(); sheet('Behavior', `<div class="scroll">${Object.entries(BEH).map(([k, b]) => `<button class="opt ${o.b === k ? 'on' : ''}" data-beh="${k}">${ic(b[0])}<span>${b[1]}<small>${b[2]}</small></span></button>`).join('')}</div>`); }
function newSheet() { sheet('Start a new game', `<div class="scroll covers" style="grid-template-columns:repeat(auto-fill,minmax(180px,1fr))">${Object.entries(STARTERS).map(([k, s]) => { const p = { kind: k, objs: s.make() }; return `<button class="cover" data-new="${k}"><img src="${cover(p)}" alt=""><b>${s.n}</b><span>${s.d}</span></button>`; }).join('')}</div>`); }
function moreSheet() {
  const wideWin = innerWidth > 700;
  sheet('More', `<div class="scroll">${tog('light', 'Light theme', st.light)}${tog('lefty', 'Left-handed layout', st.lefty)}${tog('snap', 'Snap to grid', st.snap)}` +
    (wideWin ? `<h3>Preview size</h3><div class="seg">${[['', 'Fill window'], ['ipad', 'iPad'], ['iphone', 'iPhone']].map(([v, n]) => `<button data-size="${v}" class="${st.size === v ? 'on' : ''}">${n}</button>`).join('')}</div>` : '') +
    `<button class="opt" data-do="help">${ic('hand-finger')}Touch controls</button><button class="opt" data-do="full">${ic('maximize')}Full screen</button>` +
    `<button class="opt" data-do="parts">${ic('layout-dashboard')}<span>Design parts<small>What’s ready to try and what’s planned</small></span>${ic('chevron-right')}</button><button class="opt" data-do="reset">${ic('refresh')}Reset the prototype</button></div>`);
}
function partsSheet() {
  const core = [['cube', 'Main editor', 'Projects, Scene, Script and Play', 'Ready to review', ''], ['device-mobile', 'iPhone layout', 'Choose iPhone under Preview size', 'Early look', '']];
  sheet('Design parts', `<div class="scroll">${[...core, ...PARTS.map(p => [p.icon, p.name, p.note, p.status, p.mount ? p.id : ''])].map(([i, n, d, s, id]) => `<${id ? `button data-mode="${id}"` : 'div'} class="opt" style="display:flex;align-items:center;gap:12px;padding:8px 14px;border-radius:12px">${ic(i)}<span>${n}<small>${d}</small></span><span class="tag">${s}</span></${id ? 'button' : 'div'}>`).join('')}</div>`);
}
function helpSheet() {
  sheet('Touch controls', `<div class="scroll">${[['hand-finger', 'Tap', 'Select an object'], ['arrows-move', 'Drag an object', 'Move it. Use Lift, Turn and Size for the rest'], ['rotate-360', 'Drag empty space', 'Look around'], ['hand-two-fingers', 'Two-finger drag or pinch', 'Slide the view or zoom'], ['arrow-back-up', 'Two-finger tap', 'Undo'], ['arrow-forward-up', 'Three-finger tap', 'Redo'], ['hand-click', 'Touch and hold', 'Open a menu'], ['pencil', 'Pencil', 'Always edits. Fingers then only move the view'], ['mouse', 'On a computer', 'Scroll to zoom, right-drag to slide, right-click for the menu']].map(([i, a, b]) => `<div class="opt" style="display:flex;align-items:center;gap:12px;padding:8px 14px;border-radius:12px">${ic(i)}<span>${a}<small>${b}</small></span></div>`).join('')}</div>`);
}
function closeMenu() { $('menu').hidden = true; }
function openMenu(cx, cy, id) {
  const o = obj(id); addAt = [cx, cy]; if (o && sel !== id) { sel = id; sync(); panels(); }
  $('menu').innerHTML = (o ? [['focus', 'focus-2', 'Look at this'], ['dup', 'copy', 'Copy'], ...(TYPES[o.t].ed ? [] : [['shape', 'vector-triangle', 'Edit shape'], ['script', 'code', 'Edit script']]), ['lock', o.lock ? 'lock-open' : 'lock', o.lock ? 'Unlock' : 'Lock in place'], ['del', 'trash', 'Delete']] : [['addhere', 'plus', 'Add here'], ['reset-view', 'focus-2', 'Reset the view']]).map(([d, i, n]) => `<button role="menuitem" data-do="${d}">${ic(i)}${n}</button>`).join('');
  $('menu').hidden = false; const r = app.getBoundingClientRect(), m = $('menu');
  m.style.left = clamp(cx - r.left + 8, 8, r.width - m.offsetWidth - 8) + 'px'; m.style.top = clamp(cy - r.top + 8, 8, r.height - m.offsetHeight - 8) + 'px';
}

/* ---------- Actions ---------- */
function setMode(m) {
  if (m === mode) return; $('toast').hidden = true; closeMenu(); if (mode === 'Play') stopPlay(); mode = m; if (m === 'Play') { sync(); startPlay(); return panels(); }
  if (m === 'Script') openScript(); const pt = part_(m); if (pt) { $('part').innerHTML = ''; $('part').scrollTop = 0; pt.mount($('part'), API); }
  sync(); panels();
}
function select(id) { sel = id; if (phone()) show.L = show.R = false; sync(); panels(); }
function addObj(t, cx, cy) {
  const r = app.getBoundingClientRect(), p = ground(cx ?? r.left + r.width / 2, cy ?? r.top + r.height * .52), g = st.snap ? .5 : .01, f = v => round(Math.round(v / g) * g);
  change(() => { const same = P.objs.filter(o => o.t === t).length, o = O(t, f(p.x), round(p.y + (TYPES[t].ed ? 4 : 0)), f(p.z)); if (same) o.name += ' ' + (same + 1); if (t === 'camera') o.view = 'third'; P.objs.unshift(o); sel = o.id; tool = 'Move'; if (phone()) show.L = show.R = false; });
}
function script(o) { return P.scripts[o.id] ?? SCRIPTS[o.b]; }
const DO = {
  add: addSheet, close: closeSheet, beh: behSheet, help: helpSheet, shape: () => setMode('Model'), script: () => setMode('Script'),
  all: () => { all = !all; drawRight(); }, import: () => toast('In the real app, this opens the Files app'), parts: partsSheet,
  dup: () => { const o = cur(); if (o) change(() => { const n = { ...JSON.parse(JSON.stringify(o)), id: uid++, x: round(o.x + Math.max(1, o.sx)), name: o.name + ' copy', lock: 0 }; P.objs.unshift(n); if (P.scripts[o.id]) P.scripts[n.id] = P.scripts[o.id]; sel = n.id; }); },
  del: () => { const o = cur(); if (o) { change(() => { P.objs = P.objs.filter(x => x !== o); sel = null; }); toast('Deleted ' + o.name + '. Undo brings it back'); } },
  lock: () => { const o = cur(); if (o) change(() => o.lock = o.lock ? 0 : 1); },
  focus: () => { const o = cur(); if (o) { const s = new T.Box3().setFromObject(groups.get(o.id)), c = s.getCenter(new T.Vector3()); P.cam.splice(0, 4, c.x, c.y, c.z, clamp(s.getSize(new T.Vector3()).length() * 2.4, 5, 30)); dirty = true; save(); } },
  addhere: () => { const a = addAt; addSheet(); addAt = a; }, 'reset-view': () => { P.cam = [...STARTERS[P.kind].cam]; dirty = true; save(); },
  full: async () => { closeSheet(); const e = document.documentElement; try { if (document.fullscreenElement) await document.exitFullscreen(); else await (e.requestFullscreen || e.webkitRequestFullscreen).call(e); } catch (x) { toast('Full screen is not available here'); } },
  reset: () => sheet('Reset the prototype?', `<p>This removes your changes and brings back the two sample games.</p><button class="main" data-do="reset2">Reset</button>`),
  reset2: () => { st = { list: [mkProject('platformer', 'Island run'), mkProject('first', 'Castle walk')], light: false, lefty: false, snap: true, size: '' }; save(); closeSheet(); look(); goHome(); }
};
function look() { app.classList.toggle('light', st.light); app.classList.toggle('lefty', st.lefty); app.classList.toggle('ipad', st.size === 'ipad'); app.classList.toggle('iphone', st.size === 'iphone'); resize(); }
app.addEventListener('click', e => {
  const b = e.target.closest('button'); if (e.target === $('sheetwrap')) return closeSheet();
  if (!b) return; const d = b.dataset;
  if (d.do) { const inMenu = b.closest('#menu'); if (inMenu) $('menu').hidden = true; return DO[d.do](); }
  if (d.mode) { if (!$('sheetwrap').hidden) closeSheet(); if (P && $('projects').hidden) setMode(d.mode); return; }
  if (d.tool) { tool = d.tool; return panels(); }
  if (d.tab) { tab = d.tab; return drawLeft(); }
  if (d.sel) return select(+d.sel);
  if (d.eye) return change(() => { const o = obj(+d.eye); o.hide = !o.hide; });
  if (d.unlock) return change(() => { obj(+d.unlock).lock = 0; });
  if (d.color) return change(() => cur().c = d.color);
  if (d.view) return change(() => cur().view = d.view);
  if (d.beh) { change(() => { cur().b = d.beh; delete P.scripts[sel]; }); return closeSheet(); }
  if (d.cat) { cat = d.cat; return fillAdd(); }
  if (d.size !== undefined) { st.size = d.size; save(); look(); return moreSheet(); }
  if (d.new) { const s = STARTERS[d.new]; let n = 'My ' + s.n.toLowerCase() + (d.new === 'blank' ? ' game' : ''), i = 2; const base = n; while (st.list.some(p => p.name === n)) n = base + ' ' + i++; const p = mkProject(d.new, n); st.list.unshift(p); closeSheet(); return openP(p.id); }
  if (d.open) return openP(+d.open);
  if (d.add && !b.dataset.dragged) { const a = addAt; if (!$('sheetwrap').hidden) closeSheet(); return a ? addObj(d.add, ...a) : addObj(d.add); }
});
app.addEventListener('change', e => {
  const k = e.target.dataset.tog, v = e.target.checked; if (!k) return;
  if (['light', 'lefty', 'snap'].includes(k)) { st[k] = v; save(); look(); if (k === 'light') { const s = sel; sel = null; if (P) { sync(); sel = s; sync(); } } return; }
  change(() => { const o = cur(); if (k === 'hide') o.hide = !v; else (o.adv = o.adv || {})[k] = v; });
});
$('home').onclick = () => goHome(); $('more').onclick = moreSheet; $('undo').onclick = doUndo; $('redo').onclick = doRedo;
$('tl').onclick = () => { show.L = !show.L; if (phone()) show.R = false; panels(); };
$('tr').onclick = () => { show.R = !show.R; if (phone()) show.L = false; if (show.R && !cur()) toast('Select an object to see its settings'); panels(); };
$('stop').onclick = () => setMode('Scene'); $('again').onclick = () => { stopPlay(); startPlay(); };
app.addEventListener('pointerdown', e => { $('toast').hidden = true; if (!$('menu').hidden && !e.target.closest('#menu')) closeMenu(); }, true);

/* Numbers: drag sideways to change, tap to type */
let nd = null;
$('right').addEventListener('pointerdown', e => { const l = e.target.closest('.num'); if (!l) return; const i = l.querySelector('input'); if (!i.readOnly) return; e.preventDefault(); nd = { l, i, k: l.dataset.num, x: e.clientX, v: getN(cur(), l.dataset.num), b: snapS(), m: 0, id: e.pointerId }; });
addEventListener('pointermove', e => { if (!nd || e.pointerId !== nd.id) return; const dx = e.clientX - nd.x; if (!nd.m && Math.abs(dx) < 5) return; nd.m = 1; const [s] = NUM[nd.k]; setN(cur(), nd.k, nd.v + Math.round(dx / 4) * s); sync(); liveNums(); });
addEventListener('pointerup', e => { if (!nd || e.pointerId !== nd.id) return; const n = nd; nd = null; if (n.m) { commit(n.b); return panels(); } n.i.readOnly = false; n.i.focus(); n.i.select(); });
addEventListener('pointercancel', () => { if (nd) { if (nd.m) commit(nd.b); nd = null; } });
$('right').addEventListener('keydown', e => { if (e.target.closest('.num') && e.key === 'Enter') { if (e.target.readOnly) { e.target.readOnly = false; e.target.select(); } else e.target.blur(); } });
$('right').addEventListener('focusout', e => { const l = e.target.closest('.num'); if (!l || e.target.readOnly) return; e.target.readOnly = true; const v = parseFloat(e.target.value.replace(',', '.')), o = cur(); if (o && isFinite(v)) { const b = snapS(); setN(o, l.dataset.num, v); commit(b); sync(); } liveNums(); $('undo').style.color = undo.length ? '' : 'var(--sub)'; });

/* Drag a picture into the level */
let td = null;
app.addEventListener('pointerdown', e => { const b = e.target.closest('[data-add]'); if (b) { delete b.dataset.dragged; td = { b, t: b.dataset.add, x: e.clientX, y: e.clientY, id: e.pointerId, on: 0 }; } });
addEventListener('pointermove', e => {
  if (!td || e.pointerId !== td.id) return; const dx = Math.abs(e.clientX - td.x), dy = Math.abs(e.clientY - td.y);
  if (!td.on) { if (dx < 12 || (dy > dx && e.pointerType !== 'mouse')) return; td.on = 1; td.b.dataset.dragged = 1; $('ghost').src = pic(td.t); $('ghost').hidden = false; $('sheetwrap').style.opacity = 0; if (phone()) $('left').style.opacity = 0; }
  const r = app.getBoundingClientRect(); $('ghost').style.left = e.clientX - r.left + 'px'; $('ghost').style.top = e.clientY - r.top + 'px';
});
const endTile = e => {
  if (!td || e.pointerId !== td.id) return; const d = td; td = null; $('ghost').hidden = true; $('sheetwrap').style.opacity = ''; $('left').style.opacity = ''; if (!d.on) return;
  setTimeout(() => delete d.b.dataset.dragged, 50); if (e.type === 'pointercancel') return;
  const fromSheet = !$('sheetwrap').hidden; if (fromSheet) closeSheet();
  const under = document.elementFromPoint(e.clientX, e.clientY); if (under === cv) addObj(d.t, e.clientX, e.clientY);
};
addEventListener('pointerup', endTile); addEventListener('pointercancel', endTile);
app.addEventListener('dragstart', e => e.preventDefault());

/* ---------- Touching the level ---------- */
const ray = new T.Raycaster(), V = (x, y, z) => new T.Vector3(x, y, z);
function aim(cx, cy) { const r = cv.getBoundingClientRect(); place(cam, P.cam); cam.updateMatrixWorld(); ray.setFromCamera({ x: (cx - r.left) / r.width * 2 - 1, y: -(cy - r.top) / r.height * 2 + 1 }, cam); }
function hit(cx, cy) { aim(cx, cy); const h = ray.intersectObjects([...groups.values()].filter(g => g.visible), true).find(h => h.object.isMesh); return h ? { id: h.object.userData.id, p: h.point } : null; }
function onPlane(cx, cy, y) { aim(cx, cy); const p = V(0, 0, 0); return ray.ray.intersectPlane(new T.Plane(V(0, 1, 0), -y), p) && p.distanceTo(cam.position) < 120 ? p : null; }
function ground(cx, cy) { const h = hit(cx, cy); if (h) return h.p; return onPlane(cx, cy, 0) || V(P.cam[0], 0, P.cam[2]); }
function boxes(skip) { return P.objs.filter(o => o.id !== skip && !o.hide && TYPES[o.t].solid).map(o => new T.Box3().setFromObject(groups.get(o.id))); }
const topAt = (bs, x, z) => bs.reduce((m, b) => x >= b.min.x && x <= b.max.x && z >= b.min.z && z <= b.max.z ? Math.max(m, b.max.y) : m, -1e9);
const pts = new Map(); let g1 = null, multi = null, penSeen = false, holdT;
const mid = () => { const a = [...pts.values()].slice(0, 2); return { x: (a[0].x + a[1].x) / 2, y: (a[0].y + a[1].y) / 2, d: Math.hypot(a[0].x - a[1].x, a[0].y - a[1].y) }; };
function pan(dx, dy) { const c = P.cam, k = c[3] / app.clientHeight * .8, s = Math.sin(c[4]), n = Math.cos(c[4]); c[0] = clamp(c[0] - (dx * n + dy * s) * k, -80, 80); c[2] = clamp(c[2] - (-dx * s + dy * n) * k, -80, 80); dirty = true; }
function finish1(cancel) { clearTimeout(holdT); if (!g1) return; const g = g1; g1 = null; if (g.kind === 'edit') { if (cancel) { P.objs = JSON.parse(g.b); sync(); } else commit(g.b); if (grid) grid.visible = false; dirty = true; panels(); } else if (g.kind) save(); }
cv.addEventListener('pointerdown', e => {
  if (!P) return; if (play) { play.look = { id: e.pointerId, x: e.clientX, y: e.clientY }; cv.setPointerCapture(e.pointerId); return; }
  if (document.activeElement && document.activeElement !== cv) document.activeElement.blur();
  cv.setPointerCapture(e.pointerId); if (e.pointerType === 'pen') penSeen = true;
  pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
  if (pts.size === 1) {
    const h = hit(e.clientX, e.clientY); g1 = { id: e.pointerId, x: e.clientX, y: e.clientY, lx: e.clientX, ly: e.clientY, h, type: e.pointerType, right: e.button === 2 || e.button === 1, b: null, kind: '' };
    if (!g1.right) holdT = setTimeout(() => { if (g1 && !g1.kind) { const g = g1; g1 = null; openMenu(g.x, g.y, g.h && g.h.id); } }, 480);
  } else { finish1(true); if (!multi) multi = { n: 0, t: performance.now(), mv: 0 }; multi.n = Math.max(multi.n, pts.size); multi.m = mid(); }
});
cv.addEventListener('pointermove', e => {
  if (play) { const l = play.look; if (l && l.id === e.pointerId) { play.yaw -= (e.clientX - l.x) * .006; play.pit = clamp(play.pit + (e.clientY - l.y) * .004, play.first ? -1 : .1, 1.1); l.x = e.clientX; l.y = e.clientY; } return; }
  if (!pts.has(e.pointerId)) return; pts.set(e.pointerId, { x: e.clientX, y: e.clientY });
  if (multi) { if (pts.size < 2) return; const m = mid(), o = multi.m, dx = m.x - o.x, dy = m.y - o.y; multi.mv += Math.abs(dx) + Math.abs(dy) + Math.abs(m.d - o.d); if (multi.mv > 14) { pan(dx, dy); P.cam[3] = clamp(P.cam[3] * o.d / Math.max(m.d, 1), 3, 60); } multi.m = m; return; }
  if (!g1 || g1.id !== e.pointerId) return; const g = g1;
  if (!g.kind) {
    if (Math.hypot(e.clientX - g.x, e.clientY - g.y) < 7) return; clearTimeout(holdT);
    const o = g.h && obj(g.h.id), canEdit = !g.right && !(penSeen && g.type === 'touch');
    if (canEdit && o && !o.lock) {
      g.kind = 'edit'; if (sel !== o.id) { sel = o.id; tool = 'Move'; } g.b = snapS(); g.o = { ...o }; g.bs = boxes(o.id);
      const t = topAt(g.bs, o.x, o.z); g.lift = o.y - (t > -1e8 && t <= o.y + .01 ? t : 0); g.p0 = onPlane(g.x, g.y, g.h.p.y); grid.visible = tool === 'Move'; grid.position.y = o.y + .02; sync(); panels();
    } else if (g.type === 'pen') g.kind = 'none'; else g.kind = g.right ? 'pan' : 'orbit';
  }
  const dx = e.clientX - g.lx, dy = e.clientY - g.ly; g.lx = e.clientX; g.ly = e.clientY;
  if (g.kind === 'orbit') { P.cam[4] -= dx * .007; P.cam[5] = clamp(P.cam[5] + dy * .006, .04, 1.5); dirty = true; }
  else if (g.kind === 'pan') pan(dx, dy);
  else if (g.kind === 'edit') {
    const o = cur(), f = (v, s) => st.snap ? round(Math.round(v / s) * s) : round(v), X = e.clientX - g.x, Y = g.y - e.clientY, k = P.cam[3] / app.clientHeight * .8;
    if (tool === 'Move') { const p = onPlane(e.clientX, e.clientY, g.h.p.y); if (p && g.p0) { o.x = f(clamp(g.o.x + p.x - g.p0.x, -80, 80), .5); o.z = f(clamp(g.o.z + p.z - g.p0.z, -80, 80), .5); if (st.snap && !TYPES[o.t].ed) { const t = topAt(g.bs, o.x, o.z); o.y = round((t > -1e8 ? t : 0) + g.lift); grid.position.y = o.y + .02; } } }
    else if (tool === 'Lift') o.y = f(g.o.y + Y * k, .25);
    else if (tool === 'Turn') setN(o, 'r', f(g.o.r + X * .6, 15));
    else { const s = clamp(1 + Y * .008, .1, 8); for (const a of ['sx', 'sy', 'sz']) setN(o, a, st.snap ? Math.round(g.o[a] * s * 10) / 10 : g.o[a] * s); }
    sync(); liveNums();
  }
});
function up(e) {
  if (play) { if (play.look && play.look.id === e.pointerId) play.look = null; return; }
  if (!pts.delete(e.pointerId)) return;
  if (multi) { if (pts.size) { if (pts.size > 1) multi.m = mid(); return; } const m = multi; multi = null; if (e.type === 'pointerup' && m.mv <= 14 && performance.now() - m.t < 350) m.n === 2 ? doUndo() : doRedo(); else save(); return; }
  if (!g1 || g1.id !== e.pointerId) return; const g = g1;
  if (g.kind || e.type !== 'pointerup') return finish1(e.type !== 'pointerup');
  finish1(); if (g.right) openMenu(g.x, g.y, g.h && g.h.id); else select(g.h ? g.h.id : null);
}
cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);
cv.addEventListener('wheel', e => { e.preventDefault(); if (P && !play) { P.cam[3] = clamp(P.cam[3] * Math.exp(clamp(e.deltaY, -120, 120) * .0012), 3, 60); dirty = true; save(); } }, { passive: false });
app.addEventListener('contextmenu', e => { if (!e.target.closest('textarea,input')) e.preventDefault(); });
['gesturestart', 'gesturechange'].forEach(n => document.addEventListener(n, e => e.preventDefault()));

/* ---------- Script ---------- */
const KW = /("(?:[^"\\\n]|\\.)*"?)|(#[^\n]*)|(@\w+|\b(?:extends|func|var|const|if|elif|else|for|while|in|return|not|and|or|signal|true|false|pass|class_name|match|break|continue|null|self)\b)|(\b\d+(?:\.\d+)?\b)|(\b\w+(?=\())/g;
let so = null;
function openScript() {
  const c = P.objs.filter(o => !TYPES[o.t].ed && (o.b !== 'none' || P.scripts[o.id] || o.id === sel));
  so = c.find(o => o.id === sel) || c.find(o => o.b === 'player') || c[0] || null;
  $('which').innerHTML = c.map(o => `<option value="${o.id}" ${o === so ? 'selected' : ''}>${esc(o.name)}</option>`).join(''); loadScript();
}
function loadScript() { $('code').value = so ? script(so) : ''; $('code').disabled = !so; paint(); }
function check(t) {
  const L = t.split('\n');
  for (let i = 0; i < L.length; i++) {
    const l = L[i].replace(/"(?:[^"\\]|\\.)*"/g, 's').replace(/#.*/, '').trimEnd(), b = l.trim(); if (!b) continue;
    if ((l.match(/"/g) || []).length) return [i, 'Missing a closing quote'];
    if ((b.match(/\(/g) || []).length !== (b.match(/\)/g) || []).length) return [i, 'Brackets don’t match'];
    if (/^(func|if|elif|else|for|while)\b/.test(b)) { if (!/:/.test(b)) return [i, 'Missing : at the end']; const n = L.slice(i + 1).find(x => x.trim() && !/^\s*#/.test(x)); if (/:$/.test(b) && (!n || n.match(/^\s*/)[0].length <= l.match(/^\s*/)[0].length)) return [i, 'The next line needs to be indented']; }
  } return null;
}
function paint() {
  const t = $('code').value, e = so && check(t); let h = '', p = 0;
  for (const m of t.matchAll(KW)) { h += esc(t.slice(p, m.index)) + `<span class="${m[1] ? 'st' : m[2] ? 'cm' : m[3] ? 'k' : m[4] ? 'nu' : 'fn'}">${esc(m[0])}</span>`; p = m.index + m[0].length; }
  $('hl').innerHTML = h + esc(t.slice(p)) + '\n';
  $('gut').innerHTML = t.split('\n').map((_, i) => `<div>${e && e[0] === i ? `<span class="bad">${i + 1}</span>` : i + 1}</div>`).join('');
  $('err').className = e ? 'bad' : ''; $('err').textContent = !so ? 'No scripts yet. Select an object in Scene first' : e ? `Line ${e[0] + 1}: ${e[1]}` : 'No problems found';
}
$('which').onchange = e => { so = obj(+e.target.value); sel = so.id; loadScript(); };
$('code').oninput = () => { if (so) { P.scripts[so.id] = $('code').value; save(); paint(); } };
function type(s) { const c = $('code'); if (c.disabled) return; c.focus({ preventScroll: true }); const back = /^(\(\)|""|\[\])$/.test(s) ? 1 : 0; c.setRangeText(s, c.selectionStart, c.selectionEnd, 'end'); if (back) c.selectionStart = c.selectionEnd = c.selectionEnd - 1; c.oninput(); }
$('code').addEventListener('keydown', e => {
  if (e.key === 'Tab') { e.preventDefault(); type('\t'); }
  if (e.key === 'Enter' && !e.isComposing) { e.preventDefault(); const c = $('code'), l = c.value.slice(0, c.selectionStart).split('\n').pop(); type('\n' + l.match(/^\s*/)[0] + (/:\s*$/.test(l) ? '\t' : '')); }
});
const SYM = [['Tab', '\t'], ['( )', '()'], ['" "', '""'], [':', ':'], ['=', ' = '], ['.', '.'], ['_', '_'], [',', ', '], ['+', ' + '], ['-', ' - '], ['*', ' * '], ['func', 'func '], ['var', 'var '], ['if', 'if '], ['else', 'else:'], ['return', 'return ']];
$('sym').innerHTML = SYM.map((s, i) => `<button data-sym="${i}">${esc(s[0])}</button>`).join('');
$('sym').addEventListener('pointerdown', e => { if (e.pointerType === 'mouse') e.preventDefault(); });
$('sym').addEventListener('click', e => { const b = e.target.closest('button'); if (b) type(SYM[b.dataset.sym][1]); });

/* ---------- Play ---------- */
const keys = new Set(); let stick = [0, 0], jumpQ = false;
function val(o, k, d) { const m = script(o).match(new RegExp('var\\s+' + k + '\\s*(?::\\s*\\w+\\s*)?:?=\\s*(-?[\\d.]+)')); const v = m ? parseFloat(m[1]) : d; return isFinite(v) ? v : d; }
function startPlay() {
  const pl = P.objs.find(o => o.b === 'player' && !o.hide), c = P.objs.find(o => o.t === 'camera'), first = !!(pl && c && c.view === 'first');
  sel0 = sel; sel = null; sync(); const it = P.objs.filter(o => !o.hide).map(o => ({ o, g: groups.get(o.id), solid: TYPES[o.t].solid && adv(o, 'collide') && o !== pl && !['collect', 'goal'].includes(o.b), b: new T.Box3().setFromObject(groups.get(o.id)), dx: 0, dy: 0, sp: val(o, 'speed', o.b === 'patrol' ? 1 : 1.5), di: val(o, 'distance', 1.5) }));
  it.forEach(i => { if (TYPES[i.o.t].ed) i.g.visible = false; });
  play = { t: 0, pl, it, first, n: 0, total: it.filter(i => i.o.b === 'collect').length, yaw: pl && !first ? .55 : pl ? (pl.r - 180) * Math.PI / 180 : P.cam[4], pit: first ? 0 : .42, c: null, won: false };
  if (pl) { play.p = { x: pl.x, y: pl.y, z: pl.z, v: 0, on: null, a: pl.r * Math.PI / 180 }; play.speed = clamp(val(pl, 'speed', 5), 0, 30); play.jp = clamp(val(pl, 'jump_power', 9), 0, 40); play.h = 1.4 * pl.sy; play.w = .3 * Math.max(pl.sx, pl.sz); if (first) groups.get(pl.id).visible = false; }
  else toast('Add a Player to control this game', 3000);
  $('win').hidden = true; $('stick').hidden = $('jump').hidden = !pl; $('coins').hidden = !play.total; coin(); stick = [0, 0]; knob(); jumpQ = false; keys.clear(); cv.focus({ preventScroll: true });
}
let sel0 = null;
function stopPlay() { play = null; sel = sel0 && obj(sel0) ? sel0 : null; keys.clear(); sync(); }
function coin() { $('cn').textContent = `${play.n} of ${play.total}`; }
function tick(dt) {
  const s = play, p = s.p; s.t += dt;
  for (const i of s.it) {
    const { o, g } = i, ox = i.dx, oy = i.dy;
    if (o.b === 'spin') g.rotation.y += i.sp * dt; if (o.b === 'collect') g.rotation.y += 2.4 * dt;
    if (o.b === 'float') i.dy = Math.sin(s.t * i.sp) * .4; if (o.b === 'patrol') i.dx = Math.sin(s.t * i.sp) * i.di;
    g.position.x = o.x + i.dx; if (o !== s.pl) g.position.y = o.y + i.dy; i.mx = i.dx - ox; i.my = i.dy - oy;
  }
  if (!p) return place(cam, P.cam);
  if (!s.won) {
    let ix = stick[0] + (keys.has('d') || keys.has('arrowright')) - (keys.has('a') || keys.has('arrowleft')), iy = stick[1] + (keys.has('w') || keys.has('arrowup')) - (keys.has('s') || keys.has('arrowdown'));
    const l = Math.hypot(ix, iy); if (l > 1) { ix /= l; iy /= l; }
    const sn = Math.sin(s.yaw), cs = Math.cos(s.yaw), vx = (ix * cs - iy * sn) * s.speed, vz = (-ix * sn - iy * cs) * s.speed;
    const over = (i, st) => p.x + s.w > i.b.min.x + i.dx && p.x - s.w < i.b.max.x + i.dx && p.z + s.w > i.b.min.z && p.z - s.w < i.b.max.z && p.y + st < i.b.max.y + i.dy && p.y + s.h > i.b.min.y + i.dy;
    if (p.on) { p.x += p.on.mx; p.y += p.on.my; }
    const sol = s.it.filter(i => i.solid);
    const was = sol.filter(i => over(i, .3)); p.x += vx * dt; if (sol.some(i => !was.includes(i) && over(i, .3))) p.x -= vx * dt; p.z += vz * dt; if (sol.some(i => !was.includes(i) && over(i, .3))) p.z -= vz * dt;
    if (jumpQ && p.on) p.v = s.jp; jumpQ = false; p.on = null; p.v -= 22 * dt; p.y += p.v * dt;
    for (const i of sol) if (over(i, 0)) { const top = i.b.max.y + i.dy; if (p.v <= 0 && top - p.y < .6) { p.y = top; p.v = 0; p.on = i; } else if (p.v > 0 && i.b.min.y + i.dy > p.y) { p.y = i.b.min.y + i.dy - s.h; p.v = 0; } }
    if (l > .05) { const a = Math.atan2(vx, vz); p.a += Math.atan2(Math.sin(a - p.a), Math.cos(a - p.a)) * Math.min(1, dt * 14); }
    const back = () => { Object.assign(p, { x: s.pl.x, y: s.pl.y, z: s.pl.z, v: 0, on: null }); toast('Try again'); };
    if (p.y < -9) back();
    for (const i of s.it) { if (i.got) continue; const d = Math.hypot(p.x - i.g.position.x, p.z - i.g.position.z), dy = Math.abs(p.y - i.g.position.y); if (i.o.b === 'collect' && d < .8 && dy < 1.3) { i.got = 1; i.g.visible = false; s.n++; coin(); } if (i.o.b === 'goal' && d < .9 && dy < 1.5) { s.won = true; $('win').hidden = false; } if (i.o.t === 'slime' && i.o !== s.pl && d < .6 && dy < .6) back(); }
    const g = groups.get(s.pl.id); g.position.set(p.x, p.y + (p.on && l > .05 ? Math.abs(Math.sin(s.t * 12)) * .07 : 0), p.z); g.rotation.y = p.a;
  }
  if (s.first) { cam.position.set(p.x, p.y + s.h * .85, p.z); cam.rotation.set(-s.pit, s.yaw, 0, 'YXZ'); }
  else { const k = s.c ? Math.min(1, dt * 7) : 1; s.c = s.c || [p.x, p.y, p.z]; [p.x, p.y, p.z].forEach((v, i) => s.c[i] += (v - s.c[i]) * k); place(cam, [s.c[0], s.c[1] + 1, s.c[2], app.clientWidth < app.clientHeight ? 12 : 9.5, s.yaw, s.pit]); cam.rotation.order = 'XYZ'; place(cam, [s.c[0], s.c[1] + 1, s.c[2], app.clientWidth < app.clientHeight ? 12 : 9.5, s.yaw, s.pit]); }
}
const knob = () => $('stick').firstElementChild.style.transform = `translate(${stick[0] * 40}px,${-stick[1] * 40}px)`;
let sid = null;
const mvStick = e => { const r = $('stick').getBoundingClientRect(); let x = (e.clientX - r.left - 68) / 50, y = -(e.clientY - r.top - 68) / 50; const l = Math.hypot(x, y); if (l > 1) { x /= l; y /= l; } stick = l < .15 ? [0, 0] : [x, y]; knob(); };
$('stick').addEventListener('pointerdown', e => { sid = e.pointerId; $('stick').setPointerCapture(sid); mvStick(e); });
$('stick').addEventListener('pointermove', e => { if (e.pointerId === sid) mvStick(e); });
['pointerup', 'pointercancel'].forEach(n => $('stick').addEventListener(n, () => { sid = null; stick = [0, 0]; knob(); }));
$('jump').addEventListener('pointerdown', () => jumpQ = true);
addEventListener('keydown', e => {
  if (e.key === 'Escape') { if (!$('sheetwrap').hidden) return closeSheet(); if (!$('menu').hidden) return closeMenu(); if (play) return setMode('Scene'); }
  if (e.target.matches('input,textarea,select')) return;
  const k = e.key.toLowerCase();
  if (play) { if (k === ' ' && !e.target.closest('#win,#stop')) { e.preventDefault(); if (!e.repeat) jumpQ = true; } keys.add(k); return; }
  if (!P || !$('projects').hidden || mode !== 'Scene' || !$('sheetwrap').hidden) return;
  if ((e.ctrlKey || e.metaKey) && k === 'z') { e.preventDefault(); e.shiftKey ? doRedo() : doUndo(); }
  else if ((e.ctrlKey || e.metaKey) && k === 'y') { e.preventDefault(); doRedo(); }
  else if ((k === 'delete' || k === 'backspace') && cur() && !cur().lock) DO.del();
});
addEventListener('keyup', e => keys.delete(e.key.toLowerCase())); addEventListener('blur', () => keys.clear());

/* ---------- Projects ---------- */
function goHome() {
  if (play) stopPlay(); mode = 'Scene'; sel = null; closeMenu(); $('projects').hidden = false;
  $('projects').innerHTML = `<header><h1>Your games</h1><button class="main" id="new" style="padding:0 20px">${ic('plus')}New</button></header><div class="covers">` + st.list.map(p => `<button class="cover" data-open="${p.id}"><img src="${cover(p)}" alt=""><b>${esc(p.name)}</b><span>${STARTERS[p.kind].n}, ${p.objs.length} objects</span></button>`).join('') + '</div>';
  $('new').onclick = newSheet;
}
function openP(id) {
  P = st.list.find(p => p.id === id); if (scene) { groups.forEach(dispose); groups.clear(); }
  scene = world(P.kind); grid = new T.GridHelper(80, 80, 0xffffff, 0xffffff); grid.material.transparent = true; grid.material.opacity = .45; grid.visible = false; scene.add(grid);
  undo = []; redo = []; sel = null; mode = 'Scene'; tool = 'Move'; show.L = show.R = !phone(); $('projects').hidden = true; $('saved').textContent = 'Saved'; sync(); panels(); resize();
  if (!hinted) { hinted = true; toast('Drag empty space to look around. Tap an object to edit it.', 4500); }
}

new ResizeObserver(resize).observe(app);
if (window.visualViewport) visualViewport.addEventListener('resize', () => { const h = visualViewport.height, small = innerHeight - h > 120; app.style.maxHeight = small ? h + 'px' : ''; app.style.alignSelf = small ? 'start' : ''; $('modes').hidden = small && mode === 'Script'; $('script').style.paddingBottom = small ? '0' : ''; });
look(); goHome(); $('load').remove(); requestAnimationFrame(loop);
if (location.hash === '#test') window.__gp = { get P() { return P; }, get sel() { return sel; }, get play() { return play; }, get cam() { return P.cam; }, stick: v => stick = v, jump: () => jumpQ = true, screen: id => { const g = groups.get(id), b = new T.Box3().setFromObject(g).getCenter(V(0, 0, 0)).project(cam), r = cv.getBoundingClientRect(); return [r.left + (b.x + 1) / 2 * r.width, r.top + (1 - b.y) / 2 * r.height]; }, hit };
})();
