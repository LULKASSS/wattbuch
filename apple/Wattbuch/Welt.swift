/* Die Welt hinter Lobby und Fahrt, nachgebaut aus `src/buehne/welt/` mit RealityKit: Abendhimmel, kantiges
   Gelände in Rot und Violett, das sich an die Straße schmiegt, die Straße mit Randlinien und Leitpfosten, Bäume,
   der Fahrer. Kamera: in der Lobby ein Kreis um die Runde (bis dreifach überhöht), beim Countdown der Sturzflug,
   in der Fahrt der Verfolger.
   Anders als am Mac gibt es hier kein Licht und keinen Nebel zur Laufzeit: Jede Fläche bekommt ihre fertige Farbe
   (Höhe, Sonne, Dunst nach Abstand zur Straße) beim Bauen, abgelegt als ein Bildpunkt je Dreieck. Das Gelände
   entsteht einmal je Runde in drei Stufen (fein an der Straße, mittel um die Runde, grob bis zum Horizont). */
import SwiftUI
import RealityKit
import WattbuchKern

typealias V3 = SIMD3<Double>

/* ---------- Rauschen (fest je Stelle), wie `rauschen.ts` ---------- */
@inline(__always) func mische(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func weich(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
@inline(__always) func streu(_ x: Double, _ z: Double) -> Double { let n = sin(x * 127.1 + z * 311.7) * 43758.5453; return n - n.rounded(.down) }
func wertrauschen(_ x: Double, _ z: Double) -> Double {
  let xi = x.rounded(.down), zi = z.rounded(.down), xf = x - xi, zf = z - zi, u = xf * xf * (3 - 2 * xf), v = zf * zf * (3 - 2 * zf)
  let a = streu(xi, zi), b = streu(xi + 1, zi), c = streu(xi, zi + 1), d = streu(xi + 1, zi + 1)
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}
func fbm(_ x: Double, _ z: Double) -> Double { var f = 0.0, a = 0.5, x = x, z = z; for _ in 0..<4 { f += a * wertrauschen(x, z); a *= 0.5; x *= 2; z *= 2 }; return f }
func farbe(_ hex: UInt32) -> V3 { V3(Double((hex >> 16) & 255), Double((hex >> 8) & 255), Double(hex & 255)) / 255 }
func linear(_ c: V3) -> V3 { V3(pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2)) }
/* Tonabbildung der Mac-App (ACES, Belichtung 1,15), danach zurück in Bildschirmwerte */
func film(_ c: V3) -> V3 {
  func f(_ v: Double) -> Double { let x = max(0, v) * 1.15; return pow(min(1, max(0, x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14))), 1 / 2.2) }
  return V3(f(c.x), f(c.y), f(c.z))
}

/* ---------- Form des Geländes: Höhe und Farbe als Funktion der Stelle ---------- */
struct Landform: Sendable {
  static let sonne = simd_normalize(V3(-0.55, 0.11, -0.83))
  let k: Kurve, seed: Double, A: Double, B: Double, yMittel: Double, y0: Double, y1: Double
  private let raster: [Int64: [Int32]]
  private let grob: [Int]
  init(_ k: Kurve, seed: Double) {
    self.k = k; self.seed = seed
    let relief = k.max[1] - k.min[1]
    A = 60 + relief * 0.1; B = 240 + relief * 0.6; yMittel = (k.min[1] + k.max[1]) / 2
    y0 = k.min[1] - 120 - A; y1 = k.max[1] + A * 0.6 + B * 0.55
    var r: [Int64: [Int32]] = [:]
    for i in stride(from: 0, to: k.n, by: 2) { r[Landform.zelle(k.x[i], k.z[i]), default: []].append(Int32(i)) }
    raster = r; grob = Array(stride(from: 0, to: k.n, by: 20))
  }
  private static func zelle(_ x: Double, _ z: Double) -> Int64 { Int64((x / 128).rounded(.down)) &* 100_003 &+ Int64((z / 128).rounded(.down)) }
  /* Abstand zur Straße und Straßenhöhe dort: fern grob über jeden 20. Punkt … */
  func fern(_ x: Double, _ z: Double) -> (Double, Double) {
    var bd = Double.infinity, by = 0.0
    for i in grob { let dx = k.x[i] - x, dz = k.z[i] - z, d = dx * dx + dz * dz; if d < bd { bd = d; by = k.y[i] } }
    return (bd.squareRoot(), by)
  }
  /* … nah genau über ein Raster von 128 m (nil, wenn keine Straße in der Nähe ist) */
  func nah(_ x: Double, _ z: Double) -> (Double, Double)? {
    let cx = (x / 128).rounded(.down), cz = (z / 128).rounded(.down)
    var bd = Double.infinity, bi = -1
    for a in -2...2 { for b in -2...2 {
      guard let l = raster[Int64(cx + Double(a)) &* 100_003 &+ Int64(cz + Double(b))] else { continue }
      for i32 in l { let i = Int(i32), dx = k.x[i] - x, dz = k.z[i] - z, d = dx * dx + dz * dz; if d < bd { bd = d; bi = i } }
    } }
    guard bi >= 0 else { return nil }
    func stueck(_ a: Int, _ b: Int) -> (Double, Double) {
      let vx = k.x[b] - k.x[a], vz = k.z[b] - k.z[a]; var l2 = vx * vx + vz * vz; if l2 == 0 { l2 = 1 }
      let t = min(1, max(0, ((x - k.x[a]) * vx + (z - k.z[a]) * vz) / l2)), dx = k.x[a] + vx * t - x, dz = k.z[a] + vz * t - z
      return (dx * dx + dz * dz, k.y[a] + (k.y[b] - k.y[a]) * t)
    }
    let p = stueck(max(0, bi - 2), bi), q = stueck(bi, min(k.n - 1, bi + 2)), w = p.0 < q.0 ? p : q
    return (w.0.squareRoot(), w.1)
  }
  /* Höhe an einer Stelle; masche = Maschenweite (grobe Maschen lassen der Straße mehr Platz). Dazu der Abstand zur Straße. */
  func hoehe(_ x: Double, _ z: Double, masche: Double = 4) -> (y: Double, d: Double) {
    let (d, yN) = nah(x, z) ?? fern(x, z)
    let yRef = mische(yN, yMittel, weich(1500, 6000, d))
    let huegel = (fbm(x * 0.0011 + seed, z * 0.0011) - 0.47) * A * (0.22 + 0.78 * weich(40, 900, d))
    let fein = (fbm(x * 0.007 + 3, z * 0.007 + 7) - 0.5) * 20 * weich(8, 90, d)
    let berg = weich(700, 3500, d) * B * (0.3 + fbm(x * 0.0004 + 9 + seed, z * 0.0004 + 4))
    let flach = max(6.5, 1.3 * masche), sink = 0.35 + 0.04 * masche
    return (mische(yN - sink, yRef + huegel + fein + berg, weich(flach, flach + 200, d)), d)   // breiter Übergang: an Graten sonst steile Wände
  }
  func wald(_ x: Double, _ z: Double) -> Double { fbm(x * 0.003 + 40, z * 0.003 + seed) }
  /* Grundfarbe des Bodens nach der Höhe */
  func boden(_ x: Double, _ y: Double, _ z: Double) -> V3 {
    let t = min(1, max(0, (y - y0) / (y1 - y0)))
    var c = farbe(0x141032); c += (farbe(0x4B2458) - c) * weich(0, 0.35, t); c += (farbe(0xD9737C) - c) * weich(0.3, 0.75, t); c += (farbe(0xFFD2A8) - c) * weich(0.88, 1.08, t)
    let c2 = c * ((1 + (streu(x * 0.37, z * 0.37) - 0.5) * 0.16) * (1 - 0.32 * weich(0.5, 0.62, wald(x, z))))
    return c2
  }
  /* Fertige Farbe einer Fläche: Himmelslicht von oben, tiefe Abendsonne, Dunst mit dem Abstand zur Straße */
  static func beleuchte(_ grund: V3, _ n: V3, dunst: Double) -> V3 {
    let oben = linear(farbe(0x8a5fb0)), unten = linear(farbe(0x140a1e)), licht = linear(farbe(0xffa868))
    let hemi = (unten + (oben - unten) * ((n.y + 1) / 2)) * 0.8, s = max(0, simd_dot(n, sonne))
    var c = linear(grund) * (hemi + licht * (3.2 * s)) * 0.5   // kräftige Sonne: Flanken zur Sonne hell, abgewandte dunkel, so wirkt das Gelände räumlich
    c += (linear(farbe(0xA8566F)) - c) * dunst
    return film(c)
  }
}

/* ---------- Netz aus einzelnen Dreiecken, jedes mit eigener Farbe (ein Bildpunkt je Dreieck) ---------- */
struct Netz: Sendable {
  static let breite = 1024
  var pos: [SIMD3<Float>] = [], punkte: [UInt8] = []
  var anzahl: Int { pos.count / 3 }
  /* nach = wohin die Fläche zeigen soll (bestimmt die Vorderseite) */
  mutating func dreieck(_ a: V3, _ b: V3, _ c: V3, nach: V3, grund: V3, dunst: Double, roh: Bool = false) {
    var n = simd_cross(b - a, c - a); let l = simd_length(n); if l > 0 { n /= l }
    let vorn = simd_dot(n, nach) >= 0
    if !vorn { n = -n }
    pos.append(SIMD3<Float>(a)); pos.append(SIMD3<Float>(vorn ? b : c)); pos.append(SIMD3<Float>(vorn ? c : b))
    let f = roh ? grund : Landform.beleuchte(grund, n, dunst: dunst)
    punkte.append(UInt8(max(0, min(255, f.x * 255)))); punkte.append(UInt8(max(0, min(255, f.y * 255)))); punkte.append(UInt8(max(0, min(255, f.z * 255)))); punkte.append(255)
  }
  mutating func viereck(_ a: V3, _ b: V3, _ c: V3, _ d: V3, nach: V3, grund: V3, dunst: Double = 0, roh: Bool = false) {
    dreieck(a, b, c, nach: nach, grund: grund, dunst: dunst, roh: roh); dreieck(a, c, d, nach: nach, grund: grund, dunst: dunst, roh: roh)
  }
  var hoehe: Int { max(1, (anzahl + Netz.breite - 1) / Netz.breite) }
  var uv: [SIMD2<Float>] {
    let h = Float(hoehe), w = Float(Netz.breite)
    var u = [SIMD2<Float>](); u.reserveCapacity(pos.count)
    for i in 0..<anzahl { let p = SIMD2<Float>((Float(i % Netz.breite) + 0.5) / w, 1 - (Float(i / Netz.breite) + 0.5) / h); u.append(p); u.append(p); u.append(p) }
    return u
  }
  var bild: CGImage? {
    var b = punkte; b.append(contentsOf: [UInt8](repeating: 0, count: Netz.breite * hoehe * 4 - b.count))
    guard let q = CGDataProvider(data: Data(b) as CFData) else { return nil }
    return CGImage(width: Netz.breite, height: hoehe, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Netz.breite * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: q, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }
}

/* ---------- Bauen (läuft neben der Oberfläche) ---------- */
struct Bauteile: Sendable { var k: Kurve; var gelaende: [Netz]; var strasse: Netz; var baeume: Netz; var leucht: Netz }

func baueWelt(_ bahn: Bahn) -> Bauteile {
  let k = kurve(bahn), seed = Double(abs(bahn.id.hashValue % 1000)) * 0.37, form = Landform(k, seed: seed), auf = V3(0, 1, 0)
  let weite = max(1500, k.radius * 2.1)
  func dunst(_ d: Double) -> Double { weich(500, max(4000, weite * 1.1), d) * 0.82 }
  func punkt(_ x: Double, _ z: Double, _ masche: Double) -> (V3, Double) { let h = form.hoehe(x, z, masche: masche); return (V3(x, h.y, z), h.d) }
  /* Gitter über ein Rechteck; aussparen = dort liegt schon ein feineres; der Rand hängt als Schürze nach unten */
  func gitter(x0: Double, z0: Double, x1: Double, z1: Double, n: Int, loch: (Double, Double, Double, Double)?, schuerze: Double) -> Netz {
    var netz = Netz(); let mx = (x1 - x0) / Double(n), mz = (z1 - z0) / Double(n), masche = max(mx, mz)
    var p = [(V3, Double)](); p.reserveCapacity((n + 1) * (n + 1))
    for b in 0...n { for a in 0...n {
      var q = punkt(x0 + Double(a) * mx, z0 + Double(b) * mz, masche)
      if schuerze > 0 && (a == 0 || b == 0 || a == n || b == n) { q.0.y -= schuerze }
      p.append(q)
    } }
    for b in 0..<n { for a in 0..<n {
      let xa = x0 + Double(a) * mx, za = z0 + Double(b) * mz
      if let l = loch, xa >= l.0, za >= l.1, xa + mx <= l.2, za + mz <= l.3 { continue }
      let i = b * (n + 1) + a, A = p[i], B = p[i + 1], C = p[i + n + 2], D = p[i + n + 1]
      let m1 = (A.0 + B.0 + C.0) / 3, m2 = (A.0 + C.0 + D.0) / 3
      netz.dreieck(A.0, B.0, C.0, nach: auf, grund: form.boden(m1.x, m1.y, m1.z), dunst: dunst((A.1 + B.1 + C.1) / 3))
      netz.dreieck(A.0, C.0, D.0, nach: auf, grund: form.boden(m2.x, m2.y, m2.z), dunst: dunst((A.1 + C.1 + D.1) / 3))
    } }
    return netz
  }
  /* mittel: um die Runde, grob: bis zum Horizont */
  let halb = max(k.radius + 1400, weite * 1.2), ix0 = k.mitte[0] - halb, iz0 = k.mitte[1] - halb, ix1 = k.mitte[0] + halb, iz1 = k.mitte[1] + halb, mMasche = 2 * halb / 190
  let mittel = gitter(x0: ix0, z0: iz0, x1: ix1, z1: iz1, n: 190, loch: nil, schuerze: 80)
  let fernRand = max(9000, weite * 3.4), kante = mMasche * 2
  let grob = gitter(x0: k.mitte[0] - fernRand, z0: k.mitte[1] - fernRand, x1: k.mitte[0] + fernRand, z1: k.mitte[1] + fernRand, n: 110,
                    loch: (ix0 + kante, iz0 + kante, ix1 - kante, iz1 - kante), schuerze: 0)
  /* fein: ein Band entlang der Straße, quer in Stufen bis 85 m, außen eine Schürze */
  var band = Netz()
  let quer: [Double] = [-85, -52, -30, -17, -9.5, -5.2, 5.2, 9.5, 17, 30, 52, 85]
  var vor: [(V3, Double)] = []
  for i in stride(from: 0, to: k.n, by: 2) {
    var reihe: [(V3, Double)] = []
    for (j, o) in quer.enumerated() {
      let x = k.x[i] - k.tz[i] * o, z = k.z[i] + k.tx[i] * o
      var q = punkt(x, z, 4)
      let aus = weich(30, 85, abs(o)); if aus > 0 { q.0.y = mische(q.0.y, form.hoehe(x, z, masche: mMasche).y, aus) }   // außen in das mittlere Gitter auslaufen
      if j == 0 || j == quer.count - 1 { q.0.y -= 6 }
      reihe.append(q)
    }
    if !vor.isEmpty {
      for j in 0..<(quer.count - 1) {
        let A = vor[j], B = vor[j + 1], C = reihe[j + 1], D = reihe[j], m = (A.0 + B.0 + C.0 + D.0) / 4, nahe = 1 - weich(5, 70, (A.1 + B.1 + C.1 + D.1) / 4)
        let roh = form.boden(m.x, m.y, m.z), auf_ = nahe * (1 - weich(0.2, 0.42, (roh.x + roh.y + roh.z) / 3))   // nur dunklen Boden aufhellen, heller würde grell
        let g = roh * (1 + 0.75 * auf_) + V3(0.15, 0.03, 0.06) * auf_, du = dunst((A.1 + C.1) / 2)   // am Straßenrand heller, sonst fährt man durch Schwarz
        /* In engen Kehren klappt das Band innen über sich selbst und steht dann als Wand da: solche Stücke weglassen, darunter liegt das mittlere Gitter */
        let vorwaerts = { (u: V3, w: V3) in (w.x - u.x) * k.tx[i] + (w.z - u.z) * k.tz[i] }
        if vorwaerts(A.0, D.0) < k.ds * 0.5 || vorwaerts(B.0, C.0) < k.ds * 0.5 { continue }
        band.dreieck(A.0, B.0, C.0, nach: auf, grund: g, dunst: du); band.dreieck(A.0, C.0, D.0, nach: auf, grund: g * 0.94, dunst: du)
      }
    }
    vor = reihe
  }

  /* Straße: Band, Randlinien, Mittelstriche, Leitpfosten (Farben wie am Mac, unbeleuchtet) */
  var str = Netz()
  func ort(_ s: Double) -> (V3, V3) {
    let (i, f) = stelle(k, s)
    return (V3(mische(k.x[i], k.x[i + 1], f), mische(k.y[i], k.y[i + 1], f), mische(k.z[i], k.z[i + 1], f)), V3(-mische(k.tz[i], k.tz[i + 1], f), 0, mische(k.tx[i], k.tx[i + 1], f)))
  }
  func streifen(_ von: Double, _ bis: Double, _ hub: Double, _ f: V3) {
    for i in 0..<(k.n - 1) {
      let a = V3(k.x[i], k.y[i] + hub, k.z[i]), b = V3(k.x[i + 1], k.y[i + 1] + hub, k.z[i + 1]), na = V3(-k.tz[i], 0, k.tx[i]), nb = V3(-k.tz[i + 1], 0, k.tx[i + 1])
      str.viereck(a + na * von, a + na * bis, b + nb * bis, b + nb * von, nach: auf, grund: f, roh: true)
    }
  }
  streifen(-4.2, 4.2, 0.12, farbe(0x1b1626))
  streifen(-3.81, -3.61, 0.15, farbe(0xFFB347)); streifen(3.61, 3.81, 0.15, farbe(0xFFB347))
  for s in stride(from: 0.85, to: k.len - 4, by: 9) {
    let (a, na) = ort(s), (b, nb) = ort(s + 3.9), h = V3(0, 0.15, 0)
    str.viereck(a + h - na * 0.19, a + h + na * 0.19, b + h + nb * 0.19, b + h - nb * 0.19, nach: auf, grund: farbe(0xF3E9D8), roh: true)
  }
  for i in stride(from: 0, to: k.n, by: 7) { for seite in [-5.0, 5.0] {
    let m = V3(k.x[i] - k.tz[i] * seite, k.y[i], k.z[i] + k.tx[i] * seite), r = 0.11, f = farbe(0xff5c8a)
    for (dx, dz) in [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)] {
      let q = V3(dz, 0, -dx) * r, n = V3(dx, 0, dz), u = m + n * r
      str.viereck(u - q, u + q, u + q + V3(0, 1.1, 0), u - q + V3(0, 1.1, 0), nach: n, grund: f, roh: true)
    }
  } }

  /* Tore: am Ziel, am Fuß und auf der Kuppe des größten Anstiegs (halber Ring über der Straße) */
  var tore: [(Double, UInt32)] = []; if bahn.id != "frei" { tore.append((bahn.dist - 10, 0xf6f0e6)) }   // die freie Fahrt hat kein Ziel
  if let haupt = anstiege(bahn).max(by: { $0.gain < $1.gain }) { tore += [(haupt.s, 0xffb347), (haupt.top, 0xff5c8a)] }
  for (s, hex) in tore where s > 0 && s < k.len {
    let (i, _) = stelle(k, s), m = V3(k.x[i], k.y[i], k.z[i]), t = V3(k.tx[i], 0, k.tz[i]), quer = V3(-k.tz[i], 0, k.tx[i]), f = farbe(hex), R = 7.0, d = 0.4, teile = 28
    func rand(_ a: Double, _ r: Double, _ v: Double) -> V3 { m + quer * (cos(a) * r) + auf * (sin(a) * r) + t * v }
    for j in 0..<teile {
      let a = Double(j) / Double(teile) * .pi, b = Double(j + 1) / Double(teile) * .pi, mitte = (a + b) / 2, aus = quer * cos(mitte) + auf * sin(mitte)
      str.viereck(rand(a, R + d, -d), rand(a, R + d, d), rand(b, R + d, d), rand(b, R + d, -d), nach: aus, grund: f, roh: true)
      str.viereck(rand(a, R - d, -d), rand(a, R - d, d), rand(b, R - d, d), rand(b, R - d, -d), nach: -aus, grund: f * 0.55, roh: true)
      str.viereck(rand(a, R - d, -d), rand(a, R + d, -d), rand(b, R + d, -d), rand(b, R - d, -d), nach: -t, grund: f * 0.8, roh: true)
      str.viereck(rand(a, R - d, d), rand(a, R + d, d), rand(b, R + d, d), rand(b, R - d, d), nach: t, grund: f * 0.8, roh: true)
    }
  }

  /* Leuchtlinie der Runde für die Lobby: so breit, dass sie von weit oben sichtbar bleibt */
  var leucht = Netz(); let lb = 0.0026 * weite
  for i in stride(from: 0, to: k.n - 2, by: 2) {
    let a = V3(k.x[i], k.y[i] + 1 + lb * 0.45, k.z[i]), b = V3(k.x[i + 2], k.y[i + 2] + 1 + lb * 0.45, k.z[i + 2]), na = V3(-k.tz[i], 0, k.tx[i]), nb = V3(-k.tz[i + 2], 0, k.tx[i + 2])
    leucht.viereck(a - na * lb, a + na * lb, b + nb * lb, b - nb * lb, nach: auf, grund: V3(1, 0.72, 0.36), roh: true)
  }

  /* Bäume: Felder von 256 m entlang der Straße, Pyramiden mit vier Seiten */
  var baum = Netz(); var felder = Set<SIMD2<Int32>>()
  for i in stride(from: 0, to: k.n, by: 10) { let cx = Int32((k.x[i] / 256).rounded(.down)), cz = Int32((k.z[i] / 256).rounded(.down)); for a in Int32(-1)...1 { for b in Int32(-1)...1 { felder.insert(SIMD2(cx + a, cz + b)) } } }
  for f in felder.sorted(by: { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }) {
    var s = UInt32(truncatingIfNeeded: Int(f.x) &* 73856093 ^ Int(f.y) &* 19349663)
    func r() -> Double { s = s &* 1664525 &+ 1013904223; return Double(s) / 4294967296 }
    for _ in 0..<150 {
      let x = (Double(f.x) + r()) * 256, z = (Double(f.y) + r()) * 256, gr = 0.6 + r() * 1.1, dreh = r() * 6, hell = 0.07 + r() * 0.06, wahl = r()
      if form.wald(x, z) < 0.5 && wahl > 0.1 { continue }
      guard let nd = form.nah(x, z), nd.0 >= 15, nd.0 < 330 else { continue }
      let y = form.hoehe(x, z).y - 0.3, spitze = V3(x, y + 9 * gr, z), g = V3(hell * 1.45, hell * 0.62, hell * 1.3) * (1.15 + 1.5 * (1 - weich(15, 90, nd.0)))
      var ecken: [V3] = []
      for e in 0..<4 { let w = dreh + Double(e) * .pi / 2; ecken.append(V3(x + cos(w) * 2.4 * gr, y, z + sin(w) * 2.4 * gr)) }
      for e in 0..<4 { let a = ecken[e], b = ecken[(e + 1) % 4]; baum.dreieck(a, b, spitze, nach: (a + b) / 2 - V3(x, y, z) + V3(0, 0.6, 0), grund: g, dunst: 0) }
    }
  }

  return Bauteile(k: k, gelaende: [band, mittel, grob], strasse: str, baeume: baum, leucht: leucht)
}

/* Himmel: Halbkugel von innen mit einem Bild, Farbe aus Höhe und Nähe zur Sonne (Formel aus dem Shader am Mac) */
struct Himmelsteile: Sendable { var pos: [SIMD3<Float>], uv: [SIMD2<Float>], idx: [UInt32], punkte: [UInt8], b: Int, h: Int }
func baueHimmel() -> Himmelsteile {
  let ringe = 24, teile = 64, b = 2048, h = 1024, unten = -0.32 * Double.pi / 2, oben = Double.pi / 2
  func richtung(_ u: Double, _ v: Double) -> V3 { let br = unten + (oben - unten) * v, la = u * 2 * .pi; return V3(cos(br) * cos(la), sin(br), cos(br) * sin(la)) }
  func himmelsfarbe(_ d: V3) -> V3 {
    let hz = linear(farbe(0xF2A25C)), m = linear(farbe(0x8A2F62)), zen = linear(farbe(0x0B0820)), y = min(1, max(-0.2, d.y))
    var c = hz + (m - hz) * weich(0, 0.22, y); c += (zen - c) * weich(0.12, 0.7, y)
    let s = max(0, simd_dot(simd_normalize(d), Landform.sonne))
    c += V3(1, 0.62, 0.3) * (pow(s, 6) * 0.3) + V3(1, 0.85, 0.6) * (pow(s, 90) * 0.4)
    c = simd_min(c, V3(1, 0.8, 0.5))
    return c + (hz * 0.55 - c) * weich(0, -0.2, d.y)
  }
  var pos: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
  for r in 0...ringe { for t in 0...teile { let u = Double(t) / Double(teile), v = Double(r) / Double(ringe); pos.append(SIMD3<Float>(richtung(u, v))); uv.append(SIMD2<Float>(Float(u), Float(v))) } }
  for r in 0..<ringe { for t in 0..<teile { let i = UInt32(r * (teile + 1) + t), j = i + UInt32(teile + 1); idx += [i, i + 1, j + 1, i, j + 1, j] } }
  var punkte = [UInt8](repeating: 255, count: b * h * 4)
  for y in 0..<h { for x in 0..<b {
    let c = himmelsfarbe(richtung((Double(x) + 0.5) / Double(b), 1 - (Double(y) + 0.5) / Double(h))), o = (y * b + x) * 4   // oberste Zeile = v 1
    punkte[o] = UInt8(max(0, min(255, c.x * 255))); punkte[o + 1] = UInt8(max(0, min(255, c.y * 255))); punkte[o + 2] = UInt8(max(0, min(255, c.z * 255)))
  } }
  /* Sterne: einzelne helle Punkte, zum Horizont hin weniger */
  var sd: UInt32 = 77
  func zufall() -> Double { sd = sd &* 1664525 &+ 1013904223; return Double(sd) / 4294967296 }
  for _ in 0..<1400 {
    let la = zufall(), hoch = 0.08 + zufall() * 0.9, v = (asin(hoch) - unten) / (oben - unten), x = Int(la * Double(b)) % b, y = min(h - 1, max(0, Int((1 - v) * Double(h))))
    let kraft = (0.35 + zufall() * 0.65) * weich(0.08, 0.4, hoch), gross = zufall() > 0.85
    for dy in 0...(gross ? 1 : 0) { for dx in 0...(gross ? 1 : 0) {
      let o = (min(h - 1, y + dy) * b + (x + dx) % b) * 4
      for (i, f) in [1.0, 0.95, 0.87].enumerated() { punkte[o + i] = UInt8(min(255, Double(punkte[o + i]) + 255 * f * kraft)) }
    } }
  }
  return Himmelsteile(pos: pos, uv: uv, idx: idx, punkte: punkte, b: b, h: h)
}

/* ---------- Die Szene: hält die Körper und bewegt Kamera und Fahrer ---------- */
@MainActor final class Weltszene {
  let wurzel = Entity()
  private let land = Entity()             // wird in der Lobby überhöht
  private let himmel = Entity()
  private let kamera = PerspectiveCamera()
  private let ich = Figur.ich(), rivale = Figur.geist()
  private let wind = Entity()
  private var striche: [(ModelEntity, V3)] = [], windKraft = 0.0, gsVor: Double?, gv = 0.0
  private var leucht: Entity?
  private var k: Kurve?
  var abo: EventSubscription?
  private var sy = 1.0, orbit = 0.6, sturz = 0.0, fov = 38.0, roll = 0.0, schub = 0.17, sAnz = 0.0
  private var camP = V3(0, 800, 2000), camL = V3.zero, oP = V3.zero, oL = V3.zero
  private var vor = Phase.lobby
  private(set) var bereit = false
  private var bilder = 0, zeit = 0.0

  init() {
    wurzel.addChild(land); wurzel.addChild(himmel); wurzel.addChild(kamera); wurzel.addChild(ich.wurzel); wurzel.addChild(rivale.wurzel); wurzel.addChild(wind)
    ich.wurzel.isEnabled = false; rivale.wurzel.isEnabled = false; baueBeiwerk()
  }
  private static func koerper(_ n: Netz, obenauf: Bool = false) async -> ModelEntity? {
    guard n.anzahl > 0, let bild = n.bild else { return nil }
    var d = MeshDescriptor(); d.positions = MeshBuffers.Positions(n.pos); d.textureCoordinates = MeshBuffers.TextureCoordinates(n.uv)
    d.primitives = .triangles((0..<UInt32(n.pos.count)).map { $0 })
    guard let netz = try? await MeshResource(from: [d]),
          let tex = try? await TextureResource(image: bild, options: .init(semantic: .color, mipmapsMode: .none)) else { return nil }
    var m = UnlitMaterial(); m.color = .init(tint: .white, texture: .init(tex))
    if obenauf { m.readsDepth = false; m.writesDepth = false }
    let e = ModelEntity(mesh: netz, materials: [m])
    if obenauf { e.components.set(ModelSortGroupComponent(group: ModelSortGroup(depthPass: nil), order: 10)) }
    return e
  }
  private static func kuppel() async -> ModelEntity? {
    let t = await Task.detached { baueHimmel() }.value
    guard let q = CGDataProvider(data: Data(t.punkte) as CFData),
          let bild = CGImage(width: t.b, height: t.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: t.b * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                             bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: q, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
    var d = MeshDescriptor(); d.positions = MeshBuffers.Positions(t.pos); d.textureCoordinates = MeshBuffers.TextureCoordinates(t.uv)
    /* von innen sichtbar: beide Drehrichtungen ablegen, dann stimmt es in jedem Fall */
    var beide = t.idx; for i in stride(from: 0, to: t.idx.count, by: 3) { beide += [t.idx[i], t.idx[i + 2], t.idx[i + 1]] }
    d.primitives = .triangles(beide)
    guard let netz = try? await MeshResource(from: [d]), let tex = try? await TextureResource(image: bild, options: .init(semantic: .color, mipmapsMode: .none)) else { return nil }
    var m = UnlitMaterial(); m.color = .init(tint: .white, texture: .init(tex))
    return ModelEntity(mesh: netz, materials: [m])
  }
  /* Neue Runde: neben der Oberfläche bauen, dann in einem Zug tauschen */
  func lade(_ bahn: Bahn) async {
    let t = await Task.detached(priority: .userInitiated) { baueWelt(bahn) }.value
    if Task.isCancelled { return }
    var neu: [Entity] = []
    for n in t.gelaende + [t.strasse, t.baeume] { if let e = await Weltszene.koerper(n) { neu.append(e) } }
    let l = await Weltszene.koerper(t.leucht, obenauf: true), h = himmel.children.isEmpty ? await Weltszene.kuppel() : nil
    if Task.isCancelled { return }
    land.children.forEach { $0.removeFromParent() }
    for e in neu { land.addChild(e) }; if let l { land.addChild(l) }; leucht = l
    if let h { himmel.addChild(h) }
    k = t.k; bereit = true
  }

  private func weite() -> Double { max(1500, (k?.radius ?? 1000) * 2.1) }
  private var rund = false   // freie Fahrt: die Schleife wiederholt sich
  private func wo(_ s: Double) -> Double { let k = k!; return rund && k.len > 0 ? s.truncatingRemainder(dividingBy: k.len) : min(max(s, 0), k.len) }
  private func an(_ s0: Double) -> V3 { let s = wo(s0); let k = k!, (i, f) = stelle(k, s); return V3(mische(k.x[i], k.x[i + 1], f), mische(k.y[i], k.y[i + 1], f) * sy, mische(k.z[i], k.z[i + 1], f)) }
  private func tangente(_ s0: Double) -> V3 { let s = wo(s0); let k = k!, (i, f) = stelle(k, s); return simd_normalize(V3(mische(k.tx[i], k.tx[i + 1], f), (k.y[i + 1] - k.y[i]) / k.ds * sy, mische(k.tz[i], k.tz[i + 1], f))) }
  private func kruemmung(_ s0: Double) -> Double { let s = wo(s0); let k = k!, (i, f) = stelle(k, min(s, k.len)); return mische(k.c[i], k.c[i + 1], f) }
  private func kreis() -> (V3, V3) {
    let k = k!, D = weite(), yM = (k.min[1] + k.max[1]) / 2 * sy
    let hoch = D * 0.27 + (k.max[1] - k.min[1]) * sy * 0.55   // bei viel Relief höher, sonst verdecken Berge die Runde
    return (V3(k.mitte[0] + cos(orbit) * D, yM + hoch, k.mitte[1] + sin(orbit) * D), V3(k.mitte[0], yM, k.mitte[1]))
  }
  private func verfolger(_ s: Double) -> (V3, V3) {
    let k = k!, t = tangente(s); var p = an(s) - t * 6.1; p.x += -t.z * 0.63; p.z += t.x * 0.63; p.y += 2.7
    let y0 = p.y - 2.7 + t.y * 6.1, s2 = rund ? s + 22 : min(s + 22, k.len), t2 = tangente(s2); var l = an(s2); l.x += -t2.z * 0.95; l.z += t2.x * 0.95; l.y -= 2.6 + (l.y - y0) * 0.55
    if s2 - s < 22 { l += t2 * (22 - (s2 - s)) }
    return (p, l)
  }

  /* Ein Bild: dt in Sekunden, z = Zustand der Fahrt */
  func bild(dt: Double, z: Zustand) {
    guard let k, bereit else { return }
    orbit += dt * 0.06; rund = z.frei
    #if DEBUG
    bilder += 1; zeit += dt
    if zeit >= 5 { print("Welt:", Int((Double(bilder) / zeit).rounded()), "Bilder/s"); bilder = 0; zeit = 0 }
    #endif
    let D = weite(), ueber = min(1.5, max(1, D / 4500))   // am Mac bis dreifach; hier wirkten die Berge damit wie Schluchten
    func nach(_ r: Double) -> Double { 1 - exp(-dt * r) }
    if z.phase == .count && vor != .count { sturz = 0; oP = camP; oL = camL }
    if z.phase == .lobby && vor != .lobby { sAnz = 0 }
    vor = z.phase
    var zielSchub = 0.17, zielFov = 38.0, zielRoll = 0.0, nahZ = D * 0.01, fernZ = D * 8
    if z.phase == .lobby {
      sy = mische(sy, ueber, nach(3)); let (p, l) = kreis(); camP += (p - camP) * nach(2.5); camL += (l - camL) * nach(2.5)
    } else if z.phase == .count {
      sturz = min(1, sturz + dt / 3); let e = sturz < 0.5 ? 4 * sturz * sturz * sturz : 1 - pow(-2 * sturz + 2, 3) / 2
      sy = mische(ueber, 1, weich(0, 0.7, sturz)); let (p, l) = verfolger(0)
      camP = oP + (p - oP) * e; camP.y += sin(e * .pi) * D * 0.04; camL = oL + (l - oL) * e
      zielSchub = 0.17 * (1 - e); zielFov = mische(38, 64, e); schub = zielSchub; fov = zielFov; nahZ = mische(D * 0.01, 0.5, e); fernZ = mische(D * 8, 12000, e)
    } else {
      sy = 1
      /* zwischen den Takten (zehn pro Sekunde) weiterrollen, damit die Fahrt nicht ruckelt */
      if z.phase == .ride && !z.pause { sAnz += z.v * dt; sAnz += (z.s - sAnz) * nach(4) } else { sAnz = z.s }
      let ss = rund ? max(sAnz, 0) : min(max(sAnz, 0), k.len), (p, l) = verfolger(ss); camP += (p - camP) * nach(7); camL += (l - camL) * nach(9)
      zielSchub = 0; zielFov = 60 + min(12, max(0, z.v - 6)) * 1.5; zielRoll = min(0.22, max(-0.22, -kruemmung(ss + 6) * 22)); nahZ = 0.5; fernZ = 12000
    }
    land.scale = SIMD3<Float>(1, Float(sy), 1)
    schub = mische(schub, zielSchub, nach(3)); fov = mische(fov, zielFov, nach(3)); roll = mische(roll, zielRoll, nach(2.5))
    leucht?.isEnabled = z.phase == .lobby || (z.phase == .count && sturz < 0.6)

    /* Kamera: in der Lobby liegt die Runde rechts der Mitte, links ist Platz für die Schrift */
    var blick = camL
    if schub > 0.002 { let v = simd_normalize(camL - camP), rechts = simd_normalize(simd_cross(v, V3(0, 1, 0))); blick -= rechts * (simd_length(camL - camP) * schub * 1.25) }
    kamera.look(at: SIMD3<Float>(blick), from: SIMD3<Float>(camP), relativeTo: nil)
    if abs(roll) > 0.001 { kamera.orientation *= simd_quatf(angle: Float(roll), axis: [0, 0, 1]) }
    kamera.camera.fieldOfViewInDegrees = Float(fov); kamera.camera.near = Float(nahZ); kamera.camera.far = Float(fernZ)
    himmel.position = SIMD3<Float>(camP); himmel.scale = SIMD3<Float>(repeating: Float(fernZ * 0.9))

    let draussen = z.phase != .lobby
    ich.wurzel.isEnabled = draussen
    let geistDa = draussen && z.phase != .count && z.gs != nil
    rivale.wurzel.isEnabled = geistDa
    if draussen {
      let lauf = z.phase == .ride && !z.pause ? dt : 0, s = z.phase == .count ? 0 : rund ? max(sAnz, 0) : min(max(sAnz, 0), k.len)
      setze(ich, s, 2.1, lauf, z.phase == .done ? 0 : z.v, z.cad, z.grade)
      if let gs = z.gs, geistDa {
        if let a = gsVor, lauf > 0, gs != a { gv = mische(gv, max(0, min(25, (gs - a) / 0.1)), 0.2) }   // Tempo des Rivalen aus seinem Weg je Takt
        gsVor = gs; setze(rivale, min(max(gs, 0), k.len), 0.85, lauf, gv, nil, 0)
      } else { gsVor = nil }
    }
    /* Fahrtwind: helle Striche, die ab etwa 22 km/h an der Kamera vorbeiziehen */
    windKraft = mische(windKraft, z.phase == .ride && !z.pause ? min(0.3, max(0, (z.v - 6) / 12)) : 0, nach(3))
    wind.isEnabled = windKraft > 0.01
    if wind.isEnabled {
      wind.transform = kamera.transform; wind.components.set(OpacityComponent(opacity: Float(windKraft)))
      let L = 0.3 + z.v * 0.13, weg = (z.pause ? 0 : z.v) * dt * 2.6
      for i in striche.indices { striche[i].1.z += weg; if striche[i].1.z > 2 { striche[i].1.z -= 70 }; let q = striche[i].1; striche[i].0.position = SIMD3<Float>(Float(q.x), Float(q.y), Float(q.z - L / 2)); striche[i].0.scale = [1, 1, Float(L)] }
    }
  }
  /* Figur auf die Straße stellen: s = Stelle, seite = Meter rechts der Mitte */
  private func setze(_ f: Figur, _ s: Double, _ seite: Double, _ dt: Double, _ v: Double, _ cad: Double?, _ grade: Double) {
    let t = tangente(s); var p = an(s); p.x += -t.z * seite; p.z += t.x * seite; p.y += 0.12
    f.wurzel.look(at: SIMD3<Float>(p + t), from: SIMD3<Float>(p), relativeTo: nil)
    f.lege(schraeg: Float(min(0.45, max(-0.45, kruemmung(s) * v * 1.6))))
    f.stelle(dt: Float(dt), v: Float(v), cad: cad.map { Float($0) }, grade: Float(grade))
  }

  /* Was zum Fahrer gehört: zwei Lichter nur für die Figuren (alles andere trägt fertige Farben), Schatten, Lichtfleck auf der Straße, Fahrtwind */
  private func baueBeiwerk() {
    let sonne = DirectionalLight(); sonne.light.color = UIColor(red: 1, green: 0.72, blue: 0.5, alpha: 1); sonne.light.intensity = 5200
    sonne.look(at: SIMD3<Float>(-Landform.sonne) + [0, -0.45, 0], from: .zero, relativeTo: nil); wurzel.addChild(sonne)
    let blau = DirectionalLight(); blau.light.color = UIColor(red: 0.7, green: 0.55, blue: 0.95, alpha: 1); blau.light.intensity = 1800
    blau.look(at: [0.5, -1, 0.6], from: .zero, relativeTo: nil); wurzel.addChild(blau)
    /* weiches Oval als Bild: Farbe mal Deckkraft, zum Rand hin aus */
    func oval(_ f: V3, _ kraft: Double, _ hoch: Double) -> UnlitMaterial? {
      let b = 64, h = 128; var px = [UInt8](repeating: 0, count: b * h * 4)
      for y in 0..<h { for x in 0..<b {
        let u = (Double(x) + 0.5) / Double(b) * 2 - 1, v = (Double(y) + 0.5) / Double(h) * 2 - 1, a = pow(max(0, 1 - (u * u + v * v).squareRoot()), hoch) * kraft, i = (y * b + x) * 4
        px[i] = UInt8(255 * f.x * a); px[i + 1] = UInt8(255 * f.y * a); px[i + 2] = UInt8(255 * f.z * a); px[i + 3] = UInt8(255 * a)
      } }
      guard let q = CGDataProvider(data: Data(px) as CFData),
            let bild = CGImage(width: b, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: b * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: q, decode: nil, shouldInterpolate: true, intent: .defaultIntent),
            let tex = try? TextureResource(image: bild, options: .init(semantic: .color)) else { return nil }
      var m = UnlitMaterial(); m.color = .init(tint: .white, texture: .init(tex)); m.blending = .transparent(opacity: .init(floatLiteral: 1)); m.writesDepth = false
      return m
    }
    /* Lichtfleck: warm, liegt um den Fahrer auf der Straße und reicht nach vorn. Schatten: weich, direkt unter dem Rad. */
    if let m = oval(V3(1, 0.81, 0.59), 0.34, 1.6) { let fleck = ModelEntity(mesh: .generatePlane(width: 8.2, depth: 34), materials: [m]); fleck.position = [-2.1, 0.035, -9]; ich.wurzel.addChild(fleck) }
    if let m = oval(.zero, 0.75, 1.1) { let schatten = ModelEntity(mesh: .generatePlane(width: 1.5, depth: 3.1), materials: [m]); schatten.position = [0.1, 0.05, 0.05]; ich.wurzel.addChild(schatten) }
    var hell = UnlitMaterial(color: UIColor(red: 1, green: 0.9, blue: 0.78, alpha: 1)); hell.blending = .transparent(opacity: .init(floatLiteral: 1))
    let strich = MeshResource.generateBox(size: [0.025, 0.025, 1]); var sd: UInt32 = 4
    func r() -> Double { sd = sd &* 1664525 &+ 1013904223; return Double(sd) / 4294967296 }
    for _ in 0..<56 { var x = (r() - 0.5) * 34; x += x < 0 ? -6 : 6; let e = ModelEntity(mesh: strich, materials: [hell]); wind.addChild(e); striche.append((e, V3(x, (r() - 0.25) * 14, -r() * 70))) }
    wind.isEnabled = false
  }
}

/* Die Ansicht: liegt hinter allem und folgt dem Zustand der Fahrt */
struct Weltbild: View {
  @Environment(Modell.self) private var m
  @State private var szene = Weltszene()
  var body: some View {
    RealityView { inhalt in
      inhalt.camera = .virtual
      inhalt.add(szene.wurzel)
      szene.abo = inhalt.subscribe(to: SceneEvents.Update.self) { e in szene.bild(dt: e.deltaTime, z: m.z) }
    }
    .task(id: (m.bahn?.id ?? "") + (m.bahn?.rev == true ? "<" : ">")) { if let b = m.bahn { if szene.bereit { try? await Task.sleep(for: .milliseconds(220)) }; if !Task.isCancelled { await szene.lade(b) } } }   // beim schnellen Durchschalten nur die Runde bauen, auf der man stehen bleibt
    .allowsHitTesting(false)
  }
}
