/* Analyse: sechs Bilder für sechs Fragen, kaum Worte (Wunsch von Lukas, 23.12.2026). Oben der Berg: der helle Punkt ist heute,
   der blasse damals (sechs Wochen, drei Monate, ein Jahr, der Anfang), die Fahne die nächste Stufe. Darunter Kraft als Gipfel, die
   Woche als Tacho, der Umfang als Perlen, die Härte als Farbgebirge, die Rekorde als Steine. Bilder in HandyBilder.swift. */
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
    let heute = heuteTag(), f = m.fortschritt(s, heute), wann = womit(s, f.tag, heute), kilo = m.werte.ftp / max(m.werte.weight, 1)
    Blatt(bild: berg(f, kilo), hoehe: 540) {
      VStack(alignment: .leading, spacing: 20) {
        SpannenWahl(s: $s).padding(.top, 4)
        himmel(f, wann).id(s).transition(.opacity)
        Spacer(minLength: 0)
        HStack { Text("FTP \(fmt(m.werte.ftp)) W"); Spacer(); Text("\(fmt(kilo, 2)) W/kg") }.font(.manrope(15, .bold)).shadow(color: .black.opacity(0.5), radius: 5).padding(.bottom, 6)
      }
    } inhalt: {
      KraftKarte(f: f).id(s)
      LastKarte(pfeil: true)
      if !m.alle.isEmpty {
        UmfangKarte(s: s, heute: heute)
        IntensitaetKarte(tage: s.tage(m.alle, heute: heute))
        Rekorde()
      }
    }
  }
  /* Der Weg durch die eigene Stufe: waagerecht zählen Watt je Kilo an der FTP, damals liegt um das zurück, was seitdem an Kraft dazukam */
  private func berg(_ f: Fortschritt, _ kilo: Double) -> Landschaft {
    let st = stand(ftp: m.werte.ftp, gewicht: m.werte.weight), ziel = st.naechste == nil ? max(5.5, kilo * 1.05) : STUFEN[st.stufe + 1].ab, damals = f.urteil == .frueh ? nil : kilo / (1 + f.kraft)
    let fahne = 0.87, bis = max(ziel, damals ?? 0), von = min(min(kilo, damals ?? kilo) - (bis - min(kilo, damals ?? kilo)) * 0.24, STUFEN[st.stufe].ab), x = { (k: Double) -> CGFloat in CGFloat(0.06 + (fahne - 0.06) * (k - von) / max(bis - von, 0.01)) }
    var posten: [Wegstand.Posten] = [.init(x: x(ziel), name: st.naechste ?? st.name, unter: st.naechste == nil ? "" : "noch \(fmt(st.fehlt)) W", fahne: true)]
    if st.stufe > 0 { posten.append(.init(x: x(STUFEN[st.stufe].ab), name: st.name)) }
    return Landschaft(licht: .um(Date()), zug: .anstieg(CGFloat(fahne), saat: 4), kamm: 262, saat: 11, spalten: 20, weg: Wegstand(heute: min(x(kilo), 0.9), damals: damals.map { max(0.10, x($0)) }, posten: posten))
  }
  @ViewBuilder private func himmel(_ f: Fortschritt, _ wann: String) -> some View {
    let k = runde(f.kraft * 100)
    if f.urteil == .frueh { Himmelwort(unter: "deine Stufe", gross: stand(ftp: m.werte.ftp, gewicht: m.werte.weight).name, pt: 60) }
    else if k != 0 { Himmelwort(unter: k > 0 ? "stärker als \(wann)" : f.mehrTraining == false ? "schwächer als \(wann)" : "in der Spitze gegen dich \(wann)", gross: wandel(k), einheit: "%", pt: 92) }
    else { Himmelwort(unter: "mit dir \(wann)", gross: "Gleichauf", pt: 60) }
  }
}
/* Worin: die vier Dauern als Gipfel, darunter Fitness, Ruhepuls und VO2max */
struct KraftKarte: View {
  @Environment(Modell.self) private var m
  let f: Fortschritt
  var body: some View {
    let heute = heuteTag(), neu = kurveUm(m.alle, heute), alt = f.urteil == .frueh ? [] : kurveUm(m.alle, f.tag), motor = f.schritte.filter { [.fitness, .puls, .vo2].contains($0.art) }
    if neu.contains(where: { $0 != nil }) || !motor.isEmpty {
      VStack(alignment: .leading, spacing: 26) {
        if neu.contains(where: { $0 != nil }) { NavigationLink(value: Wohin.kurve) { VStack(alignment: .leading, spacing: 8) { Kopf(text: "Kraft", pfeil: true); Gipfelwerk(alt: alt, neu: neu) }.contentShape(Rectangle()) }.buttonStyle(Griff()) }
        if !motor.isEmpty { HStack(alignment: .top) { ForEach(motor) { x in NavigationLink(value: x.wohin) { Richtungswert(zahl: x.zahl, schild: x.name, um: x.um, hoch: x.jetzt >= x.damals, gut: x.besser > 0 ? true : nil).contentShape(Rectangle()) }.buttonStyle(Griff()) } } }
      }
    }
  }
}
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
        Kopf(text: "Frische")
        Text(anfangGross(formWort(form))).gross(33).foregroundStyle(formFarbe(form))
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
  private static let jetztX: CGFloat = 0.9
  var body: some View {
    let heute = heuteTag(), tage = max(28, min(s.tage(m.alle, heute: heute) + 1, heute - (m.alle.map { tagVon($0) }.min() ?? heute) + 1)), v = formVerlauf(m.alle, heute: heute, tage: tage)
    let n = min(v.count, 60), w = (0..<n).map { v[Int((Double($0) / Double(max(1, n - 1)) * Double(v.count - 1)).rounded())] }, i = wahl.map { min($0, n - 1) }, x = i.map { w[$0] } ?? v.last, d = runde(x?.fitness ?? 0) - runde(v.first?.fitness ?? 0)
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: .ruhig(w.map(\.fitness), mindestens: max(5, (w.map(\.fitness).max() ?? 0) * 0.35), bis: Self.jetztX), stelle: i.map { Self.jetztX * CGFloat($0) / CGFloat(max(1, n - 1)) }, kamm: 216, saat: 2), hoehe: 470) {
      ZStack(alignment: .topLeading) {
        GeometryReader { g in Color.clear.abfahren(n, $wahl, rechts: g.size.width * (1 - Self.jetztX)) }.frame(height: 216).padding(.horizontal, -RAND).frame(maxHeight: .infinity, alignment: .bottom)
        VStack(alignment: .leading, spacing: 18) {
          SpannenWahl(s: Binding(get: { s }, set: { s = $0; wahl = nil }))
          Himmelwort(klein: "Fitness", unter: i == nil ? rangText(rang(m.alle, heute: heute)) ?? "\(wandel(d)) in \(fmt(Double(tage) / 7)) Wochen" : x.map { tagText($0.tag, "d. MMMM yyyy") } ?? "", gross: fmt(x?.fitness ?? 0), pt: 84).allowsHitTesting(false)
        }
        AchseText(texte: tagAchse(v.first?.tag ?? heute, heute)).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 4).allowsHitTesting(false)
      }
    } inhalt: {
      LastKarte()
      FormKarte()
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
/* Die Kurve heute (letzte sechs Wochen) über der von damals; die Fläche dazwischen ist der Zuwachs */
struct KurveKarte: View {
  @Environment(Modell.self) private var m
  let s: Spanne
  @State private var wahl = 4
  var body: some View {
    let heute = heuteTag(), f = m.fortschritt(s, heute), jung = kurveUm(m.alle, heute), alt = f.urteil == .frueh ? [Double?](repeating: nil, count: DAUERN.count) : kurveUm(m.alle, f.tag)
    let i = min(max(wahl, 0), DAUERN.count - 1), d = jung[i].flatMap { a in alt[i].map { runde(a) - runde($0) } }
    if jung.compactMap({ $0 }).count >= 3 {
      VStack(alignment: .leading, spacing: 14) {
        HStack(alignment: .bottom) {
          Kennwert(zahl: jung[i].map { fmt($0) } ?? "–", einheit: "W", schild: "\(dauerText(DAUERN[i])) heute", pt: 44)
          if let a = alt[i] { Kennwert(zahl: fmt(a), einheit: "W", schild: "damals", farbe: Ton.geist, pt: 28).padding(.bottom, 3) }
          if let d { Text(d == 0 ? "gleich" : wandel(d)).gross(28).foregroundStyle(d > 0 ? Farbe.gut : Farbe.fg2).padding(.bottom, 3) }
        }
        LeistungBild(jung: jung, alt: alt, wahl: $wahl).frame(height: 220)
      }
    }
  }
}
/* Die Kurve über der Dauer (logarithmisch): kräftig heute, blass damals */
struct LeistungBild: View {
  let jung: [Double?], alt: [Double?]; @Binding var wahl: Int
  var body: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height - 20, lo0 = log(Double(DAUERN.first!)), sp = log(Double(DAUERN.last!)) - lo0
      let da = (alt + jung).compactMap { $0 }, hi = (da.max() ?? 1) * 1.06, lo = (da.min() ?? 0) * 0.85
      let x = { (i: Int) -> CGFloat in 8 + (w - 16) * CGFloat((log(Double(DAUERN[i])) - lo0) / sp) }
      let y = { (v: Double) -> CGFloat in h * (1 - CGFloat((v - lo) / max(hi - lo, 1))) }
      let naechste = { (p: CGFloat) -> Int in DAUERN.indices.min { abs(x($0) - p) < abs(x($1) - p) } ?? wahl }
      ZStack(alignment: .topLeading) {
        Canvas { c, _ in
          func linie(_ k: [Double?]) -> Path { var l = Path(), an = false; for i in k.indices { guard let v = k[i] else { an = false; continue }; let q = CGPoint(x: x(i), y: y(v)); if an { l.addLine(to: q) } else { l.move(to: q); an = true } }; return l }
          for i in 1..<jung.count { if let a = jung[i - 1], let b = jung[i], let e = alt[i - 1], let f = alt[i] {
            var q = Path(); q.addLines([CGPoint(x: x(i - 1), y: y(a)), CGPoint(x: x(i), y: y(b)), CGPoint(x: x(i), y: y(f)), CGPoint(x: x(i - 1), y: y(e))]); q.closeSubpath()
            c.fill(q, with: .color((a + b >= e + f ? Farbe.gut : Ton.geist).opacity(a + b >= e + f ? 0.42 : 0.18)))
          } }
          var senk = Path(); senk.move(to: CGPoint(x: x(wahl), y: 0)); senk.addLine(to: CGPoint(x: x(wahl), y: h)); c.stroke(senk, with: .color(Farbe.fg.opacity(0.35)), lineWidth: 1)
          c.stroke(linie(alt), with: .color(Ton.geist.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [0.1, 5]))
          c.stroke(linie(jung), with: .color(Farbe.bernstein), style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
          for (k, f) in [(alt, Ton.geist), (jung, Farbe.fg)] { if let v = k[wahl] { let q = CGPoint(x: x(wahl), y: y(v)); c.fill(Path(ellipseIn: CGRect(x: q.x - 8, y: q.y - 8, width: 16, height: 16)), with: .color(Ton.grund)); c.fill(Path(ellipseIn: CGRect(x: q.x - 5.5, y: q.y - 5.5, width: 11, height: 11)), with: .color(f)) } }
        }
        ForEach([0, 2, 4, 6, 7], id: \.self) { i in
          Text(dauerText(DAUERN[i])).font(.manrope(12.5, .semibold)).foregroundStyle(i == wahl ? Farbe.fg : Farbe.fg2.opacity(0.7)).fixedSize().position(x: min(max(x(i), 14), w - 12), y: h + 11)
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
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: .huegel(8), kamm: 120, saat: 8, linie: false), hoehe: 285) {
      Himmelwort(klein: typ == nil ? "" : "Fahrertyp", unter: typ?.staerke.map { "stark über \($0.spanne)" } ?? "", gross: typ?.name ?? "Leistung")
    } inhalt: {
      VStack(spacing: 22) { SpannenWahl(s: $s); KurveKarte(s: s).id(s) }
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
          }
        }
      }
      if let x = typ?.luecke { Abschnitt { VStack(alignment: .leading, spacing: 4) { Kopf(text: "Luft nach oben"); HStack(alignment: .firstTextBaseline, spacing: 8) { Text(x.name).gross(33).foregroundStyle(Farbe.bernstein); Text(x.spanne).font(.manrope(16, .semibold)).foregroundStyle(Farbe.fg2) }; Text(x.hilft).font(.manrope(15.5, .semibold)).foregroundStyle(Farbe.fg2) } } }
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

/* ---------- Rekorde ---------- */
struct Rekorde: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let beste = bestwerte(m.alle), rund = meilensteine(m.alle, hoechstens: 60).first { $0.art == .zahl }, heute = heuteTag(), frisch = { (iso: String) in datum(iso).map { heute - tagNr($0) < 42 } ?? false }
    if !beste.isEmpty {
      VStack(alignment: .leading, spacing: 18) {
        Kopf(text: "Rekorde")
        ScrollView(.horizontal) {
          HStack(alignment: .top, spacing: 14) {
            ForEach(beste.sorted { frisch($0.start) && !frisch($1.start) }, id: \.name) { b in
              stein(Self.bild(b.name, b.art), b.art == .zeit ? stunden(b.wert) : fmt(b.wert, b.art == .km || b.art == .kmh ? 1 : 0), b.art == .km ? "km" : b.art == .kmh ? "km/h" : b.art == .watt ? "W" : b.art == .hm ? "Hm" : "h", Self.kurz(b), b.start, frisch(b.start), m.alle.first { $0.start == b.start }?.id)
            }
            if let x = rund { stein("rosette", x.text.replacingOccurrences(of: ". Fahrt", with: ""), "", "Fahrten", x.start, frisch(x.start), x.fahrt) }
          }
        }.scrollIndicators(.hidden).contentMargins(.horizontal, RAND, for: .scrollContent).scrollClipDisabled().padding(.horizontal, -RAND)
      }
    }
  }
  private static func bild(_ n: String, _ a: Bestwert.Art) -> String { switch a { case .km: "road.lanes"; case .kmh: "hare.fill"; case .watt: "flame.fill"; case .hm: "mountain.2.fill"; case .zeit: "clock.fill" } }
  private static func kurz(_ b: Bestwert) -> String { switch b.art { case .km: "Weiteste"; case .kmh: "Schnellste"; case .watt: "20 Minuten"; case .hm: "Höchste"; case .zeit: "Längste" } }
  private func stein(_ bild: String, _ zahl: String, _ einheit: String, _ name: String, _ start: String, _ neu: Bool, _ fahrt: String?) -> some View {
    let inhalt = VStack(spacing: 0) {
      Stein(bild: bild, neu: neu).padding(.bottom, 9)
      HStack(alignment: .firstTextBaseline, spacing: 3) { Text(zahl).gross(22); Text(einheit).font(.manrope(13)).foregroundStyle(Farbe.fg2) }.fixedSize()
      Text(name).font(.manrope(14, .bold)); Text(neu ? "neu" : tagText(datum(start).map { tagNr($0) } ?? 0, "MMM yyyy")).font(.manrope(13, .semibold)).foregroundStyle(neu ? Farbe.gut : Farbe.fg2)
    }.frame(width: 104).contentShape(Rectangle())
    return Group { if let id = fahrt { NavigationLink(value: Wohin.fahrt(id)) { inhalt }.buttonStyle(Griff()) } else { inhalt } }
  }
}
#endif
