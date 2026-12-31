// The toy side of the Monster Builder: locks, undo, pictures, photo mode, breeding, share codes and
// the bestiary. Loaded before the page's own script; initToy() runs once the catalog has arrived.
'use strict';

const escapeHtml = s => String(s).replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

// ------------------------------------------------------------ locks

const locks = new Set(JSON.parse(localStorage.getItem('mb-locks') || '[]'));
function lockButton(key) {
  const b = document.createElement('button');
  const show = () => {
    const on = locks.has(key);
    b.textContent = on ? '🔒' : '🔓';
    b.className = 'lock' + (on ? ' on' : '');
    b.title = on ? 'Locked: Randomize leaves this alone' : 'Lock this so Randomize leaves it alone';
  };
  b.type = 'button';
  b.onclick = () => { locks.has(key) ? locks.delete(key) : locks.add(key); localStorage.setItem('mb-locks', JSON.stringify([...locks])); show(); };
  show();
  return b;
}
// The locked genes of one animal, at their current values.
function lockedGenes(animal) {
  const s = M.chimera ? M.specs[animal] : M.spec, out = {}, start = `s.${animal}.`;
  for (const key of locks) if (s && key.startsWith(start) && s[key.slice(start.length)] !== undefined) out[key.slice(start.length)] = s[key.slice(start.length)];
  return out;
}

// ------------------------------------------------------------ undo

const past = { list: [], at: -1 };
const snapshot = () => JSON.stringify({ M, name: $('name').value, perpart: $('perpart').checked });
function remember() {
  const now = snapshot();
  if (past.list[past.at] === now) return;
  past.list.splice(past.at + 1, Infinity, now);
  if (past.list.length > 200) past.list.shift();
  past.at = past.list.length - 1;
  showUndo();
}
function showUndo() { $('undo').disabled = past.at <= 0; $('redo').disabled = past.at >= past.list.length - 1; }
function step(by) {
  const to = past.at + by;
  if (to < 0 || to >= past.list.length) return;
  past.at = to;
  const s = JSON.parse(past.list[to]);
  M = s.M; $('name').value = s.name; $('perpart').checked = s.perpart; $('chimera').checked = !!M.chimera;
  syncToggles(); drawLook(); drawGame();
  past.list[to] = snapshot();          // drawing the panel fills in blanks: that is not a new step
  showUndo(); changed();
}

// ------------------------------------------------------------ pictures

function showZoom() {
  $('zoom').value = Math.log2(orbit.zoom);
  $('zoom-label').textContent = Math.round(orbit.zoom * 100) + '%';
  hint();
}

const shotOf = (monster, yaw, pitch, anim) => api('/api/preview', { monster, camera: { yaw, pitch, anim } });
const pngOf = canvas => canvas.toDataURL('image/png').split(',')[1];
function canvasOf(w, h) { const c = document.createElement('canvas'); c.width = w; c.height = h; const g = c.getContext('2d'); g.imageSmoothingEnabled = false; return [c, g]; }
const fileName = () => $('name').value.trim() || $('title').textContent;

async function saveFrames(note, kind, frames, scale, fps) {
  const r = await api('/api/export', { kind, frames, scale: +scale, fps, name: fileName() });
  $(note).textContent = `Saved ${r.w} × ${r.h} to ${r.path}`;
}
// Buttons that take a while: one at a time, and say what happened.
function slowButton(id, note, work) {
  $(id).onclick = async () => {
    $(id).disabled = true; $(note).textContent = 'Drawing…';
    try { await work(); } catch (e) { $(note).innerHTML = `<span class="err">${escapeHtml(e.message)}</span>`; }
    $(id).disabled = false;
  };
}

async function buildShot(anim) {
  const r = await shotOf(payload(), orbit.yaw, orbit.pitch, anim);
  if (!r.png) throw new Error('There is no art for this beast yet.');
  return r;
}
function setupExports() {
  slowButton('snap', 'exportnote', async () => {
    const r = await buildShot(orbit.anim);
    await saveFrames('exportnote', 'png', [r.frames[orbit.anim ? orbit.frame % r.frames.length : 0]], $('scale').value);
  });
  slowButton('gif', 'exportnote', async () => {
    const anim = orbit.anim || (orbit.anims.includes('idle') ? 'idle' : orbit.anims[0]);
    const r = await buildShot(anim || '');
    await saveFrames('exportnote', 'gif', r.frames, $('scale').value, r.fps);
  });
  slowButton('spin', 'exportnote', async () => {
    const monster = payload(), shots = [], turns = 16, yaw = orbit.yaw, pitch = orbit.pitch;
    for (let i = 0; i < turns; i++) {
      $('exportnote').textContent = `Drawing angle ${i + 1} of ${turns}…`;
      const r = await shotOf(monster, yaw + i * 360 / turns, pitch, '');
      if (!r.png) throw new Error('There is no art for this beast yet.');
      shots.push({ img: await loadImage(r.png), x: r.x, y: r.y });
    }
    // every angle stands on the same spot, so the beast turns instead of sliding about
    const x0 = Math.min(...shots.map(s => s.x)), y0 = Math.min(...shots.map(s => s.y));
    const w = Math.max(...shots.map(s => s.x + s.img.width)) - x0, h = Math.max(...shots.map(s => s.y + s.img.height)) - y0;
    const frames = shots.map(s => { const [c, g] = canvasOf(w, h); g.drawImage(s.img, s.x - x0, s.y - y0); return pngOf(c); });
    await saveFrames('exportnote', 'gif', frames, $('scale').value, 7);
  });
  for (const b of document.querySelectorAll('.open-exports')) b.onclick = () => api('/api/open-exports', {});
}

// ------------------------------------------------------------ photo mode

const BEAST_SIZES = { '1.35': 'Huge', '1.8': 'Colossal', '2.4': 'Giant' };
const photo = { bg: 'courtyard', light: 'day', anim: '', frame: 0, play: true, yaw: -30, pitch: 15, zoom: 1, shape: 1.5,
  flip: false, shadow: true, person: false, size: 1.35, dx: 0, dy: 0, shot: null, imgs: [], anims: [], timer: 0, busy: false, again: false, person_img: null };

function scatter(seed) { return () => (seed = (seed * 16807) % 2147483647) / 2147483647; }
function sky(g, w, h, ...stops) {
  const grad = g.createLinearGradient(0, 0, 0, h);
  stops.forEach((c, i) => grad.addColorStop(i / Math.max(1, stops.length - 1), c));
  g.fillStyle = grad; g.fillRect(0, 0, w, h);
}
function hills(g, w, base, height, colour, seed) {
  const r = scatter(seed);
  g.fillStyle = colour; g.beginPath(); g.moveTo(0, base);
  for (let x = 0; x <= w + 40; x += 40) g.lineTo(x, base - height * (.3 + .7 * r()));
  g.lineTo(w, base); g.fill();
}
function floor(g, w, h, y, a, b, tile) {
  g.fillStyle = a; g.fillRect(0, y, w, h - y);
  g.fillStyle = b;
  for (let row = 0, yy = y; yy < h; row++, yy += tile / 2) {
    g.fillRect(0, yy, w, 1);
    for (let x = (row % 2) * tile / 2; x < w; x += tile) g.fillRect(Math.round(x), yy, 1, tile / 2);
  }
}
function dots(g, w, h, n, colour, seed, size = 1) {
  const r = scatter(seed); g.fillStyle = colour;
  for (let i = 0; i < n; i++) g.fillRect(Math.floor(r() * w), Math.floor(r() * h), size, size);
}
// Scenes drawn in code. `ground` is where the beast's feet stand.
const SCENES = {
  clear: ['Clear (no background)', () => {}],
  courtyard: ['Temple courtyard', (g, w, h, ground) => {
    const wall = Math.round(ground - h * .2);
    sky(g, w, wall, '#8fb6c9', '#e8d8b4');
    hills(g, w, wall, h * .3, '#7e9486', 7);
    g.fillStyle = '#8d3b2c'; g.fillRect(0, wall - 26, w, 26 + 4);
    g.fillStyle = '#3c3f46'; g.fillRect(0, wall - 32, w, 7);
    for (let x = 0; x < w; x += 8) g.fillRect(x, wall - 35, 4, 3);
    g.fillStyle = '#c9963f'; for (let x = 20; x < w; x += 70) g.fillRect(x, wall - 26, 5, 30);
    floor(g, w, h, wall + 4, '#a89c88', '#8f8371', 32);
  }],
  night: ['Moonlit night', (g, w, h, ground) => {
    sky(g, w, ground, '#0b1030', '#2a3566');
    dots(g, w, ground * .8, w / 3, '#dfe6ff', 11);
    g.fillStyle = '#f4f1d8'; g.beginPath(); g.arc(w * .82, h * .18, Math.max(8, h * .07), 0, 7); g.fill();
    hills(g, w, ground, h * .28, '#141a38', 3);
    floor(g, w, h, Math.round(ground - 6), '#242a3f', '#1b2032', 32);
  }],
  sunset: ['Mountain sunset', (g, w, h, ground) => {
    sky(g, w, ground, '#4b2a63', '#c8553d', '#f6b35a');
    g.fillStyle = '#ffe2a0'; g.beginPath(); g.arc(w * .28, ground - h * .2, Math.max(10, h * .1), 0, 7); g.fill();
    hills(g, w, ground, h * .42, '#6b3656', 19);
    hills(g, w, ground, h * .22, '#3d2440', 23);
    g.fillStyle = '#2c1a2b'; g.fillRect(0, ground - 4, w, h);
  }],
  bamboo: ['Bamboo grove', (g, w, h, ground) => {
    sky(g, w, h, '#1f3a2a', '#5f8a55');
    const r = scatter(5);
    for (let i = 0; i < w / 14; i++) {
      const x = Math.floor(r() * w), t = 3 + Math.floor(r() * 4), shade = r() < .5 ? '#2f5a37' : '#44743f';
      g.fillStyle = shade; g.fillRect(x, 0, t, ground);
      g.fillStyle = '#8fb36a'; for (let y = r() * 30; y < ground; y += 34) g.fillRect(x - 1, Math.round(y), t + 2, 2);
    }
    g.fillStyle = '#35492c'; g.fillRect(0, ground - 5, w, h); dots(g, w, h, w / 2, '#35492c', 9, 2);
  }],
  snow: ['Snowfield', (g, w, h, ground) => {
    sky(g, w, ground, '#7d93ad', '#dbe6ef');
    hills(g, w, ground, h * .4, '#a8bbcd', 13);
    g.fillStyle = '#eef3f7'; g.fillRect(0, ground - 5, w, h);
    dots(g, w, h, w, '#ffffff', 31, 2);
  }],
  cave: ['Cave', (g, w, h, ground) => {
    sky(g, w, h, '#120d10', '#2a1f22');
    const r = scatter(41); g.fillStyle = '#0b080a';
    for (let x = 0; x < w; x += 18) { const d = 8 + r() * h * .22; g.beginPath(); g.moveTo(x, 0); g.lineTo(x + 18, 0); g.lineTo(x + 9, d); g.fill(); }
    floor(g, w, h, Math.round(ground - 6), '#3a2c29', '#2c211f', 40);
    dots(g, w, h, w / 8, '#e8c35a', 43);
  }],
  parchment: ['Old scroll', (g, w, h) => {
    g.fillStyle = '#e8d9b5'; g.fillRect(0, 0, w, h); dots(g, w, h, w * 2, '#d6c39a', 17);
    g.strokeStyle = '#8c6239'; g.lineWidth = 2; g.strokeRect(6, 6, w - 12, h - 12);
  }],
  plain: ['Dark', (g, w, h) => sky(g, w, h, '#3b4434', '#222820')],
};
// Lighting tints the figures, not the scene.
const LIGHTS = {
  day: ['Daylight', null], dusk: ['Dusk', ['rgba(255,150,60,.34)', 'rgba(90,30,110,.34)']],
  night: ['Moonlight', ['rgba(90,130,255,.30)', 'rgba(10,15,60,.55)']], ember: ['Firelight', ['rgba(60,10,0,.30)', 'rgba(255,130,20,.45)']],
  frost: ['Frost', ['rgba(220,245,255,.38)', 'rgba(60,130,200,.25)']], jade: ['Jade glow', ['rgba(120,255,180,.30)', 'rgba(20,110,80,.35)']],
  shadow: ['Silhouette', ['rgba(12,8,14,.93)', 'rgba(12,8,14,.93)']],
};

function composePhoto(frame) {
  const img = photo.imgs[frame % photo.imgs.length], shot = photo.shot;
  // with someone to compare against, the beast is drawn at the size the game draws it
  const s = photo.person ? photo.size : 1;
  const bw = img.width * s, bh = img.height * s;
  const w = Math.round(Math.max(240, bw * 1.5 + (photo.person ? 70 : 0), bh * 1.45 * photo.shape) / photo.zoom);
  const h = Math.round(w / photo.shape);
  const fx = Math.round(w / 2 + photo.dx), fy = Math.round(h * .82 + photo.dy);
  const [c, g] = canvasOf(w, h);
  SCENES[photo.bg][1](g, w, h, fy);
  const left = Math.round(shot.x * s), top = Math.round(shot.y * s);
  const personAt = fx + Math.min(photo.flip ? -(left + bw) : left, 0) - 26;
  const [f, fg] = canvasOf(w, h);
  fg.save(); fg.translate(fx, fy); if (photo.flip) fg.scale(-1, 1); fg.drawImage(img, left, top, Math.round(bw), Math.round(bh)); fg.restore();
  if (photo.person && photo.person_img) fg.drawImage(photo.person_img, personAt, fy - 46);
  const tint = LIGHTS[photo.light][1];
  if (tint) {
    const grad = fg.createLinearGradient(0, fy + top, 0, fy);
    grad.addColorStop(0, tint[0]); grad.addColorStop(1, tint[1]);
    fg.globalCompositeOperation = 'source-atop'; fg.fillStyle = grad; fg.fillRect(0, 0, w, h);
  }
  if (photo.shadow && photo.bg !== 'clear') {
    g.fillStyle = 'rgba(0,0,0,.32)';
    g.beginPath(); g.ellipse(fx, fy - 2, bw * .36, Math.max(4, bw * .07), 0, 0, 7); g.fill();
    if (photo.person) { g.beginPath(); g.ellipse(personAt + 16, fy - 1, 10, 3, 0, 0, 7); g.fill(); }
  }
  g.drawImage(f, 0, 0);
  return c;
}

function paintPhoto() {
  if (!photo.shot) return;
  const c = composePhoto(photo.frame), view = $('photo-canvas'), box = view.parentElement;
  view.width = c.width; view.height = c.height;
  view.getContext('2d').drawImage(c, 0, 0);
  const k = Math.min((box.clientWidth - 8) / c.width, (box.clientHeight - 8) / c.height);
  view.style.width = c.width * k + 'px'; view.style.height = c.height * k + 'px';
}
function playPhoto() {
  clearInterval(photo.timer); photo.timer = 0;
  if (photo.play && photo.imgs.length > 1) photo.timer = setInterval(() => { photo.frame = (photo.frame + 1) % photo.imgs.length; $('photo-frame').value = photo.frame; paintPhoto(); }, 1000 / photo.shot.fps);
  paintPhoto();
}
async function fetchPhoto() {
  if (photo.busy) { photo.again = true; return; }
  photo.busy = true;
  do {
    photo.again = false;
    try {
      $('photo-note').textContent = 'Drawing…';
      const r = await shotOf(payload(), photo.yaw, photo.pitch, photo.anim);
      if (!r.png) throw new Error('There is no art for this beast yet.');
      const imgs = [];
      for (const png of r.frames) imgs.push(await loadImage(png));
      photo.shot = r; photo.imgs = imgs; photo.frame = 0;
      if (photo.anims.join() !== r.anims.join()) { photo.anims = r.anims; drawPhotoControls(); }
      $('photo-frame').max = imgs.length - 1; $('photo-frame').value = 0; $('photo-frame').disabled = imgs.length < 2;
      $('photo-note').textContent = 'Drag the picture to move the beast, and use the wheel to zoom.';
      playPhoto();
    } catch (e) { $('photo-note').innerHTML = `<span class="err">${escapeHtml(e.message)}</span>`; }
  } while (photo.again);
  photo.busy = false;
}
let photoWait = 0;
function refetchPhoto() { clearTimeout(photoWait); photoWait = setTimeout(fetchPhoto, 200); }

function slider(label, value, min, max, step, oninput, id) {
  const r = el('input', { type: 'range', min, max, step, value });
  if (id) r.id = id;
  r.oninput = () => oninput(parseFloat(r.value));
  return row(label, r);
}
function tick(label, key) {
  const c = el('input', { type: 'checkbox', checked: photo[key] });
  c.onchange = () => { photo[key] = c.checked; playPhoto(); };
  return el('label', { className: 'toggle' }, c, ' ' + label);
}
function drawPhotoControls() {
  const box = $('photo-controls'); box.innerHTML = '';
  const choice = (table, value, set) => select(Object.entries(table).map(([id, v]) => ({ id, label: v[0] })), value, v => { set(v); paintPhoto(); });
  box.append(el('h3', { textContent: 'Scene' }),
    row('Backdrop', choice(SCENES, photo.bg, v => photo.bg = v)),
    row('Light', choice(LIGHTS, photo.light, v => photo.light = v)),
    row('Shape', select([{ id: 1.5, label: 'Wide' }, { id: 1, label: 'Square' }, { id: .6667, label: 'Tall' }], photo.shape, v => { photo.shape = +v; paintPhoto(); })));
  box.append(el('h3', { textContent: 'Pose' }),
    row('Pose', select([{ id: '', label: 'Standing' }].concat(photo.anims.map(a => ({ id: a, label: a.replace('_', ' ') }))), photo.anim, v => { photo.anim = v; fetchPhoto(); })),
    slider('Moment', photo.frame, 0, Math.max(0, photo.imgs.length - 1), 1, v => { photo.frame = v; photo.play = false; $('photo-play').checked = false; playPhoto(); }, 'photo-frame'),
    slider('Turn', photo.yaw, -180, 180, 5, v => { photo.yaw = v; refetchPhoto(); }),
    slider('Look down', photo.pitch, 0, 85, 1, v => { photo.pitch = v; refetchPhoto(); }),
    slider('Zoom', Math.log2(photo.zoom), -1, 2, .05, v => { photo.zoom = Math.pow(2, v); paintPhoto(); }, 'photo-zoom'));
  const play = tick('Play the pose', 'play'); play.firstChild.id = 'photo-play';
  box.append(el('div', { className: 'actions' }, play, tick('Mirror', 'flip'), tick('Shadow', 'shadow')));
  box.append(el('h3', { textContent: 'How big is it?' }), el('div', { className: 'actions' }, tick('Stand a disciple beside it', 'person')),
    row('Beast size', select(Object.entries(BEAST_SIZES).map(([id, label]) => ({ id, label })), photo.size, v => { photo.size = +v; paintPhoto(); })));
  const reset = el('button', { textContent: 'Centre the shot' });
  reset.onclick = () => { photo.dx = photo.dy = 0; photo.zoom = 1; drawPhotoControls(); paintPhoto(); };
  box.append(el('div', { className: 'actions', style: 'margin-top:10px' }, reset));
}
function setupPhoto() {
  photo.person_img = new Image(); photo.person_img.onload = paintPhoto; photo.person_img.src = '/person.png';
  drawPhotoControls();
  const c = $('photo-canvas');
  let drag = null;
  c.onpointerdown = e => { e.preventDefault(); c.setPointerCapture(e.pointerId); drag = { x: e.clientX, y: e.clientY, dx: photo.dx, dy: photo.dy, k: c.width / c.clientWidth }; };
  c.onpointermove = e => { if (!drag) return; photo.dx = drag.dx + (e.clientX - drag.x) * drag.k; photo.dy = drag.dy + (e.clientY - drag.y) * drag.k; paintPhoto(); };
  c.onpointerup = c.onpointercancel = () => drag = null;
  c.addEventListener('wheel', e => {
    e.preventDefault();
    photo.zoom = Math.min(4, Math.max(.5, photo.zoom * (e.deltaY < 0 ? 1.15 : 1 / 1.15)));
    $('photo-zoom').value = Math.log2(photo.zoom); paintPhoto();
  }, { passive: false });
  slowButton('photo-snap', 'photo-note', async () => {
    if (!photo.shot) throw new Error('Nothing to photograph yet.');
    await saveFrames('photo-note', 'png', [pngOf(composePhoto(photo.frame))], $('photo-scale').value);
  });
  slowButton('photo-gif', 'photo-note', async () => {
    if (photo.imgs.length < 2) throw new Error('A standing picture doesn’t move. Pick a pose first.');
    await saveFrames('photo-note', 'gif', photo.imgs.map((_, i) => pngOf(composePhoto(i))), $('photo-scale').value, photo.shot.fps);
  });
  window.addEventListener('resize', paintPhoto);
}

// ------------------------------------------------------------ describing a monster

function describe(m) {
  const name = id => ANIMALS[id]?.name.replace(/^(Great|Sacred) /, '') || id;
  if (!m.chimera) return name(m.animal);
  const c = m.chimera, extra = Object.entries(c.parts || {}).filter(([, v]) => v && v !== c.body || v === 'none');
  let s = `${name(c.body)} body, ${c.head === 'none' ? 'no' : name(c.head)} head`;
  for (const [slot, v] of extra) {
    const part = slot.replace('extra_', 'extra ');
    s += v === 'none' ? `, no ${part}` : `, ${name(v)} ${part}`;
  }
  return s;
}
const lineage = m => m.parents ? `Generation ${m.generation}: ${m.parents[0]} × ${m.parents[1]}` : '';
async function portrait(m) {
  const r = await api('/api/preview', { monster: m, facing: 'battle' });
  return r.png ? 'data:image/png;base64,' + r.png : '';
}
function button(text, onclick, cls = '') { const b = el('button', { textContent: text, className: cls }); b.onclick = onclick; return b; }
function openInBuilder(m) { loadMonster(m); showMode('build'); }

async function copyCode(monster, note) {
  try {
    const { code } = await api('/api/code', { monster });
    $('pastecode').value = code;
    let said = 'Code copied. A friend pastes it into their Builder.';
    try { await navigator.clipboard.writeText(code); } catch { said = 'Your browser would not copy it. The code is in the box under Share code.'; }
    $(note).textContent = said;
  } catch (e) { $(note).innerHTML = `<span class="err">${escapeHtml(e.message)}</span>`; }
}

// ------------------------------------------------------------ breeding

let saved = [], bench = null;
const chosen = { a: 'bench', b: '' };
const parentFor = id => id === 'bench' ? bench : saved.find(m => m.id === id);

async function drawParents() {
  bench = payload();
  saved = await api('/api/library');
  const options = [{ id: 'bench', label: `On the bench: ${bench.name || describe(bench)}` }]
    .concat(saved.map(m => ({ id: m.id, label: `${m.name || '(unnamed)'} · ${describe(m)}` })));
  if (!options.some(o => o.id === chosen.a)) chosen.a = 'bench';
  if (!options.some(o => o.id === chosen.b) || !chosen.b) chosen.b = (saved.find(m => m.id !== chosen.a && !(chosen.a === 'bench' && m.id === bench.id)) || {}).id || 'bench';
  for (const side of ['a', 'b']) {
    const s = $('parent-' + side); s.innerHTML = '';
    for (const o of options) s.append(el('option', { value: o.id, textContent: o.label, selected: o.id === chosen[side] }));
    s.onchange = () => { chosen[side] = s.value; drawParent(side); };
    drawParent(side);
  }
  if (!saved.length) $('breed-note').textContent = 'Save a monster or two in Build first, so there is someone to breed with.';
}
async function drawParent(side) {
  const id = chosen[side], box = $('pic-' + side), m = parentFor(id);
  box.textContent = 'drawing…';
  try {
    const src = id === 'bench' ? await portrait(m) : '/api/thumb/' + id + '?v=' + Date.now();
    if (chosen[side] !== id) return;
    box.innerHTML = ''; box.append(el('img', { src, alt: describe(m) }));
  } catch (e) { box.textContent = e.message; }
}

async function keep(child, btn) {
  if (!child.id) child.id = (await api('/api/save', { monster: child })).id;
  btn.textContent = 'Kept'; btn.disabled = true; library();
}
let litterNo = 0;
async function breed() {
  const a = parentFor(chosen.a), b = parentFor(chosen.b), box = $('litter'), no = ++litterNo;
  if (!a || !b) return;
  $('do-breed').disabled = true; $('breed-note').textContent = 'Waiting for the litter…'; box.innerHTML = '';
  try {
    const { litter } = await api('/api/breed', { a, b, count: +$('litter-size').value });
    const cards = litter.map(child => {
      child.name = sillyName();
      const pic = el('div', { className: 'pic', textContent: 'hatching…' });
      const kept = button('Keep', () => keep(child, kept), 'primary');
      const card = el('div', { className: 'card' }, el('b', { textContent: child.name }), pic, el('p', { className: 'note', textContent: describe(child) }));
      if (child.mutation) card.append(el('p', { className: 'note', textContent: '✨ Mutation: ' + child.mutation }));
      card.append(el('div', { className: 'actions' }, kept,
        button('Open in builder', () => openInBuilder(child)),
        button('Breed from this', async () => { await keep(child, kept); chosen.a = child.id; await drawParents(); $('breed').scrollTop = 0; })));
      box.append(card);
      return [child, pic];
    });
    for (const [child, pic] of cards) {
      if (no !== litterNo) return;
      try {
        const src = await portrait(child);
        pic.innerHTML = ''; pic.append(el('img', { src, alt: describe(child) }));
      } catch (e) { pic.textContent = e.message; }
    }
    $('breed-note').textContent = 'Keep the ones you like. The rest are forgotten when you breed again.';
  } catch (e) { $('breed-note').innerHTML = `<span class="err">${escapeHtml(e.message)}</span>`; }
  $('do-breed').disabled = false;
}

// ------------------------------------------------------------ bestiary

async function drawBestiary() {
  saved = await api('/api/library');
  drawGallery();
  const list = await api('/api/checklist'), box = $('checklist'); box.innerHTML = '';
  for (const animal of list) {
    const all = animal.groups.flatMap(g => g.items), got = all.filter(i => i.seen).length;
    const bar = el('div', { className: 'bar' }, el('div'));
    bar.firstChild.style.width = (all.length ? 100 * got / all.length : 0) + '%';
    const d = el('details', { className: 'checklist-group' }, el('summary', {}, el('span', { textContent: animal.name }), bar, el('span', { textContent: `${got} / ${all.length}` })));
    for (const g of animal.groups) {
      d.append(el('h3', { textContent: g.label }));
      d.append(el('div', { className: 'chips' }, ...g.items.map(i => el('span', { textContent: i.label, className: i.seen ? 'seen' : '' }))));
    }
    box.append(d);
  }
}
function drawGallery() {
  const q = $('best-search').value.trim().toLowerCase(), only = $('best-fav').checked, box = $('gallery'); box.innerHTML = '';
  const shown = saved.filter(m => (!only || m.favourite) && (!q || `${m.name} ${describe(m)}`.toLowerCase().includes(q)))
    .sort((a, b) => !!b.favourite - !!a.favourite || (a.name || '').localeCompare(b.name || ''));
  $('best-count').textContent = `${saved.length} monster${saved.length === 1 ? '' : 's'}`;
  if (!shown.length) box.append(el('p', { className: 'note', textContent: saved.length ? 'Nothing matches.' : 'Nothing saved yet. Keep a monster in Build or Breed and it lands here.' }));
  for (const m of shown) {
    const star = button(m.favourite ? '★' : '☆', async () => { m.favourite = !m.favourite; await api('/api/favourite', { id: m.id, on: m.favourite }); if (M.id === m.id) M.favourite = m.favourite; drawGallery(); });
    star.title = 'Favourite';
    const card = el('div', { className: 'card' },
      el('h2', {}, el('span', { textContent: m.name || '(unnamed)' }), star),
      el('div', { className: 'pic' }, el('img', { src: '/api/thumb/' + m.id, loading: 'lazy', alt: describe(m) })),
      el('p', { className: 'note', textContent: describe(m) }));
    if (m.parents) card.append(el('p', { className: 'note', textContent: lineage(m) }));
    const del = button('Delete', async () => {
      if (!confirm(`Delete "${m.name || m.id}"?` + (m.in_game ? ' It is also removed from the game.' : ''))) return;
      await api('/api/delete', { id: m.id, from_game: true }); library(); drawBestiary();
    });
    const code = button('Copy code', async () => { await copyCode(m, 'codenote'); code.textContent = 'Copied'; });
    card.append(el('div', { className: 'actions' }, button('Open', () => openInBuilder(m)),
      button('Breed', () => { chosen.a = m.id; chosen.b = ''; showMode('breed'); }), code, del));
    box.append(card);
  }
}

// ------------------------------------------------------------ modes

let mode = 'build';
function showMode(to) {
  mode = to;
  $('build').hidden = to !== 'build';
  for (const id of ['photo', 'breed', 'bestiary']) $(id).hidden = to !== id;
  for (const id of ['build', 'photo', 'breed', 'bestiary']) $('mode-' + id).className = id === to ? 'sel' : '';
  for (const e of document.querySelectorAll('.build-only')) e.hidden = to !== 'build';
  clearInterval(photo.timer);
  if (to === 'build') { orbit.fit = 0; requestAnimationFrame(paintOrbit); }
  if (to === 'photo') fetchPhoto();
  if (to === 'breed') drawParents();
  if (to === 'bestiary') drawBestiary();
}

function initToy() {
  for (const id of ['build', 'photo', 'breed', 'bestiary']) $('mode-' + id).onclick = () => showMode(id);
  $('namelabel').prepend(lockButton('name'));
  $('undo').onclick = () => step(-1);
  $('redo').onclick = () => step(1);
  document.addEventListener('keydown', e => {
    if (mode !== 'build' || !(e.ctrlKey || e.metaKey) || e.target.matches('input[type=text]')) return;
    const k = e.key.toLowerCase();
    if (k === 'z' || k === 'y') { e.preventDefault(); step(k === 'y' || e.shiftKey ? 1 : -1); }
  });
  $('copycode').onclick = () => copyCode(payload(), 'codenote');
  $('usecode').onclick = async () => {
    try {
      const { monster } = await api('/api/decode', { code: $('pastecode').value });
      monster.game = monster.game || {};
      loadMonster(monster);
      $('codenote').textContent = `Loaded ${monster.name || 'it'}. Save it to keep it.`;
    } catch (e) { $('codenote').innerHTML = `<span class="err">${escapeHtml(e.message)}</span>`; }
  };
  $('do-breed').onclick = breed;
  $('best-search').oninput = drawGallery;
  $('best-fav').onchange = drawGallery;
  setupExports();
  setupPhoto();
  showUndo();
}
