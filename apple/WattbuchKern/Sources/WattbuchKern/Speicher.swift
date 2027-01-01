/* Speicher: Dateien im Datenordner (eine je Fahrt und Strecke, werte.json) und das Journal der laufenden Fahrt.
   Gleiche Formate wie die App für Mac und Windows (app/daten.cjs). Das Journal bekommt jede aufgenommene Sekunde
   sofort angehängt; stürzt die App ab, wird daraus beim nächsten Start eine Fahrt oder sie läuft weiter. */
import Foundation

public final class Speicher {
  public let ordner: URL
  private let fm = FileManager.default
  private var griff: FileHandle?
  private var fahrtenKopie: [Fahrt]?   // alle Fahrten einmal gelesen: Am Apple TV sind es schnell über 10 MB, das bremste jeden Rundenwechsel
  private var werteKopie: Werte?
  private var fahrtenZahl = -1, fassung = 0
  private var journal: URL { ordner.appendingPathComponent("laufend.jsonl") }
  private func dir(_ n: String) -> URL { ordner.appendingPathComponent(n, isDirectory: true) }

  public init(ordner: URL) {
    self.ordner = ordner
    for n in ["strecken", "fahrten"] { try? fm.createDirectory(at: ordner.appendingPathComponent(n), withIntermediateDirectories: true) }
  }
  /* Der Abgleich hat Dateien geändert: beim nächsten Zugriff neu lesen */
  public func neuLesen() { fahrtenKopie = nil; werteKopie = nil; fahrtenZahl = -1; fassung += 1 }
  private func sicher(_ id: String) -> String { String(id.map { $0.isASCII && ($0.isLetter || $0.isNumber || "._~-".contains($0)) ? $0 : "_" }) }
  private func lies<T: Decodable>(_ url: URL, _ t: T.Type) -> T? { (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(t, from: $0) } }
  /* erst daneben schreiben, dann tauschen: nie eine halbe Datei */
  private func schreib<T: Encodable>(_ url: URL, _ x: T) { if let d = try? JSONEncoder().encode(x) { try? d.write(to: url, options: .atomic) } }
  private func alle<T: Decodable>(_ n: String, _ t: T.Type) -> [T] {
    ((try? fm.contentsOfDirectory(at: dir(n), includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { lies($0, t) }
  }

  public func strecken() -> [Strecke] { alle("strecken", Strecke.self) }
  public func streckeSpeichern(_ s: Strecke) { schreib(dir("strecken").appendingPathComponent(sicher(s.id) + ".json"), s) }
  public func werte() -> Werte { if let w = werteKopie { return w }; let w = lies(ordner.appendingPathComponent("werte.json"), Werte.self) ?? Werte(); werteKopie = w; return w }
  public func werteSpeichern(_ w: Werte) { werteKopie = w; schreib(ordner.appendingPathComponent("werte.json"), w) }
  /* Die Saison (das Ziel) im Format der Mac-App. Beendet heißt hier: eine leere Datei bleibt liegen, damit auch das
     Ende über den Abgleich zu den anderen Geräten kommt. */
  public func saison() -> Saison? { lies(ordner.appendingPathComponent("saison.json"), Saison.self) }
  public func saisonSpeichern(_ s: Saison?) { let u = ordner.appendingPathComponent("saison.json"); if let s { schreib(u, s) } else { try? Data("{}".utf8).write(to: u, options: .atomic) } }
  /* Wo die Draußen-Fahrten langgingen: Nummer bei Strava → Weg als Polyline, für die Karte (am Mac strava-wege.json) */
  public func wege() -> [String: String]? { lies(ordner.appendingPathComponent("wege.json"), [String: String].self) }
  /* neue dazulegen; geschrieben wird nur, wenn sich etwas ändert */
  @discardableResult public func wegeDazu(_ neu: [String: String]) -> Bool {
    let alt = wege(), alle = (alt ?? [:]).merging(neu) { _, n in n }; if alle == alt ?? [:] { return false }
    schreib(ordner.appendingPathComponent("wege.json"), alle); return true
  }
  /* Dieselben Wege genau, nur auf diesem iPhone und nicht im Abgleich: Sie sind groß und lassen sich jederzeit neu holen */
  public func spuren() -> [String: String] { lies(ordner.appendingPathComponent("spuren.json"), [String: String].self) ?? [:] }
  public func spurenDazu(_ neu: [String: String]) { if !neu.isEmpty { schreib(ordner.appendingPathComponent("spuren.json"), spuren().merging(neu) { _, n in n }) } }
  /* Welche davon draußen waren, auch Fahrten, die es hier nicht gibt (StravaFahrten.swift); ebenfalls nur auf diesem iPhone */
  public func draussen() -> [String: Draussen] { lies(ordner.appendingPathComponent("draussen.json"), [String: Draussen].self) ?? [:] }
  /* ganz: die Liste ist vollständig und ersetzt die alte. Wahr, wenn sich etwas ändert */
  @discardableResult public func draussenDazu(_ neu: [String: Draussen], ganz: Bool = false) -> Bool {
    let alt = draussen(), alle = ganz ? neu : alt.merging(neu) { _, n in n }; if alle == alt { return false }
    schreib(ordner.appendingPathComponent("draussen.json"), alle); return true
  }
  /* neu gelesen wird nur, wenn sich die Zahl der Dateien geändert hat (das Verzeichnis zu zählen kostet fast nichts) */
  public func fahrten() -> [Fahrt] {
    let n = (try? fm.contentsOfDirectory(atPath: dir("fahrten").path))?.count ?? 0
    if let f = fahrtenKopie, n == fahrtenZahl { return f }
    let f = alle("fahrten", Fahrt.self).sorted { $0.start < $1.start }; fahrtenKopie = f; fahrtenZahl = n; return f
  }
  /* Alle Fahrten zu lesen dauert (150 Stunden Fahrt sind 25 MB und gut eine Sekunde), und beim Start wartete das erste Bild
     darauf. Deshalb liest die App sie nach dem Start im Hintergrund: `lade` neben der Oberfläche, `uebernimm` legt sie hin,
     wenn sich seitdem nichts geändert hat. Wer sie vorher braucht, liest sie wie bisher selbst. */
  public var voll: Bool { fahrtenKopie != nil }
  public var ladung: @Sendable () -> (fahrten: [Fahrt], zahl: Int, fassung: Int) {
    let o = dir("fahrten"), f = fassung
    return {
      let d = ((try? FileManager.default.contentsOfDirectory(at: o, includingPropertiesForKeys: nil)) ?? [])
      let l = d.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { u in (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(Fahrt.self, from: $0) } }
      return (l.sorted { $0.start < $1.start }, d.count, f)
    }
  }
  public func uebernimm(_ l: (fahrten: [Fahrt], zahl: Int, fassung: Int)) { if fahrtenKopie == nil, l.fassung == fassung { fahrtenKopie = l.fahrten; fahrtenZahl = l.zahl } }
  /* Die Kennzahlen aller Fahrten, älteste zuerst. Sie liegen gemerkt in kurz.json (nur auf diesem Gerät, nicht im Abgleich);
     gelesen wird eine Fahrt nur, wenn ihre Datei neu oder anders ist. Die FTP von heute zählt nur bei Fahrten ohne eigene. */
  private struct Merk: Codable { var groesse: Int, am: Double, ftp: Double?, k: FahrtKurz }
  private struct Merker: Codable { var fassung: Int, zone: String, fahrten: [String: Merk] }
  public static let kurzFassung = 1   // erhöhen, wenn `kurz` anders rechnet oder mehr liefert
  public func kurze(ftpJetzt: Double) -> [FahrtKurz] {
    let u = ordner.appendingPathComponent("kurz.json"), zone = TimeZone.current.identifier, alt = lies(u, Merker.self).flatMap { $0.fassung == Speicher.kurzFassung && $0.zone == zone ? $0.fahrten : nil } ?? [:]
    var neu: [String: Merk] = [:], anders = false
    for d in ((try? fm.contentsOfDirectory(at: dir("fahrten"), includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])) ?? []) where d.pathExtension == "json" {
      let w = try? d.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]), n = d.lastPathComponent, groesse = w?.fileSize ?? -1, am = w?.contentModificationDate?.timeIntervalSince1970 ?? 0
      if let m = alt[n], m.groesse == groesse, abs(m.am - am) < 0.001, m.ftp == nil || m.ftp == ftpJetzt { neu[n] = m; continue }
      anders = true; if let f = lies(d, Fahrt.self) { neu[n] = Merk(groesse: groesse, am: am, ftp: f.ftp > 0 ? nil : ftpJetzt, k: kurz(f, ftpJetzt: ftpJetzt)) }
    }
    if anders || neu.count != alt.count { schreib(u, Merker(fassung: Speicher.kurzFassung, zone: zone, fahrten: neu)) }
    return neu.sorted { $0.key < $1.key }.map(\.value.k).sorted { $0.start < $1.start }
  }
  public func fahrt(_ id: String) -> Fahrt? { lies(dir("fahrten").appendingPathComponent(sicher(id) + ".json"), Fahrt.self) }
  /* Löschen: Datei weg; zurück kommt ihr Name im Abgleich, damit sie dort als gelöscht markiert wird */
  @discardableResult public func fahrtLoeschen(_ id: String) -> String { let n = "fahrten/" + sicher(id) + ".json"; try? fm.removeItem(at: ordner.appendingPathComponent(n)); fahrtenKopie = nil; fassung += 1; return n }
  @discardableResult public func streckeLoeschen(_ id: String) -> String { let n = "strecken/" + sicher(id) + ".json"; try? fm.removeItem(at: ordner.appendingPathComponent(n)); return n }
  public func fahrtSpeichern(_ r: Fahrt) { schreib(dir("fahrten").appendingPathComponent(sicher(r.id) + ".json"), r); fahrtenKopie = nil; fassung += 1 }

  /* Zeit für eine ganze Runde: Sekunden, bis die Länge der Strecke erreicht ist (alte Fahrten fahren danach weiter) */
  static func rundenzeit(_ dist: [Double]?, _ laenge: Double) -> Int {
    guard let d = dist, let l = d.last else { return 0 }
    let ziel = laenge - 5
    if l < ziel { return 0 }
    var lo = 0, hi = d.count - 1
    while lo < hi { let m = (lo + hi) >> 1; if d[m] < ziel { lo = m + 1 } else { hi = m } }
    return lo + 1
  }
  /* Frühere Rollenfahrten auf einer Strecke in einer Richtung (bis zum Ende der ersten Runde) und die schnellste
     ganze als Rivale. Alte Fahrten kennen nur den Streckennamen, die Gegenrichtung als Zusatz „ (umgekehrt)“. */
  public func vorwissen(_ st: Strecke, rev: Bool) -> Vorwissen {
    let um = " (umgekehrt)", laenge = st.dist > 0 ? st.dist : Double(st.ele.count - 1) * (st.step ?? 25)
    var laeufe: [Lauf] = [], beste: Lauf?
    for r in fahrten() {
      guard r.src != "strava", r.trainer, r.noW != true, let dist = r.dist, !dist.isEmpty else { continue }
      let passt = r.routeId != nil ? r.routeId == st.id : r.route.map { $0.hasSuffix(um) ? String($0.dropLast(um.count)) : $0 } == st.name
      guard passt, (r.rev ?? (r.route?.hasSuffix(um) ?? false)) == rev else { continue }
      let rz = Speicher.rundenzeit(dist, laenge), lauf = Lauf(id: r.id, start: r.start, dist: Array(dist.prefix(rz > 0 ? rz : dist.count)))
      laeufe.append(lauf)
      if rz > 0, beste == nil || rz < beste!.dist.count { beste = lauf }
    }
    return Vorwissen(laeufe: laeufe, rivale: beste.map { Rivale(start: $0.start, dist: $0.dist) })
  }

  /* ---------- Journal der laufenden Fahrt ---------- */
  private struct KopfZeile: Codable { var kopf: Fahrtkopf }
  private func zu() { try? griff?.close(); griff = nil }
  private func zeile(_ text: String) { guard let g = griff, let d = (text + "\n").data(using: .utf8) else { return }; try? g.write(contentsOf: d) }
  /* Was das Fahrwerk meldet, der Reihe nach wegschreiben. Gibt die Fahrt zurück, wenn eine fertig wurde. */
  @discardableResult public func verarbeite(_ schritte: [Journal]) -> Fahrt? {
    var fertig: Fahrt?
    for j in schritte {
      switch j {
      case let .start(kopf):
        zu(); guard let d = try? JSONEncoder().encode(KopfZeile(kopf: kopf)) else { break }
        try? (d + Data("\n".utf8)).write(to: journal); griff = try? FileHandle(forWritingTo: journal); _ = try? griff?.seekToEnd()
      case let .sekunde(x): zeile("[\(zahlText(x.p)),\(zahlText(x.hr)),\(zahlText(x.cad)),\(zahlText(x.spd)),\(zahlText(x.dist)),\(x.alt.map(zahlText) ?? "null")]")
      case let .kuerze(n): zeile("{\"kuerze\":\(n)}")
      case let .fertig(r): fahrtSpeichern(r); journalEnde(); fertig = r
      case .weg: journalEnde()
      }
    }
    return fertig
  }
  public func journalEnde() { zu(); try? fm.removeItem(at: journal) }
  /* Journal lesen: Kopf und alle Sekunden (Kürzungen der Auto-Pause eingerechnet) */
  public func journalLesen() -> (kopf: Fahrtkopf, sek: [Sekunde])? {
    guard let text = try? String(contentsOf: journal, encoding: .utf8) else { return nil }
    var kopf: Fahrtkopf?, sek: [Sekunde] = []
    for line in text.split(separator: "\n") {
      let d = Data(line.utf8)   // die letzte Zeile kann beim Absturz halb sein: dann passt nichts, weiter
      if let k = try? JSONDecoder().decode(KopfZeile.self, from: d) { kopf = k.kopf }
      else if let k = try? JSONDecoder().decode([String: Int].self, from: d), let n = k["kuerze"] { sek = Array(sek.prefix(n)) }
      else if let a = try? JSONDecoder().decode([Double?].self, from: d), a.count >= 6 { sek.append(Sekunde(p: a[0] ?? 0, hr: a[1] ?? 0, cad: a[2] ?? 0, spd: a[3] ?? 0, dist: a[4] ?? 0, alt: a[5])) }
    }
    return kopf.map { ($0, sek) }
  }
  /* Aus einem liegen gebliebenen Journal eine Fahrt machen (unter 10 s lohnt nicht) */
  @discardableResult public func journalRetten() -> Fahrt? {
    let j = journalLesen(); zu()
    defer { try? fm.removeItem(at: journal) }
    guard let j, j.sek.count >= Fahrwerk.mindestens else { return nil }   // unter zwei Minuten ist es keine Fahrt
    func falls(_ a: [Double]) -> [Double]? { a.contains { $0 > 0 } ? a : nil }
    let k = j.kopf, ms = Int(((datum(k.start) ?? Date()).timeIntervalSince1970 * 1000).rounded()), alt = j.sek.map(\.alt)
    let r = Fahrt(id: "r\(ms)neu", start: k.start, name: k.route.isEmpty ? "Rollentraining" : k.route, p: j.sek.map(\.p), hr: falls(j.sek.map(\.hr)), cad: falls(j.sek.map(\.cad)), spd: falls(j.sek.map(\.spd)), dist: falls(j.sek.map(\.dist)),
                  alt: alt.contains { $0 != nil } ? alt : nil, route: k.route.isEmpty ? nil : k.route, gain: 0, trainer: k.trainer, ftp: k.ftp, weight: k.weight, routeId: k.streckeId, rev: k.rev, ganz: false, app: "neu", gerettet: true)
    fahrtSpeichern(r)
    return r
  }
}
