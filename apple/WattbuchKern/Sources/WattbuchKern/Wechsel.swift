/* Wechsel des Coachs (Wunsch von Lukas, 13.12.2026: „ich stelle eine Zahl ein und dann bleibt die Rolle einfach da“).
   Zwischen den Anstiegen streut der Coach Stücke ein, die das Ziel für eine Weile heben, und danach ein lockeres:
   Antritt (20–30 s, +30 %), Tempo (+12 %), Treppe (drei Stufen +6/+12/+18 %), danach Locker (−20 %), dann wieder das
   Niveau. Kein festes Programm: Art, Länge und Abstand würfelt jede Fahrt neu, nie zweimal dieselbe Art hintereinander.
   Kurze Fahrten (unter 25 min) und die freie Fahrt bekommen kürzere Stücke und Abstände, damit auch 15 Minuten etwas bieten.
   Am Berg und während des Einrollens gilt weiter die Rechnung des Coachs, das Fahrwerk entscheidet das (nur Apple). */
import Foundation

public struct Wechsel: Sendable {
  public enum Art: String, Sendable { case antritt = "Antritt", tempo = "Tempo", treppe = "Treppe", locker = "Locker" }
  public struct Stueck: Sendable, Equatable {
    public var art: Art, von: Double, bis: Double, gruppe: Int, stufen: [Double]
    public var dauer: Double { bis - von }
    public var hart: Bool { art != .locker }
    /* Faktor aufs Ziel nach el gefahrenen Sekunden (die Treppe steigt in gleich langen Stufen) */
    public func faktor(_ el: Double) -> Double {
      let i = Int(((el - von) / max(dauer, 1) * Double(stufen.count)).rounded(.down))
      return stufen[min(max(i, 0), stufen.count - 1)]
    }
  }
  public let stuecke: [Stueck]

  /* ab: Ende des Einrollens (s), dauer: geschätzte Fahrzeit (nil = freie Fahrt ohne Ende, dann vier Stunden) */
  /* oft: halbe Abstände; ohne: Arten, die nicht vorkommen sollen (sind alle abgewählt, gibt es keine Wechsel) */
  public init(wurf: UInt64, ab: Double, dauer: Double?, oft: Bool = false, ohne: Set<String> = []) {
    var z = Wuerfel(wurf)
    let erlaubt = [Art.antritt, .tempo, .treppe].filter { !ohne.contains($0.rawValue.lowercased()) }
    guard !erlaubt.isEmpty else { stuecke = []; return }
    let nah = oft ? 0.5 : 1.0
    let kurz = dauer.map { $0 < 1500 } ?? true, grenze = (dauer ?? 14400) - (dauer == nil ? 0 : 90)   // vor dem Ende Ruhe
    var t = ab + z.zahl(kurz ? 30 : 60, kurz ? 60 : 120, 15) * nah, g = 0, vorige: Art?
    var out: [Stueck] = []
    while true {
      let arten = erlaubt.count > 1 ? erlaubt.filter { Optional($0) != vorige } : erlaubt
      let art = arten[z.index(arten.count)]
      let len: Double, stufen: [Double], lock: Double
      switch art {
      case .antritt: len = z.zahl(20, 30, 5); stufen = [1.3]; lock = z.zahl(40, 60, 5)
      case .tempo: len = kurz ? z.zahl(60, 90, 15) : z.zahl(120, 180, 15); stufen = [1.12]; lock = z.zahl(60, 90, 15)
      default: len = kurz ? 90 : 135; stufen = [1.06, 1.12, 1.18]; lock = z.zahl(60, 90, 15)
      }
      if t + len + lock > grenze { break }
      out.append(Stueck(art: art, von: t, bis: t + len, gruppe: g, stufen: stufen))
      out.append(Stueck(art: .locker, von: t + len, bis: t + len + lock, gruppe: g, stufen: [0.8]))
      t += len + lock + z.zahl(kurz ? 30 : 75, kurz ? 75 : 180, 15) * nah
      g += 1; vorige = art
    }
    stuecke = out
  }
  /* Das Stück, in dem el liegt, und das nächste danach */
  public func stueck(_ el: Double) -> Stueck? { stuecke.first { el >= $0.von && el < $0.bis } }
  public func naechstes(_ el: Double) -> Stueck? { stuecke.first { $0.von > el } }
}

/* Kleiner fester Würfel (SplitMix64): gleicher Wurf, gleiche Fahrt. So lassen sich Wechsel testen. */
struct Wuerfel {
  private var x: UInt64
  init(_ wurf: UInt64) { x = wurf }
  mutating func naechste() -> UInt64 {
    x &+= 0x9E3779B97F4A7C15
    var z = x; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
    return z ^ (z >> 31)
  }
  mutating func index(_ n: Int) -> Int { Int(naechste() % UInt64(n)) }
  /* Zahl von a bis b in Schritten von s */
  mutating func zahl(_ a: Double, _ b: Double, _ s: Double) -> Double { a + Double(index(Int((b - a) / s) + 1)) * s }
}
