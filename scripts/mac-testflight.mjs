/* Baut die Mac-App für TestFlight und lädt sie hoch. Aufruf:
 *   node scripts/mac-testflight.mjs          bauen, prüfen, hochladen
 *   node scripts/mac-testflight.mjs export   alles bis auf das Hochladen (fertiges Paket in dist/laden/export)
 *   node scripts/mac-testflight.mjs probe    Fassung zum Starten auf diesem Mac, abgeschottet wie die echte (eigene Kennung)
 * TestFlight nimmt nur abgeschottete Apps. Dafür gibt es Electron in einer eigenen Fassung („mas“), sie wird beim ersten
 * Mal von GitHub geladen und gegen die Prüfsumme geprüft. Rechte: build/laden.plist, Hilfsprozesse build/laden-kind.plist.
 * Braucht im Schlüsselbund „Apple Distribution“ und „3rd Party Mac Developer Installer“ (Xcode → Settings → Accounts →
 * Manage Certificates → Mac Installer Distribution), in Xcode angemeldeten Account, Team in apple/Lokal.xcconfig. */
import { execFileSync, execSync } from 'node:child_process';
import fs from 'node:fs'; import path from 'node:path';
import { createRequire } from 'node:module';
const req = createRequire(import.meta.url), was = process.argv[2] || 'hoch';
if (!['hoch', 'export', 'probe'].includes(was)) throw new Error('unbekannt: ' + was);
const PROBE = was === 'probe', ID = 'de.rueckborn.wattbuch' + (PROBE ? '.probe' : ''), NAME = PROBE ? 'Wattbuch Probe' : 'Wattbuch', AUS = path.resolve('dist/laden');
const run = (c, ...a) => execFileSync(c, a, { stdio: 'inherit' }), lies = (c, ...a) => execFileSync(c, a, { encoding: 'utf8' });
const { version } = JSON.parse(fs.readFileSync('package.json', 'utf8')), electron = req('electron/package.json').version;
const team = (/DEVELOPMENT_TEAM\s*=\s*(\w+)/.exec(fs.readFileSync('apple/Lokal.xcconfig', 'utf8')) || [])[1]; if (!team) throw new Error('Team fehlt in apple/Lokal.xcconfig');
const ids = lies('security', 'find-identity', '-v'), art = PROBE ? 'Apple Development' : 'Apple Distribution';
if (!ids.includes(art)) throw new Error('Zertifikat fehlt: ' + art);
if (!PROBE && !/3rd Party Mac Developer Installer|Mac Installer Distribution/.test(ids)) throw new Error('Zertifikat fehlt: Mac Installer Distribution (Xcode → Settings → Accounts → Manage Certificates)');
const j = new Date(), z = n => String(n).padStart(2, '0'), nummer = `${String(j.getFullYear()).slice(2)}${z(j.getMonth() + 1)}${z(j.getDate())}${z(j.getHours())}${z(j.getMinutes())}`;   // wie testflight.sh
fs.rmSync(AUS, { recursive: true, force: true }); fs.mkdirSync(AUS, { recursive: true });

/* Electron für den Store: aus dem Zwischenspeicher oder von GitHub */
const { downloadArtifact } = await import('@electron/get');
const zip = await downloadArtifact({ version: electron, platform: 'mas', arch: 'arm64', artifactName: 'electron' });
run('ditto', '-xk', zip, path.join(AUS, 'electron'));

execSync('npm run check && npm run bau', { stdio: 'inherit' });
run('npx', 'electron-builder', '--mac', '--arm64', '--dir', `-c.electronDist=${path.join(AUS, 'electron')}`, `-c.appId=${ID}`, `-c.productName=${NAME}`, `-c.directories.output=${path.join(AUS, 'bau')}`,
  `-c.mac.bundleVersion=${nummer}`, `-c.mac.extendInfo.ElectronTeamID=${team}`, '-c.mac.extendInfo.ITSAppUsesNonExemptEncryption=false');
const app = path.join(AUS, 'bau', 'mac-arm64', NAME + '.app'), rahmen = path.join(app, 'Contents', 'Frameworks');

/* Der Helfer für „beim Anmelden öffnen“ wird nicht gebraucht */
fs.rmSync(path.join(app, 'Contents', 'Library'), { recursive: true, force: true });

/* Signieren von innen nach außen; die Rechte der App tragen Team und Kennung */
const recht = path.join(AUS, 'app.plist'), kind = 'build/laden-kind.plist';
fs.writeFileSync(recht, fs.readFileSync('build/laden.plist', 'utf8').replaceAll('@TEAM@', team).replaceAll('@ID@', ID));
const signiere = (f, e) => execFileSync('codesign', ['-f', '-s', art, '--timestamp=none', ...(e ? ['--entitlements', e] : []), f], { stdio: ['ignore', 'ignore', 'inherit'] });
const alles = fs.readdirSync(rahmen, { recursive: true, withFileTypes: true }).filter(e => e.isFile()).map(e => path.join(e.parentPath, e.name));
for (const f of alles) if (f.endsWith('.dylib') || (/\/(Libraries|Helpers|Resources)\//.test(f) && fs.statSync(f).mode & 0o111)) signiere(f, /\.dylib$/.test(f) ? null : kind);
for (const f of fs.readdirSync(rahmen)) if (f.endsWith('.framework')) signiere(path.join(rahmen, f));
for (const f of fs.readdirSync(rahmen)) if (f.endsWith('.app')) signiere(path.join(rahmen, f), kind);
signiere(path.join(app, 'Contents', 'Helpers', 'wattbuch-karte'), kind);   // der Kartenhelfer erbt die Rechte der App
signiere(app, recht); run('codesign', '--verify', '--deep', '--strict', app);
if (PROBE) { console.log('Probe-Fassung:', app); process.exit(0); }

/* Als Archiv verpacken, dann übernimmt Xcode: Profil einsetzen, Paket bauen, hochladen (mit dem Account aus Xcode) */
const archiv = path.join(AUS, 'Wattbuch.xcarchive'), plist = (f, inhalt) => { fs.writeFileSync(f, JSON.stringify(inhalt)); run('plutil', '-convert', 'xml1', f); };
fs.mkdirSync(path.join(archiv, 'Products', 'Applications'), { recursive: true }); run('ditto', app, path.join(archiv, 'Products', 'Applications', NAME + '.app'));
plist(path.join(archiv, 'Info.plist'), { ArchiveVersion: 2, Name: NAME, SchemeName: NAME, ApplicationProperties: { ApplicationPath: `Applications/${NAME}.app`, Architectures: ['arm64'], CFBundleIdentifier: ID, CFBundleShortVersionString: version, CFBundleVersion: nummer, SigningIdentity: art, Team: team } });
run('plutil', '-insert', 'CreationDate', '-date', j.toISOString().replace(/\.\d+Z$/, 'Z'), path.join(archiv, 'Info.plist'));
plist(path.join(AUS, 'export.plist'), { method: 'app-store-connect', destination: was === 'hoch' ? 'upload' : 'export', signingStyle: 'automatic', teamID: team, manageAppVersionAndBuildNumber: false, uploadSymbols: false });
run('xcodebuild', '-exportArchive', '-archivePath', archiv, '-exportPath', path.join(AUS, 'export'), '-exportOptionsPlist', path.join(AUS, 'export.plist'), '-allowProvisioningUpdates');
console.log(was === 'hoch' ? `Hochgeladen: Mac Build ${nummer}` : `Paket: ${path.join(AUS, 'export')}`);
