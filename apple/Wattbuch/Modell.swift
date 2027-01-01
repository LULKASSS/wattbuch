/* Verbindet Fahrwerk, Geräte und Speicher und hält, was die Oberfläche zeigt. Zehnmal pro Sekunde ein Takt.
   Aufgenommen und gespeichert wird hier und im Paket, nie in einer Ansicht. */
import SwiftUI
import WattbuchKern
import WattbuchFunk

@MainActor @Observable final class Modell {
  /* Wer fährt: Apple TV ja, iPhone und iPad nein (dort nur Stand, Fahrten, Strecken, Verbindungen; Wunsch von Lukas,
     10.12.2026). Das iPhone sucht deshalb auch keine Rolle: Es würde sie dem Fernseher wegnehmen. */
  #if os(tvOS)
  static let faehrt = true
  #else
  static let faehrt = ProcessInfo.processInfo.arguments.contains("-fahren")
  #endif
  private(set) var z = Zustand()
  /* fürs iPhone: alle Fahrten kurz (neueste zuerst), die Werte, je Runde Zahl der Fahrten und Bestzeit */
  private(set) var fahrten: [FahrtKurz] = []
  private(set) var werte = Werte()
  private(set) var saison: Saison?         // das Ziel; am Apple TV gibt es dem Coach die Leistung des Tages vor
  private(set) var plan: Tagesplan?        // was die Saison heute vorsieht
  private(set) var rundenStand: [String: (n: Int, best: Int?)] = [:]
  private(set) var abgleichAm: Date?
  private(set) var wolke: Bool?
  private(set) var runden: [Strecke] = []
  enum Art { case frei, runde, test }
  private(set) var art = Art.frei          // was beim Lostreten startet: freie Fahrt, die gewählte Runde oder der FTP-Test
  private(set) var wahl = 0
  private(set) var rev = false
  private(set) var rivaleDauer: Int?
  private(set) var hinweis: Ereignis?
  private(set) var grossText: String?
  private(set) var namen: [GeraetArt: String] = [:]
  private(set) var funde: [Fund] = []
  /* Stand der Geräteverwaltung für die Oberfläche: was gemerkt ist, was dran ist, woher die Trittfrequenz kommt */
  private(set) var gemerkt: [GeraetArt: Gemerkt] = [:]
  private(set) var dran: [GeraetArt] = []
  private(set) var kadenzArt: GeraetArt?
  private(set) var bahn: Bahn?
  private(set) var minuten: Int?            // Fahrzeit der gewählten Runde bei der Grundleistung
  private(set) var profile: [Bahn] = []     // die Runden für die kleinen Profile der Lobby
  let sim: Bool
  @ObservationIgnored private let ruhe = ProcessInfo.processInfo.arguments.contains("-ruhe")   // simulierte Rolle tritt in der Lobby nicht los
  let geraete: Geraete?
  let ecke = Ecke()
  /* Ecke am Fernseher: immer (wartet auch auf den ersten Tritt) oder nur, solange eine Fahrt läuft. Nur auf diesem Gerät gemerkt. */
  var eckeImmer = UserDefaults.standard.object(forKey: "eckeImmer") as? Bool ?? true { didSet { UserDefaults.standard.set(eckeImmer, forKey: "eckeImmer") } }
  let strava: Strava
  /* Für Listen und Auswertung: eigene Fahrten und die Radfahrten, die es nur bei Garmin gibt (neueste zuerst), und zu jeder
     Fahrt, was Garmin darüber weiß. Plan, Saison und FTP rechnen weiter nur mit `fahrten`. */
  private(set) var alle: [FahrtKurz] = []
  private(set) var garminZu: [String: GarminFahrt] = [:]
  /* Was die Uhr misst, Tag für Tag: am iPhone Garmin und Health zusammen, am Fernseher, was das iPhone von Garmin schickt */
  private(set) var koerper = GarminBuch()
  /* Fahrten aus Garmin oder Health, die hier nicht mehr auftauchen sollen (die aus Garmin gelten auf beiden Geräten) */
  @ObservationIgnored private var ausgeblendet = Set(UserDefaults.standard.stringArray(forKey: "ausgeblendet") ?? []) { didSet { UserDefaults.standard.set(ausgeblendet.sorted(), forKey: "ausgeblendet") } }
  #if os(iOS)
  let garmin: Garmin, health: Health
  /* Fitness ab morgen, wenn alles nach Plan läuft (leer ohne Saison) */
  private(set) var voraus: [Double] = []
  private(set) var auffaelliges: [Auffaellig] = []
  /* Maximalpuls für die Pulszonen: von Hand gesetzt, sonst der höchste gemessene. Nur auf diesem iPhone gemerkt. */
  private(set) var maxPulsGemessen: Double?
  var maxPulsHand: Double? = UserDefaults.standard.object(forKey: "maxPuls") as? Double { didSet { UserDefaults.standard.set(maxPulsHand, forKey: "maxPuls"); werteAus() } }
  var maxPuls: Double { maxPulsHand ?? maxPulsGemessen ?? 190 }
  @ObservationIgnored private var healthZu: [String: String] = [:]
  private(set) var bereit: Bereitschaft?
  #endif
  @ObservationIgnored private var bildNr = 0

  @ObservationIgnored private var werk: Fahrwerk
  @ObservationIgnored private let speicher: Speicher
  @ObservationIgnored private let quelle: any Geraetequelle
  @ObservationIgnored private var zuletzt = ProcessInfo.processInfo.systemUptime
  @ObservationIgnored private var warteschlange: [Ereignis] = []
  @ObservationIgnored private var hinweisBis = 0.0
  @ObservationIgnored private var grossBis = 0.0
  @ObservationIgnored private var stehtSeit: Double?
  @ObservationIgnored private var abgleich: Abgleich?
  @ObservationIgnored private var gleichtAb = false
  @ObservationIgnored private var nochmal = false
  @ObservationIgnored private var neuLaden = false
  @ObservationIgnored private var abgleichFaellig = 0.0
  @ObservationIgnored private var holtRouten = false
  @ObservationIgnored private var holtFahrten = false
  @ObservationIgnored private var kurzGeprueft = false
  private var wege: [String: String] = [:]
  @ObservationIgnored private var ausgepackt: [String: [[Double]]] = [:]
  #if os(iOS)
  private(set) var spurenStand = 0                              // zählt hoch, sobald genauere Wege für die Karte da sind
  private var draussen: [String: Draussen] = [:]                // Draußen-Fahrten bei Strava ohne die gelöschten
  @ObservationIgnored private var spurenJahr: Int?
  @ObservationIgnored private var spurenSchlecht: Set<String> = []   // kamen gerade nicht: zuletzt noch einmal
  @ObservationIgnored private var holtSpuren = false
  @ObservationIgnored private var spurenSeit = 0.0
  @ObservationIgnored private var spurenZahl = 0
  @ObservationIgnored private var karteFertig: [Int: Kartenbuch] = [:]
  #endif
  @ObservationIgnored private var fertigSeit: Double?
  @ObservationIgnored private let frei: Strecke
  @ObservationIgnored private let test: Strecke
  /* Name dessen, was gewählt ist oder gerade gefahren wird */
  var titel: String { art == .frei ? frei.name : art == .test ? test.name : runden.indices.contains(wahl) ? runden[wahl].name : "" }

  init() {
    sim = ProcessInfo.processInfo.arguments.contains("-sim")
    /* Apple TV hat keinen dauerhaften Dateispeicher für Apps, nur den Zwischenspeicher. Dauerhaft liegen Fahrten
       deshalb im Konto (kommt mit Schritt 2); bis dahin gilt: Was hier liegt, kann das System bei Platzmangel räumen.
       Simulierte Fahrten liegen immer in einem eigenen Ordner. */
    #if os(tvOS)
    let basis = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    #else
    let basis = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    #endif
    speicher = Speicher(ordner: basis.appendingPathComponent(sim ? "sim" : "daten", isDirectory: true))
    let sp = speicher
    strava = Strava(ordner: speicher.ordner, fahrt: { sp.fahrt($0) })
    #if os(iOS)
    garmin = Garmin(ordner: speicher.ordner, sim: sim); health = Health(sim: sim)
    #endif
    var strecken = speicher.strecken()
    if strecken.isEmpty { strecken = GEN_START.map { erzeuge($0.0, seed: $0.1) }; strecken.forEach(speicher.streckeSpeichern) }   // erster Start: drei erzeugte Runden
    if !strecken.contains(where: { $0.test == true }) { let t = testbahn(); strecken.append(t); speicher.streckeSpeichern(t) }
    if !strecken.contains(where: { $0.frei == true }) { let f = freibahn(); strecken.append(f); speicher.streckeSpeichern(f) }
    frei = strecken.first { $0.frei == true }!; test = strecken.first { $0.test == true }!
    werk = Fahrwerk(werte: speicher.werte(), strecken: strecken)
    if !Modell.faehrt { quelle = Stumm(); geraete = nil } else if sim { quelle = SimGeraete(); geraete = nil } else { let g = Geraete(); quelle = g; geraete = g }
    werte = speicher.werte(); saison = speicher.saison()
    #if DEBUG
    if ProcessInfo.processInfo.arguments.contains("-ohnesaison") { saison = nil }   // zum Ansehen ohne Ziel
    #endif
    runden = strecken.filter { $0.test != true && $0.frei != true }.sorted { $0.dist < $1.dist }
    /* Lag ein Journal herum: war es eben erst (Absturz mitten in der Fahrt), läuft die Fahrt weiter, sonst wird sie gerettet */
    if let j = speicher.journalLesen() {
      let ende = (datum(j.kopf.start) ?? .distantPast).addingTimeInterval(Double(j.sek.count) + 900)
      if Modell.faehrt && !j.sek.isEmpty && ende > Date() { werk.setzeFort(j.kopf, j.sek) } else { speicher.journalRetten() }
    }
    /* Unter den Runden steht die vorn, die zuletzt gefahren wurde, in ihrer Richtung. Gewählt ist aber die freie Fahrt:
       aufsteigen, lostreten, der Coach führt (Wunsch von Lukas, 10.12.2026). */
    let letzte = speicher.kurze(ftpJetzt: werte.ftp).last { f in runden.contains { $0.id == f.routeId } }
    wahl = runden.firstIndex { $0.id == letzte?.routeId } ?? 0; rev = letzte?.rev ?? false
    profile = runden.map { WattbuchKern.bahn($0, rev: false) }
    #if DEBUG && os(iOS)
    if sim && ProcessInfo.processInfo.arguments.contains("-beispiel") { beispielFahrten(speicher, runden: runden); if saison == nil && !ProcessInfo.processInfo.arguments.contains("-ohnesaison") { saison = beispielSaison(); speicher.saisonSpeichern(saison) } }
    #endif
    #if DEBUG && os(tvOS)
    if sim && ProcessInfo.processInfo.arguments.contains("-beispiel") { fernBeispiel(speicher, runden: runden); if saison == nil && !ProcessInfo.processInfo.arguments.contains("-ohnesaison") { saison = fernSaison(); speicher.saisonSpeichern(saison) } }
    #endif
    ladeBuch()
    #if os(iOS)
    #if DEBUG
    if sim && ProcessInfo.processInfo.arguments.contains("-beispiel") && !ProcessInfo.processInfo.arguments.contains("-ohnegarmin") { garmin.beispiel(beispielGarmin(fahrten, heute: tagNr(Date()))) }
    if sim && ProcessInfo.processInfo.arguments.contains("-health") { health.beispiel(beispielGarmin(fahrten, heute: tagNr(Date())).tage.mapValues { var g = $0; g.bbHoch = nil; g.bbTief = nil; g.stress = nil; g.schlafNote = nil; g.hrvTief = nil; g.hrvHoch = nil; return g }) }
    #endif
    garmin.geaendert = { [weak self] in self?.werteAus() }; health.geaendert = garmin.geaendert
    garmin.fertig = { [weak self] in self?.gleicheAb() }
    health.ohnePuls = { [weak self] in self?.alle.filter { $0.pulsBild.isEmpty && $0.pulsFertig.isEmpty } ?? [] }
    werteAus(); garmin.hole(); health.hole()
    #else
    ladeGarmin()
    #endif
    waehleFrei()
    #if DEBUG
    if Modell.faehrt && ProcessInfo.processInfo.arguments.contains("-runde") { waehle(wahl, rev: rev) }   // zum Ansehen: eine Runde statt der freien Fahrt
    #endif
    geraete?.starte()
    starteAbgleich()
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.takt() } }
  }

  private func takt() {
    let jetzt = ProcessInfo.processInfo.systemUptime, dt = jetzt - zuletzt; zuletzt = jetzt
    if let s = quelle as? SimGeraete { s.ziel = z.phase == .lobby ? (ruhe ? 0 : 150) : max(80, z.ziel) }
    let aus = werk.takt(dt: dt, quelle.eingang())
    if let r = speicher.verarbeite(aus.journal) { merkeVorwissen(); ladeBuch(); if !sim { strava.merke(r) }; gleicheAb() }   // mit simulierter Rolle nie zu Strava
    if let e = strava.meldet { warteschlange.append(e); strava.gezeigt() }
    quelle.steuere(grade: aus.grade, erg: aus.erg)
    let neu = werk.zustand
    if neu.streckeId != z.streckeId || neu.rev != z.rev || bahn == nil { bahn = werk.rt ?? bahn }
    /* Niemand drückt am Ende einen Knopf, wenn nur die Ecke läuft: Nach zehn Minuten Stillstand endet die Fahrt von selbst
       (die stehende Zeit zählt ohnehin nicht), fünf Minuten später steht wieder die Lobby da und der nächste Tritt startet neu. */
    if neu.phase == .ride && neu.pause && neu.auto { if let s = stehtSeit { if jetzt - s > 600 { stehtSeit = nil; werk.befehl(.ende) } } else { stehtSeit = jetzt } } else { stehtSeit = nil }
    if neu.phase == .done { if let s = fertigSeit { if jetzt - s > 300 { fertigSeit = nil; werk.befehl(.lobby) } } else { fertigSeit = jetzt } } else { fertigSeit = nil }
    if z.phase == .done && neu.phase == .lobby && !sim { strava.gibFrei() }   // Ergebnis weggedrückt: jetzt darf die Fahrt zu Strava
    if neu != z { z = neu }
    if namen != quelle.namen { namen = quelle.namen }
    if kadenzArt != quelle.kadenzVon { kadenzArt = quelle.kadenzVon }
    if let g = geraete { if funde != g.funde { funde = g.funde }; if gemerkt != g.gemerkt { gemerkt = g.gemerkt }; if dran != g.dran { dran = g.dran } }
    zeige(aus.ereignisse, jetzt)
    if z.phase == .lobby { if neuLaden { ladeNeu() }; if jetzt > abgleichFaellig { abgleichFaellig = jetzt + 300; rechnePlan(); gleicheAb(); holeRouten() } }   // in der Lobby alle fünf Minuten nachsehen
    /* Die Ecke: fünfmal pro Sekunde ein Bild; zu sehen, solange die Rolle verbunden ist */
    bildNr += 1
    if Modell.faehrt && ecke.moeglich && bildNr % 2 == 0 { ecke.zeige(z, name: titel); let soll = eckeImmer || z.phase == .ride || z.phase == .count; ecke.setze(soll && z.geraete[.rolle] == .an, gemerkt: soll && (sim || geraete?.gemerkt[.rolle] != nil)) }
    #if canImport(UIKit)
    let wach = z.phase == .ride || z.phase == .count
    if UIApplication.shared.isIdleTimerDisabled != wach { UIApplication.shared.isIdleTimerDisabled = wach }   // kein Bildschirmschoner in der Fahrt
    #endif
  }
  /* Meldungen nacheinander zeigen: große kurz in der Mitte, Hinweise oben */
  private func zeige(_ neu: [Ereignis], _ jetzt: Double) {
    for e in neu { if e.art == .gross { grossText = e.text; grossBis = jetzt + 1.4 } else { warteschlange.append(e) } }
    if grossText != nil && jetzt > grossBis { grossText = nil }
    if hinweis != nil && jetzt > hinweisBis { hinweis = nil }
    if hinweis == nil, !warteschlange.isEmpty { let e = warteschlange.removeFirst(); hinweis = e; hinweisBis = jetzt + Double(e.ms ?? 3600) / 1000 }
  }

  /* ---------- Abgleich über iCloud: Fahrten, Strecken, Werte, der Strava-Zugang und Garmin für den Fernseher ---------- */
  /* Mit simulierter Rolle und im Simulator nie: Erfundene Fahrten sollen nicht auf die anderen Geräte. */
  private func starteAbgleich() {
    #if !targetEnvironment(simulator)
    guard !sim else { return }
    let a = Abgleich(ordner: speicher.ordner, wolke: ICloud()); abgleich = a
    strava.teile = { [weak self] d in Task { await a.setze(geheim: "strava", d); self?.gleicheAb() } }
    if let d = strava.zumTeilen { Task { await a.setze(geheim: "strava", d) } }
    #endif
  }
  func gleicheAb() {
    guard let a = abgleich else { return }
    if gleichtAb { nochmal = true; return }
    gleichtAb = true
    Task {
      let da = await ICloud.bereit(); wolke = da
      if da {
        do {
          let leer = await gibGarmin(a), e = try await a.lauf(); abgleichAm = Date()
          #if os(iOS)
          if leer { garmin.getrennt = false }   // der Fernseher erfährt es: nicht noch einmal
          #endif
          if let d = e.geheim["strava"] { strava.uebernimm(d) }
          nimmGarmin(e.geheim)
          if !e.geholt.isEmpty { neuLaden = true }
          #if DEBUG
          print("Abgleich: geholt", e.geholt.count, "gesendet", e.gesendet.count, "geheim", e.geheim.count)
          #endif
        } catch {
          #if DEBUG
          print("Abgleich: Fehler", error)
          #endif
        }
      } else {
        #if DEBUG
        print("Abgleich: kein iCloud auf diesem Gerät")
        #endif
      }
      gleichtAb = false
      if nochmal { nochmal = false; gleicheAb() }
    }
  }
  /* Garmin über iCloud (Wunsch von Lukas, 31.12.2026): Das iPhone gibt Tageswerte und Radfahrten hinein, der Fernseher legt
     das Paket ab, wie es kam. Liegt es dort nicht mehr, holt der Abgleich es noch einmal. Der Schlüssel bleibt am iPhone. */
  @discardableResult private func gibGarmin(_ a: Abgleich) async -> Bool {
    if let d = GarminPaket.packe(weg: ausgeblendet) { await a.setze(geheim: GarminPaket.wegName, d) }
    #if os(iOS)
    let p = garmin.verbunden ? GarminPaket(garmin.buch, ohne: ausgeblendet) : GarminPaket()
    if garmin.verbunden ? !p.leer : garmin.getrennt, let d = await Task.detached(priority: .utility, operation: { p.gepackt() }).value { await a.setze(geheim: GarminPaket.name, d); return p.leer }
    #else
    if !FileManager.default.fileExists(atPath: garminDatei.path) { await a.fehlt(geheim: GarminPaket.name) }
    #endif
    return false
  }
  private func nimmGarmin(_ geheim: [String: Data]) {
    #if !os(iOS)
    if let d = geheim[GarminPaket.name] { try? d.write(to: garminDatei, options: .atomic); ladeGarmin() }
    #endif
    guard let d = geheim[GarminPaket.wegName] else { return }
    let dort = GarminPaket.lies(weg: d); if !dort.isSubset(of: ausgeblendet) { ausgeblendet.formUnion(dort); werteAus() }
    if ausgeblendet.contains(where: { $0.hasPrefix("ga") && !dort.contains($0) }) { nochmal = true }   // hier war mehr ausgeblendet: das geht gleich hinterher
  }
  #if !os(iOS)
  private var garminDatei: URL { speicher.ordner.appendingPathComponent("garmin.paket") }
  @ObservationIgnored private var garminBuch = GarminBuch()
  /* Auspacken neben der Oberfläche, der Start wartet nicht darauf */
  private func ladeGarmin() {
    #if DEBUG
    if sim { if ProcessInfo.processInfo.arguments.contains("-beispiel") && !ProcessInfo.processInfo.arguments.contains("-ohnegarmin") { garminBuch = beispielGarmin(fahrten, heute: tagNr(Date())); werteAus() }; return }
    #endif
    let u = garminDatei
    Task { if let b = await Task.detached(priority: .utility, operation: { (try? Data(contentsOf: u)).flatMap(GarminPaket.init(gepackt:))?.buch }).value { garminBuch = b; werteAus() } }
  }
  private func werteAus() {
    let v = verbinde(fahrten, garminBuch.fahrten.filter { !ausgeblendet.contains($0.id) }, ftp: werte.ftp)
    alle = v.alle; garminZu = v.zu; if koerper != garminBuch { koerper = garminBuch }
  }
  #endif
  /* Der Abgleich hat Dateien gebracht: Strecken und Werte neu lesen (nur in der Lobby, nie mitten in der Fahrt) */
  private func ladeNeu() {
    neuLaden = false; speicher.neuLesen()
    let alle = speicher.strecken(), vorher = runden.indices.contains(wahl) ? runden[wahl].id : nil
    werk.strecken = alle; werk.werte = speicher.werte()
    runden = alle.filter { $0.test != true && $0.frei != true }.sorted { $0.dist < $1.dist }
    profile = runden.map { WattbuchKern.bahn($0, rev: false) }
    wahl = runden.firstIndex { $0.id == vorher } ?? 0
    if art == .runde { waehle(wahl) }
    werte = werk.werte; saison = speicher.saison()
    ladeBuch()
    if Modell.faehrt && art == .frei { waehleFrei() }   // die Saison kann sich geändert haben: der Coach bekommt die Leistung des Tages
  }

  /* Nach der Fahrt „Nicht speichern“ (zwei Klicks): Die eben gespeicherte Fahrt kommt wieder weg, hier, auf den
     anderen Geräten und aus der Warteschlange für Strava. Dort war sie noch nicht. */
  func verwirf() {
    guard z.phase == .done, let id = z.ergebnis?.id else { return }
    strava.vergiss(id)
    let n = speicher.fahrtLoeschen(id)
    if let a = abgleich { Task { await a.loesche(n); gleicheAb() } }
    werk.befehl(.lobby); merkeVorwissen()
    warteschlange.append(Ereignis(.hinweis, "Nicht gespeichert", ms: 3000))
  }

  /* ---------- Das Buch fürs iPhone: Fahrten, Werte, Strecken ---------- */
  /* Wo eine Draußen-Fahrt langging (nur aus Strava); jeder Weg wird einmal ausgepackt */
  func eigenerWeg(_ id: String) -> [[Double]]? {
    guard id.hasPrefix("sv"), let p = wege[String(id.dropFirst(2))] else { return nil }
    if let l = ausgepackt[p] { return l }
    let l = ausPolyline(p); ausgepackt[p] = l; return l
  }
  #if os(iOS)
  /* ---------- Die Karte: wo es draußen wie oft langging (HandyKarte.swift) ---------- */
  struct Kartenbuch { var marke = 0; var netz = Spurnetz(); var fahrten = 0; var km = 0.0 }   // marke: dieselbe Zahl, dasselbe Bild
  private struct Kartenfahrt { let nr: String, start: String, km: Double, jahr: Int }
  /* Draußen-Fahrten mit Weg, die jüngsten zuerst; jahr nil = alle. Aus Strava auch die, die es hier nicht gibt (älter als die
     App), aber keine, die gelöscht wurde */
  private func mitWeg(_ j: Int?) -> [Kartenfahrt] {
    func jahr(_ tag: Int) -> Int { Int(isoTag(tag).prefix(4)) ?? 0 }
    let da = alle.filter { $0.id.hasPrefix("sv") }, hier = Set(da.map(\.id))
    var l = da.filter { !$0.rolle }.map { Kartenfahrt(nr: String($0.id.dropFirst(2)), start: $0.start, km: $0.km, jahr: jahr(tagVon($0))) }
    for (nr, d) in draussen where !hier.contains("sv" + nr) { l.append(Kartenfahrt(nr: nr, start: d.start, km: d.meter / 1000, jahr: jahr(tagNr(d.start)))) }
    return l.filter { (j == nil || $0.jahr == j) && wege[$0.nr] != nil }.sorted { $0.start > $1.start }
  }
  var kartenjahre: [Int] { Set(mitWeg(nil).map(\.jahr)).sorted(by: >) }
  var kartenjahrVorn: Int? { kartenjahr(mitWeg(nil).map(\.jahr)) }
  func kartenbuch(_ j: Int?) async -> Kartenbuch {
    let l = mitWeg(j), genau = speicher.spuren()
    var h = Hasher(); h.combine(j); for x in l { h.combine(x.nr); h.combine(genau[x.nr] == nil) }; let marke = h.finalize()
    if let b = karteFertig[j ?? 0], b.marke == marke { return b }
    /* die genauen nach vorn: Sie zeichnen die Straße, die groben zählen nur mit */
    let texte = l.compactMap { genau[$0.nr] } + l.filter { genau[$0.nr] == nil }.compactMap { wege[$0.nr] }
    let netz = await Task.detached(priority: .userInitiated) { spurnetz(texte.map(ausPolyline)) }.value
    let b = Kartenbuch(marke: marke, netz: netz, fahrten: l.count, km: l.reduce(0) { $0 + $1.km }); karteFertig[j ?? 0] = b; return b
  }
  /* In der Liste schickt Strava nur grobe Wege, die Kurven abschneiden. Wer die Karte öffnet, stößt die genauen an: je Fahrt
     einmal, das angesehene Jahr zuerst, höchstens 60 je Viertelstunde (Stravas Grenze gilt für alles zusammen). Danach geht es
     von selbst weiter, bis alle da sind, solange die App offen ist. */
  func holeSpuren(_ j: Int?) {
    spurenJahr = j; guard !sim, strava.verbunden, !holtSpuren else { return }
    holtSpuren = true
    Task {
      var neu: [String: String] = [:], da = Set(speicher.spuren().keys), fehler = 0
      @MainActor func ablegen() { guard !neu.isEmpty else { return }; speicher.spurenDazu(neu); neu = [:]; spurenStand += 1 }
      while strava.verbunden {
        let offen = (mitWeg(spurenJahr) + mitWeg(nil)).map(\.nr).filter { !da.contains($0) }; if offen.isEmpty { break }
        let jetzt = Date().timeIntervalSince1970; if jetzt - spurenSeit > 900 { spurenSeit = jetzt; spurenZahl = 0 }
        guard let nr = offen.first(where: { !spurenSchlecht.contains($0) }) else { spurenSchlecht = []; ablegen(); try? await Task.sleep(for: .seconds(3600)); continue }
        if spurenZahl >= 60 { ablegen(); try? await Task.sleep(for: .seconds(spurenSeit + 901 - jetzt)); continue }
        spurenZahl += 1
        do { neu[nr] = try await strava.spur(nr) ?? wege[nr]; da.insert(nr); fehler = 0 }   // ohne genauen Weg bleibt es beim groben
        catch { spurenSchlecht.insert(nr); fehler += 1; if fehler == 3 { fehler = 0; ablegen(); try? await Task.sleep(for: .seconds(900)) } }
        if neu.count == 20 { ablegen() }
      }
      holtSpuren = false; ablegen()
    }
  }
  #endif
  /* Die vollen Fahrten (für Bestzeit und Rivale) liest das Apple TV neben der Oberfläche, sonst stünde beim Start das Bild */
  private func ladeVolle() {
    guard Modell.faehrt, !speicher.voll else { return }
    let lade = speicher.ladung; Task { let l = await Task.detached(priority: .utility) { lade() }.value; speicher.uebernimm(l) }
  }
  private func ladeBuch() {
    let w = speicher.wege() ?? [:]; if w != wege { wege = w }
    #if os(iOS)
    let fort = Abgleich.geloeschteFahrten(ordner: speicher.ordner).union(routenStand.weg), d = speicher.draussen().filter { !fort.contains("sv" + $0.key) }; if d != draussen { draussen = d }
    #endif
    fahrten = speicher.kurze(ftpJetzt: werte.ftp).reversed(); ladeVolle()
    rechnePlan(); werteAus()
    guard !Modell.faehrt else { return }
    let alle = speicher.fahrten(); var st: [String: (n: Int, best: Int?)] = [:]
    for r in runden { st[r.id] = (alle.filter { $0.routeId == r.id }.count, speicher.vorwissen(r, rev: false).rivale?.dauer) }
    rundenStand = st
    /* FTP von selbst (wie am Mac): Sprechen die besten 20 Minuten der letzten sechs Wochen für mehr, gilt das */
    if !sim, let neu = ftpHinweis(fahrten, heute: tagNr(Date()), ftp: werte.ftp, seit: werte.ftpAm) {
      setze(ftp: neu); warteschlange.append(Ereignis(.hinweis, kopf: "FTP", "\(fmt(neu)) W", ms: 5000))
    }
  }
  #if os(iOS)
  /* Garmin und Health dazulegen und ablesen, wie bereit man heute ist und was auffällt */
  func werteAus() {
    let heute = tagNr(Date()), v = verbinde(fahrten, garmin.buch.fahrten.filter { !ausgeblendet.contains($0.id) }, ftp: werte.ftp)
    let h = verbinde(v.alle, health.fahrten.filter { !ausgeblendet.contains($0.id) }, ftp: werte.ftp)
    func mit(_ p: Double) -> [FahrtKurz] { h.alle.map { f in health.puls[f.id].flatMap { $0.isEmpty ? nil : mitPuls(f, $0, maxPuls: p) } ?? f } }
    maxPulsGemessen = WattbuchKern.maxPuls(mit(190)); alle = mit(maxPuls)
    garminZu = v.zu.merging(h.zu.filter { $0.key.hasPrefix("hk") }) { a, _ in a }; healthZu = h.zu.mapValues(\.id); koerper = mische(garmin.buch, health.tage)
    bereit = bereitschaft(koerper.tage, heute: heute, form: alle.isEmpty ? nil : form(alle, heute: heute, tage: 1).form)
    auffaelliges = auffaellig(alle, koerper.tage, heute: heute); rechneVoraus()
  }
  private func rechneVoraus() { voraus = saison.map { fitnessVoraus($0, alle, heute: tagNr(Date()), ftp: werte.ftp, tage: 28) } ?? [] }
  #endif
  func blendeAus(_ id: String) { ausgeblendet.insert(id); werteAus(); gleicheAb() }
  func rechnePlan() {
    plan = saison.flatMap { s in let p = tagesplan(s, fahrten, heute: tagNr(Date()), ftp: werte.ftp, mitTest: true); return p.vorbei ? nil : p }
    #if os(iOS)
    rechneVoraus()
    #endif
  }
  /* Was der Coach heute als Niveau nimmt: mit Saison die Leistung des Tages (wie am Mac), sonst rechnet das Fahrwerk selbst */
  private var tagBasis: Double? { plan.flatMap { $0.art == .test ? nil : $0.watt } }
  private var tagOben: Double? { plan.flatMap { $0.art == .test ? nil : runde(werte.ftp * $0.art.oben) } }

  /* Saison setzen oder beenden (nil); geht über den Abgleich zum Apple TV */
  func setze(saison neu: Saison?) {
    saison = neu; speicher.saisonSpeichern(neu); rechnePlan(); gleicheAb()
  }
  /* Coach und Rolle nach eigenem Geschmack: alles in den Werten, damit es am Apple TV ankommt */
  func aendere(_ f: (inout Werte) -> Void) {
    var w = werte; f(&w); guard w != werte else { return }
    werte = w; werk.werte = w; speicher.werteSpeichern(w); gleicheAb()
  }

  /* Eine Fahrt zum Ansehen: Kennzahlen, Zeit in den Zonen und, wenn sie auf einer Strecke lief, die Leistung über dem Profil */
  struct FahrtBlick { var d: FahrtDetail; var zonen: [Double]; var bahn: Bahn?; var ueber: [Double?]; var rolle: Bool; var strava: Bool
    /* für die Kurven, die man abfahren kann: gleich viele Stützstellen je Reihe, Schritt in Sekunden */
    var schritt = 1.0; var watt: [Double] = []; var puls: [Double] = []; var kadenz: [Double] = []; var hoehe: [Double] = []; var reserve: [Double] = []
    var beste: [(dauer: Int, von: Int, watt: Double)] = []; var kurve: [Double?] = [];
    /* welche Runde es war; ort: wo man je Stützstelle auf ihr ist (0 bis 1, in jeder Runde von vorn) */
    var karte = Rundenkarte(); var ort: [Double] = []
  }
  func fahrtBlick(_ id: String) -> FahrtBlick? {
    guard let r = speicher.fahrt(id) else { return nil }
    let d = detail(r, ftpJetzt: werte.ftp), p = r.noW == true ? [] : r.p
    var b: Bahn?, ueber: [Double?] = []
    if let st = runden.first(where: { $0.id == r.routeId }), let dist = r.dist, !p.isEmpty { let x = WattbuchKern.bahn(st, rev: r.rev ?? false); b = x; ueber = ueberStrecke(p, dist, laenge: x.dist) }
    var f = FahrtBlick(d: d, zonen: zonen(p, ftp: d.ftp), bahn: b, ueber: ueber, rolle: r.trainer, strava: r.src == "strava" || id.hasPrefix("sv"))
    let n = max(p.count, r.hr?.count ?? 0), st = max(1, Int((Double(n) / 300).rounded(.up)))
    func duenn(_ a: [Double]?) -> [Double] {
      guard let a, a.count > 1, a.contains(where: { $0 != 0 }) else { return [] }
      return stride(from: 0, to: a.count, by: st).map { i in let t = a[i..<min(a.count, i + st)]; return t.reduce(0, +) / Double(t.count) }
    }
    let strecke = runden.first { $0.id == r.routeId }
    f.karte = rundenkarte(d, bahn: strecke.map { WattbuchKern.bahn($0, rev: r.rev ?? false) }, eigen: eigenerWeg(id), draussen: !r.trainer)
    if !f.karte.leer, f.karte.dist > 0, let g = r.dist, g.count > 1 {
      f.ort = stride(from: 0, to: g.count, by: st).map { i in let a = (g[i] - (f.karte.strecke == nil ? g[0] : 0)) / f.karte.dist; return a <= 1 ? max(0, a) : f.karte.strecke == nil ? 1 : a.truncatingRemainder(dividingBy: 1) }
    }
    f.schritt = Double(st); f.watt = duenn(p); f.puls = duenn(r.hr); f.kadenz = duenn(r.cad); if r.gain >= 5 { f.hoehe = duenn(r.alt?.map { $0 ?? 0 }) }
    if !p.isEmpty {
      f.reserve = duenn(reserveKurve(p, ftp: d.ftp).map { $0 * 100 })
      f.beste = ([5] + DAUERN).compactMap { s in bestesStueck(p, s).map { (s, $0.von, $0.watt) } }; f.kurve = bestesJe(p)
    }
    return f
  }
  /* Eine Strecke zum Ansehen: alle Versuche (schnellster zuerst), die Anstiege mit Bestzeit und die Leistung der
     besten und der letzten Fahrt über dem Profil */
  struct StreckeBlick {
    struct Lauf: Identifiable { var id: String, start: String, zeit: Double?, watt: Double?, km: Double }
    var bahn: Bahn; var laeufe: [Lauf]; var anstiege: [(seg: Segment, best: Double?, n: Int)]; var beste: [Double?]; var letzte: [Double?]; var minuten: Double
  }
  func streckeBlick(_ id: String) -> StreckeBlick? {
    guard let st = runden.first(where: { $0.id == id }) else { return nil }
    let b = WattbuchKern.bahn(st), vw = speicher.vorwissen(st, rev: false), segs = segmente(b)
    let alle = speicher.fahrten().filter { $0.routeId == id && $0.rev != true && $0.noW != true && !$0.p.isEmpty }
    var laeufe = alle.map { r -> StreckeBlick.Lauf in
      let rz = vw.laeufe.first { $0.id == r.id }.flatMap { zeitAuf(segs[0], $0.dist) }
      return .init(id: r.id, start: r.start, zeit: rz, watt: runde(r.p.reduce(0, +) / Double(r.p.count)), km: (r.dist?.last ?? 0) / 1000)
    }
    laeufe.sort { ($0.zeit ?? .infinity, $1.start) < ($1.zeit ?? .infinity, $0.start) }
    func ueber(_ i: String?) -> [Double?] { alle.first { $0.id == i }.flatMap { r in r.dist.map { ueberStrecke(r.p, $0, laenge: b.dist) } } ?? [] }
    let bester = laeufe.first { $0.zeit != nil }?.id ?? alle.last?.id, letzter = alle.last { $0.id != bester }?.id
    let masse = werte.weight + werte.bike
    return StreckeBlick(bahn: b, laeufe: laeufe, anstiege: segs.filter { $0.art == .anstieg }.map { s in let v = versuche(s, vw.laeufe); return (s, v.first?.zeit, v.count) },
                        beste: ueber(bester), letzte: ueber(letzter), minuten: fahrzeit(b, 0, b.dist, grundFuer(werte.ftp, minuten: 60), masse) / 60)
  }
  func fahrtDetail(_ id: String) -> FahrtDetail? { speicher.fahrt(id).map { detail($0, ftpJetzt: werte.ftp) } }
  /* Löschen (in der Oberfläche zwei Tipps): hier weg, für die anderen Geräte als gelöscht markiert; bei Strava bleibt die Fahrt */
  func loescheFahrt(_ id: String) {
    if id.hasPrefix("sv") { var st = routenStand; if !st.weg.contains(id) { st.weg.append(id); routenStand = st } }   // kommt von Strava nicht wieder
    if let g = garminZu[id]?.id { ausgeblendet.insert(g) }   // sonst käme sie von Garmin gleich wieder, hier und am anderen Gerät
    #if os(iOS)
    if let h = healthZu[id] { ausgeblendet.insert(h) }
    #endif
    let n = speicher.fahrtLoeschen(id); ladeBuch()
    if let a = abgleich { Task { await a.loesche(n); gleicheAb() } }
  }
  func loescheRunde(_ id: String) {
    if id.hasPrefix("sx") { var st = routenStand; if !st.weg.contains(id) { st.weg.append(id); routenStand = st } }   // kommt von Strava nicht wieder
    let n = speicher.streckeLoeschen(id)
    runden.removeAll { $0.id == id }; profile = runden.map { WattbuchKern.bahn($0, rev: false) }; wahl = min(wahl, max(0, runden.count - 1))
    werk.strecken = speicher.strecken(); ladeBuch()
    if let a = abgleich { Task { await a.loesche(n); gleicheAb() } }
  }
  /* Eigene Rad-Routen aus Strava als Strecken: nur am iPhone (der Fernseher bekommt sie über iCloud), höchstens einmal
     am Tag, auf Zuruf (Ziehen) frühestens nach einer Minute. Nie mit simulierter Rolle. */
  private struct RoutenStand: Codable { var am = 0.0; var weg: [String] = []; var fahrtenAm: Double?; var letzte: Double?; var draussenGanz: Bool? }
  private var routenStand: RoutenStand {
    get { (try? JSONDecoder().decode(RoutenStand.self, from: Data(contentsOf: speicher.ordner.appendingPathComponent("strava-routen.json")))) ?? RoutenStand() }
    set { if let d = try? JSONEncoder().encode(newValue) { try? d.write(to: speicher.ordner.appendingPathComponent("strava-routen.json"), options: .atomic) } }
  }
  /* Neue Radfahrten aus Strava als sv<ID> (nur am iPhone, stündlich oder beim Ziehen): ab einem Tag vor der jüngsten
     Aktivität, die schon gesehen wurde; beim ersten Mal ab der jüngsten Strava-Fahrt, die hier liegt. */
  func holeFahrten(sofort: Bool) {
    let st = routenStand, jetzt = Date().timeIntervalSince1970
    guard !Modell.faehrt, !sim, strava.verbunden, !holtFahrten, jetzt - (st.fahrtenAm ?? 0) > (sofort ? 60 : st.draussenGanz == true ? 3600 : 240) else { return }
    holtFahrten = true
    let alle = speicher.fahrten().map { (id: $0.id, start: $0.start) }
    let juengste = alle.filter { $0.id.hasPrefix("sv") }.compactMap { datum($0.start)?.timeIntervalSince1970 }.max()
    let seit = (st.letzte ?? juengste ?? jetzt - 30 * 86400) - 86400
    Task {
      defer { holtFahrten = false }
      do {
        let e = try await strava.fahrten(da: alle, weg: Set(st.weg), seit: seit, ftp: werte.ftp, weight: werte.weight)
        var s = routenStand; s.fahrtenAm = jetzt; s.letzte = e.letzte; routenStand = s
        /* Karten: die Wege der neuen Fahrten gleich mit, alles Ältere bei Strava einmal nachholen */
        var w = e.wege, mehr = speicher.draussenDazu(e.draussen)
        if st.draussenGanz != true, let a = try? await strava.wege() { w.merge(a.wege) { a, _ in a }; if speicher.draussenDazu(a.draussen, ganz: true) { mehr = true }; s = routenStand; s.draussenGanz = true; routenStand = s }
        if speicher.wegeDazu(w) { mehr = true }
        #if DEBUG
        print("Strava-Fahrten: neu", e.neu.count)
        #endif
        guard !e.neu.isEmpty else { if mehr { ladeBuch(); gleicheAb() }; return }
        e.neu.forEach(speicher.fahrtSpeichern)
        ladeBuch(); gleicheAb()
        warteschlange.append(Ereignis(.hinweis, kopf: "Strava", e.neu.count == 1 ? "1 Fahrt geholt" : "\(e.neu.count) Fahrten geholt", ms: 4000))
      } catch {
        var s = routenStand; s.fahrtenAm = jetzt - 3600 + 600; routenStand = s   // in zehn Minuten noch einmal
        if sofort { warteschlange.append(Ereignis(.hinweis, kopf: "Strava", "Fahrten kommen gerade nicht", ms: 4000)) }
        #if DEBUG
        print("Strava-Fahrten: Fehler", error)
        #endif
      }
    }
  }
  func holeRouten(sofort s: Bool = false) {
    var sofort = s
    #if DEBUG
    if ProcessInfo.processInfo.arguments.contains("-routen") { sofort = true }   // zum Prüfen: nicht auf den nächsten Tag warten
    /* einmalig zum Aufräumen: Rollenfahrten von heute unter zwei Minuten zeigen (-kurzzeig) oder löschen (-kurzweg) */
    let arg = ProcessInfo.processInfo.arguments
    if !kurzGeprueft, arg.contains("-kurzzeig") || arg.contains("-kurzweg") {
      kurzGeprueft = true
      let heute = Calendar.current.startOfDay(for: Date())
      for r in speicher.fahrten() where r.id.hasPrefix("r") && r.src == nil && max(r.p.count, r.hr?.count ?? 0) < Fahrwerk.mindestens && (datum(r.start) ?? .distantPast) >= heute {
        print("Kurzfahrt:", r.id, r.p.count, "s", r.start, arg.contains("-kurzweg") ? "gelöscht" : "")
        if arg.contains("-kurzweg") { loescheFahrt(r.id) }
      }
    }
    #endif
    holeFahrten(sofort: sofort)
    let st = routenStand, jetzt = Date().timeIntervalSince1970
    guard !Modell.faehrt, !sim, strava.verbunden, !holtRouten, jetzt - st.am > (sofort ? 60 : 86400) else { return }
    holtRouten = true
    Task {
      defer { holtRouten = false }
      do {
        let neu = try await strava.routen(da: Set(speicher.strecken().map(\.id)), weg: Set(st.weg))
        var s = routenStand; s.am = jetzt; routenStand = s
        #if DEBUG
        print("Strava-Routen: neu", neu.count)
        #endif
        guard !neu.isEmpty else { return }
        neu.forEach(speicher.streckeSpeichern)
        let alle = speicher.strecken(), vorher = runden.indices.contains(wahl) ? runden[wahl].id : nil
        werk.strecken = alle
        runden = alle.filter { $0.test != true && $0.frei != true }.sorted { $0.dist < $1.dist }
        profile = runden.map { WattbuchKern.bahn($0, rev: false) }
        wahl = runden.firstIndex { $0.id == vorher } ?? 0
        ladeBuch(); gleicheAb()
        warteschlange.append(Ereignis(.hinweis, kopf: "Strava", neu.count == 1 ? "1 Strecke geholt" : "\(neu.count) Strecken geholt", ms: 4000))
      } catch {
        var s = routenStand; s.am = jetzt - 86400 + 3600; routenStand = s   // in einer Stunde noch einmal
        if sofort { warteschlange.append(Ereignis(.hinweis, kopf: "Strava", "Strecken kommen gerade nicht", ms: 4000)) }
        #if DEBUG
        print("Strava-Routen: Fehler", error)
        #endif
      }
    }
  }
  /* FTP und Gewicht von Hand; seit wann die FTP gilt, steht dabei (eine von Hand gesenkte FTP bleibt gesenkt) */
  func setze(ftp: Double? = nil, gewicht: Double? = nil) {
    var w = werte
    if let f = ftp, f != w.ftp {
      if (w.ftpAm.flatMap { datum($0) } ?? .distantPast).timeIntervalSinceNow < -600 { w.ftpVor = w.ftp }
      w.ftp = min(600, max(60, f)); w.ftpAm = isoText(Date())
    }
    if let g = gewicht { w.weight = min(200, max(30, g)) }
    werte = w; werk.werte = w; speicher.werteSpeichern(w); rechnePlan(); gleicheAb()
  }

  /* ---------- Was die Oberfläche auslöst ---------- */
  func befehl(_ b: Befehl) { werk.befehl(b); z = werk.zustand }
  func waehle(_ i: Int, rev r: Bool? = nil) {
    guard !runden.isEmpty, z.phase == .lobby else { return }
    art = .runde; wahl = (i % runden.count + runden.count) % runden.count; rev = r ?? rev
    bahn = WattbuchKern.bahn(runden[wahl], rev: rev)
    if profile.count != runden.count { profile = runden.map { WattbuchKern.bahn($0, rev: false) } }
    if let b = bahn {
      let w = speicher.werte(), masse = w.weight + w.bike
      var min = fahrzeit(b, 0, b.dist, w.ftp * 0.75, masse) / 60; min = fahrzeit(b, 0, b.dist, grundFuer(w.ftp, minuten: min), masse) / 60
      minuten = Int(runde(min / 5) * 5)
    }
    merkeVorwissen()
    werk.befehl(.wahl(streckeId: runden[wahl].id, rev: rev, basis: tagBasis, oben: tagOben, coach: false))   // eine gewählte Strecke fährt man ohne Coach, er lässt sich in der Fahrt zuschalten
  }
  func waehleFrei() {
    guard z.phase == .lobby else { return }
    art = .frei; bahn = WattbuchKern.bahn(frei); minuten = nil; rivaleDauer = nil
    werk.befehl(.wahl(streckeId: frei.id, rev: false, basis: tagBasis, oben: tagOben))
  }
  func waehleTest() {
    guard z.phase == .lobby else { return }
    art = .test; bahn = WattbuchKern.bahn(test); minuten = nil; rivaleDauer = nil
    werk.befehl(.wahl(streckeId: test.id, rev: false))
  }
  func losfahren() {
    switch art {
    case .frei: befehl(.start(streckeId: frei.id, rev: false, basis: tagBasis, oben: tagOben))
    case .test: befehl(.test)
    case .runde: if runden.indices.contains(wahl) { befehl(.start(streckeId: runden[wahl].id, rev: rev, basis: tagBasis, oben: tagOben, coach: false)) }
    }
  }
  private func merkeVorwissen() {
    guard art == .runde, runden.indices.contains(wahl) else { return }
    let v = speicher.vorwissen(runden[wahl], rev: rev)
    werk.vorwissen[Fahrwerk.schluessel(runden[wahl].id, rev)] = v; rivaleDauer = v.rivale?.dauer
  }
}

/* Am iPhone gibt es keine Rolle: eine Quelle, die nichts liefert */
@MainActor final class Stumm: Geraetequelle {
  let stand: [GeraetArt: GeraetStand] = [:], namen: [GeraetArt: String] = [:], kadenzVon: GeraetArt? = nil
  func eingang() -> Eingang { Eingang() }
  func steuere(grade: Double, erg: Double?) {}
}
