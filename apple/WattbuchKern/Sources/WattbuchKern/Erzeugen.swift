/* Erzeugte Runden (für den ersten Start und wenn keine eigene Strecke passt): Hügelrunde, Bergwertung, Flachstück.
   Abschnitte [km, Steigung %], daraus Höhen alle 25 m, als verbeulter Ring gelegt. Der Zufall ist derselbe wie in
   der TypeScript-Fassung: gleiche Kennung, gleiche Runde. */
import Foundation

public struct Zufall: Sendable {
  var x: UInt32
  public init(_ seed: Int) { let s = UInt32(truncatingIfNeeded: seed); x = s == 0 ? 1 : s }
  public mutating func rnd() -> Double { x ^= x << 13; x ^= x >> 17; x ^= x << 5; return Double(x) / 4294967296 }
  public mutating func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * rnd() }
}

public enum Rundenart: String, Sendable, CaseIterable {
  case huegel, berg, flach
  public var name: String { switch self { case .huegel: "Hügelrunde"; case .berg: "Bergwertung"; case .flach: "Flachstück" } }
  /* Die Reihenfolge der Zufallszahlen ist Teil der Rechnung: nicht umstellen */
  func plan(_ z: inout Zufall) -> [[Double]] {
    var a: [[Double]] = []
    switch self {
    case .huegel:
      var left = z.r(24, 36)
      while left > 0 {
        let up = z.r(1.2, 3.2), dn = z.r(1, 2.6), fl = z.r(0.8, 3)
        let g1 = z.r(-0.5, 0.8), g2 = z.r(3, 7.5), g3 = -z.r(3, 6)
        a += [[fl, g1], [up, g2], [dn, g3]]; left -= fl + up + dn
      }
    case .berg:
      let climb = z.r(7, 11)
      let l1 = z.r(3, 5), g1 = z.r(0, 1.5), l2 = z.r(1, 2), g2 = z.r(2, 4)
      a = [[l1, g1], [l2, g2]]
      var c = climb
      while c > 0 { let l = min(c, z.r(0.6, 1.8)), g = z.r(5, 10); a.append([l, g]); c -= l }
      let l3 = z.r(0.5, 1), g3 = z.r(1, 3), g4 = -z.r(5, 7), l5 = z.r(2, 4), g5 = z.r(-1, 0.5)
      a += [[l3, g3], [climb * 0.8, g4], [l5, g5]]
    case .flach:
      var left = z.r(32, 46)
      while left > 0 {
        let l = z.r(2, 6), g1 = z.r(-1, 1), l2 = z.r(0.3, 0.8), g2 = z.r(2, 4), l3 = z.r(0.3, 0.8), g3 = -z.r(2, 4)
        a += [[l, g1], [l2, g2], [l3, g3]]; left -= l + 1
      }
    }
    return a
  }
}
public let GEN_START: [(Rundenart, Int)] = [(.huegel, 7), (.berg, 23), (.flach, 41)]

/* Flache Bahn für den FTP-Test: 40 km im Kreis, keine Runde der Lobby */
public func testbahn() -> Strecke {
  let n = 1601, R = 40000 / (2 * Double.pi)
  var line: [[Double]] = []
  for i in 0...240 { let t = Double(i) / 240 * 2 * .pi; line.append([fest5(50 + R * cos(t) / 111320), fest5(10 + R * sin(t) / (111320 * cos(50 * .pi / 180)))]) }
  return Strecke(id: "ftptest", name: "FTP-Test", dist: 40000, step: 25, gain: 0, ele: Array(repeating: 100, count: n), line: line, test: true)
}

/* Freie Fahrt (nur Apple): eine flache Schleife, die sich wiederholt, solange getreten wird. Der Weg ist der einer
   erzeugten Runde, damit es in der Welt Kurven gibt; die Höhe bleibt gleich. Keine Runde der Lobby. */
public func freibahn() -> Strecke {
  var r = erzeuge(.flach, seed: 97, km: 16)
  r.id = "frei"; r.name = "Freie Fahrt"; r.gain = 0; r.ele = Array(repeating: 180, count: r.ele.count); r.gen = nil; r.frei = true
  return r
}

/* Strecke zu einer Fahrt, von der nur Höhe über Strecke bekannt ist (keine Orte): die Höhen sind die der Fahrt,
   der Weg ist eine erzeugte Schleife in der gefahrenen Länge. nil, wenn die Fahrt zu kurz blieb. */
public func ausFahrt(_ name: String, _ hoehe: [[Double]], seed: Int) -> Strecke? {
  let L = hoehe.last?[0] ?? 0
  if L < 1200 { return nil }
  var z = Zufall(seed)
  let n = max(40, min(1800, ganz(L / 100))), Rk = L / (2 * .pi * 1.03)
  let k0 = z.r(0.08, 0.18), k1 = z.r(0.05, 0.12), ph0 = z.r(0, 6), ph1 = z.r(0, 6), c0 = 50 + z.r(-1, 1), c1 = 10 + z.r(-1, 1)
  var pts: [[Double]] = [], j = 0
  for i in 0...n {
    let d = L * Double(i) / Double(n)
    while j < hoehe.count - 2 && hoehe[j + 1][0] < d { j += 1 }
    let a = hoehe[j], b = hoehe[min(j + 1, hoehe.count - 1)], f = b[0] > a[0] ? min(1, max(0, (d - a[0]) / (b[0] - a[0]))) : 0
    let t = Double(i) / Double(n) * 2 * .pi, rr = Rk * (1 + k0 * sin(3 * t + ph0) + k1 * sin(5 * t + ph1))
    pts.append([c0 + rr * cos(t) / 111320, c1 + rr * sin(t) / (111320 * cos(c0 * .pi / 180)), a[1] + (b[1] - a[1]) * f])
  }
  return try? ausPunkten(name, pts)
}

/* km: gewünschte Länge (für die Runde zum Tag); ohne Angabe die übliche Länge der Art */
public func erzeuge(_ art: Rundenart, seed: Int, km: Double? = nil) -> Strecke {
  var z = Zufall(seed)
  var ele: [Double] = [], h = z.r(120, 450)
  let plan = art.plan(&z), mal = km.map { $0 / plan.reduce(0) { $0 + $1[0] } } ?? 1
  for ab in plan {
    let n = max(1, ganz(ab[0] * mal * 40))
    for _ in 0..<n { h += 25 * (ab[1] + sin(Double(ele.count) / 9) * 0.6) / 100; ele.append(h) }
  }
  let n = ele.count, L = Double(n - 1) * 25, Rk = L / (2 * .pi)
  let k0 = z.r(0.08, 0.18), k1 = z.r(0.05, 0.12), ph0 = z.r(0, 6), ph1 = z.r(0, 6), c0 = 50 + z.r(-1, 1), c1 = 10 + z.r(-1, 1)
  var pts: [[Double]] = []
  for i in stride(from: 0, to: n, by: 4) {
    let t = Double(i) / Double(n - 1) * 2 * .pi, rr = Rk * (1 + k0 * sin(3 * t + ph0) + k1 * sin(5 * t + ph1))
    pts.append([c0 + rr * cos(t) / 111320, c1 + rr * sin(t) / (111320 * cos(c0 * .pi / 180)), ele[i]])
  }
  var rt = try! ausPunkten(art.name, pts)   // erzeugte Runden sind immer lang genug
  rt.id = "z\(art.rawValue)\(seed)" + (km.map { "k" + zahlText($0) } ?? ""); rt.gen = art.rawValue
  return rt
}
