/* Die Karte aller Draußen-Fahrten am Mac (Wunsch von Lukas, 01.01.2027, wie am iPhone in HandyKarte.swift): Satellitenbild von
   Apple, darauf jede Straße einmal, in der Farbe und Breite dafür, wie viele Fahrten sie schon hatten. Die Bilder macht der
   Helfer (app/karte.cjs), sie kommen über die App selbst; ohne Bild bleibt der Grund dunkel und die Straßen stehen trotzdem da.
   Ziehen schiebt, Rollen und Aufziehen zoomt. Beim Bewegen wandert das letzte Bild mit, nach kurzer Ruhe kommt ein scharfes. */
import type { FahrtKurz } from '../kern/typen';
import { fmt } from '../kern/format';
import { kartenjahr, OFT, oftName, oftStufe } from '../kern/spuren';
import { ton } from './bild';
import { FEIN, type Netzbild } from './spurenwerker';

const W = window.wattbuch, BREIT = [2, 2.4, 2.8, 3.3, 3.9], SAUM = 'rgba(0,0,0,.5)', NAH = 1.3e8, RUHIG = matchMedia('(prefers-reduced-motion: reduce)'), DUNKEL = matchMedia('(prefers-color-scheme: dark)');
const E = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;
const clamp = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));
type Art = 'satellit' | 'karte' | 'foto';
interface Blick { x: number; y: number; s: number }                          // Mitte (Welt von 0 bis 1) und Punkte je Welt
interface Foto { x: number; y: number; w: number; h: number; bild: ImageBitmap; seit: number }
interface Buch { marke: string; netz: Netzbild; fahrten: number; km: number; ids: string[] }

/* ---------- Was auf die Karte kommt ---------- */
interface Draussen { id: string; start: string; km: number; jahr: number }
let spuren: Awaited<ReturnType<typeof W.spuren>> = null, alle: Draussen[] = [], jahre: number[] = [], vorn = 0;   // vorn: das Jahr, mit dem die Karte aufgeht
const buecher = new Map<number, Buch>(), mitWeg = (j: number) => alle.filter(f => !j || f.jahr === j);
/* Alle Draußen-Fahrten mit Weg, die jüngsten zuerst: die eigenen, dazu aus Strava, was Wattbuch nicht hat */
function sammle(fahrten: FahrtKurz[]) {
  const s = spuren || {}, hier = new Set(fahrten.map(f => f.stravaId)), e = (id: string, start: string, km: number): Draussen => ({ id, start, km, jahr: new Date(start).getFullYear() });
  alle = [...fahrten.filter(f => f.draussen && f.stravaId && s[f.stravaId]).map(f => e(f.stravaId!, f.start, f.km)), ...Object.entries(s).filter(([id, x]) => x[2] && !hier.has(id)).map(([id, x]) => e(id, x[2]!, x[3] || 0))].sort((a, b) => b.start.localeCompare(a.start));
  jahre = [...new Set(alle.map(f => f.jahr))].sort((a, b) => b - a); vorn = kartenjahr(alle.map(f => f.jahr));
}
let werker: Worker | null = null, frageN = 0; const offeneFragen = new Map<number, (b: Netzbild) => void>();
function rechne(wege: string[]): Promise<Netzbild> {
  if (!werker) { werker = new Worker(new URL('./spurenwerker.ts', import.meta.url), { type: 'module' }); werker.onmessage = e => { offeneFragen.get(e.data.n)?.(e.data.bild); offeneFragen.delete(e.data.n); }; }
  return new Promise(ja => { offeneFragen.set(++frageN, ja); werker!.postMessage({ n: frageN, wege }); });
}
/* Jahr 0 = alle. Gerechnet wird nur, wenn sich an den Wegen etwas geändert hat. */
async function buch(j: number): Promise<Buch> {
  const l = mitWeg(j), ids = l.map(f => f.id), marke = ids.map(i => i + (spuren![i][1] ? '!' : '')).join(), da = buecher.get(j); if (da && da.marke === marke) return da;
  /* die genauen nach vorn: Sie zeichnen die Straße, die groben zählen nur mit */
  const netz = await rechne([...ids.filter(i => spuren![i][1]), ...ids.filter(i => !spuren![i][1])].map(i => spuren![i][0]));
  const b = { marke, netz, fahrten: l.length, km: l.reduce((s, f) => s + f.km, 0), ids }; buecher.set(j, b); return b;
}

/* ---------- Bilder von Apple ---------- */
async function hole(r: { x: number; y: number; w: number; h: number }, b: number, t: number, art: Art, platz: string): Promise<ImageBitmap | null | 'alt'> {
  try {
    const q = new URLSearchParams({ x: String(r.x), y: String(r.y), w: String(r.w), h: String(r.h), b: String(Math.round(b)), t: String(Math.round(t)), art, platz, dunkel: DUNKEL.matches ? '1' : '0' });
    const a = await fetch('/karte/bild?' + q); if (a.status === 204) return 'alt'; if (a.headers.get('content-type') !== 'image/jpeg') return null;
    return await createImageBitmap(await a.blob());
  } catch { return null; }
}

/* ---------- Zeichnen ---------- */
function flaeche(cv: HTMLCanvasElement) {
  const d = devicePixelRatio || 1, b = cv.clientWidth, t = cv.clientHeight; if (!b || !t) return null;
  if (cv.width !== Math.round(b * d) || cv.height !== Math.round(t * d)) { cv.width = Math.round(b * d); cv.height = Math.round(t * d); }
  const g = cv.getContext('2d', { alpha: false })!; g.setTransform(d, 0, 0, d, 0, 0); return { g, b, t };
}
const passend = (n: Netzbild, b: number, t: number, r: { o: number; u: number; s: number }): Blick => {
  const [x0, y0, x1, y1] = n.rahmen, w = Math.max(x1 - x0, 4e-5), h = Math.max(y1 - y0, 4e-5), s = clamp(Math.min((b - 2 * r.s) / w, (t - r.o - r.u) / h), b * 2, NAH / 8);
  return { x: (x0 + x1) / 2, y: (y0 + y1) / 2 + (r.u - r.o) / 2 / s, s };
};
function netzAuf(g: CanvasRenderingContext2D, n: Netzbild, v: Blick, b: number, t: number, mal = 1) {
  const e = .45 / v.s; let f = 0; while (f + 1 < FEIN.length && FEIN[f + 1] <= e) f++;
  const ox = b / 2 - v.x * v.s, oy = t / 2 - v.y * v.s, rand = 6 / v.s, x0 = v.x - b / 2 / v.s - rand, x1 = v.x + b / 2 / v.s + rand, y0 = v.y - t / 2 / v.s - rand, y1 = v.y + t / 2 / v.s + rand;
  const wege = n.stufen.map(s => {
    const z = s[f], p = new Path2D(); let leer = true;
    for (let i = 0; i + 1 < z.ab.length; i++) {
      if (z.um[4 * i] > x1 || z.um[4 * i + 2] < x0 || z.um[4 * i + 1] > y1 || z.um[4 * i + 3] < y0) continue;
      leer = false; p.moveTo(z.xy[2 * z.ab[i]] * v.s + ox, z.xy[2 * z.ab[i] + 1] * v.s + oy);
      for (let k = z.ab[i] + 1; k < z.ab[i + 1]; k++) p.lineTo(z.xy[2 * k] * v.s + ox, z.xy[2 * k + 1] * v.s + oy);
    }
    return leer ? null : p;
  });
  /* nah dran etwas kräftiger; erst der dunkle Saum unter allen, dann von selten nach oft */
  const dick = mal * clamp(1 + Math.log2(v.s / 4e6) * .16, 1, 1.9); g.lineCap = g.lineJoin = 'round';
  wege.forEach((p, i) => { if (p) { g.strokeStyle = SAUM; g.lineWidth = BREIT[i] * dick + 2 * mal; g.stroke(p); } });
  wege.forEach((p, i) => { if (p) { g.strokeStyle = ton('oft' + i); g.lineWidth = BREIT[i] * dick; g.stroke(p); } });
}

/* ---------- Die Kachel über der Liste der Fahrten ---------- */
let kachelMarke = '', kachelFoto: ImageBitmap | null = null, kachelFuer = '';
async function kachel() {
  const k = E('kaK'), j = vorn; k.hidden = !j; if (!j) return;
  E('kaT').textContent = 'Karte ' + j;
  const b = await buch(j); if (vorn !== j) return; E('kaKm').textContent = fmt(b.km) + ' km';
  const cv = E<HTMLCanvasElement>('kaB'), z = flaeche(cv); if (!z) return;
  const marke = [b.marke, z.b, z.t, DUNKEL.matches].join(); if (marke === kachelMarke) return; kachelMarke = marke;
  const v = passend(b.netz, z.b, z.t, { o: 16, u: 16, s: 24 }), male = (f: ImageBitmap | null) => {
    const y = flaeche(cv); if (!y) return; y.g.fillStyle = ton('tief'); y.g.fillRect(0, 0, y.b, y.t);
    if (f) { y.g.drawImage(f, 0, 0, y.b, y.t); y.g.fillStyle = 'rgba(0,0,0,.18)'; y.g.fillRect(0, 0, y.b, y.t); }
    netzAuf(y.g, b.netz, v, y.b, y.t, .8);
  };
  const r = { x: v.x - z.b / 2 / v.s, y: v.y - z.t / 2 / v.s, w: z.b / v.s, h: z.t / v.s }, fuer = [r.x, r.y, r.w, r.h].join();
  if (kachelFoto && kachelFuer === fuer) { male(kachelFoto); return; }
  male(null); const f = await hole(r, z.b, z.t, 'foto', 'kachel'); if (kachelMarke !== marke) { if (f instanceof ImageBitmap) f.close(); return; }
  if (f instanceof ImageBitmap) { kachelFoto?.close(); kachelFoto = f; kachelFuer = fuer; k.dataset.foto = '1'; male(f); } else kachelMarke = '';   // ohne Internet: beim nächsten Mal wieder
}

/* ---------- Die große Karte ---------- */
let offen = false, jahr = 0, art: Art = 'satellit', v: Blick = { x: .5, y: .33, s: 3000 }, jetzt: Buch | null = null, fotos: Foto[] = [], umgebung: Foto | null = null;
let faellig = false, warteT = 0, nochT = 0, gleitet = 0, fassN = 0;
const cv = () => E<HTMLCanvasElement>('kaG');
function neuMalen() { if (!faellig && offen) { faellig = true; requestAnimationFrame(male); } }
function male() {
  faellig = false; if (!offen) return; const z = flaeche(cv()); if (!z) return; const { g, b, t } = z, now = performance.now(); let blendet = false;
  g.fillStyle = ton('tief'); g.fillRect(0, 0, b, t); g.imageSmoothingQuality = 'high';
  for (const f of umgebung ? [umgebung, ...fotos] : fotos) {
    const a = RUHIG.matches ? 1 : clamp((now - f.seit) / 220, 0, 1); if (a < 1) blendet = true;
    g.globalAlpha = a; g.drawImage(f.bild, (f.x - v.x) * v.s + b / 2, (f.y - v.y) * v.s + t / 2, f.w * v.s, f.h * v.s);
  }
  g.globalAlpha = 1; if (jetzt) netzAuf(g, jetzt.netz, v, b, t);
  /* ältere Bilder, die das neue ganz verdeckt, gehen weg */
  if (!blendet && fotos.length > 1) { const n = fotos[fotos.length - 1]; fotos = fotos.filter((f, i) => { const weg = f !== n && (i < fotos.length - 3 || (f.x >= n.x && f.y >= n.y && f.x + f.w <= n.x + n.w && f.y + f.h <= n.y + n.h)); if (weg) f.bild.close(); return !weg; }); }
  if (blendet) neuMalen();
}
function fotosWeg() { for (const f of fotos) f.bild.close(); umgebung?.bild.close(); fotos = []; umgebung = null; }
/* in den Grenzen bleiben: nicht über den Rand der Welt, nicht näher als Apples Bilder */
function setze(n: Blick) {
  const b = cv().clientWidth || 1, t = cv().clientHeight || 1, s = clamp(n.s, Math.max(b * 2, t * 1.2), NAH);
  v = { s, x: clamp(n.x, b / 2 / s, 1 - b / 2 / s), y: clamp(n.y, t / 2 / s, 1 - t / 2 / s) }; neuMalen();
  clearTimeout(warteT); warteT = window.setTimeout(scharf, 150);
}
const ausschnitt = (mal: number) => { const b = cv().clientWidth, t = cv().clientHeight, w = b * mal / v.s, h = t * mal / v.s; return { x: v.x - w / 2, y: v.y - h / 2, w, h, b, t }; };
async function scharf() {
  if (!offen || gleitet) return; clearTimeout(nochT);
  const r = ausschnitt(1), n = ++fassN, fuer = art, hell = DUNKEL.matches, da = fotos[fotos.length - 1]; if (!r.b) return;
  if (!da || da.x !== r.x || da.y !== r.y || da.w !== r.w) {
    const f = await hole(r, r.b, r.t, fuer, 'gross'); if (f === 'alt') return;
    if (!offen || fuer !== art || hell !== DUNKEL.matches) { f?.close(); return; }
    if (!f) { nochT = window.setTimeout(scharf, 6000); return; }            // kein Internet: später noch einmal
    fotos.push({ ...r, bild: f, seit: performance.now() }); E('karte').dataset.foto = '1'; neuMalen();
  }
  /* und in Ruhe ein gröberes der Umgebung, damit beim Schieben nichts Dunkles kommt */
  const w = ausschnitt(3), u = umgebung; if (n !== fassN || w.w > .5 || w.y < 0 || w.y + w.h > 1 || w.x < 0 || w.x + w.w > 1) return;
  if (u && u.w / w.w < 2.5 && u.w / w.w > .6 && Math.abs(u.x + u.w / 2 - v.x) < u.w * .17 && Math.abs(u.y + u.h / 2 - v.y) < u.h * .17) return;
  const f = await hole(w, r.b, r.t, fuer, 'umgebung'); if (!(f instanceof ImageBitmap)) return;
  if (!offen || fuer !== art || hell !== DUNKEL.matches) { f.close(); return; }
  umgebung?.bild.close(); umgebung = { ...w, bild: f, seit: 0 }; neuMalen();
}
/* Zoomen um eine Stelle auf dem Schirm, die dabei stehen bleibt */
function zoome(mal: number, px = cv().clientWidth / 2, py = cv().clientHeight / 2, von = v) {
  const s = clamp(von.s * mal, cv().clientWidth * 2, NAH), dx = px - cv().clientWidth / 2, dy = py - cv().clientHeight / 2; setze({ s, x: von.x + dx / von.s - dx / s, y: von.y + dy / von.s - dy / s });
}
function gleite(tu: (a: number) => void) {
  cancelAnimationFrame(gleitet); if (RUHIG.matches) { gleitet = 0; tu(1); return; } const ab = performance.now();
  const schritt = () => { const a = clamp((performance.now() - ab) / 260, 0, 1); gleitet = a < 1 && offen ? requestAnimationFrame(schritt) : 0; tu(1 - (1 - a) ** 3); }; gleitet = requestAnimationFrame(schritt);
}
const sprung = (mal: number, px?: number, py?: number) => { const von = v; gleite(a => zoome(mal ** a, px, py, von)); };
const schiebe = (dx: number, dy: number) => { const von = v; gleite(a => setze({ s: von.s, x: von.x + dx * a / von.s, y: von.y + dy * a / von.s })); };

function knoepfe() {
  const box = E('kaJ'); box.innerHTML = ''; box.hidden = !jahre.length;
  for (const j of jahre.length > 1 ? [...jahre, 0] : jahre) { const b = document.createElement('button'); b.type = 'button'; b.textContent = j ? String(j) : 'Alle'; b.classList.toggle('on', j === jahr); b.onclick = () => { if (jahr !== j) { jahr = j; knoepfe(); zeige(true); } }; box.appendChild(b); }
  E('karte').querySelectorAll<HTMLElement>('[data-art]').forEach(b => b.classList.toggle('on', b.dataset.art === art)); E('karte').dataset.grund = art === 'karte' && !DUNKEL.matches ? 'hell' : 'dunkel';
}
/* Wie weit, wie oft, und welche Farbe was heißt */
function fuss(b: Buch) {
  E('kaW').textContent = fmt(b.km); E('kaN').textContent = b.fahrten === 1 ? '1 Fahrt' : fmt(b.fahrten) + ' Fahrten'; const l = E('kaL'); l.innerHTML = '';
  for (let i = 0; i < OFT.length && i <= oftStufe(b.netz.meist); i++) { const e = document.createElement('span'), s = document.createElement('i'); s.style.background = `var(--oft${i})`; e.append(s, oftName(i)); l.appendChild(e); }
}
async function zeige(rahmen: boolean) {
  const j = jahr, b = await buch(j); if (!offen || jahr !== j) return; jetzt = b; fuss(b);
  if (rahmen) { const c = cv(); setze(passend(b.netz, c.clientWidth, c.clientHeight, { o: 84, u: 120, s: 50 })); } else neuMalen();   // genauere Wege verschieben den Ausschnitt nicht
  W.spurenHolen([...b.ids, ...alle.map(f => f.id)]);                         // dieses Jahr zuerst, dann der Rest
}

export const strassen = {
  get offen() { return offen; },
  get stand() { return { offen, jahr, art, ...v, fotos: fotos.length, umgebung: !!umgebung, fahrten: jetzt?.fahrten || 0, meist: jetzt?.netz.meist || 0 }; },
  /* Fahrten oder Wege haben sich geändert, oder die Liste der Fahrten geht auf */
  async neu(f: FahrtKurz[]) {
    spuren = await W.spuren(); sammle(f);
    if (offen) { if (!jahre.length) { strassen.zu(); return; } if (jahr && !jahre.includes(jahr)) { jahr = vorn; knoepfe(); zeige(true); } else { knoepfe(); zeige(false); } } else await kachel();
  },
  async auf() { if (offen || !jahre.length) return; offen = true; jahr = vorn; jetzt = null; document.body.dataset.karte = '1'; knoepfe(); zeige(true); },
  zu() { if (!offen) return; offen = false; cancelAnimationFrame(gleitet); gleitet = 0; clearTimeout(warteT); clearTimeout(nochT); delete document.body.dataset.karte; delete E('karte').dataset.foto; setTimeout(() => { if (!offen) fotosWeg(); }, 300); kachel(); },
  groesse() { if (offen) setze(v); else if (jahre.length) kachel(); },
  farben() { kachelMarke = ''; if (offen) { fotosWeg(); knoepfe(); setze(v); } else if (jahre.length) kachel(); },
  taste(e: KeyboardEvent) {
    const s = 160, t: Record<string, () => void> = { Escape: strassen.zu, '+': () => sprung(2), '=': () => sprung(2), '-': () => sprung(.5), ArrowLeft: () => schiebe(-s, 0), ArrowRight: () => schiebe(s, 0), ArrowUp: () => schiebe(0, -s), ArrowDown: () => schiebe(0, s) };
    if (t[e.key]) { e.preventDefault(); t[e.key](); }
  }
};

{
  const c = cv(); let zieht: { x: number; y: number; von: Blick } | null = null;
  c.onpointerdown = e => { if (e.button) return; cancelAnimationFrame(gleitet); gleitet = 0; zieht = { x: e.clientX, y: e.clientY, von: v }; c.setPointerCapture(e.pointerId); c.classList.add('zieht'); };
  c.onpointermove = e => { if (zieht) setze({ s: zieht.von.s, x: zieht.von.x - (e.clientX - zieht.x) / zieht.von.s, y: zieht.von.y - (e.clientY - zieht.y) / zieht.von.s }); };
  c.onpointerup = c.onpointercancel = () => { zieht = null; c.classList.remove('zieht'); };
  c.ondblclick = e => sprung(e.shiftKey ? .5 : 2, e.offsetX, e.offsetY);
  /* Aufziehen auf dem Trackpad kommt als Rollen mit Strg */
  c.addEventListener('wheel', e => { e.preventDefault(); if (zieht) return; cancelAnimationFrame(gleitet); gleitet = 0; zoome(Math.exp(-clamp(e.deltaY * (e.deltaMode ? 16 : 1), -120, 120) * (e.ctrlKey ? .012 : .0028)), e.offsetX, e.offsetY); }, { passive: false });
  E('kaK').onclick = () => strassen.auf(); E('kaZ').onclick = () => strassen.zu(); E('kaP').onclick = () => sprung(2); E('kaM').onclick = () => sprung(.5);
  E('karte').querySelectorAll<HTMLElement>('[data-art]').forEach(b => { b.onclick = () => { if (art === b.dataset.art) return; art = b.dataset.art as Art; fotosWeg(); knoepfe(); setze(v); }; });
}
