/* Analyse: Wie entwickle ich mich, wo stehe ich, trainiere ich genug? Oben das Urteil gegen damals (sechs Wochen, drei
   Monate, ein Jahr, der Anfang), darunter was sich verändert hat, Umfang, Stand, Belastung, Intensität und was geschafft
   ist. Kurven gibt es erst beim Hineingehen. Bausteine in HandyAussage.swift. */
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
  var body: some View {
    let heute = heuteTag(), f = m.fortschritt(s, heute), wann = womit(s, f.tag, heute), v = formVerlauf(m.alle, heute: heute, tage: max(28, heute - f.tag + 1)), w = v.map(\.fitness)
    Blatt(bild: Landschaft(licht: .um(Date()), zug: .ruhig(duenner(w, 30), mindestens: max(5, (w.max() ?? 0) * 0.35), bis: 0.86), kamm: 200, saat: 11), hoehe: 474) {
      VStack(alignment: .leading, spacing: 22) {
        SpannenWahl(s: $s).padding(.top, 4)
        Himmelwort(unter: f.satz(wann), gross: f.urteil.zeilen, pt: 46, zeilen: 2)
        Spacer(minLength: 0)
        if f.urteil != .frueh { HStack(alignment: .bottom) { fuss(anfangGross(wann), w.first ?? 0); Spacer(); fuss("Heute", w.last ?? 0, .trailing) }.padding(.bottom, 4) }
      }
    } inhalt: {
      if !f.schritte.isEmpty { Abschnitt { VStack(alignment: .leading, spacing: 14) { Kopf(text: "Was sich verändert hat"); Wegbild(schritte: f.schritte) } } }
      UmfangKarte(s: s, heute: heute)
      if !m.alle.isEmpty {
        StandKarte()
        LastKarte(pfeil: true)
        IntensitaetKarte(tage: s.tage(m.alle, heute: heute))
        let ms = meilensteine(m.alle, hoechstens: 5)
        if !ms.isEmpty { VStack(alignment: .leading, spacing: 14) { Kopf(text: "Geschafft"); ForEach(ms) { x in NavigationLink(value: Wohin.fahrt(x.fahrt)) { MeilensteinZeile(x: x) }.buttonStyle(Griff()) } } }
        BestwerteKarte()
      }
    }
  }
  private func fuss(_ t: String, _ f: Double, _ a: HorizontalAlignment = .leading) -> some View {
    VStack(alignment: a, spacing: 0) { Text(t).font(.manrope(13.5, .semibold)).foregroundStyle(Farbe.fg.opacity(0.8)); HStack(alignment: .firstTextBaseline, spacing: 5) { Text(fmt(f)).gross(26); Text("Fitness").font(.manrope(13.5, .semibold)) } }.shadow(color: .black.opacity(0.5), radius: 6)
  }
}
extension Fortschritt.Urteil { var zeilen: String { switch self { case .staerker: "Du wirst\nstärker"; case .aufbau: "Du baust auf"; case .haelt: "Du hältst\ndein Niveau"; case .abbau: "Du baust ab"; case .frueh: "Noch zu früh" } } }
/* Überschrift, die auf Wunsch hineinführt */
struct KopfWeg: View {
  let text: String; var rechts: String? = nil; var farbe = Farbe.fg2; let wohin: Wohin?
  var body: some View { if let w = wohin { NavigationLink(value: w) { Kopf(text: text, rechts: rechts, farbe: farbe, pfeil: true).contentShape(Rectangle()) }.buttonStyle(Griff()) } else { Kopf(text: text, rechts: rechts, farbe: farbe) } }
}

/* ---------- Belastung ---------- */
/* Die Rechnung dahinter in einer Zeile: aufgebaut − müde = Form */
struct FormKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let t = formVerlauf(m.alle, heute: heuteTag(), tage: 1).last, form = t?.form ?? 0
    Abschnitt {
      VStack(alignment: .leading, spacing: 16) {
        Kopf(text: "Wie frisch bist du?", rechts: "Heute")
        Antwort(wort: anfangGross(formWort(form)), farbe: formFarbe(form), satz: formRat(form))
        FormSkala(form: form)
        HStack(alignment: .bottom, spacing: 10) {
          teil(fmt(t?.fitness ?? 0), "Aufgebaut", FITNESS); zeichen("−"); teil(fmt(t?.ermuedung ?? 0), "Müde", ERMUEDUNG); zeichen("="); teil(wandel(runde(t?.fitness ?? 0) - runde(t?.ermuedung ?? 0)), "Form", formFarbe(form))
        }
      }
    }
  }
  private func teil(_ z: String, _ n: String, _ f: Color) -> some View { VStack(alignment: .leading, spacing: 2) { Text(n).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85)); Text(z).gross(28).foregroundStyle(f) }.frame(maxWidth: .infinity, alignment: .leading) }
  private func zeichen(_ z: String) -> some View { Text(z).font(.sora(22, .semibold)).foregroundStyle(Farbe.fg2).padding(.bottom, 4) }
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
struct BelastungSeite: View {
  @Environment(Modell.self) private var m
  @State private var s = Spanne.monate3
  @State private var tag: Int?
  @State private var wahl: Int?
  var body: some View {
    let heute = heuteTag(), tage = max(28, min(s.tage(m.alle, heute: heute) + 1, heute - (m.alle.map { tagVon($0) }.min() ?? heute) + 1)), v = formVerlauf(m.alle, heute: heute, tage: tage)
    let st = max(1, v.count / 370), w = v.enumerated().filter { (v.count - 1 - $0.offset) % st == 0 }.map(\.element), a = v.first?.fitness ?? 0, b = v.last?.fitness ?? 0, d = runde(b) - runde(a), i = wahl.map { min($0, w.count - 1) }
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: .ruhig(duenner(v.map(\.fitness), 30), mindestens: max(5, (v.map(\.fitness).max() ?? 0) * 0.35), bis: 0.86), kamm: 190, saat: 2), hoehe: 340) {
      Himmelwort(klein: "Fitness \(fmt(b))", gross: rangText(rang(m.alle, heute: heute)) ?? (d > 0 ? "Fitness steigt" : d < 0 ? "Fitness sinkt" : "Fitness bleibt"), pt: 42, zeilen: 2)
    } inhalt: {
      LastKarte()
      FormKarte()
      Abschnitt {
        VStack(alignment: .leading, spacing: 16) {
          Kopf(text: "Deine Fitness", rechts: i.map { "\(fmt(w[$0].fitness)) · \(tagText(w[$0].tag, st > 1 || tage > 300 ? "d. MMM yyyy" : "d. MMM"))" }, farbe: Farbe.hell)
          SpannenWahl(s: Binding(get: { s }, set: { s = $0; wahl = nil }))
          VonBis(damals: fmt(a), jetzt: fmt(b), wann: tagText(v.first?.tag ?? heute, tage > 300 ? "MMM yyyy" : "d. MMM"), wandel: d == 0 ? "gleich" : wandel(d), farbe: d > 0 ? Farbe.gut : Farbe.fg2)
          Diagramm(reihen: [Reihe(werte: w.map(\.fitness), farbe: FITNESS, breite: 2.6, flaeche: true)], unten: tagAchse(v.first?.tag ?? heute, heute), lo: 0, wahl: $wahl).frame(height: 150)
        }
      }
      KalenderKarte(je: punkteJeTag(m.alle), heute: heute, wahl: $tag)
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
/* ---------- Leistungskurve ---------- */
/* Die Kurve heute (letzte sechs Wochen) über der von damals; gezeigt wird die Dauer unter dem Finger */
struct KurveKarte: View {
  @Environment(Modell.self) private var m
  let s: Spanne
  @State private var wahl = 4
  var body: some View {
    let heute = heuteTag(), f = m.fortschritt(s, heute), wann = womit(s, f.tag, heute), jung = kurveUm(m.alle, heute), alt = f.urteil == .frueh ? [Double?](repeating: nil, count: DAUERN.count) : kurveUm(m.alle, f.tag)
    let i = min(max(wahl, 0), DAUERN.count - 1), d = jung[i].flatMap { a in alt[i].map { a - $0 } }
    let da = DAUERN.indices.filter { jung[$0] != nil && alt[$0] != nil }, mehr = da.filter { jung[$0]! >= alt[$0]! * 1.01 }.count
    if jung.compactMap({ $0 }).count >= 3 {
      Abschnitt {
        VStack(alignment: .leading, spacing: 14) {
          Kopf(text: "Heute gegen \(wann.hasPrefix("vor") ? "damals" : tagText(f.tag, "MMMM"))")
          if !da.isEmpty { Text(mehr == da.count ? "Über jede Dauer stärker als \(wann)" : mehr == 0 ? "Über keine Dauer stärker als \(wann)" : "Über \(mehr) von \(da.count) Dauern stärker als \(wann)").font(.manrope(15.5, .semibold)).foregroundStyle(mehr * 2 >= da.count ? Farbe.gut : Farbe.fg2) }
          HStack(alignment: .top) {
            Kennwert(zahl: jung[i].map { fmt($0) } ?? "–", einheit: "W", schild: "\(dauerText(DAUERN[i])) am Stück", pt: 40)
            if !da.isEmpty { Kennwert(zahl: alt[i].map { fmt($0) } ?? "–", einheit: "W", schild: "Damals", pt: 24); Kennwert(zahl: d.map { wandel($0) } ?? "–", einheit: "W", schild: "Unterschied", farbe: (d ?? 0) > 0 ? Farbe.gut : Farbe.fg2, pt: 24) }
          }
          LeistungBild(jung: jung, alle: alt, modell: nil, wahl: $wahl).frame(height: 190)
          Schluessel(teile: [("Letzte 6 Wochen", Farbe.bernstein)] + (da.isEmpty ? [] : [(anfangGross(wann), Farbe.hell.opacity(0.5))]))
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
    let heute = heuteTag(), kilo = max(m.werte.weight, 1), jung = leistungskurve(m.alle, ab: heute - 90), alle = leistungskurve(m.alle)
    let typ = fahrertyp(jung, ftp: m.werte.ftp) ?? fahrertyp(alle, ftp: m.werte.ftp), k = kritisch(jung)
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: kamm(jung), hitze: [1, 0.85, 0.7, 0.55, 0.4], kamm: 224, saat: 8), hoehe: 370) {
      Himmelwort(klein: typ == nil ? "" : "Fahrertyp", unter: typ?.staerke.map { "Am stärksten über \($0.spanne)" } ?? "", gross: typ?.name ?? "Leistung")
    } inhalt: {
      if let x = typ?.luecke { Abschnitt { VStack(alignment: .leading, spacing: 10) { Kopf(text: "Luft nach oben"); Antwort(wort: x.name, farbe: Farbe.bernstein, satz: "Über \(x.spanne) liegst du unter deinem Rest"); HStack(spacing: 12) { Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Farbe.gut).frame(width: 34, height: 34).background(Farbe.gut.opacity(0.16), in: Circle()); VStack(alignment: .leading, spacing: 1) { Text("Das hilft").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2); Text(x.hilft).font(.manrope(15.5, .bold)) } }.padding(.top, 4) } } }
      if let k {
        let w = watt == 0 ? w5(k.cp * 1.15) : watt
        Abschnitt {
          VStack(alignment: .leading, spacing: 16) {
            Kopf(text: "Wie lange hältst du …")
            HStack {
              Stufen(zahl: fmt(w), einheit: "W") { watt = min(1200, max(w5(k.cp) + 5, w + $0 * 5)) }
              Spacer()
              VStack(alignment: .trailing, spacing: 1) { Text("etwa").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2); Text(k.dauer(w).map { $0 > 5400 ? "lange" : zeit($0) } ?? "lange").gross(34).foregroundStyle(Farbe.bernstein) }
            }
            Text("Bis \(fmt(k.cp)) W geht es fast endlos").font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg2)
          }
        }
      }
      VStack(spacing: 22) { SpannenWahl(s: $s); KurveKarte(s: s).id(s) }
      Abschnitt {
        VStack(spacing: 0) {
          HStack { Text("Bestwerte").font(.sora(21, .semibold)).tracking(-0.5).foregroundStyle(Farbe.fg); Spacer(); Text("W").frame(width: 56, alignment: .trailing); Text("W/kg").frame(width: 54, alignment: .trailing); Color.clear.frame(width: 14, height: 1) }.font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2).padding(.bottom, 6)
          if let f = m.alle.filter({ ($0.spitze ?? 0) > 0 && $0.spitze! < 2500 }).max(by: { $0.spitze! < $1.spitze! }), let v = f.spitze, v >= alle[0] ?? 0 { zeile("1 s", f, v, kilo, heute); Trenner() }
          ForEach(DAUERN.indices, id: \.self) { i in
            if let v = alle[i], let f = m.alle.first(where: { $0.bestes.indices.contains(i) && $0.bestes[i] == v }) {
              if i > 0 { Trenner() }
              zeile(dauerText(DAUERN[i]), f, v, kilo, heute)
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
  private func zeile(_ d: String, _ f: FahrtKurz, _ v: Double, _ kilo: Double, _ heute: Int) -> some View {
    NavigationLink(value: Wohin.fahrt(f.id)) {
      HStack {
        Text(d).font(.manrope(15.5, .bold)).frame(width: 60, alignment: .leading)
        Text(wann(f.start)).font(.manrope(13)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 4)
        Text(fmt(v)).font(.sora(17, .semibold)).foregroundStyle(heute - tagVon(f) < 42 ? Farbe.gut : Farbe.fg).frame(width: 56, alignment: .trailing)
        Text(fmt(v / kilo, 1)).font(.sora(14, .semibold)).foregroundStyle(Farbe.fg2).frame(width: 54, alignment: .trailing)
        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)).frame(width: 14, alignment: .trailing)
      }.padding(.vertical, 11).contentShape(Rectangle())
    }.buttonStyle(Griff())
  }
}

/* ---------- Bestwerte ---------- */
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
