/* Die Oberfläche am Fernseher: oben das Menü (Fahren, Fahrten, Stand, Einstellungen), darunter die Seite, dahinter die
   Welt. Alles geht mit der Fernbedienung: Im Menü und in den Reihen darunter wählt schon der Fokus, Zurück führt eine
   Ebene höher (Einzelheiten, Seite, Menü, dann aus der App).
   Zwei Farben tragen die Bedienung: Creme = gewählt (wie die Pillen am iPhone), Bernstein und größer = hier steht der Fokus. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

enum Seite: Int, CaseIterable { case fahren, fahrten, stand, einstellungen
  var name: String { ["Fahren", "Fahrten", "Stand", "Einstellungen"][rawValue] }
}
/* Wo man gerade ist; die Seiten schicken einander darüber weiter (Geräte-Knopf, „Nochmal fahren“, FTP-Test) */
@MainActor @Observable final class Fernweg {
  var seite: Seite
  var stand = 0
  var einstellung = 0
  var imMenue = false      // der Fokus steht oben: Die Seite darunter darf ihn sich nicht holen
  init(seite: Seite) {
    self.seite = seite
    #if DEBUG
    func zahl(_ n: String) -> Int? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: n).flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } }
    if let s = zahl("-tvseite").flatMap(Seite.init(rawValue:)) { self.seite = s; stand = zahl("-tvteil") ?? 0; einstellung = stand }
    #endif
  }
  static let geraete = 3
  func zuGeraeten() { einstellung = Fernweg.geraete; seite = .einstellungen }
}

enum Fern {
  static let grund = Color(red: 0.062, green: 0.026, blue: 0.054)   // wie Ton.boden am iPhone
  static let schleier = Color(red: 0.135, green: 0.045, blue: 0.105)
  static let rose = Color(red: 0.80, green: 0.36, blue: 0.50)
  static let rand: CGFloat = 96
  static let zonen: [Color] = [Color(red: 0.45, green: 0.38, blue: 0.62), Color(red: 0.47, green: 0.66, blue: 0.86), Farbe.gut, Farbe.bernstein, Color(red: 0.93, green: 0.49, blue: 0.36), Color(red: 0.86, green: 0.30, blue: 0.42)]
  static func text(_ d: Date, _ muster: String) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = muster; return f.string(from: d) }
  static func tag(_ nr: Int, _ muster: String = "d. MMMM") -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = muster
    return f.string(from: Date(timeIntervalSince1970: Double(nr) * 86400))
  }
  static func wann(_ iso: String) -> String {
    guard let d = datum(iso) else { return "" }
    let k = Calendar.current
    return k.isDateInToday(d) ? "Heute" : k.isDateInYesterday(d) ? "Gestern" : text(d, k.isDate(d, equalTo: Date(), toGranularity: .year) ? "EE d. MMMM" : "d. MMMM yyyy")
  }
  static func stunden(_ s: Double) -> String { fmt(s / 3600, s < 36000 ? 1 : 0) }
}

struct Fernseher: View {
  @Environment(Modell.self) private var m
  @State private var weg = Fernweg(seite: .fahren)
  @FocusState private var menue: Seite?
  @State private var hinein = false     // Klick im Menü: Der Fokus soll in die Seite
  @Namespace private var pille
  var body: some View {
    ZStack(alignment: .top) {
      /* Auf den Seiten zum Lesen bleibt von der Welt der Himmel, darunter wird es dunkel wie am iPhone */
      LinearGradient(stops: [.init(color: Fern.schleier.opacity(0.58), location: 0), .init(color: Fern.schleier.opacity(0.90), location: 0.24), .init(color: Fern.schleier.opacity(0.96), location: 0.6), .init(color: Fern.grund.opacity(0.98), location: 1)], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea().opacity(weg.seite == .fahren ? 0 : 1).allowsHitTesting(false)
      Group {
        switch weg.seite {
        case .fahren: Fernfahren()
        case .fahrten: Fernfahrten()
        case .stand: Fernstand()
        case .einstellungen: Ferneinstellungen()
        }
      }
      .transition(.opacity)
      .padding(.top, 168).padding(.horizontal, Fern.rand).padding(.bottom, 54)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .focusSection()
      leiste.padding(.top, 48)
    }
    .ignoresSafeArea()
    .environment(weg)
    .animation(.easeInOut(duration: 0.25), value: weg.seite)
    .onChange(of: menue) { _, s in weg.imMenue = s != nil; if let s, s != weg.seite { weg.seite = s } }
    /* Zurück: aus der Seite ins Menü; steht der Fokus schon dort, geht es aus der App (dann nimmt das System den Druck) */
    .onExitCommand(perform: menue == nil ? { menue = weg.seite } : nil)
    .onAppear { if let g = m.geraete, g.gemerkt[.rolle] == nil { weg.zuGeraeten() } }   // erster Start: gleich die Rolle wählen
  }
  private var leiste: some View {
    HStack(spacing: 6) {
      ForEach(Seite.allCases, id: \.self) { s in
        Button { hinein = true; Task { try? await Task.sleep(for: .milliseconds(350)); hinein = false } } label: { Text(s.name) }
          .buttonStyle(Reihenpille(gewaehlt: s == weg.seite, raum: pille, pt: 32))
          .focused($menue, equals: s)
          /* Von unten kommt man immer auf die gewählte Seite, nicht auf die, die zufällig darüber liegt */
          .disabled(hinein || (menue == nil && s != weg.seite))
      }
    }
    .padding(7).glassEffect(.regular, in: Capsule())
    .animation(.spring(duration: 0.32, bounce: 0.22), value: weg.seite)
    .focusSection()
  }
}

/* ---------- Pillen ---------- */
/* Eine Möglichkeit in einer Bahn aus Glas: Die Pille gleitet unter das gewählte Wort */
struct Reihenpille: ButtonStyle {
  let gewaehlt: Bool, raum: Namespace.ID; var pt: CGFloat = 28
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    c.label.font(.manrope(pt, .bold)).lineLimit(1).fixedSize().foregroundStyle(gewaehlt || fokus ? Fern.grund : Farbe.fg)
      .padding(.horizontal, pt * 1.05).frame(height: pt * 1.95)
      .background {
        if gewaehlt { Capsule().fill(fokus ? Farbe.bernstein : Farbe.fg).shadow(color: fokus ? Farbe.bernstein.opacity(0.55) : .clear, radius: 22).matchedGeometryEffect(id: "p", in: raum) }
        else if fokus { Capsule().fill(Farbe.bernstein).shadow(color: Farbe.bernstein.opacity(0.55), radius: 22) }
      }
      .scaleEffect(c.isPressed ? 0.96 : fokus ? 1.07 : 1).animation(.spring(duration: 0.28, bounce: 0.3), value: fokus)
  }
}
/* Knopf für sich: Glas, gewählt oder wichtig Creme, im Fokus Bernstein und größer */
struct Fernknopf: ButtonStyle {
  var haupt = false, rot = false, pt: CGFloat = 28, rund = false
  @Environment(\.isFocused) private var fokus
  @Environment(\.isEnabled) private var geht
  func makeBody(configuration c: Configuration) -> some View {
    let grund = fokus ? (rot ? Farbe.rot : Farbe.bernstein) : haupt ? Farbe.fg : Color.clear
    c.label.font(.manrope(pt, .bold)).lineLimit(1).fixedSize().foregroundStyle(fokus || haupt ? Fern.grund : rot ? Farbe.rot : Farbe.fg)
      .padding(.horizontal, rund ? 0 : pt * 1.15).frame(width: rund ? pt * 2.2 : nil, height: pt * 2.2)
      .background(grund, in: Capsule()).glassEffect(.regular, in: Capsule())
      .shadow(color: fokus ? (rot ? Farbe.rot : Farbe.bernstein).opacity(0.5) : .clear, radius: 24)
      .opacity(geht ? 1 : 0.4)
      .scaleEffect(c.isPressed ? 0.95 : fokus ? 1.09 : 1).animation(.spring(duration: 0.28, bounce: 0.3), value: fokus)
  }
}
/* Unterteilung einer Seite: wählt mit dem Fokus, von unten kommt man auf das Gewählte zurück */
struct Unterreihe: View {
  let namen: [String]; @Binding var wahl: Int
  @FocusState private var fokus: Int?
  @Namespace private var pille
  var body: some View {
    HStack(spacing: 4) {
      ForEach(Array(namen.enumerated()), id: \.offset) { i, n in
        Button { wahl = i } label: { Text(n) }.buttonStyle(Reihenpille(gewaehlt: i == wahl, raum: pille))
          .focused($fokus, equals: i).disabled(fokus == nil && i != wahl)
      }
    }
    .padding(6).glassEffect(.regular, in: Capsule())
    .animation(.spring(duration: 0.32, bounce: 0.22), value: wahl)
    .frame(maxWidth: .infinity, alignment: .leading).focusSection()
    .onChange(of: fokus) { _, i in if let i, i != wahl { wahl = i } }
  }
}
/* Auswahl eines Werts: Hier wählt erst der Klick, damit beim Vorbeigehen nichts verstellt wird */
struct Fernwahl: View {
  let namen: [String], wahl: Int, setze: (Int) -> Void
  @Namespace private var pille
  var body: some View {
    HStack(spacing: 4) {
      ForEach(Array(namen.enumerated()), id: \.offset) { i, n in Button { setze(i) } label: { Text(n) }.buttonStyle(Reihenpille(gewaehlt: i == wahl, raum: pille)) }
    }
    .padding(6).glassEffect(.regular, in: Capsule()).animation(.spring(duration: 0.32, bounce: 0.22), value: wahl)
  }
}
struct Fernstufen: View {
  let zahl: String, einheit: String, um: (Double) -> Void
  var body: some View {
    HStack(spacing: 22) {
      Button { um(-1) } label: { Image(systemName: "minus") }.buttonStyle(Fernknopf(rund: true)).buttonRepeatBehavior(.enabled).accessibilityLabel("weniger")
      HStack(alignment: .firstTextBaseline, spacing: 8) { Text(zahl).gross(50).contentTransition(.numericText()); if !einheit.isEmpty { Text(einheit).font(.manrope(28)).foregroundStyle(Farbe.fg2) } }.lineLimit(1).fixedSize().frame(width: 210).animation(.snappy(duration: 0.18), value: zahl)
      Button { um(1) } label: { Image(systemName: "plus") }.buttonStyle(Fernknopf(rund: true)).buttonRepeatBehavior(.enabled).accessibilityLabel("mehr")
    }
  }
}
/* Eine Zeile der Einstellungen: links der Name, rechts, was man daran dreht. Über die ganze Breite ein Fokusbereich. */
struct Fernzeile<Rechts: View>: View {
  let name: String; var unter: String? = nil; var farbe = Farbe.fg2; @ViewBuilder let rechts: Rechts
  var body: some View {
    HStack(spacing: 30) {
      VStack(alignment: .leading, spacing: 2) {
        Text(name).font(.manrope(34, .semibold)); if let u = unter { Text(u).font(.manrope(26)).foregroundStyle(farbe).contentTransition(.numericText()) }
      }.lineLimit(1)
      Spacer(minLength: 20); rechts
    }
    .frame(height: 112).frame(maxWidth: .infinity)
    .overlay(alignment: .bottom) { Rectangle().fill(Farbe.fg.opacity(0.09)).frame(height: 1.5) }
    .focusSection()
  }
}

/* ---------- Zahlen und Kurven ---------- */
struct Fernzahl: View {
  let schild: String, zahl: String; var einheit = "", unter: String? = nil, farbe = Farbe.fg, unterFarbe = Farbe.fg2; var pt: CGFloat = 78
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(schild).font(.manrope(27, .semibold)).foregroundStyle(Farbe.hell)
      HStack(alignment: .firstTextBaseline, spacing: 9) { Text(zahl).gross(pt).foregroundStyle(farbe); if !einheit.isEmpty { Text(einheit).font(.manrope(max(25, pt * 0.38), .semibold)).foregroundStyle(Farbe.fg2) } }
      if let u = unter { Text(u).font(.manrope(26, .semibold)).foregroundStyle(unterFarbe) }
    }.lineLimit(1).fixedSize()
  }
}
struct Fernlinie: View {
  let werte: [Double]; var farbe = Farbe.hell; var tief = 0.0, hoch: Double? = nil, flaeche = true, breite: CGFloat = 4, punkt = false
  var body: some View {
    Canvas { c, g in
      guard werte.count > 1 else { return }
      let sp = max((hoch ?? (werte.max() ?? 1) * 1.08) - tief, 0.001)
      func p(_ i: Int) -> CGPoint { CGPoint(x: g.width * CGFloat(i) / CGFloat(werte.count - 1), y: g.height * (1 - CGFloat((werte[i] - tief) / sp))) }
      var l = Path(); l.move(to: p(0)); for i in 1..<werte.count { l.addLine(to: p(i)) }
      if flaeche {
        var f = l; f.addLine(to: CGPoint(x: g.width, y: g.height)); f.addLine(to: CGPoint(x: 0, y: g.height)); f.closeSubpath()
        c.fill(f, with: .linearGradient(Gradient(colors: [farbe.opacity(0.34), farbe.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      }
      c.stroke(l, with: .color(farbe), style: StrokeStyle(lineWidth: breite, lineCap: .round, lineJoin: .round))
      if punkt { let q = p(werte.count - 1); c.fill(Path(ellipseIn: CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)), with: .color(farbe)) }
    }
  }
}
/* Säulen mit Namen darunter; die gewählte leuchtet und trägt immer ihre Zahl */
struct Fernsaeulen: View {
  struct Saeule { var name: String, wert: Double, zahl: String; var hell = false, farbe: Color? = nil, dahinter: Double? = nil }
  let saeulen: [Saeule]; var breite: CGFloat = 60
  var body: some View {
    let hoch = max(1, saeulen.map { max($0.wert, $0.dahinter ?? 0) }.max() ?? 1)
    GeometryReader { g in
      HStack(alignment: .bottom, spacing: 0) {
        ForEach(saeulen.indices, id: \.self) { i in
          let s = saeulen[i], raum = g.size.height - 88
          VStack(spacing: 8) {
            Text(s.zahl).font(.sora(27, .semibold)).foregroundStyle(s.hell ? Farbe.fg : Farbe.fg2)
            ZStack(alignment: .bottom) {
              if let d = s.dahinter { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Farbe.fg.opacity(0.13)).frame(height: max(8, raum * CGFloat(d / hoch))) }
              RoundedRectangle(cornerRadius: 12, style: .continuous).fill(s.farbe ?? (s.hell ? Farbe.bernstein : Farbe.hell.opacity(0.34))).frame(height: max(8, raum * CGFloat(s.wert / hoch)))
            }.frame(maxWidth: breite)
            Text(s.name).font(.manrope(25, .semibold)).foregroundStyle(s.hell ? Farbe.fg : Farbe.fg2)
          }
          .lineLimit(1).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
      }
    }
  }
}

extension Modell {
  /* Werte geändert: Der Coach bekommt sein Niveau für das, was in der Lobby gewählt ist, gleich neu */
  func waehleNeu() { switch art { case .frei: waehleFrei(); case .runde: waehle(wahl); case .test: waehleTest() } }
}
#endif
