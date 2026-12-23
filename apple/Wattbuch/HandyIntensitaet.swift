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
  let art: Zonenart, sek: [Double], basis: Double; var wahl: Binding<Int?>? = nil; var balken = true   // ohne Balken, wo das Farbgebirge darüber steht
  var body: some View {
    let hoch = max(sek.max() ?? 1, 1), s = max(sek.reduce(0, +), 1)
    VStack(spacing: 2) {
      ForEach(sek.indices, id: \.self) { i in
        let zeile = HStack(spacing: 10) {
          if !balken { RoundedRectangle(cornerRadius: 3).fill(art.farben[i]).frame(width: 5, height: 32) }
          VStack(alignment: .leading, spacing: 0) { Text(art.namen[i]).font(.manrope(15, .bold)).lineLimit(1); Text(art.grenze(i, basis)).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }.frame(width: 96, alignment: .leading)
          if !balken { Spacer() } else { Bahnbalken(anteil: sek[i] / hoch, farbe: sek[i] > 0 ? art.farben[i] : .clear, hoehe: 12) }
          if balken { Text(sek[i] > 0 ? "\(fmt(sek[i] / s * 100)) %" : "–").font(.sora(14, .semibold)).frame(width: 46, alignment: .trailing) }
          Text(sek[i] > 0 ? (s > 6 * 3600 ? stunden(sek[i]) + " h" : zeit(sek[i])) : "").font(balken ? .manrope(12, .semibold) : .sora(16, .semibold)).foregroundStyle(balken ? Farbe.fg2 : Farbe.fg).lineLimit(1).minimumScaleFactor(0.8).frame(width: balken ? 52 : 84, alignment: .trailing)
        }.padding(.vertical, 6).opacity(wahl?.wrappedValue == nil || wahl?.wrappedValue == i ? 1 : 0.4).contentShape(Rectangle())
        if let wahl { Button { withAnimation(.easeOut(duration: 0.2)) { wahl.wrappedValue = wahl.wrappedValue == i ? nil : i } } label: { zeile }.buttonStyle(Griff()) } else { zeile }
      }
    }
  }
}
struct IntensitaetKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int
  @State private var wahl = 0
  var body: some View {
    let ab = heuteTag() - tage + 1, im = m.alle.filter { tagVon($0) >= ab }, da = Zonenart.allCases.compactMap { a in let z = zusammen(im.map(a.lies(m)), a.namen.count); return z.contains { $0 > 0 } ? (a: a, z: z) : nil }
    if !da.isEmpty {
      let x = da[min(wahl, da.count - 1)]
      VStack(alignment: .leading, spacing: 14) {
        NavigationLink(value: Wohin.intensitaet) { Kopf(text: "Härte", rechts: Verteilung(x.z)?.wort, farbe: Farbe.fg, pfeil: true).contentShape(Rectangle()) }.buttonStyle(Griff())
        if da.count > 1 { Wahlreihe(namen: da.map(\.a.name), wahl: $wahl) }
        NavigationLink(value: Wohin.intensitaet) { Haertegebirge(art: x.a, bild: haerteBild(im, maxPuls: x.a == .puls ? m.maxPuls : nil), sek: x.z).contentShape(Rectangle()) }.buttonStyle(Griff()).id("\(x.a.rawValue) \(tage)")
      }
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
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: .huegel(14), kamm: 150, saat: 14, linie: false), hoehe: summe > 0 ? 560 : 300) {
      VStack(alignment: .leading, spacing: 10) {
        SpannenWahl(s: Binding(get: { s }, set: { s = $0; woche = nil }))
        Wahlreihe(namen: Zonenart.allCases.map { $0 == .puls ? "Puls" : "Watt" }, wahl: Binding(get: { art.rawValue }, set: { gewaehlt = Zonenart(rawValue: $0); zone = nil }))
        Himmelwort(klein: x.map { "Woche ab \(tagText($0.mo, "d. MMM"))" } ?? "Härte", gross: v?.wort ?? "–", pt: 46).padding(.top, 8)
        Spacer(minLength: 0)
        if summe > 0 { Haertegebirge(art: art, bild: haerteBild(m.alle.filter { let t = tagVon($0); return t >= von && t <= bis }, maxPuls: art == .puls ? m.maxPuls : nil), sek: z, hoehe: 210).id("\(art.rawValue) \(von) \(bis)") }
      }
    } inhalt: {
      if summe == 0 && x == nil {
        Abschnitt { VStack(alignment: .leading, spacing: 6) { Text(art == .puls ? "Noch kein Puls" : "Noch keine Watt").gross(24); if art == .puls { Text("Kommt von der Uhr, über Garmin oder Health").font(.manrope(14)).foregroundStyle(Farbe.fg2) } }.frame(maxWidth: .infinity, alignment: .leading) }
      } else {
        Abschnitt {
          VStack(alignment: .leading, spacing: 14) {
            Kopf(text: "Zeit je Zone", rechts: "\(stunden(summe)) h")
            ZonenTafel(art: art, sek: z, basis: art.basis(m), wahl: $zone, balken: false)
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
