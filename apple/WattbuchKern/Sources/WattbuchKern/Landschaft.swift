/* Jede Strecke hat ihre eigene Landschaft (Wunsch von Lukas, 30.12.2026: „die Berge drum herum sehen immer gleich aus“):
   Form der Berge, wie hoch sie sind, in welcher Richtung sie stehen, der Ton der Wiesen und die Tageszeit der Vorschau.
   Fest je Strecke, damit man seine Runde wiedererkennt. Reine Rechnung, dieselbe wie in src/buehne/welt/landschaft.ts.
   Dazu das Rauschen der Welt und der Abstand jeder Stelle zur Straße (wie src/kern/kurve.ts). */
import Foundation

/* ---------- Rauschen (fest je Stelle, kein Zufall zur Laufzeit) ---------- */
@inlinable public func mische(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inlinable public func weich(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
@inlinable public func streu(_ x: Double, _ z: Double) -> Double { let n = sin(x * 127.1 + z * 311.7) * 43758.5453; return n - n.rounded(.down) }
public func wertrauschen(_ x: Double, _ z: Double) -> Double {
  let xi = x.rounded(.down), zi = z.rounded(.down), xf = x - xi, zf = z - zi, u = xf * xf * (3 - 2 * xf), v = zf * zf * (3 - 2 * zf)
  let a = streu(xi, zi), b = streu(xi + 1, zi), c = streu(xi, zi + 1), d = streu(xi + 1, zi + 1)
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}
public func fbm(_ x: Double, _ z: Double) -> Double { var f = 0.0, a = 0.5, x = x, z = z; for _ in 0..<4 { f += a * wertrauschen(x, z); a *= 0.5; x *= 2; z *= 2 }; return f }

public enum Bergform: String, Sendable, CaseIterable, Codable { case spitzen, kuppen, tafel, karst, vulkan }
/* hoch = Höhe der Berge in m, ab…voll = Abstand zur Straße, in dem sie anwachsen, seite = Richtung, in der sie am höchsten
   stehen, ton = Farbe der Wiesen (0 frisch, 1 Spätsommer, 2 Alpen, 3 Lavendel), tag = Sekunde des Tages in der Vorschau */
public struct Landschaft: Sendable, Equatable, Codable { public var form: Bergform, hoch: Double, ab: Double, voll: Double, seite: Double, ton: Int, tag: Double, saat: Double }

/* Ähnliche Kennungen sollen nicht ähnlich würfeln */
private func vermenge(_ h0: UInt32) -> UInt32 { var h = h0; h = (h ^ h >> 16) &* 0x45D9F3B; h = (h ^ h >> 15) &* 0x2C1B3C6D; return h ^ h >> 16 }
/* hm je km entscheidet mit: Flache Runden bekommen keine Zacken, bergige keine sanften Kuppen */
public func landschaft(_ id: String, _ hmJeKm: Double, _ relief: Double) -> Landschaft {
  var z = Zufall(Int(vermenge(saatAus("land" + id)))); let wahl = Bergform.allCases.filter { hmJeKm < 6 ? $0 != .spitzen : hmJeKm > 16 ? $0 != .kuppen : true }
  let form = wahl[min(wahl.count - 1, Int(z.rnd() * Double(wahl.count)))]
  let (hoch, ab, voll): (Double, Double, Double) = switch form { case .spitzen: (780, 450, 2700); case .kuppen: (400, 300, 1700); case .tafel: (470, 350, 1150); case .karst: (430, 260, 850); case .vulkan: (860, 420, 1500) }
  let h = hoch * z.r(0.85, 1.2) + relief * 0.35, seite = z.r(0, 2 * .pi), ton = min(3, Int(z.rnd() * 4)), tag = [60.0, 420, 640][min(2, Int(z.rnd() * 3))]
  return Landschaft(form: form, hoch: h, ab: ab, voll: voll, seite: seite, ton: ton, tag: tag, saat: z.r(0, 900).rounded(.down))
}

/* Einzelne Gipfel auf einem Raster: der höchste an dieser Stelle; f = Höhe aus dem Abstand (0 Mitte … 1 Fuß) */
private func gipfel(_ x: Double, _ z: Double, _ saat: Double, _ masche: Double, _ r0: Double, _ r1: Double, _ dicht: Double, _ f: (Double, Double) -> Double) -> Double {
  let i = (x / masche).rounded(.down), j = (z / masche).rounded(.down); var h = 0.0
  for a in [i - 1, i, i + 1] { for b in [j - 1, j, j + 1] {
    if streu(a + saat, b * 1.7) > dicht { continue }; let w = streu(a * 2.3, b + saat), r = r0 + (r1 - r0) * streu(a + 5.1, b + saat * 1.3)
    let u = hypot(x - (a + 0.2 + 0.6 * streu(a + saat * 0.7, b + 9)) * masche, z - (b + 0.2 + 0.6 * streu(a + 3, b + saat * 0.9)) * masche) / r; if u < 1 { h = max(h, f(u, w)) }
  } }
  return h
}
/* Höhe der Berge an einer Stelle, 0 … etwa 1 (mal `hoch`), ohne den Abstand zur Straße */
public func bergform(_ l: Landschaft, _ x: Double, _ z: Double) -> Double {
  let s = l.saat
  switch l.form {
  case .spitzen:   // Grate: wo das Rauschen seine Mitte kreuzt, steht ein scharfer Kamm
    let a = max(0, 1 - abs(fbm(x * 0.00036 + s, z * 0.00036 + 4) - 0.47) / 0.26), b = max(0, 1 - abs(fbm(x * 0.0011 + 9, z * 0.0011 + s) - 0.47) / 0.30)
    return a * a * (0.62 + 0.38 * b) + 0.10 * b
  case .kuppen: return 0.75 * weich(0.26, 0.72, fbm(x * 0.00052 + s, z * 0.00052 + 4)) + 0.25 * weich(0.3, 0.7, fbm(x * 0.0015 + 7, z * 0.0015 + s))
  case .tafel: let n = fbm(x * 0.00058 + s, z * 0.00058 + 4); return 0.10 * weich(0.3, 0.46, n) + 0.46 * weich(0.47, 0.505, n) + 0.34 * weich(0.56, 0.595, n) + 0.05 * fbm(x * 0.004, z * 0.004 + s)
  case .karst: return max(0.14 * weich(0.3, 0.7, fbm(x * 0.0009 + s, z * 0.0009)), gipfel(x, z, s, 900, 210, 400, 0.62) { u, w in (0.38 + 0.62 * w) * pow(1 - u * u * u, 0.75) })
  case .vulkan: return max(0.16 * weich(0.3, 0.7, fbm(x * 0.0007 + s, z * 0.0007)), gipfel(x, z, s, 3300, 1200, 1900, 0.8) { u, w in (0.55 + 0.45 * w) * (u < 0.09 ? pow(0.91, 1.7) - (0.09 - u) * 1.6 : pow(1 - u, 1.7)) })
  }
}
/* Auf einer Seite stehen sie hoch, gegenüber halb so hoch */
public func richtung(_ l: Landschaft, _ dx: Double, _ dz: Double) -> Double { let h = hypot(dx, dz), d = h == 0 ? 1 : h; return 0.5 + 0.5 * weich(-0.6, 0.5, (dx * cos(l.seite) + dz * sin(l.seite)) / d) }

/* ---------- Straße der Welt ---------- */
extension Kurve { public var rund: Bool { hypot(x[0] - x[n - 1], z[0] - z[n - 1]) < 40 } }
/* Kommen sich zwei Stellen einer Strecke nah, liegen aber sehr verschieden hoch (erzeugte Pässe, deren Ende über dem Start
   liegt), stünde dort eine Klippe: dann die Kurve so weit aufrollen, bis das kaum noch vorkommt. Kurven, Längen und Höhen bleiben. */
func klippen(_ k: Kurve) -> Double {
  let p = Array(stride(from: 0, to: k.n, by: max(4, k.n / 400))) + [k.n - 1]; var summe = 0.0
  for (a, i) in p.enumerated() { for j in p.dropFirst(a + 1) { let h = abs(k.y[i] - k.y[j]); if h <= 7 { continue }; let d = hypot(k.x[i] - k.x[j], k.z[i] - k.z[j]); if h > 7 + d * 0.28 { summe += h - 7 - d * 0.28 } } }
  return summe
}
public func weltkurve(_ rt: Bahn) -> Kurve {
  let k = kurve(rt); var bester = k, wenig = klippen(k); if wenig == 0 { return k }
  var dreh = 0.0; for i in 1..<k.n { dreh += atan2(k.tx[i - 1] * k.tz[i] - k.tz[i - 1] * k.tx[i], k.tx[i - 1] * k.tx[i] + k.tz[i - 1] * k.tz[i]) }
  for teil in [0.3, 0.5, 0.7, 0.85, 1.0, -0.4] { let q = aufgerollt(k, um: (abs(dreh) > 3 ? dreh : 6.2) * teil), n = klippen(q); if n < wenig * 0.9 { bester = q; wenig = n }; if n == 0 { break } }
  return bester
}
private func aufgerollt(_ alt: Kurve, um dreh: Double) -> Kurve {
  var k = alt, x = 0.0, z = 0.0; let auf = dreh / Double(k.n - 1)
  for i in 0..<k.n { let w = -auf * Double(i), a = k.tx[i], b = k.tz[i]; k.tx[i] = a * cos(w) - b * sin(w); k.tz[i] = a * sin(w) + b * cos(w); k.c[i] -= auf / k.ds
    if i > 0 { x += (k.tx[i - 1] + k.tx[i]) / 2 * k.ds; z += (k.tz[i - 1] + k.tz[i]) / 2 * k.ds }; k.x[i] = x; k.z[i] = z }
  k.min = [k.x.min()!, k.min[1], k.z.min()!]; k.max = [k.x.max()!, k.max[1], k.z.max()!]; k.mitte = [(k.min[0] + k.max[0]) / 2, (k.min[2] + k.max[2]) / 2]
  k.radius = (0..<k.n).reduce(0) { Swift.max($0, hypot(k.x[$1] - k.mitte[0], k.z[$1] - k.mitte[1])) }
  return k
}

/* Nächster Straßenpunkt zu einer Stelle im Gelände: Abstand und Straßenhöhe dort. Nah (bis etwa 250 m) genau über ein
   Raster, weiter weg aus einem groben Feld. */
public struct Naehe: Sendable {
  public static let auslauf = 30
  private let n: Int, pad: Int, ds: Double, bn: Int, x: [Double], y: [Double], z: [Double]
  private let rx: Int, rz: Int, rb: Int, rh: Int, ab: [Int32], liste: [Int32]
  private let gx0: Double, gz0: Double, gw: Int, gh: Int, fd: [Float], fy: [Float]
  public init(_ b: Kurve) {
    /* Ist die Runde offen, geht die Straße vor dem Start und hinter dem Ziel noch ein Stück geradeaus weiter */
    let p = b.rund ? 0 : Naehe.auslauf, N = b.n + 2 * p; pad = p; bn = b.n; n = N; ds = b.ds
    func lang(_ f: [Double], _ t: [Double]?) -> [Double] { (0..<N).map { i in let j = min(b.n - 1, max(0, i - p)); return f[j] + (t.map { $0[j] * Double(i - p - j) * b.ds } ?? 0) } }
    let x = lang(b.x, b.tx), y = lang(b.y, nil), z = lang(b.z, b.tz); self.x = x; self.y = y; self.z = z
    func feld(_ v: Double) -> Int { Int((v / 128).rounded(.down)) }
    let x0 = feld(x.min()!), z0 = feld(z.min()!), br = feld(x.max()!) - x0 + 1, ho = feld(z.max()!) - z0 + 1; rx = x0; rz = z0; rb = br; rh = ho
    let punkte = Array(stride(from: 0, to: N, by: 2)), wo = punkte.map { (feld(z[$0]) - z0) * br + feld(x[$0]) - x0 }; var a = [Int32](repeating: 0, count: br * ho + 1), l = [Int32](repeating: 0, count: punkte.count)
    for w in wo { a[w + 1] += 1 }; for i in 1..<a.count { a[i] += a[i - 1] }; var voll = a
    for (i, w) in wo.enumerated() { l[Int(voll[w])] = Int32(punkte[i]); voll[w] += 1 }
    ab = a; liste = l
    /* grobes Feld: alle 400 m Abstand und Höhe des nächsten Punkts */
    let G = 400.0, R = 8000.0, x1 = b.min[0] - R, z1 = b.min[2] - R, w = Int(((b.max[0] - b.min[0] + 2 * R) / G).rounded(.up)) + 1, h = Int(((b.max[2] - b.min[2] + 2 * R) / G).rounded(.up)) + 1, schritt = max(1, Int((100 / b.ds).rounded()))
    var d1 = [Float](repeating: 0, count: w * h), y1 = d1; let grob = Array(stride(from: 0, to: N, by: schritt))
    for q in 0..<h { for s in 0..<w {
      let wx = x1 + Double(s) * G, wz = z1 + Double(q) * G; var bd = Double.infinity, by = 0.0
      for i in grob { let dx = x[i] - wx, dz = z[i] - wz, d = dx * dx + dz * dz; if d < bd { bd = d; by = y[i] } }
      d1[q * w + s] = Float(bd.squareRoot()); y1[q * w + s] = Float(by)
    } }
    gx0 = x1; gz0 = z1; gw = w; gh = h; fd = d1; fy = y1
  }
  public func fern(_ x: Double, _ z: Double) -> (d: Double, y: Double) {
    let u = min(max((x - gx0) / 400, 0), Double(gw) - 1.001), v = min(max((z - gz0) / 400, 0), Double(gh) - 1.001), a = Int(u), b = Int(v), fu = u - Double(a), fv = v - Double(b), i = b * gw + a
    func mix(_ f: [Float]) -> Double { (Double(f[i]) * (1 - fu) + Double(f[i + 1]) * fu) * (1 - fv) + (Double(f[i + gw]) * (1 - fu) + Double(f[i + gw + 1]) * fu) * fv }
    return (mix(fd), mix(fy))
  }
  /* Abstand zum Stück zwischen zwei Punkten, mit Höhe an der Fußstelle */
  private func seg(_ a: Int, _ b: Int, _ px: Double, _ pz: Double) -> (Double, Double) {
    let vx = x[b] - x[a], vz = z[b] - z[a]; var l2 = vx * vx + vz * vz; if l2 == 0 { l2 = 1 }
    let t = min(1, max(0, ((px - x[a]) * vx + (pz - z[a]) * vz) / l2)), dx = x[a] + vx * t - px, dz = z[a] + vz * t - pz
    return (dx * dx + dz * dz, y[a] + (y[b] - y[a]) * t)
  }
  /* … dazu der Index des nächsten Straßenpunkts, −1 ohne Straße in der Nähe */
  public func nah(_ px: Double, _ pz: Double) -> (d: Double, y: Double, i: Int) {
    let cx = Int((px / 128).rounded(.down)) - rx, cz = Int((pz / 128).rounded(.down)) - rz; var b1 = Double.infinity, i1 = -1, b2 = Double.infinity, i2 = -1
    if cx > -3 && cz > -3 && cx < rb + 2 && cz < rh + 2 {
      for a in max(0, cx - 2)...max(0, min(rb - 1, cx + 2)) { for b in max(0, cz - 2)...max(0, min(rh - 1, cz + 2)) {
        let f = b * rb + a; for q in Int(ab[f])..<Int(ab[f + 1]) {
          let i = Int(liste[q]), dx = x[i] - px, dz = z[i] - pz, d = dx * dx + dz * dz
          if d < b1 { if i1 >= 0 && abs(i - i1) > 60 { b2 = b1; i2 = i1 }; b1 = d; i1 = i } else if d < b2 && abs(i - i1) > 60 { b2 = d; i2 = i }
        }
      } }
    }
    if i1 < 0 { let f = fern(px, pz); return (f.d, f.y, -1) }
    func at(_ i: Int) -> (Double, Double) { let p = seg(max(0, i - 2), i, px, pz), q = seg(i, min(n - 1, i + 2), px, pz); return p.0 < q.0 ? p : q }
    let nr = min(bn - 1, max(0, i1 - pad)), e = at(i1); if i2 < 0 { return (e.0.squareRoot(), e.1, nr) }
    /* Zwei Straßenstücke in der Nähe (Kehre, Hin- und Rückweg): Höhe nach Abstand gewichtet, damit keine Kante entsteht */
    let g = at(i2), w1 = 1 / (e.0 * e.0 + 1), w2 = 1 / (g.0 * g.0 + 1); return (min(e.0, g.0).squareRoot(), (e.1 * w1 + g.1 * w2) / (w1 + w2), nr)
  }
}
