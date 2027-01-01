/* Das Netz der Straßen für die Karte am iPhone und am Mac (src/kern/spuren.ts). Alle Wege sind erfunden. */
import Foundation
import Testing
@testable import WattbuchKern

private let METER = 1 / 111320.0                          // ein Meter in Breite; am Äquator auch in Länge
/* Weg über Stellen in Metern (Ost, Nord), um versatz verschoben */
private func weg(_ p: [(Double, Double)], versatz: Double = 0) -> [[Double]] { p.map { [($0.1 + versatz) * METER, 10 + ($0.0 + versatz) * METER] } }
private func meter(_ l: [[Wegpunkt]]) -> Double { l.reduce(0) { s, z in s + zip(z, z.dropFirst()).reduce(0) { $0 + hypot(($1.1.b - $1.0.b) / METER, ($1.1.l - $1.0.l) / METER) } } }

@Test func spurenWieAmMac() {
  func schleife(_ i: Int) -> [[Double]] {
    (0...400).map { k in let a = Double(k) / 400 * 2 * .pi, r = 0.05 * (1 + 0.3 * sin(a * 3 + Double(i % 5))); return [50.0123 + r * sin(a) + Double(i) * 1.3e-5, 9.0456 + r * 1.5 * (cos(a) - 1) + Double(i) * 0.7e-5] }
  }
  let n = spurnetz((0..<20).map(schleife) + [schleife(3).map { [$0[0] - 9, $0[1] + 4] }])
  let stufen = n.stufen.map { s -> [String: Any] in let p = s.flatMap { $0 }; return ["linien": s.count, "punkte": p.count, "b": p.reduce(0) { $0 + $1.b }, "l": p.reduce(0) { $0 + $1.l }] }
  /* die Stelle auf der Karte rechnet hier Apple selbst; nachgerechnet, damit der Mac seine Linien genau auf dessen Bild legt */
  func stelle(_ b: Double, _ l: Double) -> [Double] { let t: Double = tan(Double.pi / 4 + b * Double.pi / 360); return [(l + 180) / 360, 0.5 - log(t) / (2 * Double.pi)] }
  let welt = [stelle(0, 0), stelle(50, 9), stelle(-33.5, 151.2)]
  let neu27 = Array(repeating: 2027, count: 10), alt26 = Array(repeating: 2026, count: 80)
  let jahr = [[], [2027], [2027] + alt26.prefix(9) + [2025, 2025], neu27 + alt26, [2026, 2025, 2026, 2025]].map { kartenjahr($0) ?? 0 }
  #expect(jahr == [0, 2027, 2026, 2027, 2026])
  pruefe("spuren", ["meist": n.meist, "von": [n.von.b, n.von.l], "bis": [n.bis.b, n.bis.l], "stufen": stufen, "karte": welt, "jahr": jahr] as [String: Any], tol: 1e-7)
}
@Test func oftInStufen() {
  #expect([0, 1, 2, 3, 4, 7, 8, 15, 16, 200].map(oftStufe) == [0, 0, 1, 1, 2, 2, 3, 3, 4, 4])
  #expect(OFT.indices.map(oftName) == ["1×", "2–3×", "4–7×", "8–15×", "ab 16×"])
  #expect(spurnetz([]).leer && spurnetz([[[50, 10]], []]).leer && spurnetz([[[0, 0], [0, 0], [0, 0]]]).leer)
}
@Test func gemeinsameStrasseZaehltJedeFahrt() {
  /* Fünf Fahrten, leicht versetzt, teilen 3 km; danach fährt jede woanders hin */
  let w = (0..<5).map { i in weg([(0, 0), (3000, 0), (3000 + 2000 * cos(Double(i) * 0.5 - 1), 2000 * sin(Double(i) * 0.5 - 1))], versatz: Double(i) * 4) }
  let n = spurnetz(w)
  #expect(n.meist == 5)
  #expect(abs(meter(n.stufen[2]) - 3000) < 250)       // die gemeinsame Straße steht nur einmal da
  #expect(abs(meter(n.stufen[0]) - 10000) < 700)      // die fünf Äste je einmal
  #expect(n.stufen[3].isEmpty && n.stufen[4].isEmpty)
}
@Test func hinUndZurueckIstEineFahrt() {
  let n = spurnetz([weg([(0, 0), (4000, 0), (0, 3)])])
  #expect(n.meist == 1); #expect(abs(meter(n.stufen[0]) - 4000) < 200)
  /* zehn Runden um denselben Block ebenso */
  let r = spurnetz([weg((0..<10).flatMap { _ in [(0.0, 0.0), (800, 0), (800, 800), (0, 800)] } + [(0, 0)])])
  #expect(r.meist == 1); #expect(abs(meter(r.stufen[0]) - 3200) < 300)
}
@Test func kreuzungLeuchtetNichtAuf() {
  /* Zwanzig Fahrten nach Osten, eine quer darüber: Die Querstraße bleibt ganz auf der untersten Stufe */
  let n = spurnetz((0..<20).map { weg([(0, 0), (4000, 0)] + [(4010, 0)], versatz: Double($0 % 5)) } + [weg([(2000, -1500), (2000, 0), (2000, 1500)])])
  #expect(n.meist == 20); #expect(abs(meter(n.stufen[4]) - 4000) < 150)
  #expect(abs(meter(n.stufen[0]) - 3000) < 120); #expect(n.stufen[1...3].allSatisfy { meter($0) < 60 })
}
@Test func kehrenBleibenGanz() {
  /* Serpentine, deren Äste 40 m auseinanderliegen */
  var p: [(Double, Double)] = []; for k in 0..<8 { let y = Double(k) * 40, hin = k % 2 == 0; p.append((hin ? 0 : 500, y)); p.append((hin ? 500 : 0, y)) }
  let s = weg(p)
  #expect(abs(meter(spurnetz([s]).stufen[0]) - 4280) < 200)
}
@Test func gegendOhneUrlaub() {
  let hier = (0..<6).map { i in [[50.0, 9], [50.1, 9.1 + Double(i) * 0.01], [50.0, 9]] }, n = spurnetz(hier + [[[39.5, 2.7], [39.8, 3], [39.5, 2.7]]])
  #expect(n.von.b >= 49.99 && n.bis.b <= 50.11 && n.von.l >= 8.99 && n.bis.l <= 9.16)
  #expect(n.stufen[0].joined().contains { $0.b < 40 })  // gezeichnet wird sie trotzdem
}
@Test func genaueWegeBleibenHier() throws {
  let o = FileManager.default.temporaryDirectory.appendingPathComponent("wb-spuren-" + UUID().uuidString, isDirectory: true), sp = Speicher(ordner: o); defer { try? FileManager.default.removeItem(at: o) }
  #expect(sp.spuren().isEmpty); sp.spurenDazu(["1": "a"]); sp.spurenDazu(["2": "b"]); #expect(sp.spuren() == ["1": "a", "2": "b"])
  #expect(genauerWeg(["map": ["polyline": "abc", "summary_polyline": "x"]]) == "abc"); #expect(genauerWeg(["map": ["polyline": ""]]) == nil && genauerWeg([:]) == nil)
}
/* Viele Fahrten auf denselben zwölf Runden: Das Netz wächst mit den Straßen, nicht mit den Fahrten (150 davon optimiert gebaut eine halbe Sekunde) */
@Test func netzWaechstNurMitDenStrassen() {
  let w = (0..<36).map { i in (0...4000).map { k -> [Double] in let a = Double(k) / 4000 * 2 * .pi, r = 0.08 * (1 + 0.3 * sin(a * 3 + Double(i % 12))); return [50 + r * sin(a), 9 + r * 1.5 * cos(a)] } }
  func punkte(_ n: Spurnetz) -> Int { n.stufen.joined().reduce(0) { $0 + $1.count } }
  let eins = spurnetz(Array(w.prefix(12))), drei = spurnetz(w)
  #expect(Double(punkte(drei)) < Double(punkte(eins)) * 1.1); #expect(drei.meist >= 3 * eins.meist / 2)
}
