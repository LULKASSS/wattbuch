/* Was sich in der Welt bewegt: Schafe, Kühe, Publikum, Vögel, rollende Heuballen, Zug, Windräder, Ballons, goldene Kugeln,
   dazu Funken, Blätter und Glühwürmchen. Jede Szene lebt nur, solange der Fahrer in der Nähe ist. Gleiches Verhalten wie
   apple/Wattbuch/Welt/Leben.swift; reines Bild, gerechnet wird damit nichts. */
import * as THREE from 'three';
import type { Kurve } from '../../kern/kurve';
import { Zufall, ausweichen, ende, mitte, type Szene } from '../../kern/szenen';
import type { Gelaende } from './gelaende';
import { VIADUKT, WINDMAST, istMuehle, ort, windradOrt } from './bau';
import { Vorraete, WEISS } from './dinge';
import { kreuz, mal, norm, plus, rgb, type RGB, type V } from './netz';
import { JE_HOEHE } from './schatten';
import { SONNE, fleckStoff } from './stoff';
import { lerp, smooth } from './rauschen';

const zufall = (a: number, b: number) => a + Math.random() * (b - a), HOCH: V = [0, 1, 0];
const ROT = rgb(0xE2556B), GELB = rgb(0xF7BE57), PETROL = rgb(0x4FA9A4), CREME = rgb(0xFFF3DF), GOLD = rgb(0xFFD55E);
const FARBE = { funke: rgb(0xFFE39A), gruen: rgb(0x8FEBA6), rot: ROT, blau: PETROL, creme: CREME, staub: rgb(0xE6CDB0), dampf: rgb(0xFFF8F0), blatt: rgb(0xF0A64E), blattRot: rgb(0xDE6A55), wurm: rgb(0xEAFF9C) };
type Sorte = keyof typeof FARBE;

/* Kugel und Schnipsel, im Aufbau der Modelle: Fach 1 = Farbe je Stück, Glut = leuchtet selbst */
function klein(g: THREE.BufferGeometry, glut: number) {
  const n = g.attributes.position.count, f = new Uint8Array(n * 4).fill(255), m = new Uint8Array(n * 4); for (let i = 0; i < n; i++) { m[i * 4] = glut; m[i * 4 + 2] = 1; }
  g.deleteAttribute('uv'); g.setAttribute('farbe', new THREE.BufferAttribute(f, 4, true)); g.setAttribute('mal', new THREE.BufferAttribute(m, 4, true)); return g;
}
export function kleinteile(netze: Record<string, THREE.BufferGeometry>) {
  if (netze.kugel) return; const rund = (a: number, b: number) => new THREE.SphereGeometry(1, a, b);
  netze.kugel = klein(rund(16, 12), 255); netze.funke = klein(rund(7, 5), 255); netze.puff = klein(rund(10, 8), 0); netze.schnipsel = klein(new THREE.BoxGeometry(1.6, .12, 1), 0);
}

interface T { sorte: Sorte; p: V; v: V; alter: number; dauer: number; r: number; fall: number; dreh: number; waechst: boolean }
type Tu = (dt: number, vor: number, v: number) => void;
export interface Lage { s: number; v: number; faehrt: boolean; gut: boolean; nacht: number; dunkel: number }

export class Leben {
  readonly group = new THREE.Group(); private vorrat: Vorraete; private akte = new Map<number, Tu>(); private uhr = 0; private blattZeit = 0; private sVor = 0;
  private teile: T[] = []; private M = new THREE.Matrix4(); private Q = new THREE.Quaternion(); private P = new THREE.Vector3(); private S = new THREE.Vector3(); private X = new THREE.Matrix4();
  private flecken: THREE.InstancedMesh; private fn = 0; private fleckM = fleckStoff(0x2B2148, .42, .8); private kegel: THREE.Mesh; private kegelM = fleckStoff(0xFFD9A0, .55, 1.5, true);

  constructor(private k: Kurve, private gel: Gelaende, private szenen: Szene[], netze: Record<string, THREE.BufferGeometry>, private tore: number[]) {
    kleinteile(netze); this.vorrat = new Vorraete(netze); this.group.add(this.vorrat.group);
    const f = this.flecken = new THREE.InstancedMesh(new THREE.PlaneGeometry(2, 2).rotateX(-Math.PI / 2), this.fleckM, 80); f.frustumCulled = false; f.renderOrder = 1; this.group.add(f);
    this.kegel = new THREE.Mesh(new THREE.PlaneGeometry(2, 2).rotateX(-Math.PI / 2), this.kegelM); this.kegel.frustumCulled = false; this.kegel.renderOrder = 2; this.kegel.matrixAutoUpdate = false; this.group.add(this.kegel);
  }
  /* Meter nach links, um einem Hindernis auszuweichen */
  schlenker(s: number) { let q = 0; for (const e of this.szenen) if (Math.abs(mitte(e) - s) < 40) q += ausweichen(e, s); return q; }
  /* Wohin der Fuchs schaut: zum Nächsten, was am Weg ist (−1 links … 1 rechts) */
  blick(s: number) { for (const e of this.szenen) { const d = mitte(e) - s; if (d > 4 && d < 42 && ['schafe', 'windrad', 'ballone', 'dorf', 'heuballen', 'viadukt'].includes(e.art)) return e.seite; } return 0; }
  /* 0 draußen, 1 mitten im Tunnel */
  tunnel(s: number) { let d = 0; for (const e of this.szenen) if (e.art === 'tunnel') d = Math.max(d, smooth(e.s - 3, e.s + 16, s) * (1 - smooth(ende(e) - 16, ende(e) + 1, s))); return d; }

  private boden(s: number, q: number): V { const p = ort(this.k, Math.min(Math.max(s, 0), this.k.len), q).p; return [p[0], Math.abs(q) < 4.6 ? p[1] + .12 : this.gel.hoehe(p[0], p[2]), p[2]]; }
  /* Ding hinstellen: Ort, Blickrichtung (Modell schaut nach +z), Größe, dazu eine Drehung im eigenen Maß */
  private stell(t: string, p: V, vorn: V, g: number, a: RGB = WEISS, dreh?: THREE.Quaternion, b: RGB = WEISS) {
    const z = norm(vorn), x = norm(kreuz(HOCH, z)), y = kreuz(z, x); this.M.set(x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0, 0, 0, 0, 1);
    if (dreh) this.M.multiply(this.X.makeRotationFromQuaternion(dreh)); this.M.scale(this.S.setScalar(g)).setPosition(p[0], p[1], p[2]); this.vorrat.dazu({ t, m: this.M.elements as unknown as Float32Array, a, b, weit: 9e9 });
  }
  private um(x: number, y: number, z: number) { return this.Q.setFromEuler(new THREE.Euler(x, y, z)).clone(); }
  /* Schatten einer Figur: weich, lang, weg von der Sonne; n = wie der Boden steht */
  fleck(p: V, hoch: number, breit: number, n: V = HOCH) {
    if (this.fn >= 80) return; const l = Math.hypot(SONNE.x, SONNE.z), d0: V = [-SONNE.x / l, 0, -SONNE.z / l], d = norm(plus(d0, n, -(d0[0] * n[0] + d0[1] * n[1] + d0[2] * n[2]))), q = kreuz(n, d), lang = hoch * JE_HOEHE * .5 + breit * .5, m = plus(plus(p, d, lang - breit), n, .035);
    this.M.set(q[0] * breit, n[0], d[0] * lang, m[0], q[1] * breit, n[1], d[1] * lang, m[1], q[2] * breit, n[2], d[2] * lang, m[2], 0, 0, 0, 1); this.flecken.setMatrixAt(this.fn++, this.M);
  }
  private wirf(sorte: Sorte, p: V, v: V, r: number, dauer: number, fall = 6, waechst = false) { if (this.teile.length > 260) this.teile.shift(); this.teile.push({ sorte, p: [...p], v, alter: 0, dauer, r, fall, dreh: zufall(2, 9), waechst }); }
  konfetti(p: V, n: number, auf = 7) { for (let i = 0; i < n; i++) this.wirf((['rot', 'blau', 'creme', 'blatt'] as Sorte[])[i % 4], p, [zufall(-4, 4), zufall(auf * .5, auf), zufall(-4, 4)], zufall(.07, .13), zufall(1.6, 3), 5); }

  beginne() { this.vorrat.beginne(); this.fn = 0; this.kegel.visible = false; }
  /* Schatten und Licht des Fahrers; quer = Meter rechts der Mitte */
  fahrer(s: number, quer: number, nacht: number, dunkel: number) {
    const a = ort(this.k, Math.max(0, s - 1)).p, b = ort(this.k, Math.min(this.k.len, s + 1)).p, o = ort(this.k, s, quer), t = norm(plus(b, a, -1)), n = norm(kreuz(o.r, t)), p: V = [o.p[0], o.p[1] + .12, o.p[2]];
    this.fleck(p, 1.75, .62, n[1] > 0 ? n : [-n[0], -n[1], -n[2]]);
    const k = Math.max(nacht, dunkel * .5); this.kegel.visible = k > .02; this.kegelM.uniforms.k.value = .55 * k; const v = plus(plus(p, t, 7.2), HOCH, .05), u = n[1] > 0 ? n : mal(n, -1) as V;
    this.kegel.matrix.set(o.r[0] * 2.1, u[0], t[0] * 6.4, v[0], o.r[1] * 2.1, u[1], t[1] * 6.4, v[1], o.r[2] * 2.1, u[2], t[2] * 6.4, v[2], 0, 0, 0, 1);
  }

  bild(dt: number, l: Lage) {
    const k = this.k, { s, v } = l; this.uhr += dt; this.fleckM.uniforms.k.value = .42 * (1 - l.nacht * .75) * (1 - l.dunkel);
    for (const e of this.szenen) {
      const a = mitte(e) - s, fern = e.art === 'windrad' || e.art === 'ballone', weit = fern ? 1100 : e.art === 'viadukt' ? 460 : 300;
      if (a < weit && a > (fern ? -260 : -90)) { let tu = this.akte.get(e.id); if (!tu) { const n = this.neu(e); if (!n) continue; this.akte.set(e.id, tu = n); } tu(dt, a, v); } else this.akte.delete(e.id);
    }
    /* Goldene Kugeln auf der eigenen Spur, alle 40 m; im Ziel platzen sie grün */
    const AB = 40, erste = Math.ceil(s / AB);
    if (l.faehrt || s < 1) for (let i = 0; i < 6; i++) { const nr = erste + i, x = nr * AB; if (x > k.len - 20 || x < 30) continue; const p = ort(k, x, 2.1 - this.schlenker(x)).p; this.stell('kugel', plus(p, HOCH, 1.05 + Math.sin(this.uhr * 2 + nr) * .12), [0, 0, 1], .17 * (1 + Math.sin(this.uhr * 5 + nr * 1.7) * .12), GOLD); }
    if (l.faehrt) {
      const ich = plus(ort(k, s, 2.1 - this.schlenker(s)).p, HOCH, .12), t = ort(k, s).t;
      if (Math.floor(s / AB) === Math.floor(this.sVor / AB) + 1) for (let i = 0; i < (l.gut ? 16 : 8); i++) this.wirf(l.gut ? 'gruen' : 'funke', plus(ich, HOCH, 1.1), plus([zufall(-3, 3), zufall(.5, 4.5), zufall(-3, 3)], t, v * .8), zufall(.03, .07), zufall(.4, .9), 5);
      for (const x of this.tore) if (this.sVor < x && s >= x && s - this.sVor < 40) this.konfetti(plus(plus(ich, t, 6), HOCH, 3), 60, 9);
      this.blattZeit -= dt;
      if (this.blattZeit <= 0 && l.dunkel < .3) {
        this.blattZeit = l.nacht > .5 ? .12 : .22; const p = plus(ort(k, Math.min(k.len, s + zufall(14, 38)), zufall(-9, 9)).p, HOCH, zufall(.6, 4.5));
        if (l.nacht > .5) this.wirf('wurm', p, [zufall(-.4, .4), zufall(0, .3), zufall(-.4, .4)], .035, 4, 0); else this.wirf(Math.random() < .5 ? 'blatt' : 'blattRot', p, [zufall(.5, 3), .4, zufall(.5, 2)], zufall(.05, .09), 4, .9);
      }
    }
    this.sVor = s;
    this.teile = this.teile.filter(x => (x.alter += dt) < x.dauer);
    for (const x of this.teile) {
      const u = x.alter / x.dauer, flach = x.sorte === 'rot' || x.sorte === 'blau' || x.sorte === 'creme' || x.sorte === 'blatt' || x.sorte === 'blattRot', leuchtet = x.sorte === 'funke' || x.sorte === 'gruen' || x.sorte === 'wurm';
      x.v[1] -= x.fall * dt; if (flach) { const m = 1 - Math.min(1, dt * 1.6); x.v = [x.v[0] * m, x.v[1] * m, x.v[2] * m]; } x.p = plus(x.p, x.v, dt);
      const r = x.r * (x.waechst ? (.4 + 1.6 * u) * Math.min(1, (1 - u) * 3) : Math.min(1, (1 - u) * 2.5));
      if (flach) this.Q.setFromAxisAngle(this.P.set(.6, .5, Math.sin(x.dreh)).normalize(), x.alter * x.dreh); this.stell(flach ? 'schnipsel' : leuchtet ? 'funke' : 'puff', x.p, [0, 0, 1], r, FARBE[x.sorte], flach ? this.Q : undefined);
    }
  }
  fertig() { this.vorrat.fertig(); this.flecken.count = this.fn; this.flecken.visible = this.fn > 0; this.flecken.instanceMatrix.needsUpdate = true; }

  /* ---------- Die Szenen ---------- */
  private neu(e: Szene): Tu | null {
    const k = this.k, o = ort(k, mitte(e)), t = o.t, r = o.r, w = new Zufall(e.saat), f = (a: number, b: number) => w.r(a, b); let uhr = f(0, 6);
    switch (e.art) {
      case 'schafe': {
        const herde = Array.from({ length: 6 }, (_, i) => { const seite = w.rnd() < .5 ? -1 : 1; return { s: mitte(e) + f(-9, 9), q0: f(-2.6, 3.2), q1: seite * f(6.4, 9.8), takt: f(0, 6), g: i === 5 ? .75 : f(1, 1.25), weg: 0 }; });
        return (dt, vor, v) => {
          uhr += dt; const weicht = vor < 22 + v * 3.2;
          herde.forEach((h, i) => {
            if (weicht) h.weg = Math.min(1, h.weg + dt * (.5 + i * .05)); const u = h.weg, q = lerp(h.q0, h.q1, u * u * (3 - 2 * u)), laeuft = u > 0 && u < 1, p = this.boden(h.s, q);
            const zu = laeuft ? mal(r, h.q1 > h.q0 ? 1 : -1) as V : norm(plus(mal(t, -1) as V, r, Math.sin(h.takt + uhr * .2) * .5));
            this.fleck(p, .9 * h.g, .5 * h.g); this.stell('schaf', plus(p, HOCH, laeuft ? Math.abs(Math.sin(uhr * 11 + h.takt)) * .28 : 0), zu, h.g, WEISS, this.um(laeuft ? Math.sin(uhr * 11 + h.takt) * .12 : 0, 0, 0));
          });
        };
      }
      case 'publikum': {
        const hemd = [ROT, PETROL, GELB, rgb(0x9A8FF0), CREME, rgb(0xF6A9BC)], n = Math.max(18, Math.round(e.laenge / 4));
        const fans = Array.from({ length: n }, (_, i) => { const s = lerp(e.s, ende(e), w.rnd()), q = (i % 2 ? 1 : -1) * f(6.1, 7.9), p = this.boden(s, q), x = ort(k, s); return { p, s, takt: f(0, 6), art: 'fan' + (1 + Math.floor(w.rnd() * 3.99)), a: hemd[Math.floor(w.rnd() * 5.99)], g: f(.95, 1.35), zu: norm(plus(mal(x.r, q > 0 ? -1 : 1) as V, x.t, -.4)), fahne: i % 4 === 0 }; });
        return (dt, vor) => {
          uhr += dt; const hier = mitte(e) - vor;
          for (const x of fans) { const nah = smooth(75, 12, Math.abs(x.s - hier)), p = plus(x.p, HOCH, Math.abs(Math.sin(uhr * 6 + x.takt)) * (.05 + .45 * nah)), dreh = this.um(0, 0, Math.sin(uhr * 6 + x.takt) * .10 * nah); this.stell(x.art, p, x.zu, x.g, x.a, dreh); if (x.fahne) this.stell('fahne', plus(p, kreuz(HOCH, x.zu), .43 * x.g), x.zu, x.g, x.a, dreh); }
          if (Math.abs(vor) < e.laenge / 2 + 20 && Math.random() < dt * 6) { const nah = fans.filter(x => Math.abs(x.s - hier) < 30); if (nah.length) this.konfetti(plus(nah[Math.floor(Math.random() * nah.length)].p, HOCH, 1.6), 5, 5); }
        };
      }
      case 'voegel': {
        const schwarm = Array.from({ length: 12 }, () => ({ p: this.boden(mitte(e) + f(-7, 7), f(-4, 4.5)), v: plus(plus(mal(t, f(3, 8)) as V, r, f(-5, 5)), HOCH, f(4, 7)), takt: f(0, 6), luft: 0 }));
        return (dt, vor, v) => {
          uhr += dt;
          for (const x of schwarm) {
            if (vor < 14 + v * 1.7 + x.takt) x.luft += dt; const l = x.luft; if (l > 9) continue; const fl = l > 0 ? Math.sin(uhr * 26 + x.takt) * .95 : -.95;
            const p = plus(plus(x.p, x.v, l), HOCH, l > 0 ? Math.sin(uhr * 7 + x.takt) * .12 : Math.max(0, Math.sin(uhr * 2.4 + x.takt * 3) - .8) * .25), zu: V = l > 0 ? norm([x.v[0], 0, x.v[2]]) : norm(plus(mal(r, Math.cos(x.takt)) as V, t, Math.sin(x.takt))), q = kreuz(HOCH, zu), g = 1.35;
            this.stell('vogel', p, zu, g); for (const a of [1, -1]) this.stell('fluegel', plus(plus(p, HOCH, .21 * g), q, a * .06 * g), zu, g, WEISS, a > 0 ? this.um(0, 0, fl) : this.um(0, Math.PI, 0).multiply(this.um(0, 0, fl)));
          }
        };
      }
      case 'heuballen': {
        let lauf = 0; const zwei = [[0, 0], [7, .9]];
        return (dt, vor, v) => {
          if (vor < 26 + v * 3.4) lauf += dt;
          for (const [weit, spaet] of zwei) {
            const u = Math.max(0, lauf - spaet), q = e.seite * (25 - Math.min(48, 8.5 * u + .45 * u * u)), p = this.boden(mitte(e) + weit, q), rollt = u > 0 && q * e.seite > -22;
            this.fleck(p, 2.1, 1.1); const m = plus(p, HOCH, 1.05 + (rollt ? Math.abs(Math.sin(u * 5)) * .18 : 0)), w2 = (25 * e.seite - q) / 1.05;
            /* Der Ballen hat seinen Ursprung am Boden: um die eigene Achse drehen heißt, ihn um seine Mitte zu versetzen */
            const c = Math.cos(w2), si = Math.sin(w2), x = kreuz(HOCH, t); this.stell('ballen', [m[0] + x[0] * si * 1.05, m[1] - c * 1.05, m[2] + x[2] * si * 1.05], t, 1, WEISS, this.um(0, 0, w2));
            if (rollt && Math.random() < dt * 16) this.wirf('staub', plus(p, HOCH, .2), [zufall(-1, 1), zufall(.5, 2), zufall(-1, 1)], .16, .8, 1, true);
          }
        };
      }
      case 'viadukt': {
        const y = o.p[1] + 11.55, vorn = mal(r, e.seite) as V, farbe = [ROT, CREME, ROT, PETROL]; let weg = -VIADUKT - 6, dampf = 0;
        return (dt, vor, v) => {
          if (vor < 105 + v * 8) weg += dt * 17; const da = (u: number) => Math.abs(u) < VIADUKT + 5, p = (u: number): V => [o.p[0] + vorn[0] * u, y, o.p[2] + vorn[2] * u];
          for (let i = 0; i < 6; i++) { const u = weg - i * 9.3; if (da(u)) this.stell(i ? 'wagen' : 'lok', p(u), vorn, 1, farbe[i % 4]); }
          dampf -= dt; if (dampf < 0 && da(weg)) { dampf = .10; this.wirf('dampf', plus(plus(p(weg), vorn, 2.6), HOCH, 4.4), plus(mal(vorn, 5) as V, [zufall(-.5, .5), 2.6, zufall(-.5, .5)]), .75, 1.9, -.5, true); }
        };
      }
      case 'windrad': {
        const raeder = Array.from({ length: 4 }, (_, i) => ({ p: windradOrt(k, this.gel, e, i), muehle: istMuehle(e, i), tempo: f(.8, 1.25) })), vorn = norm(plus(mal(t, -1) as V, r, -e.seite * .5)), front = norm(plus(mal(t, -1) as V, r, -e.seite));
        return dt => { uhr += dt; for (const x of raeder) { if (x.muehle) { this.stell('muehlrad', plus(plus(x.p, HOCH, 9.1 * 1.5), front, 2.75 * 1.5), front, 1.5, WEISS, this.um(0, 0, uhr * x.tempo * .7)); continue; } const m = plus(x.p, HOCH, WINDMAST + .5); this.stell('gondel', m, vorn, 1); for (let a = 0; a < 3; a++) this.stell('blatt', plus(m, vorn, 1.45), vorn, 1, WEISS, this.um(0, 0, uhr * x.tempo + a * 2 * Math.PI / 3)); } };
      }
      case 'ballone': {
        const alle = Array.from({ length: 5 }, (_, i) => { const p = ort(k, Math.min(k.len, e.s + e.laenge * i / 4), (i % 2 ? -e.seite : e.seite) * f(34, 130)).p; return { p: plus(p, HOCH, f(20, 58)), a: f(0, 6), farbe: [ROT, GELB, PETROL, rgb(0xEE8468), rgb(0x9A8FF0)][i] }; });
        return dt => { uhr += dt; for (const x of alle) this.stell('ballon', [x.p[0] + Math.sin(uhr * .12 + x.a) * 7, x.p[1] + uhr * .35 + Math.sin(uhr * .5 + x.a) * .9, x.p[2] + Math.cos(uhr * .1 + x.a) * 6], [Math.sin(uhr * .08 + x.a), 0, Math.cos(uhr * .08 + x.a)], 1, x.farbe, this.um(Math.sin(uhr * .6 + x.a) * .04, 0, 0)); };
      }
      default: return null;
    }
  }
  set gross(g: number) { this.vorrat.gross = g; }
  dispose() { this.vorrat.dispose(); this.flecken.geometry.dispose(); this.flecken.dispose(); this.kegel.geometry.dispose(); this.fleckM.dispose(); this.kegelM.dispose(); }
}
