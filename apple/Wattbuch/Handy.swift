/* Das iPhone fährt nicht (Wunsch von Lukas, 10.12.2026). Es ist der Ort für alles um die Fahrt herum (Wunsch von Lukas,
   13.12.2026) und seit dem 22.12.2026 das Werkzeug zum Auswerten: alle Fahrten, dazu die Tageswerte von Garmin. Fünf
   Seiten: Heute, Analyse, Körper, Fahrten, Profil. Gefahren wird am Apple TV; was dort gefahren wurde, kommt über iCloud.
   Aussehen seit dem 24.12.2026 (Lukas schickte ein Video, in dem ein Dashboard „entschlackt“ wird). Die Regeln daraus:
   - Neutraler Grund, Kacheln darauf, hell und dunkel wie das iPhone eingestellt ist. Kein Lila.
   - Eine Karte je Seite mit Verlauf: der Held mit der wichtigsten Zahl und ihrem Bild (HandyHeld.swift). Seine Farbe sagt,
     worum es geht, an einer Fahrt, wie hart sie war (HandyStimmung.swift); dieselben Farben tragen die Zeichen der Fahrten.
   - Ein Maß für alles: RAND außen, SPALT zwischen Kacheln, INNEN in ihnen. Jeder Wert hat seinen eigenen Platz.
   - Eine Schrift in wenigen Größen (Font.s, Ziffer). Nachkommastellen und Einheiten treten zurück.
   - Keine Zahl steht zweimal auf einer Seite. Knöpfe sagen, was sie tun („74,4 kg übernehmen“).
   Diese Datei: der Rahmen und die Bausteine, die Seiten liegen in Handy*.swift. */
#if os(iOS)
import SwiftUI
import WattbuchKern

/* Wohin man von einer Seite aus hineingehen kann */
enum Wohin: Hashable { case fahrt(String), bild(String), strecke(String), saison, mess(Messart), bereit, belastung, kurve, umfang, intensitaet }

struct Handy: View {
  @Environment(Modell.self) private var m
  @Environment(\.scenePhase) private var lage
  @State private var seite = Handy.start
  /* -seite 0…4 öffnet eine Seite direkt (nur zum Ansehen im Simulator) */
  private static var start: Int { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-seite").flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } ?? 0 }
  /* -weg kurve|belastung|umfang|intensitaet|bereit|hrv|schlaf|… geht gleich hinein */
  static var weg: [Wohin] {
    let a = ProcessInfo.processInfo.arguments; guard let i = a.firstIndex(of: "-weg"), a.indices.contains(i + 1) else { return [] }
    switch a[i + 1] { case "kurve": return [.kurve]; case "belastung": return [.belastung]; case "umfang": return [.umfang]; case "intensitaet": return [.intensitaet]; case "bereit": return [.bereit]; case "saison": return [.saison]; case let x where x.hasPrefix("strecke:"): return [.strecke(String(x.dropFirst(8)))]; case let x: return [Messart(rawValue: x).map { .mess($0) } ?? .fahrt(x)] }
  }
  var body: some View {
    TabView(selection: $seite) {
      Tab("Heute", systemImage: "sun.horizon.fill", value: 0) { Seite { HeuteSeite(seite: $seite) } }
      Tab("Analyse", systemImage: "chart.line.uptrend.xyaxis", value: 1) { Seite { AnalyseSeite() }.environment(\.stimmung, .glut) }
      Tab("Körper", systemImage: "heart.fill", value: 2) { Seite { KoerperSeite() }.environment(\.stimmung, .nacht) }
      Tab("Fahrten", systemImage: "bicycle", value: 3) { Seite { FahrtenSeite() } }
      Tab("Profil", systemImage: "slider.horizontal.3", value: 4) { Seite { ProfilSeite() } }
    }
    .tint(Ton.fg).foregroundStyle(Ton.fg).monospacedDigit().sensoryFeedback(.selection, trigger: seite)
    .overlay(alignment: .top) {
      if let e = m.hinweis {
        VStack(spacing: 2) { if let k = e.kopf { Text(k).font(.s(13)).foregroundStyle(Ton.fg2) }; Text(e.text).font(.s(16, .semibold)) }
          .padding(.horizontal, 22).padding(.vertical, 12).glassEffect(.regular, in: Capsule())
          .padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.easeOut(duration: 0.3), value: m.hinweis)
    .onChange(of: lage) { _, neu in if neu == .active { m.rechnePlan(); m.werteAus(); m.gleicheAb(); m.garmin.hole(); m.health.hole() } }   // beim Öffnen nachsehen, was der Fernseher gebracht hat
  }
}

/* Farben des iPhones, je einmal für hell und dunkel. Grün heißt überall besser, Bernstein aufpassen, Rot zu viel. */
enum Ton {
  static func zwei(_ hell: UInt32, _ dunkel: UInt32) -> Color {
    func u(_ h: UInt32) -> UIColor { UIColor(red: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    let a = u(hell), b = u(dunkel); return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? b : a })
  }
  static let grund = zwei(0xF1F2F0, 0x0A0B0B), karte = zwei(0xFFFFFF, 0x171918), mulde = zwei(0xEAECE9, 0x282B2A)
  static let fg = zwei(0x101413, 0xF0F3F1), fg2 = zwei(0x565E5B, 0xA6ADAA), fg3 = zwei(0x6E7673, 0x878F8C), linie = zwei(0xE6E8E5, 0x2A2D2C)
  static let gut = zwei(0x137A4B, 0x63D39E), achtung = zwei(0xA85B08, 0xF2B163), rot = zwei(0xC4342F, 0xF47C74)
  static let heute = zwei(0xE8902A, 0xF2B163)                          // Bernstein als Fläche: hier ist heute
  /* geordnet von leicht nach hart; auf Farbfehlsichtigkeit geprüft, stehen immer mit Namen */
  static let zonen: [Color] = [zwei(0xA3ACA9, 0x7D8683), zwei(0x3D8FCF, 0x4797DA), zwei(0x2C9C6A, 0x2FA06D), zwei(0xE3A72A, 0xD09A28), zwei(0xD9541C, 0xD65A28), zwei(0x8F1D45, 0xB0356A)]
}
/* Farben auf dem Helden, in hell und dunkel gleich; Schrift soll mindestens 4,5 : 1 haben */
enum Auf {
  static let fg = Color.white, fg2 = Color.white.opacity(0.8), leise = Color.white.opacity(0.52), blass = Color.white.opacity(0.30), chip = Color.white.opacity(0.15)
  static let gut = Color(red: 0.61, green: 0.96, blue: 0.76), achtung = Color(red: 1, green: 0.77, blue: 0.45), tinte = Color(red: 0.06, green: 0.08, blue: 0.075)
}
extension Font {
  static func s(_ pt: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: pt, weight: w) }
  static func breit(_ pt: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: pt, weight: w).width(.expanded) }   // dieselbe Schrift, breit gestellt: Seitentitel und die Zahl des Helden
}
/* Rand der Seite, Abstand zwischen Kacheln, Luft in einer Kachel, ihre Rundung */
let RAND: CGFloat = 14, SPALT: CGFloat = 8, INNEN: CGFloat = 16, RUND: CGFloat = 22

extension EnvironmentValues { @Entry var bilder: Namespace.ID? = nil }

/* Jede der fünf Seiten: eigener Stapel zum Hineingehen, zum Auffrischen ziehen */
struct Seite<Inhalt: View>: View {
  @Environment(Modell.self) private var m
  @ViewBuilder let inhalt: Inhalt
  @State private var weg = Handy.weg
  @Namespace private var bilder
  var body: some View {
    NavigationStack(path: $weg) {
      ScrollView { inhalt }.scrollIndicators(.hidden)
      .refreshable { m.gleicheAb(); m.holeRouten(sofort: true); m.garmin.hole(sofort: true); m.health.hole(sofort: true); try? await Task.sleep(for: .seconds(1.2)) }
      .modifier(Obenrand()).background(Ton.grund.ignoresSafeArea())
      .navigationDestination(for: Wohin.self) { w in
        switch w {
        case let .fahrt(id): FahrtSeite(id: id)
        case let .bild(id): FahrtSeite(id: id).navigationTransition(.zoom(sourceID: id, in: bilder))
        case let .strecke(id): StreckeSeite(id: id)
        case .saison: SaisonSeite().environment(\.stimmung, .tanne)
        case let .mess(a): MesswertSeite(a: a).environment(\.stimmung, .nacht)
        case .bereit: BereitSeite().environment(\.stimmung, .nacht)
        case .belastung: BelastungSeite().environment(\.stimmung, .glut)
        case .kurve: KurveSeite().environment(\.stimmung, .glut)
        case .umfang: UmfangSeite().environment(\.stimmung, .glut)
        case .intensitaet: IntensitaetSeite()
        }
      }
      .toolbar(.hidden, for: .navigationBar)
    }.environment(\.bilder, bilder)
  }
}
/* Ist der Kopf oben weggescrollt, bekommt die Statusleiste einen Schleier, damit nichts durch sie hindurchläuft */
private struct Obenrand: ViewModifier {
  @State private var weit = false
  func body(content: Content) -> some View {
    content.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, n in weit = n }
      .overlay(alignment: .top) {
        LinearGradient(stops: [.init(color: Ton.grund, location: 0.62), .init(color: Ton.grund.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 74).ignoresSafeArea()
          .opacity(weit ? 1 : 0).animation(.easeOut(duration: 0.25), value: weit).allowsHitTesting(false).frame(height: 0, alignment: .top)
      }
  }
}
/* -runter <Punkte> zeigt eine Seite weiter unten (nur zum Ansehen im Simulator) */
#if DEBUG
private let runter: CGFloat = { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-runter").flatMap { a.indices.contains($0 + 1) ? Double(a[$0 + 1]) : nil }.map { CGFloat($0) } ?? 0 }()
#else
private let runter: CGFloat = 0
#endif
/* Aufbau aller Seiten: oben der Kopf, darunter die Kacheln, alle im selben Abstand */
struct Blatt<Kopf: View, Inhalt: View>: View {
  @ViewBuilder let kopf: Kopf
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    VStack(spacing: SPALT) { kopf.padding(.horizontal, 6).padding(.bottom, 6); inhalt }
      .padding(.horizontal, RAND).padding(.top, 6).padding(.bottom, 28).frame(maxWidth: 680).frame(maxWidth: .infinity).padding(.top, -runter)
  }
}
/* Die Überschrift einer Seite: klein worum es geht, groß was Sache ist */
struct Titel: View {
  var klein = ""; let text: String; var unter = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      if !klein.isEmpty { Text(klein).font(.s(14)).foregroundStyle(Ton.fg2).lineLimit(1) }
      Text(text).font(.breit(27, .bold)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.6)
      if !unter.isEmpty { Text(unter).font(.s(16)).foregroundStyle(Ton.fg2).lineLimit(1) }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
/* Eine Seite, in die man hineingegangen ist: Der Zurück-Knopf bleibt beim Scrollen stehen (die Leiste des Systems ist weg) */
struct Unterseite<Inhalt: View>: View {
  @Environment(\.dismiss) private var zurueck
  var klein = ""; let titel: String
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    ScrollView {
      Blatt { VStack(alignment: .leading, spacing: 0) { Text(titel).font(.breit(18.5, .bold)).tracking(-0.3).lineLimit(1).minimumScaleFactor(0.7); if !klein.isEmpty { Text(klein).font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1) } }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.leading, 50) } inhalt: { inhalt }
    }.scrollIndicators(.hidden)
      .modifier(Obenrand()).background(Ton.grund.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar).foregroundStyle(Ton.fg)
      .overlay(alignment: .topLeading) {
        Button { zurueck() } label: { Image(systemName: "chevron.left").font(.s(17, .semibold)).frame(width: 44, height: 44).contentShape(Circle()) }
          .buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle()).padding(.leading, RAND).padding(.top, 6).accessibilityLabel("Zurück")
      }
  }
}

/* ---------- Bausteine ---------- */
/* Alles zum Antippen gibt unter dem Finger nach */
struct Griff: ButtonStyle {
  func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.98 : 1).opacity(c.isPressed ? 0.8 : 1).animation(c.isPressed ? .easeOut(duration: 0.08) : .spring(duration: 0.35, bounce: 0.3), value: c.isPressed) }
}
/* Eine Kachel gehört einem Thema; mit wohin führt sie hinein */
struct Kachel<Inhalt: View>: View {
  var wohin: Wohin? = nil
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    let form = RoundedRectangle(cornerRadius: RUND, style: .continuous)
    let k = inhalt.padding(INNEN).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Ton.karte, in: form).contentShape(form)
    if let w = wohin { NavigationLink(value: w) { k }.buttonStyle(Griff()) } else { k }
  }
}
/* Kacheln nebeneinander, gleich hoch */
struct Paar<Inhalt: View>: View { @ViewBuilder let inhalt: Inhalt; var body: some View { HStack(alignment: .top, spacing: SPALT) { inhalt }.fixedSize(horizontal: false, vertical: true) } }
/* Beliebig viele kleine Kacheln zu zweit */
struct Raster<D: Identifiable, V: View>: View {
  let daten: [D]; @ViewBuilder let bild: (D) -> V
  var body: some View { ForEach(Array(stride(from: 0, to: daten.count, by: 2)), id: \.self) { i in Paar { bild(daten[i]); if i + 1 < daten.count { bild(daten[i + 1]) } } } }
}
/* Überschrift einer Kachel, rechts auf Wunsch ein Wort oder ein Zeichen */
struct Kopf: View {
  let text: String; var rechts: String? = nil; var farbe = Ton.fg2; var pfeil = false
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Text(text).font(.s(15, .semibold)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 8)
      if let r = rechts { Text(r).font(.s(14)).foregroundStyle(farbe).lineLimit(1).contentTransition(.numericText()) }
      if pfeil { Image(systemName: "chevron.right").font(.s(12, .semibold)).foregroundStyle(Ton.fg3) }
    }
  }
}
/* Eine Zahl: Das Ganze zählt, Nachkommastellen und Einheit treten zurück */
struct Ziffer: View {
  let zahl: String; var einheit = ""; var pt: CGFloat = 28; var farbe = Ton.fg; var leise = Ton.fg3; var breit = false
  var body: some View {
    let k = zahl.firstIndex(of: ","), ganz = k.map { String(zahl[..<$0]) } ?? zahl, rest = k.map { String(zahl[$0...]) } ?? ""
    HStack(alignment: .firstTextBaseline, spacing: max(3.5, pt * 0.10)) {
      Text("\(Text(ganz).foregroundStyle(farbe))\(Text(rest).foregroundStyle(leise))").font(breit ? .breit(pt, .semibold) : .s(pt, .medium)).tracking(-pt * (breit ? 0.045 : 0.035)).contentTransition(.numericText())
      if !einheit.isEmpty { Text(einheit).font(.s(max(13, pt * 0.42))).foregroundStyle(leise) }
    }.lineLimit(1).minimumScaleFactor(0.5)
  }
}
/* Um wie viel es sich verändert hat; gut nil = ohne Wertung */
struct Um: Equatable { var text: String, hoch: Bool, gut: Bool? }
struct Pfeil: View {
  let um: Um; var nach = ""
  var body: some View {
    HStack(spacing: 3) { Image(systemName: um.hoch ? "arrow.up.right" : "arrow.down.right").font(.s(11, .semibold)); Text(um.text).font(.s(13.5, .medium)) ; if !nach.isEmpty { Text(nach).font(.s(13.5)).foregroundStyle(Ton.fg2) } }
      .foregroundStyle(um.gut == true ? Ton.gut : um.gut == false ? Ton.achtung : Ton.fg2).lineLimit(1).minimumScaleFactor(0.8)
  }
}
/* Name, Zahl, darunter ein Wort: für mehrere Werte in einer Kachel */
struct Kennwert: View {
  let zahl: String, einheit: String, schild: String; var farbe = Ton.fg; var pt: CGFloat = 24; var um: Um? = nil
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(schild).font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1).minimumScaleFactor(0.8)
      Ziffer(zahl: zahl, einheit: einheit, pt: pt, farbe: farbe)
      if let um { Pfeil(um: um) }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
/* Die kleine Kachel für einen einzelnen Wert: oben Name und Zeichen, darunter die Zahl, unten was sie heißt */
struct Wertkachel<Unten: View>: View {
  @Environment(\.stimmung) private var t
  let name: String, bild: String, zahl: String; var einheit = ""; var farbe = Ton.fg; var wohin: Wohin? = nil
  @ViewBuilder let unten: Unten
  var body: some View {
    Kachel(wohin: wohin) {
      VStack(alignment: .leading, spacing: 0) {
        HStack { Text(name).font(.s(15, .semibold)).lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 4); Image(systemName: bild).font(.s(14, .semibold)).foregroundStyle(t.akzent) }
        Ziffer(zahl: zahl, einheit: einheit, pt: 30, farbe: farbe).padding(.top, 10).padding(.bottom, 3)
        unten; Spacer(minLength: 0)
      }
    }
  }
}
struct Trenner: View { var body: some View { Rectangle().fill(Ton.linie).frame(height: 1) } }
/* Auswahl aus wenigen Möglichkeiten: Die Pille gleitet unter das gewählte Wort */
struct Wahlreihe: View {
  let namen: [String]; @Binding var wahl: Int; var innen = false          // innen: steht in einer Kachel
  @Namespace private var pille
  var body: some View {
    HStack(spacing: 2) {
      ForEach(Array(namen.enumerated()), id: \.offset) { i, n in
        Button { withAnimation(.spring(duration: 0.32, bounce: 0.18)) { wahl = i } } label: {
          Text(n).font(.s(14, i == wahl ? .semibold : .regular)).foregroundStyle(i == wahl ? Ton.grund : Ton.fg).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).frame(height: innen ? 32 : 38)
            .background { if i == wahl { Capsule().fill(Ton.fg).matchedGeometryEffect(id: "p", in: pille) } }.contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(i == wahl ? .isSelected : [])
      }
    }
    .padding(3).background(innen ? Ton.mulde : Ton.karte, in: Capsule()).sensoryFeedback(.selection, trigger: wahl)
  }
}
/* − Zahl + */
struct Stufen: View {
  let zahl: String, einheit: String; let um: (Double) -> Void
  @State private var n = 0
  var body: some View {
    HStack(spacing: 6) {
      knopf(-1)
      Ziffer(zahl: zahl, einheit: einheit, pt: 23).frame(minWidth: 82).animation(.snappy(duration: 0.18), value: zahl)
      knopf(1)
    }.sensoryFeedback(.selection, trigger: n)
  }
  private func knopf(_ r: Double) -> some View {
    Button { um(r); n += 1 } label: { Image(systemName: r < 0 ? "minus" : "plus").font(.s(15, .semibold)).frame(width: 44, height: 44).background(Ton.mulde, in: Circle()).contentShape(Circle()) }
      .buttonStyle(Griff()).buttonRepeatBehavior(.enabled).accessibilityLabel(r < 0 ? "weniger" : "mehr")
  }
}
/* Eine Einstellung: links was, rechts der Wert zum Ändern */
struct Einstellung<Rechts: View>: View {
  let name: String; var unter: String? = nil; var farbe = Ton.fg2
  @ViewBuilder let rechts: Rechts
  var body: some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 1) { Text(name).font(.s(16, .medium)); if let u = unter { Text(u).font(.s(13.5)).foregroundStyle(farbe) } }.lineLimit(1).minimumScaleFactor(0.8)
      Spacer(minLength: 4); rechts
    }.frame(minHeight: 44)
  }
}
struct Schalter: View {
  let name: String; var unter: String? = nil; let an: Bool; let tipp: () -> Void
  var body: some View {
    Toggle(isOn: Binding(get: { an }, set: { _ in tipp() })) {
      VStack(alignment: .leading, spacing: 1) { Text(name).font(.s(16, .medium)); if let u = unter { Text(u).font(.s(13.5)).foregroundStyle(Ton.fg2) } }
    }.tint(Ton.gut).sensoryFeedback(.selection, trigger: an).frame(minHeight: 44)
  }
}
/* Der Knopf, um den es auf der Seite geht: Er sagt, was er tut */
struct Hauptknopf: View {
  let text: String; let tipp: () -> Void
  var body: some View { Button(action: tipp) { Text(text).font(.s(16, .semibold)).foregroundStyle(Ton.grund).frame(maxWidth: .infinity).frame(height: 50).background(Ton.fg, in: Capsule()) }.buttonStyle(Griff()) }
}
struct Nebenknopf: View {
  let text: String; let tipp: () -> Void
  var body: some View { Button(action: tipp) { Text(text).font(.s(14.5, .semibold)).foregroundStyle(Ton.grund).padding(.horizontal, 16).frame(height: 38).background(Ton.fg, in: Capsule()) }.buttonStyle(Griff()) }
}
/* Löschen und Beenden: erst beim zweiten Tipp */
struct Zweimal: View {
  let text: String, sicher: String; let tun: () -> Void
  @State private var an = false
  var body: some View { Button(an ? sicher : text) { if an { tun() } else { an = true } }.font(.s(15)).foregroundStyle(an ? Ton.rot : Ton.fg2).frame(maxWidth: .infinity).frame(height: 48) }
}
/* Eine Zeile zum Antippen: Zeichen, Text, Wert */
struct Zeile: View {
  let bild: String, text: String; var unter = ""; var wert = ""; var farbe = Ton.fg; var pfeil = true
  var body: some View {
    HStack(spacing: 12) {
      Marke(bild: bild, farbe: farbe)
      VStack(alignment: .leading, spacing: 1) { Text(text).font(.s(15.5, .medium)).lineLimit(1).minimumScaleFactor(0.8); if !unter.isEmpty { Text(unter).font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1) } }
      Spacer(minLength: 6); if !wert.isEmpty { Text(wert).font(.s(15.5, .medium)).lineLimit(1).fixedSize() }
      if pfeil { Image(systemName: "chevron.right").font(.s(12, .semibold)).foregroundStyle(Ton.fg3) }
    }.contentShape(Rectangle())
  }
}
struct Marke: View { let bild: String; var farbe = Ton.fg; var body: some View { Image(systemName: bild).font(.s(15, .medium)).foregroundStyle(farbe).frame(width: 40, height: 40).background(farbe == Ton.fg ? AnyShapeStyle(Ton.mulde) : AnyShapeStyle(farbe.opacity(0.15)), in: RoundedRectangle(cornerRadius: 12, style: .continuous)) } }

/* Fortschritt als Bahn mit Füllung */
struct Bahnbalken: View {
  let anteil: Double; var farbe = Ton.fg; var hoehe: CGFloat = 8
  var body: some View {
    GeometryReader { g in Capsule().fill(Ton.mulde).overlay(alignment: .leading) { Capsule().fill(farbe).frame(width: max(hoehe, g.size.width * CGFloat(min(max(anteil, 0), 1)))) } }.frame(height: hoehe)
  }
}

/* ---------- Kleine Helfer für Text ---------- */
func heuteTag() -> Int { tagNr(Date()) }
func wann(_ iso: String) -> String {
  guard let d = datum(iso) else { return "" }
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE")
  if Calendar.current.isDateInToday(d) { return "Heute" }; if Calendar.current.isDateInYesterday(d) { return "Gestern" }
  f.dateFormat = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "EE d. MMMM" : "d. MMMM yyyy"
  return f.string(from: d)
}
/* Tag (Nummer) als Text: „14. März“ oder mit Muster */
func tagText(_ tag: Int, _ muster: String = "d. MMMM") -> String {
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = muster
  return f.string(from: Date(timeIntervalSince1970: Double(tag) * 86400))
}
/* 2:45 h */
func stunden(_ sek: Double) -> String { let m = Int((sek / 60).rounded()); return "\(m / 60):\(String(format: "%02d", m % 60))" }

/* Erfundene Fahrten zum Ansehen im Simulator (nur mit -sim -beispiel, nur in den Ordner der simulierten Fahrten) */
#if DEBUG
func beispielFahrten(_ speicher: Speicher, runden: [Strecke]) {
  guard speicher.fahrt("b0") == nil else { return }
  for i in 0..<46 {
    let vor = Double(138 - i * 3 - (i % 4 == 0 ? 1 : 0)) * 86400 - 3600 * Double(i % 5), n = 1500 + (i * 211) % 2400
    let p = (0..<n).map { s -> Double in (130 + Double(i) + 45 * sin(Double(s) / 60 + Double(i)) + Double((s * 7 + i) % 23) + (s > n / 2 && s < n / 2 + 90 ? 70 : 0)).rounded() }
    var r = Fahrt(id: "b\(i)", start: isoText(Date().addingTimeInterval(-vor)), name: i % 3 == 0 ? "Freie Fahrt" : runden.isEmpty ? "Runde" : runden[i % runden.count].name, p: p, gain: Double((i * 37) % 260), trainer: i % 7 != 5, ftp: 200 + Double(i / 12) * 4, weight: 75)
    var weg = 0.0; r.dist = p.map { w in weg += 5.5 + w / 60; return (weg * 10).rounded() / 10 }
    r.alt = (0..<n).map { 180 + 30 * sin(Double($0) / 400) }; r.hr = i % 4 == 1 ? nil : p.map { 100 + $0 / 4 }; r.cad = p.map { _ in 86 }
    if i % 3 != 0, !runden.isEmpty { r.routeId = runden[i % runden.count].id; r.rev = false }
    if i == 20 { r.ftpTest = Fahrt.FtpTest(ftp: 204, best: 272, before: 200); r.name = "FTP-Test" }
    speicher.fahrtSpeichern(r)
  }
}
func beispielSaison() -> Saison {
  Saison(art: .ftp, ziel: 225, bis: isoTag(heuteTag() + 52), von: isoTag(heuteTag() - 17), ftp0: 200, last0: 180, tage: 3, minuten: 50)
}
#endif
#endif
