// Renders the BG-RADAR display to PNG with the same layout and font as lib/speed_trap_radar.luau.
const fs = require('fs'), zlib = require('zlib'), path = require('path');
const [canvasSrc, outDir] = process.argv.slice(2);
const font = {};
for (const line of fs.readFileSync(canvasSrc, 'utf8').split(/\r?\n/)) {
  const m = line.match(/^\s*(?:([A-Za-z0-9])|\["(.+?)"\])\s*=\s*"([.# ]+)"/);
  if (!m) continue;
  const ch = m[1] || m[2].replace(/\\(.)/g, '$1'), lit = [];
  m[3].trim().split(/\s+/).forEach((row, y) => { for (let x = 0; x < 5; x++) if (row[x] === '#') lit.push([x, y]); });
  font[ch] = lit;
}
class C {
  constructor(w, h) { this.w = w; this.h = h; this.p = new Uint8Array(w * h * 4); }
  rect(x, y, w, h, c) { x = Math.floor(x); y = Math.floor(y); const r = Math.min(this.w, x + Math.floor(w)), b = Math.min(this.h, y + Math.floor(h));
    for (let yy = Math.max(0, y); yy < b; yy++) for (let xx = Math.max(0, x); xx < r; xx++) { const i = (yy * this.w + xx) * 4; this.p.set([c[0], c[1], c[2], 255], i); } }
  frame(x, y, w, h, t, c) { this.rect(x, y, w, t, c); this.rect(x, y + h - t, w, t, c); this.rect(x, y, t, h, c); this.rect(x + w - t, y, t, h, c); }
  text(x, y, s, sc, c) { s = String(s).toUpperCase(); let cx = Math.floor(x); for (const ch of s) { for (const [px, py] of (font[ch] || font['?'] || [])) this.rect(cx + px * sc, y + py * sc, sc, sc, c); cx += 6 * sc; } }
  // Draw another canvas at (x, y), skipping transparent pixels.
  put(o, x, y) { x = Math.floor(x); y = Math.floor(y); for (let yy = 0; yy < o.h; yy++) for (let xx = 0; xx < o.w; xx++) { const s = (yy * o.w + xx) * 4; if (!o.p[s + 3]) continue; const X = x + xx, Y = y + yy; if (X < 0 || Y < 0 || X >= this.w || Y >= this.h) continue; this.p.set(o.p.subarray(s, s + 4), (Y * this.w + X) * 4); } }
}
const tw = (s, sc) => s.length * 6 * sc - sc;
const BW = 640, BH = 176;
const BODY = [22, 22, 25], BEZEL = [34, 34, 38], EDGE = [10, 10, 12], SCREEN = [4, 4, 6], BUTTON = [28, 28, 32], BUTTON_TEXT = [150, 205, 235];
const RED = [225, 30, 30], AMBER = [255, 170, 30], DIM = [70, 70, 78], WHITE = [245, 245, 245];
const BARS = [[120,200,90],[150,205,80],[190,205,60],[225,200,45],[245,180,40],[250,150,35],[250,115,35],[245,80,35],[235,50,35],[225,30,30]];
function pic(w, h, f) { const c = new C(w, h); f(c); return c; }
function body(c) {
  c.rect(0, 8, BW, BH - 8, EDGE); c.rect(4, 10, BW - 8, BH - 14, BODY); c.rect(16, 4, BW - 32, 8, BEZEL);
  c.rect(28, 18, 420, 112, EDGE); c.rect(32, 22, 412, 104, SCREEN);
  ['MUTE', 'MENU', 'CITY'].forEach((l, i) => { const x = 32 + i * 140; c.rect(x, 138, 132, 28, BUTTON); c.rect(x, 138, 132, 2, BEZEL); c.text(x + (132 - tw(l, 2)) / 2, 146, l, 2, BUTTON_TEXT); });
  c.rect(456, 18, 2, 148, EDGE); const mark = 'BG-RADAR'; c.text(458 + (BW - 466 - tw(mark, 3)) / 2, 74, mark, 3, [120, 120, 128]);
}
function arrow(dir) {
  if (dir === 'up') return [56, 72, c => { for (let r = 0; r < 28; r++) { const h = r + 1; c.rect(28 - h, r, h * 2, 1, RED); } c.rect(16, 28, 24, 44, RED); }];
  if (dir === 'down') return [56, 72, c => { for (let r = 0; r < 28; r++) { const h = r + 1; c.rect(28 - h, 71 - r, h * 2, 1, RED); } c.rect(16, 0, 24, 44, RED); }];
  if (dir === 'left') return [72, 56, c => { for (let k = 0; k < 28; k++) { const h = k + 1; c.rect(k, 28 - h, 1, h * 2, RED); } c.rect(28, 16, 44, 24, RED); }];
  return [72, 56, c => { for (let k = 0; k < 28; k++) { const h = k + 1; c.rect(71 - k, 28 - h, 1, h * 2, RED); } c.rect(0, 16, 44, 24, RED); }];
}
function bars(lit) { return c => { for (let i = 1; i <= 10; i++) { const x = (i - 1) * 18, col = i <= lit ? BARS[i - 1] : DIM; c.rect(x + 3, 0, 12, 5, col); c.rect(x, 5, 12, 5, col); } }; }
function render(speed, a) {
  const c = new C(BW, BH); body(c);
  c.put(pic(96, 88, k => k.frame(0, 0, 96, 88, 4, a ? RED : DIM)), 44, 30);
  const s = String(speed), left = 44 + (96 - (s.length * 30 - 5)) / 2;
  [...s].forEach((d, i) => c.put(pic(25, 35, k => k.text(0, 0, d, 5, WHITE)), left + i * 30, 40));
  c.put(pic(tw('MPH', 2), 14, k => k.text(0, 0, 'MPH', 2, WHITE)), 44 + (96 - tw('MPH', 2)) / 2, 96);
  if (!a) { c.put(pic(tw('READY', 4), 28, k => k.text(0, 0, 'READY', 4, DIM)), 250, 60); c.put(pic(180, 10, bars(0)), 250, 108); return c; }
  const [w, h, f] = arrow(a.dir); c.put(pic(w, h, f), 158 + (72 - w) / 2, 30 + (88 - h) / 2);
  c.put(pic(tw(a.band, 5), 35, k => k.text(0, 0, a.band, 5, RED)), 250, 30);
  c.put(pic(tw(a.freq, 3), 21, k => k.text(0, 0, a.freq, 3, AMBER)), 250, 76);
  c.put(pic(180, 10, bars(a.lit)), 250, 108); return c;
}
function png(c, file) {
  const raw = Buffer.alloc((c.w * 4 + 1) * c.h); for (let y = 0; y < c.h; y++) { raw[y * (c.w * 4 + 1)] = 0; Buffer.from(c.p.buffer, y * c.w * 4, c.w * 4).copy(raw, y * (c.w * 4 + 1) + 1); }
  const crcT = []; for (let n = 0; n < 256; n++) { let k = n; for (let i = 0; i < 8; i++) k = k & 1 ? 0xedb88320 ^ (k >>> 1) : k >>> 1; crcT[n] = k >>> 0; }
  const crc = b => { let x = 0xffffffff; for (const v of b) x = crcT[(x ^ v) & 255] ^ (x >>> 8); return (x ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const cr = Buffer.alloc(4); cr.writeUInt32BE(crc(td)); return Buffer.concat([l, td, cr]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(c.w, 0); ih.writeUInt32BE(c.h, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}
png(render(38, null), path.join(outDir, 'radar-ready.png'));
png(render(72, { dir: 'up', band: 'KA', freq: '34.700GHZ', lit: 9 }), path.join(outDir, 'radar-ka-ahead.png'));
png(render(55, { dir: 'down', band: 'K', freq: '24.150GHZ', lit: 5 }), path.join(outDir, 'radar-k-behind.png'));
png(render(64, { dir: 'left', band: 'KA', freq: '35.500GHZ', lit: 3 }), path.join(outDir, 'radar-ka-left.png'));
console.log('font glyphs:', Object.keys(font).length);
