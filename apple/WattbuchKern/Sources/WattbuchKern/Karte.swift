/* Der Weg einer Runde als Karte (Norden oben) und ihr Profil in gleichen Abständen, damit man sieht, welche Runde es war
   und wie weit man auf ihr kam. Dieselbe Rechnung wie src/kern/karte.ts (Mac), gezeichnet wird in Wattbuch/Karte.swift.
   Stellen auf dem Weg sind Anteile von 0 bis 1. */
import Foundation

public struct Weg: Sendable, Equatable {        // Meter nach Osten und nach Süden, dazu der Anteil am Weg
  public var x: [Double], y: [Double], s: [Double]
}
public struct Profil: Sendable, Equatable {     // Höhen in gleichen Abständen über die ganze Länge in Metern
  public var ele: [Double], dist: Double
  public init(ele: [Double], dist: Double) { self.ele = ele; self.dist = dist }
}

/* Aus [Breite, Länge, …]; nil ohne brauchbare Linie */
public func weg(_ linie: [[Double]]?) -> Weg? {
  guard let l = linie?.filter({ $0.count >= 2 }), l.count >= 3 else { return nil }
  let a0 = l[0][0], b0 = l[0][1], k = cos(a0 * .pi / 180) * 111320, x = l.map { ($0[1] - b0) * k }, y = l.map { (a0 - $0[0]) * 111320 }
  var s = [0.0]; for i in 1..<x.count { s.append(s[i - 1] + hypot(x[i] - x[i - 1], y[i] - y[i - 1])) }
  let ganz = s[s.count - 1]; return ganz > 50 ? Weg(x: x, y: y, s: s.map { $0 / ganz }) : nil
}
/* So groß wie möglich und mittig in eine Fläche */
public func einpassung(_ w: Weg, breite: Double, hoehe: Double, rand: Double) -> (m: Double, dx: Double, dy: Double) {
  let x0 = w.x.min() ?? 0, x1 = w.x.max() ?? 0, y0 = w.y.min() ?? 0, y1 = w.y.max() ?? 0
  let m = min((breite - 2 * rand) / max(x1 - x0, 1), (hoehe - 2 * rand) / max(y1 - y0, 1))
  return (m, (breite - (x0 + x1) * m) / 2, (hoehe - (y0 + y1) * m) / 2)
}
/* Die Stelle nach einem Anteil des Wegs */
public func stelle(_ w: Weg, _ a: Double) -> (x: Double, y: Double) {
  let n = w.s.count - 1; if a <= 0 { return (w.x[0], w.y[0]) }; if a >= 1 { return (w.x[n], w.y[n]) }
  var lo = 0, hi = n; while hi - lo > 1 { let m = (lo + hi) / 2; if w.s[m] <= a { lo = m } else { hi = m } }
  let f = (a - w.s[lo]) / max(w.s[hi] - w.s[lo], 1e-12); return (w.x[lo] + (w.x[hi] - w.x[lo]) * f, w.y[lo] + (w.y[hi] - w.y[lo]) * f)
}
/* Alle Punkte zwischen zwei Anteilen, Anfang und Ende genau */
public func stueck(_ w: Weg, von: Double, bis: Double) -> [(x: Double, y: Double)] {
  var p = [stelle(w, von)]; for (i, s) in w.s.enumerated() where s > von && s < bis { p.append((w.x[i], w.y[i])) }; p.append(stelle(w, bis)); return p
}
/* Wie viel der Runde eine Fahrt schaffte. Ohne gemessene Strecke gilt sie als ganz, weiter als eine Runde sind mehrere. */
public func gefahren(km: Double, dist: Double) -> (bis: Double, runden: Double) {
  let r = km > 0 && dist > 0 ? km * 1000 / dist : 1; return (r > 0.985 ? 1 : r, r)
}
/* Höhe über Strecke [m, m] einer Fahrt in gleiche Abstände bringen */
public func profilAus(_ hoehe: [[Double]]?, n: Int = 300) -> Profil? {
  guard let h = hoehe, h.count >= 2 else { return nil }
  let d0 = h[0][0], dist = h[h.count - 1][0] - d0; if dist < 200 { return nil }
  var ele: [Double] = [], j = 0
  for i in 0...n {
    let d = d0 + dist * Double(i) / Double(n); while j < h.count - 2 && h[j + 1][0] < d { j += 1 }
    let a = h[j], b = h[j + 1], f = b[0] > a[0] ? min(1, max(0, (d - a[0]) / (b[0] - a[0]))) : 0; ele.append(a[1] + (b[1] - a[1]) * f)
  }
  return Profil(ele: ele, dist: dist)
}
public func hoeheBei(_ p: Profil, _ a: Double) -> Double {
  let x = min(1, max(0, a)) * Double(p.ele.count - 1), i = min(p.ele.count - 2, Int(x)); return p.ele[i] + (p.ele[i + 1] - p.ele[i]) * (x - Double(i))
}
/* Steigung in Prozent über 300 m (kurze Runden: ein Zwanzigstel), sonst zappelt sie an gerundeten Höhen */
public func steigungBei(_ p: Profil, _ a: Double) -> Double {
  let h = min(150 / p.dist, 0.025), u = max(0, a - h), o = min(1, a + h); return (hoeheBei(p, o) - hoeheBei(p, u)) / max((o - u) * p.dist, 1) * 100
}
/* Abstand der Striche unter dem Profil: runde Kilometer, höchstens platz Stück */
public func kmSchritt(_ km: Double, platz: Double) -> Double { [0.5, 1, 2, 5, 10, 20, 25, 50, 100].first { km / $0 <= platz } ?? 200 }

/* Googles Polyline (so schickt Strava den Weg einer Aktivität) auspacken: [[Breite, Länge]]; Unlesbares endet einfach */
public func ausPolyline(_ text: String) -> [[Double]] {
  let z = Array(text.utf8); var i = 0, la = 0, lo = 0, out: [[Double]] = []
  func zahl() -> Int? {
    var r = 0, um = 0
    while i < z.count, um <= 30 { let b = Int(z[i]) - 63; i += 1; if b < 0 { return nil }; r |= (b & 31) << um; um += 5; if b < 32 { return r & 1 == 1 ? ~(r >> 1) : r >> 1 } }
    return nil
  }
  while i < z.count { guard let a = zahl(), let b = zahl() else { break }; la += a; lo += b; out.append([Double(la) / 1e5, Double(lo) / 1e5]) }
  return out
}

/* Und wieder einpacken (für erfundene Beispiele und Tests) */
public func alsPolyline(_ linie: [[Double]]) -> String {
  var la = 0, lo = 0, out: [UInt8] = []
  func dazu(_ d: Int) { var v = d < 0 ? ~(d << 1) : d << 1; while v >= 32 { out.append(UInt8((32 | (v & 31)) + 63)); v >>= 5 }; out.append(UInt8(v + 63)) }
  for p in linie { let a = Int((p[0] * 1e5).rounded()), b = Int((p[1] * 1e5).rounded()); dazu(a - la); dazu(b - lo); la = a; lo = b }
  return String(decoding: out, as: UTF8.self)
}

/* Welche Runde war das? Draußen zählt der eigene Weg aus Strava, sonst die Strecke, auf der gefahren wurde, mit dem Stück,
   das geschafft ist, sonst Stravas Weg (Zwift). Freie Fahrt und FTP-Test haben keine Karte. Wie rundeVon am Mac. */
public struct Rundenkarte: Sendable, Equatable {
  public var weg: Weg?, profil: Profil?
  public var bis = 1.0, runden = 1.0            // bis = Anteil der Runde, runden = wie oft sie ganz gefahren ist
  public var strecke: String?                   // Kennung der Strecke, wenn die Fahrt auf ihr lief
  public var dist = 0.0
  public var leer: Bool { weg == nil && profil == nil }
  public init(weg: Weg? = nil, profil: Profil? = nil, bis: Double = 1, runden: Double = 1, strecke: String? = nil, dist: Double = 0) { self.weg = weg; self.profil = profil; self.bis = bis; self.runden = runden; self.strecke = strecke; self.dist = dist }
}
public func rundenkarte(_ d: FahrtDetail, bahn: Bahn?, eigen: [[Double]]?, draussen: Bool) -> Rundenkarte {
  func huegelig(_ p: Profil?) -> Profil? { p.flatMap { ($0.ele.max() ?? 0) - ($0.ele.min() ?? 0) > 3 ? $0 : nil } }   // flach sagt es nichts
  let w = WattbuchKern.weg(eigen)
  if w != nil && (draussen || bahn == nil) { return Rundenkarte(weg: w, profil: huegelig(profilAus(d.hoehe)), dist: d.km * 1000) }
  guard let b = bahn else { return Rundenkarte(profil: huegelig(profilAus(d.hoehe)), dist: d.km * 1000) }
  let g = gefahren(km: d.km, dist: b.dist)
  return Rundenkarte(weg: WattbuchKern.weg(b.line), profil: huegelig(b.ele.count > 1 ? Profil(ele: b.ele, dist: b.dist) : nil), bis: g.bis, runden: g.runden, strecke: b.id, dist: b.dist)
}
