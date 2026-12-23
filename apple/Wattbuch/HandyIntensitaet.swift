/* Intensität: wie viel Zeit in welcher Zone, einmal nach Puls und einmal nach Watt (Wunsch von Lukas, 23.12.2026). In der
   Analyse beide als Balken, dahinter die Seite: jede Zone mit Grenzen, Zeit und Anteil, die Wochen, die härtesten Fahrten.
   Eine Zone antippen heißt: nur sie, überall auf der Seite. */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Zonenart: Int, CaseIterable {
  case puls, watt
  var name: String { self == .puls ? "Puls" : "Watt" }
  var namen: [String] { self == .puls ? PULSZONEN.map(\.name) : ZONEN.map(\.name) }
  /* Puls wie auf der Uhr: grau, blau, grün, orange, rot */
  var farben: [Color] { self == .puls ? [Color(red: 0.62, green: 0.58, blue: 0.62), Farbe.kuehl, Farbe.gut, Farbe.bernstein, Farbe.rot] : Ton.zonen }
  /* basis = Maximalpuls oder FTP */
  func grenze(_ i: Int, _ basis: Double) -> String {
    if self == .puls { let a = runde(PULSZONEN[i].ab * basis); return i == 0 ? "bis \(fmt(runde(PULSZONEN[1].ab * basis) - 1))" : i + 1 < PULSZONEN.count ? "\(fmt(a))–\(fmt(runde(PULSZONEN[i + 1].ab * basis) - 1))" : "ab \(fmt(a))" }
    let a = i == 0 ? 0 : runde(ZONEN[i - 1].bis * basis); return ZONEN[i].bis.isFinite ? "\(fmt(a))–\(fmt(runde(ZONEN[i].bis * basis))) W" : "ab \(fmt(a)) W"
  }
  @MainActor func basis(_ m: Modell) -> Double { self == .puls ? m.maxPuls : m.werte.ftp }
  @MainActor func lies(_ m: Modell) -> (FahrtKurz) -> [Double] { let p = m.maxPuls; return self == .puls ? { pulsZonen($0, maxPuls: p) } : { $0.zonen } }
}
/* Zone für Zone zusammengezählt; was keine Zonen hat, zählt nicht */
private func zusammen(_ l: [[Double]], _ n: Int) -> [Double] {
  var out = [Double](repeating: 0, count: n)
  for z in l where z.count == n { for i in 0..<n { out[i] += z[i] } }
  return out
}
/* Jede Zone eine Zeile: Name, Grenzen, Balken, Anteil, Zeit */
struct ZonenTafel: View {
  let art: Zonenart, sek: [Double], basis: Double; var wahl: Binding<Int?>? = nil
  var body: some View {
    let hoch = max(sek.max() ?? 1, 1), s = max(sek.reduce(0, +), 1)
    VStack(spacing: 2) {
      ForEach(sek.indices, id: \.self) { i in
        let zeile = HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 0) { Text(art.namen[i]).font(.manrope(15, .bold)).lineLimit(1); Text(art.grenze(i, basis)).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }.frame(width: 96, alignment: .leading)
          Bahnbalken(anteil: sek[i] / hoch, farbe: sek[i] > 0 ? art.farben[i] : .clear, hoehe: 12)
          Text(sek[i] > 0 ? "\(fmt(sek[i] / s * 100)) %" : "–").font(.sora(14, .semibold)).frame(width: 46, alignment: .trailing)
          Text(sek[i] > 0 ? (s > 6 * 3600 ? stunden(sek[i]) + " h" : zeit(sek[i])) : "").font(.manrope(12, .semibold)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.8).frame(width: 52, alignment: .trailing)
        }.padding(.vertical, 6).opacity(wahl?.wrappedValue == nil || wahl?.wrappedValue == i ? 1 : 0.4).contentShape(Rectangle())
        if let wahl { Button { withAnimation(.easeOut(duration: 0.2)) { wahl.wrappedValue = wahl.wrappedValue == i ? nil : i } } label: { zeile }.buttonStyle(Griff()) } else { zeile }
      }
    }
  }
}
struct IntensitaetKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int
  private var summen: [(a: Zonenart, z: [Double])] {
    let ab = heuteTag() - tage + 1, im = m.alle.filter { tagVon($0) >= ab }
    return Zonenart.allCases.compactMap { a in let z = zusammen(im.map(a.lies(m)), a.namen.count); return z.contains { $0 > 0 } ? (a, z) : nil }
  }
  var body: some View {
    let t = summen
    if !t.isEmpty {
      NavigationLink(value: Wohin.intensitaet) {
        Abschnitt {
          VStack(alignment: .leading, spacing: 18) {
            Kopf(text: "Wie hart fährst du?", pfeil: true)
            if let v = Verteilung(t[0].z) { Antwort(wort: v.wort, satz: v.rat) }
            ForEach(t, id: \.a) { x in
              let s = x.z.reduce(0, +), top = x.z.indices.max { x.z[$0] < x.z[$1] }!
              VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                  Text(x.a.name).font(.manrope(15, .bold)); Spacer()
                  Text("\(fmt(x.z[top] / s * 100)) %").font(.sora(17, .semibold)); Text(x.a.namen[top]).font(.manrope(13, .semibold)).foregroundStyle(x.a.farben[top])
                }
                Teilbalken(werte: x.z, farben: x.a.farben, hoehe: 18)
              }
            }
          }.contentShape(Rectangle())
        }
      }.buttonStyle(Griff())
    }
  }
}
struct IntensitaetSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var gewaehlt: Zonenart?
  @State private var zone: Int?
  @State private var woche: Int?
  var body: some View {
    let art = gewaehlt ?? (m.alle.contains { !pulsZonen($0, maxPuls: m.maxPuls).isEmpty } ? .puls : .watt)
    let heute = heuteTag(), n = min(104, max(6, (s.tage(m.alle, heute: heute) + 6) / 7)), lies = art.lies(m), w = zonenWochen(m.alle, heute: heute, n: n, stufen: art.namen.count, zonen: lies)
    let x = woche.map { w[min($0, w.count - 1)] }, z = x?.sek ?? zusammen(w.map(\.sek), art.namen.count), v = Verteilung(z), summe = z.reduce(0, +)
    let von = x?.mo ?? w[0].mo, bis = x.map { $0.mo + 6 } ?? heute
    /* Der Kamm: Stunden je Woche; je heller die Linie glüht, desto mehr davon war mittel oder hart */
    let std = duenner(w.map { $0.summe / 3600 }, 30), hart = duenner(w.map { u in Verteilung(u.sek).map { $0.mittel * 0.8 + $0.hart * 2.2 } ?? 0 }, 30)
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: .aus(std, lo: 0, hi: max(std.max() ?? 1, 0.5), bis: 0.9, unten: 0.24, oben: 0.9), hitze: hart, kamm: 200, saat: 14), hoehe: 350) {
      Himmelwort(klein: "Intensität", unter: v?.rat ?? "", gross: v?.wort ?? "–", pt: 46, zeilen: 2)
    } inhalt: {
      VStack(spacing: 10) {
      SpannenWahl(s: Binding(get: { s }, set: { s = $0; woche = nil }))
      Wahlreihe(namen: Zonenart.allCases.map { $0 == .puls ? "Pulszonen" : "Wattzonen" }, wahl: Binding(get: { art.rawValue }, set: { gewaehlt = Zonenart(rawValue: $0); zone = nil }))
      }
      if summe == 0 && x == nil {
        Abschnitt { VStack(alignment: .leading, spacing: 6) { Text(art == .puls ? "Noch kein Puls" : "Noch keine Watt").gross(24); if art == .puls { Text("Kommt von der Uhr, über Garmin oder Health").font(.manrope(14)).foregroundStyle(Farbe.fg2) } }.frame(maxWidth: .infinity, alignment: .leading) }
      } else {
        Abschnitt {
          VStack(alignment: .leading, spacing: 14) {
            if let v { HStack(alignment: .top) { Kennwert(zahl: fmt(v.locker * 100), einheit: "%", schild: "Locker", farbe: Farbe.kuehl); Kennwert(zahl: fmt(v.mittel * 100), einheit: "%", schild: "Mittel", farbe: Farbe.bernstein); Kennwert(zahl: fmt(v.hart * 100), einheit: "%", schild: "Hart", farbe: Farbe.rot) }.padding(.bottom, 8) }
            Kopf(text: "Zeit je Zone", rechts: (x.map { "Woche ab \(tagText($0.mo, "d. MMM")) · " } ?? "") + "\(stunden(summe)) h", farbe: x == nil ? Farbe.fg2 : Farbe.hell)
            ZonenTafel(art: art, sek: z, basis: art.basis(m), wahl: $zone)
          }
        }
        Abschnitt {
          VStack(alignment: .leading, spacing: 14) {
            Kopf(text: "Woche für Woche", rechts: x.map { u in "ab \(tagText(u.mo, "d. MMM")) · \(stunden(zone.map { u.sek[$0] } ?? u.summe)) h" } ?? zone.map { art.namen[$0] }, farbe: Farbe.hell)
            Saeulen(werte: w.map { u in zone.map { i in u.sek.indices.map { $0 == i ? u.sek[$0] : 0 } } ?? u.sek }, farben: art.farben, namen: tagAchse(w[0].mo, heute), wahl: $woche).frame(height: 170)
          }
        }
        haerteste(art, lies, von, bis)
      }
      if art == .puls { MaxpulsKarte() }
    }
  }
  /* Die Fahrten mit der meisten Zeit in der gewählten Zone, sonst in den beiden obersten */
  @ViewBuilder private func haerteste(_ art: Zonenart, _ lies: (FahrtKurz) -> [Double], _ von: Int, _ bis: Int) -> some View {
    let l = m.alle.filter { let t = tagVon($0); return t >= von && t <= bis }.compactMap { f -> (f: FahrtKurz, z: [Double], w: Double)? in
      let z = lies(f); guard !z.isEmpty else { return nil }
      return (f, z, zone.map { z[$0] } ?? z.suffix(2).reduce(0, +))
    }.filter { $0.w >= 30 }.sorted { $0.w > $1.w }.prefix(6)
    if !l.isEmpty {
      Abschnitt {
        VStack(alignment: .leading, spacing: 4) {
          Kopf(text: zone.map { "Am meisten \(art.namen[$0])" } ?? "Härteste Fahrten").padding(.bottom, 6)
          ForEach(l, id: \.f.id) { x in
            NavigationLink(value: Wohin.fahrt(x.f.id)) {
              VStack(spacing: 7) {
                HStack { Text(x.f.name).font(.manrope(15, .semibold)).lineLimit(1); Text(wann(x.f.start)).font(.manrope(13.5)).foregroundStyle(Farbe.fg2).lineLimit(1); Spacer(minLength: 6); Text(zeit(x.w)).font(.sora(15, .semibold)).fixedSize() }
                Teilbalken(werte: x.z, farben: art.farben.indices.map { zone == nil || zone == $0 ? art.farben[$0] : art.farben[$0].opacity(0.25) }, hoehe: 9)
              }.padding(.vertical, 7).contentShape(Rectangle())
            }.buttonStyle(Griff())
          }
        }
      }
    }
  }
}
/* Danach richten sich die Pulszonen: gemessen oder von Hand */
struct MaxpulsKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let hand = m.maxPulsHand != nil
    Abschnitt {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text("Maximalpuls").font(.manrope(16, .semibold))
          if hand, let g = m.maxPulsGemessen { Button { m.maxPulsHand = nil } label: { Text("gemessen \(fmt(g)) nehmen").font(.manrope(12.5, .bold)).foregroundStyle(Farbe.bernstein) }.buttonStyle(Griff()) }
          else { Text(hand ? "von Hand" : m.maxPulsGemessen == nil ? "angenommen" : "höchster gemessener").font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }
        }
        Spacer()
        Stufen(zahl: fmt(m.maxPuls), einheit: "") { m.maxPulsHand = min(215, max(150, m.maxPuls + $0)) }
      }
    }
  }
}
#endif
