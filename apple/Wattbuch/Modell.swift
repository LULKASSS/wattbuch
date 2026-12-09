/* Verbindet Fahrwerk, Geräte und Speicher und hält, was die Oberfläche zeigt. Zehnmal pro Sekunde ein Takt.
   Aufgenommen und gespeichert wird hier und im Paket, nie in einer Ansicht. */
import SwiftUI
import WattbuchKern
import WattbuchFunk

@MainActor @Observable final class Modell {
  private(set) var z = Zustand()
  private(set) var runden: [Strecke] = []
  private(set) var wahl = 0
  private(set) var rev = false
  private(set) var rivaleDauer: Int?
  private(set) var hinweis: Ereignis?
  private(set) var grossText: String?
  private(set) var namen: [GeraetArt: String] = [:]
  private(set) var funde: [Fund] = []
  private(set) var bahn: Bahn?
  private(set) var minuten: Int?            // Fahrzeit der gewählten Runde bei der Grundleistung
  private(set) var profile: [Bahn] = []     // die Runden für die kleinen Profile der Lobby
  let sim: Bool
  @ObservationIgnored private let ruhe = ProcessInfo.processInfo.arguments.contains("-ruhe")   // simulierte Rolle tritt in der Lobby nicht los
  let geraete: Geraete?
  let ecke = Ecke()
  let strava: Strava
  @ObservationIgnored private var bildNr = 0

  @ObservationIgnored private var werk: Fahrwerk
  @ObservationIgnored private let speicher: Speicher
  @ObservationIgnored private let quelle: any Geraetequelle
  @ObservationIgnored private var zuletzt = ProcessInfo.processInfo.systemUptime
  @ObservationIgnored private var warteschlange: [Ereignis] = []
  @ObservationIgnored private var hinweisBis = 0.0
  @ObservationIgnored private var grossBis = 0.0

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
    var strecken = speicher.strecken()
    if strecken.isEmpty { strecken = GEN_START.map { erzeuge($0.0, seed: $0.1) }; strecken.forEach(speicher.streckeSpeichern) }   // erster Start: drei erzeugte Runden
    if !strecken.contains(where: { $0.test == true }) { let t = testbahn(); strecken.append(t); speicher.streckeSpeichern(t) }
    werk = Fahrwerk(werte: speicher.werte(), strecken: strecken)
    if sim { quelle = SimGeraete(); geraete = nil } else { let g = Geraete(); quelle = g; geraete = g }
    runden = strecken.filter { $0.test != true }.sorted { $0.dist < $1.dist }
    /* Lag ein Journal herum: war es eben erst (Absturz mitten in der Fahrt), läuft die Fahrt weiter, sonst wird sie gerettet */
    if let j = speicher.journalLesen() {
      let ende = (datum(j.kopf.start) ?? .distantPast).addingTimeInterval(Double(j.sek.count) + 900)
      if !j.sek.isEmpty && ende > Date() { werk.setzeFort(j.kopf, j.sek) } else { speicher.journalRetten() }
    }
    /* Vorn steht die Runde, die zuletzt gefahren wurde, in ihrer Richtung */
    let letzte = speicher.fahrten().last { f in runden.contains { $0.id == f.routeId } }
    waehle(runden.firstIndex { $0.id == letzte?.routeId } ?? 0, rev: letzte?.rev ?? false)
    geraete?.starte()
    Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.takt() } }
  }

  private func takt() {
    let jetzt = ProcessInfo.processInfo.systemUptime, dt = jetzt - zuletzt; zuletzt = jetzt
    if let s = quelle as? SimGeraete { s.ziel = z.phase == .lobby ? (ruhe ? 0 : 150) : max(80, z.ziel) }
    let aus = werk.takt(dt: dt, quelle.eingang())
    if let r = speicher.verarbeite(aus.journal) { merkeVorwissen(); if !sim { strava.merke(r) } }   // mit simulierter Rolle nie zu Strava
    if let e = strava.meldet { warteschlange.append(e); strava.gezeigt() }
    quelle.steuere(grade: aus.grade, erg: aus.erg)
    let neu = werk.zustand
    if neu.streckeId != z.streckeId || neu.rev != z.rev || bahn == nil { bahn = werk.rt ?? runden.indices.contains(wahl).then { WattbuchKern.bahn(runden[wahl], rev: rev) } }
    if neu != z { z = neu }
    if namen != quelle.namen { namen = quelle.namen }
    if let g = geraete, funde != g.funde { funde = g.funde }
    zeige(aus.ereignisse, jetzt)
    /* Die Ecke: fünfmal pro Sekunde ein Bild; zu sehen, solange die Rolle verbunden ist */
    bildNr += 1
    if ecke.moeglich && bildNr % 2 == 0 { ecke.zeige(z, name: runden.indices.contains(wahl) ? runden[wahl].name : "", bahn: bahn); ecke.setze(z.geraete[.rolle] == .an, gemerkt: sim || geraete?.gemerkt[.rolle] != nil) }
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

  /* ---------- Was die Oberfläche auslöst ---------- */
  func befehl(_ b: Befehl) { werk.befehl(b); z = werk.zustand }
  func waehle(_ i: Int, rev r: Bool? = nil) {
    guard !runden.isEmpty, z.phase == .lobby else { return }
    wahl = (i % runden.count + runden.count) % runden.count; rev = r ?? rev
    bahn = WattbuchKern.bahn(runden[wahl], rev: rev)
    if profile.count != runden.count { profile = runden.map { WattbuchKern.bahn($0, rev: false) } }
    if let b = bahn {
      let w = speicher.werte(), masse = w.weight + w.bike
      var min = fahrzeit(b, 0, b.dist, w.ftp * 0.75, masse) / 60; min = fahrzeit(b, 0, b.dist, grundFuer(w.ftp, minuten: min), masse) / 60
      minuten = Int(runde(min / 5) * 5)
    }
    merkeVorwissen()
    werk.befehl(.wahl(streckeId: runden[wahl].id, rev: rev))
  }
  func losfahren() { guard runden.indices.contains(wahl) else { return }; befehl(.start(streckeId: runden[wahl].id, rev: rev)) }
  private func merkeVorwissen() {
    guard runden.indices.contains(wahl) else { return }
    let v = speicher.vorwissen(runden[wahl], rev: rev)
    werk.vorwissen[Fahrwerk.schluessel(runden[wahl].id, rev)] = v; rivaleDauer = v.rivale?.dauer
  }
}
private extension Bool { func then<T>(_ f: () -> T) -> T? { self ? f() : nil } }
