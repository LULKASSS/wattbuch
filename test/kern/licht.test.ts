/* Licht der Welt: Tageslauf, Schein und Strahlen je Detailstufe, was in der Luft liegt, Wolkentürme */
import { readFileSync } from 'node:fs';
import * as THREE from 'three';
import { describe, expect, it } from 'vitest';
import { STUFEN } from '../../src/buehne/welt/guete';
import { sonneImBild } from '../../src/buehne/welt/leuchten';
import { Luft, windstaerke, type Luftlage } from '../../src/buehne/welt/luft';
import { SONNE, tageslicht } from '../../src/buehne/welt/stoff';

describe('Tageslauf', () => {
  it('beginnt am Tag, wird Abend, dann Nacht, und endet wieder am Tag', () => {
    expect(tageslicht(120)).toEqual({ abend: 0, nacht: 0 });
    expect(tageslicht(900).abend).toBe(1); expect(tageslicht(900).nacht).toBe(0);
    expect(tageslicht(1700).nacht).toBe(1);
    expect(tageslicht(2639.9).abend).toBeLessThan(.01); expect(tageslicht(2639.9).nacht).toBe(0);
  });
});

describe('Schein und Strahlen', () => {
  const blick = (x: number, z: number) => { const c = new THREE.PerspectiveCamera(60, 16 / 9, .1, 9000); c.position.set(500, 40, -900); c.lookAt(500 + x * 100, 40, -900 + z * 100); c.updateMatrixWorld(); return c; };
  it('stehen dort, wo die Sonne steht, und verschwinden hinter der Kamera', () => {
    const wo = { x: 0, y: 0 };
    expect(sonneImBild(blick(SONNE.x, SONNE.z), wo)).toBe(1); expect(wo.x).toBeCloseTo(.5, 2); expect(wo.y).toBeGreaterThan(.5); expect(wo.y).toBeLessThan(.8);
    expect(sonneImBild(blick(-SONNE.x, -SONNE.z), wo)).toBe(0);
  });
  it('laufen am Bildrand weich aus, ohne Sprung', () => {
    const wo = { x: 0, y: 0 }, a0 = Math.atan2(SONNE.z, SONNE.x); let vor = 1;
    for (let g = 0; g <= 180; g++) { const a = a0 + g * Math.PI / 180, k = sonneImBild(blick(Math.cos(a), Math.sin(a)), wo); expect(k).toBeLessThanOrEqual(vor + 1e-6); expect(vor - k).toBeLessThan(.12); vor = k; }
    expect(vor).toBe(0);
  });
  it('fallen als Erstes weg, wenn der Rechner nicht mitkommt', () => {
    expect(STUFEN[0].licht).toBe(2); expect(STUFEN[STUFEN.length - 1].licht).toBe(0);
    for (let i = 1; i < STUFEN.length; i++) expect(STUFEN[i].licht).toBeLessThanOrEqual(STUFEN[i - 1].licht);
  });
});

describe('Was in der Luft liegt', () => {
  const fahrt: Luftlage = { v: 9, faehrt: true, pause: false, nacht: 0, dunkel: 0, hoch: 1 };
  const nach = (l: Partial<Luftlage>) => { const luft = new Luft(), cam = new THREE.PerspectiveCamera(); for (let i = 0; i < 300; i++) luft.update(1 / 60, cam, { ...fahrt, ...l }); return luft.kraft; };
  it('Fahrtwind erst, wenn es schnell wird', () => {
    expect(windstaerke(0)).toBe(0); expect(windstaerke(7)).toBe(0); expect(windstaerke(11)).toBeGreaterThan(.3); expect(windstaerke(30)).toBe(1);
    expect(nach({ v: 6 })[2]).toBe(0); expect(nach({ v: 15 })[2]).toBeGreaterThan(.5);
  });
  it('am Tag Pollen und Blätter, im Tunnel nichts, in der Pause kein Fahrtwind', () => {
    expect(nach({})[0]).toBeGreaterThan(.9); expect(nach({})[1]).toBeGreaterThan(.9);
    for (const k of nach({ dunkel: 1, v: 15 })) expect(k).toBeLessThan(.01);
    expect(nach({ faehrt: false, pause: true, v: 15 })[2]).toBe(0);
  });
  it('nachts keine Blätter, in der Vorschau von oben nichts', () => {
    expect(nach({ nacht: 1 })[1]).toBe(0); expect(nach({ hoch: 0, faehrt: false })).toEqual([0, 0, 0]);
  });
});

describe('Wolkentürme', () => {
  const datei = readFileSync('src/buehne/welt/dinge.bin'), kopf = JSON.parse(datei.subarray(4, 4 + datei.readUInt32LE(0)).toString());
  it('stehen im Vorrat und bleiben klein genug zum Zeichnen', () => {
    for (const n of ['turm1', 'turm2', 'turm3']) { expect(kopf[n], n).toBeTruthy(); expect(kopf[n].idx[1] / 3).toBeGreaterThan(2000); expect(kopf[n].idx[1] / 3).toBeLessThan(6000); }
  });
});
