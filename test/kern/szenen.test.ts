import { describe, expect, it } from 'vitest';
import { bahn } from '../../src/kern/strecke';
import { erzeuge, GEN_START, testbahn } from '../../src/kern/erzeugen';
import { klippen, kurve, weltkurve } from '../../src/kern/kurve';
import { ausweichen, ende, szenen, type Szene } from '../../src/kern/szenen';

const bahnen = [...GEN_START.map(([t, s]) => bahn(erzeuge(t, s), false)), bahn(erzeuge('huegel', 99, 40), false)];
describe('Szenen am Weg', () => {
  it('liegen auf der Runde, überschneiden sich nicht und wechseln ab', () => {
    for (const rt of bahnen) {
      const k = kurve(rt), e = szenen(rt, k);
      expect(e.length).toBeGreaterThan(rt.dist / 1000);
      expect(new Set(e.map(x => x.art)).size).toBeGreaterThanOrEqual(Math.min(8, e.length));
      e.forEach((x, i) => { expect(x.s).toBeGreaterThanOrEqual(50); expect(ende(x)).toBeLessThanOrEqual(k.len - 50); if (i) expect(x.s).toBeGreaterThanOrEqual(ende(e[i - 1])); });
    }
  });
  it('sind je Strecke fest und je Richtung andere', () => {
    const st = erzeuge('huegel', 7), a = bahn(st, false), b = bahn(st, true);
    expect(szenen(a, kurve(a))).toEqual(szenen(a, kurve(a)));
    expect(szenen(a, kurve(a)).map(x => x.s)).not.toEqual(szenen(b, kurve(b)).map(x => x.s));
  });
  it('eine kurze Bahn bleibt leer', () => { const t = bahn(testbahn(), false); expect(szenen({ ...t, dist: 500 }, { ...kurve(t), len: 500 })).toEqual([]); });
  it('ausgewichen wird weich, nur vor Hindernissen und nie von der Straße', () => {
    for (const art of ['stamm', 'baustelle', 'schafe', 'dorf'] as const) {
      const e: Szene = { id: 0, art, s: 100, laenge: 60, seite: 1, saat: 1 }, q = Array.from({ length: 801 }, (_, i) => ausweichen(e, 90 + i * .1));
      expect(q[0]).toBe(0); expect(q[800]).toBe(0); expect(Math.max(...q)).toBe(art === 'stamm' || art === 'baustelle' ? 3.5 : 0);
      for (let i = 1; i < q.length; i++) expect(Math.abs(q[i] - q[i - 1])).toBeLessThan(.04);
    }
  });
  it('liegt das Ende hoch über dem Start, wird die Runde aufgerollt: Länge, Höhen und Kurven bleiben', () => {
    const rt = bahn(erzeuge('huegel', 7), false), a = kurve(rt), b = weltkurve(rt); expect(klippen(a)).toBeGreaterThan(0); expect(klippen(b)).toBeLessThan(klippen(a) * .5);
    expect(b.n).toBe(a.n); expect(b.len).toBe(a.len); expect([...b.y.slice(0, 9)]).toEqual([...a.y.slice(0, 9)]); for (const i of [5, 900, a.n - 2]) expect(Math.hypot(b.x[i + 1] - b.x[i], b.z[i + 1] - b.z[i])).toBeCloseTo(b.ds, 0);
    const flach = bahn(testbahn(), false); expect(weltkurve(flach).x).toEqual(kurve(flach).x);
  });
});
