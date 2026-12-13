/* Geräte: Zeile in der Lobby und das Blatt für die Erstwahl. Gemerkte Geräte verbinden sich von selbst.
   Die Kadenz kommt vom Powermeter oder von der Rolle, solange kein eigener Sensor verbunden ist (ein Apple TV hält
   ohnehin nur zwei Bluetooth-Geräte sicher): Dann gilt sie als da, sobald eins von beiden sie liefert.
   Mit Powermeter misst es Watt und Kadenz, die Rolle wird nur gesteuert (Rolle + Powermeter = zwei Geräte). */
import SwiftUI
import WattbuchKern
import WattbuchFunk

private let titel: [GeraetArt: String] = [.rolle: "Rolle", .leistung: "Powermeter", .puls: "Puls", .kadenz: "Kadenz"]

extension Modell {
  /* Was die Oberfläche als Stand zeigt: Kadenz ist auch da, wenn die Rolle sie liefert */
  func zeigt(_ a: GeraetArt) -> GeraetStand {
    let s = z.geraete[a] ?? .aus
    return a == .kadenz && s != .an && z.cad != nil ? .an : s
  }
  /* Woher die Kadenz kommt, wenn kein eigener Sensor verbunden ist */
  var kadenzVon: String { z.geraete[.leistung] == .an ? "vom Powermeter" : "von der Rolle" }
  /* Das Powermeter erscheint in der Lobby erst, wenn eins gemerkt ist */
  var arten: [GeraetArt] { GeraetArt.allCases.filter { $0 != .leistung || geraete?.gemerkt[.leistung] != nil || z.geraete[.leistung] == .an } }
}

struct GeraeteZeile: View {
  @Environment(Modell.self) private var m
  var body: some View {
    HStack(spacing: 14) {
      ForEach(m.arten, id: \.self) { a in
        let s = m.zeigt(a)
        HStack(spacing: 7) {
          Circle().fill(s == .an ? Farbe.gut : s == .sucht ? Farbe.bernstein : Farbe.linie).frame(width: 10, height: 10)
          Text(titel[a]!).font(.manrope(17, .medium)).foregroundStyle(s == .an ? Farbe.fg : Farbe.fg2)
        }
      }
    }
    .padding(.horizontal, 18).padding(.vertical, 10).background(Farbe.glas, in: Capsule()).overlay(Capsule().stroke(Farbe.linie))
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
            Text(titel[a]!).schild(h * 0.02)
            if let gem = m.geraete?.gemerkt[a] {
              HStack(spacing: h * 0.03) {
                Circle().fill(an ? Farbe.gut : Farbe.bernstein).frame(width: h * 0.016, height: h * 0.016)
                Text(m.namen[a] ?? gem.name).font(.manrope(h * 0.036, .semibold))
                Text(m.z.geraete[a] == .an ? "verbunden" : a == .kadenz && an ? "kommt \(m.kadenzVon)" : "wird gesucht").font(.manrope(h * 0.028, .medium)).foregroundStyle(an ? Farbe.gut : Farbe.bernstein)
                Spacer()
                Button("Vergessen") { m.geraete?.vergiss(a) }.buttonStyle(Knopf(h: h))
              }
            } else if m.sim {
              Text(m.namen[a] ?? "").font(.manrope(h * 0.036, .semibold))
            } else {
              let belegt = Set((m.geraete?.gemerkt ?? [:]).values.map(\.id))
              let funde = m.funde.filter { $0.arten.contains(a) && !belegt.contains($0.id) }
              if a == .kadenz { Text(an ? "Kommt \(m.kadenzVon)" : "Kommt von Powermeter oder Rolle").font(.manrope(h * 0.03, .semibold)).foregroundStyle(an ? Farbe.gut : Farbe.fg2) }
              else if funde.isEmpty { Text("Suche …").font(.manrope(h * 0.03, .medium)).foregroundStyle(Farbe.fg2) }
              if !funde.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                  HStack(spacing: h * 0.02) { ForEach(funde) { f in Button(f.name) { m.geraete?.waehle(a, f) }.buttonStyle(Knopf(h: h)) } }.padding(h * 0.012)
                }
                .padding(-h * 0.012)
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
