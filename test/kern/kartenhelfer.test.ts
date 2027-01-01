/* Der Hauptprozess und sein Kartenhelfer (app/karte.cjs), mit nachgebautem Helfer und ohne Netz */
import { afterEach, describe, expect, it } from 'vitest';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';

const { createKarte } = createRequire(import.meta.url)('../../app/karte.cjs') as { createKarte: (o: object) => { bild(q: URLSearchParams): Promise<Buffer | null | 'alt'>; stop(): void; laeuft: boolean } };
const neu = (mehr = {}) => karte = createKarte({ programm: resolve('test/karten-helfer.mjs'), ...mehr }), frage = (b: number, platz = 'gross') => new URLSearchParams({ x: '.5', y: '.3', w: '.001', h: '.0005', b: String(b), t: '300', art: 'satellit', platz });
let karte: ReturnType<typeof createKarte>; afterEach(() => karte.stop());

describe.skipIf(process.platform === 'win32')('Kartenhelfer', () => {
  it('liefert ein Bild, auch mehrere nacheinander', async () => {
    neu(); for (let i = 0; i < 3; i++) { const b = await karte.bild(frage(600)) as Buffer; expect([b[0], b[1], b[b.length - 2], b[b.length - 1]]).toEqual([0xff, 0xd8, 0xff, 0xd9]); }
  });
  it('wartet schon eine Frage für denselben Platz, zählt nur die jüngste', async () => {
    neu(); const a = [frage(669), frage(601), frage(602), frage(600, 'kachel')].map(q => karte.bild(q)), e = await Promise.all(a);
    expect(e[0]).toBeInstanceOf(Buffer); expect(e[1]).toBe('alt'); expect(e[2]).toBeInstanceOf(Buffer); expect(e[3]).toBeInstanceOf(Buffer);
  });
  it('nach Absturz, Schweigen und Fehler geht es mit der nächsten Frage weiter', async () => {
    neu({ geduld: 1500 }); expect(await karte.bild(frage(666))).toBeNull(); expect(await karte.bild(frage(600))).toBeInstanceOf(Buffer);
    expect(await karte.bild(frage(667))).toBeNull(); expect(await karte.bild(frage(668))).toBeNull(); expect(await karte.bild(frage(600))).toBeInstanceOf(Buffer);
  });
  it('stürzt er immer wieder ab, ist nach fünf Mal Schluss', async () => {
    neu(); for (let i = 0; i < 5; i++) expect(await karte.bild(frage(666))).toBeNull();
    expect(await karte.bild(frage(600))).toBeNull(); expect(karte.laeuft).toBe(false);
  });
  it('unsinnige Fragen erreichen ihn nicht, in Ruhe endet er, fehlt er, gibt es kein Bild', async () => {
    neu({ ruhe: 50 }); expect(await karte.bild(new URLSearchParams({ x: 'a' }))).toBeNull(); expect(karte.laeuft).toBe(false);
    await karte.bild(frage(600)); expect(karte.laeuft).toBe(true); await new Promise(r => setTimeout(r, 150)); expect(karte.laeuft).toBe(false);
    neu({ programm: resolve('test/gibt-es-nicht') }); expect(await karte.bild(frage(600))).toBeNull();
  });
});
