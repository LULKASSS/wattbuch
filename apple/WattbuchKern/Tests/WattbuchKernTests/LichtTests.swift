/* Licht der Welt, dieselben Erwartungen wie in test/kern/licht.test.ts */
import Foundation
import Testing
@testable import WattbuchKern

@Suite struct LichtTests {
  @Test func tageslauf() {
    #expect(Tageslicht.nach(120) == Tageslicht(abend: 0, nacht: 0))
    #expect(Tageslicht.nach(900) == Tageslicht(abend: 1, nacht: 0))
    #expect(Tageslicht.nach(1700).nacht == 1)
    let e = Tageslicht.nach(2639.9); #expect(e.abend < 0.01 && e.nacht == 0)
  }
  @Test func fahrtwindErstWennEsSchnellWird() {
    #expect(windstaerke(0) == 0 && windstaerke(7) == 0 && windstaerke(11) > 0.3 && windstaerke(30) == 1)
  }
  /* Blick in Richtung w (0 = genau zur Sonne), die Sonne steht 12 Grad hoch */
  private func ort(_ w: Double, schub: Double = 0, hoch: Double = 0) -> (x: Double, y: Double, da: Double) {
    let l = (0.62 * 0.62 + 0.66 * 0.66).squareRoot(), h = 0.2 / (l * l + 0.04).squareRoot(), q = l / (l * l + 0.04).squareRoot()
    return sonnenort(zu: SIMD3(sin(w) * q, h, -cos(w) * q), fov: 60, seiten: 16.0 / 9, schub: schub, hoch: hoch)
  }
  @Test func sonneStehtImBildWoSieSteht() {
    let o = ort(0); #expect(o.da == 1 && abs(o.x - 0.5) < 1e-9 && o.y > 0.2 && o.y < 0.5)
    #expect(ort(.pi).da == 0)
    let v = ort(0, schub: 0.1, hoch: 0.125); #expect(abs(v.x - 0.6) < 1e-9 && abs(v.y - (o.y - 0.125)) < 1e-9)
  }
  @Test func strahlenLaufenAmBildrandWeichAus() {
    var vor = 1.0
    for g in 0...180 { let k = ort(Double(g) * .pi / 180).da; #expect(k <= vor + 1e-6 && vor - k < 0.12); vor = k }
    #expect(vor == 0)
  }
}
