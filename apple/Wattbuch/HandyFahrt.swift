/* Eine Fahrt im Einzelnen: alle Kurven übereinander und mit einem Finger gemeinsam abzufahren, die besten Stücke zum
   Antippen (leuchten in den Kurven auf), die Leistungskurve der Fahrt gegen die letzten 90 Tage und was Garmin dazu
   weiß. Fahrten, die es nur bei Garmin gibt, haben keine Sekundenwerte und zeigen nur Kennzahlen und Zonen. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct FahrtSeite: View {
  let id: String
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var b: Modell.FahrtBlick?
  @State private var sicher = false
  @State private var stelle: Int?
  @State private var stueck: Int?
  var body: some View {
    let g = m.garminZu[id]
    Unterseite(himmel: true) {
      if let b {
        let d = b.d
        kopf(wann(d.start) + (b.rolle ? "" : " · draußen") + (b.strava ? " · Strava" : ""), d.name)
        Karte {
          VStack(spacing: 16) {
            HStack(alignment: .top) { Kennwert(zahl: fmt(d.km, 1), einheit: "km", schild: "Strecke", pt: 36); Kennwert(zahl: zeit(d.dauer), einheit: "", schild: "Zeit", pt: 36) }
            HStack(alignment: .top) { Kennwert(zahl: d.avgW.map { fmt($0) } ?? "–", einheit: "W", schild: d.geschaetzt ? "Schnitt, geschätzt" : "Schnitt", pt: 36); Kennwert(zahl: fmt(d.tss), einheit: "", schild: "Punkte", pt: 36) }
            Trenner()
            HStack(alignment: .top) {
              Kennwert(zahl: d.np.map { fmt($0) } ?? "–", einheit: "W", schild: "Gewichtet", pt: 21)
              Kennwert(zahl: d.anteil.map { fmt($0) } ?? "–", einheit: "%", schild: "der FTP", pt: 21)
              Kennwert(zahl: d.kmh.map { fmt($0, 1) } ?? "–", einheit: "km/h", schild: "Tempo", pt: 21)
            }
            HStack(alignment: .top) {
              Kennwert(zahl: fmt(d.hm), einheit: "Hm", schild: "Höhe", pt: 21)
              Kennwert(zahl: d.hr.map { fmt($0) } ?? g?.hr.map { fmt($0) } ?? "–", einheit: "", schild: "Puls", pt: 21)
              Kennwert(zahl: d.cad.map { fmt($0) } ?? "–", einheit: "", schild: "Kadenz", pt: 21)
            }
          }
        }
        if b.watt.count > 1 || b.puls.count > 1 { Spuren(b: b, stelle: $stelle, stueck: stueck) }
        if !b.beste.isEmpty { besteStuecke(b) }
        if let bahn = b.bahn, b.ueber.contains(where: { $0 != nil }) {
          NavigationLink(value: Wohin.strecke(bahn.id)) {
            Karte {
              VStack(alignment: .leading, spacing: 10) {
                Kopf(text: "Auf der Strecke", rechts: bahn.name, pfeil: true)
                ZStack { Hoehe(ele: bahn.ele); Linie(mitLuecken: b.ueber, farbe: Farbe.bernstein, abNull: true, flaeche: false) }.frame(height: 130)
                AchseText(texte: ["0", "\(fmt(bahn.dist / 2000, 1))", "\(fmt(bahn.dist / 1000, 1)) km"])
              }
            }
          }.buttonStyle(.plain)
        }
        FahrtKurve(kurve: b.kurve)
        if b.zonen.reduce(0, +) > 0 { Karte { VStack(alignment: .leading, spacing: 10) { Kopf(text: "Zonen"); ZonenListe(sek: b.zonen, ftp: d.ftp) } } }
        if b.effizienz != nil || b.entkopplung != nil {
          Karte {
            VStack(alignment: .leading, spacing: 12) {
              Kopf(text: "Ausdauer")
              HStack(alignment: .top) {
                if let e = b.effizienz { Kennwert(zahl: fmt(e, 2), einheit: "", schild: "Watt je Herzschlag", pt: 28) }
                if let x = b.entkopplung { Kennwert(zahl: wandel(x, 1), einheit: "%", schild: "Puls läuft davon", farbe: x < 5 ? Farbe.gut : x < 10 ? Farbe.fg : Farbe.bernstein, pt: 28) }
              }
            }
          }
        }
        if let g { GarminKarte(g: g) }
        Button(sicher ? "Wirklich löschen" : "Fahrt löschen") { if sicher { m.loescheFahrt(id); zurueck() } else { sicher = true } }
          .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 18)
      } else if id.hasPrefix("ga"), let g { nurGarmin(g) }
    }
    .task { b = m.fahrtBlick(id) }
  }
  private func kopf(_ ober: String, _ name: String) -> some View {
    VStack(alignment: .leading, spacing: 4) { Text(ober).schild(11); Text(name).gross(34).lineLimit(2).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 12)
  }
  private func besteStuecke(_ b: Modell.FahrtBlick) -> some View {
    let hoch = max(b.beste.map(\.watt).max() ?? 1, 1)
    return Karte {
      VStack(alignment: .leading, spacing: 4) {
        Kopf(text: "Beste Stücke", rechts: stueck.map { "ab \(zeit(Double(b.beste[$0].von)))" } ?? " ", farbe: Farbe.hell).padding(.bottom, 4)
        ForEach(b.beste.indices, id: \.self) { i in
          let x = b.beste[i]
          Button { stelle = nil; stueck = stueck == i ? nil : i } label: {
            HStack(spacing: 10) {
              Text(dauerText(x.dauer)).font(.manrope(13.5, .bold)).foregroundStyle(stueck == i ? Farbe.fg : Farbe.fg2).frame(width: 52, alignment: .leading)
              Bahnbalken(anteil: x.watt / hoch, farbe: stueck == nil || stueck == i ? Farbe.bernstein : Farbe.bernstein.opacity(0.4), hoehe: 10)
              Text("\(fmt(x.watt)) W").font(.sora(14.5, .semibold)).frame(width: 66, alignment: .trailing)
            }.padding(.vertical, 5).contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
      }
    }
  }
  @ViewBuilder private func nurGarmin(_ g: GarminFahrt) -> some View {
    let f = m.alle.first { $0.id == id }
    kopf(wann(g.start) + (g.rolle ? "" : " · draußen") + " · Garmin", g.name)
    Karte {
      VStack(spacing: 16) {
        HStack(alignment: .top) { Kennwert(zahl: fmt(g.km, 1), einheit: "km", schild: "Strecke", pt: 36); Kennwert(zahl: zeit(g.zeit), einheit: "", schild: "Zeit", pt: 36) }
        HStack(alignment: .top) { Kennwert(zahl: g.watt.map { fmt($0) } ?? "–", einheit: "W", schild: "Schnitt", pt: 36); Kennwert(zahl: f.map { fmt($0.tss) } ?? "–", einheit: "", schild: "Punkte", pt: 36) }
        Trenner()
        HStack(alignment: .top) { Kennwert(zahl: g.hr.map { fmt($0) } ?? "–", einheit: "", schild: "Puls", pt: 21); Kennwert(zahl: fmt(g.hm), einheit: "Hm", schild: "Höhe", pt: 21); Kennwert(zahl: g.kadenz.map { fmt($0) } ?? "–", einheit: "", schild: "Kadenz", pt: 21) }
      }
    }
    FahrtKurve(kurve: g.bestes)
    if g.zonen.count == ZONEN.count, g.zonen.reduce(0, +) > 0 { Karte { VStack(alignment: .leading, spacing: 10) { Kopf(text: "Zonen"); ZonenListe(sek: g.zonen, ftp: f?.ftp ?? m.werte.ftp) } } }
    GarminKarte(g: g)
  }
}

/* Watt, Puls, Kadenz, Reserve und Höhe untereinander; ein Finger fährt alle zugleich ab */
struct Spuren: View {
  let b: Modell.FahrtBlick; @Binding var stelle: Int?; let stueck: Int?
  private struct Zeile { var name: String, einheit: String, werte: [Double], farbe: Color, hoehe: CGFloat, marke: (wert: Double, name: String)?, lo: Double?, hi: Double?, ruhe: String; var ruheEinheit: String? }
  var body: some View {
    let z = zeilen, n = z.map(\.werte.count).max() ?? 0, bis = b.d.dauer > 0 ? b.d.dauer : Double(n) * b.schritt
    let hell = stueck.map { i -> Range<Int> in let x = b.beste[i], a = Int(Double(x.von) / b.schritt); return a..<max(a, min(n - 1, Int(Double(x.von + x.dauer) / b.schritt))) }
    Karte {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Verlauf", rechts: stelle.map { zeit(Double($0) * b.schritt) } ?? zeit(bis), farbe: stelle == nil ? Farbe.fg2 : Farbe.hell)
        VStack(spacing: 14) {
          ForEach(z.indices, id: \.self) { i in
            let r = z[i], w = stelle.flatMap { r.werte.indices.contains($0) ? r.werte[$0] : nil }
            VStack(spacing: 5) {
              HStack(alignment: .firstTextBaseline, spacing: 6) {
                Capsule().fill(r.farbe).frame(width: 14, height: 4).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                Text(r.name).font(.manrope(12, .semibold)).foregroundStyle(Farbe.fg2); Spacer()
                Text(w.map { fmt($0) } ?? r.ruhe).font(.sora(16, .semibold)).foregroundStyle(w == nil ? Farbe.fg2 : Farbe.fg); Text(w == nil ? r.ruheEinheit ?? r.einheit : r.einheit).font(.manrope(11.5)).foregroundStyle(Farbe.fg2)
              }
              Diagramm(reihen: [Reihe(werte: r.werte, farbe: r.farbe, breite: 1.7, flaeche: true)], marke: r.marke, lo: r.lo, hi: r.hi, hell: hell, zeigeZahlen: i == 0, wahl: $stelle).frame(height: r.hoehe)
            }
          }
        }
        AchseText(texte: ["0:00", zeit(bis / 2), zeit(bis)])
      }
    }
  }
  private var zeilen: [Zeile] {
    let d = b.d, zone = { (w: [Double]) in (w.filter { $0 > 0 }.min() ?? 0, w.max() ?? 1) }
    var z: [Zeile] = []
    if b.watt.count > 1 { z.append(Zeile(name: "Leistung", einheit: "W", werte: b.watt, farbe: Farbe.bernstein, hoehe: 120, marke: (d.ftp, "FTP"), lo: 0, hi: nil, ruhe: "Ø \(fmt(d.avgW ?? 0))")) }
    if b.puls.count > 1 { let g = zone(b.puls); z.append(Zeile(name: "Puls", einheit: "/min", werte: b.puls, farbe: Ton.glut, hoehe: 58, marke: nil, lo: g.0 - 6, hi: g.1 + 4, ruhe: "max \(fmt(g.1))")) }
    if b.kadenz.count > 1 { z.append(Zeile(name: "Kadenz", einheit: "/min", werte: b.kadenz, farbe: Farbe.kuehl, hoehe: 46, marke: nil, lo: 0, hi: nil, ruhe: d.cad.map { "Ø \(fmt($0))" } ?? "")) }
    if b.reserve.count > 1, (b.reserve.min() ?? 100) < 97 { z.append(Zeile(name: "Reserve", einheit: "%", werte: b.reserve, farbe: Farbe.hell, hoehe: 46, marke: nil, lo: 0, hi: 104, ruhe: "min \(fmt(b.reserve.min() ?? 0))")) }
    if b.hoehe.count > 1 { let g = zone(b.hoehe); z.append(Zeile(name: "Höhe", einheit: "m", werte: b.hoehe, farbe: Ton.rose, hoehe: 58, marke: nil, lo: g.0 - 5, hi: max(g.1 + 4, g.0 + 30), ruhe: fmt(d.hm), ruheEinheit: "Hm")) }
    return z
  }
}
/* Die Leistungskurve dieser Fahrt gegen die der letzten 90 Tage */
struct FahrtKurve: View {
  @Environment(Modell.self) private var m
  let kurve: [Double?]
  @State private var wahl = 4
  var body: some View {
    if kurve.count == DAUERN.count, kurve.compactMap({ $0 }).count >= 3 {
      let v = leistungskurve(m.alle, ab: heuteTag() - 90), i = min(wahl, DAUERN.count - 1), anteil = kurve[i].flatMap { a in v[i].map { a / max($0, 1) * 100 } }
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Leistungskurve", rechts: dauerText(DAUERN[i]), farbe: Farbe.hell)
          HStack(alignment: .top) {
            Kennwert(zahl: kurve[i].map { fmt($0) } ?? "–", einheit: "W", schild: "Diese Fahrt", farbe: kurve[i] != nil && kurve[i] == v[i] ? Farbe.gut : Farbe.fg, pt: 30)
            Kennwert(zahl: v[i].map { fmt($0) } ?? "–", einheit: "W", schild: "90 Tage", pt: 24)
            Kennwert(zahl: anteil.map { fmt($0) } ?? "–", einheit: "%", schild: "davon", pt: 24)
          }
          LeistungBild(jung: kurve, alle: v, wahl: $wahl).frame(height: 150)
          Schluessel(teile: [("Diese Fahrt", Farbe.bernstein), ("90 Tage", Farbe.hell.opacity(0.5))])
        }
      }
    }
  }
}
/* Was Garmin über die Fahrt weiß */
struct GarminKarte: View {
  let g: GarminFahrt
  static func wort(_ w: String?) -> String? {
    switch w { case "RECOVERY": "Erholung"; case "AEROBIC_BASE": "Grundlage"; case "TEMPO": "Tempo"; case "LACTATE_THRESHOLD": "Schwelle"; case "VO2MAX": "VO2max"; case "ANAEROBIC_CAPACITY": "Anaerob"; case "SPEED": "Sprint"; default: nil }
  }
  var body: some View {
    let hz = g.pulsZonen, s = hz.reduce(0, +)
    if g.te != nil || g.last != nil || g.bb != nil || s > 0 {
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Garmin", rechts: Self.wort(g.wirkung), farbe: Farbe.hell)
          if g.te != nil || g.teAnaerob != nil {
            VStack(spacing: 9) { ForEach([("Aerob", g.te), ("Anaerob", g.teAnaerob)], id: \.0) { x in if let t = x.1 { HStack(spacing: 10) { Text(x.0).font(.manrope(13.5, .semibold)).foregroundStyle(Farbe.fg2).frame(width: 66, alignment: .leading); Bahnbalken(anteil: t / 5, farbe: Farbe.bernstein, hoehe: 10); Text(fmt(t, 1)).font(.sora(15, .semibold)).frame(width: 34, alignment: .trailing) } } } }
          }
          HStack(alignment: .top) {
            if let l = g.last { Kennwert(zahl: fmt(l), einheit: "", schild: "Trainingslast", pt: 24) }
            if let x = g.bb { Kennwert(zahl: wandel(x), einheit: "", schild: "Body Battery", pt: 24) }
            if let x = g.links { Kennwert(zahl: "\(fmt(x))/\(fmt(100 - x))", einheit: "", schild: "Links / rechts", pt: 24) }
            else if let x = g.kcal { Kennwert(zahl: fmt(x), einheit: "kcal", schild: "Verbrauch", pt: 24) }
          }
          if s > 0 {
            VStack(alignment: .leading, spacing: 7) {
              Text("Pulszonen").font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.8))
              Teilbalken(werte: hz, farben: hz.indices.map { Farbe.hell.opacity(0.22 + 0.78 * Double($0) / Double(max(hz.count - 1, 1))) })
              HStack(spacing: 0) { ForEach(hz.indices, id: \.self) { i in VStack(alignment: .leading, spacing: 1) { Text("Z\(i + 1)").font(.manrope(11, .bold)).foregroundStyle(Farbe.fg2); Text(zeit(hz[i])).font(.sora(12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.7) }.frame(maxWidth: .infinity, alignment: .leading) } }
            }
          }
        }
      }
    }
  }
}
#endif
