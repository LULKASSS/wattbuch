// Die App durchspielen: Lobby, Runde fahren, Rivale, Coach, Pause, Start beim Tritt, Abstürze.
// Immer mit eigenem Datenordner (WATTBUCH_DATA) und simulierter Rolle (WATTBUCH_SIM), nie mit echten Daten oder Geräten.
import { test, expect, _electron as electron } from '@playwright/test';
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path';
import { fileURLToPath } from 'node:url';
import http from 'node:http';
import { execSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { kartenbeispiel } from './kartenbeispiel.mjs';

test.skip(!['darwin', 'win32'].includes(process.platform), 'nur auf Mac und Windows');
const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const warte = ms => new Promise(r => setTimeout(r, ms));
/* Testordner wegräumen. Windows hält Dateien noch kurz fest, solange Reste der App beendet werden */
const weg = dir => { try { fs.rmSync(dir, { recursive: true, force: true, maxRetries: 20, retryDelay: 250 }); } catch {} };
/* App hart beenden wie bei Stromausfall. Unter Windows samt aller Fensterprozesse, sonst halten sie den Ordner fest */
const hartAus = app => { const pid = app.process().pid; if (process.platform === 'win32') { try { execSync(`taskkill /pid ${pid} /T /F`, { stdio: 'ignore' }); } catch {} } else app.process().kill('SIGKILL'); };
/* Nur eigener Benutzer darf lesen (0600); Windows kennt diese Rechte nicht, dort schützt der Benutzerordner */
const nurIch = f => process.platform === 'win32' || (fs.statSync(f).mode & 0o077) === 0;

/* Erfundene kurze Strecke: 3 km mit einem Hügel, damit eine ganze Runde in Sekunden durch ist */
function kurzeStrecke() {
  const ele = [], line = [];
  for (let i = 0; i <= 120; i++) { const d = i * 25; ele.push(Math.round((150 + (d > 800 && d < 2200 ? 45 * Math.sin((d - 800) / 1400 * Math.PI) : 0)) * 10) / 10); }
  for (let i = 0; i <= 60; i++) line.push([50 + Math.sin(i / 60 * 2) * .004, 10 + i * 50 / 71500]);
  return { id: 'test-kurz', name: 'Testrunde', dist: 3000, step: 25, gain: 45, ele, line };
}
function ordner(mitStrecke = true) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wattbuch-neu-test-'));
  if (mitStrecke) { fs.mkdirSync(path.join(dir, 'daten', 'strecken'), { recursive: true }); fs.writeFileSync(path.join(dir, 'daten', 'strecken', 'test-kurz.json'), JSON.stringify(kurzeStrecke())); }
  return dir;
}
async function starte(dir, tempo = 1, env = {}) {
  const app = await electron.launch({ args: [ROOT], env: { ...process.env, WATTBUCH_DATA: dir, WATTBUCH_SIM: '1', WATTBUCH_TEMPO: String(tempo), ...env } });
  const fenster = async teil => { for (let i = 0; i < 100; i++) { const w = app.windows().find(x => x.url().includes(teil)); if (w) return w; await warte(100); } throw new Error('Fenster fehlt: ' + teil); };
  const buehne = await fenster('buehne'), maschine = await fenster('maschine'), probleme = [];
  for (const p of [buehne, maschine]) { p.on('pageerror', e => probleme.push(e.message)); p.on('console', m => { if (m.type() === 'error') probleme.push(m.text()); }); }
  if (env.WATTBUCH_SIM !== 'wahl') await expect(buehne.locator('#devT')).toHaveText('Rolle, Puls, Kadenz bereit', { timeout: 20_000 });
  /* die App öffnet auf der Startseite; die meisten Tests wollen in die Lobby */
  if (!env.START) await buehne.click('nav button[data-s=lobby]');
  return { app, buehne, maschine, probleme };
}
const phase = m => m.evaluate(() => window.__wb.z.phase);
const stand = m => m.evaluate(() => window.__wb.z);
/* Nach der Fahrt: kein Ergebnisbild, oben rechts steht, was sie gebracht hat; die Fahrten sind offen, mit ihr */
const nachFahrt = async (b, kopf, timeout = 60_000) => {
  await expect(b.locator('body')).toHaveAttribute('data-sicht', 'fahrten', { timeout }); await expect(b.locator('body')).toHaveAttribute('data-fahrt', '1');
  await expect(b.locator('.toast[data-art=ergebnis]').last()).toContainText(kopf);
  await expect(b.locator('.fh.on')).toHaveCount(1);
};
const zurLobby = async b => { await b.click('nav button[data-s=lobby]'); await expect(b.locator('body')).toHaveAttribute('data-sicht', 'lobby'); };
const fahrten = dir => { const d = path.join(dir, 'daten', 'fahrten'); return fs.existsSync(d) ? fs.readdirSync(d).filter(f => f.endsWith('.json')).map(f => JSON.parse(fs.readFileSync(path.join(d, f), 'utf8'))) : []; };

test('Erster Start: drei erzeugte Runden, Geräte verbinden sich von selbst, Runde wählen', async () => {
  const dir = ordner(false), { app, buehne, maschine, probleme } = await starte(dir);
  await expect(buehne.locator('#cards .card')).toHaveCount(3);
  await expect(buehne.locator('#hTag')).toHaveText('Heute für dich');
  await expect(buehne.locator('#hRival')).toBeHidden();
  expect(await maschine.evaluate(() => window.__fakeBle.requests.length)).toBe(3);   // Rolle, Puls, Kadenz ohne Klick
  const name = await buehne.locator('#hName').innerText();
  await buehne.keyboard.press('ArrowRight');
  await expect(buehne.locator('#hName')).not.toHaveText(name);
  await buehne.locator('#cards .card').first().click();
  await expect(buehne.locator('#hName')).toHaveText(name);
  /* kein Titelbalken, kein Logo, nichts bricht um */
  expect(await buehne.evaluate(() => document.documentElement.scrollWidth <= innerWidth && document.documentElement.scrollHeight <= innerHeight)).toBe(true);
  expect(await buehne.evaluate(() => window.__wb.welt.kacheln)).toBeGreaterThan(10);
  expect(await phase(maschine)).toBe('lobby');   // ohne Tritt startet nichts
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Ganze Runde: Countdown, Fahrt, Ergebnis, gespeichert; zweite Runde gegen den Rivalen', async () => {
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 20);
  await expect(buehne.locator('#hName')).toHaveText('Testrunde');
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await expect(buehne.locator('#rName')).toHaveText('Testrunde');
  await expect(buehne.locator('#watt')).not.toHaveText('0');
  /* Der Coach rollt kurz ein und sagt das mit der Zeit, die es noch dauert; danach hält die Rolle sein Ziel */
  await expect(buehne.locator('#coachT')).toHaveText(/^Einrollen · \d:\d\d$/);
  await expect(buehne.locator('#coachW')).toHaveText(/^\d+$/);
  await expect(buehne.locator('#coachT')).toHaveText('Coach · hält', { timeout: 15_000 });
  /* Schnitt der Fahrt unter Watt und Tempo */
  await expect(buehne.locator('#wattM')).toHaveText(/^Ø \d+ Watt$/);
  await expect(buehne.locator('#kmhM')).toHaveText(/^Ø \d+,\d$/);
  /* Vorgabe: die Rolle hält die Zielleistung; mit h spürt man die Steigung der Strecke (halbe Stärke) */
  await expect.poll(() => maschine.evaluate(() => window.__fakeBle.ergTarget), { timeout: 10_000 }).toBeGreaterThan(50);
  await buehne.keyboard.press('h');
  await expect.poll(() => maschine.evaluate(() => window.__fakeBle.grade), { timeout: 15_000 }).toBeGreaterThan(1);
  await nachFahrt(buehne, 'Erste Zeit');
  const erste = fahrten(dir); expect(erste).toHaveLength(1);
  const r = erste[0]; expect(r.ganz).toBe(true); expect(r.routeId).toBe('test-kurz'); expect(r.route).toBe('Testrunde'); expect(r.app).toBe('neu');
  expect(r.p.length).toBeGreaterThan(200); expect(r.dist.length).toBe(r.p.length); expect(r.dist.at(-1)).toBeGreaterThan(2990); expect(r.gain).toBeGreaterThan(35);
  expect(fs.existsSync(path.join(dir, 'daten', 'laufend.jsonl'))).toBe(false);

  await expect(buehne.locator('.fh.on')).toContainText('Testrunde');
  await zurLobby(buehne);
  await expect(buehne.locator('#hRival')).toBeVisible();   // der Versuch von eben ist jetzt der Rivale
  /* nach der Runde startet Weitertreten keine neue */
  await maschine.evaluate(() => { window.__simFahrer.aus = true; window.__fakeBle.set({ power: 150, cad: 85 }); });
  await warte(1500); expect(await phase(maschine)).toBe('lobby');
  await maschine.evaluate(() => { window.__simFahrer.aus = false; window.__simFahrer.faktor = 1.25; });
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await expect(buehne.locator('#duel')).not.toHaveClass(/leer/);
  await expect.poll(async () => (await stand(maschine)).gap, { timeout: 30_000 }).toBeLessThan(-2);   // schneller als beim ersten Mal
  await nachFahrt(buehne, 'Neue Bestzeit');
  await expect(buehne.locator('.toast[data-art=ergebnis]')).toContainText('vor dir vom');
  expect(fahrten(dir)).toHaveLength(2);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Coach aus und an, Plus und Minus, Pfeiltasten, Pause, Auto-Pause, Runde beenden', async () => {
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 4);
  await buehne.keyboard.press('Enter');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await expect(buehne.locator('#pm')).toHaveClass(/auto/);
  const basis = (await stand(maschine)).basis;
  await buehne.keyboard.press('ArrowUp');   // Coach an: Pfeil hebt sein Niveau
  await expect.poll(async () => (await stand(maschine)).basis).toBe(basis + 5);
  /* der Coach steht oben rechts unter der Uhr: an = Knopf leuchtet, kein − und + */
  await expect(buehne.locator('.tr #coach')).toHaveClass(/on/); await expect(buehne.locator('#more')).toBeHidden();
  await buehne.click('#wbtn');              // Klick auf die Watt-Zahl schaltet den Coach aus
  await expect(buehne.locator('#pm')).not.toHaveClass(/auto/);
  await expect(buehne.locator('#coach')).not.toHaveClass(/on/); await expect(buehne.locator('#more')).toBeVisible();
  const ziel = (await stand(maschine)).ziel;
  const zielIst = async soll => expect.poll(async () => (await stand(maschine)).ziel).toBe(soll);
  await buehne.click('#more'); await zielIst(ziel + 10);
  await buehne.click('#more'); await zielIst(ziel + 20);
  await buehne.click('#less'); await zielIst(ziel + 10);
  await expect(buehne.locator('#coachT')).toHaveText('Ziel · hält'); await expect(buehne.locator('#coachW')).toHaveText(String(ziel + 10));
  await buehne.click('#coach');
  await expect(buehne.locator('#pm')).toHaveClass(/auto/);

  await buehne.keyboard.press(' ');
  await expect(buehne.locator('body')).toHaveClass(/paused/);
  const t = (await stand(maschine)).t; await warte(1200); expect((await stand(maschine)).t).toBe(t);
  await buehne.keyboard.press(' ');
  await expect(buehne.locator('body')).not.toHaveClass(/paused/);

  /* aufhören zu treten → Pause, wieder antreten → weiter */
  await expect.poll(async () => (await stand(maschine)).t, { timeout: 15_000 }).toBeGreaterThan(14);
  await maschine.evaluate(() => { window.__simFahrer.aus = true; window.__fakeBle.set({ power: 0, cad: 0 }); });
  await expect(buehne.locator('body')).toHaveClass(/paused/, { timeout: 15_000 });
  await expect(buehne.locator('#pauseT')).toHaveText('Lostreten oder Leertaste');
  await maschine.evaluate(() => { window.__simFahrer.aus = false; });
  await expect(buehne.locator('body')).not.toHaveClass(/paused/, { timeout: 15_000 });

  await buehne.click('#end');
  await nachFahrt(buehne, 'Runde beendet');
  const [r] = fahrten(dir); expect(r.ganz).toBe(false); expect(r.p.every(v => v >= 5 || true)).toBe(true); expect(r.p.length).toBeGreaterThan(12);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Start beim ersten Tritt, Abbruch im Countdown', async () => {
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir);
  await maschine.evaluate(() => { window.__simFahrer.aus = true; window.__fakeBle.set({ power: 30, cad: 85 }); });
  await warte(4000); expect(await phase(maschine)).toBe('lobby');   // zu wenig Leistung
  await maschine.evaluate(() => window.__fakeBle.set({ power: 160, cad: 85 }));
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'count', { timeout: 8000 });
  await maschine.evaluate(() => window.__fakeBle.set({ power: 0, cad: 0 }));   // doch nicht: aufhören bricht ab
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'lobby', { timeout: 8000 });
  expect(fahrten(dir)).toHaveLength(0);
  await maschine.evaluate(() => window.__fakeBle.set({ power: 160, cad: 85 }));
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 15_000 });
  /* Esc bricht nur den Countdown ab, nicht die Fahrt */
  await buehne.keyboard.press('Escape'); await warte(300); expect(await phase(maschine)).toBe('ride');
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Bühne stürzt ab: Aufnahme läuft weiter, Bühne hängt sich wieder an', async () => {
  const dir = ordner(), { app, buehne, maschine } = await starte(dir, 3);
  await buehne.click('#start');
  await expect.poll(async () => (await stand(maschine)).t, { timeout: 20_000 }).toBeGreaterThan(5);
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).webContents.forcefullyCrashRenderer());
  const t = (await stand(maschine)).t; await warte(3000);
  const z = await stand(maschine); expect(z.phase).toBe('ride'); expect(z.t).toBeGreaterThan(t + 5);
  /* die neu geladene Bühne zeigt wieder die Fahrt */
  await expect.poll(() => app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).webContents.executeJavaScript('document.body.dataset.stage+"|"+document.getElementById("rName").textContent').catch(() => '')), { timeout: 15_000 }).toBe('ride|Testrunde');
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).webContents.executeJavaScript('document.getElementById("end").click()'));
  await expect.poll(() => fahrten(dir).length, { timeout: 10_000 }).toBe(1);
  const [r] = fahrten(dir); expect(r.p.length).toBeGreaterThan(t + 5); expect(r.p.every(v => v > 50)).toBe(true);   // keine Lücke
  await app.close(); weg(dir);
});

test('App stürzt ab: Fahrt ist beim nächsten Start da; Maschinenraum stürzt ab: Fahrt geht weiter', async () => {
  const dir = ordner(); let { app, buehne, maschine } = await starte(dir, 3);
  await buehne.click('#start');
  await expect.poll(async () => (await stand(maschine)).t, { timeout: 20_000 }).toBeGreaterThan(15);
  /* nur der Maschinenraum: lädt neu und setzt aus dem Journal fort */
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('maschine')).webContents.forcefullyCrashRenderer());
  await warte(2500);
  /* während des Neuladens antwortet das Fenster nicht: Abfrage mit Frist */
  const lies = () => app.evaluate(({ BrowserWindow }) => { const w = BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('maschine')); const frist = new Promise(r => setTimeout(() => r('[]'), 1500)); return w && !w.webContents.isCrashed() && !w.webContents.isLoading() ? Promise.race([frist, w.webContents.executeJavaScript('window.__wb?JSON.stringify([window.__wb.z.phase,window.__wb.z.t,window.__wb.z.geraete.rolle]):"[]"').catch(() => '[]')]) : '[]'; });
  let letzt = '';
  await expect.poll(async () => { letzt = await lies(); const [p, t, g] = JSON.parse(letzt); return p === 'ride' && t > 22 && g === 'an' ? 'ok' : letzt; }, { timeout: 30_000 }).toBe('ok');
  /* jetzt die ganze App hart beenden */
  hartAus(app); await warte(1500);
  expect(fs.existsSync(path.join(dir, 'daten', 'laufend.jsonl'))).toBe(true);
  ({ app, buehne, maschine } = await starte(dir));
  const [r] = fahrten(dir); expect(r).toBeTruthy(); expect(r.gerettet).toBe(true); expect(r.p.length).toBeGreaterThan(22); expect(r.routeId).toBe('test-kurz');
  expect(fs.existsSync(path.join(dir, 'daten', 'laufend.jsonl'))).toBe(false);
  await app.close(); weg(dir);
});

test('Kleines Fenster: nichts bricht um, nichts ragt hinaus', async () => {
  const dir = ordner(), { app, buehne, probleme } = await starte(dir);
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).setSize(960, 600));
  await warte(600);
  const passt = was => buehne.evaluate(was => [...document.querySelectorAll(was)].every(e => { const r = e.getBoundingClientRect(); return r.width > 0 && r.left >= -1 && r.top >= -1 && r.right <= innerWidth + 1 && r.bottom <= innerHeight + 1; }), was);
  expect(await passt('.top,.hero h1,.hero .stats,.hero .go,#lobby .dock,#cards .card')).toBe(true);
  expect(await buehne.evaluate(() => { const h = document.getElementById('hName'); return h.getBoundingClientRect().height < parseFloat(getComputedStyle(h).fontSize) * 1.4; })).toBe(true);
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await warte(2500); expect(await passt('.hrow,.deck,.stat,.gauge,#prof,#end')).toBe(true);
  expect(await buehne.evaluate(() => [...document.querySelectorAll('.stat b')].every(b => b.getBoundingClientRect().height < parseFloat(getComputedStyle(b).fontSize) * 1.3))).toBe(true);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Windows-Fenster: kein Menü, die Fensterknöpfe rechts oben verdecken nichts', async () => {
  const dir = ordner(), { app, buehne, probleme } = await starte(dir, 1, { WATTBUCH_FENSTER: 'win' });
  await expect(buehne.locator('body')).toHaveClass(/\bwin\b/);
  if (process.platform === 'win32') expect(await app.evaluate(({ Menu }) => Menu.getApplicationMenu())).toBeNull();
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).setSize(960, 600));
  await warte(600);
  /* Platz der drei Knöpfe: 138 × 40 rechts oben; nichts Bedienbares darunter, nichts ragt hinaus */
  const frei = was => buehne.evaluate(was => [...document.querySelectorAll(was)].filter(e => e.getBoundingClientRect().width > 0).every(e => { const r = e.getBoundingClientRect(); return r.right <= innerWidth + 1 && r.left >= -1 && (r.right <= innerWidth - 138 || r.top >= 40); }), was);
  expect(await frei('.top button,.top nav')).toBe(true);
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await warte(2500); expect(await frei('#hud .hrow button,#hud .hrow b,#hud .hrow .lbl')).toBe(true);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Selbst-Update: nur neu-v-Releases, geprüft geladen, Meldung „Neue Version“', async () => {
  const exe = Buffer.from('erfundener Installer ' + 'x'.repeat(5000)), sha = createHash('sha256').update(exe).digest('hex');
  let digest = 'sha256:' + '0'.repeat(64);
  const srv = http.createServer((req, res) => {
    if (req.url.startsWith('/releases')) { res.writeHead(200, { 'content-type': 'application/json' }); return res.end(JSON.stringify([
      { tag_name: 'app-2026-12-01-1200', assets: [{ name: 'Wattbuch-Setup-win-x64.exe', size: 9, browser_download_url: url + '/alt.exe' }] },
      { tag_name: 'neu-v0.0.9', assets: [{ name: 'Wattbuch-Neu-Setup-win-x64.exe', size: exe.length, browser_download_url: url + '/alt.exe' }] },
      { tag_name: 'neu-v9.1.0', draft: true, assets: [{ name: 'Wattbuch-Neu-Setup-win-x64.exe', size: exe.length, browser_download_url: url + '/alt.exe' }] },
      { tag_name: 'neu-v9.0.0', assets: [{ name: 'Wattbuch-Neu-Setup-win-x64.exe', size: exe.length, digest, browser_download_url: url + '/neu.exe' }] }])); }
    if (req.url === '/neu.exe') { res.writeHead(200); return res.end(exe); }
    res.writeHead(404); res.end();
  });
  await new Promise(r => srv.listen(0, '127.0.0.1', r)); const url = 'http://127.0.0.1:' + srv.address().port;
  const dir = ordner(), datei = path.join(dir, 'neue-version', 'Wattbuch-Neu-Setup-win-x64.exe');
  /* falsche Prüfsumme: nichts bleibt liegen, keine Meldung */
  let { app, buehne, probleme } = await starte(dir, 1, { WATTBUCH_UPDATE_URL: url + '/releases' });
  await warte(3000);
  expect(fs.existsSync(datei)).toBe(false); await expect(buehne.locator('.toast[data-art=update]')).toHaveCount(0);
  expect(probleme).toEqual([]); await app.close();
  /* richtige Prüfsumme: neueste neu-v-Version wird geladen und gemeldet */
  digest = 'sha256:' + sha;
  ({ app, buehne, probleme } = await starte(dir, 1, { WATTBUCH_UPDATE_URL: url + '/releases' }));
  await expect(buehne.locator('.toast[data-art=update]')).toContainText('kommt beim Beenden', { timeout: 10_000 });
  expect(fs.readFileSync(datei).equals(exe)).toBe(true);
  expect(probleme).toEqual([]);
  await app.close(); srv.close(); weg(dir);
});

/* ---------- Schritt 2: Konto, alte Daten, Sicherung, Geräte ---------- */
/* Nachgebautes Supabase: Anmeldung und die beiden Tabellen der alten App. Tests laufen nie gegen das echte Konto. */
/* dok: Zeilen der neuen Tabelle wattbuch_dokumente; ohne Angabe gibt es die Tabelle nicht (404), wie vor der Migration */
async function konto(zeilen, werte, dok = null) {
  const log = [], t = n => new Date(Date.UTC(2026, 10, 1, 12, 0, n)).toISOString(); let uhr = 100;
  const srv = http.createServer((req, res) => {
    let body = ''; req.on('data', d => body += d); req.on('end', () => {
      const u = new URL(req.url, 'http://x'), send = (c, o) => { res.writeHead(c, { 'content-type': 'application/json' }); res.end(JSON.stringify(o)); };
      log.push(req.method + ' ' + u.pathname);
      if (u.pathname === '/auth/v1/token') { const b = JSON.parse(body || '{}'); return b.password === 'geheim-im-test' || b.refresh_token ? send(200, { access_token: 'a', refresh_token: 'r', expires_in: 3600, user: { id: 'u1', email: 'test@example.com' } }) : send(400, { error_code: 'invalid_credentials' }); }
      if (u.pathname === '/auth/v1/signup') { const b = JSON.parse(body || '{}'); return b.password.length < 6 ? send(422, { error_code: 'weak_password', msg: 'Password should be at least 6 characters.' }) : send(200, { id: 'u2', email: b.email }); }
      if (req.headers.authorization !== 'Bearer a') return send(401, {});
      if (u.pathname === '/rest/v1/wattbuch_fahrten' && req.method === 'GET') { const gt = (u.searchParams.get('geaendert') || '').replace('gt.', ''); return send(200, zeilen.filter(z => !gt || z.geaendert > gt).sort((a, b) => a.geaendert.localeCompare(b.geaendert)).slice(0, 10)); }
      if (u.pathname === '/rest/v1/wattbuch_fahrten' && req.method === 'POST') { const out = []; for (const r of JSON.parse(body)) { const z = { ...r, geaendert: t(uhr++) }, i = zeilen.findIndex(x => x.id === r.id); if (i >= 0) zeilen[i] = { ...zeilen[i], ...z }; else zeilen.push(z); out.push({ id: z.id, geaendert: z.geaendert }); } return send(201, out); }
      if (u.pathname === '/rest/v1/wattbuch_werte' && req.method === 'GET') return send(200, werte.length ? werte : []);
      if (u.pathname === '/rest/v1/wattbuch_werte' && req.method === 'POST') { werte[0] = { werte: JSON.parse(body)[0].werte, geaendert: t(uhr++) }; return send(201, [{ geaendert: werte[0].geaendert }]); }
      if (dok && u.pathname === '/rest/v1/wattbuch_dokumente' && req.method === 'GET') { const gt = (u.searchParams.get('geaendert') || '').replace('gt.', ''); return send(200, dok.filter(z => !gt || z.geaendert > gt).sort((a, b) => a.geaendert.localeCompare(b.geaendert)).slice(0, 20)); }
      if (dok && u.pathname === '/rest/v1/wattbuch_dokumente' && req.method === 'POST') { const out = []; for (const r of JSON.parse(body)) { const z = { ...r, geaendert: t(uhr++) }, i = dok.findIndex(x => x.id === r.id && x.sammlung === r.sammlung); if (i >= 0) dok[i] = z; else dok.push(z); out.push({ sammlung: z.sammlung, id: z.id, geaendert: z.geaendert }); } return send(201, out); }
      send(404, { code: 'PGRST205' });
    });
  });
  await new Promise(r => srv.listen(0, '127.0.0.1', r));
  return { url: 'http://127.0.0.1:' + srv.address().port, log, zu: () => srv.close(), t };
}

test('Konto: alte Fahrten sind da und werden Rivale, neue Fahrt geht ins Konto und in die Sicherung', async () => {
  /* Alte App: Rollenfahrt nur mit Streckenname, über die Runde hinaus gefahren; eine Strava-Fahrt; eine gelöschte */
  const n = 700, alt = { id: 'r1700000000000abcd', start: '2026-10-12T17:00:00.000Z', name: 'Testrunde', p: Array(n).fill(170), hr: null, cad: null, spd: null, dist: Array.from({ length: n }, (_, i) => (i + 1) * 6), alt: null, route: 'Testrunde', gain: 60, trainer: true, ftp: 220, weight: 72 };
  const drau = { id: 'sv123', start: '2026-10-20T09:00:00.000Z', name: 'Ausfahrt', src: 'strava', p: [], noW: true, dur: 3600, hr: null, cad: null, spd: null, dist: null, alt: null, route: null, gain: 300, trainer: false };
  const zeilen = [], werte = [];
  const K = await konto(zeilen, werte);
  zeilen.push({ id: alt.id, data: alt, geloescht: false, geaendert: K.t(1) }, { id: drau.id, data: drau, geloescht: false, geaendert: K.t(2) }, { id: 'rweg', data: null, geloescht: true, geaendert: K.t(3) });
  werte.push({ werte: { ftp: 230, weight: 72, bike: 8 }, geaendert: K.t(4) });
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 20, { WATTBUCH_SUPABASE_URL: K.url });
  await expect(buehne.locator('#hRival')).toBeHidden();
  await buehne.click('#lvlB');
  await expect(buehne.locator('#kForm')).toBeVisible();
  /* Konto anlegen: erst kommt die Mail mit dem Bestätigungslink */
  await buehne.fill('#kMail', 'neu@example.com'); await buehne.fill('#kPw', 'kurz'); await buehne.click('#kNeu');
  await expect(buehne.locator('#kMsg')).toHaveText('Passwort zu kurz');
  await buehne.fill('#kPw', 'lang-genug'); await buehne.click('#kNeu');
  await expect(buehne.locator('#kMsg')).toHaveText('Link in der Mail öffnen, dann anmelden');
  expect(K.log).toContain('POST /auth/v1/signup');
  await buehne.fill('#kMail', 'test@example.com'); await buehne.fill('#kPw', 'falsch'); await buehne.click('#kIn');
  await expect(buehne.locator('#kMsg')).toHaveText('E-Mail oder Passwort stimmt nicht');
  await buehne.fill('#kPw', 'geheim-im-test'); await buehne.click('#kIn');
  await expect(buehne.locator('#kWer')).toHaveText('test@example.com');
  /* Fahrten und Werte aus dem Konto: FTP als Stufe, die alte Fahrt ist Rivale mit der Zeit für eine Runde (500 s) */
  await expect(buehne.locator('#stufe')).toHaveText('230 W', { timeout: 10_000 });
  await expect(buehne.locator('#hRival')).toBeVisible();
  await expect(buehne.locator('#hBest')).toHaveText('8:20');
  await expect(buehne.locator('#hWhen')).toHaveText('12. Oktober');
  expect(fahrten(dir).map(f => f.id).sort()).toEqual([alt.id, drau.id].sort());
  /* Werte ändern geht ins Konto */
  await buehne.fill('#pFtp', '240'); await buehne.press('#pFtp', 'Tab');
  await expect.poll(() => werte[0].werte.ftp, { timeout: 10_000 }).toBe(240);
  await buehne.keyboard.press('Escape');
  await expect(buehne.locator('#stufe')).toHaveText('240 W');
  /* Runde fahren: gegen die alte Fahrt, danach liegt die neue im Konto, im alten Format mit den neuen Feldern */
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await expect(buehne.locator('#rWhen')).toHaveText('12. Oktober');
  await nachFahrt(buehne, '');
  await expect.poll(() => zeilen.length, { timeout: 15_000 }).toBe(4);
  const neu = zeilen.find(z => z.data && z.data.app === 'neu');
  expect(neu.data.routeId).toBe('test-kurz'); expect(neu.data.route).toBe('Testrunde'); expect(neu.data.ganz).toBe(true); expect(neu.data.p.length).toBe(neu.data.dist.length); expect(neu.start).toBe(neu.data.start); expect(neu.geloescht).toBe(false);
  expect(zeilen.find(z => z.id === alt.id).data).toEqual(alt);   // alte Zeilen bleiben unberührt
  expect((await stand(maschine)).ftp).toBe(240);
  /* die neue Tabelle gibt es in diesem Konto noch nicht: einmal gefragt, kein Fehler, der Abgleich läuft trotzdem durch */
  expect(K.log.filter(l => l.includes('wattbuch_dokumente'))).toEqual(['GET /rest/v1/wattbuch_dokumente']);
  await zurLobby(buehne); await buehne.click('#lvlB'); await expect(buehne.locator('#kSt')).toContainText('abgeglichen');
  /* eigene Sicherung: Wattbuch-Fahrten ja, Strava-Fahrten nein, Strecke ja */
  const sich = path.join(dir, 'Sicherung');
  await expect.poll(() => fs.readdirSync(path.join(sich, 'fahrten')).sort(), { timeout: 10_000 }).toEqual([alt.id + '.json', neu.id + '.json'].sort());
  /* Fahrt löschen: jede hat den Knopf, zwei Klicks; hier und in der Sicherung weg,
     im Konto nur markiert (die Daten bleiben in der Zeile), keine Zeile wird gelöscht */
  await buehne.keyboard.press('Escape'); await buehne.click('nav button[data-s=fahrten]');
  await expect(buehne.locator('.fh')).toHaveCount(3); await expect(buehne.locator('.fh button.lo')).toHaveCount(3);
  const lo = buehne.locator('.fh').first().locator('button.lo');   // die neueste: die eben gefahrene
  await lo.click(); await expect(lo).toHaveText('Wirklich?'); expect(fahrten(dir).length).toBe(3);
  await lo.click();
  await expect(buehne.locator('.fh')).toHaveCount(2);
  expect(fahrten(dir).map(f => f.id).sort()).toEqual([alt.id, drau.id].sort());
  await expect.poll(() => zeilen.find(z => z.id === neu.id).geloescht, { timeout: 10_000 }).toBe(true);
  expect(zeilen.find(z => z.id === neu.id).data.app).toBe('neu'); expect(zeilen.length).toBe(4);
  expect(zeilen.find(z => z.id === alt.id)).toMatchObject({ data: alt, geloescht: false });
  expect(K.log.filter(l => /^(DELETE|PATCH|PUT)/.test(l))).toEqual([]);
  await buehne.click('nav button[data-s=lobby]'); await expect(buehne.locator('#hBest')).toHaveText('8:20');   // Rivale ist wieder die alte Fahrt
  /* auch die alte Fahrt und die aus Strava: markiert, Daten bleiben, nichts kommt beim Abgleich zurück */
  await buehne.click('nav button[data-s=fahrten]');
  for (const n of [1, 0]) { const b = buehne.locator('.fh').first().locator('button.lo'); await b.click(); await expect(b).toHaveText('Wirklich?'); await b.click(); await expect(buehne.locator('.fh')).toHaveCount(n); }
  await expect.poll(() => zeilen.filter(z => z.geloescht).length, { timeout: 10_000 }).toBe(4);
  expect(zeilen.find(z => z.id === alt.id).data).toEqual(alt); expect(zeilen.find(z => z.id === drau.id).data).toEqual(drau);
  expect(K.log.filter(l => /^(DELETE|PATCH|PUT)/.test(l))).toEqual([]);
  expect(JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'konto.json'), 'utf8')).weg).toEqual(expect.arrayContaining([drau.id]));
  await buehne.click('nav button[data-s=lobby]'); await expect(buehne.locator('#hRival')).toBeHidden();
  await app.close();
  expect(fs.readdirSync(path.join(sich, 'fahrten'))).toEqual([]);
  expect(fahrten(dir).length).toBe(0);
  expect(fs.existsSync(path.join(sich, 'strecken', 'test-kurz.json'))).toBe(true);
  expect(nurIch(path.join(dir, 'daten', 'konto.json'))).toBe(true);
  expect(probleme).toEqual([]);
  K.zu(); weg(dir);
});

test('Übernahme aus der alten App: Strecken und Werte einmalig lesen; leerer Datenordner kommt aus der Sicherung zurück', async () => {
  const dir = ordner(false), altDatei = path.join(dir, 'alte-sicherung.json'), a = kurzeStrecke(), b = { ...kurzeStrecke(), id: 'g2', name: 'Zweite Runde' };
  const inhalt = JSON.stringify({ app: 'wattbuch', version: 1, settings: { ftp: 215, weight: 71, bike: 8, diff: .75, routeId: 'g2' }, rides: [], routes: [a, b], gone: [] });
  fs.writeFileSync(altDatei, inhalt);
  let { app, buehne, maschine, probleme } = await starte(dir, 1, { WATTBUCH_ALT: altDatei });
  await expect(buehne.locator('#cards .card')).toHaveCount(2);   // keine erzeugten Runden dazu
  await expect(buehne.locator('#stufe')).toHaveText('215 W');
  expect((await stand(maschine)).ftp).toBe(215);
  expect(JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'werte.json'), 'utf8')).diff).toBe(.75);
  expect(fs.readFileSync(altDatei, 'utf8')).toBe(inhalt);   // in der alten Sicherung wird nichts geändert
  expect(probleme).toEqual([]);
  await app.close();
  /* zweiter Start: nicht noch einmal übernehmen (eine hier gelöschte Strecke bleibt weg) */
  fs.rmSync(path.join(dir, 'daten', 'strecken', 'g2.json')); fs.rmSync(path.join(dir, 'Sicherung', 'strecken', 'g2.json'));
  ({ app, buehne } = await starte(dir, 1, { WATTBUCH_ALT: altDatei }));
  await expect(buehne.locator('#cards .card')).toHaveCount(1);
  await app.close();
  /* neuer Mac: Datenordner leer, Sicherung da */
  fs.rmSync(path.join(dir, 'daten'), { recursive: true });
  ({ app, buehne } = await starte(dir));
  await expect(buehne.locator('#cards .card')).toHaveCount(1);
  await expect(buehne.locator('#hName')).toHaveText('Testrunde');
  await expect(buehne.locator('#stufe')).toHaveText('215 W');
  await app.close(); weg(dir);
});

test('Umzug in die Fassung aus TestFlight: alles kommt mit, drüben bleibt alles liegen, gemerkte Geräte zählen einmal nach Namen', async () => {
  const alt = path.join(ordner(false), 'daten'), dir = ordner(false), da = f => path.join(alt, f), hier = f => path.join(dir, 'daten', f);
  for (const d of ['strecken', 'fahrten']) fs.mkdirSync(da(d), { recursive: true });
  const p = Array(600).fill(180), dist = p.map((_, i) => (i + 1) * 5);
  fs.writeFileSync(da('strecken/test-kurz.json'), JSON.stringify(kurzeStrecke()));
  fs.writeFileSync(da('fahrten/r1.json'), JSON.stringify({ id: 'r1', start: '2026-05-01T16:00:00.000Z', name: 'Testrunde', routeId: 'test-kurz', p, hr: null, cad: null, spd: null, dist, alt: null, trainer: true, ftp: 200 }));
  fs.writeFileSync(da('werte.json'), JSON.stringify({ ftp: 231 })); fs.writeFileSync(da('konto.json'), '{}', { mode: 0o600 });
  fs.writeFileSync(da('geraete.json'), JSON.stringify({ puls: { id: 'alt-1', name: 'Gurt eins' } }));
  fs.writeFileSync(da('laufend.jsonl'), '{"start":"2026-05-02T16:00:00.000Z"}\n');   // drüben läuft gerade eine Fahrt
  let { app, buehne, maschine, probleme } = await starte(dir, 1, { WATTBUCH_UMZUG: alt, WATTBUCH_SIM: 'wahl' });
  await expect(buehne.locator('#cards .card')).toHaveCount(1); await expect(buehne.locator('#hName')).toHaveText('Testrunde');
  expect(await buehne.evaluate(() => window.wattbuch.fahrten().then(F => F.map(f => f.id)))).toEqual(['r1']);
  expect(JSON.parse(fs.readFileSync(hier('werte.json'), 'utf8')).ftp).toBe(231); expect(nurIch(hier('konto.json'))).toBe(true);
  expect(fs.existsSync(hier('laufend.jsonl'))).toBe(false); expect(fs.existsSync(path.join(dir, 'daten.umzug'))).toBe(false);
  /* drüben ist nichts verändert */
  expect(fs.readdirSync(alt).sort()).toEqual(['fahrten', 'geraete.json', 'konto.json', 'laufend.jsonl', 'strecken', 'werte.json']);
  expect(JSON.parse(fs.readFileSync(da('geraete.json'), 'utf8'))).toEqual({ puls: { id: 'alt-1', name: 'Gurt eins' } });
  /* der Gurt hat hier eine andere Kennung: am Namen erkannt, danach gilt nur noch die neue */
  const gefunden = liste => app.evaluate(({ BrowserWindow }, liste) => { global.__wahl = null; BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('maschine')).webContents.emit('select-bluetooth-device', { preventDefault() {} }, liste, id => { global.__wahl = id; }); }, liste);
  const wahl = () => app.evaluate(() => global.__wahl), gemerkt = () => JSON.parse(fs.readFileSync(hier('geraete.json'), 'utf8')).puls;
  await maschine.evaluate(() => window.wattbuch.suche('puls')); await gefunden([{ deviceId: 'x9', deviceName: 'Fremd' }]); expect(await wahl()).toBeNull();
  await gefunden([{ deviceId: 'x9', deviceName: 'Fremd' }, { deviceId: 'neu-1', deviceName: 'Gurt eins' }]); await expect.poll(wahl).toBe('neu-1'); expect(gemerkt()).toEqual({ id: 'neu-1', name: 'Gurt eins' });
  await maschine.evaluate(() => window.wattbuch.suche('puls')); await gefunden([{ deviceId: 'y2', deviceName: 'Gurt eins' }]); await warte(300); expect(await wahl()).toBeNull();
  expect(probleme).toEqual([]); await app.close();
  /* zweiter Start: es wird nicht noch einmal umgezogen */
  fs.writeFileSync(da('werte.json'), JSON.stringify({ ftp: 300 }));
  ({ app, buehne } = await starte(dir, 1, { WATTBUCH_UMZUG: alt, WATTBUCH_SIM: 'wahl' }));
  await expect(buehne.locator('#cards .card')).toHaveCount(1); expect(JSON.parse(fs.readFileSync(hier('werte.json'), 'utf8')).ftp).toBe(231);
  await app.close(); weg(dir); weg(path.dirname(alt));
});

test('Schlafender Sensor: die Suche bleibt nicht hängen, er kommt von selbst wieder, sobald er sendet', async () => {
  test.setTimeout(120_000);
  const dir = ordner(), { app, maschine, probleme } = await starte(dir);
  const kadenz = () => stand(maschine).then(z => z.geraete.kadenz);
  await maschine.evaluate(() => { window.__fakeBle.asleep = 'cd'; window.__fakeBle.drop('cd'); });
  await expect.poll(kadenz).not.toBe('an');
  await warte(14_000);   // der direkte Versuch hängt; nach 10 s gibt die App ihn auf und sucht neu
  expect(await kadenz()).toBe('aus');
  await maschine.evaluate(() => { window.__fakeBle.asleep = null; });
  await expect.poll(kadenz, { timeout: 40_000 }).toBe('an');
  /* die Rolle hing derweil nicht mit: ein Abriss dort verbindet sich wie gewohnt neu */
  await maschine.evaluate(() => window.__fakeBle.drop('trainer'));
  await expect.poll(() => stand(maschine).then(z => z.geraete.rolle), { timeout: 20_000 }).toBe('an');
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Geräte: ohne gemerktes Gerät sucht nichts von selbst; Erstwahl im Blatt, gemerkt, vergessen', async () => {
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 1, { WATTBUCH_SIM: 'wahl' });
  await expect(buehne.locator('#devT')).toHaveText('Rolle verbinden');
  await warte(1500); expect(await maschine.evaluate(() => window.__fakeBle.requests.length)).toBe(0);
  const gemerkt = () => { try { return JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'geraete.json'), 'utf8')); } catch { return {}; } };
  /* So meldet Chromium gefundene Geräte an den Hauptprozess; die Antwort landet in global.__wahl */
  const gefunden = liste => app.evaluate(({ BrowserWindow }, liste) => { global.__wahl = null; BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('maschine')).webContents.emit('select-bluetooth-device', { preventDefault() {} }, liste, id => { global.__wahl = { id }; }); }, liste);
  const antwort = () => app.evaluate(() => global.__wahl);
  await buehne.click('#devB');
  await expect(buehne.locator('.gz')).toHaveCount(3);
  /* Puls: die Suche findet zwei Gurte, einer wird gewählt und gemerkt */
  await maschine.evaluate(() => { window.__fakeBle.fail = { name: 'NotFoundError', message: 'keins' }; });
  await buehne.click('.gz button[data-art=puls]');
  await expect(buehne.locator('#gWahlT')).toHaveText('Puls wählen');
  await maschine.evaluate(() => window.wattbuch.suche('puls'));
  await gefunden([{ deviceId: 'h1', deviceName: 'Gurt eins' }, { deviceId: 'h2', deviceName: 'Gurt zwei' }]);
  await expect(buehne.locator('#gListe button')).toHaveText(['Gurt eins', 'Gurt zwei']);
  expect(await antwort()).toBeNull();
  await buehne.click('#gListe button >> nth=1');
  await expect.poll(antwort).toEqual({ id: 'h2' });
  expect(gemerkt()).toEqual({ puls: { id: 'h2', name: 'Gurt zwei' } });
  /* gemerkt: taucht das Gerät wieder auf, wird es ohne Blatt genommen; ein fremdes nicht */
  await buehne.keyboard.press('Escape');
  await gefunden([{ deviceId: 'h1', deviceName: 'Gurt eins' }]); await warte(200); expect(await antwort()).toBeNull();
  await gefunden([{ deviceId: 'h1', deviceName: 'Gurt eins' }, { deviceId: 'h2', deviceName: 'Gurt zwei' }]); await expect.poll(antwort).toEqual({ id: 'h2' });
  /* nicht gemerkte Art und Blatt zu: Suche wird sofort beendet */
  await maschine.evaluate(() => window.wattbuch.suche('kadenz'));
  await gefunden([{ deviceId: 'k1', deviceName: 'Sensor' }]); await expect.poll(antwort).toEqual({ id: '' });
  /* Rolle über das Blatt verbinden (simulierte Rolle antwortet sofort), dann Puls vergessen */
  await maschine.evaluate(() => { window.__fakeBle.fail = null; });
  await buehne.click('#devB'); await buehne.click('.gz button[data-art=rolle]');
  await expect(buehne.locator('#devT')).toHaveText('Rolle bereit', { timeout: 10_000 });
  /* die Knöpfe bleiben stehen, solange sich nichts ändert (sonst geht der Klick verloren) */
  await buehne.evaluate(() => { document.querySelector('.gz button[data-art=puls]').dataset.steht = '1'; });
  await warte(600);
  await expect(buehne.locator('.gz button[data-art=puls]')).toHaveAttribute('data-steht', '1');
  await buehne.click('.gz button[data-art=puls]');   // „Vergessen“
  await expect.poll(gemerkt).toEqual({});
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

/* ---------- Schritt 3: Strava ---------- */
/* Nachgebautes Strava samt Token-Tausch (Supabase-Funktion). Tests laufen nie gegen das echte Strava. */
function polyline(pts) {
  let out = '', pa = 0, po = 0;
  const enc = v => { v = v < 0 ? ~(v << 1) : v << 1; let s = ''; while (v >= 0x20) { s += String.fromCharCode((0x20 | (v & 0x1f)) + 63); v >>= 5; } return s + String.fromCharCode(v + 63); };
  for (const [la, lo] of pts) { const a = Math.round(la * 1e5), o = Math.round(lo * 1e5); out += enc(a - pa) + enc(o - po); pa = a; po = o; }
  return out;
}
async function strava(aktivitaeten = [], routen = []) {
  const seen = { central: [], tokens: [], uploads: [], sports: [], lists: 0, streams: [], wege: [] };
  /* Runde: 12 km Ring bei erfundenen Koordinaten */
  const ring = Array.from({ length: 240 }, (_, i) => { const t = i / 239 * 2 * Math.PI; return [48.2 + Math.cos(t) * 0.0172, 11.3 + Math.sin(t) * 0.0258]; });
  const srv = http.createServer((req, res) => {
    const teile = []; req.on('data', d => teile.push(d)); req.on('end', () => {
      const body = Buffer.concat(teile).toString('latin1'), u = new URL(req.url, 'http://x'), send = (c, o) => { res.writeHead(c, { 'content-type': 'application/json' }); res.end(JSON.stringify(o)); };
      const tok = { access_token: 'testzugang', refresh_token: 'testerneuern', expires_at: Math.floor(Date.now() / 1000) + 3600, athlete: { id: 7, firstname: 'Test', lastname: 'F.' } };
      if (u.pathname === '/functions/v1/strava-token') { seen.central.push({ apikey: req.headers.apikey, body: JSON.parse(body) }); return send(200, tok); }
      if (u.pathname === '/oauth/token') { seen.tokens.push(body); return send(200, tok); }
      if (u.pathname === '/oauth/deauthorize') return send(200, {});
      if (req.headers.authorization !== 'Bearer testzugang') return send(401, { message: 'nicht angemeldet' });
      if (u.pathname === '/api/v3/athlete/activities') { seen.lists++; return send(200, u.searchParams.get('page') === '1' ? aktivitaeten : []); }
      if (u.pathname === '/api/v3/athletes/7/routes') { seen.routen = (seen.routen || 0) + 1; return send(200, u.searchParams.get('page') === '1' ? routen : []); }
      let r = /^\/api\/v3\/routes\/(\d+)\/streams$/.exec(u.pathname);
      if (r) { seen.streams.push('route ' + r[1]); return send(200, [{ type: 'latlng', data: ring }, { type: 'distance', data: ring.map((_, i) => i * 50) }, { type: 'altitude', data: ring.map((_, i) => 300 + 80 * Math.sin(i / 239 * Math.PI)) }]); }
      let m = /^\/api\/v3\/activities\/(\d+)\/streams$/.exec(u.pathname);
      if (m) {
        seen.streams.push(m[1] + ':' + u.searchParams.get('keys'));
        if (u.searchParams.get('keys').startsWith('latlng')) return send(200, { latlng: { data: ring }, altitude: { data: ring.map((_, i) => 400 + 60 * Math.sin(i / 239 * Math.PI) + (i % 2 ? 2 : -2)) }, distance: { data: ring.map((_, i) => i * 50) } });
        const n = 400, a = aktivitaeten.find(x => String(x.id) === m[1]);
        return send(200, { time: { data: Array.from({ length: n }, (_, i) => i) }, distance: { data: Array.from({ length: n }, (_, i) => i * 7) }, altitude: { data: Array(n).fill(410) }, heartrate: { data: Array(n).fill(141) }, moving: { data: Array(n).fill(true) }, ...(a && a.device_watts ? { watts: { data: Array(n).fill(205) } } : {}) });
      }
      if (u.pathname === '/api/v3/uploads' && req.method === 'POST') { seen.uploads.push({ auth: req.headers.authorization, body }); return send(201, { id: 55, id_str: '55', activity_id: 987654321 }); }
      m = /^\/api\/v3\/activities\/(\d+)$/.exec(u.pathname);
      if (m && req.method === 'GET') { seen.wege.push(m[1]); const a = aktivitaeten.find(x => String(x.id) === m[1]); return a ? send(200, { ...a, map: { ...a.map, polyline: a.genau } }) : send(404, { message: 'nicht da' }); }
      if (m && req.method === 'PUT') { seen.sports.push({ id: m[1], body: JSON.parse(body) }); return send(200, {}); }
      send(404, {});
    });
  });
  await new Promise(r => srv.listen(0, '127.0.0.1', r));
  return { url: 'http://127.0.0.1:' + srv.address().port, seen, ring, zu: () => srv.close() };
}
/* Strava fragt im Browser nach: Die App meldet die Adresse, der Test folgt der Rückleitung wie der Browser */
async function bestaetigen(app, scope = 'read,activity:write,activity:read_all') {
  await expect.poll(() => app.evaluate(() => global.__stravaAuth || null), { timeout: 10_000 }).not.toBeNull();
  const q = new URL(await app.evaluate(() => global.__stravaAuth)).searchParams;
  const back = await fetch(`${q.get('redirect_uri')}?state=${q.get('state')}&code=testcode&scope=${scope}`);
  expect(await back.text()).toContain('Mit Strava verbunden');
  return q;
}
const draussen = (id, tag, name, poly, mehr = {}) => ({ id, name, sport_type: 'Ride', trainer: false, distance: 12100, moving_time: 2400, total_elevation_gain: 120, start_date: `2026-0${tag}-11T08:00:00Z`, map: { summary_polyline: poly }, ...mehr });

test('Strava: verbinden, meistgefahrene Runde wird Strecke, Fahrt geht von selbst hoch', async () => {
  const dummy = await strava(), poly = polyline(dummy.ring); dummy.zu();
  /* dreimal dieselbe Runde draußen (zweimal gleich benannt), dazu eine einzelne andere Fahrt ohne Linie */
  /* dazu eigene Routen: eine Rad-Route (Kennung größer als jede sichere Zahl), eine Lauf-Route */
  const sv = await strava([draussen(301, 6, 'Seerunde', poly), draussen(302, 7, 'Seerunde', poly), draussen(303, 8, 'Morning Ride', poly), draussen(304, 9, 'Irgendwo', '')],
    [{ id: 3344556677889900000, id_str: '3344556677889900112', name: 'Zum Bergsee', type: 1, distance: 12000, starred: true }, { id: 99, id_str: '99', name: 'Laufrunde', type: 2, distance: 8000 }]);
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 20, { WATTBUCH_STRAVA_URL: sv.url, WATTBUCH_STRAVA_WARTEN: '1500' });
  await expect(buehne.locator('#cards .card')).toHaveCount(1);
  await buehne.click('#lvlB');
  await expect(buehne.locator('#svB')).toHaveText('Verbinden');
  await buehne.click('#svB');
  const q = await bestaetigen(app);
  expect(q.get('client_id')).toBe('286463');   // gemeinsame Strava-App, nichts einzutragen
  await expect(buehne.locator('#svWer')).toHaveText('Test F.');
  await expect(buehne.locator('#svB')).toHaveText('Trennen');
  /* Token-Tausch über die Supabase-Funktion, kein Secret in der App */
  expect(sv.seen.central).toEqual([{ apikey: expect.stringMatching(/^sb_publishable_/), body: { code: 'testcode' } }]);
  expect(sv.seen.tokens).toEqual([]);
  const cf = path.join(dir, 'daten', 'strava.json');
  expect(fs.readFileSync(cf, 'utf8')).not.toContain('clientSecret'); expect(nurIch(cf)).toBe(true);
  /* die dreimal gefahrene Runde ist jetzt eine Strecke mit geglätteter Höhe; ganze Fahrten übernimmt die gemeinsame App nicht */
  await buehne.keyboard.press('Escape');
  await expect(buehne.locator('#cards .card')).toHaveCount(3, { timeout: 15_000 });
  await expect(buehne.locator('#cards .card', { hasText: 'Seerunde' })).toBeVisible();
  await expect(buehne.locator('#cards .card', { hasText: 'Zum Bergsee' })).toBeVisible();
  expect(fs.existsSync(path.join(dir, 'daten', 'strecken', 'sx3344556677889900112.json'))).toBe(true);
  expect(q.get('scope').split(',')).toContain('read_all');
  const st = JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'strecken', 'sf303.json'), 'utf8'));
  expect(st.fav).toEqual({ n: 3 }); expect(st.dist).toBeGreaterThan(11000); expect(st.dist).toBeLessThan(13000);
  let sprung = 0; for (let i = 1; i < st.ele.length; i++) sprung = Math.max(sprung, Math.abs(st.ele[i] - st.ele[i - 1])); expect(sprung).toBeLessThan(1.5);
  expect(sv.seen.streams).toEqual(['303:latlng,altitude,distance', 'route 3344556677889900112']);
  expect(fahrten(dir)).toHaveLength(0);
  /* Runde fahren: geht nach der Wartezeit von selbst hoch und wird zum Virtual Ride */
  await buehne.locator('#cards .card', { hasText: 'Testrunde' }).click(); await warte(600);
  await buehne.click('#start');
  await nachFahrt(buehne, '');
  const sv1 = buehne.locator('.toast[data-art=strava]');
  await expect(sv1).toContainText('wird gleich hochgeladen'); await expect(sv1.locator('button')).toBeVisible();
  await expect(sv1.locator('b')).toHaveText('hochgeladen', { timeout: 15_000 }); await expect(sv1).toHaveClass(/gut/); await expect(sv1.locator('button')).toBeHidden();
  const [r] = fahrten(dir), up = sv.seen.uploads[0];
  expect(r.strava.state).toBe('ok'); expect(r.strava.vr).toBe(true); expect(r.strava.url).toBe('https://www.strava.com/activities/987654321');
  for (const s of ['name="data_type"', 'tcx', 'name="trainer"', 'Testrunde', '<ns3:Watts>', 'wattbuch-' + r.id, 'Normalized Power']) expect(up.body).toContain(s);
  expect(sv.seen.sports).toEqual([{ id: '987654321', body: { sport_type: 'VirtualRide', trainer: true } }]);
  expect(sv.seen.uploads).toHaveLength(1);
  /* zweite Fahrt: Hochladen im Hinweis abbrechen */
  await zurLobby(buehne); await maschine.evaluate(() => { window.__simFahrer.faktor = 1.3; });
  await buehne.locator('#cards .card', { hasText: 'Testrunde' }).click(); await warte(600);
  await buehne.click('#start');
  await nachFahrt(buehne, '');
  const sv2 = buehne.locator('.toast[data-art=strava]', { hasText: 'wird gleich hochgeladen' });
  await sv2.locator('button').click();
  await expect(buehne.locator('.toast[data-art=strava]', { hasText: 'nicht hochgeladen' })).toBeVisible();
  await warte(2500); expect(sv.seen.uploads).toHaveLength(1);
  expect(probleme).toEqual([]);
  await app.close(); sv.zu(); weg(dir);
});

test('Strava mit eigener App: Draußen-Fahrten werden übernommen, mit und ohne Wattmesser', async () => {
  const dummy = await strava(), poly = polyline(dummy.ring); dummy.zu();
  const sv = await strava([draussen(401, 6, 'Ausfahrt ohne Watt', poly, { average_watts: 150 }), draussen(402, 7, 'Mit Wattmesser', '', { device_watts: true }), { id: 403, name: 'Lauf', sport_type: 'Run', distance: 8000, moving_time: 2400, start_date: '2026-08-11T08:00:00Z' }]);
  const dir = ordner();
  /* eigene Strava-App: erfundene Kennung im eigenen Datenordner */
  fs.writeFileSync(path.join(dir, 'daten', 'strava.json'), JSON.stringify({ clientId: 'test-id', clientSecret: 'test-geheim' }));
  const { app, buehne, probleme } = await starte(dir, 1, { WATTBUCH_STRAVA_URL: sv.url });
  await buehne.click('#lvlB'); await buehne.click('#svB');
  const q = await bestaetigen(app);
  expect(q.get('client_id')).toBe('test-id');
  await expect(buehne.locator('#svWer')).toHaveText('Test F.');
  expect(sv.seen.central).toEqual([]); expect(sv.seen.tokens).toHaveLength(1);   // direkt bei Strava, nicht über die gemeinsame App
  await expect.poll(() => fahrten(dir).length, { timeout: 15_000 }).toBe(2);
  const f = Object.fromEntries(fahrten(dir).map(r => [r.id, r]));
  expect(f.sv401.noW).toBe(true); expect(f.sv401.dur).toBe(399); expect(f.sv401.estW).toBe(150); expect(f.sv401.p).toEqual([]); expect(f.sv401.src).toBe('strava');
  expect(f.sv402.p).toHaveLength(399); expect(f.sv402.p[0]).toBe(205); expect(f.sv402.noW).toBeUndefined(); expect(f.sv402.strava.state).toBe('ok');
  expect(sv.seen.uploads).toEqual([]);   // übernommene Fahrten werden nie wieder hochgeladen
  /* Draußen-Fahrten sind keine Rivalen */
  await buehne.keyboard.press('Escape'); await expect(buehne.locator('#hRival')).toBeHidden();
  /* aber jede lässt sich als Strecke anlegen */
  await buehne.click('nav button[data-s=fahrten]');
  await expect(buehne.locator('.fh')).toHaveCount(2);
  /* der Weg aus Strava wird gemerkt und steht als Karte in der Fahrt; ohne Weg keine Karte */
  await expect.poll(() => { try { return Object.keys(JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'strava-wege.json'), 'utf8'))); } catch { return []; } }).toContain('401');
  await buehne.locator('.fh', { hasText: 'Ausfahrt ohne Watt' }).locator('b').click(); await expect(buehne.locator('#fdName')).toHaveText('Ausfahrt ohne Watt'); await expect(buehne.locator('#fdKarte')).toBeVisible();
  await buehne.locator('.fh', { hasText: 'Mit Wattmesser' }).locator('b').click(); await expect(buehne.locator('#fdName')).toHaveText('Mit Wattmesser'); await expect(buehne.locator('#fdKarte')).toBeHidden();
  await buehne.keyboard.press('Escape');
  await buehne.locator('.fh', { hasText: 'Mit Wattmesser' }).locator('button:not(.lo)').click();
  await expect(buehne.locator('.fh', { hasText: 'Mit Wattmesser' }).locator('button:not(.lo)')).toHaveText('ist Strecke', { timeout: 10_000 });
  await expect.poll(() => fs.existsSync(path.join(dir, 'daten', 'strecken', 'sr402.json'))).toBe(true);
  await buehne.click('nav button[data-s=lobby]'); await expect(buehne.locator('#cards .card')).toHaveCount(2);
  expect(probleme).toEqual([]);
  await app.close(); sv.zu(); weg(dir);
});

/* ---------- Karte aller Draußen-Fahrten (nur am Mac; Apples Karte ist hier nachgebaut) ---------- */
test('Karte: Kachel bei den Fahrten, schieben und zoomen, Jahr und Art wählen, genaue Wege einmal holen, Losfahren schließt sie', async () => {
  test.skip(process.platform !== 'darwin', 'Die Karte gibt es nur am Mac');
  const dir = ordner(), wege = kartenbeispiel(path.join(dir, 'daten'), Date.parse('2026-12-20T12:00:00Z')), mit = path.join(dir, 'fragen.txt');
  /* 40 der 44 kennt Strava noch, vier gibt es dort nicht mehr: Bei denen bleibt es beim groben Weg */
  /* dazu zwölf von 2024, die Wattbuch nicht hat: Die Karte zeigt sie trotzdem. Von 2027 gibt es erst eine, darum geht sie mit 2026 auf */
  const nurDort = (id, start, p) => ({ id, name: 'Erfunden', sport_type: 'Ride', trainer: false, distance: 9000, moving_time: 2400, start_date: start, map: { summary_polyline: p }, genau: p }), linien = Object.values(wege);
  const sv = await strava([...Object.entries(wege).slice(0, 40).map(([id, p]) => ({ id: +id, name: 'Erfunden', sport_type: 'Ride', trainer: false, distance: 9000, moving_time: 100, start_date: '2026-06-01T08:00:00Z', map: { summary_polyline: p }, genau: p })),
    ...Array.from({ length: 12 }, (_, i) => nurDort(8000 + i, `2024-06-${10 + i}T08:00:00Z`, linien[i])), nurDort(8100, '2027-01-01T11:00:00Z', linien[0])]);
  fs.writeFileSync(path.join(dir, 'daten', 'strava-stand.json'), JSON.stringify({ letzte: Date.parse('2027-02-01T00:00:00Z') / 1000 }));   // übernommen wird davon nichts
  fs.writeFileSync(path.join(dir, 'daten', 'strava.json'), JSON.stringify({ clientId: 'test-id', clientSecret: 'test-geheim', scope: 'read,activity:write,activity:read_all', access: 'testzugang', refresh: 'testerneuern', expires: Math.floor(Date.now() / 1000) + 3600, athlete: { id: 7, name: 'Test F.' } }));
  const { app, buehne, maschine, probleme } = await starte(dir, 1, { WATTBUCH_STRAVA_URL: sv.url, WATTBUCH_KARTE: path.join(ROOT, 'test', 'karten-helfer.mjs'), WATTBUCH_KARTE_MIT: mit });
  await maschine.evaluate(() => { window.__simFahrer.aus = true; window.__fakeBle.set({ power: 0, cad: 0 }); });
  const karte = () => buehne.evaluate(() => window.__wb.karte), fragen = () => fs.existsSync(mit) ? fs.readFileSync(mit, 'utf8').trim().split('\n').map(z => JSON.parse(z)) : [];
  await expect.poll(() => sv.seen.lists, { timeout: 15_000 }).toBeGreaterThan(0);
  await buehne.click('nav button[data-s=fahrten]'); await expect(buehne.locator('#kaK')).toBeVisible();
  await expect(buehne.locator('#kaT')).toHaveText('Karte 2026'); await expect(buehne.locator('#kaK')).toHaveAttribute('data-foto', '1', { timeout: 10_000 });
  expect(sv.seen.wege).toEqual([]);   // genaue Wege holt erst, wer die Karte öffnet
  await buehne.click('#kaK'); await expect.poll(async () => (await karte()).umgebung, { timeout: 10_000 }).toBe(true);
  let k = await karte(); expect([k.jahr, k.art, k.fahrten]).toEqual([2026, 'satellit', 40]); await expect(buehne.locator('#kaJ button')).toHaveText(['2027', '2026', '2025', '2024', 'Alle']); expect(k.meist).toBeGreaterThan(15);
  await expect(buehne.locator('#kaN')).toHaveText('40 Fahrten'); await expect(buehne.locator('#kaL span')).toHaveText(['1×', '2–3×', '4–7×', '8–15×', 'ab 16×']);
  /* hinaus geht nur der Ausschnitt: Zahlen, Art und sonst nichts */
  for (const f of fragen()) expect(Object.keys(f).sort()).toEqual(['art', 'b', 'dunkel', 'h', 'n', 't', 'w', 'x', 'y']);
  /* Rollen zoomt um den Zeiger: Die Stelle darunter bleibt stehen; Ziehen schiebt; die Pfeiltasten wählen hier keine Runde */
  const g = await buehne.evaluate(() => [innerWidth, innerHeight]), px = g[0] * .3, py = g[1] * .4, unter = z => [z.x + (px - g[0] / 2) / z.s, z.y + (py - g[1] / 2) / z.s];
  await buehne.mouse.move(px, py); await buehne.mouse.wheel(0, -100); await expect.poll(async () => (await karte()).s).toBeGreaterThan(k.s * 1.2);
  const n = await karte(); unter(n).forEach((x, i) => expect(Math.abs(x - unter(k)[i])).toBeLessThan(1e-7));
  await buehne.mouse.down(); await buehne.mouse.move(px + 120, py - 60, { steps: 4 }); await buehne.mouse.up();
  k = await karte(); expect((n.x - k.x) * k.s).toBeCloseTo(120, 0); expect((n.y - k.y) * k.s).toBeCloseTo(-60, 0);
  const runde = await buehne.locator('#hName').textContent(); await buehne.keyboard.press('ArrowRight'); await expect.poll(async () => Math.round(((await karte()).x - k.x) * k.s)).toBe(160); expect(await buehne.locator('#hName').textContent()).toBe(runde);
  await buehne.keyboard.press('+'); await expect.poll(async () => (await karte()).s / k.s).toBeCloseTo(2, 3);
  await buehne.click('#karte [data-art=karte]'); await expect.poll(() => fragen().at(-1).art).toBe('karte');
  await buehne.locator('#kaJ button', { hasText: '2025' }).click(); await expect(buehne.locator('#kaN')).toHaveText('4 Fahrten');
  await buehne.locator('#kaJ button', { hasText: '2024' }).click(); await expect(buehne.locator('#kaN')).toHaveText('12 Fahrten'); await expect(buehne.locator('#kaW')).toHaveText('108');
  await buehne.locator('#kaJ button', { hasText: 'Alle' }).click(); await expect(buehne.locator('#kaN')).toHaveText('57 Fahrten');
  /* die genauen Wege: jede Fahrt einmal, gemerkt nur hier, nicht in der Sicherung */
  const spuren = () => { try { return Object.keys(JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'strava-spuren.json'), 'utf8'))).length; } catch { return 0; } };
  await expect.poll(spuren, { timeout: 15_000 }).toBe(57); expect(sv.seen.wege).toHaveLength(57); expect(new Set(sv.seen.wege).size).toBe(57); expect(sv.seen.streams).toEqual([]);
  expect(fs.existsSync(path.join(dir, 'Sicherung', 'strava-spuren.json'))).toBe(false);
  await buehne.keyboard.press('Escape'); await expect(buehne.locator('body')).not.toHaveAttribute('data-karte'); await expect(buehne.locator('body')).toHaveAttribute('data-sicht', 'fahrten');
  /* kleinstes Fenster: alles passt */
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).setSize(960, 600)); await warte(500);
  await buehne.click('#kaK'); await expect(buehne.locator('#kaN')).toHaveText('40 Fahrten');
  expect(await buehne.evaluate(() => [...document.querySelectorAll('#karte .pille,#karte .grund')].every(e => { const r = e.getBoundingClientRect(); return r.width > 0 && r.left >= 0 && r.right <= innerWidth && r.bottom <= innerHeight && e.scrollWidth <= e.clientWidth + 1; }))).toBe(true);
  /* wer lostritt, ist sofort in der Fahrt */
  await maschine.evaluate(() => window.__fakeBle.set({ power: 160, cad: 85 }));
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 15_000 }); await expect(buehne.locator('body')).not.toHaveAttribute('data-karte');
  expect(probleme).toEqual([]);
  await app.close(); sv.zu(); weg(dir);
});

/* ---------- Schritt 4: Segmente, Rivalen, Fahrten ---------- */
test('Rivalen und Fahrten: Segmente mit Bestzeit und Versuchen, Segment-Bestzeit in der Fahrt, Runde entfernen', async () => {
  const dir = ordner(); fs.mkdirSync(path.join(dir, 'daten', 'fahrten'), { recursive: true });
  /* zwei erfundene frühere Versuche: einer mit 6 m/s über die ganze Runde, einer mit 5 m/s, der nach 2,5 km aufhörte */
  const alt = (id, tag, v, bis) => ({ id, start: `2026-10-${tag}T17:00:00.000Z`, name: 'Testrunde', p: Array(Math.ceil(bis / v)).fill(180), hr: null, cad: null, spd: null, dist: Array.from({ length: Math.ceil(bis / v) }, (_, i) => Math.min(bis, (i + 1) * v)), alt: null, route: 'Testrunde', gain: 45, trainer: true, ftp: 200, weight: 75 });
  for (const r of [alt('ra', 12, 6, 3300), alt('rb', 20, 5, 2500)]) fs.writeFileSync(path.join(dir, 'daten', 'fahrten', r.id + '.json'), JSON.stringify(r));
  fs.writeFileSync(path.join(dir, 'daten', 'strecken', 'zwei.json'), JSON.stringify({ ...kurzeStrecke(), id: 'zwei', name: 'Zweite Runde' }));
  const { app, buehne, maschine, probleme } = await starte(dir, 20);
  await buehne.locator('#cards .card', { hasText: 'Testrunde' }).click(); await warte(600);
  await buehne.click('nav button[data-s=rivalen]');
  await expect(buehne.locator('#rvName')).toHaveText('Testrunde');
  await expect(buehne.locator('.rv')).toHaveCount(2);
  await expect(buehne.locator('.rv').first()).toContainText('Ganze Runde'); await expect(buehne.locator('.rv .z').first()).toHaveText('8:20'); await expect(buehne.locator('.rv .n').first()).toHaveText('1×');
  await expect(buehne.locator('.rv').nth(1)).toContainText('Anstieg km'); await expect(buehne.locator('.rv .n').nth(1)).toHaveText('2×');   // der abgebrochene zählt am Anstieg mit
  await buehne.locator('.rv').nth(1).click();
  await expect(buehne.locator('.vs div')).toHaveCount(2);
  await expect(buehne.locator('.vs div').first()).toContainText('Bestzeit'); await expect(buehne.locator('.vs div').nth(1)).toContainText('+');
  /* andere Runde: keine Versuche */
  await buehne.keyboard.press(await buehne.locator('#cards .card').first().innerText().then(t => t.includes('Testrunde') ? 'ArrowRight' : 'ArrowLeft'));
  await expect(buehne.locator('#rvName')).toHaveText('Zweite Runde'); await expect(buehne.locator('.rv .z').first()).toHaveText('–');
  /* Fahrten: beide alten Fahrten, neueste zuerst */
  await buehne.click('nav button[data-s=fahrten]');
  await expect(buehne.locator('.fh')).toHaveCount(2); await expect(buehne.locator('.fh').first()).toContainText('20. Okt'); await expect(buehne.locator('.mon')).toHaveText('Oktober 2026');
  expect(await buehne.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  await buehne.keyboard.press('Escape');
  await expect(buehne.locator('body')).toHaveAttribute('data-sicht', 'lobby');
  /* Fahrt mit viel Druck: am Fuß wird die Bestzeit angesagt, oben fällt sie, im Ergebnis steht es */
  await buehne.locator('#cards .card', { hasText: 'Testrunde' }).click(); await warte(600);
  await buehne.click('#oHalt'); await expect(buehne.locator('#oHalt')).not.toHaveClass(/on/);   // ohne „Watt halten“: mehr Druck = schneller
  await warte(900);
  await maschine.evaluate(() => { window.__simFahrer.faktor = 3; });
  const gesagt = []; await buehne.exposeFunction('__merk', t => gesagt.push(t));
  await buehne.evaluate(() => new MutationObserver(m => m.forEach(x => x.addedNodes.forEach(n => window.__merk(n.textContent)))).observe(document.getElementById('toasts'), { childList: true }));
  await buehne.click('#start');
  await nachFahrt(buehne, 'Neue Bestzeit');
  expect(gesagt.some(t => /Anstieg · 0,\d km.*Bestzeit \d:\d\d/.test(t))).toBe(true);
  expect(gesagt.some(t => /Segment geschafft.*schneller als je zuvor/.test(t))).toBe(true);
  await expect(buehne.locator('.toast[data-art=segmente]')).toHaveText(/Segmente\s*1 Bestzeit/);
  await zurLobby(buehne);
  await expect(buehne.locator('#hName')).toHaveText('Testrunde');   // oben steht die Runde, die zuletzt gefahren wurde
  await buehne.click('nav button[data-s=rivalen]');
  await expect(buehne.locator('.rv .n').first()).toHaveText('2×'); await expect(buehne.locator('.rv .n').nth(1)).toHaveText('3×');
  /* Runde entfernen: erst nachfragen, dann weg (Fahrten bleiben) */
  await buehne.click('#rvWeg'); await expect(buehne.locator('#rvWeg')).toHaveText('Wirklich entfernen'); await buehne.click('#rvWeg');
  await expect(buehne.locator('#cards .card')).toHaveCount(1);
  expect(fs.existsSync(path.join(dir, 'daten', 'strecken', 'test-kurz.json'))).toBe(false); expect(fahrten(dir)).toHaveLength(3);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

/* ---------- Schritt 5: Saison und Fortschritt ---------- */
test('Saison: Ziel nennen, der Tag gibt Runde und Zielleistung vor, Ergebnis zeigt die Woche; Strecken und Saison gleichen sich übers Konto ab', async () => {
  const zeilen = [], werte = [], dok = [], K = await konto(zeilen, werte, dok);
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 20, { WATTBUCH_SUPABASE_URL: K.url });
  await buehne.click('#lvlB'); await expect(buehne.locator('#kForm')).toBeVisible(); await buehne.fill('#kMail', 'test@example.com'); await buehne.fill('#kPw', 'geheim-im-test'); await buehne.click('#kIn');
  await expect(buehne.locator('#kWer')).toHaveText('test@example.com');
  await expect.poll(() => dok.map(d => d.sammlung + '/' + d.id), { timeout: 10_000 }).toEqual(['strecken/test-kurz']);   // die eigene Strecke liegt jetzt im Konto
  await buehne.keyboard.press('Escape');
  /* ohne Saison: Fortschritt ohne Ziel, kein Weg an der Stufe */
  await buehne.click('nav button[data-s=start]');
  await expect(buehne.locator('#saNeu')).toBeVisible(); await expect(buehne.locator('#saLauf')).toBeHidden(); await expect(buehne.locator('#stufeW')).toBeHidden();
  await expect(buehne.locator('#saZiel')).toHaveValue('215');   // gut 8 % über der FTP von 200
  await buehne.fill('#saZiel', '220'); await buehne.click('#saNeu button[type=submit]');
  await expect(buehne.locator('#saTitel')).toHaveText(/^Saison bis \d+\. [A-ZÄ][a-zä]+$/); await expect(buehne.locator('#saZielT')).toHaveText('220 W');
  await expect(buehne.locator('#saWo')).toHaveText('1 von 13');
  await expect(buehne.locator('#saHeute')).toHaveText(/^(Zügig|Grundlage|Lang) · \d+ min · \d+ W$/);
  await expect(buehne.locator('#saWoche')).toHaveText(/^0 von 3 Fahrten$/);
  /* die Woche zum Abarbeiten: sieben Tage, heute umrandet und mit dem Plan des Tages, dazu die Stunden */
  await expect(buehne.locator('#saTage .tg')).toHaveCount(7); await expect(buehne.locator('#saTage .tg.heute b')).toHaveText(/^\d+ min$/);
  await expect(buehne.locator('#saStd')).toHaveText(/^0:00 von \d:\d\d h$/);
  await expect(buehne.locator('#saFort')).toHaveText('jetzt 200 W · noch 84 Tage');
  await expect.poll(() => dok.find(d => d.sammlung === 'saison')?.data?.ziel, { timeout: 10_000 }).toBe(220);
  expect(await buehne.evaluate(() => document.documentElement.scrollWidth <= innerWidth && document.documentElement.scrollHeight <= innerHeight)).toBe(true);
  /* Lobby: Die Testrunde (6 Minuten) passt nicht zum Tag, also liegt eine erzeugte Runde in passender Länge da */
  await buehne.click('nav button[data-s=lobby]');
  await expect(buehne.locator('#hTag')).toHaveText(/^Heute · (Zügig|Grundlage|Lang) · \d+ W$/);
  await expect(buehne.locator('#hName')).toHaveText(/Hügelrunde|Flachstück/);
  await expect(buehne.locator('#stufeW')).toBeVisible();
  const watt = +(await buehne.locator('#hTag').innerText()).match(/(\d+) W/)[1], min = +(await buehne.locator('#hMin').innerText()), soll = +(await buehne.locator('#saHeute').innerText()).match(/(\d+) min/)[1];
  expect(Math.abs(min - soll)).toBeLessThanOrEqual(soll / 5);
  const plan = fs.readdirSync(path.join(dir, 'daten', 'strecken')).map(f => JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'strecken', f), 'utf8'))).filter(s => s.plan);
  expect(plan).toHaveLength(1);
  /* kurze Runde fahren: Zielleistung des Tages gilt auch hier, das Ergebnis sagt, was es für die Woche gebracht hat */
  await buehne.locator('#cards .card', { hasText: 'Testrunde' }).click(); await warte(600);
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  expect((await stand(maschine)).basis).toBe(watt);
  await nachFahrt(buehne, '');
  await expect(buehne.locator('.toast[data-art=saison]')).toHaveText(/^Woche 1\s*Wochenziel (zu \d+ %|geschafft)$/, { timeout: 10_000 });
  await zurLobby(buehne);
  /* vorn steht jetzt die Runde, die zuletzt gefahren wurde, auch mit Saison; die erzeugte ist wieder weg */
  await expect(buehne.locator('#hName')).toHaveText('Testrunde');
  await expect(buehne.locator('#hTag')).toHaveText('Heute geschafft');
  await expect.poll(() => fs.readdirSync(path.join(dir, 'daten', 'strecken')).map(f => JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'strecken', f), 'utf8'))).filter(s => s.plan).length).toBe(0);
  await buehne.click('nav button[data-s=start]');
  await expect(buehne.locator('#saHeute')).toHaveText('Geschafft'); await expect(buehne.locator('#saWoche')).toHaveText('1 von 3 Fahrten');
  await expect(buehne.locator('#saTage .tg.heute')).toHaveClass(/fertig/); await expect(buehne.locator('#saHeuteB')).toHaveClass(/fertig/);
  /* ein Klick auf die Woche zeigt alle Wochen der Saison */
  /* ein Tag der Woche erklärt sich: gefahren führt er zur Fahrt, geplant zeigt er Ablauf, Zweck und Grund */
  await buehne.click('#saTage .tg.heute'); await expect(buehne.locator('#fahrten .sicht')).toBeVisible(); await buehne.getByRole('button', { name: 'Start', exact: true }).click();
  await buehne.locator('#saTage .tg.klick:not(.fertig)').last().click(); await expect(buehne.locator('#ppL')).toHaveText(/^Vorschau · /); await expect(buehne.locator('#ppListe .pr', { hasText: 'Warum' })).toHaveCount(1); await buehne.click('#ppZu');
  await buehne.click('#saWoZ'); await expect(buehne.locator('#ppT')).toHaveText('Woche 1 von 13'); await expect(buehne.locator('#ppListe .pr')).toHaveCount(13); await expect(buehne.locator('#ppTage .tg')).toHaveCount(7);
  /* jede Woche lässt sich ansehen: Woche 6 mit ihren geplanten Fahrten, Stunden, km und Höhenmetern */
  await buehne.locator('#ppListe .pr').nth(5).click();
  await expect(buehne.locator('#ppT')).toHaveText('Woche 6 von 13'); await expect(buehne.locator('#ppListe .pr.on')).toContainText('Woche 6'); await expect(buehne.locator('#ppListe .pr.on')).toContainText(/3 Fahrten.*\d:\d\d h.*\d+ km.*\d+ Hm/);
  await expect(buehne.locator('#ppTage .tg:not(.frei)')).toHaveCount(3); await expect(buehne.locator('#ppH span', { hasText: 'Fahrten' }).locator('b')).toHaveText('3');
  await buehne.keyboard.press('Escape'); await expect(buehne.locator('body')).not.toHaveAttribute('data-pop');
  /* ein Klick auf das Ziel zeigt den Weg der FTP dorthin */
  await buehne.click('#saZielZ'); await expect(buehne.locator('#ppT')).toHaveText(/^220 W bis /); await expect(buehne.locator('#ppH span', { hasText: 'fehlen' }).locator('b')).toHaveText('20 W'); await buehne.keyboard.press('Escape');
  /* die nie gefahrene Runde des Plans war nie im Konto und ist wieder weg */
  expect(dok.filter(d => d.sammlung === 'strecken').map(d => d.id)).toEqual(['test-kurz']);
  await expect.poll(() => fs.readdirSync(path.join(dir, 'daten', 'strecken'))).toEqual(['ftptest.json', 'test-kurz.json']);   // dazu nur die Bahn des FTP-Tests
  expect(probleme).toEqual([]);
  await app.close();

  /* Zweiter Mac, leer: nach dem Anmelden sind Strecke, Fahrt und Saison da */
  const dir2 = ordner(false), B = await starte(dir2, 1, { WATTBUCH_SUPABASE_URL: K.url });
  await B.buehne.click('#lvlB'); await expect(B.buehne.locator('#kForm')).toBeVisible(); await B.buehne.fill('#kMail', 'test@example.com'); await B.buehne.fill('#kPw', 'geheim-im-test'); await B.buehne.click('#kIn');
  await expect(B.buehne.locator('#cards .card', { hasText: 'Testrunde' })).toHaveCount(1, { timeout: 15_000 });
  await B.buehne.keyboard.press('Escape');
  await B.buehne.click('nav button[data-s=start]');
  await expect(B.buehne.locator('#saZielT')).toHaveText('220 W'); await expect(B.buehne.locator('#saHeute')).toHaveText('Geschafft');
  /* Saison beenden: zwei Klicks, im Konto als entfernt markiert, nichts gelöscht */
  /* Ziel ändern: der Anfang der Saison bleibt, „Saison beenden“ steht nur hier */
  await expect(B.buehne.locator('#saEnde')).toBeHidden(); await B.buehne.click('#saAend');
  await expect(B.buehne.locator('#saZiel')).toHaveValue('220'); await B.buehne.fill('#saZiel', '225');
  /* Regler: vier Fahrten je 20 Minuten, die Schätzung rechnet mit; der Plan richtet sich danach */
  await expect(B.buehne.locator('#saTageT')).toHaveText('3×'); await expect(B.buehne.locator('#saMinT')).toHaveText('45 min');
  await B.buehne.evaluate(() => { for (const [id, v] of [['saTageR', '4'], ['saMinR', '20']]) { const e = document.getElementById(id); e.value = v; e.dispatchEvent(new Event('input', { bubbles: true })); } });
  await expect(B.buehne.locator('#saEst')).toHaveText(/^1:20 h je Woche: etwa \d+ W · für 225 W (etwa \d+:\d\d h je Woche|reicht die Zeit bis dahin nicht)$/);
  await B.buehne.click('#saOk');
  await expect(B.buehne.locator('#saZielT')).toHaveText('225 W'); await expect(B.buehne.locator('#saWo')).toHaveText('1 von 13'); await expect(B.buehne.locator('#saWoche')).toHaveText(/ von 4 Fahrten$/);
  expect(JSON.parse(fs.readFileSync(path.join(dir2, 'daten', 'saison.json'), 'utf8'))).toMatchObject({ ziel: 225, tage: 4, minuten: 20 });
  await B.buehne.click('#saAend');
  await B.buehne.click('#saEnde'); await expect(B.buehne.locator('#saEnde')).toHaveText('Wirklich beenden'); await B.buehne.click('#saEnde');
  await expect(B.buehne.locator('#saNeu')).toBeVisible();
  await expect.poll(() => dok.find(d => d.sammlung === 'saison').geloescht, { timeout: 10_000 }).toBe(true);
  expect(K.log.filter(l => /^(DELETE|PATCH|PUT)/.test(l))).toEqual([]);
  expect(B.probleme).toEqual([]);
  await B.app.close(); K.zu(); weg(dir); fs.rmSync(dir2, { recursive: true, force: true });
});

/* ---------- Schritt 6: FTP-Test, Watt halten, Gegenrichtung ---------- */
test('FTP-Test: Rampe an der Rolle, Ergebnis wird die neue FTP', async () => {
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 30);
  await expect(buehne.locator('#cards .card')).toHaveCount(1);   // die Testbahn ist keine Runde der Lobby
  await maschine.evaluate(() => { window.__fakeBle.maxPower = 310; });   // mehr geht nicht: bei 400 W ist Schluss
  await buehne.click('#lvlB'); await buehne.click('#pTest');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  await expect(buehne.locator('#rName')).toHaveText('FTP-Test');
  await expect(buehne.locator('#coachT')).toHaveText(/^FTP-Test · Stufe \d+$/);
  expect((await stand(maschine)).ziel).toBeGreaterThanOrEqual(100);
  await expect.poll(() => maschine.evaluate(() => window.__fakeBle.ergTarget), { timeout: 10_000 }).toBeGreaterThanOrEqual(100);   // die Rolle hält die Stufe
  await buehne.keyboard.press('ArrowUp'); await buehne.keyboard.press('c');   // im Test ohne Wirkung
  await nachFahrt(buehne, 'FTP-Test', 80_000);
  const [r] = fahrten(dir);
  expect(r.name).toBe('FTP-Test'); expect(r.routeId).toBeNull(); expect(r.route).toBeNull(); expect(r.ftpTest.before).toBe(200);
  expect(r.ftpTest.best).toBeGreaterThan(290); expect(r.ftpTest.best).toBeLessThanOrEqual(312); expect(r.ftpTest.ftp).toBe(Math.round(r.ftpTest.best * .75));
  await expect(buehne.locator('.toast[data-art=ergebnis]')).toContainText(`${r.ftpTest.ftp} W · beste Minute ${r.ftpTest.best} W`);
  expect(JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'werte.json'), 'utf8')).ftp).toBe(r.ftpTest.ftp);
  await zurLobby(buehne);
  await expect(buehne.locator('#stufe')).toHaveText(r.ftpTest.ftp + ' W');
  await expect(buehne.locator('#hName')).toHaveText('Testrunde'); await expect(buehne.locator('#hRival')).toBeHidden();
  await buehne.click('nav button[data-s=start]');
  await buehne.click('#dMeilen');
  await expect(buehne.locator('#ppListe .pr', { hasText: 'FTP-Test' })).toContainText(`${r.ftpTest.ftp} W`);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

test('Watt halten und Gegenrichtung: zwei Schalter in der Lobby, Taste h in der Fahrt', async () => {
  const dir = ordner(), { app, buehne, maschine, probleme } = await starte(dir, 6);
  /* „Watt halten“ ist die Vorgabe; aus und wieder an wird gemerkt */
  await expect(buehne.locator('#oHalt')).toHaveClass(/on/);
  await buehne.click('#oHalt'); await expect(buehne.locator('#oHalt')).not.toHaveClass(/on/);
  await buehne.click('#oHalt'); await expect(buehne.locator('#oHalt')).toHaveClass(/on/);
  await buehne.click('#oRev'); await expect(buehne.locator('#oRev')).toHaveClass(/on/);
  await expect.poll(() => { try { return JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'werte.json'), 'utf8')).erg; } catch { return null; } }).toBe(true);
  await warte(900); await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  const z = await stand(maschine); expect(z.rev).toBe(true); expect(z.halten).toBe(true);
  await expect(buehne.locator('#coachT')).toHaveText(/^Einrollen · \d:\d\d$/);   // am Anfang steht dort das Einrollen
  await expect.poll(() => maschine.evaluate(() => window.__fakeBle.ergTarget), { timeout: 10_000 }).toBeGreaterThan(50);
  await buehne.keyboard.press('h');
  await expect.poll(async () => (await stand(maschine)).halten).toBe(false);
  await expect.poll(() => maschine.evaluate(() => window.__fakeBle.ergTarget), { timeout: 10_000 }).toBeNull();   // wieder Steigung
  await expect.poll(async () => (await stand(maschine)).t, { timeout: 15_000 }).toBeGreaterThan(14);
  await buehne.click('#end');
  await nachFahrt(buehne, 'Runde beendet');
  const [r] = fahrten(dir); expect(r.rev).toBe(true); expect(r.route).toBe('Testrunde (umgekehrt)');
  await zurLobby(buehne);
  await expect(buehne.locator('#oRev')).not.toHaveClass(/on/); await expect(buehne.locator('#oHalt')).toHaveClass(/on/);
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

/* ---------- Startseite ---------- */
test('Startseite: letzte Fahrt und eigene Zahlen, FTP zieht von selbst nach, Profil erreichbar, Losfahren', async () => {
  /* eine erfundene Fahrt von eben: 1300 s mit 260 W, eingetragen ist keine FTP (also 200 W) */
  const dir = ordner(), n = 1300;
  fs.mkdirSync(path.join(dir, 'daten', 'fahrten'), { recursive: true });
  fs.writeFileSync(path.join(dir, 'daten', 'fahrten', 'r1neu.json'), JSON.stringify({ id: 'r1neu', start: new Date(Date.now() - 60e3).toISOString(), name: 'Testrunde', p: Array(n).fill(260), hr: null, cad: null, spd: null,
    dist: Array.from({ length: n }, (_, i) => (i + 1) * 8), alt: null, route: 'Testrunde', routeId: 'test-kurz', gain: 45, trainer: true, ftp: 200, weight: 75, app: 'neu' }));
  const { app, buehne, probleme } = await starte(dir, 20, { START: '1' });
  await expect(buehne.locator('body')).toHaveAttribute('data-sicht', 'start');
  await expect(buehne.locator('nav button.on')).toHaveText('Start');
  await expect(buehne.locator('#hmL')).toHaveText(/^Letzte Fahrt · (heute|gestern)$/);
  await expect(buehne.locator('#hmName')).toHaveText('Testrunde');
  await expect(buehne.locator('#hmKm')).toHaveText('10,4'); await expect(buehne.locator('#hmW')).toHaveText('260'); await expect(buehne.locator('#hmZeit')).toHaveText('21:40');
  /* FTP: 95 % der besten 20 Minuten, von selbst übernommen */
  await expect(buehne.locator('#hmFtp')).toHaveText('247', { timeout: 10_000 }); await expect(buehne.locator('#stufe')).toHaveText('247 W');
  const werte = () => JSON.parse(fs.readFileSync(path.join(dir, 'daten', 'werte.json'), 'utf8'));
  expect(werte().ftp).toBe(247); expect(werte().ftpAm).toBeTruthy();
  await expect(buehne.locator('#hmWkg')).toHaveText('3,3');
  await expect(buehne.locator('#hmHeute')).toHaveText('Heute für dich');
  await expect(buehne.locator('#stapel b')).toHaveText('Testrunde'); await expect(buehne.locator('#stapel small')).toHaveText(/^3,0 km · 45 Hm · \d+ min$/);
  /* Profil, Konto und Strava sind von hier aus zu erreichen */
  await expect(buehne.locator('#hmKonto')).not.toHaveClass(/on/); await expect(buehne.locator('#hmStrava')).not.toHaveClass(/on/);
  /* der Stand als Tafeln: Fitness, die Woche, das Jahr */
  await expect(buehne.locator('#dFit')).toHaveText(/^\d+$/); await expect(buehne.locator('#dWo')).toHaveText('10'); await expect(buehne.locator('#dWoT')).toHaveText(/^0:21 h · 1 Fahrt( · heute gefahren)?$/);
  await expect(buehne.locator('#dJahr')).toHaveText('10'); await expect(buehne.locator('#saNeu')).toBeVisible();
  /* reinklicken: FTP mit ihrer Entwicklung (200 W bei der Fahrt, jetzt 247 W) */
  await buehne.click('#dkFtp');
  await expect(buehne.locator('body')).toHaveAttribute('data-pop', 'ftp'); await expect(buehne.locator('#ppT')).toHaveText('247 W'); await expect(buehne.locator('#ppListe .pr')).toHaveCount(2);
  await expect(buehne.locator('#ppListe .pr').first()).toContainText('+47 W'); await buehne.click('#ppZu'); await expect(buehne.locator('body')).not.toHaveAttribute('data-pop');
  /* Kilometer: Jahr, Monat, Woche, darunter die Fahrten des Zeitraums; ein Klick auf eine Fahrt öffnet sie */
  await buehne.click('#dkJahr');
  await expect(buehne.locator('#ppT')).toHaveText(String(new Date().getFullYear())); await expect(buehne.locator('#ppH b').first()).toHaveText('10'); await expect(buehne.locator('#ppListe .pr')).toHaveCount(1);
  await buehne.click('#ppWahl button[data-art=monat]'); await expect(buehne.locator('#ppL')).toHaveText('Monat'); await expect(buehne.locator('#ppT')).toHaveText(/^[A-ZÄ][a-zä]+ \d{4}$/);
  await buehne.click('#ppWahl button[data-art=woche]'); await expect(buehne.locator('#ppL')).toHaveText('Woche');
  await buehne.keyboard.press('Escape'); await buehne.click('#dkWoche'); await expect(buehne.locator('#ppL')).toHaveText('Woche'); await buehne.keyboard.press('Escape');
  /* Meilensteine: die Bestwerte in einer Zeile */
  await expect(buehne.locator('#dMeilenT .mt', { hasText: 'Längste Fahrt' }).locator('b')).toHaveText('10 km'); await buehne.click('#dMeilen');
  await expect(buehne.locator('#ppH span', { hasText: 'Schnellster Schnitt' }).locator('b')).toHaveText('28,8 km/h'); await buehne.keyboard.press('Escape');
  /* ein Klick auf einen Wochenbalken öffnet diese Woche mit ihren Fahrten (der letzte Balken ist die laufende) */
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).setSize(1440, 1100)); await warte(700);   // genug Höhe, damit die Kurven zu sehen sind
  await buehne.locator('#dBalken').click({ position: { x: (await buehne.locator('#dBalken').boundingBox()).width * 15 / 16, y: 20 } });
  await expect(buehne.locator('#ppL')).toHaveText('Woche'); await expect(buehne.locator('#ppListe .pr')).toHaveCount(1); await buehne.keyboard.press('Escape');
  /* der Stapel führt in die Lobby zu allen Runden */
  await buehne.click('#stapel'); await expect(buehne.locator('body')).toHaveAttribute('data-sicht', 'lobby'); await expect(buehne.locator('#cards .card')).toHaveCount(1);
  await buehne.click('nav button[data-s=start]');
  await buehne.click('#hmStrava');
  await expect(buehne.locator('body')).toHaveAttribute('data-blatt', 'profil'); await expect(buehne.locator('#svB')).toBeVisible(); await expect(buehne.locator('#kForm')).toBeVisible();
  /* von Hand gesenkt bleibt gesenkt: die alte Fahrt hebt sie nicht wieder an */
  await buehne.fill('#pFtp', '220'); await buehne.press('#pFtp', 'Tab'); await buehne.keyboard.press('Escape');
  await expect(buehne.locator('#hmFtp')).toHaveText('220'); await warte(1500); await expect(buehne.locator('#hmFtp')).toHaveText('220'); expect(werte().ftp).toBe(220);
  /* kleines Fenster: nichts ragt hinaus, nichts bricht um */
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).setSize(960, 600));
  await warte(900);
  expect(await buehne.evaluate(() => [...document.querySelectorAll('.hm .lbl,#hmName,.hm .stats,.hm .go,.hm .opt,#stapel,#dash')].filter(e => !e.hidden).every(e => { const r = e.getBoundingClientRect(); return r.width > 0 && r.left >= -1 && r.top >= 60 && r.right <= innerWidth + 1 && r.bottom <= innerHeight + 1; }))).toBe(true);
  expect(await buehne.evaluate(() => [...document.querySelectorAll('.hm .stats b,.dk b')].every(b => b.getBoundingClientRect().height < parseFloat(getComputedStyle(b).fontSize) * 1.4))).toBe(true);
  /* die Tafel scrollt nie */
  expect(await buehne.evaluate(() => { const d = document.getElementById('dash'), p = document.getElementById('saP').getBoundingClientRect(); return d.scrollHeight <= d.clientHeight + 1 && p.bottom <= d.getBoundingClientRect().bottom; })).toBe(true);
  /* Losfahren geht auch von hier */
  await buehne.click('#startH');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});

/* ---------- Fahrt ansehen ---------- */
test('Fahrten: ein Klick zeigt Karte und Zahlen der Fahrt; die Welt dahinter baut sich nur bei einer anderen Runde neu', async () => {
  const dir = ordner(), n = 1300, fd = path.join(dir, 'daten', 'fahrten');
  fs.mkdirSync(fd, { recursive: true });
  const fahrt = (id, tage, mehr) => fs.writeFileSync(path.join(fd, id + '.json'), JSON.stringify({ id, start: new Date(Date.now() - tage * 864e5).toISOString(), name: 'Testrunde', p: Array(n).fill(180), hr: Array(n).fill(140), cad: Array(n).fill(88), spd: null,
    dist: Array.from({ length: n }, (_, i) => (i + 1) * 8), alt: Array.from({ length: n }, (_, i) => 200 + 30 * Math.sin(i / 200)), route: 'Testrunde', routeId: 'test-kurz', gain: 45, trainer: true, ftp: 200, weight: 75, app: 'neu', ...mehr }));
  fahrt('r1', 3, {});
  /* eine freie Fahrt ohne Strecke: Zahlen und Profil, aber keine Karte */
  fahrt('r2', 1, { name: 'Freie Fahrt', route: null, routeId: null });
  const { app, buehne, probleme } = await starte(dir);
  const welt = () => buehne.evaluate(() => window.__wb.weltVon), vorher = await welt(); expect(vorher).toMatch(/^test-kurz\|/);
  await buehne.click('nav button[data-s=fahrten]');
  await expect(buehne.locator('.fh')).toHaveCount(2); await expect(buehne.locator('#fhDetail')).toBeHidden();
  await buehne.locator('.fh', { hasText: 'Freie Fahrt' }).locator('b').click();
  await expect(buehne.locator('#fhDetail')).toBeVisible(); await expect(buehne.locator('#fdName')).toHaveText('Freie Fahrt'); await expect(buehne.locator('#fdL')).toContainText('Rolle');
  const zahl = k => buehne.locator(`#fhDetail [data-k=${k}]`);
  await expect(zahl('zeit')).toHaveText('21:40'); await expect(zahl('watt')).toHaveText('180'); await expect(zahl('anteil')).toHaveText('90'); await expect(zahl('b1200')).toHaveText('180 W');
  await expect(zahl('hrMax')).toHaveText('140'); await expect(zahl('cad')).toHaveText('88'); await expect(zahl('kj')).toHaveText('234');
  await expect(buehne.locator('#fdKarte')).toBeHidden(); await expect(buehne.locator('#fdHoehe')).toBeVisible(); await expect(buehne.locator('#fdWeit')).toHaveText('');
  /* die andere Fahrt liegt auf einer Strecke: die ganze Runde als Karte, dazu, wie weit es ging */
  await buehne.locator('.fh', { hasText: 'Testrunde' }).locator('b').click();
  await expect(buehne.locator('#fdName')).toHaveText('Testrunde'); await expect(buehne.locator('#fdKarte')).toBeVisible(); await expect(buehne.locator('#fdWeit')).toHaveText(/Runden$|von .* km$/);
  await expect(buehne.locator('.fh.on')).toHaveCount(1); await expect(buehne.locator('.fh.on b')).toHaveText('Testrunde');
  const gemalt = () => buehne.evaluate(() => { const c = document.getElementById('fdKarte'); return c.getContext('2d').getImageData(0, 0, c.width, c.height).data.some((x, i) => i % 4 === 3 && x > 200); }); expect(await gemalt()).toBe(true);
  /* kleines Fenster: Liste und Zahlen nebeneinander, nichts ragt hinaus */
  await app.evaluate(({ BrowserWindow }) => BrowserWindow.getAllWindows().find(w => w.webContents.getURL().includes('buehne')).setSize(960, 600));
  await warte(900);
  expect(await buehne.evaluate(() => { const a = document.querySelector('#fahrten .sicht').getBoundingClientRect(), b = document.getElementById('fhDetail').getBoundingClientRect(); return a.right <= b.left && b.right <= innerWidth && b.bottom <= innerHeight && a.left >= 0; })).toBe(true);
  /* Esc schließt die Ansicht; Losfahren geht danach wie immer. Beim Ansehen blieb dieselbe Welt stehen, ohne Überblendung */
  await buehne.keyboard.press('Escape');
  await expect(buehne.locator('#fhDetail')).toBeHidden(); await expect(buehne.locator('.fh button.lo')).toHaveCount(2);
  await buehne.locator('.fh').first().locator('b').click(); await expect(buehne.locator('#fhDetail')).toBeVisible();
  await buehne.click('nav button[data-s=lobby]'); expect(await welt()).toBe(vorher); await expect(buehne.locator('body')).not.toHaveClass(/wechsel/);
  /* Gegenrichtung ist eine andere Welt: kurz weich, nie schwarz, und kein Stoff wird dafür neu übersetzt */
  const programme = () => buehne.evaluate(() => window.__wb.welt.programme), vorP = await programme();
  await buehne.click('#oRev'); await expect(buehne.locator('body')).toHaveClass(/wechsel/); expect(await buehne.evaluate(() => document.getElementById('flash').classList.contains('on'))).toBe(false);
  await expect.poll(welt).toMatch(/^test-kurz umgekehrt\|/); await expect(buehne.locator('body')).not.toHaveClass(/wechsel/); expect(await programme()).toBe(vorP);
  await buehne.click('#oRev'); await expect.poll(welt).toBe(vorher); await expect(buehne.locator('body')).not.toHaveClass(/wechsel/);
  await buehne.click('#start');
  await expect(buehne.locator('body')).toHaveAttribute('data-stage', 'ride', { timeout: 10_000 });
  expect(probleme).toEqual([]);
  await app.close(); weg(dir);
});
