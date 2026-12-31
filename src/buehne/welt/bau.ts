/* Was am Weg steht: Wälder, Alleen, Wiesenblumen, Zäune mit Kühen, Dörfer, Tunnel, Brücken, Tore. Wald entsteht in Feldern
   von 256 m rund um den Fahrer, alles andere in Stücken von 240 m entlang der Straße; hinten verschwindet es wieder.
   Was wo steht, ist je Strecke fest. Aufbau wie apple/Wattbuch/Welt/Bau.swift. */
import * as THREE from 'three';
import type { Kurve, Naehe } from '../../kern/kurve';
import { stelle } from '../../kern/kurve';
import { Zufall, ende, mitte, saatAus, type Szene } from '../../kern/szenen';
import type { Gelaende } from './gelaende';
import type { Stufe } from './guete';
import { WEISS, Vorraete, lage, type Satz } from './dinge';
import { Schattenkarte, type Schattenart } from './schatten';
import { Netz, mal, misch, norm, plus, rgb, type RGB, type V } from './netz';
import { SANFT, dingStoff, wasserStoff } from './stoff';
import { fbm, lerp, smooth, wert } from './rauschen';

const FELD = 256, WEITFELD = 1024, STUECK = 240, R = 6.9;
export const VIADUKT = 118, WINDMAST = 34;
const LAUB = [0x8CC552, 0x6FB54E, 0xA9D05A, 0x5BA65C, 0x7FBF62].map(rgb), BUNT = [0xF5A95C, 0xF6A9BC, 0xF8D264, 0xEE8468].map(rgb), NADEL = [0x44977A, 0x55A67F, 0x398674, 0x6BB283].map(rgb);
const WAND = [0xFFF3DF, 0xFFDDB0, 0xF9C2A6, 0xCFE6E2, 0xF3D3DC, 0xE4E9C6].map(rgb), DACH = [0xE0705A, 0xD98548, 0xB85A72, 0x6D86B4, 0x4F9C95].map(rgb), WIMPEL = [0xE2556B, 0xF7BE57, 0xFFF3DF, 0x4FA9A4].map(rgb);
const STEIN = rgb(0xEAD8C8), CREME = rgb(0xFFF3DF), ROT = rgb(0xDE6A55), GRAS = rgb(0x8FC75A), FELS = rgb(0xCDB8AC), GELB = rgb(0xF7BE57);

export interface Ort { p: V; t: V; r: V }
/* s = Meter auf der Runde, q = Meter rechts der Mitte; dazu Richtung vor und rechts */
export function ort(k: Kurve, s: number, q = 0): Ort {
  const [i, f] = stelle(k, s), t = norm([lerp(k.tx[i], k.tx[i + 1], f), 0, lerp(k.tz[i], k.tz[i + 1], f)]), r: V = [-t[2], 0, t[0]];
  return { p: plus([lerp(k.x[i], k.x[i + 1], f), lerp(k.y[i], k.y[i + 1], f), lerp(k.z[i], k.z[i + 1], f)], r, q), t, r };
}
export function windradOrt(k: Kurve, gel: Gelaende, e: Szene, i: number): V { const w = new Zufall(e.saat + i * 977), o = ort(k, Math.min(k.len, e.s + e.laenge * (i + .5) / 4), e.seite * w.r(48, 130)); return [o.p[0], gel.hoehe(o.p[0], o.p[2]), o.p[2]]; }
export const istMuehle = (e: Szene, i: number) => i === 1 && e.saat % 2 === 0;

interface Feld { saetze: Satz[]; fest: THREE.Object3D[]; decken: [number, number, number, number, number, number][]; x: number; z: number }
/* fester Würfel je Ding, 0 … 1 */
const los = (s: Satz) => Math.abs(s.m[12] * 7.13 + s.m[14] * 3.7) % 1;
interface Mehr { a?: RGB; b?: RGB; weit?: number; sch?: [number, number, Schattenart]; gy?: number }

export class Bau {
  readonly group = new THREE.Group(); private vorrat: Vorraete; private karte = new Schattenkarte();
  private wald = new Map<string, Feld>(); private fern = new Map<string, Feld>(); private stuecke = new Map<number, Feld>(); private mitten: [number, number][] = [];
  private fest = dingStoff(false); private wasser = wasserStoff(); private letzt = [1e9, 0, 0, 0]; private art: (nr: number) => number;
  dichte = 0; private bunt: number;   // Anteil der bunten Bäume: im Spätsommer mehr

  constructor(private k: Kurve, private nh: Naehe, private gel: Gelaende, private szenen: Szene[], netze: Record<string, THREE.BufferGeometry>, private seed: number, private id: string, private tore: number[]) {
    this.vorrat = new Vorraete(netze); this.group.add(this.vorrat.group);
    for (let s = 0; s < k.len; s += STUECK) { const p = ort(k, Math.min(k.len, s + STUECK / 2)).p; this.mitten.push([p[0], p[2]]); }
    this.bunt = gel.land.ton === 1 ? .34 : .13;
    this.art = nr => fbm(nr * .37 + seed, 5.5);
  }
  private boden(s: number, q: number): V { const p = ort(this.k, s, q).p; return [p[0], this.gel.hoehe(p[0], p[2]), p[2]]; }
  private neu(x: number, z: number): Feld { return { saetze: [], fest: [], decken: [], x, z }; }
  private setz(f: Feld, t: string, p: V, fx: number, fz: number, g = 1, m: Mehr = {}) { f.saetze.push({ t, m: lage(p[0], p[1], p[2], fx, fz, g, (m.gy ?? 1) * g), a: m.a ?? WEISS, b: m.b ?? WEISS, weit: m.weit ?? 9e9, sch: m.sch }); }
  private baue(f: Feld, n: Netz) { if (n.leer) return; const e = new THREE.Mesh(n.geo(), this.fest); e.matrixAutoUpdate = false; f.fest.push(e); this.group.add(e); }
  /* Wo kein Baum stehen darf: am Tunnel, am See, im Dorf, unter der Bahn */
  private frei(i: number, d: number): boolean {
    if (i < 0) return true; const s = i / (this.k.n - 1) * this.k.len;
    for (const e of this.szenen) {
      if (s < e.s - 50 || s > ende(e) + 50) continue;
      if (e.art === 'tunnel' && s > e.s - 8 && s < ende(e) + 8 && d < 52 || e.art === 'bruecke' && Math.abs(mitte(e) - s) < 42 && d < 92 || e.art === 'dorf' && s > e.s - 6 && s < ende(e) + 6 && d < 50 || e.art === 'viadukt' && Math.abs(mitte(e) - s) < 14) return false;
    }
    return true;
  }
  private imTunnel(s: number, mehr = 0) { return this.szenen.some(e => e.art === 'tunnel' && s > e.s - mehr && s < ende(e) + mehr); }
  private amSee(s: number, d: number) { return this.szenen.some(e => e.art === 'bruecke' && Math.abs(mitte(e) - s) < d); }
  private imDorf(s: number) { return this.szenen.some(e => e.art === 'dorf' && s > e.s - 4 && s < ende(e) + 4); }

  private baum(f: Feld, p: V, dicht: number, ton: number, g: number, dreh: number) {
    const fx = Math.cos(dreh), fz = Math.sin(dreh), hell = .9 + (ton * 37 % 1) * .2, w = Math.floor(ton * 97) % 5;
    if (dicht > .46 && ton > .22) { const t = ['tanne1', 'tanne2', 'tanne1', 'tanne2', 'tanne3'][w], h = t === 'tanne1' ? 7.8 : t === 'tanne2' ? 9.8 : 4.2; this.setz(f, t, p, fx, fz, g, { a: mal(NADEL[Math.floor(ton * 40) % 4], hell), sch: [h * g, 2 * g, 'spitz'] }); }
    else { const t = ['baum1', 'baum2', 'baum3', 'birke', 'baum1'][w], farbe = (ton * 211 % 1) < this.bunt ? BUNT[Math.floor(ton * 1013) % 4] : LAUB[Math.floor(ton * 50) % 5]; this.setz(f, t, p, fx, fz, g, { a: mal(farbe, hell), sch: [7 * g, (t === 'birke' ? 1.4 : 2.3) * g, 'krone'] }); }
  }
  private *waldfeld(cx: number, cz: number): Generator<void, Feld> {
    const f = this.neu((cx + .5) * FELD, (cz + .5) * FELD), w = new Zufall(Math.imul(cx, 73856093) ^ Math.imul(cz, 19349663));
    for (let i = 0; i < 190; i++) {
      if (i % 12 === 0) yield;
      const x = (cx + w.rnd()) * FELD, z = (cz + w.rnd()) * FELD, g = .7 + w.rnd() * .8, dreh = w.rnd() * 6, wahl = w.rnd(), ton = w.rnd(), dicht = this.gel.wald(x, z);
      if (dicht < .5 && wahl > .16) continue;
      const [d, , nr] = this.nh.nah(x, z); if (d < 10.5 || !this.frei(nr, d)) continue;
      this.baum(f, [x, this.gel.hoehe(x, z) - .15, z], dicht, ton, g, dreh);
    }
    return f;
  }

  /* ---------- Ein Stück der Straße ---------- */
  private *stueck(nr: number): Generator<void, Feld> {
    const k = this.k, ab = nr * STUECK, bis = Math.min(k.len, ab + STUECK), f = this.neu(...this.mitten[nr]), hier = (s: number) => s >= ab && s < bis;
    const an = (s: number, q: number, t: string, g = 1, m: Mehr = {}, zu: 'vor' | 'zurueck' | 'innen' | 'quer' = 'zurueck') => { const o = ort(k, s, q), i = -Math.sign(q) || 1, z = zu === 'vor' ? o.t : zu === 'zurueck' ? mal(o.t, -1) : zu === 'innen' ? mal(o.r, i) : o.r; this.setz(f, t, this.boden(s, q), z[0], z[2], g, m); };
    const raster = (schritt: number, tu: (s: number) => void) => { for (let s = Math.ceil(ab / schritt) * schritt; s < bis; s += schritt) if (s > 4 && s < k.len - 4) tu(s); };
    raster(35, s => { if (!this.imTunnel(s, 4) && !this.amSee(s, 36)) for (const q of [-5.7, 5.7]) an(s, q, 'pfosten', 1, { weit: 260, sch: [1.1, .1, 'stab'] }); });
    yield;
    /* Kurventafeln außen an engen Kurven */
    let tafel = -99;
    for (let i = Math.max(6, stelle(k, ab)[0]); i < Math.min(k.n - 6, stelle(k, bis)[0]); i += 2) { const s = i / (k.n - 1) * k.len; if (Math.abs(k.c[i]) < 1 / 85 || s - tafel < 13 || this.imTunnel(s, 30)) continue; tafel = s; an(s, k.c[i] > 0 ? -6.8 : 6.8, k.c[i] > 0 ? 'tafel' : 'tafel_links', 1.15, { weit: 420, sch: [2, .8, 'klotz'] }); }
    yield;
    /* Alleen: streckenweise Bäume in gleichem Abstand; ihre Schatten machen das Tempo sichtbar */
    raster(13, s => {
      if (s < 20 || wert(s / 420 + this.seed, 3.5) < .56) return; const sorte = Math.floor(wert(Math.floor(s / 700) * 1.7, 8) * 3.99), t = ['pappel', 'baum2', 'birke', 'baum1'][sorte], farbe = LAUB[Math.floor(wert(Math.floor(s / 700) * 2.3, 4) * 4.99)];
      for (const q of [-9, 9]) { const p = this.boden(s, q), [d, , i] = this.nh.nah(p[0], p[2]); if (d < 8 || !this.frei(i, 9)) continue; const g = .95 + wert(s, q) * .25, w = s * 1.3 + q; this.setz(f, t, plus(p, [0, -.15, 0]), Math.cos(w), Math.sin(w), g, { a: mal(farbe, .94 + wert(q, s) * .12), sch: [(t === 'pappel' ? 9.6 : 7) * g, (t === 'pappel' ? 1.1 : 2) * g, 'krone'] }); }
    });
    yield;
    /* Am Rand: Gras, Blumen, Büsche, Steine, Pilze */
    const w = new Zufall(saatAus(this.id + nr));
    let zahl = 0; for (let s = ab; s < bis; s += 1.1) {
      if (++zahl % 16 === 0) yield;
      const q = (w.rnd() < .5 ? -1 : 1) * (5.9 + w.rnd() ** 1.7 * 15), was = w.rnd(), g = w.r(.85, 1.6), dreh = w.rnd() * 6; if (this.imTunnel(s, 3) || this.amSee(s, 34) || s < 1) continue;
      const p = this.boden(s, q), [d] = this.nh.nah(p[0], p[2]); if (d < 5.5) continue; const fx = Math.cos(dreh), fz = Math.sin(dreh), fleck = wert(s / 55, this.seed);
      if (was < .56) this.setz(f, 'gras', p, fx, fz, g * 1.15, { a: misch(LAUB[2], LAUB[1], w.rnd()), weit: 95 });
      else if (was < .82) { if (fleck > .42) this.setz(f, fleck > .62 ? 'blume1' : 'blume2', p, fx, fz, g * 1.1, { a: [rgb(0xFF9DB4), rgb(0xFFF6E6), rgb(0x9A8FF0), rgb(0xFFB24D)][Math.floor(wert(s / 90, 3) * 3.99)], weit: 95 }); else this.setz(f, 'gras', p, fx, fz, g, { a: LAUB[0], weit: 95 }); }
      else if (was < .90) this.setz(f, was < .85 ? 'busch2' : 'busch1', p, fx, fz, g, { a: LAUB[Math.floor(was * 1000) % 5], b: [ROT, rgb(0xF7D05A), rgb(0xFFFFFF)][Math.floor(was * 3000) % 3], weit: 380, sch: [1.2 * g, .9 * g, 'krone'] });
      else if (was < .945) this.setz(f, 'stein' + (1 + Math.floor(was * 900) % 3), p, fx, fz, g * .75, { weit: 300, sch: [.7 * g, .7 * g, 'krone'] });
      else if (was < .965) this.setz(f, 'pilz', p, fx, fz, g * 1.2, { weit: 70 });
    }
    /* Weiden mit Zaun und Kühen, Sonnenblumenfelder */
    yield; const wo = this.art(nr);
    if (wo > .52 && !this.szenen.some(e => (e.art === 'dorf' || e.art === 'tunnel' || e.art === 'bruecke') && e.s < bis + 20 && ende(e) > ab - 20)) {
      const seite = w.rnd() < .5 ? -1 : 1; let vor: V | null = null;
      for (let s = ab + 6; s < bis - 4; s += 2.4) { const p = this.boden(s, seite * 7.6), v = vor; vor = p; if (!v || this.nh.nah(p[0], p[2])[0] < 7) continue; const m: V = [(p[0] + v[0]) / 2, (p[1] + v[1]) / 2, (p[2] + v[2]) / 2]; this.setz(f, 'zaun', m, -(p[2] - v[2]), p[0] - v[0], 1, { weit: 260 }); }
      for (let i = 0; i < 6; i++) { const p = this.boden(ab + w.r(20, STUECK - 20), seite * w.r(12, 34)), a = w.rnd() * 6; if (this.nh.nah(p[0], p[2])[0] > 10) this.setz(f, 'kuh', p, Math.cos(a), Math.sin(a), w.r(1, 1.2), { weit: 480, sch: [1.4, .8, 'klotz'] }); }
    } else if (wo < .40) { const seite = w.rnd() < .5 ? -1 : 1; for (let s = ab + 20; s < Math.min(bis, ab + 150); s += 1.7) for (const q of [8.4, 10.1, 11.8, 13.5]) { const x = s + w.r(-.4, .4); if (this.imTunnel(x, 10) || this.amSee(x, 45) || this.imDorf(x)) continue; const p = this.boden(x, seite * (q + w.r(-.3, .3))), o = ort(k, x); if (this.nh.nah(p[0], p[2])[0] > 7) this.setz(f, 'sonnenblume', p, -o.t[0] + w.r(-.4, .4), -o.t[2] + w.r(-.4, .4), w.r(.9, 1.2), { weit: 170 }); } }
    yield; this.tore.forEach((t, i) => { if (!hier(t)) return; const o = ort(k, t); this.setz(f, 'bogen', plus(o.p, [0, -.1, 0]), -o.t[0], -o.t[2], 1.04, { a: [ROT, GELB, rgb(0x4FA9A4)][i % 3] }); for (const q of [-6.9, 6.9]) this.setz(f, 'busch2', this.boden(t, q * 1.32), 1, 0, .9, { a: LAUB[1], b: GELB, sch: [8, .9, 'klotz'] }); });
    for (const e of this.szenen) if (hier(mitte(e))) { yield; this.szene(f, e, an); }
    return f;
  }

  private szene(f: Feld, e: Szene, an: (s: number, q: number, t: string, g?: number, m?: Mehr, zu?: 'vor' | 'zurueck' | 'innen' | 'quer') => void) {
    const k = this.k, w = new Zufall(e.saat), o = ort(k, mitte(e)), n = new Netz(), farbe = <T>(l: T[]) => l[Math.floor(w.rnd() * l.length) % l.length], hoch: V = [0, 1, 0];
    switch (e.art) {
      case 'tunnel': {
        /* Ein grüner Hügel über der Straße, vorn ein runder Steinbogen, innen eine warme Röhre mit Lampen. Die Wand ist hell, ohne zu
           strahlen (SANFT); das tun nur die Lampen */
        const reihen = Math.max(10, Math.floor(e.laenge / 7)), S = 18, aussen: V[][] = [], innen: V[][] = [];
        const bogen = (s: number, r: number, h = 1, tief = 0): V[] => { const x = ort(k, s); return Array.from({ length: S + 1 }, (_, j) => { const a = j / S * Math.PI; return plus(plus(x.p, x.r, Math.cos(a) * r * (1 + (h < 1 ? .3 * (1 - h) / .14 : 0))), hoch, Math.sin(a) * r * h - (j === 0 || j === S ? tief : 0)); }); };
        aussen.push(bogen(e.s - .3, R + .4, 1, 1));
        for (let i = 0; i <= reihen; i++) {
          const u = i / reihen, s = e.s + 1.5 + (e.laenge - 3) * u, rand = Math.min(u, 1 - u) * e.laenge, dick = lerp(12.5, 32, smooth(0, 44, rand));
          aussen.push(bogen(s, dick, .86, 9).map((p, j) => { const b = (fbm(p[0] * .06 + 3, p[2] * .06 + j * .3) - .47) * dick * .5 * smooth(2, 26, rand), a = j / S * Math.PI, x = ort(k, s); return plus(plus(p, x.r, Math.cos(a) * b), hoch, Math.sin(a) * b); }));
        }
        aussen.push(bogen(ende(e) + .3, R + .4, 1, 1));
        n.gitter(aussen, (p, m) => misch(misch(FELS, rgb(0xB79C94), fbm(p[0] * .2, p[1] * .2)), misch(GRAS, rgb(0x79B455), fbm(p[0] * .05, p[2] * .05)), smooth(.02, .20, m[1])), p => plus(p, [o.p[0], o.p[1] - 5, o.p[2]], -1));
        for (let i = 3; i < aussen.length - 3; i++) for (let j = 2; j < S - 1; j++) if (w.rnd() < .22) { const p = aussen[i][j]; this.baum(f, [p[0] + w.r(-2, 2), p[1] - .5, p[2] + w.r(-2, 2)], j % 4 ? .6 : .3, w.rnd(), w.r(.55, .95), w.rnd() * 6); }
        for (let s = e.s - .4; s <= ende(e) + .5; s += (e.laenge + .8) / Math.ceil(e.laenge / 4)) { const x = ort(k, s); innen.push(Array.from({ length: 15 }, (_, j) => { const a = -.13 + j / 14 * (Math.PI + .26); return plus(plus(x.p, x.r, Math.cos(a) * R), hoch, Math.sin(a) * R); })); }
        n.gitter(innen, (_, __, i, j) => mal(misch(rgb(0x8A5A6E), rgb(0xFFC98E), Math.sin(Math.max(0, Math.min(1, (j - .4) / 13.2)) * Math.PI) ** .8), i % 3 === 0 ? 1 : .86), p => [o.p[0] - p[0], o.p[1] + 2 - p[1], o.p[2] - p[2]], SANFT);
        for (const [s, z] of [[e.s, -.5], [ende(e), .5]]) { const x = ort(k, s); n.rohr(Array.from({ length: 27 }, (_, j) => { const a = -.10 + j / 26 * (Math.PI + .2); return plus(plus(plus(x.p, x.r, Math.cos(a) * (R + .45)), hoch, Math.sin(a) * (R + .45)), x.t, z); }), .95, i => i % 2 ? STEIN : rgb(0xF6E8DA), 12); }
        for (let s = e.s + 6; s < ende(e) - 4; s += 9) { const a = ort(k, s).p, b = ort(k, s + 2.4).p; n.rohr([plus(a, hoch, R - .5), plus(b, hoch, R - .5)], .15, rgb(0xFFF4D6), 8, 1); }
        for (let s = e.s; s < ende(e); s += 8) { const x = ort(k, s + 4); f.decken.push([x.p[0], x.p[2], x.t[0], x.t[2], 7, lerp(9, 24, smooth(0, 44, Math.min(s + 4 - e.s, ende(e) - s - 4)))]); }
        break;
      }
      case 'bruecke': {
        /* Roter Bogen über einem See */
        const L = 62, teile = 14, s0 = mitte(e) - L / 2, wy = o.p[1] - 6.2, bogen = (i: number, q: number): V => { const u = i / teile; return plus(ort(k, s0 + L * u, q).p, hoch, .1 + 9.6 * 4 * u * (1 - u)); };
        for (const q of [-5.35, 5.35]) {
          n.rohr(Array.from({ length: teile + 1 }, (_, i) => bogen(i, q)), .40, ROT, 12); const kante = Array.from({ length: teile + 1 }, (_, i) => ort(k, s0 + L * i / teile, q).p);
          n.rohr(kante.map(p => plus(p, hoch, -.32)), .46, mal(ROT, .92), 10); n.rohr(kante.map(p => plus(p, hoch, 1.1)), .075, CREME, 8);
          for (let i = 1; i < teile; i++) { n.rohr([kante[i], bogen(i, q)], .085, CREME, 7); f.saetze.push({ t: '', m: lage(kante[i][0], kante[i][1], kante[i][2], 1, 0), a: WEISS, b: WEISS, weit: 0, sch: [9.6 * 4 * i / teile * (1 - i / teile), .25, 'stab'] }); }
        }
        for (let i = 4; i <= teile - 4; i += 1.5) n.rohr([bogen(i, -5.35), bogen(i, 5.35)], .2, ROT, 9);
        for (const s of [-19, 19]) { const x = ort(k, mitte(e) + s); n.pfeiler(x.p, x.r, 4.7, x.t, 1.2, x.p[1] - 13, x.p[1] - .4, STEIN); }
        const m = o.p, B = 40, T = 14, pos: number[] = [], tief: number[] = [], idx: number[] = [];
        for (let a = 0; a <= B; a++) for (let b = 0; b <= T; b++) { const x = plus(plus(m, o.r, (a / B - .5) * 176), o.t, (b / T - .5) * 74); pos.push(x[0], wy, x[2]); tief.push(Math.min(1, Math.max(0, (wy - this.gel.hoehe(x[0], x[2])) / 3.2))); if (a < B && b < T) { const i = a * (T + 1) + b; idx.push(i, i + 1, i + T + 1, i + 1, i + T + 2, i + T + 1); } }
        const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('tiefe', new THREE.Float32BufferAttribute(tief, 1)); g.setIndex(idx); g.computeBoundingSphere(); const see = new THREE.Mesh(g, this.wasser); see.matrixAutoUpdate = false; f.fest.push(see); this.group.add(see);
        for (const q of [-36, 26, 47]) { const p = plus(plus(m, o.r, q), o.t, w.r(-9, 9)); this.setz(f, 'boot', [p[0], wy + .12, p[2]], w.r(-1, 1), w.r(-1, 1), w.r(1.2, 1.7), { a: farbe(WIMPEL) }); }
        break;
      }
      case 'viadukt': {
        /* Steinbogenbrücke quer über die Straße, beide Enden in einem Felsen */
        const y = o.p[1] + 11.5, W = 18, q = (u: number, h: number, v: number): V => { const p = plus(plus(o.p, o.r, u), o.t, v); return [p[0], h, p[2]]; }, reihe = (h: number, v: number) => Array.from({ length: 41 }, (_, i) => q(-VIADUKT + i / 40 * 2 * VIADUKT, h, v));
        n.gitter([reihe(y, -2.4), reihe(y, 2.4)], () => mal(STEIN, .8), () => hoch); for (const v of [-2.45, 2.45]) { n.rohr(reihe(y + .75, v), .30, CREME, 8); n.rohr(reihe(y - 1.0, v), .22, mal(STEIN, .94), 8); }
        for (let i = -7; i < 7; i++) {
          const u = (i + .5) * W, x = q(u, 0, 0), c = u + W / 2, r = W / 2 - 1.35; if (Math.abs(u) > VIADUKT) continue; n.pfeiler(x, o.r, 1.4, o.t, 2.25, this.gel.hoehe(x[0], x[2]) - 2, y - 6.9, STEIN); f.saetze.push({ t: '', m: lage(x[0], o.p[1], x[2], 1, 0), a: WEISS, b: WEISS, weit: 0, sch: [11, 1.5, 'klotz'] });
          const b = (v: number) => Array.from({ length: 17 }, (_, j) => { const a = j / 16 * Math.PI; return q(c - Math.cos(a) * r, y - 7 + Math.sin(a) * 5.4, v); }), t = (v: number) => Array.from({ length: 17 }, (_, j) => q(c - Math.cos(j / 16 * Math.PI) * (j === 0 || j === 16 ? W / 2 : r), y, v));
          if (i < 6) { for (const v of [-2.3, 2.3]) n.gitter([b(v), t(v)], (_, __, a) => a ? STEIN : mal(STEIN, .90), () => mal(o.t, v)); n.gitter([b(-2.3), b(2.3)], () => mal(STEIN, .72), p => [0, y - 14 - p[1], 0]); }
        }
        for (const u of [-VIADUKT, VIADUKT]) for (const [v, g] of [[0, 1], [15, .8], [-14, .7]]) { const p = q(u * 1.05, 0, v), h = this.gel.hoehe(p[0], p[2]) - 3; this.setz(f, 'stein2', [p[0], h, p[2]], w.r(-1, 1), w.r(-1, 1), 17 * g, { gy: (y - h + 7) * g / 1.55 / (17 * g) }); }
        break;
      }
      case 'dorf': {
        for (const seite of [-1, 1]) for (let s = e.s + w.r(5, 9); s < ende(e) - 5;) {
          const t = farbe(['haus1', 'haus2', 'laden', 'haus1', 'haus2']), q = seite * (12.3 + w.rnd() * 3), breit = t === 'laden' ? 3.6 : t === 'haus1' ? 3.2 : 2.8; an(s + breit, q, t, w.r(.95, 1.1), { a: farbe(WAND), b: farbe(DACH), sch: [7.5, breit, 'klotz'] }, 'innen');
          if (w.rnd() > .5) an(s + breit, q + seite * w.r(13, 18), farbe(['haus1', 'haus2']), 1, { a: farbe(WAND), b: farbe(DACH), sch: [7, 3, 'klotz'] }, 'innen');
          if (w.rnd() > .4) an(s + breit * 2 + 1.6, seite * w.r(10.5, 13), farbe(['baum3', 'busch1', 'busch2', 'birke']), w.r(.7, .95), { a: farbe(LAUB), b: ROT, sch: [5, 1.5, 'krone'] });
          s += 2 * breit + w.r(2.4, 5);
        }
        an(mitte(e), e.seite * 32, 'kirche', 1.15, { a: WAND[0], b: farbe(DACH), sch: [15, 3, 'klotz'] }, 'innen');
        for (let s = e.s + 6; s < ende(e); s += 26) { an(s, 6.3, 'laterne', 1, { weit: 420, sch: [4, .12, 'stab'] }, 'quer'); an(s + 13, -6.3, 'laterne', 1, { weit: 420, sch: [4, .12, 'stab'] }, 'quer'); an(s + 6, -7.2, 'bank', 1, { weit: 200, sch: [.8, .8, 'klotz'] }, 'innen'); }
        an(e.s - 3, 6.6, 'wegweiser', 1.1, { weit: 300, sch: [2.2, .1, 'stab'] }); /* Wimpel über der Straße */
        for (let s = e.s + 18; s < ende(e) - 8; s += 34) {
          const a = plus(this.boden(s, -7.4), hoch, 6.6), b = plus(this.boden(s, 7.4), hoch, 6.6), h = (u: number): V => [lerp(a[0], b[0], u), lerp(a[1], b[1], u) - 4.6 * u * (1 - u), lerp(a[2], b[2], u)];
          for (const p of [a, b]) n.rohr([plus(p, hoch, -7), plus(p, hoch, .2)], .08, rgb(0xB98052), 8); n.rohr(Array.from({ length: 13 }, (_, i) => h(i / 12)), .025, CREME, 5);
          for (let i = 0; i < 16; i++) { const c = h((i + .1) / 16), d = h((i + .9) / 16); n.wimpel(c, d, [(c[0] + d[0]) / 2, (c[1] + d[1]) / 2 - .72, (c[2] + d[2]) / 2], WIMPEL[i % 4]); }
        }
        break;
      }
      case 'windrad': for (let i = 0; i < 4; i++) { const p = windradOrt(k, this.gel, e, i); if (istMuehle(e, i)) this.setz(f, 'muehle', p, -o.t[0] - o.r[0] * e.seite, -o.t[2] - o.r[2] * e.seite, 1.5, { sch: [15, 3.5, 'klotz'] }); else this.setz(f, 'mast', p, 1, 0, 1, { sch: [34, .8, 'stab'] }); } break;
      case 'stamm': this.setz(f, 'stamm', ort(k, mitte(e), 4.15).p, -o.t[0] + o.r[0] * .2, -o.t[2] + o.r[2] * .2, 1, { a: LAUB[0], sch: [.8, .9, 'krone'] }); break;
      case 'baustelle':
        for (const d of [-9, -6, -3, 0, 3, 6, 9]) { const x = ort(k, mitte(e) + d, .7 + Math.abs(d) / 9 * 2.7); this.setz(f, 'kegel', plus(x.p, hoch, .12), x.t[0], x.t[2], 1.15, { sch: [.75, .22, 'spitz'] }); }
        { const x = ort(k, mitte(e) - 1.4, 2.6); this.setz(f, 'schranke', plus(x.p, hoch, .12), -x.t[0], -x.t[2], 1, { sch: [1.2, 1.1, 'klotz'] }); const y = ort(k, mitte(e) + 3, 2.9); this.setz(f, 'erde', plus(y.p, hoch, .05), y.t[0], y.t[2], 1, { sch: [.8, 1.2, 'krone'] }); } break;
      case 'heuballen': for (let i = 0; i < 8; i++) { const p = this.boden(mitte(e) + w.r(-44, 44), e.seite * w.r(13, 42)), a = w.rnd() * 6; if (this.nh.nah(p[0], p[2])[0] > 9) this.setz(f, 'ballen', p, Math.cos(a), Math.sin(a), 1.1, { sch: [2.1, .9, 'klotz'] }); } break;
      case 'publikum': for (let s = e.s; s < ende(e); s += 3.04) for (const q of [-5.75, 5.75]) an(s, q, 'gitter', 1, { weit: 260 }, 'innen'); break;
      default: break;
    }
    this.baue(f, n);
  }

  /* Wald in der Ferne, damit die Welt bis an die Berge bewachsen ist: weniger, dafür größere Bäume, nur einfache Modelle */
  private *fernfeld(cx: number, cz: number): Generator<void, Feld> {
    const f = this.neu((cx + .5) * WEITFELD, (cz + .5) * WEITFELD), w = new Zufall(Math.imul(cx, 83492791) ^ Math.imul(cz, 29765729));
    for (let i = 0; i < 620; i++) {
      if (i % 10 === 0) yield;
      const x = (cx + w.rnd()) * WEITFELD, z = (cz + w.rnd()) * WEITFELD, dicht = this.gel.wald(x, z), wahl = w.rnd(), ton = w.rnd(), dreh = w.rnd() * 6, g = w.r(1.5, 2.5);
      if (dicht < .5 && wahl > .22 || this.nh.fern(x, z)[0] < 60) continue; const y = this.gel.hoehe(x, z, 64); if (this.gel.kahl(x, y, z)) continue;
      this.baum(f, [x, y - 1.2, z], dicht, ton, g, dreh);
    }
    return f;
  }

  private raeum(f: Feld) { for (const e of f.fest) { this.group.remove(e); (e as THREE.Mesh).geometry.dispose(); } }
  /* Jedes Bild: Felder im Umkreis nach und nach bauen, und wenn sich genug bewegt hat, die Vorräte neu füllen. hinten = so
     weit bleibt auch stehen, was hinter der Stelle liegt (in der Vorschau fliegt die Kamera ein Stück dahinter) */
  private arbeit: { key: string | number; lauf: Generator<void, Feld> } | null = null; private schattenNoch: [number, number] | null = null;
  update(x: number, z: number, blick: [number, number], G: Stufe, streng: boolean, ms = 2, hinten = 45) {
    const weit = G.baeume, cx = Math.floor(x / FELD), cz = Math.floor(z / FELD), Q = Math.ceil(weit / FELD), wx = Math.floor(x / WEITFELD), wz = Math.floor(z / WEITFELD), W = Math.ceil(G.fern / WEITFELD), ende = performance.now() + ms; let anders = false;
    /* Was als Nächstes entstehen soll: das Nächstgelegene zuerst, höchstens `ms` Millisekunden je Bild */
    const offen = (): { key: string | number; lauf: Generator<void, Feld> } | null => {
      let best = 9e9, was: (() => { key: string | number; lauf: Generator<void, Feld> }) | null = null;
      this.mitten.forEach((m, i) => { const d = Math.hypot(m[0] - x, m[1] - z) - 200; if (d < best && d < weit && !this.stuecke.has(i)) { best = d; was = () => ({ key: i, lauf: this.stueck(i) }); } });
      for (let a = -Q; a <= Q; a++) for (let b = -Q; b <= Q; b++) { const d = Math.hypot((cx + a + .5) * FELD - x, (cz + b + .5) * FELD - z) - 100, key = (cx + a) + ',' + (cz + b); if (d < best && d < weit && !this.wald.has(key)) { best = d; was = () => ({ key, lauf: this.waldfeld(cx + a, cz + b) }); } }
      if (!was) for (let a = -W; a <= W; a++) for (let b = -W; b <= W; b++) { const fx = (wx + a + .5) * WEITFELD, fz = (wz + b + .5) * WEITFELD, d = Math.hypot(fx - x, fz - z) - 600, key = (wx + a) + ',' + (wz + b), da = d + ((fx - x) * blick[0] + (fz - z) * blick[1] < -400 ? 3000 : 0); if (da < best && d < G.fern && !this.fern.has(key)) { best = da; was = () => ({ key: 'f' + key, lauf: this.fernfeld(wx + a, wz + b) }); } }
      return was ? (was as () => { key: string | number; lauf: Generator<void, Feld> })() : null;
    };
    while (performance.now() < ende) {
      if (!this.arbeit && !(this.arbeit = offen())) break;
      const r = this.arbeit.lauf.next(); if (!r.done) continue;
      if (typeof this.arbeit.key === 'number') this.stuecke.set(this.arbeit.key, r.value); else if (this.arbeit.key[0] === 'f') this.fern.set(this.arbeit.key.slice(1), r.value); else this.wald.set(this.arbeit.key, r.value);
      this.arbeit = null; anders = true;
    }
    for (const [i, f] of this.stuecke) if (Math.hypot(f.x - x, f.z - z) > weit + 500) { this.raeum(f); this.stuecke.delete(i); anders = true; }
    for (const [key, f] of this.wald) if (Math.hypot(f.x - x, f.z - z) > weit + 560) { this.wald.delete(key); anders = true; }
    for (const [key, f] of this.fern) if (Math.hypot(f.x - x, f.z - z) > G.fern + 1500) { this.fern.delete(key); anders = true; }
    /* Die Schatten ein Bild später als die Vorräte, damit nicht beides in dasselbe Bild fällt */
    if (this.schattenNoch) { const [a, b] = this.schattenNoch; this.schattenNoch = null; this.schatten(a, b); return; }
    const [lx, lz, ba, bb] = this.letzt; if (!(anders && this.takt++ % 6 === 0) && Math.hypot(lx - x, lz - z) < 12 && ba * blick[0] + bb * blick[1] > .985) return;
    this.letzt = [x, z, blick[0], blick[1]]; const v = this.vorrat; v.beginne(); let n = 0;
    const nimm = (f: Feld) => { for (const s of f.saetze) {
      const dx = s.m[12] - x, dz = s.m[14] - z, d = Math.sqrt(dx * dx + dz * dz);
      if (d > s.weit * G.klein || d > weit * (.8 + .2 * los(s)) + 60 || streng && d > hinten && dx * blick[0] + dz * blick[1] < d * .15) continue;
      v.dazu(s, d > G.fein && v.hat(s.t + '_fern') ? s.t + '_fern' : s.t); n++;
    } };
    /* Felder, die ganz hinter der Kamera liegen, gar nicht erst durchgehen */
    for (const l of [this.wald.values(), this.stuecke.values()]) for (const f of l) { const dx = f.x - x, dz = f.z - z; if (!streng || Math.hypot(dx, dz) < 260 || dx * blick[0] + dz * blick[1] > -hinten) nimm(f); }
    /* Ferne Bäume lösen die nahen ab, jeder an seiner eigenen Stelle, damit kein Ring zu sehen ist */
    for (const f of this.fern.values()) { const fx = f.x - x, fz = f.z - z, fd = Math.hypot(fx, fz); if (fd > G.fern + 700 || streng && fd > 1000 && fx * blick[0] + fz * blick[1] < 0) continue; for (const s of f.saetze) { const dx = s.m[12] - x, dz = s.m[14] - z, d = Math.sqrt(dx * dx + dz * dz); if (d < weit * (.8 + .2 * los(s)) || d > G.fern || streng && dx * blick[0] + dz * blick[1] < d * .15) continue; v.dazu(s, s.t + '_fern'); n++; } }
    v.fertig(); this.dichte = n; this.schattenNoch = [x, z];
  }
  private takt = 0;
  private schatten(x: number, z: number) {
    const karte = this.karte; karte.beginne();
    for (const l of [this.wald.values(), this.stuecke.values()]) for (const f of l) { if (Math.hypot(f.x - x, f.z - z) > 360) continue; for (const s of f.saetze) if (s.sch && Math.abs(s.m[12] - x) < 160 && Math.abs(s.m[14] - z) < 160) karte.wirf(s.m[12], s.m[14], ...s.sch); for (const q of f.decken) if (Math.abs(q[0] - x) < 140 && Math.abs(q[1] - z) < 140) karte.decke(...q); }
    karte.fertig(x, z);
  }
  set gross(g: number) { this.vorrat.gross = g; }
  set sichtbar(v: boolean) { this.vorrat.group.visible = v; for (const f of this.stuecke.values()) for (const e of f.fest) e.visible = v; }
  dispose() { for (const f of this.stuecke.values()) this.raeum(f); this.vorrat.dispose(); this.karte.weg(); this.fest.dispose(); this.wasser.dispose(); }
}
