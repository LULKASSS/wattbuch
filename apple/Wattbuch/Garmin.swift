/* Garmin am iPhone: der Schlüssel des Nutzers liegt im Schlüsselbund (nur auf diesem Gerät, nie in iCloud, nie im Log),
   die geholten Werte in garmin.json im Datenordner. Sie bleiben auf dem iPhone: Der Abgleich nimmt sie nicht mit.
   Geholt wird beim Öffnen (höchstens alle 30 min) und beim Ziehen: erst das Neue, dann Stück für Stück ein Jahr zurück.
   Bricht das ab, geht es beim nächsten Mal dort weiter. Nie mit simulierter Rolle. */
#if os(iOS)
import Foundation
import Security
import WattbuchKern

@MainActor @Observable final class Garmin {
  enum Stand: Equatable { case aus, laedt, da, schluessel, warten, fehler }
  private(set) var stand = Stand.aus
  private(set) var buch = GarminBuch()
  private(set) var am: Date?
  private(set) var verbunden = false
  @ObservationIgnored var geaendert: (() -> Void)?
  @ObservationIgnored private let datei: URL
  @ObservationIgnored private let sim: Bool
  @ObservationIgnored private var abruf: GarminAbruf?
  @ObservationIgnored private var lauf: Task<Void, Never>?
  @ObservationIgnored private var gesperrtBis = Date.distantPast
  private static let jahr = 365, dienst = "de.rueckborn.wattbuch.garmin"

  init(ordner: URL, sim: Bool) {
    datei = ordner.appendingPathComponent("garmin.json"); self.sim = sim
    guard !sim else { return }
    if let d = try? Data(contentsOf: datei), var b = try? JSONDecoder().decode(GarminBuch.self, from: d) { b.auffrischen(); buch = b }
    if let k = Self.lies() { abruf = Self.neu(k); verbunden = true; stand = .da }
  }
  private static func neu(_ schluessel: String) -> GarminAbruf {
    let sitzung = URLSession(configuration: .ephemeral)   // nichts davon landet in einem Zwischenspeicher
    return GarminAbruf(schluessel: schluessel) { r in let (d, a) = try await sitzung.data(for: r); return (d, (a as? HTTPURLResponse)?.statusCode ?? 0) }
  }
  #if DEBUG
  func beispiel(_ b: GarminBuch) { buch = b; verbunden = true; stand = .da; am = Date() }
  #endif

  /* Schlüssel prüfen und merken; false = Garmin nimmt ihn nicht an, nil = Garmin nicht erreichbar */
  func verbinde(_ schluessel: String) async -> Bool? {
    let k = schluessel.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !sim, k.count >= 8, k.count < 4000, !k.contains(where: \.isWhitespace) else { return false }
    let a = Self.neu(k)
    do { try await a.pruefe() } catch GarminFehler.schluessel { return false } catch { return nil }
    Self.schreib(k); abruf = a; verbunden = true; gesperrtBis = .distantPast; hole(sofort: true); return true
  }
  /* Trennen: Schlüssel und alles Geholte weg von diesem iPhone */
  func trenne() {
    lauf?.cancel(); lauf = nil; Self.loesche(); try? FileManager.default.removeItem(at: datei)
    abruf = nil; verbunden = false; stand = .aus; am = nil; buch = GarminBuch(); geaendert?()
  }

  func hole(sofort: Bool = false) {
    guard let a = abruf, lauf == nil, Date() > gesperrtBis, sofort ? -(am?.timeIntervalSinceNow ?? -999) > 60 : -(am?.timeIntervalSinceNow ?? -9999) > 1800 else { return }
    stand = .laedt
    lauf = Task {
      var ende = Stand.da
      do {
        try await neues(a); am = Date(); try await frueheres(a)
      } catch GarminFehler.schluessel { ende = .schluessel }
      catch GarminFehler.zuViel { ende = .warten; gesperrtBis = Date().addingTimeInterval(3600) }
      catch { ende = .fehler; gesperrtBis = Date().addingTimeInterval(60) }
      guard !Task.isCancelled else { return }
      stand = ende; lauf = nil
    }
  }
  private func neues(_ a: GarminAbruf) async throws {
    let heute = tagNr(Date())
    /* zwei Tage Überlappung: Garmin trägt manches nach */
    var von = max(buch.bis.map { $0 - 2 } ?? heute - GarminAbruf.spanne + 1, heute - Self.jahr)
    while von <= heute {
      let bis = min(heute, von + GarminAbruf.spanne - 1), t = try await a.tage(von: von, bis: bis); try Task.checkCancellation()
      buch.nimm(tage: t); buch.ab = min(buch.ab ?? von, von); buch.bis = bis; von = bis + 1
    }
    let bekannt = Set(buch.fahrten.map(\.id)); var ab = 0
    while true {
      let (l, ende) = try await a.fahrten(ab: ab); try Task.checkCancellation()
      buch.nimm(fahrten: l); ab += 50
      if ende || !buch.alleFahrten || l.contains(where: { bekannt.contains($0.id) }) { break }
    }
    sichern()
  }
  /* Ein Jahr Tageswerte und die Aktivitäten der letzten drei Jahre, einmal */
  private func frueheres(_ a: GarminAbruf) async throws {
    let heute = tagNr(Date()), grenze = heute - Self.jahr; var leer = 0
    while let ab = buch.ab, ab > grenze {
      let von = max(grenze, ab - GarminAbruf.spanne), t = try await a.tage(von: von, bis: ab - 1); try Task.checkCancellation()
      leer = t.isEmpty ? leer + 1 : 0
      buch.nimm(tage: t); buch.ab = leer >= 2 ? grenze : von; sichern()   // acht Wochen nichts: davor gab es die Uhr nicht
    }
    var ab = buch.alleFahrten ? nil : Optional(buch.weiterAb ?? max(0, buch.fahrten.count / 50 * 50))
    while let x = ab {
      let (l, ende) = try await a.fahrten(ab: x); try Task.checkCancellation()
      buch.nimm(fahrten: l)
      if ende || (l.last.map { tagNr($0.start) < heute - 3 * 365 } ?? false) || x > 3000 { buch.alleFahrten = true; buch.weiterAb = nil; ab = nil } else { ab = x + 50; buch.weiterAb = ab }
      sichern()
    }
  }
  private func sichern() {
    if let d = try? JSONEncoder().encode(buch) { try? d.write(to: datei, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    geaendert?()
  }

  /* ---------- Schlüsselbund ---------- */
  private static var frage: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: dienst, kSecAttrAccount as String: "schluessel"] }
  private static func lies() -> String? {
    var f = frage, x: CFTypeRef?; f[kSecReturnData as String] = true
    return SecItemCopyMatching(f as CFDictionary, &x) == errSecSuccess ? (x as? Data).flatMap { String(data: $0, encoding: .utf8) } : nil
  }
  private static func schreib(_ k: String) {
    SecItemDelete(frage as CFDictionary); var f = frage
    f[kSecValueData as String] = Data(k.utf8); f[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    SecItemAdd(f as CFDictionary, nil)
  }
  private static func loesche() { SecItemDelete(frage as CFDictionary) }
}

/* Erfundene Tageswerte und Aktivitäten zum Ansehen im Simulator (nur mit -sim -beispiel) */
#if DEBUG
func beispielGarmin(_ fahrten: [FahrtKurz], heute: Int) -> GarminBuch {
  func z(_ i: Int, _ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }
  var b = GarminBuch(); b.ab = heute - 365; b.bis = heute; b.alleFahrten = true
  let last = Dictionary(grouping: fahrten, by: { tagVon($0) }).mapValues { $0.reduce(0) { $0 + $1.tss } }
  for i in 0..<300 {
    let t = heute - i, gestern = last[t - 1] ?? 0; var g = GarminTag()
    if z(i, 9) > 0.04 {
      let muede = gestern / 25
      g.hrv = (64 - Double(i) * 0.03 - muede + (z(i, 1) - 0.5) * 12).rounded(); g.hrvTief = 55; g.hrvHoch = 72
      g.ruhepuls = (49 + Double(i) * 0.016 + muede * 0.5 + (z(i, 2) - 0.5) * 3).rounded()
      let s = 25200 + (z(i, 3) - 0.45) * 7200; g.schlaf = s.rounded(); g.tief = (s * (0.16 + 0.07 * z(i, 4))).rounded(); g.rem = (s * (0.19 + 0.06 * z(i, 5))).rounded()
      g.leicht = s.rounded() - g.tief! - g.rem!; g.wach = (600 + 1800 * z(i, 6)).rounded(); g.schlafNote = (58 + 34 * (s - 21000) / 9000 + 6 * z(i, 7)).rounded()
      g.schlafNote = min(96, max(35, g.schlafNote!)); g.schlafVon = (1360 + 80 * z(i, 8)).truncatingRemainder(dividingBy: 1440).rounded(); g.schlafBis = (g.schlafVon! + (s + g.wach!) / 60).truncatingRemainder(dividingBy: 1440).rounded()
      g.bbHoch = min(100, (g.schlafNote! + 8).rounded()); g.bbTief = (14 + 18 * z(i, 10)).rounded(); g.stress = (24 + 16 * z(i, 11)).rounded(); g.atem = 13
      g.schritte = (4200 + 7600 * z(i, 12)).rounded()
    }
    if i % 9 == 0 { g.vo2 = ((52.4 - Double(i) * 0.014 + z(i, 13) * 0.5) * 10).rounded() / 10 }
    if i % 4 == 0 { g.gewicht = ((74.1 + Double(i) * 0.011 + z(i, 14) * 0.7) * 10).rounded() / 10 }
    b.tage[t] = g
  }
  for (i, f) in fahrten.enumerated() where i % 5 != 4 {
    let hz = [0.12, 0.38, 0.30, 0.15, 0.05].map { ($0 * f.zeit).rounded() }
    b.fahrten.append(GarminFahrt(id: "ga\(i)", start: f.start, name: f.name, sport: f.rolle ? "indoor_cycling" : "road_biking", rad: true, rolle: f.rolle, zeit: f.zeit, km: f.km, hm: f.hm, hr: f.hr, hrMax: 178, watt: f.avgW, wattMax: 640 + (z(i, 4) * 180).rounded(), np: f.np, kadenz: 86, kcal: (f.zeit / 6).rounded(),
      last: (f.tss * 1.7).rounded(), te: 2.4 + z(i, 1) * 1.8, teAnaerob: z(i, 2) * 2.4, wirkung: ["TEMPO", "AEROBIC_BASE", "LACTATE_THRESHOLD", "VO2MAX"][i % 4], bb: -(8 + z(i, 3) * 14).rounded(), vo2: 52, links: 49.4, b20: f.b20, bestes: f.bestes, zonen: f.zonen, pulsZonen: hz))
  }
  /* ältere Ausfahrten, die es nur bei Garmin gibt */
  for i in 0..<22 {
    let zeit = 4200 + 5400 * z(i, 21), w = 150 + 25 * z(i, 22), start = isoText(Date(timeIntervalSince1970: Double(heute - 150 - i * 6) * 86400 + 36000)), best = [2.9, 2.4, 1.95, 1.6, 1.36, 1.24, 1.15, 1.02].map { Double?(($0 * w).rounded()) }
    b.fahrten.append(GarminFahrt(id: "gaalt\(i)", start: start, name: ["Feierabendrunde", "Sonntagsrunde", "Schotter", "Hügelrunde"][i % 4], sport: i % 4 == 2 ? "gravel_cycling" : "road_biking", rad: true, rolle: false, zeit: zeit.rounded(), km: zeit / 3600 * 27, hm: (zeit / 9).rounded(), hr: 138, hrMax: 176, watt: w.rounded(), np: (w * 1.1).rounded(), kadenz: 84, kcal: (zeit / 5.5).rounded(),
      last: 150, te: 3.4, teAnaerob: 1.1, wirkung: "AEROBIC_BASE", bb: -18, vo2: 50, links: 49.7, b20: (w * 1.15).rounded(), bestes: best, zonen: [0.25, 0.4, 0.2, 0.1, 0.04, 0.01].map { ($0 * zeit).rounded() }, pulsZonen: [0.1, 0.4, 0.32, 0.15, 0.03].map { ($0 * zeit).rounded() }))
  }
  b.fahrten.sort { $0.start > $1.start }
  return b
}
#endif
#endif
