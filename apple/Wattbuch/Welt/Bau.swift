/* Was am Weg steht: Wälder, Alleen, Wiesenblumen, Zäune mit Kühen, Dörfer, Tunnel, Brücken, Tore. Wald entsteht in Feldern
   von 256 m rund um den Fahrer, weit draußen in Feldern von 1 km, alles andere in Stücken von 240 m entlang der Straße;
   hinten verschwindet es wieder. Was wo steht, ist je Strecke fest. Wie src/buehne/welt/bau.ts, nur wird hier alles neben
   der Oberfläche gerechnet (`Bauplan`), und `Bau` stellt es hin. */
import RealityKit
import WattbuchKern

private let FELD = 256.0, WEITFELD = 1024.0, STUECK = 240.0, R = 6.9
let VIADUKT = 118.0, WINDMAST = 34.0
private let STEIN = farbe(0xEAD8C8), CREME = farbe(0xFFF3DF), ROT = farbe(0xDE6A55), GRAS = farbe(0x8FC75A), BRAUN = farbe(0xCDB8AC), WIMPEL = [0xE2556B, 0xF7BE57, 0xFFF3DF, 0x4FA9A4].map { farbe($0) }
func istMuehle(_ e: Szene, _ i: Int) -> Bool { i == 1 && e.saat % 2 == 0 }
func windradOrt(_ f: Gelaendeform, _ e: Szene, _ i: Int) -> V3 { var w = Zufall(Int(e.saat) + i * 977); let k = f.k, p = k.ort(min(k.len, e.s + e.laenge * (Double(i) + 0.5) / 4), e.seite * w.r(48, 130)).p; return V3(p.x, f.hoehe(p.x, p.z), p.z) }
private func saatZwei(_ a: Int, _ b: Int, _ p: Int32, _ q: Int32) -> Int { Int((Int32(truncatingIfNeeded: a) &* p) ^ (Int32(truncatingIfNeeded: b) &* q)) }

/* Alles, was in einem Feld oder Stück steht */
struct Feld: Sendable { var x: Double, z: Double, saetze: [Satz] = [], decken: [Decke] = [], netz = Netz(), see: [Bahnecke] = [], seeIdx: [UInt16] = [] }
enum Feldort: Hashable, Sendable { case stueck(Int), wald(Int, Int), fern(Int, Int) }

final class Bauplan: Sendable {
  let k: Kurve, form: Gelaendeform, szenen: [Szene], katalog: Katalog, id: String, tore: [Double], mitten: [SIMD2<Double>]; private let nh: Naehe, saat: Double
  init(_ f: Gelaendeform, _ szenen: [Szene], _ kat: Katalog, id: String, tore: [Double]) {
    form = f; k = f.k; nh = f.nh; saat = f.saat; self.szenen = szenen; katalog = kat; self.id = id; self.tore = tore; let k = f.k
    mitten = stride(from: 0, to: k.len, by: STUECK).map { let p = k.ort(min(k.len, $0 + STUECK / 2)).p; return SIMD2(p.x, p.z) }
  }
  func baue(_ o: Feldort) -> Feld { switch o { case .stueck(let i): stueck(i); case .wald(let a, let b): waldfeld(a, b); case .fern(let a, let b): fernfeld(a, b) } }
  private func boden(_ s: Double, _ q: Double) -> V3 { let p = k.ort(s, q).p; return V3(p.x, form.hoehe(p.x, p.z), p.z) }
  private func setz(_ f: inout Feld, _ t: String, _ p: V3, _ fx: Double, _ fz: Double, _ g: Double = 1, weit: Double = 9e9, sch: (Double, Double, Schattenart) = (0, 0, .ohne), gy: Double = 1) {
    let h = hypot(fx, fz), l = h == 0 ? 1 : h
    f.saetze.append(Satz(t: Int32(t.isEmpty ? -1 : katalog[t]), ort: F3(p), vor: SIMD2(Float(fx / l), Float(fz / l)), g: Float(g), gy: Float(gy * g), weit: Float(weit), art: sch.2, schHoch: Float(sch.0), schBreit: Float(sch.1)))
  }
  private enum Zu { case vor, zurueck, innen, quer }
  private func an(_ f: inout Feld, _ s: Double, _ q: Double, _ t: String, _ g: Double = 1, weit: Double = 9e9, sch: (Double, Double, Schattenart) = (0, 0, .ohne), _ zu: Zu = .zurueck) {
    let o = k.ort(s, q), z = switch zu { case .vor: o.t; case .zurueck: -o.t; case .innen: o.r * (q > 0 ? -1 : 1); case .quer: o.r }; setz(&f, t, boden(s, q), z.x, z.z, g, weit: weit, sch: sch)
  }
  /* Wo kein Baum stehen darf: am Tunnel, am See, im Dorf, unter der Bahn */
  private func frei(_ i: Int, _ d: Double) -> Bool {
    if i < 0 { return true }; let s = Double(i) / Double(k.n - 1) * k.len
    for e in szenen where s > e.s - 50 && s < e.ende + 50 {
      if e.art == .tunnel && s > e.s - 8 && s < e.ende + 8 && d < 52 || e.art == .bruecke && abs(e.mitte - s) < 42 && d < 92 || e.art == .dorf && s > e.s - 6 && s < e.ende + 6 && d < 50 || e.art == .viadukt && abs(e.mitte - s) < 14 { return false }
    }
    return true
  }
  private func imTunnel(_ s: Double, _ mehr: Double = 0) -> Bool { szenen.contains { $0.art == .tunnel && s > $0.s - mehr && s < $0.ende + mehr } }
  private func amSee(_ s: Double, _ d: Double) -> Bool { szenen.contains { $0.art == .bruecke && abs($0.mitte - s) < d } }
  private func imDorf(_ s: Double) -> Bool { szenen.contains { $0.art == .dorf && s > $0.s - 4 && s < $0.ende + 4 } }

  private func baum(_ f: inout Feld, _ p: V3, _ dicht: Double, _ ton: Double, _ g: Double, _ dreh: Double) {
    let w = Int(ton * 97) % 5
    if dicht > 0.46 && ton > 0.22 { let t = ["tanne1", "tanne2", "tanne1", "tanne2", "tanne3"][w], h = t == "tanne1" ? 7.8 : t == "tanne2" ? 9.8 : 4.2; setz(&f, t, p, cos(dreh), sin(dreh), g, sch: (h * g, 2 * g, .spitz)) }
    else { let t = ["baum1", "baum2", "baum3", "birke", "baum1"][w]; setz(&f, t, p, cos(dreh), sin(dreh), g, sch: (7 * g, (t == "birke" ? 1.4 : 2.3) * g, .krone)) }
  }
  private func waldfeld(_ cx: Int, _ cz: Int) -> Feld {
    var f = Feld(x: (Double(cx) + 0.5) * FELD, z: (Double(cz) + 0.5) * FELD), w = Zufall(saatZwei(cx, cz, 73856093, 19349663))
    for _ in 0..<190 {
      let x = (Double(cx) + w.rnd()) * FELD, z = (Double(cz) + w.rnd()) * FELD, g = 0.7 + w.rnd() * 0.8, dreh = w.rnd() * 6, wahl = w.rnd(), ton = w.rnd(), dicht = form.wald(x, z)
      if dicht < 0.5 && wahl > 0.16 { continue }
      let n = nh.nah(x, z); if n.d < 10.5 || !frei(n.i, n.d) { continue }
      baum(&f, V3(x, form.hoehe(x, z) - 0.15, z), dicht, ton, g, dreh)
    }
    return f
  }
  /* Wald in der Ferne, damit die Welt bis an die Berge bewachsen ist: weniger, dafür größere Bäume, nur einfache Modelle */
  private func fernfeld(_ cx: Int, _ cz: Int) -> Feld {
    var f = Feld(x: (Double(cx) + 0.5) * WEITFELD, z: (Double(cz) + 0.5) * WEITFELD), w = Zufall(saatZwei(cx, cz, 83492791, 29765729))
    for _ in 0..<620 {
      let x = (Double(cx) + w.rnd()) * WEITFELD, z = (Double(cz) + w.rnd()) * WEITFELD, dicht = form.wald(x, z), wahl = w.rnd(), ton = w.rnd(), dreh = w.rnd() * 6, g = w.r(1.5, 2.5)
      if dicht < 0.5 && wahl > 0.22 || nh.fern(x, z).d < 60 { continue }; let y = form.hoehe(x, z, 64); if form.kahl(x, y, z) { continue }
      baum(&f, V3(x, y - 1.2, z), dicht, ton, g, dreh)
    }
    return f
  }

  /* ---------- Ein Stück der Straße ---------- */
  private func stueck(_ nr: Int) -> Feld {
    let ab = Double(nr) * STUECK, bis = min(k.len, ab + STUECK), wand = wertrauschen; var f = Feld(x: mitten[nr].x, z: mitten[nr].y)
    func raster(_ schritt: Double) -> [Double] { stride(from: (ab / schritt).rounded(.up) * schritt, to: bis, by: schritt).filter { $0 > 4 && $0 < k.len - 4 } }
    for s in raster(35) where !imTunnel(s, 4) && !amSee(s, 36) { for q in [-5.7, 5.7] { an(&f, s, q, "pfosten", weit: 260, sch: (1.1, 0.1, .stab)) } }
    /* Kurventafeln außen an engen Kurven */
    var tafel = -99.0
    for i in stride(from: max(6, stelle(k, ab).0), to: min(k.n - 6, stelle(k, bis).0), by: 2) { let s = Double(i) / Double(k.n - 1) * k.len; if abs(k.c[i]) < 1 / 85 || s - tafel < 13 || imTunnel(s, 30) { continue }; tafel = s; an(&f, s, k.c[i] > 0 ? -6.8 : 6.8, k.c[i] > 0 ? "tafel" : "tafel_links", 1.15, weit: 420, sch: (2, 0.8, .klotz)) }
    /* Alleen: streckenweise Bäume in gleichem Abstand; ihre Schatten machen das Tempo sichtbar */
    for s in raster(13) {
      if s < 20 || wand(s / 420 + saat, 3.5) < 0.56 { continue }; let t = ["pappel", "baum2", "birke", "baum1"][Int(wand((s / 700).rounded(.down) * 1.7, 8) * 3.99)], pappel = t == "pappel"
      for q in [-9.0, 9] { let p = boden(s, q), n = nh.nah(p.x, p.z); if n.d < 8 || !frei(n.i, 9) { continue }; let g = 0.95 + wand(s, q) * 0.25, w = s * 1.3 + q; setz(&f, t, p - V3(0, 0.15, 0), cos(w), sin(w), g, sch: ((pappel ? 9.6 : 7) * g, (pappel ? 1.1 : 2) * g, .krone)) }
    }
    /* Am Rand: Gras, Blumen, Büsche, Steine, Pilze */
    var w = Zufall(Int(saatAus(id + "\(nr)")))
    for s in stride(from: ab, to: bis, by: 1.1) {
      let q = (w.rnd() < 0.5 ? -1 : 1) * (5.9 + pow(w.rnd(), 1.7) * 15), was = w.rnd(), g = w.r(0.85, 1.6), dreh = w.rnd() * 6; if imTunnel(s, 3) || amSee(s, 34) || s < 1 { continue }
      let p = boden(s, q); if nh.nah(p.x, p.z).d < 5.5 { continue }; let fx = cos(dreh), fz = sin(dreh), fleck = wand(s / 55, saat)
      if was < 0.56 { setz(&f, "gras", p, fx, fz, g * 1.15, weit: 95) }
      else if was < 0.82 { if fleck > 0.42 { setz(&f, fleck > 0.62 ? "blume1" : "blume2", p, fx, fz, g * 1.1, weit: 95) } else { setz(&f, "gras", p, fx, fz, g, weit: 95) } }
      else if was < 0.90 { setz(&f, was < 0.85 ? "busch2" : "busch1", p, fx, fz, g, weit: 380, sch: (1.2 * g, 0.9 * g, .krone)) }
      else if was < 0.945 { setz(&f, "stein\(1 + Int(was * 900) % 3)", p, fx, fz, g * 0.75, weit: 300, sch: (0.7 * g, 0.7 * g, .krone)) }
      else if was < 0.965 { setz(&f, "pilz", p, fx, fz, g * 1.2, weit: 70) }
    }
    /* Weiden mit Zaun und Kühen, Sonnenblumenfelder */
    let wo = fbm(Double(nr) * 0.37 + saat, 5.5)
    if wo > 0.52 && !szenen.contains(where: { ($0.art == .dorf || $0.art == .tunnel || $0.art == .bruecke) && $0.s < bis + 20 && $0.ende > ab - 20 }) {
      let seite = w.rnd() < 0.5 ? -1.0 : 1; var vor: V3?
      for s in stride(from: ab + 6, to: bis - 4, by: 2.4) { let p = boden(s, seite * 7.6), v = vor; vor = p; guard let v, nh.nah(p.x, p.z).d >= 7 else { continue }; setz(&f, "zaun", (p + v) / 2, -(p.z - v.z), p.x - v.x, weit: 260) }
      for _ in 0..<6 { let p = boden(min(k.len, ab + w.r(20, STUECK - 20)), seite * w.r(12, 34)), a = w.rnd() * 6; if nh.nah(p.x, p.z).d > 10 { setz(&f, "kuh", p, cos(a), sin(a), w.r(1, 1.2), weit: 480, sch: (1.4, 0.8, .klotz)) } }
    } else if wo < 0.40 {
      let seite = w.rnd() < 0.5 ? -1.0 : 1
      for s in stride(from: ab + 20, to: min(bis, ab + 150), by: 1.7) { for q in [8.4, 10.1, 11.8, 13.5] { let x = s + w.r(-0.4, 0.4); if imTunnel(x, 10) || amSee(x, 45) || imDorf(x) || x > k.len { continue }; let p = boden(x, seite * (q + w.r(-0.3, 0.3))), o = k.ort(x); if nh.nah(p.x, p.z).d > 7 { setz(&f, "sonnenblume", p, -o.t.x + w.r(-0.4, 0.4), -o.t.z + w.r(-0.4, 0.4), w.r(0.9, 1.2), weit: 170) } } }
    }
    func hier(_ s: Double) -> Bool { s >= ab && s < bis }
    for t in tore where hier(t) { let o = k.ort(t); setz(&f, "bogen", o.p - V3(0, 0.1, 0), -o.t.x, -o.t.z, 1.04); for q in [-6.9, 6.9] { setz(&f, "busch2", boden(t, q * 1.32), 1, 0, 0.9, sch: (8, 0.9, .klotz)) } }
    for e in szenen where hier(e.mitte) { szene(&f, e) }
    return f
  }

  private func szene(_ f: inout Feld, _ e: Szene) {
    var w = Zufall(Int(e.saat)), n = Netz(); let o = k.ort(e.mitte)
    func eins(_ l: [String]) -> String { l[min(l.count - 1, Int(w.rnd() * Double(l.count)))] }
    switch e.art {
    case .tunnel:
      /* Ein grüner Hügel über der Straße, vorn ein runder Steinbogen, innen eine warme Röhre mit Lampen. Die Wand ist hell, ohne zu
         strahlen (`SANFT`); das tun nur die Lampen */
      let reihen = max(10, Int(e.laenge / 7)), S = 18; var aussen: [[V3]] = [], innen: [[V3]] = []
      func bogen(_ s: Double, _ r: Double, _ h: Double, _ tief: Double) -> [V3] { let x = k.ort(min(max(s, 0), k.len)); return (0...S).map { j in let a = Double(j) / Double(S) * .pi; return x.p + x.r * (cos(a) * r * (1 + (h < 1 ? 0.3 * (1 - h) / 0.14 : 0))) + HOCH * (sin(a) * r * h - (j == 0 || j == S ? tief : 0)) } }
      aussen.append(bogen(e.s - 0.3, R + 0.4, 1, 1))
      for i in 0...reihen {
        let u = Double(i) / Double(reihen), s = e.s + 1.5 + (e.laenge - 3) * u, rand = min(u, 1 - u) * e.laenge, dick = mische(12.5, 32, weich(0, 44, rand)), x = k.ort(s)
        aussen.append(bogen(s, dick, 0.86, 9).enumerated().map { j, p in let b = (fbm(p.x * 0.06 + 3, p.z * 0.06 + Double(j) * 0.3) - 0.47) * dick * 0.5 * weich(2, 26, rand), a = Double(j) / Double(S) * .pi; return p + x.r * (cos(a) * b) + HOCH * (sin(a) * b) })
      }
      aussen.append(bogen(e.ende + 0.3, R + 0.4, 1, 1))
      n.gitter(aussen, { p, m, _, _ in mische(mische(BRAUN, farbe(0xB79C94), fbm(p.x * 0.2, p.y * 0.2)), mische(GRAS, farbe(0x79B455), fbm(p.x * 0.05, p.z * 0.05)), weich(0.02, 0.20, m.y)) }, nach: { $0 - V3(o.p.x, o.p.y - 5, o.p.z) })
      for i in 3..<(aussen.count - 3) { for j in 2..<(S - 1) where w.rnd() < 0.22 { let p = aussen[i][j]; baum(&f, V3(p.x + w.r(-2, 2), p.y - 0.5, p.z + w.r(-2, 2)), j % 4 != 0 ? 0.6 : 0.3, w.rnd(), w.r(0.55, 0.95), w.rnd() * 6) } }
      for s in stride(from: e.s - 0.4, through: e.ende + 0.5, by: (e.laenge + 0.8) / (e.laenge / 4).rounded(.up)) { let x = k.ort(s); innen.append((0..<15).map { j in let a = -0.13 + Double(j) / 14 * (.pi + 0.26); return x.p + x.r * (cos(a) * R) + HOCH * (sin(a) * R) }) }
      n.gitter(innen, { _, _, i, j in mische(farbe(0x8A5A6E), farbe(0xFFC98E), pow(sin(max(0, min(1, (Double(j) - 0.4) / 13.2)) * .pi), 0.8)) * (i % 3 == 0 ? 1 : 0.86) }, nach: { V3(o.p.x, o.p.y + 2, o.p.z) - $0 }, glut: SANFT)
      for (s, z) in [(e.s, -0.5), (e.ende, 0.5)] { let x = k.ort(s); n.rohr((0..<27).map { j in let a = -0.10 + Double(j) / 26 * (.pi + 0.2); return x.p + x.r * (cos(a) * (R + 0.45)) + HOCH * (sin(a) * (R + 0.45)) + x.t * z }, 0.95, { $0 % 2 != 0 ? STEIN : farbe(0xF6E8DA) }, 12) }
      for s in stride(from: e.s + 6, to: e.ende - 4, by: 9) { n.rohr([k.ort(s).p + HOCH * (R - 0.5), k.ort(s + 2.4).p + HOCH * (R - 0.5)], 0.15, farbe(0xFFF4D6), 8, glut: 1) }
      for s in stride(from: e.s, to: e.ende, by: 8) { let x = k.ort(s + 4); f.decken.append(Decke(x: x.p.x, z: x.p.z, tx: x.t.x, tz: x.t.z, lang: 7, breit: mische(9, 24, weich(0, 44, min(s + 4 - e.s, e.ende - s - 4))))) }
    case .bruecke:
      /* Roter Bogen über einem See */
      let L = 62.0, T = 14, s0 = e.mitte - L / 2, wy = o.p.y - 6.2
      func auf(_ i: Double) -> Double { let u = i / Double(T); return 9.6 * 4 * u * (1 - u) }; func bogen(_ i: Double, _ q: Double) -> V3 { k.ort(s0 + L * i / Double(T), q).p + HOCH * (0.1 + auf(i)) }
      for q in [-5.35, 5.35] {
        n.rohr((0...T).map { bogen(Double($0), q) }, 0.40, ROT, 12); let kante = (0...T).map { k.ort(s0 + L * Double($0) / Double(T), q).p }
        n.rohr(kante.map { $0 - HOCH * 0.32 }, 0.46, ROT * 0.92, 10); n.rohr(kante.map { $0 + HOCH * 1.1 }, 0.075, CREME, 8)
        for i in 1..<T { n.rohr([kante[i], bogen(Double(i), q)], 0.085, CREME, 7); setz(&f, "", kante[i], 1, 0, weit: 0, sch: (auf(Double(i)), 0.25, .stab)) }
      }
      for i in stride(from: 4.0, through: Double(T) - 4, by: 1.5) { n.rohr([bogen(i, -5.35), bogen(i, 5.35)], 0.2, ROT, 9) }
      for s in [-19.0, 19] { let x = k.ort(e.mitte + s); n.pfeiler(x.p, x.r, 4.7, x.t, 1.2, x.p.y - 13, x.p.y - 0.4, STEIN) }
      let B = 40, Z = 14
      for a in 0...B { for b in 0...Z { let x = o.p + o.r * ((Double(a) / Double(B) - 0.5) * 176) + o.t * ((Double(b) / Double(Z) - 0.5) * 74); f.see.append(Bahnecke(V3(x.x, wy, x.z), HOCH, min(1, max(0, (wy - form.hoehe(x.x, x.z)) / 3.2)))); if a < B && b < Z { let i = a * (Z + 1) + b; f.seeIdx += [i, i + 1, i + Z + 1, i + 1, i + Z + 2, i + Z + 1].map { UInt16($0) } } } }
      for q in [-36.0, 26, 47] { let p = o.p + o.r * q + o.t * w.r(-9, 9); setz(&f, "boot", V3(p.x, wy + 0.12, p.z), w.r(-1, 1), w.r(-1, 1), w.r(1.2, 1.7)) }
    case .viadukt:
      /* Steinbogenbrücke quer über die Straße, beide Enden in einem Felsen */
      let y = o.p.y + 11.5, W = 18.0
      func q(_ u: Double, _ h: Double, _ v: Double) -> V3 { let p = o.p + o.r * u + o.t * v; return V3(p.x, h, p.z) }; func reihe(_ h: Double, _ v: Double) -> [V3] { (0..<41).map { q(-VIADUKT + Double($0) / 40 * 2 * VIADUKT, h, v) } }
      n.gitter([reihe(y, -2.4), reihe(y, 2.4)], { _, _, _, _ in STEIN * 0.8 }, nach: { _ in HOCH }); for v in [-2.45, 2.45] { n.rohr(reihe(y + 0.75, v), 0.30, CREME, 8); n.rohr(reihe(y - 1, v), 0.22, STEIN * 0.94, 8) }
      for i in -7..<7 {
        let u = (Double(i) + 0.5) * W, x = q(u, 0, 0), c = u + W / 2, r = W / 2 - 1.35; if abs(u) > VIADUKT { continue }; n.pfeiler(x, o.r, 1.4, o.t, 2.25, form.hoehe(x.x, x.z) - 2, y - 6.9, STEIN); setz(&f, "", V3(x.x, o.p.y, x.z), 1, 0, weit: 0, sch: (11, 1.5, .klotz))
        func b(_ v: Double) -> [V3] { (0..<17).map { let a = Double($0) / 16 * .pi; return q(c - cos(a) * r, y - 7 + sin(a) * 5.4, v) } }; func t(_ v: Double) -> [V3] { (0..<17).map { q(c - cos(Double($0) / 16 * .pi) * ($0 == 0 || $0 == 16 ? W / 2 : r), y, v) } }
        if i < 6 { for v in [-2.3, 2.3] { n.gitter([b(v), t(v)], { _, _, a, _ in a != 0 ? STEIN : STEIN * 0.90 }, nach: { _ in o.t * v }) }; n.gitter([b(-2.3), b(2.3)], { _, _, _, _ in STEIN * 0.72 }, nach: { V3(0, y - 14 - $0.y, 0) }) }
      }
      for u in [-VIADUKT, VIADUKT] { for (v, g) in [(0.0, 1.0), (15, 0.8), (-14, 0.7)] { let p = q(u * 1.05, 0, v), h = form.hoehe(p.x, p.z) - 3; setz(&f, "stein2", V3(p.x, h, p.z), w.r(-1, 1), w.r(-1, 1), 17 * g, gy: (y - h + 7) * g / 1.55 / (17 * g)) } }
    case .dorf:
      for seite in [-1.0, 1] {
        var s = e.s + w.r(5, 9)
        while s < e.ende - 5 {
          let t = eins(["haus1", "haus2", "laden", "haus1", "haus2"]), q = seite * (12.3 + w.rnd() * 3), breit = t == "laden" ? 3.6 : t == "haus1" ? 3.2 : 2.8, da = min(k.len, s + breit); an(&f, da, q, t, w.r(0.95, 1.1), sch: (7.5, breit, .klotz), .innen)
          if w.rnd() > 0.5 { an(&f, da, q + seite * w.r(13, 18), eins(["haus1", "haus2"]), sch: (7, 3, .klotz), .innen) }
          if w.rnd() > 0.4 { an(&f, min(k.len, s + breit * 2 + 1.6), seite * w.r(10.5, 13), eins(["baum3", "busch1", "busch2", "birke"]), w.r(0.7, 0.95), sch: (5, 1.5, .krone)) }
          s += 2 * breit + w.r(2.4, 5)
        }
      }
      an(&f, e.mitte, e.seite * 32, "kirche", 1.15, sch: (15, 3, .klotz), .innen)
      for s in stride(from: e.s + 6, to: e.ende, by: 26) { an(&f, s, 6.3, "laterne", weit: 420, sch: (4, 0.12, .stab), .quer); an(&f, min(k.len, s + 13), -6.3, "laterne", weit: 420, sch: (4, 0.12, .stab), .quer); an(&f, min(k.len, s + 6), -7.2, "bank", weit: 200, sch: (0.8, 0.8, .klotz), .innen) }
      an(&f, max(0, e.s - 3), 6.6, "wegweiser", 1.1, weit: 300, sch: (2.2, 0.1, .stab))
      for s in stride(from: e.s + 18, to: e.ende - 8, by: 34) {   // Wimpel über der Straße
        let a = boden(s, -7.4) + HOCH * 6.6, b = boden(s, 7.4) + HOCH * 6.6; func h(_ u: Double) -> V3 { mische(a, b, u) - HOCH * (4.6 * u * (1 - u)) }
        for p in [a, b] { n.rohr([p - HOCH * 7, p + HOCH * 0.2], 0.08, farbe(0xB98052), 8) }; n.rohr((0..<13).map { h(Double($0) / 12) }, 0.025, CREME, 5)
        for i in 0..<16 { let c = h((Double(i) + 0.1) / 16), d = h((Double(i) + 0.9) / 16); n.wimpel(c, d, (c + d) / 2 - HOCH * 0.72, WIMPEL[i % 4]) }
      }
    case .windrad: for i in 0..<4 { let p = windradOrt(form, e, i); if istMuehle(e, i) { setz(&f, "muehle", p, -o.t.x - o.r.x * e.seite, -o.t.z - o.r.z * e.seite, 1.5, sch: (15, 3.5, .klotz)) } else { setz(&f, "mast", p, 1, 0, sch: (34, 0.8, .stab)) } }
    case .stamm: let v = o.r * 0.2 - o.t; setz(&f, "stamm", k.ort(e.mitte, 4.15).p, v.x, v.z, sch: (0.8, 0.9, .krone))
    case .baustelle:
      for d in stride(from: -9.0, through: 9, by: 3) { let x = k.ort(e.mitte + d, 0.7 + abs(d) / 9 * 2.7); setz(&f, "kegel", x.p + HOCH * 0.12, x.t.x, x.t.z, 1.15, sch: (0.75, 0.22, .spitz)) }
      let x = k.ort(e.mitte - 1.4, 2.6), y = k.ort(e.mitte + 3, 2.9); setz(&f, "schranke", x.p + HOCH * 0.12, -x.t.x, -x.t.z, sch: (1.2, 1.1, .klotz)); setz(&f, "erde", y.p + HOCH * 0.05, y.t.x, y.t.z, sch: (0.8, 1.2, .krone))
    case .heuballen: for _ in 0..<8 { let p = boden(min(k.len, max(0, e.mitte + w.r(-44, 44))), e.seite * w.r(13, 42)), a = w.rnd() * 6; if nh.nah(p.x, p.z).d > 9 { setz(&f, "ballen", p, cos(a), sin(a), 1.1, sch: (2.1, 0.9, .klotz)) } }
    case .publikum: for s in stride(from: e.s, to: e.ende, by: 3.04) { for q in [-5.75, 5.75] { an(&f, s, q, "gitter", weit: 260, .innen) } }
    default: break
    }
    f.netz = n
  }

  /* ---------- Was davon jetzt zu sehen ist ---------- */
  struct Blick: Sendable { var x: Double, z: Double, dx: Double, dz: Double, hinten: Double, G: Stufe }
  func auswahl(_ nah: [Feld], _ fern: [Feld], _ b: Blick) -> [[simd_float4x4]] {
    var out = [[simd_float4x4]](repeating: [], count: katalog.namen.count); let G = b.G, x = Float(b.x), z = Float(b.z), bx = Float(b.dx), bz = Float(b.dz), weit = Float(G.baeume), hinten = Float(b.hinten), klein = Float(G.klein), fein = Float(G.fein), F = Float(G.fern)
    for f in nah { let dx = f.x - b.x, dz = f.z - b.z; if hypot(dx, dz) >= 260 && dx * b.dx + dz * b.dz <= -b.hinten { continue }
      for s in f.saetze where s.t >= 0 {
        let dx = s.ort.x - x, dz = s.ort.z - z, d = (dx * dx + dz * dz).squareRoot(); if d > s.weit * klein || d > weit * (0.8 + 0.2 * s.los) + 60 || d > hinten && dx * bx + dz * bz < d * 0.15 { continue }
        let t = Int(s.t), g = katalog.fern[t]; out[d > fein && g >= 0 ? g : t].append(s.lage)
      } }
    /* Ferne Bäume lösen die nahen ab, jeder an seiner eigenen Stelle, damit kein Ring zu sehen ist */
    for f in fern { let fx = f.x - b.x, fz = f.z - b.z, fd = hypot(fx, fz); if fd > G.fern + 700 || fd > 1000 && fx * b.dx + fz * b.dz < 0 { continue }
      for s in f.saetze { let dx = s.ort.x - x, dz = s.ort.z - z, d = (dx * dx + dz * dz).squareRoot(); if d < weit * (0.8 + 0.2 * s.los) || d > F || dx * bx + dz * bz < d * 0.15 { continue }; let g = katalog.fern[Int(s.t)]; if g >= 0 { out[g].append(s.lage) } } }
    return out
  }
  func schatten(_ nah: [Feld], _ x: Double, _ z: Double) -> Schattenbild {
    var b = Schattenbild()
    for f in nah where hypot(f.x - x, f.z - z) <= 360 {
      for s in f.saetze where s.art != .ohne { let px = Double(s.ort.x), pz = Double(s.ort.z); if abs(px - x) < 160 && abs(pz - z) < 160 { b.wirf(px, pz, Double(s.schHoch), Double(s.schBreit), s.art) } }
      for q in f.decken where abs(q.x - x) < 140 && abs(q.z - z) < 140 { b.decke(q) }
    }
    return b
  }
}

@MainActor final class Bau {
  let wurzel = Entity(); private let plan: Bauplan, dinge: Dinge, stoffe: Stoffe; private var vorraete: [Int: Vorrat] = [:], felder: [Feldort: Feld] = [:], koerper: [Feldort: [Entity]] = [:], laufend: Set<Feldort> = []
  private var letzt = (x: 1e9, z: 0.0, dx: 0.0, dz: 0.0), anders = false, waehlt = false, takt = 0, zu = false, vorn = false; private(set) var dichte = 0, offen = 0; let spaet: Bool
  init(_ p: Bauplan, _ d: Dinge) { plan = p; dinge = d; stoffe = d.stoffe; spaet = p.form.land.ton == 1 }

  private func baue(_ o: Feldort) {
    laufend.insert(o); let p = plan
    Task { [weak self] in
      let f = await Task.detached(priority: .userInitiated) { p.baue(o) }.value; guard let self else { return }; self.laufend.remove(o); if self.zu { return }; self.felder[o] = f; self.anders = true; var l: [Entity] = []
      if !f.netz.leer, let m = netzAus(f.netz.ecken, f.netz.idx) { l.append(ModelEntity(mesh: m, materials: [self.stoffe.netz])) }
      if !f.see.isEmpty, let m = netzAus(f.see, f.seeIdx) { l.append(ModelEntity(mesh: m, materials: [self.stoffe.wasser])) }
      if !l.isEmpty { l.forEach { self.wurzel.addChild($0) }; self.koerper[o] = l }
    }
  }
  /* Jedes Bild: Felder im Umkreis nach und nach bauen, und wenn sich genug bewegt hat, die Vorräte neu füllen. hinten = so
     weit bleibt auch stehen, was hinter der Stelle liegt (in der Vorschau fliegt die Kamera ein Stück dahinter) */
  func update(_ x: Double, _ z: Double, _ blick: SIMD2<Double>, _ G: Stufe, hinten: Double) {
    takt += 1
    let viele = vorn ? 3 : 8; if (takt % 4 == 1 || !vorn) && laufend.count < viele {
      /* Was als Nächstes entstehen soll: das Nächstgelegene zuerst */
      var will: [(Double, Feldort)] = []; let weit = G.baeume, cx = Int((x / FELD).rounded(.down)), cz = Int((z / FELD).rounded(.down)), Q = Int((weit / FELD).rounded(.up))
      func pruefe(_ d: Double, _ o: Feldort) { if felder[o] == nil && !laufend.contains(o) { will.append((d, o)) } }
      for (i, m) in plan.mitten.enumerated() { let d = hypot(m.x - x, m.y - z) - 200; if d < weit { pruefe(d, .stueck(i)) } }
      for a in -Q...Q { for b in -Q...Q { let d = hypot((Double(cx + a) + 0.5) * FELD - x, (Double(cz + b) + 0.5) * FELD - z) - 100; if d < weit { pruefe(d, .wald(cx + a, cz + b)) } } }
      let wx = Int((x / WEITFELD).rounded(.down)), wz = Int((z / WEITFELD).rounded(.down)), W = Int((G.fern / WEITFELD).rounded(.up))
      for a in -W...W { for b in -W...W { let fx = (Double(wx + a) + 0.5) * WEITFELD - x, fz = (Double(wz + b) + 0.5) * WEITFELD - z, d = hypot(fx, fz) - 600; if d < G.fern { pruefe(5000 + d + (fx * blick.x + fz * blick.y < -400 ? 3000 : 0), .fern(wx + a, wz + b)) } } }
      offen = will.count + laufend.count; will.sort { $0.0 < $1.0 }; for (_, o) in will.prefix(viele - laufend.count) { baue(o) }
      for (o, f) in felder { let grenze = switch o { case .stueck: weit + 500; case .wald: weit + 560; case .fern: G.fern + 1500 }; if hypot(f.x - x, f.z - z) > grenze { felder[o] = nil; koerper.removeValue(forKey: o)?.forEach { $0.removeFromParent() }; anders = true } }
    }
    if waehlt { return }; if !(anders && takt % 12 == 0) && hypot(letzt.x - x, letzt.z - z) < 12 && letzt.dx * blick.x + letzt.dz * blick.y > 0.985 { return }
    letzt = (x, z, blick.x, blick.y); anders = false; waehlt = true
    let p = plan, nah = felder.filter { if case .fern = $0.key { false } else { true } }.map(\.value), fern = felder.filter { if case .fern = $0.key { true } else { false } }.map(\.value), b = Bauplan.Blick(x: x, z: z, dx: blick.x, dz: blick.y, hinten: hinten, G: G)
    Task { [weak self] in
      let l = await Task.detached(priority: .userInitiated) { p.auswahl(nah, fern, b) }.value; guard let self, !self.zu else { return }; self.fuelle(l); if !self.vorn { self.waehlt = false; return }
      let s = await Task.detached(priority: .userInitiated) { p.schatten(nah, x, z) }.value; if self.zu { return }; self.stoffe.schatten.setze(s); self.stoffe.tafel[.mitte].x = Float(x); self.stoffe.tafel[.mitte].y = Float(z); self.waehlt = false
    }
  }
  /* Erst was wirklich zu sehen ist, wirft auch Schatten (eine neue Welt entsteht hinter der alten) */
  func zeige() { vorn = true; letzt.x = 1e9 }
  private func fuelle(_ l: [[simd_float4x4]]) {
    dichte = 0
    for (t, m) in l.enumerated() {
      dichte += m.count; if m.isEmpty { vorraete[t]?.setze([]); continue }
      if vorraete[t] == nil { let (a, b) = Katalog.farben(plan.katalog.namen[t], spaet: spaet); vorraete[t] = dinge.vorrat(t, a, b); if let v = vorraete[t] { wurzel.addChild(v.e) } }
      vorraete[t]?.setze(m)
    }
  }
  func schliesse() { zu = true; wurzel.removeFromParent() }
}
