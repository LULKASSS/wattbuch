/* Die Landschaft des iPhones (Wunsch von Lukas, 23.12.2026: neues Aussehen mit richtig gutem Gefühl). Sie ist das Bild des
   App-Symbols, nur ist der Kamm echt: Er besteht aus den Daten der Seite (Fitness, Wochen, Nächte, das Profil einer
   Fahrt), und die leuchtende Linie darauf ist deren Kurve. Der Himmel hat die Tageszeit, die es gerade ist oder war.
   Farben als RGB zum Mischen; alles Kantige entsteht aus Dreiecken, nichts davon ist ein Bild. */
#if os(iOS)
import SwiftUI
import WattbuchKern

typealias RGB = SIMD3<Double>
extension Color { init(_ c: RGB) { self.init(red: c.x, green: c.y, blue: c.z) } }
func misch(_ a: RGB, _ b: RGB, _ t: Double) -> RGB { a + (b - a) * min(max(t, 0), 1) }
/* Zufall, der bei gleicher Stelle gleich bleibt */
func wurf(_ i: Int, _ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }

/* ---------- Licht der Tageszeit ---------- */
struct Licht: Equatable {
  var oben, mitte, rand: RGB        // Himmel von oben bis zum Horizont
  var dunst: RGB                    // ferne Kämme
  var hell, dunkel: RGB             // Flanken vorn, zur Sonne hin und von ihr weg
  var sterne: Double
  static let nacht = Licht(oben: RGB(0.030, 0.020, 0.070), mitte: RGB(0.105, 0.050, 0.150), rand: RGB(0.300, 0.130, 0.280), dunst: RGB(0.200, 0.095, 0.220), hell: RGB(0.380, 0.190, 0.350), dunkel: RGB(0.115, 0.045, 0.125), sterne: 1)
  static let morgen = Licht(oben: RGB(0.130, 0.080, 0.205), mitte: RGB(0.450, 0.195, 0.340), rand: RGB(0.960, 0.610, 0.480), dunst: RGB(0.560, 0.290, 0.420), hell: RGB(0.800, 0.430, 0.450), dunkel: RGB(0.270, 0.100, 0.205), sterne: 0.35)
  static let tag = Licht(oben: RGB(0.230, 0.100, 0.215), mitte: RGB(0.590, 0.260, 0.290), rand: RGB(0.965, 0.690, 0.420), dunst: RGB(0.610, 0.320, 0.380), hell: RGB(0.860, 0.480, 0.420), dunkel: RGB(0.300, 0.110, 0.190), sterne: 0)
  static let abend = Licht(oben: RGB(0.110, 0.045, 0.125), mitte: RGB(0.500, 0.150, 0.190), rand: RGB(0.900, 0.440, 0.170), dunst: RGB(0.560, 0.260, 0.370), hell: RGB(0.800, 0.400, 0.390), dunkel: RGB(0.250, 0.085, 0.165), sterne: 0.75)
  func zu(_ b: Licht, _ t: Double) -> Licht {
    Licht(oben: misch(oben, b.oben, t), mitte: misch(mitte, b.mitte, t), rand: misch(rand, b.rand, t), dunst: misch(dunst, b.dunst, t), hell: misch(hell, b.hell, t), dunkel: misch(dunkel, b.dunkel, t), sterne: sterne + (b.sterne - sterne) * min(max(t, 0), 1))
  }
  /* Auf- und Untergang grob für Deutschland: im Winter ist um fünf schon Nacht */
  static func um(_ d: Date) -> Licht {
    let k = Calendar.current, t = Double(k.component(.hour, from: d)) + Double(k.component(.minute, from: d)) / 60, tagImJahr = Double(k.ordinality(of: .day, in: .year, for: d) ?? 1)
    let halb = 6.1 + 2.1 * sin(2 * .pi * (tagImJahr - 80) / 365), mittag = 12.35 + TimeZone.current.daylightSavingTimeOffset(for: d) / 3600, auf = mittag - halb, unter = mittag + halb
    let stufen: [(Double, Licht)] = [(auf - 1.2, nacht), (auf + 0.3, morgen), (min(auf + 2.5, mittag), tag), (max(unter - 2.5, mittag), tag), (unter, abend), (unter + 0.7, abend), (unter + 2, nacht)]
    guard let i = stufen.firstIndex(where: { t < $0.0 }), i > 0 else { return nacht }
    let a = stufen[i - 1], b = stufen[i]; return a.1.zu(b.1, (t - a.0) / max(b.0 - a.0, 0.01))
  }
  static func um(_ iso: String) -> Licht { datum(iso).map(um) ?? abend }
}

/* ---------- Kurve durch Stützstellen, die nie über sie hinausschießt ---------- */
struct Zug: Equatable {
  let p: [CGPoint]; private let m: [CGFloat]
  init(_ p: [CGPoint]) {
    self.p = p; let n = p.count; var m = [CGFloat](repeating: 0, count: n)
    if n > 1 {
      let d = (0..<(n - 1)).map { (p[$0 + 1].y - p[$0].y) / max(p[$0 + 1].x - p[$0].x, 0.0001) }
      m[0] = d[0]; m[n - 1] = d[n - 2]
      for i in 1..<max(1, n - 1) { m[i] = d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) }
    }
    self.m = m
  }
  func y(_ x: CGFloat) -> CGFloat {
    guard let a = p.first, let b = p.last else { return 0 }; if x <= a.x { return a.y }; if x >= b.x { return b.y }
    var i = 0; while i < p.count - 2 && p[i + 1].x < x { i += 1 }
    let h = p[i + 1].x - p[i].x, t = (x - p[i].x) / max(h, 0.0001), t2 = t * t, t3 = t2 * t
    return (2 * t3 - 3 * t2 + 1) * p[i].y + (t3 - 2 * t2 + t) * h * m[i] + (3 * t2 - 2 * t3) * p[i + 1].y + (t3 - t2) * h * m[i + 1]
  }
  /* Werte gleichmäßig über die Breite; lo…hi wird unten…oben (Anteile der Höhe) */
  static func aus(_ w: [Double], lo: Double, hi: Double, von: CGFloat = 0, bis: CGFloat = 1, unten: CGFloat = 0.32, oben: CGFloat = 0.94) -> Zug {
    Zug(w.enumerated().map { i, v in CGPoint(x: von + (bis - von) * CGFloat(i) / CGFloat(max(1, w.count - 1)), y: unten + (oben - unten) * CGFloat(min(max((v - lo) / max(hi - lo, 0.0001), 0), 1))) })
  }
}

extension Zug {
  /* Jeder Wert ein eigener Gipfel (Wochen, Nächte); dazwischen Sättel, damit es ein Gebirge ist und keine Säge */
  static func gipfel(_ w: [Double], lo: Double = 0, unten: CGFloat = 0.14, oben: CGFloat = 0.93) -> Zug {
    let hi = max((w.max() ?? 1) - lo, 0.0001), a = w.map { min(max(($0 - lo) / hi, 0), 1) }, n = CGFloat(max(1, w.count)); var q: [CGPoint] = []
    for i in a.indices {
      let sattel = 0.60 * min(a[i], i > 0 ? a[i - 1] : a[i])
      q.append(CGPoint(x: CGFloat(i) / n, y: unten + (oben - unten) * CGFloat(sattel))); q.append(CGPoint(x: (CGFloat(i) + 0.5) / n, y: unten + (oben - unten) * CGFloat(a[i])))
    }
    q.append(CGPoint(x: 1, y: unten + (oben - unten) * CGFloat(0.6 * (a.last ?? 0)))); return Zug(q)
  }
  static func gipfelStelle(_ i: Int, _ n: Int) -> CGFloat { (CGFloat(i) + 0.5) / CGFloat(max(1, n)) }
  /* Eine Kurve, die mindestens so viel Spielraum bekommt, dass kleine Schwankungen kein Gebirge werden */
  static func ruhig(_ w: [Double], mindestens: Double, von: CGFloat = 0, bis: CGFloat = 1, unten: CGFloat = 0.36, oben: CGFloat = 0.88) -> Zug {
    let a = w.min() ?? 0, b = w.max() ?? 1, sp = max(b - a, mindestens, 0.001), m = (a + b) / 2; return aus(w.count > 1 ? w : [m, m], lo: m - sp / 2, hi: m + sp / 2, von: von, bis: bis, unten: unten, oben: oben)
  }
  /* Hügel ohne Daten, wo es nichts zu zeigen gibt */
  static func huegel(_ saat: Double) -> Zug { Zug((0...8).map { i in CGPoint(x: CGFloat(i) / 8, y: 0.45 + 0.4 * CGFloat(wurf(i, saat))) }) }
}
/* Höchstens n Werte, gleichmäßig verteilt, der letzte ist immer dabei */
func duenner(_ w: [Double], _ n: Int) -> [Double] { w.count <= n ? w : (0..<n).map { w[Int((Double($0) / Double(n - 1) * Double(w.count - 1)).rounded())] } }

/* ---------- Schichten ---------- */
struct Himmel: View, Equatable {
  let l: Licht; var sonne = CGPoint(x: 0.72, y: 0.9)
  var body: some View {
    Canvas { c, g in
      let r = CGRect(origin: .zero, size: g)
      c.fill(Path(r), with: .linearGradient(Gradient(stops: [.init(color: Color(l.oben), location: 0), .init(color: Color(misch(l.oben, l.mitte, 0.45)), location: 0.34), .init(color: Color(l.mitte), location: 0.62), .init(color: Color(misch(l.mitte, l.rand, 0.75)), location: 0.86), .init(color: Color(l.rand), location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      let m = CGPoint(x: g.width * sonne.x, y: g.height * sonne.y)
      c.fill(Path(r), with: .radialGradient(Gradient(colors: [Color(misch(l.rand, RGB(1, 0.93, 0.8), 0.45)).opacity(0.5), Color(l.rand).opacity(0)]), center: m, startRadius: 0, endRadius: g.width * 0.62))
      if l.sterne > 0.05 {
        for i in 0..<90 { let y = wurf(i, 3) * 0.72, d = 0.7 + 1.5 * pow(wurf(i, 5), 3); c.fill(Path(ellipseIn: CGRect(x: g.width * wurf(i, 1), y: g.height * y, width: d, height: d)), with: .color(Farbe.fg.opacity(l.sterne * (0.25 + 0.6 * wurf(i, 7)) * (1 - y / 0.8)))) }
      }
    }
  }
}
/* Ein Kamm aus Dreiecken: oben folgt er dem Zug, unten läuft er in den Grund aus */
struct Kamm: View, Equatable {
  let zug: Zug, hell: RGB, dunkel: RGB; var fuss: RGB = Ton.boden; var spalten = 18; var reihen = 5; var saat = 1.0
  var body: some View {
    Canvas { c, g in
      let n = spalten
      func ecke(_ i: Int, _ r: Int) -> CGPoint {
        let u = (Double(i) + (r > 0 && i > 0 && i < n ? (wurf(i * 7 + r, saat) - 0.5) * 0.9 : 0)) / Double(n), oben = 1 - Double(zug.y(CGFloat(u)))
        let t = pow(Double(r) / Double(reihen), 0.85) + (r > 0 && r < reihen ? (wurf(i + r * 31, saat + 4) - 0.5) * 0.17 : 0)
        return CGPoint(x: Double(g.width) * u, y: Double(g.height) * (oben + (1 - oben) * min(max(t, 0), 1)))
      }
      let e = (0...n).map { i in (0...reihen).map { ecke(i, $0) } }
      func dreieck(_ a: CGPoint, _ b: CGPoint, _ d: CGPoint, _ k: Int, _ r: Double) {
        /* wohin die Fläche schaut: Fällt sie nach rechts, liegt sie im Licht */
        let l = [a, b, d].sorted { $0.x < $1.x }, hang = Double((l[2].y - l[0].y) / max(l[2].x - l[0].x, 1))
        let licht = 0.42 + 0.34 * tanh(hang * 1.1) + (wurf(k, saat + 9) - 0.5) * 0.42, tief = r / Double(reihen)
        let f = Color(misch(misch(dunkel, hell, licht), fuss, pow(tief, 1.5) * 1.02))
        var p = Path(); p.move(to: a); p.addLine(to: b); p.addLine(to: d); p.closeSubpath(); c.fill(p, with: .color(f)); c.stroke(p, with: .color(f), lineWidth: 0.8)
      }
      for i in 0..<n { for r in 0..<reihen {
        let k = i * 97 + r * 13, a = e[i][r], b = e[i + 1][r], x = e[i][r + 1], y = e[i + 1][r + 1], tt = Double(r)
        if wurf(k, saat + 2) > 0.5 { dreieck(a, b, x, k, tt + 0.33); dreieck(b, x, y, k + 1, tt + 0.66) } else { dreieck(a, b, y, k, tt + 0.33); dreieck(a, x, y, k + 1, tt + 0.66) }
      } }
    }
  }
}
/* Die leuchtende Linie. bis = wie weit sie schon gezogen ist (0…1 der Breite). hitze je Stützstelle 0…1: dunkle Glut bis weiß. */
struct Leuchtlinie: View, Animatable {
  let zug: Zug; var hitze: [Double] = []; nonisolated var bis: Double; var dick: CGFloat = 3.2; var punkt = true; var ton: RGB? = nil   // ton: eine feste Farbe statt der Glut
  nonisolated var animatableData: Double { get { bis } set { bis = newValue } }
  static func glut(_ h: Double) -> RGB {
    let s: [RGB] = [RGB(0.62, 0.20, 0.30), RGB(0.90, 0.38, 0.30), RGB(0.953, 0.71, 0.42), RGB(1, 0.90, 0.70)], x = min(max(h, 0), 1) * 3, i = min(2, Int(x)); return misch(s[i], s[i + 1], x - Double(i))
  }
  var body: some View {
    Canvas { c, g in
      guard zug.p.count > 1, let a = zug.p.first?.x, let e = zug.p.last?.x else { return }
      let ende = min(e, a + (e - a) * CGFloat(bis)), n = max(2, Int((ende - a) * g.width / 2.5))
      func ort(_ x: CGFloat) -> CGPoint { CGPoint(x: x * g.width, y: (1 - zug.y(x)) * g.height) }
      var p = Path(); for k in 0...n { let q = ort(a + (ende - a) * CGFloat(k) / CGFloat(n)); if k == 0 { p.move(to: q) } else { p.addLine(to: q) } }
      let farben = ton.map { [Color($0), Color($0)] } ?? (hitze.count > 1 ? hitze.map { Color(Self.glut($0)) } : [Color(Self.glut(0.66)), Color(Self.glut(0.66))])
      let mal = GraphicsContext.Shading.linearGradient(Gradient(colors: farben), startPoint: CGPoint(x: a * g.width, y: 0), endPoint: CGPoint(x: e * g.width, y: 0))
      c.drawLayer { k in k.addFilter(.blur(radius: dick * 3.2)); k.opacity = 0.75; k.stroke(p, with: mal, style: StrokeStyle(lineWidth: dick * 3, lineCap: .round, lineJoin: .round)) }
      c.stroke(p, with: mal, style: StrokeStyle(lineWidth: dick, lineCap: .round, lineJoin: .round))
      c.stroke(p, with: .color(Farbe.fg.opacity(0.55)), style: StrokeStyle(lineWidth: dick * 0.32, lineCap: .round, lineJoin: .round))
      if punkt { stern(c, ort(ende), dick) }
    }
  }
}
/* Der helle Punkt des Symbols: hier bist du */
func stern(_ c: GraphicsContext, _ q: CGPoint, _ dick: CGFloat) {
  let r = dick * 2.1
  c.fill(Path(ellipseIn: CGRect(x: q.x - r * 3.4, y: q.y - r * 3.4, width: r * 6.8, height: r * 6.8)), with: .radialGradient(Gradient(colors: [Color(RGB(1, 0.86, 0.62)).opacity(0.75), .clear]), center: q, startRadius: 0, endRadius: r * 3.4))
  c.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)), with: .color(Color(RGB(1, 0.965, 0.91))))
}
/* Was vor einem liegt: gepunktet weiter, am Ende eine Fahne, wenn dort das Ziel ist */
struct Weiter: View {
  let zug: Zug; let ziel: Bool
  var body: some View {
    Canvas { c, g in
      guard let a = zug.p.first?.x, let e = zug.p.last?.x, zug.p.count > 1 else { return }
      var p = Path(); for k in 0...40 { let x = a + (e - a) * CGFloat(k) / 40, q = CGPoint(x: x * g.width, y: (1 - zug.y(x)) * g.height); if k == 0 { p.move(to: q) } else { p.addLine(to: q) } }
      c.stroke(p, with: .color(Farbe.fg.opacity(0.8)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [0.1, 7.5], dashPhase: -11))
      if ziel, let z = zug.p.last { let q = CGPoint(x: z.x * g.width, y: (1 - z.y) * g.height); c.draw(Text(Image(systemName: "flag.fill")).font(.system(size: 15)).foregroundStyle(Farbe.fg), at: CGPoint(x: q.x + 1, y: q.y - 2), anchor: .bottomLeading) }
    }
  }
}
/* Sonne oder Mond, mit der Bereitschaft darin. Ihre Farbe ist die Auskunft: hell und golden = bereit, rot = müde. */
struct Gestirn: View {
  let wert: Double?; var mond = false; var gross: CGFloat = 96
  static func farbe(_ w: Double) -> RGB { w >= 75 ? RGB(1, 0.88, 0.62) : w >= 50 ? RGB(0.98, 0.72, 0.40) : RGB(0.93, 0.42, 0.33) }
  var body: some View {
    let f = mond ? wert.map { misch(Self.farbe($0), RGB(0.95, 0.92, 0.88), 0.45) } ?? RGB(0.93, 0.90, 0.88) : wert.map(Self.farbe) ?? RGB(1, 0.84, 0.58)
    ZStack {
      Circle().fill(RadialGradient(colors: [Color(f).opacity(mond ? 0.32 : 0.5), Color(f).opacity(0)], center: .center, startRadius: gross * 0.42, endRadius: gross * 1.25)).frame(width: gross * 2.5, height: gross * 2.5)
      Circle().fill(LinearGradient(colors: [Color(misch(f, RGB(1, 1, 1), 0.28)), Color(f)], startPoint: .top, endPoint: .bottom)).frame(width: gross, height: gross)
      if let w = wert { Text(fmt(w)).gross(gross * 0.41).foregroundStyle(Color(RGB(0.17, 0.055, 0.11))).contentTransition(.numericText(value: w)) }
    }.frame(width: gross, height: gross)
  }
}

/* ---------- Tiefe: beim Scrollen bleiben ferne Schichten zurück, beim Ziehen rücken sie auseinander ---------- */
extension View {
  /* ruhe = wo die Schicht im Stillstand liegt; k = wie weit sie zurückbleibt; zug = wie fest sie oben haftet */
  fileprivate func tiefe(_ ruhe: CGFloat, _ k: CGFloat, zug: CGFloat, an: Bool) -> some View {
    visualEffect { c, p in let s = p.frame(in: .scrollView(axis: .vertical)).minY - ruhe; return c.offset(y: !an ? 0 : s < 0 ? -s * k : -s * zug) }
  }
}
/* Das ganze Bild hinter dem Kopf einer Seite. Steht ganz oben im Inhalt; der Himmel reicht unter die Statusleiste. */
struct Landschaft: View {
  @Environment(\.accessibilityReduceMotion) private var ruhig
  let licht: Licht; let zug: Zug
  var hitze: [Double] = []; var voraus: Zug? = nil; var ziel = false; var stelle: CGFloat? = nil
  var kamm: CGFloat = 210; var saat = 1.0; var linie = true; var spalten = 18; var weg: Wegstand? = nil
  @State private var bis = 0.0
  private static let drueber: CGFloat = 240
  var body: some View {
    GeometryReader { g in
      let h = g.size.height, w = g.size.width, fern = Zug((0...7).map { i in CGPoint(x: CGFloat(i) / 7, y: 0.42 + 0.5 * wurf(i, saat + 20)) }), mitte = Zug((0...9).map { i in CGPoint(x: CGFloat(i) / 9, y: 0.35 + 0.5 * wurf(i, saat + 33)) })
      ZStack(alignment: .top) {
        Himmel(l: licht).equatable().frame(width: w, height: h - kamm * 0.45 + Self.drueber).offset(y: -Self.drueber).tiefe(0, 0.42, zug: 1, an: !ruhig)
        Kamm(zug: fern, hell: misch(licht.dunst, licht.rand, 0.32), dunkel: misch(licht.dunst, licht.rand, 0.12), fuss: misch(licht.dunst, licht.rand, 0.3), spalten: 9, reihen: 2, saat: saat).equatable()
          .frame(width: w, height: kamm * 0.62).offset(y: h - kamm * 1.06).tiefe(0, 0.26, zug: 0.62, an: !ruhig)
        Kamm(zug: mitte, hell: misch(licht.dunst, licht.hell, 0.35), dunkel: misch(licht.dunst, licht.dunkel, 0.45), fuss: licht.dunkel, spalten: 13, reihen: 3, saat: saat + 3).equatable()
          .frame(width: w, height: kamm * 0.74).offset(y: h - kamm * 0.96).tiefe(0, 0.13, zug: 0.32, an: !ruhig)
        ZStack {
          Kamm(zug: hinten, hell: licht.hell, dunkel: licht.dunkel, spalten: spalten, reihen: 5, saat: saat + 6).equatable()
          if linie {
            if let v = voraus { Weiter(zug: v, ziel: ziel).opacity(bis >= 1 ? 1 : 0).animation(.easeOut(duration: 0.5), value: bis >= 1) }
            if let w = weg { Wegbild(zug: zug, r: w, bis: bis) } else { Leuchtlinie(zug: zug, hitze: hitze, bis: bis, punkt: stelle == nil) }
            if let x = stelle { Canvas { c, s in
              let q = CGPoint(x: x * s.width, y: (1 - zug.y(x)) * s.height); var l = Path(); l.move(to: CGPoint(x: q.x, y: q.y)); l.addLine(to: CGPoint(x: q.x, y: s.height)); c.stroke(l, with: .color(Farbe.fg.opacity(0.45)), lineWidth: 1); stern(c, q, 3.2)
            } }
          }
        }.frame(width: w, height: kamm).offset(y: h - kamm)
        Rectangle().fill(Color(Ton.boden)).frame(width: w, height: 900).offset(y: h - 1)
      }
      .frame(width: w, height: h, alignment: .top)
    }
    .allowsHitTesting(false)
    .onAppear { if ruhig { bis = 1 } else if bis == 0 { withAnimation(.timingCurve(0.3, 0, 0.15, 1, duration: 1.25).delay(0.12)) { bis = 1 } } }
  }
  /* der Kamm reicht über die Linie hinaus: vorn und hinten weiter auf gleicher Höhe, mit Plan entlang des Plans */
  private var hinten: Zug { voraus.map { Zug(zug.p + $0.p.dropFirst()) } ?? zug }
}

/* ---------- Eine Fahrt als Bild ---------- */
/* Höhenprofil als Kamm (Maßstab fest: 160 m füllen ihn, flach bleibt flach), Himmel der Startzeit, die Linie glüht nach
   der Leistung: halbe FTP ist dunkle Glut, ein Viertel über ihr weiß */
extension FahrtKurz {
  var zug: Zug {
    let h = hoehen.map(Double.init); guard let lo = h.min(), let hi = h.max() else { return Zug.aus([0, 0], lo: 0, hi: 1, unten: 0.42) }
    return Zug.aus(h, lo: lo, hi: lo + max(160, hi - lo), unten: 0.40, oben: 0.96)
  }
  var hitze: [Double] { spur.map { ($0 / max(ftp, 1) - 0.5) / 0.75 } }
  var saat: Double { Double(id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 997 }) / 10 }
}
extension Bahn {
  var zug: Zug { let h = duenner(ele, 28); guard let lo = h.min(), let hi = h.max() else { return .huegel(1) }; return Zug.aus(h, lo: lo, hi: lo + max(160, hi - lo), unten: 0.40, oben: 0.96) }
}
/* Dasselbe klein und ohne Bewegung, für Listen */
struct Bildchen: View, Equatable {
  let licht: Licht, zug: Zug; var hitze: [Double] = []; var saat = 1.0; var dick: CGFloat = 2.2; var anteil: CGFloat = 0.62
  var body: some View {
    GeometryReader { g in
      let h = g.size.height, w = g.size.width
      ZStack(alignment: .bottom) {
        Himmel(l: licht, sonne: CGPoint(x: 0.8, y: 0.75)).frame(height: h)
        Kamm(zug: Zug((0...6).map { i in CGPoint(x: CGFloat(i) / 6, y: 0.4 + 0.5 * wurf(i, saat + 20)) }), hell: misch(licht.dunst, licht.rand, 0.25), dunkel: licht.dunst, fuss: licht.dunst, spalten: 9, reihen: 2, saat: saat).frame(height: h * anteil * 0.92)
        ZStack { Kamm(zug: zug, hell: licht.hell, dunkel: licht.dunkel, fuss: misch(licht.dunkel, Ton.boden, 0.7), spalten: 16, reihen: 4, saat: saat + 6); Leuchtlinie(zug: zug, hitze: hitze, bis: 1, dick: dick, punkt: false) }.frame(height: h * anteil)
      }.frame(width: w, height: h)
    }
  }
}
/* Eine Fahrt in Listen: ihr Bild, darauf Name, Tag und die drei Zahlen, die man sucht. Von hier wächst sie zur Seite auf. */
struct FahrtBild: View {
  @Environment(\.bilder) private var bilder
  let f: FahrtKurz; var hoehe: CGFloat = 138
  var body: some View {
    let form = RoundedRectangle(cornerRadius: 26, style: .continuous)
    let bild = NavigationLink(value: Wohin.bild(f.id)) {
      Bildchen(licht: .um(f.start), zug: f.zug, hitze: f.hitze, saat: f.saat).equatable().frame(height: hoehe)
        .overlay(alignment: .top) {
          HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) { Text(f.name).font(.sora(18, .semibold)).tracking(-0.3).lineLimit(1); Text(wann(f.start) + (f.rolle ? "" : " · draußen")).font(.manrope(13.5, .semibold)).foregroundStyle(Farbe.fg.opacity(0.85)).lineLimit(1) }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(fmt(f.km, 1)).gross(25); Text("km").font(.manrope(13.5, .semibold)) }.fixedSize()
          }.padding(.horizontal, 18).padding(.top, 14).shadow(color: .black.opacity(0.35), radius: 8)
        }
        .overlay(alignment: .bottomLeading) { Text([zeit(f.zeit), f.avgW.map { "\(fmt($0)) W" }, f.hm > 0 ? "\(fmt(f.hm)) Hm" : nil].compactMap { $0 }.joined(separator: "   ")).font(.manrope(13.5, .bold)).foregroundStyle(Farbe.fg.opacity(0.92)).padding(.horizontal, 18).padding(.bottom, 12).shadow(color: .black.opacity(0.5), radius: 5) }
        .clipShape(form).contentShape(form)
    }.buttonStyle(Griff())
    if let b = bilder { bild.matchedTransitionSource(id: f.id, in: b) { $0.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)) } } else { bild }
  }
}
#endif
