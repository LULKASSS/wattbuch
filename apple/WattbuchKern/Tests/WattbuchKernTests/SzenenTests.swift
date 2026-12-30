import Testing
import Foundation
@testable import WattbuchKern

private var bahnen: [Bahn] { GEN_START.map { bahn(erzeuge($0.0, seed: $0.1), rev: false) } + [bahn(freibahn(), rev: false)] }

@Test func unterwegsPassiertImmerWasAberNieZweiDingeZugleich() {
  for rt in bahnen {
    let k = kurve(rt), e = szenen(rt, k)
    #expect(Double(e.count) > k.len / 700)
    #expect(Set(e.map(\.art)).count >= 8)
    for (a, b) in zip(e, e.dropFirst()) { #expect(b.s >= a.ende) }
    #expect(e.allSatisfy { $0.s >= 60 && $0.ende <= k.len - 50 })
    #expect(zip(e, e.dropFirst()).map { $1.s - $0.ende }.max()! < 900)
  }
}
@Test func dieselbeRundeZeigtImmerDasselbe() {
  let rt = bahnen[0], k = kurve(rt)
  #expect(szenen(rt, k) == szenen(rt, k))
  #expect(szenen(rt, k).map(\.s) != szenen(bahnen[1], kurve(bahnen[1])).map(\.s))
  #expect(saatAus("frei") == saatAus("frei"))
}
@Test func amHindernisWirdRechtzeitigUndWeichAusgewichen() {
  for art in Szenenart.allCases {
    let e = Szene(id: 0, art: art, s: 100, laenge: 60, seite: 1, saat: 1), q = stride(from: 90.0, through: 170, by: 0.1).map { ausweichen(e, $0) }
    #expect(q.first == 0 && q.last == 0 && zip(q, q.dropFirst()).allSatisfy { abs($1 - $0) < 0.04 })
    #expect(ausweichen(e, 130) == (art == .stamm || art == .baustelle ? 3.5 : 0))
  }
}

/* Landschaft, Szenen und Abstand zur Straße wie in der Mac-App (Vorgaben aus src/kern und src/buehne/welt). Die Mac-Fassung
   hält die Straße in einfacher Genauigkeit, daher die gröberen Schranken. */
@Test func weltWieAmMac() {
  var abstand: [Any] = []; let ist: [Any] = alleStrecken().map { st in
    let rt = bahn(st, rev: false), k = weltkurve(rt), nh = Naehe(k), l = landschaft(rt.id, rt.gain / max(1, rt.dist / 1000), k.max[1] - k.min[1])
    let orte: [(Double, Double)] = (0..<40).map { i in let p = Int(Double(i) / 39 * Double(k.n - 1)), w = Double(i) * 2.4, r = Double(4 + (i * 37) % 900); return (k.x[p] + cos(w) * r, k.z[p] + sin(w) * r) }
    abstand.append(orte.map { o -> [Double] in let a = nh.nah(o.0, o.1), b = nh.fern(o.0, o.1); return [a.d, a.y, b.d, b.y] })
    return ["id": rt.id, "land": baum(l), "n": k.n,
            "berge": Bergform.allCases.map { f -> [Double] in var m = l; m.form = f; return orte.indices.map { bergform(m, Double($0) * 411.5 - 7000, 5200 - Double($0) * 377.25) } },
            "seite": orte.prefix(12).map { richtung(l, $0.0, $0.1) }, "szenen": szenen(rt, k).map { [$0.art.rawValue, $0.s, $0.laenge, $0.seite, Double($0.saat)] as [Any] }] as [String: Any]
  }
  pruefe("welt", ist, tol: 2e-3); pruefe("abstand", abstand, tol: 5e-3)
}
@Test func landschaftJeStrecke() {
  let viele = (0..<200).map { landschaft("strecke\($0)", 10, 120) }
  for f in Bergform.allCases { #expect(viele.filter { $0.form == f }.count > 15) }
  for i in 0..<80 { #expect(landschaft("f\(i)", 3, 20).form != .spitzen); #expect(landschaft("b\(i)", 25, 900).form != .kuppen) }
}
