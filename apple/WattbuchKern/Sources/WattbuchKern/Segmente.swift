/* Segmente einer Runde: die ganze Runde und jeder größere Anstieg (ab 20 Hm). Jede Rollenfahrt auf derselben Strecke
   in derselben Richtung ist ein Versuch; die Zeit kommt aus ihren Metern pro Sekunde. Gespeichert wird davon nichts,
   es lässt sich aus Strecke und Fahrten jederzeit neu ausrechnen. */
public struct Segment: Sendable, Equatable, Identifiable {
  public enum Art: String, Sendable { case runde, anstieg }
  public var id: String, art: Art
  public var von: Double, bis: Double, len: Double, gain: Double, g: Double
}
public struct Lauf: Sendable, Equatable { public var id: String, start: String, dist: [Double]; public init(id: String, start: String, dist: [Double]) { self.id = id; self.start = start; self.dist = dist } }
public struct Versuch: Sendable, Equatable { public var fahrt: String, start: String, zeit: Double }

public func segmente(_ rt: Bahn) -> [Segment] {
  let kopf = rt.id + (rt.rev ? ":r" : ":h")
  var out = [Segment(id: kopf + ":runde", art: .runde, von: 0, bis: rt.dist, len: rt.dist, gain: rt.gain, g: 0)]
  for a in anstiege(rt) where a.gain >= 20 { out.append(Segment(id: "\(kopf):\(ganz(a.s))", art: .anstieg, von: a.s, bis: a.top, len: a.len, gain: runde(a.gain), g: a.g)) }
  return out
}
/* Sekunde (mit Bruchteil), zu der eine Fahrt s Meter erreicht hat; nil, wenn sie nicht so weit kam */
public func wann(_ dist: [Double], _ s: Double) -> Double? {
  let n = dist.count
  if n == 0 || dist[n - 1] < s - 3 { return nil }
  if s <= 0 { return 0 }
  var lo = 0, hi = n - 1
  while lo < hi { let m = (lo + hi) >> 1; if dist[m] < s { lo = m + 1 } else { hi = m } }
  let a = lo > 0 ? dist[lo - 1] : 0
  return Double(lo) + (dist[lo] > a ? min(1, (s - a) / (dist[lo] - a)) : 1)
}
public func zeitAuf(_ seg: Segment, _ dist: [Double]) -> Double? {
  guard let a = wann(dist, seg.von), let b = wann(dist, seg.bis), b > a else { return nil }
  return b - a
}
/* Alle Versuche auf einem Segment, schnellster zuerst (bei gleicher Zeit in der Reihenfolge der Fahrten) */
public func versuche(_ seg: Segment, _ laeufe: [Lauf]) -> [Versuch] {
  var out: [Versuch] = []
  for l in laeufe { if let z = zeitAuf(seg, l.dist) { out.append(Versuch(fahrt: l.id, start: l.start, zeit: z)) } }
  return out.enumerated().sorted { $0.element.zeit != $1.element.zeit ? $0.element.zeit < $1.element.zeit : $0.offset < $1.offset }.map(\.element)
}
