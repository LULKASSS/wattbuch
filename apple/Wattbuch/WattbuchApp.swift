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
      Kulisse().ignoresSafeArea()
      Weltbild().ignoresSafeArea()
      if m.z.phase == .lobby { auswahl.transition(.opacity) } else { FahrtAnsicht().environment(\.colorScheme, .dark).transition(.opacity) }   // Tafeln aus dunklem Glas, bei jeder Tageszeit
      Einblendungen()
      #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-eckeoben") { EckeAnker(ecke: m.ecke).frame(width: 720, height: 288).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).allowsHitTesting(false) }   // Videoschicht sichtbar, zum Prüfen
      #endif
      #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-eckebild") {   // die Ecke zum Ansehen, wo es kein Bild-in-Bild gibt
        EckeBild(z: m.z, name: m.titel, bahn: m.bahn).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(60)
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

/* Kulisse, bis die 3D-Welt da ist: ein heller Himmel, nichts weiter. Sie steht nur beim Start kurz da. */
struct Kulisse: View {
  var body: some View { LinearGradient(stops: [.init(color: Color(red: 0.42, green: 0.68, blue: 0.86), location: 0), .init(color: Color(red: 0.80, green: 0.89, blue: 0.90), location: 0.6), .init(color: Color(red: 0.60, green: 0.74, blue: 0.52), location: 0.62), .init(color: Color(red: 0.38, green: 0.56, blue: 0.36), location: 1)], startPoint: .top, endPoint: .bottom) }
}
