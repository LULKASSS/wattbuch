/* Die Wege für die Karte aller Draußen-Fahrten (app/stravalauf.cjs): was von Strava draufkommt und wie die genauen Wege nach
   und nach kommen. Strava, Datenordner und Uhr sind nachgebaut. */
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { createRequire } from 'node:module';

const { createStravaLauf, draussenAus } = createRequire(import.meta.url)('../../app/stravalauf.cjs') as any;
const VIERTEL = 15 * 60000, a = (id: number, mehr = {}) => ({ id, sport_type: 'Ride', start_date: '2024-05-10T16:00:00Z', moving_time: 1800, distance: 12345.6, map: { summary_polyline: 'grob' + id }, ...mehr });

function bau(list: any[], weg: (id: string) => any = id => ({ polyline: 'genau' + id }), geloescht: string[] = []) {
  const d: any = { wege: null, draussen: null, spuren: {}, merk: {} }, gefragt: string[] = []; let gemeldet = 0;
  const daten = { dir: '/gibt/es/nicht', lies: (_: string, x: any) => ({ ...x, ...d.merk }), schreib: (_: string, x: any) => { d.merk = x; }, fahrtIds: () => [], fahrten: () => [], strecken: () => [],
    wege: () => d.wege, wegeSpeichern: (w: any) => { d.wege = w; }, draussen: () => d.draussen, draussenSpeichern: (w: any) => { d.draussen = w; }, spuren: () => d.spuren, spurenDazu: (w: any) => { d.spuren = { ...d.spuren, ...w }; } };
  const strava = { status: async () => ({ connected: true, canRead: true, central: true, athlete: null }), activities: async ({ page }: any) => ({ list: page === 1 ? list : [] }), streams: async () => ({ streams: {} }), weg: async (id: string) => { gefragt.push(id); return weg(id); } };
  const lauf = createStravaLauf({ strava, daten, konto: { weg: () => geloescht, merke() {} }, meldeSpuren: () => gemeldet++ });
  return { d, gefragt, lauf, get gemeldet() { return gemeldet; } };
}
let x: ReturnType<typeof bau>;
beforeEach(() => { vi.useFakeTimers({ now: Date.parse('2027-01-01T12:00:00Z') }); }); afterEach(() => { x?.lauf.stop(); vi.useRealTimers(); });

describe('Wege für die Karte', () => {
  it('draußen: ohne Rolle, Zwift, Eigenes und Kurzes', () => {
    expect(draussenAus([a(1), a(2, { trainer: true }), a(3, { sport_type: 'VirtualRide' }), a(4, { moving_time: 200 }), a(5, { external_id: 'wattbuch-9.tcx' }), a(6, { map: { summary_polyline: '' } }), a(7, { sport_type: 'Run' })])).toEqual({ 1: ['2024-05-10T16:00:00.000Z', 12346] });
  });
  it('auch Fahrten, die es hier nicht gibt, gelöschte nicht', async () => {
    x = bau([a(1), a(2), a(3, { sport_type: 'VirtualRide' })], undefined, ['sv2']); await x.lauf.start(); await vi.advanceTimersByTimeAsync(10);
    expect(x.lauf.spuren()).toEqual({ 1: ['grob1', false, '2024-05-10T16:00:00.000Z', 12.346], 2: ['grob2', false], 3: ['grob3', false] }); expect(x.gemeldet).toBe(1);
  });
  it('genaue Wege: 60 je Viertelstunde, dann von selbst weiter, jeder einmal, das Angesehene zuerst', async () => {
    const list = Array.from({ length: 95 }, (_, i) => a(100 + i)); x = bau(list); await x.lauf.start(); await vi.advanceTimersByTimeAsync(10); expect(x.gefragt).toEqual([]);
    const ids = ['150', '151', ...list.map(l => String(l.id))]; x.lauf.spurenHolen(ids); await vi.advanceTimersByTimeAsync(100);
    expect(x.gefragt).toHaveLength(60); expect(x.gefragt.slice(0, 3)).toEqual(['150', '151', '100']); expect(Object.keys(x.d.spuren)).toHaveLength(60);
    x.lauf.spurenHolen(ids); await vi.advanceTimersByTimeAsync(VIERTEL / 2); expect(x.gefragt).toHaveLength(60);                       // wer die Karte wieder öffnet, holt nicht mehr
    await vi.advanceTimersByTimeAsync(VIERTEL / 2 + 1000); expect(x.gefragt).toHaveLength(95); expect(new Set(x.gefragt).size).toBe(95); expect(x.d.spuren[194]).toBe('genau194');
    await vi.advanceTimersByTimeAsync(VIERTEL * 8); expect(x.gefragt).toHaveLength(95);
  });
  it('was nicht kommt, hält den Rest nicht auf; bei Strava gelöscht heißt: es bleibt beim groben', async () => {
    let kaputt = true; x = bau(Array.from({ length: 6 }, (_, i) => a(i + 1)), id => { if (id === '5') throw Object.assign(new Error('weg'), { status: 404 }); if (kaputt && +id < 4) throw new Error('kein Netz'); return { polyline: 'genau' + id }; });
    await x.lauf.start(); await vi.advanceTimersByTimeAsync(10); x.lauf.spurenHolen(['1', '2', '3', '4', '5', '6']); await vi.advanceTimersByTimeAsync(100);
    expect(x.gefragt).toEqual(['1', '2', '3']); await vi.advanceTimersByTimeAsync(VIERTEL + 100); expect(x.d.spuren).toEqual({ 4: 'genau4', 5: 'grob5', 6: 'genau6' });
    kaputt = false; await vi.advanceTimersByTimeAsync(VIERTEL * 4 + 100); expect(Object.keys(x.d.spuren)).toHaveLength(6); expect(x.gefragt).toHaveLength(9);
  });
});
