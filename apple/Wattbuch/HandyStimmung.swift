/* Stimmung (24.12.2026, Lukas: nach dem Entschlacken „iwi jetzt zu schlicht, ein bisschen noch“). Der Held bekommt Licht von
   rechts oben und Höhenlinien wie auf einer Karte. Vier Farben von leicht nach hart: Nacht, Tanne, Ocker, Glut. An einer Fahrt
   heißt die Farbe, wie hart sie war, und das Wort steht dabei; an einer Strecke, wie bergig sie ist. Sonst gehört sie zum
   Thema: Körper Nacht, Heute und Saison Tanne, Analyse Glut. */
#if os(iOS)
import SwiftUI
import WattbuchKern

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
  var saat = 1, linien = true
  @State private var auf = false
  var body: some View {
    LinearGradient(stops: [.init(color: t.oben, location: 0), .init(color: t.mitte, location: 0.52), .init(color: t.unten, location: 1)], startPoint: .top, endPoint: .bottom)
      .overlay {
        /* das Licht geht einmal auf und bleibt dann stehen */
        RadialGradient(colors: [t.licht.opacity(0.42), t.licht.opacity(0.13), .clear], center: .topTrailing, startRadius: 0, endRadius: 290).scaleEffect(auf ? 1 : 0.5, anchor: .topTrailing).opacity(auf ? 1 : 0)
      }
      .overlay {
        if linien {
          Hoehenlinien(saat: saat).equatable().padding(-26)
            .visualEffect { v, g in v.offset(y: min(26, max(-26, -g.frame(in: .scrollView).minY * 0.055 + 8))) }   // beim Scrollen eine Spur langsamer als die Karte
            .mask(LinearGradient(stops: [.init(color: .black.opacity(0.15), location: 0), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.9), location: 0.35), .init(color: .clear, location: 0.8)], startPoint: .top, endPoint: .bottom))
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: RUND, style: .continuous))
      .onAppear { if ruhig { auf = true } else { withAnimation(.easeOut(duration: 1.3)) { auf = true } } }
  }
}

/* Höhenlinien eines erfundenen Geländes; jede vierte ist kräftiger, wie auf der Karte. saat würfelt das Gelände. */
struct Hoehenlinien: View, Equatable {
  let saat: Int; var farbe = Color.white; var kraft = 0.15
  var body: some View {
    Canvas { c, g in
      let nx = max(8, Int(g.width / 7)), ny = max(8, Int(g.height / 7)), dx = g.width / CGFloat(nx), dy = g.height / CGFloat(ny), q = Double(saat)
      let h = { (x: Double, y: Double) -> Double in
        sin(x * 1.1 + q * 1.7) * cos(y * 0.9 - q * 0.8) + 0.55 * sin(x * 1.9 - y * 1.4 + q * 2.3) + 0.32 * cos(x * 0.7 + y * 2.7 + q) + 0.16 * sin(x * 4.1 + y * 3.3 - q)
      }
      let w = (0...ny).map { j in (0...nx).map { i in h(Double(CGFloat(i) * dx) / 95, Double(CGFloat(j) * dy) / 95) } }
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
      c.stroke(fein, with: .color(farbe.opacity(kraft)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
      c.stroke(stark, with: .color(farbe.opacity(kraft * 1.9)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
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
#endif
