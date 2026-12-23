/* Umfang: Kilometer, Höhenmeter und Zeit im Sattel als Kamm von Woche zu Woche (Wunsch von Lukas, 23.12.2026: nach
   oben, und schöner). In der Analyse stehen nur die Summen gegen davor, das Gebirge und das Rennen auf der Seite dahinter. */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Mass: Int, CaseIterable {
  case km, hm, sek
  var name: String { ["Kilometer", "Höhenmeter", "Sattel"][rawValue] }
  var einheit: String { ["km", "Hm", "h"][rawValue] }
  func von(_ f: FahrtKurz) -> Double { switch self { case .km: f.km; case .hm: f.hm; case .sek: f.zeit } }
  func von(_ z: Zeitraum) -> Double { switch self { case .km: z.km; case .hm: z.hm; case .sek: z.sek } }
  func von(_ s: Summe) -> Double { switch self { case .km: s.km; case .hm: s.hm; case .sek: s.sek } }
  func text(_ v: Double) -> String { self == .sek ? stunden(v) : fmt(v) }
  /* womit man es vergleichen kann; klein bleibt ohne */
  func vergleich(_ v: Double) -> String? {
    switch self {
    case .km: v >= 585 ? "\(fmt(v / 585, 1)) × Berlin–München" : nil
    case .hm: v >= 8849 ? "\(fmt(v / 8849, 1)) × Everest" : v >= 2962 ? "\(fmt(v / 2962, 1)) × Zugspitze" : nil
    case .sek: v >= 86400 ? "\(fmt(v / 86400, 1)) Tage am Stück" : nil
    }
  }
}
/* Der Zeitraum in Wochen, Monaten oder Jahren */
@MainActor private func stuecke(_ m: Modell, _ s: Spanne, _ heute: Int) -> (z: [Zeitraum], art: ZeitArt) {
  let jahre = 1 + (Int(tagText(heute, "yyyy")) ?? 0) - (m.alle.map(\.start).min().flatMap { Int($0.prefix(4)) } ?? 0)
  let art: ZeitArt = s == .alles && jahre > 2 ? .jahr : s == .alles || s == .jahr ? .monat : .woche   // „Alles“ erst ab drei Jahren in Jahren
  return (zeitraeume(m.alle, art, heute: heute, n: s == .wochen6 ? 6 : s == .monate3 ? 13 : art == .monat ? (s == .jahr || jahre < 2 ? 12 : 24) : min(12, jahre)), art)
}
/* Alles, was Bild und Zahlen brauchen, einmal gerechnet */
@MainActor struct UmfangBlick {
  let z: [Zeitraum], art: ZeitArt, von: Int, ganz: Summe, davor: Summe, s: Spanne, was: Mass, x: Int?
  init(_ m: Modell, _ s: Spanne, _ was: Mass, _ wahl: Int?, _ heute: Int) {
    (z, art) = stuecke(m, s, heute); von = z[0].von; self.s = s; self.was = was; x = wahl.map { [n = z.count] in min($0, n - 1) }
    ganz = summe(m.alle, von: von, bis: heute); davor = summe(m.alle, von: 2 * von - heute - 1, bis: von - 1)
  }
  var teil: Zeitraum? { x.map { z[$0] } }
  func wert(_ a: Mass) -> Double { teil.map(a.von) ?? a.von(ganz) }
  /* Der Kamm geht von Woche zu Woche; die laufende ist noch nicht fertig und deshalb nur gepunktet */
  static let jetztX: CGFloat = 0.94
  var bild: Landschaft {
    let w = z.map(was.von), n = w.count, hi = max(w.max() ?? 1, 0.001) * 1.02, x1 = Self.jetztX * CGFloat(n - 2) / CGFloat(max(1, n - 1))
    guard n > 2 else { return Landschaft(licht: .um(Date()), zug: .aus(w, lo: 0, hi: hi, bis: Self.jetztX, unten: 0.2, oben: 0.92), kamm: 236, saat: 11, spalten: 20) }
    return Landschaft(licht: .um(Date()), zug: .aus(Array(w.dropLast()), lo: 0, hi: hi, bis: x1, unten: 0.2, oben: 0.92), hitze: w.dropLast().map { 0.25 + 0.75 * $0 / hi },
                      voraus: .aus(Array(w.suffix(2)), lo: 0, hi: hi, von: x1, bis: Self.jetztX, unten: 0.2, oben: 0.92), stelle: x.map { Self.jetztX * CGFloat($0) / CGFloat(n - 1) }, kamm: 236, saat: 11, spalten: max(18, min(30, n * 2)))
  }
  var unter: String {
    if let t = teil { return t.n == 1 ? "1 Fahrt" : "\(t.n) Fahrten" }
    let alt = was.von(davor), d = alt > 0 && s != .alles ? "\(wandel(runde((was.von(ganz) / alt - 1) * 100))) % gegen davor" : nil
    return [d, was.vergleich(was.von(ganz))].compactMap { $0 }.joined(separator: ", ")
  }
}
struct UmfangOben: View {
  let b: UmfangBlick; @Binding var s: Spanne; @Binding var wahl: Int?
  var body: some View {
    ZStack(alignment: .topLeading) {
      GeometryReader { g in Color.clear.abfahren(b.z.count, $wahl, rechts: g.size.width * (1 - UmfangBlick.jetztX)) }.frame(height: 236).padding(.horizontal, -RAND).frame(maxHeight: .infinity, alignment: .bottom)
      VStack(alignment: .leading, spacing: 20) {
        SpannenWahl(s: Binding(get: { s }, set: { wahl = nil; s = $0 }))
        let wort = Himmelwort(klein: b.teil.map { $0.name } ?? (b.ganz.n == 1 ? "1 Fahrt" : "\(b.ganz.n) Fahrten"), unter: b.unter, gross: b.was.text(b.wert(b.was)), einheit: b.was.einheit, pt: 74)
        wort.allowsHitTesting(false)
      }
      AchseText(texte: [b.z[0].kurz, b.z[b.z.count / 2].kurz, b.art == .woche ? "Diese Woche" : b.z[b.z.count - 1].kurz]).frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false)
    }
  }
}
/* In der Analyse: Kilometer, Höhenmeter und Sattel gegen den Zeitraum davor, darunter jede Fahrt als Perle an ihrem Tag */
struct UmfangKarte: View {
  @Environment(Modell.self) private var m
  let s: Spanne, heute: Int
  @State private var wahl: Int?
  var body: some View {
    let b = UmfangBlick(m, s, .km, nil, heute), wochen = s == .wochen6 ? 6 : s == .monate3 ? 13 : s == .jahr ? 52 : min(104, max(13, (heute - b.von) / 7 + 1)), am = wahl.map { t in m.alle.filter { tagVon($0) == t } } ?? []
    VStack(alignment: .leading, spacing: 16) {
      NavigationLink(value: Wohin.umfang) {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Umfang", pfeil: true)
          HStack(alignment: .top, spacing: 8) {
            ForEach(Mass.allCases, id: \.self) { a in
              let x = a.von(b.ganz), y = a.von(b.davor), d = y > 0 ? runde((x / y - 1) * 100) : 0
              Richtungswert(zahl: a.text(x), einheit: a.einheit, schild: a.name, um: s == .alles || y <= 0 || d == 0 ? nil : "\(fmt(abs(d))) %", hoch: d > 0, gut: d > 0 ? true : nil)
            }
          }
        }.contentShape(Rectangle())
      }.buttonStyle(Griff())
      Perlen(fahrten: m.alle, heute: heute, wochen: wochen, wahl: $wahl).id(s).padding(.top, 4)
      ZStack {
        if wahl == nil { if wochen <= 26 { AchseText(texte: tagAchse(montag(heute) - 7 * (wochen - 1), heute)) } else { PerlenFarben().frame(maxWidth: .infinity, alignment: .leading) } }
        if let t = wahl, let f = am.first {
          NavigationLink(value: Wohin.fahrt(f.id)) {
            HStack(spacing: 8) { Text(tagText(t, "EE d. MMM")).foregroundStyle(Farbe.fg2); Text(f.name).lineLimit(1); Spacer(); Text("\(fmt(am.reduce(0) { $0 + $1.km }, 1)) km"); Text("\(stunden(am.reduce(0) { $0 + $1.zeit })) h"); Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)) }.font(.manrope(15, .bold)).contentShape(Rectangle())
          }.buttonStyle(Griff())
        }
      }.frame(height: 24)
      if wochen <= 26 { PerlenFarben() }
    }.onChange(of: s) { wahl = nil }
  }
}
/* Die drei Maße nebeneinander: Antippen baut das Gebirge um */
struct Massreihe: View {
  let b: UmfangBlick; @Binding var was: Mass
  var body: some View {
    HStack(alignment: .top, spacing: 8) {
      ForEach(Mass.allCases, id: \.self) { a in
        let an = a == b.was
        Button { withAnimation(.snappy(duration: 0.3)) { was = a } } label: {
          VStack(alignment: .leading, spacing: 3) {
            Capsule().fill(an ? Farbe.bernstein : Farbe.fg.opacity(0.14)).frame(height: 3).padding(.bottom, 7)
            HStack(alignment: .firstTextBaseline, spacing: 3) { Text(a.text(b.wert(a))).gross(25).contentTransition(.numericText()); Text(a.einheit).font(.manrope(13)).foregroundStyle(Farbe.fg2) }.lineLimit(1).minimumScaleFactor(0.6)
            Text(a.name).font(.manrope(13.5, .semibold)).foregroundStyle(an ? Farbe.bernstein : Farbe.fg2)
          }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(Griff())
      }
    }.sensoryFeedback(.selection, trigger: was)
  }
}
/* Der Zeitraum gegen den davor als Rennen: Es läuft einmal ab, danach zieht der Finger die beiden durch die Tage */
struct Rennen: View {
  let neu: [Double], alt: [Double], was: Mass; @Binding var wahl: Int?
  @State private var p = 0.0
  var body: some View {
    let n = neu.count, t = wahl.map { Double($0) / Double(max(1, n - 1)) } ?? p, i = min(n - 1, wahl ?? n - 1), d = was == .sek ? neu[i] - alt[i] : runde(neu[i]) - runde(alt[i])
    VStack(spacing: 12) {
      RennenBild(neu: neu, alt: alt, t: t).frame(height: 84).padding(.top, 18).padding(.horizontal, -RAND).abfahren(n, $wahl)
      HStack(alignment: .bottom) {
        Kennwert(zahl: was.text(neu[i]), einheit: was.einheit, schild: "heute", pt: 34)
        Kennwert(zahl: was.text(alt[i]), einheit: was.einheit, schild: "damals", farbe: Ton.geist, pt: 24).padding(.bottom, 2)
        Kennwert(zahl: (d >= 0 ? "+" : "−") + was.text(abs(d)), einheit: was.einheit, schild: d >= 0 ? "Vorsprung" : "Rückstand", farbe: d >= 0 ? Farbe.gut : Farbe.fg2, pt: 24).padding(.bottom, 2)
      }
    }.waechst($p, 2.6)
  }
}
private struct RennenBild: View, Animatable {
  let neu: [Double], alt: [Double]; nonisolated var t: Double
  nonisolated var animatableData: Double { get { t } set { t = newValue } }
  private static let zug = Zug((0...9).map { CGPoint(x: CGFloat($0) / 9, y: 0.62 + 0.26 * (CGFloat(wurf($0, 12)) - 0.5)) })
  var body: some View {
    let hi = max(neu.last ?? 1, alt.last ?? 1, 0.001), wo = { (w: [Double]) -> Double in let x = t * Double(w.count - 1), i = min(w.count - 1, Int(x)), j = min(w.count - 1, i + 1); return 0.12 + 0.76 * (w[i] + (w[j] - w[i]) * (x - Double(i))) / hi }
    ZStack {
      Kamm(zug: Self.zug, hell: FELS.hell, dunkel: FELS.dunkel, spalten: 20, reihen: 3, saat: 12).equatable()
      Wegbild(zug: Self.zug, r: Wegstand(heute: CGFloat(wo(neu)), damals: CGFloat(wo(alt))), bis: 1)
    }
  }
}
struct UmfangSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var was = Mass.km
  @State private var tag: Int?
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), b = UmfangBlick(m, s, was, wahl, heute), von = b.von, n = heute - von + 1, im = m.alle.filter { tagVon($0) >= von }, ganz = b.ganz
    let neu = aufgelaufen(m.alle, von: von, bis: heute, wert: was.von), alt = aufgelaufen(m.alle, von: von - n, bis: von - 1, wert: was.von), i = min(tag ?? n - 1, n - 1)
    Unterseite(bild: b.bild, hoehe: 500) { UmfangOben(b: b, s: $s, wahl: $wahl) } inhalt: {
      Massreihe(b: b, was: $was)
      if s != .alles, let ziel = alt.last, ziel > 0 {
        VStack(alignment: .leading, spacing: 12) {
          Kopf(text: "Rennen gegen davor", rechts: tag == nil ? "Heute" : "Tag \(i + 1)", farbe: tag == nil ? Farbe.fg2 : Farbe.hell)
          Rennen(neu: neu, alt: alt, was: was, wahl: $tag)
        }.id("\(s.rawValue)\(was.rawValue)")
      }
      if ganz.n > 0 {
        let innen = im.filter(\.rolle).reduce(0) { $0 + was.von($1) }, aussen = im.filter { !$0.rolle }.reduce(0) { $0 + was.von($1) }, w = Double(ganz.n)
        Abschnitt {
          VStack(alignment: .leading, spacing: 14) {
            Kopf(text: "Eine Fahrt im Schnitt")
            HStack(alignment: .top) { Kennwert(zahl: fmt(ganz.km / w, 1), einheit: "km", schild: "Kilometer", pt: 26); Kennwert(zahl: fmt(ganz.hm / w), einheit: "Hm", schild: "Höhenmeter", pt: 26); Kennwert(zahl: stunden(ganz.sek / w), einheit: "h", schild: "Sattel", pt: 26) }
            if innen > 0 && aussen > 0 {
              Trenner()
              Teilbalken(werte: [innen, aussen], farben: [Farbe.bernstein, Farbe.kuehl])
              HStack { Kennwert(zahl: was.text(innen), einheit: was.einheit, schild: "Rolle", farbe: Farbe.bernstein, pt: 22); Kennwert(zahl: was.text(aussen), einheit: was.einheit, schild: "Draußen", farbe: Farbe.kuehl, pt: 22) }
            }
          }
        }
        Abschnitt {
          VStack(alignment: .leading, spacing: 4) {
            Kopf(text: "Die größten Fahrten").padding(.bottom, 6)
            let oben = im.sorted { was.von($0) > was.von($1) }.prefix(5), hoch = max(oben.first.map(was.von) ?? 1, 0.001)
            ForEach(oben) { f in
              NavigationLink(value: Wohin.fahrt(f.id)) {
                VStack(spacing: 6) {
                  HStack { Text(f.name).font(.manrope(15, .semibold)).lineLimit(1); Text(wann(f.start)).font(.manrope(12.5)).foregroundStyle(Farbe.fg2).lineLimit(1); Spacer(minLength: 6); Text("\(was.text(was.von(f))) \(was.einheit)").font(.sora(15, .semibold)).fixedSize() }
                  Bahnbalken(anteil: was.von(f) / hoch, farbe: Farbe.bernstein.opacity(0.85), hoehe: 5)
                }.padding(.vertical, 7).contentShape(Rectangle())
              }.buttonStyle(Griff())
            }
          }
        }
      }
    }
  }
}
#endif
