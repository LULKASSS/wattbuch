import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { GELENKE, MASS, beuge, liesFuchs, pedal, seite, type P3 } from '../../src/kern/fuchs';

const weit = (a: P3, b: P3) => Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
const roh = readFileSync('src/buehne/welt/fuchs.bin'), datei = liesFuchs(roh.buffer.slice(roh.byteOffset, roh.byteOffset + roh.byteLength) as ArrayBuffer);

describe('Fuchs', () => {
  it('beugt Arm und Bein, ohne die Glieder zu strecken oder zu stauchen', () => {
    for (const s of [1, -1]) for (let a = 0; a < 6.3; a += .3) {
      const h = seite(MASS.bein, s), p = pedal(s, a), f: P3 = [p[0], p[1] + MASS.knoechel[1], p[2] + MASS.knoechel[2]], k = beuge(h, f, MASS.schenkel, MASS.wade, seite(MASS.kniepol, s));
      expect(weit(h, k)).toBeCloseTo(MASS.schenkel, 5); expect(weit(k, f)).toBeCloseTo(MASS.wade, 5); expect(k[2]).toBeGreaterThan((h[2] + f[2]) / 2);
    }
  });
  it('bleibt auch bei zu weitem Ziel eine Zahl', () => { for (const x of beuge([0, 0, 0], [0, 0, 9], .4, .4, [0, 1, 0])) expect(Number.isFinite(x)).toBe(true); });
  it('hat in der Datei dieselben Gelenke an denselben Stellen wie hier', () => {
    expect(datei.gelenke).toEqual(GELENKE); const ort = (n: string) => datei.orte[GELENKE.indexOf(n)];
    for (const [n, p] of [['leib', MASS.huefte], ['kopf', MASS.hals], ['ohrL', MASS.ohr], ['oarmL', MASS.schulter], ['oarmR', seite(MASS.schulter, -1)], ['handL', MASS.hand], ['obeinR', seite(MASS.bein, -1)], ['schwanz0', MASS.schwanz], ['fahne0', MASS.fahne]] as [string, P3][]) expect(weit(ort(n), p), n).toBeLessThan(.001);
  });
  it('hat heile Netze: Ecken passen zu den Dreiecken, Gewichte ergeben 1', () => {
    expect(Object.keys(datei.teile).sort()).toEqual(['fuchs', 'kurbel', 'lauf', 'licht', 'pedal', 'rad']);
    for (const t of Object.values(datei.teile)) { const n = t.pos.length / 3; expect(t.uv.length).toBe(n * 2); expect(t.nor.length).toBe(n * 4); expect(t.idx.length % 3).toBe(0); expect(Array.from<number>(t.idx).reduce((a, b) => Math.max(a, b), 0)).toBeLessThan(n); }
    const f = datei.teile.fuchs; let schief = 0, fremd = 0;
    for (let i = 0; i < f.gew!.length; i += 4) { if (f.gew![i] + f.gew![i + 1] + f.gew![i + 2] + f.gew![i + 3] !== 255) schief++; for (let j = 0; j < 4; j++) if (f.gel![i + j] >= GELENKE.length) fremd++; }
    expect([schief, fremd]).toEqual([0, 0]);
  });
});
