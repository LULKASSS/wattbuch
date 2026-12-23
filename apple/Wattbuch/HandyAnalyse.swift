/* Analyse: alle Fahrten zusammen gelesen. Oben ein Zeitraum für alles darunter, dann Umfang, Belastung, Leistungskurve,
   Intensität, FTP, Bestwerte. Jede Kurve lässt sich abfahren, wo ein Pfeil steht, geht es hinein. Umfang und Intensität
   stehen in HandyUmfang.swift und HandyIntensitaet.swift. */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Spanne: Int, CaseIterable {
  case wochen6, monate3, jahr, alles
  var name: String { switch self { case .wochen6: "6 Wo"; case .monate3: "3 Mon"; case .jahr: "1 Jahr"; case .alles: "Alles" } }
  func tage(_ fahrten: [FahrtKurz], heute: Int) -> Int { switch self { case .wochen6: 42; case .monate3: 91; case .jahr: 365; case .alles: max(42, heute - (fahrten.map { tagVon($0) }.min() ?? heute) + 1) } }
}
struct SpannenWahl: View { @Binding var s: Spanne; var body: some View { Wahlreihe(namen: Spanne.allCases.map(\.name), wahl: Binding(get: { s.rawValue }, set: { s = Spanne(rawValue: $0) ?? .monate3 })) } }
let FITNESS = Farbe.hell, ERMUEDUNG = Ton.glut

struct AnalyseSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var mass = Mass.km
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), tage = s.tage(m.alle, heute: heute), b = UmfangBlick(m, s, mass, wahl, heute)
    Blatt(bild: b.bild, hoehe: 474) { UmfangOben(b: b, s: $s, wahl: $wahl, hinein: true).padding(.top, 4) } inhalt: {
      Massreihe(b: b, was: $mass)
      if !m.alle.isEmpty {
        BelastungKarte(tage: tage, pfeil: true).id(s)
        KurveKarte(tage: s == .alles ? nil : tage, spanne: s.name, pfeil: true)
        IntensitaetKarte(tage: tage)
        FtpKarte()
        BestwerteKarte()
        let ms = meilensteine(m.alle, hoechstens: 8)
        if !ms.isEmpty { VStack(alignment: .leading, spacing: 14) { Kopf(text: "Geschafft"); ForEach(ms) { x in NavigationLink(value: Wohin.fahrt(x.fahrt)) { MeilensteinZeile(x: x) }.buttonStyle(Griff()) } } }
      }
    }
  }
}
/* Überschrift, die auf Wunsch hineinführt */
struct KopfWeg: View {
  let text: String; var rechts: String? = nil; var farbe = Farbe.fg2; let wohin: Wohin?
  var body: some View { if let w = wohin { NavigationLink(value: w) { Kopf(text: text, rechts: rechts, farbe: farbe, pfeil: true).contentShape(Rectangle()) }.buttonStyle(Griff()) } else { Kopf(text: text, rechts: rechts, farbe: farbe) } }
}

/* ---------- Belastung: zuerst in einem Wort, wie man dasteht, dann Fitness und Ermüdung über die Zeit ---------- */
struct BelastungKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int; var pfeil = false
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), alle = formVerlauf(m.alle, heute: heute, tage: tage), st = max(1, alle.count / 370)
    let v = alle.enumerated().filter { (alle.count - 1 - $0.offset) % st == 0 }.map(\.element), i = min(wahl ?? v.count - 1, v.count - 1)
    if let t = v.indices.contains(i) ? v[i] : nil {
      Abschnitt {
        VStack(alignment: .leading, spacing: 16) {
          KopfWeg(text: pfeil ? "Belastung" : "Form", rechts: wahl == nil ? "Heute" : tagText(t.tag, st > 1 || tage > 300 ? "d. MMM yyyy" : "EE d. MMM"), farbe: wahl == nil ? Farbe.fg2 : Farbe.hell, wohin: pfeil ? .belastung : nil)
          if pfeil { VStack(alignment: .leading, spacing: 3) { Text(anfangGross(formWort(t.form))).gross(36).foregroundStyle(formFarbe(t.form)); Text(formRat(t.form)).font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg2) } }
          FormSkala(form: t.form)
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(t.fitness), einheit: "", schild: "Fitness · 6 Wochen", farbe: FITNESS, pt: 28)
            Kennwert(zahl: fmt(t.ermuedung), einheit: "", schild: "Ermüdung · 7 Tage", farbe: ERMUEDUNG, pt: 28)
          }
          Diagramm(reihen: [Reihe(werte: v.map(\.ermuedung), farbe: ERMUEDUNG.opacity(0.85), breite: 1.6), Reihe(werte: v.map(\.fitness), farbe: FITNESS, breite: 2.6, flaeche: true)], unten: tagAchse(v[0].tag, heute), lo: 0, wahl: $wahl).frame(height: 150)
        }
      }
    }
  }
}
func formRat(_ f: Double) -> String { f > 5 ? "Ausgeruht, heute geht viel" : f >= -10 ? "Training und Erholung im Gleichgewicht" : f >= -25 ? "Du legst gerade drauf" : "Zeit für ruhige Tage" }
/* Wo man zwischen müde und frisch steht; Form = Fitness − Ermüdung */
struct FormSkala: View {
  let form: Double
  private static let teile: [(name: String, von: Double, bis: Double, farbe: Color)] = [("Müde", -40, -25, Farbe.rot), ("Aufbau", -25, -10, Farbe.bernstein), ("Ausgeglichen", -10, 5, Farbe.hell), ("Frisch", 5, 20, Farbe.gut)]
  var body: some View {
    GeometryReader { g in
      let x = { (v: Double) -> CGFloat in g.size.width * CGFloat((min(max(v, -39), 19) + 40) / 60) }
      ForEach(Self.teile, id: \.name) { t in
        let an = form >= t.von && form < t.bis || (t.name == "Müde" && form < -40) || (t.name == "Frisch" && form >= 20), w = g.size.width / 4 - 3
        Capsule().fill(t.farbe.opacity(an ? 0.95 : 0.28)).frame(width: w, height: 8).position(x: g.size.width * CGFloat((t.von + t.bis) / 2 + 40) / 60, y: 10)
        Text(t.name).font(.manrope(12.5, an ? .bold : .semibold)).foregroundStyle(an ? Farbe.fg : Farbe.fg2.opacity(0.7)).fixedSize().position(x: g.size.width * CGFloat((t.von + t.bis) / 2 + 40) / 60, y: 29)
      }
      Circle().fill(Farbe.fg).frame(width: 16, height: 16).overlay(Circle().stroke(Ton.grund, lineWidth: 3)).position(x: x(form), y: 10)
    }.frame(height: 38).animation(.snappy(duration: 0.2), value: form)
  }
}
func anfangGross(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
func formFarbe(_ f: Double) -> Color { f > 5 ? Farbe.gut : f >= -25 ? Farbe.fg : Farbe.rot }
/* Die Form als Säulen um null: nach oben frisch, nach unten müde */
struct FormBalken: View {
  let v: [FormTag]; @Binding var wahl: Int?
  var body: some View {
    let hi = max(v.map(\.form).max() ?? 0, 5), lo = min(v.map(\.form).min() ?? 0, -10)
    Canvas { c, g in
      guard v.count > 1 else { return }
      let y0 = g.height * CGFloat(hi / (hi - lo)), f = g.width / CGFloat(v.count - 1), b = max(1, min(8, f * 0.62))
      for (i, t) in v.enumerated() {
        let y = g.height * CGFloat((hi - t.form) / (hi - lo)), x = f * CGFloat(i)
        c.fill(Path(roundedRect: CGRect(x: x - b / 2, y: min(y, y0), width: b, height: max(1, abs(y - y0))), cornerRadius: min(2, b / 2)), with: .color((t.form > 5 ? Farbe.gut : t.form >= -25 ? Farbe.fg2.opacity(0.65) : Farbe.rot).opacity(wahl == nil || wahl == i ? 1 : 0.45)))
      }
      var q = Path(); q.move(to: CGPoint(x: 0, y: y0)); q.addLine(to: CGPoint(x: g.width, y: y0)); c.stroke(q, with: .color(Farbe.fg.opacity(0.2)), lineWidth: 1)
    }
    .abfahren(v.count, $wahl)
  }
}
struct BelastungSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var tag: Int?
  @State private var formTag: Int?
  var body: some View {
    let heute = heuteTag(), lang = formVerlauf(m.alle, heute: heute, tage: 91), je = punkteJeTag(m.alle), v = formVerlauf(m.alle, heute: heute, tage: 9), r = rampe(v) ?? 0
    let neu = summe(m.alle, von: heute - 27, bis: heute), alt = summe(m.alle, von: heute - 55, bis: heute - 28)
    let f = formVerlauf(m.alle, heute: heute, tage: s.tage(m.alle, heute: heute)), jetzt = f.last?.form ?? 0
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: .ruhig(duenner(f.map(\.fitness), 30), mindestens: max(5, (f.map(\.fitness).max() ?? 0) * 0.35), bis: 0.86), kamm: 190, saat: 2), hoehe: 340) {
      Himmelwort(klein: "Belastung", unter: formRat(jetzt), gross: anfangGross(formWort(jetzt)))
    } inhalt: {
      SpannenWahl(s: $s)
      BelastungKarte(tage: s.tage(m.alle, heute: heute)).id(s)
      Abschnitt {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Fitness je Woche", rechts: r > 7 ? "zu schnell" : r > 1 ? "im Aufbau" : r >= -1 ? "gehalten" : "sinkt", farbe: r > 7 ? Farbe.rot : r > 1 ? Farbe.gut : Farbe.fg2)
          HStack { Kennwert(zahl: wandel(r, 1), einheit: "", schild: "letzte 7 Tage", farbe: r > 7 ? Farbe.rot : r > 1 ? Farbe.gut : Farbe.fg); Kennwert(zahl: fmt(v.suffix(7).reduce(0) { $0 + $1.punkte }), einheit: "", schild: "Punkte in 7 Tagen") }
        }
      }
      Abschnitt {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Form je Tag", rechts: formTag.map { "\(wandel(runde(lang[$0].form))) · \(tagText(lang[$0].tag, "d. MMM"))" } ?? "Fitness − Ermüdung", farbe: formTag == nil ? Farbe.fg2 : Farbe.hell)
          FormBalken(v: lang, wahl: $formTag).frame(height: 90); AchseText(texte: tagAchse(lang.first?.tag ?? heute, heute))
        }
      }
      Abschnitt {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "So liest du es")
          ForEach([("Punkte", "Eine Stunde an der FTP gibt 100", Farbe.fg), ("Fitness", "Was du dir in sechs Wochen aufgebaut hast", FITNESS), ("Ermüdung", "Was die letzten sieben Tage gekostet haben", ERMUEDUNG), ("Form", "Der Unterschied: über 5 frisch, unter −25 müde", Farbe.gut)], id: \.0) { x in
            VStack(alignment: .leading, spacing: 1) { Text(x.0).font(.manrope(15.5, .bold)).foregroundStyle(x.2); Text(x.1).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      KalenderKarte(je: je, heute: heute, wahl: $tag)
      Abschnitt { VStack(alignment: .leading, spacing: 14) { Kopf(text: "Vier Wochen gegen die vier davor"); Vergleich(neu: neu, alt: alt) } }
    }
  }
}
func punkteJeTag(_ f: [FahrtKurz]) -> [Int: Double] { f.reduce(into: [:]) { $0[tagVon($1), default: 0] += $1.tss } }
struct KalenderKarte: View {
  let je: [Int: Double], heute: Int; @Binding var wahl: Int?
  var body: some View {
    Abschnitt {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Tag für Tag", rechts: wahl.map { "\(tagText($0, "EE d. MMM")) · \(je[$0].map { "\(fmt($0)) Punkte" } ?? "frei")" } ?? "halbes Jahr", farbe: wahl == nil ? Farbe.fg2 : Farbe.hell)
        Kalenderbild(je: je, heute: heute, wahl: $wahl)
        HStack(spacing: 5) { Text("weniger"); ForEach(Kalenderbild.stufen.indices, id: \.self) { i in RoundedRectangle(cornerRadius: 2.5).fill(Kalenderbild.stufen[i]).frame(width: 11, height: 11) }; Text("mehr") }.font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.7))
      }
    }
  }
}
struct Vergleich: View {
  let neu: Summe, alt: Summe
  var body: some View {
    LazyVGrid(columns: [GridItem(), GridItem()], spacing: 14) {
      feld("Strecke", fmt(neu.km), "km", neu.km, alt.km); feld("Im Sattel", stunden(neu.sek), "h", neu.sek, alt.sek)
      feld("Höhe", fmt(neu.hm), "Hm", neu.hm, alt.hm); feld("Punkte", fmt(neu.punkte), "", neu.punkte, alt.punkte)
    }
  }
  private func feld(_ n: String, _ z: String, _ e: String, _ a: Double, _ b: Double) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Kennwert(zahl: z, einheit: e, schild: n, pt: 28)
      Text(b > 0 ? "\(wandel(runde((a / b - 1) * 100))) %" : a > 0 ? "neu" : "–").font(.manrope(13, .bold)).foregroundStyle(a > b * 1.02 ? Farbe.gut : Farbe.fg2)
    }
  }
}

/* ---------- Leistungskurve ---------- */
struct KurveKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int?; let spanne: String; var pfeil = false
  @State private var wahl = 4
  var body: some View {
    let heute = heuteTag(), jung = leistungskurve(m.alle, ab: tage.map { heute - $0 + 1 }), alle = leistungskurve(m.alle)
    if alle.compactMap({ $0 }).count >= 3 {
      let i = min(max(wahl, 0), DAUERN.count - 1), kilo = max(m.werte.weight, 1)
      Abschnitt {
        VStack(alignment: .leading, spacing: 14) {
          KopfWeg(text: "Leistungskurve", rechts: spanne, farbe: Farbe.fg2, wohin: pfeil ? .kurve : nil)
          HStack(alignment: .top) {
            Kennwert(zahl: jung[i].map { fmt($0) } ?? "–", einheit: "W", schild: "\(dauerText(DAUERN[i])) am Stück", farbe: tage != nil && jung[i] != nil && jung[i] == alle[i] ? Farbe.gut : Farbe.fg, pt: 40)
            Kennwert(zahl: jung[i].map { fmt($0 / kilo, 1) } ?? "–", einheit: "W/kg", schild: "Je Kilo", pt: 24)
            if tage != nil { Kennwert(zahl: alle[i].map { fmt($0) } ?? "–", einheit: "W", schild: "Bestwert", pt: 24) }
          }
          LeistungBild(jung: jung, alle: tage == nil ? [] : alle, modell: pfeil ? nil : kritisch(jung), wahl: $wahl).frame(height: 190)
          Schluessel(teile: [(spanne, Farbe.bernstein)] + (tage == nil ? [] : [("Bestwert", Farbe.hell.opacity(0.5))]) + (pfeil || kritisch(jung) == nil ? [] : [("Modell", Farbe.kuehl)]))
        }
      }
    }
  }
}
/* Die Kurve über der Dauer (logarithmisch): kräftig der Zeitraum, blass das Beste überhaupt, dünn das Modell */
struct LeistungBild: View {
  let jung: [Double?], alle: [Double?]; var modell: Kritisch?; @Binding var wahl: Int
  var body: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height - 20, lo0 = log(Double(DAUERN.first!)), sp = log(Double(DAUERN.last!)) - lo0
      let da = (alle + jung).compactMap { $0 }, hi = (da.max() ?? 1) * 1.06, lo = (da.min() ?? 0) * 0.8
      let xs = { (s: Double) -> CGFloat in 8 + (w - 16) * CGFloat((log(s) - lo0) / sp) }
      let x = { (i: Int) -> CGFloat in xs(Double(DAUERN[i])) }
      let y = { (v: Double) -> CGFloat in h * (1 - CGFloat((v - lo) / max(hi - lo, 1))) }
      let naechste = { (p: CGFloat) -> Int in DAUERN.indices.min { abs(x($0) - p) < abs(x($1) - p) } ?? wahl }
      ZStack(alignment: .topLeading) {
        Canvas { c, _ in
          func linie(_ k: [Double?]) -> Path { var l = Path(), an = false; for i in k.indices { guard let v = k[i] else { an = false; continue }; let q = CGPoint(x: x(i), y: y(v)); if an { l.addLine(to: q) } else { l.move(to: q); an = true } }; return l }
          for v in raster(lo, hi) where y(v) > 8 && y(v) < h - 2 {
            var q = Path(); q.move(to: CGPoint(x: 0, y: y(v))); q.addLine(to: CGPoint(x: w, y: y(v))); c.stroke(q, with: .color(Farbe.fg.opacity(0.07)), lineWidth: 1)
          }
          var senk = Path(); senk.move(to: CGPoint(x: x(wahl), y: 0)); senk.addLine(to: CGPoint(x: x(wahl), y: h)); c.stroke(senk, with: .color(Farbe.fg.opacity(0.4)), lineWidth: 1)
          var f = linie(jung); let da = jung.indices.filter { jung[$0] != nil }
          if let a = da.first, let b = da.last, b - a == da.count - 1 { f.addLine(to: CGPoint(x: x(b), y: h)); f.addLine(to: CGPoint(x: x(a), y: h)); f.closeSubpath(); c.fill(f, with: .linearGradient(Gradient(colors: [Farbe.bernstein.opacity(0.24), Farbe.bernstein.opacity(0.02)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h))) }
          c.stroke(linie(alle), with: .color(Farbe.hell.opacity(0.5)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round, dash: [5, 4]))
          if let m = modell {
            var l = Path(); for k in 0...60 { let s = exp(log(120.0) + (log(3600.0) - log(120.0)) * Double(k) / 60), q = CGPoint(x: xs(s), y: y(m.watt(s))); if k == 0 { l.move(to: q) } else { l.addLine(to: q) } }
            c.stroke(l, with: .color(Farbe.kuehl.opacity(0.85)), lineWidth: 1.4)
          }
          c.stroke(linie(jung), with: .color(Farbe.bernstein), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
          for i in jung.indices { if let v = jung[i] { let gleich = !alle.isEmpty && v == alle[i], r: CGFloat = i == wahl ? 5.5 : 3.4; c.fill(Path(ellipseIn: CGRect(x: x(i) - r - 1.5, y: y(v) - r - 1.5, width: 2 * r + 3, height: 2 * r + 3)), with: .color(Ton.grund)); c.fill(Path(ellipseIn: CGRect(x: x(i) - r, y: y(v) - r, width: 2 * r, height: 2 * r)), with: .color(gleich ? Farbe.gut : Farbe.bernstein)) } }
          for v in raster(lo, hi) where y(v) > 14 && y(v) < h - 2 { rasterZahl(c, fmt(v), y(v)) }
        }
        ForEach([0, 2, 4, 6, 7], id: \.self) { i in
          Text(dauerText(DAUERN[i])).font(.manrope(12, .semibold)).foregroundStyle(i == wahl ? Farbe.fg : Farbe.fg2.opacity(0.7)).fixedSize().position(x: min(max(x(i), 14), w - 12), y: h + 11)
        }
        Color.clear.contentShape(Rectangle()).gesture(Wischer { p in if let p { wahl = naechste(p) } }).onTapGesture { p in wahl = naechste(p.x) }
      }
      .sensoryFeedback(.selection, trigger: wahl)
    }
  }
}
struct KurveSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var watt = 0.0
  var body: some View {
    let heute = heuteTag(), ab = s == .alles ? Int.min : heute - s.tage(m.alle, heute: heute) + 1, kilo = max(m.werte.weight, 1)
    let im = m.alle.filter { tagVon($0) >= ab }, jung = leistungskurve(im), alle = leistungskurve(m.alle)
    let typ = fahrertyp(jung, ftp: m.werte.ftp) ?? fahrertyp(alle, ftp: m.werte.ftp), k = kritisch(jung)
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: kamm(jung), hitze: [1, 0.85, 0.7, 0.55, 0.4], kamm: 224, saat: 8), hoehe: 370) {
      Himmelwort(klein: typ == nil ? "" : "Fahrertyp", gross: typ?.name ?? "Leistungskurve")
    } inhalt: {
      SpannenWahl(s: $s)
      if let typ, typ.staerke != nil || typ.luecke != nil {
        Abschnitt { HStack(alignment: .top) {
          if let x = typ.staerke { Kennwert(zahl: x.name, einheit: x.spanne, schild: "Stärke", farbe: Farbe.gut, pt: 22) }
          if let x = typ.luecke { Kennwert(zahl: x.name, einheit: x.spanne, schild: "Luft nach oben", farbe: Farbe.bernstein, pt: 22) }
        } }
      }
      KurveKarte(tage: s == .alles ? nil : s.tage(m.alle, heute: heute), spanne: s.name)
      if let k {
        let w = watt == 0 ? w5(k.cp * 1.15) : watt
        Abschnitt {
          VStack(alignment: .leading, spacing: 16) {
            Kopf(text: "Wie lange hältst du …")
            HStack {
              Stufen(zahl: fmt(w), einheit: "W") { watt = min(1200, max(w5(k.cp) + 5, w + $0 * 5)) }
              Spacer()
              VStack(alignment: .trailing, spacing: 1) { Text("hältst du etwa").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2); Text(k.dauer(w).map { $0 > 5400 ? "lange" : zeit($0) } ?? "lange").gross(30).foregroundStyle(Farbe.bernstein) }
            }
            Trenner()
            HStack(alignment: .top) { Kennwert(zahl: fmt(k.cp), einheit: "W", schild: "Fast endlos"); Kennwert(zahl: fmt(k.cp / kilo, 1), einheit: "W/kg", schild: "Je Kilo"); Kennwert(zahl: fmt(k.wStrich / 1000, 1), einheit: "kJ", schild: "Tank darüber") }
          }
        }
      }
      Abschnitt {
        VStack(spacing: 0) {
          HStack { Text("Bestwerte").font(.sora(21, .semibold)).tracking(-0.5).foregroundStyle(Farbe.fg); Spacer(); Text("W").frame(width: 56, alignment: .trailing); Text("W/kg").frame(width: 54, alignment: .trailing); Color.clear.frame(width: 14, height: 1) }.font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2).padding(.bottom, 6)
          if let f = im.filter({ ($0.spitze ?? 0) > 0 && $0.spitze! < 2500 }).max(by: { $0.spitze! < $1.spitze! }), let v = f.spitze {
            zeile("1 s", f, v, kilo, v >= m.alle.compactMap(\.spitze).filter { $0 < 2500 }.max() ?? v); Trenner()
          }
          ForEach(DAUERN.indices, id: \.self) { i in
            if let v = jung[i], let f = im.first(where: { $0.bestes.indices.contains(i) && $0.bestes[i] == v }) {
              if i > 0 { Trenner() }
              zeile(dauerText(DAUERN[i]), f, v, kilo, v == alle[i])
            }
          }
        }
      }
    }
  }
  /* Die Kurve als Abfahrt: links die kurzen harten Stücke, rechts die Stunde */
  private func kamm(_ k: [Double?]) -> Zug {
    let da = DAUERN.indices.compactMap { i in k[i].map { (log(Double(DAUERN[i])), $0) } }; guard da.count > 2, let hi = da.map(\.1).max(), let lo = da.map(\.1).min() else { return .huegel(8) }
    return Zug(da.map { CGPoint(x: (($0.0 - da[0].0) / (da[da.count - 1].0 - da[0].0)) * 0.94, y: 0.30 + 0.62 * ($0.1 - lo) / max(hi - lo, 1)) })
  }
  private func zeile(_ d: String, _ f: FahrtKurz, _ v: Double, _ kilo: Double, _ bestwert: Bool) -> some View {
    NavigationLink(value: Wohin.fahrt(f.id)) {
      HStack {
        Text(d).font(.manrope(15.5, .bold)).frame(width: 60, alignment: .leading)
        Text(wann(f.start)).font(.manrope(13)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 4)
        Text(fmt(v)).font(.sora(17, .semibold)).foregroundStyle(bestwert ? Farbe.gut : Farbe.fg).frame(width: 56, alignment: .trailing)
        Text(fmt(v / kilo, 1)).font(.sora(14, .semibold)).foregroundStyle(Farbe.fg2).frame(width: 54, alignment: .trailing)
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)).frame(width: 14, alignment: .trailing)
      }.padding(.vertical, 11).contentShape(Rectangle())
    }.buttonStyle(Griff())
  }
}

/* ---------- FTP und Bestwerte ---------- */
struct FtpKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    Abschnitt {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text("FTP").font(.sora(21, .semibold)); Spacer()
        Text(fmt(m.werte.ftp)).gross(26); Text("W").font(.manrope(13)).foregroundStyle(Farbe.fg2)
        Text(fmt(m.werte.ftp / max(m.werte.weight, 1), 2)).gross(26).padding(.leading, 14); Text("W/kg").font(.manrope(13)).foregroundStyle(Farbe.fg2)
      }
    }
  }
}
struct BestwerteKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let beste = bestwerte(m.alle)
    if !beste.isEmpty {
      Abschnitt {
        VStack(spacing: 12) {
          Kopf(text: "Bestwerte")
          ForEach(beste, id: \.name) { b in
            HStack(alignment: .firstTextBaseline) {
              VStack(alignment: .leading, spacing: 1) { Text(b.name).font(.manrope(15, .semibold)); Text(wann(b.start)).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }
              Spacer()
              Text(b.art == .zeit ? zeit(b.wert) : fmt(b.wert, b.art == .km || b.art == .kmh ? 1 : 0)).gross(22)
              Text(b.art == .km ? "km" : b.art == .kmh ? "km/h" : b.art == .watt ? "W" : b.art == .hm ? "Hm" : "").font(.manrope(13)).foregroundStyle(Farbe.fg2)
            }
          }
        }
      }
    }
  }
}
#endif
