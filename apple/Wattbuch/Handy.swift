/* Das iPhone fährt nicht (Wunsch von Lukas, 10.12.2026). Es ist der Ort für alles um die Fahrt herum (Wunsch von Lukas,
   13.12.2026) und seit dem 22.12.2026 das Werkzeug zum Auswerten: alle Fahrten, dazu die Tageswerte von Garmin. Fünf
   Seiten: Heute, Analyse, Körper, Fahrten, Profil. Gefahren wird am Apple TV; was dort gefahren wurde, kommt über iCloud.
   Diese Datei: der Rahmen und die Bausteine (Himmel, Karten, Kurven), die Seiten liegen in Handy*.swift. */
#if os(iOS)
import SwiftUI
import WattbuchKern

/* Wohin man von einer Seite aus hineingehen kann */
enum Wohin: Hashable { case fahrt(String), strecke(String), saison, mess(Messart), bereit, belastung, kurve, effizienz }

struct Handy: View {
  @Environment(Modell.self) private var m
  @Environment(\.scenePhase) private var lage
  @State private var seite = Handy.start
  /* -seite 0…4 öffnet eine Seite direkt (nur zum Ansehen im Simulator) */
  private static var start: Int { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-seite").flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } ?? 0 }
  /* -weg kurve|belastung|effizienz|bereit|hrv|schlaf|… geht gleich hinein */
  static var weg: [Wohin] {
    let a = ProcessInfo.processInfo.arguments; guard let i = a.firstIndex(of: "-weg"), a.indices.contains(i + 1) else { return [] }
    switch a[i + 1] { case "kurve": return [.kurve]; case "belastung": return [.belastung]; case "effizienz": return [.effizienz]; case "bereit": return [.bereit]; case "saison": return [.saison]; case let x: return [Messart(rawValue: x).map { .mess($0) } ?? .fahrt(x)] }
  }
  var body: some View {
    TabView(selection: $seite) {
      Tab("Heute", systemImage: "sun.horizon.fill", value: 0) { Seite(himmel: true) { HeuteSeite(seite: $seite) } }
      Tab("Analyse", systemImage: "chart.line.uptrend.xyaxis", value: 1) { Seite { AnalyseSeite() } }
      Tab("Körper", systemImage: "heart.fill", value: 2) { Seite(himmel: true) { KoerperSeite() } }
      Tab("Fahrten", systemImage: "bicycle", value: 3) { Seite { FahrtenSeite() } }
      Tab("Profil", systemImage: "slider.horizontal.3", value: 4) { Seite { ProfilSeite() } }
    }
    .tint(Farbe.bernstein).foregroundStyle(Farbe.fg).monospacedDigit()
    .overlay(alignment: .top) {
      if let e = m.hinweis {
        VStack(spacing: 2) { if let k = e.kopf { Text(k).schild(11) }; Text(e.text).font(.manrope(16, .semibold)) }
          .padding(.horizontal, 22).padding(.vertical, 12).background(Ton.karte, in: Capsule()).overlay(Capsule().stroke(Farbe.linie))
          .padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.easeOut(duration: 0.3), value: m.hinweis)
    .onChange(of: lage) { _, neu in if neu == .active { m.rechnePlan(); m.werteAus(); m.gleicheAb(); m.garmin.hole() } }   // beim Öffnen nachsehen, was der Fernseher gebracht hat
  }
}

/* Farben des iPhones: das Weinrot und der Abendhimmel der Welt, nicht das kühle Lila der ersten Fassung */
enum Ton {
  static let grund = Color(red: 0.050, green: 0.026, blue: 0.052)
  static let karte = Color(red: 0.118, green: 0.052, blue: 0.094)
  static let karte2 = Color(red: 0.165, green: 0.070, blue: 0.122)
  static let mulde = Color(red: 0.075, green: 0.036, blue: 0.066)
  static let glut = Color(red: 0.90, green: 0.39, blue: 0.33)
  static let rose = Color(red: 0.66, green: 0.27, blue: 0.42)
  static let zonen: [Color] = [Farbe.kuehl, Farbe.gut, Farbe.hell, Farbe.bernstein, Farbe.rot, glut]
}

/* Jede Seite: dunkler Grund, eigener Stapel zum Hineingehen, zum Auffrischen ziehen */
struct Seite<Inhalt: View>: View {
  @Environment(Modell.self) private var m
  var himmel = false
  @ViewBuilder let inhalt: Inhalt
  @State private var weg = Handy.weg
  var body: some View {
    NavigationStack(path: $weg) {
      ScrollView {
        inhalt.padding(.horizontal, 18).padding(.bottom, 36).frame(maxWidth: 640).frame(maxWidth: .infinity)
          .background(alignment: .top) { if himmel { Abendhimmel().frame(height: 470).padding(.top, -200) } }
      }
      .refreshable { m.gleicheAb(); m.holeRouten(sofort: true); m.garmin.hole(sofort: true); try? await Task.sleep(for: .seconds(1.2)) }
      .background(Ton.grund.ignoresSafeArea())
      .navigationDestination(for: Wohin.self) { w in
        switch w {
        case let .fahrt(id): FahrtSeite(id: id)
        case let .strecke(id): StreckeSeite(id: id)
        case .saison: SaisonSeite()
        case let .mess(a): MesswertSeite(a: a)
        case .bereit: BereitSeite()
        case .belastung: BelastungSeite()
        case .kurve: KurveSeite()
        case .effizienz: EffizienzSeite()
        }
      }
      .toolbar(.hidden, for: .navigationBar)
    }
  }
}
/* Eine Seite, in die man hineingegangen ist: eigener Zurück-Knopf (die Leiste des Systems bleibt weg) */
struct Unterseite<Inhalt: View>: View {
  @Environment(\.dismiss) private var zurueck
  var himmel = false
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        HStack { Button { zurueck() } label: { Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold)).frame(width: 40, height: 40).background(.ultraThinMaterial, in: Circle()).overlay(Circle().stroke(Farbe.linie)) }.buttonStyle(.plain); Spacer() }
        inhalt
      }
      .padding(.horizontal, 18).padding(.bottom, 36).frame(maxWidth: 640).frame(maxWidth: .infinity)
      .background(alignment: .top) { if himmel { Abendhimmel(flach: true).frame(height: 380).padding(.top, -200) } }
    }
    .background(Ton.grund.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar).foregroundStyle(Farbe.fg)
  }
}

/* ---------- Bausteine ---------- */
/* Der Himmel der Welt als Bild: Abendrot, davor kantige Bergkämme im Dunst. Unten läuft er in den Grund aus. */
struct Abendhimmel: View {
  var flach = false
  var body: some View {
    Canvas { c, g in
      let w = g.width, h = g.height
      c.fill(Path(CGRect(origin: .zero, size: g)), with: .linearGradient(Gradient(stops: [
        .init(color: Color(red: 0.86, green: 0.52, blue: 0.16), location: 0), .init(color: Color(red: 0.80, green: 0.36, blue: 0.22), location: 0.38),
        .init(color: Color(red: 0.60, green: 0.24, blue: 0.36), location: 0.62), .init(color: Color(red: 0.36, green: 0.13, blue: 0.27), location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
      func z(_ i: Int, _ k: Double) -> Double { let v = sin(Double(i) * 12.9898 + k * 78.233) * 43758.5453; return v - v.rounded(.down) }
      /* drei Kämme, der fernste hell und im Dunst; jeder eine dunkle Fläche, auf der die Flanken zur Sonne hin heller sind */
      let lagen: [(fuss: Double, hoch: Double, n: Int, hell: Color, dunkel: Color)] = [
        (0.52, 0.10, 4, Color(red: 0.66, green: 0.29, blue: 0.40), Color(red: 0.58, green: 0.24, blue: 0.38)),
        (0.63, 0.13, 3, Color(red: 0.47, green: 0.16, blue: 0.29), Color(red: 0.38, green: 0.12, blue: 0.25)),
        (0.76, 0.15, 2, Color(red: 0.27, green: 0.085, blue: 0.17), Color(red: 0.20, green: 0.062, blue: 0.14))]
      for (l, lage) in lagen.enumerated() {
        let n = lage.n * 2 + 2, fuss = h * lage.fuss, hoch = h * lage.hoch * (flach ? 0.7 : 1), k = Double(l) * 9 + 1
        var pts: [CGPoint] = []
        for i in 0...n {
          let gipfel = i % 2 == 1, x = w * ((Double(i) - 0.6 + (z(i, k) - 0.5) * 0.7) / Double(n - 1) + (z(l, 5) - 0.5) * 0.1)
          pts.append(CGPoint(x: x, y: fuss - hoch * (gipfel ? 0.5 + 0.5 * z(i, k + 2) : 0.08 + 0.3 * z(i, k + 4))))
        }
        var kamm = Path(); kamm.move(to: CGPoint(x: pts[0].x, y: h)); pts.forEach { kamm.addLine(to: $0) }; kamm.addLine(to: CGPoint(x: pts[n].x, y: h)); kamm.closeSubpath()
        c.fill(kamm, with: .color(lage.dunkel))
        for i in stride(from: 1, to: n, by: 2) {   // die Flanke links vom Gipfel liegt im Licht
          let fall = CGPoint(x: pts[i].x + (pts[i + 1].x - pts[i].x) * 0.45, y: h)
          var p = Path(); p.move(to: pts[i]); p.addLine(to: pts[i - 1]); p.addLine(to: CGPoint(x: pts[i - 1].x - (pts[i].x - pts[i - 1].x) * 0.35, y: h)); p.addLine(to: fall); p.closeSubpath()
          c.fill(p, with: .color(lage.hell))
        }
      }
      c.fill(Path(CGRect(origin: .zero, size: g)), with: .linearGradient(Gradient(stops: [.init(color: .clear, location: 0.45), .init(color: Ton.grund.opacity(0.75), location: 0.8), .init(color: Ton.grund, location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
    }
    .allowsHitTesting(false)
  }
}
struct Titel: View { let text: String; var body: some View { Text(text).gross(34).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14).padding(.bottom, 4) } }
struct Karte<Inhalt: View>: View {
  var eng = false
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    inhalt.padding(eng ? 14 : 18).frame(maxWidth: .infinity, alignment: .leading)
      .background(LinearGradient(colors: [Ton.karte2, Ton.karte], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(LinearGradient(colors: [Farbe.fg.opacity(0.16), Farbe.fg.opacity(0.04)], startPoint: .top, endPoint: .bottom)))
  }
}
/* Überschrift einer Karte, rechts auf Wunsch ein Wert oder ein Pfeil */
struct Kopf: View {
  let text: String; var rechts: String? = nil; var farbe = Farbe.fg2; var pfeil = false
  var body: some View {
    HStack(spacing: 6) {
      Text(text).schild(10.5); Spacer()
      if let r = rechts { Text(r).font(.manrope(13, .semibold)).foregroundStyle(farbe) }
      if pfeil { Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.7)) }
    }
  }
}
struct Kennwert: View {
  let zahl: String, einheit: String, schild: String; var farbe = Farbe.fg; var pt: CGFloat = 30
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(schild).font(.manrope(11.5, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.8))
      HStack(alignment: .firstTextBaseline, spacing: 3) { Text(zahl).gross(pt).foregroundStyle(farbe); Text(einheit).font(.manrope(pt * 0.42)).foregroundStyle(Farbe.fg2) }.lineLimit(1).minimumScaleFactor(0.6)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
struct Trenner: View { var body: some View { Rectangle().fill(Farbe.fg.opacity(0.08)).frame(height: 1) } }
/* Auswahl aus wenigen Möglichkeiten, als Reihe von Pillen */
struct Wahlreihe: View {
  let namen: [String]; @Binding var wahl: Int
  var body: some View {
    HStack(spacing: 4) {
      ForEach(Array(namen.enumerated()), id: \.offset) { i, n in
        Button { withAnimation(.easeOut(duration: 0.18)) { wahl = i } } label: {
          Text(n).font(.manrope(13, .bold)).foregroundStyle(i == wahl ? Ton.grund : Farbe.fg2).frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(i == wahl ? Farbe.hell : .clear, in: Capsule())
        }.buttonStyle(.plain)
      }
    }
    .padding(3).background(Ton.mulde, in: Capsule())
  }
}
/* − Zahl + */
struct Stufen: View {
  let zahl: String, einheit: String; var pt: CGFloat = 26; let um: (Double) -> Void
  var body: some View {
    HStack(spacing: 10) {
      knopf(-1)
      HStack(alignment: .firstTextBaseline, spacing: 3) { Text(zahl).gross(pt); Text(einheit).font(.manrope(pt * 0.5)).foregroundStyle(Farbe.fg2) }.lineLimit(1).minimumScaleFactor(0.6).frame(minWidth: 84)
      knopf(1)
    }
  }
  private func knopf(_ r: Double) -> some View {
    Button { um(r) } label: { Image(systemName: r < 0 ? "minus" : "plus").font(.system(size: 15, weight: .bold)).frame(width: 40, height: 40).background(Ton.mulde, in: Circle()).overlay(Circle().stroke(Farbe.linie)) }
      .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
  }
}
struct Schalter: View {
  let name: String; var unter: String? = nil; let an: Bool; let tipp: () -> Void
  var body: some View {
    Button(action: tipp) {
      HStack {
        VStack(alignment: .leading, spacing: 2) { Text(name).font(.manrope(16, .semibold)); if let u = unter { Text(u).font(.manrope(12.5)).foregroundStyle(Farbe.fg2) } }
        Spacer()
        Capsule().fill(an ? Farbe.bernstein : Ton.mulde).frame(width: 50, height: 30).overlay(Capsule().stroke(Farbe.linie))
          .overlay(alignment: an ? .trailing : .leading) { Circle().fill(an ? Ton.grund : Farbe.fg2).padding(4) }
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).animation(.easeOut(duration: 0.18), value: an)
  }
}

/* Eine Kurve mit weicher Fläche darunter; marke = waagerechte Linie (etwa die FTP); nil-Werte unterbrechen sie */
struct Linie: View {
  let werte: [Double?]; var farbe = Farbe.hell; var marke: Double? = nil; var abNull = false; var flaeche = true; var breite: CGFloat = 2; var hoch: Double? = nil
  init(_ w: [Double], farbe: Color = Farbe.hell, marke: Double? = nil, abNull: Bool = false, flaeche: Bool = true, breite: CGFloat = 2, hoch: Double? = nil) { werte = w; self.farbe = farbe; self.marke = marke; self.abNull = abNull; self.flaeche = flaeche; self.breite = breite; self.hoch = hoch }
  init(mitLuecken w: [Double?], farbe: Color = Farbe.hell, abNull: Bool = false, flaeche: Bool = true, breite: CGFloat = 2, hoch: Double? = nil) { werte = w; self.farbe = farbe; self.abNull = abNull; self.flaeche = flaeche; self.breite = breite; self.hoch = hoch }
  var body: some View {
    Canvas { c, g in
      let da = werte.compactMap { $0 }; guard werte.count > 1, da.count > 1 else { return }
      let hi = hoch ?? max(da.max() ?? 1, marke ?? 0) * 1.08, lo = abNull ? 0 : (da.min() ?? 0) * 0.92, sp = max(hi - lo, 0.001)
      func p(_ i: Int, _ v: Double) -> CGPoint { CGPoint(x: g.width * CGFloat(i) / CGFloat(werte.count - 1), y: g.height * (1 - CGFloat((v - lo) / sp))) }
      var l = Path(), f = Path(), offen = false, x0: CGFloat = 0, xl: CGFloat = 0
      for (i, v) in werte.enumerated() {
        guard let v else { if offen { f.addLine(to: CGPoint(x: xl, y: g.height)); f.addLine(to: CGPoint(x: x0, y: g.height)); f.closeSubpath(); offen = false }; continue }
        let q = p(i, v); xl = q.x
        if offen { l.addLine(to: q); f.addLine(to: q) } else { l.move(to: q); f.move(to: q); x0 = q.x; offen = true }
      }
      if offen { f.addLine(to: CGPoint(x: xl, y: g.height)); f.addLine(to: CGPoint(x: x0, y: g.height)); f.closeSubpath() }
      if flaeche { c.fill(f, with: .linearGradient(Gradient(colors: [farbe.opacity(0.30), farbe.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height))) }
      c.stroke(l, with: .color(farbe), style: StrokeStyle(lineWidth: breite, lineCap: .round, lineJoin: .round))
      if let m = marke { let y = g.height * (1 - CGFloat((m - lo) / sp)); var q = Path(); q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: g.width, y: y)); c.stroke(q, with: .color(Farbe.fg2.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
    }
  }
}
/* Höhenprofil als gefüllte Fläche (hinter einer Leistungskurve) */
struct Hoehe: View {
  let ele: [Double]
  var body: some View {
    Canvas { c, g in
      guard ele.count > 1, let lo = ele.min(), let hi = ele.max() else { return }
      let sp = max(hi - lo, 30), n = min(ele.count, 300)
      var f = Path(); f.move(to: CGPoint(x: 0, y: g.height))
      for k in 0..<n { let i = k * (ele.count - 1) / (n - 1); f.addLine(to: CGPoint(x: g.width * CGFloat(k) / CGFloat(n - 1), y: g.height * (1 - 0.06 - 0.6 * CGFloat((ele[i] - lo) / sp)))) }
      f.addLine(to: CGPoint(x: g.width, y: g.height)); f.closeSubpath()
      c.fill(f, with: .linearGradient(Gradient(colors: [Ton.rose.opacity(0.6), Ton.rose.opacity(0.12)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      var l = Path()
      for k in 0..<n { let i = k * (ele.count - 1) / (n - 1), q = CGPoint(x: g.width * CGFloat(k) / CGFloat(n - 1), y: g.height * (1 - 0.06 - 0.6 * CGFloat((ele[i] - lo) / sp))); if k == 0 { l.move(to: q) } else { l.addLine(to: q) } }
      c.stroke(l, with: .color(Ton.rose), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
    }
  }
}
/* Balken: einer ist gewählt, seine Zahl steht darüber; unten kurze Namen */
struct Balken: View {
  let werte: [Double], namen: [String]; @Binding var wahl: Int; var farbe = Farbe.bernstein
  var body: some View {
    let hoch = max(werte.max() ?? 1, 1)
    GeometryReader { g in
      HStack(alignment: .bottom, spacing: werte.count > 14 ? 3 : 6) {
        ForEach(werte.indices, id: \.self) { i in
          VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 5, style: .continuous).fill(i == wahl ? farbe : Farbe.hell.opacity(0.28)).frame(maxWidth: 34).frame(height: max(4, (g.size.height - 20) * CGFloat(werte[i] / hoch)))
            Color.clear.frame(height: 12).overlay { Text(namen.indices.contains(i) ? namen[i] : "").font(.manrope(9.5, .semibold)).foregroundStyle(i == wahl ? Farbe.fg : Farbe.fg2.opacity(0.7)).lineLimit(1).fixedSize() }
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).contentShape(Rectangle())
          .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { wahl = i } }
        }
      }
    }
  }
}
/* Kleine Leistungskurve einer Fahrt für Listen */
struct Funke: View {
  let spur: [Double]; var farbe = Farbe.bernstein
  var body: some View { if spur.count > 1 { Linie(spur, farbe: farbe, abNull: true, breite: 1.6) } else { Capsule().fill(Farbe.fg.opacity(0.08)).frame(height: 2).frame(maxHeight: .infinity, alignment: .bottom) } }
}
/* Fortschritt als Bahn mit Füllung */
struct Bahnbalken: View {
  let anteil: Double; var farbe = Farbe.bernstein; var hoehe: CGFloat = 8
  var body: some View {
    GeometryReader { g in
      Capsule().fill(Ton.mulde).overlay(alignment: .leading) { Capsule().fill(farbe).frame(width: max(hoehe, g.size.width * CGFloat(min(max(anteil, 0), 1)))) }
    }.frame(height: hoehe)
  }
}

/* ---------- Kleine Helfer für Text ---------- */
func heuteTag() -> Int { tagNr(Date()) }
func wann(_ iso: String) -> String {
  guard let d = datum(iso) else { return "" }
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE")
  if Calendar.current.isDateInToday(d) { return "Heute" }; if Calendar.current.isDateInYesterday(d) { return "Gestern" }
  f.dateFormat = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "EE d. MMMM" : "d. MMMM yyyy"
  return f.string(from: d)
}
/* Tag (Nummer) als Text: „14. März“ oder mit Muster */
func tagText(_ tag: Int, _ muster: String = "d. MMMM") -> String {
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = muster
  return f.string(from: Date(timeIntervalSince1970: Double(tag) * 86400))
}
/* 2:45 h */
func stunden(_ sek: Double) -> String { let m = Int((sek / 60).rounded()); return "\(m / 60):\(String(format: "%02d", m % 60))" }

/* Erfundene Fahrten zum Ansehen im Simulator (nur mit -sim -beispiel, nur in den Ordner der simulierten Fahrten) */
#if DEBUG
func beispielFahrten(_ speicher: Speicher, runden: [Strecke]) {
  guard speicher.fahrt("b0") == nil else { return }
  for i in 0..<46 {
    let vor = Double(138 - i * 3 - (i % 4 == 0 ? 1 : 0)) * 86400 - 3600 * Double(i % 5), n = 1500 + (i * 211) % 2400
    let p = (0..<n).map { s -> Double in (130 + Double(i) + 45 * sin(Double(s) / 60 + Double(i)) + Double((s * 7 + i) % 23) + (s > n / 2 && s < n / 2 + 90 ? 70 : 0)).rounded() }
    var r = Fahrt(id: "b\(i)", start: isoText(Date().addingTimeInterval(-vor)), name: i % 3 == 0 ? "Freie Fahrt" : runden.isEmpty ? "Runde" : runden[i % runden.count].name, p: p, gain: Double((i * 37) % 260), trainer: i % 7 != 5, ftp: 200 + Double(i / 12) * 4, weight: 75)
    var weg = 0.0; r.dist = p.map { w in weg += 5.5 + w / 60; return (weg * 10).rounded() / 10 }
    r.alt = (0..<n).map { 180 + 30 * sin(Double($0) / 400) }; r.hr = p.map { 100 + $0 / 4 }; r.cad = p.map { _ in 86 }
    if i % 3 != 0, !runden.isEmpty { r.routeId = runden[i % runden.count].id; r.rev = false }
    if i == 20 { r.ftpTest = Fahrt.FtpTest(ftp: 204, best: 272, before: 200); r.name = "FTP-Test" }
    speicher.fahrtSpeichern(r)
  }
}
func beispielSaison() -> Saison {
  Saison(art: .ftp, ziel: 225, bis: isoTag(heuteTag() + 52), von: isoTag(heuteTag() - 17), ftp0: 200, last0: 180, tage: 3, minuten: 50)
}
#endif
#endif
