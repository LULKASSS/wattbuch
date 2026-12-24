/* Wattbuch für Apple TV und iPhone. Die Oberfläche zeigt nur den Zustand und schickt Befehle; alles, was eine Fahrt
   ausmacht, rechnet das Fahrwerk im Paket WattbuchKern. */
import SwiftUI
import CoreText
import WattbuchKern

@main struct WattbuchApp: App {
  @State private var modell = Modell()
  /* Schriften der Mac-App (Sora für Zahlen und Namen, Manrope für den Rest), als woff2 mitgeliefert: CoreText liest sie direkt */
  init() {
    for n in ["sora", "manrope"] { if let u = Bundle.main.url(forResource: n, withExtension: "woff2") { CTFontManagerRegisterFontURLs([u] as CFArray, .process, true, nil) } }
  }
  var body: some Scene {
    WindowGroup {
      Wurzel().environment(modell).preferredColorScheme(Modell.faehrt ? .dark : nil)   // das iPhone folgt seiner Einstellung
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
      Farbe.grund.ignoresSafeArea()
      Kulisse(bahn: m.bahn).ignoresSafeArea()
      Weltbild().ignoresSafeArea()
      /* Die Welt ist hell: Hinter der Schrift liegt weiche Pflaume, in der Lobby links, in der Fahrt oben und unten links.
         Die Mitte und rechts unten bleiben frei, dort fährt die Figur. */
      Schleier(fahrt: m.z.phase == .ride || m.z.phase == .count).ignoresSafeArea().allowsHitTesting(false)
      if m.z.phase == .lobby { auswahl.transition(.opacity) } else { FahrtAnsicht().transition(.opacity) }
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

/* Farben aus dem Entwurf. Signalfarben nur mit Bedeutung. */
enum Farbe {
  static let grund = Color(red: 7 / 255, green: 6 / 255, blue: 13 / 255)
  static let tinte = Color(red: 23 / 255, green: 16 / 255, blue: 28 / 255)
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
extension Font {
  /* Die Schriften sind variabel; SwiftUI wählt die Stärke dort nicht selbst, daher über die Namen der Stufen */
  static func sora(_ pt: CGFloat, _ w: Font.Weight = .bold) -> Font {
    let n = w == .semibold ? "Sora-Regular_SemiBold" : w == .medium || w == .regular ? "Sora-Regular" : w == .heavy || w == .black ? "Sora-Regular_ExtraBold" : "Sora-Regular_Bold"
    return .custom(n, fixedSize: pt)
  }
  static func manrope(_ pt: CGFloat, _ w: Font.Weight = .medium) -> Font {
    let n = w == .bold ? "Manrope-Bold" : w == .semibold ? "Manrope-SemiBold" : w == .heavy || w == .black ? "Manrope-ExtraBold" : w == .regular ? "Manrope-Regular" : "Manrope-Medium"
    return .custom(n, fixedSize: pt)
  }
}

extension View {
  /* Große Zahlen und Namen */
  func gross(_ pt: CGFloat) -> some View { font(.sora(pt)).tracking(-pt * 0.035) }
  /* Kleine Beschriftung in Großbuchstaben */
  func schild(_ pt: CGFloat) -> some View { font(.manrope(pt, .semibold)).tracking(pt * 0.18).textCase(.uppercase).foregroundStyle(Farbe.hell) }
}

/* Maß für alle Größen: die Höhe eines 16:9-Bilds, das in die Fläche passt. So stimmt das Bild am Fernseher, am
   iPhone quer und hochkant, ohne dass etwas umbricht. */
func mass(_ s: CGSize) -> CGFloat { min(s.height, s.width * 0.5625) }

/* Kulisse hinter Lobby und Fahrt, bis die 3D-Welt da ist: Abendhimmel und zwei Bergkämme aus dem Höhenprofil der
   gewählten Runde. Dunkel gehalten, damit die Zahlen darüber lesbar bleiben. */
struct Kulisse: View {
  let bahn: Bahn?
  var body: some View {
    Canvas { ctx, size in
      let w = size.width, h = size.height, hor = h * 0.66
      let himmel = Gradient(stops: [.init(color: Farbe.grund, location: 0), .init(color: Color(red: 0.085, green: 0.07, blue: 0.17), location: 0.42),
                                    .init(color: Color(red: 0.25, green: 0.16, blue: 0.25), location: 0.66), .init(color: Farbe.grund, location: 1)])
      ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(himmel, startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
      let mitte = CGPoint(x: w * 0.78, y: hor)
      ctx.fill(Path(ellipseIn: CGRect(x: mitte.x - w * 0.3, y: mitte.y - w * 0.3, width: w * 0.6, height: w * 0.6)),
               with: .radialGradient(Gradient(colors: [Farbe.bernstein.opacity(0.22), .clear]), center: mitte, startRadius: 0, endRadius: w * 0.3))
      guard let e = bahn?.ele, e.count > 1, let lo = e.min(), let hi = e.max() else { return }
      let spanne = max(hi - lo, 30), n = 240
      func kamm(versatz: Double, dehnung: Double, fuss: CGFloat, hoehe: CGFloat) -> Path {
        var p = Path(); p.move(to: CGPoint(x: 0, y: h))
        for k in 0..<n {
          let u = (Double(k) / Double(n - 1) * dehnung + versatz).truncatingRemainder(dividingBy: 1)
          let y = fuss - hoehe * CGFloat((e[Int(u * Double(e.count - 1))] - lo) / spanne)
          p.addLine(to: CGPoint(x: w * CGFloat(k) / CGFloat(n - 1), y: y))
        }
        p.addLine(to: CGPoint(x: w, y: h)); p.closeSubpath(); return p
      }
      ctx.fill(kamm(versatz: 0.37, dehnung: 0.6, fuss: hor + h * 0.02, hoehe: h * 0.2), with: .color(Color(red: 0.15, green: 0.11, blue: 0.22)))
      ctx.fill(kamm(versatz: 0, dehnung: 1, fuss: hor + h * 0.16, hoehe: h * 0.17),
               with: .linearGradient(Gradient(colors: [Color(red: 0.085, green: 0.065, blue: 0.14), Farbe.grund]), startPoint: CGPoint(x: 0, y: hor), endPoint: CGPoint(x: 0, y: h)))
    }
  }
}

/* Weiche Verläufe hinter der Schrift, keine Kästen */
struct Schleier: View {
  let fahrt: Bool
  private let p = Color(red: 0.13, green: 0.045, blue: 0.115)
  var body: some View {
    ZStack {
      ZStack {
        LinearGradient(stops: [.init(color: p.opacity(0.86), location: 0), .init(color: p.opacity(0.62), location: 0.3), .init(color: p.opacity(0), location: 0.72)], startPoint: .leading, endPoint: .trailing)
        LinearGradient(colors: [p.opacity(0), p.opacity(0.72)], startPoint: UnitPoint(x: 0.5, y: 0.66), endPoint: .bottom)
      }.opacity(fahrt ? 0 : 1)
      ZStack {
        LinearGradient(stops: [.init(color: p.opacity(0.74), location: 0), .init(color: p.opacity(0.46), location: 0.2), .init(color: p.opacity(0), location: 0.4)], startPoint: .top, endPoint: .bottom)
        GeometryReader { g in
          EllipticalGradient(stops: [.init(color: p.opacity(0.9), location: 0), .init(color: p.opacity(0.66), location: 0.5), .init(color: p.opacity(0), location: 1)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: g.size.width * 1.5, height: g.size.height * 1.0).position(x: g.size.width * 0.12, y: g.size.height * 0.98)
        }
      }.opacity(fahrt ? 1 : 0)
    }
  }
}
