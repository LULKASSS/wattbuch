/* Geräte: was davon ankommt, dazu Zeile und Blatt für die Erstwahl am iPhone mit -fahren (am Fernseher:
   FernseherGeraete.swift). Gemerkte Geräte verbinden sich von selbst.
   Die Kadenz kommt meist vom Powermeter oder von der Rolle. Sie gilt als da, sobald eins davon verbunden ist und schon
   einmal eine geliefert hat, auch wenn gerade niemand tritt (Lukas, 30.12.2026: Sie stand auf Grau, obwohl sie ankommt).
   Mit Powermeter misst es Watt und Kadenz, die Rolle wird nur gesteuert (Rolle + Powermeter = zwei Geräte). */
import SwiftUI
import WattbuchKern
import WattbuchFunk

extension View {
  /* Fokusbereich der Fernbedienung; am iPhone gibt es ihn nicht */
  @ViewBuilder func fernsehBereich() -> some View {
    #if os(tvOS)
    focusSection()
    #else
    self
    #endif
  }
}

let geraetName: [GeraetArt: String] = [.rolle: "Rolle", .leistung: "Powermeter", .puls: "Puls", .kadenz: "Kadenz"]

extension Modell {
  func zeigt(_ a: GeraetArt) -> GeraetStand {
    let s = z.geraete[a] ?? .aus
    return a == .kadenz && s != .an && (kadenzArt != nil || z.cad != nil) ? .an : s
  }
  /* Woher die Kadenz kommt, wenn kein eigener Sensor verbunden ist */
  var kadenzVon: String { kadenzArt == .leistung || (kadenzArt == nil && z.geraete[.leistung] == .an) ? "vom Powermeter" : "von der Rolle" }
  /* Das Powermeter erscheint in der Lobby erst, wenn eins gemerkt ist */
  var arten: [GeraetArt] { GeraetArt.allCases.filter { $0 != .leistung || gemerkt[.leistung] != nil || z.geraete[.leistung] == .an } }
}

#if os(iOS)   // am Fernseher: FernseherEinstellungen.swift
/* Die Geräte als Knopf neben „Losfahren“: je Gerät ein Punkt (grün verbunden, bernstein gesucht) */
struct GeraeteZeile: View {
  @Environment(Modell.self) private var m
  let h: CGFloat
  var body: some View {
    HStack(spacing: h * 0.022) {
      ForEach(m.arten, id: \.self) { a in
        let s = m.zeigt(a)
        HStack(spacing: h * 0.009) {
          Circle().fill(s == .an ? Farbe.gut : s == .sucht ? Farbe.bernstein : Farbe.linie).frame(width: h * 0.014, height: h * 0.014)
          Text(geraetName[a]!).font(.s(h * 0.024, .semibold))
        }
      }
    }
  }
}

struct GeraeteBlatt: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zu
  var body: some View {
    GeometryReader { g in
      let h = mass(g.size)
      VStack(alignment: .leading, spacing: h * 0.026) {
        Text("Geräte").gross(h * 0.08)
        ForEach(GeraetArt.allCases, id: \.self) { a in
          let an = m.zeigt(a) == .an
          VStack(alignment: .leading, spacing: h * 0.014) {
            Text(geraetName[a]!).schild(h * 0.02)
            if let gem = m.geraete?.gemerkt[a] {
              /* Ruht = gemerkt, aber das Apple TV hat keinen Platz mehr (Rolle und Powermeter gehen vor) */
              let ruht = m.geraete?.ruht.contains(a) == true && !an
              HStack(spacing: h * 0.03) {
                Circle().fill(an ? Farbe.gut : ruht ? Farbe.linie : Farbe.bernstein).frame(width: h * 0.016, height: h * 0.016)
                Text(m.namen[a] ?? gem.name).font(.s(h * 0.036, .semibold))
                Text(m.z.geraete[a] == .an ? "verbunden" : a == .kadenz && an ? "kommt \(m.kadenzVon)" : ruht ? "ruht · nur zwei gleichzeitig" : "wird gesucht").font(.s(h * 0.028, .medium)).foregroundStyle(an ? Farbe.gut : ruht ? Farbe.fg2 : Farbe.bernstein)
                Spacer()
                Button("Vergessen") { m.geraete?.vergiss(a) }.buttonStyle(Knopf(h: h))
              }
              .fernsehBereich()   // über die ganze Breite: Von „Fertig“ links unten geht es hoch zu „Vergessen“ rechts
            } else if m.sim {
              Text(m.namen[a] ?? "").font(.s(h * 0.036, .semibold))
            } else {
              let belegt = Set((m.geraete?.gemerkt ?? [:]).values.map(\.id))
              let funde = m.funde.filter { $0.arten.contains(a) && !belegt.contains($0.id) }
              if a == .kadenz { Text(an ? "Kommt \(m.kadenzVon)" : "Kommt von Powermeter oder Rolle").font(.s(h * 0.03, .semibold)).foregroundStyle(an ? Farbe.gut : Farbe.fg2) }
              else if funde.isEmpty { Text("Suche …").font(.s(h * 0.03, .medium)).foregroundStyle(Farbe.fg2) }
              if !funde.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                  HStack(spacing: h * 0.02) { ForEach(funde) { f in Button(f.name) { m.geraete?.waehle(a, f) }.buttonStyle(Knopf(h: h)) } }.padding(h * 0.012)
                }
                .padding(-h * 0.012)
                .fernsehBereich()
              }
            }
          }
        }
        Spacer(minLength: 0)
        Button("Fertig") { zu() }.buttonStyle(Knopf(h: h, haupt: true))
      }
      .padding(.horizontal, g.size.width * 0.08).padding(.vertical, g.size.height * 0.08)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .foregroundStyle(Farbe.fg).monospacedDigit()
    .background(Farbe.grund.opacity(0.94).ignoresSafeArea())
    .presentationBackground(.clear)
    .onAppear { m.geraete?.wahl(offen: true) }
    .onDisappear { m.geraete?.wahl(offen: false) }
  }
}
#endif
