/* Anzeige der Fahrt, lesbar aus zwei Metern: Alles wächst mit dem Bildschirm. Watt groß in der Farbe der Lage
   (grün im Ziel ±5 %, bernstein darunter, rot darüber), darunter das Ziel; Tempo, Puls, Kadenz mit dem Schnitt der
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

  /* Aufbau wie am Mac: oben links die Runde, oben rechts Uhr und Coach mit seinem Ziel, unten die Werte um den
     Tacho mit der Wattzahl in Signalfarbe, ganz unten das Profil mit der eigenen Stelle. */
  @ViewBuilder private func fahrt(_ h: CGFloat, _ z: Zustand) -> some View {
    let watt = z.w ?? 0, lg = lage(watt, z.ziel)
    let farbe = z.phase != .ride || z.pause ? Farbe.fg : lg == .ok ? Farbe.gut : lg == .drunter ? Farbe.bernstein : Farbe.rot
    VStack(spacing: 0) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: h * 0.006) {
          Text(m.bahn?.name ?? "").gross(h * 0.05).lineLimit(1)
          if let b = m.bahn { Text(z.frei || z.testStufe != nil ? fmt(z.s / 1000, 1) + " km" : fmt(z.s / 1000, 1) + " von " + fmt(b.dist / 1000, 1) + " km").font(.manrope(h * 0.032, .medium)).foregroundStyle(Farbe.fg2) }
          if let gap = z.gap { Text((gap <= 0 ? "−" : "+") + zeit(abs(gap)) + " zur Bestzeit").font(.manrope(h * 0.032, .semibold)).foregroundStyle(gap <= 0 ? Farbe.gut : Farbe.fg2).padding(.top, h * 0.008) }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: h * 0.004) {
          Text(zeit(z.t)).gross(h * 0.09)
          if let st = z.testStufe { Text("Stufe \(st)").schild(h * 0.024) }
          else if let w = z.wechsel {
            /* Wechsel des Coachs: groß, was läuft und wie lange noch; kurz vorher „Gleich …“ */
            Text((z.wechselGleich ? "Gleich " : "") + w + " · " + zeit(z.wechselRest)).font(.manrope(h * 0.036, .bold))
              .foregroundStyle(w == "Locker" ? Farbe.fg2 : Farbe.bernstein).contentTransition(.numericText()).animation(.snappy, value: z.wechselRest.rounded())
          }
          else { Text(z.coach ? (z.warm > 0 ? "Einrollen · " + zeit(z.warm) : "Coach") : "Eigenes Ziel").schild(h * 0.022).foregroundStyle(z.coach ? Farbe.bernstein : Farbe.fg2) }
          /* Das Ziel selbst steht am Tacho unter der Wattzahl (Wunsch von Lukas, 10.12.2026); hier nur, woran − und + drehen */
          if z.coach && z.testStufe == nil { Text("−  Niveau " + fmt(z.basis) + " W  +").font(.manrope(h * 0.022, .semibold)).foregroundStyle(Farbe.fg2).contentTransition(.numericText()).animation(.snappy, value: z.basis) }
          /* Schalter wie am Mac: Coach leuchtet bernstein, solange er führt (Klick auf die Fernbedienung schaltet) */
          HStack(spacing: h * 0.012) {
            if z.testStufe == nil { Pille(text: "Coach", punkt: z.coach ? Farbe.bernstein : Farbe.fg2, an: z.coach, h: h) }
            if z.halten { Pille(text: "Watt halten", punkt: Farbe.gut, an: false, h: h) }
            if z.pause { Pille(text: "Pause", punkt: Farbe.bernstein, an: true, h: h) }
          }
          .padding(.top, h * 0.012)
          if endeFrage { Text("Nochmal drücken: beenden").font(.manrope(h * 0.026, .semibold)).foregroundStyle(Farbe.rot) }
        }
      }
      Spacer(minLength: 0)
      HStack(alignment: .center, spacing: 0) {
        HStack(spacing: h * 0.03) {
          Wert(wert: fmt(z.v * 3.6, 1), einheit: "km/h", schnitt: z.mittel.kmh.map { fmt($0, 1) }, farbe: z.v * 3.6 >= 38 ? Farbe.hell : Farbe.fg, h: h)
          Strich(h: h)
          Wert(wert: z.hr.map { fmt($0) } ?? "–", einheit: "Puls", schnitt: z.mittel.hr.map { fmt($0) }, farbe: Farbe.fg, h: h)
          Strich(h: h)
          Wert(wert: z.cad.map { fmt($0) } ?? "–", einheit: "Kadenz", schnitt: z.mittel.cad.map { fmt($0) }, farbe: Farbe.fg, h: h)
        }
        .frame(maxWidth: .infinity)
        /* Tacho: der Bogen füllt sich bis zur Leistung, der Strich zeigt das Ziel */
        ZStack {
          Circle().fill(RadialGradient(colors: [Farbe.grund.opacity(0.92), Farbe.grund.opacity(0.72)], center: .center, startRadius: 0, endRadius: h * 0.16))
          Circle().fill(RadialGradient(colors: [farbe.opacity(0.16), .clear], center: .center, startRadius: 0, endRadius: h * 0.18)).animation(.easeOut(duration: 0.4), value: farbe)
          Circle().trim(from: 0, to: 0.75).stroke(Farbe.linie, style: StrokeStyle(lineWidth: h * 0.006, lineCap: .round)).rotationEffect(.degrees(135))
          Circle().trim(from: 0, to: 0.75 * min(1, watt / max(z.ziel * 1.5, 1))).stroke(farbe, style: StrokeStyle(lineWidth: h * 0.006, lineCap: .round)).rotationEffect(.degrees(135))
            .shadow(color: farbe.opacity(0.8), radius: h * 0.012)
            .animation(.easeOut(duration: 0.4), value: watt)
          Rectangle().fill(Farbe.fg).frame(width: h * 0.006, height: h * 0.03).offset(y: -h * 0.15).rotationEffect(.degrees(-135 + 270 / 1.5))
          VStack(spacing: -h * 0.008) {
            Text(z.w == nil ? "Rolle wecken" : zone(watt, z.ftp)).font(.manrope(h * 0.015, .semibold)).tracking(h * 0.003).textCase(.uppercase).foregroundStyle(farbe)
            Text(z.w.map { fmt($0) } ?? "–").gross(h * 0.115).foregroundStyle(farbe).contentTransition(.numericText()).animation(.easeOut(duration: 0.25), value: farbe)
            /* Das Ziel gleich unter der Wattzahl: da müsste ich sein */
            HStack(alignment: .firstTextBaseline, spacing: h * 0.008) {
              Text(z.testStufe != nil ? "Stufe" : z.coach ? (z.wechselGleich ? nil : z.wechsel) ?? "Coach" : "Ziel").font(.manrope(h * 0.02, .bold)).textCase(.uppercase).tracking(h * 0.002)
              Text(fmt(z.ziel)).font(.sora(h * 0.044)).contentTransition(.numericText()).animation(.snappy, value: z.ziel)
              Text("W").font(.manrope(h * 0.02, .bold))
            }
            .foregroundStyle(z.coach || z.testStufe != nil ? Farbe.bernstein : Farbe.fg)
            .padding(.horizontal, h * 0.02).overlay(alignment: .top) { Rectangle().fill(Farbe.linie).frame(height: 1.5) }
            .padding(.top, h * 0.004)
            Text("Ø " + (z.mittel.w.map { fmt($0) } ?? "–") + " Watt").font(.manrope(h * 0.018, .bold)).foregroundStyle(Farbe.fg2).padding(.top, h * 0.01)
          }
        }
        .frame(width: h * 0.3, height: h * 0.3)
        HStack(spacing: h * 0.03) {
          Wert(wert: fmt(z.grade, 1) + " %", einheit: z.grade >= 2.5 ? "bergauf" : z.grade <= -1 ? "bergab" : "flach", schnitt: nil,
               farbe: z.grade >= 6 ? Farbe.rot : z.grade >= 2.5 ? Farbe.bernstein : z.grade <= -1 ? Farbe.kuehl : Farbe.fg, h: h)
          Strich(h: h)
          if z.frei { Wert(wert: fmt(z.s / 1000, 1), einheit: "km", schnitt: nil, farbe: Farbe.fg, h: h) } else { Wert(wert: fmt(max(0, ((m.bahn?.dist ?? 0) - z.s) / 1000), 1), einheit: "km übrig", schnitt: nil, farbe: Farbe.fg, h: h) }
          Strich(h: h)
          Wert(wert: fmt(z.up), einheit: "Höhenmeter", schnitt: nil, farbe: Farbe.fg, h: h)
        }
        .frame(maxWidth: .infinity)
      }
      .padding(.bottom, -h * 0.02)
      if let b = m.bahn, !z.frei { Profil(bahn: b, ort: z.s).frame(height: h * 0.05) } else { Color.clear.frame(height: h * 0.05) }
    }
    .compositingGroup().shadow(color: .black.opacity(0.55), radius: h * 0.016, y: h * 0.004)
  }
}

/* Senkrechter Strich zwischen zwei Werten, wie am Mac */
struct Strich: View {
  let h: CGFloat
  var body: some View { Rectangle().fill(Farbe.linie).frame(width: 1, height: h * 0.1) }
}

/* Kleiner Schalter in Glas: Punkt in der Farbe des Zustands, Rand leuchtet, wenn an */
struct Pille: View {
  let text: String, punkt: Color, an: Bool, h: CGFloat
  var body: some View {
    HStack(spacing: h * 0.008) {
      Circle().fill(punkt).frame(width: h * 0.012, height: h * 0.012).shadow(color: an ? punkt : .clear, radius: h * 0.008)
      Text(text).font(.manrope(h * 0.022, .semibold)).foregroundStyle(an ? punkt : Farbe.fg)
    }
    .padding(.horizontal, h * 0.018).padding(.vertical, h * 0.009)
    .background(Farbe.grund.opacity(0.55), in: Capsule())
    .overlay(Capsule().stroke(an ? punkt.opacity(0.7) : Farbe.linie, lineWidth: 1.5))
  }
}

struct Wert: View {
  let wert: String, einheit: String, schnitt: String?, farbe: Color, h: CGFloat
  var body: some View {
    VStack(spacing: h * 0.002) {
      Text(wert).gross(h * 0.05).foregroundStyle(farbe).contentTransition(.numericText())
      Text(einheit).font(.manrope(h * 0.022, .medium)).foregroundStyle(Farbe.fg2)
      Text(schnitt.map { "Ø " + $0 } ?? " ").font(.manrope(h * 0.022, .bold))
    }
    .fixedSize()
  }
}

/* Die beiden Knöpfe nach der Fahrt. Am Apple TV wählt links/rechts, der Klick löst aus. */
struct Endknopf: View {
  let text: String, h: CGFloat, gewaehlt: Bool, rot: Bool
  var body: some View {
    Text(text).font(.manrope(h * 0.032, .bold)).lineLimit(1).fixedSize()
      .padding(.horizontal, h * 0.06).padding(.vertical, h * 0.026)
      .foregroundStyle(gewaehlt ? Farbe.tinte : rot ? Farbe.rot : Farbe.fg)
      .background(gewaehlt ? (rot ? Farbe.rot : Farbe.bernstein) : Farbe.glas, in: Capsule())
      .overlay(Capsule().stroke(gewaehlt ? .clear : Farbe.linie))
      .scaleEffect(gewaehlt ? 1.05 : 1).animation(.easeOut(duration: 0.15), value: gewaehlt)
  }
}

/* Vorläufig: nach der Fahrt das Ergebnis. Später geht es wie am Mac gleich in die Fahrten, mit ihr offen. */
struct Ergebnisbild: View {
  @Environment(Modell.self) private var m
  let h: CGFloat, wahl: Int, sicher: Bool, weiter: () -> Void, weg: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: h * 0.022) {
      if let e = m.z.ergebnis {
        Text(e.testLief ? "FTP-Test" : e.ganz ? "Runde geschafft" : "Fahrt beendet").schild(h * 0.022)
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
    .padding(h * 0.06)
    .frame(minWidth: h * 0.8, alignment: .leading)
    .background(Farbe.grund.opacity(0.78), in: RoundedRectangle(cornerRadius: h * 0.04))
    .overlay(RoundedRectangle(cornerRadius: h * 0.04).stroke(Farbe.linie))
    .shadow(color: .black.opacity(0.5), radius: h * 0.05, y: h * 0.02)
  }
}

/* Meldungen: Hinweise oben in der Mitte, Großes kurz mitten im Bild */
struct Einblendungen: View {
  @Environment(Modell.self) private var m
  /* am iPhone liegt oben in der Fahrt die Bedienleiste: Hinweise darunter */
  private func oben(_ h: CGFloat) -> CGFloat {
    #if os(tvOS)
    h * 0.05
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
            if let k = e.kopf { Text(k).schild(h * 0.02) }
            Text(e.text).font(.manrope(h * 0.036, .semibold))
          }
          .padding(.horizontal, h * 0.04).padding(.vertical, h * 0.02)
          .background(Farbe.glas, in: RoundedRectangle(cornerRadius: h * 0.03)).overlay(RoundedRectangle(cornerRadius: h * 0.03).stroke(Farbe.linie))
          .padding(.top, oben(h)).frame(maxWidth: .infinity).transition(.move(edge: .top).combined(with: .opacity))
        }
      }
      .animation(.spring(duration: 0.5), value: m.hinweis).animation(.spring(duration: 0.4), value: m.grossText)
    }
    .allowsHitTesting(false)
  }
}
