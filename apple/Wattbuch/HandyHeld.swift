/* Der Held einer Seite und die Bilder dazu (24.12.2026, siehe Kopf von Handy.swift). Eine Karte in der
   Farbe ihrer Stimmung (Look.swift) trägt die wichtigste Zahl; darunter stehen feine Striche, je Wert einer: echte Tage, Wochen, Dauern, keine geglättete Deko-Kurve. Ein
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
