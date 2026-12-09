/* Wattbuch für Apple TV und iPhone. Die Oberfläche zeigt nur den Zustand und schickt Befehle; alles, was eine Fahrt
   ausmacht, rechnet das Fahrwerk im Paket WattbuchKern. */
import SwiftUI

@main struct WattbuchApp: App {
  @State private var modell = Modell()
  var body: some Scene {
    WindowGroup {
      Wurzel().environment(modell).preferredColorScheme(.dark)
    }
  }
}

struct Wurzel: View {
  @Environment(Modell.self) private var m
  var body: some View {
    ZStack {
      Farbe.grund.ignoresSafeArea()
      EckeAnker(ecke: m.ecke).frame(width: 320, height: 180).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).allowsHitTesting(false)
      if m.z.phase == .lobby { Lobby().transition(.opacity) } else { FahrtAnsicht().transition(.opacity) }
      Einblendungen()
    }
    .animation(.easeInOut(duration: 0.5), value: m.z.phase)
    .foregroundStyle(Farbe.fg)
    .monospacedDigit()
  }
}

/* Farben aus dem Entwurf. Signalfarben nur mit Bedeutung. */
enum Farbe {
  static let grund = Color(red: 7 / 255, green: 6 / 255, blue: 13 / 255)
  static let fg = Color(red: 246 / 255, green: 240 / 255, blue: 230 / 255)
  static let fg2 = Color(red: 207 / 255, green: 198 / 255, blue: 210 / 255)
  static let bernstein = Color(red: 243 / 255, green: 181 / 255, blue: 107 / 255)
  static let hell = Color(red: 248 / 255, green: 217 / 255, blue: 168 / 255)
  static let gut = Color(red: 143 / 255, green: 217 / 255, blue: 176 / 255)
  static let rot = Color(red: 242 / 255, green: 160 / 255, blue: 147 / 255)
  static let kuehl = Color(red: 169 / 255, green: 212 / 255, blue: 245 / 255)
  static let linie = Color(red: 246 / 255, green: 240 / 255, blue: 230 / 255).opacity(0.16)
  static let glas = Color(red: 16 / 255, green: 11 / 255, blue: 26 / 255).opacity(0.58)
}
extension View {
  /* Große Zahlen und Namen */
  func gross(_ pt: CGFloat) -> some View { font(.system(size: pt, weight: .bold, design: .default)).tracking(-pt * 0.035) }
  /* Kleine Beschriftung in Großbuchstaben */
  func schild(_ pt: CGFloat) -> some View { font(.system(size: pt, weight: .semibold)).tracking(pt * 0.18).textCase(.uppercase).foregroundStyle(Farbe.hell) }
}

/* Maß für alle Größen: die Höhe eines 16:9-Bilds, das in die Fläche passt. So stimmt das Bild am Fernseher, am
   iPhone quer und hochkant, ohne dass etwas umbricht. */
func mass(_ s: CGSize) -> CGFloat { min(s.height, s.width * 0.5625) }
