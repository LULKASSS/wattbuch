/* Anzeige der Fahrt, lesbar aus zwei Metern: Alles wächst mit dem Bildschirm. Watt groß in der Farbe der Lage
   (grün im Ziel ±5 %, bernstein darunter, rot darüber), darunter das Ziel; daneben Tempo, Puls, Kadenz mit dem Schnitt der
   Fahrt; oben rechts die Uhr, darunter der Coach. Fernbedienung: Play/Pause = Pause, rechts/hoch = mehr, links/runter =
   weniger (der Coach rechnet mit dem neuen Niveau weiter), Klick = Coach an/aus, Menü = beenden (zweimal). */
import SwiftUI
import WattbuchKern

struct FahrtAnsicht: View {
  @Environment(Modell.self) private var m
  @State private var endeFrage = false
  @State private var endWahl = 0          // nach der Fahrt: 0 = Weiter, 1 = Nicht speichern
  @State private var endSicher = false    // „Nicht speichern“ einmal gedrückt
  @FocusState private var fokus: Bool

  var body: some View {
    GeometryReader { g in
      let h = mass(g.size), z = m.z
      ZStack {
        if z.phase == .done { Ergebnisbild(h: h, wahl: endWahl, sicher: endSicher, weiter: { m.befehl(.lobby) }, weg: nichtSpeichern) } else { fahrt(h, z) }
        if z.phase == .count { Text(String(Int(z.count.rounded(.up)))).gross(h * 0.36).contentTransition(.numericText()).animation(.snappy, value: Int(z.count.rounded(.up))) }
      }
      .padding(.horizontal, g.size.width * 0.05).padding(.vertical, g.size.height * 0.05)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background {
        /* Was groß in der Mitte steht, bekommt auf der hellen Welt einen weichen dunklen Hof */
        EllipticalGradient(colors: [Color(red: 0.13, green: 0.045, blue: 0.115).opacity(0.72), .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
          .frame(width: h * 1.7, height: h * 0.95).opacity(z.phase == .count || z.phase == .ride && z.pause || endeFrage ? 1 : 0).animation(.easeOut(duration: 0.3), value: z.pause)
      }
    }
    .focusable().focused($fokus).onAppear { fokus = true }
    .onChange(of: m.z.phase) { _, _ in endWahl = 0; endSicher = false }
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
    .font(.manrope(17, .semibold)).buttonStyle(.plain)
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

  /* Oben links die Runde mit dem Profil, oben rechts Uhr und Coach, unten links der Tacho mit der Wattzahl in
     Signalfarbe und daneben die Werte. Die Mitte und rechts unten bleiben frei: Dort fährt die Figur. */
  @ViewBuilder private func fahrt(_ h: CGFloat, _ z: Zustand) -> some View {
    VStack(spacing: 0) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: h * 0.004) {
          Text(m.bahn?.name ?? "").gross(h * 0.05).lineLimit(1)
          if let b = m.bahn { Text(z.frei || z.testStufe != nil ? fmt(z.s / 1000, 1) + " km" : fmt(z.s / 1000, 1) + " von " + fmt(b.dist / 1000, 1) + " km").font(.manrope(h * 0.032, .semibold)).foregroundStyle(Farbe.fg2) }
          if let gap = z.gap { Text((gap <= 0 ? "−" : "+") + zeit(abs(gap)) + " zur Bestzeit").font(.manrope(h * 0.032, .bold)).foregroundStyle(gap <= 0 ? Farbe.gut : Farbe.fg) }
          if let b = m.bahn, !z.frei, z.testStufe == nil { Profil(bahn: b, ort: z.s).frame(width: h * 0.5, height: h * 0.06).padding(.top, h * 0.012) }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: h * 0.004) {
          Text(zeit(z.t)).gross(h * 0.09)
          if let st = z.testStufe { Text("Stufe \(st)").font(.manrope(h * 0.036, .bold)).foregroundStyle(Farbe.bernstein) }
          else if let w = z.wechsel {
            /* Wechsel des Coachs: groß, was läuft und wie lange noch; kurz vorher „Gleich …“ */
            Text((z.wechselGleich ? "Gleich " : "") + w + " · " + zeit(z.wechselRest)).font(.manrope(h * 0.036, .bold))
              .foregroundStyle(w == "Locker" ? Farbe.fg2 : Farbe.bernstein).contentTransition(.numericText()).animation(.snappy, value: z.wechselRest.rounded())
          }
          else if z.coach && z.warm > 0 { Text("Einrollen · " + zeit(z.warm)).font(.manrope(h * 0.036, .bold)).foregroundStyle(Farbe.bernstein) }
          /* Schalter wie am Mac: Coach leuchtet, solange er führt (Klick auf die Fernbedienung schaltet) */
          HStack(spacing: h * 0.012) {
            if z.halten { Pille(text: "Watt halten", an: false, h: h) }
            if z.testStufe == nil { Pille(text: z.coach ? "Coach" : "Eigenes Ziel", an: z.coach, h: h) }
          }
          .padding(.top, h * 0.008)
          /* Das Ziel selbst steht am Tacho unter der Wattzahl (Wunsch von Lukas, 10.12.2026); hier nur, woran − und + drehen */
          if z.coach && z.testStufe == nil { Text("−  Niveau " + fmt(z.basis) + " W  +").font(.manrope(h * 0.026, .semibold)).foregroundStyle(Farbe.fg).contentTransition(.numericText()).animation(.snappy, value: z.basis).padding(.top, h * 0.006) }
        }
      }
      Spacer(minLength: 0)
      HStack(alignment: .center, spacing: h * 0.05) {
        tacho(h, z)
        Grid(alignment: .leading, horizontalSpacing: h * 0.05, verticalSpacing: h * 0.014) {
          GridRow {
            Wert(wert: fmt(z.v * 3.6, 1), einheit: "km/h", schnitt: z.mittel.kmh.map { fmt($0, 1) }, farbe: z.v * 3.6 >= 38 ? Farbe.hell : Farbe.fg, h: h)
            Wert(wert: z.hr.map { fmt($0) } ?? "–", einheit: "Puls", schnitt: z.mittel.hr.map { fmt($0) }, farbe: Farbe.fg, h: h)
            Wert(wert: z.cad.map { fmt($0) } ?? "–", einheit: "Kadenz", schnitt: z.mittel.cad.map { fmt($0) }, farbe: Farbe.fg, h: h)
          }
          GridRow {
            Wert(wert: fmt(z.grade, 1) + " %", einheit: z.grade >= 2.5 ? "bergauf" : z.grade <= -1 ? "bergab" : "flach", schnitt: nil,
                 farbe: z.grade >= 6 ? Farbe.rot : z.grade >= 2.5 ? Farbe.bernstein : z.grade <= -1 ? Farbe.kuehl : Farbe.fg, h: h)
            if z.frei { Wert(wert: fmt(z.s / 1000, 1), einheit: "km", schnitt: nil, farbe: Farbe.fg, h: h) } else { Wert(wert: fmt(max(0, ((m.bahn?.dist ?? 0) - z.s) / 1000), 1), einheit: "km übrig", schnitt: nil, farbe: Farbe.fg, h: h) }
            Wert(wert: fmt(z.up), einheit: "Höhenmeter", schnitt: nil, farbe: Farbe.fg, h: h)
          }
        }
        Spacer(minLength: 0)
      }
    }
    .compositingGroup().shadow(color: .black.opacity(0.4), radius: h * 0.012, y: h * 0.003)
    .overlay { halt(h, z) }
  }
  /* Pause und Beenden groß in der Mitte, mit den Tasten der Fernbedienung */
  @ViewBuilder private func halt(_ h: CGFloat, _ z: Zustand) -> some View {
    VStack(spacing: h * 0.03) {
      if z.phase == .ride && z.pause { Text("Pause").gross(h * 0.15) }
      #if os(tvOS)
      if endeFrage { hinweis(h, "chevron.backward", "Nochmal: Fahrt beenden", Farbe.rot) }
      else if z.phase == .ride && z.pause { HStack(spacing: h * 0.025) { hinweis(h, "playpause.fill", "Weiter", Farbe.fg); hinweis(h, "chevron.backward", "Beenden", Farbe.fg) } }
      #else
      if endeFrage { hinweis(h, "xmark", "Nochmal: Fahrt beenden", Farbe.rot) }
      #endif
    }
    .shadow(color: Color(red: 0.13, green: 0.045, blue: 0.115).opacity(0.75), radius: h * 0.03)
    .animation(.easeOut(duration: 0.2), value: endeFrage).animation(.easeOut(duration: 0.2), value: z.pause)
  }
  private func hinweis(_ h: CGFloat, _ bild: String, _ text: String, _ farbe: Color) -> some View {
    HStack(spacing: h * 0.014) { Image(systemName: bild); Text(text) }.font(.manrope(h * 0.034, .bold)).lineLimit(1).fixedSize()
      .foregroundStyle(farbe == Farbe.fg ? Farbe.fg : Farbe.tinte).padding(.horizontal, h * 0.04).frame(height: h * 0.075)
      .background(farbe == Farbe.fg ? Color.clear : farbe, in: Capsule()).glassEffect(.regular, in: Capsule())
  }
  /* Tacho: der Bogen füllt sich bis zur Leistung, der Strich zeigt das Ziel */
  private func tacho(_ h: CGFloat, _ z: Zustand) -> some View {
    let watt = z.w ?? 0, lg = lage(watt, z.ziel), d = h * 0.34
    let farbe = z.phase != .ride || z.pause ? Farbe.fg : lg == .ok ? Farbe.gut : lg == .drunter ? Farbe.bernstein : Farbe.rot
    return ZStack {
      Circle().fill(RadialGradient(colors: [Farbe.grund.opacity(0.72), Farbe.grund.opacity(0.5)], center: .center, startRadius: 0, endRadius: d / 2))
      Circle().fill(RadialGradient(colors: [farbe.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: d * 0.6)).animation(.easeOut(duration: 0.4), value: farbe)
      Circle().trim(from: 0, to: 0.75).stroke(Farbe.fg.opacity(0.2), style: StrokeStyle(lineWidth: h * 0.011, lineCap: .round)).rotationEffect(.degrees(135))
      Circle().trim(from: 0, to: 0.75 * min(1, watt / max(z.ziel * 1.5, 1))).stroke(farbe, style: StrokeStyle(lineWidth: h * 0.011, lineCap: .round)).rotationEffect(.degrees(135))
        .animation(.easeOut(duration: 0.4), value: watt)
      Capsule().fill(Farbe.fg).frame(width: h * 0.007, height: h * 0.034).offset(y: -d / 2).rotationEffect(.degrees(-135 + 270 / 1.5))
      VStack(spacing: -h * 0.006) {
        Text(z.w == nil ? "Rolle wecken" : zone(watt, z.ftp)).font(.manrope(h * 0.022, .bold)).foregroundStyle(farbe)
        Text(z.w.map { fmt($0) } ?? "–").gross(h * 0.128).foregroundStyle(farbe).contentTransition(.numericText()).animation(.easeOut(duration: 0.25), value: farbe)
        /* Das Ziel gleich unter der Wattzahl: da müsste ich sein */
        HStack(alignment: .firstTextBaseline, spacing: h * 0.008) {
          Text(z.testStufe != nil ? "Stufe" : z.coach ? (z.wechselGleich ? nil : z.wechsel) ?? "Coach" : "Ziel").font(.manrope(h * 0.024, .bold))
          Text(fmt(z.ziel)).font(.sora(h * 0.048)).contentTransition(.numericText()).animation(.snappy, value: z.ziel)
          Text("W").font(.manrope(h * 0.024, .bold))
        }
        .foregroundStyle(z.coach || z.testStufe != nil ? Farbe.bernstein : Farbe.fg)
        Text("Ø " + (z.mittel.w.map { fmt($0) } ?? "–")).font(.manrope(h * 0.024, .bold)).foregroundStyle(Farbe.fg2).padding(.top, h * 0.008)
      }.lineLimit(1).fixedSize()
    }
    .frame(width: d, height: d)
  }
}

/* Kleiner Stand als Pille: an = creme wie überall, sonst Glas */
struct Pille: View {
  let text: String, an: Bool, h: CGFloat
  var body: some View {
    Text(text).font(.manrope(h * 0.026, .bold)).lineLimit(1).fixedSize().foregroundStyle(an ? Farbe.tinte : Farbe.fg)
      .padding(.horizontal, h * 0.024).frame(height: h * 0.052)
      .background(an ? Farbe.fg : .clear, in: Capsule()).glassEffect(.regular, in: Capsule())
  }
}

struct Wert: View {
  let wert: String, einheit: String, schnitt: String?, farbe: Color, h: CGFloat
  var body: some View {
    VStack(alignment: .leading, spacing: -h * 0.002) {
      Text(wert).gross(h * 0.06).foregroundStyle(farbe).contentTransition(.numericText())
      HStack(spacing: h * 0.012) { Text(einheit).foregroundStyle(Farbe.fg2); if let s = schnitt { Text("Ø " + s) } }.font(.manrope(h * 0.026, .bold))
    }
    .fixedSize().frame(minWidth: h * 0.18, alignment: .leading)
  }
}

/* Die beiden Knöpfe nach der Fahrt. Am Apple TV wählt links/rechts, der Klick löst aus. */
struct Endknopf: View {
  let text: String, h: CGFloat, gewaehlt: Bool, rot: Bool
  var body: some View {
    Text(text).font(.manrope(h * 0.032, .bold)).lineLimit(1).fixedSize()
      .padding(.horizontal, h * 0.06).padding(.vertical, h * 0.026)
      .foregroundStyle(gewaehlt ? Farbe.tinte : rot ? Farbe.rot : Farbe.fg)
      .background(gewaehlt ? (rot ? Farbe.rot : Farbe.bernstein) : .clear, in: Capsule()).glassEffect(.regular, in: Capsule())
      .shadow(color: gewaehlt ? (rot ? Farbe.rot : Farbe.bernstein).opacity(0.5) : .clear, radius: h * 0.022)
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
        Text(e.testLief ? "FTP-Test" : e.ganz ? "Runde geschafft" : "Fahrt beendet").font(.manrope(h * 0.03, .semibold)).foregroundStyle(Farbe.hell)
        Text(m.bahn?.name ?? "").gross(h * 0.06).lineLimit(1).minimumScaleFactor(0.6)
        Text(e.ftpTest.map { fmt($0.ftp) + " W" } ?? zeit(Double(e.zeit))).gross(h * 0.15)
        if let d = e.abstand { Text(fmt(abs(d)) + " s " + (d < 0 ? "schneller als je zuvor" : "über deiner Bestzeit")).font(.manrope(h * 0.032, .semibold)).foregroundStyle(d < 0 ? Farbe.gut : Farbe.fg2) }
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
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .shadow(color: .black.opacity(0.4), radius: h * 0.016, y: h * 0.004)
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
        if let t = m.grossText { Text(t).gross(h * 0.2).frame(maxWidth: .infinity, maxHeight: .infinity).background(Farbe.grund.opacity(0.72)).transition(.opacity) }
        if let e = m.hinweis {
          VStack(spacing: h * 0.004) {
            if let k = e.kopf { Text(k).font(.manrope(h * 0.026, .semibold)).foregroundStyle(Farbe.hell) }
            Text(e.text).font(.manrope(h * 0.036, .semibold))
          }
          .padding(.horizontal, h * 0.04).padding(.vertical, h * 0.02)
          .background(Color(red: 0.13, green: 0.045, blue: 0.115).opacity(0.6), in: RoundedRectangle(cornerRadius: h * 0.04)).glassEffect(.regular, in: RoundedRectangle(cornerRadius: h * 0.04))
          .padding(.top, oben(h)).frame(maxWidth: .infinity).transition(.move(edge: .top).combined(with: .opacity))
        }
      }
      .animation(.spring(duration: 0.5), value: m.hinweis).animation(.spring(duration: 0.4), value: m.grossText)
    }
    .allowsHitTesting(false)
  }
}
