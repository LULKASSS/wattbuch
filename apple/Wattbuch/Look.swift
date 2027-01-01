/* Der gemeinsame Look von iPhone und Apple TV: Farben, Schrift, Stimmung und die kleinen Bilder. Was hier steht, sieht auf
   beiden gleich aus; die Vorgaben sind die Maße des iPhones, am Fernseher wird alles mit `mass` größer gezeichnet.
   Die Regeln dazu stehen im Kopf von Handy.swift. */
import SwiftUI
import WattbuchKern

/* Farben des iPhones, je einmal für hell und dunkel. Grün heißt überall besser, Bernstein aufpassen, Rot zu viel. */
enum Ton {
  static func zwei(_ hell: UInt32, _ dunkel: UInt32) -> Color {
    func u(_ h: UInt32) -> UIColor { UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    let a = u(hell), b = u(dunkel); return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? b : a })
  }
  static let grund = zwei(0xF1F2F0, 0x0A0B0B), karte = zwei(0xFFFFFF, 0x171918), mulde = zwei(0xEAECE9, 0x282B2A)
  static let fg = zwei(0x101413, 0xF0F3F1), fg2 = zwei(0x565E5B, 0xA6ADAA), fg3 = zwei(0x6E7673, 0x878F8C), linie = zwei(0xE6E8E5, 0x2A2D2C)
  static let gut = zwei(0x137A4B, 0x63D39E), achtung = zwei(0xA85B08, 0xF2B163), rot = zwei(0xC4342F, 0xF47C74)
  static let heute = zwei(0xE8902A, 0xF2B163)                          // Bernstein als Fläche: hier ist heute
  /* geordnet von leicht nach hart; auf Farbfehlsichtigkeit geprüft, stehen immer mit Namen */
  /* Karte: von selten nach oft, immer heller; auf Farbfehlsichtigkeit geprüft. In hell und dunkel gleich, darunter liegt ein dunkler Saum */
  static let oft: [Color] = [0x4169FF, 0xC13DC4, 0xFF5B5B, 0xFFA22E, 0xFFEB70].map { zwei($0, $0) }
  static let zonen: [Color] = [zwei(0xA3ACA9, 0x7D8683), zwei(0x3D8FCF, 0x4797DA), zwei(0x2C9C6A, 0x2FA06D), zwei(0xE3A72A, 0xD09A28), zwei(0xD9541C, 0xD65A28), zwei(0x8F1D45, 0xB0356A)]
}
/* Farben auf dem Helden, in hell und dunkel gleich; Schrift soll mindestens 4,5 : 1 haben */
enum Auf {
  static let fg = Color.white, fg2 = Color.white.opacity(0.8), leise = Color.white.opacity(0.52), blass = Color.white.opacity(0.30), chip = Color.white.opacity(0.15)
  static let gut = Color(red: 0.61, green: 0.96, blue: 0.76), achtung = Color(red: 1, green: 0.77, blue: 0.45), tinte = Color(red: 0.06, green: 0.08, blue: 0.075)
}
extension Font {
  static func s(_ pt: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: pt, weight: w) }
  static func breit(_ pt: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: pt, weight: w).width(.expanded) }   // dieselbe Schrift, breit gestellt: Seitentitel und die Zahl des Helden
}
/* Rand der Seite, Abstand zwischen Kacheln, Luft in einer Kachel, ihre Rundung */
let RAND: CGFloat = 14, SPALT: CGFloat = 8, INNEN: CGFloat = 16, RUND: CGFloat = 22

/* Eine Zahl: Das Ganze zählt, Nachkommastellen und Einheit treten zurück */
struct Ziffer: View {
  let zahl: String; var einheit = ""; var pt: CGFloat = 28; var farbe = Ton.fg; var leise = Ton.fg3; var breit = false
  var body: some View {
    let k = zahl.firstIndex(of: ","), ganz = k.map { String(zahl[..<$0]) } ?? zahl, rest = k.map { String(zahl[$0...]) } ?? ""
    HStack(alignment: .firstTextBaseline, spacing: max(3.5, pt * 0.10)) {
      Text("\(Text(ganz).foregroundStyle(farbe))\(Text(rest).foregroundStyle(leise))").font(breit ? .breit(pt, .semibold) : .s(pt, .medium)).tracking(-pt * (breit ? 0.045 : 0.035)).contentTransition(.numericText())
      if !einheit.isEmpty { Text(einheit).font(.s(max(13, pt * 0.42))).foregroundStyle(leise) }
    }.lineLimit(1).minimumScaleFactor(0.5)
  }
}
/* Um wie viel es sich verändert hat; gut nil = ohne Wertung */
struct Um: Equatable { var text: String, hoch: Bool, gut: Bool? }
struct Pfeil: View {
  let um: Um; var nach = ""
  var body: some View {
    HStack(spacing: 3) { Image(systemName: um.hoch ? "arrow.up.right" : "arrow.down.right").font(.s(11, .semibold)); Text(um.text).font(.s(13.5, .medium)) ; if !nach.isEmpty { Text(nach).font(.s(13.5)).foregroundStyle(Ton.fg2) } }
      .foregroundStyle(um.gut == true ? Ton.gut : um.gut == false ? Ton.achtung : Ton.fg2).lineLimit(1).minimumScaleFactor(0.8)
  }
}
/* Fortschritt als Bahn mit Füllung */
struct Bahnbalken: View {
  let anteil: Double; var farbe = Ton.fg; var hoehe: CGFloat = 8
  var body: some View {
    GeometryReader { g in Capsule().fill(Ton.mulde).overlay(alignment: .leading) { Capsule().fill(farbe).frame(width: max(hoehe, g.size.width * CGFloat(min(max(anteil, 0), 1)))) } }.frame(height: hoehe)
  }
}

struct Heldchip: View {
  let um: Um
  var body: some View { HStack(spacing: 3) { Image(systemName: um.hoch ? "arrow.up.right" : "arrow.down.right").font(.s(10.5, .bold)); Text(um.text).font(.s(13, .semibold)) }.foregroundStyle(um.gut == true ? Auf.gut : um.gut == false ? Auf.achtung : Auf.fg).padding(.horizontal, 9).frame(height: 24).background(Auf.chip, in: Capsule()).fixedSize() }
}

/* ---------- Striche: je Wert einer ---------- */
struct Strich: Equatable {
  struct Teil: Equatable { var wert: Double, farbe: Color }
  var teile: [Teil]                                                        // von unten nach oben
  init(_ t: [Teil]) { teile = t }
  init(_ w: Double, _ f: Color) { teile = w > 0 ? [Teil(wert: w, farbe: f)] : [] }
  /* heute gegen damals: der Gewinn sitzt grün obenauf, was fehlt, bleibt als Schatten stehen */
  init(neu: Double?, alt: Double?) {
    let n = neu ?? 0, a = alt ?? n; teile = n >= a ? [Teil(wert: a, farbe: Auf.fg.opacity(0.62)), Teil(wert: n - a, farbe: Auf.gut)] : [Teil(wert: n, farbe: Auf.fg.opacity(0.62)), Teil(wert: a - n, farbe: Auf.fg.opacity(0.2))]
  }
  var summe: Double { teile.reduce(0) { $0 + $1.wert } }
}
struct Blase: Equatable { var zahl: String, einheit = "", unter = ""; var um: Um? = nil }
struct StrichBild: View, Animatable {
  let s: [Strich], hoch: Double, an: Int?, dimmt: Bool, held: Bool, breit: CGFloat, oben: CGFloat, marken: [Double]; nonisolated var p: Double; var mass: CGFloat = 1
  nonisolated var animatableData: Double { get { p } set { p = newValue } }
  var body: some View {
    Canvas { c, g in
      guard !s.isEmpty else { return }
      let n = s.count, feld = g.width / CGFloat(n), b = max(1.4 * mass, min(breit, feld * (n > 40 ? 0.52 : 0.62))), H = g.height - oben, rund = min(b / 2, 4 * mass)
      for m in marken { var q = Path(); let y = g.height - H * CGFloat(m / hoch); q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: g.width, y: y)); c.stroke(q, with: .color(held ? Auf.fg.opacity(0.35) : Ton.fg3.opacity(0.6)), style: StrokeStyle(lineWidth: mass, dash: [3 * mass, 4 * mass])) }
      for (i, x) in s.enumerated() {
        let auf = CGFloat(min(1, max(0, p * 1.5 - Double(i) / Double(n) * 0.5))), mx = feld * (CGFloat(i) + 0.5), h = H * CGFloat(min(x.summe / hoch, 1)) * auf, blass = dimmt && i != an ? 0.45 : 1.0
        guard x.summe > 0 else { c.fill(Path(roundedRect: CGRect(x: mx - b / 2, y: g.height - 2 * mass, width: b, height: 2 * mass), cornerRadius: mass), with: .color(held ? Auf.fg.opacity(0.22) : Ton.mulde)); continue }
        let r = CGRect(x: mx - b / 2, y: g.height - max(h, 2), width: b, height: max(h, 2)); var k = c; k.clip(to: Path(roundedRect: r, cornerRadius: rund)); var y = g.height
        for (j, t) in x.teile.enumerated() where t.wert > 0 {
          let d = r.height * CGFloat(t.wert / x.summe), q = Path(CGRect(x: r.minX, y: y - d, width: b, height: d + 0.5))
          /* auf dem Helden läuft der unterste Teil zum Fuß hin aus, je höher, desto heller */
          k.fill(q, with: held && j == 0 && x.teile.count < 3 ? .linearGradient(Gradient(colors: [t.farbe.opacity(blass), t.farbe.opacity(blass * 0.5)]), startPoint: CGPoint(x: 0, y: oben + H * 0.25), endPoint: CGPoint(x: 0, y: g.height)) : .color(t.farbe.opacity(blass))); y -= d
        }
      }
      if let i = an { let y = g.height - H * CGFloat(min(s[i].summe / hoch, 1)) * CGFloat(p), x = feld * (CGFloat(i) + 0.5); c.fill(Path(ellipseIn: CGRect(x: x - 4 * mass, y: y - 4 * mass, width: 8 * mass, height: 8 * mass)), with: .color(held ? Auf.fg : Ton.fg)) }
    }
  }
}

/* ---------- Der Umriss einer Strecke: daran erkennt man sie, wie an einem Logo ---------- */
struct Umriss: View, Equatable {
  let line: [[Double]]; var farbe = Ton.fg; var dick: CGFloat = 1.8; var start = false
  var body: some View {
    Canvas { c, g in
      let p = line.filter { $0.count >= 2 }; guard p.count > 2, let a = p.map({ $0[0] }).min(), let b = p.map({ $0[0] }).max(), let e = p.map({ $0[1] }).min(), let f = p.map({ $0[1] }).max() else { return }
      let k = cos((a + b) / 2 * .pi / 180), w = max((f - e) * k, 1e-9), h = max(b - a, 1e-9), rand = start ? 5 : dick, m = min((g.width - 2 * rand) / w, (g.height - 2 * rand) / h), ox = (g.width - w * m) / 2, oy = (g.height - h * m) / 2
      let q = p.map { CGPoint(x: ox + ($0[1] - e) * k * m, y: oy + (b - $0[0]) * m) }; var l = Path(); l.addLines(q)
      c.stroke(l, with: .color(farbe), style: StrokeStyle(lineWidth: dick, lineCap: .round, lineJoin: .round))
      if start { c.fill(Path(ellipseIn: CGRect(x: q[0].x - 4.5, y: q[0].y - 4.5, width: 9, height: 9)), with: .color(Ton.heute)) }
    }
  }
}
/* Das Zeichen einer Fahrt in Listen: der Umriss ihrer Strecke oder ihres Wegs draußen, sonst ihre eigene Leistung, in der Farbe ihrer Härte */
struct Fahrtmarke: View {
  @Environment(Modell.self) private var m
  let f: FahrtKurz; var gross: CGFloat = 44
  var body: some View {
    let eigen = f.rolle ? nil : m.eigenerWeg(f.id), linie = eigen ?? f.routeId.flatMap { id in m.runden.first { $0.id == id } }?.line ?? m.eigenerWeg(f.id) ?? [], t = Haerte(f).stimmung
    ZStack {
      if linie.count > 2 { Umriss(line: linie, farbe: .white).equatable().padding(gross * 0.2) }
      else if f.spur.count > 8 {
        Canvas { c, g in
          let w = stride(from: 0, to: 32, by: 4).map { i in f.spur[i..<min(i + 4, f.spur.count)].reduce(0, +) }, hi = max(w.max() ?? 1, 1), feld = g.width / CGFloat(w.count)
          for (i, v) in w.enumerated() { let h = max(2, g.height * CGFloat(pow(v / hi, 1.6))); c.fill(Path(roundedRect: CGRect(x: feld * CGFloat(i) + feld * 0.2, y: g.height - h, width: feld * 0.6, height: h), cornerRadius: 1), with: .color(.white)) }
        }.padding(gross * 0.27)
      } else { Image(systemName: f.rolle ? "figure.indoor.cycle" : "bicycle").font(.s(gross * 0.36)).foregroundStyle(.white) }
    }.frame(width: gross, height: gross).background { Ausschnitt(t: t, rund: gross * 0.29) }
  }
}

/* ---------- Kleine Helfer für Text ---------- */
func heuteTag() -> Int { tagNr(Date()) }
func wann(_ iso: String) -> String {
  guard let d = datum(iso) else { return "" }
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE")
  if Calendar.current.isDateInToday(d) { return "Heute" }; if Calendar.current.isDateInYesterday(d) { return "Gestern" }
  f.dateFormat = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "EE d. MMMM" : "d. MMMM yyyy"
  return f.string(from: d)
}
/* Tag (Nummer) als Text: „14. März“ oder mit Muster */
func tagText(_ tag: Int, _ muster: String = "d. MMMM") -> String {
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = muster
  return f.string(from: Date(timeIntervalSince1970: Double(tag) * 86400))
}
/* 2:45 h */
func stunden(_ sek: Double) -> String { let m = Int((sek / 60).rounded()); return "\(m / 60):\(String(format: "%02d", m % 60))" }

/* ---------- Stimmung ---------- */
/* Stimmung (24.12.2026, Lukas: nach dem Entschlacken „iwi jetzt zu schlicht, ein bisschen noch“). Der Held bekommt Licht von
   rechts oben und Höhenlinien wie auf einer Karte. Vier Farben von leicht nach hart: Nacht, Tanne, Ocker, Glut. An einer Fahrt
   heißt die Farbe, wie hart sie war, und das Wort steht dabei; an einer Strecke, wie bergig sie ist. Sonst gehört sie zum
   Thema: Körper Nacht, Heute und Saison Tanne, Analyse Glut. */
struct Stimmung: Equatable, Sendable {
  let oben: Color, mitte: Color, unten: Color, licht: Color, akzent: Color
  private static func f(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
  /* gerechnet: weiße Schrift hat überall mindestens 4,5 : 1 */
  static let nacht = Stimmung(oben: f(0.02, 0.05, 0.10), mitte: f(0.035, 0.15, 0.25), unten: f(0.05, 0.30, 0.43), licht: f(0.42, 0.78, 1), akzent: Ton.zwei(0x1F6F94, 0x74BCDF))
  static let tanne = Stimmung(oben: f(0.027, 0.102, 0.094), mitte: f(0.043, 0.239, 0.212), unten: f(0.06, 0.385, 0.332), licht: f(0.55, 0.95, 0.62), akzent: Ton.zwei(0x23705C, 0x6CC3A6))
  static let ocker = Stimmung(oben: f(0.12, 0.065, 0.02), mitte: f(0.34, 0.185, 0.02), unten: f(0.55, 0.30, 0.02), licht: f(1, 0.80, 0.34), akzent: Ton.zwei(0x86610C, 0xDDB252))
  static let glut = Stimmung(oben: f(0.12, 0.04, 0.03), mitte: f(0.34, 0.11, 0.05), unten: f(0.60, 0.22, 0.07), licht: f(1, 0.62, 0.32), akzent: Ton.zwei(0xB04C17, 0xF0925A))
  /* Strecken nach Höhenmetern je Kilometer: flach, hügelig, bergig */
  static func strecke(hm: Double, meter: Double) -> Stimmung { let s = hm / max(meter / 1000, 0.1); return s < 8 ? .tanne : s < 16 ? .ocker : .glut }
}
extension EnvironmentValues { @Entry var stimmung: Stimmung = .tanne }

/* Wie hart eine Fahrt war oder wird: Wort und Farbe gehören zusammen */
enum Haerte: Int, CaseIterable {
  case locker, grundlage, zuegig, hart
  init(_ f: FahrtKurz) { self = Haerte(rawValue: f.stufe) ?? .grundlage }
  init(_ a: Tagesart) { self = a == .test ? .hart : Haerte(rawValue: haerteStufe(a.anteil)) ?? .grundlage }
  var name: String { HAERTEN[rawValue] }
  var farbe: Color { Ton.zonen[rawValue + 1] }                              // dieselben Farben wie die Zonen: blau, grün, gelb, orange
  var stimmung: Stimmung { [.nacht, .tanne, .ocker, .glut][rawValue] }
}

/* Der Grund des Helden */
struct Heldgrund: View {
  @Environment(\.stimmung) private var t
  @Environment(\.accessibilityReduceMotion) private var ruhig
  var saat = 1, linien = true, mass: CGFloat = 1, rund = RUND      // mass: am Fernseher größer gezeichnet
  @State private var auf = false
  var body: some View {
    LinearGradient(stops: [.init(color: t.oben, location: 0), .init(color: t.mitte, location: 0.52), .init(color: t.unten, location: 1)], startPoint: .top, endPoint: .bottom)
      .overlay {
        /* das Licht geht einmal auf und bleibt dann stehen */
        RadialGradient(colors: [t.licht.opacity(0.42), t.licht.opacity(0.13), .clear], center: .topTrailing, startRadius: 0, endRadius: 290 * mass).scaleEffect(auf ? 1 : 0.5, anchor: .topTrailing).opacity(auf ? 1 : 0)
      }
      .overlay {
        if linien {
          Hoehenlinien(saat: saat, mass: mass).equatable().padding(-26)
            .visualEffect { v, g in v.offset(y: min(26, max(-26, -g.frame(in: .scrollView).minY * 0.055 + 8))) }   // beim Scrollen eine Spur langsamer als die Karte
            .mask(LinearGradient(stops: [.init(color: .black.opacity(0.15), location: 0), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.9), location: 0.35), .init(color: .clear, location: 0.8)], startPoint: .top, endPoint: .bottom))
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: rund, style: .continuous))
      .onAppear { if ruhig { auf = true } else { withAnimation(.easeOut(duration: 1.3)) { auf = true } } }
  }
}

/* Höhenlinien eines erfundenen Geländes; jede vierte ist kräftiger, wie auf der Karte. saat würfelt das Gelände. */
struct Hoehenlinien: View, Equatable {
  let saat: Int; var farbe = Color.white; var kraft = 0.15; var mass: CGFloat = 1
  var body: some View {
    Canvas { c, g in
      let nx = max(8, Int(g.width / (7 * mass))), ny = max(8, Int(g.height / (7 * mass))), dx = g.width / CGFloat(nx), dy = g.height / CGFloat(ny), q = Double(saat)
      let h = { (x: Double, y: Double) -> Double in
        sin(x * 1.1 + q * 1.7) * cos(y * 0.9 - q * 0.8) + 0.55 * sin(x * 1.9 - y * 1.4 + q * 2.3) + 0.32 * cos(x * 0.7 + y * 2.7 + q) + 0.16 * sin(x * 4.1 + y * 3.3 - q)
      }
      let w = (0...ny).map { j in (0...nx).map { i in h(Double(CGFloat(i) * dx / mass) / 95, Double(CGFloat(j) * dy / mass) / 95) } }
      var fein = Path(), stark = Path()
      for k in -8...8 {
        let l = Double(k) * 0.24; var p = Path()
        for j in 0..<ny {
          for i in 0..<nx {
            let a = w[j][i], b = w[j][i + 1], d = w[j + 1][i + 1], e = w[j + 1][i], x0 = CGFloat(i) * dx, y0 = CGFloat(j) * dy
            var s: [CGPoint] = []
            if (a < l) != (b < l) { s.append(CGPoint(x: x0 + dx * CGFloat((l - a) / (b - a)), y: y0)) }
            if (b < l) != (d < l) { s.append(CGPoint(x: x0 + dx, y: y0 + dy * CGFloat((l - b) / (d - b)))) }
            if (e < l) != (d < l) { s.append(CGPoint(x: x0 + dx * CGFloat((l - e) / (d - e)), y: y0 + dy)) }
            if (a < l) != (e < l) { s.append(CGPoint(x: x0, y: y0 + dy * CGFloat((l - a) / (e - a)))) }
            for m in stride(from: 0, to: s.count - 1, by: 2) { p.move(to: s[m]); p.addLine(to: s[m + 1]) }
          }
        }
        if k % 4 == 0 { stark.addPath(p) } else { fein.addPath(p) }
      }
      c.stroke(fein, with: .color(farbe.opacity(kraft)), style: StrokeStyle(lineWidth: 0.8 * mass, lineCap: .round))
      c.stroke(stark, with: .color(farbe.opacity(kraft * 1.9)), style: StrokeStyle(lineWidth: 1.1 * mass, lineCap: .round))
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}
/* Ein kleiner Kartenausschnitt in der Farbe der Stimmung: Zeichen von Fahrten, Bilder von Strecken */
struct Ausschnitt: View {
  let t: Stimmung; var rund: CGFloat = 13
  var body: some View {
    RoundedRectangle(cornerRadius: rund, style: .continuous).fill(LinearGradient(colors: [t.mitte, t.unten], startPoint: .top, endPoint: .bottom))
      .overlay { RadialGradient(colors: [t.licht.opacity(0.38), .clear], center: .topTrailing, startRadius: 0, endRadius: rund * 4.2).clipShape(RoundedRectangle(cornerRadius: rund, style: .continuous)) }
  }
}

/* Weicher Schatten oder Schein um eine Form, einmal gemalt. `.shadow` rechnet das Apple TV in jedem Bild neu, solange sich
   dahinter die Welt bewegt: Die Lobby lief damit mit 15 bis 20 statt 60 Bildern, und die Welt schaltete auf die kleinste Stufe */
struct Weichschatten: View, Equatable {
  var farbe = Color.black; let kraft: Double, weit: CGFloat; var y: CGFloat = 0, rund = CGFloat.infinity   // rund = unendlich: Kapsel
  var body: some View {
    let rand = weit * 2.5 + abs(y)
    Canvas { c, g in
      let r = CGRect(origin: .zero, size: g).insetBy(dx: rand, dy: rand); guard r.width > 0, r.height > 0 else { return }
      c.addFilter(.shadow(color: farbe.opacity(kraft), radius: weit, y: y, options: .shadowOnly)); c.fill(Path(roundedRect: r, cornerRadius: min(rund, r.width / 2, r.height / 2), style: .continuous), with: .color(.black))
    }.padding(-rand).allowsHitTesting(false).accessibilityHidden(true)
  }
}
