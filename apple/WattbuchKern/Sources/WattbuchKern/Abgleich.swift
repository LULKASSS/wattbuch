/* Abgleich zwischen den Apple-Geräten: Fahrten, Strecken und Werte liegen als Dateien im Datenordner und wandern über
   eine Wolke (in der App: der private Bereich von iCloud) zu den anderen Geräten. Regeln:
   - Erst holen, dann schicken.
   - Fahrten und Strecken ändern sich nie: Was es hier schon gibt, bleibt, wie es ist.
   - Werte, Saison und Wege (wo Draußen-Fahrten langgingen): Wer zuletzt ändert, gewinnt; eine Änderung hier, die noch
     nicht geschickt ist, geht vor.
   - Löschen: Die Zeile in der Wolke bleibt und wird nur als gelöscht markiert, die Datei verschwindet auf allen Geräten
     und kommt nicht wieder.
   - Was nur zu einem Gerät gehört (laufende Fahrt, gemerkte Bluetooth-Geräte, Warteschlangen), bleibt dort.
   Daneben gibt es Geheimes (Name beginnt mit "geheim/", etwa der Strava-Zugang und die Garmin-Werte für den Fernseher):
   Es liegt nie als Datei im Ordner, die App reicht es herein und bekommt es heraus, die Wolke legt es verschlüsselt ab. */
import Foundation
import CryptoKit

public struct Wolkensatz: Sendable, Equatable {
  public var name: String            // "fahrten/<id>.json", "strecken/<id>.json", "werte.json", "geheim/<was>"
  public var daten: Data?
  public var geloescht: Bool
  public init(name: String, daten: Data?, geloescht: Bool = false) { self.name = name; self.daten = daten; self.geloescht = geloescht }
}

/* Die Wolke: alles Geänderte seit einer Marke holen (nil = von Anfang an), Sätze schicken */
public protocol Wolke: Sendable {
  func hole(seit: Data?) async throws -> (saetze: [Wolkensatz], marke: Data?)
  func sende(_ saetze: [Wolkensatz]) async throws
}

public actor Abgleich {
  public struct Ergebnis: Sendable, Equatable { public var geholt: [String] = []; public var gesendet: [String] = []; public var geheim: [String: Data] = [:] }
  private struct Stand: Codable { var marke: Data?; var datei: [String: String] = [:]; var kennt: Int? }   // Name → Kennung dessen, was in der Wolke liegt ("weg" = dort gelöscht)
  /* Zahl der Dateiarten, die diese Fassung kennt. Eine ältere hat neue Arten überlesen, ihre Marke steht aber schon dahinter:
     Dann wird einmal von vorn geholt. */
  private static let arten = 2
  public static let geheim = "geheim/"
  private let ordner: URL, wolke: any Wolke, fm = FileManager.default
  private var stand: Stand
  private var geheimes: [String: Data] = [:]
  private var merk: URL { ordner.appendingPathComponent("abgleich.json") }

  public init(ordner: URL, wolke: any Wolke) {
    self.ordner = ordner; self.wolke = wolke
    stand = (try? JSONDecoder().decode(Stand.self, from: Data(contentsOf: ordner.appendingPathComponent("abgleich.json")))) ?? Stand()
    if stand.kennt != Abgleich.arten { stand.marke = nil; stand.kennt = Abgleich.arten }
  }
  /* Fahrten, die auf irgendeinem Gerät gelöscht wurden */
  public static func geloeschteFahrten(ordner: URL) -> Set<String> {
    let st = (try? JSONDecoder().decode(Stand.self, from: Data(contentsOf: ordner.appendingPathComponent("abgleich.json")))) ?? Stand()
    return Set(st.datei.filter { $0.key.hasPrefix("fahrten/") && $0.value.hasPrefix("weg") }.map { String($0.key.dropFirst(8).dropLast(5)) })
  }
  private func sichern() { if let d = try? JSONEncoder().encode(stand) { try? d.write(to: merk, options: .atomic) } }
  private func url(_ name: String) -> URL { ordner.appendingPathComponent(name) }
  private static func abdruck(_ d: Data) -> String { SHA256.hash(data: d).prefix(8).map { String(format: "%02x", $0) }.joined() }
  /* Kennung einer Datei, ohne sie zu lesen: Größe und Änderungszeit */
  private func kennung(_ name: String) -> String? {
    guard let a = try? fm.attributesOfItem(atPath: url(name).path), let g = a[.size] as? Int, let z = a[.modificationDate] as? Date else { return nil }
    return "\(g):\(Int(z.timeIntervalSince1970 * 1000))"
  }
  /* Was abgeglichen wird: nur diese Dateien, nichts sonst aus dem Ordner */
  private func dateien() -> [String] {
    var n: [String] = Abgleich.einzeln.filter { fm.fileExists(atPath: url($0).path) }
    for o in ["fahrten", "strecken"] { n += ((try? fm.contentsOfDirectory(atPath: url(o).path)) ?? []).filter { $0.hasSuffix(".json") }.sorted().map { o + "/" + $0 } }
    return n
  }
  /* einzelne Dateien, die sich ändern dürfen: Wer zuletzt ändert, gewinnt */
  private static let einzeln = ["werte.json", "saison.json", "wege.json"]
  private static func gehoertDazu(_ name: String) -> Bool {
    if einzeln.contains(name) { return true }
    let t = name.split(separator: "/", omittingEmptySubsequences: false)
    return t.count == 2 && (t[0] == "fahrten" || t[0] == "strecken") && t[1].hasSuffix(".json") && !t[1].hasPrefix(".") && !t[1].contains("..")
  }

  /* Geheimes zum Abgleich geben (geht beim nächsten Lauf mit, wenn es sich geändert hat) */
  public func setze(geheim name: String, _ daten: Data) { geheimes[Abgleich.geheim + name] = daten }
  /* Dieses Geheime ist hier nicht (mehr) da, etwa weil das System den Zwischenspeicher geräumt hat oder eine ältere Fassung
     es überlesen hat. Wurde es schon einmal geholt, kommt es sonst nicht wieder: Dann wird einmal von vorn geholt. */
  public func fehlt(geheim name: String) {
    guard stand.datei.removeValue(forKey: Abgleich.geheim + name) != nil else { return }
    stand.marke = nil; sichern()
  }
  /* Datei hier löschen und für die anderen als gelöscht markieren */
  public func loesche(_ name: String) {
    guard Abgleich.gehoertDazu(name), !Abgleich.einzeln.contains(name) else { return }
    try? fm.removeItem(at: url(name)); stand.datei[name] = "weg!"; sichern()
  }

  /* Ein Lauf: holen, anwenden, schicken. Wirft, wenn die Wolke nicht erreichbar ist; dann bleibt alles, wie es war. */
  @discardableResult public func lauf() async throws -> Ergebnis {
    var e = Ergebnis()
    let (saetze, marke) = try await wolke.hole(seit: stand.marke)
    for s in saetze {
      if s.name.hasPrefix(Abgleich.geheim) {
        guard let d = s.daten, !s.geloescht else { continue }
        let a = Abgleich.abdruck(d)
        if stand.datei[s.name] == a { continue }   // schon bekannt (oft das eigene Echo): was hier inzwischen neuer ist, bleibt und geht gleich hoch
        geheimes[s.name] = d   // sonst ginge beim nächsten Lauf der alte Stand von hier wieder hoch
        stand.datei[s.name] = a; e.geheim[String(s.name.dropFirst(Abgleich.geheim.count))] = d
        continue
      }
      guard Abgleich.gehoertDazu(s.name) else { continue }
      let da = fm.fileExists(atPath: url(s.name).path), merke = stand.datei[s.name]
      if s.geloescht {
        if da { try? fm.removeItem(at: url(s.name)); e.geholt.append(s.name) }
        stand.datei[s.name] = "weg"; continue
      }
      guard let d = s.daten, merke != "weg", merke != "weg!" else { continue }
      if Abgleich.einzeln.contains(s.name) {
        if da && merke != kennung(s.name) { continue }                        // hier geändert und noch nicht geschickt: das geht vor
        if da, (try? Data(contentsOf: url(s.name))) == d { stand.datei[s.name] = kennung(s.name); continue }
      } else if da { stand.datei[s.name] = kennung(s.name); continue }          // Fahrten und Strecken ändern sich nie
      try? fm.createDirectory(at: url(s.name).deletingLastPathComponent(), withIntermediateDirectories: true)
      do { try d.write(to: url(s.name), options: .atomic); stand.datei[s.name] = kennung(s.name); e.geholt.append(s.name) } catch {}
    }
    stand.marke = marke; sichern()

    var hin: [Wolkensatz] = [], danach: [String: String] = [:]
    for n in dateien() {
      let k = kennung(n)
      if let m = stand.datei[n], m == k || m == "weg" || m == "weg!" { continue }
      if let d = try? Data(contentsOf: url(n)) { hin.append(Wolkensatz(name: n, daten: d)); danach[n] = k }
    }
    for (n, m) in stand.datei where m == "weg!" { hin.append(Wolkensatz(name: n, daten: nil, geloescht: true)); danach[n] = "weg" }
    for (n, d) in geheimes where stand.datei[n] != Abgleich.abdruck(d) { hin.append(Wolkensatz(name: n, daten: d)); danach[n] = Abgleich.abdruck(d) }
    if !hin.isEmpty {
      try await wolke.sende(hin)
      for (n, m) in danach { stand.datei[n] = m }
      e.gesendet = hin.map(\.name).sorted(); sichern()
    }
    return e
  }
}
