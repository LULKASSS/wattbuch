/* Härte: wie viel Zeit in welcher Zone, nach Puls und nach Watt (Wunsch von Lukas, 23.12.2026). Das Bild ist die ganze Zeit
   im Sattel, von leicht nach hart, jeder Strich ein Stück Puls oder Watt in der Farbe seiner Zone. Dahinter die Seite: jede
   Zone mit Grenzen, Anteil und Zeit, die Wochen, die härtesten Fahrten. Eine Zone antippen heißt: nur sie, überall. */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Zonenart: Int, CaseIterable {
  case puls, watt
  var name: String { self == .puls ? "Puls" : "Watt" }
  var namen: [String] { self == .puls ? PULSZONEN.map(\.name) : ZONEN.map(\.name) }
  /* wie auf der Uhr: grau, blau, grün, gelb, orange, nach Watt dazu dunkelrot */
  var farben: [Color] { self == .puls ? Array(Ton.zonen.prefix(5)) : Ton.zonen }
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
/* Jede Zone eine Zeile: Name, Grenzen, Anteil, Zeit */
struct ZonenTafel: View {
  let art: Zonenart, sek: [Double], basis: Double; var wahl: Binding<Int?>? = nil
  var body: some View {
    let s = max(sek.reduce(0, +), 1)
    VStack(spacing: 0) {
      ForEach(sek.indices, id: \.self) { i in
        let zeile = HStack(spacing: 10) {
          RoundedRectangle(cornerRadius: 2).fill(art.farben[i]).frame(width: 4, height: 30)
          VStack(alignment: .leading, spacing: 0) { Text(art.namen[i]).font(.s(15, .medium)); Text(art.grenze(i, basis)).font(.s(13)).foregroundStyle(Ton.fg2) }
          Spacer(minLength: 6)
          Text(sek[i] > 0 ? (s > 6 * 3600 ? stunden(sek[i]) + " h" : zeit(sek[i])) : "").font(.s(14.5)).foregroundStyle(Ton.fg2)
          Text(sek[i] > 0 ? "\(fmt(sek[i] / s * 100)) %" : "–").font(.s(16, .medium)).frame(width: 52, alignment: .trailing)
        }.lineLimit(1).frame(height: 46).opacity(wahl?.wrappedValue == nil || wahl?.wrappedValue == i ? 1 : 0.4).contentShape(Rectangle())
        if let wahl { Button { withAnimation(.easeOut(duration: 0.2)) { wahl.wrappedValue = wahl.wrappedValue == i ? nil : i } } label: { zeile }.buttonStyle(Griff()) } else { zeile }
      }
    }
  }
}
/* Die Zeit von leicht nach hart. Unter jeder Zone ihr Anteil; was nicht vorkommt, bleibt ohne Zahl. */
struct Haertebild: View {
  let art: Zonenart, bild: [Double], sek: [Double]; var hoehe: CGFloat = 130; var zahlen = true
  var body: some View {
    let n = art.namen.count, je = max(1, bild.count / n), s = max(sek.reduce(0, +), 1)
    VStack(spacing: 9) {
      Striche(s: bild.indices.map { Strich(bild[$0], art.farben[min(n - 1, $0 / je)]) }, wahl: .constant(nil), held: false, breit: 5).frame(height: hoehe).allowsHitTesting(false)
      HStack(alignment: .top, spacing: 0) {
        ForEach(0..<n, id: \.self) { i in
          VStack(spacing: 1) { if zahlen { Text(sek[i] / s >= 0.005 ? "\(fmt(sek[i] / s * 100)) %" : "–").font(.s(15, .medium)) }; Text(art.namen[i]).font(.s(12)).foregroundStyle(Ton.fg2) }.lineLimit(1).minimumScaleFactor(0.65).frame(maxWidth: .infinity)
        }
      }
    }
  }
}
/* Wovon mehr und wovon weniger gut täte, als Pfeile */
struct Rat: View {
  let v: Verteilung
  var body: some View {
    let r = v.rat, namen = ["locker", "Tempo", "hart"]
    if r.mehr != nil || r.weniger != nil { HStack(spacing: 14) { if let i = r.mehr { Pfeil(um: Um(text: "mehr \(namen[i])", hoch: true, gut: true)) }; if let i = r.weniger { Pfeil(um: Um(text: "weniger \(namen[i])", hoch: false, gut: false)) } } }
  }
}
struct IntensitaetKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int
  @State private var wahl = 0
  var body: some View {
    let ab = heuteTag() - tage + 1, im = m.alle.filter { tagVon($0) >= ab }, da = Zonenart.allCases.compactMap { a in let z = zusammen(im.map(a.lies(m)), a.namen.count); return z.contains { $0 > 0 } ? (a: a, z: z) : nil }
    if !da.isEmpty {
      let x = da[min(wahl, da.count - 1)], v = Verteilung(x.z)
      Kachel {
        VStack(alignment: .leading, spacing: 14) {
          NavigationLink(value: Wohin.intensitaet) {
            VStack(alignment: .leading, spacing: 5) { Kopf(text: "Härte", pfeil: true); if let v { Text(v.wort).font(.s(27, .medium)).tracking(-0.8).padding(.top, 3); Rat(v: v) } }.contentShape(Rectangle())
          }.buttonStyle(Griff())
          if da.count > 1 { Wahlreihe(namen: da.map(\.a.name), wahl: $wahl, innen: true) }
          NavigationLink(value: Wohin.intensitaet) { Haertebild(art: x.a, bild: haerteBild(im, maxPuls: x.a == .puls ? m.maxPuls : nil), sek: x.z).contentShape(Rectangle()) }.buttonStyle(Griff()).id("\(x.a.rawValue) \(tage)")
        }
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
    Unterseite(titel: "Härte") {
      SpannenWahl(s: Binding(get: { s }, set: { s = $0; woche = nil }))
      Wahlreihe(namen: Zonenart.allCases.map(\.name), wahl: Binding(get: { art.rawValue }, set: { gewaehlt = Zonenart(rawValue: $0); zone = nil }))
      if summe == 0 && x == nil {
        Kachel { Zeile(bild: art == .puls ? "heart" : "bolt", text: art == .puls ? "Noch kein Puls" : "Noch keine Watt", unter: art == .puls ? "Kommt über Garmin oder Health" : "", pfeil: false) }
      } else {
        Kachel {
          VStack(alignment: .leading, spacing: 14) {
            Kopf(text: x.map { "Woche ab \(tagText($0.mo, "d. MMM"))" } ?? "Verteilung", rechts: "\(stunden(summe)) h")
            VStack(alignment: .leading, spacing: 5) { Text(v?.wort ?? "–").font(.s(30, .medium)).tracking(-0.9); if let v { Rat(v: v) } }
            Haertebild(art: art, bild: haerteBild(m.alle.filter { let t = tagVon($0); return t >= von && t <= bis }, maxPuls: art == .puls ? m.maxPuls : nil), sek: z, hoehe: 170, zahlen: false).id("\(art.rawValue) \(von) \(bis)")
          }
        }
        Kachel { ZonenTafel(art: art, sek: z, basis: art.basis(m), wahl: $zone).padding(.vertical, -6) }
        Kachel {
          VStack(alignment: .leading, spacing: 12) {
            Kopf(text: "Woche für Woche", rechts: zone.map { art.namen[$0] })
            Striche(s: w.map { u in Strich(u.sek.indices.filter { zone == nil || zone == $0 }.map { .init(wert: u.sek[$0], farbe: art.farben[$0]) }) }, wahl: $woche, held: false, breit: 24) { i in Blase(zahl: stunden(zone.map { w[i].sek[$0] } ?? w[i].summe), einheit: "h", unter: "ab \(tagText(w[i].mo, "d. MMM"))") }.frame(height: 190)
            AchseText(texte: tagAchse(w[0].mo, heute))
          }
        }
        haerteste(art, lies, von, bis)
      }
      if art == .puls { Kachel { Maxpuls() } }
    }
  }
  /* Die Fahrten mit der meisten Zeit in der gewählten Zone, sonst in den beiden obersten */
  @ViewBuilder private func haerteste(_ art: Zonenart, _ lies: (FahrtKurz) -> [Double], _ von: Int, _ bis: Int) -> some View {
    let l = m.alle.filter { let t = tagVon($0); return t >= von && t <= bis }.compactMap { f -> (f: FahrtKurz, z: [Double], w: Double)? in
      let z = lies(f); guard !z.isEmpty else { return nil }
      return (f, z, zone.map { z[$0] } ?? z.suffix(2).reduce(0, +))
    }.filter { $0.w >= 30 }.sorted { $0.w > $1.w }.prefix(6)
    if !l.isEmpty {
      Kachel {
        VStack(alignment: .leading, spacing: 4) {
          Kopf(text: zone.map { "Am meisten \(art.namen[$0])" } ?? "Härteste Fahrten").padding(.bottom, 6)
          ForEach(l, id: \.f.id) { x in
            NavigationLink(value: Wohin.fahrt(x.f.id)) {
              VStack(spacing: 8) {
                HStack { Text(x.f.name).font(.s(15.5, .medium)); Text(wann(x.f.start)).font(.s(13.5)).foregroundStyle(Ton.fg2); Spacer(minLength: 6); Text(zeit(x.w)).font(.s(15.5, .medium)).fixedSize() }.lineLimit(1)
                Teilbalken(werte: x.z, farben: art.farben.indices.map { zone == nil || zone == $0 ? art.farben[$0] : art.farben[$0].opacity(0.25) }, hoehe: 8)
              }.padding(.vertical, 7).contentShape(Rectangle())
            }.buttonStyle(Griff())
          }
        }
      }
    }
  }
}
/* Danach richten sich die Pulszonen: gemessen oder von Hand */
struct Maxpuls: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let hand = m.maxPulsHand != nil
    VStack(alignment: .leading, spacing: 10) {
      Einstellung(name: "Maximalpuls", unter: hand ? "von Hand" : m.maxPulsGemessen == nil ? "angenommen" : "höchster gemessener") { Stufen(zahl: fmt(m.maxPuls), einheit: "") { m.maxPulsHand = min(215, max(150, m.maxPuls + $0)) } }
      if hand, let g = m.maxPulsGemessen { Nebenknopf(text: "Gemessene \(fmt(g)) nehmen") { m.maxPulsHand = nil } }
    }
  }
}
#endif
