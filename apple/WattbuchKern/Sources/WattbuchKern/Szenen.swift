/* Was unterwegs passiert (nur Apple, Wunsch von Lukas, 23.12.2026): alle paar hundert Meter etwas anderes, fest je
   Strecke, damit man seine Runde wiedererkennt. Nur Bild: Tempo, Watt und Zeit rechnen nichts davon mit. */
import Foundation

public enum Szenenart: String, Sendable, CaseIterable { case tunnel, bruecke, dorf, viadukt, windrad, ballone, heuballen, stamm, baustelle, schafe, publikum, voegel }
public struct Szene: Sendable, Equatable, Identifiable {
  public var id: Int, art: Szenenart, s: Double, laenge: Double, seite: Double, saat: UInt32
  public var ende: Double { s + laenge }
  public var mitte: Double { s + laenge / 2 }
}
/* Stabil über Starts und Geräte hinweg (hashValue ist es nicht) */
public func saatAus(_ t: String) -> UInt32 { var h: UInt32 = 2166136261; for b in t.utf8 { h = (h ^ UInt32(b)) &* 16777619 }; return h == 0 ? 1 : h }

public func szenen(_ rt: Bahn, _ k: Kurve) -> [Szene] {
  guard k.len > 700 else { return [] }
  var z = Zufall(Int(saatAus(rt.id) &+ (rt.rev ? 77 : 0))), out: [Szene] = [], zuletzt: [Szenenart] = []
  func punkte(_ a: Double, _ b: Double) -> ClosedRange<Int> { let i = stelle(k, max(0, a)).0; return i...max(i, stelle(k, min(k.len, b)).0) }
  func biegung(_ a: Double, _ b: Double) -> Double { punkte(a, b).reduce(0) { max($0, abs(k.c[$1])) } }
  func steil(_ a: Double, _ b: Double) -> Double { stride(from: a, through: b, by: 25).reduce(0) { max($0, abs(gradeAt(rt, $1))) } }
  /* Kein anderes Stück der Straße in der Nähe (sonst steht der Berg des Tunnels auf der Rückfahrt) */
  func allein(_ a: Double, _ b: Double, _ weit: Double) -> Bool {
    let r = punkte(a, b), i = (r.lowerBound + r.upperBound) / 2, x = k.x[i], y = k.z[i], w = weit + (b - a) / 2, rand = Int(w * 1.7 / k.ds)
    for j in stride(from: 0, to: k.n, by: 2) where j < r.lowerBound - rand || j > r.upperBound + rand { if hypot(k.x[j] - x, k.z[j] - y) < w { return false } }
    return true
  }
  /* Publikum steht oben an jedem Anstieg */
  let gipfel = anstiege(rt).map { (max(60, $0.top - 110), min(k.len - 60, $0.top + 10)) }.filter { $0.1 > $0.0 }
  for g in gipfel { out.append(Szene(id: 0, art: .publikum, s: g.0, laenge: g.1 - g.0, seite: 1, saat: UInt32(z.r(1, 4e9)))) }
  let gewicht: [(Szenenart, Double)] = [(.tunnel, 1.5), (.bruecke, 1.5), (.dorf, 1.3), (.viadukt, 1.2), (.windrad, 0.9), (.ballone, 0.8), (.heuballen, 1.2), (.stamm, 1.3), (.baustelle, 1), (.schafe, 1.3), (.publikum, 0.6), (.voegel, 1)]
  func laenge(_ a: Szenenart) -> Double { switch a { case .tunnel: runde(z.r(110, 210)); case .bruecke: 64; case .dorf: runde(z.r(120, 190)); case .viadukt: 30; case .windrad: 160; case .ballone: 220; case .heuballen: 20; case .stamm, .baustelle: 60; case .schafe: 30; case .publikum: 90; case .voegel: 30 } }
  func passt(_ a: Szenenart, _ s: Double, _ l: Double) -> Bool {
    let e = s + l
    if e > k.len - 70 { return false }
    if gipfel.contains(where: { s < $0.1 + 40 && e > $0.0 - 40 }) { return false }
    switch a {
    case .tunnel: return biegung(s - 20, e + 20) < 1 / 95.0 && allein(s, e, 75)
    case .bruecke: return biegung(s - 40, e + 40) < 1 / 260.0 && steil(s, e) < 3 && allein(s, e, 130)
    case .viadukt: return biegung(s - 20, e + 20) < 1 / 200.0 && allein(s, e, 190)
    case .stamm, .baustelle: return biegung(s, e) < 1 / 90.0
    case .dorf: return steil(s, e) < 6 && allein(s, e, 60)
    default: return true
    }
  }
  var s = z.r(110, 170)
  while s < k.len - 120 {
    if let g = gipfel.first(where: { s < $0.1 + 40 && s + 30 > $0.0 - 40 }) { s = g.1 + z.r(60, 120); continue }
    var frei = gewicht.filter { !zuletzt.contains($0.0) }, gesetzt = false
    while !frei.isEmpty && !gesetzt {
      var w = z.rnd() * frei.reduce(0) { $0 + $1.1 }; let i = frei.firstIndex { w -= $0.1; return w <= 0 } ?? frei.count - 1, a = frei.remove(at: i).0, l = laenge(a)
      guard passt(a, s, l) else { continue }
      out.append(Szene(id: 0, art: a, s: s, laenge: l, seite: z.rnd() < 0.5 ? -1 : 1, saat: UInt32(z.r(1, 4e9))))
      zuletzt.append(a); if zuletzt.count > 4 { zuletzt.removeFirst() }
      s += l + z.r(90, 210); gesetzt = true
    }
    if !gesetzt { s += 50 }
  }
  out.sort { $0.s < $1.s }; for i in out.indices { out[i].id = i }
  return out
}

/* Hindernisse liegen halb auf der eigenen Spur (Mitte der Szene), der Fahrer zieht rechtzeitig daran vorbei: Meter nach
   links. Hängt nur an der Stelle, nicht am Tempo. Gesprungen wird nicht (Wunsch von Lukas, 23.12.2026). */
public func ausweichen(_ e: Szene, _ s: Double) -> Double {
  guard e.art == .stamm || e.art == .baustelle else { return 0 }
  let halb = e.art == .stamm ? 4.0 : 9, d = abs(s - e.mitte), t = min(1, max(0, (e.laenge / 2 - d) / (e.laenge / 2 - halb)))
  return 3.5 * t * t * (3 - 2 * t)
}
