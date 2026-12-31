/* Messwerte der Uhr (Garmin, am iPhone dazu Apple Health), für iPhone und Apple TV dieselben: Namen, Einheiten, was üblich
   ist, die Nacht als Striche. Wie sie auf der Seite stehen, sagen HandyKoerper.swift und FernseherKoerper.swift. */
import SwiftUI
import WattbuchKern

enum Messart: String, Hashable, CaseIterable {
  case hrv, puls, schlaf, bb, stress, vo2, gewicht, atem, schritte
  var name: String { switch self { case .hrv: "HRV"; case .puls: "Ruhepuls"; case .schlaf: "Schlaf"; case .bb: "Body Battery"; case .stress: "Stress"; case .vo2: "VO2max"; case .gewicht: "Gewicht"; case .atem: "Atmung"; case .schritte: "Schritte" } }
  var einheit: String { switch self { case .hrv: "ms"; case .puls: "/min"; case .schlaf: "h"; case .gewicht: "kg"; case .atem: "/min"; default: "" } }
  var stellen: Int { self == .vo2 || self == .gewicht ? 1 : 0 }
  var gutHoch: Bool? { switch self { case .hrv, .schlaf, .bb, .vo2: true; case .puls, .stress: false; default: nil } }
  func wert(_ g: GarminTag) -> Double? { switch self { case .hrv: g.hrv; case .puls: g.ruhepuls; case .schlaf: g.schlaf; case .bb: g.bbHoch; case .stress: g.stress; case .vo2: g.vo2; case .gewicht: g.gewicht; case .atem: g.atem; case .schritte: g.schritte } }
  func text(_ v: Double) -> String { self == .schlaf ? stunden(v) : fmt(v, stellen) }
  func delta(_ d: Double) -> String { self == .schlaf ? "\(d >= 0 ? "+" : "−")\(fmt(abs(d) / 60)) min" : wandel(d, stellen) }
  /* kleinste halbe Breite des Üblichen, damit ruhige Werte nicht dauernd auffallen */
  var spiel: Double { switch self { case .hrv: 3; case .puls: 1.5; case .schlaf: 1800; case .bb, .stress: 5; case .vo2: 0.5; case .gewicht: 0.5; case .atem: 0.7; case .schritte: 1500 } }
  /* Farbe für „besser oder schlechter als sonst“; kleine Schwankungen bleiben ohne */
  func farbe(_ d: Double, ab: Double) -> Color { guard let g = gutHoch, abs(d) >= ab else { return Ton.fg2 }; return (d > 0) == g ? Ton.gut : Ton.achtung }
  var bild: String { switch self { case .hrv: "waveform.path.ecg"; case .puls: "heart"; case .schlaf: "moon"; case .bb: "battery.75percent"; case .stress: "gauge.with.dots.needle.50percent"; case .vo2: "lungs"; case .gewicht: "scalemass"; case .atem: "wind"; case .schritte: "figure.walk" } }
}
extension GarminBuch {
  func reihe(_ a: Messart, von: Int, bis: Int) -> [Double?] { (von...bis).map { tage[$0].flatMap(a.wert) } }
  func werte(_ a: Messart, von: Int, bis: Int) -> [Tageswert] { (von...bis).compactMap { t in tage[t].flatMap(a.wert).map { Tageswert(tag: t, wert: $0) } } }
  /* der jüngste Wert, höchstens so viele Tage alt */
  func letzter(_ a: Messart, heute: Int, tage n: Int = 3) -> Tageswert? { werte(a, von: heute - n, bis: heute).last }
}
/* Was eine kleine Kachel über einen Messwert sagt: jüngster Wert, das eigene Übliche, die letzten zwei Wochen */
struct Messstand: Identifiable { var a: Messart, wert: Double, e: Einordnung?, spur: [Double?], damals: Double?; var id: Messart { a } }
extension GarminBuch {
  func stand(_ a: Messart, heute: Int) -> Messstand? {
    let selten = a == .vo2 || a == .gewicht; guard let w = letzter(a, heute: heute, tage: selten ? 60 : 3) else { return nil }
    if selten { return Messstand(a: a, wert: w.wert, e: nil, spur: stride(from: 91, through: 0, by: -7).map { z in mittelwert(werte(a, von: heute - z - 6, bis: heute - z)) }, damals: mittelwert(werte(a, von: heute - 105, bis: heute - 76))) }
    let e: Einordnung? = if a == .hrv, let r = hrvBereich(tage, am: w.tag) { Einordnung(tief: r.tief, hoch: r.hoch, wert: w.wert) } else { einordnung(werte(a, von: heute - 62, bis: w.tag), mindestens: a.spiel) }
    return Messstand(a: a, wert: w.wert, e: e, spur: reihe(a, von: w.tag - 13, bis: w.tag), damals: nil)
  }
}
func mittelwert(_ w: [Tageswert]) -> Double? { w.isEmpty ? nil : w.reduce(0) { $0 + $1.wert } / Double(w.count) }
/* Schlafphasen von tief nach leicht, wach extra; auf dem Helden als Stufen von Weiß */
let SCHLAF: [(name: String, farbe: Color, auf: Color)] = [("Tief", Ton.zwei(0x0C4237, 0x8FE3C4), Auf.fg), ("REM", Ton.zwei(0x2F8069, 0x45AF90), Auf.fg.opacity(0.62)), ("Leicht", Ton.zwei(0x9FCFBE, 0x24594C), Auf.fg.opacity(0.34)), ("Wach", Ton.heute, Auf.achtung)]
func bereitFarbe(_ w: Double) -> Color { w >= 75 ? Ton.gut : w >= 50 ? Ton.heute : Ton.rot }
func uhrzeit(_ m: Double) -> String { let i = Int(m); return "\(i / 60):\(String(format: "%02d", i % 60))" }
/* Tief, REM, leicht, wach; nil ohne Messung */
func schlafphasen(_ g: GarminTag?) -> [Double]? { guard let g else { return nil }; let t = [g.tief, g.rem, g.leicht, g.wach].map { $0 ?? 0 }; return t.reduce(0, +) > 0 ? t : nil }
/* Eine Nacht als Strich: die Phasen, wenn die Uhr sie kennt, sonst nur die Dauer */
func nachtStrich(_ g: GarminTag?) -> Strich {
  if let t = schlafphasen(g) { return Strich((0..<3).map { .init(wert: t[$0], farbe: SCHLAF[$0].auf) }) }
  return Strich(g?.schlaf ?? 0, Auf.fg.opacity(0.62))
}
/* Wie Garmin die Wirkung einer Fahrt nennt */
func garminWort(_ w: String?) -> String? {
  switch w { case "RECOVERY": "Erholung"; case "AEROBIC_BASE": "Grundlage"; case "TEMPO": "Tempo"; case "LACTATE_THRESHOLD": "Schwelle"; case "VO2MAX": "VO2max"; case "ANAEROBIC_CAPACITY": "Anaerob"; case "SPEED": "Sprint"; default: nil }
}
/* +4, −3 mit Farbe nach Bedeutung (gutHoch nil = ohne Wertung) */
func wandel(_ d: Double, _ stellen: Int = 0) -> String { (d > 0 ? "+" : d < 0 ? "−" : "±") + fmt(abs(d), stellen) }

/* ---------- Die letzten zwei Wochen eines Werts vor dem, was üblich ist ---------- */
struct Bandlinie: View {
  @Environment(\.stimmung) private var t
  let werte: [Double?]; var band: (tief: Double, hoch: Double)? = nil; var farbe = Ton.fg; var mass: CGFloat = 1, hoehe: CGFloat? = 40      // hoehe nil: füllt, was da ist
  var body: some View {
    Canvas { c, g in
      let da = werte.compactMap { $0 }; guard da.count > 1, werte.count > 1 else { return }
      let lo = min(da.min()!, band?.tief ?? .infinity), hi = max(da.max()!, band?.hoch ?? -.infinity), sp = max(hi - lo, 0.001)
      let y = { (v: Double) -> CGFloat in 5 * mass + (g.height - 10 * mass) * (1 - CGFloat((v - lo) / sp)) }, x = { (i: Int) -> CGFloat in mass + (g.width - 7 * mass) * CGFloat(i) / CGFloat(werte.count - 1) }
      if let b = band { c.fill(Path(roundedRect: CGRect(x: 0, y: y(b.hoch), width: g.width, height: max(3 * mass, y(b.tief) - y(b.hoch))), cornerRadius: 6 * mass), with: .color(Ton.mulde)) }
      var l = Path(), an = false, x0 = CGFloat(0), x1 = CGFloat(0); for (i, v) in werte.enumerated() { if let v { let q = CGPoint(x: x(i), y: y(v)); if an { l.addLine(to: q) } else { l.move(to: q); an = true; x0 = q.x }; x1 = q.x } }
      var fl = l; fl.addLine(to: CGPoint(x: x1, y: g.height)); fl.addLine(to: CGPoint(x: x0, y: g.height)); fl.closeSubpath()
      c.fill(fl, with: .linearGradient(Gradient(colors: [t.akzent.opacity(0.22), t.akzent.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      c.stroke(l, with: .color(t.akzent), style: StrokeStyle(lineWidth: 1.9 * mass, lineCap: .round, lineJoin: .round))
      if let i = werte.lastIndex(where: { $0 != nil }), let v = werte[i] { let q = CGPoint(x: x(i), y: y(v)); c.fill(Path(ellipseIn: CGRect(x: q.x - 6 * mass, y: q.y - 6 * mass, width: 12 * mass, height: 12 * mass)), with: .color(Ton.karte)); c.fill(Path(ellipseIn: CGRect(x: q.x - 4 * mass, y: q.y - 4 * mass, width: 8 * mass, height: 8 * mass)), with: .color(farbe)) }
    }.frame(height: hoehe).accessibilityHidden(true)
  }
}
/* Bereitschaft als Ring, die Zahl darin */
struct Bereitring: View {
  let r: Bereitschaft; var gross: CGFloat = 64; var wort = true
  var body: some View {
    ZStack {
      Circle().stroke(Ton.zwei(0xDFE2DE, 0x282B2A), lineWidth: gross * 0.105)
      Circle().trim(from: 0, to: min(max(r.wert / 100, 0.01), 1)).stroke(AngularGradient(colors: [bereitFarbe(r.wert).opacity(0.45), bereitFarbe(r.wert)], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * r.wert / 100)), style: StrokeStyle(lineWidth: gross * 0.105, lineCap: .round)).rotationEffect(.degrees(-90))
      VStack(spacing: -1) { Text(fmt(r.wert)).font(.s(gross * (wort ? 0.34 : 0.38), .medium)).tracking(-0.6); if wort { Text(r.wort).font(.s(max(10.5, gross * 0.15))).foregroundStyle(Ton.fg2) } }
    }.padding(gross * 0.05).frame(width: gross, height: gross).accessibilityElement(children: .ignore).accessibilityLabel("Bereitschaft \(fmt(r.wert)), \(r.wort)")
  }
}

/* Erfundene Tageswerte und Aktivitäten zum Ansehen im Simulator (nur mit -sim -beispiel) */
#if DEBUG
func beispielGarmin(_ fahrten: [FahrtKurz], heute: Int) -> GarminBuch {
  func z(_ i: Int, _ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }
  var b = GarminBuch(); b.ab = heute - 365; b.bis = heute; b.alleFahrten = true
  let last = Dictionary(grouping: fahrten, by: { tagVon($0) }).mapValues { $0.reduce(0) { $0 + $1.tss } }
  for i in 0..<300 {
    let t = heute - i, gestern = last[t - 1] ?? 0; var g = GarminTag()
    if z(i, 9) > 0.04 {
      let muede = gestern / 25
      g.hrv = (64 - Double(i) * 0.03 - muede + (z(i, 1) - 0.5) * 12).rounded(); g.hrvTief = 55; g.hrvHoch = 72
      g.ruhepuls = (49 + Double(i) * 0.016 + muede * 0.5 + (z(i, 2) - 0.5) * 3).rounded()
      let s = 25200 + (z(i, 3) - 0.45) * 7200; g.schlaf = s.rounded(); g.tief = (s * (0.16 + 0.07 * z(i, 4))).rounded(); g.rem = (s * (0.19 + 0.06 * z(i, 5))).rounded()
      g.leicht = s.rounded() - g.tief! - g.rem!; g.wach = (600 + 1800 * z(i, 6)).rounded(); g.schlafNote = (58 + 34 * (s - 21000) / 9000 + 6 * z(i, 7)).rounded()
      g.schlafNote = min(96, max(35, g.schlafNote!)); g.schlafVon = (1360 + 80 * z(i, 8)).truncatingRemainder(dividingBy: 1440).rounded(); g.schlafBis = (g.schlafVon! + (s + g.wach!) / 60).truncatingRemainder(dividingBy: 1440).rounded()
      g.bbHoch = min(100, (g.schlafNote! + 8).rounded()); g.bbTief = (14 + 18 * z(i, 10)).rounded(); g.stress = (24 + 16 * z(i, 11)).rounded(); g.atem = 13
      g.schritte = (4200 + 7600 * z(i, 12)).rounded()
    }
    if i % 9 == 0 { g.vo2 = ((52.4 - Double(i) * 0.014 + z(i, 13) * 0.5) * 10).rounded() / 10 }
    if i % 4 == 0 { g.gewicht = ((74.1 + Double(i) * 0.011 + z(i, 14) * 0.7) * 10).rounded() / 10 }
    b.tage[t] = g
  }
  for (i, f) in fahrten.enumerated() where i % 5 != 4 {
    let hz = [0.12, 0.38, 0.30, 0.15, 0.05].map { ($0 * f.zeit).rounded() }
    b.fahrten.append(GarminFahrt(id: "ga\(i)", start: f.start, name: f.name, sport: f.rolle ? "indoor_cycling" : "road_biking", rad: true, rolle: f.rolle, zeit: f.zeit, km: f.km, hm: f.hm, hr: f.hr, hrMax: 178, watt: f.avgW, wattMax: 640 + (z(i, 4) * 180).rounded(), np: f.np, kadenz: 86, kcal: (f.zeit / 6).rounded(),
      last: (f.tss * 1.7).rounded(), te: 2.4 + z(i, 1) * 1.8, teAnaerob: z(i, 2) * 2.4, wirkung: ["TEMPO", "AEROBIC_BASE", "LACTATE_THRESHOLD", "VO2MAX"][i % 4], bb: -(8 + z(i, 3) * 14).rounded(), vo2: 52, links: 49.4, b20: f.b20, bestes: f.bestes, zonen: f.zonen, pulsZonen: hz))
  }
  /* Ausfahrten, die es nur bei Garmin gibt: eine von neulich, sonst ältere */
  for i in 0..<22 {
    let zeit = 4200 + 5400 * z(i, 21), w = 150 + 25 * z(i, 22), start = isoText(Date(timeIntervalSince1970: Double(heute - (i == 0 ? 4 : 150 + i * 6)) * 86400 + 36000)), best = [2.9, 2.4, 1.95, 1.6, 1.36, 1.24, 1.15, 1.02].map { Double?(($0 * w).rounded()) }
    b.fahrten.append(GarminFahrt(id: "gaalt\(i)", start: start, name: ["Feierabendrunde", "Sonntagsrunde", "Schotter", "Hügelrunde"][i % 4], sport: i % 4 == 2 ? "gravel_cycling" : "road_biking", rad: true, rolle: false, zeit: zeit.rounded(), km: zeit / 3600 * 27, hm: (zeit / 9).rounded(), hr: 138, hrMax: 176, watt: w.rounded(), np: (w * 1.1).rounded(), kadenz: 84, kcal: (zeit / 5.5).rounded(),
      last: 150, te: 3.4, teAnaerob: 1.1, wirkung: "AEROBIC_BASE", bb: -18, vo2: 50, links: 49.7, b20: (w * 1.15).rounded(), bestes: best, zonen: [0.25, 0.4, 0.2, 0.1, 0.04, 0.01].map { ($0 * zeit).rounded() }, pulsZonen: [0.1, 0.4, 0.32, 0.15, 0.03].map { ($0 * zeit).rounded() }))
  }
  b.fahrten.sort { $0.start > $1.start }
  return b
}
#endif
