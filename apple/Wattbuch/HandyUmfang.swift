/* Umfang: Kilometer, Höhenmeter und Zeit im Sattel (Wunsch von Lukas, 23.12.2026: nach oben). In der Analyse die drei Summen
   gegen den Zeitraum davor und jeder Tag als Strich, auf der Seite dahinter Woche für Woche, der Vergleich und die größten Fahrten. */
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
/* In der Analyse */
struct UmfangKarte: View {
  @Environment(Modell.self) private var m
  let s: Spanne, heute: Int
  @State private var wahl: Int?
  var body: some View {
    let von = stuecke(m, s, heute).z[0].von, ganz = summe(m.alle, von: von, bis: heute), davor = summe(m.alle, von: 2 * von - heute - 1, bis: von - 1)
    /* bis drei Monate ein Strich je Tag, darüber je Woche */
    let je = heute - von > 100 ? 7 : 1, start = je == 7 ? montag(von) : von, n = min(110, (heute - start) / je + 1), ab = heute - start >= n * je ? montag(heute) - 7 * (n - 1) : start
    /* je Strich die Kilometer nach Härte, leicht unten, hart oben */
    let nach = m.alle.reduce(into: [[Double]](repeating: [0, 0, 0, 0], count: n)) { r, f in let i = (tagVon(f) - ab) / je; if tagVon(f) >= ab && i < n { r[i][f.stufe] += f.km } }, km = nach.map { $0.reduce(0, +) }
    let da = Haerte.allCases.filter { h in nach.contains { $0[h.rawValue] > 0 } }
    Kachel {
      VStack(alignment: .leading, spacing: 14) {
        NavigationLink(value: Wohin.umfang) {
          VStack(alignment: .leading, spacing: 12) {
            Kopf(text: "Umfang", rechts: ganz.n == 1 ? "1 Fahrt" : "\(ganz.n) Fahrten", pfeil: true)
            HStack(alignment: .top, spacing: 8) {
              ForEach(Mass.allCases, id: \.self) { a in
                let x = a.von(ganz), y = a.von(davor), d = y > 0 ? runde((x / y - 1) * 100) : 0
                Kennwert(zahl: a.text(x), einheit: a.einheit, schild: a.name, pt: 27, um: s == .alles || y <= 0 || d == 0 ? nil : Um(text: "\(fmt(abs(d))) %", hoch: d > 0, gut: d > 0 ? true : nil))
              }
            }
          }.contentShape(Rectangle())
        }.buttonStyle(Griff())
        VStack(spacing: 6) {
          Striche(s: nach.map { x in Strich(Haerte.allCases.filter { x[$0.rawValue] > 0 }.map { .init(wert: x[$0.rawValue], farbe: $0.farbe) }) }, wahl: $wahl, ruhe: km.indices.max { km[$0] < km[$1] }, held: false, breit: 9, stellen: km.indices.filter { km[$0] > 0 }) { i in Blase(zahl: fmt(km[i], 1), einheit: "km", unter: je == 7 ? "Woche ab \(tagText(ab + 7 * i, "d. MMM"))" : tagText(ab + i, "EE d. MMM")) }.frame(height: 142).id(s)
          AchseText(texte: tagAchse(ab, heute))
        }
        if !da.isEmpty { Schluessel(teile: da.map { ($0.name, $0.farbe) }) }
      }
    }.onChange(of: s) { wahl = nil }
  }
}
struct UmfangSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var was = Mass.km
  @State private var tag: Int?
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), (z, art) = stuecke(m, s, heute), von = z[0].von, n = heute - von + 1, im = m.alle.filter { tagVon($0) >= von }
    let ganz = summe(m.alle, von: von, bis: heute), davor = summe(m.alle, von: von - n, bis: von - 1), x = was.von(ganz), y = was.von(davor), d = y > 0 && s != .alles ? runde((x / y - 1) * 100) : 0
    Unterseite(titel: "Umfang") {
      SpannenWahl(s: Binding(get: { s }, set: { wahl = nil; tag = nil; s = $0 }))
      Wahlreihe(namen: Mass.allCases.map(\.name), wahl: Binding(get: { was.rawValue }, set: { was = Mass(rawValue: $0) ?? .km }))
      Held(name: ganz.n == 1 ? "1 Fahrt" : "\(ganz.n) Fahrten", zahl: was.text(x), einheit: was.einheit, um: d == 0 ? nil : Um(text: "\(fmt(abs(d))) %", hoch: d > 0, gut: d > 0 ? true : nil), unter: d == 0 ? "" : "gegen davor") { EmptyView() } bild: {
        VStack(spacing: 8) {
          Striche(s: z.indices.map { Strich(was.von(z[$0]), Auf.fg.opacity($0 == z.count - 1 ? 0.45 : 0.88)) }, wahl: $wahl, ruhe: z.indices.max { was.von(z[$0]) < was.von(z[$1]) }, breit: 26) { i in Blase(zahl: was.text(was.von(z[i])), einheit: was.einheit, unter: z[i].name) }.frame(height: 190)
          AchseText(texte: art == .woche ? [tagText(z[0].von, "d. MMM"), tagText(z[z.count / 2].von, "d. MMM"), "Diese Woche"] : [z[0].kurz, z[z.count / 2].kurz, z[z.count - 1].kurz], held: true)
        }
      }.id("\(s.rawValue)\(was.rawValue)")
      if s != .alles, y > 0 { vergleich(aufgelaufen(m.alle, von: von, bis: heute, wert: was.von), aufgelaufen(m.alle, von: von - n, bis: von - 1, wert: was.von), von) }
      if let v = was.vergleich(x) { Kachel { Zeile(bild: was == .hm ? "mountain.2" : was == .km ? "map" : "clock", text: v, pfeil: false) } }
      if ganz.n > 0 { schnitt(ganz, im); groesste(im) }
    }
  }
  /* Aufgelaufen seit dem ersten Tag, gegen denselben Tag im Zeitraum davor */
  private func vergleich(_ neu: [Double], _ alt: [Double], _ von: Int) -> some View {
    let i = min(tag ?? neu.count - 1, neu.count - 1), d = was == .sek ? neu[i] - alt[i] : runde(neu[i]) - runde(alt[i])
    return Kachel {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: d >= 0 ? "Vorsprung" : "Rückstand", rechts: tag == nil ? "gegen davor" : tagText(von + i, "EE d. MMM"))
        Ziffer(zahl: (d >= 0 ? "+" : "−") + was.text(abs(d)), einheit: was.einheit, pt: 32, farbe: d >= 0 ? Ton.gut : Ton.fg)
        Diagramm(reihen: [Reihe(werte: alt, farbe: Ton.fg3, breite: 1.8), Reihe(werte: neu, farbe: Ton.fg, breite: 2.4, flaeche: true)], lo: 0, zahl: was == .sek ? { "\(fmt($0 / 3600)) h" } : nil, wahl: $tag).frame(height: 150)
        Schluessel(teile: [("jetzt", Ton.fg), ("davor", Ton.fg3)])
      }
    }
  }
  private func schnitt(_ ganz: Summe, _ im: [FahrtKurz]) -> some View {
    let innen = im.filter(\.rolle).reduce(0) { $0 + was.von($1) }, aussen = im.filter { !$0.rolle }.reduce(0) { $0 + was.von($1) }, w = Double(ganz.n)
    return Kachel {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Eine Fahrt im Schnitt")
        HStack(alignment: .top) { Kennwert(zahl: fmt(ganz.km / w, 1), einheit: "km", schild: "Kilometer"); Kennwert(zahl: fmt(ganz.hm / w), einheit: "Hm", schild: "Höhenmeter"); Kennwert(zahl: stunden(ganz.sek / w), einheit: "h", schild: "Sattel") }
        if innen > 0 && aussen > 0 {
          Teilbalken(werte: [innen, aussen], farben: [Ton.fg, Ton.fg3], hoehe: 10)
          Schluessel(teile: [("Rolle \(was.text(innen)) \(was.einheit)", Ton.fg), ("Draußen \(was.text(aussen)) \(was.einheit)", Ton.fg3)])
        }
      }
    }
  }
  private func groesste(_ im: [FahrtKurz]) -> some View {
    Kachel {
      VStack(alignment: .leading, spacing: 2) {
        Kopf(text: was == .km ? "Weiteste Fahrten" : was == .hm ? "Meiste Höhenmeter" : "Längste Fahrten").padding(.bottom, 6)
        ForEach(im.sorted { was.von($0) > was.von($1) }.prefix(5)) { f in Fahrtzeile(f: f, gross: was == .km ? nil : "\(was.text(was.von(f))) \(was.einheit)", klein: was == .km ? nil : "\(fmt(f.km, 1)) km") }
      }
    }
  }
}
#endif
