/* Bilder von Apples Karte für die Karte aller Draußen-Fahrten (nur Mac). Electron kennt keine Karte, darum macht sie ein kleines
 * eigenes Programm (helfer/karte.swift): Stürzt es ab, betrifft das nie die App oder eine Fahrt. Es läuft nur, solange jemand
 * eine Karte ansieht, und endet nach einer Minute Ruhe. Die Oberfläche fragt über app://wattbuch-neu/karte/bild?… und lädt
 * selbst nichts aus dem Netz. Hinaus geht nur der angesehene Ausschnitt an Apple, kein Weg und keine Fahrt. */
const { spawn } = require('node:child_process');

function createKarte({ programm, log = () => {}, ruhe = 60000, geduld = 20000 }) {
  let k = null, puffer = [], voll = 0, kopf = null, n = 0, jetzt = null, schlaf = null, stuerze = [];
  const wartet = new Map();   // Platz (Kachel, große Karte, Umgebung) → jüngste Frage; eine ältere, die noch wartet, ist überholt

  function fertig(bild) { const a = jetzt; jetzt = null; if (a) { clearTimeout(a.uhr); a.ja(bild); } weiter(); }
  function lies(d) {
    puffer.push(d); voll += d.length;
    for (;;) {
      if (!kopf) {
        const b = puffer.length === 1 ? puffer[0] : Buffer.concat(puffer), i = b.indexOf(10); puffer = [b]; if (i < 0) return;
        try { kopf = JSON.parse(b.subarray(0, i).toString('utf8')); } catch { ende('unlesbare Antwort'); return; }
        puffer = [b.subarray(i + 1)]; voll = b.length - i - 1;
      }
      const l = kopf.laenge || 0; if (voll < l) return;
      const b = puffer.length === 1 ? puffer[0] : Buffer.concat(puffer), h = kopf; kopf = null; puffer = [b.subarray(l)]; voll = b.length - l;
      if (h.fehler) log('Karte: ' + h.fehler);
      if (jetzt && h.n === jetzt.n) fertig(l ? Buffer.from(b.subarray(0, l)) : null);
      if (!voll) return;
    }
  }
  /* Der Helfer ist weg oder soll weg: Die laufende Frage bleibt ohne Bild, die nächste startet ihn neu (höchstens fünfmal in zehn Minuten) */
  function ende(grund) { const p = k; k = null; puffer = []; voll = 0; kopf = null; if (p) { stuerze.push(Date.now()); log('Kartenhelfer: ' + grund); try { p.kill(); } catch {} } fertig(null); }
  function starte() {
    stuerze = stuerze.filter(t => Date.now() - t < 600000); if (stuerze.length >= 5) return false;
    const p = k = spawn(programm, ['-AppleLanguages', '(de)'], {   // Ortsnamen auf Deutsch, auch wenn der Mac englisch eingestellt ist
      stdio: ['pipe', 'pipe', 'ignore'] });
    p.stdout.on('data', d => { if (k === p) lies(d); }); p.stdin.on('error', () => {});
    p.on('error', e => { if (k === p) ende(e.message); }); p.on('exit', c => { if (k === p) ende('beendet (' + c + ')'); });
    return true;
  }
  function weiter() {
    clearTimeout(schlaf); if (jetzt) return;
    const platz = ['gross', 'kachel', 'umgebung'].find(p => wartet.has(p));
    if (!platz) { schlaf = setTimeout(stop, ruhe); schlaf.unref(); return; }
    const a = wartet.get(platz); wartet.delete(platz);
    if (!k && !starte()) { a.ja(null); return weiter(); }
    jetzt = a; a.n = ++n; a.uhr = setTimeout(() => ende('keine Antwort'), geduld);
    k.stdin.write(JSON.stringify({ n: a.n, ...a.frage }) + '\n');
  }
  function stop() { clearTimeout(schlaf); const p = k; k = null; if (p) { p.stdin.end(); p.kill(); } if (jetzt) fertig(null); }

  /* Antwort: das JPEG, null (geht gerade nicht) oder 'alt' (eine jüngere Frage desselben Platzes kam dazwischen) */
  function bild(q) {
    const z = s => Number(q.get(s)), frage = { x: z('x'), y: z('y'), w: z('w'), h: z('h'), b: z('b'), t: z('t'), art: ['karte', 'foto'].includes(q.get('art')) ? q.get('art') : 'satellit', dunkel: q.get('dunkel') === '1' };
    const platz = ['gross', 'kachel', 'umgebung'].includes(q.get('platz')) ? q.get('platz') : 'gross';
    if (!['x', 'y', 'w', 'h', 'b', 't'].every(s => Number.isFinite(frage[s]))) return Promise.resolve(null);
    return new Promise(ja => { const alt = wartet.get(platz); if (alt) alt.ja('alt'); wartet.set(platz, { frage, ja }); weiter(); });
  }
  return { bild, stop, get laeuft() { return !!k; } };
}
module.exports = { createKarte };
