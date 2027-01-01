/* 44 erfundene Draußen-Fahrten auf erfundenen Straßen, die vorn oft, hinten selten befahren sind (dieselben wie am iPhone mit
   -kartenbeispiel): für die App-Tests und scripts/bilder.mjs. Schreibt Fahrten und ihre Wege in einen Datenordner. */
import fs from 'node:fs';
import path from 'node:path';

const ORTE = [[0, 0], [4, 1], [7, 5], [3, 8], [-3, 7], [-5, 2], [11, 8], [13, 2], [8, -4], [1, -6], [-6, -5], [16, 11], [-11, 9]];   // km Ost, Nord
const RUNDEN = [[0, 1, 2, 3, 4, 5, 0], [0, 1, 2, 3, 0], [0, 1, 7, 8, 9, 0], [0, 1, 2, 6, 11, 7, 1, 0], [0, 5, 12, 4, 5, 0], [0, 9, 10, 5, 0], [0, 1, 2, 1, 0]];
export function polyline(pts) {
  let la = 0, lo = 0, aus = '';
  const teil = d => { let v = d < 0 ? ~(d << 1) : d << 1; while (v >= 32) { aus += String.fromCharCode((32 | (v & 31)) + 63); v >>= 5; } aus += String.fromCharCode(v + 63); };
  for (const [b, l] of pts) { const x = Math.round(b * 1e5), y = Math.round(l * 1e5); teil(x - la); teil(y - lo); la = x; lo = y; }
  return aus;
}
/* zwischen zwei Orten immer dieselbe Straße, egal in welcher Richtung */
function strasse(a, b) {
  const [u, v] = a < b ? [a, b] : [b, a], p = ORTE[u], q = ORTE[v], l = Math.hypot(q[0] - p[0], q[1] - p[1]), n = Math.floor(l * 30);
  const s = Array.from({ length: n + 1 }, (_, k) => { const f = k / n, quer = Math.sin(f * Math.PI) * (.35 * Math.sin(f * l * 1.7 + u) + .12 * Math.sin(f * l * 6 + v)); return [50.5 + (p[1] + (q[1] - p[1]) * f + quer * (q[0] - p[0]) / l) / 111.32, 9.5 + (p[0] + (q[0] - p[0]) * f - quer * (q[1] - p[1]) / l) / 70.8]; });
  return a < b ? s : s.reverse();
}
/* bis: letzter Tag der Fahrten, davor alle neun Tage eine */
export function kartenbeispiel(ordner, bis = Date.now(), zahl = 44) {
  const wege = {}; fs.mkdirSync(path.join(ordner, 'fahrten'), { recursive: true });
  for (let i = 0; i < zahl; i++) {
    const r = RUNDEN[[0, 1, 1, 6, 2, 1, 6, 0, 3, 1, 6, 4, 5, 1][i % 14]], nr = '9100' + i, rausch = ((i * 7) % 9 - 4) * 2e-5;
    const w = r.slice(1).flatMap((o, k) => strasse(r[k], o)).map(([b, l]) => [b + rausch, l + rausch]);
    const km = w.slice(1).reduce((s, p, k) => s + Math.hypot((p[0] - w[k][0]) * 111.32, (p[1] - w[k][1]) * 70.8), 0), n = Math.floor(km / 27 * 3600);
    fs.writeFileSync(path.join(ordner, 'fahrten', `sv${nr}.json`), JSON.stringify({ id: 'sv' + nr, start: new Date(bis - i * 9 * 864e5).toISOString(), name: ['Feierabendrunde', 'Zum See', 'Große Schleife'][i % 3], p: [], noW: true, dur: n, estW: 150, hr: null, cad: null, spd: null, dist: Array.from({ length: n }, (_, k) => Math.round(km * 1000 * (k + 1) / n * 10) / 10), alt: Array.from({ length: n }, (_, k) => Math.round(220 + 60 * Math.sin(k / 700))), route: null, gain: Math.round(km * 9), trainer: false, ftp: 210, weight: 75, src: 'strava', strava: { state: 'ok', id: nr } }));
    wege[nr] = polyline(w);
  }
  fs.writeFileSync(path.join(ordner, 'strava-wege.json'), JSON.stringify(wege)); return wege;
}
