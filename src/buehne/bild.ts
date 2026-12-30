/* Farben und Zeichnungen der Oberfläche, nach dem Vorbild der iPhone-App (30.12.2026, Wunsch von Lukas; Vorlage:
   apple/Wattbuch/Handy.swift, Look.swift, HandyHeld.swift). Ein ruhiger Grund mit Kacheln, je Seite eine große
   Fläche mit Verlauf (der Held), dünne Striche statt gefüllter Balken, Weiß auf dem Helden, sonst die Farben aus stil.css. */
import type { Bahn } from '../kern/strecke';
import { HAERTEN, haerteVon } from '../kern/form';
import type { FahrtKurz } from '../kern/typen';
import { fmt } from '../kern/format';
import { einpassung, hoeheBei, kmSchritt, steigungBei, stelle, stueck, type Profil, type Weg } from '../kern/karte';

const SCHRIFT = '-apple-system,"Segoe UI Variable Text","Segoe UI",system-ui,sans-serif';
const clamp = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));

/* ---------- Farben ---------- */
const dunkel = matchMedia('(prefers-color-scheme: dark)');
let merk: Record<string, string> = {};
/* Farbe aus stil.css; hell und dunkel nach dem Mac */
export const ton = (n: string) => merk[n] ??= getComputedStyle(document.documentElement).getPropertyValue('--' + n).trim();
export const aufTon = (fn: () => void) => dunkel.addEventListener('change', () => { merk = {}; fn(); });
/* Weiß auf dem Helden */
export const auf = (a = 1) => `rgba(255,255,255,${a})`;

/* Vier Stimmungen von leicht nach hart. Bei einer Fahrt heißt die Farbe, wie hart sie war (das Wort steht dabei), bei einer
   Strecke, wie bergig sie ist. */
export type Stimmung = 'nacht' | 'tanne' | 'ocker' | 'glut';
const NACH: Stimmung[] = ['nacht', 'tanne', 'ocker', 'glut'];
export const stimmungStrecke = (hm: number, meter: number): Stimmung => { const s = hm / Math.max(meter / 1000, .1); return s < 8 ? 'tanne' : s < 16 ? 'ocker' : 'glut'; };
export const stimmungFahrt = (f: FahrtKurz): Stimmung => NACH[haerteVon(f)];
export const wort = (f: FahrtKurz) => HAERTEN[haerteVon(f)];
export const haerteFarbe = (i: number) => ton('z' + i);

/* Der Grund des Helden: Farbe und Licht kommen aus stil.css, hier die Höhenlinien (jede Karte hat ihr eigenes Gelände) */
export const saatVon = (t: string) => [...t].reduce((a, c) => (a * 31 + c.charCodeAt(0)) % 97, 3);
export function held(el: HTMLElement, t: Stimmung, saat: number) {
  el.dataset.t = t; el.dataset.saat = String(saat);
  const cv = el.querySelector<HTMLCanvasElement>(':scope>canvas.hl'); if (cv) hoehenlinien(cv, saat);
}
/* ändert ein Held seine Größe, werden seine Linien neu gezogen */
const waechter = new ResizeObserver(L => { for (const e of L) { const el = e.target as HTMLElement, cv = el.querySelector<HTMLCanvasElement>(':scope>canvas.hl'); if (cv && el.dataset.saat) hoehenlinien(cv, +el.dataset.saat); } });
export const waechst = () => document.querySelectorAll<HTMLElement>('.held').forEach(e => waechter.observe(e));
const gezogen = new WeakMap<HTMLCanvasElement, string>();
function hoehenlinien(cv: HTMLCanvasElement, saat: number) {
  const m = `${saat} ${cv.clientWidth} ${cv.clientHeight}`; if (gezogen.get(cv) === m) return;
  const z = leinwand(cv); if (!z) return; gezogen.set(cv, m);
  const { g, w, h } = z, nx = Math.max(8, Math.round(w / 8)), ny = Math.max(8, Math.round(h / 8)), dx = w / nx, dy = h / ny, q = saat;
  const f = (x: number, y: number) => Math.sin(x * 1.1 + q * 1.7) * Math.cos(y * .9 - q * .8) + .55 * Math.sin(x * 1.9 - y * 1.4 + q * 2.3) + .32 * Math.cos(x * .7 + y * 2.7 + q) + .16 * Math.sin(x * 4.1 + y * 3.3 - q);
  const W: number[][] = []; for (let j = 0; j <= ny; j++) { W.push([]); for (let i = 0; i <= nx; i++) W[j].push(f(i * dx / 105, j * dy / 105)); }
  for (let k = -8; k <= 8; k++) {
    const l = k * .24; g.beginPath();
    for (let j = 0; j < ny; j++) for (let i = 0; i < nx; i++) {
      const a = W[j][i], b = W[j][i + 1], d = W[j + 1][i + 1], e = W[j + 1][i], x = i * dx, y = j * dy, s: number[] = [];
      if (a < l !== b < l) s.push(x + dx * (l - a) / (b - a), y); if (b < l !== d < l) s.push(x + dx, y + dy * (l - b) / (d - b));
      if (e < l !== d < l) s.push(x + dx * (l - e) / (d - e), y + dy); if (a < l !== e < l) s.push(x, y + dy * (l - a) / (e - a));
      for (let n = 0; n + 3 < s.length; n += 4) { g.moveTo(s[n], s[n + 1]); g.lineTo(s[n + 2], s[n + 3]); }
    }
    g.strokeStyle = auf(k % 4 ? .15 : .285); g.lineWidth = k % 4 ? .8 : 1.1; g.lineCap = 'round'; g.stroke();
  }
}

/* ---------- Zeichnen ---------- */
/* Leinwand in der Größe, in der sie zu sehen ist (scharf auf jedem Bildschirm); null, solange sie nicht zu sehen ist */
function leinwand(cv: HTMLCanvasElement) {
  const w = cv.clientWidth, h = cv.clientHeight; if (!w || !h) return null;
  const pr = Math.min(devicePixelRatio || 1, 2), W = Math.round(w * pr), H = Math.round(h * pr);
  if (cv.width !== W) cv.width = W; if (cv.height !== H) cv.height = H;
  const g = cv.getContext('2d')!; g.setTransform(pr, 0, 0, pr, 0, 0); g.clearRect(0, 0, w, h); return { g, w, h };
}
const schrift = (g: CanvasRenderingContext2D, px: number, stark = 500) => { g.font = `${stark} ${px}px ${SCHRIFT}`; };

/* Striche: je Wert einer, von unten nach oben aus Teilen. Einer kann hervorgehoben sein und trägt eine Blase, die sagt, was
   nicht schon in der großen Zahl steht. */
export interface Teil { w: number; farbe: string }
export interface Blase { zahl: string; unter?: string }
export function striche(cv: HTMLCanvasElement, s: Teil[][], o: { held?: boolean; an?: number; dimmt?: boolean; blase?: Blase | null; namen?: string[]; breit?: number; hoch?: number; marken?: { w: number; text: string; strich?: boolean }[] } = {}) {
  const z = leinwand(cv); if (!z || !s.length) return;
  const { g, w, h } = z, n = s.length, held = !!o.held, fuss = o.namen ? 24 : 0, oben = o.blase ? 58 : 8, H = h - oben - fuss, unten = h - fuss, feld = w / n, b = clamp(feld * (n > 40 ? .52 : .62), 1.4, o.breit || 16), rund = Math.min(b / 2, 4);
  const summe = s.map(t => t.reduce((a, x) => a + x.w, 0)), hi = Math.max(o.hoch || 0, ...summe, ...(o.marken || []).map(m => m.w), .001);
  for (const m of o.marken || []) { const y = unten - H * m.w / hi; g.beginPath(); g.setLineDash(m.strich ? [3, 4] : []); g.moveTo(0, y); g.lineTo(w, y); g.strokeStyle = held ? auf(.35) : ton('fg3'); g.lineWidth = 1; g.stroke(); g.setLineDash([]); }
  s.forEach((t, i) => {
    const mx = feld * (i + .5), x = mx - b / 2, hh = Math.max(2, H * Math.min(1, summe[i] / hi)); g.globalAlpha = o.dimmt && i !== o.an ? .42 : 1;
    if (summe[i] <= 0) { g.fillStyle = held ? auf(.22) : ton('mulde'); g.fillRect(x, unten - 2, b, 2); g.globalAlpha = 1; return; }
    g.save(); g.beginPath(); g.roundRect(x, unten - hh, b, hh, rund); g.clip(); let y = unten;
    t.forEach((p, j) => {
      if (p.w <= 0) return; const d = hh * p.w / summe[i]; g.fillStyle = p.farbe; g.fillRect(x, y - d, b, d + .5);
      /* auf dem Helden läuft der Strich zum Fuß hin aus */
      if (held && !j && t.length < 3) { const v = g.createLinearGradient(0, oben + H * .25, 0, unten); v.addColorStop(0, 'rgba(0,0,0,0)'); v.addColorStop(1, 'rgba(0,0,0,.5)'); g.globalCompositeOperation = 'destination-out'; g.fillStyle = v; g.fillRect(x, y - d, b, d + .5); g.globalCompositeOperation = 'source-over'; }
      y -= d;
    });
    g.restore(); g.globalAlpha = 1;
  });
  if (o.namen) { schrift(g, 12.5); g.textAlign = 'center'; g.textBaseline = 'bottom'; const je = Math.ceil(44 / feld); o.namen.forEach((t, i) => { if (i % je && i !== o.an) return; if (je > 1 && o.an != null && i !== o.an && Math.abs(i - o.an) < je) return; g.fillStyle = i === o.an ? (held ? auf() : ton('fg')) : held ? auf(.7) : ton('fg2'); g.fillText(t, clamp(feld * (i + .5), 18, w - 18), h - 2); }); }
  for (const m of o.marken || []) if (m.text) { schrift(g, 12.5); const y = unten - H * m.w / hi, tb = g.measureText(m.text).width + 12; g.textBaseline = 'middle'; g.textAlign = 'left'; g.fillStyle = held ? 'rgba(0,0,0,.58)' : ton('mulde'); g.beginPath(); g.roundRect(0, y - 10, tb, 20, 7); g.fill(); g.fillStyle = held ? auf() : ton('fg'); g.fillText(m.text, 6, y + .5); }
  const i = o.an; if (i == null || i < 0 || i >= n) return;
  const x = feld * (i + .5), y = unten - H * Math.min(1, summe[i] / hi), hell = held ? '#fff' : ton('fg');
  g.beginPath(); g.arc(x, y, 4, 0, 7); g.fillStyle = hell; g.fill();
  if (!o.blase) return;
  schrift(g, 15, 600); const bz = g.measureText(o.blase.zahl).width; schrift(g, 12); const bu = o.blase.unter ? g.measureText(o.blase.unter).width : 0, bw = Math.max(bz, bu) + 22, bh = o.blase.unter ? 42 : 28, bx = clamp(x - bw / 2, 0, w - bw);
  let nah = 0; summe.forEach((v, k) => { if (Math.abs(feld * (k + .5) - bx - bw / 2) < bw / 2 + 8) nah = Math.max(nah, v); });
  const by = Math.max(0, unten - H * Math.min(1, nah / hi) - bh - 10);
  if (y - by - bh > 14) { g.fillStyle = held ? auf(.8) : ton('fg'); g.fillRect(x - .5, by + bh, 1, y - by - bh); }
  g.fillStyle = hell; g.beginPath(); g.roundRect(bx, by, bw, bh, 12); g.fill();
  const tinte = held ? '#10201D' : ton('karte'); g.textAlign = 'left'; g.textBaseline = 'alphabetic'; g.fillStyle = tinte; schrift(g, 15, 600); g.fillText(o.blase.zahl, bx + 11, by + 19);
  if (o.blase.unter) { g.globalAlpha = .66; schrift(g, 12); g.fillText(o.blase.unter, bx + 11, by + 34); g.globalAlpha = 1; }
}
/* Welcher Strich liegt unter dem Klick? */
export const strichBei = (cv: HTMLCanvasElement, e: MouseEvent, n: number) => clamp(Math.floor(e.offsetX / Math.max(1, cv.clientWidth) * n), 0, n - 1);

/* Eine Linie über weicher Fläche, am Ende ein Punkt (Fitness, Höhe) */
export function linie(cv: HTMLCanvasElement, v: number[], farbe: string, o: { lo?: number; spanne?: number; punkt?: boolean } = {}) {
  const z = leinwand(cv); if (!z || v.length < 2) return;
  const { g, w, h } = z, lo = o.lo ?? Math.min(...v), hi = Math.max(lo + (o.spanne || 5), ...v), X = (i: number) => 1 + (w - (o.punkt ? 9 : 2)) * i / (v.length - 1), Y = (x: number) => 7 + (h - 13) * (1 - (x - lo) / (hi - lo));
  const weg = () => { g.beginPath(); v.forEach((x, i) => i ? g.lineTo(X(i), Y(x)) : g.moveTo(X(i), Y(x))); };
  weg(); g.lineTo(X(v.length - 1), h); g.lineTo(X(0), h); g.closePath(); g.save(); g.clip(); const f = g.createLinearGradient(0, 0, 0, h); f.addColorStop(0, farbe); f.addColorStop(1, farbe + '00'); g.globalAlpha = .26; g.fillStyle = f; g.fillRect(0, 0, w, h); g.restore();
  weg(); g.strokeStyle = farbe; g.lineWidth = 2.2; g.lineJoin = g.lineCap = 'round'; g.stroke();
  if (o.punkt) { const x = X(v.length - 1), y = Y(v[v.length - 1]); g.fillStyle = ton('karte'); g.beginPath(); g.arc(x, y, 6.5, 0, 7); g.fill(); g.fillStyle = ton('fg'); g.beginPath(); g.arc(x, y, 4.2, 0, 7); g.fill(); }
}

/* Das Höhenprofil einer Runde als Striche: auf dem Helden weiß, auf einer Karte in der Farbe der Strecke. `teil` hebt ein
   Stück hervor (ein Anstieg), sonst steht am höchsten Punkt, wie hoch er liegt. */
export function profil(cv: HTMLCanvasElement, rt: Bahn, o: { held?: boolean; farbe?: string; blase?: boolean; teil?: [number, number] | null } = {}) {
  const w = cv.clientWidth, n = clamp(Math.floor(w / (o.held ? 7 : 5)), 16, 110), e = rt.ele, lo = Math.min(...e), hi = Math.max(...e), sp = Math.max(hi - lo, 20), f = o.farbe || auf(.85);
  const v = Array.from({ length: n }, (_, i) => e[Math.round((i + .5) / n * (e.length - 1))] - lo), km = (i: number) => (i + .5) / n * rt.dist, drin = (i: number) => !o.teil || km(i) >= o.teil[0] && km(i) <= o.teil[1];
  let an = -1; v.forEach((x, i) => { if (drin(i) && (an < 0 || x > v[an])) an = i; });
  striche(cv, v.map((x, i) => [{ w: x + sp * .12, farbe: drin(i) ? f : o.held ? auf(.3) : ton('mulde') }]), { held: o.held, hoch: sp * 1.12, breit: o.held ? 5 : 3.4, an: o.blase ? an : undefined, blase: o.blase ? { zahl: `${fmt(v[an] + lo)} m`, unter: `bei km ${fmt(km(an) / 1000, 1)}` } : null });
}

/* Die Karte einer Runde, Norden oben (Wunsch von Lukas, 30.12.2026: sehen, welche Runde das war): der ganze Weg halb
   durchsichtig, das Gefahrene oder ein Anstieg darin hell. Ring = Start, Punkt = so weit kam die Fahrt, Bernstein = die
   Stelle, auf die man im Profil zeigt. */
export function landkarte(cv: HTMLCanvasElement, w: Weg | null, o: { von?: number; bis?: number; farbe?: string; zeiger?: number | null } = {}) {
  cv.hidden = !w; if (!w) return; const z = leinwand(cv); if (!z) return;
  const { g, w: B, h: H } = z, klein = Math.min(B, H) < 90, held = !o.farbe, dick = klein ? 2.2 : 3.4, e = einpassung(w, B, H, klein ? 5 : 11), von = o.von ?? 0, bis = o.bis ?? 1, hell = o.farbe || '#fff';
  const zug = (a: number, b: number, farbe: string, breite: number) => { g.beginPath(); stueck(w, a, b).forEach(([x, y], i) => i ? g.lineTo(x * e.m + e.dx, y * e.m + e.dy) : g.moveTo(x * e.m + e.dx, y * e.m + e.dy)); g.strokeStyle = farbe; g.lineWidth = breite; g.lineJoin = g.lineCap = 'round'; g.stroke(); };
  const punkt = (a: number, r: number, innen: string, rand: string, breite: number) => { const [x, y] = stelle(w, a); g.beginPath(); g.arc(clamp(x * e.m + e.dx, r + breite, B - r - breite), clamp(y * e.m + e.dy, r + breite, H - r - breite), r, 0, 7); g.fillStyle = innen; g.fill(); g.strokeStyle = rand; g.lineWidth = breite; g.stroke(); };
  if (held) zug(0, 1, 'rgba(0,0,0,.22)', dick + 5);   // ein dunkler Saum, damit sich der Weg von den Höhenlinien abhebt
  if (von > 0 || bis < 1) { g.globalAlpha = held ? .42 : .34; zug(0, 1, hell, dick); g.globalAlpha = 1; }
  zug(von, bis, hell, dick);
  if (klein) return;
  punkt(0, 4.5, held ? '#1b1b1b' : ton('karte'), hell, 2.2); if (bis < 1 && !von) punkt(bis, 5.5, hell, 'rgba(0,0,0,.35)', 2);
  if (o.zeiger != null) punkt(o.zeiger, 6.5, '#E8902A', '#fff', 2.2);
}

/* Das Profil der ganzen Strecke mit Kilometern darunter: gefahren kräftig, der Rest halb durchsichtig. Anstiege bernstein ab
   2,5 %, rot ab 6 %, wie in der Fahrt. Wer darauf zeigt, sieht Höhe, Kilometer und Steigung. */
export function streckenprofil(cv: HTMLCanvasElement, p: Profil, o: { bis?: number; zeiger?: number | null } = {}) {
  const z = leinwand(cv); if (!z) return; const { g, w, h } = z, bis = o.bis ?? 1, fuss = 20, kopf = 22, unten = h - fuss, lo = Math.min(...p.ele), hi = Math.max(...p.ele), sp = Math.max(hi - lo, 30), n = Math.max(2, Math.min(360, Math.floor(w / 3)));
  const X = (a: number) => 1 + a * (w - 2), Y = (a: number) => unten - 4 - (hoeheBei(p, a) - lo) / sp * (unten - kopf - 4);
  const farbe = (a: number) => { const s = steigungBei(p, a); return ton(s >= 6 ? 'rot' : s >= 2.5 ? 'achtung' : 'tanne'); };
  const teil = (a: number, b: number, stark: number) => {
    if (b <= a) return; g.save(); g.beginPath(); const links = X(a) - (a ? 0 : 3), rechts = X(b) + (b < 1 ? 0 : 3); g.rect(links, 0, rechts - links, h); g.clip();
    g.beginPath(); g.moveTo(X(0), unten); for (let i = 0; i <= n; i++) g.lineTo(X(i / n), Y(i / n)); g.lineTo(X(1), unten); g.closePath(); const f = g.createLinearGradient(0, kopf, 0, unten), t = ton('tanne'); f.addColorStop(0, t); f.addColorStop(1, t + '10'); g.globalAlpha = .3 * stark; g.fillStyle = f; g.fill();
    g.globalAlpha = stark; g.lineWidth = 2.6; g.lineCap = g.lineJoin = 'round';
    /* gleiche Farbe am Stück, sonst sieht man die Nähte */
    for (let i = 0; i < n;) { const c = farbe((i + .5) / n); let j = i + 1; while (j < n && farbe((j + .5) / n) === c) j++; g.beginPath(); g.moveTo(X(i / n), Y(i / n)); for (let k = i + 1; k <= j; k++) g.lineTo(X(k / n), Y(k / n)); g.strokeStyle = c; g.stroke(); i = j; }
    g.restore();
  };
  teil(bis, 1, .36); teil(0, bis, 1);
  const km = p.dist / 1000, st = kmSchritt(km, Math.max(2, Math.floor(w / 80))); schrift(g, 12); g.fillStyle = ton('fg3'); g.textBaseline = 'bottom';
  for (let k = 0; k < km && X(k / km) < w - 66; k += st) { g.textAlign = k ? 'center' : 'left'; g.fillText(fmt(k, st < 1 ? 1 : 0), X(k / km), h - 1); }
  g.textAlign = 'right'; g.fillText(`${fmt(km, 1)} km`, w, h - 1);
  if (bis < 1) { g.fillStyle = ton('karte'); g.beginPath(); g.arc(X(bis), Y(bis), 6.5, 0, 7); g.fill(); g.fillStyle = ton('fg'); g.beginPath(); g.arc(X(bis), Y(bis), 4.2, 0, 7); g.fill(); }
  const zeig = o.zeiger, a = zeig ?? p.ele.indexOf(hi) / (p.ele.length - 1), x = X(a), y = Y(a);
  if (zeig != null) { g.fillStyle = ton('fg3'); g.fillRect(x - .5, kopf - 2, 1, unten - kopf + 2); g.beginPath(); g.arc(x, y, 5.5, 0, 7); g.fillStyle = '#E8902A'; g.fill(); g.strokeStyle = ton('karte'); g.lineWidth = 2; g.stroke(); }
  /* oben: die gezeigte Stelle, sonst wie hoch der höchste Punkt liegt */
  schrift(g, 13, zeig != null ? 600 : 500); const s = steigungBei(p, a), t = zeig != null ? `${fmt(hoeheBei(p, a))} m · km ${fmt(a * km, 1)} · ${fmt(s, 1)} %` : `${fmt(hi)} m`, tb = g.measureText(t).width; g.textAlign = 'left'; g.textBaseline = 'top'; g.fillStyle = ton(zeig != null ? 'fg' : 'fg2'); g.fillText(t, clamp(x - tb / 2, 0, w - tb), 0);
}

/* Das Profil am unteren Rand der Fahrt: Gefahrenes hell, der größte Anstieg kräftig, der Punkt bin ich */
export function fahrtProfil(cv: HTMLCanvasElement, rt: Bahn, anteil: number, hervor: { s: number; top: number } | null) {
  const z = leinwand(cv); if (!z) return; const { g, w, h } = z, e = rt.ele, n = e.length - 1, st = Math.max(1, Math.floor(n / 400));
  let lo = Infinity, hi = -Infinity; for (const v of e) { lo = Math.min(lo, v); hi = Math.max(hi, v); }
  const X = (i: number) => i / n * w, Y = (i: number) => h - 5 - (e[i] - lo) / Math.max(hi - lo, 30) * (h - 16);
  const flaeche = () => { g.beginPath(); g.moveTo(0, h); for (let i = 0; i <= n; i += st) g.lineTo(X(i), Y(i)); g.lineTo(w, Y(n)); g.lineTo(w, h); g.closePath(); };
  flaeche(); g.fillStyle = auf(.2); g.fill();
  if (hervor) { g.save(); g.beginPath(); g.rect(X(hervor.s / rt.step), 0, X((hervor.top - hervor.s) / rt.step), h); g.clip(); flaeche(); g.fillStyle = auf(.22); g.fill(); g.restore(); }
  g.save(); g.beginPath(); g.rect(0, 0, anteil * w, h); g.clip(); flaeche(); g.fillStyle = auf(.86); g.fill(); g.restore();
  const i = clamp(Math.round(anteil * n), 0, n), x = clamp(X(i), 6, w - 6); g.fillStyle = '#E8902A'; g.strokeStyle = '#fff'; g.lineWidth = 2; g.beginPath(); g.arc(x, Y(i), 5.5, 0, 7); g.fill(); g.stroke();
}

/* FTP über die Zeit als Treppe auf dem Helden, an jeder Stufe der Wert, das Ziel gestrichelt darüber */
export function treppe(cv: HTMLCanvasElement, V: { start: string; ftp: number }[], ziel = 0) {
  const z = leinwand(cv); if (!z || !V.length) return; const { g, w, h } = z;
  const t0 = Date.parse(V[0].start), t1 = Math.max(Date.now(), t0 + 864e5), lo = Math.min(...V.map(p => p.ftp)) - 12, hi = Math.max(ziel, ...V.map(p => p.ftp)) + 12;
  const X = (t: number) => 6 + (w - 60) * (t - t0) / (t1 - t0), Y = (x: number) => h - 8 - (h - 44) * (x - lo) / (hi - lo);
  if (ziel) { g.setLineDash([3, 5]); g.strokeStyle = auf(.6); g.lineWidth = 1.2; g.beginPath(); g.moveTo(0, Y(ziel)); g.lineTo(w, Y(ziel)); g.stroke(); g.setLineDash([]); schrift(g, 13); g.fillStyle = auf(.8); g.textAlign = 'left'; g.textBaseline = 'bottom'; g.fillText(`Ziel ${fmt(ziel)} W`, 0, Y(ziel) - 5); }
  const weg = () => { g.beginPath(); g.moveTo(X(t0), Y(V[0].ftp)); V.forEach((p, i) => { const x = X(Date.parse(p.start)); if (i) { g.lineTo(x, Y(V[i - 1].ftp)); g.lineTo(x, Y(p.ftp)); } }); g.lineTo(X(t1), Y(V[V.length - 1].ftp)); };
  weg(); g.lineTo(X(t1), h); g.lineTo(X(t0), h); g.closePath(); const f = g.createLinearGradient(0, 0, 0, h); f.addColorStop(0, auf(.26)); f.addColorStop(1, auf(0)); g.fillStyle = f; g.fill();
  weg(); g.strokeStyle = '#fff'; g.lineWidth = 2.4; g.lineJoin = g.lineCap = 'round'; g.stroke();
  let xVor = 1e9; for (let i = V.length - 1; i >= 0; i--) {   // von hinten: die jetzige FTP steht immer da
    const p = V[i], x = X(Date.parse(p.start)), y = Y(p.ftp), letzter = i === V.length - 1; g.fillStyle = '#fff'; g.beginPath(); g.arc(x, y, letzter ? 5 : 3.2, 0, 7); g.fill();
    if (xVor - x > 62) { schrift(g, 13, letzter ? 650 : 500); g.textAlign = x > w - 70 ? 'right' : 'left'; g.textBaseline = 'bottom'; g.fillStyle = letzter ? '#fff' : auf(.8); g.fillText(`${fmt(p.ftp)} W`, x, y - 9); xVor = g.textAlign === 'right' ? x - 50 : x; }
  }
}

/* Umriss einer Strecke als Zeichen, an dem man sie erkennt (Pfad in 24 × 24); ohne Punkte zwei Höhenlinien */
const umrisse = new Map<string, string>();
export function umriss(id: string, line: [number, number][] | undefined) {
  const da = umrisse.get(id); if (da != null) return da;
  let d = 'M3 15c4-7 7 2 11-4s4-5 7-4M3 20c5-6 8 1 12-4s4-4 6-4';
  if (line && line.length > 3) {
    const st = Math.max(1, Math.floor(line.length / 60)), p = line.filter((_, i) => i % st === 0 || i === line.length - 1), a = p.map(x => x[0]), b = p.map(x => x[1]), a0 = Math.min(...a), a1 = Math.max(...a), b0 = Math.min(...b), b1 = Math.max(...b), k = Math.cos((a0 + a1) / 2 * Math.PI / 180), w = Math.max((b1 - b0) * k, 1e-9), h = Math.max(a1 - a0, 1e-9), m = Math.min(18 / w, 18 / h);
    d = p.map((x, i) => `${i ? 'L' : 'M'}${((24 - w * m) / 2 + (x[1] - b0) * k * m).toFixed(1)} ${((24 - h * m) / 2 + (a1 - x[0]) * m).toFixed(1)}`).join('');
  }
  umrisse.set(id, d); return d;
}
