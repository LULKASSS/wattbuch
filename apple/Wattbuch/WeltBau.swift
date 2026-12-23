/* Die Welt, wie sie steht: Gelände, Straße, Bäume, Tunnel, Brücken, Dörfer. Alles entsteht einmal je Runde, neben der
   Oberfläche. Kein Licht zur Laufzeit: Jede Fläche trägt ihre fertige Farbe (warme Sonne, violetter Schatten, Dunst),
   abgelegt als ein Bildpunkt je Dreieck; die langen Schatten der Bäume und Häuser liegen als eigene Flächen auf der Straße.
   Das Licht des Tages kommt als Tönung über alles (`Welt.swift`), Lampen und Fenster liegen getrennt und leuchten weiter.
   Die Runde ist in Stücke geteilt: Gezeichnet wird in der Fahrt nur, was in der Nähe liegt. */
import SwiftUI
import RealityKit
import WattbuchKern

typealias V3 = SIMD3<Double>

/* ---------- Rauschen (fest je Stelle) ---------- */
@inline(__always) func mische(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func mische(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
@inline(__always) func weich(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
@inline(__always) func streu(_ x: Double, _ z: Double) -> Double { let n = sin(x * 127.1 + z * 311.7) * 43758.5453; return n - n.rounded(.down) }
func wertrauschen(_ x: Double, _ z: Double) -> Double {
  let xi = x.rounded(.down), zi = z.rounded(.down), xf = x - xi, zf = z - zi, u = xf * xf * (3 - 2 * xf), v = zf * zf * (3 - 2 * zf)
  let a = streu(xi, zi), b = streu(xi + 1, zi), c = streu(xi, zi + 1), d = streu(xi + 1, zi + 1)
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
}
func fbm(_ x: Double, _ z: Double) -> Double { var f = 0.0, a = 0.5, x = x, z = z; for _ in 0..<4 { f += a * wertrauschen(x, z); a *= 0.5; x *= 2; z *= 2 }; return f }
struct Wurf { var s: UInt32; init(_ n: UInt32) { s = n == 0 ? 1 : n }; mutating func r() -> Double { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return Double(s) / 4294967296 }; mutating func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * r() } }

/* ---------- Farben ---------- */
func farbe(_ h: UInt32) -> V3 { V3(Double((h >> 16) & 255) / 255, Double((h >> 8) & 255) / 255, Double(h & 255) / 255) }
enum Palette {
  static let sonne = simd_normalize(V3(-0.62, 0.42, -0.66))        // tief genug für lange Schatten
  static let dunst = farbe(0xEBAE96), licht = V3(1.16, 1.02, 0.84), schatten = V3(0.50, 0.40, 0.62)
  static let gras = farbe(0xC2A552), gruen = farbe(0x8E9A4E), acker = farbe(0xB57A4C), stoppel = farbe(0xE0B765), waldboden = farbe(0x5E7355), fels = farbe(0xB9675A), hoch = farbe(0xE2A98F), schnee = farbe(0xFFF0E4)
  static let strasse = farbe(0x5B4C63), rand = farbe(0xFFD9A0), creme = farbe(0xFFF1DC), holz = farbe(0xA86A42), stein = farbe(0xC9A79A), wasser = farbe(0x4FA3A6)
  static let nadel = [farbe(0x2F6B62), farbe(0x3B7A66), farbe(0x28595C), farbe(0x4A8565)], laub = [farbe(0xE08A3C), farbe(0xD2603F), farbe(0xF0B24A), farbe(0xB9474A), farbe(0x9DA24B)]
  static let wand = [farbe(0xFFF0DC), farbe(0xF6D3A8), farbe(0xF2B79B), farbe(0xE9E0D2), farbe(0xD9C2C4)], dach = [farbe(0xB0433F), farbe(0xC8613E), farbe(0x7D3B52), farbe(0x4E5A7A)]
}

/* ---------- Form des Geländes: Höhe und Farbe als Funktion der Stelle ---------- */
struct Landform: Sendable {
  struct Senke: Sendable { let x: Double, z: Double, tx: Double, tz: Double, tief: Double }
  let k: Kurve, offen: Bool, seed: Double, A: Double, B: Double, yMittel: Double, y0: Double, y1: Double, senken: [Senke]
  /* Raster von 128 m über die Strecke: für jedes Feld, wo seine Straßenpunkte in der Liste stehen */
  private let rx: Int, rz: Int, rb: Int, rh: Int, ab: [Int32], liste: [Int32]
  private let grob: [Int]
  init(_ k: Kurve, seed: Double, senken: [Senke] = []) {
    self.k = k; self.seed = seed; self.senken = senken
    offen = !k.rund; let relief = k.max[1] - k.min[1]
    A = 66 + relief * 0.1; B = 430 + relief * 0.6; yMittel = (k.min[1] + k.max[1]) / 2
    y0 = k.min[1] - 60 - A * 0.5; y1 = k.max[1] + A * 0.6 + B * 0.55
    func feld(_ v: Double) -> Int { Int((v / 128).rounded(.down)) }
    let x0 = feld(k.min[0]), z0 = feld(k.min[2]), b = feld(k.max[0]) - x0 + 1, h = feld(k.max[2]) - z0 + 1; rx = x0; rz = z0; rb = b; rh = h
    let punkte = Array(stride(from: 0, to: k.n, by: 2)), wo = punkte.map { (feld(k.z[$0]) - z0) * b + feld(k.x[$0]) - x0 }; var a = [Int32](repeating: 0, count: b * h + 1), l = [Int32](repeating: 0, count: punkte.count)
    for w in wo { a[w + 1] += 1 }; for i in 1..<a.count { a[i] += a[i - 1] }; var voll = a
    for (i, w) in wo.enumerated() { l[Int(voll[w])] = Int32(punkte[i]); voll[w] += 1 }
    ab = a; liste = l; grob = Array(stride(from: 0, to: k.n, by: 20))
  }
  /* Abstand zur Straße, Straßenhöhe dort und der Punkt: fern grob über jeden 20. Punkt … */
  func fern(_ x: Double, _ z: Double) -> (Double, Double) {
    var bd = Double.infinity, by = 0.0
    for i in grob { let dx = k.x[i] - x, dz = k.z[i] - z, d = dx * dx + dz * dz; if d < bd { bd = d; by = k.y[i] } }
    return (bd.squareRoot(), by)
  }
  /* … nah genau über ein Raster von 128 m (nil, wenn keine Straße in der Nähe ist) */
  func nah(_ x: Double, _ z: Double) -> (Double, Double, Int)? {
    let cx = Int((x / 128).rounded(.down)) - rx, cz = Int((z / 128).rounded(.down)) - rz
    var bd = Double.infinity, bi = -1; guard cx > -3, cz > -3, cx < rb + 2, cz < rh + 2 else { return nil }
    for b in max(0, cz - 2)...max(0, min(rh - 1, cz + 2)) {
      let von = ab[b * rb + max(0, min(rb - 1, cx - 2))], bis = ab[b * rb + max(0, min(rb - 1, cx + 2)) + 1]; if bis <= von { continue }
      for q in von..<bis { let i = Int(liste[Int(q)]), dx = k.x[i] - x, dz = k.z[i] - z, d = dx * dx + dz * dz; if d < bd { bd = d; bi = i } }
    }
    guard bi >= 0 else { return nil }
    func stueck(_ a: Int, _ b: Int) -> (Double, Double) {
      let vx = k.x[b] - k.x[a], vz = k.z[b] - k.z[a]; var l2 = vx * vx + vz * vz; if l2 == 0 { l2 = 1 }
      let t = min(offen && b == k.n - 1 ? 14 : 1, max(offen && a == 0 ? -14 : 0, ((x - k.x[a]) * vx + (z - k.z[a]) * vz) / l2)), dx = k.x[a] + vx * t - x, dz = k.z[a] + vz * t - z
      return (dx * dx + dz * dz, k.y[a] + (k.y[b] - k.y[a]) * min(1, max(0, t)))
    }
    let p = stueck(max(0, bi - 2), bi), q = stueck(bi, min(k.n - 1, bi + 2)), w = p.0 < q.0 ? p : q
    return (w.0.squareRoot(), w.1, bi)
  }
  /* Höhe an einer Stelle; masche = Maschenweite (grobe Maschen lassen der Straße mehr Platz). Dazu der Abstand zur Straße. */
  func hoehe(_ x: Double, _ z: Double, masche: Double = 4) -> (y: Double, d: Double) {
    let (d, yN) = nah(x, z).map { ($0.0, $0.1) } ?? fern(x, z)
    let yRef = mische(yN, yMittel, weich(1500, 6000, d))
    let huegel = (fbm(x * 0.0011 + seed, z * 0.0011) - 0.47) * A * (0.22 + 0.78 * weich(40, 900, d))
    let nahe = (fbm(x * 0.009 + seed, z * 0.009 + 11) - 0.40) * 26 * weich(9, 70, d)      // Buckel neben der Straße, damit man etwas vorbeiziehen sieht
    let berg = weich(420, 3000, d) * B * (0.12 + 1.5 * pow(fbm(x * 0.0007 + 9 + seed, z * 0.0007 + 4), 1.8))
    let flach = max(7, 1.3 * masche), sink = 0.35 + 0.04 * masche
    var y = mische(yN - sink, yRef + huegel + nahe + berg, weich(flach, flach + 170, d))
    /* Seen unter den Brücken: quer zur Straße eine Mulde; das grobe Gitter muss dort noch tiefer liegen als das feine Band */
    for s in senken {
      let dx = x - s.x, dz = z - s.z; if dx * dx + dz * dz > 40000 { continue }
      let u = abs(dx * s.tx + dz * s.tz), w = abs(dx * -s.tz + dz * s.tx), grob = masche > 8, p = grob ? masche : 0
      y -= (1 - weich(15 + p, 33 + p, u)) * (1 - weich(46 + p, 82 + p, w)) * (s.tief + (grob ? 9 : 0)) * (1 + fbm(x * 0.05, z * 0.05) * 0.25)
    }
    return (y, d)
  }
  func wald(_ x: Double, _ z: Double) -> Double { fbm(x * 0.003 + 40, z * 0.003 + seed) }
  /* Grundfarbe: Felder und Wiesen unten, Wald, Fels an Hängen, oben hell bis zum Schnee */
  func boden(_ x: Double, _ y: Double, _ z: Double, flach: Double) -> V3 {
    let t = min(1, max(0, (y - y0) / (y1 - y0))), w = wald(x, z)
    let fx = (x * 0.82 + z * 0.57) / 74, fz = (z * 0.82 - x * 0.57) / 52, feld = streu(fx.rounded(.down) + 3, fz.rounded(.down) + 9)
    var c = feld < 0.34 ? Palette.gras : feld < 0.62 ? Palette.gruen : feld < 0.82 ? Palette.stoppel : Palette.acker
    c = mische(c, Palette.gras, 0.35)
    c = mische(c, Palette.waldboden, weich(0.47, 0.56, w) * 0.85)
    c = mische(c, Palette.hoch, weich(0.42, 0.72, t))
    c = mische(c, Palette.fels, (1 - weich(0.70, 0.90, flach)) * 0.9)
    c = mische(c, Palette.schnee, weich(0.78, 0.92, t + (streu(x, z) - 0.5) * 0.05) * weich(0.45, 0.7, flach))
    return c * (1 + (streu(x * 0.37, z * 0.37) - 0.5) * 0.11)
  }
  /* Fertige Farbe einer Fläche */
  static func beleuchte(_ grund: V3, _ n: V3, dunst: Double) -> V3 {
    let s = simd_dot(n, Palette.sonne), t = weich(-0.25, 0.85, s)
    return mische(simd_min(grund * mische(Palette.schatten, Palette.licht, t), V3(repeating: 1)), Palette.dunst, dunst)
  }
}

/* ---------- Netz aus einzelnen Dreiecken, jedes mit eigener Farbe (ein Bildpunkt je Dreieck) ---------- */
struct Netz: Sendable {
  static let breite = 512
  var pos: [SIMD3<Float>] = [], punkte: [UInt8] = []
  var anzahl: Int { pos.count / 3 }
  /* nach = wohin die Fläche zeigen soll (bestimmt die Vorderseite) */
  mutating func dreieck(_ a: V3, _ b: V3, _ c: V3, nach: V3, grund: V3, dunst: Double = 0, roh: Bool = false) {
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
  /* Kasten aus Mitte unten, halben Seiten entlang r (rechts) und t (vor), Höhe */
  mutating func kasten(_ m: V3, _ r: V3, _ t: V3, _ h: Double, _ f: V3, dunst: Double = 0, roh: Bool = false, deckel: Bool = true) {
    let o = V3(0, h, 0), a = m - r - t, b = m + r - t, c = m + r + t, d = m - r + t
    viereck(a, b, b + o, a + o, nach: -t, grund: f, dunst: dunst, roh: roh); viereck(b, c, c + o, b + o, nach: r, grund: f, dunst: dunst, roh: roh)
    viereck(c, d, d + o, c + o, nach: t, grund: f, dunst: dunst, roh: roh); viereck(d, a, a + o, d + o, nach: -r, grund: f, dunst: dunst, roh: roh)
    if deckel { viereck(a + o, b + o, c + o, d + o, nach: V3(0, 1, 0), grund: f, dunst: dunst, roh: roh) }
  }
  /* Balken zwischen zwei Punkten, vier Seiten */
  mutating func balken(_ a: V3, _ b: V3, _ d: Double, _ f: V3, roh: Bool = false, dunst: Double = 0) {
    let v = simd_normalize(b - a), h = abs(v.y) > 0.9 ? V3(1, 0, 0) : V3(0, 1, 0), q = simd_normalize(simd_cross(v, h)) * d, o = simd_normalize(simd_cross(q, v)) * d
    viereck(a - q - o, a + q - o, b + q - o, b - q - o, nach: -o, grund: f, dunst: dunst, roh: roh); viereck(a - q + o, a + q + o, b + q + o, b - q + o, nach: o, grund: f, dunst: dunst, roh: roh)
    viereck(a - q - o, a - q + o, b - q + o, b - q - o, nach: -q, grund: f, dunst: dunst, roh: roh); viereck(a + q - o, a + q + o, b + q + o, b + q - o, nach: q, grund: f, dunst: dunst, roh: roh)
  }
  /* Runder Stamm zwischen zwei Punkten */
  mutating func stamm(_ a: V3, _ b: V3, _ r0: Double, _ r1: Double, _ f: V3, _ schnitt: V3) {
    let v = simd_normalize(b - a), q = simd_normalize(simd_cross(v, abs(v.y) > 0.9 ? V3(1, 0, 0) : V3(0, 1, 0))), o = simd_cross(q, v), n = 9
    for i in 0..<n { let u = Double(i) / Double(n) * 2 * .pi, w = Double(i + 1) / Double(n) * 2 * .pi, c = q * cos(u) + o * sin(u), d = q * cos(w) + o * sin(w)
      viereck(a + c * r0, a + d * r0, b + d * r1, b + c * r1, nach: c + d, grund: f * (i % 2 == 0 ? 1 : 0.93)); dreieck(a, a + c * r0, a + d * r0, nach: -v, grund: schnitt); dreieck(b, b + c * r1, b + d * r1, nach: v, grund: schnitt) }
  }
  /* Kegelstumpf mit n Seiten */
  mutating func kegel(_ m: V3, _ r0: Double, _ r1: Double, _ h: Double, _ n: Int, _ f: V3, dreh: Double = 0, dunst: Double = 0, roh: Bool = false, unten: Bool = false) {
    let o = V3(0, h, 0)
    func p(_ i: Int, _ r: Double) -> V3 { let w = dreh + Double(i) / Double(n) * 2 * .pi; return V3(cos(w) * r, 0, sin(w) * r) }
    for i in 0..<n {
      let a = m + p(i, r0), b = m + p(i + 1, r0), nach = p(i, 1) + p(i + 1, 1) + V3(0, (r0 - r1) / max(h, 0.01) * 2, 0)
      if r1 > 0.001 { viereck(a, b, m + o + p(i + 1, r1), m + o + p(i, r1), nach: nach, grund: f, dunst: dunst, roh: roh); dreieck(m + o, m + o + p(i, r1), m + o + p(i + 1, r1), nach: V3(0, 1, 0), grund: f, dunst: dunst, roh: roh) }
      else { dreieck(a, b, m + o, nach: nach, grund: f, dunst: dunst, roh: roh) }
    }
  }
  /* Kantiger Ball (Laubkrone, Fels, Wolke) */
  mutating func ball(_ m: V3, _ r: V3, _ f: V3, _ w: inout Wurf, beule: Double = 0.16, dunst: Double = 0, halb: Bool = false) {
    let g = (1 + 5.0.squareRoot()) / 2
    let e = [V3(-1, g, 0), V3(1, g, 0), V3(-1, -g, 0), V3(1, -g, 0), V3(0, -1, g), V3(0, 1, g), V3(0, -1, -g), V3(0, 1, -g), V3(g, 0, -1), V3(g, 0, 1), V3(-g, 0, -1), V3(-g, 0, 1)].map { simd_normalize($0) * (1 + (w.r() - 0.5) * 2 * beule) * r }
    for (a, b, c) in [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)] {
      let nach = e[a] + e[b] + e[c]; if halb && nach.y < -r.y * 1.6 { continue }
      dreieck(m + e[a], m + e[b], m + e[c], nach: nach, grund: f, dunst: dunst)
    }
  }
  var hoehe: Int { max(1, (anzahl + Netz.breite - 1) / Netz.breite) }
  var bild: CGImage? {
    var b = punkte; b.append(contentsOf: [UInt8](repeating: 0, count: Netz.breite * hoehe * 4 - b.count))
    return bildAus(b, Netz.breite, hoehe, weich: false)
  }
}
func bildAus(_ px: [UInt8], _ b: Int, _ h: Int, weich: Bool, deckend: Bool = true) -> CGImage? {
  guard let q = CGDataProvider(data: Data(px) as CFData) else { return nil }
  return CGImage(width: b, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: b * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                 bitmapInfo: CGBitmapInfo(rawValue: (deckend ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue), provider: q, decode: nil, shouldInterpolate: weich, intent: .defaultIntent)
}

/* ---------- Bauen (läuft neben der Oberfläche) ---------- */
/* Ein Stück der Runde: fest = Boden, Straße, Dinge; licht = was nachts weiterleuchtet; schatten = halb durchsichtig */
struct Stueck: Sendable { var fest = Netz(), licht = Netz(), schatten = Netz(); var ort = V3.zero, weit = 0.0 }
struct Bauteile: Sendable { var k: Kurve; var szenen: [Szene]; var form: Landform; var stuecke: [Stueck]; var weit: [Netz]; var leucht: Netz; var wolken: Netz }

/* Punkt neben der Straße: s = Meter auf der Runde, q = Meter rechts der Mitte; dazu Richtung vor und rechts */
/* Kommen sich zwei Stellen einer Strecke nah, liegen aber sehr verschieden hoch (erzeugte Pässe, deren Ende über dem Start
   liegt), stünde dort eine Klippe: dann die Kurve so weit aufrollen, bis das kaum noch vorkommt. Kurven, Längen und Höhen bleiben. */
func weltkurve(_ rt: Bahn) -> Kurve {
  let k = kurve(rt), schritt = max(4, k.n / 400)
  func klippen(_ k: Kurve) -> Double {
    var summe = 0.0; let p = Array(stride(from: 0, to: k.n, by: schritt)) + [k.n - 1]
    for (a, i) in p.enumerated() { for j in p.dropFirst(a + 1) { let d = hypot(k.x[i] - k.x[j], k.z[i] - k.z[j]), h = abs(k.y[i] - k.y[j]); if h > 7 + d * 0.28 { summe += h - 7 - d * 0.28 } } }
    return summe
  }
  var bester = k, wenig = klippen(k); if wenig == 0 { return k }
  var dreh = 0.0; for i in 1..<k.n { dreh += atan2(k.tx[i - 1] * k.tz[i] - k.tz[i - 1] * k.tx[i], k.tx[i - 1] * k.tx[i] + k.tz[i - 1] * k.tz[i]) }
  for teil in [0.3, 0.5, 0.7, 0.85, 1.0, -0.4] {
    let q = aufgerollt(k, um: (abs(dreh) > 3 ? dreh : 6.2) * teil), n = klippen(q)
    if n < wenig * 0.9 { bester = q; wenig = n }; if n == 0 { break }
  }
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
extension Kurve {
  var rund: Bool { hypot(x[0] - x[n - 1], z[0] - z[n - 1]) < 40 }
  /* Straßenpunkt, auch vor dem Start und hinter dem Ziel (dort geradeaus weiter, eben) */
  func punkt(_ i: Int) -> (x: Double, y: Double, z: Double, tx: Double, tz: Double) {
    let j = Swift.min(n - 1, Swift.max(0, i)), v = Double(i - j) * ds; return (x[j] + tx[j] * v, y[j], z[j] + tz[j] * v, tx[j], tz[j])
  }
  func ort(_ s: Double, _ q: Double = 0) -> (p: V3, t: V3, r: V3) {
    let (i, f) = stelle(self, s), t = simd_normalize(V3(mische(tx[i], tx[i + 1], f), 0, mische(tz[i], tz[i + 1], f))), r = V3(-t.z, 0, t.x)
    return (V3(mische(x[i], x[i + 1], f), mische(y[i], y[i + 1], f), mische(z[i], z[i + 1], f)) + r * q, t, r)
  }
}

func baueWelt(_ bahn: Bahn) -> Bauteile {
  let k = weltkurve(bahn), alle = szenen(bahn, k), seed = Double(saatAus(bahn.id) % 1000) * 0.37, auf = V3(0, 1, 0)
  let form = Landform(k, seed: seed, senken: alle.filter { $0.art == .bruecke }.map { let o = k.ort($0.mitte); return .init(x: o.p.x, z: o.p.z, tx: o.t.x, tz: o.t.z, tief: 10) })
  let weite = max(1500, k.radius * 2.1)
  func dunst(_ d: Double) -> Double { weich(150, max(3600, weite), d) * 0.80 }
  func punkt(_ x: Double, _ z: Double, _ masche: Double) -> (V3, Double) { let h = form.hoehe(x, z, masche: masche); return (V3(x, h.y, z), h.d) }
  func boden(_ n: inout Netz, _ a: V3, _ b: V3, _ c: V3, _ du: Double, hell: Double = 1) {
    let v = simd_normalize(simd_cross(b - a, c - a)), m = (a + b + c) / 3
    n.dreieck(a, b, c, nach: auf, grund: form.boden(m.x, m.y, m.z, flach: abs(v.y)) * hell, dunst: du)
  }
  /* Gitter über ein Rechteck; loch = dort liegt schon ein feineres; der Rand hängt als Schürze nach unten */
  func gitter(x0: Double, z0: Double, x1: Double, z1: Double, n: Int, loch: (Double, Double, Double, Double)?, schuerze: Double) -> Netz {
    var netz = Netz(); let mx = (x1 - x0) / Double(n), mz = (z1 - z0) / Double(n), masche = max(mx, mz, 9)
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
      if (a + b) % 2 == 0 { boden(&netz, A.0, B.0, C.0, dunst((A.1 + B.1 + C.1) / 3)); boden(&netz, A.0, C.0, D.0, dunst((A.1 + C.1 + D.1) / 3)) }
      else { boden(&netz, A.0, B.0, D.0, dunst((A.1 + B.1 + D.1) / 3)); boden(&netz, B.0, C.0, D.0, dunst((B.1 + C.1 + D.1) / 3)) }   // Diagonale wechselt: weniger Webmuster
    } }
    return netz
  }
  let halb = max(k.radius + 1400, weite * 1.2), ix0 = k.mitte[0] - halb, iz0 = k.mitte[1] - halb, ix1 = k.mitte[0] + halb, iz1 = k.mitte[1] + halb, mMasche = 2 * halb / 190
  let mittel = gitter(x0: ix0, z0: iz0, x1: ix1, z1: iz1, n: 190, loch: nil, schuerze: 80)
  let fernRand = max(9000, weite * 3.4), kante = mMasche * 2
  let grob = gitter(x0: k.mitte[0] - fernRand, z0: k.mitte[1] - fernRand, x1: k.mitte[0] + fernRand, z1: k.mitte[1] + fernRand, n: 110,
                    loch: (ix0 + kante, iz0 + kante, ix1 - kante, iz1 - kante), schuerze: 0)

  /* Stücke der Runde */
  let lang = max(420, k.len / 70), anzahl = max(1, Int((k.len / lang).rounded(.up)))
  var st = [Stueck](repeating: Stueck(), count: anzahl)
  func nr(_ s: Double) -> Int { min(anzahl - 1, max(0, Int(s / lang))) }
  func nr(punkt i: Int) -> Int { nr(Double(i) / Double(k.n - 1) * k.len) }
  func meter(_ i: Int) -> Double { Double(i) / Double(k.n - 1) * k.len }
  let tunnel = alle.filter { $0.art == .tunnel }, bruecken = alle.filter { $0.art == .bruecke }, doerfer = alle.filter { $0.art == .dorf }, viadukte = alle.filter { $0.art == .viadukt }
  func imTunnel(_ s: Double, _ mehr: Double = 0) -> Bool { tunnel.contains { s > $0.s - mehr && s < $0.ende + mehr } }

  /* Boden an der Straße: ein Band, quer in Stufen bis 85 m */
  let quer: [Double] = [-85, -60, -40, -26, -16, -9.5, -5.2, 5.2, 9.5, 16, 26, 40, 60, 85]
  let mehr = k.rund ? 2 : 24   // offene Strecken: die Straße kommt schon irgendwoher und führt weiter
  var vor: [(V3, Double)] = []
  for i in stride(from: -(k.rund ? 0 : mehr), to: k.n + (k.rund ? 0 : mehr), by: 2) {
    let P = k.punkt(i)
    var reihe: [(V3, Double)] = []
    for (j, o) in quer.enumerated() {
      let versatz = abs(o) > 10 ? (streu(Double(i), o) - 0.5) * 5 : 0, x = P.x - P.tz * o + P.tx * versatz, z = P.z + P.tx * o + P.tz * versatz
      var q = punkt(x, z, 4)
      let aus = weich(40, 85, abs(o)); if aus > 0 { q.0.y = mische(q.0.y, form.hoehe(x, z, masche: max(9, mMasche)).y, aus) }   // außen in das mittlere Gitter auslaufen
      if j == 0 || j == quer.count - 1 { q.0.y -= 6 }
      reihe.append(q)
    }
    if !vor.isEmpty {
      let n = nr(punkt: i)
      for j in 0..<(quer.count - 1) {
        let A = vor[j], B = vor[j + 1], C = reihe[j + 1], D = reihe[j]
        /* In engen Kehren klappt das Band innen über sich selbst und steht dann als Wand da: solche Stücke weglassen, darunter liegt das mittlere Gitter */
        let vorwaerts = { (u: V3, w: V3) in (w.x - u.x) * P.tx + (w.z - u.z) * P.tz }
        if vorwaerts(A.0, D.0) < k.ds * 0.3 || vorwaerts(B.0, C.0) < k.ds * 0.3 { continue }
        let rand = abs(quer[j] + quer[j + 1]) / 2 < 8 ? 0.92 : 1.0, du = dunst((A.1 + C.1) / 2)
        if (abs(i) / 2 + j) % 2 == 0 { boden(&st[n].fest, A.0, B.0, C.0, du, hell: rand); boden(&st[n].fest, A.0, C.0, D.0, du, hell: rand) }
        else { boden(&st[n].fest, A.0, B.0, D.0, du, hell: rand); boden(&st[n].fest, B.0, C.0, D.0, du, hell: rand) }
      }
    }
    vor = reihe
  }

  /* Straße: Asphalt mit leichten Flicken, Randlinien, Mittelstriche; Leitpfosten mit Katzenauge */
  func streifen(_ von: Double, _ bis: Double, _ hub: Double, _ f: V3, lebt: Bool = false) {
    /* geschlossene Runde: das Ende liegt am Start auf der Straße, dort keine Linien doppelt */
    for i in (lebt || !k.rund ? -mehr : 0)..<(lebt || !k.rund ? k.n - 1 + mehr : k.n - 4) {
      let p = k.punkt(i), q = k.punkt(i + 1), a = V3(p.x, p.y + hub, p.z), b = V3(q.x, q.y + hub, q.z), na = V3(-p.tz, 0, p.tx), nb = V3(-q.tz, 0, q.tx)
      st[nr(punkt: i)].fest.viereck(a + na * von, a + na * bis, b + nb * bis, b + nb * von, nach: auf, grund: lebt ? f * (1 + (streu(Double(i / 3), von) - 0.5) * 0.10) : f, roh: true)
    }
  }
  streifen(-4.3, 0, 0.12, Palette.strasse, lebt: true); streifen(0, 4.3, 0.12, Palette.strasse, lebt: true)
  streifen(-3.95, -3.75, 0.15, Palette.rand); streifen(3.75, 3.95, 0.15, Palette.rand)
  for s in stride(from: 0.85, to: k.len - 22, by: 9) {
    let a = k.ort(s), b = k.ort(s + 3.6), h = V3(0, 0.15, 0)
    st[nr(s)].fest.viereck(a.p + h - a.r * 0.13, a.p + h + a.r * 0.13, b.p + h + b.r * 0.13, b.p + h - b.r * 0.13, nach: auf, grund: Palette.creme, roh: true)
  }
  func boeschung(_ s: Double, _ q: Double) -> V3 { var p = k.ort(s, q).p; p.y = form.hoehe(p.x, p.z).y; return p }
  for s in stride(from: 15.0, to: k.len - 5, by: 35) where !imTunnel(s, 4) && !bruecken.contains(where: { abs($0.mitte - s) < 36 }) {
    for q in [-5.3, 5.3] { let o = k.ort(s, q), p = boeschung(s, q), n = nr(s)
      st[n].fest.kasten(p, o.r * 0.07, o.t * 0.05, 1.05, Palette.creme); st[n].fest.kasten(p + V3(0, 0.78, 0), o.r * 0.075, o.t * 0.055, 0.14, farbe(0x4A2A45)); st[n].licht.kasten(p + V3(0, 0.80, 0) - o.t * 0.03, o.r * 0.045, o.t * 0.04, 0.10, farbe(0xFFC46B), roh: true) }
  }
  /* Kurventafeln: Winkel an der Außenseite enger Kurven, man sieht sie früh */
  var tafel = -100.0
  for i in stride(from: 6, to: k.n - 6, by: 2) where abs(k.c[i]) > 1 / 85.0 && meter(i) - tafel > 13 {
    let s = meter(i), q = k.c[i] > 0 ? -6.4 : 6.4, o = k.ort(s, q), p = boeschung(s, q), n = nr(s); tafel = s; if imTunnel(s, 30) { continue }
    st[n].fest.balken(p, p + V3(0, 1.0, 0), 0.05, farbe(0x6B5468))
    let v = -o.t, r = simd_normalize(simd_cross(auf, v)), m = p + V3(0, 1.35, 0), zeig = k.c[i] > 0 ? 1.0 : -1.0
    st[n].fest.viereck(m - r * 0.62 - auf * 0.42, m + r * 0.62 - auf * 0.42, m + r * 0.62 + auf * 0.42, m - r * 0.62 + auf * 0.42, nach: v, grund: farbe(0xB3304F), roh: true)
    for d in [-0.28, 0.12] { let c = m + v * 0.03 + o.r * (d * zeig), w = o.r * zeig
      st[n].fest.viereck(c - auf * 0.34, c - auf * 0.34 + w * 0.16, c + w * 0.40, c + w * 0.24, nach: v, grund: Palette.creme, roh: true); st[n].fest.viereck(c + auf * 0.34, c + auf * 0.34 + w * 0.16, c + w * 0.40, c + w * 0.24, nach: v, grund: Palette.creme, roh: true) }
  }

  /* Schatten auf der Straße: vom Fuß eines Dings weg von der Sonne, nur wo er auf Asphalt oder Randstreifen fällt */
  let weg = simd_normalize(V3(-Palette.sonne.x, 0, -Palette.sonne.z)), jeHoehe = simd_length(V3(Palette.sonne.x, 0, Palette.sonne.z)) / Palette.sonne.y
  func schatten(_ fuss: V3, hoch: Double, breit: Double, spitz: Bool) {
    let q = V3(-weg.z, 0, weg.x), L = hoch * jeHoehe, teile = max(4, Int(L / 1.6))
    func auflegen(_ p: V3) -> (V3, Bool, Int) { guard let n = form.nah(p.x, p.z) else { return (p, false, 0) }; return (V3(p.x, n.1 + (n.0 < 4.35 ? 0.165 : -0.36), p.z), n.0 < 6.4, n.2) }
    var a: (V3, Bool, Int)?, b: (V3, Bool, Int)?
    for i in 0...teile {
      let u = Double(i) / Double(teile), w = breit * (spitz ? (1 - u) * (0.85 + 0.15 * (i % 2 == 0 ? 1 : -1)) : u < 0.25 ? 0.16 : sin((u - 0.25) / 0.75 * .pi) * 0.95 + 0.06), m = fuss + weg * (L * u)
      let c = auflegen(m - q * w), d = auflegen(m + q * w)
      if let a, let b, a.1 || c.1, b.1 || d.1, !imTunnel(meter(c.2)), abs(c.0.y - fuss.y) < 7 { st[nr(punkt: c.2)].schatten.viereck(a.0, b.0, d.0, c.0, nach: auf, grund: .zero, roh: true) }
      a = c; b = d
    }
  }

  /* ---------- Bauwerke ---------- */
  for e in tunnel {
    /* Ein Bergrücken über der Straße: außen Fels, innen eine helle Röhre mit Lampen */
    let R = 6.7, reihen = max(6, Int(e.laenge / 9)), seiten = 9, bogen = 10
    var aussen: [[V3]] = [], innen: [[V3]] = []
    for i in 0...reihen {
      let u = Double(i) / Double(reihen), s = e.s + e.laenge * u, o = k.ort(s), rand = min(u, 1 - u) * e.laenge, dick = mische(12, 34, weich(0, 34, rand))
      aussen.append((0...seiten).map { j in
        let w = Double(j) / Double(seiten) * .pi, zack = 1 + (streu(Double(i) * 3.1 + Double(e.id), Double(j) * 7.7) - 0.5) * 0.42 * weich(0, 20, rand), r = dick * zack
        return o.p + o.r * (cos(w) * r * 1.25) + auf * (sin(w) * r * 0.86 - (j == 0 || j == seiten ? 9 : 0)) + o.t * ((streu(Double(j), Double(i)) - 0.5) * 5 * weich(0, 12, rand))
      })
      innen.append((0...bogen).map { j in let w = -0.12 + Double(j) / Double(bogen) * (.pi + 0.24); return o.p + o.r * (cos(w) * R) + auf * (sin(w) * R) })
    }
    for i in 0..<reihen {
      let s = e.s + e.laenge * (Double(i) + 0.5) / Double(reihen), n = nr(s), o = k.ort(s)
      for j in 0..<seiten {
        let a = aussen[i][j], b = aussen[i][j + 1], c = aussen[i + 1][j + 1], d = aussen[i + 1][j], nach = (a + c) / 2 - o.p, f1 = streu(Double(i), Double(j)), oben = (a.y + c.y) / 2 - o.p.y > 20
        let f = mische(Palette.fels, oben ? Palette.waldboden : Palette.stein, oben ? 0.75 : f1 * 0.45)
        st[n].fest.dreieck(a, b, c, nach: nach, grund: f); st[n].fest.dreieck(a, c, d, nach: nach, grund: f * 0.96)
      }
      for j in 0..<bogen {
        let h = 0.62 + 0.38 * sin((Double(j) + 0.5) / Double(bogen) * .pi), f = mische(farbe(0x6A3A4E), farbe(0xF0A66A), h * (i % 2 == 0 ? 0.92 : 0.55))
        st[n].licht.viereck(innen[i][j], innen[i][j + 1], innen[i + 1][j + 1], innen[i + 1][j], nach: o.p + auf * 2 - innen[i][j], grund: f, roh: true)
      }
      if i % 2 == 0 { for q in [-0.5, 0.5] { let l = k.ort(s, q * 7.2); st[n].licht.kasten(l.p + auf * (R - 2.0), l.r * 0.22, l.t * 0.8, 0.14, farbe(0xFFF3D0), roh: true) } }
    }
    /* Stirnseiten: Fels zwischen Röhre und Rücken, davor ein heller Steinbogen */
    for (i, sinn) in [(0, -1.0), (reihen, 1.0)] {
      let s = i == 0 ? e.s : e.ende, o = k.ort(s), n = nr(s), vorn = o.t * sinn
      for j in 0..<seiten {
        let w0 = Double(j) / Double(seiten) * .pi, w1 = Double(j + 1) / Double(seiten) * .pi
        func inn(_ w: Double, _ r: Double, _ v: Double = 0) -> V3 { o.p + o.r * (cos(w) * r) + auf * (sin(w) * r - (w < 0.01 || w > 3.13 ? 1.0 : 0)) + vorn * v }
        st[n].fest.viereck(inn(w0, R), inn(w1, R), aussen[i][j + 1], aussen[i][j], nach: vorn, grund: mische(Palette.fels, Palette.stein, 0.25))
        for h in 0..<2 { let a = w0 + (w1 - w0) * Double(h) / 2, b = w0 + (w1 - w0) * (Double(h) + 0.94) / 2
          st[n].fest.viereck(inn(a, R, 0.7), inn(b, R, 0.7), inn(b, R + 1.25, 0.7), inn(a, R + 1.25, 0.7), nach: vorn, grund: Palette.creme)
          st[n].fest.viereck(inn(a, R + 1.25, -0.5), inn(b, R + 1.25, -0.5), inn(b, R + 1.25, 0.7), inn(a, R + 1.25, 0.7), nach: inn((a + b) / 2, 1) - o.p, grund: Palette.creme)
          st[n].fest.viereck(inn(a, R, -0.5), inn(b, R, -0.5), inn(b, R, 0.7), inn(a, R, 0.7), nach: o.p - inn((a + b) / 2, 1), grund: Palette.stein * 0.8) }
      }
    }
  }
  for e in bruecken {
    /* Stahlbogen über einem See */
    let n = nr(e.mitte), m = k.ort(e.mitte), wy = m.p.y - 6.4, rot = farbe(0xC8503F); var w = Wurf(e.saat)
    for i in -9..<9 { for j in -5..<5 {
      let a = m.p + m.r * (Double(i) * 9) + m.t * (Double(j) * 7.4), f = Palette.wasser * (0.86 + w.r() * 0.3); func q(_ x: Double, _ z: Double) -> V3 { var p = a + m.r * x + m.t * z; p.y = wy; return p }
      st[n].fest.dreieck(q(0, 0), q(9, 0), q(9, 7.4), nach: auf, grund: f, roh: true); st[n].fest.dreieck(q(0, 0), q(9, 7.4), q(0, 7.4), nach: auf, grund: w.r() > 0.86 ? mische(f, Palette.creme, 0.5) : f * 1.05, roh: true)
    } }
    let teile = 12, L = 60.0, s0 = e.mitte - L / 2
    func bogen(_ i: Int, _ q: Double) -> V3 { let u = Double(i) / Double(teile), o = k.ort(s0 + L * u, q); return o.p + auf * (0.2 + 9.5 * 4 * u * (1 - u)) }
    for q in [-5.0, 5.0] { for i in 0..<teile {
      let a = k.ort(s0 + L * Double(i) / Double(teile), q).p, b = k.ort(s0 + L * Double(i + 1) / Double(teile), q).p
      st[n].fest.balken(a - auf * 0.35, b - auf * 0.35, 0.42, rot * 0.86); st[n].fest.balken(bogen(i, q), bogen(i + 1, q), 0.34, rot); if i > 0 { st[n].fest.balken(a, bogen(i, q), 0.10, rot * 1.05) }
      st[n].fest.balken(a + auf * 1.1, b + auf * 1.1, 0.06, Palette.creme); if i % 2 == 0 { schatten(a, hoch: 3 + 20 * Double(i) / Double(teile) * (1 - Double(i) / Double(teile)), breit: 0.35, spitz: false) }
    } }
    for i in 3...(teile - 3) { st[n].fest.balken(bogen(i, -5), bogen(i, 5), 0.17, rot); if i % 3 == 0 { let c = (bogen(i, -5) + bogen(i, 5)) / 2 - auf * 0.5; st[n].licht.ball(c, V3(0.3, 0.3, 0.3), farbe(0xFFE7B0), &w) } }
    for s in [-18.0, 18] { let o = k.ort(e.mitte + s); st[n].fest.kasten(o.p - auf * 12, o.r * 4.6, o.t * 1.1, 11.2, Palette.stein) }
    /* zwei Segel auf dem See */
    for q in [-34.0, 41] where w.r() > 0.25 { var p = m.p + m.r * q + m.t * w.r(-9, 9); p.y = wy
      st[n].fest.kasten(p - auf * 0.1, m.r * 1.8, m.t * 0.6, 0.6, Palette.creme); st[n].fest.dreieck(p + auf * 0.6 - m.r * 1.5, p + auf * 0.6 + m.r * 1.3, p + auf * 5.6, nach: -m.t, grund: farbe(0xF0B24A)); st[n].fest.dreieck(p + auf * 0.6 - m.r * 1.5, p + auf * 0.6 + m.r * 1.3, p + auf * 5.6, nach: m.t, grund: farbe(0xF0B24A)) }
  }
  func haus(_ p: V3, _ r: V3, _ t: V3, _ w: inout Wurf, breit b: Double, tief d: Double, hoch h: Double, _ n: Int) {
    let wand = Palette.wand[Int(w.r() * 5) % 5], dach = Palette.dach[Int(w.r() * 4) % 4], first = b * 0.72, o = p + auf * h, x = r * (b + 0.35), y = t * (d + 0.35)
    st[n].fest.kasten(p - auf * 4, r * b, t * d, h + 4, wand, deckel: false)
    st[n].fest.viereck(o - x - y, o - x + y, o + y + auf * first, o - y + auf * first, nach: auf - r, grund: dach); st[n].fest.viereck(o + x - y, o + x + y, o + y + auf * first, o - y + auf * first, nach: auf + r, grund: dach)
    for v in [-1.0, 1] { st[n].fest.dreieck(o - r * b + t * (d * v), o + r * b + t * (d * v), o + t * (d * v) + auf * first, nach: t * v, grund: wand) }
    st[n].fest.kasten(o + r * (b * 0.45) + t * (d * 0.4) + auf * (first * 0.3), r * 0.32, t * 0.32, first * 0.75, Palette.stein)
    for v in [-1.0, 1] { for u in [-0.5, 0.5] {
      let f = p + r * (b * u) + t * ((d + 0.04) * v) + auf * (h * 0.42), g = p + r * ((b + 0.04) * v) + t * (d * u) + auf * (h * 0.42), hell = farbe(w.r() > 0.3 ? 0xFFD98A : 0x7C6A86)
      st[n].licht.viereck(f - r * 0.45, f + r * 0.45, f + r * 0.45 + auf * 1.15, f - r * 0.45 + auf * 1.15, nach: t * v, grund: hell, roh: true); st[n].licht.viereck(g - t * 0.45, g + t * 0.45, g + t * 0.45 + auf * 1.15, g - t * 0.45 + auf * 1.15, nach: r * v, grund: hell, roh: true)
    } }
    schatten(p, hoch: h + first, breit: b, spitz: true)
  }
  func laterne(_ s: Double, _ q: Double) {
    let n = nr(s), o = k.ort(s, q), p = boeschung(s, q); var w = Wurf(UInt32(abs(s)) + 5)
    st[n].fest.balken(p, p + auf * 4.2, 0.07, farbe(0x4A3A52)); let a = p + auf * 4.2, b = a - o.r * (q > 0 ? 1.1 : -1.1); st[n].fest.balken(a, b, 0.06, farbe(0x4A3A52)); st[n].licht.ball(b - auf * 0.25, V3(0.26, 0.26, 0.26), farbe(0xFFEBB8), &w, beule: 0.02)
  }
  for e in doerfer {
    var w = Wurf(e.saat)
    for seite in [-1.0, 1] {
      var s = e.s + w.r(4, 10)
      while s < e.ende - 6 {
        let b = w.r(2.8, 4.0), d = w.r(3.0, 4.6), q = seite * (10.5 + b + w.r() * 4), o = k.ort(s + d, q), y = form.hoehe(o.p.x, o.p.z).y, p = V3(o.p.x, y, o.p.z)
        haus(p, o.r, o.t, &w, breit: b, tief: d, hoch: w.r(3.6, 6.2), nr(s))
        if w.r() > 0.55 { let o2 = k.ort(s + d, q + seite * w.r(13, 20)); haus(V3(o2.p.x, form.hoehe(o2.p.x, o2.p.z).y, o2.p.z), o2.r, o2.t, &w, breit: b, tief: d, hoch: w.r(3.6, 6), nr(s)) }
        s += 2 * d + w.r(2, 6)
      }
    }
    /* Kirche in der zweiten Reihe */
    let o = k.ort(e.mitte, e.seite * 27), p = V3(o.p.x, form.hoehe(o.p.x, o.p.z).y, o.p.z), n = nr(e.mitte)
    st[n].fest.kasten(p - auf * 4, o.r * 2.2, o.t * 2.2, 17, Palette.wand[0], deckel: false); st[n].fest.kegel(p + auf * 13, 3.4, 0, 9, 4, Palette.dach[3], dreh: atan2(o.r.z, o.r.x) + .pi / 4)
    haus(p + o.t * 8, o.r, o.t, &w, breit: 3.6, tief: 6.5, hoch: 6.5, n)
    for s in stride(from: e.s + 6, to: e.ende, by: 26) { laterne(s, 5.7); laterne(s + 13, -5.7) }
    /* Wimpel über der Straße */
    for s in stride(from: e.s + 18, to: e.ende - 10, by: 38) {
      let a = boeschung(s, -7) + auf * 6.6, b = boeschung(s, 7) + auf * 6.6, n = nr(s); st[n].fest.balken(a - auf * 6.6, a, 0.06, Palette.holz); st[n].fest.balken(b - auf * 6.6, b, 0.06, Palette.holz)
      for i in 0..<14 { let u = Double(i) / 14, v = Double(i + 1) / 14, h = { (x: Double) in a + (b - a) * x - auf * (4 * x * (1 - x) * 1.1) }, c = h(u), d = h(v), f = [farbe(0xB3304F), farbe(0xF2B04E), Palette.creme, farbe(0x2F7F86)][i % 4]
        for r in [-1.0, 1] { st[n].fest.dreieck(c, d, (c + d) / 2 - auf * 0.75, nach: k.ort(s).t * r, grund: f, roh: true) } }
    }
  }
  for e in viadukte {
    /* Steinbogenbrücke quer über die Straße, beide Enden in einem Felsen */
    let m = k.ort(e.mitte), n = nr(e.mitte), y = m.p.y + 11.5; var w = Wurf(e.saat)
    func q(_ u: Double, _ h: Double, _ v: Double) -> V3 { var p = m.p + m.r * u + m.t * v; p.y = h; return p }
    for v in [-2.2, 2.2] { st[n].fest.viereck(q(-VIADUKT, y - 1.4, v), q(VIADUKT, y - 1.4, v), q(VIADUKT, y + 0.7, v), q(-VIADUKT, y + 0.7, v), nach: m.t * v, grund: Palette.stein) }
    st[n].fest.viereck(q(-VIADUKT, y, -2.2), q(VIADUKT, y, -2.2), q(VIADUKT, y, 2.2), q(-VIADUKT, y, 2.2), nach: auf, grund: farbe(0x7D6470)); st[n].fest.viereck(q(-VIADUKT, y - 1.4, -2.2), q(VIADUKT, y - 1.4, -2.2), q(VIADUKT, y - 1.4, 2.2), q(-VIADUKT, y - 1.4, 2.2), nach: -auf, grund: Palette.stein * 0.7)
    let weitB = 18.0
    for i in -7...6 {
      let u = (Double(i) + 0.5) * weitB, fuss = form.hoehe(q(u, 0, 0).x, q(u, 0, 0).z).y - 3; st[n].fest.kasten(q(u, fuss, 0), m.r * 1.3, m.t * 2.1, y - 1.4 - fuss, Palette.stein * 0.96)
      schatten(q(u, m.p.y, 0), hoch: 11, breit: 1.4, spitz: false)
      /* Zwickel: vom Pfeiler im Bogen zur Decke */
      for v in [-2.1, 2.1] { for j in 0..<5 { let a0 = Double(j) / 5 * .pi, a1 = Double(j + 1) / 5 * .pi, r = weitB / 2 - 1.3, c = u + weitB / 2; if i == 6 { continue }
        func b(_ a: Double) -> V3 { q(c - cos(a) * r, y - 1.4 - 6 + sin(a) * 5.6, v) }
        st[n].fest.viereck(b(a0), b(a1), q(c - cos(a1) * r, y - 1.3, v), q(c - cos(a0) * r, y - 1.3, v), nach: m.t * v, grund: Palette.stein * (0.94 + Double(j % 2) * 0.08)) } }
    }
    for u in [-VIADUKT, VIADUKT] { let p = q(u * 1.05, form.hoehe(q(u * 1.05, 0, 0).x, q(u * 1.05, 0, 0).z).y - 4, 0); st[n].fest.ball(p, V3(17, y - p.y + 11, 17), Palette.fels, &w, beule: 0.22); st[n].fest.ball(p + m.t * 14, V3(13, y - p.y + 3, 13), mische(Palette.fels, Palette.waldboden, 0.4), &w, beule: 0.22) }
  }
  for e in alle {
    var w = Wurf(e.saat); let n = nr(e.mitte)
    switch e.art {
    case .windrad: for i in 0..<4 { let p = windradOrt(e, i, k, form); st[n].fest.kegel(p - auf * 3, 1.0, 0.5, WINDMAST + 3, 7, Palette.creme) }
    case .stamm:
      let a = k.ort(e.mitte, 0.9), b = k.ort(e.mitte + 1.4, 7.4), f = Palette.holz; let p = a.p + auf * 0.5, q = b.p + auf * 0.55
      st[n].fest.stamm(p, q, 0.42, 0.30, f, farbe(0xE8BE8C)); st[n].fest.stamm(p + a.r * 1.9 + auf * 0.3, p + a.r * 2.3 + auf * 1.2 - a.t * 0.4, 0.13, 0.07, f, farbe(0xE8BE8C)); st[n].fest.ball(q + b.r * 1.6 + auf * 0.4, V3(1.9, 1.5, 1.6), Palette.laub[Int(w.r() * 5) % 5], &w); schatten(a.p, hoch: 0.7, breit: 1.3, spitz: false)
    case .baustelle:
      for (i, d) in [-9.0, -6, -3, 0, 3, 6, 9].enumerated() { let q = 0.7 + abs(d) / 9 * 2.7, o = k.ort(e.mitte + d, q), p = o.p + auf * 0.12; st[n].fest.kasten(p, o.r * 0.2, o.t * 0.2, 0.06, farbe(0xE2653A)); st[n].fest.kegel(p, 0.16, 0.09, 0.34, 7, farbe(0xF07A3E)); st[n].fest.kegel(p + auf * 0.34, 0.095, 0.03, 0.26, 7, i % 2 == 0 ? Palette.creme : farbe(0xF07A3E)); schatten(o.p, hoch: 0.6, breit: 0.16, spitz: true) }
      let o = k.ort(e.mitte - 1, 2.5), p = o.p + auf * 0.12
      for h in [0.55, 0.95] { for i in 0..<6 { let a = p + o.r * (-1.2 + Double(i) * 0.4) + auf * h; st[n].fest.balken(a, a + o.r * 0.4, 0.10, i % 2 == 0 ? farbe(0xB3304F) : Palette.creme) } }
      for x in [-1.0, 1] { st[n].fest.balken(p + o.r * x, p + o.r * x + auf * 1.1, 0.05, farbe(0x6B5468)); st[n].licht.ball(p + o.r * x + auf * 1.25, V3(0.13, 0.13, 0.13), farbe(0xFFB84A), &w, beule: 0) }
      st[n].fest.ball(k.ort(e.mitte + 3, 2.9).p, V3(1.3, 0.8, 1.6), Palette.acker, &w, halb: true)
    case .heuballen: for _ in 0..<7 { let q = e.seite * w.r(12, 40), o = k.ort(e.mitte + w.r(-40, 40), q), p = V3(o.p.x, form.hoehe(o.p.x, o.p.z).y, o.p.z); ballen(&st[n].fest, p, w.r() * 6) }
    case .publikum: for s in stride(from: e.s, to: e.ende, by: 3) { for q in [-5.0, 5.0] { let a = boeschung(s, q), b = boeschung(s + 3, q), n = nr(s); st[n].fest.balken(a, a + auf * 0.95, 0.04, Palette.creme); st[n].fest.balken(a + auf * 0.95, b + auf * 0.95, 0.045, farbe(0xF2B04E)) } }
    default: break
    }
  }

  /* Tore: am Ziel, am Fuß und auf der Kuppe des größten Anstiegs: aufgeblasener Bogen mit Karos */
  for (i, t) in weltTore(bahn, k).enumerated() {
    let o = k.ort(t), n = nr(t), R = 6.6, teile = 18, f = [farbe(0xB3304F), farbe(0xF2B04E), farbe(0x2F7F86)][i % 3]
    func ring(_ a: Double, _ b: Double) -> V3 { let r = R + cos(b) * 0.75; return o.p + o.r * (cos(a) * r) + auf * (sin(a) * r * 0.95 - 0.4) + o.t * (sin(b) * 0.75) }
    for j in 0..<teile { for h in 0..<8 {
      let a0 = Double(j) / Double(teile) * .pi, a1 = Double(j + 1) / Double(teile) * .pi, b0 = Double(h) / 8 * 2 * .pi, b1 = Double(h + 1) / 8 * 2 * .pi, m = o.p + o.r * (cos((a0 + a1) / 2) * R) + auf * (sin((a0 + a1) / 2) * R * 0.95 - 0.4)
      let p = [ring(a0, b0), ring(a1, b0), ring(a1, b1), ring(a0, b1)]; st[n].fest.viereck(p[0], p[1], p[2], p[3], nach: (p[0] + p[2]) / 2 - m, grund: j % 2 == 0 ? f : Palette.creme)
    } }
    schatten(o.p - o.r * R, hoch: 8, breit: 0.8, spitz: false); schatten(o.p + o.r * R, hoch: 8, breit: 0.8, spitz: false)
    let l = i == 0 && bahn.id != "frei" ? 2 : 0
    for x in 0..<(l * 12) { for z in 0..<3 where (x + z) % 2 == 0 { let u = -4.2 + Double(x) * 0.35, a = k.ort(t + Double(z) * 0.5, u), b = k.ort(t + Double(z + 1) * 0.5, u), h = auf * 0.17; st[n].fest.viereck(a.p + h, a.p + a.r * 0.35 + h, b.p + b.r * 0.35 + h, b.p + h, nach: auf, grund: Palette.creme, roh: true) } }
  }

  /* Leuchtlinie der Runde für die Lobby: so breit, dass sie von weit oben sichtbar bleibt */
  var leucht = Netz(); let lb = 0.0026 * weite
  for i in stride(from: 0, to: k.n - 2, by: 2) {
    let a = V3(k.x[i], k.y[i] + 1 + lb * 0.45, k.z[i]), b = V3(k.x[i + 2], k.y[i + 2] + 1 + lb * 0.45, k.z[i + 2]), na = V3(-k.tz[i], 0, k.tx[i]), nb = V3(-k.tz[i + 2], 0, k.tx[i + 2])
    leucht.viereck(a - na * lb, a + na * lb, b + nb * lb, b - nb * lb, nach: auf, grund: V3(1, 0.90, 0.68), roh: true)
  }

  /* Bäume, Büsche, Felsen in Feldern von 256 m entlang der Straße, Gras und Blumen direkt am Rand */
  func freiFuer(_ i: Int, _ d: Double) -> Bool {
    let s = meter(i)
    if tunnel.contains(where: { s > $0.s - 8 && s < $0.ende + 8 }) && d < 50 { return false }
    if bruecken.contains(where: { abs($0.mitte - s) < 42 }) && d < 92 { return false }
    if doerfer.contains(where: { s > $0.s - 6 && s < $0.ende + 6 }) && d < 48 { return false }
    if viadukte.contains(where: { abs($0.mitte - s) < 14 }) { return false }
    return true
  }
  func nadelbaum(_ n: Int, _ p: V3, _ gr: Double, _ f: V3, _ dreh: Double, nah: Bool) {
    if nah { st[n].fest.kegel(p, 0.34 * gr, 0.26 * gr, 1.6 * gr, 5, farbe(0x6E4638)); for (h, r, l) in [(1.2, 2.5, 4.2), (3.6, 2.0, 3.7), (5.9, 1.4, 3.4)] { st[n].fest.kegel(p + auf * (h * gr), r * gr, 0, l * gr, 6, f * (0.92 + h * 0.035), dreh: dreh + h) } }
    else { st[n].fest.kegel(p + auf * (0.8 * gr), 2.3 * gr, 0, 8.4 * gr, 4, f, dreh: dreh) }
  }
  var felder = Set<SIMD2<Int32>>()
  for i in stride(from: 0, to: k.n, by: 10) { let cx = Int32((k.x[i] / 256).rounded(.down)), cz = Int32((k.z[i] / 256).rounded(.down)); for a in Int32(-1)...1 { for b in Int32(-1)...1 { felder.insert(SIMD2(cx + a, cz + b)) } } }
  for f in felder.sorted(by: { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }) {
    var w = Wurf(UInt32(truncatingIfNeeded: Int(f.x) &* 73856093 ^ Int(f.y) &* 19349663))
    for _ in 0..<210 {
      let x = (Double(f.x) + w.r()) * 256, z = (Double(f.y) + w.r()) * 256, gr = 0.62 + w.r() * 0.95, dreh = w.r() * 6, wahl = w.r(), ton = w.r(), dicht = form.wald(x, z)
      guard let nd = form.nah(x, z), nd.0 >= 9.5, nd.0 < 330, freiFuer(nd.2, nd.0) else { continue }
      if dicht < 0.5 && wahl > 0.20 { continue }
      let h = form.hoehe(x, z); if h.y > form.y0 + (form.y1 - form.y0) * 0.86 { continue }
      let p = V3(x, h.y - 0.3, z), n = nr(punkt: nd.2), nah = nd.0 < 85, du = dunst(nd.0)
      if dicht > 0.44 && ton > 0.22 {
        nadelbaum(n, p, gr, mische(Palette.nadel[Int(ton * 40) % 4], Palette.dunst, du), dreh, nah: nah); if nd.0 < 36 { schatten(p, hoch: 9 * gr, breit: 2.4 * gr, spitz: true) }
      } else {
        let c = mische(Palette.laub[Int(ton * 50) % 5], Palette.dunst, du); if nah { st[n].fest.kegel(p, 0.32 * gr, 0.2 * gr, 3 * gr, 5, farbe(0x6E4638)) }
        st[n].fest.ball(p + auf * (4.5 * gr), V3(2.5, 2.4, 2.5) * gr, c, &w); if nah { st[n].fest.ball(p + V3(1.3, 3.5, 0.6) * gr, V3(1.6, 1.4, 1.6) * gr, c * 0.93, &w) }
        if nd.0 < 36 { schatten(p, hoch: 6.8 * gr, breit: 2.4 * gr, spitz: false) }
      }
    }
  }
  /* Alleen: streckenweise Bäume in gleichem Abstand dicht an der Straße; ihre Schatten machen das Tempo sichtbar */
  var aw = Wurf(saatAus(bahn.id + "allee"))
  for s in stride(from: 20.0, to: k.len - 20, by: 13) where wertrauschen(s / 420 + seed, 3.5) > 0.56 {
    let laub = Palette.laub[Int(streu((s / 700).rounded(.down), 8) * 5) % 5]
    for q in [-8.6, 8.6] { let p = boeschung(s, q) - auf * 0.2, i = stelle(k, s).0, gr = 0.95 + aw.r() * 0.25, n = nr(s); guard freiFuer(i, 9), let nd = form.nah(p.x, p.z), nd.0 > 7.6 else { continue }
      st[n].fest.stamm(p, p + auf * (3.4 * gr), 0.24, 0.17, farbe(0x7A5042), farbe(0x7A5042)); st[n].fest.ball(p + auf * (5.4 * gr), V3(2.1, 2.9, 2.1) * gr, laub * (0.94 + aw.r() * 0.12), &aw); schatten(p, hoch: 8 * gr, breit: 2.1 * gr, spitz: false) }
  }
  var w = Wurf(saatAus(bahn.id + "gras"))
  for s in stride(from: 4.0, to: k.len - 4, by: k.len > 45000 ? 4 : 1.5) {
    let q = (w.r() < 0.5 ? -1.0 : 1) * (5.6 + pow(w.r(), 1.6) * 13), p = boeschung(s, q), n = nr(s), i = stelle(k, s).0, was = w.r()
    if imTunnel(s, 2) || bruecken.contains(where: { abs($0.mitte - s) < 34 }) { continue }
    if let nd = form.nah(p.x, p.z), nd.0 < 5.1 || abs(nd.2 - i) > 8 { continue }
    if was < 0.74 {
      let f = mische(Palette.gruen, was < 0.35 ? Palette.stoppel : Palette.gras, w.r()) * 1.08, o = k.ort(s)
      for _ in 0..<5 { let a = p + o.r * w.r(-0.6, 0.6) + o.t * w.r(-0.6, 0.6), d = w.r() * 3.1, v = V3(cos(d), 0, sin(d)) * 0.13; st[n].fest.dreieck(a - v, a + v, a + auf * w.r(0.45, 0.95) + V3(w.r(-0.2, 0.2), 0, w.r(-0.2, 0.2)), nach: -o.t, grund: f, roh: true) }
      if was < 0.24 { for _ in 0..<3 { let a = p + o.r * w.r(-0.9, 0.9) + o.t * w.r(-0.9, 0.9); st[n].fest.kegel(a + auf * w.r(0.35, 0.6), 0.02, 0.13, 0.12, 5, [Palette.creme, farbe(0xF2A0A8), farbe(0xF6C453)][Int(s / 60) % 3], roh: true) } }
    } else if was < 0.86 { st[n].fest.ball(p + auf * 0.3, V3(0.9, 0.7, 0.9) * w.r(0.7, 1.4), was < 0.80 ? Palette.nadel[3] : Palette.laub[Int(was * 100) % 5], &w, halb: true) }
    else if was < 0.90, !doerfer.contains(where: { s > $0.s && s < $0.ende }) { st[n].fest.ball(p, V3(0.8, 0.6, 0.7) * w.r(0.6, 1.9), Palette.stein, &w, beule: 0.25, halb: true) }
  }

  for j in 0..<anzahl {
    let a = k.ort(Double(j) * lang).p, b = k.ort(min(k.len, Double(j + 1) * lang)).p; st[j].ort = (a + b) / 2
    st[j].weit = 0; for s in stride(from: Double(j) * lang, through: min(k.len, Double(j + 1) * lang), by: 30) { st[j].weit = max(st[j].weit, simd_distance(k.ort(s).p, st[j].ort)) }
  }
  /* Wolken: kantige Ballen rundum, sie ziehen langsam */
  var wolken = Netz(); var ww = Wurf(91)
  for i in 0..<26 { let a = Double(i) / 26 * 2 * .pi + ww.r(-0.1, 0.1), d = ww.r(0.55, 0.92), h = ww.r(0.07, 0.30), gr = ww.r(0.6, 1.5), m = V3(cos(a) * d, h, sin(a) * d), quer = V3(-sin(a), 0, cos(a))
    for j in 0..<Int(ww.r(3, 6)) { let v = Double(j) - 2, r = 0.034 * gr * (1 - abs(v) * 0.2) + 0.006; wolken.ball(m + quer * (v * 0.040 * gr), V3(r * 1.35, r * 0.62, r * 1.35), farbe(0xFFE3CF), &ww, beule: 0.10, dunst: 0.35) } }
  return Bauteile(k: k, szenen: alle, form: form, stuecke: st, weit: [mittel, grob], leucht: leucht, wolken: wolken)
}
let VIADUKT = 118.0, WINDMAST = 34.0
func weltTore(_ bahn: Bahn, _ k: Kurve) -> [Double] {
  var t: [Double] = []; if bahn.id != "frei" { t.append(bahn.dist - 10) }   // die freie Fahrt hat kein Ziel
  if let haupt = anstiege(bahn).max(by: { $0.gain < $1.gain }) { t += [haupt.s, haupt.top] }
  return t.filter { $0 > 0 && $0 < k.len }
}
func windradOrt(_ e: Szene, _ i: Int, _ k: Kurve, _ form: Landform) -> V3 {
  var w = Wurf(e.saat &+ UInt32(i) &* 977); let o = k.ort(min(k.len, e.s + e.laenge * (Double(i) + 0.5) / 4), e.seite * w.r(48, 130)); return V3(o.p.x, form.hoehe(o.p.x, o.p.z).y, o.p.z)
}
/* Rundballen, liegend */
func ballen(_ n: inout Netz, _ p: V3, _ dreh: Double) {
  let a = V3(cos(dreh), 0, sin(dreh)) * 0.9, q = V3(-sin(dreh), 0, cos(dreh)), m = p + V3(0, 1.0, 0), f = farbe(0xE6BC62)
  for i in 0..<9 { let u = Double(i) / 9 * 2 * .pi, v = Double(i + 1) / 9 * 2 * .pi, b = { (w: Double) in q * (cos(w) * 1.05) + V3(0, sin(w) * 1.05, 0) }
    n.viereck(m - a + b(u), m - a + b(v), m + a + b(v), m + a + b(u), nach: b((u + v) / 2), grund: f); for s in [-1.0, 1] { n.dreieck(m + a * s, m + a * s + b(u), m + a * s + b(v), nach: a * s, grund: f * 0.9) } }
}

/* ---------- Himmel: drei Bilder (Tag, Abend, Nacht), die ineinander übergehen ---------- */
struct Himmelsteile: Sendable { var pos: [SIMD3<Float>], uv: [SIMD2<Float>], idx: [UInt32], bilder: [[UInt8]], b: Int, h: Int }
func baueHimmel() -> Himmelsteile {
  let ringe = 24, teile = 64, b = 1024, h = 512, unten = -0.32 * Double.pi / 2, oben = Double.pi / 2
  func richtung(_ u: Double, _ v: Double) -> V3 { let br = unten + (oben - unten) * v, la = u * 2 * .pi; return V3(cos(br) * cos(la), sin(br), cos(br) * sin(la)) }
  /* Verlauf in Stufen: Höhe → Farbe; dazu die Sonne (nachts der Mond) */
  let laeufe: [[(Double, V3)]] = [
    [(-0.2, farbe(0xE3A08C)), (0, farbe(0xF6C39A)), (0.10, farbe(0xF0A78F)), (0.28, farbe(0xC48AA0)), (0.55, farbe(0x8478AE)), (1, farbe(0x55609F))],
    [(-0.2, farbe(0xB5605E)), (0, farbe(0xFFB066)), (0.08, farbe(0xF07F5A)), (0.22, farbe(0xB04A6B)), (0.5, farbe(0x5B2F68)), (1, farbe(0x2A1B4A))],
    [(-0.2, farbe(0x3C3A66)), (0, farbe(0x5A4F86)), (0.12, farbe(0x3D3A74)), (0.4, farbe(0x1E2050)), (1, farbe(0x0B0D2C))]]
  func verlauf(_ l: [(Double, V3)], _ y: Double) -> V3 { for i in 1..<l.count where y <= l[i].0 { return mische(l[i - 1].1, l[i].1, max(0, (y - l[i - 1].0) / (l[i].0 - l[i - 1].0))) }; return l[l.count - 1].1 }
  let sonne = simd_normalize(V3(Palette.sonne.x, 0.20, Palette.sonne.z)), mond = simd_normalize(V3(0.7, 0.42, -0.5))
  var pos: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
  for r in 0...ringe { for t in 0...teile { let u = Double(t) / Double(teile), v = Double(r) / Double(ringe); pos.append(SIMD3<Float>(richtung(u, v))); uv.append(SIMD2<Float>(Float(u), Float(v))) } }
  for r in 0..<ringe { for t in 0..<teile { let i = UInt32(r * (teile + 1) + t), j = i + UInt32(teile + 1); idx += [i, i + 1, j + 1, i, j + 1, j, i, j + 1, i + 1, i, j, j + 1] } }   // von beiden Seiten sichtbar
  var bilder: [[UInt8]] = []
  for art in 0..<3 {
    var px = [UInt8](repeating: 255, count: b * h * 4)
    for y in 0..<h { for x in 0..<b {
      let d = richtung((Double(x) + 0.5) / Double(b), 1 - (Double(y) + 0.5) / Double(h)); var c = verlauf(laeufe[art], d.y)
      let s = max(0, simd_dot(d, art == 2 ? mond : sonne))
      if art < 2 { c += V3(1, 0.72, 0.42) * (pow(s, 7) * (art == 0 ? 0.26 : 0.30)); c = mische(c, farbe(art == 0 ? 0xFFF6DC : 0xFFE2A8), weich(0.9945, 0.9958, s)); c += V3(1, 0.85, 0.6) * (pow(s, 160) * 0.35) }
      else { c += V3(0.5, 0.55, 0.9) * (pow(s, 30) * 0.22); c = mische(c, farbe(0xFFF4E2), weich(0.9972, 0.9980, s)) }
      let o = (y * b + x) * 4; c += V3(repeating: (streu(Double(x), Double(y)) - 0.5) / 160)   // gegen Streifen im Verlauf
      px[o] = UInt8(max(0, min(255, c.x * 255))); px[o + 1] = UInt8(max(0, min(255, c.y * 255))); px[o + 2] = UInt8(max(0, min(255, c.z * 255)))
    } }
    if art > 0 {
      var w = Wurf(77)
      for _ in 0..<(art == 2 ? 900 : 220) {
        let la = w.r(), hoch = 0.12 + w.r() * 0.86, v = (asin(hoch) - unten) / (oben - unten), x = Int(la * Double(b)) % b, y = min(h - 1, max(0, Int((1 - v) * Double(h)))), kraft = (0.35 + w.r() * 0.65) * weich(0.1, 0.45, hoch), o = (y * b + x) * 4
        for (i, f) in [1.0, 0.95, 0.87].enumerated() { px[o + i] = UInt8(min(255, Double(px[o + i]) + 255 * f * kraft)) }
      }
    }
    bilder.append(px)
  }
  return Himmelsteile(pos: pos, uv: uv, idx: idx, bilder: bilder, b: b, h: h)
}
