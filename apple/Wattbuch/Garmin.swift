/* Garmin am iPhone: der Schlüssel des Nutzers liegt im Schlüsselbund (nur auf diesem Gerät, nie in iCloud, nie im Log),
   die geholten Werte in garmin.json im Datenordner. Der Fernseher bekommt Tageswerte und Radfahrten verschlüsselt über das
   private iCloud (GarminPaket, Modell.gleicheAb), der Schlüssel bleibt hier.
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
  @ObservationIgnored var fertig: (() -> Void)?      // ein Abruf ist durch oder die Verbindung getrennt: Der Fernseher soll es wissen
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
    Self.schreib(k); abruf = a; verbunden = true; getrennt = false; gesperrtBis = .distantPast; hole(sofort: true); return true
  }
  /* Trennen: Schlüssel und alles Geholte weg von diesem iPhone, mit dem nächsten Abgleich auch vom Fernseher und aus iCloud */
  func trenne() {
    lauf?.cancel(); lauf = nil; Self.loesche(); try? FileManager.default.removeItem(at: datei)
    abruf = nil; verbunden = false; stand = .aus; am = nil; buch = GarminBuch(); getrennt = true; geaendert?(); fertig?()
  }

  /* Getrennt, aber der Fernseher hat das leere Paket noch nicht: bleibt gemerkt, auch wenn gerade kein Netz da ist */
  var getrennt: Bool { get { UserDefaults.standard.bool(forKey: "garminGetrennt") } set { UserDefaults.standard.set(newValue, forKey: "garminGetrennt") } }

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
      stand = ende; lauf = nil; fertig?()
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
#endif
