// A live copy of the dashboard, drawn with made-up numbers. Geometry follows Layout.swift and Dashboard.swift.
const ko = document.documentElement.lang === 'ko';
const T = ko
  ? { up: '가동 3일 5시간', top: '최다', fan: '팬', power: '전력', memory: '메모리', swap: '스왑', disk: '디스크', free: '여유', down: '받기', upload: '보내기', ai: 'AI 사용%', h5: '5시간', week: '주간', pause: '일시 정지', play: '재생', n: v => v ? `${v}개` : '끔' }
  : { up: 'Up 3d 5h', top: 'Top', fan: 'Fan', power: 'Power', memory: 'Memory', swap: 'Swap', disk: 'Disk', free: 'Free', down: 'Down', upload: 'Up', ai: 'AI used %', h5: '5h', week: 'Week', pause: 'Pause', play: 'Play', n: v => v ? String(v) : 'Off' };
const C = { bg: '#0d0d0d', card: '#191919', track: '#383838', ink: '#efefef', ink2: '#bbbbbb', blue: '#338ced', orange: '#e76624', aqua: '#00a888', warn: '#fbb315', crit: '#dc3c3d', unusable: '#7a2626', best: '#123d24', claude: '#d97757', codex: '#2fb59a' };
const FONT = '"Apple SD Gothic Neo", Archivo, "Malgun Gothic", sans-serif';
const LOADS = { idle: { cpu: 9, gpu: 5, power: 14, temp: 39, fan: 1000, app: 'WindowServer', share: 3 }, work: { cpu: 38, gpu: 24, power: 42, temp: 52, fan: 1200, app: 'Xcode', share: 21 }, busy: { cpu: 86, gpu: 71, power: 118, temp: 84, fan: 2300, app: 'Blender', share: 74 } };
const USE = [[12, 34], [48, 61], [5, 18], [100, 72], [0, 100], [27, 45], [64, 88], [36, 9]];

const canvas = document.getElementById('screen'), ctx = canvas.getContext('2d');
const range = document.getElementById('accounts'), out = document.getElementById('accounts-value');
const toggle = document.getElementById('pause'), dirtyBox = document.getElementById('dirty');
const still = matchMedia('(prefers-reduced-motion: reduce)');
let load = 'work', tick = 60, paused = still.matches, flash = [], previous = null, flashTimer = 0;

const wave = (t, mid, swing, speed) => {
  const x = t * speed;
  return Math.max(0, mid + swing * (Math.sin(x) + 0.6 * Math.sin(2.7 * x + 1) + 0.3 * Math.sin(7.1 * x)) / 1.9);
};
const series = {};
const next = () => {
  const l = LOADS[load];
  const now = { cpu: Math.min(100, wave(tick, l.cpu, l.cpu * 0.22, 0.13)), gpu: Math.min(100, wave(tick, l.gpu, l.gpu * 0.4, 0.21)), power: wave(tick, l.power, l.power * 0.2, 0.13), down: wave(tick, 2.4e6, 2e6, 0.31), up: wave(tick, 6e5, 4e5, 0.23) };
  for (const k in now) (series[k] = [...(series[k] || []), now[k]].slice(-60));
};

function layout(n) {
  const X = [6, 162], rows = Math.ceil(n / 2), pitch = rows <= 4 ? 49 : Math.floor(196 / rows), gap = rows <= 6 ? 4 : 3;
  const top = n ? 476 - (rows * pitch - gap) : 498;
  const cards = Array.from({ length: n }, (_, i) => [X[i % 2], top + Math.floor(i / 2) * pitch, 152, pitch - gap]);
  const end = top - 22, extra = end - 262, row = 48 + Math.trunc(extra / 5), y = end - 3 * row - 8;
  const tiles = [0, 1, 2].flatMap(r => X.map(x => [x, y + r * (row + 4), 152, row]));
  return { head: [0, 0, 320, 24], cpu: [6, 24, 308, y - 28], tiles, heading: n ? [0, top - 20, 320, 20] : null, cards };
}

const box = (x, y, w, h, c, r = 0) => { ctx.fillStyle = c; ctx.beginPath(); ctx.roundRect(x, y, w, h, Math.min(r, w / 2, h / 2)); ctx.fill(); };
const width = (s, px, w = 400) => { ctx.font = `${w} ${px}px ${FONT}`; return ctx.measureText(s).width; };
const text = (s, x, y, c = C.ink2, px = 12, w = 400, right = false) => {
  ctx.font = `${w} ${px}px ${FONT}`; ctx.textAlign = right ? 'right' : 'left'; ctx.fillStyle = c; ctx.fillText(s, x, y);
};
const level = (v, warn, crit) => v >= crit ? C.crit : v >= warn ? C.warn : C.blue;
const rate = v => v >= 999500 ? [(v / 1e6).toFixed(1), 'MB/s'] : [(v / 1e3).toFixed(0), 'KB/s'];
// A fill level as a grid of cells, lit bottom to top and left to right in ten columns
function cells(x, y, w, h, v, c) {
  const cw = (w + 2) / 10, rows = Math.max(1, Math.trunc((h + 2) / cw)), ch = (h + 2) / rows, n = 10 * rows;
  const lit = v > 0 ? Math.max(1, Math.round(Math.min(v, 1) * n)) : 0;
  for (let i = 0; i < n; i++) {
    const col = Math.trunc(i / rows), row = rows - 1 - i % rows, a = x + Math.round(col * cw), t = y + Math.round(row * ch);
    box(a, t, x + Math.round((col + 1) * cw) - 2 - a, y + Math.round((row + 1) * ch) - 2 - t, i < lit ? c : C.track, 1);
  }
}
function spark(x, y, w, h, v, c, top) {
  top = top || Math.max(...v, 1);
  const p = v.map((n, i) => [x + (i + 60 - v.length) / 59 * w, y + h - 2 - Math.min(n / top, 1) * (h - 4)]);
  ctx.save(); ctx.beginPath(); ctx.rect(x, y, w, h); ctx.clip();
  ctx.beginPath(); ctx.moveTo(p[0][0], y + h); for (const q of p) ctx.lineTo(...q); ctx.lineTo(p.at(-1)[0], y + h);
  ctx.globalAlpha = 0.18; ctx.fillStyle = c; ctx.fill(); ctx.globalAlpha = 1;
  ctx.beginPath(); for (const q of p) ctx.lineTo(...q); ctx.strokeStyle = c; ctx.lineWidth = 2; ctx.lineJoin = 'round'; ctx.stroke();
  ctx.restore(); box(x, y + h - 1, w, 1, C.track);
}

function draw() {
  const n = +range.value, L = layout(n), l = LOADS[load], now = k => series[k].at(-1), seen = {};
  const scale = canvas.width / 320;
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  box(0, 0, 320, 480, C.bg);
  for (const r of [L.cpu, ...L.tiles, ...L.cards]) box(...r, C.card, 6);

  const d = new Date(), time = [d.getHours(), d.getMinutes(), d.getSeconds()].map(v => String(v).padStart(2, '0')).join(':');
  const day = ko ? `${d.getMonth() + 1}/${d.getDate()} ${'일월화수목금토'[d.getDay()]}` : d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' });
  text('Mac Studio', 8, 17, C.ink, 14, 700); text(T.up, 90, 17); text(day, 244, 17, C.ink2, 12, 400, true); text(time, 312, 17, C.ink, 15, 700, true);
  seen.head = time;

  { // CPU
    const [x, y, , h] = L.cpu, foot = y + h - 8, extra = h - 82, px = Math.min(42, 36 + Math.trunc(extra / 4)), end = y + 28 + Math.trunc(extra * 2 / 5), base = y + 52 + Math.min(Math.trunc(extra / 2), 14);
    const v = now('cpu').toFixed(0);
    text('CPU', x + 8, y + 16, C.ink2, 12, 600); text(`${l.temp}°C`, x + 88, y + 16, C.ink2, 12, 400, true);
    text(v, x + 8, base, C.ink, px, 700);
    const ux = x + 10 + width(v, px, 700);
    let upx = Math.trunc(px / 2); while (upx > 13 && ux + width('%', upx, 700) > x + 96) upx--;  // "100" leaves less room
    text('%', ux, base, C.ink2, upx, 700);
    for (let i = 0; i < 16; i++) {
      const a = x + 100 + Math.round(i * 203 / 16), b = x + 100 + Math.round((i + 1) * 203 / 16) - 3, H = end - y - 8;
      const c = Math.min(1, Math.max(0.04, now('cpu') / 100 * (i < 4 ? 1.3 : 0.9) + 0.18 * Math.sin(tick * 0.7 + i * 2.1)));
      box(a, y + 8, b - a, H, C.track); box(a, end - Math.round(H * c), b - a, Math.round(H * c), i < 4 ? C.aqua : C.blue);
    }
    spark(x + 100, end + 4, 200, foot - 16 - end - 4, series.cpu, C.blue, 100);
    text(`${T.top} ${l.app} ${l.share}%`, x + 8, foot);
    text('P12', x + 300, foot, C.ink2, 12, 400, true); box(x + 270, foot - 8, 8, 8, C.blue);
    text('E4', x + 262, foot, C.ink2, 12, 400, true); box(x + 238, foot - 8, 8, 8, C.aqua);
    seen.cpu = tick;
  }
  const net = Math.max(...series.down, ...series.up, 1e5), down = rate(now('down')), up = rate(now('up'));
  const tiles = [
    ['GPU', now('gpu').toFixed(0), '%', `${l.temp - 5}°C`, ['gpu', C.blue, 100]], [T.power, now('power').toFixed(0), 'W', `${T.fan} ${l.fan}`, ['power', C.orange]],
    [T.memory, '55', '%', '35/64G', [55, 80, 92, `${T.swap} 1.2G`]], [T.disk, '59', '%', `${T.free} 412G`, [59, 85, 95, '']],
    [T.down, down[0], down[1], '', ['down', C.blue, net]], [T.upload, up[0], up[1], '', ['up', C.orange, net]]];
  tiles.forEach(([label, num, unit, note, g], i) => {
    const [x, y, w, h] = L.tiles[i], tall = h >= 72, big = i < 4, px = (big ? 30 : 18) + (tall ? 4 : 0);
    const gx = x + (tall ? 8 : 78), gw = x + w - 8 - gx, bottom = y + h - (tall ? 9 : 6), base = tall ? y + 46 : y + h - (big ? 6 : 10);
    text(label, x + 8, y + 15, C.ink2, 12, 600); text(note, x + w - 8, y + 15, C.ink2, 12, 400, true);
    text(num, x + 8, base, C.ink, px, 700);
    text(unit, x + 10 + width(num, px, 700), base, C.ink2, big ? Math.trunc(px * 11 / 20) : 13, 700);  // big units tell % from W at a distance
    if (g.length === 4) {
      if (tall) text(g[3], x + w - 8, base, C.ink2, 12, 400, true);  // no room for the caption otherwise
      const gy = tall ? y + 53 : y + 21;
      cells(gx, gy, gw, bottom - gy, g[0] / 100, level(g[0], g[1], g[2]));
    } else {
      const gy = tall ? y + 53 : y + (note ? 20 : 9);
      spark(gx, gy, gw, bottom - gy, series[g[0]], g[1], g[2]);
      seen['tile' + i] = tick;
    }
  });
  if (n) {
    const y = L.heading[1] + 15;
    text(T.ai, 14, y, C.ink2, 12, 600); text('09:37', 170, y);
    L.cards.slice(0, 2).forEach(([x]) => { text(T.h5, x + 92, y, C.ink2, 12, 400, true); text(T.week, x + 144, y, C.ink2, 12, 400, true); });
    // Red: out of use; green: per provider, the most room in its tighter window, the one to use next (none from 80 %)
    const room = L.cards.map((_, i) => USE[i % 8].includes(100) ? Infinity : Math.max(...USE[i % 8]));
    const isClaude = i => n === 2 ? i === 0 : i % 4 < 2, best = new Set();
    for (const p of [true, false]) {
      const ids = room.map((_, i) => i).filter(i => isClaude(i) === p && room[i] < 80);
      if (n > 1 && ids.length) best.add(ids.reduce((a, b) => room[b] < room[a] ? b : a));
    }
    L.cards.forEach(([x, y, w, h], i) => {
      if (USE[i % 8].includes(100)) box(x, y, w, h, C.unusable, 6); else if (best.has(i)) box(x, y, w, h, C.best, 6);
      const [px, cap, gap, bar] = h >= 28 ? [19, 14, h >= 40 ? 6 : 5, 6] : [15, 11, 3, 4], b = y + Math.trunc((h - cap - gap - bar + 1) / 2) + cap;
      const claude = n === 2 ? i === 0 : i % 4 < 2, use = USE[i % 8], c = use.includes(100) ? C.ink2 : C.ink;
      box(x + 8, b - cap, 3, cap, claude ? C.claude : C.codex);
      text((claude ? 'cl' : 'cx') + (n === 2 ? 1 : Math.floor(i / 4) * 2 + i % 2 + 1), x + 15, b, c, px, 600);
      use.forEach((v, k) => {
        const a = x + [48, 100][k];
        text(String(v), a + 44, b, c, px, 700, true); box(a, b + gap, 44, bar, C.track, 2);
        if (v) box(a, b + gap, Math.max(2, 44 * v / 100), bar, level(v, 80, 95), 2);
      });
    });
  }
  // Outline the regions that changed since the last frame, as the app would send them
  if (dirtyBox.checked) {
    const same = previous && previous.n === n;
    const rects = same ? Object.keys(seen).filter(k => seen[k] !== previous.seen[k]).map(k => k.startsWith('tile') ? L.tiles[+k[4]] : L[k]) : [[0, 0, 320, 480]];
    if (rects.length) flash = rects;
    ctx.strokeStyle = '#ffc93c'; ctx.lineWidth = 2;
    for (const [x, y, w, h] of flash) ctx.strokeRect(x + 1, y + 1, w - 2, h - 2);
    clearTimeout(flashTimer);
    if (rects.length) flashTimer = setTimeout(() => { flash = []; draw(); }, 450);
  }
  previous = { n, seen };
}

const resize = () => { const w = Math.round(canvas.clientWidth * Math.min(devicePixelRatio || 1, 3)); if (w && canvas.width !== w) { canvas.width = w; canvas.height = w * 1.5; draw(); } };
const label = () => { toggle.textContent = paused ? T.play : T.pause; };
for (let i = 0; i < 60; i++) { tick++; next(); }
range.addEventListener('input', () => { out.textContent = T.n(+range.value); range.setAttribute('aria-valuetext', out.textContent); draw(); });
for (const r of document.querySelectorAll('input[name=load]')) r.addEventListener('change', () => { load = r.value; for (let i = 0; i < 14; i++) { tick++; next(); } draw(); });
toggle.addEventListener('click', () => { paused = !paused; label(); });
dirtyBox.addEventListener('change', () => { flash = []; draw(); });
label(); out.textContent = T.n(+range.value); new ResizeObserver(resize).observe(canvas); resize();
document.fonts?.ready.then(draw);
setInterval(() => { if (!paused && !document.hidden) { tick++; next(); draw(); } }, 1000);
