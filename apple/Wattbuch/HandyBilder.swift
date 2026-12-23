/* Die Bilder der Auswertung (Wunsch von Lukas, 23.12.2026: weniger Text, Grafiken, die von selbst sprechen). Jede Frage hat
   ihre eigene Form, damit man sie wiedererkennt, ohne zu lesen:
   Berg = werde ich besser (heller Punkt heute, blasser damals, Fahne = nächste Stufe), Gipfel = worin (das Grüne ist gewachsen),
   Tacho = trainiere ich genug, Perlen = wie viel und wie regelmäßig, Farbgebirge = wie hart, Pult = was der Körper sagt
   (im Streifen ist üblich), Steine = Rekorde. Grün heißt überall besser, blasses Blau überall damals. Keine Figuren in den
   Grafiken (Lukas, 23.12.2026: „bitte diesen Fuchs weg“). */
#if os(iOS)
import SwiftUI
import WattbuchKern

let GRUEN = (hell: RGB(0.66, 0.97, 0.79), dunkel: RGB(0.20, 0.50, 0.42)), FELS = (hell: RGB(0.74, 0.40, 0.46), dunkel: RGB(0.25, 0.09, 0.19)), GOLD = (hell: RGB(1, 0.87, 0.58), dunkel: RGB(0.74, 0.42, 0.22))

/* Ein Bild wächst, sobald man es sieht */
struct Wachst: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var ruhig
  @Binding var p: Double; var dauer = 1.1
  func body(content: Content) -> some View {
    content.onScrollVisibilityChange(threshold: 0.4) { da in
      guard da, p == 0 else { return }; if ruhig { p = 1 } else { withAnimation(.timingCurve(0.3, 0, 0.15, 1, duration: dauer).delay(0.1)) { p = 1 } }
    }
  }
}
extension View { func waechst(_ p: Binding<Double>, _ dauer: Double = 1.1) -> some View { modifier(Wachst(p: p, dauer: dauer)) } }

/* ---------- Berg: damals und heute auf demselben Weg, das Grüne dazwischen ist der Gewinn ---------- */
struct Wegstand: Equatable {
  struct Posten: Equatable { var x: CGFloat, name: String, unter = "", fahne = false }
  var heute: CGFloat; var damals: CGFloat? = nil; var posten: [Posten] = []; var alt = "damals", neu = "heute"   // leer = ohne Namen
}
/* Ein Punkt auf dem Kamm, auf Wunsch mit Namen */
struct Wegpunkt: View, Animatable {
  let zug: Zug; nonisolated var x: Double; var damals = false; var name = ""; var unten = false, da = true   // da: der Name blendet erst am Ziel ein
  nonisolated var animatableData: Double { get { x } set { x = newValue } }
  var body: some View {
    Canvas { c, g in
      let q = CGPoint(x: CGFloat(x) * g.width, y: (1 - zug.y(CGFloat(x))) * g.height)
      if damals { c.fill(Path(ellipseIn: CGRect(x: q.x - 9.5, y: q.y - 9.5, width: 19, height: 19)), with: .color(Ton.grund.opacity(0.75))); c.fill(Path(ellipseIn: CGRect(x: q.x - 6.5, y: q.y - 6.5, width: 13, height: 13)), with: .color(Ton.geist)) }
      else { stern(c, q, 4.8) }
    }
    .overlay { GeometryReader { g in
      if !name.isEmpty { Text(name).font(.manrope(14.5, .bold)).foregroundStyle(damals ? Ton.geist : Farbe.fg).shadow(color: .black.opacity(0.6), radius: 4).fixedSize().position(x: min(max(CGFloat(x) * g.size.width, 34), g.size.width - CGFloat(10 + name.count * 4)), y: (1 - zug.y(CGFloat(x))) * g.size.height + (unten ? 26 : -28)).opacity(da ? 1 : 0).animation(.easeOut(duration: 0.4).delay(0.7), value: da) }
    } }
  }
}
/* bis: 0 = beide stehen bei damals, 1 = der helle Punkt ist, wo er heute hingehört */
struct Wegbild: View {
  let zug: Zug, r: Wegstand; let bis: Double
  private func teil(_ a: CGFloat, _ b: CGFloat) -> Zug { Zug((0...24).map { k in let u = a + (b - a) * CGFloat(k) / 24; return CGPoint(x: u, y: zug.y(u)) }) }
  var body: some View {
    let start = min(r.damals ?? 0, r.heute), nah = r.damals.map { abs($0 - r.heute) < 0.16 } ?? false
    ZStack {
      if let z = r.posten.last(where: \.fahne), z.x > max(r.heute, r.damals ?? 0) + 0.01 { Weiter(zug: teil(max(r.heute, r.damals ?? 0), z.x), ziel: false).opacity(bis >= 1 ? 1 : 0).animation(.easeOut(duration: 0.5), value: bis >= 1) }
      if let d = r.damals {
        Leuchtlinie(zug: teil(0, start), hitze: [0.25, 0.55], bis: 1, dick: 3, punkt: false)
        if r.heute > d + 0.004 { Leuchtlinie(zug: teil(d, r.heute), bis: bis, dick: 5, punkt: false, ton: GRUEN.hell) } else if d > r.heute + 0.004 { Leuchtlinie(zug: teil(r.heute, d), bis: 1, dick: 2.4, punkt: false, ton: RGB(0.55, 0.62, 0.86)) }
      } else { Leuchtlinie(zug: teil(0, r.heute), hitze: [0.3, 0.9], bis: bis, dick: 3.6, punkt: false) }
      GeometryReader { g in ForEach(r.posten, id: \.name) { p in posten(p, g.size) } }
      if let d = r.damals { Wegpunkt(zug: zug, x: Double(d), damals: true, name: nah ? "" : r.alt) }
      Wegpunkt(zug: zug, x: Double(start + (r.heute - start) * CGFloat(bis)), name: r.neu, unten: r.damals.map { $0 < r.heute && zug.y($0) > zug.y(r.heute) + 0.05 } ?? false, da: bis >= 1)
    }
  }
  @ViewBuilder private func posten(_ p: Wegstand.Posten, _ g: CGSize) -> some View {
    let x = p.x * g.width, y = (1 - zug.y(p.x)) * g.height, eng = abs(p.x - r.heute) * g.width < 90
    if p.fahne {
      Image(systemName: "flag.fill").font(.system(size: 21, weight: .bold)).foregroundStyle(Farbe.bernstein).shadow(color: .black.opacity(0.4), radius: 4).position(x: x + 8, y: y - 11)
      VStack(alignment: .trailing, spacing: 0) { Text(p.name).font(.sora(17, .semibold)); if !p.unter.isEmpty { Text(p.unter).font(.manrope(13.5, .bold)).foregroundStyle(Farbe.hell) } }.shadow(color: .black.opacity(0.5), radius: 5).fixedSize()
        .frame(width: 150, alignment: .trailing).position(x: min(x + 24, g.width - RAND) - 75, y: y - (eng ? 74 : 48))
    } else {
      Circle().fill(Farbe.fg).frame(width: 7, height: 7).position(x: x, y: y)
      Text(p.name).font(.manrope(13, .bold)).foregroundStyle(Farbe.fg.opacity(0.8)).shadow(color: .black.opacity(0.6), radius: 4).fixedSize().position(x: min(max(x, 44), g.width - 44), y: y + 24)
    }
  }
}
extension Zug {
  /* Ein Anstieg mit leichten Wellen, oben an der Fahne der höchste Punkt */
  static func anstieg(_ fahne: CGFloat, saat: Double) -> Zug {
    Zug((0...8).map { i in let x = fahne * CGFloat(i) / 8; return CGPoint(x: x, y: 0.23 + 0.55 * pow(x / fahne, 1.15) + (i == 0 || i == 8 ? 0 : 0.035 * (CGFloat(wurf(i, saat)) - 0.5))) } + [CGPoint(x: 1, y: 0.70)])
  }
  /* auf den Anfang der Breite zusammengeschoben, dahinter eben weiter */
  func gestaucht(_ a: CGFloat) -> Zug { Zug(p.map { CGPoint(x: $0.x * a, y: $0.y) } + [CGPoint(x: 1, y: p.last?.y ?? 0)]) }
}

/* ---------- Gipfel: vier Berge, das Grüne ist seit damals gewachsen ---------- */
struct Gipfelteil: Equatable { var alt: Double?, neu: Double? }   // Watt
struct Gipfelwerk: View {
  static let stellen = [0, 2, 4, 6]                                // aus DAUERN: 15 s, 1 min, 5 min, 20 min
  let teile: [Gipfelteil]; var anteil = false; var hoehe: CGFloat = 214   // anteil: oben steht, wie nah man am Alten ist
  @State private var p = 0.0
  init(alt: [Double?], neu: [Double?], anteil: Bool = false, hoehe: CGFloat = 214) {
    teile = Self.stellen.map { i in Gipfelteil(alt: alt.indices.contains(i) ? alt[i] : nil, neu: neu.indices.contains(i) ? neu[i] : nil) }; self.anteil = anteil; self.hoehe = hoehe
  }
  /* wie hoch ein Gipfel steht: Watt durch die übliche Form, also was die Leistung an FTP wert ist. So sieht man, wo man stark ist. */
  private var hoch: [(alt: CGFloat?, neu: CGFloat?)] {
    let r = teile.enumerated().map { i, t in (t.alt.map { $0 / FORM[Self.stellen[i]] }, t.neu.map { $0 / FORM[Self.stellen[i]] }) }, da = r.flatMap { [$0.0, $0.1].compactMap { $0 } }
    let hi = da.max() ?? 1, lo = (da.min() ?? 0) * (anteil ? 0.6 : 0.8), f = { (v: Double) -> CGFloat in 0.24 + 0.76 * CGFloat((v - lo) / max(hi - lo, 1)) }
    return r.map { ($0.0.map(f), $0.1.map(f)) }
  }
  var body: some View {
    let h = hoch
    VStack(spacing: 10) {
      GeometryReader { g in
        GipfelBild(hoch: h.map { [$0.alt ?? $0.neu ?? 0, $0.neu ?? 0] }, p: p).padding(.horizontal, -RAND)
        ForEach(teile.indices, id: \.self) { i in
          let w = g.size.width / 4, o = max(h[i].alt ?? 0, h[i].neu ?? 0)
          if let s = schild(teile[i]) { Text(s.text).font(.sora(17, .bold)).foregroundStyle(s.gut ? Farbe.gut : Farbe.fg2).fixedSize().position(x: w * (CGFloat(i) + 0.5), y: 28 + (g.size.height - 28) * (1 - o) - 15).opacity(p > 0.5 ? 1 : 0).animation(.easeOut(duration: 0.4), value: p > 0.5) }
        }
      }.frame(height: hoehe)
      HStack(spacing: 0) {
        ForEach(teile.indices, id: \.self) { i in
          VStack(spacing: 1) {
            Text(["Sprint", "Antritt", "Berg", "Ausdauer"][i]).font(.manrope(15, .bold)); Text(teile[i].neu.map { "\(fmt($0)) W" } ?? "–").font(.sora(14.5, .semibold)).foregroundStyle(Farbe.fg)
            Text(dauerText(DAUERN[Self.stellen[i]])).font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.75))
          }.lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
        }
      }
    }.waechst($p)
  }
  private func schild(_ t: Gipfelteil) -> (text: String, gut: Bool)? {
    guard let a = t.alt, let n = t.neu, a > 0 else { return nil }
    if anteil { return ("\(fmt((n / a * 100).rounded(.down))) %", n > a) }
    let d = runde(n) - runde(a); return (d == 0 ? "gleich" : wandel(d), d > 0)
  }
}
/* hoch = je Gipfel [damals, heute] als Anteil der Höhe */
private struct GipfelBild: View, Animatable {
  let hoch: [[CGFloat]]; nonisolated var p: Double
  nonisolated var animatableData: Double { get { p } set { p = newValue } }
  nonisolated private static let v: [CGFloat] = [0, 0.30, 0.63, 1], l: [CGFloat] = [-1, -0.66, -0.29, 0], r: [CGFloat] = [1, 0.64, 0.33, 0], grat: [CGFloat] = [0.16, -0.10, 0.09, 0]
  var body: some View {
    Canvas { c, g in
      let w = (g.width - 2 * RAND) / CGFloat(hoch.count), H = g.height - 28, halb = w * 0.70, t = CGFloat(p)
      func punkt(_ i: Int, _ u: [CGFloat], _ k: Int, _ h: CGFloat, _ s: Double) -> CGPoint {
        let wackel = k == 0 || k == 3 ? 0 : (CGFloat(wurf(i * 7 + k, s)) - 0.5) * 0.17
        return CGPoint(x: RAND + w * (CGFloat(i) + 0.5) + halb * (u[k] + wackel), y: g.height - H * h * (Self.v[k] + wackel * 0.35))
      }
      func berg(_ i: Int, _ h: CGFloat, _ f: (hell: RGB, dunkel: RGB), fuss: Double) {
        guard h > 0.01 else { return }
        for (s, seite, licht) in [(1.0, Self.l, 0.14), (2.0, Self.r, 0.62)] { for k in 0..<3 {
          let a = punkt(i, seite, k, h, s), b = punkt(i, seite, k + 1, h, s), x = punkt(i, Self.grat, k, h, 3), y = punkt(i, Self.grat, k + 1, h, 3)
          for (n, e) in [[a, b, x], [b, x, y]].enumerated() {
            let z = licht + 0.30 * wurf(i * 31 + k * 5 + n, s + 4), tief = pow(1 - (Double(n == 0 ? 2 * Self.v[k] + Self.v[k + 1] : Self.v[k] + 2 * Self.v[k + 1]) / 3), 2.2) * fuss, far = Color(misch(misch(f.dunkel, f.hell, z), Ton.boden, tief))
            var q = Path(); q.addLines(e); q.closeSubpath(); c.fill(q, with: .color(far)); c.stroke(q, with: .color(far), lineWidth: 0.7)
          }
        } }
      }
      /* die hohen stehen hinten */
      for i in hoch.indices.sorted(by: { max(hoch[$0][0], hoch[$0][1]) > max(hoch[$1][0], hoch[$1][1]) }) {
        let a = hoch[i][0], n = hoch[i][1], auf = min(1, t * 2), jetzt = n > a ? a + (n - a) * max(0, t * 2 - 1) : n
        if n > a { berg(i, jetzt * auf, GRUEN, fuss: 0.4) }
        berg(i, min(a, n) * auf, FELS, fuss: 0.72)
        if n < a, n > 0 {   // was fehlt, nur als Umriss
          var q = Path(); q.addLines((1...3).map { punkt(i, Self.l, $0, a, 1) } + (1...2).reversed().map { punkt(i, Self.r, $0, a, 2) })
          c.stroke(q, with: .color(Ton.geist.opacity(0.75 * Double(t))), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round, dash: [0.1, 5.5]))
        }
      }
    }
  }
}

/* ---------- Tacho: sieben Tage als Bogen, jede Fahrt schiebt ihn weiter ---------- */
struct Tacho: View {
  struct Stueck: Equatable { var punkte: Double, haerte: Double, name: String }
  let l: Wochenlast, fahrten: [Stueck]
  @State private var p = 0.0
  var body: some View {
    ZStack(alignment: .bottom) {
      TachoBild(l: l, fahrten: fahrten, p: p)
      VStack(spacing: 1) {
        Text(l.lage.name).gross(33).foregroundStyle(l.lage == .haelt ? Farbe.fg : l.lage.farbe)
        Text(l.kurz).font(.manrope(16, .semibold)).foregroundStyle(Farbe.fg2)
      }.padding(.bottom, 26)
    }.frame(height: 232).frame(maxWidth: 360).frame(maxWidth: .infinity).waechst($p, 1.4)
  }
}
private struct TachoBild: View, Animatable {
  let l: Wochenlast, fahrten: [Tacho.Stueck]; nonisolated var p: Double
  nonisolated var animatableData: Double { get { p } set { p = newValue } }
  var body: some View {
    Canvas { c, g in
      let R = min(g.width / 2 - 14, (g.height - 14) / 1.36), m = CGPoint(x: g.width / 2, y: R + 12)
      let w = { (t: Double) -> Double in (200 - 220 * min(max(t, 0), 1)) * .pi / 180 }, ort = { (t: Double, r: CGFloat) -> CGPoint in CGPoint(x: m.x + r * CGFloat(cos(w(t))), y: m.y - r * CGFloat(sin(w(t)))) }
      func bogen(_ a: Double, _ b: Double, _ r: CGFloat) -> Path { var q = Path(); q.addArc(center: m, radius: r, startAngle: .radians(-w(a)), endAngle: .radians(-w(b)), clockwise: false); return q }
      let bis = l.stelle * p, an = min(3, Int(bis * 4))
      for i in 0..<4 {
        let f = Wochenlast.Lage(rawValue: i)!.farbe, q = bogen(Double(i) / 4 + 0.012, Double(i + 1) / 4 - 0.012, R)
        if i == an { var k = c; k.addFilter(.blur(radius: 9)); k.stroke(q, with: .color(f.opacity(0.55)), style: StrokeStyle(lineWidth: 12, lineCap: .round)) }
        c.stroke(q, with: .color(f.opacity(i == an ? 1 : 0.24)), style: StrokeStyle(lineWidth: i == an ? 9 : 6, lineCap: .round))
      }
      /* jede Fahrt ein Stück, so lang wie ihre Punkte, so hell wie sie hart war */
      c.stroke(bogen(0, 1, R - 23), with: .color(Farbe.fg.opacity(0.06)), style: StrokeStyle(lineWidth: 20))
      var s = 0.0
      for f in fahrten {
        let a = min(bis, Wochenlast.stelle(s / l.gewohnt)); s += f.punkte; let b = min(bis, Wochenlast.stelle(s / l.gewohnt)); guard b - a > 0.004 else { continue }
        c.stroke(bogen(a + 0.003, max(a + 0.004, b - 0.003), R - 23), with: .color(Color(Leuchtlinie.glut(0.25 + (f.haerte - 0.55) * 1.7))), style: StrokeStyle(lineWidth: 20))
        if b - a > 0.062 { c.draw(Text(f.name).font(.manrope(12.5, .bold)).foregroundStyle(Ton.grund), at: ort((a + b) / 2, R - 23)) }
      }
      /* Zeiger */
      let spitze = ort(bis, R + 5), n = CGVector(dx: -CGFloat(sin(w(bis))), dy: -CGFloat(cos(w(bis)))), fuss = ort(bis, R - 37); var z = Path()
      z.move(to: spitze); z.addLine(to: CGPoint(x: fuss.x + n.dx * 4, y: fuss.y + n.dy * 4)); z.addLine(to: CGPoint(x: fuss.x - n.dx * 4, y: fuss.y - n.dy * 4)); z.closeSubpath()
      c.stroke(z, with: .color(Ton.grund), style: StrokeStyle(lineWidth: 5, lineJoin: .round)); c.fill(z, with: .color(Farbe.fg)); stern(c, spitze, 2.6)
    }
  }
}
extension Wochenlast {
  static func stelle(_ a: Double) -> Double { let g = [0, 0.8, 1.1, 1.5, 2.1], i = a < g[1] ? 0 : a < g[2] ? 1 : a < g[3] ? 2 : 3; return (Double(i) + min(1, max(0, (a - g[i]) / (g[i + 1] - g[i])))) / 4 }
  var stelle: Double { Self.stelle(anteil) }
  var kurz: String { switch lage { case .wenig, .haelt: minuten > 240 ? "letzte 7 Tage" : "noch \(fmt(minuten)) min"; case .auf: "genau richtig"; case .viel: "jetzt ruhiger" } }
}

/* ---------- Perlen: jede Fahrt an ihrem Tag, groß = lang, hell = hart ---------- */
struct Perlen: View {
  let fahrten: [FahrtKurz], heute: Int, wochen: Int; @Binding var wahl: Int?
  @State private var p = 0.0
  var body: some View {
    let start = montag(heute) - 7 * (wochen - 1), je = fahrten.reduce(into: [Int: PerlenBild.Tag]()) { let t = tagVon($1); if t >= start && t <= heute { $0[t, default: .init()].zeit += $1.zeit; $0[t]!.punkte += $1.tss } }
    VStack(spacing: 0) {
      GeometryReader { g in
        let r = PerlenRaster(wochen: wochen, start: start, breite: g.size.width)
        PerlenBild(je: je, r: r, heute: heute, wahl: wahl, p: p).contentShape(Rectangle())
          .onTapGesture { o in let weit = { (t: Int) in hypot(r.ort(t).x - o.x, r.ort(t).y - o.y) }, n = je.keys.min { weit($0) < weit($1) }; wahl = n == wahl || n.map(weit) ?? 99 > 40 ? nil : n }
      }.frame(height: PerlenRaster(wochen: wochen, start: start, breite: 353).hoehe)
    }.accessibilityElement().accessibilityLabel("\(je.count) Fahrtage").sensoryFeedback(.selection, trigger: wahl).waechst($p, 1.2)
  }
}
struct PerlenFarben: View {
  var body: some View { HStack(spacing: 6) { Text("locker"); ForEach(0..<5, id: \.self) { i in Circle().fill(Color(Leuchtlinie.glut(0.1 + 0.22 * Double(i)))).frame(width: 9, height: 9) }; Text("hart") }.font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.8)) }
}
/* Eine Spalte je Woche, eine Zeile je Wochentag; ab einem halben Jahr geht es darunter weiter */
private struct PerlenRaster {
  let start: Int, b: CGFloat, h: CGFloat, spalten: Int, hoehe: CGFloat
  init(wochen: Int, start: Int, breite: CGFloat) {
    self.start = start; spalten = min(wochen, 26); b = breite / CGFloat(spalten); h = min(breite / CGFloat(spalten), 31); let n = CGFloat((wochen + spalten - 1) / spalten); hoehe = n * h * 7 + (n - 1) * 12 + 10
  }
  func ort(_ t: Int) -> CGPoint { let w = (t - start) / 7; return CGPoint(x: b * (CGFloat(w % spalten) + 0.5), y: 5 + CGFloat(w / spalten) * (h * 7 + 12) + h * (CGFloat(wochentag(t)) + 0.5)) }
}
private struct PerlenBild: View, Animatable {
  struct Tag { var zeit = 0.0, punkte = 0.0; var haerte: Double { zeit > 0 ? (punkte / (zeit / 36)).squareRoot() : 0 } }
  let je: [Int: Tag], r: PerlenRaster, heute: Int, wahl: Int?; nonisolated var p: Double
  nonisolated var animatableData: Double { get { p } set { p = newValue } }
  var body: some View {
    let lang = max(5400, je.values.map(\.zeit).max() ?? 0), voll = min(r.b, r.h * 1.18)
    Canvas { c, _ in
      for t in r.start...heute {
        let q = r.ort(t), auf = min(1, max(0, CGFloat(p) * 1.6 - CGFloat(t - r.start) / CGFloat(max(1, heute - r.start)) * 0.6))
        guard let x = je[t] else { let k = max(0.9, r.h * 0.045); c.fill(Path(ellipseIn: CGRect(x: q.x - k, y: q.y - k, width: 2 * k, height: 2 * k)), with: .color(Farbe.fg.opacity(0.2))); continue }
        let k = max(r.h * 0.13, voll / 2 * CGFloat((x.zeit / lang).squareRoot())) * auf, f = Leuchtlinie.glut(0.1 + (x.haerte - 0.55) * 2), e = CGRect(x: q.x - k, y: q.y - k, width: 2 * k, height: 2 * k)
        c.fill(Path(ellipseIn: e), with: .radialGradient(Gradient(colors: [Color(misch(f, RGB(1, 1, 1), 0.28)), Color(f)]), center: CGPoint(x: q.x - k * 0.3, y: q.y - k * 0.4), startRadius: 0, endRadius: max(k, 0.1) * 1.5))
        if t == wahl { c.stroke(Path(ellipseIn: e.insetBy(dx: -3, dy: -3)), with: .color(Farbe.fg), lineWidth: 2) }
      }
    }
  }
}

/* ---------- Farbgebirge: wo die Zeit liegt, von leicht nach hart ---------- */
struct Haertegebirge: View {
  let art: Zonenart, bild: [Double], sek: [Double]; var hoehe: CGFloat = 170
  @State private var p = 0.0
  var body: some View {
    let s = max(sek.reduce(0, +), 1), n = sek.count, je = max(1, bild.count / max(n, 1)), hoch = max(bild.max() ?? 1, 0.001), rat = Verteilung(sek)?.rat
    let gruppe = { (i: Int) -> Int in art == .puls ? max(0, i - 2) : i / 2 }
    VStack(spacing: 9) {
      GeometryReader { g in
        HaerteBild(w: bild.map { $0 / hoch }, farben: art.farben, p: p)
        ForEach(0..<n, id: \.self) { i in
          let oben = CGFloat((bild[(i * je)..<((i + 1) * je)].max() ?? 0) / hoch)
          if sek[i] / s >= 0.005 { Text("\(fmt(sek[i] / s * 100)) %").font(.sora(15.5, .bold)).fixedSize().position(x: g.size.width * (CGFloat(i) + 0.5) / CGFloat(n), y: 26 + (g.size.height - 26) * (1 - oben) - 13).opacity(p > 0.5 ? 1 : 0).animation(.easeOut(duration: 0.4), value: p > 0.5) }
        }
      }.frame(height: hoehe)
      HStack(alignment: .top, spacing: 0) {
        ForEach(0..<n, id: \.self) { i in
          let k = gruppe(i), mehr = rat?.mehr == k, weniger = rat?.weniger == k && sek[i] / s > 0.05
          VStack(spacing: 4) {
            Text(art.namen[i]).font(.manrope(12.5, .bold)).foregroundStyle(art.farben[i]).lineLimit(1).minimumScaleFactor(0.7)
            if (mehr && i > 0) || weniger { HStack(spacing: 3) { Image(systemName: mehr ? "arrow.up" : "arrow.down").font(.system(size: 9.5, weight: .heavy)); Text(mehr ? "mehr" : "weniger").font(.manrope(12, .bold)) }.foregroundStyle(mehr ? Farbe.gut : Farbe.fg2).fixedSize() }
          }.frame(maxWidth: .infinity)
        }
      }
    }.waechst($p)
  }
}
private struct HaerteBild: View, Animatable {
  let w: [Double], farben: [Color]; nonisolated var p: Double
  nonisolated var animatableData: Double { get { p } set { p = newValue } }
  var body: some View {
    Canvas { c, g in
      let n = farben.count, je = 4, sp = n * je, H = g.height - 26; guard w.count > 1 else { return }
      let wert = { (u: Double) -> Double in let x = u * Double(w.count) - 0.5, i = Int(max(0, x.rounded(.down))), j = min(w.count - 1, i + 1); return w[min(i, w.count - 1)] + (w[j] - w[min(i, w.count - 1)]) * min(max(x - Double(i), 0), 1) }
      func ecke(_ i: Int, _ r: Int) -> CGPoint {
        let grenze = i % je == 0, u = (Double(i) + (r > 0 && !grenze ? (wurf(i * 7 + r, 5) - 0.5) * 0.8 : 0)) / Double(sp), h = max(0.012, wert(Double(i) / Double(sp))) * p, t = Double(r) / 3 + (r > 0 && r < 3 ? (wurf(i + r * 31, 9) - 0.5) * 0.2 : 0)
        return CGPoint(x: g.width * CGFloat(u), y: g.height - H * CGFloat(h * (1 - t)))
      }
      for i in 0..<sp { let f = farben[i / je]; for r in 0..<3 {
        let a = ecke(i, r), b = ecke(i + 1, r), x = ecke(i, r + 1), y = ecke(i + 1, r + 1), hang = Double((b.y - a.y) / max(b.x - a.x, 1))
        for (k, e) in (wurf(i * 5 + r, 2) > 0.5 ? [[a, b, x], [b, x, y]] : [[a, b, y], [a, x, y]]).enumerated() {
          let l = 0.62 + 0.22 * tanh(hang) + 0.24 * (wurf(i * 13 + r * 3 + k, 7) - 0.5) - Double(r) * 0.10; var q = Path(); q.addLines(e); q.closeSubpath()
          c.fill(q, with: .color(Ton.grund)); c.fill(q, with: .color(f.opacity(l))); c.stroke(q, with: .color(f.opacity(l * 0.5)), lineWidth: 0.6)
        }
      } }
    }
  }
}

/* ---------- Pult: alle Werte der Nacht auf einer Höhe; im Streifen ist üblich, was herausragt, fällt auf ---------- */
struct Pult: View {
  struct Regler: Identifiable { let a: Messart, wert: Double, e: Einordnung, spur: [Double?]; var id: Messart { a } }
  let regler: [Regler]
  private static func farbe(_ r: Regler) -> Color { guard abs(r.e.lage) > 1, let g = r.a.gutHoch else { return Farbe.fg }; return (r.e.lage > 0) == g ? Farbe.gut : Farbe.bernstein }
  var body: some View {
    HStack(spacing: 0) {
      ForEach(regler) { r in
        let f = Self.farbe(r)
        NavigationLink(value: Wohin.mess(r.a)) {
          VStack(spacing: 7) {
            Text(r.a.name).font(.manrope(13.5, .bold)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.7)
            /* ein Schieber: die blassen Punkte sind die letzten Tage, der Knopf ist heute */
            Canvas { c, g in
              let y = { (l: Double) -> CGFloat in g.height * (0.5 - CGFloat(min(max(l, -2.6), 2.6)) * 0.16) }, x = g.width / 2, erster = r.id == regler.first?.id, letzter = r.id == regler.last?.id
              c.fill(Path(roundedRect: CGRect(x: 0, y: y(1), width: g.width, height: y(-1) - y(1)), cornerRadii: .init(topLeading: erster ? 12 : 0, bottomLeading: erster ? 12 : 0, bottomTrailing: letzter ? 12 : 0, topTrailing: letzter ? 12 : 0)), with: .color(Farbe.fg.opacity(0.10)))
              var q = Path(); q.move(to: CGPoint(x: x, y: 4)); q.addLine(to: CGPoint(x: x, y: g.height - 4)); c.stroke(q, with: .color(Farbe.fg.opacity(0.16)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
              for (i, l) in r.spur.enumerated() { guard let l, i < r.spur.count - 1 else { continue }; c.fill(Path(ellipseIn: CGRect(x: x - 2.5, y: y(l) - 2.5, width: 5, height: 5)), with: .color(Farbe.fg.opacity(0.12 + 0.3 * Double(i) / Double(r.spur.count)))) }
              let z = CGPoint(x: x, y: y(r.e.lage)), R = min(26, g.width / 2)
              if abs(r.e.lage) > 1 { c.fill(Path(ellipseIn: CGRect(x: z.x - R, y: z.y - R, width: 2 * R, height: 2 * R)), with: .radialGradient(Gradient(colors: [f.opacity(0.6), .clear]), center: z, startRadius: 0, endRadius: R)) }
              c.fill(Path(ellipseIn: CGRect(x: z.x - 11.5, y: z.y - 11.5, width: 23, height: 23)), with: .color(Ton.grund)); c.fill(Path(ellipseIn: CGRect(x: z.x - 9, y: z.y - 9, width: 18, height: 18)), with: .color(f))
            }.frame(height: 118)
            Text(r.a.text(r.wert)).gross(23).foregroundStyle(f).lineLimit(1).minimumScaleFactor(0.6)
          }.frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(Griff())
      }
    }
  }
}
extension GarminBuch {
  /* die letzten Tage eines Werts am heutigen Üblichen gemessen; nil, solange es kein Übliches gibt */
  func regler(_ a: Messart, heute: Int) -> Pult.Regler? {
    guard let w = letzter(a, heute: heute, tage: 3) else { return nil }
    let e: Einordnung? = if a == .hrv, let r = hrvBereich(tage, am: w.tag) { Einordnung(tief: r.tief, hoch: r.hoch, wert: w.wert) } else { einordnung(werte(a, von: heute - 62, bis: w.tag), mindestens: a.spiel) }
    guard let e else { return nil }
    return Pult.Regler(a: a, wert: w.wert, e: e, spur: (w.tag - 7...w.tag).map { t in tage[t].flatMap(a.wert).map { Einordnung(tief: e.tief, hoch: e.hoch, wert: $0).lage } })
  }
}

/* ---------- Zahl mit Richtung: wie viel, und wohin es gegangen ist ---------- */
struct Richtungswert: View {
  let zahl: String; var einheit = ""; let schild: String; var um: String? = nil; var hoch = true; var gut: Bool? = nil; var pt: CGFloat = 28
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Kennwert(zahl: zahl, einheit: einheit, schild: schild, pt: pt)
      if let um { HStack(spacing: 4) { Image(systemName: hoch ? "arrow.up" : "arrow.down").font(.system(size: 11.5, weight: .heavy)); Text(um).font(.manrope(15, .bold)) }.foregroundStyle(gut == true ? Farbe.gut : gut == false ? Farbe.bernstein : Farbe.fg2).lineLimit(1) }
    }
  }
}

/* ---------- Steine: ein Rekord, ein geschliffener Stein; grün ist er, solange er frisch ist ---------- */
struct Stein: View {
  let bild: String; var neu = false; var gross: CGFloat = 86
  var body: some View {
    let f = neu ? GRUEN : GOLD
    Canvas { c, g in
      let m = CGPoint(x: g.width / 2, y: g.height / 2), R = g.width / 2 - 2
      let e = { (i: Int, r: CGFloat) -> CGPoint in let a = Double(i) * .pi / 3 - .pi / 2; return CGPoint(x: m.x + r * CGFloat(cos(a)), y: m.y + r * CGFloat(sin(a))) }
      func flaeche(_ p: [CGPoint], _ l: Double) { var q = Path(); q.addLines(p); q.closeSubpath(); let far = Color(misch(f.dunkel, f.hell, l)); c.fill(q, with: .color(far)); c.stroke(q, with: .color(far), lineWidth: 0.7) }
      for i in 0..<6 { let l = [0.95, 0.55, 0.18, 0.05, 0.30, 0.72][i]; flaeche([e(i, R), e(i + 1, R), e(i + 1, R * 0.66)], l); flaeche([e(i, R), e(i, R * 0.66), e(i + 1, R * 0.66)], max(0, l - 0.10)); flaeche([m, e(i, R * 0.66), e(i + 1, R * 0.66)], 0.62 + 0.10 * Double(i % 2)) }
    }
    .overlay { Image(systemName: bild).font(.system(size: gross * 0.27, weight: .bold)).foregroundStyle(Color(RGB(0.20, 0.07, 0.10))) }
    .frame(width: gross, height: gross).shadow(color: Color(f.hell).opacity(neu ? 0.45 : 0.18), radius: neu ? 16 : 10)
  }
}
#endif
