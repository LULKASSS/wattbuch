/* Straße der Welt: Belag mit runder Kante, Rand in der Farbe der Steigung, dazu die Leuchtlinie, die in der Vorschau die
   Strecke nachzeichnet. In Stücken, damit nur gezeichnet wird, was zu sehen ist. Wie src/buehne/welt/strasse.ts. */
import RealityKit
import WattbuchKern

/* Querschnitt: Meter von der Mitte, Höhe, Neigung der Kante */
private let QUER: [(Double, Double, Double)] = [(-5.05, -0.42, -1), (-4.86, 0.02, -0.9), (-4.55, 0.125, -0.25), (-4.12, 0.12, 0), (4.12, 0.12, 0), (4.55, 0.125, 0.25), (4.86, 0.02, 0.9), (5.05, -0.42, 1)]
struct Strassenbau: Sendable {
  var stuecke: [(ecken: [Bahnecke], idx: [UInt16])] = [], linie: [Bahnecke] = [], linieIdx: [UInt32] = []
  init(_ k: Kurve) {
    let S = QUER.count, STUECK = 160, aus = k.rund ? 0 : Naehe.auslauf, m1 = k.n - 1
    for ab in stride(from: -aus, to: m1 + aus, by: STUECK) {
      let m = min(STUECK, m1 + aus - ab) + 1; var e: [Bahnecke] = [], idx: [UInt16] = []
      for q in 0..<m {
        let i0 = ab + q, i = min(m1, max(0, i0)), weiter = Double(i0 - i) * k.ds, n = V3(-k.tz[i], 0, k.tx[i]), p = V3(k.x[i] + k.tx[i] * weiter, k.y[i], k.z[i] + k.tz[i] * weiter), a = max(0, i - 3), b = min(m1, i + 3), steig = (k.y[b] - k.y[a]) / (Double(b - a) * k.len / Double(m1)) * 100
        for (j, (w, h, c)) in QUER.enumerated() {
          e.append(Bahnecke(p + n * w + V3(0, h, 0), normiert(n * c + V3(0, 1 - abs(c) * 0.5, 0)), w, Double(i0) / Double(m1) * k.len + 900, steig))
          if q < m - 1 && j < S - 1 { let v = q * S + j; idx += [v, v + 1, v + S, v + 1, v + S + 1, v + S].map { UInt16($0) } }
        }
      }
      stuecke.append((e, idx))
    }
    /* Leuchtlinie: Richtung zur Seite in der Normalen, Seite im Vierer; die Breite macht der Stoff aus der Entfernung */
    let dicht = max(1, k.n / 24000)
    for (nr, i) in stride(from: 0, to: k.n, by: dicht).enumerated() { let p = V3(k.x[i], k.y[i], k.z[i]), n = V3(-k.tz[i], 0, k.tx[i]); linie += [Bahnecke(p, n, -1), Bahnecke(p, n, 1)]; if nr > 0 { let a = UInt32(nr * 2 - 2); linieIdx += [a, a + 1, a + 2, a + 1, a + 3, a + 2] } }
  }
}
@MainActor final class Strasse {
  let wurzel = Entity(); private var linie: ModelEntity?
  init(_ b: Strassenbau, ziel: Double, _ s: Stoffe) {
    var belag = s.strasse; try? belag.setParameter(name: "uZiel", value: .float(Float(ziel + 900)))
    for t in b.stuecke { if let m = netzAus(t.ecken, t.idx) { wurzel.addChild(ModelEntity(mesh: m, materials: [belag])) } }
    if let m = netzAus(b.linie, b.linieIdx) { let e = ModelEntity(mesh: m, materials: [s.linie]); e.components.set(ModelSortGroupComponent(group: ModelSortGroup(depthPass: nil), order: 10)); wurzel.addChild(e); linie = e }
  }
  var leuchtet: Bool { get { linie?.isEnabled ?? false } set { if linie?.isEnabled != newValue { linie?.isEnabled = newValue } } }
}
