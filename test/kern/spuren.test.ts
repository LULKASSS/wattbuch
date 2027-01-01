import { describe, expect, it } from 'vitest';
import { aufKarte, ausPolyline, OFT, oftName, oftStufe, spurnetz, verdichtet, type Wegpunkt } from '../../src/kern/spuren';

/* alle Wege erfunden: Stellen in Metern (Ost, Nord) nah am Äquator, um versatz verschoben */
const M = 1 / 111320, weg = (p: number[][], versatz = 0) => p.map(([o, n]) => [(n + versatz) * M, 10 + (o + versatz) * M]);
const meter = (l: Wegpunkt[][]) => l.reduce((s, z) => s + z.slice(1).reduce((t, p, i) => t + Math.hypot(p[0] - z[i][0], p[1] - z[i][1]) / M, 0), 0);

describe('Netz der Draußen-Fahrten', () => {
  it('Stufen und ihre Namen', () => {
    expect([0, 1, 2, 3, 4, 7, 8, 15, 16, 200].map(oftStufe)).toEqual([0, 0, 1, 1, 2, 2, 3, 3, 4, 4]);
    expect(OFT.map((_, i) => oftName(i))).toEqual(['1×', '2–3×', '4–7×', '8–15×', 'ab 16×']);
  });
  it('ohne Wege leer, kaputte Punkte fallen weg', () => {
    for (const w of [[], [[[50, 10]], []], [[[0, 0], [0, 0], [0, 0]]]]) expect(spurnetz(w).stufen.every(s => !s.length)).toBe(true);
    expect(verdichtet([[0, 0], [99, 10], [1]])).toEqual([]);
  });
  it('eine gemeinsame Straße steht einmal da und zählt jede Fahrt', () => {
    const n = spurnetz([0, 1, 2, 3, 4].map(i => weg([[0, 0], [3000, 0], [3000 + 2000 * Math.cos(i * .5 - 1), 2000 * Math.sin(i * .5 - 1)]], i * 4)));
    expect(n.meist).toBe(5); expect(Math.abs(meter(n.stufen[2]) - 3000)).toBeLessThan(250); expect(Math.abs(meter(n.stufen[0]) - 10000)).toBeLessThan(700);
    expect(n.stufen[3].length + n.stufen[4].length).toBe(0);
  });
  it('hin und zurück oder zehn Runden sind eine Fahrt', () => {
    const n = spurnetz([weg([[0, 0], [4000, 0], [0, 3]])]); expect(n.meist).toBe(1); expect(Math.abs(meter(n.stufen[0]) - 4000)).toBeLessThan(200);
    const block = [[0, 0], [800, 0], [800, 800], [0, 800]], r = spurnetz([weg([...Array.from({ length: 10 }, () => block).flat(), [0, 0]])]);
    expect(r.meist).toBe(1); expect(Math.abs(meter(r.stufen[0]) - 3200)).toBeLessThan(300);
  });
  it('eine Kreuzung mit einer beliebten Straße leuchtet nicht auf', () => {
    const n = spurnetz([...Array.from({ length: 20 }, (_, i) => weg([[0, 0], [4000, 0], [4010, 0]], i % 5)), weg([[2000, -1500], [2000, 0], [2000, 1500]])]);
    expect(n.meist).toBe(20); expect(Math.abs(meter(n.stufen[4]) - 4000)).toBeLessThan(150); expect(Math.abs(meter(n.stufen[0]) - 3000)).toBeLessThan(120);
  });
  it('die Urlaubsrunde wird gezeichnet, zählt aber nicht zur Gegend', () => {
    const n = spurnetz([...Array.from({ length: 6 }, (_, i) => [[50, 9], [50.1, 9.1 + i * .01], [50, 9]]), [[39.5, 2.7], [39.8, 3], [39.5, 2.7]]]);
    expect(n.von[0]).toBeGreaterThan(49.99); expect(n.bis[1]).toBeLessThan(9.17); expect(n.stufen[0].flat().some(p => p[0] < 40)).toBe(true);
  });
  it('Stravas Polyline: ganz und abgerissen', () => {
    expect(ausPolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@')).toEqual([[38.5, -120.2], [40.7, -120.95], [43.252, -126.453]]);   // Googles eigenes Beispiel
    expect(ausPolyline('').length + ausPolyline('_p~iF').length).toBe(0); expect(ausPolyline('_p~iF~ps|U_ulL')).toHaveLength(1);
  });
  it('Stelle auf der Karte: Mitte der Welt in der Mitte, Norden oben, Osten rechts', () => {
    expect(aufKarte(0, 0)[0]).toBe(.5); expect(aufKarte(0, 0)[1]).toBeCloseTo(.5, 12);
    expect(aufKarte(50, 9)[1]).toBeLessThan(.5); expect(aufKarte(50, 9)[0]).toBeGreaterThan(.5); expect(aufKarte(85.0511287798, 0)[1]).toBeCloseTo(0, 9);
  });
});
