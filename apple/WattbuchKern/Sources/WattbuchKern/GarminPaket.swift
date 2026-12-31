/* Garmin für den Fernseher (Wunsch von Lukas, 31.12.2026): Das iPhone holt die Werte, das Apple TV zeigt sie nur. Dazwischen
   liegt das private iCloud des Nutzers; der Abgleich legt das Paket dort verschlüsselt ab (Name „geheim/garmin“).
   Darin sind die Tageswerte und die Radfahrten, nie der Schlüssel und nie etwas aus Apple Health.
   Ein leeres Paket heißt: Garmin ist am iPhone getrennt, auch hier soll alles weg. */
import Foundation

public struct GarminPaket: Codable, Sendable, Equatable {
  public static let name = "garmin", wegName = "garminweg"
  public private(set) var tage: [Int: GarminTag] = [:]
  public private(set) var fahrten: [GarminFahrt] = []
  public init() {}
  /* ohne = Fahrten, die der Nutzer ausgeblendet hat; andere Sportarten braucht der Fernseher nicht */
  public init(_ b: GarminBuch, ohne: Set<String> = []) { tage = b.tage; fahrten = b.fahrten.filter { $0.rad && !ohne.contains($0.id) } }
  public var leer: Bool { tage.isEmpty && fahrten.isEmpty }
  public var buch: GarminBuch { var b = GarminBuch(); b.tage = tage; b.fahrten = fahrten; b.ab = tage.keys.min(); b.bis = tage.keys.max(); return b }

  /* Ein Satz in iCloud darf höchstens 1 MB haben. Ein Jahr Werte mit einigen hundert Fahrten bleibt gepackt weit darunter;
     wird es doch mehr, fällt das Älteste weg. Gleicher Inhalt ergibt dieselben Bytes, sonst ginge er jedes Mal neu hinauf. */
  public func gepackt(hoechstens: Int = 600_000) -> Data? {
    let e = JSONEncoder(); e.outputFormatting = .sortedKeys; var p = self
    while true {
      guard let d = try? e.encode(p), let z = try? (d as NSData).compressed(using: .lzfse) as Data else { return nil }
      if z.count <= hoechstens { return z }
      if p.tage.count + p.fahrten.count < 8 { return nil }
      p.fahrten.sort { $0.start > $1.start }; p.fahrten.removeLast(p.fahrten.count / 4)
      for t in p.tage.keys.sorted().prefix(p.tage.count / 4) { p.tage[t] = nil }
    }
  }
  public init?(gepackt d: Data) {
    guard let j = try? (d as NSData).decompressed(using: .lzfse) as Data, let p = try? JSONDecoder().decode(GarminPaket.self, from: j) else { return nil }
    self = p
  }

  /* Ausgeblendete Garmin-Fahrten wandern in beide Richtungen; jedes Gerät legt seine dazu, keine geht verloren */
  public static func packe(weg: Set<String>) -> Data? { let l = weg.filter { $0.hasPrefix("ga") }.sorted(); return l.isEmpty ? nil : try? JSONEncoder().encode(l) }
  public static func lies(weg d: Data) -> Set<String> { Set(((try? JSONDecoder().decode([String].self, from: d)) ?? []).filter { $0.hasPrefix("ga") }) }
}
