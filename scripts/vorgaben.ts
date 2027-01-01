/* Vorgaben für die Swift-Fassung: lässt die Logik aus src/kern/ rechnen und legt die Ergebnisse als JSON ab.
   Die Swift-Tests (apple/WattbuchKern) rechnen dasselbe und müssen auf dieselben Zahlen kommen. So bleiben beide
   Fassungen gleich, solange es beide gibt. Aufruf: npm run vorgaben. Alle Eingaben sind erfunden. */
import fs from 'node:fs'; import path from 'node:path';
import { schritt, tempoBei } from '../src/kern/physik';
import { bahn, eleAt, gradeAt, anstiege, fahrzeit, ausPunkten } from '../src/kern/strecke';
import { erzeuge, GEN_START, testbahn, ausFahrt } from '../src/kern/erzeugen';
import { Coach, Rampe, grundFuer, grundleistung, zielEinfach, lage, zone, w5 } from '../src/kern/coach';
import { Aufnahme } from '../src/kern/aufnahme';
import { TrittStart, CountAbbruch } from '../src/kern/start';
import { Rivale } from '../src/kern/rivale';
import { segmente, versuche, wann, zeitAuf } from '../src/kern/segmente';
import { zeit } from '../src/kern/format';
import type { Strecke, FahrtKurz } from '../src/kern/typen';
import { form, serie, wocheIst, bestwerte, tagAus, montag, formWort, meilensteine, ftpHinweis, ftpVerlauf, zeitraeume } from '../src/kern/form';
import { ART, GRUND, einheit, wochen, tagesplan, planTage, schaetzeFtp, stundenFuer, fortschritt, gewohnt, type Saison } from '../src/kern/saison';
import { weltkurve, naehe } from '../src/kern/kurve';
import { szenen } from '../src/kern/szenen';
import { FORMEN, bergform, landschaft, richtung } from '../src/buehne/welt/landschaft';
import { einpassung, gefahren, hoeheBei, kmSchritt, profilAus, steigungBei, stelle, stueck, weg } from '../src/kern/karte';
import { aufKarte, kartenjahr, spurnetz } from '../src/kern/spuren';
import { createRequire } from 'node:module';
const kz = createRequire(import.meta.url)('../app/kennzahl.cjs');

const M = 84, FTP = 250;

/* ---------- Physik ---------- */
const physik = { schritt: [] as number[], tempo: [] as number[] };
{ let v = 0; for (let i = 0; i < 600; i++) { v = schritt(v, 150 + 100 * Math.sin(i / 30), 5 * Math.sin(i / 50), M, 0.25); if (i % 10 === 0) physik.schritt.push(v); } }
for (let P = 50; P <= 400; P += 50) for (let g = -8; g <= 12; g += 2) physik.tempo.push(tempoBei(P, g, M));

/* ---------- Strecken, Anstiege, Segmente, Coach ---------- */
const hoehe: [number, number][] = []; for (let i = 0; i <= 200; i++) hoehe.push([i * 50, 100 + 30 * Math.sin(i / 9)]);
const pts: number[][] = []; for (let i = 0; i <= 400; i++) pts.push([50 + i * 0.0002, 10 + Math.sin(i / 40) * 0.01, 200 + 40 * Math.sin(i / 25) + (i % 7) * 0.3]);
const strecken: Strecke[] = [...GEN_START.map(([t, s]) => erzeuge(t, s)), erzeuge('huegel', 99, 12), ausFahrt('Aus Fahrt', hoehe, 5)!, ausPunkten('Aus Punkten', pts)];
const tb = testbahn();

function fahre(st: Strecke, rev: boolean) {
  const rt = bahn(st, rev), proben: number[][] = [];
  for (let d = 0; d <= rt.dist; d += 137) proben.push([eleAt(rt, d), gradeAt(rt, d)]);
  const zeitRunde = fahrzeit(rt, 0, rt.dist, grundleistung(FTP), M), basis = grundFuer(FTP, zeitRunde / 60);
  const co = new Coach(rt, FTP, M, basis, basis * 1.3);
  const lauf: number[][] = [], ansagen: (number | string)[][] = [], dist: number[] = [];
  let d = 0, el = 0;
  while (d < rt.dist && el < 20000) {
    const z = co.ziel(d, el), a = co.ansage(d, el);
    if (a) ansagen.push([el, a.kopf, a.text]);
    if (el % 20 === 0) lauf.push([d, z, co.reserve, co.rest(el)]);
    co.sekunde(z); d = Math.min(rt.dist, d + tempoBei(z, gradeAt(rt, d), M)); el++; dist.push(Math.round(d * 10) / 10);
  }
  /* zweiter, langsamerer Lauf, der nicht ganz ankommt: für Versuche auf den Segmenten */
  const kurz = dist.filter((_, i) => i % 2 === 0).map(x => Math.round(x * 0.93 * 10) / 10);
  const segs = segmente(rt), laeufe = [{ id: 'a', start: '2026-01-05T17:00:00.000Z', dist }, { id: 'b', start: '2026-01-07T17:00:00.000Z', dist: kurz }];
  return {
    id: st.id, rev, dist: rt.dist, loop: rt.loop, proben, anstiege: anstiege(rt), segmente: segs, zeitRunde, basis,
    warm: co.warm, climbs: co.climbs.map(c => [c.w, c.t]), lauf, ansagen, dauer: el,
    versuche: segs.map(s => versuche(s, laeufe)), zeiten: segs.map(s => [zeitAuf(s, dist), zeitAuf(s, kurz)])
  };
}
const fahrten = strecken.flatMap(st => [fahre(st, false), fahre(st, true)]);

/* ---------- Kleine Rechnungen des Coachs ---------- */
const coach = {
  grundFuer: [10, 30, 45, 60, 75, 90, 150].map(m => grundFuer(237, m)),
  zielEinfach: [-9, -3, -0.5, 0, 1, 2.4, 3, 8].map(g => zielEinfach(185, g)),
  lage: [[180, 200], [190, 200], [200, 200], [210, 200], [211, 200], [0, 0]].map(([w, z]) => lage(w, z)),
  zone: [100, 139, 140, 189, 190, 227, 228, 264, 265, 400].map(w => zone(w, 250)),
  w5: [0, 2.4, 2.5, 7.5, 12.49, 187.5, 192.5].map(w5)
};

/* ---------- FTP-Test ---------- */
const rampe = (() => {
  const r = new Rampe(FTP), p: number[] = [], verlauf: (number | boolean)[][] = [];
  for (let t = 0; t < 1500 && !r.fertig; t++) {
    const z = r.ziel(t), watt = z <= 330 ? z + (t % 3) - 1 : 180, kad = z <= 330 ? 90 : 70;
    p.push(watt); const f = r.sekunde(t, watt, kad);
    if (t % 30 === 0 || f) verlauf.push([t, r.stufe(t), z, f]);
  }
  return { start: r.start, verlauf, n: p.length, ergebnis: Rampe.ergebnis(p), zuKurz: Rampe.ergebnis(p.slice(0, 100)) };
})();

/* ---------- Aufnahme mit Auto-Pause ---------- */
const aufnahme = (() => {
  const R = new Aufnahme(), folgen: (number | string)[][] = [];
  const watt = (i: number) => i < 30 ? 150 : i < 40 ? 0 : i < 43 ? 20 : i < 60 ? 160 : i < 63 ? 2 : i < 90 ? 170 : 0;
  for (let i = 0; i < 110; i++) {
    const p = watt(i);
    if (R.pause) { const f = R.warte(p); if (f) folgen.push([i, f.was, R.n]); continue; }
    const f = R.sekunde({ p, hr: 130, cad: 85, spd: 30, dist: i * 8, alt: 100 });
    if (f) folgen.push([i, f.was, f.was === 'pause' ? f.kuerze : R.n]);
  }
  R.vonHand(true); const hand = [R.pause, R.auto, R.warte(200) == null];
  return { folgen, n: R.n, p: R.p, hand };
})();

/* ---------- Start beim Tritt ---------- */
const start = (() => {
  const t = new TrittStart(), ab = new CountAbbruch(), los: number[] = [], abbruch: number[] = [];
  const watt = (i: number) => i < 20 ? 0 : i < 35 ? 60 : i < 45 ? 20 : i < 90 ? 120 : i < 200 ? 0 : 150;
  for (let i = 0; i < 300; i++) {
    const kad = i >= 45 && i < 60 ? 30 : 80;
    if (t.tritt(watt(i), i % 2 ? kad : (i >= 45 && i < 60 ? kad : null), 0.1)) { los.push(i); if (los.length === 1) t.entschaerfen(); }
    if (ab.pruefe(i % 40 < 12 ? 4 : 50, 0.1)) abbruch.push(i);
  }
  return { los, abbruch: abbruch.slice(0, 12) };
})();

/* ---------- Rivale ---------- */
const rivale = (() => {
  const dist: number[] = []; let s = 0;
  for (let i = 0; i < 400; i++) { s += i > 100 && i < 130 ? 0 : 6 + 3 * Math.sin(i / 17); dist.push(Math.round(s * 10) / 10); }
  const r = new Rivale('2026-01-05T17:00:00.000Z', dist);
  return { dist, dauer: r.dauer, ort: [-1, 0, 0.5, 1, 99.25, 110, 250.75, 399.5, 400, 900].map(t => r.ort(t)), wann: [-5, 0, 3, 500, 700.5, 1500, s - 1, s, s + 50].map(x => r.wann(x)), wannSeg: [0, 3, 700.5, s - 2, s + 2, s + 50].map(x => wann(dist, x)) };
})();

const format = [0, 59, 60, 61.4, 599.5, 3599, 3600, 4280, 36000, -5].map(zeit);

/* ---------- Kennzahlen einer Fahrt und Form (erfundene Fahrten, Start immer mittags, damit die Zeitzone nichts ändert) ---------- */
const kennzahl = (() => {
  const p: number[] = []; for (let i = 0; i < 2700; i++) p.push(Math.round(160 + 60 * Math.sin(i / 47) + (i % 13) * 3 + (i > 1200 && i < 1500 ? 80 : 0)));
  const dist = p.map((_, i) => Math.round(i * 7.3 * 10) / 10), alt = p.map((_, i) => Math.round((120 + 20 * Math.sin(i / 300)) * 10) / 10), hr = p.map((_, i) => i % 50 === 0 ? 0 : 120 + (i % 30));
  const r = { id: 'k1', start: '2027-01-10T12:00:00.000Z', name: 'Erfunden', p, dist, alt, hr, cad: p.map(() => 88), gain: 42, ftp: 230 };
  const d = kz.detail(r, 200);
  return { np: [kz.np(p), kz.np(p.slice(0, 20)), kz.np([])], best: [5, 60, 300, 1200, 5000].map(n => kz.bestAvg(p, n)), punkte: [kz.punkte(r, 200), kz.punkte({ ...r, ftp: 0 }, 210), kz.punkte({ noW: true, estW: 150, dur: 3600, ftp: 200, p: [] }, 200)], detail: { ...d, kurve: d.kurve.length, hoehe: d.hoehe.length, kurve0: d.kurve.slice(0, 5), hoehe9: d.hoehe[9] } };
})();
const formFahrten: FahrtKurz[] = [];
const formT = (() => {
  const heute = tagAus('2027-02-18'), fahrten = formFahrten;
  for (let i = 0; i < 60; i++) {
    const tag = heute - 150 + i * 2 + (i % 5 === 0 ? 1 : 0) + (i > 40 ? 30 : 0), d = new Date(tag * 864e5).toISOString().slice(0, 10);
    fahrten.push({ id: 'f' + i, start: d + 'T12:00:00.000Z', name: 'F' + i, routeId: null, rev: false, ganz: false, rolle: true, dauer: 1800 + i * 40, zeit: 1800 + i * 40, km: 12 + (i * 7) % 31, hm: (i * 37) % 400, avgW: 150 + i, stravaId: null, draussen: false, tss: 30 + (i * 11) % 70, b20: i % 3 === 0 ? 180 + (i * 5) % 60 : null, ftpTest: i === 30 ? 205 : null, ftp: 195 + Math.floor(i / 20) * 5 });
  }
  const f = form(fahrten, heute, 30);
  return { form: [f.fitness, f.ermuedung, f.form], verlauf: f.verlauf, wort: [8, 0, -12, -40].map(formWort), serie: [serie(fahrten, heute), serie(fahrten, heute - 60)], woche: [0, 7, 21, 63].map(w => { const x = wocheIst(fahrten, montag(heute) - w); return [x.punkte, x.km, x.tage]; }), beste: bestwerte(fahrten).map(b => [b.name, b.wert, b.art, b.start]) };
})();

/* ---------- Saison (dieselben erfundenen Fahrten wie bei der Form) ---------- */
const saisonT = (() => {
  const F = formFahrten, heute = tagAus('2027-02-18'), von = '2027-02-01';
  const basis: Saison = { art: 'ftp', ziel: 230, bis: '2027-04-11', von, ftp0: 200, last0: gewohnt(F, tagAus(von)) };
  const alle: Saison[] = [basis, { ...basis, tage: 4, minuten: 50 }, { ...basis, art: 'tour', ziel: 120, bis: '2027-03-07' }, { ...basis, bis: '2027-02-20', tage: 6, minuten: 30 }];
  const tage = [-9, -3, 0, 1, 2, 3, 5, 9, 16, 30, 52, 60];
  return {
    gewohnt: basis.last0,
    wochen: alle.map(s => wochen(s).map(w => [w.nr, w.mo, w.soll, w.art])),
    plan: alle.map(s => tage.map(d => { const p = tagesplan(s, F, heute + d, 205, true); return [p.art, p.watt, p.minuten, p.soll, p.ist, p.fahrtenSoll, p.fahrtenIst, p.erledigt, p.vorbei, p.woche.nr, p.wochen, GRUND[p.grund], ART[p.art].bringt, ART[p.art].gefuehl]; })),
    tage: alle.map(s => planTage(s, F, heute, 205, montag(heute) - 7, montag(heute) + 27, true).map(t => [t.tag, t.heute, t.gefahren, t.art, t.minuten, t.watt, t.km, t.grund ?? null, ...Object.values(einheit(t, 205) || {})])),
    schaetzung: [[200, 30, 4, 60, 8], [200, 60, 2, 30, 8], [250, 10, 6, 90, 30], [200, 40, 3, 45, 0]].map(([a, b, c, d, e]) => schaetzeFtp(a, b, c, d, e)),
    stunden: [[200, 30, 210, 8], [200, 30, 200, 8], [200, 30, 300, 8], [220, 55, 228, 12]].map(([a, b, c, d]) => stundenFuer(a, b, c, d)),
    fortschritt: [fortschritt(alle[0], F, 212), fortschritt(alle[2], F, 205), fortschritt({ ...basis, ziel: 190 }, F, 205)].map(x => [x.anteil, x.jetzt]),
    meilensteine: meilensteine(F, 40).map(m => [m.start, m.text]),
    hinweis: [ftpHinweis(F, heute, 205), ftpHinweis(F, heute, 240), ftpHinweis(F, heute, 150, '2027-02-10T00:00:00.000Z'), ftpHinweis(F, heute - 50, 190)],
    ftp: ftpVerlauf(F, 210, '2027-02-18T12:00:00.000Z').map(x => [x.start, x.ftp]),
    zeit: (['woche', 'monat', 'jahr'] as const).map(a => zeitraeume(F, a, heute, a === 'jahr' ? 3 : 15).map(z => [z.name, z.kurz, z.von, z.bis, z.km, z.sek, z.hm, z.n]))
  };
})();

/* ---------- Welt: Landschaft, Szenen, Abstand zur Straße ---------- */
const welt = strecken.map(st => {
  const rt = bahn(st, false), k = weltkurve(rt), nh = naehe(k), l = landschaft(rt.id, rt.gain / Math.max(1, rt.dist / 1000), k.max[1] - k.min[1]), orte: number[][] = [];
  for (let i = 0; i < 40; i++) { const p = Math.floor(i / 39 * (k.n - 1)), w = i * 2.4, r = 4 + (i * 37) % 900; orte.push([k.x[p] + Math.cos(w) * r, k.z[p] + Math.sin(w) * r]); }
  return { id: rt.id, land: l, n: k.n, abstand: orte.map(o => [...nh.nah(o[0], o[1]).slice(0, 2), ...nh.fern(o[0], o[1])]), berge: FORMEN.map(form => orte.map((_, i) => bergform({ ...l, form }, i * 411.5 - 7000, 5200 - i * 377.25))), seite: orte.slice(0, 12).map(o => richtung(l, o[0], o[1])), szenen: szenen(rt, k).map(e => [e.art, e.s, e.laenge, e.seite, e.saat]) };
});

/* ---------- Karte: Weg, Einpassung, gefahrenes Stück, Profil ---------- */
const karte = {
  wege: strecken.map(st => {
    const rt = bahn(st, false), w = weg(rt.line)!, e = einpassung(w, 300, 200, 11), t = stueck(w, .2, .63), p = { ele: rt.ele, dist: rt.dist };
    return { n: w.s.length, passt: [e.m, e.dx, e.dy], stellen: [-1, 0, .1, .37, .5, .92, 1, 2].map(a => stelle(w, a)), stueck: [t.length, ...t[0], ...t[t.length - 1]], hoehe: [0, .13, .5, .77, 1].map(a => hoeheBei(p, a)), steigung: [0, .13, .5, .77, 1].map(a => steigungBei(p, a)) };
  }),
  ohne: [weg(null), weg([]), weg([[50, 10], [50.1, 10]]), weg([[50, 10], [50, 10], [50, 10]])],
  gefahren: [[5.9, 8400], [8.38, 8400], [16.8, 8400], [0, 8400], [3, 0]].map(([k, d]) => { const g = gefahren(k, d); return [g.bis, g.runden]; }),
  profil: (() => { const p = profilAus(hoehe, 60)!; return { ele: p.ele, dist: p.dist }; })(), zuKurz: [profilAus(null), profilAus([[0, 1], [50, 2]])],
  schritt: [[8.4, 6], [102, 6], [2.5, 6], [900, 4], [33, 3]].map(([k, n]) => kmSchritt(k, n))
};

/* ---------- Netz der Draußen-Fahrten: 21 erfundene Fahrten auf fünf Schleifen, leicht versetzt, eine weit weg ---------- */
const schleife = (i: number) => Array.from({ length: 401 }, (_, k) => { const a = k / 400 * 2 * Math.PI, r = .05 * (1 + .3 * Math.sin(a * 3 + i % 5)); return [50.0123 + r * Math.sin(a) + i * 1.3e-5, 9.0456 + r * 1.5 * (Math.cos(a) - 1) + i * .7e-5]; });
const netz = spurnetz([...Array.from({ length: 20 }, (_, i) => schleife(i)), schleife(3).map(([b, l]) => [b - 9, l + 4])]);
const spuren = { meist: netz.meist, von: netz.von, bis: netz.bis, stufen: netz.stufen.map(s => ({ linien: s.length, punkte: s.reduce((n, l) => n + l.length, 0), b: s.flat().reduce((n, p) => n + p[0], 0), l: s.flat().reduce((n, p) => n + p[1], 0) })), karte: [[0, 0], [50, 9], [-33.5, 151.2]].map(([b, l]) => aufKarte(b, l)),
  jahr: [[], [2027], [2027, ...Array(9).fill(2026), 2025, 2025], [...Array(10).fill(2027), ...Array(80).fill(2026)], [2026, 2025, 2026, 2025]].map(kartenjahr) };

const abstand = welt.map(w => w.abstand);
const out = { abstand, welt: welt.map(w => ({ ...w, abstand: undefined })), karte, spuren, saison: saisonT, kennzahl, form: formT, physik, strecken, testbahn: { id: tb.id, dist: tb.dist, n: tb.ele.length, line: tb.line }, fahrten, coach, rampe, aufnahme, start, rivale, format };
const ziel = path.join(process.argv[2] || 'apple/WattbuchKern/Tests/WattbuchKernTests/Vorgaben', 'kern.json');
fs.mkdirSync(path.dirname(ziel), { recursive: true });
fs.writeFileSync(ziel, JSON.stringify(out));
console.log(ziel, Math.round(fs.statSync(ziel).size / 1024) + ' KB');
