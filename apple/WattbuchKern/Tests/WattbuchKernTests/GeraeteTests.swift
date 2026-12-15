/* Ein Apple TV hält zwei Bluetooth-Geräte: Rolle und Powermeter gehen vor, Gurt und Kadenzsensor ruhen */
import Foundation
import Testing
import WattbuchKern
@testable import WattbuchFunk

@MainActor @Test func zweiPlaetzeRolleUndPowermeterZuerst() throws {
  let ablage = try #require(UserDefaults(suiteName: "wattbuch-test-\(UUID())"))
  let g: [String: Gemerkt] = ["rolle": .init(id: UUID(), name: "D100"), "leistung": .init(id: UUID(), name: "PM"),
                              "puls": .init(id: UUID(), name: "Gurt"), "kadenz": .init(id: UUID(), name: "Kurbel")]
  ablage.set(try JSONEncoder().encode(g), forKey: "geraete")
  let geraete = Geraete(ablage: ablage)
  geraete.platz = 2
  #expect(geraete.dran == [.rolle, .leistung])
  #expect(geraete.ruht == [.puls, .kadenz])
  geraete.vergiss(.leistung)   // ein ruhendes rückt nach
  #expect(geraete.dran == [.rolle, .puls])
  #expect(geraete.ruht == [.kadenz])
  geraete.platz = 8
  #expect(geraete.ruht.isEmpty)
}
