/* Fahren: was gewählt ist groß vor der Welt, daneben „Losfahren“, unten alles, was man fahren kann. Lostreten startet
   von jeder Seite aus. In der Reihe wählt der Fokus, ein Klick (oder Play) fährt los. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernfahren: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  enum Stelle: Hashable { case los, frei, runde(String), test }
  @FocusState private var fokus: Stelle?
  @State private var warten: Task<Void, Never>?
  /* Die zuletzt gefahrene Runde steht vorn, damit niemand durch die ganze Reihe muss */
  private var reihe: [Int] {
    var letzte: [String: Int] = [:]; for (i, f) in m.fahrten.enumerated() { if let r = f.routeId, letzte[r] == nil { letzte[r] = i } }
    return m.runden.indices.sorted { (letzte[m.runden[$0].id] ?? .max, $0) < (letzte[m.runden[$1].id] ?? .max, $1) }
  }
  private var gewaehlt: Stelle { m.art == .frei ? .frei : m.art == .test ? .test : m.runden.indices.contains(m.wahl) ? .runde(m.runden[m.wahl].id) : .frei }
  private var inReihe: Bool { fokus != nil && fokus != .los }
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Spacer(minLength: 0)
      Text(ueber).font(.manrope(32, .semibold)).foregroundStyle(Farbe.hell)
      Text(m.titel).gross(140).lineLimit(1).minimumScaleFactor(0.45).padding(.bottom, 6)
      zahlen
      HStack(spacing: 26) {
        Button("Losfahren") { sofort(); m.losfahren() }.buttonStyle(Fernknopf(haupt: true, pt: 38)).focused($fokus, equals: .los)
        if m.art == .runde { Button { m.waehle(m.wahl, rev: !m.rev) } label: { Label("Andersherum", systemImage: m.rev ? "checkmark" : "arrow.triangle.2.circlepath") }.buttonStyle(Fernknopf(haupt: m.rev)) }
        if !m.sim && m.geraete?.gemerkt[.rolle] == nil { Button("Rolle verbinden") { weg.zuGeraeten() }.buttonStyle(Fernknopf()) }
        else { Button { weg.zuGeraeten() } label: { Fernpunkte() }.buttonStyle(Fernknopf()) }
      }
      .padding(.top, 40).frame(maxWidth: .infinity, alignment: .leading).focusSection()
      Spacer(minLength: 0)
      auswahl
    }
    .shadow(color: .black.opacity(0.4), radius: 18, y: 5)
    .defaultFocus($fokus, .los)
    .task { if !weg.imMenue && fokus == nil { fokus = .los } }
    .onChange(of: fokus) { alt, f in gehe(von: alt, zu: f) }
    .onPlayPauseCommand { sofort(); m.losfahren() }
  }
  private var ueber: String {
    switch m.art {
    case .test: "Jede Minute 20 Watt mehr"
    case .runde: m.rev ? "Runde, andersherum" : "Runde"
    case .frei: m.plan.map { p in p.erledigt ? "Heute schon gefahren" : p.art == .frei ? "Heute frei" : "Heute \(p.art.name) · \(fmt(p.minuten)) min" } ?? "Der Coach führt"
    }
  }
  private var zahlen: some View {
    HStack(alignment: .top, spacing: 60) {
      switch m.art {
      case .frei: Fernniveau(); Stapel(wert: fmt(m.werte.ftp), einheit: "FTP", h: 1080)
      case .test: Stapel(wert: fmt(max(100, runde(m.werte.ftp / 2))), einheit: "Watt zum Start", h: 1080); Stapel(wert: fmt(m.werte.ftp), einheit: "FTP bisher", h: 1080)
      case .runde:
        if let b = m.bahn { Stapel(wert: fmt(b.dist / 1000, 1), einheit: "km", h: 1080); Stapel(wert: fmt(b.gain), einheit: "Höhenmeter", h: 1080) }
        if let x = m.minuten { Stapel(wert: String(x), einheit: "Minuten", h: 1080) }
        if let r = m.rivaleDauer { Stapel(wert: zeit(Double(r)), einheit: "Bestzeit", h: 1080) }
      }
    }
  }
  private var auswahl: some View {
    ScrollViewReader { rolle in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 22) {
          karte(.frei, "Freie Fahrt", "Coach führt", 240) { Capsule().fill(Farbe.hell).frame(height: 3).frame(maxHeight: .infinity, alignment: .bottom) }
          ForEach(reihe, id: \.self) { i in
            let r = m.runden[i]
            karte(.runde(r.id), r.name, "\(fmt(r.dist / 1000, 1)) km · \(fmt(r.gain)) Hm", 320) { if m.profile.indices.contains(i) { Profil(bahn: m.profile[i], ort: nil) } }
          }
          karte(.test, "FTP-Test", "Rampe", 240) { HStack(alignment: .bottom, spacing: 6) { ForEach(0..<9, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(Farbe.hell.opacity(0.85)).frame(height: 58 * CGFloat(i + 2) / 10) } }.frame(maxHeight: .infinity, alignment: .bottom) }
        }
        .padding(.vertical, 24).padding(.horizontal, Fern.rand)
      }
      .scrollClipDisabled()
      .onChange(of: fokus) { _, f in if let f, f != .los { withAnimation(.easeOut(duration: 0.25)) { rolle.scrollTo(f, anchor: .center) } } }
      .onAppear { rolle.scrollTo(gewaehlt, anchor: .center) }
    }
    .padding(.horizontal, -Fern.rand).focusSection()
  }
  private func karte<B: View>(_ s: Stelle, _ name: String, _ unter: String, _ breite: CGFloat, @ViewBuilder _ bild: () -> B) -> some View {
    Button { fokus = s; waehle(s); m.losfahren() } label: {
      VStack(alignment: .leading, spacing: 4) {
        Text(name).font(.manrope(31, .bold)).lineLimit(1)
        Text(unter).font(.manrope(25, .medium)).foregroundStyle(Farbe.fg2).lineLimit(1)
        bild().frame(height: 58).padding(.top, 8)
      }.frame(width: breite, alignment: .leading)
    }
    .buttonStyle(Fernkarte(gewaehlt: gewaehlt == s)).focused($fokus, equals: s).id(s)
    .disabled(!inReihe && gewaehlt != s)   // von oben landet man auf dem Gewählten, sonst verstellte schon der Weg nach unten die Wahl
  }
  /* Gewählt wird, worauf man stehen bleibt; wer weitergeht oder klickt, wartet nicht */
  private func gehe(von alt: Stelle?, zu f: Stelle?) {
    let offen = warten != nil; warten?.cancel(); warten = nil
    guard let f, f != .los else { if offen, let alt, alt != .los { waehle(alt) }; return }
    guard f != gewaehlt else { return }
    warten = Task { try? await Task.sleep(for: .milliseconds(180)); if !Task.isCancelled { warten = nil; waehle(f) } }
  }
  private func sofort() { if let f = fokus, f != .los { warten?.cancel(); warten = nil; waehle(f) } }
  private func waehle(_ s: Stelle) {
    guard s != gewaehlt else { return }
    switch s { case .frei: m.waehleFrei(); case .test: m.waehleTest(); case let .runde(id): if let i = m.runden.firstIndex(where: { $0.id == id }) { m.waehle(i, rev: i == m.wahl ? m.rev : false) }; case .los: break }
  }
}
/* Eigene Ansicht, weil sich der Zustand zehnmal pro Sekunde ändert und sonst die ganze Seite mitrechnet */
private struct Fernniveau: View { @Environment(Modell.self) private var m; var body: some View { Stapel(wert: fmt(m.z.ziel), einheit: "Watt Niveau", h: 1080) } }
struct Fernpunkte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    HStack(spacing: 24) {
      ForEach(m.arten, id: \.self) { a in
        let s = m.zeigt(a)
        HStack(spacing: 11) { Circle().fill(s == .an ? Color(red: 0.30, green: 0.75, blue: 0.48) : s == .sucht ? Farbe.bernstein : Farbe.fg2.opacity(0.5)).frame(width: 16, height: 16).overlay(Circle().stroke(Fern.grund.opacity(0.5), lineWidth: 1.5)); Text(geraetName[a] ?? "") }
      }
    }
  }
}
/* Karte zum Bedienen: Glas; gewählt mit hellem Rand, im Fokus Bernstein, größer und davor */
struct Fernkarte: ButtonStyle {
  let gewaehlt: Bool; var rund: CGFloat = 30, wachse: CGFloat = 1.06, innen = EdgeInsets(top: 20, leading: 26, bottom: 20, trailing: 26)
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    let form = RoundedRectangle(cornerRadius: rund, style: .continuous)
    c.label.foregroundStyle(Farbe.fg).padding(innen)
      .background(fokus ? Color(red: 0.36, green: 0.16, blue: 0.20).opacity(0.95) : Fern.grund.opacity(gewaehlt ? 0.7 : 0.45), in: form)
      .overlay(form.strokeBorder(fokus ? Farbe.bernstein : gewaehlt ? Farbe.fg.opacity(0.85) : Farbe.fg.opacity(0.12), lineWidth: fokus ? 5 : gewaehlt ? 3 : 1.5))
      .shadow(color: fokus ? Farbe.bernstein.opacity(0.35) : .clear, radius: 26)
      .scaleEffect(c.isPressed ? 0.97 : fokus ? wachse : 1).animation(.spring(duration: 0.28, bounce: 0.25), value: fokus).zIndex(fokus ? 1 : 0)
  }
}
#endif
