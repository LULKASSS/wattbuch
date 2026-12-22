/* Körper: was die Uhr über Nacht und Tag misst (Garmin). Oben die Bereitschaft, darunter Schlaf, HRV, Ruhepuls und der
   Rest, jedes zum Hineingehen. Ohne Verbindung steht hier nur der Weg dorthin. */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Messart: String, Hashable, CaseIterable {
  case hrv, puls, schlaf, bb, stress, vo2, gewicht, atem, schritte
  var name: String { switch self { case .hrv: "HRV"; case .puls: "Ruhepuls"; case .schlaf: "Schlaf"; case .bb: "Body Battery"; case .stress: "Stress"; case .vo2: "VO2max"; case .gewicht: "Gewicht"; case .atem: "Atmung"; case .schritte: "Schritte" } }
  var einheit: String { switch self { case .hrv: "ms"; case .puls: "/min"; case .schlaf: "h"; case .gewicht: "kg"; case .atem: "/min"; default: "" } }
  var stellen: Int { self == .vo2 || self == .gewicht ? 1 : 0 }
  var gutHoch: Bool? { switch self { case .hrv, .schlaf, .bb, .vo2: true; case .puls, .stress: false; default: nil } }
  func wert(_ g: GarminTag) -> Double? { switch self { case .hrv: g.hrv; case .puls: g.ruhepuls; case .schlaf: g.schlaf; case .bb: g.bbHoch; case .stress: g.stress; case .vo2: g.vo2; case .gewicht: g.gewicht; case .atem: g.atem; case .schritte: g.schritte } }
  func text(_ v: Double) -> String { self == .schlaf ? stunden(v) : fmt(v, stellen) }
  func delta(_ d: Double) -> String { self == .schlaf ? "\(d >= 0 ? "+" : "−")\(fmt(abs(d) / 60)) min" : wandel(d, stellen) }
  /* Farbe für „besser oder schlechter als sonst“; kleine Schwankungen bleiben ohne */
  func farbe(_ d: Double, ab: Double) -> Color { guard let g = gutHoch, abs(d) >= ab else { return Farbe.fg2 }; return (d > 0) == g ? Farbe.gut : Farbe.bernstein }
}
extension GarminBuch {
  func reihe(_ a: Messart, von: Int, bis: Int) -> [Double?] { (von...bis).map { tage[$0].flatMap(a.wert) } }
  func werte(_ a: Messart, von: Int, bis: Int) -> [Tageswert] { (von...bis).compactMap { t in tage[t].flatMap(a.wert).map { Tageswert(tag: t, wert: $0) } } }
  /* der jüngste Wert, höchstens so viele Tage alt */
  func letzter(_ a: Messart, heute: Int, tage n: Int = 3) -> Tageswert? { werte(a, von: heute - n, bis: heute).last }
}
private func schnitt(_ w: [Tageswert]) -> Double? { w.isEmpty ? nil : w.reduce(0) { $0 + $1.wert } / Double(w.count) }
/* Schlafphasen als Leiter von dunkel (tief) nach hell (leicht), wach in Bernstein */
let SCHLAF: [(name: String, farbe: Color)] = [("Tief", Color(red: 0.27, green: 0.41, blue: 0.80)), ("REM", Color(red: 0.45, green: 0.62, blue: 0.93)), ("Leicht", Color(red: 0.70, green: 0.84, blue: 0.97)), ("Wach", Farbe.bernstein)]
func bereitFarbe(_ w: Double) -> Color { w >= 75 ? Farbe.gut : w >= 50 ? Farbe.bernstein : Farbe.rot }
private func uhr(_ m: Double) -> String { let i = Int(m); return "\(i / 60):\(String(format: "%02d", i % 60))" }

struct KoerperSeite: View {
  @Environment(Modell.self) private var m
  @State private var blatt = false
  var body: some View {
    let heute = heuteTag(), b = m.garmin.buch
    VStack(spacing: 14) {
      if b.tage.isEmpty { leer }
      else {
        kopf(heute)
        if m.garmin.stand == .schluessel { Button { blatt = true } label: { Hinweiszeile(bild: "key.fill", text: "Garmin-Schlüssel abgelaufen", wert: "Neu", farbe: Farbe.bernstein) }.buttonStyle(.plain) }
        if let n = letzteNacht(b, heute) { NavigationLink(value: Wohin.mess(.schlaf)) { Nacht(g: n.g, tag: n.tag, heute: heute) }.buttonStyle(.plain) }
        LazyVGrid(columns: [GridItem(spacing: 10), GridItem()], spacing: 10) {
          ForEach([Messart.hrv, .puls, .bb, .stress, .vo2, .gewicht, .schritte, .atem], id: \.self) { a in
            if let w = b.letzter(a, heute: heute, tage: a == .vo2 || a == .gewicht ? 60 : 3) { NavigationLink(value: Wohin.mess(a)) { MessKachel(a: a, jetzt: w, b: b, heute: heute) }.buttonStyle(.plain) }
          }
        }
        if m.garmin.stand == .laedt { HStack(spacing: 10) { ProgressView().tint(Farbe.hell); Text("Garmin wird geholt").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2) }.padding(.top, 6) }
      }
    }
    .sheet(isPresented: $blatt) { GarminBlatt() }
  }
  private func letzteNacht(_ b: GarminBuch, _ heute: Int) -> (g: GarminTag, tag: Int)? { for t in [heute, heute - 1] { if let g = b.tage[t], g.schlaf != nil { return (g, t) } }; return nil }

  @ViewBuilder private func kopf(_ heute: Int) -> some View {
    if let r = m.bereit {
      NavigationLink(value: Wohin.bereit) {
        HStack(alignment: .bottom) {
          VStack(alignment: .leading, spacing: 2) {
            Text("Bereitschaft").schild(11)
            Text(r.wort).gross(48).foregroundStyle(Farbe.fg).lineLimit(1).minimumScaleFactor(0.6)
          }
          Spacer()
          Ring(anteil: r.wert / 100, farbe: bereitFarbe(r.wert), dick: 9).frame(width: 96, height: 96).overlay { Text(fmt(r.wert)).gross(32) }
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).frame(minHeight: 170, alignment: .bottom).padding(.bottom, 8)
    } else { Titel(text: "Körper").padding(.top, 70) }
  }
  private var standText: String { switch m.garmin.stand { case .laedt: "Wird geholt"; case .warten: "Garmin bremst, in einer Stunde weiter"; case .schluessel: "Schlüssel abgelaufen"; case .fehler: "Garmin antwortet gerade nicht"; default: "Noch keine Werte" } }
  private static let bringt = [("moon.fill", "Schlaf"), ("waveform.path.ecg", "HRV"), ("heart.fill", "Ruhepuls"), ("battery.75percent", "Body Battery"), ("lungs.fill", "VO2max"), ("bolt.fill", "Trainingseffekt")]
  private var leer: some View {
    VStack(spacing: 14) {
      Titel(text: "Körper").padding(.top, 96)
      Karte {
        VStack(alignment: .leading, spacing: 18) {
          HStack { Text("Garmin").gross(26); Spacer(); if m.garmin.stand == .laedt { ProgressView().tint(Farbe.hell) } }
          LazyVGrid(columns: [GridItem(alignment: .leading), GridItem(alignment: .leading)], alignment: .leading, spacing: 12) {
            ForEach(Self.bringt, id: \.1) { x in
              HStack(spacing: 9) { Image(systemName: x.0).font(.system(size: 14, weight: .semibold)).foregroundStyle(Farbe.bernstein).frame(width: 22); Text(x.1).font(.manrope(15, .semibold)) }
            }
          }
          if m.garmin.verbunden { Text(standText).font(.manrope(14, .semibold)).foregroundStyle(Farbe.fg2) }
          if !m.garmin.verbunden || m.garmin.stand == .schluessel { Hauptknopf(text: "Verbinden") { blatt = true } }
        }
      }
    }
  }
}
struct Hauptknopf: View {
  let text: String; var bild: String? = nil; let tipp: () -> Void
  var body: some View { Button(action: tipp) { HStack(spacing: 8) { Text(text).font(.manrope(16, .bold)); if let b = bild { Image(systemName: b).font(.system(size: 13, weight: .bold)) } }.foregroundStyle(Ton.grund).frame(maxWidth: .infinity).padding(.vertical, 14).background(Farbe.fg, in: Capsule()) }.buttonStyle(.plain) }
}
struct Hinweiszeile: View {
  let bild: String, text: String, wert: String, farbe: Color
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: bild).font(.system(size: 14, weight: .bold)).foregroundStyle(Ton.grund).frame(width: 32, height: 32).background(farbe, in: Circle())
      Text(text).font(.manrope(15, .semibold)).lineLimit(1).minimumScaleFactor(0.75); Spacer(minLength: 6)
      Text(wert).font(.sora(16, .bold)).lineLimit(1).fixedSize()
    }.contentShape(Rectangle())
  }
}
struct MessKachel: View {
  let a: Messart, jetzt: Tageswert, b: GarminBuch, heute: Int
  var body: some View {
    let breit = a == .vo2 || a == .gewicht, w = b.werte(a, von: heute - (breit ? 180 : 28), bis: heute), sonst = schnitt(w.filter { $0.tag < jetzt.tag }), d = sonst.map { jetzt.wert - $0 }
    let spur = geglaettet(w, tage: breit ? 30 : 4).map(\.wert)
    let unter = unterzeile(sonst)
    Kachel(schild: a.name, zahl: a.text(jetzt.wert), einheit: a.einheit, unter: unter, farbe: farbe(d), spur: spur.count > 2 ? spur : w.map(\.wert), spurFarbe: Farbe.hell)
  }
  private func unterzeile(_ sonst: Double?) -> String {
    if a == .bb { return b.tage[jetzt.tag]?.bbTief.map { "runter bis \(fmt($0))" } ?? "" }
    if a == .hrv, let r = hrvBereich(b.tage, am: jetzt.tag) { return "\(fmt(r.tief))–\(fmt(r.hoch)) üblich" }
    return a == .hrv ? "" : sonst.map { "Ø \(a.text($0))" } ?? ""
  }
  /* HRV am eigenen Bereich gemessen, der Ruhepuls am Schnitt; der Rest ohne Wertung */
  private func farbe(_ d: Double?) -> Color {
    if a == .hrv, let r = hrvBereich(b.tage, am: jetzt.tag) { return jetzt.wert < r.tief ? Farbe.bernstein : Farbe.gut }
    if a == .puls, let d { return d >= 4 ? Farbe.bernstein : d <= 0 ? Farbe.gut : Farbe.fg }
    return Farbe.fg
  }
}
/* Eine Nacht: Dauer, Note, Phasen, von wann bis wann */
struct Nacht: View {
  let g: GarminTag, tag: Int, heute: Int; var pfeil = true
  var body: some View {
    let t = [g.tief, g.rem, g.leicht, g.wach].map { $0 ?? 0 }
    Karte {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: tag == heute ? "Letzte Nacht" : tagText(tag, "EEEE, d. MMM"), rechts: g.schlafVon.flatMap { v in g.schlafBis.map { "\(uhr(v)) – \(uhr($0))" } }, pfeil: pfeil)
        HStack(alignment: .firstTextBaseline) {
          Text(stunden(g.schlaf ?? 0)).gross(44); Text("h").font(.manrope(18)).foregroundStyle(Farbe.fg2); Spacer()
          if let n = g.schlafNote { Text(fmt(n)).gross(30).foregroundStyle(n >= 80 ? Farbe.gut : n >= 60 ? Farbe.fg : Farbe.bernstein); Text("/ 100").font(.manrope(13)).foregroundStyle(Farbe.fg2) }
        }
        if t.reduce(0, +) > 0 {
          Teilbalken(werte: t, farben: SCHLAF.map(\.farbe))
          HStack(spacing: 0) { ForEach(0..<4, id: \.self) { i in VStack(alignment: .leading, spacing: 1) { HStack(spacing: 5) { Circle().fill(SCHLAF[i].farbe).frame(width: 7, height: 7); Text(SCHLAF[i].name).font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2) }; Text(stunden(t[i])).font(.sora(15, .semibold)) }.frame(maxWidth: .infinity, alignment: .leading) } }
        }
      }
    }
  }
}

/* ---------- Ein Wert über die Zeit ---------- */
struct MesswertSeite: View {
  let a: Messart
  @Environment(Modell.self) private var m
  @State private var spanne = 1
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), b = m.garmin.buch, tage = [28, 91, 365][spanne], von = heute - tage + 1
    let w = b.werte(a, von: von, bis: heute), vor = b.werte(a, von: von - tage, bis: von - 1), Ø = schnitt(w), ØVor = vor.count >= 5 ? schnitt(vor) : nil
    let selten = a == .vo2 || a == .gewicht, glatt = Dictionary(uniqueKeysWithValues: geglaettet(w, tage: selten ? 21 : spanne == 2 ? 14 : 7).map { ($0.tag, $0.wert) })
    let stelle = wahl.map { von + $0 }, jetzt = stelle != nil ? stelle.flatMap { b.tage[$0].flatMap(a.wert) } : w.last?.wert, tagJetzt = stelle ?? w.last?.tag
    Unterseite(himmel: true) {
      VStack(alignment: .leading, spacing: 2) {
        Text(tagJetzt.map { $0 == heute ? "Heute" : tagText($0, "EEEE, d. MMMM") } ?? "").schild(11)
        Text(a.name).gross(34)
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 10)
      Wahlreihe(namen: ["4 Wochen", "3 Monate", "1 Jahr"], wahl: Binding(get: { spanne }, set: { spanne = $0; wahl = nil }))
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          HStack(alignment: .top) {
            Kennwert(zahl: jetzt.map(a.text) ?? "–", einheit: a.einheit, schild: stelle == nil ? "Zuletzt" : tagText(stelle!, "d. MMM"), pt: 40)
            Kennwert(zahl: Ø.map(a.text) ?? "–", einheit: "", schild: "Schnitt", pt: 24)
            if let x = Ø, let y = ØVor { Kennwert(zahl: a.delta(x - y), einheit: "", schild: "gegen davor", farbe: a.farbe(x - y, ab: abs(y) * 0.02), pt: a == .schlaf ? 18 : 24) }
          }
          if a == .schlaf && spanne < 2 {
            Saeulen(werte: (von...heute).map { t in let g = b.tage[t]; return [g?.tief, g?.rem, g?.leicht].map { $0 ?? 0 } }, farben: SCHLAF.map(\.farbe), namen: tagAchse(von, heute), wahl: $wahl, marke: Ø).frame(height: 190)
            Schluessel(teile: SCHLAF.prefix(3).map { ($0.name, $0.farbe) } + [("Schnitt", Farbe.fg2)])
          } else {
            Diagramm(reihen: [Reihe(werte: b.reihe(a, von: von, bis: heute), farbe: Farbe.hell.opacity(0.42), breite: selten || spanne < 2 ? 1.8 : 1.3, punkte: true),
                              Reihe(werte: (von...heute).map { glatt[$0] }, farbe: Farbe.bernstein, breite: 2.4, flaeche: a != .hrv, bruecke: true)],
                     band: a == .hrv ? bereich(b, von, heute) : [], unten: tagAchse(von, heute), stellen: a.stellen, zahl: a == .schlaf ? { stunden($0) } : nil, wahl: $wahl).frame(height: 200)
            Schluessel(teile: [("Tag", Farbe.hell.opacity(0.5)), ("Trend", Farbe.bernstein)] + (a == .hrv ? [("Dein Bereich", Farbe.fg.opacity(0.25))] : []))
          }
        }
      }
      if a == .schlaf, let t = tagJetzt, let g = b.tage[t], g.schlaf != nil { Nacht(g: g, tag: t, heute: heute, pfeil: false) }
      if w.count >= 10 { wochentage(w) }
      if a != .vo2, a != .gewicht, let n = nachFahrten(b.werte(a, von: heute - 180, bis: heute), m.alle) {
        Karte {
          VStack(alignment: .leading, spacing: 12) {
            Kopf(text: a == .stress || a == .schritte ? "Am Tag nach …" : a == .schlaf ? "In der Nacht nach …" : "Am Morgen nach …", rechts: "halbes Jahr")
            HStack { Kennwert(zahl: a.text(n.gefahren), einheit: a.einheit, schild: "einer Fahrt", pt: 28); Kennwert(zahl: a.text(n.frei), einheit: a.einheit, schild: "einem freien Tag", pt: 28); Kennwert(zahl: a.delta(n.gefahren - n.frei), einheit: "", schild: "Unterschied", farbe: a.farbe(n.gefahren - n.frei, ab: abs(n.frei) * 0.02), pt: a == .schlaf ? 20 : 28) }
          }
        }
      }
      if let hi = w.max(by: { $0.wert < $1.wert }), let lo = w.min(by: { $0.wert < $1.wert }), hi.wert > lo.wert {
        Karte { HStack(alignment: .top) { ForEach([("Höchster", hi), ("Niedrigster", lo)], id: \.0) { x in VStack(alignment: .leading, spacing: 3) { Kennwert(zahl: a.text(x.1.wert), einheit: a.einheit, schild: x.0, pt: 26); Text(tagText(x.1.tag, "EE d. MMM")).font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2) } } } }
      }
    }
  }
  /* der eigene Bereich je Tag; an Tagen ohne Messung gilt der letzte weiter */
  private func bereich(_ b: GarminBuch, _ von: Int, _ bis: Int) -> [(tief: Double, hoch: Double)?] {
    var da: (tief: Double, hoch: Double)?
    return (von...bis).map { t in if b.tage[t]?.hrv != nil { da = hrvBereich(b.tage, am: t) ?? da }; return da }
  }
  private func wochentage(_ w: [Tageswert]) -> some View {
    let je = (0..<7).map { d in schnitt(w.filter { wochentag($0.tag) == d }) }, da = je.compactMap { $0 }, lo = da.min() ?? 0, hi = da.max() ?? 1
    return Karte {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Nach Wochentag")
        HStack(alignment: .bottom, spacing: 8) {
          ForEach(0..<7, id: \.self) { d in
            VStack(spacing: 5) {
              Text(je[d].map(a.text) ?? "–").font(.sora(a == .schritte ? 10 : 12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
              RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Farbe.hell.opacity(je[d] == hi ? 0.9 : 0.4)).frame(height: je[d].map { 14 + 50 * CGFloat(($0 - lo) / max(hi - lo, 0.001)) } ?? 3).frame(maxWidth: 24)
              Text(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"][d]).font(.manrope(11, .bold)).foregroundStyle(Farbe.fg2)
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
    let heute = heuteTag(), b = m.garmin.buch, v = formVerlauf(m.alle, heute: heute, tage: 42), form = Dictionary(uniqueKeysWithValues: v.map { ($0.tag, $0.form) })
    let von = heute - 27, reihe = (von...heute).map { bereitschaft(b.tage, heute: $0, form: form[$0])?.wert }, i = wahl.map { von + $0 } ?? heute
    let r = bereitschaft(b.tage, heute: i, form: form[i]), g = b.tage[i]
    Unterseite(himmel: true) {
      HStack(alignment: .bottom) {
        VStack(alignment: .leading, spacing: 2) { Text(i == heute ? "Bereitschaft" : tagText(i, "EEEE, d. MMMM")).schild(11); Text(r?.wort ?? "–").gross(48).lineLimit(1).minimumScaleFactor(0.6) }
        Spacer()
        Ring(anteil: (r?.wert ?? 0) / 100, farbe: bereitFarbe(r?.wert ?? 0), dick: 9).frame(width: 96, height: 96).overlay { Text(r.map { fmt($0.wert) } ?? "–").gross(32) }
      }.padding(.top, 30).padding(.bottom, 12)
      Karte { VStack(alignment: .leading, spacing: 12) { Kopf(text: "Vier Wochen"); Diagramm(reihen: [Reihe(werte: reihe, farbe: Farbe.bernstein, breite: 2.4, flaeche: true, bruecke: true)], unten: tagAchse(von, heute), lo: 0, hi: 104, wahl: $wahl).frame(height: 150) } }
      Karte {
        VStack(alignment: .leading, spacing: 16) {
          Kopf(text: "Woraus")
          ForEach(Bereitschaft.Teil.allCases, id: \.self) { t in
            if let x = r?.teile[t] {
              NavigationLink(value: t == .hrv ? Wohin.mess(.hrv) : t == .schlaf ? .mess(.schlaf) : t == .puls ? .mess(.puls) : .belastung) {
                VStack(spacing: 7) {
                  HStack { Text(t.name).font(.manrope(15.5, .semibold)); Spacer(); Text(roh(t, g, form[i])).font(.sora(15, .semibold)).foregroundStyle(Farbe.fg2); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)) }
                  Bahnbalken(anteil: x / 100, farbe: bereitFarbe(x))
                }.contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }
        }
      }
    }
  }
  private func roh(_ t: Bereitschaft.Teil, _ g: GarminTag?, _ f: Double?) -> String {
    switch t { case .hrv: g?.hrv.map { "\(fmt($0)) ms" } ?? ""; case .schlaf: g?.schlaf.map { "\(stunden($0)) h" } ?? ""; case .puls: g?.ruhepuls.map { "\(fmt($0))/min" } ?? ""; case .form: f.map { wandel(runde($0)) } ?? "" }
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
    VStack(alignment: .leading, spacing: 22) {
      HStack { Text("Garmin").gross(30); Spacer(); Button { zu() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36).background(Ton.karte2, in: Circle()) }.buttonStyle(.plain) }
      schritt(1, "Schlüssel anlegen", "Bei Garmin anmelden, ein Jahr Laufzeit wählen") {
        Button { oeffne(GarminAbruf.schluesselSeite) } label: { HStack(spacing: 7) { Text("Garmin öffnen").font(.manrope(15.5, .bold)); Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold)) }.foregroundStyle(Ton.grund).padding(.horizontal, 20).padding(.vertical, 11).background(Farbe.fg, in: Capsule()) }.buttonStyle(.plain)
      }
      schritt(2, "Kopieren und hier einfügen", "Er bleibt auf diesem iPhone") {
        if prueft { HStack(spacing: 10) { ProgressView().tint(Farbe.hell); Text("Wird geprüft").font(.manrope(15, .semibold)) }.frame(height: 44) }
        else { PasteButton(payloadType: String.self) { t in Task { @MainActor in await nimm(t.first ?? "") } }.buttonBorderShape(.capsule).tint(Farbe.bernstein).frame(height: 44) }
      }
      if let f = fehler { Text(f).font(.manrope(14.5, .semibold)).foregroundStyle(Farbe.rot) }
      Spacer(minLength: 0)
    }
    .padding(22).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Farbe.fg).background(Ton.grund.ignoresSafeArea()).preferredColorScheme(.dark)
    .presentationDetents([.medium]).presentationDragIndicator(.visible)
  }
  private func schritt<V: View>(_ n: Int, _ titel: String, _ unter: String, @ViewBuilder _ knopf: () -> V) -> some View {
    HStack(alignment: .top, spacing: 14) {
      Text("\(n)").font(.sora(16, .bold)).foregroundStyle(Ton.grund).frame(width: 32, height: 32).background(Farbe.bernstein, in: Circle())
      VStack(alignment: .leading, spacing: 10) { VStack(alignment: .leading, spacing: 2) { Text(titel).font(.manrope(17, .bold)); Text(unter).font(.manrope(13)).foregroundStyle(Farbe.fg2) }; knopf() }
    }
  }
  private func nimm(_ t: String) async {
    prueft = true; fehler = nil
    let ok = await m.garmin.verbinde(t); prueft = false
    if ok == true { zu() } else { fehler = ok == false ? "Garmin nimmt diesen Schlüssel nicht an" : "Garmin ist gerade nicht erreichbar" }
  }
}
#endif
