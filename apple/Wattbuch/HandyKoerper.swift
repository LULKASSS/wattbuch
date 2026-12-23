/* Körper: was die Uhr über Nacht und Tag misst (Garmin, dazu Apple Health). Hier ist immer Nacht: Der Kamm ist der
   Schlaf der letzten zwei Wochen, der Mond trägt die Bereitschaft. Darunter HRV, Ruhepuls und der Rest als
   Zeilen, jede zum Hineingehen. Ohne Verbindung steht hier nur der Weg dorthin. */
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
  /* kleinste halbe Breite des Üblichen, damit ruhige Werte nicht dauernd auffallen */
  var spiel: Double { switch self { case .hrv: 3; case .puls: 1.5; case .schlaf: 1800; case .bb, .stress: 5; case .vo2: 0.5; case .gewicht: 0.5; case .atem: 0.7; case .schritte: 1500 } }
  /* was eine Änderung heißt; hoch = Schnitt des Zeitraums liegt höher als davor, nil = etwa gleich */
  func heisst(_ hoch: Bool?) -> (wort: String, satz: String) {
    guard let hoch else { return ("Bleibt gleich", "Kaum ein Unterschied zum Zeitraum davor") }
    switch self {
    case .hrv: return hoch ? ("Steigt", "Du erholst dich besser als davor") : ("Sinkt", "Dein Körper hat mehr zu verarbeiten als davor")
    case .puls: return hoch ? ("Steigt", "Oft ein Zeichen für Müdigkeit, Stress oder Infekt") : ("Sinkt", "Dein Herz arbeitet ruhiger, das kommt vom Training")
    case .schlaf: return hoch ? ("Du schläfst mehr", "Das hilft beim Stärkerwerden") : ("Du schläfst weniger", "Im Schlaf wirst du stärker, nicht auf dem Rad")
    case .bb: return hoch ? ("Voller geladen", "Du startest erholter in den Tag") : ("Weniger geladen", "Du startest müder in den Tag als davor")
    case .stress: return hoch ? ("Mehr Stress", "Lockere Fahrten tun jetzt gut") : ("Weniger Stress", "Gute Zeit für harte Fahrten")
    case .vo2: return hoch ? ("Steigt", "Deine Ausdauer wächst") : ("Sinkt", "Mehr oder härtere Fahrten bringen sie zurück")
    case .gewicht: return hoch ? ("Etwas schwerer", "Bergauf zählt jedes Kilo, im Flachen kaum") : ("Etwas leichter", "Gleiche Watt bringen dich bergauf schneller hoch")
    case .atem: return hoch ? ("Etwas schneller", "Einzelne Nächte sagen wenig") : ("Etwas ruhiger", "Einzelne Nächte sagen wenig")
    case .schritte: return hoch ? ("Mehr auf den Beinen", "Auch das kostet Erholung") : ("Weniger auf den Beinen", "Mehr Ruhe neben dem Rad")
    }
  }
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
  @State private var wahl: Int?
  private static let naechte = 14, jetztX: CGFloat = 0.9
  var body: some View {
    let heute = heuteTag(), b = m.koerper, von = heute - Self.naechte + 1
    let schlaf: [Double?] = (von...heute).map { b.tage[$0]?.schlaf }
    let i = wahl ?? schlaf.lastIndex { $0 != nil }
    Blatt(bild: bild(schlaf, i), hoehe: b.tage.isEmpty ? 330 : 440) { oben(b, i.map { von + $0 }, heute, da: schlaf.compactMap { $0 }.count > 2) } inhalt: {
      if b.tage.isEmpty { leer } else { inhalt(b, i.flatMap { b.tage[von + $0] }, heute) }
    }
    .sheet(isPresented: $blatt) { GarminBlatt() }
  }
  /* Je länger geschlafen, desto höher der Gipfel und desto heller die Linie */
  private func bild(_ schlaf: [Double?], _ i: Int?) -> Landschaft {
    guard schlaf.compactMap({ $0 }).count > 2 else { return Landschaft(licht: .nacht, zug: .huegel(6), kamm: 220, saat: 21, linie: false, spalten: 28) }
    /* eine Nacht ohne Messung nimmt den Wert davor; vier Stunden liegen unten, neun oben */
    var l = schlaf.compactMap { $0 }.first ?? 0; let w = schlaf.map { x in l = x ?? l; return min(32400, max(14400, l)) }
    return Landschaft(licht: .nacht, zug: .aus(w, lo: 14400, hi: 32400, bis: Self.jetztX), hitze: w.map { 0.3 + 0.65 * min(1, max(0, ($0 / 3600 - 5) / 3)) }, stelle: i.map { Self.jetztX * CGFloat($0) / CGFloat(Self.naechte - 1) }, kamm: 220, saat: 21, spalten: 28)
  }
  private func oben(_ b: GarminBuch, _ tag: Int?, _ heute: Int, da: Bool) -> some View {
    let g = tag.flatMap { b.tage[$0] }, wann = tag.map { $0 == heute ? "Letzte Nacht" : "Nacht auf \(tagText($0, "EEEE"))" } ?? "Heute"
    return ZStack(alignment: .topLeading) {
      if da { GeometryReader { g in Color.clear.abfahren(Self.naechte, $wahl, rechts: g.size.width * (1 - Self.jetztX)) }.frame(height: 210).padding(.horizontal, -RAND).frame(maxHeight: .infinity, alignment: .bottom) }
      if b.tage.isEmpty { Himmelwort(gross: "Körper", pt: 60).padding(.top, 60) }
      else {
        HStack(alignment: .top) {
          Text(wann).font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg.opacity(0.85)).padding(.top, 10); Spacer()
          if let r = m.bereit { NavigationLink(value: Wohin.bereit) { VStack(spacing: 7) { Gestirn(wert: r.wert, mond: true); Text(r.wort).font(.manrope(14, .bold)) }.contentShape(Rectangle()) }.buttonStyle(Griff()).padding(.top, 6) }
        }.frame(height: 122, alignment: .top)
        if let g, let x = g.schlaf { NavigationLink(value: Wohin.mess(.schlaf)) { Himmelwort(unter: nachtText(g, tag.flatMap { t in einordnung(b.werte(.schlaf, von: t - 60, bis: t), mindestens: Messart.schlaf.spiel) }), gross: stunden(x), einheit: "h Schlaf", pt: 60).contentShape(Rectangle()) }.buttonStyle(Griff()).padding(.top, 122) }
        else { Himmelwort(unter: tag == nil ? "" : "Keine Messung", gross: m.bereit?.wort ?? "Körper", pt: 60).padding(.top, 122).allowsHitTesting(false) }
      }
    }
  }
  private func nachtText(_ g: GarminTag, _ e: Einordnung?) -> String {
    var t = e.map { [$0.lage > 1 ? "Mehr als sonst" : $0.lage < -1 ? "Weniger als sonst" : "Wie sonst"] } ?? []
    if let v = g.schlafVon, let bis = g.schlafBis { t.append("\(uhr(v)) bis \(uhr(bis))") }
    if let n = g.schlafNote { t.append("Note \(fmt(n))") }
    return t.joined(separator: ", ")
  }
  @ViewBuilder private func inhalt(_ b: GarminBuch, _ g: GarminTag?, _ heute: Int) -> some View {
    if let g, let t = phasen(g) { NavigationLink(value: Wohin.mess(.schlaf)) { Phasen(t: t).contentShape(Rectangle()) }.buttonStyle(Griff()) }
    if m.garmin.stand == .schluessel { Button { blatt = true } label: { Feld { Hinweiszeile(bild: "key.fill", text: "Garmin-Schlüssel abgelaufen", wert: "Neu", farbe: Farbe.bernstein) } }.buttonStyle(Griff()) }
    let arten: [Messart] = [.hrv, .puls, .bb, .stress, .vo2, .gewicht, .schritte, .atem].filter { b.letzter($0, heute: heute, tage: $0 == .vo2 || $0 == .gewicht ? 60 : 3) != nil }
    VStack(spacing: 0) {
      ForEach(arten, id: \.self) { a in
        if a != arten[0] { Trenner() }
        if let w = b.letzter(a, heute: heute, tage: 60) { NavigationLink(value: Wohin.mess(a)) { MessZeile(a: a, jetzt: w, b: b, heute: heute) }.buttonStyle(Griff()) }
      }
    }
    if m.garmin.stand == .laedt { HStack(spacing: 10) { ProgressView().tint(Farbe.hell); Text("Garmin wird geholt").font(.manrope(14, .semibold)).foregroundStyle(Farbe.fg2) } }
    if m.health.anzubieten || !m.garmin.verbunden && !m.sim { VStack(spacing: 10) { Verbinden(garmin: $blatt) } }
  }
  private static let bringt = [("moon.fill", "Schlaf"), ("waveform.path.ecg", "HRV"), ("heart.fill", "Ruhepuls"), ("scalemass.fill", "Gewicht"), ("lungs.fill", "VO2max"), ("applewatch", "Puls je Fahrt")]
  private var leer: some View {
    VStack(spacing: 26) {
      LazyVGrid(columns: [GridItem(alignment: .leading), GridItem(alignment: .leading)], alignment: .leading, spacing: 16) {
        ForEach(Self.bringt, id: \.1) { x in HStack(spacing: 10) { Image(systemName: x.0).font(.system(size: 16, weight: .semibold)).foregroundStyle(Farbe.bernstein).frame(width: 26); Text(x.1).font(.manrope(16.5, .semibold)) } }
      }
      VStack(alignment: .leading, spacing: 4) {
        if m.garmin.verbunden { Text("Garmin: \(garminText(m.garmin))") }
        if m.health.verbunden { Text("Health: \(healthText(m.health))") }
      }.font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg2).frame(maxWidth: .infinity, alignment: .leading)
      VStack(spacing: 10) { Verbinden(garmin: $blatt, immer: true) }
    }
  }
}
/* Die Phasen einer Nacht als ein Band */
private func phasen(_ g: GarminTag) -> [Double]? { let t = [g.tief, g.rem, g.leicht, g.wach].map { $0 ?? 0 }; return t.reduce(0, +) > 0 ? t : nil }
struct Phasen: View {
  let t: [Double]
  var body: some View {
    VStack(spacing: 12) {
      Teilbalken(werte: t, farben: SCHLAF.map(\.farbe), hoehe: 18)
      HStack(spacing: 0) { ForEach(0..<4, id: \.self) { i in VStack(alignment: .leading, spacing: 2) { Text(stunden(t[i])).font(.sora(18, .semibold)).contentTransition(.numericText()); HStack(spacing: 6) { Circle().fill(SCHLAF[i].farbe).frame(width: 8, height: 8); Text(SCHLAF[i].name).font(.manrope(13.5, .semibold)).foregroundStyle(Farbe.fg2) } }.frame(maxWidth: .infinity, alignment: .leading) } }
    }
  }
}
/* Was noch nicht verbunden ist, je eine Zeile zum Antippen */
struct Verbinden: View {
  @Environment(Modell.self) private var m
  @Binding var garmin: Bool; var immer = false
  var body: some View {
    if m.health.anzubieten || (immer && m.sim && !m.health.verbunden) { Button { Task { await m.health.verbinde() } } label: { Feld { Hinweiszeile(bild: "heart.fill", text: "Apple Health verbinden", wert: "", farbe: Ton.glut) } }.buttonStyle(Griff()) }
    if !m.garmin.verbunden && (immer || !m.sim) { Button { garmin = true } label: { Feld { Hinweiszeile(bild: "applewatch", text: "Garmin verbinden", wert: "", farbe: Farbe.bernstein) } }.buttonStyle(Griff()) }
  }
}
@MainActor func garminText(_ g: Garmin) -> String { switch g.stand { case .aus: "Nicht verbunden"; case .laedt: "Wird geholt"; case .schluessel: "Schlüssel abgelaufen"; case .warten: "Garmin bremst, später weiter"; case .fehler: "Gerade nicht erreichbar"; case .da: g.am.map { "Geholt " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Verbunden" } }
@MainActor func healthText(_ h: Health) -> String { switch h.stand { case .aus: h.verbunden ? "Verbunden" : "Nicht verbunden"; case .laedt: "Wird gelesen"; case .leer: "Keine Werte freigegeben"; case .da: "Verbunden" } }
struct Hauptknopf: View {
  let text: String; var bild: String? = nil; let tipp: () -> Void
  var body: some View { Button(action: tipp) { HStack(spacing: 8) { Text(text).font(.manrope(16, .bold)); if let b = bild { Image(systemName: b).font(.system(size: 13, weight: .bold)) } }.foregroundStyle(Ton.grund).frame(maxWidth: .infinity).padding(.vertical, 14).background(Farbe.fg, in: Capsule()) }.buttonStyle(Griff()) }
}
struct Hinweiszeile: View {
  let bild: String, text: String, wert: String, farbe: Color
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: bild).font(.system(size: 15, weight: .bold)).foregroundStyle(farbe).frame(width: 38, height: 38).background(farbe.opacity(0.16), in: Circle())
      Text(text).font(.manrope(16.5, .semibold)).lineLimit(1).minimumScaleFactor(0.75); Spacer(minLength: 6)
      Text(wert).font(.sora(17, .bold)).lineLimit(1).fixedSize()
    }.contentShape(Rectangle())
  }
}
struct MessZeile: View {
  let a: Messart, jetzt: Tageswert, b: GarminBuch, heute: Int
  var body: some View {
    let breit = a == .vo2 || a == .gewicht, e = band(b.werte(a, von: heute - (breit ? 180 : 62), bis: jetzt.tag))
    Wertzeile(schild: a.name, zahl: a.text(jetzt.wert), einheit: a.einheit, unter: e.map { anfangGross($0.wort) } ?? "", farbe: farbe(e), band: e)
  }
  /* die HRV am Bereich von Garmin, alles andere am eigenen Schnitt */
  private func band(_ w: [Tageswert]) -> Einordnung? {
    if a == .hrv, let r = hrvBereich(b.tage, am: jetzt.tag) { return Einordnung(tief: r.tief, hoch: r.hoch, wert: jetzt.wert) }
    return einordnung(w, mindestens: a.spiel)
  }
  private func farbe(_ e: Einordnung?) -> Color {
    guard let e, abs(e.lage) > 1, let g = a.gutHoch else { return Farbe.fg }
    return (e.lage > 0) == g ? Farbe.gut : Farbe.bernstein
  }
}
/* Eine Nacht: Dauer, Note, Phasen, von wann bis wann */
struct Nacht: View {
  let g: GarminTag, tag: Int, heute: Int; var pfeil = true
  var body: some View {
    let t = [g.tief, g.rem, g.leicht, g.wach].map { $0 ?? 0 }
    Abschnitt {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: tag == heute ? "Letzte Nacht" : tagText(tag, "EEEE, d. MMM"), rechts: g.schlafVon.flatMap { v in g.schlafBis.map { "\(uhr(v)) – \(uhr($0))" } }, pfeil: pfeil)
        HStack(alignment: .firstTextBaseline) {
          Text(stunden(g.schlaf ?? 0)).gross(44); Text("h").font(.manrope(18)).foregroundStyle(Farbe.fg2); Spacer()
          if let n = g.schlafNote { Text(fmt(n)).gross(30).foregroundStyle(n >= 80 ? Farbe.gut : n >= 60 ? Farbe.fg : Farbe.bernstein); Text("/ 100").font(.manrope(13)).foregroundStyle(Farbe.fg2) }
        }
        if t.reduce(0, +) > 0 { Phasen(t: t) }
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
    let heute = heuteTag(), b = m.koerper, tage = [28, 91, 365][spanne], von = heute - tage + 1
    let w = b.werte(a, von: von, bis: heute), vor = b.werte(a, von: von - tage, bis: von - 1), Ø = schnitt(w), ØVor = vor.count >= 5 ? schnitt(vor) : nil
    let selten = a == .vo2 || a == .gewicht, glatt = Dictionary(uniqueKeysWithValues: geglaettet(w, tage: selten ? 21 : spanne == 2 ? 14 : 7).map { ($0.tag, $0.wert) })
    let stelle = wahl.map { von + $0 }, jetzt = stelle != nil ? stelle.flatMap { b.tage[$0].flatMap(a.wert) } : w.last?.wert, tagJetzt = stelle ?? w.last?.tag
    let bogen = duenner((von...heute).compactMap { glatt[$0] }, 30), spiel = (bogen.max() ?? 1) * (a == .gewicht ? 0.05 : 0.25)
    let d = Ø.flatMap { x in ØVor.map { x - $0 } }, urteil = d.map { a.heisst(abs($0) < a.spiel * 0.4 ? nil : $0 > 0) }, normal = Self.normal(a, b, von, heute)
    Unterseite(bild: Landschaft(licht: .nacht, zug: .ruhig(bogen, mindestens: spiel, bis: 0.86), kamm: 190, saat: Double(a.name.count) * 3, linie: bogen.count > 2), hoehe: 340) {
      Himmelwort(klein: a.name, unter: tagJetzt.map { $0 == heute ? "Heute" : tagText($0, "EEEE, d. MMMM") } ?? "", gross: jetzt.map(a.text) ?? "–", einheit: a.einheit, pt: 68)
    } inhalt: {
      Wahlreihe(namen: ["4 Wochen", "3 Monate", "1 Jahr"], wahl: Binding(get: { spanne }, set: { spanne = $0; wahl = nil }))
      Abschnitt {
        VStack(alignment: .leading, spacing: 14) {
          if let u = urteil, let d { Antwort(wort: u.wort, farbe: a.farbe(d, ab: a.spiel * 0.4) == Farbe.fg2 ? Farbe.fg : a.farbe(d, ab: 0), satz: a == .schlaf && abs(d) < a.spiel * 0.4 ? ((Ø ?? 0) >= 25200 ? "Im Schnitt über 7 Stunden, das passt" : "Im Schnitt unter 7 Stunden, mehr täte dir gut") : u.satz) }
          if let x = Ø, let y = ØVor, let d { VonBis(damals: a.text(y), jetzt: a.text(x), einheit: a.einheit, wann: ["4 Wochen davor", "3 Monate davor", "Jahr davor"][spanne], jetztName: "Schnitt", wandel: a.delta(d), farbe: a.farbe(d, ab: a.spiel * 0.4)) }
          else { Kennwert(zahl: Ø.map(a.text) ?? "–", einheit: a.einheit, schild: "Schnitt", pt: 38) }
          if a == .schlaf && spanne < 2 {
            Saeulen(werte: (von...heute).map { t in let g = b.tage[t]; return [g?.tief, g?.rem, g?.leicht].map { $0 ?? 0 } }, farben: SCHLAF.map(\.farbe), namen: tagAchse(von, heute), wahl: $wahl, marke: Ø).frame(height: 190)
            Schluessel(teile: SCHLAF.prefix(3).map { ($0.name, $0.farbe) } + [("Schnitt", Farbe.fg2)])
          } else {
            Diagramm(reihen: [Reihe(werte: b.reihe(a, von: von, bis: heute), farbe: Farbe.hell.opacity(0.42), breite: selten || spanne < 2 ? 1.8 : 1.3, punkte: true),
                              Reihe(werte: (von...heute).map { glatt[$0] }, farbe: Farbe.bernstein, breite: 2.4, flaeche: normal.isEmpty, bruecke: true)],
                     band: normal, unten: tagAchse(von, heute), stellen: a.stellen, zahl: a == .schlaf ? { stunden($0) } : nil, wahl: $wahl).frame(height: 200)
            Schluessel(teile: [("Tag", Farbe.hell.opacity(0.5)), ("Trend", Farbe.bernstein)] + (normal.isEmpty ? [] : [("Dein Üblich", Farbe.fg.opacity(0.25))]))
          }
        }
      }
      if a == .schlaf, let t = tagJetzt, let g = b.tage[t], g.schlaf != nil { Nacht(g: g, tag: t, heute: heute, pfeil: false) }
      if a == .schlaf, w.count >= 20 { wochentage(w) }
      if a != .vo2, a != .gewicht, let n = nachFahrten(b.werte(a, von: heute - 180, bis: heute), m.alle) {
        Abschnitt {
          VStack(alignment: .leading, spacing: 12) {
            let d = n.gefahren - n.frei, gleich = abs(d) < a.spiel * 0.3
            Kopf(text: "Was Fahrten ausmachen", rechts: "halbes Jahr")
            Text(gleich ? "Nach einer Fahrt ist es wie sonst" : "\(a == .schlaf ? "In der Nacht" : a == .stress || a == .schritte ? "Am Tag" : "Am Morgen") nach einer Fahrt \(d > 0 ? "höher" : "niedriger")").font(.manrope(15.5, .semibold)).foregroundStyle(gleich ? Farbe.fg2 : a.farbe(d, ab: 0))
            HStack { Kennwert(zahl: a.text(n.gefahren), einheit: a.einheit, schild: "einer Fahrt", pt: 28); Kennwert(zahl: a.text(n.frei), einheit: a.einheit, schild: "einem freien Tag", pt: 28); Kennwert(zahl: a.delta(n.gefahren - n.frei), einheit: "", schild: "Unterschied", farbe: a.farbe(n.gefahren - n.frei, ab: abs(n.frei) * 0.02), pt: a == .schlaf ? 20 : 28) }
          }
        }
      }
    }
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
    let je = (0..<7).map { d in schnitt(w.filter { wochentag($0.tag) == d }) }, da = je.compactMap { $0 }, lo = da.min() ?? 0, hi = da.max() ?? 1
    return Abschnitt {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "\(["Montags", "Dienstags", "Mittwochs", "Donnerstags", "Freitags", "Samstags", "Sonntags"][je.firstIndex { $0 == hi } ?? 6]) schläfst du am längsten")
        HStack(alignment: .bottom, spacing: 8) {
          ForEach(0..<7, id: \.self) { d in
            VStack(spacing: 5) {
              Text(je[d].map(a.text) ?? "–").font(.sora(a == .schritte ? 10 : 12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
              RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Farbe.hell.opacity(je[d] == hi ? 0.9 : 0.4)).frame(height: je[d].map { 14 + 50 * CGFloat(($0 - lo) / max(hi - lo, 0.001)) } ?? 3).frame(maxWidth: 24)
              Text(["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"][d]).font(.manrope(13, .bold)).foregroundStyle(Farbe.fg2)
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
    let heute = heuteTag(), b = m.koerper, v = formVerlauf(m.alle, heute: heute, tage: 42), form = Dictionary(uniqueKeysWithValues: v.map { ($0.tag, $0.form) })
    let von = heute - 27, reihe = (von...heute).map { bereitschaft(b.tage, heute: $0, form: form[$0])?.wert }, i = wahl.map { von + $0 } ?? heute
    let r = bereitschaft(b.tage, heute: i, form: form[i]), g = b.tage[i]
    let kamm: [Double] = { var l = reihe.compactMap { $0 }.first ?? 50; return reihe.map { l = $0 ?? l; return l } }()   // ein Tag ohne Messung nimmt den davor
    Unterseite(bild: Landschaft(licht: .nacht, zug: .aus(kamm, lo: 0, hi: 100, bis: 0.86, unten: 0.2, oben: 0.9), stelle: wahl.map { 0.86 * CGFloat($0) / 27 }, kamm: 200, saat: 25), hoehe: 440) {
      ZStack(alignment: .topTrailing) {
        Gestirn(wert: r?.wert, mond: true, gross: 118).padding(.top, -34)
        Himmelwort(klein: i == heute ? "Bereitschaft" : tagText(i, "EEEE, d. MMMM"), unter: r.map { grund($0) } ?? "", gross: r?.wort ?? "–", pt: 60).padding(.top, 64)
        GeometryReader { g in Color.clear.abfahren(28, $wahl, rechts: g.size.width * 0.14) }.frame(height: 190).padding(.horizontal, -RAND).frame(maxHeight: .infinity, alignment: .bottom)
      }
    } inhalt: {
      Abschnitt {
        VStack(alignment: .leading, spacing: 16) {
          Kopf(text: "Woraus")
          ForEach(Bereitschaft.Teil.allCases, id: \.self) { t in
            if let x = r?.teile[t] {
              NavigationLink(value: t == .hrv ? Wohin.mess(.hrv) : t == .schlaf ? .mess(.schlaf) : t == .puls ? .mess(.puls) : .belastung) {
                VStack(spacing: 7) {
                  HStack { Text(t.name).font(.manrope(15.5, .semibold)); Spacer(); Text(roh(t, g, form[i])).font(.sora(15, .semibold)).foregroundStyle(Farbe.fg2); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)) }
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
  private func grund(_ r: Bereitschaft) -> String {
    guard let x = r.teile.min(by: { $0.value < $1.value }), x.value < 70 else { return "Alles im grünen Bereich" }
    return "\(x.key.name) \(x.value < 45 ? "zieht dich runter" : "bremst etwas")"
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
      HStack { Text("Garmin").gross(30); Spacer(); Button { zu() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36).background(Ton.feld, in: Circle()) }.buttonStyle(Griff()) }
      schritt(1, "Schlüssel anlegen", "Bei Garmin anmelden, ein Jahr Laufzeit wählen") {
        Button { oeffne(GarminAbruf.schluesselSeite) } label: { HStack(spacing: 7) { Text("Garmin öffnen").font(.manrope(15.5, .bold)); Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold)) }.foregroundStyle(Ton.grund).padding(.horizontal, 20).padding(.vertical, 11).background(Farbe.fg, in: Capsule()) }.buttonStyle(Griff())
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
