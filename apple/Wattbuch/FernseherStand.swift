/* Stand: wo man steht, je Thema ein Bild, das ganz auf den Schirm passt: links der Held, rechts Kacheln. Gerechnet wird im Paket,
   wie am iPhone mit allen Fahrten, auch denen nur aus Garmin; allein die Saison zählt nur die eigenen. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernstand: View {
  @Environment(Fernweg.self) private var weg
  var body: some View {
    @Bindable var weg = weg
    VStack(alignment: .leading, spacing: 26) {
      Unterreihe(namen: ["Form", "Umfang", "Leistung", "Bestwerte", "Saison", "Körper"], wahl: $weg.stand)
      Group {
        switch weg.stand { case 0: Fernform(); case 1: Fernumfang(); case 2: Fernleistung(); case 3: Fernbeste(); case 4: Fernsaison(); default: Fernkoerper() }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).transition(.opacity).focusSection()
    }.animation(.easeInOut(duration: 0.22), value: weg.stand)
  }
}
struct Leer: View { let text: String; var body: some View { Text(text).font(.breit(54, .bold)).foregroundStyle(Ton.fg2).frame(maxWidth: .infinity, maxHeight: .infinity) } }
/* Held links, rechts eine Spalte Kacheln */
private struct Fernseite<H: View, K: View>: View {
  let saat: Int, stimmung: Stimmung; @ViewBuilder let held: H; @ViewBuilder let kacheln: K
  var body: some View {
    HStack(spacing: Fern.spalt) { Fernheld(saat: saat) { held }.environment(\.stimmung, stimmung); VStack(spacing: Fern.spalt) { kacheln }.frame(width: 480) }
  }
}

private struct Fernform: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = heuteTag(), v = formVerlauf(m.alle, heute: heute, tage: 84)
    if let l = v.last, !m.alle.isEmpty {
      let r = rampe(v), w = summe(m.alle, von: montag(heute), bis: heute)
      Fernseite(saat: 11, stimmung: .tanne) {
        Fernheldkopf(name: "Fitness", zahl: fmt(l.fitness), um: r.map { Um(text: fmt(abs($0), 1), hoch: $0 >= 0, gut: $0 > 0.05 ? true : nil) }, unter: r == nil ? "" : "in 7 Tagen")
        Fernstriche(s: v.map { Strich($0.fitness, Auf.fg.opacity(0.62)) }, an: v.count - 1).padding(.top, 24)
        Fernfuss(links: tagText(heute - v.count + 1), rechts: "Heute")
      } kacheln: {
        Fernkachel { Fernzahl(schild: "Form", zahl: (l.form > 0.5 ? "+" : l.form < -0.5 ? "−" : "") + fmt(abs(l.form)), unter: formWort(l.form), unterFarbe: l.form > 5 ? Ton.gut : l.form < -25 ? Ton.rot : Ton.fg2, pt: 72) }
        Fernkachel { VStack(alignment: .leading, spacing: 16) { Fernzahl(schild: "Ermüdung", zahl: fmt(l.ermuedung), pt: 72); Fernlinie(werte: v.suffix(42).map(\.ermuedung), farbe: Stimmung.tanne.akzent, punkt: true) } }
        Fernkachel { Fernzahl(schild: "Diese Woche", zahl: fmt(w.punkte), einheit: "Punkte", unter: w.n == 1 ? "1 Fahrt" : "\(w.n) Fahrten", pt: 72) }
      }
    } else { Leer(text: "Noch keine Fahrt") }
  }
}

private struct Fernumfang: View {
  @Environment(Modell.self) private var m
  private func std(_ s: Double) -> String { stunden(s) + " h" }
  var body: some View {
    let heute = heuteTag(), wo = zeitraeume(m.alle, .woche, heute: heute, n: 12), mo = zeitraeume(m.alle, .monat, heute: heute, n: 1).last, ja = zeitraeume(m.alle, .jahr, heute: heute, n: 1).last, s = serie(m.alle, heute: heute)
    Fernseite(saat: 23, stimmung: .glut) {
      if let z = wo.last { Fernheldkopf(name: "Diese Woche", zahl: fmt(z.km), einheit: "km", unter: "\(std(z.sek)), \(fmt(z.hm)) Hm") }
      Fernsaeulen(saeulen: wo.enumerated().map { i, z in .init(name: i == wo.count - 1 ? "Jetzt" : tagText(z.von, "d.M."), wert: z.km, zahl: fmt(z.km), hell: i == wo.count - 1) }, breite: 26, held: true).padding(.top, 24)
    } kacheln: {
      if let z = mo { Fernkachel { Fernzahl(schild: "Dieser Monat", zahl: fmt(z.km), einheit: "km", unter: "\(std(z.sek)), \(fmt(z.hm)) Hm", pt: 72) } }
      if let z = ja { Fernkachel { Fernzahl(schild: "Dieses Jahr", zahl: fmt(z.km), einheit: "km", unter: "\(std(z.sek)), \(fmt(z.hm)) Hm", pt: 72) } }
      Fernkachel { Fernzahl(schild: "Serie", zahl: String(s), einheit: s == 1 ? "Woche" : "Wochen", unter: "ab zwei Fahrten", farbe: s > 1 ? Ton.gut : Ton.fg, pt: 72) }
    }
  }
}

private struct Fernleistung: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = heuteTag(), alle = leistungskurve(m.alle), neu = leistungskurve(m.alle, ab: heute - 90), typ = fahrertyp(neu, ftp: m.werte.ftp), verlauf = ftpVerlauf(m.fahrten, ftpJetzt: m.werte.ftp), vor = verlauf.first.map { m.werte.ftp - $0.ftp } ?? 0
    Fernseite(saat: 37, stimmung: .glut) {
      Fernheldkopf(name: "FTP", zahl: fmt(m.werte.ftp), einheit: "W", um: abs(vor) >= 1 ? Um(text: fmt(abs(vor)) + " W", hoch: vor > 0, gut: vor > 0 ? true : nil) : nil, unter: abs(vor) >= 1 ? "seit " + (datum(verlauf[0].start).map { Fern.text($0, "MMMM yyyy") } ?? "") : "")
      if alle.contains(where: { $0 != nil }) {
        HStack(spacing: 28) {
          Text("Beste Leistung").font(.s(28, .semibold))
          ForEach([("90 Tage", Auf.fg), ("Allzeit", Auf.fg.opacity(0.3))], id: \.0) { x in HStack(spacing: 10) { Circle().fill(x.1).frame(width: 14, height: 14); Text(x.0).font(.s(25)).foregroundStyle(Auf.fg2) } }
        }.padding(.top, 30)
        Fernsaeulen(saeulen: DAUERN.indices.compactMap { i in alle.indices.contains(i) ? alle[i].map { a in let n = neu.indices.contains(i) ? neu[i] : nil; return .init(name: dauerText(DAUERN[i]), wert: n ?? 0, zahl: fmt(n ?? a), hell: n != nil, dahinter: a) } : nil }, breite: 40, held: true).padding(.top, 14)
      }
    } kacheln: {
      Fernkachel { Fernzahl(schild: "Je Kilo", zahl: fmt(m.werte.ftp / max(m.werte.weight, 1), 2), einheit: "W/kg", pt: 72) }
      if let t = typ { Fernkachel { Fernzahl(schild: "Fahrertyp", zahl: t.name, unter: t.luecke.map { "Lücke: " + $0.name }, pt: 50) } }
      if let i = DAUERN.firstIndex(of: 1200), neu.indices.contains(i), let w = neu[i] { Fernkachel { Fernzahl(schild: "Beste 20 min", zahl: fmt(w), einheit: "W", unter: "90 Tage", pt: 72) } }
    }
  }
}

private struct Fernbeste: View {
  @Environment(Modell.self) private var m
  private func wert(_ x: Bestwert) -> (String, String) { switch x.art { case .km: (fmt(x.wert, 1), "km"); case .kmh: (fmt(x.wert, 1), "km/h"); case .watt: (fmt(x.wert), "W"); case .hm: (fmt(x.wert), "Hm"); case .zeit: (zeit(x.wert), "") } }
  var body: some View {
    let b = Array(bestwerte(m.alle).prefix(9))
    if let erster = b.first {
      let rest = Array(b.dropFirst()), w = wert(erster)
      HStack(spacing: Fern.spalt) {
        Fernheld(saat: 53) { Fernheldkopf(name: erster.name, zahl: w.0, einheit: w.1, unter: wann(erster.start)) }.environment(\.stimmung, .ocker).frame(width: 640)
        VStack(spacing: Fern.spalt) {
          ForEach(Array(stride(from: 0, to: rest.count, by: 2)), id: \.self) { i in
            HStack(spacing: Fern.spalt) {
              ForEach(rest[i..<min(i + 2, rest.count)], id: \.name) { x in let v = wert(x); Fernkachel { Fernzahl(schild: x.name, zahl: v.0, einheit: v.1, unter: wann(x.start), pt: rest.count > 4 ? 52 : 84) } }
            }
          }
        }
      }
    } else { Leer(text: "Noch keine Fahrt") }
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
      VStack(spacing: 30) { Text("Keine Saison").font(.breit(54, .bold)).foregroundStyle(Ton.fg2); Button("Ziel setzen") { aendern = true }.buttonStyle(Fernknopf(haupt: true, pt: 33)).focused($knopf) }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
  private func weg(_ s: Saison, _ p: Tagesplan) -> some View {
    let heute = heuteTag(), f = fortschritt(s, m.fahrten, ftp: m.werte.ftp), e = s.art == .ftp ? "W" : "km", alle = wochen(s)
    let woche = planTage(s, m.fahrten, heute: heute, ftp: m.werte.ftp, von: montag(heute), bis: montag(heute) + 6, mitTest: true)
    return Fernseite(saat: 71, stimmung: .tanne) {
      HStack(alignment: .top) {
        Fernheldkopf(name: "Ziel bis " + tagText(tagAus(s.bis)), zahl: fmt(s.ziel), einheit: e, unter: "Jetzt \(fmt(f.jetzt)) \(e)")
        Spacer(minLength: 20)
        Button("Ziel ändern") { aendern = true }.buttonStyle(Fernknopf(held: true)).focused($knopf)
      }
      GeometryReader { g in Capsule().fill(Auf.chip).overlay(alignment: .leading) { Capsule().fill(Auf.fg).frame(width: max(14, g.size.width * CGFloat(min(1, max(0, f.anteil))))) } }.frame(height: 14).padding(.top, 26)
      Fernstriche(s: alle.map { Strich($0.soll, Auf.fg.opacity(0.62)) }, an: alle.firstIndex { $0.nr == p.woche.nr }, breit: 34).padding(.top, 34)
      Fernfuss(links: "Woche 1", rechts: "Woche \(alle.count)")
    } kacheln: {
      Fernkachel { Fernzahl(schild: "Heute", zahl: p.erledigt ? "Gefahren" : p.art.name, unter: p.erledigt || p.art == .frei ? " " : "\(fmt(p.minuten)) min, \(fmt(p.watt)) W", farbe: p.erledigt ? Ton.gut : Ton.fg, pt: 54) }.frame(height: 210)
      Fernkachel {
        VStack(alignment: .leading, spacing: 20) {
          Fernzahl(schild: "Woche \(p.woche.nr) von \(p.wochen)", zahl: "\(p.fahrtenIst) von \(p.fahrtenSoll)", unter: "\(fmt(p.ist)) von \(fmt(p.soll)) Punkten", farbe: p.fahrtenIst >= p.fahrtenSoll ? Ton.gut : Ton.fg, pt: 54)
          Fernsaeulen(saeulen: woche.map { t in .init(name: String(tagText(t.tag, "EEEEEE").prefix(2)), wert: t.art == .frei && !t.gefahren ? 0 : t.minuten, zahl: t.minuten > 0 && (t.gefahren || t.art != .frei) ? "\(fmt(t.minuten)) min" : " ", hell: t.heute, farbe: t.gefahren ? Ton.gut : nil) }, breite: 34)
        }
      }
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
    let heute = heuteTag(), fit = form(m.fahrten, heute: heute).fitness, reicht = schaetzeFtp(m.werte.ftp, fitness: fit, tage: tage, minuten: minuten, wochenBis: max(0, Double(bis - heute) / 7))
    HStack(alignment: .top, spacing: Fern.spalt) {
      Fernkachel {
        VStack(spacing: 0) {
          Fernzeile(name: "Ziel") { Fernwahl(namen: ["FTP", "Lange Tour"], wahl: art) { if $0 != art { art = $0; ziel = $0 == 0 ? runde(m.werte.ftp * 1.05) : 100 } } }
          Fernzeile(name: art == 0 ? "Ziel-FTP" : "Länge") { Fernstufen(zahl: fmt(ziel), einheit: art == 0 ? "W" : "km") { ziel = art == 0 ? min(500, max(80, ziel + $0)) : min(400, max(30, ziel + $0 * 5)) } }
          Fernzeile(name: "Bis", unter: tagText(bis, "d. MMMM yyyy")) { Fernstufen(zahl: fmt(Double(bis - heute) / 7), einheit: "Wo.") { bis = min(heute + 364, max(heute + 7, bis + Int($0) * 7)) } }
          Fernzeile(name: "Fahrten je Woche") { Fernstufen(zahl: fmt(tage), einheit: "") { tage = min(7, max(1, tage + $0)) } }
          Fernzeile(name: "Minuten je Fahrt", letzte: true) { Fernstufen(zahl: fmt(minuten), einheit: "") { minuten = min(180, max(20, minuten + $0 * 5)) } }
        }
      }
      Fernheld(saat: 71) {
        if art == 0 { Fernheldkopf(name: "Reicht etwa für", zahl: fmt(reicht), einheit: "W", um: Um(text: fmt(abs(reicht - m.werte.ftp)) + " W", hoch: reicht >= m.werte.ftp, gut: reicht >= ziel ? true : nil), unter: "\(fmt(tage * minuten / 60, 1)) h je Woche") }
        else { Fernheldkopf(name: "Je Woche", zahl: fmt(tage * minuten / 60, 1), einheit: "h") }
        Spacer(minLength: 20)
        VStack(alignment: .leading, spacing: 18) {
          Button(m.saison == nil ? "Saison starten" : "Übernehmen") { speichern(heute); zu() }.buttonStyle(Fernknopf(haupt: true, held: true, pt: 33))
          if m.saison != nil { Button(sicher ? "Wirklich beenden" : "Saison beenden") { if sicher { m.setze(saison: nil); m.waehleNeu(); zu() } else { sicher = true } }.buttonStyle(Fernknopf(rot: sicher, held: true)).focused($ende) }
        }
      }.environment(\.stimmung, .tanne).frame(width: 640).focusSection()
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
