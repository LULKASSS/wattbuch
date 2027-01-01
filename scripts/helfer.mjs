/* Baut den Kartenhelfer der Mac-App (helfer/karte.swift → helfer/bau/wattbuch-karte), nur wenn sich die Quelle geändert hat.
   Woanders als am Mac passiert nichts: Dort gibt es die Karte nicht. Aufruf: node scripts/helfer.mjs */
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
const quelle = 'helfer/karte.swift', ziel = 'helfer/bau/wattbuch-karte';
if (process.platform !== 'darwin') process.exit(0);
if (fs.existsSync(ziel) && fs.statSync(ziel).mtimeMs > fs.statSync(quelle).mtimeMs) process.exit(0);
fs.mkdirSync('helfer/bau', { recursive: true });
execFileSync('xcrun', ['swiftc', '-O', '-swift-version', '5', '-target', 'arm64-apple-macos14.0', '-o', ziel, quelle], { stdio: 'inherit' });
console.log('Kartenhelfer gebaut:', ziel);
