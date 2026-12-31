/* Die Welt der Bühne: Himmel mit Tag, Abend und Nacht, Gelände, Straße, was am Weg steht und lebt, Fahrer, Rivale, Kamera.
   Lobby: Kamera fliegt langsam und halb herangezoomt an der Strecke entlang, die Straße leuchtet.
   Countdown: Sturzflug hinter den Fahrer. Fahrt: Kamera nah hinter ihm auf der rechten Spur. */
import * as THREE from 'three';
import type { Bahn } from '../../kern/strecke';
import { anstiege } from '../../kern/strecke';
import { weltkurve, naehe, rund, stelle, type Kurve } from '../../kern/kurve';
import { mitte, szenen, type Szene } from '../../kern/szenen';
import { Gelaende, type Senke } from './gelaende';
import { landschaft, type Landschaft } from './landschaft';
import { Strasse } from './strasse';
import { Bau, ort } from './bau';
import { Leben } from './leben';
import { Vorraete, WEISS, dinge, lage } from './dinge';
import { Guete } from './guete';
import { fuchs, ich, geist, type Figur } from './fahrer';
import { U, alleStoffe, himmelStoff, setzeZeit, tageslicht } from './stoff';
import { Leuchten } from './leuchten';
import { Luft } from './luft';
import { lerp, rng, smooth } from './rauschen';

export type Akt = 'lobby' | 'count' | 'ride' | 'done';
/* zeit = Sekunden der Fahrt (für die Tageszeit) */
export interface Bild { akt: Akt; s: number; v: number; cad: number | null; grade: number; gs: number | null; gv: number; pause: boolean; zeit: number; maus: [number, number] }

const SPUR = 2.1, clamp = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));
const ease = (t: number) => t < .5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
interface Wolke { t: string; x: number; z: number; y: number; g: number; w: number }

export class Welt {
  readonly renderer: THREE.WebGLRenderer;
  readonly guete = new Guete();
  private scene = new THREE.Scene();
  private camera = new THREE.PerspectiveCamera(38, 1, .5, 9000);
  private bleibt = alleStoffe();
  private himmel: THREE.Mesh; private wolken: Vorraete | null = null; private wolke: Wolke[] = [];
  private land = new THREE.Group();   // alles, was zur Strecke gehört
  /* Sprünge in der Welt (Ende der Vorschau, Start weit weg) gehen durch die weiche Überblendung der Bühne */
  blende: (tu: () => void) => void = tu => tu();
  private k: Kurve | null = null; private netze: Record<string, THREE.BufferGeometry> | null = null;
  private gel: Gelaende | null = null; private str: Strasse | null = null; private bau: Bau | null = null; private leben: Leben | null = null;
  private neuBau: (() => void) | null = null;
  private me: Figur; private rivale: Figur;
  private luft = new Luft(); private licht: Leuchten;
  private camP = new THREE.Vector3(); private camL = new THREE.Vector3(); private tP = new THREE.Vector3(); private tL = new THREE.Vector3(); private oP = new THREE.Vector3(); private oL = new THREE.Vector3();
  private flug = 0; private warte = false; private land_: Landschaft | null = null; private sturz = 0; private shift = .17; private hoch = 0; private fov = 38; private roll = 0; private uhr = 0; private aktVor: Akt = 'lobby'; private dunst = 3000; private dunkel = 0; private tag = 420; private neuSeit = 0;
  private w = 1; private h = 1;
  tot = false;

  constructor(canvas: HTMLCanvasElement) {
    const r = this.renderer = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance' });   // Kanten glättet das Bild in leuchten.ts
    r.outputColorSpace = THREE.LinearSRGBColorSpace; this.licht = new Leuchten(r);   // die Stoffe rechnen selbst bis zur fertigen Farbe
    canvas.addEventListener('webglcontextlost', e => { e.preventDefault(); this.tot = true; });
    canvas.addEventListener('webglcontextrestored', () => { this.tot = false; });
    const sc = this.scene; sc.add(this.camera); r.setClearColor(0xffffff);
    this.himmel = new THREE.Mesh(new THREE.SphereGeometry(1, 32, 20), himmelStoff()); this.himmel.renderOrder = -10; this.himmel.frustumCulled = false; sc.add(this.himmel, this.land);
    this.me = ich(); this.rivale = geist(); sc.add(this.me.group, this.rivale.group, this.luft.group);
    fuchs().then(f => r.initTexture(f.farbe), () => {});   // schon in der Lobby auf die Grafikkarte, nicht erst im Countdown
    /* Weit hinten Türme, dicht über den Bergen und ungleich verteilt, davor und darüber einzelne kleine Wolken */
    { const rr = rng(21), da = (t: string, a: number, d: number, y: number, g: number) => this.wolke.push({ t, x: Math.cos(a) * d, z: Math.sin(a) * d, y, g, w: (rr() - .5) * 1.3 });
      for (let i = 0; i < 11; i++) da('turm' + (1 + i % 3), (i + rr() * .9) / 11 * 6.283, 2.15 + rr() * .5, .10 + rr() * .10, .068 + rr() * .050);
      for (let i = 0; i < 13; i++) { const d = 1.15 + rr() * .9; da('wolke' + (i % 2 ? 1 : 3), (i + rr() * .8) / 13 * 6.283, d, .26 + rr() * .34 + d * .06, .026 + rr() * .030); } }
    dinge().then(n => { this.netze = n; this.wolken = new Vorraete(n, 'wolke'); sc.add(this.wolken.group); this.neuBau?.(); }, e => console.error('Modelle fehlen:', e));

    setzeZeit(0, 0, 0, 0); this.groesse(); this.uebersetze(this.bleibt); this.uebersetze(sc);
  }
  /* Stoffe vorab übersetzen, und zwar für das Bild, in das die Welt gezeichnet wird */
  private uebersetze(sc: THREE.Scene) { const r = this.renderer; r.setRenderTarget(this.licht.ziel); r.compileAsync(sc, this.camera).catch(() => {}); r.setRenderTarget(null); }

  groesse() {
    const c = this.renderer.domElement; this.w = c.clientWidth || innerWidth; this.h = c.clientHeight || innerHeight;
    this.renderer.setPixelRatio(Math.min(devicePixelRatio || 1, this.guete.jetzt.pixel));
    this.renderer.setSize(this.w, this.h, false); const d = this.renderer.getDrawingBufferSize(new THREE.Vector2()); this.licht.groesse(d.x, d.y); this.camera.aspect = this.w / this.h; this.camera.updateProjectionMatrix();
  }

  /* Das jetzige Bild klein und weich, für die Überblendung beim Wechsel der Welt */
  abbild(cv: HTMLCanvasElement) {
    const c = cv.getContext('2d'); if (!c || !this.k || this.tot) return;
    this.zeichne(); c.filter = 'blur(5px)'; c.drawImage(this.renderer.domElement, -12, -8, cv.width + 24, cv.height + 16);
  }

  private zeichne() { const t = U.uZeit.value; this.licht.zeichne(this.scene, this.camera, this.guete.jetzt.licht, (1 - t.y) * (1 - t.z), U.uGlanz.value); }

  /* Neue Runde: Welt aus ihrer Strecke bauen */
  strecke(rt: Bahn, seed: number) {
    for (const x of [this.gel, this.str, this.bau, this.leben]) if (x) { this.land.remove(x.group); x.dispose(); }
    this.bau = null; this.leben = null;
    const k = this.k = weltkurve(rt), nh = naehe(k), sz: Szene[] = szenen(rt, k);
    const senken: Senke[] = sz.filter(e => e.art === 'bruecke').map(e => { const o = ort(k, mitte(e)); return { x: o.p[0], z: o.p[2], tx: o.t[0], tz: o.t[2], tief: 11 }; });
    const land = this.land_ = landschaft(rt.id, rt.gain / Math.max(1, rt.dist / 1000), k.max[1] - k.min[1]), gel = this.gel = new Gelaende(k, nh, seed, land, senken);
    const haupt = anstiege(rt).sort((a, b) => b.gain - a.gain)[0], tore = [rt.dist - 10]; if (haupt) tore.push(haupt.s, haupt.top);
    this.str = new Strasse(k, rt.dist - 10); this.land.add(gel.group, this.str.group);
    /* Die Modelle sind beim allerersten Bild vielleicht noch nicht da */
    this.neuBau = () => {
      if (!this.netze) return; this.neuBau = null;
      const b = this.bau = new Bau(k, nh, gel, sz, this.netze, seed, rt.id, tore); this.leben = new Leben(k, gel, sz, this.netze, tore); this.land.add(b.group, this.leben.group);
      this.uebersetze(this.scene);   // Stoffe schon in der Lobby übersetzen, damit der Countdown nicht hängt
    };
    this.neuBau();
    this.flug = this.flugStart(sz); this.warte = false; this.flugPose(this.camP, this.camL, this.flug, [0, 0]); this.neuSeit = this.uhr;
  }
  /* Beim allerersten Bild von weiter oben hereinschweben */
  einflug() { this.camP.y += 420; this.camP.addScaledVector(this.t3.copy(this.camP).sub(this.camL).setY(0).normalize(), 500); }

  /* ---------- Vorschau: halb herangezoomt und langsam an der Strecke entlang (Wunsch von Lukas, 30.12.2026) ---------- */
  /* Los geht es ein Stück vor der ersten schönen Stelle, sonst am Start */
  private flugStart(sz: Szene[]) { const e = sz.find(x => ['bruecke', 'dorf', 'viadukt', 'tunnel', 'windrad'].includes(x.art) && x.s > 420); return e ? e.s - 380 : 0; }
  /* Mittel der Straße um s, damit der Flug nicht jede Kurve mitmacht */
  private mittel(s: number, out: THREE.Vector3) { const k = this.k!, r = rund(k), q = this.t4; out.set(0, 0, 0); for (let i = -4; i <= 4; i++) { const x = s + i * 45, w = r ? (x % k.len + k.len) % k.len : clamp(x, 0, k.len); out.add(this.at(w, q)); if (!r && w !== x) { const t = this.tan(w, this.t3); out.addScaledVector(t, x - w); } } return out.divideScalar(9); }
  private flugPose(p: THREE.Vector3, l: THREE.Vector3, s: number, maus: [number, number]) {
    this.mittel(s + 280, l); this.mittel(s - 150, p); const dx = l.x - p.x, dz = l.z - p.z, d = Math.hypot(dx, dz) || 1, seit = Math.sin(this.uhr * .07) * 70 + maus[0] * 26;
    p.x += -dz / d * seit; p.z += dx / d * seit; p.y = Math.max(p.y + 88, this.gel!.hoehe(p.x, p.z, 16) + 50, this.gel!.hoehe(p.x + dx / d * 90, p.z + dz / d * 90, 16) + 40) - maus[1] * 12; l.y = lerp(l.y, p.y - 88, .5) + 4;
  }
  private at(s: number, out: THREE.Vector3) { const k = this.k!, [i, f] = stelle(k, s); return out.set(lerp(k.x[i], k.x[i + 1], f), lerp(k.y[i], k.y[i + 1], f), lerp(k.z[i], k.z[i + 1], f)); }
  private tan(s: number, out: THREE.Vector3) { const k = this.k!, [i, f] = stelle(k, s); return out.set(lerp(k.tx[i], k.tx[i + 1], f), (k.y[i + 1] - k.y[i]) / k.ds, lerp(k.tz[i], k.tz[i + 1], f)).normalize(); }
  private kr(s: number) { const k = this.k!, [i, f] = stelle(k, s); return lerp(k.c[i], k.c[i + 1], f); }
  private t3 = new THREE.Vector3(); private t4 = new THREE.Vector3();
  private chasePose(p: THREE.Vector3, l: THREE.Vector3, s: number) {
    const t = this.tan(s, this.t3), q = SPUR - (this.leben?.schlenker(s) ?? 0) * .7; this.at(s, p).addScaledVector(t, -7.1); p.x += -t.z * q * .3; p.z += t.x * q * .3; p.y += 3.0;
    /* Die Kamera gleicht die Steigung nur zur Hälfte aus: bergauf steigt die Straße im Bild sichtbar an, bergab fällt sie ab */
    const y0 = p.y - 3.0 + t.y * 7.1, s2 = Math.min(s + 22, this.k!.len), t2 = this.tan(s2, this.t4); this.at(s2, l); l.x += -t2.z * SPUR * .45; l.z += t2.x * SPUR * .45; l.y -= .7 + (l.y - y0) * .55;
    if (s2 - s < 22) l.addScaledVector(t2, 22 - (s2 - s));
  }
  private stelleFigur(f: Figur, s: number, seite: number, dt: number, v: number, cad: number | null, grade: number, blick = 0) {
    const q = seite - (this.leben?.schlenker(s) ?? 0), zieht = this.leben ? (this.leben.schlenker(s + 1.5) - this.leben.schlenker(s - 1.5)) / 3 : 0;   // beim Ausweichen lenkt er mit
    const o = f.group, p = this.at(s, o.position), t = this.tan(s, this.t3);
    o.position.x += -t.z * q; o.position.z += t.x * q; o.position.y += .12;
    const w = clamp(this.kr(s) * v * 1.6 - zieht * .6, -.45, .45); o.lookAt(p.x + t.x + t.z * zieht, p.y + t.y, p.z + t.z - t.x * zieht); o.rotateZ(w);
    f.update(dt, v, cad, grade, w, blick);
  }
  private wolkenZug(D: number, y: number, tief: number) {
    const v = this.wolken; if (!v) return; v.beginne(); const zug = this.uhr * .0011, c = Math.cos(zug), s = Math.sin(zug), l = [this.camP.x, this.camP.z];
    for (const w of this.wolke) { const x = w.x * c - w.z * s, z = w.x * s + w.z * c, q = Math.atan2(-z, -x) + w.w; v.dazu({ t: w.t, m: lage(l[0] + x * D, y + w.y * D * tief, l[1] + z * D, Math.cos(q), Math.sin(q), w.g * D), a: WEISS, b: WEISS, weit: 0 }); } v.fertig();   // die breite Seite zeigt immer ungefähr hierher
  }

  bild(dt: number, b: Bild) {
    if (!this.k || !this.gel || !this.str || this.tot) return;
    const k = this.k; this.uhr += dt;
    if (this.guete.bild(dt)) this.groesse();
    const G = this.guete.jetzt, lobby = b.akt === 'lobby', land = this.land_!, neu = this.uhr - this.neuSeit < .4;   // neu: noch hinter der weichen Überblendung, da darf mehr je Bild entstehen
    if (b.akt === 'count' && this.aktVor !== 'count') {
      this.sturz = 0; this.oP.copy(this.camP); this.oL.copy(this.camL);
      /* Ist die Vorschau weit weg vom Start, erst weich dorthin wechseln, dann hinunter */
      this.chasePose(this.tP, this.tL, 0);
      if (this.tP.distanceTo(this.camP) > 900) { this.warte = true; this.blende(() => { this.warte = false; if (this.aktVor !== 'count') return; this.flugPose(this.camP, this.camL, 0, [0, 0]); this.oP.copy(this.camP); this.oL.copy(this.camL); }); }
    }
    if (lobby && this.aktVor !== 'lobby') this.flug = Math.min(b.s, k.len - 1);   // nach der Fahrt geht es von dort weiter
    this.aktVor = b.akt;

    let tShift = .17, tHoch = 0, tFov = 44, tRoll = 0, s = 0; const tDunst = lobby ? G.sicht * 1.05 : G.sicht * .6;
    if (lobby) {
      this.tag = land.tag; this.flug += dt * 17;
      if (this.flug > k.len) { if (rund(k)) this.flug -= k.len; else if (!this.warte) { this.warte = true; this.flug = k.len; this.blende(() => { this.warte = false; if (this.aktVor !== 'lobby') return; this.flug = 0; this.flugPose(this.camP, this.camL, 0, [0, 0]); }); } else this.flug = k.len; }
      this.flugPose(this.tP, this.tL, this.flug, b.maus); this.camP.lerp(this.tP, 1 - Math.exp(-dt * 1.6)); this.camL.lerp(this.tL, 1 - Math.exp(-dt * 1.6)); s = this.flug;
    } else if (b.akt === 'count') {
      if (!this.warte) this.sturz = Math.min(1, this.sturz + dt / 2.6); const e = ease(this.sturz); this.tag = lerp(land.tag, 120, e);
      this.chasePose(this.tP, this.tL, 0); this.camP.lerpVectors(this.oP, this.tP, e); this.camP.y += Math.sin(e * Math.PI) * 26; this.camL.lerpVectors(this.oL, this.tL, e);
      tShift = .17 * (1 - e); tHoch = this.hoch = .085 * e; tFov = lerp(44, 64, e); this.shift = tShift; this.fov = tFov; if (this.warte) s = this.flug;
    } else {
      s = Math.min(b.s, k.len); this.tag = 120 + b.zeit;
      this.chasePose(this.tP, this.tL, s); this.camP.lerp(this.tP, 1 - Math.exp(-dt * 7)); this.camL.lerp(this.tL, 1 - Math.exp(-dt * 9));
      tShift = 0; tHoch = .085; tFov = 60 + clamp(b.v - 6, 0, 12) * 1.5; tRoll = clamp(-this.kr(s + 6) * 22, -.22, .22);
    }
    const nearZ = lobby ? 4 : .5, farZ = 11000;
    /* hoch: In der Fahrt rückt das Bild nach oben, damit der Fuchs über dem Tacho fährt und nicht dahinter */
    this.shift = lerp(this.shift, tShift, 1 - Math.exp(-dt * 3)); this.hoch = lerp(this.hoch, tHoch, 1 - Math.exp(-dt * 3)); this.fov = lerp(this.fov, tFov, 1 - Math.exp(-dt * 3)); this.roll = lerp(this.roll, tRoll, 1 - Math.exp(-dt * 2.5)); this.dunst = lerp(this.dunst, tDunst, 1 - Math.exp(-dt * 2.5));
    const cam = this.camera; cam.fov = this.fov; cam.near = nearZ; cam.far = farZ;
    if (this.shift > .002 || this.hoch > .002) cam.setViewOffset(this.w, this.h, -this.shift * this.w, this.hoch * this.h, this.w, this.h); else cam.clearViewOffset();
    cam.updateProjectionMatrix(); cam.position.copy(this.camP); cam.lookAt(this.camL); cam.rotateZ(this.roll);
    this.himmel.position.copy(this.camP); this.himmel.scale.setScalar(farZ * .9);

    /* Tageszeit und Licht */
    const draussen = b.akt !== 'lobby', l = tageslicht(this.tag); this.dunkel = lerp(this.dunkel, draussen && this.leben ? this.leben.tunnel(s) : 0, 1 - Math.exp(-dt * 6));
    setzeZeit(l.abend, l.nacht, this.dunkel, this.uhr); U.uDunst.value.set(this.dunst, .92, 0); U.uMitte.value.y = 1;
    this.wolkenZug(2600, this.camP.y, lerp(1, .38, smooth(.5, 1, this.shift / .17)));   // in der Vorschau tiefer, sonst stehen sie über dem Bild

    /* Die Strecke leuchtet in der Vorschau, damit man sieht, wo es langgeht */
    this.str.leuchte(9, lobby ? .85 : b.akt === 'count' ? .85 * (1 - smooth(.35, .8, this.sturz)) : 0, .0042);
    this.gel.update(this.camP, G.K, lobby || b.akt === 'count' ? 9000 : G.sicht * 1.5, dt, b.akt === 'ride' ? 2.5 : neu ? 8 : 3);

    this.me.group.visible = draussen; this.rivale.group.visible = draussen && b.gs != null && b.akt !== 'count';
    const bau = this.bau, leben = this.leben, o = ort(k, s), auf = smooth(0, 1.1, this.uhr - this.neuSeit);   // eine neue Welt wächst aus dem Boden
    if (bau) {
      const dx = this.camL.x - this.camP.x, dz = this.camL.z - this.camP.z, d = Math.hypot(dx, dz) || 1, oben = lobby || b.akt === 'count' && this.sturz < .6; bau.gross = auf;
      bau.update(o.p[0], o.p[2], oben ? [dx / d, dz / d] : [o.t[0], o.t[2]], G, true, b.akt === 'ride' || !neu ? 2 : 5, oben ? 330 : 45);
    }
    if (draussen) {
      const lauf = b.akt === 'ride' && !b.pause ? dt : 0, blick = leben ? leben.blick(s) : 0, sf = b.akt === 'count' ? 0 : s;
      this.stelleFigur(this.me, sf, SPUR, lauf, b.akt === 'done' ? 0 : b.v, b.cad, b.grade, blick);
      const gs = this.rivale.group.visible ? Math.min(b.gs!, k.len) : null; if (gs != null) this.stelleFigur(this.rivale, gs, SPUR - 1.25, lauf, b.gv, null, 0);
    }
    if (leben) { leben.gross = auf; leben.beginne(); leben.bild(b.pause ? 0 : dt, { s, v: b.akt === 'ride' ? b.v : 0, faehrt: b.akt === 'ride' && !b.pause, nacht: l.nacht, dunkel: this.dunkel }); if (draussen) leben.fahrer(b.akt === 'count' ? 0 : s, SPUR - leben.schlenker(s), l.nacht, this.dunkel); leben.fertig(); }

    this.luft.update(dt, cam, { v: b.v, faehrt: b.akt === 'ride' && !b.pause, pause: b.pause, nacht: l.nacht, dunkel: this.dunkel, hoch: b.akt === 'lobby' ? 0 : b.akt === 'count' ? smooth(.6, 1, this.sturz) : 1 });
    this.zeichne();
  }
  /* Zahlen für Tests und die Leistungsprüfung */
  get stand() { const i = this.renderer.info; return { stufe: this.guete.stufe, bildzeit: this.guete.bildzeit, kacheln: this.gel ? this.gel.kacheln : 0, dinge: this.bau ? this.bau.dichte : 0, geometrien: i.memory.geometries, programme: i.programs?.length ?? 0, dreiecke: i.render.triangles, aufrufe: i.render.calls }; }
}
