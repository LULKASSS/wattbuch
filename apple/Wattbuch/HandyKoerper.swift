/* Körper: was die Uhr über Nacht und Tag misst (Garmin, dazu Apple Health). Der Held ist die letzte Nacht, dahinter die zwei
   Wochen davor. Darunter hat jeder Wert seine eigene Kachel: die Zahl, ob das üblich ist, die letzten vierzehn Tage vor dem
   eigenen Bereich. Jeder führt hinein. Ohne Verbindung steht hier nur der Weg dorthin. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct Messkachel: View {
  let s: Messstand
  var body: some View {
    let d = s.damals.map { s.wert - $0 } ?? 0, aus = s.e.map { abs($0.lage) > 1 } ?? false, gut = s.e.flatMap { e in s.a.gutHoch.map { (e.lage > 0) == $0 } }
    let farbe = aus ? (gut == true ? Ton.gut : gut == false ? Ton.achtung : Ton.fg) : Ton.fg
    Wertkachel(name: s.a.name, bild: s.a.bild, zahl: s.a.text(s.wert), einheit: s.a.einheit, wohin: .mess(s.a)) {
      if let e = s.e { Text(aus ? e.wort : "wie sonst").font(.s(13.5, aus ? .medium : .regular)).foregroundStyle(aus && gut != nil ? farbe : Ton.fg2).lineLimit(1).minimumScaleFactor(0.8) }
      else if s.damals != nil, abs(d) >= s.a.spiel * 0.4 { Pfeil(um: Um(text: s.a == .schlaf ? stunden(abs(d)) : fmt(abs(d), s.a.stellen), hoch: d > 0, gut: s.a.gutHoch.flatMap { $0 == (d > 0) ? true : nil }), nach: "in 3 Monaten") }
      else { Text(s.damals == nil ? "zuletzt" : "wie vor 3 Monaten").font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1).minimumScaleFactor(0.8) }
      Bandlinie(werte: s.spur, band: s.e.map { ($0.tief, $0.hoch) }, farbe: farbe).padding(.top, 12)
    }.environment(\.stimmung, .nacht)
  }
}
struct KoerperSeite: View {
  @Environment(Modell.self) private var m
  @State private var blatt = false
  @State private var wahl: Int?
  private static let naechte = 14
  var body: some View {
    let heute = heuteTag(), b = m.koerper
    Blatt {
      HStack(spacing: 12) {
        Titel(klein: m.bereit == nil ? "" : "Bereitschaft", text: m.bereit?.wort ?? "Körper")
        if let r = m.bereit { NavigationLink(value: Wohin.bereit) { Bereitring(r: r, wort: false).contentShape(Rectangle()) }.buttonStyle(Griff()) }
      }
    } inhalt: {
      if b.tage.isEmpty { leer } else {
        nacht(b, heute)
        if m.garmin.stand == .schluessel { Button { blatt = true } label: { Kachel { Zeile(bild: "key", text: "Garmin-Schlüssel erneuern", unter: "Der alte ist abgelaufen", farbe: Ton.achtung) } }.buttonStyle(Griff()) }
        Raster(daten: [Messart.hrv, .puls, .bb, .stress, .vo2, .gewicht, .atem, .schritte].compactMap { b.stand($0, heute: heute) }) { Messkachel(s: $0) }
        if m.garmin.stand == .laedt { HStack(spacing: 10) { ProgressView(); Text("Garmin wird geholt").font(.s(14)).foregroundStyle(Ton.fg2) }.padding(.top, 8) }
        if m.health.anzubieten || !m.garmin.verbunden && !m.sim { Verbinden(garmin: $blatt) }
      }
    }
    .sheet(isPresented: $blatt) { GarminBlatt() }
  }
  @ViewBuilder private func nacht(_ b: GarminBuch, _ heute: Int) -> some View {
    let von = heute - Self.naechte + 1, da = (0..<Self.naechte).filter { b.tage[von + $0]?.schlaf != nil }
    if let letzte = da.last {
      let i = wahl.flatMap { da.contains($0) ? $0 : nil } ?? letzte, t = von + i, g = b.tage[t], e = einordnung(b.werte(.schlaf, von: t - 60, bis: t), mindestens: Messart.schlaf.spiel), p = schlafphasen(g)
      Held(name: t == heute ? "Letzte Nacht" : "Nacht auf \(tagText(t, "EEEE"))", zahl: stunden(g?.schlaf ?? 0), einheit: "h", unter: e.map { $0.lage > 1 ? "mehr als sonst" : $0.lage < -1 ? "weniger als sonst" : "wie sonst" } ?? "", wohin: .mess(.schlaf)) { EmptyView() } bild: {
        VStack(spacing: 16) {
          if da.count > 2 {
            Striche(s: (0..<Self.naechte).map { nachtStrich(b.tage[von + $0]) }, wahl: $wahl, ruhe: letzte, breit: 14, stellen: da) { k in
              guard let n = b.tage[von + k] else { return nil }; let zeiten = n.schlafVon.flatMap { v in n.schlafBis.map { "\(uhrzeit(v)) bis \(uhrzeit($0))" } }
              return n.schlafNote.map { Blase(zahl: fmt($0), einheit: "von 100", unter: zeiten ?? "") } ?? zeiten.map { Blase(zahl: $0) }
            }.frame(height: 178)
          }
          if let p { Heldreihe(teile: (0..<4).map { (SCHLAF[$0].name, stunden(p[$0]), SCHLAF[$0].auf) }) }
        }.padding(.top, da.count > 2 ? 0 : 18)
      }
    }
  }
  private static let bringt = [("moon", "Schlaf"), ("waveform.path.ecg", "HRV"), ("heart", "Ruhepuls"), ("scalemass", "Gewicht"), ("lungs", "VO2max"), ("applewatch", "Puls je Fahrt")]
  @ViewBuilder private var leer: some View {
    Kachel {
      VStack(alignment: .leading, spacing: 14) {
        ForEach(0..<3, id: \.self) { z in HStack { ForEach(0..<2, id: \.self) { s in let x = Self.bringt[z * 2 + s]; HStack(spacing: 10) { Marke(bild: x.0); Text(x.1).font(.s(15.5, .medium)).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading) } } }
        if m.garmin.verbunden || m.health.verbunden { Trenner(); VStack(alignment: .leading, spacing: 4) { if m.garmin.verbunden { Text("Garmin: \(garminText(m.garmin))") }; if m.health.verbunden { Text("Health: \(healthText(m.health))") } }.font(.s(14)).foregroundStyle(Ton.fg2) }
      }
    }
    Verbinden(garmin: $blatt, immer: true)
  }
}
/* Was noch nicht verbunden ist, je eine Zeile zum Antippen */
struct Verbinden: View {
  @Environment(Modell.self) private var m
  @Binding var garmin: Bool; var immer = false
  var body: some View {
    if m.health.anzubieten || (immer && m.sim && !m.health.verbunden) { Button { Task { await m.health.verbinde() } } label: { Kachel { Zeile(bild: "heart", text: "Apple Health verbinden") } }.buttonStyle(Griff()) }
    if !m.garmin.verbunden && (immer || !m.sim) { Button { garmin = true } label: { Kachel { Zeile(bild: "applewatch", text: "Garmin verbinden") } }.buttonStyle(Griff()) }
  }
}
@MainActor func garminText(_ g: Garmin) -> String { switch g.stand { case .aus: "Nicht verbunden"; case .laedt: "Wird geholt"; case .schluessel: "Schlüssel abgelaufen"; case .warten: "Garmin bremst, später weiter"; case .fehler: "Gerade nicht erreichbar"; case .da: g.am.map { "Geholt " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Verbunden" } }
@MainActor func healthText(_ h: Health) -> String { switch h.stand { case .aus: h.verbunden ? "Verbunden" : "Nicht verbunden"; case .laedt: "Wird gelesen"; case .leer: "Keine Werte freigegeben"; case .da: "Verbunden" } }

/* ---------- Ein Wert über die Zeit ---------- */
struct MesswertSeite: View {
  let a: Messart
  @Environment(Modell.self) private var m
  @State private var spanne = 1
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), b = m.koerper, tage = [28, 91, 365][spanne], von = heute - tage + 1
    let w = b.werte(a, von: von, bis: heute), vor = b.werte(a, von: von - tage, bis: von - 1), Ø = mittelwert(w), ØVor = vor.count >= 5 ? mittelwert(vor) : nil
    let stelle = wahl.map { von + $0 }, tag = stelle ?? w.last?.tag, jetzt = tag.flatMap { b.tage[$0].flatMap(a.wert) }, d = Ø.flatMap { x in ØVor.map { x - $0 } }, viel = d.map { abs($0) >= a.spiel * 0.4 } ?? false
    Unterseite(titel: a.name) {
      Wahlreihe(namen: ["4 Wochen", "3 Monate", "1 Jahr"], wahl: Binding(get: { spanne }, set: { spanne = $0; wahl = nil }))
      Held(name: tag.map { $0 == heute ? "Heute" : tagText($0, "EEEE, d. MMMM") } ?? "", zahl: jetzt.map(a.text) ?? "–", einheit: a.einheit) { EmptyView() } bild: {
        VStack(spacing: 8) {
          if a == .schlaf && spanne < 2 { Striche(s: (von...heute).map { nachtStrich(b.tage[$0]) }, wahl: $wahl, breit: 10, marken: Ø.map { [$0] } ?? []).frame(height: 190).padding(.top, 10); AchseText(texte: tagAchse(von, heute), held: true) }
          else { kurve(b, w, von, heute).frame(height: 210).padding(.top, 14) }
        }
      }.id(spanne)
      Kachel {
        HStack(alignment: .top) {
          Kennwert(zahl: Ø.map(a.text) ?? "–", einheit: a.einheit, schild: "Schnitt")
          if let y = ØVor { Kennwert(zahl: a.text(y), einheit: a.einheit, schild: ["4 Wochen davor", "3 Monate davor", "Jahr davor"][spanne], farbe: Ton.fg2) }
          if let d { Kennwert(zahl: viel ? a.delta(d) : "gleich", einheit: "", schild: "Wandel", farbe: a.farbe(d, ab: a.spiel * 0.4) == Ton.fg2 ? Ton.fg : a.farbe(d, ab: 0)) }
        }
      }
      if a == .schlaf, let t = tag, let p = schlafphasen(b.tage[t]) {
        Kachel {
          VStack(alignment: .leading, spacing: 14) {
            Kopf(text: t == heute ? "Letzte Nacht" : tagText(t, "EEEE, d. MMM"), rechts: b.tage[t].flatMap { g in g.schlafVon.flatMap { v in g.schlafBis.map { "\(uhrzeit(v)) bis \(uhrzeit($0))" } } })
            Teilbalken(werte: p, farben: SCHLAF.map(\.farbe))
            HStack { ForEach(0..<4, id: \.self) { i in VStack(alignment: .leading, spacing: 2) { Text(stunden(p[i])).font(.s(17, .medium)); HStack(spacing: 5) { RoundedRectangle(cornerRadius: 2).fill(SCHLAF[i].farbe).frame(width: 4, height: 11); Text(SCHLAF[i].name).font(.s(13)).foregroundStyle(Ton.fg2) } }.frame(maxWidth: .infinity, alignment: .leading) } }
          }
        }
      }
      if a == .schlaf, w.count >= 20 { wochentage(w) }
      if a != .vo2, a != .gewicht, let n = nachFahrten(b.werte(a, von: heute - 180, bis: heute), m.alle) {
        let d = n.gefahren - n.frei
        Kachel {
          VStack(alignment: .leading, spacing: 12) {
            Kopf(text: a == .schlaf ? "Nacht nach einer Fahrt" : a == .stress || a == .schritte ? "Tag nach einer Fahrt" : "Morgen nach einer Fahrt")
            HStack(alignment: .top) { Kennwert(zahl: a.text(n.gefahren), einheit: a.einheit, schild: "nach Fahrt"); Kennwert(zahl: a.text(n.frei), einheit: a.einheit, schild: "sonst", farbe: Ton.fg2); Kennwert(zahl: a.delta(d), einheit: "", schild: "Wandel", farbe: a.farbe(d, ab: a.spiel * 0.3) == Ton.fg2 ? Ton.fg : a.farbe(d, ab: 0)) }
          }
        }
      }
    }
  }
  /* Punkte je Tag vor dem eigenen Bereich, darüber der geglättete Verlauf. Was herausfällt, ist grün auf der guten Seite,
     bernstein auf der anderen. */
  private func kurve(_ b: GarminBuch, _ w: [Tageswert], _ von: Int, _ heute: Int) -> some View {
    let selten = a == .vo2 || a == .gewicht, glatt = Dictionary(uniqueKeysWithValues: geglaettet(w, tage: selten ? 21 : spanne == 2 ? 14 : 7).map { ($0.tag, $0.wert) })
    let normal = Self.normal(a, b, von, heute), tag = b.reihe(a, von: von, bis: heute), r: CGFloat = selten || spanne < 2 ? 1.8 : 1.3
    let lage = { (gut: Bool) -> [Double?] in tag.indices.map { i in guard normal.indices.contains(i), let n = normal[i], let v = tag[i], let g = a.gutHoch, v > n.hoch || v < n.tief else { return nil }; return ((v > n.hoch) == g) == gut ? v : nil } }
    return Diagramm(reihen: [Reihe(werte: tag, farbe: Auf.fg.opacity(0.4), breite: r, punkte: true), Reihe(werte: lage(true), farbe: Auf.gut, breite: r * 1.8, punkte: true), Reihe(werte: lage(false), farbe: Auf.achtung, breite: r * 1.8, punkte: true),
                             Reihe(werte: (von...heute).map { glatt[$0] }, farbe: Auf.fg, breite: 2.2, bruecke: true)],
                    band: normal, unten: tagAchse(von, heute), stellen: a.stellen, zahl: a == .schlaf ? { stunden($0) } : nil, held: true, wahl: $wahl)
  }
  /* Das Übliche je Tag: bei der HRV der Bereich von Garmin, sonst Schnitt ± Streuung der 60 Tage davor. Ohne Messung gilt der
     letzte weiter. */
  private static func normal(_ a: Messart, _ b: GarminBuch, _ von: Int, _ bis: Int) -> [(tief: Double, hoch: Double)?] {
    guard a != .vo2, a != .gewicht, a != .schlaf else { return [] }
    let w = b.werte(a, von: von - 61, bis: bis); var da: (tief: Double, hoch: Double)?, k = 0
    let alle = (von...bis).map { t -> (tief: Double, hoch: Double)? in
      while k < w.count && w[k].tag < t { k += 1 }
      if k < w.count, w[k].tag == t, (t - von) % 3 == 0 || da == nil {   // jeden dritten Tag reicht, das Übliche ändert sich langsam
        if a == .hrv { da = hrvBereich(b.tage, am: t) ?? da } else if let e = einordnung(Array(w[max(0, k - 60)...k]), mindestens: a.spiel) { da = (e.tief, e.hoch) }
      }
      return da
    }
    return alle.contains { $0 != nil } ? alle : []
  }
  private func wochentage(_ w: [Tageswert]) -> some View {
    let je = (0..<7).map { d in mittelwert(w.filter { wochentag($0.tag) == d }) }, da = je.compactMap { $0 }, lo = da.min() ?? 0, hi = da.max() ?? 1
    return Kachel {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "\(["Montags", "Dienstags", "Mittwochs", "Donnerstags", "Freitags", "Samstags", "Sonntags"][je.firstIndex { $0 == hi } ?? 6]) am längsten")
        HStack(alignment: .bottom, spacing: 6) {
          ForEach(0..<7, id: \.self) { d in
            VStack(spacing: 6) {
              Text(je[d].map(a.text) ?? "–").font(.s(13, je[d] == hi ? .semibold : .regular)).foregroundStyle(je[d] == hi ? Ton.fg : Ton.fg2).lineLimit(1).minimumScaleFactor(0.6)
              RoundedRectangle(cornerRadius: 8, style: .continuous).fill(je[d] == hi ? Ton.fg : Ton.mulde).frame(height: je[d].map { 18 + 46 * CGFloat(($0 - lo) / max(hi - lo, 0.001)) } ?? 3)
              Text(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"][d]).font(.s(13)).foregroundStyle(Ton.fg2)
            }.frame(maxWidth: .infinity)
          }
        }
      }
    }
  }
}

/* ---------- Bereitschaft im Einzelnen ---------- */
struct BereitSeite: View {
  @Environment(Modell.self) private var m
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), b = m.koerper, v = formVerlauf(m.alle, heute: heute, tage: 42), form = Dictionary(uniqueKeysWithValues: v.map { ($0.tag, $0.form) }), von = heute - 27
    let reihe = (von...heute).map { bereitschaft(b.tage, heute: $0, form: form[$0]) }, i = wahl ?? reihe.lastIndex { $0 != nil } ?? 27, t = von + i, r = reihe[i], g = b.tage[t]
    Unterseite(titel: "Bereitschaft") {
      Held(name: t == heute ? "Heute" : tagText(t, "EEEE, d. MMMM"), zahl: r.map { fmt($0.wert) } ?? "–", einheit: r == nil ? "" : "von 100", unter: r?.wort ?? "") { EmptyView() } bild: {
        VStack(spacing: 8) {
          Striche(s: reihe.map { Strich($0?.wert ?? 0, Auf.fg.opacity(($0?.wert ?? 0) >= 75 ? 0.95 : 0.5)) }, wahl: $wahl, ruhe: i, hoch: 100, breit: 8).frame(height: 160).padding(.top, 18)
          AchseText(texte: tagAchse(von, heute), held: true)
        }
      }
      Kachel {
        VStack(alignment: .leading, spacing: 16) {
          Kopf(text: "Woraus", rechts: r.flatMap(bremse))
          ForEach(Bereitschaft.Teil.allCases, id: \.self) { t in
            if let x = r?.teile[t] {
              NavigationLink(value: t == .hrv ? Wohin.mess(.hrv) : t == .schlaf ? .mess(.schlaf) : t == .puls ? .mess(.puls) : .belastung) {
                VStack(spacing: 8) {
                  HStack { Text(t.name).font(.s(15.5, .medium)); Spacer(); Text(roh(t, g, form[von + i])).font(.s(15.5)); Image(systemName: "chevron.right").font(.s(12, .semibold)).foregroundStyle(Ton.fg3) }
                  Bahnbalken(anteil: x / 100, farbe: bereitFarbe(x))
                }.contentShape(Rectangle())
              }.buttonStyle(Griff())
            }
          }
        }
      }
    }
  }
  /* was am meisten drückt */
  private func bremse(_ r: Bereitschaft) -> String? { r.teile.min { $0.value < $1.value }.flatMap { $0.value < 70 ? "\($0.key.name) bremst" : nil } }
  private func roh(_ t: Bereitschaft.Teil, _ g: GarminTag?, _ f: Double?) -> String {
    switch t { case .hrv: g?.hrv.map { "\(fmt($0)) ms" } ?? ""; case .schlaf: g?.schlaf.map { "\(stunden($0)) h" } ?? ""; case .puls: g?.ruhepuls.map { "\(fmt($0)) /min" } ?? ""; case .form: f.map { wandel(runde($0)) } ?? "" }
  }
}

/* ---------- Garmin verbinden ---------- */
/* Der Schlüssel entsteht bei Garmin (dort anmelden, nie hier), wird kopiert und hier eingefügt. */
struct GarminBlatt: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zu
  @Environment(\.openURL) private var oeffne
  @State private var prueft = false
  @State private var fehler: String?
  var body: some View {
    VStack(alignment: .leading, spacing: SPALT) {
      HStack { Text("Garmin verbinden").font(.s(26, .semibold)).tracking(-0.7); Spacer(); Button { zu() } label: { Image(systemName: "xmark").font(.s(14, .semibold)).frame(width: 44, height: 44).background(Ton.karte, in: Circle()) }.buttonStyle(Griff()).accessibilityLabel("Schließen") }.padding(.horizontal, 6).padding(.bottom, 6)
      schritt("Schlüssel anlegen", "Bei Garmin anmelden, ein Jahr Laufzeit wählen") { Nebenknopf(text: "Garmin öffnen") { oeffne(GarminAbruf.schluesselSeite) } }
      schritt("Kopieren und hier einfügen", "Er bleibt auf diesem iPhone") {
        if prueft { HStack(spacing: 10) { ProgressView(); Text("Wird geprüft").font(.s(15)) }.frame(height: 40) }
        else { PasteButton(payloadType: String.self) { t in Task { @MainActor in await nimm(t.first ?? "") } }.buttonBorderShape(.capsule).tint(Stimmung.tanne.mitte).frame(height: 40) }
      }
      if let f = fehler { Text(f).font(.s(14.5, .medium)).foregroundStyle(Ton.rot).padding(.horizontal, 6).padding(.top, 6) }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, RAND).padding(.top, 24).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Ton.fg).background(Ton.grund.ignoresSafeArea())
    .presentationDetents([.medium]).presentationDragIndicator(.visible)
  }
  private func schritt<V: View>(_ titel: String, _ unter: String, @ViewBuilder _ knopf: () -> V) -> some View {
    let k = knopf()
    return Kachel { VStack(alignment: .leading, spacing: 12) { VStack(alignment: .leading, spacing: 2) { Text(titel).font(.s(16.5, .semibold)); Text(unter).font(.s(14)).foregroundStyle(Ton.fg2) }; k } }.fixedSize(horizontal: false, vertical: true)
  }
  private func nimm(_ t: String) async {
    prueft = true; fehler = nil
    let ok = await m.garmin.verbinde(t); prueft = false
    if ok == true { zu() } else { fehler = ok == false ? "Garmin nimmt diesen Schlüssel nicht an" : "Garmin ist gerade nicht erreichbar" }
  }
}
#endif
