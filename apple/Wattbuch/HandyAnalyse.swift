/* Analyse: alle Fahrten zusammen gelesen. Oben ein Zeitraum für alles darunter, dann Belastung, Leistungskurve,
   Intensität, Effizienz, Umfang, FTP, Bestwerte. Jede Kurve lässt sich abfahren, wo ein Pfeil steht, geht es hinein. */
#if os(iOS)
import SwiftUI
import WattbuchKern

enum Spanne: Int, CaseIterable {
  case wochen6, monate3, jahr, alles
  var name: String { switch self { case .wochen6: "6 Wo"; case .monate3: "3 Mon"; case .jahr: "1 Jahr"; case .alles: "Alles" } }
  func tage(_ fahrten: [FahrtKurz], heute: Int) -> Int { switch self { case .wochen6: 42; case .monate3: 91; case .jahr: 365; case .alles: max(42, heute - (fahrten.map { tagVon($0) }.min() ?? heute) + 1) } }
}
struct SpannenWahl: View { @Binding var s: Spanne; var body: some View { Wahlreihe(namen: Spanne.allCases.map(\.name), wahl: Binding(get: { s.rawValue }, set: { s = Spanne(rawValue: $0) ?? .monate3 })) } }
/* locker, mittel, hart: eine Leiter von dunkel nach hell */
let INTENSITAET: [(name: String, farbe: Color)] = [("Locker", Color(red: 0.56, green: 0.25, blue: 0.38)), ("Mittel", Color(red: 0.87, green: 0.39, blue: 0.27)), ("Hart", Color(red: 0.97, green: 0.79, blue: 0.50))]
let FITNESS = Farbe.hell, ERMUEDUNG = Ton.glut

struct AnalyseSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  var body: some View {
    let heute = heuteTag(), tage = s.tage(m.alle, heute: heute)
    VStack(spacing: 14) {
      Titel(text: "Analyse")
      if m.alle.isEmpty { Text("Noch keine Fahrt").font(.manrope(16)).foregroundStyle(Farbe.fg2).padding(.top, 40) }
      else {
        SpannenWahl(s: $s)
        BelastungKarte(tage: tage, pfeil: true).id(s)
        KurveKarte(tage: s == .alles ? nil : tage, spanne: s.name, pfeil: true)
        IntensitaetKarte(wochen: min(104, max(6, (tage + 6) / 7))).id(s)
        EffizienzKarte(tage: tage, pfeil: true).id(s)
        UmfangKarte(s: s).id(s)
        FtpKarte()
        BestwerteKarte()
        let ms = meilensteine(m.alle, hoechstens: 8)
        if !ms.isEmpty { Karte { VStack(alignment: .leading, spacing: 12) { Kopf(text: "Geschafft"); ForEach(ms) { x in NavigationLink(value: Wohin.fahrt(x.fahrt)) { MeilensteinZeile(x: x) }.buttonStyle(.plain) } } } }
      }
    }
  }
}
/* Kopf einer Karte, der auf Wunsch hineinführt */
struct KopfWeg: View {
  let text: String; var rechts: String? = nil; var farbe = Farbe.fg2; let wohin: Wohin?
  var body: some View { if let w = wohin { NavigationLink(value: w) { Kopf(text: text, rechts: rechts, farbe: farbe, pfeil: true).contentShape(Rectangle()) }.buttonStyle(.plain) } else { Kopf(text: text, rechts: rechts, farbe: farbe) } }
}

/* ---------- Belastung: Fitness, Ermüdung, darunter die Form ---------- */
struct BelastungKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int; var pfeil = false
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), alle = formVerlauf(m.alle, heute: heute, tage: tage), st = max(1, alle.count / 370)
    let v = alle.enumerated().filter { (alle.count - 1 - $0.offset) % st == 0 }.map(\.element), i = min(wahl ?? v.count - 1, v.count - 1)
    if let t = v.indices.contains(i) ? v[i] : nil {
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          KopfWeg(text: "Belastung", rechts: wahl == nil ? "Heute" : tagText(t.tag, st > 1 || tage > 300 ? "d. MMM yyyy" : "EE d. MMM"), farbe: wahl == nil ? Farbe.fg2 : Farbe.hell, wohin: pfeil ? .belastung : nil)
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(t.fitness), einheit: "", schild: "Fitness", pt: 40)
            Kennwert(zahl: fmt(t.ermuedung), einheit: "", schild: "Ermüdung", pt: 24)
            Kennwert(zahl: wandel(runde(t.form)), einheit: "", schild: anfangGross(formWort(t.form)), farbe: formFarbe(t.form), pt: 24)
          }
          Diagramm(reihen: [Reihe(werte: v.map(\.ermuedung), farbe: ERMUEDUNG.opacity(0.85), breite: 1.6), Reihe(werte: v.map(\.fitness), farbe: FITNESS, breite: 2.6, flaeche: true)], lo: 0, wahl: $wahl).frame(height: 160)
          FormBalken(v: v, wahl: $wahl).frame(height: 56)
          AchseText(texte: tagAchse(v[0].tag, heute))
          Schluessel(teile: [("Fitness", FITNESS), ("Ermüdung", ERMUEDUNG), ("Form", Farbe.fg2)])
        }
      }
    }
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
  var body: some View {
    let heute = heuteTag(), je = punkteJeTag(m.alle), v = formVerlauf(m.alle, heute: heute, tage: 9), r = rampe(v) ?? 0
    let neu = summe(m.alle, von: heute - 27, bis: heute), alt = summe(m.alle, von: heute - 55, bis: heute - 28)
    Unterseite(himmel: true) {
      VStack(alignment: .leading, spacing: 2) { Text("Belastung").schild(11); Text(anfangGross(formWort(v.last?.form ?? 0))).gross(40) }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 10)
      SpannenWahl(s: $s)
      BelastungKarte(tage: s.tage(m.alle, heute: heute)).id(s)
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Fitness je Woche", rechts: r > 7 ? "zu schnell" : r > 1 ? "im Aufbau" : r >= -1 ? "gehalten" : "sinkt", farbe: r > 7 ? Farbe.rot : r > 1 ? Farbe.gut : Farbe.fg2)
          HStack { Kennwert(zahl: wandel(r, 1), einheit: "", schild: "letzte 7 Tage", farbe: r > 7 ? Farbe.rot : r > 1 ? Farbe.gut : Farbe.fg); Kennwert(zahl: fmt(v.suffix(7).reduce(0) { $0 + $1.punkte }), einheit: "", schild: "Punkte in 7 Tagen") }
        }
      }
      KalenderKarte(je: je, heute: heute, wahl: $tag)
      Karte { VStack(alignment: .leading, spacing: 14) { Kopf(text: "Vier Wochen gegen die vier davor"); Vergleich(neu: neu, alt: alt) } }
    }
  }
}
func punkteJeTag(_ f: [FahrtKurz]) -> [Int: Double] { f.reduce(into: [:]) { $0[tagVon($1), default: 0] += $1.tss } }
struct KalenderKarte: View {
  let je: [Int: Double], heute: Int; @Binding var wahl: Int?
  var body: some View {
    Karte {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Tag für Tag", rechts: wahl.map { "\(tagText($0, "EE d. MMM")) · \(je[$0].map { "\(fmt($0)) Punkte" } ?? "frei")" } ?? "halbes Jahr", farbe: wahl == nil ? Farbe.fg2 : Farbe.hell)
        Kalenderbild(je: je, heute: heute, wahl: $wahl)
        HStack(spacing: 5) { Text("weniger"); ForEach(Kalenderbild.stufen.indices, id: \.self) { i in RoundedRectangle(cornerRadius: 2.5).fill(Kalenderbild.stufen[i]).frame(width: 11, height: 11) }; Text("mehr") }.font(.manrope(10.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.7))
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
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          KopfWeg(text: "Leistungskurve", rechts: dauerText(DAUERN[i]), farbe: Farbe.hell, wohin: pfeil ? .kurve : nil)
          HStack(alignment: .top) {
            Kennwert(zahl: jung[i].map { fmt($0) } ?? "–", einheit: "W", schild: spanne, farbe: tage != nil && jung[i] != nil && jung[i] == alle[i] ? Farbe.gut : Farbe.fg, pt: 40)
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
      let w = g.size.width, h = g.size.height - 18, lo0 = log(Double(DAUERN.first!)), sp = log(Double(DAUERN.last!)) - lo0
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
          for i in jung.indices { if let v = jung[i] { let gleich = !alle.isEmpty && v == alle[i], r: CGFloat = i == wahl ? 5.5 : 3.4; c.fill(Path(ellipseIn: CGRect(x: x(i) - r - 1.5, y: y(v) - r - 1.5, width: 2 * r + 3, height: 2 * r + 3)), with: .color(Ton.karte)); c.fill(Path(ellipseIn: CGRect(x: x(i) - r, y: y(v) - r, width: 2 * r, height: 2 * r)), with: .color(gleich ? Farbe.gut : Farbe.bernstein)) } }
          for v in raster(lo, hi) where y(v) > 14 && y(v) < h - 2 { rasterZahl(c, fmt(v), y(v)) }
        }
        ForEach([0, 2, 4, 6, 7], id: \.self) { i in
          Text(dauerText(DAUERN[i])).font(.manrope(10.5, .semibold)).foregroundStyle(i == wahl ? Farbe.fg : Farbe.fg2.opacity(0.7)).fixedSize().position(x: min(max(x(i), 14), w - 12), y: h + 11)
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
    Unterseite(himmel: true) {
      VStack(alignment: .leading, spacing: 2) { Text(typ == nil ? "Leistung" : "Fahrertyp").schild(11); Text(typ?.name ?? "Leistungskurve").gross(40).lineLimit(1).minimumScaleFactor(0.6) }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 10)
      SpannenWahl(s: $s)
      if let typ, typ.staerke != nil || typ.luecke != nil {
        Karte { HStack(alignment: .top) {
          if let x = typ.staerke { Kennwert(zahl: x.name, einheit: x.spanne, schild: "Stärke", farbe: Farbe.gut, pt: 22) }
          if let x = typ.luecke { Kennwert(zahl: x.name, einheit: x.spanne, schild: "Luft nach oben", farbe: Farbe.bernstein, pt: 22) }
        } }
      }
      KurveKarte(tage: s == .alles ? nil : s.tage(m.alle, heute: heute), spanne: s.name)
      if let k {
        let w = watt == 0 ? w5(k.cp * 1.15) : watt
        Karte {
          VStack(alignment: .leading, spacing: 16) {
            Kopf(text: "Modell aus 2 bis 20 min")
            HStack(alignment: .top) { Kennwert(zahl: fmt(k.cp), einheit: "W", schild: "Dauerleistung"); Kennwert(zahl: fmt(k.cp / kilo, 1), einheit: "W/kg", schild: "Je Kilo"); Kennwert(zahl: fmt(k.wStrich / 1000, 1), einheit: "kJ", schild: "Reserve darüber") }
            Trenner()
            HStack {
              Stufen(zahl: fmt(w), einheit: "W") { watt = min(1200, max(w5(k.cp) + 5, w + $0 * 5)) }
              Spacer()
              VStack(alignment: .trailing, spacing: 1) { Text("hältst du etwa").font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2); Text(k.dauer(w).map { $0 > 5400 ? "lange" : zeit($0) } ?? "lange").gross(30).foregroundStyle(Farbe.bernstein) }
            }
          }
        }
      }
      Karte {
        VStack(spacing: 0) {
          HStack { Text("Bestwerte").schild(10.5); Spacer(); Text("W").frame(width: 56, alignment: .trailing); Text("W/kg").frame(width: 54, alignment: .trailing); Color.clear.frame(width: 14, height: 1) }.font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2).padding(.bottom, 6)
          ForEach(DAUERN.indices, id: \.self) { i in
            if let v = jung[i], let f = im.first(where: { $0.bestes.indices.contains(i) && $0.bestes[i] == v }) {
              if i > 0 { Trenner() }
              NavigationLink(value: Wohin.fahrt(f.id)) {
                HStack {
                  Text(dauerText(DAUERN[i])).font(.manrope(15.5, .bold)).frame(width: 60, alignment: .leading)
                  Text(wann(f.start)).font(.manrope(13)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 4)
                  Text(fmt(v)).font(.sora(17, .semibold)).foregroundStyle(v == alle[i] ? Farbe.gut : Farbe.fg).frame(width: 56, alignment: .trailing)
                  Text(fmt(v / kilo, 1)).font(.sora(14, .semibold)).foregroundStyle(Farbe.fg2).frame(width: 54, alignment: .trailing)
                  Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)).frame(width: 14, alignment: .trailing)
                }.padding(.vertical, 11).contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }
        }
      }
    }
  }
}

/* ---------- Intensität ---------- */
struct IntensitaetKarte: View {
  @Environment(Modell.self) private var m
  let wochen: Int
  @State private var wahl: Int?
  var body: some View {
    let v = zonenWochen(m.alle, heute: heuteTag(), n: wochen), x = wahl.map { v[min($0, v.count - 1)] }
    let t = x.map { [$0.locker, $0.mittel, $0.hart] } ?? v.reduce([0, 0, 0]) { [$0[0] + $1.locker, $0[1] + $1.mittel, $0[2] + $1.hart] }, s = t.reduce(0, +)
    if v.contains(where: { $0.summe > 0 }) {
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Intensität", rechts: x.map { "Woche ab \(tagText($0.mo, "d. MMM"))" } ?? "je Woche", farbe: x == nil ? Farbe.fg2 : Farbe.hell)
          HStack(alignment: .top) {
            ForEach(0..<3, id: \.self) { i in
              VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) { Circle().fill(INTENSITAET[i].farbe).frame(width: 8, height: 8); Text(INTENSITAET[i].name).font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2) }
                HStack(alignment: .firstTextBaseline, spacing: 3) { Text(s > 0 ? fmt(t[i] / s * 100) : "–").gross(28); Text("%").font(.manrope(12)).foregroundStyle(Farbe.fg2) }
                Text("\(stunden(t[i])) h").font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2)
              }.frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          Saeulen(werte: v.map { [$0.locker, $0.mittel, $0.hart] }, farben: INTENSITAET.map(\.farbe), namen: tagAchse(v[0].mo, heuteTag()), wahl: $wahl).frame(height: 130)
        }
      }
    }
  }
}

/* ---------- Effizienz: Watt je Herzschlag ---------- */
struct EffizienzKarte: View {
  @Environment(Modell.self) private var m
  let tage: Int; var pfeil = false
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), von = heute - tage + 1, st = max(1, tage / 180)
    let e = m.alle.compactMap { f -> Tageswert? in let t = tagVon(f); return t >= von ? effizienz(f).map { Tageswert(tag: t, wert: $0) } : nil }.sorted { $0.tag < $1.tag }
    if e.count >= 4 {
      let n = (tage + st - 1) / st, feld = { (t: Int) in min(n - 1, (t - von) / st) }
      let punkte = Dictionary(grouping: e) { feld($0.tag) }.mapValues { w in w.reduce(0) { $0 + $1.wert } / Double(w.count) }
      let trend = geglaettet(e, tage: 28).reduce(into: [Int: Double]()) { $0[feld($1.tag)] = $1.wert }
      let i = wahl.flatMap { w in punkte.keys.min { abs($0 - w) < abs($1 - w) } }, d = effizienzTrend(m.alle, heute: heute)
      Karte {
        VStack(alignment: .leading, spacing: 14) {
          KopfWeg(text: "Watt je Herzschlag", rechts: i.map { tagText(von + $0 * st, "d. MMM") }, farbe: Farbe.hell, wohin: pfeil ? .effizienz : nil)
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(i.flatMap { punkte[$0] } ?? trend.max { $0.key < $1.key }?.value ?? e.last!.wert, 2), einheit: "", schild: i == nil ? "Vier Wochen" : "An dem Tag", pt: 40)
            if let d { Kennwert(zahl: wandel(d, 1), einheit: "%", schild: "gegen davor", farbe: d >= 1 ? Farbe.gut : d <= -3 ? Farbe.bernstein : Farbe.fg, pt: 24) }
          }
          Diagramm(reihen: [Reihe(werte: (0..<n).map { punkte[$0] }, farbe: Farbe.hell.opacity(0.5), breite: 2.2, punkte: true), Reihe(werte: (0..<n).map { trend[$0] }, farbe: Farbe.bernstein, breite: 2.4, bruecke: true)], unten: tagAchse(von, heute), stellen: 2, wahl: Binding(get: { i }, set: { wahl = $0 })).frame(height: 130)
          Schluessel(teile: [("Fahrt", Farbe.hell.opacity(0.5)), ("Trend", Farbe.bernstein)])
        }
      }
    }
  }
}
struct EffizienzSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.jahr
  var body: some View {
    let heute = heuteTag(), mit = m.alle.filter { effizienz($0) != nil }, oben = mit.compactMap(effizienz).max() ?? 1
    Unterseite(himmel: true) {
      VStack(alignment: .leading, spacing: 2) { Text("Ausdauer").schild(11); Text("Effizienz").gross(40) }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 10)
      SpannenWahl(s: $s)
      EffizienzKarte(tage: s.tage(m.alle, heute: heute)).id(s)
      if !mit.isEmpty {
        Karte {
          VStack(alignment: .leading, spacing: 12) {
            Kopf(text: "Fahrten")
            ForEach(mit.prefix(20)) { f in
              NavigationLink(value: Wohin.fahrt(f.id)) {
                VStack(spacing: 6) {
                  HStack { Text(wann(f.start)).font(.manrope(14.5, .semibold)); Spacer(); Text("\(fmt(f.np ?? 0)) W · \(fmt(f.hr ?? 0))/min").font(.manrope(13)).foregroundStyle(Farbe.fg2); Text(fmt(effizienz(f) ?? 0, 2)).font(.sora(16, .semibold)).frame(width: 52, alignment: .trailing) }
                  Bahnbalken(anteil: (effizienz(f) ?? 0) / oben, farbe: Farbe.bernstein.opacity(0.8), hoehe: 5)
                }.contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }
        }
      }
    }
  }
}

/* ---------- Umfang ---------- */
struct UmfangKarte: View {
  @Environment(Modell.self) private var m
  let s: Spanne
  @State private var wahl: Int?
  @State private var was = 0
  var body: some View {
    let heute = heuteTag(), jahre = 1 + (Int(tagText(heute, "yyyy")) ?? 0) - (m.alle.map(\.start).min().flatMap { Int($0.prefix(4)) } ?? 0)
    let art: ZeitArt = s == .alles && jahre > 2 ? .jahr : s == .alles || s == .jahr ? .monat : .woche   // „Alles“ erst ab drei Jahren in Jahren
    let n = s == .wochen6 ? 6 : s == .monate3 ? 13 : art == .monat ? (s == .jahr || jahre < 2 ? 12 : 24) : min(12, jahre)
    let z = zeitraeume(m.alle, art, heute: heute, n: n), i = min(max(wahl ?? z.count - 1, 0), z.count - 1), w = z[i]
    let reihe = z.map { was == 0 ? $0.km : was == 1 ? $0.sek : $0.hm }
    Karte {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Umfang", rechts: "\(w.name) · \(w.n == 1 ? "1 Fahrt" : "\(w.n) Fahrten")", farbe: Farbe.hell)
        HStack(alignment: .top) {
          knopf(0) { Kennwert(zahl: fmt(w.km), einheit: "km", schild: "Strecke", farbe: farbe(0), pt: 26) }
          knopf(1) { Kennwert(zahl: stunden(w.sek), einheit: "h", schild: "Im Sattel", farbe: farbe(1), pt: 26) }
          knopf(2) { Kennwert(zahl: fmt(w.hm), einheit: "Hm", schild: "Höhe", farbe: farbe(2), pt: 26) }
        }
        Balken(werte: reihe, namen: z.enumerated().map { k, x in n > 12 && k % 2 == 1 ? "" : x.kurz }, wahl: Binding(get: { i }, set: { wahl = $0 })).frame(height: 130)
      }
    }
  }
  private func farbe(_ i: Int) -> Color { i == was ? Farbe.bernstein : Farbe.fg }
  private func knopf<V: View>(_ i: Int, @ViewBuilder _ v: () -> V) -> some View { let x = v(); return Button { withAnimation(.easeOut(duration: 0.2)) { was = i } } label: { x.contentShape(Rectangle()) }.buttonStyle(.plain) }
}

/* ---------- FTP und Bestwerte ---------- */
struct FtpKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let v = ftpVerlauf(m.fahrten, ftpJetzt: m.werte.ftp), erst = v.first?.ftp ?? m.werte.ftp, d = m.werte.ftp - erst
    Karte {
      VStack(alignment: .leading, spacing: 14) {
        HStack(alignment: .top) {
          Kennwert(zahl: fmt(m.werte.ftp), einheit: "W", schild: "FTP", farbe: d > 0 ? Farbe.gut : Farbe.fg, pt: 40)
          Kennwert(zahl: fmt(m.werte.ftp / max(m.werte.weight, 1), 2), einheit: "W/kg", schild: "Je Kilo", pt: 24)
          if d != 0 { Kennwert(zahl: wandel(d), einheit: "W", schild: "seit \(datum(v[0].start).map { tagText(tagNr($0), "MMM yy") } ?? "")", farbe: d > 0 ? Farbe.gut : Farbe.fg, pt: 24) }
        }
        if v.count > 1 { Treppe(punkte: v).frame(height: 90) }
      }
    }
  }
}
struct BestwerteKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let beste = bestwerte(m.alle)
    if !beste.isEmpty {
      Karte {
        VStack(spacing: 12) {
          Kopf(text: "Bestwerte")
          ForEach(beste, id: \.name) { b in
            HStack(alignment: .firstTextBaseline) {
              VStack(alignment: .leading, spacing: 1) { Text(b.name).font(.manrope(15, .semibold)); Text(wann(b.start)).font(.manrope(12)).foregroundStyle(Farbe.fg2) }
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
