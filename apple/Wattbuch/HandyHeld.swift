/* Der Held einer Seite und die Bilder dazu (24.12.2026, siehe Kopf von Handy.swift). Eine Karte in der
   Farbe ihrer Stimmung (HandyStimmung.swift) trägt die wichtigste Zahl; darunter stehen feine Striche, je Wert einer: echte Tage, Wochen, Dauern, keine geglättete Deko-Kurve. Ein
   Strich ist hervorgehoben, seine Blase sagt etwas, das nicht schon in der großen Zahl steht; der Finger zieht sie weiter.
   Regeln von Lukas (23.12.2026) gelten weiter: keine Sätze, keine Figuren, keine Kurve doppelt, Grün heißt besser. */
#if os(iOS)
import SwiftUI
import WattbuchKern

/* Ein Bild wächst, sobald man es sieht */
struct Wachst: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var ruhig
  @Binding var p: Double; var dauer = 0.9
  func body(content: Content) -> some View {
    content.onScrollVisibilityChange(threshold: 0.3) { da in
      guard da, p == 0 else { return }; if ruhig { p = 1 } else { withAnimation(.timingCurve(0.22, 0.8, 0.2, 1, duration: dauer).delay(0.05)) { p = 1 } }
    }
  }
}
extension View { func waechst(_ p: Binding<Double>, _ dauer: Double = 0.9) -> some View { modifier(Wachst(p: p, dauer: dauer)) } }

/* ---------- Die Karte ---------- */
struct Held<Rechts: View, Bild: View>: View {
  let name: String; var zahl = "", einheit = ""; var wort = false          // wort: statt einer Zahl steht ein Wort groß da
  var um: Um? = nil; var unter = ""; var wohin: Wohin? = nil
  @ViewBuilder let rechts: Rechts
  @ViewBuilder let bild: Bild
  private var saat: Int { name.unicodeScalars.reduce(3) { ($0 * 31 + Int($1.value)) % 97 } }   // jede Karte hat ihr eigenes Gelände, immer dasselbe
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let w = wohin { NavigationLink(value: w) { kopf.contentShape(Rectangle()) }.buttonStyle(Griff()) } else { kopf }
      bild
    }.padding(INNEN).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Auf.fg)
      .background { Heldgrund(saat: saat) }
  }
  private var kopf: some View {
    HStack(alignment: .top, spacing: 10) {
      VStack(alignment: .leading, spacing: 0) {
        Text(name).font(.s(15, .medium)).foregroundStyle(Auf.fg2).lineLimit(1).minimumScaleFactor(0.8)
        if wort { Text(zahl).font(.breit(34, .semibold)).tracking(-1).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 3).contentTransition(.numericText()) } else { Ziffer(zahl: zahl, einheit: einheit, pt: 52, farbe: Auf.fg, leise: Auf.leise, breit: true).padding(.top, 1) }
        if um != nil || !unter.isEmpty {
          HStack(spacing: 8) { if let um { Heldchip(um: um) }; if !unter.isEmpty { Text(unter).font(.s(14)).foregroundStyle(Auf.fg2).lineLimit(1).minimumScaleFactor(0.8) } }.padding(.top, 4)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      rechts
      if wohin != nil { Image(systemName: "arrow.up.right").font(.s(14, .semibold)).frame(width: 36, height: 36).background(Auf.chip, in: Circle()) }
    }
  }
}
struct Heldchip: View {
  let um: Um
  var body: some View { HStack(spacing: 3) { Image(systemName: um.hoch ? "arrow.up.right" : "arrow.down.right").font(.s(10.5, .bold)); Text(um.text).font(.s(13, .semibold)) }.foregroundStyle(um.gut == true ? Auf.gut : um.gut == false ? Auf.achtung : Auf.fg).padding(.horizontal, 9).frame(height: 24).background(Auf.chip, in: Capsule()).fixedSize() }
}
/* Werte am Fuß der Karte, etwa die Phasen einer Nacht */
struct Heldreihe: View {
  let teile: [(name: String, zahl: String, farbe: Color?)]
  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      ForEach(teile.indices, id: \.self) { i in
        VStack(alignment: .leading, spacing: 2) {
          Text(teile[i].zahl).font(.s(16, .medium)).contentTransition(.numericText())
          HStack(spacing: 5) { if let f = teile[i].farbe { RoundedRectangle(cornerRadius: 2).fill(f).frame(width: 4, height: 11) }; Text(teile[i].name).font(.s(13)).foregroundStyle(Auf.fg2) }
        }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
}

/* ---------- Striche ---------- */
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
struct Striche: View {
  let s: [Strich]; @Binding var wahl: Int?
  var ruhe: Int? = nil                                                     // ohne Finger steht die Blase hier
  var hoch: Double? = nil; var held = true; var breit: CGFloat = 16
  var marken: [Double] = []                                                // waagerechte Linien auf dieser Höhe
  var stellen: [Int]? = nil                                                // der Finger springt nur auf diese, der Rest ist leer
  var blase: ((Int) -> Blase?)? = nil
  @State private var p = 0.0
  var body: some View {
    let n = s.count, i = (wahl ?? ruhe).map { min(max(0, $0), max(0, n - 1)) }, oben: CGFloat = blase == nil ? 6 : 66, hi = max(hoch ?? s.map(\.summe).max() ?? 1, 0.001)
    GeometryReader { g in
      StrichBild(s: s, hoch: hi, an: i, dimmt: wahl != nil, held: held, breit: breit, oben: oben, marken: marken, p: p)
      if n > 0, let i, let b = blase?(i) {
        let w = g.size.width, x = w * (CGFloat(i) + 0.5) / CGFloat(n), punkt = g.size.height - (g.size.height - oben) * CGFloat(min(s[i].summe / hi, 1))
        /* über allem, was sie sonst verdecken würde; ein Faden führt zum Strich */
        let nah = s.indices.filter { abs(w * (CGFloat($0) + 0.5) / CGFloat(n) - min(max(x, 70), w - 70)) < 78 }.map { s[$0].summe }.max() ?? 0, y = g.size.height - (g.size.height - oben) * CGFloat(min(nah / hi, 1))
        if punkt - y > 6 { Rectangle().fill(held ? Color.white.opacity(0.8) : Ton.fg).frame(width: 1, height: punkt - y + 9).position(x: x, y: (punkt + y - 13) / 2).opacity(p > 0.6 ? 1 : 0).allowsHitTesting(false) }
        ZStack(alignment: .topLeading) {
          Color.clear
          Blasenbild(b: b, held: held).alignmentGuide(.leading) { d in -min(max(x - d.width / 2, 0), max(0, w - d.width)) }.alignmentGuide(.top) { d in -max(0, y - d.height - 11) }
        }.opacity(p > 0.6 ? 1 : 0).animation(.easeOut(duration: 0.3), value: p > 0.6).allowsHitTesting(false)
      }
    }
    .abfahren(n, Binding(get: { wahl }, set: { neu in wahl = neu.map { k in stellen?.min { abs($0 - k) < abs($1 - k) } ?? k } }), balken: true).waechst($p)
  }
}
private struct Blasenbild: View {
  let b: Blase, held: Bool
  var body: some View {
    let hell = held ? Auf.tinte : Ton.grund, leise = hell.opacity(0.6)
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Ziffer(zahl: b.zahl, einheit: b.einheit, pt: 18, farbe: hell, leise: leise)
        if let u = b.um { Text(u.text).font(.s(12.5, .semibold)).foregroundStyle(u.gut == true ? Color(red: 0.05, green: 0.45, blue: 0.27) : hell.opacity(0.7)) }
      }
      if !b.unter.isEmpty { Text(b.unter).font(.s(12.5)).foregroundStyle(leise) }
    }.lineLimit(1).padding(.horizontal, 11).padding(.vertical, 7).background(held ? Color.white : Ton.fg, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).fixedSize()
  }
}
private struct StrichBild: View, Animatable {
  let s: [Strich], hoch: Double, an: Int?, dimmt: Bool, held: Bool, breit: CGFloat, oben: CGFloat, marken: [Double]; nonisolated var p: Double
  nonisolated var animatableData: Double { get { p } set { p = newValue } }
  var body: some View {
    Canvas { c, g in
      guard !s.isEmpty else { return }
      let n = s.count, feld = g.width / CGFloat(n), b = max(1.4, min(breit, feld * (n > 40 ? 0.52 : 0.62))), H = g.height - oben, rund = min(b / 2, 4)
      for m in marken { var q = Path(); let y = g.height - H * CGFloat(m / hoch); q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: g.width, y: y)); c.stroke(q, with: .color(held ? Auf.fg.opacity(0.35) : Ton.fg3.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [3, 4])) }
      for (i, x) in s.enumerated() {
        let auf = CGFloat(min(1, max(0, p * 1.5 - Double(i) / Double(n) * 0.5))), mx = feld * (CGFloat(i) + 0.5), h = H * CGFloat(min(x.summe / hoch, 1)) * auf, blass = dimmt && i != an ? 0.45 : 1.0
        guard x.summe > 0 else { c.fill(Path(roundedRect: CGRect(x: mx - b / 2, y: g.height - 2, width: b, height: 2), cornerRadius: 1), with: .color(held ? Auf.fg.opacity(0.22) : Ton.mulde)); continue }
        let r = CGRect(x: mx - b / 2, y: g.height - max(h, 2), width: b, height: max(h, 2)); var k = c; k.clip(to: Path(roundedRect: r, cornerRadius: rund)); var y = g.height
        for (j, t) in x.teile.enumerated() where t.wert > 0 {
          let d = r.height * CGFloat(t.wert / x.summe), q = Path(CGRect(x: r.minX, y: y - d, width: b, height: d + 0.5))
          /* auf dem Helden läuft der unterste Teil zum Fuß hin aus, je höher, desto heller */
          k.fill(q, with: held && j == 0 && x.teile.count < 3 ? .linearGradient(Gradient(colors: [t.farbe.opacity(blass), t.farbe.opacity(blass * 0.5)]), startPoint: CGPoint(x: 0, y: oben + H * 0.25), endPoint: CGPoint(x: 0, y: g.height)) : .color(t.farbe.opacity(blass))); y -= d
        }
      }
      if let i = an { let y = g.height - H * CGFloat(min(s[i].summe / hoch, 1)) * CGFloat(p), x = feld * (CGFloat(i) + 0.5); c.fill(Path(ellipseIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)), with: .color(held ? Auf.fg : Ton.fg)) }
    }
  }
}

/* ---------- Leiste: wo man zwischen wenig und viel steht ---------- */
struct Leiste: View {
  let stufen: Int, stelle: Double; var farbe = Ton.fg; var namen: [String] = []   // stelle 0…1 über alle Stufen, jede gleich breit
  var body: some View {
    let an = min(stufen - 1, max(0, Int(stelle * Double(stufen))))
    VStack(spacing: 7) {
      GeometryReader { g in
        HStack(spacing: 3) { ForEach(0..<stufen, id: \.self) { i in Capsule().fill(i == an ? farbe : Ton.mulde) } }.frame(height: 8).frame(maxHeight: .infinity)
        Circle().fill(Ton.fg).frame(width: 14, height: 14).padding(3).background(Ton.karte, in: Circle()).position(x: min(max(8, g.size.width * CGFloat(stelle)), g.size.width - 8), y: g.size.height / 2)
      }.frame(height: 20)
      if !namen.isEmpty { HStack(spacing: 3) { ForEach(namen.indices, id: \.self) { i in Text(namen[i]).font(.s(12.5, i == an ? .semibold : .regular)).foregroundStyle(i == an ? Ton.fg : Ton.fg2).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) } } }
    }
  }
}

/* ---------- Die letzten zwei Wochen eines Werts vor dem, was üblich ist ---------- */
struct Bandlinie: View {
  @Environment(\.stimmung) private var t
  let werte: [Double?]; var band: (tief: Double, hoch: Double)? = nil; var farbe = Ton.fg
  var body: some View {
    Canvas { c, g in
      let da = werte.compactMap { $0 }; guard da.count > 1, werte.count > 1 else { return }
      let lo = min(da.min()!, band?.tief ?? .infinity), hi = max(da.max()!, band?.hoch ?? -.infinity), sp = max(hi - lo, 0.001)
      let y = { (v: Double) -> CGFloat in 5 + (g.height - 10) * (1 - CGFloat((v - lo) / sp)) }, x = { (i: Int) -> CGFloat in 1 + (g.width - 7) * CGFloat(i) / CGFloat(werte.count - 1) }
      if let b = band { c.fill(Path(roundedRect: CGRect(x: 0, y: y(b.hoch), width: g.width, height: max(3, y(b.tief) - y(b.hoch))), cornerRadius: 6), with: .color(Ton.mulde)) }
      var l = Path(), an = false, x0 = CGFloat(0), x1 = CGFloat(0); for (i, v) in werte.enumerated() { if let v { let q = CGPoint(x: x(i), y: y(v)); if an { l.addLine(to: q) } else { l.move(to: q); an = true; x0 = q.x }; x1 = q.x } }
      var fl = l; fl.addLine(to: CGPoint(x: x1, y: g.height)); fl.addLine(to: CGPoint(x: x0, y: g.height)); fl.closeSubpath()
      c.fill(fl, with: .linearGradient(Gradient(colors: [t.akzent.opacity(0.22), t.akzent.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      c.stroke(l, with: .color(t.akzent), style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round))
      if let i = werte.lastIndex(where: { $0 != nil }), let v = werte[i] { let q = CGPoint(x: x(i), y: y(v)); c.fill(Path(ellipseIn: CGRect(x: q.x - 6, y: q.y - 6, width: 12, height: 12)), with: .color(Ton.karte)); c.fill(Path(ellipseIn: CGRect(x: q.x - 4, y: q.y - 4, width: 8, height: 8)), with: .color(farbe)) }
    }.frame(height: 40).accessibilityHidden(true)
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
/* Das Zeichen einer Fahrt in Listen: der Umriss ihrer Strecke, sonst ihre eigene Leistung, in der Farbe ihrer Härte */
struct Fahrtmarke: View {
  @Environment(Modell.self) private var m
  let f: FahrtKurz; var gross: CGFloat = 44
  var body: some View {
    let r = f.routeId.flatMap { id in m.runden.first { $0.id == id } }, t = Haerte(f).stimmung
    ZStack {
      if let r, r.line.count > 2 { Umriss(line: r.line, farbe: .white).equatable().padding(gross * 0.2) }
      else if f.spur.count > 8 {
        Canvas { c, g in
          let w = stride(from: 0, to: 32, by: 4).map { i in f.spur[i..<min(i + 4, f.spur.count)].reduce(0, +) }, hi = max(w.max() ?? 1, 1), feld = g.width / CGFloat(w.count)
          for (i, v) in w.enumerated() { let h = max(2, g.height * CGFloat(pow(v / hi, 1.6))); c.fill(Path(roundedRect: CGRect(x: feld * CGFloat(i) + feld * 0.2, y: g.height - h, width: feld * 0.6, height: h), cornerRadius: 1), with: .color(.white)) }
        }.padding(gross * 0.27)
      } else { Image(systemName: f.rolle ? "figure.indoor.cycle" : "bicycle").font(.s(gross * 0.36)).foregroundStyle(.white) }
    }.frame(width: gross, height: gross).background { Ausschnitt(t: t, rund: gross * 0.29) }
  }
}
/* Eine Fahrt als Zeile: Zeichen, Name, Tag, rechts wie weit und wie lange. Von hier wächst sie zur Seite auf. */
struct Fahrtzeile: View {
  @Environment(\.bilder) private var bilder
  let f: FahrtKurz; var gross: String? = nil, klein: String? = nil
  var body: some View {
    let zeile = NavigationLink(value: Wohin.bild(f.id)) {
      HStack(spacing: 12) {
        Fahrtmarke(f: f)
        VStack(alignment: .leading, spacing: 1) { Text(f.name).font(.s(16, .medium)); Text("\(Haerte(f).name), \(wann(f.start))" + (f.rolle ? "" : ", draußen")).font(.s(13.5)).minimumScaleFactor(0.8).foregroundStyle(Ton.fg2) }.lineLimit(1)
        Spacer(minLength: 6)
        VStack(alignment: .trailing, spacing: 1) { Ziffer(zahl: gross ?? fmt(f.km, 1), einheit: gross == nil ? "km" : "", pt: 17); Text(klein ?? [zeit(f.zeit), f.avgW.map { "\(fmt($0)) W" }].compactMap { $0 }.joined(separator: ", ")).font(.s(13.5)).foregroundStyle(Ton.fg2) }.lineLimit(1).fixedSize()
      }.padding(.vertical, 7).contentShape(Rectangle())
    }.buttonStyle(Griff())
    if let b = bilder { zeile.matchedTransitionSource(id: f.id, in: b) { $0.background(Ton.karte).clipShape(RoundedRectangle(cornerRadius: RUND, style: .continuous)) } } else { zeile }
  }
}
#endif
