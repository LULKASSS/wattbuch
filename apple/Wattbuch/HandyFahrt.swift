/* Eine Fahrt im Einzelnen. Der Held ist ihre Leistung, ein Strich je Stück Zeit, die gestrichelte Linie die FTP. Darunter
   Karte und Höhenprofil: Ein Finger auf dem Profil zeigt die Stelle auf der Karte und in allen Kurven. Danach, was sie gebracht hat, die Zahlen, Puls, Kadenz und Höhe zur selben Stelle, die besten Stücke gegen die 90 Tage davor (Antippen
   zeigt sie im Helden), die Zonen und was Garmin weiß. Fahrten nur aus Garmin haben keine Werte je Sekunde. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct FahrtSeite: View {
  let id: String
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var b: Modell.FahrtBlick?
  @State private var stelle: Int?                                          // Stelle in den Kurven von b
  @State private var stueck: Int?
  @State private var zeiger: Double?                                       // Stelle auf der Runde, vom Finger auf dem Profil
  private static let striche = 72
  var body: some View {
    let g = m.garminZu[id], f = m.alle.first { $0.id == id }
    Unterseite(klein: f.map { wann($0.start) + ($0.rolle ? "" : ", draußen") + (b?.strava == true ? ", Strava" : id.hasPrefix("hk") ? ", Health" : id.hasPrefix("ga") ? ", Garmin" : "") } ?? "", titel: f?.name ?? b?.d.name ?? "") {
      if let b {
        let d = b.d
        held(km: d.km, zeit: d.dauer, b.watt.count > 1 ? b.watt : f?.spur ?? [], ftp: d.ftp, b: b).environment(\.stimmung, f.map { Haerte($0).stimmung } ?? .tanne)
        if !b.karte.leer { runde(b) }
        if let f { WirkungKarte(f: f, bahn: b.bahn?.id) }
        Kachel {
          werte([("Schnitt", d.avgW.map { fmt($0) }, "W"), ("Gewichtet", d.np.map { fmt($0) }, "W"), ("Anteil der FTP", d.anteil.map { fmt($0) }, "%"),
                 ("Tempo", d.kmh.map { fmt($0, 1) }, "km/h"), ("Höhe", fmt(d.hm), "Hm"), ("Punkte", fmt(d.tss), ""),
                 ("Puls", (d.hr ?? f?.hr).map { fmt($0) }, ""), ("Kadenz", d.cad.map { fmt($0) }, "")])
        }
        if b.puls.count > 1 || (b.hoehe.count > 1 && b.karte.profil == nil) || b.kadenz.count > 1 { Spuren(b: b, stelle: Binding(get: { stelle }, set: { zeiger = nil; stelle = $0 }), stueck: stueck) }
        if !b.beste.isEmpty { besteStuecke(b, f) }
        FahrtZonen(puls: f.map { pulsZonen($0, maxPuls: m.maxPuls) } ?? [], watt: b.zonen, ftp: d.ftp)
        if let g { GarminKarte(g: g) }
        Zweimal(text: "Fahrt löschen", sicher: "Wirklich löschen") { m.loescheFahrt(id); zurueck() }.padding(.top, 8)
      } else if id.hasPrefix("ga") || id.hasPrefix("hk"), let g { nurGarmin(g, f) }
    }
    .task { b = m.fahrtBlick(id) }
  }
  /* Strecke groß, darunter die Leistung über die Zeit */
  private func held(km: Double, zeit sek: Double, _ watt: [Double], ftp: Double, b: Modell.FahrtBlick?) -> some View {
    let n = min(Self.striche, watt.count), je = Double(watt.count) / Double(max(1, n)), w = (0..<n).map { i in let a = Int(Double(i) * je), e = max(a + 1, min(watt.count, Int(Double(i + 1) * je))); return watt[a..<e].reduce(0, +) / Double(e - a) }
    let hell = stueck.flatMap { k -> ClosedRange<Double>? in b.map { b in Double(b.beste[k].von)...Double(b.beste[k].von + b.beste[k].dauer) } }, jeStrich = sek / Double(max(1, n)), da = w.contains { $0 > 0 }
    return Held(name: "Strecke", zahl: fmt(km, 1), einheit: "km", unter: "in \(zeit(sek))") { EmptyView() } bild: {
      if da {
        VStack(spacing: 8) {
          Striche(s: w.indices.map { i in let mitte = (Double(i) + 0.5) * jeStrich; return Strich(w[i], hell == nil ? Auf.fg.opacity(0.85) : hell!.contains(mitte) || abs(hell!.lowerBound - mitte) < jeStrich / 2 ? Auf.gut : Auf.fg.opacity(0.35)) },
                  wahl: Binding(get: { stelle.map { min(n - 1, Int(Double($0) / je)) } }, set: { stueck = nil; zeiger = nil; stelle = $0.map { min(watt.count - 1, Int((Double($0) + 0.5) * je)) } }), ruhe: hell == nil ? w.indices.max { w[$0] < w[$1] } : nil, marken: ftp > 0 && ftp < (w.max() ?? 0) * 1.3 ? [ftp] : []) { i in Blase(zahl: fmt(w[i]), einheit: "W", unter: "bei \(zeit(Double(i) * jeStrich))") }.frame(height: 190)
          AchseText(texte: ["0:00", zeit(sek / 2), zeit(sek)], held: true)
        }
      }
    }
  }
  /* Welche Runde es war: die Karte, darunter ihr Profil; führt zur Strecke */
  private func runde(_ b: Modell.FahrtBlick) -> some View {
    let k = b.karte, hier = zeiger ?? stelle.flatMap { b.ort.indices.contains($0) ? b.ort[$0] : nil }, n = 301
    let steht = hier.flatMap { a in k.profil.map { "km \(fmt(a * $0.dist / 1000, 1)), \(fmt(hoeheBei($0, a))) m, \(fmt(steigungBei($0, a))) %" } }
    return Kachel {
      VStack(alignment: .leading, spacing: 12) {
        let kopf = Kopf(text: k.weg == nil ? "Profil" : k.strecke == nil ? "Weg" : "Runde", rechts: steht ?? k.wieWeit, farbe: steht == nil ? Ton.fg2 : Ton.fg, pfeil: k.strecke != nil)
        if let s = k.strecke { NavigationLink(value: Wohin.strecke(s)) { kopf.contentShape(Rectangle()) }.buttonStyle(Griff()) } else { kopf }
        if let w = k.weg { Landkarte(w: w, bis: k.bis, zeiger: hier).frame(height: 196) }
        if let p = k.profil {
          Streckenprofil(p: p, bis: k.bis, zeiger: hier).frame(height: 92)
            .abfahren(n, Binding(get: { zeiger.map { Int(($0 * Double(n - 1)).rounded()) } }, set: { i in
              stueck = nil; zeiger = i.map { Double($0) / Double(n - 1) }
              stelle = zeiger.flatMap { a in a > k.bis ? nil : b.ort.firstIndex { $0 >= a } }        // dieselbe Stelle in den Kurven über die Zeit
            }))
        }
      }
    }
  }
  /* Zahlen zu dritt; was es nicht gibt, fehlt */
  private func werte(_ alle: [(String, String?, String)]) -> some View {
    let da = alle.filter { $0.1 != nil }
    return VStack(alignment: .leading, spacing: 16) {
      ForEach(Array(stride(from: 0, to: da.count, by: 3)), id: \.self) { z in HStack(alignment: .top) { ForEach(0..<3, id: \.self) { s in if z + s < da.count { Kennwert(zahl: da[z + s].1!, einheit: da[z + s].2, schild: da[z + s].0) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) } } } }
    }
  }
  private func besteStuecke(_ b: Modell.FahrtBlick, _ f: FahrtKurz?) -> some View {
    let davor = f.map { wirkung($0, m.alle).davor } ?? []
    return Kachel {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: "Beste Stücke", rechts: stueck.map { "ab \(zeit(Double(b.beste[$0].von)))" } ?? "gegen dein Bestes").padding(.bottom, 6)
        ForEach(b.beste.indices, id: \.self) { i in
          let x = b.beste[i]
          Button { stelle = nil; zeiger = nil; stueck = stueck == i ? nil : i } label: { Bestzeile(dauer: x.dauer, watt: x.watt, davor: DAUERN.firstIndex(of: x.dauer).flatMap { davor.indices.contains($0) ? davor[$0] : nil }, blass: stueck != nil && stueck != i) }.buttonStyle(Griff())
        }
      }
    }
  }
  @ViewBuilder private func nurGarmin(_ g: GarminFahrt, _ f: FahrtKurz?) -> some View {
    held(km: g.km, zeit: g.zeit, f?.spur ?? [], ftp: f?.ftp ?? 0, b: nil).environment(\.stimmung, f.map { Haerte($0).stimmung } ?? .tanne)
    if let f { WirkungKarte(f: f, bahn: nil) }
    Kachel { werte([("Schnitt", g.watt.map { fmt($0) }, "W"), ("Punkte", f.map { fmt($0.tss) }, ""), ("Höhe", fmt(g.hm), "Hm"), ("Puls", (g.hr ?? f?.hr).map { fmt($0) }, ""), ("Kadenz", g.kadenz.map { fmt($0) }, "")]) }
    if let f, f.bestes.contains(where: { $0 != nil }) {
      let davor = wirkung(f, m.alle).davor
      Kachel { VStack(alignment: .leading, spacing: 0) { Kopf(text: "Beste Stücke", rechts: "gegen dein Bestes").padding(.bottom, 6); ForEach(DAUERN.indices, id: \.self) { i in if f.bestes.indices.contains(i), let w = f.bestes[i] { Bestzeile(dauer: DAUERN[i], watt: w, davor: davor[i]) } } } }
    }
    FahrtZonen(puls: f.map { pulsZonen($0, maxPuls: m.maxPuls) } ?? [], watt: g.zonen, ftp: f?.ftp ?? m.werte.ftp)
    GarminKarte(g: g)
    Zweimal(text: "Fahrt ausblenden", sicher: "Wirklich ausblenden") { m.blendeAus(id); zurueck() }.padding(.top, 8)
  }
}

/* Puls, Kadenz, Reserve und, wenn kein Profil da ist, die Höhe untereinander; ein Finger fährt alle zugleich ab, auch die Leistung im Helden */
struct Spuren: View {
  let b: Modell.FahrtBlick; @Binding var stelle: Int?; let stueck: Int?
  private struct Spur { var name: String, einheit: String, werte: [Double], farbe: Color, hoehe: CGFloat, lo: Double?, hi: Double?, ruhe: String }
  var body: some View {
    let z = spuren, n = z.map(\.werte.count).max() ?? 0, bis = b.d.dauer > 0 ? b.d.dauer : Double(n) * b.schritt
    let hell = stueck.map { i -> Range<Int> in let x = b.beste[i], a = Int(Double(x.von) / b.schritt); return a..<max(a, min(n - 1, Int(Double(x.von + x.dauer) / b.schritt))) }
    let watt = stelle.flatMap { b.watt.indices.contains($0) ? ", \(fmt(b.watt[$0])) W" : nil } ?? ""
    Kachel {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Verlauf", rechts: stelle.map { zeit(Double($0) * b.schritt) + watt })
        ForEach(z.indices, id: \.self) { i in
          let r = z[i], w = stelle.flatMap { r.werte.indices.contains($0) ? r.werte[$0] : nil }
          VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) { Text(r.name).font(.s(14)).foregroundStyle(Ton.fg2); Spacer(); Ziffer(zahl: w.map { fmt($0) } ?? r.ruhe, einheit: r.einheit, pt: 17) }
            Diagramm(reihen: [Reihe(werte: r.werte, farbe: r.farbe, breite: 1.7, flaeche: true)], lo: r.lo, hi: r.hi, hell: hell, zeigeZahlen: false, jetzt: false, wahl: $stelle).frame(height: r.hoehe)
          }
        }
        AchseText(texte: ["0:00", zeit(bis / 2), zeit(bis)])
      }
    }
  }
  private var spuren: [Spur] {
    let zone = { (w: [Double]) in (w.filter { $0 > 0 }.min() ?? 0, w.max() ?? 1) }
    var z: [Spur] = []
    if b.puls.count > 1 { let g = zone(b.puls); z.append(Spur(name: "Puls", einheit: "/min", werte: b.puls, farbe: Ton.rot, hoehe: 74, lo: g.0 - 6, hi: g.1 + 4, ruhe: "max \(fmt(g.1))")) }
    if b.kadenz.count > 1 { z.append(Spur(name: "Kadenz", einheit: "/min", werte: b.kadenz, farbe: Ton.fg, hoehe: 50, lo: 0, hi: nil, ruhe: "max \(fmt(b.kadenz.max() ?? 0))")) }
    if b.reserve.count > 1, (b.reserve.min() ?? 100) < 97 { z.append(Spur(name: "Reserve", einheit: "%", werte: b.reserve, farbe: Ton.heute, hoehe: 50, lo: 0, hi: 104, ruhe: "min \(fmt(b.reserve.min() ?? 0))")) }
    if b.hoehe.count > 1, b.karte.profil == nil { let g = zone(b.hoehe); z.append(Spur(name: "Höhe", einheit: "m", werte: b.hoehe, farbe: Ton.fg3, hoehe: 58, lo: g.0 - 5, hi: max(g.1 + 4, g.0 + 30), ruhe: "max \(fmt(g.1))")) }
    return z
  }
}
/* Eine Dauer: Watt, und wie nah sie am Besten der 90 Tage davor lag; darüber ist sie grün */
struct Bestzeile: View {
  let dauer: Int, watt: Double, davor: Double?; var blass = false
  var body: some View {
    let a = davor.map { watt / max($0, 1) }, neu = (a ?? 0) > 1
    HStack(spacing: 10) {
      Text(dauerText(dauer)).font(.s(14.5)).foregroundStyle(Ton.fg2).frame(width: 50, alignment: .leading)
      Text("\(fmt(watt)) W").font(.s(15.5, .medium)).frame(width: 60, alignment: .leading)
      if let a { Bahnbalken(anteil: a, farbe: neu ? Ton.gut : Ton.fg) } else { Spacer() }
      Text(a.map { $0 > 1 ? "stärkste" : "\(fmt($0 * 100)) %" } ?? "").font(.s(14, neu ? .medium : .regular)).foregroundStyle(neu ? Ton.gut : Ton.fg2).frame(width: 60, alignment: .trailing)
    }.lineLimit(1).frame(height: 40).opacity(blass ? 0.4 : 1).contentShape(Rectangle())
  }
}
/* Was die Fahrt war und gebracht hat: ein Wort, darunter was besonders war */
struct WirkungKarte: View {
  @Environment(Modell.self) private var m
  let f: FahrtKurz, bahn: String?
  var body: some View {
    let w = wirkung(f, m.alle), p = punkte(w)
    Kachel {
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 10) { Capsule().fill(Haerte(f).farbe).frame(width: 5, height: 24); Text(w.wort).font(.s(28, .medium)).tracking(-0.8) }
        ForEach(p, id: \.text) { x in Zeile(bild: x.bild, text: x.text, farbe: x.gut ? Ton.gut : Ton.fg, pfeil: false) }
      }
    }
  }
  private func punkte(_ w: Wirkung) -> [(bild: String, text: String, gut: Bool)] {
    var out: [(bild: String, text: String, gut: Bool)] = []
    if let i = w.staerkste.last { out.append(("arrow.up.right", "Stärkste \(dauerText(DAUERN[i])) seit 90 Tagen", true)) }
    if let bahn {
      let l = m.streckeBlick(bahn)?.laeufe.filter { $0.zeit != nil } ?? []
      if l.count > 1, let i = l.firstIndex(where: { $0.id == f.id }) { out.append(("flag", i == 0 ? "Bestzeit auf dieser Strecke" : "Platz \(i + 1) von \(l.count), \(zeit(l[i].zeit! - l[0].zeit!)) zurück", i == 0)) }
    }
    if let a = w.haerterAls { let n = Int((a * 10).rounded()); out.append(("flame", n >= 9 ? "Eine deiner härtesten" : n <= 1 ? "Eine deiner leichtesten" : "Härter als \(n) von 10", false)) }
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
      let a = da[min(wahl, da.count - 1)], sek = a == .puls ? puls : watt
      Kachel {
        VStack(alignment: .leading, spacing: 12) {
          Kopf(text: da.count > 1 ? "Zonen" : a == .puls ? "Pulszonen" : "Wattzonen")
          if da.count > 1 { Wahlreihe(namen: da.map(\.name), wahl: $wahl, innen: true) }
          Teilbalken(werte: sek, farben: a.farben)
          ZonenTafel(art: a, sek: sek, basis: a == .puls ? m.maxPuls : ftp).padding(.bottom, -6)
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
      Kachel {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Garmin", rechts: Self.wort(g.wirkung))
          if g.te != nil || g.teAnaerob != nil {
            VStack(spacing: 10) { ForEach([("Aerob", g.te), ("Anaerob", g.teAnaerob)], id: \.0) { x in if let t = x.1 { HStack(spacing: 10) { Text(x.0).font(.s(14.5)).foregroundStyle(Ton.fg2).frame(width: 66, alignment: .leading); Bahnbalken(anteil: t / 5); Text(fmt(t, 1)).font(.s(15.5, .medium)).frame(width: 34, alignment: .trailing) } } } }
          }
          HStack(alignment: .top) {
            if let l = g.last { Kennwert(zahl: fmt(l), einheit: "", schild: "Trainingslast") }
            if let x = g.bb { Kennwert(zahl: wandel(x), einheit: "", schild: "Body Battery") }
            if let x = g.links { Kennwert(zahl: "\(fmt(x))/\(fmt(100 - x))", einheit: "", schild: "Links / rechts") }
            else if let x = g.kcal { Kennwert(zahl: fmt(x), einheit: "kcal", schild: "Verbrauch") }
          }
        }
      }
    }
  }
}
#endif
