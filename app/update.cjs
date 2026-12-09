/* Wattbuch Neu aktualisiert sich unter Windows selbst. Beim Start (nach 20 s) und alle 6 h wird die Liste der
 * GitHub-Releases gelesen; nur Tags neu-v<Version> zählen (die alte App hat ihre eigenen). Ist eins neuer als die
 * laufende Version, wird sein Installer geladen, gegen Größe und Prüfsumme von GitHub geprüft und gemeldet.
 * Eingespielt wird erst beim Beenden, still (/S), nie während einer Fahrt; Fahrten und Daten bleiben, wo sie sind.
 * Nur in der gebauten Windows-App, in Tests mit WATTBUCH_UPDATE_URL (dann ohne Einspielen). */
const { app, net } = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');
const { spawn } = require('node:child_process');

const LISTE = 'https://api.github.com/repos/LULKASSS/wattbuch/releases?per_page=30';
const DATEI = 'Wattbuch-Neu-Setup-win-x64.exe';
/* 0.10.0 > 0.9.3 */
const neuer = (a, b) => { const x = String(a).split('.').map(Number), y = String(b).split('.').map(Number); for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) > (y[i] || 0); return false; };

function createUpdate({ dir, melde = () => {}, log = () => {} }) {
  const test = process.env.WATTBUCH_UPDATE_URL;
  const an = !!test || (process.platform === 'win32' && app.isPackaged);
  let bereit = null, laeuft = false, takt = null;

  async function hole(url, art) {
    const r = await net.fetch(url, { cache: 'no-store', headers: { accept: art || 'application/vnd.github+json', 'user-agent': 'Wattbuch-Neu' } });
    if (!r.ok) throw new Error(`${r.status} bei ${url}`);
    return r;
  }
  async function pruefe() {
    if (!an || laeuft || bereit) return bereit;
    laeuft = true;
    try {
      const liste = await (await hole(test || LISTE)).json();
      const best = (Array.isArray(liste) ? liste : []).filter(r => !r.draft && /^neu-v\d+\.\d+\.\d+$/.test(r.tag_name || '') && (r.assets || []).some(a => a.name === DATEI))
        .map(r => ({ v: r.tag_name.slice(5), a: r.assets.find(a => a.name === DATEI) })).sort((x, y) => neuer(x.v, y.v) ? -1 : neuer(y.v, x.v) ? 1 : 0)[0];
      if (!best || !neuer(best.v, app.getVersion())) return null;
      const buf = Buffer.from(await (await hole(best.a.browser_download_url, 'application/octet-stream')).arrayBuffer());
      if (best.a.size && buf.length !== best.a.size) throw new Error('Download unvollständig');
      const soll = /^sha256:([0-9a-f]{64})$/.exec(best.a.digest || ''), ist = createHash('sha256').update(buf).digest('hex');
      if (soll && soll[1] !== ist) throw new Error('Prüfsumme stimmt nicht');
      fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
      const datei = path.join(dir, DATEI); fs.writeFileSync(datei, buf);
      bereit = { version: best.v, datei };
      log(`Version ${best.v} geladen, kommt beim Beenden`); melde({ version: best.v });
    } catch (e) { log('Update: ' + e.message); }
    finally { laeuft = false; }
    return bereit;
  }
  /* Beim Beenden: Installer still starten, er wartet, bis die App zu ist */
  function einspielen() {
    if (!bereit || test) return false;
    try { spawn(bereit.datei, ['/S'], { detached: true, stdio: 'ignore' }).unref(); } catch (e) { log('Update: ' + e.message); return false; }
    bereit = null; return true;
  }
  function start() { if (!an) return; setTimeout(pruefe, test ? 500 : 20000); takt = setInterval(pruefe, 6 * 3600e3); }
  return { start, pruefe, einspielen, get bereit() { return bereit; }, stop: () => clearInterval(takt) };
}

module.exports = { createUpdate, neuer };
