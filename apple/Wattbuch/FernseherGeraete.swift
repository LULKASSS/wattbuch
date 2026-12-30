/* Geräte am Fernseher (neu gedacht am 30.12.2026, Wunsch von Lukas). Oben steht, was ankommt und woher: Watt, Kadenz, Puls
   und die Rolle, die bremst. Das ist etwas anderes als „welches Gerät ist verbunden“: Kadenz kommt meist vom Powermeter
   oder von der Rolle mit und hat keinen eigenen Sensor. Darunter links die gemerkten Geräte, rechts, was gerade in der Nähe
   sendet; wofür ein Gerät gut ist, erkennt die App, ein Klick verbindet.
   Das Apple TV hält nur zwei Geräte. Was darüber hinaus gemerkt ist, ruht und lässt sich mit einem Klick dem anderen
   vorziehen („Statt Powermeter“). */
#if os(tvOS)
import SwiftUI
import WattbuchKern
import WattbuchFunk

struct Ankunft: Identifiable { let name: String, bild: String, stand: GeraetStand, von: String; var id: String { name } }
extension Modell {
  var ankunft: [Ankunft] {
    let rolle = z.geraete[.rolle] ?? .aus, pm = z.geraete[.leistung] ?? .aus, puls = z.geraete[.puls] ?? .aus, ruht = !dran.contains(.puls) && gemerkt[.puls] != nil
    let quelle = { (a: GeraetArt?) in a.map { $0 == .kadenz ? "vom Sensor" : $0 == .leistung ? "vom Powermeter" : "von der Rolle" } ?? "" }
    return [
      Ankunft(name: "Rolle", bild: "bicycle", stand: rolle, von: rolle == .an ? "bremst" : rolle == .sucht ? "wird gesucht" : "fehlt"),
      Ankunft(name: "Watt", bild: "bolt.fill", stand: pm == .an || rolle == .an ? .an : rolle == .sucht || pm == .sucht ? .sucht : .aus, von: pm == .an ? "vom Powermeter" : rolle == .an ? "von der Rolle" : ""),
      Ankunft(name: "Kadenz", bild: "arrow.trianglehead.2.clockwise.rotate.90", stand: zeigt(.kadenz), von: zeigt(.kadenz) == .an ? quelle(kadenzArt ?? (pm == .an ? .leistung : .rolle)) : rolle == .an || pm == .an ? "beim ersten Tritt" : ""),
      Ankunft(name: "Puls", bild: "heart.fill", stand: puls == .an || z.hr != nil ? .an : puls, von: puls == .an ? "vom Gurt" : z.hr != nil ? "von der Rolle" : puls == .sucht ? "Gurt wird gesucht" : ruht ? "Gurt ruht" : "kein Gurt"),
    ]
  }
}

struct Ferngeraete: View {
  @Environment(Modell.self) private var m
  @State private var sicher: GeraetArt?
  @FocusState private var fokus: GeraetArt?
  private var kurz: [GeraetArt: String] { [.rolle: "Rolle", .leistung: "Powermeter", .puls: "Pulsgurt", .kadenz: "Kadenzsensor"] }
  var body: some View {
    VStack(spacing: Fern.spalt) {
      Fernankunft().frame(height: 252)
      HStack(alignment: .top, spacing: Fern.spalt) {
        Fernkachel { VStack(alignment: .leading, spacing: 0) { Fernkopf(text: "Gemerkt").padding(.bottom, 8); gemerkte } }.frame(maxWidth: .infinity).focusSection()
        Fernkachel { VStack(alignment: .leading, spacing: 0) { HStack(spacing: 16) { Fernkopf(text: "In der Nähe").fixedSize(); if !m.sim { ProgressView().scaleEffect(0.62).frame(width: 30, height: 30) }; Spacer(minLength: 0) }.padding(.bottom, 8); nahe } }.frame(width: 780).focusSection()
      }
    }
    .onChange(of: fokus) { _, f in if f != sicher { sicher = nil } }
    .onAppear { m.geraete?.wahl(offen: true) }.onDisappear { m.geraete?.wahl(offen: false) }
  }
  @ViewBuilder private var gemerkte: some View {
    let da = GeraetArt.allCases.filter { m.gemerkt[$0] != nil || (m.sim && m.z.geraete[$0] == .an) }
    if da.isEmpty { leer("Noch kein Gerät") }
    ForEach(da, id: \.self) { a in
      let an = m.z.geraete[a] == .an, ruht = m.gemerkt[a] != nil && !m.dran.contains(a) && !an
      Fernzeile(name: m.namen[a] ?? m.gemerkt[a]?.name ?? "", unter: (kurz[a] ?? "") + (an ? ", verbunden" : ruht ? ", ruht" : ", wird gesucht"), farbe: an ? Ton.gut : ruht ? Ton.fg2 : Ton.achtung, letzte: a == da.last) {
        if ruht, let s = m.geraete?.statt(a) { Button("Statt \(kurz[s] ?? "")") { m.geraete?.bevorzuge(a) }.buttonStyle(Fernknopf(haupt: true, pt: 25)) }
        if !m.sim { Button(sicher == a ? "Wirklich vergessen" : "Vergessen") { if sicher == a { sicher = nil; m.geraete?.vergiss(a) } else { sicher = a } }.buttonStyle(Fernknopf(rot: sicher == a, pt: 25)).focused($fokus, equals: a) }
      }
    }
  }
  @ViewBuilder private var nahe: some View {
    let belegt = Set(m.gemerkt.values.map(\.id)), funde = m.funde.filter { !belegt.contains($0.id) }.sorted { ($0.art == .rolle ? 0 : 1, $0.name) < ($1.art == .rolle ? 0 : 1, $1.name) }
    if funde.isEmpty { leer("Gerät kurz bewegen") }
    else {
      ScrollView(showsIndicators: false) {
        VStack(spacing: 0) {
          ForEach(funde) { f in
            Fernzeile(name: f.name, unter: (kurz[f.art] ?? "") + (m.gemerkt[f.art].map { ", ersetzt \($0.name)" } ?? ""), letzte: f.id == funde.last?.id) {
              /* Eine alte Rolle ohne FTMS meldet sich wie ein Powermeter: Solange keine Rolle da ist, lässt sie sich als solche wählen */
              if f.art == .leistung && m.gemerkt[.rolle] == nil { Button("Als Rolle") { m.geraete?.waehle(.rolle, f) }.buttonStyle(Fernknopf(pt: 25)) }
              Button("Verbinden") { m.geraete?.waehle(f.art, f) }.buttonStyle(Fernknopf(haupt: true, pt: 25))
            }
          }
        }.padding(.horizontal, 16)
      }.padding(.horizontal, -16)
    }
  }
  private func leer(_ t: String) -> some View { Text(t).font(.s(29)).foregroundStyle(Ton.fg2).frame(maxWidth: .infinity, minHeight: 104, alignment: .leading) }
}
/* Der Held der Seite: vier Werte, die jetzt ankommen. Eigene Ansicht, weil sie sich zehnmal pro Sekunde ändern. */
private struct Fernankunft: View {
  @Environment(Modell.self) private var m
  private func wert(_ a: Ankunft) -> (String, String) {
    switch a.name {
    case "Watt": (a.stand == .an ? fmt(m.z.w ?? 0) : "–", a.stand == .an ? "W" : "")
    case "Kadenz": (a.stand == .an ? fmt(m.z.cad ?? 0) : "–", a.stand == .an ? "U/min" : "")
    case "Puls": (m.z.hr.map { fmt($0) } ?? "–", m.z.hr == nil ? "" : "S/min")
    default: (a.stand == .an ? "An" : "–", "")
    }
  }
  var body: some View {
    Fernheld(saat: 41) {
      HStack(alignment: .top, spacing: 0) {
        ForEach(m.ankunft) { a in
          let w = wert(a)
          VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) { Circle().fill(a.stand == .an ? Auf.gut : a.stand == .sucht ? Auf.achtung : Auf.blass).frame(width: 18, height: 18); Text(a.name).font(.s(29, .medium)) }
            Ziffer(zahl: w.0, einheit: w.1, pt: 76, farbe: a.stand == .an ? Auf.fg : Auf.leise, leise: Auf.leise, breit: true)
            Text(a.von.isEmpty ? " " : a.von).font(.s(26)).foregroundStyle(Auf.fg2)
          }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }.environment(\.stimmung, .tanne)
  }
}
#endif
