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
