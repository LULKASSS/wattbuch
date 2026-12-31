/* Fahren: links der Held mit dem, was gewählt ist, und „Losfahren“, rechts fliegt die Kamera über die Strecke. Unten eine
   Reihe ohne Scrollen (Wunsch von Lukas, 30.12.2026): die drei zuletzt gefahrenen Strecken, freie Fahrt, FTP-Test, „Alle
   Strecken“. Lostreten startet von jeder Seite aus. In der Reihe wählt der Fokus, ein Klick (oder Play) fährt los. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernfahren: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  enum Stelle: Hashable { case los, frei, runde(String), test, alle }
  @FocusState private var fokus: Stelle?
  @State private var warten: Task<Void, Never>?
  @State private var hin: Stelle?          // dorthin soll der Fokus gleich, auch wenn es nicht das Gewählte ist
  static let vorn = 3
  /* Zuletzt gefahrene zuerst; was noch nie dran war, dahinter nach Länge */
  private var reihe: [Int] {
    var letzte: [String: Int] = [:]; for (i, f) in m.fahrten.enumerated() { if let r = f.routeId, letzte[r] == nil { letzte[r] = i } }
    return m.runden.indices.sorted { (letzte[m.runden[$0].id] ?? .max, $0) < (letzte[m.runden[$1].id] ?? .max, $1) }
  }
  private func gewaehlt(_ vorn: ArraySlice<Int>) -> Stelle {
    switch m.art { case .frei: .frei; case .test: .test; case .runde: vorn.contains(m.wahl) ? .runde(m.runden[m.wahl].id) : .alle }
  }
  private var inReihe: Bool { fokus != nil && fokus != .los }
  var body: some View {
    let alle = reihe
    Group { if weg.alle { Fernstrecken(reihe: alle) { i in zurueck(i) } } else { seite(alle) } }.transition(.opacity)
  }
  private func seite(_ alle: [Int]) -> some View {
    VStack(alignment: .leading, spacing: 30) {
      Fernauswahl(fokus: $fokus) { sofort(); m.losfahren() }.frame(width: 930).environment(\.stimmung, stimmung).focusSection()
        .background { Weichschatten(kraft: 0.25, weit: 30, y: 12, rund: Fern.rund + 6).equatable() }
      auswahl(alle)
    }
    .defaultFocus($fokus, .los)
    .task { if !weg.imMenue && fokus == nil { let z = hin ?? .los; fokus = z; try? await Task.sleep(for: .milliseconds(60)); if fokus != z && !weg.imMenue { fokus = z }; hin = nil } }
    .onChange(of: fokus) { alt, f in gehe(von: alt, zu: f) }
    .onPlayPauseCommand { sofort(); m.losfahren() }
  }
  private var stimmung: Stimmung {
    switch m.art { case .frei: m.plan.map { $0.art == .frei ? .tanne : Haerte($0.art).stimmung } ?? .tanne; case .test: .glut; case .runde: m.bahn.map { .strecke(hm: $0.gain, meter: $0.dist) } ?? .tanne }
  }
  private func auswahl(_ alle: [Int]) -> some View {
    let vorn = alle.prefix(Fernfahren.vorn), g = gewaehlt(vorn)
    return HStack(spacing: Fern.spalt) {
      ForEach(vorn, id: \.self) { i in
        let r = m.runden[i]
        karte(.runde(r.id), g, r.name, "\(fmt(r.dist / 1000, 1)) km, \(fmt(r.gain)) Hm") { Streckenbild(s: r) }
      }
      karte(.frei, g, "Freie Fahrt", "Coach führt") { Image(systemName: "infinity").font(.s(58, .medium)).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background { Ausschnitt(t: .tanne, rund: Fern.rund - 14) } }
      karte(.test, g, "FTP-Test", "Rampe") {
        HStack(alignment: .bottom, spacing: 7) { ForEach(0..<9, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.4 + 0.075 * Double(i))).frame(width: 13, height: 66 * CGFloat(i + 3) / 11) } }.frame(maxWidth: .infinity, maxHeight: .infinity).background { Ausschnitt(t: .glut, rund: Fern.rund - 14) }
      }
      karte(.alle, g, "Alle Strecken", m.art == .runde && g == .alle ? m.titel : "\(m.runden.count)") {
        HStack(spacing: 16) { ForEach((alle.count > Fernfahren.vorn ? Array(alle.dropFirst(Fernfahren.vorn)) : alle).prefix(3), id: \.self) { i in Umriss(line: m.runden[i].line, farbe: Ton.fg2, dick: 3).equatable() } }.padding(.horizontal, 22).padding(.vertical, 34).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ton.mulde, in: RoundedRectangle(cornerRadius: Fern.rund - 14, style: .continuous))
      }
    }
    .frame(height: 232).focusSection()
  }
  private func karte<B: View>(_ s: Stelle, _ g: Stelle, _ name: String, _ unter: String, @ViewBuilder _ bild: () -> B) -> some View {
    Button { if s == .alle { warten?.cancel(); warten = nil; weg.alle = true } else { fokus = s; waehle(s); m.losfahren() } } label: { Streckenkarte(name: name, unter: unter, bild: bild()) }
      .buttonStyle(Fernkarte(gewaehlt: g == s, schatten: true)).focused($fokus, equals: s)
      .disabled(!inReihe && g != s && hin != s)   // von oben landet man auf dem Gewählten, sonst verstellte schon der Weg nach unten die Wahl
  }
  /* Aus „Alle Strecken“ zurück: mit einer Wahl auf „Losfahren“, ohne wieder auf die Karte */
  private func zurueck(_ i: Int?) {
    if let i { m.waehle(i, rev: i == m.wahl ? m.rev : false) }
    hin = i == nil ? .alle : .los; weg.alle = false
  }
  /* Gewählt wird, worauf man stehen bleibt; wer weitergeht oder klickt, wartet nicht */
  private func gehe(von alt: Stelle?, zu f: Stelle?) {
    let offen = warten != nil; warten?.cancel(); warten = nil
    guard let f, f != .los, f != .alle else { if offen, let alt, f != .alle { waehle(alt) }; return }
    warten = Task { try? await Task.sleep(for: .milliseconds(180)); if !Task.isCancelled { warten = nil; waehle(f) } }
  }
  private func sofort() { if let f = fokus, f != .los { warten?.cancel(); warten = nil; waehle(f) } }
  private func waehle(_ s: Stelle) {
    switch s {
    case .frei: if m.art != .frei { m.waehleFrei() }
    case .test: if m.art != .test { m.waehleTest() }
    case let .runde(id): if let i = m.runden.firstIndex(where: { $0.id == id }), m.art != .runde || i != m.wahl { m.waehle(i, rev: i == m.wahl ? m.rev : false) }
    case .los, .alle: break
    }
  }
}

/* ---------- Der Held: was gewählt ist ---------- */
private struct Fernauswahl: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  let fokus: FocusState<Fernfahren.Stelle?>.Binding, los: () -> Void
  var body: some View {
    Fernheld(saat: m.titel.unicodeScalars.reduce(5) { ($0 * 31 + Int($1.value)) % 97 }) {
      Text(ueber).font(.s(29, .medium)).foregroundStyle(Auf.fg2).lineLimit(1)
      Text(m.titel).font(.breit(66, .bold)).tracking(-2).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 2)
      HStack(alignment: .top, spacing: 52) { zahlen }.padding(.top, 14)
      bild.padding(.top, 22)
      HStack(spacing: 18) {
        Button("Losfahren") { los() }.buttonStyle(Fernknopf(haupt: true, held: true, pt: 35)).focused(fokus, equals: .los)
        if !m.sim && m.gemerkt[.rolle] == nil { Button("Rolle verbinden") { weg.zuGeraeten() }.buttonStyle(Fernknopf(held: true)) }
        else { Button { weg.zuGeraeten() } label: { Fernpunkte() }.buttonStyle(Fernknopf(held: true, pt: 25)).accessibilityLabel("Geräte") }
        if m.art == .runde { Button { m.waehle(m.wahl, rev: !m.rev) } label: { Image(systemName: "arrow.triangle.2.circlepath") }.buttonStyle(Fernknopf(haupt: m.rev, held: true, rund: true)).accessibilityLabel("Andersherum") }
      }
      .padding(.top, 28)
    }
  }
  private var ueber: String {
    switch m.art {
    case .test: "Jede Minute 20 Watt mehr"
    case .runde: m.rev ? "Andersherum" : "Runde"
    case .frei: m.plan.map { p in p.erledigt ? "Heute schon gefahren" : p.art == .frei ? "Heute frei" : "Heute \(p.art.name), \(fmt(p.minuten)) min" } ?? "Der Coach führt"
    }
  }
  @ViewBuilder private var zahlen: some View {
    switch m.art {
    case .frei: Fernniveau(); Fernzahl(schild: "FTP", zahl: fmt(m.werte.ftp), einheit: "W", pt: 54, held: true)
    case .test: Fernzahl(schild: "Start", zahl: fmt(Rampe(ftp: m.werte.ftp).start), einheit: "W", pt: 54, held: true); Fernzahl(schild: "FTP bisher", zahl: fmt(m.werte.ftp), einheit: "W", pt: 54, held: true)
    case .runde:
      if let b = m.bahn { Fernzahl(schild: "Strecke", zahl: fmt(b.dist / 1000, 1), einheit: "km", pt: 54, held: true); Fernzahl(schild: "Höhe", zahl: fmt(b.gain), einheit: "m", pt: 54, held: true) }
      if let x = m.minuten { Fernzahl(schild: "Etwa", zahl: String(x), einheit: "min", pt: 54, held: true) }
      if let r = m.rivaleDauer { Fernzahl(schild: "Bestzeit", zahl: zeit(Double(r)), pt: 54, held: true) }
    }
  }
  /* Runde: ihr Höhenprofil, der Punkt sitzt am höchsten. Freie Fahrt: Minuten je Tag der letzten vier Wochen. Test: die
     Rampe, gestrichelt die FTP. */
  @ViewBuilder private var bild: some View {
    switch m.art {
    case .runde: if let b = m.bahn { let p = Hoehenstriche.aus(b, 84); Fernstriche(s: p.s, an: p.oben, hoch: p.hoch).id(b.id + (m.rev ? "<" : "")) }
    case .frei:
      let heute = tagNr(Date()), je = Dictionary(grouping: m.fahrten.prefix(80).filter { ($0.tag ?? 0) > heute - 28 }) { $0.tag ?? 0 }
      VStack(spacing: 0) {
        Fernstriche(s: (0..<28).map { i in Strich((je[heute - 27 + i] ?? []).reduce(0) { $0 + $1.zeit / 60 }, Auf.fg.opacity(0.62)) }, an: 27, hoch: 60 * 1.5).id("frei")
        Fernfuss(links: tagText(heute - 27), rechts: "Heute")
      }
    case .test:
      let r = Rampe(ftp: m.werte.ftp), n = max(8, Int(((m.werte.ftp / 0.75 - r.start) / Rampe.stufeW).rounded(.up)) + 2)
      VStack(spacing: 0) {
        Fernstriche(s: (0..<n).map { Strich(r.start + Double($0) * Rampe.stufeW, Auf.fg.opacity(0.62)) }, marken: [m.werte.ftp]).id("test")
        Fernfuss(links: "1 min", rechts: "\(n) min")
      }
    }
  }
}
/* Das Höhenprofil als dünne Striche; flache Strecken bleiben flach (mindestens 40 m Höhe füllen das Bild) */
enum Hoehenstriche {
  static func aus(_ b: Bahn, _ n: Int, farbe: Color = Auf.fg.opacity(0.62)) -> (s: [Strich], oben: Int?, hoch: Double) {
    guard b.ele.count > 1, let lo = b.ele.min(), let hi = b.ele.max() else { return ([], nil, 1) }
    let sp = max(hi - lo, 40), w = (0..<n).map { i in eleAt(b, b.dist * (Double(i) + 0.5) / Double(n)) - lo + sp * 0.12 }
    return (w.map { Strich($0, farbe) }, hi - lo > 12 ? w.indices.max { w[$0] < w[$1] } : nil, sp * 1.12)
  }
}
/* Eigene Ansicht, weil sich der Zustand zehnmal pro Sekunde ändert und sonst die ganze Seite mitrechnet */
private struct Fernniveau: View { @Environment(Modell.self) private var m; var body: some View { Fernzahl(schild: "Niveau", zahl: fmt(m.z.ziel), einheit: "W", pt: 54, held: true) } }
/* Vier Punkte: was ankommt */
struct Fernpunkte: View {
  @Environment(Modell.self) private var m
  @Environment(\.isFocused) private var fokus
  var body: some View {
    HStack(spacing: 22) {
      ForEach(m.ankunft) { a in
        HStack(spacing: 10) { Circle().fill(a.stand == .an ? (fokus ? Color(red: 0.05, green: 0.45, blue: 0.27) : Auf.gut) : a.stand == .sucht ? (fokus ? Color(red: 0.62, green: 0.16, blue: 0.05) : Auf.achtung) : (fokus ? Auf.tinte : Auf.fg).opacity(0.35)).frame(width: 15, height: 15); Text(a.name) }
      }
    }
  }
}

/* ---------- Karten der Strecken ---------- */
/* Eine Strecke erkennt man an ihrem Umriss, die Farbe sagt, wie bergig sie ist (wie am iPhone) */
struct Streckenbild: View {
  let s: Strecke
  var body: some View {
    Umriss(line: s.line, farbe: .white, dick: 4).equatable().padding(18).frame(maxWidth: .infinity, maxHeight: .infinity).background { Ausschnitt(t: .strecke(hm: s.gain, meter: s.dist), rund: Fern.rund - 14) }
  }
}
struct Streckenkarte<B: View>: View {
  let name: String, unter: String, bild: B
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      bild.frame(maxHeight: .infinity)
      Text(name).font(.s(27, .semibold)).padding(.top, 12).padding(.horizontal, 8)
      Text(unter).font(.s(23)).foregroundStyle(Ton.fg2).padding(.horizontal, 8)
    }.lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}
/* Alle Strecken als Raster, zuletzt gefahrene zuerst. Ein Klick wählt, Zurück lässt alles, wie es war. */
private struct Fernstrecken: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  let reihe: [Int], fertig: (Int?) -> Void
  @FocusState private var fokus: String?
  private var hier: String? { m.art == .runde && m.runden.indices.contains(m.wahl) ? m.runden[m.wahl].id : reihe.first.map { m.runden[$0].id } }
  var body: some View {
    ScrollViewReader { rolle in
      ScrollView(showsIndicators: false) {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Fern.spalt), count: 5), spacing: Fern.spalt) {
          ForEach(reihe, id: \.self) { i in
            let r = m.runden[i]
            Button { fertig(i) } label: { Streckenkarte(name: r.name, unter: "\(fmt(r.dist / 1000, 1)) km, \(fmt(r.gain)) Hm", bild: Streckenbild(s: r)).frame(height: 218) }
              .buttonStyle(Fernkarte(gewaehlt: m.art == .runde && i == m.wahl)).focused($fokus, equals: r.id).id(r.id)
          }
        }
        .padding(.horizontal, 24).padding(.vertical, 26)
      }
      .padding(.horizontal, -24)
      .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.025), .init(color: .black, location: 0.96), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -40))
      .onAppear { if let h = hier { rolle.scrollTo(h, anchor: .center) } }
      .task { try? await Task.sleep(for: .milliseconds(80)); if !weg.imMenue { fokus = hier } }
    }
    .focusSection().onExitCommand { fertig(nil) }
  }
}
#endif
