/* Einstellungen am Fernseher, geordnet nach dem, was man vorhat (30.12.2026): Geräte (FernseherGeraete.swift), Fahrt (wie der
   Coach und die Rolle sich anfühlen), Fahrer (die eigenen Werte), App. Dieselben Werte wie im Profil des iPhones, sie gehen
   über iCloud hin und her. Alles gilt ab der nächsten Fahrt. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Ferneinstellungen: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  var body: some View {
    @Bindable var weg = weg
    VStack(alignment: .leading, spacing: 26) {
      Unterreihe(namen: ["Geräte", "Fahrt", "Fahrer", "App"], wahl: $weg.einstellung)
      Group { switch weg.einstellung { case 0: Ferngeraete(); case 1: fahrt; case 2: fahrer; default: app } }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).transition(.opacity).focusSection()
    }.animation(.easeInOut(duration: 0.22), value: weg.einstellung)
  }
  private func aendere(_ f: (inout Werte) -> Void) { m.aendere(f); m.waehleNeu() }
  private func anAus(_ an: Bool, _ setze: @escaping (Bool) -> Void) -> some View { Fernwahl(namen: ["Aus", "An"], wahl: an ? 1 : 0) { setze($0 == 1) } }

  /* Links die Rolle und das Niveau, rechts die Wechsel des Coachs */
  private var fahrt: some View {
    let w = m.werte, mal = w.coachMal ?? 1, stufe = Int(((mal - 1) * 100).rounded()), ohne = Set(w.wechselOhne ?? []), wechsel = (w.wechsel ?? 1) != 0
    let niveau = m.plan.flatMap { $0.art == .test ? nil : $0.watt } ?? grundFuer(w.ftp, minuten: 60)
    return HStack(alignment: .top, spacing: Fern.spalt) {
      Fernkachel(hoch: false) {
        VStack(alignment: .leading, spacing: 0) {
          Fernkopf(text: "Widerstand").padding(.bottom, 8)
          Fernzeile(name: "Niveau heute", unter: stufe == 0 ? "wie berechnet" : stufe > 0 ? "\(stufe) % strenger" : "\(-stufe) % milder", farbe: stufe == 0 ? Ton.fg2 : Ton.achtung) {
            Fernstufen(zahl: fmt(max(60, w5(niveau * mal))), einheit: "W") { r in aendere { $0.coachMal = min(1.15, max(0.85, (((($0.coachMal ?? 1) - 1) * 100).rounded() + r * 5) / 100 + 1)) } }
          }
          Fernzeile(name: "Watt halten", unter: "die Rolle regelt aufs Ziel") { anAus(w.erg != false) { n in aendere { $0.erg = n } } }
          Fernzeile(name: "Steigung", unter: "so stark spürt man sie", letzte: true) { Fernstufen(zahl: fmt(w.diff * 100), einheit: "%") { r in aendere { $0.diff = min(1, max(0, (($0.diff + r * 0.1) * 10).rounded() / 10)) } } }
        }
      }
      Fernkachel(hoch: false) {
        VStack(alignment: .leading, spacing: 0) {
          Fernkopf(text: "Abwechslung").padding(.bottom, 8)
          Fernzeile(name: "Wechsel") { Fernwahl(namen: ["Aus", "Normal", "Oft"], wahl: w.wechsel ?? 1) { n in aendere { $0.wechsel = n } } }
          Fernzeile(name: "Arten") {
            HStack(spacing: 12) {
              ForEach(["Antritt", "Tempo", "Treppe"], id: \.self) { n in
                let k = n.lowercased(), an = !ohne.contains(k)
                Button { aendere { x in var o = Set(x.wechselOhne ?? []); if an { if o.count < 2 { o.insert(k) } } else { o.remove(k) }; x.wechselOhne = o.sorted() } } label: { Text(n) }.buttonStyle(Fernknopf(haupt: an && wechsel, pt: 25)).accessibilityAddTraits(an ? .isSelected : [])
              }
            }.disabled(!wechsel)
          }
          Fernzeile(name: "Endspurt", unter: "letzte Minute einer Runde", letzte: true) { anAus(w.endspurt != false) { n in aendere { $0.endspurt = n } } }
        }
      }
    }
  }
  private var fahrer: some View {
    let w = m.werte
    return HStack(alignment: .top, spacing: Fern.spalt) {
      Fernkachel(hoch: false) {
        VStack(alignment: .leading, spacing: 0) {
          Fernzeile(name: "FTP", unter: fmt(w.ftp / max(w.weight, 1), 2) + " W/kg") { Fernstufen(zahl: fmt(w.ftp), einheit: "W") { m.setze(ftp: m.werte.ftp + $0); m.waehleNeu() } }
          Fernzeile(name: "FTP-Test", unter: "misst sie neu", letzte: true) { Button("Zum Test") { m.waehleTest(); weg.seite = .fahren }.buttonStyle(Fernknopf()) }
        }
      }
      Fernkachel(hoch: false) {
        VStack(alignment: .leading, spacing: 0) {
          Fernzeile(name: "Gewicht") { Fernstufen(zahl: fmt(w.weight, 1), einheit: "kg") { m.setze(gewicht: m.werte.weight + $0 * 0.5); m.waehleNeu() } }
          Fernzeile(name: "Rad", letzte: true) { Fernstufen(zahl: fmt(w.bike, 1), einheit: "kg") { r in aendere { $0.bike = min(25, max(4, $0.bike + r * 0.5)) } } }
        }
      }
    }
  }
  private var app: some View {
    HStack(alignment: .top, spacing: Fern.spalt) {
      Fernkachel(hoch: false) {
        VStack(alignment: .leading, spacing: 0) {
          TimelineView(.periodic(from: .now, by: 30)) { _ in
            let gut = m.abgleichAm != nil && m.wolke != false
            Fernzeile(name: "iCloud", unter: m.wolke == false ? "nicht angemeldet" : m.abgleichAm.map { "abgeglichen " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "noch nicht abgeglichen", farbe: gut ? Ton.gut : Ton.fg2) { Button("Jetzt abgleichen") { m.gleicheAb() }.buttonStyle(Fernknopf()) }
          }
          Fernzeile(name: "Strava", unter: m.strava.verbunden ? "verbunden" : "am iPhone verbinden", farbe: m.strava.verbunden ? Ton.gut : Ton.fg2) { EmptyView() }
          Fernzeile(name: "Garmin", unter: m.koerper.tage.keys.max().map { "bis " + (heuteTag() - $0 < 1 ? "heute" : heuteTag() - $0 < 2 ? "gestern" : tagText($0)) } ?? "noch nichts vom iPhone", farbe: m.koerper.tage.isEmpty ? Ton.fg2 : Ton.gut, letzte: true) { EmptyView() }
        }
      }
      Fernkachel(hoch: false) { Fernzeile(name: "Ecke", unter: "über anderen Apps", letzte: true) { Fernwahl(namen: ["In der Fahrt", "Immer"], wahl: m.eckeImmer ? 1 : 0) { m.eckeImmer = $0 == 1 } } }
    }
  }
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
    if i % 3 == 0 { r.alt = p.map { _ in 180 }; r.gain = 0 }        // die freie Fahrt ist flach
    if i % 7 == 5 { draussenBeispiel(&r, i, sp) }
    sp.fahrtSpeichern(r)
  }
}
func fernSaison() -> Saison { let h = tagNr(Date()); return Saison(art: .ftp, ziel: 225, bis: isoTag(h + 52), von: isoTag(h - 17), ftp0: 200, last0: 180, tage: 3, minuten: 50) }
#endif
#endif
