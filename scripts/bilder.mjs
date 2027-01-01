/* Fährt die App mit simulierter Rolle durch und legt Bilder ab: Lobby, Countdown, Fahrt, Pause, Ergebnis.
 * Aufruf: node scripts/bilder.mjs [Zielordner] [Sekunden Fahrt]. Eigener Datenordner, echte Daten bleiben unberührt. */
import { _electron as electron } from '@playwright/test';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
const ziel = path.resolve(process.argv[2] || 'test-results/bilder'), fahrt = +(process.argv[3] || 25);
fs.mkdirSync(ziel, { recursive: true });
const data = process.env.WATTBUCH_DATA || fs.mkdtempSync(path.join(os.tmpdir(), 'wattbuch-bilder-'));
/* SAISON=1: erfundene Fahrten der letzten zehn Wochen und ein Ziel, damit Saison und Fortschritt etwas zeigen */
if (process.env.SAISON) {
  const d = path.join(data, 'daten'), tag = n => new Date(Date.now() - n * 864e5), iso = x => x.toISOString().slice(0, 10);
  fs.mkdirSync(path.join(d, 'fahrten'), { recursive: true });
  let k = 0;
  for (let w = 10; w >= 0; w--) for (const [wt, min, watt] of [[1, 45, 150 + (10 - w) * 2], [3, 40, 172 + (10 - w) * 3], [5, 80 + (10 - w) * 4, 148]]) {
    const n = w * 7 + (6 - wt) - 3; if (n < 1) continue;
    const sek = min * 60, p = Array.from({ length: sek }, (_, i) => Math.round(watt + 18 * Math.sin(i / 37 + k))), dist = Array.from({ length: sek }, (_, i) => Math.round((i + 1) * 7.6 * 10) / 10), start = tag(n); start.setHours(18, 0, 0, 0);
    fs.writeFileSync(path.join(d, 'fahrten', `rbild${k}.json`), JSON.stringify({ id: 'rbild' + k++, start: start.toISOString(), name: 'Rollentraining', p, hr: null, cad: null, spd: null, dist, alt: null, route: null, gain: 0, trainer: true, ftp: 200, weight: 75, app: 'neu' }));
  }
  fs.writeFileSync(path.join(d, 'saison.json'), JSON.stringify({ art: 'ftp', ziel: 220, bis: iso(tag(-63)), von: iso(tag(21)), ftp0: 200, last0: 190 }));
}
/* KARTE=1: erfundene Draußen-Fahrten, Bilder nur von der Karte (fragt Apples Karte wirklich) */
if (process.env.KARTE) (await import('../test/kartenbeispiel.mjs')).kartenbeispiel(path.join(data, 'daten'), Date.now() - 8 * 864e5);
const app = await electron.launch({ args: ['.'], env: { ...process.env, WATTBUCH_DATA: data, WATTBUCH_SIM: '1' } });
const warte = ms => new Promise(r => setTimeout(r, ms));
let page; for (let i = 0; i < 50 && !page; i++) { page = app.windows().find(w => w.url().includes('buehne')); if (!page) await warte(200); }
page.on('console', m => { if (m.type() === 'error') console.log('Konsole:', m.text()); }); page.on('pageerror', e => console.log('Fehler:', e.message));
const bild = n => page.screenshot({ path: path.join(ziel, n + '.png') });
await page.waitForFunction(() => window.__wb && window.__wb.z && window.__wb.z.geraete.rolle === 'an', null, { timeout: 20000 });
await warte(5000); await bild('0-start');
if (process.env.SAISON) { await page.click('#saWoZ'); await warte(700); await page.locator('#ppListe .pr').nth(5).click(); await warte(500); await bild('0b-wochen'); await page.keyboard.press('Escape'); await warte(400); const tag = page.locator('#saTage .tg.klick:not(.fertig):not(.frei)'); if (await tag.count()) { await tag.first().click(); await warte(700); await bild('0d-tag'); await page.keyboard.press('Escape'); await warte(400); } await page.click('#saAend'); await warte(600); await bild('0c-regler'); await page.click('#saAb'); await warte(300); }
if (process.env.KARTE) {
  if (process.env.DUNKEL) await page.emulateMedia({ colorScheme: 'dark' });
  if (process.env.KLEIN) { await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.isVisible()).setSize(960, 600)); await warte(800); }
  const fertig = () => page.waitForFunction(() => document.getElementById('karte').dataset.foto && window.__wb.karte.fotos === 1 && window.__wb.karte.umgebung, null, { timeout: 30000 }).then(() => warte(500)).catch(() => console.log('Karte: kein Bild'));
  await page.click('nav button[data-s=fahrten]'); await page.waitForSelector('#kaK[data-foto]', { timeout: 30000 }).catch(() => console.log('Kachel: kein Bild')); await warte(600); await bild('k1-fahrten');
  await page.locator('.fh').nth(1).click(); await warte(2500); await bild('k2-fahrt-offen'); await page.keyboard.press('Escape'); await warte(600);
  await page.click('#kaK'); await fertig(); await bild('k3-karte');
  const m = page.viewportSize() || await page.evaluate(() => ({ width: innerWidth, height: innerHeight })); await page.mouse.move(m.width * .45, m.height * .5);
  for (let i = 0; i < 9; i++) { await page.mouse.wheel(0, -100); await warte(30); } await bild('k4-unterwegs'); await warte(3500); await bild('k5-nah');
  await page.mouse.down(); await page.mouse.move(m.width * .2, m.height * .35, { steps: 8 }); await bild('k6-gezogen'); await page.mouse.up(); await warte(3500); await bild('k7-danach');
  await page.click('#karte [data-art=karte]'); await warte(3500); await bild('k8-schlicht'); await page.locator('#kaJ button').last().click(); await warte(3500); await bild('k9-alle');
  console.log('Karte:', JSON.stringify(await page.evaluate(() => window.__wb.karte))); await page.keyboard.press('Escape'); await warte(600); await bild('k10-zu'); await app.close(); console.log('Bilder in', ziel); process.exit(0);
}
await page.click('nav button[data-s=lobby]'); await warte(1200); await bild('1-lobby');
/* RIVALE=1: die Runde nehmen, auf der schon ein Versuch liegt (falls sie nicht ohnehin gewählt ist) */
if (process.env.RIVALE) { const k = page.locator('#cards .card', { hasText: 'Heute' }); if (await k.count()) { await k.first().click(); await warte(3500); } await bild('1c-lobby-rivale'); }
if (process.env.SAISON) { await page.click('nav button[data-s=fahrten]'); await warte(1200); await bild('1f-fahrten'); await page.locator('.fh').first().click(); await warte(3500); await bild('1g-fahrt'); await page.keyboard.press('Escape'); await warte(900); await page.click('nav button[data-s=lobby]'); await warte(800); }
if (process.env.PROFIL) { await page.click('#lvlB'); await warte(900); await bild('1e-profil'); await page.keyboard.press('Escape'); await warte(600); }
if (process.env.RUNDE) { await page.keyboard.press('ArrowRight'); await warte(3000); await bild('1b-lobby'); }
await page.click('#start'); await warte(1400); await bild('2-countdown'); await warte(1200); await bild('2b-countdown');
await warte(4000); await bild('3-fahrt'); await warte(fahrt * 1000); await bild('3b-fahrt');
console.log('Welt:', JSON.stringify(await page.evaluate(() => window.__wb.welt)));
await page.keyboard.press('c'); await warte(1500); await bild('4-coach-aus'); await page.keyboard.press('c');
await page.keyboard.press(' '); await warte(1200); await bild('5-pause'); await page.keyboard.press(' ');
await warte(800); await page.click('#end'); await warte(3500); await bild('6-nach-der-fahrt');
await app.close(); console.log('Bilder in', ziel);
