/* Die Modelle der Welt: eine Datei für Mac und Apple TV, alles da, was die Welt aufstellt, und heile Netze */
import { describe, expect, it } from 'vitest';
import { readFileSync } from 'node:fs';
import { liesDinge } from '../../src/kern/dinge';

const roh = readFileSync('src/buehne/welt/dinge.bin'), alle = liesDinge(roh.buffer.slice(roh.byteOffset, roh.byteOffset + roh.byteLength) as ArrayBuffer);
describe('Modelle der Welt', () => {
  it('Mac und Apple TV nutzen dieselbe Datei', () => { expect(Buffer.compare(roh, readFileSync('apple/Wattbuch/Dinge.bin'))).toBe(0); });
  it('jedes Netz ist heil: gleich viele Ecken in jedem Feld, kein Verweis ins Leere, Normalen zeigen irgendwohin', () => {
    for (const [name, t] of Object.entries(alle)) {
      const n = t.pos.length / 3; expect([name, t.nor.length / 4, t.farbe.length / 4, t.mal.length / 4]).toEqual([name, n, n, n]); expect(t.idx.length % 3).toBe(0);
      expect(t.idx.reduce((a, b) => Math.max(a, b), 0)).toBeLessThan(n); expect(t.pos.every(Number.isFinite)).toBe(true);
      let leer = 0; for (let i = 0; i < n; i++) if (Math.hypot(t.nor[i * 4], t.nor[i * 4 + 1], t.nor[i * 4 + 2]) < 90) leer++; expect([name, leer]).toEqual([name, 0]);
    }
  });
  it('alles, was der Bau beim Namen nennt, gibt es', () => {
    const text = ['bau', 'leben'].map(f => readFileSync(`src/buehne/welt/${f}.ts`, 'utf8')).join('\n'), eigene = new Set(['kugel', 'funke', 'puff', 'schnipsel']);
    const namen = new Set([...text.matchAll(/(?:setz\(f, |an\([^']{1,40}, |stell\()'([a-z_0-9]+)'/g)].map(m => m[1])); expect(namen.size).toBeGreaterThan(20);
    expect([...namen].filter(n => !eigene.has(n) && !alle[n] && !alle[n + '1'])).toEqual([]);
  });
});
