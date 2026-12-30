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

/* Der Gurt lässt sich dem Powermeter vorziehen und bleibt vorn, auch nach einem Neustart; die Rolle steht immer zuerst */
@MainActor @Test func gurtStattPowermeter() throws {
  let ablage = try #require(UserDefaults(suiteName: "wattbuch-test-\(UUID())"))
  let g: [String: Gemerkt] = ["rolle": .init(id: UUID(), name: "D100"), "leistung": .init(id: UUID(), name: "PM"), "puls": .init(id: UUID(), name: "Gurt")]
  ablage.set(try JSONEncoder().encode(g), forKey: "geraete")
  let a = Geraete(ablage: ablage); a.platz = 2
  #expect(a.statt(.puls) == .leistung)
  a.bevorzuge(.puls)
  #expect(a.dran == [.rolle, .puls]); #expect(a.ruht == [.leistung]); #expect(a.statt(.leistung) == .puls)
  a.bevorzuge(.rolle)   // tut nichts, sie ist schon vorn
  let b = Geraete(ablage: ablage); b.platz = 2
  #expect(b.dran == [.rolle, .puls])
  b.waehle(.kadenz, Fund(id: UUID(), name: "Kurbel", arten: [.kadenz]))   // neu ausgesucht kommt dran
  #expect(b.dran == [.rolle, .kadenz])
}

/* Was die App in einem gefundenen Gerät sieht */
@Test func fundErkennen() {
  func f(_ a: Set<GeraetArt>) -> GeraetArt { Fund(id: UUID(), name: "", arten: a).art }
  #expect(f([.rolle]) == .rolle); #expect(f([.rolle, .kadenz]) == .rolle)
  #expect(f([.rolle, .leistung, .kadenz]) == .leistung)
  #expect(f([.puls]) == .puls); #expect(f([.kadenz]) == .kadenz)
}

/* Wer schon einmal Trittfrequenz geliefert hat, gilt auch im Stand als ihre Quelle (Lukas, 30.12.2026) */
@MainActor @Test func kadenzQuelleBleibtImStand() throws {
  let ablage = try #require(UserDefaults(suiteName: "wattbuch-test-\(UUID())"))
  let a = Geraete(ablage: ablage)
  a.waehle(.leistung, Fund(id: UUID(), name: "PM", arten: [.rolle, .leistung, .kadenz]))
  a.setzeStand(.leistung, .an)
  #expect(a.kadenzVon == nil)
  a.lieferteKadenz(.leistung)
  #expect(a.kadenzVon == .leistung)
  let b = Geraete(ablage: ablage); b.setzeStand(.leistung, .an)
  #expect(b.kadenzVon == .leistung)
  b.setzeStand(.leistung, .sucht)
  #expect(b.kadenzVon == nil)
}
