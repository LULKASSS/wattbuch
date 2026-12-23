/* Stand: wo man steht, je Thema ein Bild, das ganz auf den Schirm passt. Gerechnet wird im Paket. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernstand: View {
  @Environment(Fernweg.self) private var weg
  var body: some View {
    @Bindable var weg = weg
    VStack(alignment: .leading, spacing: 40) {
      Unterreihe(namen: ["Form", "Umfang", "Leistung", "Bestwerte", "Saison"], wahl: $weg.stand)
      Group {
        switch weg.stand { case 0: Fernform(); case 1: Fernumfang(); case 2: Fernleistung(); case 3: Fernbeste(); default: Fernsaison() }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).transition(.opacity).focusSection()
    }.animation(.easeInOut(duration: 0.22), value: weg.stand)
  }
}
private struct Leer: View { let text: String; var body: some View { Text(text).gross(56).frame(maxWidth: .infinity, maxHeight: .infinity) } }

private struct Fernform: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = tagNr(Date()), v = formVerlauf(m.fahrten, heute: heute, tage: 84), hoch = max(10, v.map { max($0.fitness, $0.ermuedung) }.max() ?? 10) * 1.1
    if let l = v.last, !m.fahrten.isEmpty {
      let r = rampe(v), w = summe(m.fahrten, von: montag(heute), bis: heute)
      VStack(alignment: .leading, spacing: 44) {
        HStack(alignment: .top, spacing: 110) {
          Fernzahl(schild: "Fitness", zahl: fmt(l.fitness), unter: r.map { ($0 >= 0 ? "+" : "−") + fmt(abs($0), 1) + " in 7 Tagen" }, unterFarbe: (r ?? 0) > 0 ? Farbe.gut : Farbe.fg2, pt: 104)
          Fernzahl(schild: "Ermüdung", zahl: fmt(l.ermuedung), farbe: Fern.rose, pt: 104)
          Fernzahl(schild: "Form", zahl: (l.form > 0.5 ? "+" : l.form < -0.5 ? "−" : "") + fmt(abs(l.form)), unter: formWort(l.form), unterFarbe: l.form > 5 ? Farbe.gut : l.form < -25 ? Farbe.rot : Farbe.fg2, pt: 104)
          Fernzahl(schild: "Diese Woche", zahl: fmt(w.punkte), einheit: "Punkte", unter: w.n == 1 ? "1 Fahrt" : "\(w.n) Fahrten", pt: 104)
        }
        VStack(spacing: 14) {
          ZStack {
            Fernlinie(werte: v.map(\.fitness), hoch: hoch, breite: 5, punkt: true)
            Fernlinie(werte: v.map(\.ermuedung), farbe: Fern.rose, hoch: hoch, flaeche: false, breite: 3, punkt: true)
          }.frame(maxHeight: .infinity)
          HStack { Text(Fern.tag(heute - 83)); Spacer(); Text(Fern.tag(heute - 42)); Spacer(); Text("Heute") }.font(.manrope(25, .semibold)).foregroundStyle(Farbe.fg2)
        }
      }
    } else { Leer(text: "Noch keine Fahrt") }
  }
}

private struct Fernumfang: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = tagNr(Date()), wo = zeitraeume(m.fahrten, .woche, heute: heute, n: 12), mo = zeitraeume(m.fahrten, .monat, heute: heute, n: 1).last, ja = zeitraeume(m.fahrten, .jahr, heute: heute, n: 1).last, s = serie(m.fahrten, heute: heute)
    VStack(alignment: .leading, spacing: 44) {
      HStack(alignment: .top, spacing: 110) {
        ForEach(Array([("Diese Woche", wo.last), ("Dieser Monat", mo), ("Dieses Jahr", ja)].enumerated()), id: \.offset) { _, x in
          if let z = x.1 { Fernzahl(schild: x.0, zahl: fmt(z.km), einheit: "km", unter: "\(Fern.stunden(z.sek)) h · \(fmt(z.hm)) Hm", pt: 104) }
        }
        if s > 0 { Fernzahl(schild: "Serie", zahl: String(s), einheit: s == 1 ? "Woche" : "Wochen", farbe: Farbe.gut, pt: 104) }
      }
      Fernsaeulen(saeulen: wo.enumerated().map { i, z in .init(name: i == wo.count - 1 ? "Jetzt" : Fern.tag(z.von, "d.M."), wert: z.km, zahl: fmt(z.km), hell: i == wo.count - 1) }, breite: 84).frame(maxHeight: .infinity)
    }
  }
}

private struct Fernleistung: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = tagNr(Date()), alle = leistungskurve(m.fahrten), neu = leistungskurve(m.fahrten, ab: heute - 90), typ = fahrertyp(neu, ftp: m.werte.ftp), verlauf = ftpVerlauf(m.fahrten, ftpJetzt: m.werte.ftp)
    VStack(alignment: .leading, spacing: 44) {
      HStack(alignment: .top, spacing: 110) {
        let vor = verlauf.first.map { m.werte.ftp - $0.ftp } ?? 0
        Fernzahl(schild: "FTP", zahl: fmt(m.werte.ftp), einheit: "W", unter: abs(vor) >= 1 ? (vor > 0 ? "+" : "−") + fmt(abs(vor)) + " W seit " + (datum(verlauf[0].start).map { Fern.text($0, "MMMM yyyy") } ?? "") : nil, unterFarbe: vor > 0 ? Farbe.gut : Farbe.fg2, pt: 104)
        Fernzahl(schild: "Je Kilo", zahl: fmt(m.werte.ftp / max(m.werte.weight, 1), 2), einheit: "W/kg", pt: 104)
        if let t = typ { Fernzahl(schild: "Fahrertyp", zahl: t.name, unter: t.luecke.map { "Lücke: " + $0.name }, pt: 78) }
      }
      if alle.contains(where: { $0 != nil }) {
        VStack(alignment: .leading, spacing: 14) {
          HStack(spacing: 34) {
            Text("Beste Leistung").font(.sora(34, .semibold))
            ForEach([("90 Tage", Farbe.bernstein), ("Allzeit", Farbe.fg.opacity(0.28))], id: \.0) { x in HStack(spacing: 11) { Circle().fill(x.1).frame(width: 16, height: 16); Text(x.0).font(.manrope(26, .semibold)).foregroundStyle(Farbe.fg2) } }
          }
          Fernsaeulen(saeulen: DAUERN.indices.compactMap { i in alle.indices.contains(i) ? alle[i].map { a in let n = neu.indices.contains(i) ? neu[i] : nil; return .init(name: dauerText(DAUERN[i]), wert: n ?? 0, zahl: fmt(n ?? a), hell: n != nil, dahinter: a) } : nil }, breite: 110).frame(maxHeight: .infinity)
        }
      }
    }
  }
}

private struct Fernbeste: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let b = bestwerte(m.fahrten)
    if b.isEmpty { Leer(text: "Noch keine Fahrt") }
    else {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 56) {
        ForEach(Array(b.prefix(9).enumerated()), id: \.offset) { _, x in
          let w: (String, String) = switch x.art { case .km: (fmt(x.wert, 1), "km"); case .kmh: (fmt(x.wert, 1), "km/h"); case .watt: (fmt(x.wert), "W"); case .hm: (fmt(x.wert), "Hm"); case .zeit: (zeit(x.wert), "") }
          Fernzahl(schild: x.name, zahl: w.0, einheit: w.1, unter: Fern.wann(x.start), pt: 84)
        }
      }
    }
  }
}

/* ---------- Saison: der Weg zum Ziel, oder das Ziel selbst einstellen ---------- */
private struct Fernsaison: View {
  @Environment(Modell.self) private var m
  @State private var aendern = false
  @FocusState private var knopf: Bool
  var body: some View {
    if aendern { Fernziel { aendern = false; Task { knopf = true } } }
    else if let s = m.saison, let p = m.plan { weg(s, p) }
    else {
      VStack(alignment: .leading, spacing: 34) { Text("Keine Saison").gross(84); Button("Ziel setzen") { aendern = true }.buttonStyle(Fernknopf(haupt: true, pt: 34)).focused($knopf) }.padding(.top, 60)
    }
  }
  private func weg(_ s: Saison, _ p: Tagesplan) -> some View {
    let heute = tagNr(Date()), f = fortschritt(s, m.fahrten, ftp: m.werte.ftp), e = s.art == .ftp ? "W" : "km"
    let woche = planTage(s, m.fahrten, heute: heute, ftp: m.werte.ftp, von: montag(heute), bis: montag(heute) + 6, mitTest: true)
    let alle = wochen(s)
    return VStack(alignment: .leading, spacing: 38) {
      HStack(alignment: .top, spacing: 100) {
        Fernzahl(schild: "Ziel bis " + Fern.tag(tagAus(s.bis)), zahl: fmt(s.ziel), einheit: e, unter: "Jetzt \(fmt(f.jetzt)) \(e)", pt: 104)
        Fernzahl(schild: "Heute", zahl: p.erledigt ? "Gefahren" : p.art.name, unter: p.erledigt || p.art == .frei ? nil : "\(fmt(p.minuten)) min · \(fmt(p.watt)) W", farbe: p.erledigt ? Farbe.gut : Farbe.fg, pt: 78)
        Fernzahl(schild: "Woche \(p.woche.nr) von \(p.wochen)", zahl: "\(p.fahrtenIst) von \(p.fahrtenSoll)", unter: "\(fmt(p.ist)) von \(fmt(p.soll)) Punkten", farbe: p.fahrtenIst >= p.fahrtenSoll ? Farbe.gut : Farbe.fg, pt: 78)
        Spacer(minLength: 0)
        Button("Ziel ändern") { aendern = true }.buttonStyle(Fernknopf()).focused($knopf).padding(.top, 30)
      }
      GeometryReader { g in Capsule().fill(Farbe.fg.opacity(0.13)).overlay(alignment: .leading) { Capsule().fill(Farbe.bernstein).frame(width: max(16, g.size.width * CGFloat(min(1, max(0, f.anteil))))) } }.frame(height: 16)
      HStack(alignment: .top, spacing: 90) {
        VStack(alignment: .leading, spacing: 12) {
          Text("Diese Woche").font(.sora(34, .semibold))
          Fernsaeulen(saeulen: woche.map { t in .init(name: String(Fern.tag(t.tag, "EEEEEE").prefix(2)), wert: t.art == .frei && !t.gefahren ? 0 : t.minuten, zahl: t.minuten > 0 && (t.gefahren || t.art != .frei) ? fmt(t.minuten) : " ", hell: t.heute, farbe: t.gefahren ? Farbe.gut : nil) }, breite: 70)
        }
        VStack(alignment: .leading, spacing: 12) {
          Text("Alle Wochen").font(.sora(34, .semibold))
          Fernsaeulen(saeulen: alle.map { w in .init(name: alle.count > 14 && w.nr % 2 == 0 ? " " : String(w.nr), wert: w.soll, zahl: " ", hell: w.nr == p.woche.nr) }, breite: 46)
        }
      }.frame(maxHeight: .infinity)
    }
  }
}
/* Das Ziel einstellen, wie am iPhone: Ziel, Termin, Zeit dafür, daneben die Schätzung */
private struct Fernziel: View {
  @Environment(Modell.self) private var m
  let zu: () -> Void
  @State private var art = 0
  @State private var ziel = 0.0
  @State private var tage = 3.0
  @State private var minuten = 45.0
  @State private var sicher = false
  @State private var bis = 0      // Tag des Ziels; ein vorhandener Termin bleibt genau, bis man ihn verstellt
  @FocusState private var ende: Bool
  var body: some View {
    let heute = tagNr(Date()), fit = form(m.fahrten, heute: heute).fitness, reicht = schaetzeFtp(m.werte.ftp, fitness: fit, tage: tage, minuten: minuten, wochenBis: max(0, Double(bis - heute) / 7))
    HStack(alignment: .top, spacing: 90) {
      VStack(spacing: 0) {
        Fernzeile(name: "Ziel") { Fernwahl(namen: ["FTP", "Lange Tour"], wahl: art) { if $0 != art { art = $0; ziel = $0 == 0 ? runde(m.werte.ftp * 1.05) : 100 } } }
        Fernzeile(name: art == 0 ? "Ziel-FTP" : "Länge") { Fernstufen(zahl: fmt(ziel), einheit: art == 0 ? "W" : "km") { ziel = art == 0 ? min(500, max(80, ziel + $0)) : min(400, max(30, ziel + $0 * 5)) } }
        Fernzeile(name: "Bis", unter: Fern.tag(bis, "d. MMMM yyyy")) { Fernstufen(zahl: fmt(Double(bis - heute) / 7), einheit: "Wo.") { bis = min(heute + 364, max(heute + 7, bis + Int($0) * 7)) } }
        Fernzeile(name: "Fahrten je Woche") { Fernstufen(zahl: fmt(tage), einheit: "") { tage = min(7, max(1, tage + $0)) } }
        Fernzeile(name: "Minuten je Fahrt") { Fernstufen(zahl: fmt(minuten), einheit: "") { minuten = min(180, max(20, minuten + $0 * 5)) } }
      }.frame(width: 1060)
      VStack(alignment: .leading, spacing: 34) {
        Fernzahl(schild: "Je Woche", zahl: fmt(tage * minuten / 60, 1), einheit: "h")
        if art == 0 { Fernzahl(schild: "Reicht etwa für", zahl: fmt(reicht), einheit: "W", farbe: reicht >= ziel ? Farbe.gut : Farbe.bernstein) }
        Button(m.saison == nil ? "Saison starten" : "Übernehmen") { speichern(heute); zu() }.buttonStyle(Fernknopf(haupt: true, pt: 34)).padding(.top, 20)
        if m.saison != nil { Button(sicher ? "Wirklich beenden" : "Saison beenden") { if sicher { m.setze(saison: nil); m.waehleNeu(); zu() } else { sicher = true } }.buttonStyle(Fernknopf(rot: sicher)).focused($ende) }
      }.focusSection()
    }
    .onChange(of: ende) { _, da in if !da { sicher = false } }
    .onExitCommand { zu() }
    .onAppear {
      if let s = m.saison { art = s.art == .ftp ? 0 : 1; ziel = s.ziel; bis = tagAus(s.bis); tage = s.tage ?? 3; minuten = s.minuten ?? 45 } else { ziel = runde(m.werte.ftp * 1.05); bis = heute + 84 }
    }
  }
  private func speichern(_ heute: Int) {
    var s = m.saison ?? Saison(art: .ftp, ziel: ziel, bis: "", von: isoTag(heute), ftp0: m.werte.ftp, last0: gewohnt(m.fahrten, heute: heute))
    s.art = art == 0 ? .ftp : .tour; s.ziel = ziel; s.bis = isoTag(bis); s.tage = tage; s.minuten = minuten
    m.setze(saison: s)
    m.waehleNeu()
  }
}
#endif
