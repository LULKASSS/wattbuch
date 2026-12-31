/* Der Fahrer: derselbe Fuchs wie am Apple TV (gebaut in Blender mit apple/scripts/fuchs.py, liegt als fuchs.bin und fuchs.jpg
   bei). Das Modell bringt Haut und Gelenke mit, bewegt wird es hier, genauso wie in apple/Wattbuch/Welt/Fahrer.swift: Die Beine
   treten mit der echten Trittfrequenz, der Oberkörper wiegt mit, am steilen Berg geht er aus dem Sattel, Schwanz, Ohren und
   Schal reagieren auf Tempo, Kurve und Tritt. Der Geist nutzt dieselbe Figur, durchscheinend. */
import * as THREE from 'three';
import { GELENKE, MASS as M, beuge, liesFuchs, pedal, seite, type P3, type Teil, type Teilname } from '../../kern/fuchs';
import { figurStoff } from './stoff';
import netzUrl from './fuchs.bin?url';
import farbUrl from './fuchs.jpg';

export interface Figur { group: THREE.Group; update(dt: number, v: number, cad: number | null, grade: number, schraeg: number, blick?: number): void }
interface Vorlage { netze: Record<Teilname, THREE.BufferGeometry>; orte: P3[]; farbe: THREE.Texture }

const GROESSE = 1.12, [LEIB, KOPF, OHR, OARM, UARM, HAND, OBEIN, UBEIN, FUSS, SCHWANZ, FAHNE] = [0, 1, 2, 4, 6, 8, 10, 12, 14, 16, 26];
const V = (p: P3) => new THREE.Vector3(...p), X = V([1, 0, 0]), Y = V([0, 1, 0]), Z = V([0, 0, 1]), HINTEN = V([0, 0, -1]);
const um = (achse: THREE.Vector3, w: number) => new THREE.Quaternion().setFromAxisAngle(achse, w);
const richtung = (a: P3, b: P3) => V(b).sub(V(a)).normalize();

/* Das Modell einmal laden, für beide Figuren */
let geladen: Promise<Vorlage> | null = null;
export const fuchs = () => geladen ??= (async () => {
  const [d, farbe] = await Promise.all([fetch(netzUrl).then(r => r.arrayBuffer()).then(liesFuchs), new THREE.TextureLoader().loadAsync(farbUrl)]);
  farbe.colorSpace = THREE.SRGBColorSpace; farbe.anisotropy = 8;
  const netz = (t: Teil) => {
    const g = new THREE.BufferGeometry(); g.setIndex(new THREE.BufferAttribute(t.idx, 1));
    g.setAttribute('position', new THREE.BufferAttribute(t.pos, 3)); g.setAttribute('normal', new THREE.BufferAttribute(t.nor, 4, true)); g.setAttribute('uv', new THREE.BufferAttribute(t.uv, 2, true));
    if (t.gel) { g.setAttribute('skinIndex', new THREE.BufferAttribute(t.gel, 4)); g.setAttribute('skinWeight', new THREE.BufferAttribute(t.gew!, 4, true)); }
    return g;
  };
  return { netze: Object.fromEntries(Object.entries(d.teile).map(([n, t]) => [n, netz(t)])) as Vorlage['netze'], orte: d.orte, farbe };
})();

function figur(stoff: (v: Vorlage) => THREE.Material, licht: THREE.Material | null, geist = false): Figur {
  const group = new THREE.Group(), g = new THREE.Group(); g.scale.setScalar(GROESSE); group.add(g);
  const gelenke = GELENKE.map(() => new THREE.Bone()), laeufe: THREE.Object3D[] = [], pedale: THREE.Object3D[] = []; let kurbel: THREE.Object3D | null = null;
  /* Richtungen der Glieder in der Ruhelage: Aus ihnen ergibt sich, wie weit sich ein Gelenk gedreht hat */
  const ruhe = [1, -1].map(s => {
    const sh = seite(M.schulter, s), ha = seite(M.hand, s), e = beuge(sh, ha, M.oberarm, M.unterarm, seite(M.ellpol, s));
    const h = seite(M.bein, s), f = V(pedal(s, 0)).add(V(M.knoechel)).toArray() as P3, k = beuge(h, f, M.schenkel, M.wade, seite(M.kniepol, s));
    return { oarm: richtung(sh, e), uarm: richtung(e, ha), obein: richtung(h, k), ubein: richtung(k, f) };
  });
  fuchs().then(v => {
    const mat = stoff(v);
    /* Der Geist zeichnet erst nur seine Tiefe, dann die Farbe: So scheint nichts von innen durch */
    const tiefe = geist ? figurStoff(v.farbe, false) : null; if (tiefe) tiefe.colorWrite = false;
    const teil = (n: Teilname, m = mat) => {
      const o = new THREE.Group(), haut = n === 'fuchs' ? new THREE.Skeleton(gelenke, v.orte.map(p => new THREE.Matrix4().makeTranslation(-p[0], -p[1], -p[2]))) : null;
      for (const x of tiefe ? [tiefe, m] : [m]) {
        const k = haut ? new THREE.SkinnedMesh(v.netze[n], x) : new THREE.Mesh(v.netze[n], x); k.frustumCulled = false; if (geist) k.renderOrder = x === tiefe ? 3 : 4;
        o.add(k); if (haut) (k as THREE.SkinnedMesh).bind(haut, new THREE.Matrix4());
      }
      g.add(o); return o;
    };
    g.add(...gelenke); teil('fuchs'); teil('rad'); if (licht) teil('licht', licht);
    for (const o of [M.vorn, M.hinten]) { const l = teil('lauf'); l.position.set(...o); laeufe.push(l); }
    kurbel = teil('kurbel'); kurbel.position.set(...M.tretlager); pedale.push(teil('pedal'), teil('pedal'));
    update(0, 0, 0, 0, 0);
  }).catch(e => console.error('Fuchs fehlt:', e));

  const lege = (i: number, p: THREE.Vector3, q: THREE.Quaternion) => { gelenke[i].position.copy(p); gelenke[i].quaternion.copy(q); };
  /* Glieder von a aus aneinanderhängen: jedes dreht sich dem vorigen nach. ziel = [seitlich, hoch] je Glied */
  const kette = (ab: number, n: number, laenge: number, zieh: number) => {
    const w = Array.from({ length: n }, () => [0, 0]), r = V([0, 0, 0]), q = new THREE.Quaternion();
    return (a: THREE.Vector3, dt: number, ziel: (i: number) => [number, number]) => {
      const p = a.clone();
      w.forEach((x, i) => {
        const z = ziel(i), m = dt === 0 ? 1 : Math.min(1, dt * zieh / (1 + i * .12)); x[0] += (z[0] - x[0]) * m; x[1] += (z[1] - x[1]) * m;
        r.set(Math.sin(x[0]) * Math.cos(x[1]), Math.sin(x[1]), -Math.cos(x[0]) * Math.cos(x[1])); lege(ab + i, p, q.setFromUnitVectors(HINTEN, r)); p.addScaledVector(r, laenge);
      });
    };
  };
  const schwanz = kette(SCHWANZ, 10, M.schwanzglied, 9), schal = kette(FAHNE, 5, M.fahnenglied, 14);
  let ph = 0, steh = 0, dreh = 0, uhr = 0, ohr = 0, ohrV = 0, schaut = 0;

  function update(dt: number, v: number, cad: number | null, grade: number, schraeg: number, blick = 0) {
    uhr += dt; dreh = (dreh + v * dt / M.rad) % (2 * Math.PI); for (const l of laeufe) l.rotation.x = dreh;
    /* Tritt: echte Trittfrequenz, sonst aus dem Tempo geschätzt */
    const rpm = cad ?? (v > .5 ? 60 + v * 3 : 0), tempo = Math.min(1, v / 11), still = 1 - Math.min(1, v / 1.5);
    ph = (ph - dt * rpm / 60 * Math.PI * 2) % (2 * Math.PI);
    /* ab 7 % aus dem Sattel, weich hinein und heraus */
    steh += ((grade > 7 && rpm > 20 ? 1 : 0) - steh) * Math.min(1, dt * 2.5);
    const kraft = Math.min(1, rpm / 50), wieg = Math.sin(ph) * (.03 + steh * .06) * kraft, wipp = Math.abs(Math.cos(ph)) * .012 * kraft, atem = Math.sin(uhr * 2.2) * .006 * still;
    const huefte = V(M.huefte), oP = huefte.clone().add(V([wieg * .7, steh * .05 + wipp + atem, steh * .13])), oQ = um(X, steh * .12 + tempo * .1).multiply(um(Z, wieg));
    const am = (p: P3) => V(p).sub(huefte).applyQuaternion(oQ).add(oP);   // Stelle am Leib
    lege(LEIB, oP, oQ);
    /* Der Kopf bleibt ruhig, wenn der Leib wiegt */
    schaut += (blick - schaut) * Math.min(1, dt * 4);
    const kQ = oQ.clone().multiply(um(Y, -schaut * .85)).multiply(um(Z, -wieg * 1.4 - schaut * .08)).multiply(um(X, -tempo * .06 - steh * .10)), kP = am(M.hals); lege(KOPF, kP, kQ);
    const zielOhr = -tempo * .32 + Math.sin(ph * 2) * .07 * kraft - steh * .06, d = Math.min(dt, .03);   // im Wind angelegt, sie federn mit dem Tritt
    ohrV += ((zielOhr - ohr) * 160 - ohrV * 12) * d; ohr += ohrV * d;
    if (kurbel) kurbel.rotation.x = -ph;
    [1, -1].forEach((s, i) => {
      const R = ruhe[i], q = new THREE.Quaternion(), dr = (von: THREE.Vector3, a: P3, b: P3) => q.setFromUnitVectors(von, richtung(a, b));
      lege(OHR + i, V(seite(M.ohr, s)).sub(V(M.hals)).applyQuaternion(kQ).add(kP), kQ.clone().multiply(um(X, ohr)).multiply(um(Z, Math.sin(uhr * .9 + s) * .03)));
      const sh = am(seite(M.schulter, s)).toArray() as P3, ha = seite(M.hand, s), e = beuge(sh, ha, M.oberarm, M.unterarm, seite(M.ellpol, s));
      lege(OARM + i, V(sh), dr(R.oarm, sh, e)); lege(UARM + i, V(e), dr(R.uarm, e, ha)); lege(HAND + i, V(ha), q.identity());
      const a = ph + (s > 0 ? 0 : Math.PI), ped = V(pedal(s, a)), neigt = um(X, .10 + Math.sin(a) * .2), h = am(seite(M.bein, s)).toArray() as P3;
      const f = V(M.knoechel).applyQuaternion(neigt).add(ped).toArray() as P3, k = beuge(h, f, M.schenkel, M.wade, seite(M.kniepol, s));
      lege(OBEIN + i, V(h), dr(R.obein, h, k)); lege(UBEIN + i, V(k), dr(R.ubein, k, f)); lege(FUSS + i, V(f), neigt);
      if (pedale[i]) { pedale[i].position.copy(ped); pedale[i].quaternion.copy(neigt); }
    });
    /* Schwanz: steht im Stand hoch und wedelt langsam, streckt sich mit dem Tempo und schwingt mit dem Tritt */
    schwanz(am(M.schwanz), dt, i => {
      const f = i * .8, quer = Math.sin(ph + Math.PI / 2 - f * .42) * (.08 + .035 * f) * kraft + Math.sin(uhr * 2.4 - f * .4) * .054 * f * still - schraeg * .16 * f;
      return [quer, .15 + (.98 - tempo * .62) * Math.sin(Math.min(1, f / 3.6) * Math.PI * .5) - Math.max(0, f - 4.2) * (.10 + tempo * .06) + Math.sin(uhr * 5 - f * .7) * .05 * tempo];
    });
    schal(am(M.fahne), dt, f => [Math.sin(uhr * (5 + tempo * 7) - f * .95) * (.10 + .05 * f) * (.25 + tempo) + .18 - schraeg * .2, -1.15 + tempo * 1.45 + Math.sin(uhr * (6 + tempo * 8) - f * 1.1) * .13 * (.2 + tempo)]);
  }
  return { group, update };
}

/* Rücklicht leuchtet selbst, der Rest liegt im selben weichen Licht wie die Welt */
export const ich = (): Figur => figur(v => figurStoff(v.farbe, false), new THREE.MeshBasicMaterial({ color: new THREE.Color(0xff4a4a).convertLinearToSRGB() }));
export const geist = (): Figur => figur(v => figurStoff(v.farbe, true), null, true);
