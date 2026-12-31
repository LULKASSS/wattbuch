/* Die Oberfläche am Fernseher: oben das Menü (Fahren, Fahrten, Stand, Einstellungen), darunter die Seite, unter „Fahren“
   die Welt. Alles geht mit der Fernbedienung: Im Menü und in den Reihen darunter wählt schon der Fokus, Zurück führt eine
   Ebene höher (Einzelheiten, Seite, Menü, dann aus der App).
   Aussehen seit dem 30.12.2026 wie die iPhone-App (Wunsch von Lukas), mit denselben Bausteinen aus Look.swift: ruhiger Grund,
   Kacheln, je Seite ein Held mit Verlauf, hell und dunkel nach dem Gerät. Zwei Farben tragen die Bedienung: gewählt ist
   gefüllt wie die Pillen am iPhone, Bernstein und größer = hier steht der Fokus. */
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
  var alle = false         // unter „Fahren“ liegt „Alle Strecken“ offen
  var imMenue = false      // der Fokus steht oben: Die Seite darunter darf ihn sich nicht holen
  init(seite: Seite) {
    self.seite = seite
    #if DEBUG
    func zahl(_ n: String) -> Int? { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: n).flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } }
    if let s = zahl("-tvseite").flatMap(Seite.init(rawValue:)) { self.seite = s; stand = zahl("-tvteil") ?? 0; einstellung = stand; alle = s == .fahren && stand == 1 }
    #endif
  }
  static let geraete = 0
  func zuGeraeten() { einstellung = Fernweg.geraete; seite = .einstellungen }
}

/* Maße am Fernseher, dieselbe Ordnung wie am iPhone (RAND, SPALT, INNEN, RUND), nur größer */
enum Fern {
  static let rand: CGFloat = 80, spalt: CGFloat = 20, innen: CGFloat = 34, rund: CGFloat = 38, mass: CGFloat = 2
  static func text(_ d: Date, _ muster: String) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = muster; return f.string(from: d) }
}

struct Fernseher: View {
  @Environment(Modell.self) private var m
  @State private var weg = Fernweg(seite: .fahren)
  @FocusState private var menue: Seite?
  @State private var hinein = false     // Klick im Menü: Der Fokus soll in die Seite
  @Namespace private var pille
  private var welt: Bool { weg.seite == .fahren && !weg.alle }
  var body: some View {
    ZStack(alignment: .top) {
      Ton.grund.ignoresSafeArea().opacity(welt ? 0 : 1).allowsHitTesting(false)
      Group {
        switch weg.seite {
        case .fahren: Fernfahren()
        case .fahrten: Fernfahrten()
        case .stand: Fernstand()
        case .einstellungen: Ferneinstellungen()
        }
      }
      .transition(.opacity)
      .padding(.top, 156).padding(.horizontal, Fern.rand).padding(.bottom, 60)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .focusSection()
      leiste.padding(.top, 46)
    }
    .ignoresSafeArea()
    .foregroundStyle(Ton.fg)
    .environment(weg)
    .animation(.easeInOut(duration: 0.25), value: weg.seite).animation(.easeInOut(duration: 0.25), value: weg.alle)
    .onChange(of: menue) { _, s in weg.imMenue = s != nil; if let s, s != weg.seite { weg.seite = s } }
    .onChange(of: weg.seite) { _, _ in weg.alle = false }
    /* Zurück: aus der Seite ins Menü; steht der Fokus schon dort, geht es aus der App (dann nimmt das System den Druck) */
    .onExitCommand(perform: menue == nil ? { menue = weg.seite } : nil)
    .onAppear { if let g = m.geraete, g.gemerkt[.rolle] == nil { weg.zuGeraeten() } }   // erster Start: gleich die Rolle wählen
  }
  private var leiste: some View {
    HStack(spacing: 6) {
      ForEach(Seite.allCases, id: \.self) { s in
        Button { hinein = true; Task { try? await Task.sleep(for: .milliseconds(350)); hinein = false } } label: { Text(s.name) }
          .buttonStyle(Reihenpille(gewaehlt: s == weg.seite, raum: pille, pt: 31))
          .focused($menue, equals: s)
          /* Von unten kommt man immer auf die gewählte Seite, nicht auf die, die zufällig darüber liegt */
          .disabled(hinein || (menue == nil && s != weg.seite))
      }
    }
    .padding(7).background(Ton.karte, in: Capsule()).background { if welt { Weichschatten(kraft: 0.22, weit: 24, y: 8).equatable() } }
    .animation(.spring(duration: 0.32, bounce: 0.22), value: weg.seite)
    .focusSection()
  }
}

/* Weicher Schatten oder Schein um eine Form, einmal gemalt. `.shadow` rechnet das Apple TV in jedem Bild neu, solange sich
   dahinter die Welt bewegt: Die Lobby lief damit mit 15 bis 20 statt 60 Bildern, und die Welt schaltete auf die kleinste Stufe */
struct Weichschatten: View, Equatable {
  var farbe = Color.black; let kraft: Double, weit: CGFloat; var y: CGFloat = 0, rund = CGFloat.infinity   // rund = unendlich: Kapsel
  var body: some View {
    let rand = weit * 2.5 + abs(y)
    Canvas { c, g in
      let r = CGRect(origin: .zero, size: g).insetBy(dx: rand, dy: rand); guard r.width > 0, r.height > 0 else { return }
      c.addFilter(.shadow(color: farbe.opacity(kraft), radius: weit, y: y, options: .shadowOnly)); c.fill(Path(roundedRect: r, cornerRadius: min(rund, r.width / 2, r.height / 2), style: .continuous), with: .color(.black))
    }.padding(-rand).allowsHitTesting(false).accessibilityHidden(true)
  }
}

/* ---------- Pillen und Knöpfe ---------- */
/* Eine Möglichkeit in einer Bahn: Die Pille gleitet unter das gewählte Wort */
struct Reihenpille: ButtonStyle {
  let gewaehlt: Bool, raum: Namespace.ID; var pt: CGFloat = 27
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    c.label.font(.s(pt, gewaehlt || fokus ? .semibold : .medium)).lineLimit(1).fixedSize().foregroundStyle(fokus ? Auf.tinte : gewaehlt ? Ton.grund : Ton.fg)
      .padding(.horizontal, pt * 1.05).frame(height: pt * 1.95)
      .background {
        if gewaehlt { Capsule().fill(fokus ? Ton.heute : Ton.fg).background { if fokus { Weichschatten(farbe: Ton.heute, kraft: 0.5, weit: 20).equatable() } }.matchedGeometryEffect(id: "p", in: raum) }
        else if fokus { Capsule().fill(Ton.heute).background { Weichschatten(farbe: Ton.heute, kraft: 0.5, weit: 20).equatable() } }
      }
      .scaleEffect(c.isPressed ? 0.96 : fokus ? 1.07 : 1).animation(.spring(duration: 0.28, bounce: 0.3), value: fokus)
  }
}
/* Knopf für sich. haupt = der, um den es geht; held = er steht auf dem farbigen Helden, dort gilt Weiß in hell und dunkel */
struct Fernknopf: ButtonStyle {
  var haupt = false, rot = false, held = false, pt: CGFloat = 27, rund = false
  @Environment(\.isFocused) private var fokus
  @Environment(\.isEnabled) private var geht
  func makeBody(configuration c: Configuration) -> some View {
    let grund = fokus ? (rot ? Ton.rot : Ton.heute) : haupt ? (held ? Auf.fg : Ton.fg) : held ? Auf.chip : Ton.mulde
    let schrift = fokus ? (rot ? Ton.grund : Auf.tinte) : haupt ? (held ? Auf.tinte : Ton.grund) : rot ? (held ? Auf.achtung : Ton.rot) : held ? Auf.fg : Ton.fg
    c.label.font(.s(pt, .semibold)).lineLimit(1).fixedSize().foregroundStyle(schrift)
      .padding(.horizontal, rund ? 0 : pt * 1.1).frame(width: rund ? pt * 2.3 : nil, height: pt * 2.3)
      .background(grund, in: Capsule())
      .background { if fokus { Weichschatten(farbe: rot ? Ton.rot : Ton.heute, kraft: 0.45, weit: 22).equatable() } }
      .opacity(geht ? 1 : 0.4)
      .scaleEffect(c.isPressed ? 0.95 : fokus ? 1.08 : 1).animation(.spring(duration: 0.28, bounce: 0.3), value: fokus)
  }
}
/* Karte zum Bedienen: gewählt mit kräftigem Rand, im Fokus Bernstein, größer und davor */
struct Fernkarte: ButtonStyle {
  let gewaehlt: Bool; var rund = Fern.rund, wachse: CGFloat = 1.06, innen = EdgeInsets(top: 14, leading: 14, bottom: 18, trailing: 14), grund = Ton.karte, schatten = false
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    let form = RoundedRectangle(cornerRadius: rund, style: .continuous)
    c.label.foregroundStyle(Ton.fg).padding(innen).background(grund, in: form)
      .overlay(form.strokeBorder(fokus ? Ton.heute : gewaehlt ? Ton.fg : .clear, lineWidth: fokus ? 6 : 4))
      .background { if fokus { Weichschatten(farbe: Ton.heute, kraft: 0.35, weit: 26, rund: rund).equatable() } else if schatten { Weichschatten(kraft: 0.18, weit: 18, y: 6, rund: rund).equatable() } }
      .scaleEffect(c.isPressed ? 0.97 : fokus ? wachse : 1).animation(.spring(duration: 0.28, bounce: 0.25), value: fokus).zIndex(fokus ? 1 : 0)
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
    .padding(6).background(Ton.karte, in: Capsule())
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
      ForEach(Array(namen.enumerated()), id: \.offset) { i, n in Button { setze(i) } label: { Text(n) }.buttonStyle(Reihenpille(gewaehlt: i == wahl, raum: pille, pt: 26)) }
    }
    .padding(5).background(Ton.mulde, in: Capsule()).animation(.spring(duration: 0.32, bounce: 0.22), value: wahl)
  }
}
struct Fernstufen: View {
  let zahl: String, einheit: String, um: (Double) -> Void
  var body: some View {
    HStack(spacing: 14) {
      Button { um(-1) } label: { Image(systemName: "minus") }.buttonStyle(Fernknopf(rund: true)).buttonRepeatBehavior(.enabled).accessibilityLabel("weniger")
      Ziffer(zahl: zahl, einheit: einheit, pt: 46).frame(width: 200).animation(.snappy(duration: 0.18), value: zahl)
      Button { um(1) } label: { Image(systemName: "plus") }.buttonStyle(Fernknopf(rund: true)).buttonRepeatBehavior(.enabled).accessibilityLabel("mehr")
    }
  }
}
/* Eine Zeile der Einstellungen: links der Name, rechts, was man daran dreht. Über die ganze Breite ein Fokusbereich. */
struct Fernzeile<Rechts: View>: View {
  let name: String; var unter: String? = nil; var farbe = Ton.fg2; var letzte = false; @ViewBuilder let rechts: Rechts
  var body: some View {
    HStack(spacing: 24) {
      VStack(alignment: .leading, spacing: 2) {
        Text(name).font(.s(31, .medium)); if let u = unter { Text(u).font(.s(25)).foregroundStyle(farbe).contentTransition(.numericText()) }
      }.lineLimit(1).minimumScaleFactor(0.8)
      Spacer(minLength: 16); rechts
    }
    .frame(height: 104).frame(maxWidth: .infinity)
    .overlay(alignment: .bottom) { if !letzte { Rectangle().fill(Ton.linie).frame(height: 2) } }
    .focusSection()
  }
}

/* ---------- Kacheln, Held, Zahlen ---------- */
struct Fernkachel<Inhalt: View>: View {
  var hoch = true                      // füllt die Höhe, die da ist
  @ViewBuilder let inhalt: Inhalt
  var body: some View { inhalt.padding(Fern.innen).frame(maxWidth: .infinity, maxHeight: hoch ? .infinity : nil, alignment: .topLeading).background(Ton.karte, in: RoundedRectangle(cornerRadius: Fern.rund, style: .continuous)) }
}
struct Fernkopf: View {
  let text: String; var rechts = ""
  var body: some View { HStack(alignment: .firstTextBaseline) { Text(text).font(.s(28, .semibold)); Spacer(minLength: 12); if !rechts.isEmpty { Text(rechts).font(.s(25)).foregroundStyle(Ton.fg2) } }.lineLimit(1) }
}
/* Der Held: die eine Fläche mit Verlauf, wie am iPhone. Oben Name und Zahl, darunter sein Bild. */
struct Fernheld<Inhalt: View>: View {
  let saat: Int; @ViewBuilder let inhalt: Inhalt
  var body: some View {
    VStack(alignment: .leading, spacing: 0) { inhalt }.padding(Fern.innen + 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).foregroundStyle(Auf.fg)
      .background { Heldgrund(saat: saat, mass: Fern.mass, rund: Fern.rund + 6) }
  }
}
struct Fernheldkopf: View {
  let name: String, zahl: String; var einheit = "", um: Um? = nil, unter = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(name).font(.s(29, .medium)).foregroundStyle(Auf.fg2)
      Ziffer(zahl: zahl, einheit: einheit, pt: 104, farbe: Auf.fg, leise: Auf.leise, breit: true)
      if um != nil || !unter.isEmpty { HStack(spacing: 16) { if let um { Fernchip(um: um) }; if !unter.isEmpty { Text(unter).font(.s(27)).foregroundStyle(Auf.fg2) } } }
    }.lineLimit(1)
  }
}
struct Fernchip: View {
  let um: Um
  var body: some View { HStack(spacing: 7) { Image(systemName: um.hoch ? "arrow.up.right" : "arrow.down.right").font(.s(20, .bold)); Text(um.text).font(.s(25, .semibold)) }.foregroundStyle(um.gut == true ? Auf.gut : um.gut == false ? Auf.achtung : Auf.fg).padding(.horizontal, 18).frame(height: 46).background(Auf.chip, in: Capsule()).fixedSize() }
}
/* Ein Wert in einer Kachel oder auf dem Helden: Name, Zahl, darunter ein Wort */
struct Fernzahl: View {
  let schild: String, zahl: String; var einheit = "", unter: String? = nil, farbe = Ton.fg, unterFarbe = Ton.fg2; var pt: CGFloat = 60, held = false
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(schild).font(.s(25)).foregroundStyle(held ? Auf.fg2 : Ton.fg2)
      Ziffer(zahl: zahl, einheit: einheit, pt: pt, farbe: held && farbe == Ton.fg ? Auf.fg : farbe, leise: held ? Auf.leise : Ton.fg3)
      if let u = unter { Text(u).font(.s(25)).foregroundStyle(held ? Auf.fg2 : unterFarbe) }
    }.lineLimit(1)
  }
}
/* Dünne Striche, je Wert einer, wie auf den Helden am iPhone; sie wachsen einmal hoch */
struct Fernstriche: View {
  let s: [Strich]; var an: Int? = nil, hoch: Double? = nil, held = true, breit: CGFloat = 26, marken: [Double] = []
  @Environment(\.accessibilityReduceMotion) private var ruhig
  @State private var p = 0.0
  var body: some View {
    StrichBild(s: s, hoch: max(hoch ?? s.map(\.summe).max() ?? 1, 0.001), an: an, dimmt: false, held: held, breit: breit, oben: 12, marken: marken, p: p, mass: Fern.mass)
      .onAppear { if ruhig { p = 1 } else { withAnimation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.9).delay(0.05)) { p = 1 } } }
  }
}
/* Worte unter den Strichen: links, wo es anfängt, rechts, wo es aufhört */
struct Fernfuss: View { let links: String, rechts: String; var held = true; var body: some View { HStack { Text(links); Spacer(); Text(rechts) }.font(.s(24)).foregroundStyle(held ? Auf.fg2 : Ton.fg2).lineLimit(1).padding(.top, 12) } }
struct Fernlinie: View {
  let werte: [Double]; var farbe = Ton.fg; var tief = 0.0, hoch: Double? = nil, flaeche = true, breite: CGFloat = 4, punkt = false
  var body: some View {
    Canvas { c, g in
      guard werte.count > 1 else { return }
      let sp = max((hoch ?? (werte.max() ?? 1) * 1.08) - tief, 0.001), rand: CGFloat = punkt ? 9 : 0
      func p(_ i: Int) -> CGPoint { CGPoint(x: (g.width - rand) * CGFloat(i) / CGFloat(werte.count - 1), y: g.height * (1 - CGFloat((werte[i] - tief) / sp))) }
      var l = Path(); l.move(to: p(0)); for i in 1..<werte.count { l.addLine(to: p(i)) }
      if flaeche {
        var f = l; f.addLine(to: CGPoint(x: g.width - rand, y: g.height)); f.addLine(to: CGPoint(x: 0, y: g.height)); f.closeSubpath()
        c.fill(f, with: .linearGradient(Gradient(colors: [farbe.opacity(0.26), farbe.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      }
      c.stroke(l, with: .color(farbe), style: StrokeStyle(lineWidth: breite, lineCap: .round, lineJoin: .round))
      if punkt { let q = p(werte.count - 1); c.fill(Path(ellipseIn: CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)), with: .color(farbe)) }
    }
  }
}
/* Säulen mit Namen darunter und Zahl darüber; die gewählte leuchtet */
struct Fernsaeulen: View {
  struct Saeule { var name: String, wert: Double, zahl: String; var hell = false, farbe: Color? = nil, dahinter: Double? = nil }
  let saeulen: [Saeule]; var breite: CGFloat = 60, held = false
  var body: some View {
    let hoch = max(1, saeulen.map { max($0.wert, $0.dahinter ?? 0) }.max() ?? 1), voll = held ? Auf.fg : Ton.fg, leise = held ? Auf.fg2 : Ton.fg2
    GeometryReader { g in
      HStack(alignment: .bottom, spacing: 0) {
        ForEach(saeulen.indices, id: \.self) { i in
          let s = saeulen[i], raum = g.size.height - 84
          VStack(spacing: 8) {
            Text(s.zahl).font(.s(25, s.hell ? .semibold : .regular)).foregroundStyle(s.hell ? voll : leise)
            ZStack(alignment: .bottom) {
              if let d = s.dahinter { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(voll.opacity(0.18)).frame(height: max(6, raum * CGFloat(d / hoch))) }
              RoundedRectangle(cornerRadius: 9, style: .continuous).fill(s.farbe ?? voll.opacity(s.hell ? 1 : held ? 0.55 : 0.28)).frame(height: max(6, raum * CGFloat(s.wert / hoch)))
            }.frame(maxWidth: breite)
            Text(s.name).font(.s(24, s.hell ? .semibold : .regular)).foregroundStyle(s.hell ? voll : leise)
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
