/* Simulierte Geräte für Simulator, Bilder und Tests der Oberfläche: Rolle, Gurt und Sensor sind sofort da, der Fahrer
   tritt ungefähr das Ziel. Wird nur mit dem Startargument -sim benutzt und spricht nie mit echten Geräten. */
import Foundation
import WattbuchKern

@MainActor public final class SimGeraete: Geraetequelle {
  public var stand: [GeraetArt: GeraetStand] = [.rolle: .an, .leistung: .aus, .puls: .an, .kadenz: .an]
  public var namen: [GeraetArt: String] = [.rolle: "Sim D100", .puls: "Sim Gurt", .kadenz: "Sim Kadenz"]
  public var ziel = 150.0          // was der Fahrer treten soll (setzt die App aus dem Zustand)
  public var tritt = true
  public private(set) var erg: Double?, grade = 0.0
  private var puls = 95.0, t = 0.0
  public var kadenzVon: GeraetArt? { [GeraetArt.kadenz, .leistung, .rolle].first { stand[$0] == .an } }
  public init() {}
  public func eingang() -> Eingang {
    t += 0.1
    let w = tritt ? max(0, ziel * (1 + 0.03 * sin(t * 1.7) + 0.02 * sin(t * 5.3))) : 0
    puls += ((tritt ? 95 + w * 0.28 : 90) - puls) * 0.004
    var e = Eingang(); e.stand = stand; e.watt = w; e.wattJetzt = w; e.wattSekunde = runde(w); e.puls = runde(puls); e.kadenz = tritt ? runde(86 + 4 * sin(t * 0.4)) : 0
    return e
  }
  public func steuere(grade: Double, erg: Double?) { self.grade = grade; self.erg = erg }
}
