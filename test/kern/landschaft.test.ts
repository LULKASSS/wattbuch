import { describe, expect, it } from 'vitest';
import { FORMEN, bergform, landschaft, richtung } from '../../src/buehne/welt/landschaft';

describe('Landschaft je Strecke', () => {
  const viele = Array.from({ length: 200 }, (_, i) => landschaft('strecke' + i, 10, 120));
  it('ist je Strecke fest und unterscheidet sich zwischen den Strecken', () => {
    expect(landschaft('a', 10, 100)).toEqual(landschaft('a', 10, 100));
    for (const f of FORMEN) expect(viele.filter(l => l.form === f).length).toBeGreaterThan(15);
    for (const t of [0, 1, 2, 3]) expect(viele.filter(l => l.ton === t).length).toBeGreaterThan(20);
  });
  it('gibt flachen Runden keine Zacken und bergigen keine sanften Kuppen', () => {
    for (let i = 0; i < 80; i++) { expect(landschaft('f' + i, 3, 20).form).not.toBe('spitzen'); expect(landschaft('b' + i, 25, 900).form).not.toBe('kuppen'); }
  });
  it('rechnet Berge zwischen 0 und gut 1, jede Form hat hohe und niedrige Stellen', () => {
    for (const form of FORMEN) {
      const l = { ...viele[0], form }, h: number[] = []; for (let x = -9000; x <= 9000; x += 450) for (let z = -9000; z <= 9000; z += 450) h.push(bergform(l, x, z));
      expect(Math.min(...h)).toBeGreaterThanOrEqual(0); expect(Math.max(...h)).toBeLessThan(1.15); expect(Math.max(...h)).toBeGreaterThan(.45); expect(Math.min(...h)).toBeLessThan(.2);
    }
    expect(richtung(viele[0], Math.cos(viele[0].seite), Math.sin(viele[0].seite))).toBeCloseTo(1); expect(richtung(viele[0], -Math.cos(viele[0].seite), -Math.sin(viele[0].seite))).toBeCloseTo(.5);
  });
});
