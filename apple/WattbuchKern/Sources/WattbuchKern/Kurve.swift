/* Aus einer Strecke (Linie in Breite/Länge, Höhe alle 25 m) wird die Straße der Welt: Punkte alle 5 m in Metern,
   mit Richtung und Krümmung. Übertragen aus `src/kern/kurve.ts`. Osten = +x, Norden = −z, y = Höhe über dem
   tiefsten Punkt + 30. */
import Foundation

public struct Kurve: Sendable {
  public var n: Int, ds: Double, len: Double
  public var x: [Double], y: [Double], z: [Double]
  public var tx: [Double], tz: [Double]      // Richtung in der Ebene
  public var c: [Double]                     // Krümmung 1/m, positiv = Rechtskurve
  public var min: [Double], max: [Double], mitte: [Double], radius: Double
}

public func kurve(_ rt: Bahn) -> Kurve {
  let L = rt.line, lat0 = L.reduce(0) { $0 + $1[0] } / Double(L.count), lon0 = L.reduce(0) { $0 + $1[1] } / Double(L.count)
  let kx = 111320 * cos(lat0 * .pi / 180), kz = 111320.0
  let px = L.map { ($0[1] - lon0) * kx }, pz = L.map { -($0[0] - lat0) * kz }
  var cum = [0.0]
  for i in 1..<px.count { cum.append(cum[i - 1] + hypot(px[i] - px[i - 1], pz[i] - pz[i - 1])) }
  let total = cum[cum.count - 1]
  /* dicht abtasten */
  let m = Swift.max(8, Int(runde(total / 5))) + 1
  var ax = [Double](repeating: 0, count: m), az = ax, j = 0
  for i in 0..<m {
    let d = Double(i) / Double(m - 1) * total
    while j < cum.count - 2 && cum[j + 1] < d { j += 1 }
    let f = cum[j + 1] > cum[j] ? (d - cum[j]) / (cum[j + 1] - cum[j]) : 0
    ax[i] = px[j] + (px[j + 1] - px[j]) * f; az[i] = pz[j] + (pz[j + 1] - pz[j]) * f
  }
  /* Ecken runden: dreimal über ±8 Punkte (±40 m) mitteln, Enden bleiben */
  for _ in 0..<3 {
    var bx = ax, bz = az, sx = 0.0, sz = 0.0, cnt = 0.0, lo = 0, hi = -1
    for i in 0..<m {
      let w = Swift.min(8, i, m - 1 - i), a = i - w, b = i + w
      while hi < b { hi += 1; sx += ax[hi]; sz += az[hi]; cnt += 1 }
      while lo < a { sx -= ax[lo]; sz -= az[lo]; lo += 1; cnt -= 1 }
      bx[i] = sx / cnt; bz[i] = sz / cnt
    }
    ax = bx; az = bz
  }
  /* neu nach Bogenlänge verteilen */
  var c2 = [Double](repeating: 0, count: m)
  for i in 1..<m { c2[i] = c2[i - 1] + hypot(ax[i] - ax[i - 1], az[i] - az[i - 1]) }
  let lw = c2[m - 1], n = Swift.max(8, Int(runde(rt.dist / 5))) + 1
  var x = [Double](repeating: 0, count: n), y = x, z = x, tx = x, tz = x, c = x
  let lowest = rt.ele.min() ?? 0
  j = 0
  for i in 0..<n {
    let d = Double(i) / Double(n - 1) * lw
    while j < m - 2 && c2[j + 1] < d { j += 1 }
    let f = c2[j + 1] > c2[j] ? (d - c2[j]) / (c2[j + 1] - c2[j]) : 0
    x[i] = ax[j] + (ax[j + 1] - ax[j]) * f; z[i] = az[j] + (az[j + 1] - az[j]) * f
    y[i] = eleAt(rt, Double(i) / Double(n - 1) * rt.dist) - lowest + 30
  }
  for i in 0..<n {
    let a = Swift.max(0, i - 2), b = Swift.min(n - 1, i + 2), dx = x[b] - x[a], dz = z[b] - z[a]
    var l = hypot(dx, dz); if l == 0 { l = 1 }
    tx[i] = dx / l; tz[i] = dz / l
  }
  let ds = lw / Double(n - 1)
  for i in 0..<n {
    let a = Swift.max(0, i - 4), b = Swift.min(n - 1, i + 4)
    c[i] = (tx[a] * tz[b] - tz[a] * tx[b]) / (Double(b - a) * ds)
  }
  let mn = [x.min()!, y.min()!, z.min()!], mx = [x.max()!, y.max()!, z.max()!]
  let mitte = [(mn[0] + mx[0]) / 2, (mn[2] + mx[2]) / 2]
  var radius = 0.0
  for i in stride(from: 0, to: n, by: 4) { radius = Swift.max(radius, hypot(x[i] - mitte[0], z[i] - mitte[1])) }
  return Kurve(n: n, ds: ds, len: rt.dist, x: x, y: y, z: z, tx: tx, tz: tz, c: c, min: mn, max: mx, mitte: mitte, radius: radius)
}
/* Stelle auf der Kurve für s gefahrene Meter: Index und Anteil bis zum nächsten Punkt */
public func stelle(_ k: Kurve, _ s: Double) -> (Int, Double) {
  let f = Swift.min(Swift.max(s / k.len, 0), 1) * Double(k.n - 1), i = Swift.min(k.n - 2, Int(f))
  return (i, f - Double(i))
}
