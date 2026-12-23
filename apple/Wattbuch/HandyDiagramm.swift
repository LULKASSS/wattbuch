/* Diagramme zum Abfahren: Ein Finger waagerecht über der Kurve zeigt den Wert an der Stelle, senkrecht scrollt die Seite
   weiter. Der Wert steht oben in der Karte, nicht unter dem Finger. Farben: geordnete Stufen sind eine Helligkeitsleiter
   (dunkel bis hell), Signalfarben nur mit Bedeutung. */
#if os(iOS)
import SwiftUI
import UIKit
import WattbuchKern

/* ---------- Finger über der Kurve ---------- */
struct Wischer: UIGestureRecognizerRepresentable {
  let bei: (CGFloat?) -> Void
  final class Wart: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { guard let p = g as? UIPanGestureRecognizer else { return true }; let v = p.velocity(in: p.view); if p.location(in: nil).x - p.translation(in: nil).x < 26 { return false }; return abs(v.x) > abs(v.y) }   // vom Rand her geht es zurück
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy o: UIGestureRecognizer) -> Bool { o is UIPanGestureRecognizer }   // sonst ginge die Seite zurück
  }
  func makeCoordinator(converter: CoordinateSpaceConverter) -> Wart { Wart() }
  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer { let g = UIPanGestureRecognizer(); g.maximumNumberOfTouches = 1; g.delegate = context.coordinator; return g }
  func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
    switch g.state { case .began, .changed: bei(context.converter.localLocation.x); default: bei(nil) }
  }
}
/* Macht aus einem Bild mit n Stützstellen eines zum Abfahren; tippen hält die Stelle fest */
struct Abfahren: ViewModifier {
  let n: Int; @Binding var wahl: Int?; var balken = false; var rechts: CGFloat = 0
  func body(content: Content) -> some View {
    content.overlay {
      GeometryReader { g in
        let b = max(1, g.size.width - rechts), i = { (x: CGFloat) -> Int in balken ? min(n - 1, max(0, Int(x / b * CGFloat(n)))) : min(n - 1, max(0, Int((x / b * CGFloat(n - 1)).rounded()))) }
        Color.clear.contentShape(Rectangle())
          .gesture(Wischer { x in if n > 1 { wahl = x.map(i) } })
          .onTapGesture { p in if n > 1 { let k = i(p.x); wahl = wahl == k ? nil : k } }
      }
    }
    .sensoryFeedback(.selection, trigger: wahl) { _, neu in neu != nil && n <= 120 }
  }
}
extension View { func abfahren(_ n: Int, _ wahl: Binding<Int?>, balken: Bool = false, rechts: CGFloat = 0) -> some View { modifier(Abfahren(n: n, wahl: wahl, balken: balken, rechts: rechts)) } }

/* ---------- Kurven über Tagen oder Sekunden ---------- */
struct Reihe { var werte: [Double?]; var farbe: Color; var breite: CGFloat = 2; var flaeche = false; var punkte = false; var bruecke = false }   // bruecke: über Lücken hinweg verbinden
/* Zwei bis vier runde Zahlen zwischen lo und hi */
func raster(_ lo: Double, _ hi: Double, _ n: Double = 3) -> [Double] {
  let roh = max(hi - lo, 0.0001) / n, p = pow(10, floor(log10(roh))), m = roh / p, st = (m < 1.5 ? 1 : m < 3 ? 2 : m < 7.5 ? 5 : 10) * p
  return Array(stride(from: (lo / st).rounded(.up) * st, through: hi, by: st))
}
/* Zahl am Raster, auf einem Fleck Grundfarbe, damit sie über der Kurve lesbar bleibt */
func rasterZahl(_ c: GraphicsContext, _ t: String, _ y: CGFloat, _ x0: CGFloat = 0) {
  let x = c.resolve(Text(t).font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85))), g = x.measure(in: CGSize(width: 90, height: 20))
  c.fill(Path(roundedRect: CGRect(x: x0 - 3, y: y - 2 - g.height, width: g.width + 6, height: g.height), cornerRadius: 5), with: .color(Ton.grund.opacity(0.72))); c.draw(x, at: CGPoint(x: x0, y: y - 2), anchor: .bottomLeading)
}
/* Läuft links aus dem Bild (dort liegt die Vergangenheit). Mit jetzt endet die Kurve rechts vor dem Rand in einem hellen
   Punkt: heute. Ohne jetzt geht sie von Rand zu Rand, etwa über eine Fahrt. */
struct Diagramm: View {
  var reihen: [Reihe]; var band: [(tief: Double, hoch: Double)?] = []; var marke: (wert: Double, name: String)?
  var unten: [String] = []; var lo: Double?; var hi: Double?; var stellen = 0; var zahl: ((Double) -> String)?; var hell: Range<Int>?
  var zeigeZahlen = true; var jetzt = true
  @Binding var wahl: Int?
  var body: some View {
    let rechts: CGFloat = jetzt ? RAND + 4 : 0
    let n = reihen.map(\.werte.count).max() ?? 0
    VStack(spacing: 6) {
      Canvas { c, g in
        guard n > 1 else { return }
        let da = reihen.flatMap { $0.werte.compactMap { $0 } } + band.compactMap { $0 }.flatMap { [$0.tief, $0.hoch] } + (marke.map { [$0.wert] } ?? [])
        guard let mi = da.min(), let ma = da.max() else { return }
        let luft = max((ma - mi) * 0.1, abs(ma) * 0.01, 0.001), u = lo ?? mi - luft, o = max(hi ?? ma + luft, u + 0.001)
        func x(_ i: Int) -> CGFloat { (g.width - rechts) * CGFloat(i) / CGFloat(n - 1) }
        func y(_ v: Double) -> CGFloat { g.height * (1 - CGFloat((v - u) / (o - u))) }
        if let h = hell { c.fill(Path(CGRect(x: x(h.lowerBound), y: 0, width: max(3, x(h.upperBound) - x(h.lowerBound)), height: g.height)), with: .color(Farbe.fg.opacity(0.13))) }
        if zeigeZahlen {
          for v in raster(u, o) where y(v) > 8 && y(v) < g.height - 1 {
            var q = Path(); q.move(to: CGPoint(x: 0, y: y(v))); q.addLine(to: CGPoint(x: g.width, y: y(v)))
            c.stroke(q, with: .color(Farbe.fg.opacity(0.07)), lineWidth: 1)
          }
        }
        if band.count == n {
          /* der eigene Bereich als ruhige Fläche */
          var stueck: [Int] = []
          func fuelle() {
            if stueck.count > 1 { var f = Path(); f.move(to: CGPoint(x: x(stueck[0]), y: y(band[stueck[0]]!.hoch))); stueck.forEach { f.addLine(to: CGPoint(x: x($0), y: y(band[$0]!.hoch))) }; stueck.reversed().forEach { f.addLine(to: CGPoint(x: x($0), y: y(band[$0]!.tief))) }; f.closeSubpath(); c.fill(f, with: .color(Farbe.fg.opacity(0.09))) }
            stueck = []
          }
          for i in 0..<n where band[i] != nil { stueck.append(i) }
          fuelle()
        }
        for r in reihen {
          var l = Path(), f = Path(), an = false, x0: CGFloat = 0, xl: CGFloat = 0
          func zu() { if an { f.addLine(to: CGPoint(x: xl, y: g.height)); f.addLine(to: CGPoint(x: x0, y: g.height)); f.closeSubpath() } }
          for i in r.werte.indices {
            guard let v = r.werte[i] else { if !r.bruecke { zu(); an = false }; continue }
            let p = CGPoint(x: x(i), y: y(v)); xl = p.x
            if r.punkte { c.fill(Path(ellipseIn: CGRect(x: p.x - r.breite, y: p.y - r.breite, width: 2 * r.breite, height: 2 * r.breite)), with: .color(r.farbe)); continue }
            if an { l.addLine(to: p); f.addLine(to: p) } else { l.move(to: p); f.move(to: p); x0 = p.x; an = true }
          }
          zu()
          if r.punkte { continue }
          if r.flaeche { c.fill(f, with: .linearGradient(Gradient(colors: [r.farbe.opacity(0.34), r.farbe.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height))) }
          c.stroke(l, with: .color(r.farbe), style: StrokeStyle(lineWidth: r.breite, lineCap: .round, lineJoin: .round))
        }
        if let m = marke {
          var q = Path(); q.move(to: CGPoint(x: 0, y: y(m.wert))); q.addLine(to: CGPoint(x: g.width, y: y(m.wert)))
          c.stroke(q, with: .color(Farbe.fg2.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
          c.draw(Text(m.name).font(.manrope(12, .bold)).foregroundStyle(Farbe.fg2), at: CGPoint(x: g.width - RAND, y: y(m.wert) - 3), anchor: .bottomTrailing)
        }
        if zeigeZahlen {
          for v in raster(u, o) where y(v) > 8 && y(v) < g.height - 1 { rasterZahl(c, zahl?(v) ?? fmt(v, stellen), y(v), RAND) }
        }
        if jetzt, wahl == nil, let r = reihen.last(where: { !$0.punkte }), let i = r.werte.lastIndex(where: { $0 != nil }), i >= n - 3 { stern(c, CGPoint(x: x(i), y: y(r.werte[i]!)), 2.4) }
        if let i = wahl, i < n {
          var q = Path(); q.move(to: CGPoint(x: x(i), y: 0)); q.addLine(to: CGPoint(x: x(i), y: g.height)); c.stroke(q, with: .color(Farbe.fg.opacity(0.55)), lineWidth: 1)
          for r in reihen where r.werte.indices.contains(i) { if let v = r.werte[i] {
            c.fill(Path(ellipseIn: CGRect(x: x(i) - 6, y: y(v) - 6, width: 12, height: 12)), with: .color(Ton.grund)); c.fill(Path(ellipseIn: CGRect(x: x(i) - 4, y: y(v) - 4, width: 8, height: 8)), with: .color(r.farbe)) } }
        }
      }
      .abfahren(n, $wahl, rechts: rechts).padding(.horizontal, -RAND)
      if !unten.isEmpty { AchseText(texte: unten) }
    }
  }
}
struct AchseText: View {
  let texte: [String]
  var body: some View {
    HStack(spacing: 0) { ForEach(Array(texte.enumerated()), id: \.offset) { i, t in Text(t).lineLimit(1); if i < texte.count - 1 { Spacer(minLength: 2) } } }
      .font(.manrope(12, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.8))
  }
}
/* Anfang, Mitte und heute unter einer Kurve über Tage */
func tagAchse(_ von: Int, _ bis: Int) -> [String] {
  let m = bis - von > 200 ? "MMM yy" : "d. MMM"; return [tagText(von, m), tagText((von + bis) / 2, m), bis == heuteTag() ? "Heute" : tagText(bis, m)]
}
/* Welche Farbe was ist */
struct Schluessel: View {
  let teile: [(String, Color)]
  var body: some View {
    HStack(spacing: 14) { ForEach(teile, id: \.0) { t in HStack(spacing: 6) { Capsule().fill(t.1).frame(width: 14, height: 4); Text(t.0).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2).lineLimit(1).fixedSize() } } }
  }
}

/* ---------- Säulen aus Teilen ---------- */
struct Saeulen: View {
  let werte: [[Double]], farben: [Color]; var namen: [String] = []; @Binding var wahl: Int?; var marke: Double?
  var body: some View {
    let n = werte.count, hoch = max(werte.map { $0.reduce(0, +) }.max() ?? 1, marke ?? 0, 0.001)
    VStack(spacing: 6) {
      Canvas { c, g in
        guard n > 0 else { return }
        let feld = g.width / CGFloat(n), b = min(24, feld * 0.68)
        for (i, w) in werte.enumerated() {
          let s = w.reduce(0, +); if s <= 0 { c.fill(Path(roundedRect: CGRect(x: feld * (CGFloat(i) + 0.5) - b / 2, y: g.height - 3, width: b, height: 3), cornerRadius: 1.5), with: .color(Farbe.fg.opacity(0.08))); continue }
          var k = c; let h = g.height * CGFloat(s / hoch), r = CGRect(x: feld * (CGFloat(i) + 0.5) - b / 2, y: g.height - h, width: b, height: h)
          k.clip(to: Path(roundedRect: r, cornerRadii: .init(topLeading: 4, topTrailing: 4)))
          var y = g.height
          for (j, v) in w.enumerated() where v > 0 { let t = g.height * CGFloat(v / hoch); k.fill(Path(CGRect(x: r.minX, y: y - t, width: b, height: max(1, t - (b > 7 && y - t > r.minY + 1 ? 2 : 0)))), with: .color(farben[j].opacity(wahl == nil || wahl == i ? 1 : 0.35))); y -= t }
        }
        if let m = marke { var q = Path(); let y = g.height * (1 - CGFloat(m / hoch)); q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: g.width, y: y)); c.stroke(q, with: .color(Farbe.fg2.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])) }
      }
      .abfahren(n, $wahl, balken: true)
      if !namen.isEmpty { AchseText(texte: namen) }
    }
  }
}
/* Ein liegender Balken aus Teilen, etwa eine Nacht */
struct Teilbalken: View {
  let werte: [Double], farben: [Color]; var hoehe: CGFloat = 14
  var body: some View {
    let s = max(werte.reduce(0, +), 0.001)
    GeometryReader { g in
      let n = CGFloat(max(0, werte.filter { $0 > 0 }.count - 1)) * 2
      HStack(spacing: 2) { ForEach(werte.indices, id: \.self) { i in if werte[i] > 0 { RoundedRectangle(cornerRadius: 3).fill(farben[i]).frame(width: max(2, (g.size.width - n) * CGFloat(werte[i] / s))) } } }
    }.frame(height: hoehe).clipShape(Capsule())
  }
}

/* ---------- Ring ---------- */
struct Ring: View {
  let anteil: Double, farbe: Color; var dick: CGFloat = 8
  var body: some View {
    Circle().stroke(Farbe.fg.opacity(0.13), lineWidth: dick)
      .overlay { Circle().trim(from: 0, to: min(max(anteil, 0.01), 1)).stroke(farbe, style: StrokeStyle(lineWidth: dick, lineCap: .round)).rotationEffect(.degrees(-90)) }
      .padding(dick / 2)
  }
}
/* Ein Tag, ein Feld: die letzten Wochen, je mehr Punkte, desto heller */
struct Kalenderbild: View {
  let je: [Int: Double], heute: Int; var wochen = 26; @Binding var wahl: Int?
  static let stufen: [Color] = [Ton.rose.opacity(0.45), Ton.rose, Ton.glut, Farbe.bernstein, Farbe.hell]
  static func farbe(_ p: Double) -> Color { p <= 0 ? Farbe.fg.opacity(0.06) : stufen[p < 25 ? 0 : p < 50 ? 1 : p < 80 ? 2 : p < 120 ? 3 : 4] }
  var body: some View {
    let start = montag(heute) - 7 * (wochen - 1)
    GeometryReader { g in
      let f = g.size.width / CGFloat(wochen)
      Canvas { c, _ in
        for t in start...heute {
          let w = (t - start) / 7, d = wochentag(t), r = CGRect(x: CGFloat(w) * f + 1, y: CGFloat(d) * f + 1, width: f - 2, height: f - 2), p = Path(roundedRect: r, cornerRadius: 2.5)
          c.fill(p, with: .color(Self.farbe(je[t] ?? 0))); if t == wahl { c.stroke(p, with: .color(Farbe.fg), lineWidth: 1.5) }
        }
      }
      .contentShape(Rectangle())
      .onTapGesture { p in let t = start + Int(p.x / f) * 7 + min(6, Int(p.y / f)); wahl = t > heute || wahl == t ? nil : t }
    }
    .aspectRatio(CGFloat(wochen) / 7, contentMode: .fit)
  }
}

/* ---------- Ein Wert als Zeile: links was es ist, in der Mitte wohin es geht, rechts die Zahl ---------- */
struct Wertzeile: View {
  let schild: String, zahl: String; var einheit = ""; var unter = ""; var farbe = Farbe.fg; var spur: [Double] = []
  /* Die kleine Kurve nutzt ihre Höhe aus, zeigt aber keine Schwankung unter einem Achtel des Werts als Gebirge */
  private var gespreizt: [Double] { let lo = spur.min() ?? 0, hi = spur.max() ?? 1, sp = max(hi - lo, abs(lo + hi) / 2 * 0.12, 0.001), m = (lo + hi - sp) / 2; return spur.map { ($0 - m) / sp } }
  var body: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 2) {
        Text(schild).font(.manrope(17, .semibold)).lineLimit(1)
        if !unter.isEmpty { Text(unter).font(.manrope(13.5)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.75) }
      }.frame(maxWidth: .infinity, alignment: .leading)
      if spur.count > 1 { Canvas { c, g in
        let v = gespreizt, f = (g.width - 6) / CGFloat(v.count - 1); var l = Path()
        func q(_ i: Int) -> CGPoint { CGPoint(x: f * CGFloat(i), y: 5 + (g.height - 10) * CGFloat(1 - v[i])) }
        for i in v.indices { if i == 0 { l.move(to: q(0)) } else { l.addLine(to: q(i)) } }
        c.stroke(l, with: .linearGradient(Gradient(colors: [Farbe.hell.opacity(0.12), Farbe.hell.opacity(0.9)]), startPoint: .zero, endPoint: CGPoint(x: g.width, y: 0)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        let e = q(v.count - 1); c.fill(Path(ellipseIn: CGRect(x: e.x - 3, y: e.y - 3, width: 6, height: 6)), with: .color(Farbe.fg))
      }.frame(width: 78, height: 36) }
      HStack(alignment: .firstTextBaseline, spacing: 3) { Text(zahl).gross(27).foregroundStyle(farbe); if !einheit.isEmpty { Text(einheit).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) } }.lineLimit(1).minimumScaleFactor(0.6).frame(width: 104, alignment: .trailing)
    }.padding(.vertical, 13).contentShape(Rectangle())
  }
}
/* +4, −3 mit Farbe nach Bedeutung (gutHoch nil = ohne Wertung) */
func wandel(_ d: Double, _ stellen: Int = 0) -> String { (d > 0 ? "+" : d < 0 ? "−" : "±") + fmt(abs(d), stellen) }
#endif
