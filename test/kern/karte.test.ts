import { describe, expect, it } from 'vitest';
import { einpassung, gefahren, hoeheBei, kmSchritt, profilAus, steigungBei, stelle, stueck, weg } from '../../src/kern/karte';

/* erfundenes Rechteck: 2 km nach Osten, 1 km nach Norden und zurück */
const G = 111320, K = G * Math.cos(50 * Math.PI / 180), P = (o: number, n: number): [number, number] => [50 + n / G, 10 + o / K];
const recht = weg([P(0, 0), P(2000, 0), P(2000, 1000), P(0, 1000), P(0, 0)])!;

describe('Karte einer Runde', () => {
  it('Norden ist oben, Osten rechts, Anteile nach Länge', () => {
    expect(recht.s.map(s => +s.toFixed(3))).toEqual([0, .333, .5, .833, 1]);
    expect(recht.x[1]).toBeCloseTo(2000, 0); expect(recht.y[2]).toBeCloseTo(-1000, 0);
    const [x, y] = stelle(recht, 1 / 6); expect(x).toBeCloseTo(1000, 0); expect(y).toBeCloseTo(0, 0);
    expect(stelle(recht, -1)).toEqual([recht.x[0], recht.y[0]]); expect(stelle(recht, 2)[0]).toBeCloseTo(0, 5);
  });
  it('passt ganz in die Fläche, mittig und unverzerrt', () => {
    const e = einpassung(recht, 300, 200, 10), X = recht.x.map(x => x * e.m + e.dx), Y = recht.y.map(y => y * e.m + e.dy);
    expect(Math.min(...X)).toBeCloseTo(10, 1); expect(Math.max(...X)).toBeCloseTo(290, 1); expect(Math.min(...Y) + Math.max(...Y)).toBeCloseTo(200, 1); expect(Math.min(...Y)).toBeGreaterThan(9);
  });
  it('ein Stück beginnt und endet genau an seinen Stellen', () => {
    const s = stueck(recht, .25, .6); expect(s).toHaveLength(4); expect(s[0]).toEqual(stelle(recht, .25)); expect(s[3]).toEqual(stelle(recht, .6));
  });
  it('ohne Linie gibt es keine Karte', () => { for (const l of [null, undefined, [], [P(0, 0), P(9, 0)], [P(0, 0), P(0, 0), P(0, 0)]]) expect(weg(l as [number, number][])).toBeNull(); });
  it('sagt, wie viel der Runde gefahren ist', () => {
    expect(gefahren(5.9, 8400).bis).toBeCloseTo(.702, 2); expect(gefahren(8.38, 8400).bis).toBe(1); expect(gefahren(16.8, 8400)).toEqual({ bis: 1, runden: 2 }); expect(gefahren(0, 8400).bis).toBe(1);
  });
});
describe('Profil einer Fahrt', () => {
  it('kommt in gleiche Abstände, Steigung in Prozent', () => {
    const p = profilAus([[0, 100], [1000, 100], [1500, 130], [3000, 130]], 300)!;
    expect(p.dist).toBe(3000); expect(p.ele).toHaveLength(301); expect(hoeheBei(p, 1250 / 3000)).toBeCloseTo(115, 1);
    expect(steigungBei(p, 1250 / 3000)).toBeCloseTo(6, 1); expect(steigungBei(p, .1)).toBeCloseTo(0, 5); expect(steigungBei(p, 1)).toBeCloseTo(0, 5);
    expect(profilAus(null)).toBeNull(); expect(profilAus([[0, 1], [50, 2]])).toBeNull();
  });
  it('Kilometer unter dem Profil sind rund und drängen sich nicht', () => { expect(kmSchritt(8.4, 6)).toBe(2); expect(kmSchritt(102, 6)).toBe(20); expect(kmSchritt(2.5, 6)).toBe(.5); expect(kmSchritt(900, 4)).toBe(200); });
});
