/* Einstellungen am Fernseher: dieselben Werte wie im Profil des iPhones (gehen über iCloud hin und her), dazu Geräte und
   die Ecke, die es nur hier gibt. Alles gilt ab der nächsten Fahrt. */
#if os(tvOS)
import SwiftUI
import WattbuchKern
import WattbuchFunk

struct Ferneinstellungen: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  var body: some View {
    @Bindable var weg = weg
    VStack(alignment: .leading, spacing: 26) {
      Unterreihe(namen: ["Fahrer", "Coach", "Rolle", "Geräte", "Verbindungen"], wahl: $weg.einstellung)
      Group {
        switch weg.einstellung { case 0: fahrer; case 1: coach; case 2: rolle; case 3: Ferngeraete(); default: verbindungen }
      }
      .frame(maxWidth: 1300, maxHeight: .infinity, alignment: .topLeading).transition(.opacity).focusSection()
    }.animation(.easeInOut(duration: 0.22), value: weg.einstellung)
  }
  private func aendere(_ f: (inout Werte) -> Void) { m.aendere(f); m.waehleNeu() }

  private var fahrer: some View {
    let w = m.werte
    return VStack(spacing: 0) {
      Fernzeile(name: "FTP", unter: fmt(w.ftp / max(w.weight, 1), 2) + " W/kg") { Fernstufen(zahl: fmt(w.ftp), einheit: "W") { m.setze(ftp: m.werte.ftp + $0); m.waehleNeu() } }
      Fernzeile(name: "Gewicht") { Fernstufen(zahl: fmt(w.weight, 1), einheit: "kg") { m.setze(gewicht: m.werte.weight + $0 * 0.5); m.waehleNeu() } }
      Fernzeile(name: "Rad") { Fernstufen(zahl: fmt(w.bike, 1), einheit: "kg") { r in aendere { $0.bike = min(25, max(4, $0.bike + r * 0.5)) } } }
      Fernzeile(name: "FTP-Test") { Button("Zum Test") { m.waehleTest(); weg.seite = .fahren }.buttonStyle(Fernknopf()) }
    }
  }
  private var coach: some View {
    let w = m.werte, mal = w.coachMal ?? 1, stufe = Int(((mal - 1) * 100).rounded()), ohne = Set(w.wechselOhne ?? [])
    let niveau = m.plan.flatMap { $0.art == .test ? nil : $0.watt } ?? grundFuer(w.ftp, minuten: 60)
    return VStack(spacing: 0) {
      Fernzeile(name: "Niveau heute", unter: stufe == 0 ? "wie berechnet" : stufe > 0 ? "\(stufe) % strenger" : "\(-stufe) % milder", farbe: stufe == 0 ? Farbe.fg2 : Farbe.bernstein) {
        Fernstufen(zahl: fmt(max(60, w5(niveau * mal))), einheit: "W") { r in aendere { $0.coachMal = min(1.15, max(0.85, (((($0.coachMal ?? 1) - 1) * 100).rounded() + r * 5) / 100 + 1)) } }
      }
      Fernzeile(name: "Wechsel") { Fernwahl(namen: ["Aus", "Normal", "Oft"], wahl: w.wechsel ?? 1) { n in aendere { $0.wechsel = n } } }
      if (w.wechsel ?? 1) != 0 {
        Fernzeile(name: "Arten") {
          HStack(spacing: 18) {
            ForEach(["Antritt", "Tempo", "Treppe"], id: \.self) { n in
              let k = n.lowercased(), an = !ohne.contains(k)
              Button { aendere { x in var o = Set(x.wechselOhne ?? []); if an { if o.count < 2 { o.insert(k) } } else { o.remove(k) }; x.wechselOhne = o.sorted() } } label: { Label(n, systemImage: an ? "checkmark" : "minus") }.buttonStyle(Fernknopf(haupt: an))
            }
          }
        }
      }
      Fernzeile(name: "Endspurt", unter: "letzte Minute einer Runde") { anAus(w.endspurt != false) { n in aendere { $0.endspurt = n } } }
    }
  }
  private var rolle: some View {
    let w = m.werte
    return VStack(spacing: 0) {
      Fernzeile(name: "Watt halten", unter: "die Rolle regelt aufs Ziel") { anAus(w.erg != false) { n in aendere { $0.erg = n } } }
      Fernzeile(name: "Steigung", unter: "so stark spürt man sie") { Fernstufen(zahl: fmt(w.diff * 100), einheit: "%") { r in aendere { $0.diff = min(1, max(0, (($0.diff + r * 0.1) * 10).rounded() / 10)) } } }
      Fernzeile(name: "Ecke", unter: "über anderen Apps") { Fernwahl(namen: ["Nur in der Fahrt", "Immer"], wahl: m.eckeImmer ? 1 : 0) { m.eckeImmer = $0 == 1 } }
    }
  }
  private func anAus(_ an: Bool, _ setze: @escaping (Bool) -> Void) -> some View { Fernwahl(namen: ["Aus", "An"], wahl: an ? 1 : 0) { setze($0 == 1) } }
  private var verbindungen: some View {
    VStack(spacing: 0) {
      Fernzeile(name: "iCloud") {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
          stand(m.wolke == false ? "Nicht angemeldet" : m.abgleichAm.map { "Abgeglichen " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Noch nicht abgeglichen", gut: m.abgleichAm != nil && m.wolke != false)
        }
        Button("Jetzt abgleichen") { m.gleicheAb() }.buttonStyle(Fernknopf())
      }
      Fernzeile(name: "Strava", unter: m.strava.verbunden ? nil : "am iPhone verbinden") { stand(m.strava.verbunden ? "Verbunden" : "Nicht verbunden", gut: m.strava.verbunden) }
    }
  }
  private func stand(_ t: String, gut: Bool) -> some View { HStack(spacing: 14) { Circle().fill(gut ? Farbe.gut : Farbe.fg2.opacity(0.5)).frame(width: 16, height: 16); Text(t).font(.manrope(29, .semibold)).foregroundStyle(gut ? Farbe.gut : Farbe.fg2) }.lineLimit(1).fixedSize() }
}

/* Geräte: gemerkte verbinden sich von selbst, gefundene lassen sich wählen, vergessen in zwei Klicks */
private struct Ferngeraete: View {
  @Environment(Modell.self) private var m
  @State private var sicher: GeraetArt?
  @FocusState private var fokus: GeraetArt?
  var body: some View {
    VStack(spacing: 0) {
      ForEach(GeraetArt.allCases, id: \.self) { a in
        let an = m.zeigt(a) == .an, name = geraetName[a] ?? ""
        if let gem = m.geraete?.gemerkt[a] {
          let ruht = m.geraete?.ruht.contains(a) == true && !an
          Fernzeile(name: name, unter: m.namen[a] ?? gem.name) {
            stand(m.z.geraete[a] == .an ? "Verbunden" : an ? "Kommt \(m.kadenzVon)" : ruht ? "Ruht, nur zwei gleichzeitig" : "Wird gesucht", an ? Farbe.gut : ruht ? Farbe.fg2 : Farbe.bernstein)
            Button(sicher == a ? "Wirklich vergessen" : "Vergessen") { if sicher == a { sicher = nil; m.geraete?.vergiss(a) } else { sicher = a } }.buttonStyle(Fernknopf(rot: sicher == a)).focused($fokus, equals: a)
          }
        } else if m.sim { Fernzeile(name: name, unter: m.namen[a]) { stand(an ? "Verbunden" : m.zeigt(a) == .sucht ? "Wird gesucht" : "Aus", an ? Farbe.gut : Farbe.fg2) } }
        else {
          let belegt = Set((m.geraete?.gemerkt ?? [:]).values.map(\.id)), funde = m.funde.filter { $0.arten.contains(a) && !belegt.contains($0.id) }
          Fernzeile(name: name, unter: a == .kadenz ? (an ? "Kommt \(m.kadenzVon)" : "Kommt von Powermeter oder Rolle") : nil, farbe: an ? Farbe.gut : Farbe.fg2) {
            if funde.isEmpty { if a != .kadenz { stand("Suche …", Farbe.fg2) } }
            else { ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 20) { ForEach(funde) { f in Button(f.name) { m.geraete?.waehle(a, f) }.buttonStyle(Fernknopf()) } }.padding(.vertical, 20).padding(.horizontal, 24) }.frame(maxWidth: 860).defaultScrollAnchor(.trailing) }
          }
        }
      }
    }
    .onChange(of: fokus) { _, f in if f != sicher { sicher = nil } }
    .onAppear { m.geraete?.wahl(offen: true) }.onDisappear { m.geraete?.wahl(offen: false) }
  }
  private func stand(_ t: String, _ f: Color) -> some View { Text(t).font(.manrope(29, .semibold)).foregroundStyle(f).lineLimit(1).fixedSize() }
}

#if DEBUG
/* Erfundene Fahrten und eine Saison zum Ansehen im Simulator (-sim -beispiel) */
func fernBeispiel(_ sp: Speicher, runden: [Strecke]) {
  guard sp.fahrt("b0") == nil else { return }
  for i in 0..<40 {
    let n = 1500 + (i * 211) % 2400, vor = Double(134 - i * 3 - (i % 4 == 0 ? 1 : 0)) * 86400 - 3600 * Double(i % 5)
    let p = (0..<n).map { s -> Double in
      let welle = 45 * sin(Double(s) / 60 + Double(i)), korn = Double((s * 7 + i) % 23), stoss: Double = s > n / 2 && s < n / 2 + 90 ? 70 : 0
      return (130 + Double(i) + welle + korn + stoss).rounded()
    }
    let auf = i % 3 != 0 && !runden.isEmpty, st = runden.isEmpty ? nil : runden[i % runden.count]
    var r = Fahrt(id: "b\(i)", start: isoText(Date().addingTimeInterval(-vor)), name: auf ? st!.name : "Freie Fahrt", p: p, gain: Double((i * 37) % 260), trainer: true, ftp: 200 + Double(i / 12) * 4, weight: 75)
    var weg = 0.0; r.dist = p.map { w in weg += 5.5 + w / 60; return (weg * 10).rounded() / 10 }
    r.alt = (0..<n).map { 180 + 30 * sin(Double($0) / 400) }; r.hr = i % 4 == 1 ? nil : p.map { 100 + $0 / 4 }; r.cad = p.map { _ in 86 }
    if auf { r.routeId = st!.id; r.rev = false }
    sp.fahrtSpeichern(r)
  }
}
func fernSaison() -> Saison { let h = tagNr(Date()); return Saison(art: .ftp, ziel: 225, bis: isoTag(h + 52), von: isoTag(h - 17), ftp0: 200, last0: 180, tage: 3, minuten: 50) }
#endif
#endif
