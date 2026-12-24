// Original radar-detector alert sounds (no samples): K = soft pulsed tone, Ka = fast two-tone warble.
const fs = require('fs'), path = require('path');
const RATE = 22050, out = process.argv[2];
function wav(name, samples) {
  const n = samples.length, b = Buffer.alloc(44 + n * 2);
  b.write('RIFF', 0); b.writeUInt32LE(36 + n * 2, 4); b.write('WAVE', 8); b.write('fmt ', 12);
  b.writeUInt32LE(16, 16); b.writeUInt16LE(1, 20); b.writeUInt16LE(1, 22); b.writeUInt32LE(RATE, 24);
  b.writeUInt32LE(RATE * 2, 28); b.writeUInt16LE(2, 32); b.writeUInt16LE(16, 34); b.write('data', 36); b.writeUInt32LE(n * 2, 40);
  for (let i = 0; i < n; i++) b.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32000), 44 + i * 2);
  fs.writeFileSync(path.join(out, name), b);
}
function edge(t, len, e) { return Math.min(1, t / e, (len - t) / e); }
// One pulse: freq(t) gives the pitch; a little 3rd harmonic gives a buzzer edge.
function pulse(len, freq, vol) {
  const s = [], n = Math.floor(len * RATE); let ph = 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE; ph += 2 * Math.PI * freq(t) / RATE;
    s.push(vol * Math.max(0, edge(t, len, 0.004)) * (0.8 * Math.sin(ph) + 0.2 * Math.sin(3 * ph)));
  }
  return s;
}
function gap(len) { return new Array(Math.floor(len * RATE)).fill(0); }
function seq(count, make, space) { let s = []; for (let i = 0; i < count; i++) { if (i) s = s.concat(gap(space)); s = s.concat(make(i)); } return s; }
const ka = (i) => pulse(0.062, (t) => (Math.floor(t / 0.016) % 2 ? 2300 : 2900) + i * 60, 0.62);
const k = (i) => pulse(0.085, (t) => 1450 + 40 * Math.sin(2 * Math.PI * 28 * t), 0.5);
for (let lvl = 1; lvl <= 3; lvl++) {
  wav(`alert_ka_${lvl}.wav`, seq(lvl, ka, 0.022));
  wav(`alert_k_${lvl}.wav`, seq(lvl, k, 0.045));
}
console.log('made 6 files in', out);
