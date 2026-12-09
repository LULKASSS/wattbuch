/* Geräte: Zeile in der Lobby (drei Punkte) und das Blatt für die Erstwahl. Gemerkte Geräte verbinden sich von selbst. */
import SwiftUI
import WattbuchKern
import WattbuchFunk

private let titel: [GeraetArt: String] = [.rolle: "Rolle", .puls: "Puls", .kadenz: "Kadenz"]

struct GeraeteZeile: View {
  @Environment(Modell.self) private var m
  var body: some View {
    HStack(spacing: 14) {
      ForEach(GeraetArt.allCases, id: \.self) { a in
        let s = m.z.geraete[a] ?? .aus
        HStack(spacing: 7) {
          Circle().fill(s == .an ? Farbe.gut : s == .sucht ? Farbe.bernstein : Farbe.linie).frame(width: 10, height: 10)
          Text(titel[a]!).font(.system(size: 17, weight: .medium)).foregroundStyle(s == .an ? Farbe.fg : Farbe.fg2)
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
    NavigationStack {
      List {
        ForEach(GeraetArt.allCases, id: \.self) { a in
          Section(titel[a]!) {
            if let g = m.geraete?.gemerkt[a] {
              HStack { Text(m.namen[a] ?? g.name); Spacer(); Text(m.z.geraete[a] == .an ? "Verbunden" : "Wird gesucht").foregroundStyle(m.z.geraete[a] == .an ? Farbe.gut : Farbe.bernstein) }
              Button("Vergessen", role: .destructive) { m.geraete?.vergiss(a) }
            } else if m.sim {
              Text(m.namen[a] ?? "")
            } else {
              ForEach(m.funde.filter { $0.arten.contains(a) }) { f in Button(f.name) { m.geraete?.waehle(a, f) } }
              if !m.funde.contains(where: { $0.arten.contains(a) }) { Text("Suche …").foregroundStyle(.secondary) }
            }
          }
        }
      }
      .navigationTitle("Geräte")
      #if !os(tvOS)
      .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { zu() } } }
      #endif
    }
    .onAppear { m.geraete?.wahl(offen: true) }
    .onDisappear { m.geraete?.wahl(offen: false) }
  }
}
