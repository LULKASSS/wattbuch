/* Wattbuch Neu für Windows bereitstellen: setzt einen Tag auf den gepushten Stand von neubau, den Rest macht GitHub
 * (.github/workflows/neu-windows.yml: Tests auf Windows, Installer bauen, Vorab-Release, nie „Latest“).
 * npm run app:windows            → Release neu-v<Version aus package.json>
 * npm run app:windows -- probe   → nur bauen und testen, Installer als Artefakt (kein Release)
 * Rührt main, GitHub Pages und die Releases der alten App nicht an. Braucht git und gh (angemeldet). */
import { execSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const sh = c => execSync(c, { encoding: 'utf8' }).trim();
const probe = process.argv.includes('probe');
if (sh('git branch --show-current') !== 'neubau') { console.error('Nur vom Branch neubau'); process.exit(1); }
if (sh('git status --porcelain')) { console.error('Erst committen'); process.exit(1); }
sh('git fetch -q origin neubau');
if (sh('git rev-parse HEAD') !== sh('git rev-parse origin/neubau')) { console.error('Erst pushen (HEAD ≠ origin/neubau)'); process.exit(1); }
const { version } = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8'));
const d = new Date(), p = n => String(n).padStart(2, '0');
const tag = probe ? `neu-probe-${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}` : `neu-v${version}`;
if (sh(`git ls-remote --tags origin refs/tags/${tag}`)) { console.error(`${tag} gibt es schon: Version in package.json erhöhen`); process.exit(1); }
sh(`git tag ${tag}`); sh(`git push -q origin refs/tags/${tag}`);
console.log(`${tag} gepusht. GitHub testet und baut jetzt auf Windows (gh run watch).`);
if (!probe) console.log(`Danach: https://github.com/LULKASSS/wattbuch/releases/download/${tag}/Wattbuch-Neu-Setup-win-x64.exe`);
