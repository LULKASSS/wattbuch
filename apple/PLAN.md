# Wattbuch für Apple TV und iPhone

Stand 09.12.2026. Auftrag von Lukas: die App in SwiftUI neu bauen, über TestFlight aufs eigene Apple TV bringen, daraus eine richtige iPhone-App machen.

## Ziel
- **Wofür:** dasselbe wie am Mac: aufsteigen, lostreten, die App macht den Rest. Am Fernseher passt das noch besser, weil es dort ohnehin keine Maus gibt.
- **Wer, wann:** Lukas auf der Rolle vor dem Fernseher (Apple TV), Blick aus zwei bis drei Metern, Hände am Lenker, die Fernbedienung liegt daneben. Das iPhone ist für alles ohne Rolle: Stand ansehen, Fahrten, Ziel der Saison, Strava verbinden, anmelden. Fahren kann es auch.
- **Gelungen, wenn:** Lukas den Fernseher einschaltet, lostritt und die Runde startet, ohne die Fernbedienung anzufassen; ein Sensor, der einschläft, ohne Zutun wiederkommt; die Fahrt danach am iPhone und am Mac steht.
- **Nicht gewollt:** dieselbe Liste wie in der CLAUDE.md. Dazu: keine Eingaben mit der Fernbedienung, die sich vermeiden lassen (kein Passwort am Fernseher tippen).

## Nachtrag vom 09.12.2026, abends: so will Lukas es am Fernseher
- **Die Ecke.** Am Apple TV soll Wattbuch nicht das ganze Bild füllen, sondern oben rechts über dem liegen, was Lukas gerade schaut. Rolle an: Ecke erscheint. Rolle aus: Ecke verschwindet.
- **Auch am Mac** als SwiftUI-App, alle drei Geräte arbeiten zusammen, Abgleich über iCloud.
- **Aussehen:** Die ersten Bilder sehen noch nicht aus wie die App, weil der ganze Hintergrund fehlt (die 3D-Welt). Die kommt für iPhone und Mac als eigener Schritt; am Fernseher ist die Ecke wichtiger als die Welt.

Was das technisch heißt:
- Fremde Apps überdecken darf am Apple TV niemand. Der einzige Weg ist **Bild-in-Bild**: Die Anzeige wird ein paarmal pro Sekunde als Bild gezeichnet und wie ein Video in die Bild-in-Bild-Ecke des Systems gegeben (`apple/Wattbuch/Ecke.swift`, als Probe gebaut). Solange die Ecke läuft, läuft die App weiter (Bluetooth, Aufnahme, Journal).
- **Am echten Apple TV (4K, 3. Generation, tvOS 27.3) am 09.12.2026 geprüft:** Der direkte Weg (Bilder in die Bild-in-Bild-Ecke geben) geht dort nicht, tvOS lässt Bild-in-Bild nur für einen echten Videospieler zu (von Apple im Juni 2026 bestätigt, auch wenn die Unterlagen anderes sagen). Deshalb macht die App am Fernseher aus den Bildern einen Live-Videostrom (HLS, Stücke von 1 s, `Sendung` in `Ecke.swift`), liefert ihn auf dem Gerät an sich selbst aus (127.0.0.1) und spielt ihn ab; dazu braucht tvOS eine `MPNowPlayingSession`. So startet die Ecke von selbst (das System meldet „an“). Der Preis: Die Anzeige hinkt einige Sekunden nach. Am iPhone bleibt der direkte Weg.
- **Noch offen, nur mit Blick auf den Fernseher zu klären:** Sieht man die Ecke, und wo? Bleibt sie, wenn eine andere App ein Video spielt? Hält Bluetooth dabei? Wie groß ist der Verzug wirklich (kleiner machbar mit kürzeren Stücken)? Die Ecke lässt sich nur vom Nutzer per Fernbedienung in eine andere Ecke schieben, nicht von der App. Startargument `-ecke` zeigt sie auch ohne Rolle.
- Apple sagt, Bild-in-Bild solle nur auf Wunsch des Nutzers starten; für eine Prüfung durch Apple (öffentlicher App Store, externe TestFlight-Tester) ist der Start von selbst ein Risiko, für die eigene Installation nicht.
- **Von selbst angehen, wenn die Rolle angeht, kann eine App am Apple TV nicht,** solange sie nicht geöffnet ist: Das System weckt dort keine Apps wegen Bluetooth. Erreichbar ist: Wattbuch einmal öffnen (es darf dann im Hintergrund bleiben), ab da erscheint und verschwindet die Ecke mit der Rolle. Ob das System die App im Hintergrund lange genug leben lässt, wenn gerade keine Ecke zu sehen ist, zeigt ebenfalls erst das Gerät.
- **Abgleich über iCloud (CloudKit)** statt Supabase für die Apple-Geräte: keine Anmeldung, und der Fernseher hat damit einen dauerhaften Speicher (löst Risiko 2). Supabase bleibt für die Windows-App; Lukas' bisherige Fahrten und Strecken werden einmal übernommen. Das ersetzt Entscheidung 6 und Schritt 2 unten.
- **Mac:** drittes Gerät im selben Ziel, rückt von Schritt 7 nach vorn, sobald die Welt steht.

## Rückmeldung von Lukas am Apple TV (09.12.2026, spät) und was daraus wurde
- Die Ecke steht über anderen Apps („grundsätzlich steht das Ding“). Sie war zu groß, ohne Coach und nicht schön: jetzt flacher (720 × 288, die Breite gibt das System vor), Watt in Signalfarbe mit dem Ziel des Coachs, Uhr, Einrollen/Coach, Puls, Kadenz, Steigung, dahinter das Höhenprofil. Ob die Größe so passt, muss Lukas am Fernseher sagen.
- Runden: links/rechts wählt direkt aus einer Reihe mit Vorschau, ein Klick fährt los. „Nächste Runde“ und „Richtung“ gibt es nicht mehr („Andersherum“). Vorn steht die zuletzt gefahrene Runde.
- **In der Ecke selbst lässt sich nichts bedienen:** Bild-in-Bild nimmt am Apple TV keine Eingaben an. Runde wählen geht nur in der App (aus der Ecke per TV-Taste ins Vollbild).
- Hintergrund: vorerst eine Kulisse aus dem Höhenprofil der Runde (`Kulisse`). Lukas will, dass es aussieht wie die Mac-App: Das ist die 3D-Welt (Schritt 4), sie rückt nach vorn.
- Geräte: Beim ersten Start geht das Geräte-Blatt von selbst auf, dazu ein Knopf „Geräte“. Mit echter Rolle noch nicht geprüft.
- **Seine eigenen Runden (Göttinger Hausrunde) fehlen am Apple TV,** dort liegen nur drei erzeugte. Sie kommen erst mit dem Abgleich (Schritt 2). Das ist der nächste Schritt nach der Welt oder davor, je nach Lukas.
- Wunsch: aufsteigen, lostreten, Ecke und Aufnahme starten von selbst. Geht, sobald Wattbuch am Apple TV einmal geöffnet wurde (Start beim Tritt gibt es schon). Ohne geöffnete App kann tvOS sie nicht wecken.

## Die Welt ist da (09.12.2026, nachts)
Lukas: Die Apple-Fassung sah aus wie eine alte lila App, die echte ist rot mit 3D. Ursache: Der Look der Mac-App kommt fast ganz aus der 3D-Welt, und die fehlte. Jetzt gebaut in `Wattbuch/Welt.swift` mit RealityKit (`RealityView`), Straße als `Kurve.swift` im Paket:
- Abendhimmel (Formel des Shaders am Mac), kantiges Gelände in den Farben des Macs, Straße mit Randlinien, Mittelstrichen und Leitpfosten, Leuchtlinie der Runde in der Lobby, Bäume, Fahrer aus einfachen Körpern. Kamera wie am Mac: Kreis um die Runde (überhöht), Sturzflug im Countdown, Verfolger in der Fahrt.
- **Anders als am Mac:** kein Licht und kein Nebel zur Laufzeit. Jede Fläche bekommt beim Bauen ihre fertige Farbe (Höhe, Sonne, Dunst nach Abstand zur Straße), abgelegt als ein Bildpunkt je Dreieck in einem Bild. Das Gelände entsteht einmal je Runde in drei Stufen (Band an der Straße, Gitter um die Runde, grob bis zum Horizont) statt in Kacheln, die mit der Fahrt kommen und gehen.
- Am echten Apple TV 4K (3. Generation) etwa 56 Bilder pro Sekunde in der Fahrt, Debug-Build, die Ecke lief dabei mit.
- Lobby und Fahrt-Anzeige im Aufbau des Macs: Name groß, Zahlen mit Einheit darunter, helle Pille „Losfahren“, Karten mit kleinem Profil; in der Fahrt die Werte um den Tacho, oben rechts Uhr, Coach und sein Ziel.
- **Fehlt gegenüber dem Mac:** Rivale als Geist, Tore, Sterne, Staub und Fahrtwind, Tretbewegung des Fahrers, Detailstufen, Schriften Sora und Manrope (liegen nur als woff2 vor), sehr lange Strecken sind ungeprüft (Bauzeit, Speicher). Die Höhe des Geländes ist nachgebaut, aber nicht gegen den Mac geprüft (keine Vorgaben).

## Rückmeldung vom echten Apple TV (09.12.2026, spät)
Lukas hat Rolle und Pulsgurt am Apple TV gekoppelt. Daraus:
- **Kadenz kommt von der Rolle.** Ein dritter Sensor verband sich nicht. Die Oberfläche zeigt Kadenz als da, sobald die Rolle sie liefert (`Modell.zeigt`), im Geräte-Blatt steht dann „Kommt von der Rolle“. Die Rechnung nahm sie schon vorher von der Rolle, solange kein eigener Sensor verbunden ist.
- **Geräte-Blatt** als eigenes Vollbild mit den Knöpfen der App: Im Blatt des Systems war der Knopf mit Fokus weiß auf weiß.
- **Strecke in der Lobby:** Die Leuchtlinie liegt über allem, Berge verdecken sie nicht mehr.
- **Ecke:** fünf Bilder pro Sekunde, Stücke des Videostroms eine halbe Sekunde (weniger Verzug). Hintergrundmodus `bluetooth-central` in der Info.plist: Geprüft am Gerät, dass eine laufende Fahrt im Hintergrund weiter Werte bekommt und die Ecke weiterläuft.
- **Offen:** Lukas trat los, während eine andere App vorn war, und die Ecke tat nichts. Ob die Ecke aus dem Hintergrund heraus **starten** kann (Rolle verbindet sich erst, wenn schon etwas anderes läuft), ist nicht geprüft: Das Apple TV schlief bei der Probe. Startargument `-eckespaet` fordert die Ecke erst nach 20 s an, damit lässt es sich nachstellen. Geht es nicht, muss die Ecke starten, solange die App vorn ist.

## Zweite Rückmeldung vom Apple TV (09.12.2026, nachts)
Lukas: In der App läuft die Fahrt, aber die Anzeige war zu groß und lag über dem Fahrer, Flair und Teilchen fehlten, die Farben wichen ab, der Coach ließ sich nicht verstellen, und die Ecke war schon da, solange Wattbuch selbst vorn war (die Home-Taste fragte dann erst „Close, Fullscreen, Move“). Daraus:
- **Farben wie am Mac:** Der Mac rechnet das Licht mit Tonabbildung (ACES, Belichtung 1,15), der Himmel dort kommt ohne Rückwandlung auf den Schirm und ist deshalb dunkler und satter. Beides nachgebaut (`film`, Himmel aus linearen Werten). Sterne im Himmelsbild, 150 Bäume je Feld wie am Mac.
- **Staub:** helle Punkte, die mit dem Tempo auf die Kamera zukommen, als SwiftUI-Zeichnung über der Welt (`Staub`), nicht als Teilchen in der Welt.
- **Fahrt-Anzeige** kleiner und am unteren Rand, die Kamera schaut etwas tiefer, der Fahrer steht darüber.
- **Coach verstellen:** rechts/hoch = mehr, links/runter = weniger, am Ziel oben rechts stehen − und +. Mit Coach verschiebt das sein Niveau um 5 W (Regel wie am Mac), er rechnet damit weiter. Während des Einrollens wirkt das kaum, weil das Ziel dort erst zum Niveau hinläuft: Wenn Lukas das stört, Regel in beiden Fassungen ändern. Coach aus und „Watt halten“ haben am Apple TV gerade keine Taste.
- **Ecke am Apple TV** nur noch, wenn Wattbuch nicht vorn ist: Sie startet beim Verlassen der App (`willResignActive`) und endet beim Zurückkommen. **Am Gerät nicht geprüft** (Apple TV war aus), ebenso wenig der Start aus dem Hintergrund.
- **Seen** versucht und wieder herausgenommen: In der überhöhten Lobby wurden daraus blaue Zacken. Braucht eine eigene Wasserfläche statt gefärbtem Gelände.
- **Fehlt weiter:** eigene Runden und Strava-Fahrten am Apple TV (Abgleich), Rivale als Geist, Tore, Fahrtwind, Tretbewegung.

## Die Ecke zeigt Bilder (10.12.2026, nachts, am echten Apple TV geprüft)
Lukas: Beim Verlassen der App kam die Ecke, aber es lief nichts durch. Ursachen und Lösung:
- **Das Video stand still.** Der Spieler hält bei jedem Aussetzer an (ohne „automatisch warten“ setzt er die Rate auf 0) und läuft nie von selbst weiter. Dazu war die Playlist zu kurz: Er bleibt drei Zieldauern hinter dem Live-Ende, bei sechs halben Sekunden blieb ihm kein Fenster. Jetzt 20 Stücke in der Liste und ein Wachhund: Steht der Spieler, springt er ans Live-Ende und spielt weiter. Am Gerät läuft die Zeit mit, Verzug etwa 4,5 s (näher als 3 s lässt der Spieler nicht zu).
- **Nachstellen ohne Apple TV:** `-sendung` startet den Videostrom auch im Simulator, `-eckeoben` legt die Videoschicht sichtbar oben rechts hin (beides nur Debug). Ein Kommandozeilen-Spieler am Mac taugt nicht als Probe: Er spielt gar kein HLS ab, auch kein sauberes.
- **Wann die Ecke kommt:** nur außerhalb der App. Im Hintergrund schläft die App ein, solange keine Ecke läuft, und merkt dann auch die Rolle nicht. Deshalb kommt die Ecke beim Verlassen schon, wenn eine Rolle gemerkt ist, und wartet dort („Tritt los“); Lostreten startet die Fahrt. Sie geht, wenn die Rolle nach dem Fahren ausgeht, wenn sich zehn Minuten lang keine gemeldet hat, oder beim Zurückkommen in die App. Am Gerät geprüft: verlassen → Ecke an mit laufendem Bild, zurück → Ecke aus.
- **Offen:** Ob Lukas die wartende Ecke stört, wenn er nur fernsehen will (dann Wattbuch vorher ganz schließen). Mit echter Rolle, die sich erst im Hintergrund verbindet, nicht geprüft (nur mit simulierter).

## Nachtrunde: Coach, Tiefe, Durchsicht (10.12.2026)
Lukas wollte über Nacht: was fehlt, was wirkt fehlerhaft, läuft Bild-in-Bild, wird der Coach gut gezeigt, und mehr Tiefe wie am Mac.
- **Schriften wie am Mac:** Sora (Zahlen, Namen) und Manrope (Rest) liegen als woff2 in `Wattbuch/Schrift/`, CoreText liest sie direkt, kein Umwandeln nötig. Die Schriften sind variabel; SwiftUI wählt dort keine Stärke, daher über die Namen der Stufen (`Font.sora`, `Font.manrope`).
- **Coach** oben rechts wie am Mac: Zustand (Einrollen mit Restzeit, Coach, Eigenes Ziel), sein Ziel mit − und +, darunter das Niveau („Niveau 140 W“, ändert sich mit den Tasten), dann Pillen Coach (leuchtet bernstein, solange er führt), Watt halten, Pause. **Klick auf die Fernbedienung schaltet den Coach** an und aus (Meldung „Coach · Aus · du stellst das Ziel“).
- **Tiefe:** Schatten unter allem, was über der Welt liegt, Trennstriche zwischen den Werten, Tacho auf dunkler Scheibe mit Leuchten in der Farbe der Lage, Bogen leuchtet. Ergebnis nach der Fahrt auf einer Tafel statt frei über der Straße.
- **iPhone:** Hinweise rutschen unter die Bedienleiste (lagen darüber).
- **Nicht geprüft:** Bildrate am Apple TV mit den Schatten (Gerät schlief, neue Fassung ist installiert). Ecke unverändert bis auf die Schrift.
- **Fehlt weiter** (größere Brocken): eigene Runden und Strava am Apple TV (Abgleich), Rivale als Geist, Tore, Fahrtwind, Tretbewegung, Seen, Startseite und Fahrten. Coach: Während des Einrollens ändern die Tasten nur das Niveau, das Ziel läuft erst danach darauf zu (Regel wie am Mac).

## Entscheidungen
1. **Eine App, ein Projekt, zwei Geräte.** `apple/Wattbuch.xcodeproj` hat ein Ziel für iPhone, iPad und Apple TV. Eine Kennung (`de.rueckborn.wattbuch`), ein Eintrag in App Store Connect, ein TestFlight.
2. **Die Logik wird übertragen, nicht neu erfunden.** `src/kern/` und der Takt aus `src/maschine/` sind Zeile für Zeile nach Swift gebracht (`apple/WattbuchKern`). `npm run vorgaben` lässt die TypeScript-Fassung rechnen, die Swift-Tests müssen auf dieselben Zahlen kommen. Solange es beide Apps gibt, gilt: Rechenregel ändern heißt beide ändern und die Vorgaben neu erzeugen.
3. **Die App für Mac und Windows bleibt.** Der Vater des Kumpels fährt unter Windows, dafür gibt es kein SwiftUI. Der Mac kann später dazukommen (drittes Gerät im selben Ziel), dann fällt Electron am Mac weg.
4. **Fahrwerk ohne Oberfläche.** Wie am Mac der Maschinenraum: `Fahrwerk` rechnet, die Oberfläche zeigt nur den `Zustand` und schickt `Befehl`e. Eine Fahrt hängt nie an einer Ansicht, jede Sekunde steht sofort im Journal.
5. **Wiederverbinden macht das System.** Für jedes gemerkte Gerät steht dauerhaft ein Verbindungswunsch (CoreBluetooth kennt dafür keine Frist). Das behebt die Klasse von Fehler, die am 09.12. den Trittfrequenzsensor gekostet hat.
6. **Abgleich über iCloud statt Supabase** (geändert am 10.12.2026): Die Apple-Geräte gleichen sich über den privaten Bereich von iCloud ab, niemand meldet sich an. Supabase bleibt der Mac- und Windows-App; eine Brücke zwischen beiden gibt es noch nicht.
7. **3D-Welt mit RealityKit** (läuft seit tvOS 26 auch am Fernseher). Vor dem Bau eine Probe am echten Apple TV, siehe Schritt 4.
8. **Mindestens iOS 26 und tvOS 26.** Es sind Lukas' eigene Geräte, ältere Systeme kosten nur Arbeit.

## Was steht (09.12.2026)
- `apple/WattbuchKern/` (Swift-Paket, `npm run apple:test`, 16 Tests, etwa eine Minute):
  - `WattbuchKern`: Typen, Physik, Strecke, erzeugte Runden, Aufnahme mit Auto-Pause, Start beim Tritt, Rivale, Segmente, Coach, FTP-Test, Format; `Funk.swift` (Bluetooth-Pakete, Glättung, Steuerung der Rolle, alles ohne Bluetooth testbar); `Fahrwerk.swift` (der ganze Takt einer Fahrt); `Speicher.swift` (Dateien und Journal im Format der Mac-App).
  - `WattbuchFunk`: `Geraete.swift` (CoreBluetooth: Rolle über FTMS oder Leistungsmesser, Puls, Trittfrequenz; Erstwahl, gemerkt, vergessen; Wachhund) und `Sim.swift` (simulierte Geräte, Startargument `-sim`).
- `apple/Wattbuch/` (die App): Lobby mit Runde, Höhenprofil und Geräten; Fahrt-Anzeige mit Watt in Signalfarbe, Ziel, Schnitt-Werten, Uhr, Coach, Profil mit eigener Stelle; Meldungen; Ergebnis; Geräte-Blatt. Fernbedienung: Play/Pause = Pause, links/rechts = Ziel ±, hoch = Coach, runter = Watt halten, Zurück zweimal = beenden. Am iPhone dafür eine schmale Leiste.
- Geprüft: baut für Apple TV und iPhone (Simulator und Gerät, ohne Signatur). Im iPhone-Simulator mit simulierter Rolle gefahren: Start beim Tritt, Countdown, Fahrt, hartes Beenden und Fortsetzen aus dem Journal, Ergebnis.
- **Nicht geprüft:** nichts davon lief auf einem echten Apple TV oder iPhone, nichts mit echter Rolle. Die Bluetooth-Schicht ist gegen keine echten Geräte gelaufen. Am Apple TV wurde nur gebaut, nicht gestartet (auf dem Mac fehlt der Apple-TV-Simulator).

## Noch nicht übertragen
Saison und Form (`saison.ts`, `form.ts`), Kennzahlen (`kennzahl.cjs`), Konto (`konto.cjs`), Strava (`strava.cjs`, `stravalauf.cjs`), Straße der Welt (`kurve.ts`) und die Welt selbst, Startseite, Fahrten, Rivalen, Profil, FTP von selbst. Schriften Sora und Manrope (im Repo nur als woff2, die App braucht TTF). App-Symbol.

## Schritte
Jeder Schritt endet mit etwas, das Lukas am Gerät anfassen kann.

1. **Erste Fahrt am Apple TV, mit Ecke.** Lukas: Mac und Apple TV koppeln (unten). Dann die App direkt aus Xcode aufs Apple TV, Geräte wählen, eine Runde fahren, dabei in eine andere App wechseln. Dabei klären sich die Fragen zur Ecke (Nachtrag oben), Risiko 1 (drei Geräte gleichzeitig) und ob das Wiederverbinden hält (Sensor in der Pause einschlafen lassen).
2. **Konto und Dauerhaftes.** `konto.cjs` nach Swift (Abgleich wie am Mac: erst holen, dann schicken, nie löschen). Anmelden am iPhone, Sitzung im iCloud-Schlüsselbund. Fahrt nach dem Speichern sofort ins Konto. Tests gegen nachgebautes Konto, nie gegen das echte.
3. **TestFlight.** App-Symbol (am Fernseher in Ebenen), Eintrag in App Store Connect, hochladen, intern testen. Interne Tester brauchen keine Prüfung durch Apple.
4. **Welt.** Erst eine Probe: Gelände-Kacheln, Straße und Himmel in RealityKit am echten Apple TV, Bildzeit messen. Dann `kurve.ts`, Gelände, Straße, Bäume, Fahrer, Geist, Kamera (Lobby-Kreis, Sturzflug, Verfolger). Detailstufen wie in `guete.ts`.
5. **Startseite, Fahrten, Rivalen.** `form.ts`, `saison.ts`, `kennzahl.cjs` nach Swift mit Vorgaben. Am iPhone als eigene, hochkant gedachte Oberfläche; am Fernseher die große Tafel.
6. **Strava.** Verbinden am iPhone (Anmeldung im Browser, Tausch über die Supabase-Funktion `strava-token`), Zugang im iCloud-Schlüsselbund, hochladen nach der Fahrt von dem Gerät, das gefahren ist.
7. **Mac dazu, Electron am Mac weg.** Erst wenn 1 bis 6 abgenommen sind.

## Risiken
1. **Apple TV und Zahl der Bluetooth-Geräte.** Bei anderen Rollen-Apps ist bekannt, dass ein Apple TV nur zwei Sensoren gleichzeitig hält. Ob das für Lukas' Gerät und tvOS 27 noch gilt, weiß ich nicht; Schritt 1 zeigt es. Fällt der dritte weg: Die D100 liefert die Trittfrequenz selbst mit (die App nimmt sie, solange kein eigener Sensor verbunden ist), dann reichen Rolle und Gurt.
2. **Apple TV hat keinen dauerhaften Speicher für Apps.** Dateien liegen im Zwischenspeicher, den das System bei Platzmangel räumen darf (nicht während die App läuft). Journal und Fahrt liegen deshalb dort nur, bis sie im Konto sind. Bis Schritt 2 fertig ist, kann eine am Apple TV gefahrene Fahrt verloren gehen. Am iPhone gibt es das Problem nicht.
3. **Welt am Fernseher.** RealityKit am Apple TV ist neu, und zu eigenen Shadern dort bin ich mir nicht sicher. Deshalb die Probe vor dem Bau; Ausweg wäre SceneKit (läuft sicher, wird von Apple aber nicht mehr weiterentwickelt).
4. **Welches Apple TV?** Ein 4K ab 2021 reicht bequem. Ein Apple TV HD (2015) wäre für die Welt zu schwach.

## Was nur Lukas tun kann
- **Apple-TV-Simulator laden** (einige GB): Xcode → Settings → Components → tvOS. Erst damit kann ich die App für den Fernseher starten und Bilder machen.
- **Apple TV koppeln:** am Apple TV Einstellungen → Fernbedienungen und Geräte → Fernbedienungs-App und Geräte; am Mac Xcode → Window → Devices and Simulators, Apple TV wählen, Code eingeben. Entwicklermodus am Apple TV einschalten, wenn Xcode danach fragt.
- **iPhone:** per Kabel an den Mac, Entwicklermodus einschalten (Einstellungen → Datenschutz & Sicherheit).
- **App Store Connect** (für Schritt 3): Kennung `de.rueckborn.wattbuch` und App „Wattbuch“ anlegen, mit iOS und tvOS. Ein API-Schlüssel (Benutzer und Zugriff → Integrationen), dann kann ich Hochladen als Befehl bauen. Der Schlüssel kommt nie ins Repo.

## Befehle
- `npm run apple:test` – Tests des Pakets auf dem Mac, ohne Simulator.
- `npm run vorgaben` – Vergleichszahlen aus der TypeScript-Fassung neu erzeugen (nach jeder Änderung an `src/kern/`).
- `xcodebuild -project apple/Wattbuch.xcodeproj -scheme Wattbuch -destination 'generic/platform=tvOS Simulator' build` – bauen (auch `iOS Simulator`, `tvOS`, `iOS`).
- Im Simulator mit simulierter Rolle: App mit dem Argument `-sim` starten (`xcrun simctl launch <Gerät> de.rueckborn.wattbuch -sim`). Simulierte Fahrten liegen in einem eigenen Ordner.
- Signatur: `apple/Lokal.xcconfig` mit `DEVELOPMENT_TEAM = …` (liegt nur auf dem Mac, nicht im Repo).

## Tiefe richtig verstanden, Strava (10.12.2026)
Lukas: Tiefe heißt Farben, die sich räumlich anfühlen, nicht tiefe Berge; die Berge waren zu tief. Strava einfach verbinden, ohne Rückfrage.
- **Welt:** Überhöhung in der Lobby höchstens 1,5-fach (statt 3), Sonne kräftiger und Himmelslicht schwächer (zur Sonne helle, abgewandt dunkle Flanken), über dem Bild ein warmer Dunst, der die Ferne verschluckt (wie der Nebel am Mac). Das Band neben der Straße lässt Stücke weg, die in engen Kehren über sich selbst klappen, und läuft breiter ins Gelände aus. Offen: Bei der Bergwertung stehen am Grat noch einzelne helle Streifen.
- **Daten aufs Apple TV:** Strecken, Fahrten und Werte vom Mac liegen per `devicectl device copy to` im Zwischenspeicher der App (`Library/Caches/daten/`); die Göttinger Hausrunde steht vorn. Räumt tvOS den Zwischenspeicher, sind sie weg, bis das Konto kommt.
- **Strava** (`Wattbuch/Strava.swift`): wie am Mac über die gemeinsame Strava-App und die Supabase-Funktion `strava-token`. Jede Rollenfahrt geht 15 s nach dem Speichern als TCX hoch und wird zum Virtual Ride, Fehlschläge bis viermal (vorgemerkt in `strava-offen.json`), nie mit simulierter Rolle. Der Zugang liegt im Schlüsselbund; eine `strava.json` im Datenordner wird beim Start übernommen und gelöscht. So ist das Apple TV mit dem Zugang des Macs verbunden (hinübergelegt, nicht im Repo). Risiko: Gibt Strava beim Erneuern einen neuen Refresh-Token aus, gilt der alte auf dem anderen Gerät nicht mehr; dann einmal neu verbinden.
- **Anmelden am iPhone:** Knopf „Strava“ in der Lobby (nur ohne Verbindung): Strava-Seite im In-App-Browser, Rückleitung auf `http://localhost:<port>/strava`, wo die App selbst hört. Im Simulator bis zur Strava-Seite geprüft, Anmelden selbst muss Lukas.
- Noch nicht: Strava-Routen und Draußen-Runden übernehmen, Hinweis „wird gleich hochgeladen“ mit Abbrechen, Zugang vom iPhone ans Apple TV weiterreichen.

## Ecke schneller und schmaler, Rundenwechsel flüssig (10.12.2026)
Lukas: Die Ecke hing 5 bis 6 Sekunden hinterher, sie soll weniger Platz nehmen und nur Zahlen zeigen (durchsichtig, Ziel, km, Schnitt km/h und Watt). Links/rechts in der Lobby war sehr langsam. Die App sah am Fernseher aus wie die erste Fassung.
- **Verzug, gemessen am echten Apple TV:** jetzt etwa 2 s. Er kam aus zwei Stellen: Der Kodierer des AVAssetWriter hielt rund 3 s Bilder zurück (jetzt eigener VTCompressionSession im Echtzeitmodus, jedes Bild ein Schlüsselbild, nach jedem Bild `CompleteFrames`; geschrieben wird im festen Takt alle 0,2 s), und der Spieler hält von sich aus drei Zieldauern (3 s) Abstand zum Live-Ende. Low-Latency-HLS lehnt AVPlayer ab („Server must support http2“), deshalb springt der Wachhund ans Ende des Geladenen, sobald der Spieler mehr als 1 s dahinter liegt. Die LL-Angaben in der Liste stören nicht und bleiben für den Fall, dass es später HTTP/2 gibt.
- **Ecke als Streifen** 960 × 200: Watt in Signalfarbe, Ziel (Coach), km, Ø km/h, Ø W; davor „Tritt los“ und die Runde. Durchsichtig geht nicht: Bild-in-Bild ist immer ein undurchsichtiges Videobild, die Größe gibt tvOS vor, nur das Seitenverhältnis bestimmt die App.
- **Rundenwechsel:** Jeder Wechsel las alle Fahrten neu (über 10 MB JSON) auf dem Hauptfaden. Der Speicher hält Fahrten und Werte jetzt im Speicher (neu gelesen nur, wenn sich die Zahl der Dateien ändert), und die Welt wird erst gebaut, wenn man 0,22 s auf einer Runde stehen bleibt.
- **Alter Look:** Das Aufspielen schlug fehl, solange das Apple TV schlief, ohne dass es auffiel; die Fassung von heute ist jetzt nachweislich drauf. Bei jedem Aufspielen auf „App installed“ achten.
- **App-Symbol und Top Shelf** (Wunsch von Lukas, 10.12.2026): Vorher gab es keinen Asset-Katalog, das Apple TV zeigte ein leeres Symbol. `apple/scripts/symbol.swift` zeichnet `Wattbuch/Assets.xcassets` neu (`swift apple/scripts/symbol.swift` aus dem Repo-Ordner): Apple-TV-Symbol als Bildstapel mit drei Ebenen für die Parallaxe (Abendhimmel mit Sternen, kantiges rotes Gelände mit Licht aus der Neigung jeder Fläche, Höhenprofil in Bernstein mit Fahrer-Punkt), Top Shelf normal und breit mit dem Schriftzug „Wattbuch“, iPhone-Symbol 1024 × 1024. Das Profil ist erfunden.


## TestFlight: erster Upload (10.12.2026)
- Kennung `de.rueckborn.wattbuch` und der Eintrag in App Store Connect (iOS, tvOS, macOS) sind von Lukas angelegt. Version 0.1.0 ist für Apple TV und iPhone hochgeladen (`apple/scripts/testflight.sh [tvos|ios]`, Build-Nummer aus Datum und Uhrzeit).
- Stolperstein: Xcodes Signatur aus der Apple-Cloud schreibt das „ü“ im Namen des Zertifikats zerlegt (u + Pünktchen), das Zertifikat selbst nicht. Apple lehnt den Upload dann mit „Invalid Signature“ ab. Abhilfe: ein Zertifikat „Apple Distribution“ im Schlüsselbund dieses Macs (Xcode → Einstellungen → Accounts → Manage Certificates). Liegt es dort, nimmt der Export es von selbst. Auf einem neuen Mac muss es wieder angelegt werden.
- „App Store Connect access is required“ beim Export heißt: in Xcode ab- und wieder anmelden.
- Offen: ob die Builds in TestFlight verarbeitet sind und sich am Apple TV installieren lassen; Lukas als internen Tester eintragen kann nur er.

## Die Fahrt lebt (10.12.2026)
Rückmeldung von Lukas: Der Fahrer bewegt sich nicht, die Fahrt wirkt kleinlich. Daraus:
- `Wattbuch/Fahrer.swift`: die Figur vom Mac übertragen (`src/buehne/welt/fahrer.ts`). Beine treten mit der Trittfrequenz, Räder drehen mit dem Tempo, der Oberkörper wiegt, ab 7 % aus dem Sattel. Die Figur ist als einziges beleuchtet (zwei Lichter nur für sie), alles andere trägt weiter fertige Farben.
- Rivale als Geist (durchscheinend, links daneben), sobald es einen gibt (`z.gs`); sein Tempo kommt aus seinem Weg je Takt.
- Lichtfleck auf der Straße um den Fahrer, weicher Schatten, Fahrtwind-Striche ab etwa 22 km/h, Tore am Ziel und am größten Anstieg (Fuß und Kuppe).
- Boden und Bäume am Straßenrand sind heller und wärmer eingefärbt (bis 70 m), vorher fuhr man durch Schwarz. Kamera etwas näher und tiefer (6,1 m dahinter, 2,7 m hoch).
- Die Schräglage in der Kurve war verkehrt herum (nach außen), jetzt nach innen.
- Geprüft: Apple-TV-Simulator mit simulierter Rolle, 60 Bilder/s; auf dem echten Apple TV installiert, dort noch nicht angesehen.

## Neuer Zuschnitt: wer was kann (Wunsch von Lukas, 10.12.2026)
- **Apple TV = fahren.** Umziehen, aufsteigen, lostreten: Es startet eine freie Fahrt, der Coach führt, am Ende läuft ohnehin nur die Ecke. Wer eine Strecke wählt, fährt sie ohne Coach (in der Fahrt jederzeit zuschaltbar: Klick). Der FTP-Test steht in derselben Reihe.
- **iPhone = kein Fahren.** Nur Werte, Fahrten ansehen und auswerten, Strecken, Verbindungen (Strava). Noch nicht gebaut: Die Fahr-Ansicht ist am iPhone noch da.
- **Mac = beides.** Wie das iPhone, dazu fahren.
- Dafür müssen die Fahrten vom Apple TV aufs iPhone kommen: ohne Abgleich (Konto oder iCloud) sieht das iPhone nichts. Das ist der nächste große Schritt.

Gebaut am 10.12.2026 (nur Apple, die Mac-App aus Electron kennt das nicht):
- Freie Fahrt: Strecke `frei` (`freibahn()`, flach, Weg einer erzeugten Runde, `frei: true`). Das Fahrwerk lässt sie nie enden, die Stelle auf der Bahn wiederholt sich (`ort`), die Fahrt heißt „Freie Fahrt“ und gehört zu keiner Strecke. Niveau des Coachs wie für eine Stunde.
- `Befehl.wahl` und `.start` tragen `coach` (Vorgabe an); die Lobby schickt bei einer Runde `coach: false`.
- Lobby: Reihe aus „Freie Fahrt“ (vorn, im Fokus), den Runden, „FTP-Test“. Lostreten startet, was gewählt ist.
- Ende ohne Knopf (`Modell.takt`): nach 10 min Auto-Pause endet die Fahrt, 5 min danach steht wieder die Lobby.
- Geprüft: Swift-Tests (18), Apple-TV-Simulator mit simulierter Rolle. Nicht geprüft: FTP-Test am Gerät, das Ende nach 10 min, alles mit echter Rolle.

## Abgleich über iCloud (10.12.2026)
- `WattbuchKern/Abgleich.swift` (actor, mit Test gegen eine nachgebaute Wolke): gleicht `fahrten/*.json`, `strecken/*.json` und `werte.json` ab. Erst holen, dann schicken. Fahrten und Strecken ändern sich nie; bei den Werten gewinnt die letzte Änderung; Gelöschtes bleibt in der Wolke als gelöscht markiert und kommt nirgends wieder. Was nur einem Gerät gehört (Journal, gemerkte Bluetooth-Geräte, Warteschlange für Strava), bleibt dort. Merker in `abgleich.json`.
- `Wattbuch/ICloud.swift`: CloudKit, Behälter `iCloud.de.rueckborn.wattbuch`, eigene Zone „Wattbuch“, ein Satz je Datei (Typ `Datei`, Felder `datei`, `weg`, verschlüsselt `geheim`). Geholt wird über die Änderungsmarke der Zone, Suchfelder braucht es nicht.
- Der Strava-Zugang geht als Geheimes (`geheim/strava`, verschlüsselt) mit: Anmelden am iPhone, das Apple TV bekommt ihn; nach jedem Erneuern geht der neue Stand hoch, der jüngere gewinnt.
- Wann: beim Start, nach jeder gespeicherten Fahrt, in der Lobby alle fünf Minuten. Nie mit simulierter Rolle und nie im Simulator.
- Geprüft am 10.12.2026 mit echten Geräten: Apple TV hat 159 Sätze geschickt, das iPhone 153 Dateien und den Strava-Zugang geholt (direkt aufgespielte Fassung, Entwicklungsbereich von iCloud).
- **Offen, nur Lukas:** Für TestFlight braucht iCloud das Schema im Produktionsbereich: CloudKit Console → Behälter `iCloud.de.rueckborn.wattbuch` → „Deploy Schema Changes…“. Vorher scheitert der Abgleich der TestFlight-Fassung. Entwicklungs- und Produktionsbereich sind getrennt: Direkt aufgespielt und TestFlight sehen einander nicht.
- Offen: laufende Fahrt am Apple TV liegt weiter nur im Zwischenspeicher, bis sie gespeichert und abgeglichen ist.

## iPhone ohne Fahren (10.12.2026)
- Am iPhone und iPad wird nicht gefahren (`Modell.faehrt`, nur am Apple TV wahr; Startargument `-fahren` zeigt dort die alte Bühne zum Prüfen). Das iPhone sucht keine Rolle (es nähme sie dem Fernseher weg), setzt kein Journal fort und zeigt keine Ecke. Nur Hochformat.
- `Wattbuch/Handy.swift`: vier Seiten. **Stand** (letzte Fahrt, Fitness mit Form, km der Woche, FTP, km des Jahres, Fitness als Kurve über zwölf Wochen, km je Woche als Balken, Serie, Bestwerte), **Fahrten** (nach Monat; eine Fahrt mit Kennzahlen, Leistung und Höhe als Kurve, Bestwerten als Balken; löschen in zwei Tipps), **Strecken** (Profil, km, Höhenmeter, Zahl der Fahrten, Bestzeit; entfernen in zwei Tipps), **Profil** (FTP und Gewicht mit − und +, Strava verbinden, Stand von iCloud). Zum Auffrischen ziehen oder die App öffnen: dann wird abgeglichen.
- `WattbuchKern/Kennzahl.swift`: gewichtete Leistung, Punkte, bester Schnitt, Fahrt kurz und im Detail (aus `app/kennzahl.cjs`), Fitness, Ermüdung, Form, Woche, Serie, Bestwerte (aus `src/kern/form.ts`). Beide Fassungen rechnen dieselben erfundenen Fahrten (`npm run vorgaben`, Teile `kennzahl` und `form`).
- Löschen geht über den Abgleich: hier weg, in iCloud als gelöscht markiert, am Apple TV verschwindet es beim nächsten Abgleich. Bei Strava bleibt die Fahrt.
- Geprüft: alle vier Seiten im iPhone-Simulator mit erfundenen Fahrten (`-sim -beispiel`); auf dem echten iPhone aufgespielt, Abgleich läuft, 148 Fahrten und 10 Strecken liegen dort. Die Seiten auf dem echten iPhone hat nur Lukas gesehen.
- Offen: Strecken aus Strava holen, Saison, FTP von selbst anheben, Meilensteine; der Stand kennt nur Fahrten, die in iCloud liegen (nichts aus Supabase, keine Draußen-Fahrten aus Strava). Der Mac als drittes Gerät.

## Strava-Routen am iPhone (10.12.2026)
- `WattbuchKern/StravaRouten.swift` (mit Test, erfundene Antworten): welche eigenen Rad-Routen geholt werden (markierte zuerst, dann die jüngsten, zusammen höchstens 20, 1 bis 300 km, gelöschte nicht wieder) und wie aus Stravas Punkten eine Strecke `sx<Routen-ID>` wird (`ausPunkten`). Regeln wie `app/stravalauf.cjs`.
- `Strava.routen` holt Liste und Punkte, `Modell.holeRouten`: nur am iPhone, höchstens einmal am Tag, beim Ziehen frühestens nach einer Minute, nach einem Fehlschlag in einer Stunde wieder; nie mit simulierter Rolle. Neue Strecken gehen über iCloud zum Apple TV. Am iPhone entfernte `sx`-Strecken stehen in `strava-routen.json` und kommen nicht wieder.
- Am echten iPhone geprüft (10.12.2026): Erst lehnte Strava jeden Abruf ab (403 „Application Status Inactive“, das Abo der Strava-App war abgelaufen; Lukas hat es erneuert), danach kamen 5 Routen an und gingen über iCloud weiter. Startargument `-routen` holt sofort statt einmal am Tag.
- Die Freigabe am iPhone lautet `read,activity:write,activity:read_all`, ohne `read_all`: Private Routen blieben auch bei laufender App außen vor, bis neu verbunden und der Haken gesetzt ist. Trennen gibt es in der Apple-App noch nicht.
- Offen: die meistgefahrenen Draußen-Runden (`sf…`) wie am Mac.

## Ecke blieb schwarz (10.12.2026)
- Lukas: Am Apple TV wurde aufgezeichnet, die Ecke war aber schwarz. Die App lief dort seit Stunden. Im Simulator ließ es sich nicht nachstellen (normal und optimiert gebaut läuft der Strom).
- Vermutung, nicht belegt: Nach langem Schlaf im Hintergrund reißt der Strom ab (Kodierer weg, Lauscher weg oder der Spieler gibt auf), und nichts setzte ihn neu auf.
- Neu in `Ecke.swift`: `wache()` (drei Sekunden kein neues Stück → Sendung von vorn mit neuem Kodierer und Schreiber; Spieler gescheitert oder vier Sekunden ohne Fortschritt → Strom frisch abspielen; höchstens alle fünf Sekunden), der Lauscher kommt nach einem Ausfall wieder. Probe im Simulator: `-sendung -eckeoben -eckestoer` (von Sekunde 15 bis 40 kommt kein Bild; danach läuft die Ecke wieder).
- Offen: am echten Apple TV bestätigen, dass das Schwarzbild damit weg ist.

## Ende der Fahrt (Wunsch von Lukas, 10.12.2026)
- „Weiter“ tat beim Klick nichts (der Fokus liegt auf der ganzen Ansicht, nicht auf dem Knopf). Jetzt: links/rechts wählt zwischen „Weiter“ und „Nicht speichern“, der Klick löst aus, Zurück geht weiter wie bisher.
- „Nicht speichern“ in zwei Klicks (`Modell.verwirf`): Fahrt weg, über den Abgleich auch auf den anderen Geräten, nicht zu Strava.
- Unter zwei Minuten ist es keine Fahrt (`Fahrwerk.mindestens`, auch beim Retten aus dem Journal): nicht gespeichert, Hinweis „Unter 2 Minuten: nicht gespeichert“. Eine ganz gefahrene Runde zählt immer. Die Mac-App hat weiter 10 s.
- Strava bekommt eine Fahrt erst, wenn das Ergebnis weggedrückt ist (`Strava.gibFrei`), sonst nach sechs Minuten.
- Im tvOS-Simulator geprüft: Kurzfahrt, beide Knöpfe, verwerfen. Am echten Apple TV noch nicht.

## Strava-Fahrten am iPhone (Wunsch von Lukas, 10.12.2026)
- Neue Radfahrten aus Strava kommen als `sv<ID>` (`WattbuchKern/StravaFahrten.swift`, `Strava.fahrten`, `Modell.holeFahrten`): nur am iPhone, stündlich und beim Ziehen, höchstens 40 je Lauf, ab einem Tag vor der jüngsten schon gesehenen Aktivität. Was Wattbuch selbst hochgeladen hat (external_id `wattbuch-` oder Start höchstens zehn Minuten neben einer eigenen Fahrt), unter fünf Minuten Bewegung und Gelöschtes kommen nicht.
- Am echten iPhone geprüft: 1 Fahrt geholt und an iCloud geschickt. Anders als am Mac auch über die gemeinsame Strava-App.

## Weicher Start, Ziel an der Wattzahl, Ecke (Wunsch von Lukas, 10.12.2026)
- Die Rolle war beim Lostreten sofort zu schwer. `Fahrwerk`: Mit „Watt halten“ verlangt sie nach Start und Pause erst die Hälfte und steigt in 15 s aufs Ziel (`anlaufS`); unter 60 Umdrehungen gibt sie im selben Maß nach (bis zur Hälfte). Nie unter 60 W, nicht im FTP-Test. Die Anzeige zeigt das volle Ziel. Nur in Swift, die Mac-App regelt wie bisher. Mit echter Rolle nicht geprüft.
- Fahrt-Anzeige: Das Ziel steht im Tacho direkt unter der Wattzahl („Coach 185 W“, bernstein), oben rechts nur noch Uhr, Niveau und Schalter.
- Ecke: links Watt, daran das Ziel, rechts ein Viereck aus km, km/h (aktuell), Ø W und Steigung.

## Ecke rund und halb durchsichtig (Versuch, Wunsch von Lukas, 10.12.2026)
- Der Videostrom der Ecke ist jetzt HEVC mit Alphakanal (`Sendung.durchsichtig`), das Bild hat runde Ecken und einen halb durchsichtigen Hintergrund. Scheitert Kodierer, Schreiber oder Spieler daran, geht es von selbst deckend mit H.264 weiter wie zuvor; `-eckedeckend` erzwang das (seit 13.12.2026 ist deckend die Vorgabe, siehe unten).
- Simulator (`-sendung -eckeoben`): die Welt scheint durch, Ecken rund. Echtes Apple TV: Kodierer, Strom und Spieler laufen damit, Verzug wie vorher (2,2 s).
- Offen, sieht nur Lukas: ob das Bild-in-Bild-Fenster des Systems die Durchsicht zeigt oder schwarz hinterlegt. Bei Schwarz zurück auf deckend.

## Powermeter am Apple TV (Wunsch von Lukas, 13.12.2026)
- Lukas hat ein Powermeter und will die Watt ab jetzt darüber messen. Das Apple TV hält zwei Geräte: Rolle + Powermeter, der Pulsgurt fällt dann weg (für Lukas in Ordnung).
- Neue Geräteart `leistung` („Powermeter“, Cycling Power 0x1818 ohne FTMS). Im Geräte-Blatt eine eigene Zeile, in der Lobby erst, wenn eins gemerkt ist. Ein Gerät, das schon für etwas anderes gemerkt ist, steht nicht noch einmal zur Wahl.
- `Messpuffer`: Ist das Powermeter verbunden, zählen seine Watt (Anzeige, Aufnahme, Start); die der Rolle nur noch für den Abgleich. Kadenz: eigener Sensor vor Powermeter vor Rolle, je nachdem, wer in den letzten 3 s geliefert hat. Fällt das Powermeter weg, zählt wieder die Rolle. Wachhund auch fürs Powermeter.
- Abgleich bei „Watt halten“: Die Rolle regelt nach ihrer eigenen Messung. Das Verhältnis Rolle/Powermeter (nur wenn beide ≥ 80 W, über etwa eine halbe Minute, höchstens ±15 %) verschiebt das Ziel, das sie bekommt, damit das Powermeter das Ziel zeigt (`ergFuer`). Test `powermeterVorRolle`.
- Nur in Swift; die Mac-App kennt kein Powermeter. Mit echtem Powermeter nicht geprüft.

## Coach mit Wechseln (Wunsch von Lukas, 13.12.2026)
- Lukas: Der Coach fühlte sich nicht gut an, die Rolle blieb auf einer Zahl stehen (freie Fahrt ist flach, der Coach änderte sein Ziel nur an Steigungen). Er wollte mehr, weniger und so weiter, auch bei 15 Minuten. Er wusste, dass das an die alte Regel „keine Intervall-Workouts“ stößt, und hat es trotzdem gewollt: kein festes Programm, sondern Wechsel, die jede Fahrt neu gewürfelt werden.
- `WattbuchKern/Wechsel.swift`: Antritt (20–30 s, +30 %), Tempo (+12 %), Treppe (drei Stufen +6/+12/+18 %), jeweils danach Locker (−20 %), dazwischen das Niveau. Nie zweimal dieselbe Art hintereinander; Runden unter 25 min und die freie Fahrt mit kurzen Stücken und Abständen; 90 s vor dem Ende Ruhe.
- `Fahrwerk`: Wechsel gelten nur mit Coach, nicht beim Einrollen, nicht am Berg (dort die Rechnung des Coachs), nicht im FTP-Test. 10 s vorher entscheidet sich, ob ein Stück kommt (nicht am Berg, Reserve ≥ 35 %), Hinweis „Gleich · Antritt“, zu Beginn groß der Name, zum Locker ein Hinweis. In der letzten Minute einer Runde ab 8 min Endspurt (+15 %). Höchstens 125 % der FTP.
- Anzeige: oben rechts statt „Coach“ der Wechsel mit Restzeit („Gleich Tempo · 0:08“, „Tempo · 1:42“), am Tacho und in der Ecke sein Name über dem Ziel.
- Nur in Swift, die Mac-App hat das nicht. Tests `wechselGebenDemCoachLeben`, `endspurtInDerLetztenMinute`. Mit echter Rolle nicht gefahren.

## Ecke wieder deckend (13.12.2026)
- Lukas: Bild-in-Bild geht nicht an. Mit der Durchsicht (HEVC mit Alphakanal) kam die Ecke seitdem nicht mehr; deckend mit H.264 lief sie vorher. Deckend ist wieder die Vorgabe, `-eckedurchsicht` probiert die Durchsicht. Ob das die Ursache war, zeigt erst das Apple TV.

## Geräte nach dem Update nicht erkannt (13.12.2026)
- Lukas: Nach dem TestFlight-Update erkannte das Apple TV weder Rolle noch Powermeter, und ein Weg zu den Geräten war nicht zu sehen (er lag oben rechts in der Geräte-Leiste und ganz hinten in der Rundenreihe).
- Vermutete Ursache: Die Kennung eines Bluetooth-Geräts vergibt das System; nach der Installation über TestFlight statt Xcode kann sie eine andere sein. Die App suchte dann die alte Kennung, und weil die Rolle als gemerkt galt, ging das Blatt nicht von selbst auf. Jetzt wird ein gemerktes Gerät auch an seinem Namen wiedererkannt und die neue Kennung gemerkt.
- Lobby: Ist die Rolle nicht verbunden, steht neben „Losfahren“ „Rolle verbinden“ statt „oder einfach lostreten“.

## iPhone als Hub (Wunsch von Lukas, 13.12.2026)
- Lukas: Die iPhone-App sah hingeklatscht aus und konnte zu wenig. Er will dort seinen Fortschritt sehen und einstellen: Wattverläufe auf seinen Strecken, Meilensteine, die letzten zwei Fahrten, Fitness, km in der Saison, die Saison einstellen, den Coach anpassen.
- Oberfläche ganz neu (`Wattbuch/Handy.swift` Rahmen und Bausteine, `HandyHeute.swift`, `HandySeiten.swift`, `HandyProfil.swift`), in den Farben der Welt (Weinrot, Abendhimmel mit kantigen Bergkämmen) statt kühlem Lila. Fünf Seiten:
  - **Heute:** im Himmel die Fahrt für heute aus der Saison (Art, Minuten, Watt; „Frei“, „Geschafft“ grün) und die Woche als sieben Felder; ohne Saison km der Woche und „Saison starten“. Darunter die Saison (FTP jetzt → Ziel, km, Fahrten und Stunden in der Saison, Wochenziel), die letzten zwei Fahrten mit kleiner Leistungskurve, Fitness, FTP, km, Serie, die letzten drei Meilensteine.
  - **Verlauf:** Fitness mit Ermüdung und Form (6 Wochen, 3 Monate, 1 Jahr), Kilometer nach Woche, Monat, Jahr (Balken antippen), FTP als Treppe, Bestwerte, Meilensteine.
  - **Fahrten:** Liste nach Monat mit kleiner Kurve, Filter Rolle/Draußen. Eine Fahrt: Kennzahlen, Leistung über der Zeit, Leistung über dem Profil ihrer Strecke, Zeit in sechs Zonen, Bestwerte, Löschen.
  - **Strecken:** Eine Strecke zeigt die Leistung der besten und der letzten Fahrt über dem Höhenprofil, die Anstiege mit Bestzeit und alle Versuche (schnellster zuerst).
  - **Profil:** FTP, Gewicht, Zonen; Coach; Saison; Strava und iCloud.
- **Saison** (`WattbuchKern/Saison.swift`, aus `src/kern/saison.ts` und dem Rest von `form.ts`; Vorgaben Teil `saison`): Ziel-FTP oder lange Tour bis zu einem Tag, Fahrten je Woche und Minuten je Fahrt, Schätzung rechnet mit. Liegt als `saison.json` im Format der Mac-App im Datenordner und geht über iCloud mit (wer zuletzt ändert, gewinnt; „beenden“ schreibt eine leere Datei, damit auch das Ende ankommt). Seite Saison: alle Wochen als Balken (Soll und Ist), die Tage der gewählten Woche.
- **Am Apple TV** gibt die Saison dem Coach die Leistung des Tages vor (Niveau und Deckel wie am Mac), die Lobby zeigt „Coach · heute Grundlage“ und das Niveau, mit dem es losgeht.
- **Coach nach Geschmack** (in `werte.json`, nur Apple): `coachMal` (Niveau 15 % milder bis 15 % strenger), `wechsel` (aus, normal, oft = halbe Abstände), `wechselOhne` (Antritt, Tempo, Treppe einzeln abwählen, eine Art bleibt), `endspurt`; dazu „Watt halten“ und Steigungsstärke. Gilt am Apple TV ab der nächsten Fahrt.
- **FTP von selbst** am iPhone wie am Mac (`ftpHinweis`, 95 % der besten 20 Minuten der letzten sechs Wochen, mindestens 3 W mehr).
- Geprüft: Swift-Tests (29, Saison rechnet wie die TypeScript-Fassung), alle Seiten im iPhone-Simulator mit erfundenen Fahrten (`-sim -beispiel`, ohne Ziel mit `-ohnesaison`), Ziel geändert und Plan rechnet neu; Apple TV baut. **Nicht geprüft:** am echten iPhone mit echten Fahrten, der Weg der Saison und der Coach-Einstellungen über iCloud zum echten Apple TV, eine Fahrt mit geändertem Coach.
- Offen: Runde des Tages (Teilrunde, erzeugte Runde) und FTP-Test als Tag der Saison am Apple TV von selbst vorn; Mitteilungen; Widgets.
- TestFlight 13.12.2026: iPhone (Build 2612132059) und Apple TV (Build 2612132101) mit dem Hub hochgeladen. Der Upload fürs Apple TV scheiterte erst mit „App Store Connect access … is required“, obwohl der fürs iPhone eine Minute vorher durchging; geholfen hat wieder nur, den Account in Xcode zu entfernen und neu anzulegen. Offen: ob beide Builds verarbeitet sind und ob der Abgleich von Saison und Coach in der TestFlight-Fassung läuft.

## Leistungskurve und Fahrertyp am iPhone (Wunsch von Lukas, 13.12.2026)
- Seite Verlauf, unter der FTP: bester Schnitt je Dauer (15 s, 30 s, 1, 2, 5, 10, 20 min, 1 h) der letzten 90 Tage, gestrichelt dahinter das Beste überhaupt; grüne Punkte, wo die 90 Tage das Beste überhaupt sind. Antippen wählt eine Dauer und zeigt Watt, W/kg und den Bestwert.
- Darüber der Typ (Sprinter, Puncheur, Kletterer, Zeitfahrer oder Allrounder), die Stärke und „Luft nach oben“. Gerechnet in `WattbuchKern/Kennzahl.swift` (`bestesJe`, `leistungskurve`, `fahrertyp`, nur Apple): eigene Kurve durch FTP, verglichen mit einer üblichen Form (Faustwerte `FORM`), in vier Bereichen; unter 8 % Spanne Allrounder. Kürzer als 15 s nicht, weil die Rolle ohne Powermeter zu träge misst. Die Werte je Fahrt stehen in `FahrtKurz.bestes`, werden beim Laden ausgerechnet, nichts gespeichert.
- Gezählt wird, was gefahren wurde: Wer mit „Watt halten“ nie voll fährt, sieht dort eine Lücke, die vielleicht keine ist.
- Geprüft: Swift-Tests (`LeistungTests.swift`), im iPhone-Simulator mit erfundenen Fahrten (`-sim -beispiel`), Apple TV baut. **Nicht geprüft:** mit echten Fahrten von Lukas.
- Nächster Schritt, falls gewollt: Der Coach am Apple TV würfelt die Wechsel öfter in den Bereich „Luft nach oben“.

## Coach geht stückweise zurück (Rückmeldung von Lukas nach seinen ersten Fahrten, 13.12.2026)
- Lukas mag den Coach, nach dem harten Treten fiel ihm das Ziel aber zu abrupt. Jetzt: Fällt das Ziel auf einmal um mehr als 8 % der Grundleistung (Ende von Antritt, Tempo, Treppe, Endspurt, hinter der Kuppe eines Anstiegs), geht es in drei Stufen zu je 8 s hinunter (`Fahrwerk.stufig`, nur Apple). Nach oben und bei kleinen Änderungen sofort.
- Geprüft: Swift-Tests (größter Fall in einer Sekunde höchstens 18 % der Grundleistung, Stufen dazwischen), Apple TV baut. **Nicht gefahren**, und noch nicht aufs Apple TV gespielt.
- Am 13.12.2026 als Build 2612132302 für Apple TV und iPhone zu TestFlight hochgeladen (mit Leistungskurve und stufenweisem Zurückgehen).

## Vier Geräte gemerkt, Powermeter „wird gesucht“ (15.12.2026)
- Lukas: Am Apple TV stehen vier Geräte, das Powermeter blieb auf „wird gesucht“, obwohl es an war. Der Weg zu den Geräten lag immer noch ganz rechts (am Ende der Rundenreihe und oben rechts), und im Geräte-Blatt kam er von „Fertig“ nicht hoch zu „Vergessen“.
- Vermutete Ursache: Das Apple TV hält nur zwei Bluetooth-Geräte. Für alle vier gemerkten stand ein Verbindungswunsch, Gurt oder Kadenzsensor nahmen den Platz. Jetzt bekommen nur die ersten zwei in der Reihe Rolle, Powermeter, Puls, Kadenz einen Wunsch (`Geraete.dran`, `platz` = 2 nur am Apple TV), die übrigen ruhen („ruht · nur zwei gleichzeitig“) und rücken nach, wenn eins vergessen wird. Test `zweiPlaetzeRolleUndPowermeterZuerst`.
- Lobby: Die Geräte (Punkte je Gerät) sind ein Knopf direkt rechts neben „Losfahren“; oben rechts und am Ende der Rundenreihe gibt es sie nicht mehr. Ohne gemerkte Rolle steht dort „Rolle verbinden“.
- Geräte-Blatt: jede Zeile ist eine eigene Fokus-Sektion über die ganze Breite, damit „Vergessen“ rechts von „Fertig“ links unten erreichbar ist.
- Lukas danach: Rolle und Powermeter verbinden sich nicht gleichzeitig. Zweite Ursache: Ein Powermeter schweigt im Stand, der Wachhund trennte es alle 12 s, in der Lücke nahm ein anderes Gerät den Platz. Jetzt gilt das Powermeter nur als stumm, wenn die Rolle derweil Tritt misst (`Messpuffer.rolleTritt`, im Test `powermeterVorRolle`).
- Geprüft: Swift-Tests, Lobby im Apple-TV-Simulator (`-sim`). **Nicht geprüft:** mit echten Geräten; das Blatt mit gemerkten Geräten lässt sich im Simulator nicht zeigen.
- Am 15.12.2026 als Build für das Apple TV zu TestFlight hochgeladen (zwei Plätze, Wachhund, Geräte neben „Losfahren“). Vorher wieder „App Store Connect access … is required“, geholfen hat, das Konto in Xcode neu anzumelden.

## iPhone als Werkzeug zum Auswerten, Garmin (Wunsch von Lukas, 22.12.2026)
- Lukas: Garmin-Konto anbinden, weil dort viel mehr steht als bei Strava, und die iPhone-App zu einem richtigen Analyse-Werkzeug machen: alle Werte, Leistungskurven, ein Dashboard, Einzelheiten beim Hineingehen.
- **Weg zu Garmin:** die persönliche Schnittstelle von Garmin Connect (seit Oktober 2026, kostenlos, nur für die eigenen Daten). Der Nutzer legt den Schlüssel selbst bei Garmin an (`connect.garmin.com/app/settings/personalApiToken`, höchstens ein Jahr gültig, nur einer zugleich) und setzt ihn in der App ein. Kein nachgebautes Anmelden, kein Passwort. Aus dem Schlüssel wird ein Zugang für 24 Stunden (`WattbuchKern/Garmin.swift`, `GarminAbruf`).
- Der Schlüssel liegt im Schlüsselbund nur dieses iPhones, die Werte in `garmin.json`; der Schlüssel geht **nicht** über iCloud, Tageswerte und Radfahrten seit dem 31.12.2026 verschlüsselt ans Apple TV (Abschnitt unten). Geholt wird beim Öffnen (höchstens alle 30 min) und beim Ziehen, erst das Neue, dann ein Jahr zurück in Stücken von 28 Tagen. Bremst Garmin (429), eine Stunde Pause. Nie mit simulierter Rolle.
- Was kommt: Schlaf mit Phasen und Note, HRV mit Bereich, Ruhepuls, Body Battery, Stress, VO2max, Gewicht, Atmung, Schritte; je Fahrt Trainingseffekt, Trainingslast, Body Battery, Pulszonen, links/rechts. Trainingsbereitschaft, Trainingsstatus und FTP gibt die Schnittstelle nicht heraus, Sekundenwerte nur als FIT-Datei (nicht gebaut, die kommen von Rolle und Strava).
- Radfahrten, die es nur bei Garmin gibt, stehen als `ga<ID>` in Listen und Auswertung (`Modell.alle`), werden aber nie als eigene Fahrten gespeichert. Plan, Saison und FTP rechnen weiter nur mit `Modell.fahrten`, sonst käme am Apple TV etwas anderes heraus.
- **Seiten:** Heute (Dashboard: Tag und Bereitschaft, „Fällt auf“, jeder Wert als Kachel, letzte Fahrten, Saison, Kalender), Analyse (ein Zeitraum für alles: Belastung, Leistungskurve, Intensität, Watt je Herzschlag, Umfang, FTP, Bestwerte), Körper (Garmin), Fahrten (mit Strecken als zweiter Liste), Profil. Eine Fahrt zeigt Leistung, Puls, Kadenz, Reserve und Höhe übereinander, ein Finger fährt alle ab, beste Stücke leuchten auf. Dateien `HandyAnalyse`, `HandyKoerper`, `HandyFahrt`, `HandyDiagramm`.
- **Regeln** (`WattbuchKern/Analyse.swift`, eigene Faustregeln): Bereitschaft 0 bis 100 aus HRV gegen den eigenen Bereich 35 %, Schlaf 30 %, Form 20 %, Ruhepuls 15 % (ab 75 bereit, ab 50 mittel). Dauerleistung und Reserve aus den Bestwerten von 2 bis 20 min. Watt je Herzschlag = gewichtete Leistung durch Puls, ab 20 min.
- Nebenbei behoben: Die iPhone-Fassung ließ sich seit dem 15.12.2026 nicht mehr bauen (`focusSection` gibt es nur auf tvOS).
- Ansehen: `-sim -beispiel`, dazu `-ohnegarmin`, `-seite 0…4`, `-weg kurve|belastung|effizienz|bereit|hrv|schlaf|…|<Fahrt>`.
- Geprüft: Swift-Tests gegen ein nachgebautes Garmin, alle Seiten im iPhone-Simulator mit erfundenen Werten. **Nicht geprüft:** ein echter Schlüssel und echte Antworten von Garmin (Namen der Felder stammen aus der Beschreibung der Schnittstelle, die Schlafnote `overall` und die Namen der Radarten sind angenommen), echte Fahrten, echtes iPhone.
- Am 23.12.2026 als Build 2612230020 fürs iPhone zu TestFlight hochgeladen (Upload angenommen, Verarbeitung bei Apple nicht abgewartet). Das Apple TV hat weiter seinen alten Build.

## Neues Aussehen, Apple Health, Fernseher mit Menü, neue Fahrwelt (Wunsch von Lukas, 23.12.2026)
- **iPhone:** alle Seiten neu gestaltet. Analyse: Umfang nach oben (km, Höhenmeter, Stunden), eigene Seite Intensität mit Puls- und Wattzonen, FTP nur als Zahl, Watt je Herzschlag weg. Apple Health liest mit (nur lesend, nichts wird gespeichert). Ansehen auch mit `-weg umfang|intensitaet`.
- **Apple TV:** Menü oben (Fahren, Fahrten, Stand, Einstellungen), Pillen wie am iPhone, Fahrten ansehen, löschen und nochmal fahren, Saison und Coach am Fernseher einstellen. In der Fahrt steht der Tacho unten links, der Fuchs fährt rechts daneben.
- **Welt:** komplett neu, kantig und bunt, mit Fuchs als Fahrer (Lukas will ihn erst sehen), Tageszeiten bis in die Nacht, Dörfern, Tunneln, Brücken, Viadukt mit Zug, Schafen, Publikum, Baustellen, umgestürzten Bäumen, Ballons. Kein Springen.
- Laden: Netze gehen über `LowLevelMesh` statt `MeshDescriptor`, das Straßenraster liegt in festen Listen statt in einem Wörterbuch.
- Geprüft: Swift-Tests, iPhone und Apple TV bauen, iPhone-Seiten und Welt im iPhone-Simulator (51 bis 60 Bilder/s vor dem Kürzen der Sicht), Seiten des Apple TV nur in einer Vorschau am Mac mit eingesetzten Standbildern der Welt. **Nicht geprüft:** Apple-TV-Simulator (Zugriff kam nicht), Bedienung mit der Fernbedienung, Bildrate, Ladezeit und Speicher auf echten Geräten, Health mit echten Daten, echte Rolle.
- Am 23.12.2026 zu TestFlight hochgeladen: iPhone Build 2612231457, Apple TV Build 2612231502 (beide angenommen, Verarbeitung bei Apple nicht abgewartet).

## iPhone: Antworten statt Kurven (Wunsch von Lukas, 23.12.2026)
- Lukas: Die Grafiken sehen cool aus, aber er zieht nichts daraus. Er will wissen, wie er sich entwickelt, welchen Fortschritt er gemacht hat und auf welchem Stand er ist.
- **Analyse:** Urteil im Himmel gegen damals, „Was sich verändert hat“ als ein Bild (Fitness, FTP, vier Dauern, Ruhepuls, VO2max), Umfang gegen davor, „Wo du stehst“ (Stufe nach W/kg, Stärke, Luft nach oben), „Trainierst du genug?“, „Wie hart fährst du?“, Geschafft, Bestwerte. Belastung und Kurve erst beim Hineingehen, die Kurve dort heute gegen damals.
- **Übrige Seiten:** Heute und Körper mit Wort und eigenem Normalbereich statt kleiner Kurven; Messwerte mit Aussage und was Fahrten ausmachen; Bereitschaft mit dem Grund; Fahrt mit „was sie gebracht hat“; Strecke mit Fortschritt vom ersten Mal zur Bestzeit. Weg sind doppelte und unerklärte Kurven (Formsäulen, Fitness je Woche, Leistungskurve je Fahrt, Vier Wochen Bereitschaft, Höchster/Niedrigster).
- **Faustregeln, keine Wissenschaft:** Stufen ab 2,0 / 2,6 / 3,2 / 3,8 / 4,5 W/kg; Woche unter 0,8 zu wenig, bis 1,1 hält, bis 1,5 baut auf, darüber zu viel, jeweils gegen das Gewohnte.
- Geprüft: Swift-Tests (56, davon 8 neue in `FortschrittTests.swift`), iPhone und Apple TV bauen, Seiten im iPhone-Simulator mit erfundenen Fahrten, Analyse und Heute auch ohne Garmin. **Nicht geprüft:** echte Fahrten und Werte, die Ansicht mit ganz wenigen Fahrten.
- Am 23.12.2026 fürs iPhone als Build 2612231644 zu TestFlight hochgeladen (Upload angenommen, Verarbeitung bei Apple nicht abgewartet). Das Apple TV behält Build 2612231502.

## iPhone: Bilder, die von selbst sprechen (Wunsch von Lukas, 23.12.2026)
- Lukas: Was ausgewertet wird, ist gut, aber zu viel Erklärtext, und die Art der Grafik sagt ihm nichts: „ich sehe irgendwie alles, aber halt auch gleichzeitig nichts“.
- Ursache: Alles hatte dieselbe Form (Name, Balken, Zahl) und war gleich laut. Jetzt hat jede Frage ihr eigenes Bild (`HandyBilder.swift`): Berg, Gipfel, Tacho, Perlen, Farbgebirge, Pult, Steine, dazu das Rennen „jetzt gegen davor“ auf der Umfang-Seite und der erste Versuch gegen die Bestzeit auf der Strecke. Bedeutung und Farben stehen in `CLAUDE.md`.
- Weg sind die Erklärsätze, die Fitnesskurve in der Analyse, doppelte Kurven auf den Unterseiten und die Zeilen mit Üblich-Balken. Ein erster Entwurf mit dem Fuchs als Marke in den Grafiken gefiel Lukas nicht und ist wieder draußen.
- „Gleichauf“ stand über vier gesunkenen Gipfeln, weil eine gleich gebliebene FTP jedes Minus aufhob. `Fortschritt.kraft` nimmt jetzt die Mitte der vier Dauern, eine gestiegene FTP nur, wenn sie mehr sagt.
- Geprüft: Swift-Tests, iPhone und Apple TV bauen, alle Seiten im iPhone-Simulator mit erfundenen Fahrten, dazu ohne Garmin und ohne Saison. **Nicht geprüft:** mit echten Fahrten und am echten iPhone.
- Am 23.12.2026 fürs iPhone als Build 2612232157 zu TestFlight hochgeladen (Upload angenommen, Verarbeitung bei Apple nicht abgewartet). Das Apple TV behält Build 2612231502.

## iPhone: aufgeräumtes Dashboard, hell und dunkel (Wunsch von Lukas, 24.12.2026)
- Lukas schickte ein Video über „unslopped“ KI-Dashboards und bat, die App danach nochmal zu verbessern. Umgesetzt am iPhone, das Apple TV ist unverändert.
- **Daraus übernommen:** überall gleiche Abstände, Lila und Willkommen weg, eine Schrift, das Wichtigste oben, Knöpfe mit klarem Wort, nichts doppelt, Farbe nur als ein Verlaufsblock je Seite, jeder Wert in seiner Kachel, Einzelheiten im Graph (dünne Striche, Punkt, Schildchen). Die Regeln stehen in `CLAUDE.md` unter „Aussehen am iPhone“.
- Alle Seiten und Blätter umgebaut, neu `HandyHeld.swift`, weg `HandyBilder.swift` und `HandyLandschaft.swift` (Berg, Gipfel, Tacho, Perlen, Farbgebirge, Pult, Steine, Landschaften der Fahrten). Gerechnet wird wie vorher, am Paket `WattbuchKern` ist nichts geändert. Das iPhone folgt jetzt der Systemeinstellung für hell und dunkel, das Apple TV bleibt dunkel.
- Geprüft: Swift-Tests (58), iPhone und Apple TV bauen, Hauptseiten und Unterseiten im iPhone-Simulator mit erfundenen Fahrten (hell und dunkel), dazu ein kleines iPhone (13 mini), ohne Garmin und ohne Saison, Antippen im Graph, Kontrast der Schriften gerechnet. **Nicht geprüft:** mit echten Fahrten und Werten, am echten iPhone, mit großer Systemschrift, das Garmin-Blatt mit echtem Schlüssel.
- **Nachtrag am selben Tag:** Lukas fand es cool, aber „iwi jetzt zu schlicht, ein bisschen noch“. Dazu kamen vier Farben mit Bedeutung (Härte der Fahrt, Steigung der Strecke, sonst das Thema), Licht und Höhenlinien im Helden, breite Titel und Zahlen, farbige Zeichen für Fahrten, Strecken als Kartenbilder, Woche und Umfang nach Härte gefärbt, Farbe in den kleinen Kurven (`HandyStimmung.swift`, `haerteStufe` in `WattbuchKern/Fortschritt.swift`). Das Wort „Erholung“ für leichte Fahrten heißt jetzt wie im Plan „Locker“. Geprüft wie oben (Hauptseiten und Teile der Unterseiten hell und dunkel, kleines iPhone hell).
- Am 24.12.2026 fürs iPhone als Build 2612241446 zu TestFlight hochgeladen (Upload angenommen, Verarbeitung bei Apple nicht abgewartet). Das Apple TV behält Build 2612231502.

## Fuchs, Welt und Fernseher neu (Wunsch von Lukas, 30.12.2026)
- **Auftrag:** App mit Higgsfield und Blender besser machen, nur Apple TV und Mac (das iPhone findet Lukas super, es sieht aus wie vorher). Aus vier Entwürfen wählte er den Fuchs „Rund“. Dann: die ganze Welt neu, nicht nur der Fuchs; Oberfläche wie die iPhone-App; Reihe am Apple TV; Einstellungen und Geräte neu durchdenken; Vorschau näher dran, Bäume bis außen, Berge je Strecke verschieden.
- **Modelle:** `apple/scripts/fuchs.py` (Fuchs mit Haut und 31 Gelenken) und `apple/scripts/welt.py` (Bäume, Häuser, Tiere, Schilder), beide mit Blender ohne Fenster. Higgsfield nur für die Entwürfe, nichts davon ist in der App.
- **Welt:** `src/buehne/welt/` und `apple/Wattbuch/Welt/` sind dieselbe Welt, `weltWieAmMac` vergleicht Straße, Landschaft und Szenen. Vorschau als langsamer Flug an der Strecke entlang. Bildzeit am Mac (M1 Pro) 8,3 ms auf der höchsten Stufe. Die Apple-Welt braucht dort in 4K rund 10 ms, in 1440p rund 6; es kosten vor allem die Bildpunkte, darum rechnet sie kleiner und wird hochgezogen (`Stufe.bild`). Erste Welt nach 1,3 s, Wechsel nach 0,3 s (M1 Pro).
- **Apple TV:** Reihe mit den drei zuletzt gefahrenen Strecken, Freie Fahrt, FTP-Test, „Alle Strecken“; Einstellungen in vier Teilen (Geräte, Fahrt, Fahrer, App); gemeinsamer Look in `Look.swift`.
- **Kadenz nicht grün:** Der Messwert gilt nur 3 s; in der Lobby tritt niemand, also war sie nie „da“. Jetzt zählt das verbundene Gerät, das sie schon einmal geliefert hat (`kadenzVon`).
- **Puls kommt nicht:** Rolle und Powermeter belegen beide Bluetooth-Plätze des Apple TV, der Gurt ruht. Neu: „Statt Powermeter“ holt ihn nach vorn, Watt und Kadenz kommen dann von der Rolle. Alles zusammen ginge nur über das iPhone als Brücke (Gurt am iPhone, Puls übers WLAN). **Noch nicht gebaut, Lukas fragen.**
- Geprüft: Swift-Tests (63), `npm test`, iPhone und Apple TV bauen, alle Fernseh-Seiten und eine Fahrt im Simulator, die Mac-App mit simulierter Rolle. **Nicht geprüft:** Bildrate am echten Apple TV, echte Rolle, „Statt Powermeter“ mit echten Geräten.
- Am 30.12.2026 zu TestFlight hochgeladen (Wunsch von Lukas, er testet selbst): Apple TV Build 2612301721, iPhone Build 2612301725 (beide angenommen, Verarbeitung bei Apple nicht abgewartet). Mac-App 0.2.0 am selben Tag auf Lukas' Mac installiert und mit leerem Testordner gestartet.

## Symbol und Einheit des Tages (Wunsch von Lukas, 30.12.2026)
- **App-Symbol:** vier Entwürfe mit Higgsfield, Lukas wählte „Hügel“, der Fuchs nah heran. Ebenen in `apple/scripts/symbol/`, zusammengesetzt von `apple/scripts/symbol.swift` für iPhone, Apple TV, Mac und Windows.
- **„Diese Woche“:** Über Mittwoch stand „15“ ohne Einheit (Minuten). Jetzt steht „min“ dabei, auch am Apple TV, und jeder Tag erklärt sich am iPhone und am Mac beim Antippen (`HandyTag.swift`, `pop('tag')`). Am Apple TV nur die Einheit, keine eigene Seite.
- Geprüft: Swift-Tests (63), `npm test`, beide Apple-Fassungen bauen, Seiten im iPhone-Simulator hell und dunkel, Mac-Fenster mit erfundener Saison, Symbol im Mac-Paket. **Nicht geprüft:** Symbol am echten Apple TV, Windows.
- Am 30.12.2026 zu TestFlight hochgeladen: Apple TV Build 2612301812, iPhone Build 2612301815 (beide angenommen, Verarbeitung bei Apple nicht abgewartet). Die Mac-App ist nicht neu installiert.

## Mac über TestFlight (Wunsch von Lukas, 30.12.2026)
- `node scripts/mac-testflight.mjs`: Electron in der Fassung für den Store, signiert, als Archiv verpackt, Xcode setzt das Profil ein und lädt hoch. Gleiche Kennung und gleicher Eintrag wie iPhone und Apple TV. Lukas hat dafür das Zertifikat „Mac Installer Distribution“ angelegt (im Schlüsselbund dieses Macs, gilt bis 30.12.2027).
- Am 30.12.2026 als Mac Build 2612301858 (Version 0.2.0) hochgeladen, Upload angenommen, Verarbeitung bei Apple nicht abgewartet.
- Geprüft, abgeschottet auf diesem Mac: Start, Welt (8,3 ms je Bild), Umzug mit erfundenen Daten, Suche nach einem Gurt, alte Daten lesbar und nicht änderbar, Sicherung in iCloud Drive schreibbar, localhost und Netz offen; Rechte und Profil im fertigen Paket; `npm test` (22).
- Aus TestFlight auf Lukas' Mac installiert (30.12.2026), der Umzug hat alles mitgenommen (Fahrten, Strecken, Geräte gezählt). Lag vorher die iPhone-Fassung auf dem Mac, muss man in TestFlight oben rechts die Plattform auf macOS umstellen.
- **Nicht geprüft:** echte Rolle, Strava-Anmeldung im echten Browser.
- Von der Probe bleibt ein leerer Ordner `~/Library/Containers/de.rueckborn.wattbuch.probe` (40 KB), den macOS vor dem Löschen schützt.

## Karte, Klicks ohne Ruckler, keine Kugeln (Wunsch von Lukas, 30.12.2026)
- **Mac:** Karte und Höhenprofil in Fahrten, Startseite, Lobby und Rivalen; die Welt baut sich nur noch bei anderer Strecke oder Richtung neu. Regeln in `CLAUDE.md` („Karte“, „Klicks ohne Ruckler“). Verlorene Zeit je Klick vorher und nachher, mit erfundenen Daten in der Entwicklungsfassung auf Lukas' Mac: Lobby 889 → 64 ms, Rivalen 1113 → 54, Fahrten 632 → 112, andere Runde 1062 → 174.
- **Mac und Apple TV:** Die goldenen Kugeln auf der Spur und ihre Funken sind weg („kann eig weg“). Konfetti am Tor, Blätter und Glühwürmchen bleiben.
- Karte und Profil am iPhone und Apple TV: siehe nächster Abschnitt.
- Geprüft: `npm test` (22 App-Tests), Swift-Tests (63), Apple TV baut, Bilder vom Mac in drei Fenstergrößen. **Nicht geprüft:** Wege der Draußen-Fahrten mit echtem Strava, die Fahrt ohne Kugeln am Apple TV im Bild.
- Am 30.12.2026 zu TestFlight hochgeladen: Mac Build 2612302022, Apple TV Build 2612302032 (beide angenommen, Verarbeitung bei Apple nicht abgewartet). Das iPhone behält Build 2612301815.

## Karte und Profil am iPhone und Apple TV (Wunsch von Lukas, 30.12.2026: „Beide Geräte“)
- **Jede Fahrt auf einer Strecke** zeigt die ganze Runde halb durchsichtig, das gefahrene Stück kräftig, „70 % gefahren“ oder „1,9 Runden“ und das Höhenprofil mit Steigungsfarben. iPhone: eigene Kachel unter dem Helden, sie führt zur Strecke (die kleine Umriss-Kachel dafür ist weg, die Höhe steht nicht mehr doppelt im Verlauf). Apple TV: Karte im Helden, Profil darunter; die besten Dauern (1, 5, 20 min) stehen dort nur noch, wenn eine Fahrt kein Profil hat, sonst die längste davon oben bei den Zahlen.
- **Draußen-Fahrten:** Das iPhone holt ihre Wege aus Strava (nur die Aktivitätenliste, einmal für alle alten Fahrten, danach mit jeder neuen) nach `wege.json`; iCloud bringt sie zum Apple TV (gleicher Satztyp „Datei“, kein neues Feld in der CloudKit Console). Nach dem Update holt jedes Gerät einmal alles aus iCloud neu, damit nichts überlesen bleibt. Auch die Zeichen in den Listen zeigen dann den Weg.
- Geprüft: Swift-Tests (67, Karte gegen die Zahlen des Macs), `npm test` (22 App-Tests), beide Fassungen bauen, Bilder im Simulator mit erfundenen Fahrten (iPhone hell und dunkel, Antippen des Profils; Apple TV mit Karte, draußen und freie Fahrt). **Nicht geprüft:** Wege aus dem echten Strava, ihr Weg über das echte iCloud zum Apple TV, das echte Apple TV.
- Am 30.12.2026 zu TestFlight hochgeladen: Apple TV und iPhone, beide Build 2612302137 (angenommen, Verarbeitung bei Apple nicht abgewartet). Der Mac behält Build 2612302022.

## Apple TV: Fahrt-Anzeige wie am Mac, Ecke neu, Start ohne Schwarz (Rückmeldung von Lukas, 31.12.2026)
Lukas hat die App kurz am echten Apple TV geöffnet (nicht gefahren): Am Anfang lädt sie länger, die Werte sind anders aufgeteilt als am PC und der Bildschirm ist „recht voll geklatscht“, die Ecke soll schöner werden.
- **Fahrt-Anzeige** aufgeteilt wie am Mac, Regel in `CLAUDE.md`. Weg sind die Pillen, die Zone und die zweite Zeile oben rechts. Der Fuchs fährt über dem Tacho (`HEBT` in `Weltszene.swift`), Pause und Beenden stehen über dem Tacho statt darauf.
- **Ecke:** Watt waren schon da, aber klein im Streifen und matschig, weil der Videostrom nur 0,6 Mbit/s hatte. Jetzt 4 Mbit/s, neues Bild `EckeBild`.
- **Start:** Vorher las die App beim Öffnen alle Fahrten ein (150 erfundene Fahrten zu je einer Stunde: 1,3 bis 1,8 s auf dem Mac), jetzt nur die gemerkten Kennzahlen. Statt Schwarz sofort die Landschaft. Der Rest der Wartezeit sind die Stoffe der Welt: Das System übersetzt sie beim ersten Start einer neuen Fassung (12 bis 14 s im Simulator auf einem ausgelasteten Mac), danach 3 bis 6 s. Sie nebeneinander zu laden brachte nichts Messbares. Vermeiden ließe sich das nur mit fertig übersetzten Stoffen im Paket.
- Geprüft: Swift-Tests (69), beide Fassungen bauen, Simulator mit simulierter Rolle (Start als Video, freie Fahrt, Runde mit Profil, Videostrom der Ecke mit 2,9 s Verzug). **Nicht geprüft:** das echte Apple TV, also Dauer des Starts dort, die Ecke über anderen Apps im neuen Seitenverhältnis und eine Fahrt mit echter Rolle.
- Am echten Apple TV nachgeholt (31.12.2026, andere Sitzung, simulierte Rolle): Welt bereit nach 3,9 bis 4,7 s; die Ecke steht im neuen Seitenverhältnis scharf über einer anderen App, dort unten rechts (den Platz bestimmt das System).
- Am 31.12.2026 zu TestFlight hochgeladen: Apple TV Build 2612311000 (angenommen, Verarbeitung bei Apple nicht abgewartet). iPhone und Mac behalten ihre Fassung.

## Apple TV: Licht, Schein, Wolken, Luft wie am Mac (Wunsch von Lukas, 31.12.2026)
Lukas hat das echte Apple TV dafür freigegeben („dann kannst du dort selber testen“), alles unten ist dort mit simulierter Rolle gemessen (Entwicklungsfassung, optimiert gebaut).
- **Neu im Bild:** goldener Tag und kräftigerer Abend, Dunst, Schein, Sonnenstrahlen, Wolkentürme, Wolkenschatten, Pollen, Blätter, Fahrtwind. Dateien: `Welt/Leuchten.swift`, `Welt/Luft.swift`, `WattbuchKern/Licht.swift`.
- **Schein ohne Deckfeld:** RealityKit setzt das Deckfeld immer auf 1 und schneidet Helles ab. Darum bleibt alles Matte unter `BAND` (0,9), nur Leuchtendes darf darüber (`matt` und `leucht` in `Stoffe.swift`; jeder neue Stoff braucht eins davon), und `Leuchten` zieht das Bild am Ende wieder auf volle Helligkeit. Je Stufe `licht` 2, 2, 1, 0.
- **Absturz von RealityKit:** Die Nachbearbeitung darf erst an die Kamera, wenn sie schon gezeichnet hat (`Weltszene.warm`, 30 Bilder), sonst beendet das System die App.
- **Ecke und Fläche** eines Stoffs teilen keine Knoten (`stoffAus`), sonst fehlen Farbkanäle.
- **Farben:** Das Apple TV (auch im Simulator) liest die Farben der Stoffe als P3. Bernstein wurde dadurch gelb, Grün zu satt, und zwar schon in allen Fassungen davor. `stoffAus` gibt sie dort jetzt als P3 aus, damit passen sie zum Mac (Himmel oben an derselben Stelle auf die Zahl gleich).
- **Lobby:** Sie lief am echten Gerät mit 15 bis 20 Bildern, auch schon vor dem neuen Licht, und die Welt schaltete deshalb auf die kleinste Stufe, mit der danach auch die Fahrt lief. Grund waren die weichen Schatten (`.shadow`) über der bewegten Welt. `Weichschatten` in `Look.swift` malt sie einmal. **Über der Welt kein `.shadow`, kein `.blur`.**
- **Gemessen:** Lobby 60, Fahrt 56 bis 59 Bilder je Sekunde auf Stufe 1; der Schein kostet 1,4 bis 1,7 ms je Bild bei 2574 × 1448. Welt bereit nach 4,7 bis 5,3 s (davor 3,9 bis 4,7 s), beim ersten Start nach dem Aufspielen 9 bis 12 s. Alle vier Stufen nacheinander umgeschaltet, ohne Absturz.
- **Ecke:** stand am echten Gerät auf zwei Fotos im Abstand von 30 s über einer anderen App, mit neuen Werten.
- Geprüft: Swift-Tests (73), `npm test` (88 und 22), iPhone und Apple TV bauen, Fotos vom echten Apple TV: Lobby, Tag, Abend, Nacht, Tunnel. **Nicht geprüft:** echte Rolle, eine lange Fahrt am Stück.
- **Startbild nachgezogen:** `Kulisse` und `Startbild` haben jetzt den warmen Horizont, das Grün und einen Wolkenberg wie die Welt; der letzte `.shadow` über der Welt (Knopf nach der Fahrt) ist auch ein `Weichschatten`. Im Simulator blendet das System das Startbild etwas satter ein, als die Datei ist, auch mit P3-Profil; am Gerät nicht verglichen.
- Am 31.12.2026 zu TestFlight hochgeladen: Apple TV Build 2612311141, mit neuem Licht, neuer Fahrt-Anzeige und Ecke (angenommen, Verarbeitung bei Apple nicht abgewartet). Er ersetzt 2612311000. iPhone und Mac behalten ihre Fassung.

## Garmin am Apple TV (Wunsch von Lukas, 31.12.2026: „Am apple tv hab ich keine garmin stats und die fahrten dehlen“)
Bis dahin blieb alles von Garmin mit Absicht auf dem iPhone. Lukas hat zugestimmt, dass Werte und Fahrten verschlüsselt über sein privates iCloud zum Fernseher gehen.
- **Weg:** Das iPhone packt Tageswerte und Radfahrten in ein Paket (`GarminPaket`, gepresst, höchstens 600 kB, sonst fällt das Älteste weg) und gibt es dem Abgleich als `geheim/garmin`, im selben verschlüsselten Feld wie den Strava-Zugang (keine Änderung in der CloudKit Console). Es geht nach jedem Abruf bei Garmin hinaus. Der Schlüssel zu Garmin und alles aus Apple Health bleiben am iPhone.
- **Fernseher:** legt das Paket ab, wie es kommt (`garmin.paket`). Räumt das System den Zwischenspeicher, holt der Abgleich es einmal neu (`Abgleich.fehlt`). Garmin am iPhone trennen schickt ein leeres Paket und leert damit auch den Fernseher.
- **Zu sehen:** Fahrten nur aus Garmin in der Liste (mit Zeit, Puls, besten Dauern, Zonen, ohne Karte und Verlauf, „Ausblenden“ statt „Löschen“, gilt dann auch am iPhone); bei eigenen Fahrten unten rechts Wirkung, Aerob, Last, Body Battery und der Puls der Uhr, wenn kein Gurt da war; Stand rechnet Form, Umfang, Leistung und Bestwerte mit allen Fahrten wie am iPhone; neue Seite Stand → Körper; Einstellungen → App sagt, bis wann Garmin da ist. Plan, Saison und FTP rechnen weiter nur mit den eigenen Fahrten.
- Geprüft: Swift-Tests (75, der Weg gegen die nachgebaute Wolke), beide Fassungen bauen, Seiten im Apple-TV-Simulator und Heute und Körper am iPhone-Simulator mit erfundenen Werten. **Nicht geprüft:** der Weg über das echte iCloud, echte Garmin-Werte, Ausblenden mit der Fernbedienung, das echte Apple TV.
- Offen: Ob am Fernseher alle Fahrten fehlten oder nur die aus Garmin, hat Lukas noch nicht gesagt. Fahrten, die nur in Apple Health stehen (`hk…`), sieht man weiter nur am iPhone.
- Merken: Apples Regeln für den App Store verbieten Gesundheitswerte in iCloud. Für TestFlight im eigenen Team spielt das keine Rolle, vor einer öffentlichen Fassung müsste dieser Weg weg.
- Am 01.01.2027 zu TestFlight hochgeladen: Apple TV Build 2612311641 (angenommen, Verarbeitung bei Apple nicht abgewartet). Der gleichnamige Build fürs iPhone ist schon überholt: Dort zählt 2701011221, mit Garmin für den Fernseher und der Karte.

## Karte aller Draußen-Fahrten am iPhone (Wunsch von Lukas, 01.01.2027: „ne heatmap … was ich dieses jahr gefahren bin, gern mit ner realistischen karte“)
- **Zu sehen:** bei den Fahrten eine Kachel mit Satellitenbild, dahinter die ganze Karte zum Schieben und Zoomen. Jede Straße einmal, von Blau (1×) über Violett, Rot und Orange bis Gelb (ab 16×). Oben Jahr und der Wechsel zwischen Satellit und Karte, unten Kilometer, Fahrten und die Farben. Auf geht sie mit dem jüngsten Jahr, das zehn Fahrten hat, sonst mit dem vollsten (`kartenjahr`): Nach der ersten Runde an Neujahr stand sonst eine Karte mit einer einzigen Fahrt da.
- **Gezählt** wird in `WattbuchKern/Spuren.swift`: Felder von 20 m samt Nachbarn, jede Fahrt je Stelle einmal (Rückweg und Runden zählen nicht doppelt), Kreuzungen mit beliebten Straßen leuchten nicht auf, Kehren bleiben ganz. Urlaubsrunden sind gezeichnet, bestimmen aber nicht den ersten Ausschnitt. 150 Fahrten zu 60 km brauchen am M1 Pro eine halbe Sekunde, im Hintergrund.
- **Genaue Wege:** In der Liste schickt Strava vereinfachte Wege. Beim Öffnen der Karte holt das iPhone je Fahrt einmal den genauen (höchstens 60 je Viertelstunde, danach von selbst weiter, solange die App offen ist), bis dahin und ohne Netz gelten die groben.
- Geprüft: Swift-Tests (83), iPhone und Apple TV bauen, im Simulator mit erfundenen Fahrten hell, dunkel, Satellit, Karte, herangezoomt, Jahr gewechselt. **Nicht geprüft:** die echten Wege, das Nachholen der genauen aus dem echten Strava, ein echtes iPhone.

### Ältere Fahrten aus Strava (Wunsch von Lukas, 01.01.2027: „Er hat bei strava nicht die alten routen nachgezogen“)
- **Warum sie fehlten:** Die Karte zeichnete nur Fahrten, die es in Wattbuch gibt. Strava reicht weiter zurück, und am Mac kommen mit der gemeinsamen Strava-App gar keine neuen Draußen-Fahrten dazu.
- **Jetzt (iPhone und Mac):** Drauf ist jede Draußen-Radfahrt aus Stravas Liste ab fünf Minuten, ohne Rolle und Zwift, ohne in Wattbuch Gelöschtes (`draussenAus`, in beiden Sprachen). Gemerkt werden nur Nummer, Start und Länge, nur auf dem Gerät. Fahrtenliste, Saison, FTP und Apple TV bleiben, wie sie sind.
- Das iPhone holt die ganze Liste nach dem Update einmal, danach kommen neue Fahrten wie bisher dazu; der Mac liest sie ohnehin täglich ganz.
- Erster Ausschnitt am iPhone: Die Ränder kamen zu den `layoutMargins` dazu, am kleinsten iPhone stand deshalb halb Deutschland da. Jetzt füllt die Gegend den Platz zwischen Knöpfen und Fußzeile.
- Geprüft: `npm test` (105 Logik-, 23 App-Tests), Swift-Tests (84), im Simulator mit erfundenen Fahrten (kleinstes iPhone, Jahr 2024 nur mit Fahrten, die Wattbuch nicht hat). **Nicht geprüft:** mit dem echten Strava.
- Am 01.01.2027 zu TestFlight hochgeladen: iPhone Build 2701012011, Mac Build 2701012013, beide angenommen, Verarbeitung bei Apple nicht abgewartet. Sie lösen 2701011221 und 2701011223 ab.

## Karte aller Draußen-Fahrten am Mac (Wunsch von Lukas, 01.01.2027: „Und macbook“)
- **Zu sehen:** dasselbe wie am iPhone, mit denselben Farben und derselben Rechnung (`src/kern/spuren.ts`, verglichen in `spurenWieAmMac`). Regeln in `CLAUDE.md`.
- **Woher die Karte kommt:** Electron hat keine. Ein kleines Swift-Programm mit MapKit liefert die Bilder (0,2 bis 1,3 s je Bild), die Wege zeichnet die App selbst darüber. Beim Schieben steht außen kurz ein gröberes Bild, bis das scharfe da ist.
- Geprüft: `npm test`, Swift-Tests (84), Ansicht mit erfundenen Fahrten hell, dunkel, in 960 × 600 und mit offener Fahrt; 200 erfundene Fahrten zu 90 km (Netz nach 7 s, schieben 8,3 ms je Bild, zoomen bis 45 ms); abgeschottet wie aus TestFlight auf diesem Mac: Der Helfer liefert Bilder und endet mit der App. **Nicht geprüft:** echte Fahrten, das Nachholen der genauen Wege aus dem echten Strava, die Fassung aus TestFlight selbst.
- Am 01.01.2027 zu TestFlight hochgeladen: iPhone Build 2701011221 (Karte am iPhone), Mac Build 2701011223 (Karte am Mac), beide angenommen, Verarbeitung bei Apple nicht abgewartet.
- **Upload nur bei entsperrtem Mac:** Bei gesperrtem Bildschirm scheitert er mit „Failed to Use Accounts“ / „App Store Connect access … is required“. Entsperrt ging es sofort, ohne neue Anmeldung in Xcode.
