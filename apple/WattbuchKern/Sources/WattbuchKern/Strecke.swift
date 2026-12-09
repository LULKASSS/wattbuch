/* Strecken: Höhe und Steigung an einer Stelle, Aufbau aus Punkten, Anstiege finden */
import Foundation

public let RSTEP = 25.0
/* Eine Strecke, fahrbereit in einer Richtung */
public struct Bahn: Sendable, Equatable {
  public var id: String, name: String
  public var dist: Double, step: Double
  public var ele: [Double], line: [[Double]]
  public var gain: Double
  public var loop: Bool, rev: Bool
}
public enum StreckenFehler: Error { case zuKurz }

public func hav(_ a: [Double], _ b: [Double]) -> Double {
  let R = 6371000.0, p1 = a[0] * .pi / 180, p2 = b[0] * .pi / 180, dp = p2 - p1, dl = (b[1] - a[1]) * .pi / 180
  let x = pow(sin(dp / 2), 2) + cos(p1) * cos(p2) * pow(sin(dl / 2), 2)
  return 2 * R * asin(min(1, x.squareRoot()))
}
/* Strecke fahrbereit machen, auf Wunsch in Gegenrichtung */
public func bahn(_ r: Strecke, rev: Bool = false) -> Bahn {
  let ele = rev ? Array(r.ele.reversed()) : r.ele, line = rev ? Array(r.line.reversed()) : r.line
  let step = (r.step ?? 0) > 0 ? r.step! : RSTEP
  let loop = line.count >= 2 && hav(line[0], line[line.count - 1]) < 300
  return Bahn(id: r.id, name: r.name, dist: Double(ele.count - 1) * step, step: step, ele: ele, line: line, gain: r.gain, loop: loop, rev: rev)
}
public func eleAt(_ rt: Bahn, _ d: Double) -> Double {
  guard rt.ele.count >= 2 else { return rt.ele.first ?? 0 }
  let x = clamp(d, 0, rt.dist) / rt.step, i = min(rt.ele.count - 2, Int(x.rounded(.down))), f = x - Double(i)
  return rt.ele[i] + (rt.ele[i + 1] - rt.ele[i]) * f
}
/* Steigung in Prozent, über 50 m gemittelt */
public func gradeAt(_ rt: Bahn, _ d: Double) -> Double {
  let a = clamp(d - 25, 0, rt.dist), b = clamp(d + 25, 0, rt.dist)
  return b > a ? clamp((eleAt(rt, b) - eleAt(rt, a)) / (b - a) * 100, -25, 25) : 0
}
public func fahrzeit(_ rt: Bahn, _ d0: Double, _ d1: Double, _ P: Double, _ m: Double) -> Double {
  var t = 0.0, x = d0
  while x < d1 { let s = min(rt.step, d1 - x); t += s / tempoBei(P, gradeAt(rt, x + s / 2), m); x += rt.step }
  return t
}
/* Auf fünf Nachkommastellen (Koordinaten) */
func fest5(_ x: Double) -> Double { Double(String(format: "%.5f", x)) ?? x }

/* Aus Punkten [Breite, Länge, Höhe] eine Strecke: Höhe alle 25 m, zweifach über 7 Punkte geglättet
   (Strava- und GPX-Höhen rauschen, sonst zuckt die Steigung an der Rolle), Linie auf höchstens 2000 Punkte */
public func ausPunkten(_ name: String, _ pts: [[Double]]) throws -> Strecke {
  guard pts.count >= 2 else { throw StreckenFehler.zuKurz }
  var xs = [0.0]
  for i in 1..<pts.count { xs.append(xs[i - 1] + hav(pts[i - 1], pts[i])) }
  let L = xs[xs.count - 1]
  if L < 1000 { throw StreckenFehler.zuKurz }
  let n = Int((L / RSTEP).rounded(.down)) + 1
  var ele: [Double] = [], j = 0
  for k in 0..<n {
    let x = Double(k) * RSTEP
    while j < xs.count - 2 && xs[j + 1] < x { j += 1 }
    let f = xs[j + 1] > xs[j] ? (x - xs[j]) / (xs[j + 1] - xs[j]) : 0
    ele.append(pts[j][2] + (pts[j + 1][2] - pts[j][2]) * clamp(f, 0, 1))
  }
  func sm(_ a: [Double]) -> [Double] {
    a.indices.map { i in var s = 0.0, c = 0.0; for q in max(0, i - 3)...min(a.count - 1, i + 3) { s += a[q]; c += 1 }; return s / c }
  }
  ele = sm(sm(ele))
  var gain = 0.0
  for i in 1..<ele.count where ele[i] > ele[i - 1] { gain += ele[i] - ele[i - 1] }
  let every = max(1, Int((Double(pts.count) / 2000).rounded(.up)))
  let line = pts.enumerated().filter { $0.offset % every == 0 || $0.offset == pts.count - 1 }.map { [fest5($0.element[0]), fest5($0.element[1])] }
  let id = "g\(ganz(L))-\(abs(ganz(pts[0][0] * 1e4 + pts[0][1] * 1e4)))"
  return Strecke(id: id, name: name, dist: Double(n - 1) * RSTEP, step: RSTEP, gain: runde(gain), ele: ele.map { runde($0 * 10) / 10 }, line: line)
}

/* Anstiege: ab 3 % im Schnitt, mindestens 200 m und 12 Hm. Kurze Dellen (bis 12 m runter, 400 m ohne neuen Gipfel)
   gehören dazu. over = Punkt hinter der Kuppe, ab dem es mit mehr als 2,5 % bergab geht (höchstens 300 m weiter). */
public struct Anstieg: Sendable, Equatable { public var s: Double, top: Double, over: Double, gain: Double, len: Double, g: Double }
public func anstiege(_ rt: Bahn) -> [Anstieg] {
  let e = rt.ele, st = rt.step, n = e.count
  var out: [Anstieg] = []
  func g(_ i: Int) -> Double { let a = max(0, i - 2), b = min(n - 1, i + 2); return (e[b] - e[a]) / (Double(b - a) * st) * 100 }
  var i = 0
  while i < n - 1 {
    if g(i) < 2 { i += 1; continue }
    var s = i, top = i, j = i
    while j < n - 1 { j += 1; if e[j] > e[top] { top = j }; if e[top] - e[j] > 12 || Double(j - top) * st > 400 { break } }
    while top - s > 4 && g(s) < 3 { s += 1 }
    let gain = e[top] - e[s], len = Double(top - s) * st
    if gain >= 12 && len >= 200 && gain / len * 100 >= 3 {
      var ov = Double(top) * st
      while ov < rt.dist && ov - Double(top) * st < 300 && gradeAt(rt, ov) > -2.5 { ov += st }
      out.append(Anstieg(s: Double(s) * st, top: Double(top) * st, over: min(ov, rt.dist), gain: gain, len: len, g: gain / len * 100))
    }
    i = max(top, i) + 1
  }
  return out
}
