/* Gelände der Welt: weiche Hügel mit Wiesen, Feldern, Wald und Bergen. Die Höhe ist eine reine Funktion der Stelle: erzeugte
   Hügel und Berge, die sich an die Straße schmiegen (an der Straße genau Straßenhöhe). Gezeichnet wird in Kacheln mit
   Stufen: nah fein (4 m), fern grob. So passt auch eine 100-km-Strecke in echter Größe hinein. Kacheln entstehen neben der
   Oberfläche; bis alle vier feineren da sind, bleibt die gröbere stehen. Wie src/buehne/welt/gelaende.ts. */
import RealityKit
import WattbuchKern

private let N = 32, WURZEL = 4096.0, MIN = 128.0, SCHUERZE = 8000.0
/* Wiesen je Landschaft: frisch, Spätsommer, Alpen, Lavendel */
private struct Bodenton: Sendable { let wiese, saft, hell, korn, acker, wald, hoch: V3; init(_ h: [UInt32]) { let f = h.map { farbe($0) }; wiese = f[0]; saft = f[1]; hell = f[2]; korn = f[3]; acker = f[4]; wald = f[5]; hoch = f[6] } }
private let TON = [Bodenton([0xA3CF62, 0x82BD58, 0xC6DB72, 0xF0D07A, 0xCB9E74, 0x6AA65C, 0xA9CF74]), Bodenton([0xCBCB66, 0xA3BC5A, 0xEBD37A, 0xF5C765, 0xD49A68, 0x86A650, 0xCFCB78]),
                   Bodenton([0x8CCB72, 0x67B268, 0xB4DB8A, 0xDDE08C, 0xB3A078, 0x4E9867, 0x9CD08C]), Bodenton([0xA9CB72, 0x86B869, 0xD8CDA6, 0xB99CE2, 0xD0B6EA, 0x6DA265, 0xB4CC88])]
private let FELS: [Bergform: V3] = [.spitzen: farbe(0xC3B6BC), .kuppen: farbe(0xCDB8AC), .tafel: farbe(0xE39A74), .karst: farbe(0xCFC8B8), .vulkan: farbe(0x9A8494)], HELLFELS = farbe(0xF2C7A0), SCHNEE = V3(1, 1, 1)
/* See unter einer Brücke: quer zur Straße eine Mulde */
struct Senke: Sendable { var x: Double, z: Double, tx: Double, tz: Double, tief: Double }

/* Höhe und Farbe an jeder Stelle: reine Rechnung, von überall her aufzurufen */
final class Gelaendeform: Sendable {
  let k: Kurve, nh: Naehe, saat: Double, land: Landschaft; private let senken: [Senke], A: Double, y0: Double, y1: Double; let yMittel: Double
  init(_ k: Kurve, _ nh: Naehe, saat: Double, _ land: Landschaft, _ senken: [Senke]) {
    self.k = k; self.nh = nh; self.saat = saat; self.land = land; self.senken = senken
    A = 66 + (k.max[1] - k.min[1]) * 0.1; yMittel = (k.min[1] + k.max[1]) / 2; y0 = k.min[1] - 120 - A; y1 = k.max[1] + A * 0.6 + land.hoch * 0.45
  }
  /* cell = Maschenweite der Kachel (grobe Kacheln lassen der Straße mehr Platz) */
  func hoehe(_ x: Double, _ z: Double, _ cell: Double = 4) -> Double {
    let f = nh.fern(x, z), dF = f.d; var d = dF, yN = f.y; if dF < 420 { let n = nh.nah(x, z); d = n.d; yN = n.y }
    let s = saat, yRef = mische(f.y, yMittel, weich(1500, 6000, dF)), hill = (fbm(x * 0.0011 + s, z * 0.0011) - 0.47) * A * (0.22 + 0.78 * weich(40, 900, d))
    let nahe = d > 9 ? (fbm(x * 0.009 + s, z * 0.009 + 11) - 0.40) * 24 * weich(9, 70, d) : 0   // Buckel neben der Straße, damit man etwas vorbeiziehen sieht
    let weit = weich(land.ab, land.voll, dF), berg = weit > 0 ? weit * land.hoch * richtung(land, x - k.mitte[0], z - k.mitte[1]) * bergform(land, x, z) : 0
    let flat = max(6.8, 1.3 * cell), sink = 0.35 + 0.04 * cell
    var y = mische(yN - sink, yRef + hill + nahe + berg, weich(flat, flat + 140, d))
    for q in senken {
      let dx = x - q.x, dz = z - q.z; if dx * dx + dz * dz > 40000 { continue }
      let w = abs(-dx * q.tz + dz * q.tx), ufer = (fbm(x * 0.022 + 3, z * 0.022) - 0.47) * 46 * weich(8, 34, w), u = abs(dx * q.tx + dz * q.tz) + ufer, p = cell > 8 ? cell : 0
      y -= (1 - weich(15 + p, 33 + p, u)) * (1 - weich(46 + p, 82 + p, w + ufer * 0.8)) * q.tief
    }
    return y
  }
  /* Farbe einer Stelle: Felder und Wiesen unten, Wald, Fels an Hängen, oben hell bis zum Schnee */
  private func boden(_ x: Double, _ y: Double, _ z: Double, _ flach: Double) -> V3 {
    let t = max(0, (y - y0) / (y1 - y0)), gross = fbm(x * 0.004 + 7, z * 0.004 + saat), T = TON[land.ton], form = land.form, ueber = (y - yMittel) / land.hoch
    var c = mische(mische(T.saft, T.wiese, weich(0.30, 0.55, gross)), T.hell, weich(0.52, 0.70, gross) * 0.8)
    /* Felder: gedrehte Rechtecke mit weichem Rand, etwa jedes dritte bestellt */
    let u = (x * 0.82 + z * 0.57) / 96, v = (z * 0.82 - x * 0.57) / 64, i = u.rounded(.down), j = v.rounded(.down), was = streu(i + 3, j + 9)
    if was > 0.64 { c = mische(c, was < 0.80 ? T.korn : was < 0.90 ? T.hell : T.acker, weich(3, 9, min(min(u - i, 1 - u + i) * 96, min(v - j, 1 - v + j) * 64)) * 0.85 * weich(0.80, 0.95, flach)) }
    c = mische(c, T.wald, weich(0.47, 0.56, wald(x, z)) * 0.85); c = mische(c, T.hoch, weich(0.55, 0.85, t))
    /* Fels an steilen Hängen; Tafelberge sind gestreift, Schnee liegt nur auf Zacken und Vulkanen */
    let fels = form == .tafel ? mische(FELS[.tafel]!, HELLFELS, weich(-0.3, 0.5, sin(y * 0.075 + gross * 3))) : FELS[form]!, karst = form == .karst
    c = mische(c, fels, (1 - weich(karst ? 0.42 : 0.62, karst ? 0.64 : 0.84, flach)) * 0.95)
    if form == .vulkan { c = mische(c, fels, weich(0.34, 0.52, ueber)) }
    if form == .spitzen || form == .vulkan { let ab = form == .spitzen ? 0.34 : 0.50; c = mische(c, SCHNEE, weich(ab, ab + 0.10, ueber + (gross - 0.47) * 0.22) * weich(0.34, 0.6, flach)) }
    return c
  }
  /* Wächst hier noch etwas? Oben auf den Bergen und an Wänden nicht */
  func kahl(_ x: Double, _ y: Double, _ z: Double) -> Bool {
    let u = (y - yMittel) / land.hoch
    switch land.form { case .spitzen: return u > 0.30; case .vulkan: return u > 0.32; case .karst, .tafel: return u > 0.1 && abs(hoehe(x + 22, z, 32) - y) + abs(hoehe(x, z + 22, 32) - y) > 20; case .kuppen: return false }
  }
  func wald(_ x: Double, _ z: Double) -> Double { fbm(x * 0.003 + 40, z * 0.003 + saat) }

  /* Eine Kachel: (N+3)² Ecken; der äußere Ring liegt schon auf der Nachbarkachel (weiche Kanten) und hängt als Schürze nach unten */
  func kachel(_ kx: Double, _ kz: Double, _ size: Double) -> (ecken: [Punkt], y: Double) {
    let M = N + 3, cell = size / Double(N); var h = [Double](repeating: 0, count: M * M), e: [Punkt] = [], sum = 0.0; e.reserveCapacity(M * M)
    for b in 0..<M { for a in 0..<M { h[b * M + a] = hoehe(kx + Double(a - 1) * cell, kz + Double(b - 1) * cell, cell) } }
    for b in 0..<M { for a in 0..<M {
      let ia = min(N + 1, max(1, a)), ib = min(N + 1, max(1, b)), rand = a != ia || b != ib, q = ib * M + ia, x = kx + Double(ia - 1) * cell, z = kz + Double(ib - 1) * cell, y = h[q]
      let nx = (h[q - 1] - h[q + 1]) / (2 * cell), nz = (h[q - M] - h[q + M]) / (2 * cell), l = (nx * nx + 1 + nz * nz).squareRoot()
      e.append(Punkt(V3(x, rand ? y - cell * 0.9 - 2 : y, z), V3(nx, 1, nz) / l, mal: byte(boden(x, y, z, 1 / l)), farbe: SIMD4(repeating: 255))); sum += y
    } }
    return (e, sum / Double(M * M))
  }
}
private let KACHELIDX: [UInt16] = { let M = N + 3; var i: [UInt16] = []; for b in 0..<(M - 1) { for a in 0..<(M - 1) { let q = b * M + a; i += [q, q + M, q + 1, q + 1, q + M, q + M + 1].map { UInt16($0) } } }; return i }()

@MainActor final class Gelaende {
  let wurzel = Entity(), form: Gelaendeform
  private final class Kachel { let x: Double, z: Double, size: Double; var y: Double, e: ModelEntity?, kinder: [Kachel]?, gesehen = 0.0, laeuft = false; init(_ x: Double, _ z: Double, _ s: Double, _ y: Double) { self.x = x; self.z = z; size = s; self.y = y } }
  private var wurzeln: [Kachel] = [], zeigt: [Kachel] = [], laufend = 0, uhr = 0.0, fegen = 0.0, zu = false; private let stoff: ShaderGraphMaterial
  private(set) var kacheln = 0, offen = 0

  init(_ f: Gelaendeform, _ stoff: ShaderGraphMaterial) {
    form = f; self.stoff = stoff; let k = f.k
    func r(_ v: Double, _ w: FloatingPointRoundingRule) -> Int { Int((v / WURZEL).rounded(w)) }
    for a in r(k.min[0] - SCHUERZE, .down)..<r(k.max[0] + SCHUERZE, .up) { for b in r(k.min[2] - SCHUERZE, .down)..<r(k.max[2] + SCHUERZE, .up) { wurzeln.append(Kachel(Double(a) * WURZEL, Double(b) * WURZEL, WURZEL, f.yMittel)) } }
  }
  private func baue(_ n: Kachel) {
    n.laeuft = true; laufend += 1; let f = form, x = n.x, z = n.z, s = n.size
    Task { [weak self] in
      let r = await Task.detached(priority: .userInitiated) { f.kachel(x, z, s) }.value; guard let self else { return }; self.laufend -= 1; n.laeuft = false; if self.zu { return }
      guard let m = netzAus(r.ecken, KACHELIDX) else { return }; let e = ModelEntity(mesh: m, materials: [self.stoff]); e.isEnabled = false; n.y = r.y; n.e = e; self.wurzel.addChild(e); self.kacheln += 1
    }
  }
  private func weg(_ n: Kachel) { n.kinder?.forEach { weg($0) }; n.kinder = nil; if let e = n.e { e.removeFromParent(); n.e = nil; kacheln -= 1 } }

  /* Jedes Bild: entscheiden, welche Kacheln zu sehen sind. K = wie früh verfeinert wird, sicht = Sichtweite */
  func update(_ cam: V3, K: Double, sicht: Double, dt: Double) {
    uhr += dt; var neu: [Kachel] = [], will: [(Double, Kachel)] = []
    func besuch(_ n: Kachel) {
      let dx = max(n.x - cam.x, 0, cam.x - n.x - n.size), dz = max(n.z - cam.z, 0, cam.z - n.z - n.size), dy = cam.y - n.y, flach = dx * dx + dz * dz, dist = (flach + dy * dy).squareRoot(); n.gesehen = uhr
      if flach > sicht * sicht { return }; if n.e == nil { if !n.laeuft { will.append((dist - 1e6, n)) }; return }
      if n.size > MIN && dist < n.size * K {
        if n.kinder == nil { let h = n.size / 2; n.kinder = [Kachel(n.x, n.z, h, n.y), Kachel(n.x + h, n.z, h, n.y), Kachel(n.x, n.z + h, h, n.y), Kachel(n.x + h, n.z + h, h, n.y)] }
        var fertig = true; for k in n.kinder! where k.e == nil { fertig = false; k.gesehen = uhr; if !k.laeuft { will.append((dist - n.size, k)) } }
        if fertig { n.kinder!.forEach { besuch($0) }; return }
      }
      neu.append(n)
    }
    wurzeln.forEach { besuch($0) }; offen = will.count + laufend
    let an = Set(neu.map { ObjectIdentifier($0) }); for n in zeigt where !an.contains(ObjectIdentifier(n)) { n.e?.isEnabled = false }
    for n in neu where n.e?.isEnabled == false { n.e?.isEnabled = true }; zeigt = neu
    let viele = dt > 0 ? 4 : 12   // dt 0: die Welt entsteht noch verdeckt, da darf es eilen
    if !will.isEmpty && laufend < viele { will.sort { $0.0 < $1.0 }; for (_, n) in will.prefix(viele - laufend) { baue(n) } }
    /* alle 3 s: Kacheln freigeben, die 20 s nicht gebraucht wurden */
    if uhr - fegen > 3 {
      fegen = uhr; func fege(_ n: Kachel) { guard let k = n.kinder else { return }; if k.allSatisfy({ uhr - $0.gesehen > 20 && !$0.laeuft }) { k.forEach { weg($0) }; n.kinder = nil } else { k.forEach { fege($0) } } }; wurzeln.forEach { fege($0) }
    }
  }
  func schliesse() { zu = true; wurzel.removeFromParent() }
}
