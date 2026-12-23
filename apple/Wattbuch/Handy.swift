/* Das iPhone fährt nicht (Wunsch von Lukas, 10.12.2026). Es ist der Ort für alles um die Fahrt herum (Wunsch von Lukas,
   13.12.2026) und seit dem 22.12.2026 das Werkzeug zum Auswerten: alle Fahrten, dazu die Tageswerte von Garmin. Fünf
   Seiten: Heute, Analyse, Körper, Fahrten, Profil. Gefahren wird am Apple TV; was dort gefahren wurde, kommt über iCloud.
   Aussehen seit dem 23.12.2026: Jede Seite beginnt mit einer Landschaft aus ihren eigenen Daten (HandyLandschaft.swift),
   darunter stehen offene Abschnitte ohne Kästen, Kurven laufen bis an den Rand, Glas gibt es nur zum Bedienen.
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
      Tab("Analyse", systemImage: "chart.line.uptrend.xyaxis", value: 1) { Seite { AnalyseSeite() } }
      Tab("Körper", systemImage: "heart.fill", value: 2) { Seite { KoerperSeite() } }
      Tab("Fahrten", systemImage: "bicycle", value: 3) { Seite { FahrtenSeite() } }
      Tab("Profil", systemImage: "slider.horizontal.3", value: 4) { Seite { ProfilSeite() } }
    }
    .tint(Farbe.bernstein).foregroundStyle(Farbe.fg).monospacedDigit().sensoryFeedback(.selection, trigger: seite)
    .overlay(alignment: .top) {
      if let e = m.hinweis {
        VStack(spacing: 2) { if let k = e.kopf { Text(k).schild(11) }; Text(e.text).font(.manrope(16, .semibold)) }
          .padding(.horizontal, 22).padding(.vertical, 12).glassEffect(.regular, in: Capsule())
          .padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.easeOut(duration: 0.3), value: m.hinweis)
    .onChange(of: lage) { _, neu in if neu == .active { m.rechnePlan(); m.werteAus(); m.gleicheAb(); m.garmin.hole(); m.health.hole() } }   // beim Öffnen nachsehen, was der Fernseher gebracht hat
  }
}

/* Farben des iPhones: das Weinrot und der Abendhimmel der Welt */
enum Ton {
  static let boden = RGB(0.062, 0.026, 0.054)
  static let grund = Color(boden)
  static let feld = Color(red: 0.125, green: 0.062, blue: 0.108)     // Fläche zum Antippen
  static let mulde = Color(red: 0.140, green: 0.074, blue: 0.122)    // leere Bahn eines Balkens
  static let glut = Color(red: 0.90, green: 0.39, blue: 0.33)
  static let rose = Color(red: 0.66, green: 0.27, blue: 0.42)
  static let geist = Color(red: 0.74, green: 0.82, blue: 1)            // überall: du damals
  static let zonen: [Color] = [Farbe.kuehl, Farbe.gut, Farbe.hell, Farbe.bernstein, Farbe.rot, glut]
}
/* Rand links und rechts, Luft zwischen zwei Abschnitten */
let RAND: CGFloat = 20, LUFT: CGFloat = 42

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
        case .saison: SaisonSeite()
        case let .mess(a): MesswertSeite(a: a)
        case .bereit: BereitSeite()
        case .belastung: BelastungSeite()
        case .kurve: KurveSeite()
        case .umfang: UmfangSeite()
        case .intensitaet: IntensitaetSeite()
        }
      }
      .toolbar(.hidden, for: .navigationBar)
    }.environment(\.bilder, bilder)
  }
}
/* Ist das Bild oben weggescrollt, bekommt die Statusleiste einen dunklen Schleier, damit nichts durch sie hindurchläuft */
private struct Obenrand: ViewModifier {
  @State private var weit = false
  func body(content: Content) -> some View {
    content.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 150 } action: { _, n in weit = n }
      .overlay(alignment: .top) {
        LinearGradient(stops: [.init(color: Ton.grund, location: 0.35), .init(color: Ton.grund.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 92).ignoresSafeArea()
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
/* Aufbau aller Seiten: oben das Bild mit dem Wichtigsten im Himmel, darunter die Abschnitte */
struct Blatt<Oben: View, Inhalt: View>: View {
  let bild: Landschaft; var hoehe: CGFloat = 400
  @ViewBuilder let oben: Oben
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    VStack(spacing: 0) {
      oben.padding(.horizontal, RAND).frame(maxWidth: 680, maxHeight: .infinity, alignment: .topLeading).frame(maxWidth: .infinity).frame(height: hoehe).background { bild }
      VStack(spacing: LUFT) { inhalt }.padding(.horizontal, RAND).padding(.top, 18).padding(.bottom, 44).frame(maxWidth: 680).frame(maxWidth: .infinity)
    }.padding(.top, -runter)
  }
}
/* Eine Seite, in die man hineingegangen ist: Der Zurück-Knopf bleibt beim Scrollen stehen (die Leiste des Systems ist weg) */
struct Unterseite<Oben: View, Inhalt: View>: View {
  @Environment(\.dismiss) private var zurueck
  let bild: Landschaft; var hoehe: CGFloat = 330
  @ViewBuilder let oben: Oben
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    ScrollView { Blatt(bild: bild, hoehe: hoehe) { oben.padding(.top, 58) } inhalt: { inhalt } }.scrollIndicators(.hidden)
      .modifier(Obenrand()).background(Ton.grund.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar).foregroundStyle(Farbe.fg)
      .overlay(alignment: .topLeading) {
        Button { zurueck() } label: { Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44).contentShape(Circle()) }
          .buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle()).padding(.leading, RAND - 4).padding(.top, 2)
      }
  }
}
/* Das Wort im Himmel einer Unterseite: klein worum es geht, groß die Auskunft, darunter eine Zeile */
struct Himmelwort: View {
  var klein = "", unter = ""; let gross: String; var einheit = ""; var pt: CGFloat = 52; var zeilen = 1
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if !klein.isEmpty { Text(klein).font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg.opacity(0.82)).lineLimit(1) }
      HStack(alignment: .firstTextBaseline, spacing: 7) { Text(gross).gross(pt).contentTransition(.numericText()); if !einheit.isEmpty { Text(einheit).font(.manrope(pt * 0.38, .semibold)).foregroundStyle(Farbe.fg.opacity(0.8)) } }.lineLimit(zeilen).minimumScaleFactor(0.45)
      if !unter.isEmpty { Text(unter).font(.manrope(16.5, .semibold)).foregroundStyle(Farbe.hell).lineLimit(zeilen).minimumScaleFactor(0.7).padding(.top, zeilen > 1 ? 6 : 0) }
    }.shadow(color: Color(RGB(0.10, 0.03, 0.08)).opacity(0.35), radius: 14).frame(maxWidth: .infinity, alignment: .leading)
  }
}

/* ---------- Bausteine ---------- */
/* Alles zum Antippen gibt unter dem Finger nach */
struct Griff: ButtonStyle {
  func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.97 : 1).opacity(c.isPressed ? 0.8 : 1).animation(c.isPressed ? .easeOut(duration: 0.08) : .spring(duration: 0.35, bounce: 0.35), value: c.isPressed) }
}
/* Ein Abschnitt steht offen auf dem Grund, ohne Kasten */
struct Abschnitt<Inhalt: View>: View { @ViewBuilder let inhalt: Inhalt; var body: some View { inhalt.frame(maxWidth: .infinity, alignment: .leading) } }
/* Eine Fläche gibt es nur, wo man etwas tun kann */
struct Feld<Inhalt: View>: View { @ViewBuilder let inhalt: Inhalt; var body: some View { inhalt.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Ton.feld, in: RoundedRectangle(cornerRadius: 22, style: .continuous)) } }
/* Überschrift eines Abschnitts, der Pfeil steht am Wort; rechts auf Wunsch ein Wert */
struct Kopf: View {
  let text: String; var rechts: String? = nil; var farbe = Farbe.fg2; var pfeil = false
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Text(text).font(.sora(21, .semibold)).tracking(-0.5).lineLimit(1).minimumScaleFactor(0.8)
      if pfeil { Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)) }
      Spacer(minLength: 8)
      if let r = rechts { Text(r).font(.manrope(14, .semibold)).foregroundStyle(farbe).lineLimit(1).contentTransition(.numericText()) }
    }
  }
}
struct Kennwert: View {
  let zahl: String, einheit: String, schild: String; var farbe = Farbe.fg; var pt: CGFloat = 30
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(schild).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.8)
      HStack(alignment: .firstTextBaseline, spacing: 3) { Text(zahl).gross(pt).foregroundStyle(farbe).contentTransition(.numericText()); Text(einheit).font(.manrope(max(12.5, pt * 0.42))).foregroundStyle(Farbe.fg2) }.lineLimit(1).minimumScaleFactor(0.6)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
struct Trenner: View { var body: some View { Rectangle().fill(Farbe.fg.opacity(0.09)).frame(height: 1) } }
/* Auswahl aus wenigen Möglichkeiten: Die Pille gleitet unter das gewählte Wort */
struct Wahlreihe: View {
  let namen: [String]; @Binding var wahl: Int
  @Namespace private var pille
  var body: some View {
    HStack(spacing: 2) {
      ForEach(Array(namen.enumerated()), id: \.offset) { i, n in
        Button { withAnimation(.spring(duration: 0.32, bounce: 0.22)) { wahl = i } } label: {
          Text(n).font(.manrope(14, .bold)).foregroundStyle(i == wahl ? Ton.grund : Farbe.fg).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).frame(height: 38)
            .background { if i == wahl { Capsule().fill(Farbe.fg).matchedGeometryEffect(id: "p", in: pille) } }.contentShape(Capsule())
        }.buttonStyle(.plain)
      }
    }
    .padding(3).glassEffect(.regular, in: Capsule()).sensoryFeedback(.selection, trigger: wahl)
  }
}
/* − Zahl + */
struct Stufen: View {
  let zahl: String, einheit: String; var pt: CGFloat = 26; let um: (Double) -> Void
  @State private var n = 0
  var body: some View {
    HStack(spacing: 8) {
      knopf(-1)
      HStack(alignment: .firstTextBaseline, spacing: 3) { Text(zahl).gross(pt).contentTransition(.numericText()); Text(einheit).font(.manrope(pt * 0.5)).foregroundStyle(Farbe.fg2) }.lineLimit(1).minimumScaleFactor(0.6).frame(minWidth: 84).animation(.snappy(duration: 0.18), value: zahl)
      knopf(1)
    }.sensoryFeedback(.selection, trigger: n)
  }
  private func knopf(_ r: Double) -> some View {
    Button { um(r); n += 1 } label: { Image(systemName: r < 0 ? "minus" : "plus").font(.system(size: 16, weight: .semibold)).frame(width: 44, height: 44).contentShape(Circle()) }
      .buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle()).buttonRepeatBehavior(.enabled).accessibilityLabel(r < 0 ? "weniger" : "mehr")
  }
}
struct Schalter: View {
  let name: String; var unter: String? = nil; let an: Bool; let tipp: () -> Void
  var body: some View {
    Toggle(isOn: Binding(get: { an }, set: { _ in tipp() })) {
      VStack(alignment: .leading, spacing: 2) { Text(name).font(.manrope(16.5, .semibold)); if let u = unter { Text(u).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) } }
    }.tint(Farbe.bernstein).sensoryFeedback(.selection, trigger: an)
  }
}

/* Eine Kurve mit weicher Fläche darunter; marke = waagerechte Linie (etwa die FTP); nil-Werte unterbrechen sie */
struct Linie: View {
  let werte: [Double?]; var farbe = Farbe.hell; var marke: Double? = nil; var abNull = false; var flaeche = true; var breite: CGFloat = 2; var hoch: Double? = nil
  init(_ w: [Double], farbe: Color = Farbe.hell, marke: Double? = nil, abNull: Bool = false, flaeche: Bool = true, breite: CGFloat = 2, hoch: Double? = nil) { werte = w; self.farbe = farbe; self.marke = marke; self.abNull = abNull; self.flaeche = flaeche; self.breite = breite; self.hoch = hoch }
  init(mitLuecken w: [Double?], farbe: Color = Farbe.hell, abNull: Bool = false, flaeche: Bool = true, breite: CGFloat = 2, hoch: Double? = nil) { werte = w; self.farbe = farbe; self.abNull = abNull; self.flaeche = flaeche; self.breite = breite; self.hoch = hoch }
  var body: some View {
    Canvas { c, g in
      let da = werte.compactMap { $0 }; guard werte.count > 1, da.count > 1 else { return }
      let hi = hoch ?? max(da.max() ?? 1, marke ?? 0) * 1.08, lo = abNull ? 0 : (da.min() ?? 0) * 0.92, sp = max(hi - lo, 0.001)
      func p(_ i: Int, _ v: Double) -> CGPoint { CGPoint(x: g.width * CGFloat(i) / CGFloat(werte.count - 1), y: g.height * (1 - CGFloat((v - lo) / sp))) }
      var l = Path(), f = Path(), offen = false, x0: CGFloat = 0, xl: CGFloat = 0
      for (i, v) in werte.enumerated() {
        guard let v else { if offen { f.addLine(to: CGPoint(x: xl, y: g.height)); f.addLine(to: CGPoint(x: x0, y: g.height)); f.closeSubpath(); offen = false }; continue }
        let q = p(i, v); xl = q.x
        if offen { l.addLine(to: q); f.addLine(to: q) } else { l.move(to: q); f.move(to: q); x0 = q.x; offen = true }
      }
      if offen { f.addLine(to: CGPoint(x: xl, y: g.height)); f.addLine(to: CGPoint(x: x0, y: g.height)); f.closeSubpath() }
      if flaeche { c.fill(f, with: .linearGradient(Gradient(colors: [farbe.opacity(0.30), farbe.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height))) }
      c.stroke(l, with: .color(farbe), style: StrokeStyle(lineWidth: breite, lineCap: .round, lineJoin: .round))
      if let m = marke { let y = g.height * (1 - CGFloat((m - lo) / sp)); var q = Path(); q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: g.width, y: y)); c.stroke(q, with: .color(Farbe.fg2.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
    }
  }
}
/* Höhenprofil als gefüllte Fläche (hinter einer Leistungskurve) */
struct Hoehe: View {
  let ele: [Double]
  var body: some View {
    Canvas { c, g in
      guard ele.count > 1, let lo = ele.min(), let hi = ele.max() else { return }
      let sp = max(hi - lo, 30), n = min(ele.count, 300)
      var f = Path(); f.move(to: CGPoint(x: 0, y: g.height))
      for k in 0..<n { let i = k * (ele.count - 1) / (n - 1); f.addLine(to: CGPoint(x: g.width * CGFloat(k) / CGFloat(n - 1), y: g.height * (1 - 0.06 - 0.6 * CGFloat((ele[i] - lo) / sp)))) }
      f.addLine(to: CGPoint(x: g.width, y: g.height)); f.closeSubpath()
      c.fill(f, with: .linearGradient(Gradient(colors: [Ton.rose.opacity(0.6), Ton.rose.opacity(0.12)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      var l = Path()
      for k in 0..<n { let i = k * (ele.count - 1) / (n - 1), q = CGPoint(x: g.width * CGFloat(k) / CGFloat(n - 1), y: g.height * (1 - 0.06 - 0.6 * CGFloat((ele[i] - lo) / sp))); if k == 0 { l.move(to: q) } else { l.addLine(to: q) } }
      c.stroke(l, with: .color(Ton.rose), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
    }
  }
}
/* Balken: einer ist gewählt, seine Zahl steht darüber; unten kurze Namen */
struct Balken: View {
  let werte: [Double], namen: [String]; @Binding var wahl: Int; var farbe = Farbe.bernstein
  var body: some View {
    let hoch = max(werte.max() ?? 1, 1)
    GeometryReader { g in
      HStack(alignment: .bottom, spacing: werte.count > 14 ? 3 : 6) {
        ForEach(werte.indices, id: \.self) { i in
          VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(i == wahl ? farbe : Farbe.hell.opacity(0.28)).frame(maxWidth: 34).frame(height: max(4, (g.size.height - 20) * CGFloat(werte[i] / hoch)))
            Color.clear.frame(height: 12).overlay { Text(namen.indices.contains(i) ? namen[i] : "").font(.manrope(9.5, .semibold)).foregroundStyle(i == wahl ? Farbe.fg : Farbe.fg2.opacity(0.7)).lineLimit(1).fixedSize() }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).contentShape(Rectangle())
          .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { wahl = i } }
        }
      }
    }
  }
}
/* Kleine Leistungskurve einer Fahrt für Listen */
struct Funke: View {
  let spur: [Double]; var farbe = Farbe.bernstein
  var body: some View { if spur.count > 1 { Linie(spur, farbe: farbe, abNull: true, breite: 1.6) } else { Capsule().fill(Farbe.fg.opacity(0.08)).frame(height: 2).frame(maxHeight: .infinity, alignment: .bottom) } }
}
/* Fortschritt als Bahn mit Füllung */
struct Bahnbalken: View {
  let anteil: Double; var farbe = Farbe.bernstein; var hoehe: CGFloat = 8
  var body: some View {
    GeometryReader { g in
      Capsule().fill(Ton.mulde).overlay(alignment: .leading) { Capsule().fill(farbe).frame(width: max(hoehe, g.size.width * CGFloat(min(max(anteil, 0), 1)))) }
    }.frame(height: hoehe)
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
