/* Geräte: Zeile in der Lobby und das Blatt für die Erstwahl. Gemerkte Geräte verbinden sich von selbst.
   Die Kadenz kommt von der Rolle, solange kein eigener Sensor verbunden ist (ein Apple TV hält ohnehin nur zwei
   Bluetooth-Geräte sicher): Dann gilt sie als da, sobald die Rolle sie liefert. */
import SwiftUI
import WattbuchKern
import WattbuchFunk

private let titel: [GeraetArt: String] = [.rolle: "Rolle", .puls: "Puls", .kadenz: "Kadenz"]

extension Modell {
  /* Was die Oberfläche als Stand zeigt: Kadenz ist auch da, wenn die Rolle sie liefert */
  func zeigt(_ a: GeraetArt) -> GeraetStand {
    let s = z.geraete[a] ?? .aus
    return a == .kadenz && s != .an && z.cad != nil ? .an : s
  }
}

struct GeraeteZeile: View {
  @Environment(Modell.self) private var m
  var body: some View {
    HStack(spacing: 14) {
      ForEach(GeraetArt.allCases, id: \.self) { a in
        let s = m.zeigt(a)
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
    GeometryReader { g in
      let h = mass(g.size)
      VStack(alignment: .leading, spacing: h * 0.035) {
        Text("Geräte").gross(h * 0.08)
        ForEach(GeraetArt.allCases, id: \.self) { a in
          let an = m.zeigt(a) == .an
          VStack(alignment: .leading, spacing: h * 0.014) {
            Text(titel[a]!).schild(h * 0.02)
            if let gem = m.geraete?.gemerkt[a] {
              HStack(spacing: h * 0.03) {
                Circle().fill(an ? Farbe.gut : Farbe.bernstein).frame(width: h * 0.016, height: h * 0.016)
                Text(m.namen[a] ?? gem.name).font(.system(size: h * 0.036, weight: .semibold))
                Text(m.z.geraete[a] == .an ? "verbunden" : a == .kadenz && an ? "kommt von der Rolle" : "wird gesucht").font(.system(size: h * 0.028, weight: .medium)).foregroundStyle(an ? Farbe.gut : Farbe.bernstein)
                Spacer()
                Button("Vergessen") { m.geraete?.vergiss(a) }.buttonStyle(Knopf(h: h))
              }
            } else if m.sim {
              Text(m.namen[a] ?? "").font(.system(size: h * 0.036, weight: .semibold))
            } else {
              let funde = m.funde.filter { $0.arten.contains(a) }
              if a == .kadenz { Text(an ? "Kommt von der Rolle" : "Kommt von der Rolle, sobald sie verbunden ist").font(.system(size: h * 0.03, weight: .semibold)).foregroundStyle(an ? Farbe.gut : Farbe.fg2) }
              else if funde.isEmpty { Text("Suche …").font(.system(size: h * 0.03, weight: .medium)).foregroundStyle(Farbe.fg2) }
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
