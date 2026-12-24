/* Analyse: werde ich besser, wo stehe ich, reicht mein Training, wie hart fahre ich. Der Held zeigt das eigene Beste je Dauer:
   weiß, was man damals schon konnte, grün, was seitdem dazukam. Jede Kachel darunter hat ein Thema und führt zu ihrer Seite.
   Dahinter: Belastung (Fitness, Frische, jeder Tag) und Leistung (Watt je Dauer, Fahrertyp, Bestwerte). */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Spanne: Int, CaseIterable {
  case wochen6, monate3, jahr, alles
  var name: String { switch self { case .wochen6: "6 Wochen"; case .monate3: "3 Monate"; case .jahr: "1 Jahr"; case .alles: "Alles" } }
  func tage(_ fahrten: [FahrtKurz], heute: Int) -> Int { switch self { case .wochen6: 42; case .monate3: 91; case .jahr: 365; case .alles: max(42, heute - (fahrten.map { tagVon($0) }.min() ?? heute) + 1) } }
}
struct SpannenWahl: View { @Binding var s: Spanne; var body: some View { Wahlreihe(namen: Spanne.allCases.map(\.name), wahl: Binding(get: { s.rawValue }, set: { s = Spanne(rawValue: $0) ?? .monate3 })) } }

struct AnalyseSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  var body: some View {
    let heute = heuteTag(), f = m.fortschritt(s, heute)
    Blatt { Titel(text: "Analyse") } inhalt: {
      SpannenWahl(s: $s)
      KraftHeld(f: f, s: s, heute: heute).id(s)
      if !m.alle.isEmpty { UmfangKarte(s: s, heute: heute) }
      Paar { StufeKarte(); TrainingKarte(heute: heute) }
      if !m.alle.isEmpty { IntensitaetKarte(tage: s.tage(m.alle, heute: heute)) }
      motor(f)
      if !m.alle.isEmpty { Rekorde() }
    }
  }
  /* Was sich langsam ändert: Fitness, Ruhepuls, VO2max gegen damals */
  @ViewBuilder private func motor(_ f: Fortschritt) -> some View {
    let da = f.schritte.filter { [.fitness, .puls, .vo2].contains($0.art) }
    if !da.isEmpty {
      HStack(alignment: .top, spacing: SPALT) {
        ForEach(da) { x in
          let d = x.jetzt - x.damals, st = x.art == .vo2 ? 1 : 0
          Kachel(wohin: x.art == .fitness ? .belastung : .mess(x.art == .puls ? .puls : .vo2)) {
            Kennwert(zahl: fmt(x.jetzt, st), einheit: "", schild: x.art == .fitness ? "Fitness" : x.art == .puls ? "Ruhepuls" : "VO2max", pt: 28, um: abs(d) < (st == 1 ? 0.1 : 0.5) ? nil : Um(text: fmt(abs(d), st), hoch: d > 0, gut: x.besser > 0 ? true : nil))
          }
        }
      }.fixedSize(horizontal: false, vertical: true)
    }
  }
}
/* Der Held: um wie viel stärker, und an welchen Dauern */
struct KraftHeld: View {
  @Environment(Modell.self) private var m
  let f: Fortschritt, s: Spanne, heute: Int
  @State private var stelle: Int?
  var body: some View {
    let neu = kurveUm(m.alle, heute), alt = f.urteil == .frueh ? [Double?](repeating: nil, count: DAUERN.count) : kurveUm(m.alle, f.tag), k = runde(f.kraft * 100), frueh = f.urteil == .frueh || !neu.contains { $0 != nil }
    let gewinn = { (i: Int) -> Double in neu[i].flatMap { n in alt[i].map { n / max($0, 1) - 1 } } ?? -1 }
    Held(name: frueh ? "Dein Bestes" : k > 0 ? "Stärker als \(womit(s, f.tag, heute))" : k == 0 ? "Gleichauf mit \(womit(s, f.tag, heute))" : f.mehrTraining == false ? "Schwächer als \(womit(s, f.tag, heute))" : "In der Spitze gegen \(womit(s, f.tag, heute))",
         zahl: frueh ? "Zeigt sich bald" : wandel(k), einheit: frueh ? "" : "%", wort: frueh, wohin: neu.contains { $0 != nil } ? .kurve : nil) { EmptyView() } bild: {
      if neu.contains(where: { $0 != nil }) { Dauerbild(neu: neu, alt: alt, wahl: $stelle, ruhe: neu.indices.max { gewinn($0) < gewinn($1) } ?? 4) }
    }
  }
}
/* Watt je Dauer als Säulen, heute auf damals */
struct Dauerbild: View {
  let neu: [Double?], alt: [Double?]; @Binding var wahl: Int?; var ruhe: Int?; var hoehe: CGFloat = 200; var sagt = true
  var body: some View {
    VStack(spacing: 8) {
      Striche(s: DAUERN.indices.map { Strich(neu: neu[$0], alt: alt[$0]) }, wahl: $wahl, ruhe: ruhe, breit: 30, blase: sagt ? { i in
        guard let n = neu[i] else { return nil }; let d = alt[i].map { runde(n) - runde($0) }
        return Blase(zahl: fmt(n), einheit: "W", unter: dauerText(DAUERN[i]), um: d.flatMap { $0 == 0 ? nil : Um(text: wandel($0), hoch: $0 > 0, gut: $0 > 0 ? true : nil) })
      } : nil).frame(height: hoehe)
      HStack(spacing: 0) { ForEach(DAUERN.indices, id: \.self) { i in Text((3...6).contains(i) && i != (wahl ?? ruhe) ? fmt(Double(DAUERN[i] / 60)) : dauerText(DAUERN[i])).font(.s(12, i == (wahl ?? ruhe) ? .semibold : .regular)).foregroundStyle(i == (wahl ?? ruhe) ? Auf.fg : Auf.fg2).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity) } }
    }
  }
}
/* Wo man steht: FTP als Zahl, die Stufe nach Watt je Kilo, wie viel zur nächsten fehlt */
struct StufeKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let st = stand(ftp: m.werte.ftp, gewicht: m.werte.weight)
    Kachel {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: "FTP", rechts: "\(fmt(m.werte.ftp / max(m.werte.weight, 1), 2)) W/kg")
        Ziffer(zahl: fmt(m.werte.ftp), einheit: "W", pt: 32).padding(.top, 8).padding(.bottom, 3)
        Text(st.naechste.map { "noch \(fmt(st.fehlt)) W bis \($0)" } ?? st.name).font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1).minimumScaleFactor(0.75)
        Spacer(minLength: 12); Leiste(stufen: STUFEN.count, stelle: st.anteil)
      }
    }
  }
}
/* Reicht das Training: die letzten sieben Tage gegen das Gewohnte, als kleine Kachel */
struct TrainingKarte: View {
  @Environment(Modell.self) private var m
  let heute: Int
  var body: some View {
    let l = wochenlast(m.alle, heute: heute)
    Kachel(wohin: .belastung) {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: "Training", rechts: "7 Tage")
        Text(l.lage.name).font(.s(27, .medium)).tracking(-0.8).foregroundStyle(l.lage.farbe).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 12).padding(.bottom, 4)
        Text(l.kurz).font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1)
        Spacer(minLength: 12); Leiste(stufen: 4, stelle: l.stelle, farbe: l.lage.farbe)
      }
    }
  }
}

/* ---------- Belastung ---------- */
/* Wo man zwischen müde und frisch steht; Form = Fitness − Ermüdung */
struct FormKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let form = formVerlauf(m.alle, heute: heuteTag(), tage: 1).last?.form ?? 0, g: [Double] = [-40, -25, -10, 5, 20], i = form < g[1] ? 0 : form < g[2] ? 1 : form <= g[3] ? 2 : 3
    let farbe = i == 0 ? Ton.rot : i == 3 ? Ton.gut : Ton.fg
    Kachel {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: "Frische", rechts: "Form \(wandel(runde(form)))")
        Text(["Müde", "Im Aufbau", "Ausgeglichen", "Frisch"][i]).font(.s(28, .medium)).tracking(-0.8).foregroundStyle(farbe).padding(.top, 10).padding(.bottom, 12)
        Leiste(stufen: 4, stelle: (Double(i) + min(1, max(0, (form - g[i]) / (g[i + 1] - g[i])))) / 4, farbe: farbe, namen: ["Müde", "Aufbau", "Ausgeglichen", "Frisch"])
      }
    }
  }
}
struct BelastungSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var tag: Int?
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), tage = max(28, min(s.tage(m.alle, heute: heute) + 1, heute - (m.alle.map { tagVon($0) }.min() ?? heute) + 1)), v = formVerlauf(m.alle, heute: heute, tage: tage)
    let n = min(v.count, 84), w = (0..<n).map { v[Int((Double($0) / Double(max(1, n - 1)) * Double(v.count - 1)).rounded())] }, x = v.last?.fitness ?? 0, d = runde(x) - runde(v.first?.fitness ?? 0)
    Unterseite(titel: "Belastung") {
      SpannenWahl(s: Binding(get: { s }, set: { s = $0; wahl = nil }))
      Held(name: "Fitness", zahl: fmt(x), um: d == 0 ? nil : Um(text: fmt(abs(d)), hoch: d > 0, gut: d > 0 ? true : nil), unter: rangText(rang(m.alle, heute: heute)) ?? "in \(fmt(Double(tage) / 7)) Wochen") { EmptyView() } bild: {
        VStack(spacing: 8) {
          Striche(s: w.map { Strich($0.fitness, Auf.fg.opacity(0.85)) }, wahl: $wahl, ruhe: w.indices.max { w[$0].fitness < w[$1].fitness }) { i in Blase(zahl: fmt(w[i].fitness), unter: "am " + tagText(w[i].tag, "d. MMM")) }.frame(height: 190)
          AchseText(texte: tagAchse(v.first?.tag ?? heute, heute), held: true)
        }
      }.id(s)
      FormKarte()
      LastKarte()
      KalenderKarte(je: punkteJeTag(m.alle), heute: heute, wahl: $tag)
    }
  }
}
func punkteJeTag(_ f: [FahrtKurz]) -> [Int: Double] { f.reduce(into: [:]) { $0[tagVon($1), default: 0] += $1.tss } }
struct KalenderKarte: View {
  let je: [Int: Double], heute: Int; @Binding var wahl: Int?
  var body: some View {
    Kachel {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Tag für Tag", rechts: wahl.map { "\(tagText($0, "EE d. MMM")), \(je[$0].map { "\(fmt($0)) Punkte" } ?? "frei")" } ?? "halbes Jahr")
        Kalenderbild(je: je, heute: heute, wahl: $wahl)
      }
    }
  }
}

/* ---------- Leistung ---------- */
struct KurveSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var stelle: Int?
  @State private var watt = 0.0
  var body: some View {
    let heute = heuteTag(), kilo = max(m.werte.weight, 1), f = m.fortschritt(s, heute), jung = leistungskurve(m.alle, ab: heute - 90), alle = leistungskurve(m.alle)
    let neu = kurveUm(m.alle, heute), alt = f.urteil == .frueh ? [Double?](repeating: nil, count: DAUERN.count) : kurveUm(m.alle, f.tag), i = stelle ?? 4, d = neu[i].flatMap { a in alt[i].map { runde(a) - runde($0) } }
    Unterseite(titel: "Leistung") {
      SpannenWahl(s: $s)
      Held(name: "Beste \(dauerText(DAUERN[i])) der letzten 6 Wochen", zahl: neu[i].map { fmt($0) } ?? "–", einheit: "W", um: d.flatMap { $0 == 0 ? nil : Um(text: "\(fmt(abs($0))) W", hoch: $0 > 0, gut: $0 > 0 ? true : nil) }, unter: alt[i].map { "\(fmt($0)) W \(womit(s, f.tag, heute))" } ?? "") { EmptyView() } bild: {
        Dauerbild(neu: neu, alt: alt, wahl: Binding(get: { stelle }, set: { if let n = $0 { stelle = n } }), ruhe: 4, hoehe: 180, sagt: false).padding(.top, 18)
      }.id(s)
      if let typ = fahrertyp(jung, ftp: m.werte.ftp) ?? fahrertyp(alle, ftp: m.werte.ftp) { typKarte(typ) }
      if let k = kritisch(jung) { rechner(k) }
      bestwerte(alle, kilo, heute)
    }
  }
  /* Worin man stark ist: jeder Bereich gegen das, was bei dieser FTP üblich wäre (die Mitte) */
  private func typKarte(_ typ: Fahrertyp) -> some View {
    Kachel {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Fahrertyp", rechts: "gegen üblich")
        Text(typ.name).font(.s(28, .medium)).tracking(-0.8)
        VStack(spacing: 10) {
          ForEach(Fahrertyp.Bereich.allCases, id: \.self) { b in
            if let w = typ.werte[b.rawValue] {
              HStack(spacing: 10) {
                Text(b.name).font(.s(15, .medium)).frame(width: 72, alignment: .leading)
                GeometryReader { g in
                  let a = CGFloat(min(max((w - 1) / 0.3, -1), 1)), mitte = g.size.width / 2, l = max(4, abs(a) * mitte)
                  Capsule().fill(Ton.mulde)
                  Capsule().fill(b == typ.staerke ? Ton.gut : b == typ.luecke ? Ton.achtung : Ton.fg).frame(width: l).offset(x: a < 0 ? mitte - l : mitte)
                }.frame(height: 8)
                Text("\(wandel(runde((w - 1) * 100))) %").font(.s(15)).foregroundStyle(Ton.fg2).frame(width: 52, alignment: .trailing)
              }
            }
          }
        }
        if let x = typ.luecke { Trenner(); Zeile(bild: "target", text: "\(x.name) üben", unter: x.hilft, pfeil: false) }
      }
    }
  }
  private func rechner(_ k: Kritisch) -> some View {
    let w = watt == 0 ? w5(k.cp * 1.15) : watt
    return Kachel {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Wie lange hältst du …")
        HStack {
          Stufen(zahl: fmt(w), einheit: "W") { watt = min(1200, max(w5(k.cp) + 5, w + $0 * 5)) }
          Spacer(); Ziffer(zahl: k.dauer(w).map { $0 > 5400 ? "lange" : zeit($0) } ?? "lange", pt: 32).animation(.snappy(duration: 0.2), value: w)
        }
      }
    }
  }
  private func bestwerte(_ alle: [Double?], _ kilo: Double, _ heute: Int) -> some View {
    Kachel {
      VStack(spacing: 0) {
        Kopf(text: "Bestwerte", rechts: "W/kg").padding(.bottom, 6)
        if let f = m.alle.filter({ ($0.spitze ?? 0) > 0 && $0.spitze! < 2500 }).max(by: { $0.spitze! < $1.spitze! }), let v = f.spitze, v >= alle[0] ?? 0 { zeile("1 s", f, v, kilo, heute) }
        ForEach(DAUERN.indices, id: \.self) { i in if let v = alle[i], let f = m.alle.first(where: { $0.bestes.indices.contains(i) && $0.bestes[i] == v }) { zeile(dauerText(DAUERN[i]), f, v, kilo, heute) } }
      }
    }
  }
  private func zeile(_ d: String, _ f: FahrtKurz, _ v: Double, _ kilo: Double, _ heute: Int) -> some View {
    NavigationLink(value: Wohin.fahrt(f.id)) {
      HStack {
        Text(d).font(.s(15.5, .medium)).frame(width: 58, alignment: .leading)
        Text(wann(f.start)).font(.s(14)).foregroundStyle(Ton.fg2).minimumScaleFactor(0.7); Spacer(minLength: 4)
        Text("\(fmt(v)) W").font(.s(16, .medium)).foregroundStyle(heute - tagVon(f) < 42 ? Ton.gut : Ton.fg)
        Text(fmt(v / kilo, 1)).font(.s(14)).foregroundStyle(Ton.fg2).frame(width: 42, alignment: .trailing)
      }.lineLimit(1).frame(height: 42).contentShape(Rectangle())
    }.buttonStyle(Griff())
  }
}

/* ---------- Rekorde ---------- */
struct Rekorde: View {
  private struct Stueck: Identifiable { var id: String, bild: String, zahl: String, einheit: String, start: String, fahrt: String? }
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = heuteTag()
    Text("Rekorde").font(.s(20, .semibold)).tracking(-0.4).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).padding(.top, 16).padding(.bottom, 2)
    Raster(daten: alle) { x in
      let neu = datum(x.start).map { heute - tagNr($0) < 42 } ?? false
      Wertkachel(name: x.id, bild: x.bild, zahl: x.zahl, einheit: x.einheit, wohin: x.fahrt.map { .fahrt($0) }) { Text(wann(x.start)).font(.s(13.5, neu ? .medium : .regular)).foregroundStyle(neu ? Ton.gut : Ton.fg2).lineLimit(1) }
    }
  }
  private var alle: [Stueck] {
    var out = bestwerte(m.alle).map { b in
      let x: (String, String, String) = switch b.art { case .km: ("Weiteste", "road.lanes", "km"); case .kmh: ("Schnellste", "hare", "km/h"); case .watt: ("20 Minuten", "bolt", "W"); case .hm: ("Höchste", "mountain.2", "Hm"); case .zeit: ("Längste", "clock", "h") }
      return Stueck(id: x.0, bild: x.1, zahl: b.art == .zeit ? stunden(b.wert) : fmt(b.wert, b.art == .km || b.art == .kmh ? 1 : 0), einheit: x.2, start: b.start, fahrt: m.alle.first { $0.start == b.start }?.id)
    }
    if let x = meilensteine(m.alle, hoechstens: 60).first(where: { $0.art == .zahl }) { out.append(Stueck(id: "Fahrten", bild: "bicycle", zahl: x.text.replacingOccurrences(of: ". Fahrt", with: ""), einheit: "", start: x.start, fahrt: x.fahrt)) }
    return out
  }
}
#endif
