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
      Wurzel().environment(modell).preferredColorScheme(.dark)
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
  private var buehne: some View {
    ZStack {
      EckeAnker(ecke: m.ecke).frame(width: 360, height: 144).allowsHitTesting(false)   // liegt unter allem, muss aber im Fenster sein
      Farbe.grund.ignoresSafeArea()
      Kulisse(bahn: m.bahn).ignoresSafeArea()
      Weltbild().ignoresSafeArea()
      /* wie am Mac: zum Rand hin dunkler, in der Fahrt unten ein dunkler Verlauf, damit die Zahlen lesbar bleiben */
      /* Luftperspektive: Was fern liegt (oben im Bild), versinkt im warmen Dunst. Am Mac macht das der Nebel der Welt. */
      LinearGradient(stops: [.init(color: Color(red: 0.66, green: 0.34, blue: 0.40).opacity(0), location: 0), .init(color: Color(red: 0.70, green: 0.36, blue: 0.38).opacity(m.z.phase == .lobby ? 0.5 : 0.3), location: 0.16), .init(color: Color(red: 0.66, green: 0.34, blue: 0.43).opacity(0), location: m.z.phase == .lobby ? 0.62 : 0.4)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
      RadialGradient(colors: [.clear, Farbe.grund.opacity(m.z.phase == .lobby ? 0.6 : 0.25)], center: UnitPoint(x: 0.62, y: 0.5), startRadius: 200, endRadius: 1300).ignoresSafeArea().allowsHitTesting(false)
      LinearGradient(colors: [.clear, Farbe.grund.opacity(0.8)], startPoint: UnitPoint(x: 0.5, y: 0.72), endPoint: .bottom).ignoresSafeArea().opacity(m.z.phase == .lobby ? 0 : 1).allowsHitTesting(false)
      if m.z.phase == .ride { Staub(tempo: m.z.pause ? 0 : m.z.v).ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
      if m.z.phase == .lobby { Lobby().transition(.opacity) } else { FahrtAnsicht().transition(.opacity) }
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

/* Staub im Abendlicht: weiche helle Punkte, die mit dem Tempo auf die Kamera zukommen (am Mac Teilchen in der Welt) */
struct Staub: View {
  let tempo: Double
  private static let korn: [(x: Double, y: Double, r: Double, t: Double)] = (0..<46).map { i in
    func z(_ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }
    return (z(1), z(2), 0.4 + z(3) * 1.6, z(4))
  }
  @State private var weg = 0.0
  @State private var zuletzt = Date()
  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30)) { uhr in
      Canvas { c, g in
        let t = uhr.date.timeIntervalSinceReferenceDate, mitte = CGPoint(x: g.width / 2, y: g.height * 0.42)
        for k in Staub.korn {
          /* jedes Korn läuft von der Mitte nach außen und wird dabei größer, dann beginnt es neu */
          let lauf = (k.t + weg * 0.012 * (0.5 + k.r * 0.4) + t * 0.006).truncatingRemainder(dividingBy: 1), f = 0.08 + lauf * lauf * 1.1
          let x = mitte.x + (k.x - 0.5) * g.width * 2.2 * f, y = mitte.y + (k.y - 0.5) * g.height * 2.2 * f + sin(t * 0.7 + k.t * 20) * 6
          let r = (1.5 + k.r * 5 * lauf) * g.height / 1080, a = sin(lauf * .pi) * 0.5
          c.fill(Path(ellipseIn: CGRect(x: x - r * 3, y: y - r * 3, width: r * 6, height: r * 6)), with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.85, blue: 0.66).opacity(a), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r * 3))
        }
      }
      .onChange(of: uhr.date) { _, jetzt in weg += tempo * min(0.1, jetzt.timeIntervalSince(zuletzt)); zuletzt = jetzt }
    }
  }
}
