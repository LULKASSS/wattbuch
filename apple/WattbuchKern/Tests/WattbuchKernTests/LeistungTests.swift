/* Leistungskurve und Fahrertyp (nur Apple). Alle Fahrten erfunden. */
import Foundation
import Testing
@testable import WattbuchKern

private func fahrt(_ id: String, tag: String, _ p: [Double]) -> FahrtKurz {
  var f = FahrtKurz(id: id, start: tag + "T10:00:00.000Z", name: "Test", zeit: Double(p.count), km: 0, hm: 0, tss: 0)
  f.bestes = bestesJe(p); return f
}

@Test func bestesJeDauerAusEinerFahrt() {
  /* 10 min 150 W, darin 30 s mit 400 W */
  let p = (0..<600).map { $0 >= 100 && $0 < 130 ? 400.0 : 150.0 }
  let b = bestesJe(p)
  #expect(b[0] == 400)                       // 15 s
  #expect(b[1] == 400)                       // 30 s
  #expect(b[2] == runde((30 * 400 + 30 * 150) / 60.0))   // 1 min
  #expect(b[5] == runde((30 * 400 + 570 * 150) / 600.0)) // 10 min
  #expect(b[6] == nil && b[7] == nil)        // zu kurz für 20 min und 1 h
}

@Test func kurveNimmtJeDauerDasBesteUndAchtetAufDenZeitraum() {
  let alt = fahrt("a", tag: "2026-01-05", [Double](repeating: 300, count: 1300))
  let neu = fahrt("b", tag: "2026-03-01", (0..<700).map { $0 < 60 ? 500.0 : 200.0 })
  let alle = leistungskurve([alt, neu]), jung = leistungskurve([alt, neu], ab: tagNr("2026-02-01T12:00:00.000Z"))
  #expect(alle[2] == 500)     // 1 min aus der neuen
  #expect(alle[6] == 300)     // 20 min nur aus der alten
  #expect(jung[6] == nil)     // im Zeitraum keine 20 min
  #expect(jung[0] == 500)
}

@Test func fahrertypNachDerFormDerKurve() {
  let ftp = 250.0
  func kurve(_ f: [Double]) -> [Double?] { DAUERN.indices.map { ftp * FORM[$0] * f[$0] } }
  /* genau die übliche Form: Allrounder ohne Lücke */
  let rund = fahrertyp(kurve([1, 1, 1, 1, 1, 1, 1, 1]), ftp: ftp)
  #expect(rund?.name == "Allrounder" && rund?.luecke == nil)
  /* stark über 1–2 min, schwach über 5–10 min */
  let punch = fahrertyp(kurve([1.05, 1.05, 1.2, 1.2, 0.9, 0.9, 1, 1]), ftp: ftp)
  #expect(punch?.name == "Puncheur" && punch?.staerke == .antritt && punch?.luecke == .berg)
  /* zu wenig Daten: nur zwei Bereiche */
  #expect(fahrertyp([300, 280, nil, nil, nil, nil, nil, nil], ftp: ftp) == nil)
  /* Werte fehlen in einem Bereich: der zählt nicht */
  let ohne = fahrertyp([nil, nil] + Array(kurve([1, 1, 1.1, 1.1, 1, 1, 0.92, 0.92])[2...]), ftp: ftp)
  #expect(ohne?.staerke == .antritt && ohne?.luecke == .ausdauer && ohne?.werte[0] == nil)
}
