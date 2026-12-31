/* Anzeige der Fahrt, aufgeteilt wie in der Mac-App (Wunsch von Lukas, 31.12.2026: am Fernseher standen die Werte anders als
   am PC, und es war zu voll): oben links die Runde, oben rechts die Uhr, unten in der Mitte der Tacho, links davon km/h,
   Puls und Kadenz mit dem Schnitt, rechts Steigung, km und Höhenmeter, ganz unten das Höhenprofil. Was nur manchmal zählt
   (Einrollen, Wechsel des Coachs, neues Niveau), steht nur dann da, unter der Uhr. Watt in der Farbe der Lage (grün im Ziel
   ±5 %, bernstein darunter, rot darüber), darunter das Ziel. Der Fuchs fährt über dem Tacho, dafür hebt `Weltszene` das Bild.
   Fernbedienung: Play/Pause = Pause, rechts/hoch = mehr, links/runter = weniger (der Coach rechnet mit dem neuen Niveau
   weiter), Klick = Coach an/aus, Menü = beenden (zweimal). */
import SwiftUI
import WattbuchKern

struct FahrtAnsicht: View {
  @Environment(Modell.self) private var m
  @State private var endeFrage = false
  @State private var endWahl = 0          // nach der Fahrt: 0 = Weiter, 1 = Nicht speichern
  @State private var endSicher = false    // „Nicht speichern“ einmal gedrückt
  @State private var niveau: Task<Void, Never>?   // läuft, solange das neue Niveau unter der Uhr steht
  @FocusState private var fokus: Bool
  /* Am Fernseher hält das System schon Abstand zum Rand, ein eigener dazu drängte alles in die Mitte */
  #if os(tvOS)
  private let rand: CGFloat = 0
  #else
  private let rand: CGFloat = 0.03
  #endif

  var body: some View {
    GeometryReader { g in
      let h = mass(g.size), z = m.z
      ZStack {
        if z.phase == .done { Ergebnisbild(h: h, wahl: endWahl, sicher: endSicher, weiter: { m.befehl(.lobby) }, weg: nichtSpeichern) } else { fahrt(h, z) }
        if z.phase == .count { Text(String(Int(z.count.rounded(.up)))).gross(h * 0.30).contentTransition(.numericText()).animation(.snappy, value: Int(z.count.rounded(.up))).frame(width: h * 0.44, height: h * 0.44).background(Farbe.glas, in: Circle()) }
      }
      .padding(.horizontal, g.size.width * rand).padding(.vertical, g.size.height * rand)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .foregroundStyle(Farbe.fg)
    }
    .focusable().focused($fokus).onAppear { fokus = true }
    .onChange(of: m.z.phase) { _, _ in endWahl = 0; endSicher = false }
    .onChange(of: m.z.basis) { _, _ in
      guard m.z.phase == .ride, m.z.t > 1, m.z.coach else { return }
      niveau?.cancel(); niveau = Task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { niveau = nil } }
    }
    #if os(tvOS)
    .onPlayPauseCommand { m.befehl(.pause()) }
    /* Der Fokus liegt auf der ganzen Ansicht, nicht auf einem Knopf: Der Klick gilt dem, was gerade gewählt ist.
       (Vorher tat „Weiter“ beim Klick nichts, 10.12.2026.) */
    .onTapGesture { if m.z.phase == .ride { m.befehl(.coach) } else if m.z.phase == .done { if endWahl == 0 { m.befehl(.lobby) } else { nichtSpeichern() } } }
    .onMoveCommand { r in
      if m.z.phase == .done { if r == .right { endWahl = 1 } else if r == .left { endWahl = 0; endSicher = false }; return }
      switch r { case .left: m.befehl(.stufe(-10)); case .right: m.befehl(.stufe(10)); case .up: m.befehl(.stufe(10)); case .down: m.befehl(.stufe(-10)); default: break }
    }
    .onExitCommand { beenden() }
    #else
    .overlay(alignment: .top) { if m.z.phase == .ride || m.z.phase == .count { tasten } }
    #endif
  }
  #if !os(tvOS)
  /* iPhone und iPad haben keine Fernbedienung: eine schmale Leiste oben in der Mitte */
  private var tasten: some View {
    HStack(spacing: 22) {
      Button { m.befehl(.pause()) } label: { Image(systemName: m.z.pause ? "play.fill" : "pause.fill") }
      Button { m.befehl(.stufe(-10)) } label: { Image(systemName: "minus") }
      Button { m.befehl(.stufe(10)) } label: { Image(systemName: "plus") }
      Button { m.befehl(.coach) } label: { Image(systemName: "figure.outdoor.cycle").foregroundStyle(m.z.coach ? Farbe.bernstein : Farbe.fg2) }
      Button { beenden() } label: { Image(systemName: "xmark").foregroundStyle(endeFrage ? Farbe.rot : Farbe.fg) }
    }
    .font(.s(17, .semibold)).buttonStyle(.plain)
    .padding(.horizontal, 20).padding(.vertical, 10).background(Farbe.glas, in: Capsule()).overlay(Capsule().stroke(Farbe.linie)).padding(.top, 8)
  }
  #endif
  private func nichtSpeichern() { if endSicher { m.verwirf() } else { endSicher = true } }
  private func beenden() {
    if m.z.phase == .count { m.befehl(.abbruch) }
    else if m.z.phase == .done { m.befehl(.lobby) }
    else if endeFrage { endeFrage = false; m.befehl(.ende) }
    else { endeFrage = true; Task { try? await Task.sleep(for: .seconds(4)); endeFrage = false } }
  }

  @ViewBuilder private func fahrt(_ h: CGFloat, _ z: Zustand) -> some View {
    let da = z.phase != .count, runde = !z.frei && z.testStufe == nil   // beim Countdown bleibt das Bild frei
    VStack(spacing: h * 0.018) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: h * 0.002) {
          Text(m.bahn?.name ?? "").font(.s(h * 0.038, .bold)).lineLimit(1)
          if let b = m.bahn { Text(fmt(z.s / 1000, 1) + (runde ? " von " + fmt(b.dist / 1000, 1) : "") + " km").font(.s(h * 0.03, .medium)).foregroundStyle(Farbe.fg2) }
          if let gap = z.gap { Text((gap <= 0 ? "−" : "+") + zeit(abs(gap)) + " zur Bestzeit").font(.s(h * 0.03, .bold)).foregroundStyle(gap <= 0 ? Farbe.gut : Farbe.fg) }
        }
        .tafel(h)
        Spacer()
        VStack(alignment: .trailing, spacing: h * 0.002) {
          Text(zeit(z.t)).font(.s(h * 0.066, .bold))
          if let (text, farbe) = lage(z) { Text(text).font(.s(h * 0.032, .bold)).foregroundStyle(farbe).contentTransition(.numericText()).animation(.snappy, value: text) }
        }
        .tafel(h)
      }
      .opacity(da ? 1 : 0).offset(y: da ? 0 : -h * 0.05)
      Spacer(minLength: 0)
      HStack(alignment: .bottom, spacing: h * 0.022) {
        werte(h) {
          Wert(wert: fmt(z.v * 3.6, 1), was: "km/h", schnitt: z.mittel.kmh.map { fmt($0, 1) } ?? "–", farbe: z.v * 3.6 >= 38 ? Farbe.hell : Farbe.fg, h: h)
          Wert(wert: z.hr.map { fmt($0) } ?? "–", was: "Puls", schnitt: z.mittel.hr.map { fmt($0) } ?? "–", h: h)
          Wert(wert: z.cad.map { fmt($0) } ?? "–", was: "Kadenz", schnitt: z.mittel.cad.map { fmt($0) } ?? "–", h: h)
        }
        .offset(x: da ? 0 : -h * 0.08)
        tacho(h, z)
        werte(h) {
          Wert(wert: minus(fmt(z.grade, 1)), einheit: "%", was: z.grade >= 2.5 ? "bergauf" : z.grade <= -1 ? "bergab" : "flach",
               farbe: z.grade >= 6 ? Farbe.rot : z.grade >= 2.5 ? Farbe.bernstein : z.grade <= -1 ? Farbe.kuehl : Farbe.fg, h: h)
          if runde { Wert(wert: fmt(max(0, ((m.bahn?.dist ?? 0) - z.s) / 1000), 1), was: "km übrig", h: h) } else { Wert(wert: fmt(z.s / 1000, 1), was: "km", h: h) }
          Wert(wert: fmt(z.up), was: "Höhenmeter", h: h)
        }
        .offset(x: da ? 0 : h * 0.08)
      }
      .opacity(da ? 1 : 0).offset(y: da ? 0 : h * 0.06)
      if runde, let b = m.bahn { Profilband(bahn: b, ort: z.s, h: h).opacity(da ? 1 : 0) }
    }
    .animation(.spring(duration: 0.8), value: da)
    .overlay { halt(h, z) }
  }
  /* Eine Zeile unter der Uhr, nur wenn sie gerade etwas sagt: FTP-Stufe, neues Niveau, Wechsel des Coachs (kurz vorher
     „Gleich …“), Einrollen */
  private func lage(_ z: Zustand) -> (String, Color)? {
    if let st = z.testStufe { return ("Stufe \(st)", Farbe.bernstein) }
    if niveau != nil && z.coach { return ("Niveau " + fmt(z.basis) + " W", Farbe.fg) }
    if let w = z.wechsel { return ((z.wechselGleich ? "Gleich " : "") + w + " · " + zeit(z.wechselRest), w == "Locker" ? Farbe.fg2 : Farbe.bernstein) }
    if z.coach && z.warm > 0 { return ("Einrollen · " + zeit(z.warm), Farbe.bernstein) }
    return nil
  }
  /* Drei Werte nebeneinander; beide Tafeln gleich breit, damit der Tacho genau in der Mitte steht */
  private func werte<B: View>(_ h: CGFloat, @ViewBuilder _ inhalt: () -> B) -> some View {
    HStack(alignment: .top, spacing: 0) { inhalt() }.padding(.horizontal, h * 0.014).frame(width: h * 0.55, height: h * 0.17)
      .background(Farbe.glas, in: RoundedRectangle(cornerRadius: h * 0.036, style: .continuous))
  }
  /* Pause und Beenden groß über dem Tacho, mit den Tasten der Fernbedienung */
  @ViewBuilder private func halt(_ h: CGFloat, _ z: Zustand) -> some View {
    VStack(spacing: h * 0.03) {
      if z.phase == .ride && z.pause { Text("Pause").gross(h * 0.13) }
      #if os(tvOS)
      if endeFrage { hinweis(h, "chevron.backward", "Nochmal: Fahrt beenden", Farbe.rot) }
      else if z.phase == .ride && z.pause { HStack(spacing: h * 0.025) { hinweis(h, "playpause.fill", "Weiter", Farbe.fg); hinweis(h, "chevron.backward", "Beenden", Farbe.fg) } }
      #else
      if endeFrage { hinweis(h, "xmark", "Nochmal: Fahrt beenden", Farbe.rot) }
      #endif
    }
    .padding(.horizontal, h * 0.07).padding(.vertical, h * 0.045).background(Farbe.glas, in: RoundedRectangle(cornerRadius: h * 0.05, style: .continuous))
    .offset(y: -h * 0.15)   // über dem Tacho, die Zahlen bleiben lesbar
    .opacity(endeFrage || z.phase == .ride && z.pause ? 1 : 0)
    .animation(.easeOut(duration: 0.2), value: endeFrage).animation(.easeOut(duration: 0.2), value: z.pause)
  }
  private func hinweis(_ h: CGFloat, _ bild: String, _ text: String, _ farbe: Color) -> some View {
    HStack(spacing: h * 0.014) { Image(systemName: bild); Text(text) }.font(.s(h * 0.034, .bold)).lineLimit(1).fixedSize()
      .foregroundStyle(farbe == Farbe.fg ? Farbe.fg : Farbe.tinte).padding(.horizontal, h * 0.04).frame(height: h * 0.075)
      .background(farbe == Farbe.fg ? Auf.chip : farbe, in: Capsule())
  }
  /* Tacho: der Bogen füllt sich bis zur Leistung, der Strich zeigt das Ziel. Darin nur Watt, Ziel und Schnitt. */
  private func tacho(_ h: CGFloat, _ z: Zustand) -> some View {
    let watt = z.w ?? 0, lg = WattbuchKern.lage(watt, z.ziel), d = h * 0.35
    let farbe = z.phase != .ride || z.pause ? Farbe.fg : lg == .ok ? Farbe.gut : lg == .drunter ? Farbe.bernstein : Farbe.rot
    return ZStack {
      Circle().fill(Farbe.glas).padding(-h * 0.016)
      Circle().trim(from: 0, to: 0.75).stroke(Farbe.fg.opacity(0.18), style: StrokeStyle(lineWidth: h * 0.012, lineCap: .round)).rotationEffect(.degrees(135))
      Circle().trim(from: 0, to: 0.75 * min(1, watt / max(z.ziel * 1.5, 1))).stroke(farbe, style: StrokeStyle(lineWidth: h * 0.012, lineCap: .round)).rotationEffect(.degrees(135))
        .animation(.easeOut(duration: 0.4), value: watt)
      Capsule().fill(Farbe.fg).frame(width: h * 0.007, height: h * 0.036).offset(y: -d / 2).rotationEffect(.degrees(-135 + 270 / 1.5))
      VStack(spacing: -h * 0.004) {
        if z.w == nil { Text("Rolle wecken").font(.s(h * 0.026, .bold)) }
        Text(z.w.map { fmt($0) } ?? "–").gross(h * (watt < 1000 ? 0.122 : 0.092)).foregroundStyle(farbe).contentTransition(.numericText()).animation(.easeOut(duration: 0.25), value: farbe)
        /* Das Ziel gleich unter der Wattzahl: da müsste ich sein (Wunsch von Lukas, 10.12.2026) */
        HStack(alignment: .firstTextBaseline, spacing: h * 0.009) {
          Text(z.testStufe != nil ? "Stufe" : z.coach ? (z.wechselGleich ? nil : z.wechsel) ?? "Coach" : "Ziel").font(.s(h * 0.028, .semibold))
          Text(fmt(z.ziel)).font(.s(h * 0.05, .bold)).contentTransition(.numericText()).animation(.snappy, value: z.ziel)
        }
        .foregroundStyle(z.coach || z.testStufe != nil ? Farbe.bernstein : Farbe.fg)
        Text("Ø " + (z.mittel.w.map { fmt($0) } ?? "–") + " Watt").font(.s(h * 0.027, .semibold)).foregroundStyle(Farbe.fg2).padding(.top, h * 0.01)
      }.lineLimit(1).fixedSize()
    }
    .frame(width: d, height: d).padding(h * 0.016)
  }
}

extension View {
  /* Tafel aus dunklem Glas hinter einer Gruppe von Werten */
  func tafel(_ h: CGFloat) -> some View { padding(.horizontal, h * 0.028).padding(.vertical, h * 0.018).background(Farbe.glas, in: RoundedRectangle(cornerRadius: h * 0.032, style: .continuous)) }
}

/* Ein Wert: Zahl, was es ist, und wo es einen gibt der Schnitt der Fahrt */
struct Wert: View {
  let wert: String; var einheit = ""; let was: String; var schnitt: String? = nil; var farbe = Farbe.fg; let h: CGFloat
  var body: some View {
    VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: h * 0.006) { Text(wert).font(.s(h * 0.054, .bold)).contentTransition(.numericText()); if !einheit.isEmpty { Text(einheit).font(.s(h * 0.032, .semibold)) } }.foregroundStyle(farbe)
      Text(was).font(.s(h * 0.027, .medium)).foregroundStyle(Farbe.fg2)
      if let s = schnitt { Text("Ø " + s).font(.s(h * 0.027, .semibold)).padding(.top, h * 0.003) }
    }
    .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
  }
}

/* Das Höhenprofil als schmales Band ganz unten, wie am Mac: gefahren hell, der Rest leise, der Punkt ist man selbst */
struct Profilband: View {
  let bahn: Bahn, ort: Double, h: CGFloat
  var body: some View {
    GeometryReader { g in
      let x = g.size.width * CGFloat(min(max(ort / max(bahn.dist, 1), 0), 1)), rund = RoundedRectangle(cornerRadius: h * 0.022, style: .continuous)
      ZStack(alignment: .leading) {
        rund.fill(Farbe.glas)
        Huegel(bahn: bahn).fill(Farbe.fg.opacity(0.2))
        Huegel(bahn: bahn).fill(Farbe.fg.opacity(0.5)).mask(alignment: .leading) { Rectangle().frame(width: x) }
        Capsule().fill(Farbe.bernstein).frame(width: h * 0.008).offset(x: min(max(x - h * 0.004, 0), g.size.width - h * 0.008))
      }
      .clipShape(rund)
    }
    .frame(height: h * 0.05)
  }
}
private struct Huegel: Shape {
  let bahn: Bahn
  func path(in r: CGRect) -> Path {
    let e = bahn.ele; guard e.count > 1, let lo = e.min(), let hi = e.max() else { return Path() }
    let spanne = max(hi - lo, 30), n = min(e.count, 300); var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.maxY))
    for k in 0..<n { p.addLine(to: CGPoint(x: r.minX + r.width * CGFloat(k) / CGFloat(n - 1), y: r.maxY - r.height * (0.12 + 0.7 * CGFloat((e[k * (e.count - 1) / (n - 1)] - lo) / spanne)))) }
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath(); return p
  }
}

/* Die beiden Knöpfe nach der Fahrt. Am Apple TV wählt links/rechts, der Klick löst aus. */
struct Endknopf: View {
  let text: String, h: CGFloat, gewaehlt: Bool, rot: Bool
  var body: some View {
    Text(text).font(.s(h * 0.032, .bold)).lineLimit(1).fixedSize()
      .padding(.horizontal, h * 0.06).padding(.vertical, h * 0.026)
      .foregroundStyle(gewaehlt ? Farbe.tinte : rot ? Farbe.rot : Farbe.fg)
      .background(gewaehlt ? (rot ? Farbe.rot : Farbe.bernstein) : Auf.chip, in: Capsule())
      .background { if gewaehlt { Weichschatten(farbe: rot ? Farbe.rot : Farbe.bernstein, kraft: 0.5, weit: h * 0.022).equatable() } }
      .scaleEffect(gewaehlt ? 1.08 : 1).animation(.easeOut(duration: 0.15), value: gewaehlt)
  }
}

/* Nach der Fahrt: das Ergebnis links vor der Welt, darunter Weiter oder Nicht speichern */
struct Ergebnisbild: View {
  @Environment(Modell.self) private var m
  let h: CGFloat, wahl: Int, sicher: Bool, weiter: () -> Void, weg: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: h * 0.022) {
      if let e = m.z.ergebnis {
        Text(e.testLief ? "FTP-Test" : e.ganz ? "Runde geschafft" : "Fahrt beendet").font(.s(h * 0.03, .semibold)).foregroundStyle(Farbe.hell)
        Text(m.bahn?.name ?? "").gross(h * 0.06).lineLimit(1).minimumScaleFactor(0.6)
        Text(e.ftpTest.map { fmt($0.ftp) + " W" } ?? zeit(Double(e.zeit))).gross(h * 0.15)
        if let d = e.abstand { Text(fmt(abs(d)) + " s " + (d < 0 ? "schneller als je zuvor" : "über deiner Bestzeit")).font(.s(h * 0.032, .semibold)).foregroundStyle(d < 0 ? Farbe.gut : Farbe.fg2) }
        HStack(alignment: .top, spacing: h * 0.045) {
          Stapel(wert: fmt(e.km, 1), einheit: "km", h: h); Stapel(wert: fmt(e.hm), einheit: "Höhenmeter", h: h); Stapel(wert: fmt(e.avgW), einheit: "Watt im Schnitt", h: h)
        }
        .padding(.top, h * 0.01)
      }
      HStack(spacing: h * 0.03) {
        #if os(tvOS)
        Endknopf(text: "Weiter", h: h, gewaehlt: wahl == 0, rot: false)
        Endknopf(text: sicher ? "Wirklich nicht speichern" : "Nicht speichern", h: h, gewaehlt: wahl == 1, rot: sicher)
        #else
        Button(action: weiter) { Endknopf(text: "Weiter", h: h, gewaehlt: true, rot: false) }.buttonStyle(.plain)
        Button(action: weg) { Endknopf(text: sicher ? "Wirklich nicht speichern" : "Nicht speichern", h: h, gewaehlt: false, rot: sicher) }.buttonStyle(.plain)
        #endif
      }
      .padding(.top, h * 0.02)
    }
    .foregroundStyle(Auf.fg).padding(h * 0.05)
    .background { Heldgrund(saat: 29, mass: h / 540, rund: h * 0.04) }.environment(\.stimmung, .tanne)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }
}

/* Meldungen: Hinweise oben in der Mitte, Großes kurz mitten im Bild */
struct Einblendungen: View {
  @Environment(Modell.self) private var m
  /* am iPhone liegt oben in der Fahrt die Bedienleiste: Hinweise darunter */
  private func oben(_ h: CGFloat) -> CGFloat {
    #if os(tvOS)
    m.z.phase == .lobby ? h * 0.15 : h * 0.05   // in der Lobby unter dem Menü
    #else
    m.z.phase == .lobby ? h * 0.05 : 104
    #endif
  }
  var body: some View {
    GeometryReader { g in
      let h = mass(g.size)
      ZStack(alignment: .top) {
        if let t = m.grossText { Text(t).gross(h * 0.2).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(Farbe.fg).background(Farbe.grund.opacity(0.62)).transition(.opacity) }
        if let e = m.hinweis {
          VStack(spacing: h * 0.004) {
            if let k = e.kopf { Text(k).font(.s(h * 0.026, .semibold)).foregroundStyle(Farbe.fg2) }
            Text(e.text).font(.s(h * 0.036, .semibold))
          }
          .padding(.horizontal, h * 0.04).padding(.vertical, h * 0.02)
          .foregroundStyle(Farbe.fg).background(Farbe.grund.opacity(0.86), in: RoundedRectangle(cornerRadius: h * 0.036, style: .continuous))
          .padding(.top, oben(h)).frame(maxWidth: .infinity).transition(.move(edge: .top).combined(with: .opacity))
        }
      }
      .animation(.spring(duration: 0.5), value: m.hinweis).animation(.spring(duration: 0.4), value: m.grossText)
    }
    .allowsHitTesting(false)
  }
}
/* Ein richtiges Minus, so breit wie die Ziffern, statt des Bindestrichs */
func minus(_ t: String) -> String { t.replacingOccurrences(of: "-", with: "\u{2212}") }
