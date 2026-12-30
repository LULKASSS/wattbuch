/* Umzug in die Fassung aus TestFlight (Wunsch von Lukas, 30.12.2026: auch die Mac-App von dort holen).
 * Apps aus dem Store laufen abgeschottet und haben einen eigenen Datenordner. Beim ersten Start holt sich die neue
 * Fassung alles aus dem Ordner der direkt installierten App: nur kopiert, dort bleibt jede Datei liegen.
 * Erst daneben kopieren, dann umbenennen: Bricht es ab, beginnt es beim nächsten Start von vorn. */
const fs = require('node:fs');
const path = require('node:path');

const dateien = d => { try { return fs.readdirSync(d, { recursive: true, withFileTypes: true }).filter(e => e.isFile()).length; } catch { return 0; } };
function umziehen(von, nach) {
  if (!von || dateien(nach) || !dateien(von)) return null;   // hier liegt schon etwas, oder es gibt nichts zu holen
  const tmp = nach + '.umzug';
  try {
    fs.rmSync(tmp, { recursive: true, force: true });
    /* Das Journal einer Fahrt, die drüben gerade läuft, bleibt drüben: Sonst läge sie hier ein zweites Mal */
    const laeuft = f => path.basename(f) === 'laufend.jsonl' && Date.now() - fs.statSync(f).mtimeMs < 120000;
    fs.cpSync(von, tmp, { recursive: true, preserveTimestamps: true, filter: f => !f.endsWith('.tmp') && !laeuft(f) });
    /* Die Kennung eines Bluetooth-Geräts vergibt das System je App: Nach dem Umzug zählt deshalb einmal auch der Name */
    const g = path.join(tmp, 'geraete.json');
    try { const x = JSON.parse(fs.readFileSync(g, 'utf8')); for (const a of Object.keys(x)) x[a] = { ...x[a], umzug: true }; fs.writeFileSync(g, JSON.stringify(x)); } catch {}
    const n = dateien(tmp);
    fs.rmSync(nach, { recursive: true, force: true }); fs.renameSync(tmp, nach);   // nach hat keine Dateien, höchstens leere Ordner
    return n;
  } catch (e) { try { fs.rmSync(tmp, { recursive: true, force: true }); } catch {} console.log('Umzug:', e.message); return null; }
}
module.exports = { umziehen };
