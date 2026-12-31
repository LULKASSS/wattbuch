/* Wattbuch für Apple TV und iPhone. Die Oberfläche zeigt nur den Zustand und schickt Befehle; alles, was eine Fahrt
   ausmacht, rechnet das Fahrwerk im Paket WattbuchKern. */
import SwiftUI
import WattbuchKern

@main struct WattbuchApp: App {
  @State private var modell = Modell()
  var body: some Scene {
    WindowGroup {
      Wurzel().environment(modell)   // hell und dunkel nach dem Gerät
    }
  }
}

struct Wurzel: View {
  @Environment(Modell.self) private var m
  var body: some View {
    #if os(iOS)
    if Modell.faehrt { buehne } else { Handy() }
    #else
    buehne
    #endif
  }
  @ViewBuilder private var auswahl: some View {
    #if os(tvOS)
    Fernseher()
    #else
    Lobby()
    #endif
  }
  private var buehne: some View {
    ZStack {
      EckeAnker(ecke: m.ecke).frame(width: 360, height: 144).allowsHitTesting(false)   // liegt unter allem, muss aber im Fenster sein
      Weltbild().ignoresSafeArea()   // bis sie steht, liegt die Kulisse darüber
      if m.z.phase == .lobby { auswahl.transition(.opacity) } else { FahrtAnsicht().environment(\.colorScheme, .dark).transition(.opacity) }   // Tafeln aus dunklem Glas, bei jeder Tageszeit
      Einblendungen()
      #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-eckeoben") { EckeAnker(ecke: m.ecke).frame(width: 720, height: 288).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).allowsHitTesting(false) }   // Videoschicht sichtbar, zum Prüfen
      #endif
      #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-eckebild") {   // die Ecke zum Ansehen, wo es kein Bild-in-Bild gibt
        EckeBild(z: m.z, name: m.titel).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(60)
      }
      #endif
    }
    .animation(.easeInOut(duration: 0.5), value: m.z.phase)
    .foregroundStyle(Farbe.fg)
    .monospacedDigit()
  }
}

/* Farben der Fahrt: Sie liegt auf der hellen Welt, deshalb in hell und dunkel gleich, weiß auf dunklem Glas wie in der
   Mac-App. Signalfarben nur mit Bedeutung. Alles andere steht in Look.swift. */
enum Farbe {
  private static func f(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
  static let grund = f(9, 20, 22), tinte = Auf.tinte, fg = Color.white, fg2 = Color.white.opacity(0.78)
  static let gut = f(111, 227, 161), bernstein = f(255, 184, 77), rot = f(255, 122, 104), kuehl = f(143, 208, 245), hell = f(255, 222, 170)
  static let linie = Color.white.opacity(0.16), glas = f(9, 20, 22).opacity(0.74)
}

extension View {
  /* Große Zahlen und Namen */
  func gross(_ pt: CGFloat) -> some View { font(.breit(pt, .bold)).tracking(-pt * 0.04) }
  /* Kleine Beschriftung */
  func schild(_ pt: CGFloat) -> some View { font(.s(pt * 1.2, .medium)).foregroundStyle(Farbe.fg2) }
}

/* Maß für alle Größen: die Höhe eines 16:9-Bilds, das in die Fläche passt. So stimmt das Bild am Fernseher, am
   iPhone quer und hochkant, ohne dass etwas umbricht. */
func mass(_ s: CGSize) -> CGFloat { min(s.height, s.width * 0.5625) }

/* Kulisse, bis die 3D-Welt da ist: Himmel, Wolken und Hügel in den Farben der Welt, gemalt und sofort da. Die Welt baut sich
   dahinter und kommt weich hervor, so ist der Start nie leer (Wunsch von Lukas, 31.12.2026). Die Wolken ziehen langsam. */
struct Kulisse: View {
  fileprivate static func f(_ h: UInt32) -> Color { Color(red: Double((h >> 16) & 255) / 255, green: Double((h >> 8) & 255) / 255, blue: Double(h & 255) / 255) }
  fileprivate static let wolken = LinearGradient(colors: [f(0xFFFCF5), f(0xF0E4DA)], startPoint: .top, endPoint: .bottom)
  @State private var zug = false
  var body: some View {
    GeometryReader { g in
      let b = g.size.width, h = g.size.height
      ZStack(alignment: .topLeading) {
        LinearGradient(stops: [.init(color: Kulisse.f(0x4C9EEA), location: 0), .init(color: Kulisse.f(0x9AD2F4), location: 0.30), .init(color: Kulisse.f(0xFFE9C6), location: 0.62)], startPoint: .top, endPoint: .bottom)
        RadialGradient(colors: [Kulisse.f(0xFFE2AC).opacity(0.9), Kulisse.f(0xFFE2AC).opacity(0.35), .clear], center: UnitPoint(x: 0.2, y: 0.6), startRadius: 0, endRadius: b * 0.24)
        Wolkenturm().frame(width: b * 0.34, height: h * 0.40).offset(x: b * 0.60 + (zug ? b * 0.006 : 0), y: h * 0.25)
        ForEach(0..<3, id: \.self) { i in Wolke().frame(width: b * [0.14, 0.09, 0.08][i], height: b * [0.048, 0.032, 0.028][i]).offset(x: b * [0.30, 0.50, 0.915][i] + (zug ? b * 0.02 : 0), y: h * [0.17, 0.33, 0.20][i]) }
        huegel(0xD3DBBE, 0xA9CBA6, 0.60, 0.050, 2.1, 0.4, h)
        huegel(0x93C68E, 0x73AE7E, 0.68, 0.045, 1.5, 2.2, h)
        huegel(0xB9D67E, 0x86B866, 0.78, 0.050, 1.0, 4.4, h)
      }
    }
    .onAppear { withAnimation(.linear(duration: 12)) { zug = true } }
  }
  private func huegel(_ oben: UInt32, _ unten: UInt32, _ y: CGFloat, _ hub: CGFloat, _ wellen: CGFloat, _ ab: CGFloat, _ h: CGFloat) -> some View {
    Huegelzug(y: y, hub: hub, wellen: wellen, ab: ab).fill(LinearGradient(colors: [Kulisse.f(oben), Kulisse.f(unten)], startPoint: UnitPoint(x: 0.5, y: y - hub), endPoint: .bottom))
  }
}
private struct Huegelzug: Shape {
  let y: CGFloat, hub: CGFloat, wellen: CGFloat, ab: CGFloat
  func path(in r: CGRect) -> Path {
    var p = Path(); p.move(to: CGPoint(x: 0, y: r.height))
    for i in 0...80 { let x = CGFloat(i) / 80, w = sin(x * wellen * 2 * .pi + ab) * 0.7 + sin(x * wellen * 4.3 * .pi + ab * 1.7) * 0.3; p.addLine(to: CGPoint(x: x * r.width, y: r.height * (y - hub * w))) }
    p.addLine(to: CGPoint(x: r.width, y: r.height)); p.closeSubpath(); return p
  }
}
private struct Wolke: View {
  var body: some View {
    GeometryReader { g in let b = g.size.width, h = g.size.height
      Path { p in for (x, y, r) in [(0.16, 0.74, 0.26), (0.34, 0.52, 0.42), (0.56, 0.46, 0.46), (0.76, 0.62, 0.36), (0.90, 0.78, 0.22)] as [(CGFloat, CGFloat, CGFloat)] { p.addEllipse(in: CGRect(x: b * x - h * r, y: h * (y - r), width: 2 * h * r, height: 2 * h * r)) }; p.addRoundedRect(in: CGRect(x: b * 0.14, y: h * 0.62, width: b * 0.78, height: h * 0.38), cornerSize: CGSize(width: h * 0.19, height: h * 0.19)) }
        .fill(Kulisse.wolken).compositingGroup().opacity(0.95)
    }
  }
}
/* Ein Wolkenberg wie die über den Bergen der Welt: Sein Fuß steckt hinter den Hügeln und verliert sich im warmen Dunst */
private struct Wolkenturm: View {
  var body: some View {
    GeometryReader { g in let b = g.size.width, h = g.size.height
      ballen([(0.10, 0.88, 0.13), (0.22, 0.72, 0.17), (0.34, 0.56, 0.18), (0.44, 0.36, 0.18), (0.55, 0.20, 0.17), (0.66, 0.31, 0.17), (0.73, 0.50, 0.19), (0.84, 0.66, 0.17), (0.94, 0.84, 0.13), (0.50, 0.66, 0.30), (0.30, 0.86, 0.20), (0.70, 0.80, 0.24)], b, h)
        .fill(LinearGradient(colors: [Kulisse.f(0xFFFCF5), Kulisse.f(0xFFF3E2), Kulisse.f(0xFFE9CC)], startPoint: .top, endPoint: .bottom))
      ballen([(0.40, 0.70, 0.15), (0.53, 0.52, 0.16), (0.66, 0.66, 0.16), (0.27, 0.90, 0.13), (0.79, 0.88, 0.14)], b, h)
        .fill(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0)], startPoint: UnitPoint(x: 0.5, y: 0.1), endPoint: UnitPoint(x: 0.5, y: 0.75)))
    }.compositingGroup().opacity(0.94)
  }
  /* x und y als Anteil der Fläche, r als Anteil der Höhe */
  private func ballen(_ l: [(CGFloat, CGFloat, CGFloat)], _ b: CGFloat, _ h: CGFloat) -> Path {
    Path { p in for (x, y, r) in l { p.addEllipse(in: CGRect(x: b * x - h * r, y: h * (y - r), width: 2 * h * r, height: 2 * h * r)) } }
  }
}
