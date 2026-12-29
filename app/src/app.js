'use strict';
/*
 * PetTimer Desktop (Tauri)
 * - タイマー（ポモドーロ / 任意時間）
 * - キャンバスに描くペット（もち / マフラーくん / ふわり / ピコ / サボ）
 * - なでる・振り回すと目が回る・スマホを振ると目が回る
 * - Web Audio のアラーム（事前予約するのでタブが裏でも時間どおり鳴る）
 * - 透明ウィンドウでデスクトップにキャラだけが住む / メニューバー・タスクトレイ
 */

// ============================================================
// 基本設定・ユーティリティ
// ============================================================

const params = new URLSearchParams(location.search);
/** デバッグ用: ?spm=1 で「1分 = 1秒」 */
const SECONDS_PER_MINUTE = Number(params.get('spm') || localStorage.getItem('debugSpm')) || 60;
const WORK_MIN = 25, SHORT_MIN = 5, LONG_MIN = 15, LONG_EVERY = 4;
const STORE_KEY = 'petTimer.v1';
const FONT = '"Hiragino Maru Gothic ProN", "M PLUS Rounded 1c", "Hiragino Sans", system-ui, sans-serif';

const $ = (id) => document.getElementById(id);
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const pick = (arr) => arr[Math.floor(Math.random() * arr.length)];
const nowMs = () => Date.now();
const todayStr = () => new Date().toLocaleDateString('sv-SE');

function fmt(sec) {
  const s = Math.max(0, Math.ceil(sec - 1e-3));
  const hh = Math.floor(s / 3600), mm = Math.floor((s % 3600) / 60), ss = s % 60;
  const p = (n) => String(n).padStart(2, '0');
  return hh > 0 ? `${hh}:${p(mm)}:${p(ss)}` : `${p(mm)}:${p(ss)}`;
}

function parseMinutes(raw) {
  const s = String(raw).trim().replace('：', ':').replace(',', '.');
  if (!s) return null;
  const parts = s.split(':');
  if (parts.length === 2) {
    const m = Number(parts[0]), sec = Number(parts[1]);
    return Number.isFinite(m) && Number.isFinite(sec) ? m + sec / 60 : null;
  }
  const v = Number(s);
  return Number.isFinite(v) ? v : null;
}

const KINDS = {
  work: { icon: '🍅', isBreak: false, color: '#ff8c80' },
  shortBreak: { icon: '☕', isBreak: true, color: '#8cd9bf' },
  longBreak: { icon: '☕', isBreak: true, color: '#8cd9bf' },
  custom: { icon: '⏱', isBreak: false, color: '#ffc36b' },
};

// ============================================================
// キャラクターとセリフ（文字列は i18n.js）
// ============================================================

/** height: 体の高さ / draw(c, mood, t): 描画（原点 = 体の下端中央）。並び順がメニューの順になる */
const CHARACTERS = {
  mochi: { height: 65, draw: drawMochi },
  muffler: { height: 92, draw: drawMuffler },
  fuwari: { height: 84, draw: drawFuwari },
  pico: { height: 88, draw: drawPico },
  sabo: { height: 90, draw: drawSabo },
};

/** 実際に使う言語コード。設定が 'auto' ならシステムの言語に合わせる */
function currentLang() { return state.language === 'auto' ? detectLang() : state.language; }
/** 現在の言語の文字列 */
function msg() { return LOCALES[currentLang()]; }

function line(key, arg) {
  const v = msg().characters[state.character].lines[key];
  const s = Array.isArray(v) ? pick(v) : v;
  return typeof s === 'function' ? s(arg) : s;
}

// ============================================================
// 状態（localStorage に保存）
// ============================================================

const DEFAULT_STATE = {
  kind: null,          // 'work' | 'shortBreak' | 'longBreak' | 'custom' | null
  endAt: 0,            // 実行中の終了予定時刻 (ms)
  remaining: 0,        // 残り秒（一時停止中はこちらが正）
  total: 0,            // セッションの長さ（秒）
  running: false,
  pomodoro: false,
  awaitingNext: false,
  done: 0,
  doneDay: todayStr(),
  character: 'mochi',
  soundOn: true,
  sound: 'chime',
  length: 'until',
  language: 'auto',    // 'auto' | LOCALES のキー
};

const state = (() => {
  try {
    const saved = JSON.parse(localStorage.getItem(STORE_KEY) || 'null');
    const s = { ...DEFAULT_STATE, ...(saved || {}) };
    if (!CHARACTERS[s.character]) s.character = 'mochi';
    if (!LOCALES[s.language]) s.language = 'auto';
    if (s.doneDay !== todayStr()) { s.done = 0; s.doneDay = todayStr(); }
    return s;
  } catch {
    return { ...DEFAULT_STATE };
  }
})();

function save() {
  try { localStorage.setItem(STORE_KEY, JSON.stringify(state)); } catch { /* noop */ }
  onStateChanged();
}

// 実行時だけの状態
const rt = {
  bubble: null,
  bubbleUntil: 0,
  celebrateUntil: 0,
  pettedUntil: 0,
  dizzyUntil: 0,
  lastInteraction: nowMs(),
};

function touch() { rt.lastInteraction = nowMs(); }
function say(text, ms) { rt.bubble = text; rt.bubbleUntil = nowMs() + ms; }
function sayUntilNext(text) { rt.bubble = text; rt.bubbleUntil = Infinity; }

// ============================================================
// アラーム（Web Audio）
// ============================================================

function tone(ctx, out, t, freq, dur, opt = {}) {
  const { type = 'sine', vol = 0.3, attack = 0.006, glideTo = null } = opt;
  const o = ctx.createOscillator();
  const g = ctx.createGain();
  o.type = type;
  o.frequency.setValueAtTime(freq, t);
  if (glideTo) o.frequency.exponentialRampToValueAtTime(glideTo, t + dur);
  g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(vol, t + attack);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  o.connect(g).connect(out);
  o.start(t);
  o.stop(t + dur + 0.05);
}

const SOUNDS = {
  chime: {
    dur: 1.6,
    play: (c, o, t) => [659.25, 523.25, 783.99].forEach((f, i) => tone(c, o, t + i * 0.36, f, 1.1, { vol: 0.3 })),
  },
  bell: {
    dur: 1.8,
    play: (c, o, t) => {
      for (const dt of [0, 0.8]) {
        tone(c, o, t + dt, 880, 1.0, { vol: 0.22 });
        tone(c, o, t + dt, 1760, 0.7, { vol: 0.1 });
        tone(c, o, t + dt, 2637, 0.4, { vol: 0.05 });
      }
    },
  },
  beep: {
    dur: 0.9,
    play: (c, o, t) => { for (let i = 0; i < 4; i++) tone(c, o, t + i * 0.15, 1046.5, 0.08, { type: 'square', vol: 0.1, attack: 0.002 }); },
  },
  marimba: {
    dur: 1.2,
    play: (c, o, t) => [523.25, 659.25, 783.99, 1046.5].forEach((f, i) => {
      tone(c, o, t + i * 0.12, f, 0.6, { vol: 0.3, attack: 0.003 });
      tone(c, o, t + i * 0.12, f * 4, 0.12, { vol: 0.04, attack: 0.002 });
    }),
  },
  clock: {
    dur: 1.0,
    play: (c, o, t) => { for (let i = 0; i < 12; i++) tone(c, o, t + i * 0.07, i % 2 ? 1568 : 1318.5, 0.06, { type: 'triangle', vol: 0.18, attack: 0.002 }); },
  },
  pop: {
    dur: 0.8,
    play: (c, o, t) => { for (let i = 0; i < 3; i++) tone(c, o, t + i * 0.16, 900 - i * 120, 0.12, { vol: 0.35, attack: 0.002, glideTo: 260 }); },
  },
};

const LENGTH_SEC = { once: 0, ten: 10, until: 60 };

const alarm = {
  ctx: null,
  /** 予約済み / 鳴動中の鳴らし枠 { gain, startAt(ms), endAt(ms) } */
  entries: [],
  lastStoppedAt: 0,

  /** ユーザー操作のタイミングで呼ぶ（自動再生制限の解除） */
  unlock() {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    if (!this.ctx) this.ctx = new AC();
    if (this.ctx.state !== 'running') {
      this.ctx.resume().then(() => rescheduleAlarm()).catch(() => {});
    }
  },

  get ready() { return !!this.ctx && this.ctx.state === 'running'; },

  /** atMs の時刻に鳴るよう、オーディオ時計に予約する */
  schedule(atMs) {
    this.cancelPending();
    if (!state.soundOn || !this.ready) return;
    const ctx = this.ctx;
    const sound = SOUNDS[state.sound] || SOUNDS.chime;
    const delay = Math.max(0, (atMs - nowMs()) / 1000);
    const t0 = ctx.currentTime + delay;
    const span = LENGTH_SEC[state.length] ?? 60;
    const gain = ctx.createGain();
    gain.connect(ctx.destination);
    const period = sound.dur + 0.5;
    let t = t0;
    do { sound.play(ctx, gain, t); t += period; } while (t < t0 + span - sound.dur);
    this.entries.push({ gain, startAt: atMs, endAt: atMs + Math.max(span, sound.dur) * 1000 });
  },

  ringNow() {
    if (!state.soundOn) return;
    if (!this.ready) this.unlock();
    if (!this.ready) return;
    const keep = this.entries.filter((e) => e.startAt > nowMs());
    this.entries = this.entries.filter((e) => !keep.includes(e));
    this.schedule(nowMs());
    this.entries.push(...keep);
  },

  hasEntryNear(ms) { return this.entries.some((e) => Math.abs(e.startAt - ms) < 1500); },

  /** まだ鳴っていない予約を取り消す */
  cancelPending() {
    const t = nowMs() + 30;
    this.entries = this.entries.filter((e) => {
      if (e.startAt > t) { e.gain.disconnect(); return false; }
      return true;
    });
  },

  /** 鳴っている音を止める */
  stopRinging() {
    const t = nowMs() + 30;
    let stopped = false;
    this.entries = this.entries.filter((e) => {
      if (e.startAt <= t) { e.gain.disconnect(); stopped = true; return false; }
      return true;
    });
    if (stopped) this.lastStoppedAt = nowMs();
    if (navigator.vibrate) navigator.vibrate(0);
  },

  isRinging(t = nowMs()) {
    this.entries = this.entries.filter((e) => e.endAt > t || e.startAt > t);
    return this.entries.some((e) => e.startAt <= t && t < e.endAt);
  },

  preview(key) {
    this.unlock();
    if (!this.ready) return;
    const g = this.ctx.createGain();
    g.connect(this.ctx.destination);
    (SOUNDS[key] || SOUNDS.chime).play(this.ctx, g, this.ctx.currentTime + 0.02);
  },
};

/** 実行中なら終了時刻にアラームを予約し直す */
function rescheduleAlarm() {
  alarm.cancelPending();
  if (state.kind && state.running && state.endAt > nowMs()) alarm.schedule(state.endAt);
}

// ============================================================
// タイマー
// ============================================================

function startSession(kind, seconds, from = nowMs()) {
  state.kind = kind;
  state.total = seconds;
  state.endAt = from + seconds * 1000;
  state.remaining = Math.max(0, (state.endAt - nowMs()) / 1000);
  state.running = true;
  touch();
  alarm.schedule(state.endAt);
  save();
}

function startPomodoro() {
  alarm.stopRinging();
  state.pomodoro = true;
  state.awaitingNext = false;
  startSession('work', WORK_MIN * SECONDS_PER_MINUTE);
  say(line('startWork'), 4000);
}

function startCustom(minutes) {
  alarm.stopRinging();
  state.pomodoro = false;
  state.awaitingNext = false;
  startSession('custom', minutes * SECONDS_PER_MINUTE);
  say(line('startCustom', fmt(minutes * 60)), 4000);
}

function pause() {
  if (!state.running) return;
  state.remaining = Math.max(0, (state.endAt - nowMs()) / 1000);
  state.running = false;
  alarm.cancelPending();
  touch();
  say(line('pause'), 3000);
  save();
}

function resume() {
  if (state.running || !state.kind || state.remaining <= 0) return;
  state.endAt = nowMs() + state.remaining * 1000;
  state.running = true;
  alarm.schedule(state.endAt);
  touch();
  say(line('resume'), 2000);
  save();
}

function toggle() {
  if (state.running) pause();
  else if (state.kind) resume();
  else startPomodoro();
}

function stop() {
  alarm.cancelPending();
  alarm.stopRinging();
  Object.assign(state, { kind: null, endAt: 0, remaining: 0, total: 0, running: false, pomodoro: false, awaitingNext: false });
  touch();
  say(line('stop'), 3000);
  save();
}

function skip() {
  if (!state.kind) return;
  alarm.cancelPending();
  complete(false);
}

function complete(countAsDone) {
  const finished = state.kind;
  if (!finished) return;
  const endedAt = countAsDone ? state.endAt : nowMs();
  state.running = false;
  state.remaining = 0;
  touch();

  if (countAsDone) {
    rt.celebrateUntil = nowMs() + 5000;
    onFinished(finished, endedAt);
  }

  if (!state.pomodoro) {
    state.kind = null;
    state.total = 0;
    sayUntilNext(line('timeUp'));
  } else if (finished === 'work') {
    if (countAsDone) {
      if (state.doneDay !== todayStr()) { state.done = 0; state.doneDay = todayStr(); }
      state.done += 1;
    }
    const isLong = state.done > 0 && state.done % LONG_EVERY === 0;
    startSession(isLong ? 'longBreak' : 'shortBreak', (isLong ? LONG_MIN : SHORT_MIN) * SECONDS_PER_MINUTE,
      countAsDone ? Math.max(endedAt, nowMs() - 60_000) : nowMs());
    say(line(isLong ? 'longBreak' : 'shortBreak'), 6000);
  } else {
    state.kind = null;
    state.total = 0;
    state.awaitingNext = true;
    sayUntilNext(line('breakOver'));
  }
  save();
}

function onFinished(kind, endedAt) {
  // 予約が効いていなかった（端末スリープなど）ときはその場で鳴らす
  if (!alarm.hasEntryNear(endedAt)) alarm.ringNow();
  if (navigator.vibrate) navigator.vibrate([300, 150, 300, 150, 300]);
}

function tick() {
  const t = nowMs();
  if (rt.bubble && t > rt.bubbleUntil) rt.bubble = null;
  if (state.running) {
    state.remaining = Math.max(0, (state.endAt - t) / 1000);
    if (state.remaining <= 0) complete(true);
  }
  updateUI();
}

function mood(t = nowMs()) {
  if (t < rt.dizzyUntil) return 'dizzy';
  if (t < rt.celebrateUntil) return 'celebrating';
  if (t < rt.pettedUntil) return 'petted';
  if (state.kind) {
    if (!state.running) return 'paused';
    return KINDS[state.kind].isBreak ? 'resting' : 'working';
  }
  if (t - rt.lastInteraction > 120_000) return 'sleepy';
  return 'idle';
}

function petPet() {
  touch();
  rt.pettedUntil = nowMs() + 1500;
  if (!rt.bubble || nowMs() > rt.bubbleUntil) say(line('pet'), 1500);
}

// ============================================================
// ペットの描画
// ============================================================

const MOCHI_BODY = [
  '....oo....oo....',
  '...obbo..obbo...',
  '...obbboobbbo...',
  '..obbbbbbbbbbo..',
  '.obbbbbbbbbbbbo.',
  '.obbbbbbbbbbbbo.',
  'obbbbbbbbbbbbbbo',
  'obbbbbbbbbbbbbbo',
  'obbbbbbbbbbbbbbo',
  'obbbbbbbbbbbbbbo',
  '.obbbbbbbbbbbbo.',
  '..obbbbbbbbbbo..',
  '...oooooooooo...',
];
const MOCHI_COLORS = {
  o: '#3b293b', b: '#ffe3b3', w: '#ffffff', e: '#2b1f29', c: '#ff99a3', m: '#8a3b4a', t: '#f26b7a',
};

function mochiGrid(eyes, mouth) {
  const g = MOCHI_BODY.map((r) => r.split(''));
  const set = (r, c, ch) => { g[r][c] = ch; };
  set(3, 4, 'w'); set(3, 5, 'w'); set(4, 3, 'w');
  switch (eyes) {
    case 'open': for (const c of [4, 11]) { set(6, c, 'e'); set(7, c, 'e'); } break;
    case 'closed': for (const c of [4, 5, 10, 11]) set(7, c, 'e'); break;
    case 'happy':
      set(6, 4, 'e'); set(7, 3, 'e'); set(7, 5, 'e');
      set(6, 11, 'e'); set(7, 10, 'e'); set(7, 12, 'e');
      break;
    case 'focused':
      for (const c of [3, 4, 11, 12]) set(5, c, 'o');
      for (const c of [4, 11]) { set(7, c, 'e'); set(8, c, 'e'); }
      break;
    default: break; // none
  }
  for (const c of [2, 3, 12, 13]) set(8, c, 'c');
  switch (mouth) {
    case 'smile': set(9, 6, 'm'); set(10, 7, 'm'); set(10, 8, 'm'); set(9, 9, 'm'); break;
    case 'open': set(9, 7, 'm'); set(9, 8, 'm'); set(10, 7, 't'); set(10, 8, 't'); break;
    default: set(9, 7, 'm'); set(9, 8, 'm'); break;
  }
  return g;
}

const mochiCache = new Map();
function mochiFor(m, t) {
  const blink = (t % 4) < 0.14;
  let key;
  switch (m) {
    case 'idle': key = [blink ? 'closed' : 'open', 'smile']; break;
    case 'paused': key = [blink ? 'closed' : 'open', 'flat']; break;
    case 'working': key = [blink ? 'closed' : 'focused', 'flat']; break;
    case 'resting': case 'sleepy': key = ['closed', 'flat']; break;
    case 'celebrating': key = ['happy', 'open']; break;
    case 'petted': key = ['happy', 'smile']; break;
    case 'dizzy': key = ['none', 'open']; break;
    default: key = ['open', 'smile'];
  }
  const k = key.join('/');
  if (!mochiCache.has(k)) mochiCache.set(k, mochiGrid(key[0], key[1]));
  return mochiCache.get(k);
}

function spiral(c, cx, cy, radius, rotation, turns = 2.5) {
  c.beginPath();
  const steps = 60;
  for (let i = 0; i <= steps; i++) {
    const f = i / steps;
    const a = f * turns * Math.PI * 2 + rotation;
    const r = radius * f;
    const x = cx + r * Math.cos(a), y = cy + r * Math.sin(a);
    if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
  }
}

/** もち: 原点 = 体の下端中央 */
function drawMochi(c, m, t) {
  const P = 5;
  const grid = mochiFor(m, t);
  c.save();
  c.translate(-40, -65);
  for (let r = 0; r < grid.length; r++) {
    for (let col = 0; col < grid[r].length; col++) {
      const color = MOCHI_COLORS[grid[r][col]];
      if (!color) continue;
      c.fillStyle = color;
      c.fillRect(col * P, r * P, P + 0.4, P + 0.4);
    }
  }
  if (m === 'dizzy') {
    c.strokeStyle = MOCHI_COLORS.e;
    c.lineWidth = 1.6;
    c.lineCap = 'round';
    for (const [col, dir] of [[4, 1], [11, -1]]) {
      spiral(c, (col + 0.5) * P, 7 * P, 6.5, t * 9 * dir);
      c.stroke();
    }
  }
  c.restore();
}

function ellipse(c, x, y, w, h, color) {
  c.beginPath();
  c.ellipse(x + w / 2, y + h / 2, w / 2, h / 2, 0, 0, Math.PI * 2);
  if (color) { c.fillStyle = color; c.fill(); }
}
function roundRect(c, x, y, w, h, r, color) {
  c.beginPath();
  c.moveTo(x + r, y);
  c.arcTo(x + w, y, x + w, y + h, r);
  c.arcTo(x + w, y + h, x, y + h, r);
  c.arcTo(x, y + h, x, y, r);
  c.arcTo(x, y, x + w, y, r);
  c.closePath();
  if (color) { c.fillStyle = color; c.fill(); }
}
function strokeLine(c, pts, width, color) {
  c.beginPath();
  pts.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y)));
  c.lineWidth = width;
  c.strokeStyle = color;
  c.lineCap = 'round';
  c.lineJoin = 'round';
  c.stroke();
}

/** マフラーくん: 原点 = 体の下端中央 */
function drawMuffler(c, m, t) {
  const ink = '#29262f', skin = '#f5f2e8', body = '#2b2936', belly = '#dbd6c9';
  const scarf = '#8c7ac7', scarfDark = '#7361ad';
  c.save();
  c.translate(-45, -91);

  // 体
  const step = m === 'working' ? Math.sin(t * 7) * 1.2 : 0;
  ellipse(c, 30, 83 - step, 13, 7, body);
  ellipse(c, 47, 83 + step, 13, 7, body);
  roundRect(c, 28, 58, 34, 29, 12, body);
  ellipse(c, 34, 68, 22, 16, belly);
  const wave = m === 'celebrating' ? -Math.abs(Math.sin(t * 7)) * 10 : 0;
  ellipse(c, 21, 72 + wave, 8, 8, belly);
  ellipse(c, 61, 72 + wave, 8, 8, belly);

  // 頭
  c.save();
  if (m === 'resting' || m === 'sleepy') {
    c.translate(45, 60);
    c.rotate(((7 + Math.sin(t * 1.6) * 1.5) * Math.PI) / 180);
    c.translate(-45, -60);
  }
  const cx = 45, cy = 31, r = 30;
  c.beginPath();
  c.arc(cx, cy, r, 0, Math.PI * 2);
  c.fillStyle = skin;
  c.fill();
  c.lineWidth = 1.2;
  c.strokeStyle = 'rgba(41,38,47,.85)';
  c.stroke();

  const blink = (t % 5) < 0.12;
  let look = 0;
  if (m === 'idle') { const s = Math.sin(t * 0.45); look = s > 0.8 ? 2 : s < -0.8 ? -2 : 0; }
  else if (m === 'petted') look = 2.5;
  else if (m === 'paused') look = -2;

  // 眉
  const tilt = m === 'working' ? 2.5 : 0;
  for (const side of [-1, 1]) {
    strokeLine(c, [[cx + side * 19, cy - 8], [cx + side * 7, cy - 8 + tilt]], 1.8, ink);
  }

  // 目
  const closed = blink || m === 'resting' || m === 'sleepy';
  for (const side of [-1, 1]) {
    const ex = cx + side * 13, ey = cy + 1;
    if (m === 'dizzy') {
      ellipse(c, ex - 6.5, ey - 6.5, 13, 13, '#fff');
      spiral(c, ex, ey, 6, t * 9 * side);
      c.lineWidth = 1.3; c.strokeStyle = ink; c.lineCap = 'round'; c.stroke();
    } else if (closed) {
      strokeLine(c, [[ex - 5, ey + 1], [ex + 5, ey + 1]], 1.6, ink);
    } else {
      const h = m === 'working' ? 3.5 : 5;
      ellipse(c, ex - 6, ey - h / 2, 12, h, '#fff');
      c.lineWidth = 1; c.strokeStyle = ink; c.stroke();
      ellipse(c, ex - 2.3 + look, ey - 2.3, 4.6, 4.6, ink);
      strokeLine(c, [[ex - 6.5, ey - h / 2], [ex + 6.5, ey - h / 2]], 2, ink);
    }
  }

  // 照れ
  if (m === 'petted' || m === 'celebrating') {
    ellipse(c, cx - 24, cy + 6, 9, 4.5, 'rgba(255,166,179,.6)');
    ellipse(c, cx + 15, cy + 6, 9, 4.5, 'rgba(255,166,179,.6)');
  }

  // 鼻
  strokeLine(c, [[cx + 1, cy - 1], [cx - 3, cy + 9], [cx + 3, cy + 9]], 1.5, ink);

  // 口
  const my = cy + 17;
  c.beginPath();
  if (m === 'celebrating') {
    ellipse(c, cx - 3, my - 3, 6, 5, ink);
  } else {
    if (m === 'petted' || m === 'dizzy') {
      c.moveTo(cx - 6, my);
      c.quadraticCurveTo(cx - 3, my - 2.5, cx, my);
      c.quadraticCurveTo(cx + 3, my + 2.5, cx + 6, my);
    } else if (m === 'resting' || m === 'sleepy' || m === 'paused') {
      c.moveTo(cx - 4, my);
      c.lineTo(cx + 4, my);
    } else {
      c.moveTo(cx - 7, my + 2);
      c.quadraticCurveTo(cx, my - 4, cx + 7, my + 2);
    }
    c.lineWidth = 1.8; c.strokeStyle = ink; c.lineCap = 'round'; c.stroke();
  }
  c.restore();

  // マフラー
  const sway = Math.sin(t * 2.2) * 2;
  c.beginPath();
  c.moveTo(52, 63); c.lineTo(60, 63); c.lineTo(70 + sway, 78); c.lineTo(63 + sway, 80); c.closePath();
  c.fillStyle = scarfDark; c.fill();
  roundRect(c, 26, 58, 38, 9, 4.5, scarf);
  c.restore();
}

/** 閉じた目・にっこり目の弧。up = 1 で ◡（寝顔）、-1 で ◠（笑顔） */
function eyeArc(c, x, y, halfWidth, up, width, color) {
  c.beginPath();
  c.moveTo(x - halfWidth, y - up * 1.5);
  c.quadraticCurveTo(x, y + up * 3.5, x + halfWidth, y - up * 1.5);
  c.lineWidth = width;
  c.strokeStyle = color;
  c.lineCap = 'round';
  c.stroke();
}

/** もにょもにょした口 */
function wavyMouth(c, x, y, halfWidth, width, color) {
  c.beginPath();
  c.moveTo(x - halfWidth, y);
  c.quadraticCurveTo(x - halfWidth / 2, y - 3, x, y);
  c.quadraticCurveTo(x + halfWidth / 2, y + 3, x + halfWidth, y);
  c.lineWidth = width;
  c.strokeStyle = color;
  c.lineCap = 'round';
  c.stroke();
}

/** ふわり（おばけ）: 原点 = 体の下端中央。こわがりで、いつも少し浮いている */
function drawFuwari(c, m, t) {
  const ink = '#3d4066', skin = '#f2f3ff', shade = '#d9defa', edge = '#949cd1';
  const asleep = m === 'resting' || m === 'sleepy';
  const cx = 45, eyeY = 36;
  c.save();
  c.translate(-45, -84);
  // 寝ているときは低く、起きているときはふわふわ浮く
  c.translate(0, asleep ? 0 : -3 + Math.sin(t * 1.7) * 2.5);
  // 一時停止中は消えかける
  if (m === 'paused') c.globalAlpha = 0.72 + Math.sin(t * 1.5) * 0.12;

  // 体（すそがひらひらする）
  const wave = (x) => 74 + Math.sin(x * 0.42 + t * 3) * 3;
  c.beginPath();
  c.moveTo(16, 74);
  c.lineTo(16, 38);
  c.arc(cx, 38, 29, Math.PI, 0);
  c.lineTo(74, wave(74));
  for (let x = 72; x >= 16; x -= 2) c.lineTo(x, wave(x));
  c.closePath();
  c.fillStyle = skin;
  c.fill();
  c.shadowColor = 'transparent';
  c.save();
  c.clip();
  c.fillStyle = shade;
  c.fillRect(10, 64, 70, 20);
  c.restore();
  c.lineWidth = 1.6;
  c.strokeStyle = edge;
  c.lineJoin = 'round';
  c.stroke();

  // 顔
  const blink = (t % 4.6) < 0.13;
  let look = 0;
  if (m === 'idle') look = Math.sin(t * 0.6) * 1.8;
  else if (m === 'paused') look = Math.sin(t * 2.4) * 2.5;
  for (const side of [-1, 1]) {
    const ex = cx + side * 11;
    if (m === 'dizzy') {
      spiral(c, ex, eyeY, 6.5, t * 9 * side);
      c.lineWidth = 1.5; c.strokeStyle = ink; c.lineCap = 'round'; c.stroke();
    } else if (asleep || blink) {
      eyeArc(c, ex, eyeY, 4.5, 1, 1.8, ink);
    } else if (m === 'celebrating') {
      eyeArc(c, ex, eyeY, 4.5, -1, 2, ink);
    } else if (m === 'petted') {
      // ぎゅっとつぶった目（> <）
      strokeLine(c, [[ex + side * 4, eyeY - 4], [ex - side * 3, eyeY], [ex + side * 4, eyeY + 4]], 2, ink);
    } else {
      ellipse(c, ex - 3.2 + look, eyeY - 5, 6.4, 10, ink);
      ellipse(c, ex - 1.8 + look, eyeY - 3.6, 2.6, 3.2, '#fff');
    }
    // 眉: ふだんは困り眉、集中中だけきりっとする
    if (!asleep && m !== 'celebrating') {
      const slope = m === 'working' ? 2 : -1.5;
      strokeLine(c, [[ex + side * 4, eyeY - 10 - slope], [ex - side * 3, eyeY - 10 + slope]], 1.6, ink);
    }
  }
  const blush = m === 'petted' || m === 'celebrating' ? 0.85 : 0.4;
  ellipse(c, cx - 24, eyeY + 5, 9, 5, `rgba(255,150,178,${blush})`);
  ellipse(c, cx + 15, eyeY + 5, 9, 5, `rgba(255,150,178,${blush})`);
  const my = eyeY + 11;
  if (m === 'celebrating') ellipse(c, cx - 4, my - 3, 8, 8, '#b5506e');
  else if (asleep) ellipse(c, cx - 2, my - 1, 4, 4, ink);
  else if (m === 'working') strokeLine(c, [[cx - 3, my], [cx + 3, my]], 1.8, ink);
  else if (m === 'idle') eyeArc(c, cx, my, 3, 1, 1.8, ink);
  else wavyMouth(c, cx, my, 5, 1.7, ink);

  // 手
  let hands = [[17, 56], [73, 56]];
  if (m === 'petted') hands = [[24, 47], [66, 47]]; // ほっぺを押さえる
  else if (m === 'working') hands = [[29, 57 + Math.sin(t * 7)], [61, 57 - Math.sin(t * 7)]];
  else if (m === 'celebrating') { const up = Math.abs(Math.sin(t * 7)) * 8; hands = [[13, 40 - up], [77, 40 - up]]; }
  for (const [hx, hy] of hands) {
    ellipse(c, hx - 5.5, hy - 4.5, 11, 9, skin);
    c.lineWidth = 1.4; c.strokeStyle = edge; c.stroke();
  }
  c.restore();
}

// ピコの画面に出す目（5×5 ドット。左目の向きで描き、右目は左右反転する）
const PICO_EYES = {
  open: ['.###.', '#####', '#####', '#####', '.###.'],
  closed: ['.....', '.....', '#####', '.....', '.....'],
  sleep: ['.....', '.....', '#...#', '.###.', '.....'],
  focused: ['#....', '###..', '#####', '#####', '.###.'],
  happy: ['.....', '..#..', '.#.#.', '#...#', '.....'],
  heart: ['.#.#.', '#####', '#####', '.###.', '..#..'],
  bar: ['.###.', '.###.', '.###.', '.###.', '.###.'],
};
const PICO_MOUTHS = {
  smile: ['#...#', '.###.'],
  open: ['#####', '.###.'],
  flat: ['.###.', '.....'],
  wavy: ['.#.#.', '#.#.#'],
};
const PICO_FACES = {
  idle: ['open', 'smile'],
  working: ['focused', 'flat'],
  resting: ['sleep', 'flat'],
  sleepy: ['sleep', 'flat'],
  paused: ['bar', null],
  celebrating: ['happy', 'open'],
  petted: ['heart', 'smile'],
  dizzy: [null, 'wavy'],
};
const PICO_LED = {
  idle: '#73f2e0', working: '#ffb84d', resting: '#7a9eeb', sleepy: '#7a9eeb',
  paused: '#ffd966', celebrating: '#73f2e0', petted: '#ff8cad', dizzy: '#c7a6ff',
};

function drawDots(c, rows, x, y, size, color, mirrored = false) {
  c.fillStyle = color;
  rows.forEach((row, r) => {
    for (let i = 0; i < row.length; i++) {
      if (row[mirrored ? row.length - 1 - i : i] === '#') c.fillRect(x + i * size, y + r * size, size - 0.3, size - 0.3);
    }
  });
}

/** ピコ（ロボット）: 原点 = 体の下端中央。画面の目と胸のランプで状態を表す */
function drawPico(c, m, t) {
  const ink = '#3d4a5e', shell = '#e6edf5', metal = '#bac7d6', screen = '#1c2638';
  const led = PICO_LED[m];
  const asleep = m === 'resting' || m === 'sleepy';
  const cx = 45;
  const outline = () => { c.lineWidth = 1.5; c.strokeStyle = ink; c.stroke(); };
  c.save();
  c.translate(-45, -88);

  // 足
  const step = m === 'working' ? Math.sin(t * 7) * 1.2 : 0;
  roundRect(c, 29, 80 - step, 13, 7, 3, ink);
  roundRect(c, 48, 80 + step, 13, 7, 3, ink);
  // 腕
  let lift = [0, 0];
  if (m === 'celebrating') lift = [Math.abs(Math.sin(t * 7)) * 14, Math.abs(Math.cos(t * 7)) * 14];
  else if (m === 'working') lift = [2 + Math.sin(t * 14) * 2, 2 - Math.sin(t * 14) * 2];
  roundRect(c, 18, 62 - lift[0], 8, 15, 4, metal); outline();
  roundRect(c, 64, 62 - lift[1], 8, 15, 4, metal); outline();
  // 胴体
  roundRect(c, 27, 57, 36, 25, 7, metal); outline();
  // アンテナ
  strokeLine(c, [[cx, 16], [cx, 7]], 2, ink);
  // 耳と頭
  roundRect(c, 9, 28, 8, 15, 3, metal); outline();
  roundRect(c, 73, 28, 8, 15, 3, metal); outline();
  roundRect(c, 13, 14, 64, 44, 13, shell); outline();
  c.shadowColor = 'transparent';

  // アンテナのランプ（集中中は点滅、寝ているときはゆっくり明滅）
  let glow = 1;
  if (m === 'working') glow = Math.sin(t * 7) > 0 ? 1 : 0.35;
  else if (asleep) glow = 0.55 + Math.sin(t * 1.6) * 0.3;
  ellipse(c, cx - 4, 1.5, 8, 8, screen);
  c.globalAlpha = glow;
  ellipse(c, cx - 4, 1.5, 8, 8, led);
  c.globalAlpha = 1;
  ellipse(c, cx - 4, 1.5, 8, 8); outline();

  // 画面
  roundRect(c, 19, 20, 52, 32, 8, screen);
  c.globalAlpha = asleep ? 0.75 : 1;
  const [eyes, mouth] = PICO_FACES[m];
  const blink = (t % 3.7) < 0.12 && (m === 'idle' || m === 'working');
  const P = 2.6, eyeY = 25;
  for (const side of [-1, 1]) {
    const ex = cx + side * 13;
    if (eyes) drawDots(c, PICO_EYES[blink ? 'closed' : eyes], ex - P * 2.5, eyeY, P, led, side === 1);
    else {
      spiral(c, ex, eyeY + P * 2.5, 6.5, t * 9 * side);
      c.lineWidth = 1.5; c.strokeStyle = led; c.lineCap = 'round'; c.stroke();
    }
  }
  if (mouth) drawDots(c, PICO_MOUTHS[mouth], cx - 5, 43, 2, led);
  c.globalAlpha = 1;

  // 胸: 集中中は処理中の 3 点ランプ、休憩中は充電メーター、それ以外は 1 つのランプ
  if (m === 'working') {
    for (let i = 0; i < 3; i++) {
      c.globalAlpha = Math.floor(t * 4) % 3 === i ? 1 : 0.3;
      ellipse(c, cx - 9 + i * 7, 68, 4, 4, '#e0701f');
    }
    c.globalAlpha = 1;
  } else if (asleep) {
    roundRect(c, 35, 65, 18, 10, 2.5, screen);
    roundRect(c, 53.5, 68, 2, 4, 1, screen);
    const level = 1 + (Math.floor(t * 1.2) % 3);
    for (let i = 0; i < level; i++) roundRect(c, 37 + i * 5, 67, 4, 6, 1, '#8ce69e');
  } else {
    ellipse(c, cx - 4, 66, 8, 8, led); outline();
  }
  c.restore();
}

/** サボ（サボテン）: 原点 = 体の下端中央。のんびり屋。集中中ははちまき、喜ぶと花が咲く */
function drawSabo(c, m, t) {
  const ink = '#2e4a38', green = '#8ccc80', edge = '#4a8057', rib = '#75b56e';
  const pot = '#db8a61', potDark = '#bd6e4a', potEdge = '#8f4d33';
  const asleep = m === 'resting' || m === 'sleepy';
  const happy = m === 'celebrating' || m === 'petted';
  const cx = 45, eyeY = 39;
  c.save();
  c.translate(-45, -90);

  // 腕（ふちを太く描いてから中を塗る）
  let lift = [0, 0];
  if (m === 'celebrating') lift = [Math.sin(t * 10) * 5, -Math.sin(t * 10) * 5];
  else if (asleep) lift = [-3, -3];
  const arm = (side, dy) => {
    const pts = [[cx + side * 16, 54], [cx + side * 29, 54], [cx + side * 29, 42 - dy]];
    strokeLine(c, pts, 13, edge);
    strokeLine(c, pts, 10, green);
  };
  arm(-1, lift[0]);
  arm(1, lift[1]);
  // 体
  roundRect(c, 25, 16, 40, 60, 20, green);
  c.lineWidth = 1.6; c.strokeStyle = edge; c.stroke();
  c.shadowColor = 'transparent';
  for (const x of [35, 55]) strokeLine(c, [[x, 21], [x, 28]], 1.4, rib);
  strokeLine(c, [[45, 58], [45, 66]], 1.4, rib);
  // とげ
  for (const [x, y] of [[29, 32], [61, 32], [30, 58], [60, 58], [37, 62], [53, 62], [16, 47], [74, 47]]) {
    strokeLine(c, [[x - 1.5, y - 1.5], [x, y + 1], [x + 1.5, y - 1.5]], 1, '#f7fae6');
  }

  // 植木鉢
  c.beginPath();
  c.moveTo(27, 74); c.lineTo(63, 74); c.lineTo(59, 89); c.lineTo(31, 89); c.closePath();
  c.fillStyle = potDark; c.fill();
  c.lineWidth = 1.5; c.strokeStyle = potEdge; c.lineJoin = 'round'; c.stroke();
  roundRect(c, 23, 68, 44, 9, 3, pot);
  c.lineWidth = 1.5; c.strokeStyle = potEdge; c.stroke();

  // 顔
  const blink = (t % 5.3) < 0.14;
  const look = m === 'paused' ? 2 : m === 'idle' ? Math.sin(t * 0.4) * 1.2 : 0;
  for (const side of [-1, 1]) {
    const ex = cx + side * 9;
    if (m === 'dizzy') {
      spiral(c, ex, eyeY, 5.5, t * 9 * side);
      c.lineWidth = 1.4; c.strokeStyle = ink; c.lineCap = 'round'; c.stroke();
    } else if (asleep || blink) {
      eyeArc(c, ex, eyeY, 4, 1, 1.8, ink);
    } else if (happy) {
      eyeArc(c, ex, eyeY, 4, -1, 2, ink);
    } else {
      ellipse(c, ex - 2.4 + look, eyeY - 2.8, 4.8, 5.6, ink);
      // ふだんは眠そうなまぶた、集中中はきりっとした眉
      if (m === 'working') strokeLine(c, [[ex + side * 4, eyeY - 6], [ex - side * 3, eyeY - 4]], 1.8, ink);
      else strokeLine(c, [[ex - 4, eyeY - 2.6], [ex + 4, eyeY - 2.6]], 1.8, ink);
    }
  }
  ellipse(c, cx - 18, eyeY + 4, 7, 4, `rgba(255,140,140,${happy ? 0.85 : 0.45})`);
  ellipse(c, cx + 11, eyeY + 4, 7, 4, `rgba(255,140,140,${happy ? 0.85 : 0.45})`);
  const my = eyeY + 9;
  if (m === 'celebrating') ellipse(c, cx - 4, my - 3, 8, 7, '#a3454d');
  else if (m === 'dizzy') wavyMouth(c, cx, my, 5, 1.7, ink);
  else if (asleep) ellipse(c, cx - 2, my - 2, 4, 4, ink);
  else if (m === 'working' || m === 'paused') strokeLine(c, [[cx - 3, my], [cx + 3, my]], 1.8, ink);
  else eyeArc(c, cx, my, 4, 1, 1.8, ink);

  // はちまき（結び目がなびく）
  if (m === 'working') {
    const flap = Math.sin(t * 9) * 2;
    strokeLine(c, [[64, 28], [73, 24 + flap]], 3, '#f5f5f5');
    strokeLine(c, [[64, 28], [72, 32 + flap]], 3, '#e0e0e6');
    c.save();
    roundRect(c, 25, 16, 40, 60, 20);
    c.clip();
    c.fillStyle = '#fcfcfc';
    c.fillRect(24, 25, 42, 6);
    c.restore();
    ellipse(c, cx - 2.5, 25.5, 5, 5, '#e64d4d');
  }

  // 頭の花（ふだんは小さく、喜ぶと満開）
  let bloom = 0.62;
  if (happy) bloom = 1.1 + Math.sin(t * 6) * 0.08;
  else if (asleep) bloom = 0.45;
  for (let i = 0; i < 5; i++) {
    const a = (i / 5) * Math.PI * 2 - Math.PI / 2 + Math.sin(t * 1.3) * 0.12;
    const r = 4.2 * bloom, px = cx + Math.cos(a) * 4.6 * bloom, py = 13 + Math.sin(a) * 4.6 * bloom;
    ellipse(c, px - r, py - r, r * 2, r * 2, '#ff8fb3');
  }
  ellipse(c, cx - 2.8 * bloom, 13 - 2.8 * bloom, 5.6 * bloom, 5.6 * bloom, '#ffe066');
  c.restore();
}

function bob(m, t) {
  switch (m) {
    case 'idle': case 'paused': return Math.sin(t * 2) * 2;
    case 'working': return Math.sin(t * 7) * 1.2;
    case 'celebrating': return -Math.abs(Math.sin(t * 7)) * 16;
    case 'petted': return -Math.abs(Math.sin(t * 10)) * 4;
    default: return 0;
  }
}

function squash(m, t) {
  if (m === 'resting' || m === 'sleepy') { const s = Math.sin(t * 1.6) * 0.04; return [1 + s, 1 - s]; }
  if (m === 'petted') { const s = Math.abs(Math.sin(t * 10)) * 0.06; return [1 + s, 1 - s]; }
  return [1, 1];
}

function glyph(c, text, x, y, size, color, alpha = 1, weight = 800) {
  c.save();
  c.globalAlpha = clamp(alpha, 0, 1);
  c.font = `${weight} ${size}px ${FONT}`;
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  c.fillStyle = color;
  c.fillText(text, x, y);
  c.restore();
}

/** 気分ごとのエフェクト。原点 = 体の下端中央、H = 体の高さ */
function drawEffects(c, m, t, H) {
  const top = -H;
  switch (m) {
    case 'resting': case 'sleepy':
      for (let i = 0; i < 3; i++) {
        const p = (t * 0.5 + i / 3) % 1;
        glyph(c, 'z', 34 + p * 14, top + 4 - p * 26, 10 + p * 8, '#8ca6f2', 1 - p);
      }
      break;
    case 'celebrating':
      for (let i = 0; i < 6; i++) {
        const a = (i / 6) * Math.PI * 2 + t * 1.5;
        const pulse = 0.6 + 0.4 * Math.abs(Math.sin(t * 5 + i));
        glyph(c, '✦', Math.cos(a) * 58, -H / 2 + Math.sin(a) * 34, 13 * pulse, i % 2 ? '#ff99b3' : '#ffd84d');
      }
      break;
    case 'petted': {
      const p = t % 1;
      glyph(c, '♥', 30, top - 4 - p * 20, 16, '#ff6680', 1 - p);
      break;
    }
    case 'working': {
      const p = t % 3;
      if (p < 1.2) glyph(c, '💧', 36, top + 8 + p * 10, 10, '#7cc4ff', 1 - p / 1.2, 400);
      break;
    }
    case 'paused':
      glyph(c, '…', 36, top - 2, 14, '#ffffff');
      break;
    case 'dizzy':
      for (let i = 0; i < 3; i++) {
        const a = t * 4 + (i / 3) * Math.PI * 2;
        const front = Math.sin(a) > 0;
        glyph(c, '★', Math.cos(a) * 34, top - 6 + Math.sin(a) * 7, front ? 13 : 9, '#ffd84d', front ? 1 : 0.6, 400);
      }
      break;
    default: break;
  }
}

function drawBubble(c, text, x, bottomY, w) {
  const lines = text.split('\n');
  c.save();
  c.font = `700 12px ${FONT}`;
  const tw = Math.max(...lines.map((l) => c.measureText(l).width));
  const bw = tw + 18, lh = 16, bh = lines.length * lh + 10;
  const bx = clamp(x - bw / 2, 4, w - bw - 4);
  const by = Math.max(4, bottomY - bh);
  c.shadowColor = 'rgba(0,0,0,.25)';
  c.shadowBlur = 4;
  c.shadowOffsetY = 1;
  roundRect(c, bx, by, bw, bh, 10, 'rgba(255,255,255,.96)');
  c.shadowColor = 'transparent';
  // しっぽ
  const tx = clamp(x, bx + 12, bx + bw - 12);
  c.beginPath();
  c.moveTo(tx - 5, by + bh - 0.5); c.lineTo(tx, by + bh + 6); c.lineTo(tx + 5, by + bh - 0.5); c.closePath();
  c.fill();
  c.fillStyle = '#3b293b';
  c.textAlign = 'center';
  c.textBaseline = 'middle';
  lines.forEach((l, i) => c.fillText(l, bx + bw / 2, by + 5 + lh * i + lh / 2));
  c.restore();
}

function drawCapsule(c, w, h, t) {
  c.save();
  const fam = FONT;
  const y = h - 22;
  if (alarm.isRinging()) {
    const s = 1 + 0.04 * Math.abs(Math.sin(t * 6));
    c.translate(w / 2, y);
    c.scale(s, s);
    roundRect(c, -78, -14, 156, 28, 14, 'rgba(232,90,90,.95)');
    glyph(c, msg().clickToStop, 0, 1, 13, '#fff');
  } else if (state.kind) {
    const k = KINDS[state.kind];
    roundRect(c, w / 2 - 56, y - 16, 112, 32, 16, 'rgba(0,0,0,.55)');
    c.font = `800 14px ${fam}`;
    c.textAlign = 'center';
    c.textBaseline = 'middle';
    c.fillStyle = '#fff';
    c.fillText(`${state.running ? k.icon : '⏸'} ${fmt(state.remaining)}`, w / 2, y - 3);
    roundRect(c, w / 2 - 36, y + 8, 72, 3, 1.5, 'rgba(255,255,255,.25)');
    const prog = state.total > 0 ? clamp(1 - state.remaining / state.total, 0, 1) : 0;
    if (prog > 0) roundRect(c, w / 2 - 36, y + 8, 72 * prog, 3, 1.5, k.color);
  }
  c.restore();
}

// ============================================================
// デスクトップ（Tauri）連携
// ============================================================

const T = window.__TAURI__;
const appWin = T.window.getCurrentWindow();
const LogicalPosition = T.dpi?.LogicalPosition || T.window.LogicalPosition;
const { Menu, MenuItem, CheckMenuItem, Submenu, PredefinedMenuItem } = T.menu;
const isMac = navigator.userAgent.includes('Mac');
const invoke = T.core.invoke;
const log = (msg) => invoke('debug_log', { msg: String(msg) }).catch(() => {});

const canvas = $('petCanvas');
const ctx2d = canvas.getContext('2d');

// ---------- ウィンドウ位置 ----------

const POS_KEY = 'petTimer.pos';
let winPos = { x: 0, y: 0 }; // 論理座標

function monitorRect(m) {
  const s = m.scaleFactor || 1;
  const a = m.workArea || { position: m.position, size: m.size };
  return { x: a.position.x / s, y: a.position.y / s, w: a.size.width / s, h: a.size.height / s };
}

async function placeWindow(reset = false) {
  let p = null;
  if (!reset) {
    try { p = JSON.parse(localStorage.getItem(POS_KEY) || 'null'); } catch { p = null; }
  }
  const monitors = await T.window.availableMonitors();
  const visible = p && monitors.some((m) => {
    const r = monitorRect(m);
    return p.x > r.x - 100 && p.x < r.x + r.w - 60 && p.y > r.y - 100 && p.y < r.y + r.h - 60;
  });
  if (!visible) {
    const m = (await T.window.currentMonitor()) || (await T.window.primaryMonitor()) || monitors[0];
    const r = monitorRect(m);
    p = { x: r.x + r.w - window.innerWidth - 16, y: r.y + r.h - window.innerHeight - 4 };
  }
  winPos = p;
  await appWin.setPosition(new LogicalPosition(p.x, p.y));
}

function savePosition() {
  try { localStorage.setItem(POS_KEY, JSON.stringify(winPos)); } catch { /* noop */ }
}

// ---------- ドラッグ（ウィンドウごと動かす）と振り回し ----------

const pet = {
  grabbing: false, dragged: false,
  sx: 0, sy: 0, wx: 0, wy: 0,
  dragVX: 0, lastX: 0, lastT: 0,
  releaseAngle: 0, releaseAt: 0,
  lastClickAt: 0,
  scale: 1,
  movePending: null, moveRaf: 0,
};

/** 一方向の動きの「折り返し」を数える */
function axisTracker() {
  let extreme = null, dir = 0;
  return (v, threshold = 30) => {
    if (extreme === null) { extreme = v; return false; }
    if (dir === 1) { if (v > extreme) extreme = v; else if (extreme - v > threshold) { dir = -1; extreme = v; return true; } }
    else if (dir === -1) { if (v < extreme) extreme = v; else if (v - extreme > threshold) { dir = 1; extreme = v; return true; } }
    else if (Math.abs(v - extreme) > threshold) { dir = v > extreme ? 1 : -1; extreme = v; }
    return false;
  };
}
let trackX = axisTracker(), trackY = axisTracker();
let reversals = [];

function getDizzy(t = nowMs()) {
  if (t >= rt.dizzyUntil) say(line('dizzy'), 3000);
  rt.dizzyUntil = Math.min(Math.max(rt.dizzyUntil, t + 3000), t + 6000);
}

function registerShake(t) {
  reversals.push(t);
  reversals = reversals.filter((r) => t - r < 1500);
  if (reversals.length >= 4) getDizzy(t);
}

function swingAngle(t = nowMs()) {
  if (pet.grabbing && pet.dragged) {
    const decay = Math.exp(-((t - pet.lastT) / 1000) * 6);
    return clamp(pet.dragVX * decay * 0.03, -40, 40);
  }
  const dt = (t - pet.releaseAt) / 1000;
  if (dt > 3) return 0;
  return pet.releaseAngle * Math.exp(-dt * 2.5) * Math.cos(dt * 11);
}

function floorY(h) { return h - 46; }
function petHeight() { return CHARACTERS[state.character].height; }

function hitPet(x, y) {
  const { w, h } = stageSize();
  const s = pet.scale, H = petHeight(), px = w / 2, py = floorY(h);
  return x > px - 50 * s && x < px + 50 * s && y > py - (H + 12) * s && y < py + 8;
}

canvas.addEventListener('pointerdown', (e) => {
  if (e.button !== 0) return;
  alarm.unlock();
  if (alarm.isRinging()) { alarm.stopRinging(); onStateChanged(); return; }
  if (!hitPet(e.offsetX, e.offsetY)) return;
  canvas.setPointerCapture(e.pointerId);
  Object.assign(pet, {
    grabbing: true, dragged: false,
    sx: e.screenX, sy: e.screenY, wx: winPos.x, wy: winPos.y,
    dragVX: 0, lastX: e.screenX, lastT: nowMs(),
  });
  trackX = axisTracker();
  trackY = axisTracker();
  reversals = [];
});

canvas.addEventListener('pointermove', (e) => {
  if (!pet.grabbing) return;
  const dx = e.screenX - pet.sx, dy = e.screenY - pet.sy;
  if (!pet.dragged && Math.hypot(dx, dy) < 4) return;
  pet.dragged = true;
  const t = nowMs();
  const dt = Math.max((t - pet.lastT) / 1000, 1 / 240);
  pet.dragVX = pet.dragVX * 0.7 + ((e.screenX - pet.lastX) / dt) * 0.3;
  pet.lastX = e.screenX;
  pet.lastT = t;
  winPos = { x: pet.wx + dx, y: pet.wy + dy };
  // IPC が詰まらないよう 1 フレーム 1 回にまとめて動かす
  pet.movePending = winPos;
  if (!pet.moveRaf) {
    pet.moveRaf = requestAnimationFrame(() => {
      pet.moveRaf = 0;
      const p = pet.movePending;
      appWin.setPosition(new LogicalPosition(p.x, p.y)).catch(() => {});
    });
  }
  if (trackX(e.screenX)) registerShake(t);
  if (trackY(e.screenY)) registerShake(t);
  touch();
});

function endPointer(e) {
  if (!pet.grabbing) return;
  const t = nowMs();
  if (pet.dragged) {
    pet.releaseAngle = swingAngle(t);
    pet.releaseAt = t;
    if (t < rt.dizzyUntil) rt.dizzyUntil = Math.max(rt.dizzyUntil, t + 2500);
    savePosition();
  } else if (e.type === 'pointerup') {
    if (t - pet.lastClickAt < 350) {
      // ダブルクリック（アラームを止めた直後は無視）
      if (t - alarm.lastStoppedAt > 600) toggle();
      pet.lastClickAt = 0;
    } else {
      petPet();
      pet.lastClickAt = t;
    }
  }
  pet.grabbing = false;
  pet.dragged = false;
}
canvas.addEventListener('pointerup', endPointer);
canvas.addEventListener('pointercancel', endPointer);

// ---------- 描画 ----------

function stageSize() {
  return { w: canvas.clientWidth || window.innerWidth || 1, h: canvas.clientHeight || window.innerHeight || 1 };
}

let lastFrame = performance.now();

function draw() {
  const { w, h } = stageSize();
  const dpr = window.devicePixelRatio || 1;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
  }
  const perf = performance.now();
  lastFrame = perf;
  const t = perf / 1000;
  const tm = nowMs();

  pet.scale = 1;
  const c = ctx2d;
  c.setTransform(dpr, 0, 0, dpr, 0, 0);
  c.clearRect(0, 0, w, h);

  const m = mood(tm);
  const s = pet.scale;
  const H = petHeight();
  const px = w / 2, py = floorY(h);

  c.save();
  c.translate(px, py);
  c.scale(s, s);
  // 振り子（頭のてっぺんが支点）
  const swing = (swingAngle(tm) * Math.PI) / 180;
  c.translate(0, -H);
  c.rotate(swing);
  c.translate(0, H);
  const by = bob(m, t);
  c.translate(0, by);
  if (m === 'dizzy') c.rotate((Math.sin(t * 5) * 9 * Math.PI) / 180);
  const [sx, sy] = squash(m, t);
  c.scale(sx, sy);
  c.shadowColor = 'rgba(0,0,0,.35)';
  c.shadowBlur = 4;
  c.shadowOffsetY = 2;
  CHARACTERS[state.character].draw(c, m, t);
  c.restore();

  c.save();
  c.translate(px, py + by * s);
  c.scale(s, s);
  drawEffects(c, m, t, H);
  c.restore();

  if (rt.bubble) drawBubble(c, rt.bubble, px, py - (H + 26) * s, w);
  if ($('customForm').hidden) drawCapsule(c, w, h, t);
}

let loopStarted = false;
function startLoop() {
  if (loopStarted) return;
  loopStarted = true;
  const step = () => { tick(); draw(); requestAnimationFrame(step); };
  requestAnimationFrame(step);
}
// ウィンドウが隠れて rAF が止まっていても、タイマーは進める
setInterval(tick, 1000);

// ---------- カスタム時間入力 ----------

async function showCustomInput() {
  const form = $('customForm');
  form.hidden = false;
  await appWin.setFocus().catch(() => {});
  $('customInput').value = '';
  $('customInput').focus();
}
function hideCustomInput() { $('customForm').hidden = true; }

$('customForm').addEventListener('submit', (e) => {
  e.preventDefault();
  const m = parseMinutes($('customInput').value);
  if (m && m > 0) { hideCustomInput(); startCustom(m); }
  else $('customInput').select();
});
$('customInput').addEventListener('keydown', (e) => { if (e.key === 'Escape') hideCustomInput(); });
$('customInput').addEventListener('blur', () => setTimeout(hideCustomInput, 150));

// ---------- メニュー（右クリック & メニューバー/タスクトレイ） ----------

const sep = () => PredefinedMenuItem.new({ item: 'Separator' });

function statusText() {
  const { status, kinds } = msg();
  if (alarm.isRinging()) return status.ringing;
  if (state.kind) return (state.running ? status.running : status.paused)(kinds[state.kind], fmt(state.remaining));
  if (state.awaitingNext) return status.awaitingNext;
  return status.idle;
}

/** 毎回作り直す。statusItem は残り時間の更新用 */
async function buildMenu({ forTray = false } = {}) {
  const L = msg();
  const k = state.kind ? KINDS[state.kind] : null;
  const statusItem = await MenuItem.new({ text: statusText(), enabled: false });
  const items = [statusItem];
  if (state.done > 0) items.push(await MenuItem.new({ text: L.menu.doneToday(state.done), enabled: false }));
  items.push(await sep());

  items.push(await MenuItem.new({ text: L.menu.startPomodoro(WORK_MIN, SHORT_MIN), action: () => startPomodoro() }));
  const presets = [];
  for (const m of [1, 3, 5, 10, 15, 30, 45, 60]) {
    presets.push(await MenuItem.new({ text: L.menu.minutes(m), action: () => startCustom(m) }));
  }
  presets.push(await sep());
  presets.push(await MenuItem.new({ text: L.menu.custom, action: () => { appWin.show(); showCustomInput(); } }));
  items.push(await Submenu.new({ text: L.menu.timer, items: presets }));

  if (k) {
    items.push(await sep());
    items.push(await MenuItem.new(state.running
      ? { text: L.menu.pause, action: () => pause() }
      : { text: L.menu.resume, action: () => resume() }));
    if (state.pomodoro) items.push(await MenuItem.new({ text: L.menu.skip, action: () => skip() }));
    items.push(await MenuItem.new({ text: L.menu.stop, action: () => stop() }));
  }
  items.push(await sep());

  // キャラクター
  const chars = [];
  for (const key of Object.keys(CHARACTERS)) {
    chars.push(await CheckMenuItem.new({
      text: L.characters[key].name, checked: state.character === key,
      action: () => { if (state.character !== key) { state.character = key; touch(); say(line('greet'), 4000); save(); } },
    }));
  }
  items.push(await Submenu.new({ text: L.menu.character, items: chars }));

  // アラーム
  const al = [];
  al.push(await CheckMenuItem.new({
    text: L.menu.soundOn, checked: state.soundOn,
    action: () => { state.soundOn = !state.soundOn; save(); rescheduleAlarm(); if (state.soundOn) alarm.preview(state.sound); },
  }));
  al.push(await sep());
  al.push(await MenuItem.new({ text: L.menu.lengthHeader, enabled: false }));
  for (const key of Object.keys(LENGTH_SEC)) {
    al.push(await CheckMenuItem.new({
      text: `　${L.lengths[key]}`, checked: state.length === key, enabled: state.soundOn,
      action: () => { state.length = key; save(); rescheduleAlarm(); },
    }));
  }
  al.push(await sep());
  al.push(await MenuItem.new({ text: L.menu.soundHeader, enabled: false }));
  for (const key of Object.keys(SOUNDS)) {
    al.push(await CheckMenuItem.new({
      text: `　${L.sounds[key]}`, checked: state.sound === key, enabled: state.soundOn,
      action: () => { state.sound = key; save(); rescheduleAlarm(); alarm.preview(key); },
    }));
  }
  al.push(await sep());
  al.push(await MenuItem.new({
    text: L.menu.testSound, enabled: state.soundOn,
    action: () => { alarm.unlock(); alarm.stopRinging(); alarm.ringNow(); },
  }));
  items.push(await Submenu.new({ text: state.soundOn ? L.menu.alarm : L.menu.alarmOff, items: al }));

  // 言語
  const langs = [];
  for (const key of ['auto', ...Object.keys(LOCALES)]) {
    langs.push(await CheckMenuItem.new({
      text: key === 'auto' ? L.menu.languageAuto : LOCALES[key].langName, checked: state.language === key,
      action: () => setLanguage(key),
    }));
  }
  items.push(await Submenu.new({ text: L.menu.language, items: langs }));

  items.push(await sep());
  if (forTray) {
    items.push(await MenuItem.new({
      text: L.menu.togglePet,
      action: async () => { (await appWin.isVisible()) ? appWin.hide() : appWin.show(); },
    }));
  }
  items.push(await MenuItem.new({ text: L.menu.resetPosition, action: async () => { await placeWindow(true); savePosition(); appWin.show(); } }));
  items.push(await sep());
  items.push(await MenuItem.new({ text: L.menu.quit, action: () => invoke('quit') }));

  const menu = await Menu.new({ items });
  return { menu, statusItem };
}

/** 言語設定を画面に反映する */
function applyLanguage() {
  document.documentElement.lang = currentLang();
  $('customInput').placeholder = msg().customPlaceholder;
}

function setLanguage(lang) {
  state.language = lang;
  applyLanguage();
  touch();
  say(line('greet'), 4000);
  save(); // トレイのメニューも作り直される
}

let ctxMenu = null;
document.addEventListener('contextmenu', async (e) => {
  e.preventDefault();
  alarm.stopRinging();
  const built = await buildMenu();
  if (ctxMenu) ctxMenu.menu.close?.().catch?.(() => {});
  ctxMenu = built;
  await built.menu.popup();
});

// メニューバー（macOS）/ タスクトレイ（Windows）
let tray = null;
let trayMenu = null;
let trayRefreshTimer = 0;

async function initTray() {
  tray = await T.tray.TrayIcon.new({
    id: 'pet-timer',
    icon: await T.app.defaultWindowIcon(),
    tooltip: 'PetTimer',
    showMenuOnLeftClick: true,
  });
  await refreshTrayMenu();
}

async function refreshTrayMenu() {
  if (!tray) return;
  const built = await buildMenu({ forTray: true });
  await tray.setMenu(built.menu);
  if (trayMenu) trayMenu.menu.close?.().catch?.(() => {});
  trayMenu = built;
}

/** 状態が変わったらメニューを作り直す（連続変更はまとめる） */
function onStateChanged() {
  clearTimeout(trayRefreshTimer);
  trayRefreshTimer = setTimeout(() => refreshTrayMenu().catch((e) => log(`tray: ${e}`)), 80);
}

let lastTrayLabel = '';
let lastStatus = '';
function updateUI() {
  const k = state.kind ? KINDS[state.kind] : null;
  const label = alarm.isRinging() ? '🔔'
    : k ? `${state.running ? k.icon : '⏸'} ${fmt(state.remaining)}` : '';
  if (tray && label !== lastTrayLabel) {
    lastTrayLabel = label;
    if (isMac) tray.setTitle(label || null).catch(() => {});
    tray.setTooltip(label ? `PetTimer ${label}` : 'PetTimer').catch(() => {});
  }
  const st = statusText();
  if (st !== lastStatus) {
    lastStatus = st;
    trayMenu?.statusItem.setText(st).catch(() => {});
    ctxMenu?.statusItem.setText(st).catch(() => {});
  }
}

// ---------- 自己テスト（PET_TIMER_SELFTEST=1） ----------

async function selftest() {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const r = {};
  r.window = [window.innerWidth, window.innerHeight];
  r.pos = winPos;
  r.lang = { setting: state.language, system: navigator.languages, using: currentLang() };
  r.i18nProblems = i18nProblems();
  alarm.unlock();
  await wait(300);
  r.audioWithoutGesture = alarm.ctx && alarm.ctx.state;
  startCustom(2 / 60); // 2秒
  r.scheduled = alarm.entries.length;
  await wait(2600);
  r.afterFinish = { kind: state.kind, mood: mood(), ringing: alarm.isRinging(), bubble: rt.bubble };
  alarm.stopRinging();
  r.afterStop = alarm.isRinging();
  // 振り回し（ドラッグの代わりに追跡器へ直接入力）
  for (let i = 0; i < 40; i++) { const t = nowMs() + i * 15; if (trackX(300 + 150 * Math.sin(i * 0.6))) registerShake(t); }
  r.dizzy = mood();
  // ウィンドウ移動
  await appWin.setPosition(new LogicalPosition(winPos.x - 50, winPos.y - 50));
  const op = await appWin.outerPosition();
  const sf = await appWin.scaleFactor();
  r.moved = { x: Math.round(op.x / sf), y: Math.round(op.y / sf), expect: [winPos.x - 50, winPos.y - 50] };
  await appWin.setPosition(new LogicalPosition(winPos.x, winPos.y));
  r.trayOk = !!tray;
  r.menuBuild = await buildMenu().then(() => 'ok').catch((e) => String(e));
  log(`SELFTEST ${JSON.stringify(r)}`);
}

// ---------- 起動 ----------

async function init() {
  applyLanguage();
  window.addEventListener('error', (e) => log(`error: ${e.message} @${e.lineno}`));
  window.addEventListener('unhandledrejection', (e) => log(`rejection: ${e.reason}`));
  document.addEventListener('keydown', () => alarm.unlock(), { capture: true });

  try { await placeWindow(); } catch (e) { log(`place: ${e}`); }
  await appWin.show();
  try { await initTray(); } catch (e) { log(`tray: ${e}`); }

  // 前回の続き（閉じている間に終わっていたら完了扱い）
  if (state.running && state.endAt <= nowMs()) complete(true);
  else if (state.kind) say(state.running ? line('resume') : line('pause'), 3000);
  else say(line('greet'), 5000);

  startLoop();
  if (await invoke('selftest_enabled')) selftest().catch((e) => log(`selftest failed: ${e}`));
}

init();
