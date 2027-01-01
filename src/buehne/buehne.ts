/* Bühne: das sichtbare Fenster. Zeigt die Welt und die Anzeige und schickt Befehle an den Maschinenraum.
   Hier wird nichts aufgenommen und nichts gerechnet, was die Fahrt ausmacht: Hängt die Grafik, läuft die Fahrt weiter. */
import '../stil.css';
import type { Strecke, FahrtKurz, FahrtDetail, Werte, Zustand, Ereignis, Ergebnis } from '../kern/typen';
import { bahn, anstiege, fahrzeit, type Bahn } from '../kern/strecke';
import { grundleistung, grundFuer, lage, zone } from '../kern/coach';
import { fmt, zeit, tag } from '../kern/format';
import { segmente, versuche } from '../kern/segmente';
import { gefahren, profilAus, weg as wegAus, type Profil, type Weg } from '../kern/karte';
import { bestwerte, form, formWort, ftpHinweis, HAERTEN, haerteStufe, haerteVon, ftpVerlauf, isoTag, meilensteine, serie, tagAus, tagNr, wocheIst, zeitraeume, type ZeitArt } from '../kern/form';
import { ART, GRUND, einheit, erzeugteRunde, fortschritt, gewohnt, passende, planTage, schaetzeFtp, stundenFuer, stundenVon, tagesplan, teilrunde, wochen, wochenplan, type Plantag, type Saison, type Tagesplan } from '../kern/saison';
import { tempoBei } from '../kern/physik';
import { Welt, type Akt } from './welt/welt';
import { auf, aufTon, fahrtProfil, haerteFarbe, held, landkarte, linie, profil, saatVon, stimmungFahrt, stimmungStrecke, streckenprofil, strichBei, striche, ton, treppe, umriss, waechst, wort, type Stimmung, type Teil } from './bild';
import { strassen } from './karte';
import type { KontoStand, Gemerkt, StravaStand } from '../bruecke';

const W = window.wattbuch;
const $ = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;
const clamp = (x: number, a: number, b: number) => Math.min(b, Math.max(a, x));
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;

interface Runde { st: Strecke; rt: Bahn; rtR?: Bahn; best: FahrtKurz | null; zuletzt: string | null; tag: string; min: number; seed: number }
let runden: Runde[] = [], alleFahrten: FahrtKurz[] = [], pick = 0, ftp = 200, gewicht = 84, koerper = 75;
let saison: Saison | null = null, plan: Tagesplan | null = null, heuteId: string | null = null;
let wege: Record<string, [number, number][]> = {};   // Strava-ID → Weg der Fahrt
let testR: Runde | null = null, rev = false, halten = true, werteJetzt: Werte | null = null;
/* Bahn der Runde in der gewählten Richtung */
const rtVon = (r: Runde) => rev && !r.st.test ? (r.rtR || (r.rtR = bahn(r.st, true))) : r.rt;
const heuteTag = () => tagNr(new Date());
let z: Zustand | null = null, zZeit = 0, akt: Akt = 'lobby', aktRt: Bahn | null = null, haupt: { s: number; top: number } | null = null;
const welt = new Welt($<HTMLCanvasElement>('gl'));
const maus: [number, number] = [0, 0];
addEventListener('pointermove', e => { maus[0] = e.clientX / innerWidth - .5; maus[1] = e.clientY / innerHeight - .5; });

/* ---------- Lobby ---------- */
const seedOf = (id: string) => { let h = 7; for (const c of id) h = (Math.imul(h, 31) + c.charCodeAt(0)) >>> 0; return h % 1000; };
async function ladeRunden() {
  let [strecken, fahrten, werte, sa, wg] = await Promise.all([W.strecken(), W.fahrten(), W.werte(), W.saison(), W.wege()]); wege = wg;
  /* beim allerersten Start legt der Maschinenraum die ersten Runden gerade erst an */
  for (let i = 0; !strecken.length && i < 40; i++) { await new Promise(r => setTimeout(r, 250)); strecken = await W.strecken(); }
  werteJetzt = werte;
  if (werte) { ftp = werte.ftp || ftp; koerper = werte.weight || 75; gewicht = koerper + (werte.bike || 9); halten = werte.erg !== false; }
  /* Die FTP zieht von selbst nach: 95 % der besten 20 Minuten der letzten sechs Wochen, wenn das mehr ist. Gezählt
     werden nur Fahrten, seit die FTP zuletzt gesetzt wurde. Nach unten geht sie nur von Hand oder per Test. */
  const hoeher = ftpHinweis(fahrten, heuteTag(), ftp, werte && werte.ftpAm);
  if (hoeher && akt === 'lobby') { werteJetzt = await W.werteSetzen({ ftp: hoeher }); ftp = hoeher; toast('FTP', fmt(hoeher) + ' W', 6000); }
  alleFahrten = fahrten; saison = sa;
  /* Mit Saison gibt der Tag die Zielleistung vor, ohne richtet sie sich nach der Fahrzeit der Runde (`leistungFuer`) */
  plan = saison ? tagesplan(saison, fahrten, heuteTag(), ftp, true) : null;
  const baue = (st: Strecke): Runde => {
    const rt = bahn(st), alle = fahrten.filter(f => f.routeId === st.id && f.rolle), eigene = alle.filter(f => !f.rev);
    const best = eigene.filter(f => f.ganz).sort((a, b) => a.dauer - b.dauer)[0] || null;
    const zuletzt = alle.length ? alle[alle.length - 1].start : null;   // in beiden Richtungen
    return { st, rt, best, zuletzt, tag: '', min: Math.round(fahrzeit(rt, 0, rt.dist, leistungFuer(rt), gewicht) / 60), seed: seedOf(st.id) };
  };
  runden = strecken.filter(st => !st.test).map(baue);
  const tb = strecken.find(st => st.test); testR = tb ? { ...baue(tb), min: 25 } : null;
  let heute: Runde | undefined;
  /* Die Runde, die zuletzt gefahren wurde, steht vorn (auch mit Saison; der Tag gibt dann nur die Zielleistung vor) */
  const gefahren = runden.filter(r => r.zuletzt && !r.st.plan).sort((a, b) => b.zuletzt!.localeCompare(a.zuletzt!))[0];
  /* Tag des FTP-Tests: die flache Bahn ist die Runde für heute */
  if (plan && plan.art === 'test' && testR) { runden.push(testR); heute = testR; }
  else if (gefahren) {
    for (const r of runden.filter(r => r.st.plan)) W.streckeWeg(r.st.id);
    runden = runden.filter(r => !r.st.plan); heute = gefahren;
  } else if (plan) {
    /* Die Runde zum Tag: eine eigene, die zur Dauer passt; sonst ein Stück einer langen eigenen Strecke; sonst eine
       erzeugte. Was für einen früheren Tag angelegt und nie gefahren wurde, verschwindet wieder. */
    const eigen = runden.filter(r => !r.st.plan), kand = eigen.map(r => ({ id: r.st.id, min: r.min, zuletzt: r.zuletzt }));
    let id = passende(plan.minuten, kand);
    if (!id && plan.art === 'frei') id = eigen.slice().sort((a, b) => a.min - b.min)[0]?.st.id || null;
    if (!id) {
      const lange = eigen.filter(r => !r.st.gen && !r.st.teil && r.min >= plan!.minuten * 1.4).sort((a, b) => (a.zuletzt || '').localeCompare(b.zuletzt || ''))[0];
      const neu = (lange && teilrunde(lange.st, plan.minuten, plan.watt, gewicht, heuteTag())) || erzeugteRunde(plan.art, plan.minuten, plan.watt, gewicht, heuteTag());
      id = neu.id;
      if (!runden.some(r => r.st.id === id)) { await W.streckeSpeichern(neu); runden.push(baue(neu)); }
    }
    for (const r of runden.filter(r => r.st.plan && r.st.id !== id)) W.streckeWeg(r.st.id);
    runden = runden.filter(r => !r.st.plan || r.st.id === id);
    heute = runden.find(r => r.st.id === id);
  } else {
    /* Noch keine gefahren und keine Saison: die kürzeste bis 90 Minuten */
    const kurz = runden.filter(r => r.min <= 90), wahl = kurz.length ? kurz : runden;
    heute = wahl.slice().sort((a, b) => a.min - b.min)[0];
  }
  const heuteT = !plan ? 'Heute für dich' : plan.art === 'frei' ? (plan.erledigt ? 'Heute geschafft' : 'Heute frei') : plan.art === 'test' ? 'Heute · FTP-Test' : `Heute · ${ART[plan.art].name} · ${plan.watt} W`;
  for (const r of runden) r.tag = r === heute ? heuteT : r.best ? 'Rivale wartet' : '';
  runden.sort((a, b) => (a === heute ? -1 : b === heute ? 1 : 0)); heuteId = heute ? heute.st.id : null;
  return heute ? runden.indexOf(heute) : 0;
}
/* Schrift so groß, dass der Text in seine Zeile passt */
function einpassen(e: HTMLElement, hoch: number, tief: number) { let px = hoch; e.style.fontSize = px + 'px'; const da = e.clientWidth; if (!da) return; while (px > tief && e.scrollWidth > da) e.style.fontSize = (px -= 2) + 'px'; }
/* Der Weg einer Runde für die Karte; die flache Bahn des FTP-Tests ist keine */
const wegVon = (rt: Bahn) => testR && rt.id === testR.st.id ? null : wegAus(rt.line);
/* Welche Runde war das? Draußen zählt der Weg aus Strava, sonst die Strecke, auf der gefahren wurde (mit dem Stück, das
   geschafft ist), sonst Stravas Weg (Zwift). Eine freie Fahrt hat keinen. */
function rundeVon(f: FahrtKurz): { r: Runde | null; rt: Bahn | null; w: Weg | null; bis: number; runden: number } {
  const r = (f.routeId ? runden.find(x => x.st.id === f.routeId) || (testR && testR.st.id === f.routeId ? testR : null) : null) || (f.stravaId ? runden.find(x => x.st.id === 'sr' + f.stravaId) : null) || null, eigen = f.stravaId ? wege[f.stravaId] : undefined;
  if (eigen && (f.draussen || !r)) return { r, rt: null, w: wegAus(eigen), bis: 1, runden: 1 };
  if (!r) return { r, rt: null, w: null, bis: 1, runden: 1 };
  const rt = f.rev && !r.st.test ? bahn(r.st, true) : r.rt; return { r, rt, w: wegVon(rt), ...gefahren(f.km, rt.dist) };
}
const stimmungVon = (r: Runde): Stimmung => stimmungStrecke(r.st.gain, r.rt.dist);
function fuelleLobby() {
  const r = runden[pick]; if (!r) return;
  $('hTag').textContent = r.tag; const h = $('hName'); h.innerHTML = '';
  [...r.st.name].forEach((ch, i) => { const s = document.createElement('span'); s.textContent = ch === ' ' ? ' ' : ch; s.style.animationDelay = (i * .035) + 's'; h.appendChild(s); });
  /* in Gegenrichtung zählen Fahrzeit und Rivale dieser Richtung */
  const rt = rtVon(r), min = rev && !r.st.test ? Math.round(fahrzeit(rt, 0, rt.dist, leistungFuer(rt), gewicht) / 60) : r.min;
  const best = rev ? alleFahrten.filter(f => f.routeId === r.st.id && f.rev && f.rolle && f.ganz).sort((a, b) => a.dauer - b.dauer)[0] || null : r.best;
  $('hKm').textContent = fmt(r.rt.dist / 1000, 1); $('hHm').textContent = fmt(r.st.gain); $('hMin').textContent = String(min);
  $('hRival').hidden = !best;
  if (best) { $('hWhen').textContent = tag(best.start); $('hBest').textContent = zeit(best.dauer); }
  $('oHalt').classList.toggle('on', halten); $('oRev').classList.toggle('on', rev); $('oRev').hidden = $('oHalt').hidden = !!r.st.test;
  held($('heroH'), stimmungVon(r), saatVon(r.st.id)); zeichneLobby();
  $('stufe').textContent = fmt(ftp) + ' W';
  /* Stufe: mit einer Saison der Weg zum Ziel */
  $('stufeW').hidden = !saison; if (saison) $('stufeB').style.width = (fortschritt(saison, alleFahrten, ftp).anteil * 100).toFixed(1) + '%';
  fuelleStart();
}
/* Alles, was von der Größe des Fensters abhängt: Namen einpassen, Profile zeichnen */
function zeichneLobby() {
  const r = runden[pick]; if (!r) return; const klein = innerHeight <= 720;
  einpassen($('hName'), klein ? 34 : 46, 20); einpassen($('stapel').querySelector('b')!, klein ? 26 : 34, 19);
  profil($<HTMLCanvasElement>('hProf'), rtVon(r), { held: true, blase: !klein }); landkarte($<HTMLCanvasElement>('hKarte'), wegVon(rtVon(r)));
  profil($('stapel').querySelector<HTMLCanvasElement>('.bild')!, r.rt, { held: true, blase: innerHeight > 800 }); landkarte($('stapel').querySelector<HTMLCanvasElement>('.lk')!, wegVon(r.rt));
}
/* Zwei Angaben in einer Zeile; im schmalen Fenster bleibt nur die erste stehen */
function zwei(e: HTMLElement, a: string, b: string) { const x = document.createElement('i'), y = document.createElement('i'); x.textContent = a; y.textContent = b && ' · ' + b; y.className = 'mehr'; e.replaceChildren(x, y); }
/* Startseite: die letzte Fahrt, die eigenen Zahlen und die Runde für heute */
function fuelleStart() {
  const heute = heuteTag(), f = alleFahrten[alleFahrten.length - 1], vor = f ? heute - tagNr(f.start) : 0;
  $('hmL').textContent = f ? 'Letzte Fahrt · ' + (vor <= 0 ? 'heute' : vor === 1 ? 'gestern' : `vor ${vor} Tagen`) : 'Wattbuch'; $('hmL').classList.toggle('gut', !!f && vor <= 0);
  $('hmName').textContent = f ? f.name : 'Noch keine Fahrt'; $('hmF').hidden = !f;
  if (f) { $('hmKm').textContent = f.km ? fmt(f.km, 1) : '–'; $('hmZeit').textContent = zeit(f.zeit); $('hmW').textContent = f.avgW ? fmt(f.avgW) : '–'; $('hmP').textContent = fmt(f.tss || 0); }
  zeichneLetzte = () => { const x = f && rundeVon(f), cv = $<HTMLCanvasElement>('hmKarte'); landkarte(cv, x ? x.w : null, { bis: x ? x.bis : 1, farbe: ton('fg') }); $('hmO').classList.toggle('mk1', !cv.hidden); }; zeichneLetzte();
  const r = runden[pick]; $('hmHeute').textContent = r ? r.tag || 'Nächste Runde' : '';
  /* Stand: vier große Zahlen (Fitness, Woche, FTP, Jahr), darunter Fitness als Kurve und die Wochen als Balken */
  const F = form(alleFahrten, heute), v = F.verlauf, trend = v[v.length - 1] - v[v.length - 15];
  $('dFit').textContent = fmt(F.fitness);
  zwei($('saForm'), alleFahrten.length ? formWort(F.form)[0].toUpperCase() + formWort(F.form).slice(1) : '–', !alleFahrten.length ? '' : trend > 1 ? 'steigt' : trend < -1 ? 'sinkt' : 'hält'); $('saForm').classList.toggle('gut', trend > 1);
  zeichneStand = () => {
    linie($<HTMLCanvasElement>('saKurve'), v, ton('tanne'), { punkt: true });
    wochenBalken($<HTMLCanvasElement>('dBalken'), W8);
  };
  const W8 = zeitraeume(alleFahrten, 'woche', heute, 8), wo = W8[7], J = zeitraeume(alleFahrten, 'jahr', heute, 1)[0], da = alleFahrten.some(x => tagNr(x.start) === heute);
  $('dWo').textContent = fmt(wo.km); zwei($('dWoT'), `${hMin(wo.sek / 60)} h`, `${wo.n} ${wo.n === 1 ? 'Fahrt' : 'Fahrten'}`); $('dWoT').classList.toggle('gut', da);
  farbenZeile($('dFarben'), W8.map(nachHaerte));
  /* FTP gestiegen (in den letzten 30 Tagen): grün, mit dem Zuwachs */
  const wj = werteJetzt, plus = wj && wj.ftpVor && wj.ftpAm && wj.ftpVor < ftp && Date.now() - Date.parse(wj.ftpAm) < 30 * 864e5 ? ftp - wj.ftpVor : 0;
  $('dFtpB2').classList.toggle('gut', plus > 0); $('dFtpPlus').hidden = !plus; $('dFtpPlus').textContent = `+${fmt(plus)} W`;
  $('hmFtp').textContent = fmt(ftp); $('hmWkg').textContent = fmt(ftp / koerper, 1);
  const n = serie(alleFahrten, heute);
  $('dJahrL').textContent = J.name; $('dJahr').textContent = fmt(J.km); zwei($('dJahrT'), `${J.n} ${J.n === 1 ? 'Fahrt' : 'Fahrten'}`, n >= 2 ? `Serie ${n}` : ''); $('dJahrT').classList.toggle('gut', n >= 2);
  const B = bestwerte(alleFahrten), mb = $('dMeilenT'); $('dMeilen').hidden = !B.length; mb.innerHTML = '';
  for (const x of B) { const e = document.createElement('div'); e.className = 'mt'; e.innerHTML = '<small></small><b></b><span></span>'; e.children[0].textContent = x.name; e.children[1].textContent = bestText(x); e.children[2].textContent = datum(x.start); if (heute - tagNr(x.start) <= 7) e.children[1].className = 'gut'; mb.appendChild(e); }
  zeigeSaison();
  if (popWas) fuellePop();
}
let zeichneStand = () => { /* bis die Daten da sind */ }, zeichneLetzte = () => { /* bis die Daten da sind */ };
const bestText = (x: { wert: number; art: string }) => x.art === 'km' ? `${fmt(x.wert)} km` : x.art === 'kmh' ? `${fmt(x.wert, 1)} km/h` : x.art === 'watt' ? `${fmt(x.wert)} W` : x.art === 'hm' ? `${fmt(x.wert)} Hm` : `${hMin(x.wert / 60)} h`;
/* Kilometer eines Zeitraums nach Härte (Locker, Grundlage, Zügig, Hart), als Teile eines Strichs */
const nachHaerte = (z: { von: number; bis: number }) => { const k = [0, 0, 0, 0]; for (const f of alleFahrten) { const t = tagNr(f.start); if (t >= z.von && t <= z.bis) k[haerteVon(f)] += f.km || 0; } return k; };
const teile = (k: number[]): Teil[] => k.map((w, i) => ({ w, farbe: haerteFarbe(i) }));
/* die Farben, die vorkommen, stehen mit ihrem Namen dabei */
function farbenZeile(e: HTMLElement, K: number[][]) { e.innerHTML = ''; HAERTEN.forEach((n, i) => { if (K.some(k => k[i] > 0)) { const s = document.createElement('span'), p = document.createElement('i'); p.style.background = `var(--z${i})`; s.append(p, n); e.appendChild(s); } }); }
function wochenBalken(cv: HTMLCanvasElement, W8: { von: number; bis: number; km: number; kurz: string }[]) {
  /* die Blase steht an der stärksten Woche davor; die laufende steht schon groß darüber */
  let an = -1; W8.slice(0, -1).forEach((w, i) => { if (w.km >= 1 && (an < 0 || w.km > W8[an].km)) an = i; });
  striche(cv, W8.map(w => teile(nachHaerte(w))), { an: an < 0 ? undefined : an, breit: 14, blase: an >= 0 && cv.clientHeight > 96 ? { zahl: `${fmt(W8[an].km)} km`, unter: `ab ${datum(isoTag(W8[an].von) + 'T12:00').replace(/ \d+$/, '')}` } : null });
}
function baueKarten() {
  const n = runden.length, box = $('cards'); box.innerHTML = '';
  runden.forEach((r, i) => box.appendChild(karte(r, i === pick, () => waehle(i))));
  zeichneKarten();
  (box.children[pick] as HTMLElement | undefined)?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  /* Startseite: nur die gewählte Runde, als Stapel; ein Klick führt in die Lobby zu allen Runden */
  const r = runden[pick], st = $('stapel'); st.hidden = !r; $('stapelN').textContent = n > 1 ? `Alle ${n} Runden` : '';
  if (r) { st.querySelector('b')!.textContent = r.st.name; st.querySelector('small')!.textContent = `${fmt(r.rt.dist / 1000, 1)} km · ${fmt(r.st.gain)} Hm · ${r.min} min`; held($('hmH'), stimmungVon(r), saatVon(r.st.id)); }
}
const zeichneKarten = () => runden.forEach((r, i) => { const cv = $('cards').children[i]?.querySelector('canvas'); if (cv) profil(cv, r.rt, { farbe: ton(stimmungVon(r)) }); });
function karte(r: Runde, an: boolean, klick: () => void) {
  const b = document.createElement('button'); b.type = 'button'; b.className = 'card' + (an ? ' on' : ''); b.innerHTML = '<b></b><small></small><span class="kz"><svg viewBox="0 0 24 24" aria-hidden="true"><path/></svg><canvas></canvas></span>'; b.querySelector('path')!.setAttribute('d', umriss(r.st.id, r.st.line)); b.dataset.t = stimmungVon(r);
  b.children[0].textContent = r.st.name; b.children[1].textContent = `${fmt(r.rt.dist / 1000, 1)} km · ${fmt(r.st.gain)} Hm${r.tag.startsWith('Heute') ? ' · Heute' : ''}`;
  b.onclick = klick; return b;
}
const basis = () => plan ? plan.watt : undefined, oben = () => plan ? Math.round(ftp * ART[plan.art].oben) : undefined;
const wahl = (r: Runde) => W.befehl({ was: 'wahl', streckeId: r.st.id, rev: rev && !r.st.test, basis: basis(), oben: oben() });
/* Wechsel der Welt ohne Schwarzbild: das Bild dahinter wird kurz weich, die neue Welt entsteht, es wird wieder scharf */
let blenden = 0;
function blende(fn: () => void) {
  if (!blenden++) welt.abbild($<HTMLCanvasElement>('weich')); document.body.classList.add('wechsel');
  setTimeout(() => { fn(); setTimeout(() => { if (--blenden <= 0) { blenden = 0; document.body.classList.remove('wechsel'); } }, 140); }, 290);
}
/* Die Welt baut sich nur neu, wenn wirklich eine andere Strecke oder Richtung dran ist (Wunsch von Lukas, 30.12.2026).
   weltVon = Strecke, die gerade steht; Länge und Höhenmeter dazu, falls sich ihre Daten geändert haben */
let weltVon = '';
const weltName = (r: Runde) => { const rt = rtVon(r); return `${r.st.id}${rt.rev ? ' umgekehrt' : ''}|${Math.round(rt.dist)}|${Math.round(rt.gain)}`; };
function setzeWelt(r: Runde) { const von = weltName(r); if (von === weltVon) return; welt.strecke(rtVon(r), r.seed); weltVon = von; }
welt.blende = blende;   // Sprünge der Kamera (Ende der Vorschau, Start weit weg) gehen durch dieselbe weiche Überblendung
function zeige(i: number) { const r = runden[i]; setzeWelt(r); wahl(r); }
/* weich nur, wenn sich dahinter wirklich etwas ändert */
function zeigeWeich() { const r = runden[pick]; if (!r) return; if (weltName(r) === weltVon) zeige(pick); else blende(() => zeige(pick)); }
function waehle(i: number) {
  const n = runden.length; i = (i + n) % n;
  if (i === pick || akt !== 'lobby') return;
  pick = i; rev = false; baueKarten(); fuelleLobby(); if (sicht === 'rivalen') { rvAuf = ''; zeigeRivalen(); }
  blende(() => zeige(pick));
}
const start = () => { const r = runden[pick]; if (r && akt === 'lobby') W.befehl(r.st.test ? { was: 'test' } : { was: 'start', streckeId: r.st.id, rev, basis: basis(), oben: oben() }); };
$('oRev').onclick = () => { if (akt !== 'lobby' || !runden[pick]) return; rev = !rev; fuelleLobby(); if (sicht === 'rivalen') { rvAuf = ''; zeigeRivalen(); } blende(() => zeige(pick)); };
$('oHalt').onclick = async () => { halten = !halten; $('oHalt').classList.toggle('on', halten); await W.werteSetzen({ erg: halten }); };

/* ---------- Einblendungen ---------- */
function toast(l: string, b: string, ms = 3600, art = '', gut = false) {
  const e = document.createElement('div'); e.className = 'toast' + (gut ? ' gut' : ''); e.innerHTML = '<span class="lbl"></span><b></b>'; e.firstChild!.textContent = l; e.lastChild!.textContent = b;
  if (art) e.dataset.art = art; $('toasts').appendChild(e);
  if (ms) ausblenden(e, ms); return e;
}
function ausblenden(e: HTMLElement, ms: number) { setTimeout(() => { e.classList.add('out'); setTimeout(() => e.remove(), 600); }, ms); }
function gross(t: string) { const e = $('bigT'); e.textContent = t; e.classList.remove('on'); void e.offsetWidth; e.classList.add('on'); }
W.aufEreignis((e: Ereignis) => { if (e.art === 'gross') gross(e.text); else toast(e.kopf || '', e.text, e.ms); });

/* ---------- Zustand aus dem Maschinenraum ---------- */
function setzeAkt(a: Akt) {
  if (a === akt) return;
  const vor = akt; akt = a; document.body.dataset.stage = a;
  if (a === 'count') {
    const ring = $('ring'); ring.style.transition = 'none'; ring.style.strokeDashoffset = '817'; void ring.getBoundingClientRect(); ring.style.transition = 'stroke-dashoffset 3s linear'; ring.style.strokeDashoffset = '0';
  }
  if (a !== 'lobby') { blatt(null); pop(null); strassen.zu(); }
  if (a !== 'lobby' && sicht !== 'lobby') setzeSicht('lobby');
  /* Kommt die gespeicherte Fahrt nicht, geht es trotzdem zurück (aufgenommen ist sie im Journal) */
  if (a === 'done') setTimeout(() => { if (akt === 'done') W.befehl({ was: 'lobby' }); }, 8000);
  /* Nach der Fahrt: gleich in die Fahrten, die eben gefahrene offen; vorn steht jetzt ihre Runde */
  if (a === 'lobby' && vor === 'done') ladeRunden().then(i => {
    pick = i; rev = false; baueKarten(); fuelleLobby();
    const id = nachFahrt; nachFahrt = '';
    if (id && alleFahrten.some(f => f.id === id)) { setzeSicht('fahrten'); oeffneFahrt(id); }
    zeigeWeich();
  });
}
let cntVor = 0;
W.aufZustand((n: Zustand) => {
  z = n; zZeit = performance.now();
  /* Runde, die gerade läuft (auch nach einem Neustart der Bühne mitten in der Fahrt) */
  if (n.streckeId && (!aktRt || aktRt.id !== n.streckeId || aktRt.rev !== n.rev)) {
    const i = runden.findIndex(r => r.st.id === n.streckeId), r = i >= 0 ? runden[i] : testR && testR.st.id === n.streckeId ? testR : null;
    if (r) {
      const neu = i !== pick || !aktRt || rev !== n.rev; rev = n.rev;
      if (i >= 0 && neu) { pick = i; baueKarten(); fuelleLobby(); }
      setzeWelt(r);
      aktRt = rtVon(r); const a = anstiege(aktRt).sort((x, y) => y.gain - x.gain)[0]; haupt = a ? { s: a.s, top: a.top } : null; $('rName').textContent = aktRt.name;
    }
  }
  if (!n.streckeId) aktRt = null;
  setzeAkt(n.phase === 'done' && !n.ergebnis ? 'lobby' : n.phase);
  if (n.phase === 'done' && n.ergebnis && n.ergebnis.id && n.ergebnis.id !== resId) { resId = nachFahrt = n.ergebnis.id; ergebnis(n.ergebnis); W.befehl({ was: 'lobby' }); }
  if (n.phase === 'count') { const c = Math.max(1, Math.ceil(n.count)); if (c !== cntVor) { cntVor = c; const e = $('cnt'); e.textContent = String(c); e.classList.remove('t'); void e.offsetWidth; e.classList.add('t'); } } else cntVor = 0;
  document.body.classList.toggle('paused', n.phase === 'ride' && n.pause);
  $('pauseT').textContent = n.auto ? 'Lostreten oder Leertaste' : 'Leertaste';
  geraete(n);
});
function geraete(n: Zustand) {
  const g = n.geraete, namen: [keyof typeof g, string, string][] = [['rolle', 'dRolle', 'Rolle'], ['puls', 'dPuls', 'Puls'], ['kadenz', 'dKadenz', 'Kadenz']];
  for (const [k, id] of namen) $(id).className = g[k] === 'an' ? 'an' : g[k] === 'sucht' ? 'sucht' : '';
  const an = namen.filter(x => g[x[0]] === 'an').map(x => x[2]);
  $('devT').textContent = g.rolle !== 'an' ? (gemerkt.rolle || g.rolle === 'sucht' ? 'Rolle wecken' : 'Rolle verbinden') : an.join(', ') + ' bereit';
  if (document.body.dataset.blatt === 'geraete') zeigeGeraete();
}
/* Nach der Fahrt kein eigenes Bild: oben rechts, was sie gebracht hat und ob sie zu Strava geht */
function ergebnis(e: Ergebnis) {
  if (e.ftpTest !== undefined) {   // FTP-Test: die neue FTP, daneben die beste Minute
    const f = e.ftpTest; toast('FTP-Test', f ? `${fmt(f.ftp)} W · beste Minute ${fmt(f.best)} W` : 'Zu kurz für ein Ergebnis', 9000, 'ergebnis', !!f && f.ftp > f.vorher);
  } else {
    const a = e.abstand, gleich = a != null && Math.abs(a) < 1, sek = (n: number) => fmt(Math.abs(n)) + (Math.abs(Math.round(n)) === 1 ? ' Sekunde' : ' Sekunden');
    const kopf = !e.ganz ? 'Runde beendet' : a == null ? 'Erste Zeit' : gleich ? 'Gleichauf' : a < 0 ? 'Neue Bestzeit' : 'Knapp dahinter';
    const text = !e.ganz ? `${fmt(e.km, 1)} km in ${zeit(e.zeit)}` : a == null || !e.rivale ? `${zeit(e.zeit)} · ab jetzt dein Rivale` : `${zeit(e.zeit)} · ` + (gleich ? 'Kopf an Kopf mit dir vom ' + tag(e.rivale.start) : sek(a) + (a < 0 ? ' vor dir vom ' : ' hinter dir vom ') + tag(e.rivale.start));
    toast(kopf, text, 9000, 'ergebnis', !!e.ganz && a != null && a < 0);
    if (e.bestzeiten) toast('Segmente', e.bestzeiten === 1 ? '1 Bestzeit' : e.bestzeiten + ' Bestzeiten', 9000, 'segmente', true);
  }
  saisonZeile(); stravaMarke(e.strava);
}
/* Was die Fahrt für die Saison gebracht hat (sobald sie gespeichert ist) */
async function saisonZeile() {
  const f = await W.fahrten(), heute = heuteTag(), m = meilensteine(f, 1)[0], letzte = f[f.length - 1];
  if (saison) { const p = tagesplan(saison, f, heute, ftp, true), da = p.ist >= p.soll; toast(`Woche ${p.woche.nr}`, da ? 'Wochenziel geschafft' : `Wochenziel zu ${Math.round(p.ist / Math.max(p.soll, 1) * 100)} %`, 9000, 'saison', da); }
  else { const n = serie(f, heute); if (n >= 2) toast('Serie', `${n} Wochen in Folge`, 9000, 'saison', true); }
  if (m && letzte && m.start === letzte.start) toast('Meilenstein', m.text, 9000, 'meilenstein', true);
}

/* Grundleistung einer Runde: der Tag der Saison, sonst nach ihrer Fahrzeit (kurze Runden zügiger) */
function leistungFuer(rt: Bahn) { return plan ? plan.watt : grundFuer(ftp, fahrzeit(rt, 0, rt.dist, grundleistung(ftp), gewicht) / 60); }

/* ---------- Anzeige während der Fahrt ---------- */
function anzeige() {
  if (!z || !aktRt) return;
  const rt = aktRt, w = z.w, ok = 'var(--gut)', a = 'var(--achtung)', bad = 'var(--rot)';
  /* Watt: grün im Ziel, bernstein darunter, rot darüber */
  const lg = w == null ? 'ok' : lage(w, z.ziel), wc = w == null ? 'var(--fg2)' : lg === 'ok' ? ok : lg === 'drunter' ? a : bad, skala = Math.max(400, z.ftp * 2);
  $('watt').textContent = w == null ? '–' : String(Math.round(w)); $('arc').setAttribute('stroke-dasharray', (clamp((w || 0) / skala, 0, 1) * 688) + ' 917');
  $('watt').style.color = wc; $('arc').style.stroke = wc; $('zone').style.color = wc;
  $('tick').style.transformOrigin = '165px 165px'; $('tick').style.transform = `rotate(${135 + clamp(z.ziel / skala, 0, 1) * 270}deg)`;
  /* Die Farbe sagt, ob es passt; das Wort nennt nur den Bereich, groß genug für zwei Meter */
  $('zone').textContent = w == null ? 'Rolle wecken' : zone(w, z.ftp);
  $('coachT').textContent = z.test ? `FTP-Test · Stufe ${z.test.stufe}` : z.warm > 0 ? `Einrollen · ${zeit(z.warm)}` : (z.coach ? 'Coach' : 'Ziel') + (z.halten ? ' · hält' : '');
  /* Schnitt der Fahrt unter den Werten */
  const m = z.mittel, schn = (id: string, v: number | null, st = 0) => { $(id).textContent = v == null ? '\u00a0' : 'Ø ' + fmt(v, st); };
  $('wattM').textContent = m.w == null ? 'Watt' : `Ø ${fmt(m.w)} Watt`; schn('kmhM', m.kmh, 1); schn('hrM', m.hr); schn('rpmM', m.cad);
  $('coachW').textContent = String(z.ziel);
  $('coach').classList.toggle('on', z.coach); $('pm').classList.toggle('auto', z.coach);
  /* Tempo: hervorgehoben, wenn schnell */
  const kmh = z.v * 3.6; $('kmh').textContent = fmt(kmh, 1); $('kmh').style.color = kmh >= 38 ? a : kmh < 16 ? 'var(--fg2)' : 'var(--fg)';
  ($('kmh').nextElementSibling as HTMLElement).textContent = kmh >= 38 ? 'km/h · schnell' : 'km/h';
  const zahl = (id: string, v: number | null) => { const e = $(id); e.textContent = v == null ? '–' : String(Math.round(v)); e.classList.toggle('leer', v == null); };
  zahl('hr', z.hr); zahl('rpm', z.cad);
  /* Steigung: bernstein bergauf, rot steil bergauf, kühl bergab */
  const gr = z.grade, gc = gr >= 6 ? bad : gr >= 2.5 ? a : gr <= -2.5 ? 'var(--kuehl)' : 'var(--fg)';
  $('grade').textContent = fmt(Math.abs(gr), 1) + ' %'; $('grade').style.color = gc; $('gWord').style.color = gr >= 2.5 || gr <= -2.5 ? gc : 'var(--fg2)';
  $('gWord').textContent = gr >= 6 ? 'steil bergauf' : gr >= 1 ? 'bergauf' : gr <= -6 ? 'steil bergab' : gr <= -1 ? 'bergab' : 'flach';
  $('left').textContent = fmt(Math.max(0, rt.dist - z.s) / 1000, 1); $('up').textContent = fmt(z.up);
  $('clock').textContent = zeit(z.t); $('rProg').textContent = `${fmt(z.s / 1000, 1)} von ${fmt(rt.dist / 1000, 1)} km`;
  /* Rivale: Abstand in Sekunden, rot = er liegt vorn */
  const duel = $('duel'); duel.classList.toggle('leer', z.gap == null);
  if (z.gap != null && z.rivaleStart) {
    $('rWhen').textContent = tag(z.rivaleStart);
    const gap = z.gap, even = Math.abs(gap) < .5, g = $('gap'); g.textContent = even ? '0:00' : (gap > 0 ? '+' : '−') + zeit(Math.abs(gap)); g.style.color = even ? 'var(--fg)' : gap > 0 ? bad : ok;
    const off = clamp(-gap * 2.2, -42, 42); $('dMe').style.left = (50 + off / 2) + '%'; $('dGhost').style.left = (50 - off / 2) + '%';
  }
  fahrtProfil($<HTMLCanvasElement>('prof'), rt, z.s / rt.dist, haupt);
}

/* ---------- Blätter: Geräte und Profil ---------- */
let gemerkt: Gemerkt = {}, sucheArt: string | null = null;
let gBild = '';
const ARTEN: ['rolle' | 'puls' | 'kadenz', string][] = [['rolle', 'Rolle'], ['puls', 'Puls'], ['kadenz', 'Kadenz']];
function zeigeGeraete() {
  const box = $('gRows'), g = z ? z.geraete : { rolle: 'aus', puls: 'aus', kadenz: 'aus' };
  /* Neu gebaut wird nur, wenn sich etwas geändert hat: Der Zustand kommt zehnmal pro Sekunde, und ein Knopf, der
     zwischen Drücken und Loslassen ersetzt wird, nimmt den Klick nicht an. */
  const bild = JSON.stringify([g, gemerkt, sucheArt]);
  if (bild === gBild && box.children.length) return;
  gBild = bild; box.innerHTML = '';
  for (const [art, name] of ARTEN) {
    const m = gemerkt[art], st = g[art], row = document.createElement('div'); row.className = 'gz';
    row.innerHTML = '<i></i><div><b></b><small></small></div><button type="button"></button>';
    row.children[0].className = st === 'an' ? 'an' : st === 'sucht' || sucheArt === art ? 'sucht' : '';
    row.querySelector('b')!.textContent = name;
    row.querySelector('small')!.textContent = st === 'an' ? (m && m.name) || 'verbunden' : sucheArt === art ? 'sucht' : m ? (m.name || 'gemerkt') + ' · aus' : '';
    const b = row.querySelector('button')!; b.textContent = m ? 'Vergessen' : sucheArt === art ? 'Abbrechen' : 'Verbinden'; b.dataset.art = art;
    b.hidden = !m && st === 'an';   // simulierte Geräte: nichts zu vergessen
    b.onclick = async () => {
      if (m) { gemerkt = await W.geraetVergessen(art); }
      else if (sucheArt === art) { sucheArt = null; W.geraetAbbruch(); $('gWahl').hidden = true; }
      else { sucheArt = art; $('gWahlT').textContent = name + ' wählen'; $('gListe').innerHTML = ''; $('gWahl').hidden = false; W.geraetSuche(art); }
      zeigeGeraete();
    };
    box.appendChild(row);
  }
}
W.aufGeraete(async g => {
  if (g.art !== sucheArt) return;
  if (!g.liste) { sucheArt = null; $('gWahl').hidden = true; zeigeGeraete(); return; }
  const box = $('gListe'); box.innerHTML = '';
  for (const d of g.liste) { const b = document.createElement('button'); b.type = 'button'; b.textContent = d.name; b.onclick = async () => { W.geraetWahl(d.id); sucheArt = null; $('gWahl').hidden = true; gemerkt = { ...gemerkt, [g.art]: d }; zeigeGeraete(); }; box.appendChild(b); }
});
function zeigeKonto(k: KontoStand) {
  $('kForm').hidden = k.an; $('kAn').hidden = !k.an;
  $('hmKonto').classList.toggle('on', k.an);
  if (k.an) { $('kWer').textContent = k.email || ''; $('kSt').textContent = k.busy ? 'gleicht ab' : k.err ? 'Abgleich wartet' : k.wartet ? `${k.wartet} wartet` : k.last ? 'abgeglichen ' + new Date(k.last).toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit' }) : ''; }
}
W.aufKonto(zeigeKonto);
function zeigeStrava(s: StravaStand) {
  const an = !!s.connected; $('svWer').textContent = an ? (s.athlete && s.athlete.name) || 'verbunden' : '';
  const b = $<HTMLButtonElement>('svB'); b.textContent = an ? 'Trennen' : 'Verbinden'; b.classList.toggle('leer', an); b.disabled = false; b.dataset.an = an ? '1' : '';
  $('svMsg').textContent = s.ok === false ? s.error || '' : '';
  $('hmStrava').classList.toggle('on', an);
}
$('svB').onclick = async () => {
  const b = $<HTMLButtonElement>('svB');
  if (b.dataset.an) { zeigeStrava(await W.stravaTrennen()); return; }
  b.disabled = true; b.textContent = 'Im Browser bestätigen'; $('svMsg').textContent = '';
  const r = await W.stravaVerbinden(); zeigeStrava(r.ok ? r : { ...(await W.strava()), ok: false, error: r.error });
};
/* Ob die Fahrt zu Strava geht: bleibt stehen, solange sie wartet (dann lässt sie sich abbrechen) und hochlädt */
let resId: string | null = null, nachFahrt = '', svT: HTMLElement | null = null;
function stravaMarke(state: string | null | undefined) {
  if (!state) return;
  if (!svT || !svT.isConnected) {
    svT = toast('Strava', '', 0, 'strava'); const b = document.createElement('button'); b.type = 'button'; b.textContent = 'Abbrechen'; svT.appendChild(b);
    const id = resId; b.onclick = () => { if (id) W.stravaAbbrechen(id); };
  }
  const t = svT; t.querySelector('b')!.textContent = state === 'wartet' ? 'wird gleich hochgeladen' : state === 'laeuft' ? 'wird hochgeladen' : state === 'ok' ? 'hochgeladen' : state === 'aus' ? 'nicht hochgeladen' : 'später';
  t.querySelector('button')!.hidden = state !== 'wartet'; t.classList.toggle('gut', state === 'ok');
  if (state !== 'wartet' && state !== 'laeuft') { svT = null; ausblenden(t, 6000); }
}
W.aufStrava(x => { if (x.id === resId) stravaMarke(x.state); });
async function blatt(was: 'geraete' | 'profil' | null) {
  if (akt !== 'lobby') was = null;
  if (sucheArt && was !== 'geraete') { sucheArt = null; W.geraetAbbruch(); $('gWahl').hidden = true; }
  if (!was) { delete document.body.dataset.blatt; return; }
  if (was === 'geraete') { gemerkt = await W.geraete(); zeigeGeraete(); }
  else {
    const w = await W.werte() || {} as any;
    $<HTMLInputElement>('pFtp').value = String(w.ftp ?? ftp); $<HTMLInputElement>('pKg').value = String(w.weight ?? 75); $<HTMLInputElement>('pDiff').value = String(Math.round((w.diff ?? .5) * 100));
    zeigeKonto(await W.konto()); zeigeStrava(await W.strava());
  }
  document.body.dataset.blatt = was;
}
$('devB').onclick = () => blatt(document.body.dataset.blatt === 'geraete' ? null : 'geraete');
$('pTest').onclick = () => { blatt(null); W.befehl({ was: 'test' }); };
$('lvlB').onclick = () => blatt(document.body.dataset.blatt === 'profil' ? null : 'profil');
$('fdZu').onclick = () => oeffneFahrt('');
$('hmProfil').onclick = $('hmKonto').onclick = $('hmStrava').onclick = () => blatt('profil');
$('blatt').addEventListener('pointerdown', e => { if (e.target === $('blatt')) blatt(null); });
for (const [id, feld, mal] of [['pFtp', 'ftp', 1], ['pKg', 'weight', 1], ['pDiff', 'diff', .01]] as [string, string, number][])
  $<HTMLInputElement>(id).addEventListener('change', async e => { const v = +(e.target as HTMLInputElement).value; if (isFinite(v)) { await W.werteSetzen({ [feld]: v * mal } as any); neuLaden(); } });
$('kForm').addEventListener('submit', async e => {
  e.preventDefault(); const b = $<HTMLButtonElement>('kIn'); b.disabled = true; $('kMsg').textContent = '';
  const r = await W.anmelden($<HTMLInputElement>('kMail').value, $<HTMLInputElement>('kPw').value); b.disabled = false;
  if (r.ok) { $<HTMLInputElement>('kPw').value = ''; zeigeKonto(r); } else $('kMsg').textContent = r.error || 'Anmeldung hat nicht geklappt';
});
$('kNeu').onclick = async () => {
  const b = $<HTMLButtonElement>('kNeu'); b.disabled = true; $('kMsg').textContent = '';
  const r = await W.anlegen($<HTMLInputElement>('kMail').value, $<HTMLInputElement>('kPw').value); b.disabled = false;
  if (!r.ok) $('kMsg').textContent = r.error || 'Konto anlegen hat nicht geklappt';
  else if (r.mail) $('kMsg').textContent = 'Link in der Mail öffnen, dann anmelden';
  else { $<HTMLInputElement>('kPw').value = ''; zeigeKonto(r); }
};
$('kAus').onclick = async () => zeigeKonto(await W.abmelden());
/* Daten haben sich geändert (Konto hat Fahrten gebracht, Werte geändert): Lobby neu aufbauen, gewählte Runde bleibt */
let ladeT: ReturnType<typeof setTimeout> | null = null;
function neuLaden() {
  if (ladeT) clearTimeout(ladeT);
  ladeT = setTimeout(async () => {
    if (akt !== 'lobby') return;
    /* Die gewählte Runde bleibt, außer der Tag gibt jetzt eine andere vor (neue Saison, neuer Plan) */
    const vor = runden[pick] ? runden[pick].st.id : null, hVor = heuteId, n = runden.length, heute = await ladeRunden(), i = runden.findIndex(r => r.st.id === vor);
    pick = i >= 0 && heuteId === hVor ? i : heute; baueKarten(); fuelleLobby();
    if (!n || !runden[pick] || runden[pick].st.id !== vor) { rev = false; fuelleLobby(); zeige(pick); } else wahl(runden[pick]);
    if (sicht === 'rivalen') zeigeRivalen(); if (sicht === 'fahrten') { zeigeFahrten(); strassen.neu(alleFahrten); }
    if (fhAuf) { if (!alleFahrten.some(f => f.id === fhAuf)) oeffneFahrt(''); else zeigeDetail(); }
  }, 300);
}
W.aufDaten(neuLaden);
W.aufSpuren(() => { if (sicht === 'fahrten') strassen.neu(alleFahrten); });   // genauere Wege aus Strava sind da

/* ---------- Bereiche: Rivalen und Fahrten ---------- */
type Sicht = 'start' | 'lobby' | 'rivalen' | 'fahrten';
let sicht: Sicht = 'start';
function setzeSicht(x: Sicht) {
  if (x !== 'fahrten') strassen.zu();
  if (x !== 'fahrten' && fhAuf) oeffneFahrt('');
  if (popWas && x !== 'start') pop(null);
  sicht = x; document.body.dataset.sicht = x; blatt(null);
  document.querySelectorAll<HTMLElement>('nav button').forEach(b => b.classList.toggle('on', b.dataset.s === x));
  if (x === 'rivalen') zeigeRivalen(); if (x === 'fahrten') { zeigeFahrten(); strassen.neu(alleFahrten); }
}
document.querySelectorAll<HTMLElement>('nav button').forEach(b => { b.onclick = () => { if (akt === 'lobby') setzeSicht(b.dataset.s as Sicht); }; });
const datum = (iso: string) => new Date(iso).toLocaleDateString('de-DE', { day: 'numeric', month: 'short', year: '2-digit' });
/* Rivalen: die Segmente der gewählten Runde (ganze Runde und Anstiege) mit Bestzeit; ein Klick zeigt die Versuche */
let rvFuer = '', rvAuf = '', zeichneRivalen = () => { /* bis eine Runde offen ist */ };
async function zeigeRivalen() {
  const r = runden[pick]; if (!r) return;
  $('rvName').textContent = r.st.name + (rev && !r.st.test ? ' (umgekehrt)' : ''); ($('rvWeg') as HTMLButtonElement).textContent = 'Runde entfernen'; $('rvWeg').dataset.sicher = '';
  const fuer = r.st.id; rvFuer = fuer;
  const laeufe = await W.laeufe(r.st.id, rev && !r.st.test); if (rvFuer !== fuer || sicht !== 'rivalen') return;
  const box = $('rvListe'), S = segmente(rtVon(r)), kopf = $('rvGanz'); box.innerHTML = kopf.innerHTML = '';
  /* der Held: ihr Profil mit der Bestzeit; ein aufgeklappter Anstieg leuchtet darin */
  $('rvL').textContent = `${fmt(r.rt.dist / 1000, 1)} km · ${fmt(r.st.gain)} Hm`; held($('rvH'), stimmungVon(r), saatVon(r.st.id));
  zeichneRivalen = () => { const a = S.find(x => x.id === rvAuf && x.art === 'anstieg'); profil($<HTMLCanvasElement>('rvProf'), rtVon(r), { held: true, teil: a ? [a.von, a.von + a.len] : null }); const L = r.rt.dist; landkarte($<HTMLCanvasElement>('rvKarte'), wegVon(rtVon(r)), a ? { von: a.von / L, bis: Math.min(1, (a.von + a.len) / L) } : {}); }; zeichneRivalen();
  for (const seg of S) {
    const v = versuche(seg, laeufe), b = document.createElement('button'); b.className = 'rv' + (seg.art === 'runde' ? ' gr' : '') + (rvAuf === seg.id ? ' auf' : ''); b.type = 'button';
    b.innerHTML = '<b></b><span class="z"></span><span class="d"></span><span class="n"></span>';
    const titel = b.children[0] as HTMLElement; titel.textContent = seg.art === 'runde' ? 'Ganze Runde' : `Anstieg km ${fmt(seg.von / 1000, 1)}`;
    if (seg.art === 'anstieg') { const k = document.createElement('small'); k.textContent = `${fmt(seg.len / 1000, 1)} km · ${fmt(seg.g, 1)} %`; titel.appendChild(k); }
    b.children[1].textContent = v.length ? zeit(v[0].zeit) : '–'; b.children[2].textContent = v.length ? datum(v[0].start) : ''; b.children[3].textContent = v.length ? v.length + '×' : '';
    b.onclick = () => { rvAuf = rvAuf === seg.id ? '' : seg.id; zeigeRivalen(); };
    (seg.art === 'runde' ? kopf : box).appendChild(b);
    if (rvAuf === seg.id && v.length) {
      const l = document.createElement('div'); l.className = 'vs';
      for (const x of v.slice(0, 8)) { const z = document.createElement('div'); z.innerHTML = '<span></span><span></span><span></span><span></span>'; z.children[0].textContent = datum(x.start); z.children[1].textContent = zeit(x.zeit); z.children[2].textContent = x === v[0] ? 'Bestzeit' : '+' + zeit(x.zeit - v[0].zeit); l.appendChild(z); }
      box.appendChild(l);
    }
  }
}
/* Runde entfernen: erster Klick fragt, zweiter entfernt (nur hier auf dem Gerät) */
$('rvWeg').onclick = async () => {
  const b = $('rvWeg'), r = runden[pick]; if (!r) return;
  if (!b.dataset.sicher) { b.dataset.sicher = '1'; b.textContent = 'Wirklich entfernen'; setTimeout(() => { if (b.dataset.sicher) { b.dataset.sicher = ''; b.textContent = 'Runde entfernen'; } }, 3000); return; }
  b.dataset.sicher = ''; await W.streckeWeg(r.st.id);
};
/* Fahrten: alle Fahrten, neueste zuerst, nach Monat. Draußen-Fahrten aus Strava lassen sich als Strecke anlegen,
   jede Fahrt lässt sich löschen (erster Klick fragt, zweiter löscht). */
let loFrage = '', loT = 0;
/* Fahrt ansehen: ein Klick auf die Zeile zeigt rechts ihre Karte und ihre Zahlen. Die Welt dahinter bleibt stehen. */
let fhAuf = '', fhDet: FahrtDetail | null = null;
async function oeffneFahrt(id: string) {
  fhAuf = id;
  if (!id) { fhDet = null; delete document.body.dataset.fahrt; $('fhDetail').hidden = true; if (sicht === 'fahrten') zeigeFahrten(); return; }
  const d = await W.fahrtDetail(id); if (fhAuf !== id) return; if (!d) { oeffneFahrt(''); return; }
  fhDet = d; document.body.dataset.fahrt = '1'; zeigeFahrten(); zeigeDetail();
}
function zeigeDetail() {
  const d = fhDet, f = alleFahrten.find(x => x.id === fhAuf); $('fhDetail').hidden = !d || !f; if (!d || !f) return;
  $('fdL').textContent = new Date(d.start).toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }) + (f.draussen ? ' · draußen' : f.rolle ? ' · Rolle' : '');
  $('fdL').textContent += ` · ${wort(f)}`; $('fdName').textContent = d.name; held($('fdHeld'), stimmungFahrt(f), saatVon(f.id));
  const n = (x: number | null, st = 0) => x ? fmt(x, st) : null;
  type Z = [string, string, string | null];
  const fuelle = (id: string, zz: Z[]) => { const box = $(id); box.innerHTML = ''; for (const [k, l, v] of zz) if (v) { const e = document.createElement('span'), bb = document.createElement('b'); bb.textContent = v; bb.dataset.k = k; e.append(bb, l); box.appendChild(e); } return box.children.length; };
  fuelle('fdH', [['zeit', 'Fahrzeit', zeit(d.dauer)], ['km', 'km', n(d.km, 1)], ['watt', d.geschaetzt ? 'Watt geschätzt' : 'Watt im Schnitt', n(d.avgW)], ['punkte', 'Punkte', n(d.tss)]]);
  fuelle('fdZ', [['np', 'Watt gewichtet', n(d.np)], ['anteil', '% der FTP', n(d.anteil)], ['kj', 'Kilojoule', n(d.kj)], ['max', 'Watt maximal', n(d.maxW)], ['kmh', 'km/h', n(d.kmh, 1)], ['hm', 'Höhenmeter', n(d.hm)]]);
  $('fdKoerperC').hidden = !fuelle('fdK', [['hr', 'Puls', n(d.hr)], ['hrMax', 'Puls maximal', n(d.hrMax)], ['cad', 'Kadenz', n(d.cad)]]);
  /* Bestwerte als Balken; die 20 Minuten grün, wenn sie an die FTP der Fahrt heranreichen */
  const B: [string, string, number | null][] = [['b5', '5 s', d.b5], ['b60', '1 min', d.b60], ['b300', '5 min', d.b300], ['b1200', '20 min', d.b1200]], hi = Math.max(1, ...B.map(x => x[2] || 0)), bb = $('fdBest'); bb.innerHTML = '';
  for (const [k, l, v] of B) if (v) {
    const e = document.createElement('div'); e.className = 'bw' + (k === 'b1200' && v >= d.ftp * .95 ? ' gut' : ''); e.innerHTML = '<span></span><i class="weg"><i></i></i><b></b>';
    e.children[0].textContent = l; (e.children[1].firstChild as HTMLElement).style.width = (v / hi * 100).toFixed(1) + '%'; e.children[2].textContent = `${fmt(v)} W`; (e.children[2] as HTMLElement).dataset.k = k; bb.appendChild(e);
  }
  $('fdBestC').hidden = !bb.children.length;
  $('fdKurveC').hidden = d.kurve.length < 2;
  /* Die Karte im Kopf und darunter das Profil: die ganze Runde halb durchsichtig, das Gefahrene kräftig. Wer auf das Profil
     zeigt, sieht die Stelle auf der Karte. */
  const x = rundeVon(f), P: Profil | null = x.rt && !x.r!.st.test ? { ele: x.rt.ele, dist: x.rt.dist } : profilAus(d.hoehe), flach = !P || Math.max(...P.ele) - Math.min(...P.ele) <= 3, km = P ? P.dist / 1000 : 0; $('fdHoeheC').hidden = flach; $('fdHeld').classList.toggle('mitkarte', !!x.w); $('fdHeld').classList.toggle('ohnekurve', d.kurve.length < 2);
  $('fdWeit').textContent = x.bis < 1 ? `${fmt(d.km, 1)} von ${fmt(km, 1)} km` : x.runden > 1.05 ? `${fmt(x.runden, 1)} Runden` : '';
  const strecke = (zeiger: number | null = null) => { landkarte($<HTMLCanvasElement>('fdKarte'), x.w, { bis: x.bis, zeiger }); if (P && !flach) streckenprofil($<HTMLCanvasElement>('fdHoehe'), P, { bis: x.bis, zeiger }); };
  const hc = $<HTMLCanvasElement>('fdHoehe'); hc.onpointermove = e => strecke(Math.min(1, Math.max(0, e.offsetX / Math.max(1, hc.clientWidth)))); hc.onpointerleave = () => strecke();
  zeichneDetail = () => {
    if (d.kurve.length >= 2) leistung($<HTMLCanvasElement>('fdKurve'), d.kurve, d.avgW || 0, d.ftp);
    strecke();
  }; zeichneDetail();
}
let zeichneDetail = () => { /* bis eine Fahrt offen ist */ };
/* Leistung über die Fahrt als Striche, dazu der Schnitt und die FTP (gestrichelt) */
function leistung(cv: HTMLCanvasElement, v: number[], schnitt: number, ftpF: number) {
  const n = Math.min(v.length, Math.max(20, Math.floor(cv.clientWidth / 6))), s = Array.from({ length: n }, (_, i) => { const a = Math.floor(i / n * v.length), b = Math.max(a + 1, Math.floor((i + 1) / n * v.length)); let x = 0; for (let k = a; k < b; k++) x += v[k]; return [{ w: x / (b - a), farbe: auf(.85) }]; });
  const nah = Math.abs(schnitt - ftpF) < ftpF * .16;   // liegen beide fast gleich hoch, steht nur der Schnitt da
  striche(cv, s, { held: true, breit: 4, marken: [...(ftpF > 0 && !nah ? [{ w: ftpF, text: `FTP ${fmt(ftpF)} W`, strich: true }] : []), ...(schnitt > 0 ? [{ w: schnitt, text: `Schnitt ${fmt(schnitt)} W` }] : [])] });
}
let fhStand: unknown[] = [];
function zeigeFahrten() {
  const box = $('fhListe'), stand = [alleFahrten, runden, wege, loFrage];
  /* nichts Neues: nur zeigen, welche Fahrt offen ist */
  if (fhStand.length && stand.every((x, i) => x === fhStand[i])) { for (const e of box.querySelectorAll<HTMLElement>('.fh')) e.classList.toggle('on', e.dataset.id === fhAuf); return; }
  fhStand = stand; box.innerHTML = ''; let mon = '';
  const liste = alleFahrten.slice().sort((a, b) => b.start.localeCompare(a.start));
  if (!liste.length) { const p = document.createElement('p'); p.className = 'leer'; p.textContent = 'Noch keine Fahrt'; box.appendChild(p); return; }
  for (const f of liste) {
    const m = new Date(f.start).toLocaleDateString('de-DE', { month: 'long', year: 'numeric' });
    if (m !== mon) { mon = m; const h = document.createElement('div'); h.className = 'mon'; h.textContent = m; box.appendChild(h); }
    const row = document.createElement('div'); row.className = 'fh' + (fhAuf === f.id ? ' on' : ''); row.dataset.id = f.id; row.onclick = e => { if (!(e.target as HTMLElement).closest('button')) oeffneFahrt(fhAuf === f.id ? '' : f.id); }; row.innerHTML = '<i class="mk"><svg viewBox="0 0 24 24" aria-hidden="true"><path/></svg></i><div><b></b><small></small></div><span></span><span></span><span></span>';
    const mk = row.children[0] as HTMLElement, st = f.routeId ? runden.find(x => x.st.id === f.routeId)?.st : undefined, sw = f.stravaId && (f.draussen || !st) ? wege[f.stravaId] : undefined; mk.dataset.t = stimmungFahrt(f); mk.querySelector('path')!.setAttribute('d', sw ? umriss('sv' + f.stravaId, sw) : umriss(st ? st.id : '', st?.line));
    row.querySelector('b')!.textContent = f.name; row.querySelector('small')!.textContent = `${wort(f)}, ${new Date(f.start).toLocaleDateString('de-DE', { day: 'numeric', month: 'short' })}${f.draussen ? ', draußen' : f.rolle ? '' : ', Strava'}`;
    row.children[2].textContent = f.km ? fmt(f.km, 1) + ' km' : ''; row.children[3].textContent = zeit(f.zeit); row.children[4].textContent = f.avgW ? fmt(f.avgW) + ' W' : '';
    if (f.draussen && f.stravaId) {
      const da = runden.some(r => r.st.id === 'sr' + f.stravaId), b = document.createElement('button'); b.type = 'button'; b.textContent = da ? 'ist Strecke' : 'Als Strecke'; b.disabled = da;
      b.onclick = async () => { b.disabled = true; b.textContent = 'holt'; const r = await W.alsStrecke(f.id); b.textContent = r.ok ? 'ist Strecke' : 'geht nicht'; };
      row.appendChild(b);
    } else row.appendChild(document.createElement('em'));
    {
      /* die Rückfrage merkt sich die Liste selbst: sie baut sich bei jeder Änderung der Daten neu auf */
      const b = document.createElement('button'), fragt = loFrage === f.id; b.type = 'button'; b.className = 'lo'; b.textContent = fragt ? 'Wirklich?' : 'Löschen'; if (fragt) b.dataset.sicher = '1';
      b.onclick = async () => {
        if (loFrage !== f.id) { loFrage = f.id; clearTimeout(loT); loT = window.setTimeout(() => { loFrage = ''; if (sicht === 'fahrten') zeigeFahrten(); }, 3000); zeigeFahrten(); return; }
        loFrage = ''; clearTimeout(loT); b.disabled = true; await W.fahrtLoeschen(f.id);
      };
      row.appendChild(b);
    }
    box.appendChild(row);
  }
}

/* ---------- Saison und Fortschritt ---------- */
const tagLang = (iso: string) => new Date(iso + 'T12:00').toLocaleDateString('de-DE', { day: 'numeric', month: 'long' });
let saEdit = false;
function tageStreifen(box: HTMLElement, P: Plantag[], heute: number) {
  const WT = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'], hi = Math.max(30, ...P.map(d => d.minuten)); box.innerHTML = '';
  P.forEach((d, i) => {
    const e = document.createElement('div'); const h = d.gefahren ? Math.max(0, ...alleFahrten.filter(f => tagNr(f.start) === d.tag).map(haerteVon)) : d.art === 'test' ? 3 : haerteStufe(ART[d.art].anteil); e.style.setProperty('--h', `var(--z${h})`); e.className = 'tg' + (d.heute ? ' heute' : '') + (d.gefahren ? ' fertig' : d.minuten ? '' : ' frei'); e.innerHTML = '<span></span><div class="tb"><i></i></div><b></b><small></small>';
    e.children[0].textContent = WT[i % 7]; (e.children[1].firstChild as HTMLElement).style.height = (d.minuten ? Math.max(12, d.minuten / hi * 100) : 4).toFixed(0) + '%';
    e.children[2].textContent = d.gefahren ? (d.km >= 1 ? `${fmt(d.km)} km` : `${d.minuten} min`) : d.minuten ? `${d.minuten} min` : '–';
    e.children[3].textContent = d.gefahren ? `${hMin(d.minuten)} h` : d.minuten ? (d.art === 'test' ? 'FTP-Test' : `${ART[d.art].name} · ${d.watt} W`) : d.tag < heute ? '' : 'frei';
    /* ein Klick führt hinein: gefahren zur (längsten) Fahrt, geplant zur Erklärung */
    const F = alleFahrten.filter(f => tagNr(f.start) === d.tag).sort((x, y) => y.zeit - x.zeit)[0];
    if (d.gefahren && F) e.onclick = () => { pop(null); setzeSicht('fahrten'); oeffneFahrt(F.id); }; else if (d.grund) e.onclick = () => zeigeTag(d.tag);
    e.classList.toggle('klick', !!e.onclick); box.appendChild(e);
  });
}
const zeigeTag = (tag: number) => { tagSel = tag; pop('tag'); };
const hMin = (min: number) => `${Math.floor(min / 60)}:${String(Math.floor(min % 60)).padStart(2, '0')}`;
function zeigeSaison() {
  const heute = heuteTag(), s = saison, p = plan;
  if (!s) saEdit = false;
  $('saNeu').hidden = !!s && !saEdit; $('saLauf').hidden = !s || saEdit; $('dash').classList.toggle('edit', !s || saEdit);
  $('saEnde').hidden = $('saAb').hidden = !s; $('saOk').textContent = s ? 'Speichern' : 'Saison starten'; $('saNeuT').textContent = s ? 'Ziel ändern' : 'Dein Ziel';
  if (s && p && !saEdit) {
    const eh = s.art === 'ftp' ? 'W' : 'km', rest = tagAus(s.bis) - heute, fo = fortschritt(s, alleFahrten, ftp);
    $('saTitel').textContent = `Saison bis ${tagLang(s.bis)}`;
    $('saZielT').textContent = `${fmt(s.ziel)} ${eh}`; $('saZielT').classList.toggle('gut', fo.anteil >= 1);
    $('saFort').textContent = `jetzt ${fmt(fo.jetzt)} ${eh} · ${rest > 1 ? `noch ${rest} Tage` : rest === 1 ? 'morgen' : rest === 0 ? 'heute' : 'vorbei'}`; $('saFortB').style.width = (fo.anteil * 100).toFixed(1) + '%';
    $('saWo').textContent = `${p.woche.nr} von ${p.wochen}${p.woche.art === 'ruhe' ? ' · ruhig' : p.woche.art === 'ziel' ? ' · Zielwoche' : ''}`;
    $('saWoche').textContent = `${p.fahrtenIst} von ${p.fahrtenSoll} Fahrten`; $('saWoche').classList.toggle('gut', p.ist >= p.soll * .95);
    $('saWocheB').style.width = (clamp(p.ist / Math.max(p.soll, 1), 0, 1) * 100).toFixed(1) + '%';
    $('saHeute').textContent = p.art === 'frei' ? (p.erledigt ? 'Geschafft' : 'Frei') : p.art === 'test' ? 'FTP-Test · 25 min' : `${ART[p.art].name} · ${p.minuten} min · ${p.watt} W`; $('saHeuteB').classList.toggle('fertig', p.erledigt);
    /* die Woche zum Abarbeiten: je Tag eine Säule */
    const P = wochenplan(s, alleFahrten, heute, ftp, true); let ist = 0, offen = 0;
    for (const d of P) if (d.gefahren) ist += d.minuten; else offen += d.minuten;
    tageStreifen($('saTage'), P, heute);
    $('saStd').textContent = `${hMin(ist)} von ${hMin(ist + offen)} h`;
  } else if (!s && !$<HTMLInputElement>('saBis').value) saisonVorgabe();
  if (!s || saEdit) saRegler();
  passeAn();
}
/* Die Tafel scrollt nie: passt sie nicht in die Höhe, rückt erst alles zusammen, dann fällt der Reihe nach weg,
   was am ehesten fehlen darf */
function passeAn() {
  const d = $('dash'), g = d.querySelector<HTMLElement>('.dg')!; d.classList.remove('knapp', 'eng1', 'eng2', 'eng3');
  for (const k of ['knapp', 'eng1', 'eng2', 'eng3']) { if (g.scrollHeight <= g.clientHeight + 1) break; d.classList.add(k); }
  zeichneStand();
}
/* Die Wochen der Saison als Striche auf dem Helden: Höhe = Pensum in Stunden. Vergangene Wochen sind so weit hell, wie sie
   geschafft wurden (grün ab vier Fünfteln), kommende blass; an der gewählten steht ihr Pensum. */
function weg(cv: HTMLCanvasElement, s: Saison, heute: number, sel = -1) {
  const Wo = wochen(s), jetzt = clamp(Math.floor((heute - Wo[0].mo) / 7), 0, Wo.length - 1), an = sel < 0 ? jetzt : sel;
  const S = Wo.map((w, i): Teil[] => { const a = i > jetzt ? 0 : clamp(wocheIst(alleFahrten, w.mo).punkte / Math.max(w.soll, 1), 0, 1); return [{ w: w.soll * a, farbe: a >= .8 ? '#9CF5C2' : auf(.9) }, { w: w.soll * (1 - a), farbe: auf(i > jetzt ? .32 : .2) }]; });
  striche(cv, S, { held: true, breit: 26, an, namen: Wo.map(w => String(w.nr)), blase: { zahl: `${hMin(stundenVon(Wo[an].soll) * 60)} h`, unter: an === jetzt ? 'diese Woche' : Wo[an].art === 'ruhe' ? 'ruhig' : Wo[an].art === 'ziel' ? 'Zielwoche' : undefined } });
}
/* Neues Ziel: Vorgabe ist eine FTP gut 8 % über der jetzigen in zwölf Wochen, bei der Tour 100 km */
let saArt: 'ftp' | 'tour' = 'ftp';
function saisonVorgabe() {
  $<HTMLInputElement>('saZiel').value = String(saArt === 'ftp' ? Math.round(ftp * 1.08 / 5) * 5 : 100);
  $('saZielL').textContent = saArt === 'ftp' ? 'FTP' : 'Strecke'; $('saEinh').textContent = saArt === 'ftp' ? 'W' : 'km';
  $<HTMLInputElement>('saBis').value = isoTag(heuteTag() + 84); $<HTMLInputElement>('saBis').min = isoTag(heuteTag() + 7);
  /* Regler: so viel, wie zuletzt gewohnt (Fahrtage und Dauer der letzten sechs Wochen) */
  const heute = heuteTag(), F = alleFahrten.filter(f => { const t = tagNr(f.start); return t > heute - 42 && t <= heute; });
  $<HTMLInputElement>('saTageR').value = String(clamp(Math.round(new Set(F.map(f => tagNr(f.start))).size / 6) || 3, 1, 7));
  $<HTMLInputElement>('saMinR').value = String(clamp(F.length ? Math.round(F.reduce((a, f) => a + f.zeit, 0) / F.length / 300) * 5 : 45, 10, 180));
  saRegler();
}
/* Schätzung zu den Reglern: wohin die FTP mit dieser Zeit etwa kommt, und was das Ziel an Zeit bräuchte */
function saRegler() {
  const t = +$<HTMLInputElement>('saTageR').value, m = +$<HTMLInputElement>('saMinR').value, bis = $<HTMLInputElement>('saBis').value, heute = heuteTag(), est = $('saEst');
  $('saTageT').textContent = `${t}×`; $('saMinT').textContent = `${m} min`;
  if (saArt !== 'ftp') { est.textContent = `${hMin(t * m)} h je Woche`; est.classList.remove('gut'); return; }
  const wo = bis ? Math.max(1, (tagAus(bis) - heute) / 7) : 12, fit = form(alleFahrten, heute).fitness, ziel = +$<HTMLInputElement>('saZiel').value || ftp;
  const e = schaetzeFtp(ftp, fit, t, m, wo), h = stundenFuer(ftp, fit, ziel, wo);
  est.textContent = `${hMin(t * m)} h je Woche: etwa ${fmt(e)} W · für ${fmt(ziel)} W ${h == null ? 'reicht die Zeit bis dahin nicht' : h === 0 ? 'reicht das' : `etwa ${hMin(h * 60)} h je Woche`}`;
  est.classList.toggle('gut', e >= ziel);
}
for (const id of ['saTageR', 'saMinR', 'saZiel', 'saBis']) $(id).addEventListener('input', saRegler);
document.querySelectorAll<HTMLElement>('#saArt button').forEach(b => { b.onclick = () => { saArt = b.dataset.art as 'ftp' | 'tour'; document.querySelectorAll('#saArt button').forEach(x => x.classList.toggle('on', x === b)); saisonVorgabe(); }; });
$('saNeu').addEventListener('submit', async e => {
  e.preventDefault(); const ziel = +$<HTMLInputElement>('saZiel').value, bis = $<HTMLInputElement>('saBis').value, heute = heuteTag();
  if (!(ziel > 0) || !bis || tagAus(bis) <= heute) return;
  /* ein neues Ziel beginnt heute; ein geändertes behält seinen Anfang */
  const tage = +$<HTMLInputElement>('saTageR').value, minuten = +$<HTMLInputElement>('saMinR').value;
  saison = await W.saisonSetzen(saison ? { ...saison, art: saArt, ziel, bis, tage, minuten } : { art: saArt, ziel, bis, von: isoTag(heute), ftp0: ftp, last0: Math.round(gewohnt(alleFahrten, heute)), tage, minuten });
  saEdit = false; neuLaden();
});
$('saAend').onclick = () => {
  const s = saison; if (!s) return;
  saEdit = true; saArt = s.art; document.querySelectorAll<HTMLElement>('#saArt button').forEach(x => x.classList.toggle('on', x.dataset.art === s.art));
  $('saZielL').textContent = s.art === 'ftp' ? 'FTP' : 'Strecke'; $('saEinh').textContent = s.art === 'ftp' ? 'W' : 'km';
  $<HTMLInputElement>('saZiel').value = String(s.ziel); $<HTMLInputElement>('saBis').value = s.bis; $<HTMLInputElement>('saBis').min = isoTag(heuteTag() + 1);
  if (s.tage && s.minuten) { $<HTMLInputElement>('saTageR').value = String(s.tage); $<HTMLInputElement>('saMinR').value = String(s.minuten); }
  else { const b = s.bis; saisonVorgabe(); $<HTMLInputElement>('saZiel').value = String(s.ziel); $<HTMLInputElement>('saBis').value = b; }
  zeigeSaison();
};
$('saAb').onclick = () => { saEdit = false; zeigeSaison(); };
/* Saison beenden: erster Klick fragt, zweiter beendet */
$('saEnde').onclick = async () => {
  const b = $('saEnde');
  if (!b.dataset.sicher) { b.dataset.sicher = '1'; b.textContent = 'Wirklich beenden'; setTimeout(() => { if (b.dataset.sicher) { b.dataset.sicher = ''; b.textContent = 'Saison beenden'; } }, 3000); return; }
  b.dataset.sicher = ''; b.textContent = 'Saison beenden'; $<HTMLInputElement>('saBis').value = ''; saEdit = false; saison = await W.saisonSetzen(null); neuLaden();
};

/* ---------- Fenster zum Reinklicken: FTP, Kilometer, Meilensteine, Runden, Wochen der Saison ---------- */
type Pop = 'ftp' | 'km' | 'meilen' | 'wochen' | 'ziel' | 'tag';
let popWas: Pop | null = null, kmArt: ZeitArt = 'jahr', kmSel = -1, woSel = -1, tagSel = 0;
function pop(was: Pop | null, art?: ZeitArt) {
  if (akt !== 'lobby') was = null;
  popWas = was; if (!was) { delete document.body.dataset.pop; return; }
  if (art) { kmArt = art; kmSel = -1; }
  blatt(null); document.body.dataset.pop = was; fuellePop();
}
function fuellePop() {
  const was = popWas; if (!was) return;
  const heute = heuteTag(), H = $('ppH'), cv = $<HTMLCanvasElement>('ppBild'), li = $('ppListe');
  H.innerHTML = ''; li.innerHTML = ''; li.className = 'kachel rolle'; $('ppWahl').hidden = was !== 'km'; cv.hidden = was === 'meilen'; cv.onclick = null; held($('ppHeld'), ({ ftp: 'glut', km: 'tanne', meilen: 'ocker', wochen: 'tanne', ziel: 'tanne', tag: 'tanne' } as Record<Pop, Stimmung>)[was], saatVon(was)); cv.classList.toggle('klick', was === 'km' || was === 'wochen'); $('ppTage').hidden = was !== 'wochen';
  const oeffne = (id: string) => () => { pop(null); setzeSicht('fahrten'); oeffneFahrt(id); };
  const kopf = (l: string, t: string) => { $('ppL').textContent = l; $('ppT').textContent = t; };
  const gross = (zz: [string, string][]) => { for (const [w, l] of zz) { const e = document.createElement('span'), bb = document.createElement('b'); bb.textContent = w; e.append(bb, l); H.appendChild(e); } };
  const zeile = (t: string[], klick?: () => void, gut = false, cls = '') => {
    const e = document.createElement('div'); e.className = 'pr' + (klick ? ' klick' : '') + cls; if (klick) e.onclick = klick;
    t.forEach((x, i) => { const c = document.createElement(i === 1 ? 'b' : 'span'); c.textContent = x; if (gut && i === t.length - 1) c.className = 'gut'; e.appendChild(c); }); li.appendChild(e);
  };
  if (was === 'ftp') {
    const V = ftpVerlauf(alleFahrten, ftp); let b20 = 0; for (const x of alleFahrten) if (x.b20 && tagNr(x.start) > heute - 42 && x.b20 > b20) b20 = x.b20;
    kopf('FTP', `${fmt(ftp)} W`);
    gross([[fmt(ftp / koerper, 1), 'W/kg'], [b20 ? `${fmt(b20)} W` : '–', 'beste 20 Minuten in sechs Wochen'], [`${V[V.length - 1].ftp - V[0].ftp >= 0 ? '+' : ''}${fmt(V[V.length - 1].ftp - V[0].ftp)} W`, `seit ${datum(V[0].start)}`]]);
    treppe(cv, V);
    for (let i = V.length - 1; i >= 0; i--) { const d = i ? V[i].ftp - V[i - 1].ftp : 0; zeile([datum(V[i].start), `${fmt(V[i].ftp)} W`, i ? `${d > 0 ? '+' : ''}${fmt(d)} W` : 'Anfang'], undefined, d > 0); }
  } else if (was === 'km') {
    const jahre = alleFahrten.length ? clamp(new Date().getFullYear() - new Date(alleFahrten[0].start).getFullYear() + 1, 1, 8) : 1;
    const Z = zeitraeume(alleFahrten, kmArt, heute, kmArt === 'jahr' ? jahre : 12); if (kmSel < 0 || kmSel >= Z.length) kmSel = Z.length - 1;
    const z = Z[kmSel];
    document.querySelectorAll<HTMLElement>('#ppWahl button').forEach(x => x.classList.toggle('on', x.dataset.art === kmArt));
    kopf(kmArt === 'woche' ? 'Woche' : kmArt === 'monat' ? 'Monat' : 'Jahr', z.name);
    gross([[fmt(z.km), 'km'], [hMin(z.sek / 60), 'Stunden'], [String(z.n), z.n === 1 ? 'Fahrt' : 'Fahrten'], [fmt(z.hm), 'Höhenmeter']]);
    striche(cv, Z.map(x => [{ w: x.km, farbe: auf(.88) }]), { held: true, breit: 30, an: kmSel, dimmt: true, namen: Z.map(x => x.kurz), blase: null });
    cv.onclick = e => { kmSel = strichBei(cv, e, Z.length); fuellePop(); };
    const F = alleFahrten.filter(f => { const t = tagNr(f.start); return t >= z.von && t <= z.bis; }).reverse();
    for (const f of F) zeile([datum(f.start), f.name, f.km ? `${fmt(f.km, 1)} km` : '', zeit(f.zeit), f.avgW ? `${fmt(f.avgW)} W` : ''], oeffne(f.id));
    if (!F.length) { const e = document.createElement('p'); e.className = 'leer'; e.textContent = 'Keine Fahrt'; li.appendChild(e); }
  } else if (was === 'meilen') {
    kopf('Meilensteine', 'Bestwerte');
    gross(bestwerte(alleFahrten).map(x => [bestText(x), `${x.name} · ${datum(x.start)}`] as [string, string]));
    for (const m of meilensteine(alleFahrten, 40)) { const [l, w] = m.text.includes(': ') ? m.text.split(': ') : ['Fahrten', m.text]; zeile([datum(m.start), l, w], undefined, heute - tagNr(m.start) <= 7); }
  } else if (was === 'wochen' && saison && plan) {
    /* alle Wochen der Saison zum Erkunden: ein Klick auf einen Balken oder eine Zeile zeigt die Woche Tag für Tag.
       Kommende Wochen sind eine Vorschau (als würde jede geplante Fahrt gefahren); km aus Zeit und Leistung im Flachen,
       Höhenmeter nach dem, was die Fahrten der letzten zwölf Wochen je Kilometer hatten. */
    const s = saison, Wo = wochen(s), n = Wo.length, jetzt = clamp(Math.floor((heute - Wo[0].mo) / 7), 0, n - 1); if (woSel < 0 || woSel >= n) woSel = jetzt;
    const V = planTage(s, alleFahrten, heute, ftp, Wo[0].mo, Wo[n - 1].mo + 6, true);
    let kmS = 0, hmS = 0; for (const f of alleFahrten) if (tagNr(f.start) > heute - 84 && f.km > 0) { kmS += f.km; hmS += f.hm || 0; }
    const hmJeKm = kmS > 20 ? hmS / kmS : 8, hmAm = (t: number) => alleFahrten.reduce((a, f) => a + (tagNr(f.start) === t ? f.hm || 0 : 0), 0);
    const summe = (i: number) => { const T = V.slice(i * 7, i * 7 + 7); let min = 0, km = 0, hm = 0, fahrten = 0; for (const d of T) { if (!d.minuten) continue; fahrten++; min += d.minuten; const k = d.gefahren ? d.km : tempoBei(d.watt, 0, gewicht) * d.minuten * 60 / 1000; km += k; hm += d.gefahren ? hmAm(d.tag) : k * hmJeKm; } return { T, min, km, hm, fahrten }; };
    const anteil = (w: typeof Wo[0]) => w.mo <= heute ? Math.round(clamp(wocheIst(alleFahrten, w.mo).punkte / Math.max(w.soll, 1), 0, 1) * 100) : null;
    const w = Wo[woSel], S = summe(woSel), a = anteil(w);
    kopf('Saison', `Woche ${w.nr} von ${n}${w.art === 'ruhe' ? ' · ruhig' : w.art === 'ziel' ? ' · Zielwoche' : ''}`);
    gross([[hMin(S.min), 'Stunden'], [String(S.fahrten), S.fahrten === 1 ? 'Fahrt' : 'Fahrten'], [fmt(S.km), 'km'], [fmt(S.hm), 'Höhenmeter'], ...(a == null ? [] : [[`${a} %`, 'geschafft'] as [string, string]])]);
    weg(cv, s, heute, woSel);
    cv.onclick = e => { woSel = strichBei(cv, e, n); fuellePop(); };
    tageStreifen($('ppTage'), S.T, heute);
    const oben = li.scrollTop;
    Wo.forEach((x, i) => { const Z = summe(i), p = anteil(x); zeile([`Woche ${x.nr}`, `ab ${datum(isoTag(x.mo) + 'T12:00')}${x.art === 'ruhe' ? ' · ruhig' : x.art === 'ziel' ? ' · Ziel' : ''}`, `${Z.fahrten} ${Z.fahrten === 1 ? 'Fahrt' : 'Fahrten'}`, `${hMin(Z.min)} h`, `${fmt(Z.km)} km`, `${fmt(Z.hm)} Hm`, p == null ? '' : `${p} %`], () => { woSel = i; fuellePop(); }, p != null && p >= 80, ' w7' + (i === woSel ? ' on' : '')); });
    li.scrollTop = oben; li.querySelector('.pr.on')?.scrollIntoView({ block: 'nearest' });
  } else if (was === 'tag' && saison) {
    /* ein geplanter Tag zum Anschauen: wie die Fahrt verläuft, wofür sie gut ist, warum sie an diesem Tag liegt */
    const s = saison, t = planTage(s, alleFahrten, heute, ftp, heute, Math.max(heute, tagSel), true).pop()!, A = ART[t.art], e = einheit(t, ftp);
    if (t.tag !== tagSel || t.gefahren || !t.grund) { pop(null); return; }
    held($('ppHeld'), (['nacht', 'tanne', 'ocker', 'glut'] as Stimmung[])[t.art === 'frei' ? 1 : t.art === 'test' ? 3 : haerteStufe(A.anteil)], saatVon(was));
    kopf(`${t.heute ? 'Heute' : 'Vorschau'} · ${new Date(isoTag(t.tag) + 'T12:00').toLocaleDateString('de-DE', { weekday: 'long', day: 'numeric', month: 'long' })}`, t.minuten ? `${A.name} · ${t.minuten} min` : A.name);
    cv.hidden = !e;
    if (e) {
      /* der Test so weit, wie man mit der jetzigen FTP etwa kommt: die beste Minute liegt dann bei FTP / 0,75 */
      const test = t.art === 'test', n = test ? Math.max(3, Math.floor((ftp / .75 - e.von) / 20) + 1) : t.minuten;
      gross(test ? [[`${e.von} W`, 'Start'], ['+20 W', 'jede Minute'], [`${n} min`, 'mit deiner FTP etwa']] : [[`${e.watt} W`, `nach ${Math.round(e.einrollen / 60)} min Einrollen`], [`${e.oben} W`, 'höchstens am Berg'], [String(e.punkte), 'Punkte']]);
      striche(cv, Array.from({ length: n }, (_, i) => [{ w: test ? e.von + 20 * i : e.von + (e.watt - e.von) * clamp((i + .5) * 60 / Math.max(e.einrollen, 1), 0, 1), farbe: auf(.88) }]), { held: true, breit: 18, marken: [{ w: ftp, text: `FTP ${fmt(ftp)} W`, strich: true }] });
    }
    zeile(['Bringt', A.bringt]); if (A.gefuehl) zeile(['Gefühl', A.gefuehl]); zeile(['Warum', GRUND[t.grund]]);
    li.querySelectorAll('.pr').forEach(x => x.classList.add('w2'));
  } else if (was === 'ziel' && saison) {
    /* das Ziel: wo die FTP steht, ihr Weg dorthin und die Fahrten, die sie tragen (beste 20 Minuten, davon 95 %) */
    const s = saison, rest = tagAus(s.bis) - heute, fo = fortschritt(s, alleFahrten, ftp);
    if (s.art === 'ftp') {
      kopf('Ziel', `${fmt(s.ziel)} W bis ${tagLang(s.bis)}`);
      const e = s.tage && s.minuten ? schaetzeFtp(ftp, form(alleFahrten, heute).fitness, s.tage, s.minuten, Math.max(1, rest / 7)) : 0;
      gross([[`${fmt(ftp)} W`, 'jetzt'], [`${fmt(Math.max(0, s.ziel - ftp))} W`, 'fehlen'], [String(Math.max(0, rest)), rest === 1 ? 'Tag' : 'Tage'], ...(e ? [[`${fmt(e)} W`, 'mit deiner Zeit etwa'] as [string, string]] : [])]);
      treppe(cv, ftpVerlauf(alleFahrten, ftp), s.ziel);
      for (const f of alleFahrten.filter(x => x.b20).reverse().slice(0, 60)) { const w95 = Math.round(f.b20! * .95); zeile([datum(f.start), f.name, `${fmt(f.b20!)} W`, '20 min', `${fmt(w95)} W`], oeffne(f.id), w95 >= ftp); }
    } else {
      kopf('Ziel', `${fmt(s.ziel)} km bis ${tagLang(s.bis)}`);
      gross([[`${fmt(fo.jetzt)} km`, 'längste Fahrt der Saison'], [`${fmt(Math.max(0, s.ziel - fo.jetzt))} km`, 'fehlen'], [String(Math.max(0, rest)), rest === 1 ? 'Tag' : 'Tage']]);
      const F = alleFahrten.filter(f => tagNr(f.start) >= tagAus(s.von) && f.km > 0); striche(cv, F.slice(-24).map(f => [{ w: f.km, farbe: f.km >= s.ziel ? '#9CF5C2' : auf(.88) }]), { held: true, breit: 18, marken: [{ w: s.ziel, text: `Ziel ${fmt(s.ziel)} km`, strich: true }] });
      for (const f of F.slice().sort((x, y) => y.km - x.km).slice(0, 40)) zeile([datum(f.start), f.name, `${fmt(f.km, 1)} km`, zeit(f.zeit), f.avgW ? `${fmt(f.avgW)} W` : ''], oeffne(f.id), f.km >= s.ziel);
    }
    if (!li.children.length) { const e = document.createElement('p'); e.className = 'leer'; e.textContent = 'Noch keine Fahrt, die zählt'; li.appendChild(e); }
  }
}
$('ppZu').onclick = () => pop(null);
$('pop').addEventListener('pointerdown', e => { if (e.target === $('pop')) pop(null); });
document.querySelectorAll<HTMLElement>('#ppWahl button').forEach(x => { x.onclick = () => { kmArt = x.dataset.art as ZeitArt; kmSel = -1; fuellePop(); }; });
$('dkFtp').onclick = () => pop('ftp'); $('dkWoche').onclick = () => pop('km', 'woche'); $('dkJahr').onclick = () => pop('km', 'jahr');
$('dMeilen').onclick = () => pop('meilen'); $('saWoZ').onclick = () => { woSel = -1; pop('wochen'); }; $('saZielZ').onclick = () => pop('ziel'); $('saHeuteB').onclick = () => { const f = alleFahrten[alleFahrten.length - 1]; if (plan?.erledigt && f) { setzeSicht('fahrten'); oeffneFahrt(f.id); } else zeigeTag(heuteTag()); };
$('stapel').onclick = () => setzeSicht('lobby');
$('hmO').onclick = () => { const f = alleFahrten[alleFahrten.length - 1]; if (f) { setzeSicht('fahrten'); oeffneFahrt(f.id); } };
/* ein Klick auf einen Wochenbalken öffnet genau diese Woche mit ihren Fahrten */
$('dBalken').onclick = e => { const i = strichBei($<HTMLCanvasElement>('dBalken'), e, 8); pop('km', 'woche'); kmSel = 4 + i; fuellePop(); };

/* ---------- Bedienung ---------- */
$('start').onclick = $('startH').onclick = start; $('end').onclick = () => W.befehl({ was: 'ende' });
$('coach').onclick = $('wbtn').onclick = () => W.befehl({ was: 'coach' });
$('less').onclick = () => W.befehl({ was: 'stufe', d: -10 }); $('more').onclick = () => W.befehl({ was: 'stufe', d: 10 });
addEventListener('keydown', e => {
  if (e.metaKey || e.ctrlKey) return;
  if (strassen.offen) { strassen.taste(e); return; }
  if (document.body.dataset.pop) { if (e.key === 'Escape') pop(null); return; }
  if (document.body.dataset.blatt) { if (e.key === 'Escape') blatt(null); return; }   // im Blatt gehören die Tasten den Feldern
  if ((e.target as HTMLElement).closest?.('input') && e.key !== 'Escape') return;   // in einem Feld gehören die Tasten dem Feld
  if (e.key === 'ArrowUp' && akt === 'ride') { W.befehl({ was: 'stufe', d: 10 }); e.preventDefault(); }
  else if (e.key === 'ArrowDown' && akt === 'ride') { W.befehl({ was: 'stufe', d: -10 }); e.preventDefault(); }
  else if (e.key === 'Enter' && akt === 'lobby' && (sicht === 'lobby' || sicht === 'start')) start();
  else if (e.key === 'ArrowRight' && akt === 'lobby' && (sicht === 'lobby' || sicht === 'rivalen' || sicht === 'start')) waehle(pick + 1);
  else if (e.key === 'ArrowLeft' && akt === 'lobby' && (sicht === 'lobby' || sicht === 'rivalen' || sicht === 'start')) waehle(pick - 1);
  else if (e.key === 'Escape' && sicht === 'fahrten' && fhAuf) oeffneFahrt('');
  else if (e.key === 'Escape' && akt === 'lobby' && sicht !== 'lobby' && sicht !== 'start') setzeSicht('lobby');
  else if (e.key === ' ' && akt === 'ride') { W.befehl({ was: 'pause' }); e.preventDefault(); }
  else if (e.key === 'c' && akt === 'ride') W.befehl({ was: 'coach' });
  else if (e.key === 'h' && akt === 'ride') W.befehl({ was: 'halten' });
  else if (e.key === 'Escape' && akt === 'count') W.befehl({ was: 'abbruch' });
});
function zeichneAlles() { zeichneLobby(); zeichneKarten(); zeichneStand(); zeichneLetzte(); if (sicht === 'rivalen') zeichneRivalen(); if (fhAuf) zeichneDetail(); if (popWas) fuellePop(); }
function groesse() { welt.groesse(); passeAn(); zeichneAlles(); if (sicht === 'fahrten') strassen.groesse(); }
addEventListener('resize', groesse); aufTon(() => { zeichneAlles(); strassen.farben(); }); waechst();
W.aufVollbild(v => document.body.classList.toggle('voll', v));
W.fenster().then(f => document.body.classList.toggle('win', f === 'win'));
/* Neue Version geladen (Windows): kommt beim Beenden */
let updateGesagt = '';
const sageUpdate = (u: { version: string } | null) => { if (u && u.version !== updateGesagt) { updateGesagt = u.version; toast('Neue Version', 'kommt beim Beenden', 8000, 'update'); } };
W.aufUpdate(sageUpdate); W.update().then(sageUpdate);
W.geraete().then(g => { gemerkt = g; });

/* ---------- Schleife ---------- */
let vor = performance.now(), hudT = 0, sZeig = 0, sVor = 0, vZeig = 0, ruck = 0, gZeig = 0, gv = 0, gvRoh = 0, gLetzt = 0, gT = 0;
function bild() {
  const now = performance.now(), dt = Math.min((now - vor) / 1000, .05), echt = (now - vor) / 1000; vor = now;
  try {
    /* deckt die Karte alles zu, ruht die Welt dahinter */
    if (z && runden.length && !(strassen.offen && akt === 'lobby')) {
      /* Die Stelle des Fahrers läuft hier jedes Bild mit seinem Tempo weiter und wird nur sanft an die Meldungen des
         Maschinenraums (zehnmal pro Sekunde) herangezogen. So fährt er gleichmäßig statt in kleinen Sprüngen. */
      const fahr = z.phase === 'ride' && !z.pause, soll = fahr ? z.s + z.v * Math.min((now - zZeit) / 1000, .5) : z.s;
      vZeig = lerp(vZeig, z.v, 1 - Math.exp(-dt * 4));
      if (!fahr || Math.abs(soll - sZeig) > 30) sZeig = soll;
      else { const vorS = sZeig; sZeig += vZeig * dt; sZeig += (soll - sZeig) * (1 - Math.exp(-dt * 1.5)); if (sZeig < vorS) sZeig = vorS; }
      ruck = Math.max(ruck * .995, fahr && dt > 0 ? Math.abs((sZeig - sVor) / dt - vZeig) : 0); sVor = sZeig;
      if (z.gs != null) { const g = z.gs; if (!fahr || Math.abs(g - gZeig) > 30) { gZeig = g; gv = 0; } else { gv = lerp(gv, clamp((g - gZeig) / .35 + gvRoh, 0, 25), 1 - Math.exp(-dt * 3)); gZeig += gv * dt; } if (g !== gLetzt) { gvRoh = clamp((g - gLetzt) / Math.max((now - gT) / 1000, .05), 0, 25); gLetzt = g; gT = now; } }
      welt.bild(echt > .25 ? dt : echt, { akt, s: sZeig, v: vZeig, cad: z.cad, grade: z.grade, gs: z.gs == null ? null : gZeig, gv: clamp(gv, 0, 25), pause: z.pause, zeit: z.t, maus });
      hudT += dt; if (akt === 'ride' && hudT > .12) { hudT = 0; anzeige(); }
    }
  } catch (err) { console.error(err); }   // ein Fehler in der Grafik darf die Schleife nicht beenden
  requestAnimationFrame(bild);
}

ladeRunden().then(i => {
  pick = i; baueKarten(); fuelleLobby(); groesse();
  if (runden.length) { zeige(pick); welt.einflug(); }
  W.bereit(); W.konto().then(zeigeKonto); W.strava().then(zeigeStrava);
  setTimeout(() => { $('flash').classList.remove('on'); setTimeout(() => $('flash').style.transitionDuration = '', 1500); }, 200);
  (window as any).__wb = { get akt() { return akt; }, get z() { return z; }, get welt() { return welt.stand; }, get runden() { return runden.map(r => r.st.id); }, get ruck() { return ruck; }, get weltVon() { return weltVon; }, get karte() { return strassen.stand; } };
  bild();
});
