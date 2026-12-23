/* Eine Fahrt im Einzelnen: alle Kurven übereinander und mit einem Finger gemeinsam abzufahren, die besten Stücke zum
   Antippen (leuchten in den Kurven auf) und wie nah sie am Besten der 90 Tage davor lagen, dazu was Garmin weiß. Zuerst
   stehen da vier Gipfel: wie nah die Fahrt am eigenen Besten war, und wo sie es überragt. Fahrten, die es nur bei Garmin gibt, haben keine Sekundenwerte und zeigen nur Kennzahlen und Zonen. */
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
    let g = m.garminZu[id], f = m.alle.first { $0.id == id }
    Unterseite(bild: Landschaft(licht: f.map { .um($0.start) } ?? .abend, zug: f?.zug ?? .huegel(1), hitze: f?.hitze ?? [], kamm: 236, saat: f?.saat ?? 1, spalten: 22), hoehe: 400) {
      Himmelwort(klein: f.map { wann($0.start) + ($0.rolle ? "" : ", draußen") + (b?.strava == true ? ", Strava" : id.hasPrefix("hk") ? ", Health" : id.hasPrefix("ga") ? ", Garmin" : "") } ?? "", gross: f?.name ?? b?.d.name ?? "", pt: 44)
    } inhalt: {
      if let b {
        let d = b.d
        if let f { WirkungKarte(f: f, bahn: b.bahn?.id) }
        Abschnitt {
          VStack(spacing: 16) {
            HStack(alignment: .top) { Kennwert(zahl: fmt(d.km, 1), einheit: "km", schild: "Strecke", pt: 40); Kennwert(zahl: zeit(d.dauer), einheit: "", schild: "Zeit", pt: 40) }
            HStack(alignment: .top) { Kennwert(zahl: d.avgW.map { fmt($0) } ?? "–", einheit: "W", schild: d.geschaetzt ? "Schnitt, geschätzt" : "Schnitt", pt: 40); Kennwert(zahl: fmt(d.tss), einheit: "", schild: "Punkte", pt: 40) }
            Trenner()
            HStack(alignment: .top) {
              Kennwert(zahl: d.np.map { fmt($0) } ?? "–", einheit: "W", schild: "Gewichtet", pt: 23)
              Kennwert(zahl: d.anteil.map { fmt($0) } ?? "–", einheit: "%", schild: "der FTP", pt: 23)
              Kennwert(zahl: d.kmh.map { fmt($0, 1) } ?? "–", einheit: "km/h", schild: "Tempo", pt: 23)
            }
            HStack(alignment: .top) {
              Kennwert(zahl: fmt(d.hm), einheit: "Hm", schild: "Höhe", pt: 23)
              Kennwert(zahl: (d.hr ?? m.alle.first { $0.id == id }?.hr).map { fmt($0) } ?? "–", einheit: "", schild: "Puls", pt: 23)
              Kennwert(zahl: d.cad.map { fmt($0) } ?? "–", einheit: "", schild: "Kadenz", pt: 23)
            }
          }
        }
        if b.watt.count > 1 || b.puls.count > 1 { Spuren(b: b, stelle: $stelle, stueck: stueck) }
        if !b.beste.isEmpty { besteStuecke(b, f) }
        if let bahn = b.bahn, b.ueber.contains(where: { $0 != nil }) {
          NavigationLink(value: Wohin.strecke(bahn.id)) {
            Abschnitt {
              VStack(alignment: .leading, spacing: 10) {
                Kopf(text: "Auf der Strecke", rechts: bahn.name, pfeil: true)
                ZStack { Hoehe(ele: bahn.ele); Linie(mitLuecken: b.ueber, farbe: Farbe.bernstein, abNull: true, flaeche: false) }.frame(height: 130)
                AchseText(texte: ["0", "\(fmt(bahn.dist / 2000, 1))", "\(fmt(bahn.dist / 1000, 1)) km"])
              }
            }
          }.buttonStyle(Griff())
        }
        FahrtZonen(puls: m.alle.first { $0.id == id }.map { pulsZonen($0, maxPuls: m.maxPuls) } ?? [], watt: b.zonen, ftp: d.ftp)
        if let g { GarminKarte(g: g) }
        Button(sicher ? "Wirklich löschen" : "Fahrt löschen") { if sicher { m.loescheFahrt(id); zurueck() } else { sicher = true } }
          .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 18)
      } else if id.hasPrefix("ga") || id.hasPrefix("hk"), let g { nurGarmin(g) }
    }
    .task { b = m.fahrtBlick(id) }
  }
  private func besteStuecke(_ b: Modell.FahrtBlick, _ f: FahrtKurz?) -> some View {
    let davor = f.map { wirkung($0, m.alle).davor } ?? []
    return Abschnitt {
      VStack(alignment: .leading, spacing: 4) {
        Kopf(text: "Beste Stücke", rechts: stueck.map { "ab \(zeit(Double(b.beste[$0].von)))" } ?? "gegen dein Bestes", farbe: stueck == nil ? Farbe.fg2 : Farbe.hell).padding(.bottom, 4)
        ForEach(b.beste.indices, id: \.self) { i in
          let x = b.beste[i]
          Button { stelle = nil; stueck = stueck == i ? nil : i } label: { Bestzeile(dauer: x.dauer, watt: x.watt, davor: DAUERN.firstIndex(of: x.dauer).flatMap { davor.indices.contains($0) ? davor[$0] : nil }, blass: stueck != nil && stueck != i) }.buttonStyle(Griff())
        }
      }
    }
  }
  @ViewBuilder private func nurGarmin(_ g: GarminFahrt) -> some View {
    let f = m.alle.first { $0.id == id }
    if let f { WirkungKarte(f: f, bahn: nil) }
    Abschnitt {
      VStack(spacing: 16) {
        HStack(alignment: .top) { Kennwert(zahl: fmt(g.km, 1), einheit: "km", schild: "Strecke", pt: 40); Kennwert(zahl: zeit(g.zeit), einheit: "", schild: "Zeit", pt: 40) }
        HStack(alignment: .top) { Kennwert(zahl: g.watt.map { fmt($0) } ?? "–", einheit: "W", schild: "Schnitt", pt: 40); Kennwert(zahl: f.map { fmt($0.tss) } ?? "–", einheit: "", schild: "Punkte", pt: 40) }
        Trenner()
        HStack(alignment: .top) { Kennwert(zahl: (g.hr ?? f?.hr).map { fmt($0) } ?? "–", einheit: "", schild: "Puls", pt: 23); Kennwert(zahl: fmt(g.hm), einheit: "Hm", schild: "Höhe", pt: 23); Kennwert(zahl: g.kadenz.map { fmt($0) } ?? "–", einheit: "", schild: "Kadenz", pt: 23) }
      }
    }
    if let f, f.bestes.contains(where: { $0 != nil }) {
      let davor = wirkung(f, m.alle).davor
      Abschnitt { VStack(alignment: .leading, spacing: 4) { Kopf(text: "Beste Stücke", rechts: "gegen dein Bestes").padding(.bottom, 4); ForEach(DAUERN.indices, id: \.self) { i in if f.bestes.indices.contains(i), let w = f.bestes[i] { Bestzeile(dauer: DAUERN[i], watt: w, davor: davor[i]) } } } }
    }
    FahrtZonen(puls: f.map { pulsZonen($0, maxPuls: m.maxPuls) } ?? [], watt: g.zonen, ftp: f?.ftp ?? m.werte.ftp)
    GarminKarte(g: g)
    Button(sicher ? "Wirklich ausblenden" : "Fahrt ausblenden") { if sicher { m.blendeAus(id); zurueck() } else { sicher = true } }
      .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 18)
  }
}

/* Watt, Puls, Kadenz, Reserve und Höhe untereinander; ein Finger fährt alle zugleich ab */
struct Spuren: View {
  let b: Modell.FahrtBlick; @Binding var stelle: Int?; let stueck: Int?
  private struct Zeile { var name: String, einheit: String, werte: [Double], farbe: Color, hoehe: CGFloat, marke: (wert: Double, name: String)?, lo: Double?, hi: Double?, ruhe: String; var ruheEinheit: String? }
  var body: some View {
    let z = zeilen, n = z.map(\.werte.count).max() ?? 0, bis = b.d.dauer > 0 ? b.d.dauer : Double(n) * b.schritt
    let hell = stueck.map { i -> Range<Int> in let x = b.beste[i], a = Int(Double(x.von) / b.schritt); return a..<max(a, min(n - 1, Int(Double(x.von + x.dauer) / b.schritt))) }
    Abschnitt {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Verlauf", rechts: stelle.map { zeit(Double($0) * b.schritt) } ?? zeit(bis), farbe: stelle == nil ? Farbe.fg2 : Farbe.hell)
        VStack(spacing: 14) {
          ForEach(z.indices, id: \.self) { i in
            let r = z[i], w = stelle.flatMap { r.werte.indices.contains($0) ? r.werte[$0] : nil }
            VStack(spacing: 5) {
              HStack(alignment: .firstTextBaseline, spacing: 6) {
                Capsule().fill(r.farbe).frame(width: 14, height: 4).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }
                Text(r.name).font(.manrope(14, .semibold)).foregroundStyle(Farbe.fg2); Spacer()
                Text(w.map { fmt($0) } ?? r.ruhe).font(.sora(17, .semibold)).foregroundStyle(w == nil ? Farbe.fg2 : Farbe.fg); Text(w == nil ? r.ruheEinheit ?? r.einheit : r.einheit).font(.manrope(13)).foregroundStyle(Farbe.fg2)
              }
              Diagramm(reihen: [Reihe(werte: r.werte, farbe: r.farbe, breite: 1.7, flaeche: true)], marke: r.marke, lo: r.lo, hi: r.hi, hell: hell, zeigeZahlen: i == 0, jetzt: false, wahl: $stelle).frame(height: r.hoehe)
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
/* Eine Dauer: Watt, und wie nah sie am Besten der 90 Tage davor lag; darüber ist sie grün */
struct Bestzeile: View {
  let dauer: Int, watt: Double, davor: Double?; var blass = false
  var body: some View {
    let a = davor.map { watt / max($0, 1) }, neu = (a ?? 0) > 1
    HStack(spacing: 10) {
      Text(dauerText(dauer)).font(.manrope(13.5, .bold)).foregroundStyle(Farbe.fg2).frame(width: 48, alignment: .leading)
      Text("\(fmt(watt)) W").font(.sora(14.5, .semibold)).frame(width: 62, alignment: .leading)
      Bahnbalken(anteil: a ?? 1, farbe: (neu ? Farbe.gut : Farbe.bernstein).opacity(a == nil ? 0.35 : 1), hoehe: 10)
      Text(a.map { $0 > 1 ? "stärkste" : "\(fmt($0 * 100)) %" } ?? "").font(.manrope(13.5, .bold)).foregroundStyle(neu ? Farbe.gut : Farbe.fg2).frame(width: 62, alignment: .trailing)
    }.lineLimit(1).padding(.vertical, 6).opacity(blass ? 0.4 : 1).contentShape(Rectangle())
  }
}
/* Was die Fahrt war und gebracht hat: ein Wort, vier Gipfel gegen das Beste der 90 Tage davor, was besonders war */
struct WirkungKarte: View {
  @Environment(Modell.self) private var m
  let f: FahrtKurz, bahn: String?
  var body: some View {
    let w = wirkung(f, m.alle), da = Gipfelwerk.stellen.filter { f.bestes.indices.contains($0) && f.bestes[$0] != nil }.count >= 3
    VStack(alignment: .leading, spacing: 18) {
      HStack(alignment: .firstTextBaseline) { Text(w.wort).gross(36).foregroundStyle(Farbe.hell); Spacer(); if da { Text("gegen dein Bestes").font(.manrope(14, .semibold)).foregroundStyle(Ton.geist) } }
      if da { Gipfelwerk(alt: w.davor, neu: f.bestes, anteil: true, hoehe: 190) }
      ForEach(punkte(w), id: \.text) { x in
        HStack(spacing: 12) {
          Image(systemName: x.bild).font(.system(size: 14, weight: .bold)).foregroundStyle(x.gut ? Farbe.gut : Farbe.hell).frame(width: 34, height: 34).background((x.gut ? Farbe.gut : Farbe.hell).opacity(0.15), in: Circle())
          Text(x.text).font(.manrope(16, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
      }
    }
  }
  private func punkte(_ w: Wirkung) -> [(bild: String, text: String, gut: Bool)] {
    var out: [(bild: String, text: String, gut: Bool)] = []
    if let i = w.staerkste.last { out.append(("arrow.up.right", "Stärkste \(dauerText(DAUERN[i])) seit 90 Tagen", true)) }
    if let bahn {
      let l = m.streckeBlick(bahn)?.laeufe.filter { $0.zeit != nil } ?? []
      if l.count > 1, let i = l.firstIndex(where: { $0.id == f.id }) { out.append(("flag.checkered", i == 0 ? "Bestzeit auf dieser Strecke" : "Platz \(i + 1) von \(l.count), \(zeit(l[i].zeit! - l[0].zeit!)) zurück", i == 0)) }
    }
    if let a = w.haerterAls { let n = Int((a * 10).rounded()); out.append(("flame.fill", n >= 9 ? "Eine deiner härtesten" : n <= 1 ? "Eine deiner leichtesten" : "Härter als \(n) von 10", false)) }
    return out
  }
}
/* Zeit je Zone, nach Puls und nach Watt; was es nicht gibt, fehlt */
struct FahrtZonen: View {
  @Environment(Modell.self) private var m
  let puls: [Double], watt: [Double], ftp: Double
  @State private var wahl = 0
  var body: some View {
    let da = Zonenart.allCases.filter { ($0 == .puls ? puls : watt).reduce(0, +) > 0 }
    if !da.isEmpty {
      let a = da[min(wahl, da.count - 1)]
      Abschnitt {
        VStack(alignment: .leading, spacing: 12) {
          Kopf(text: a == .puls ? "Pulszonen" : "Wattzonen")
          if da.count > 1 { Wahlreihe(namen: da.map(\.name), wahl: $wahl) }
          ZonenTafel(art: a, sek: a == .puls ? puls : watt, basis: a == .puls ? m.maxPuls : ftp)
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
    if g.te != nil || g.last != nil || g.bb != nil {
      Abschnitt {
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
        }
      }
    }
  }
}
#endif
