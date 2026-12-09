/* Anzeige der Fahrt, lesbar aus zwei Metern: Alles wächst mit dem Bildschirm. Watt groß in der Farbe der Lage
   (grün im Ziel ±5 %, bernstein darunter, rot darüber), darunter das Ziel; Tempo, Puls, Kadenz mit dem Schnitt der
   Fahrt; oben rechts die Uhr, darunter der Coach. Fernbedienung: Play/Pause = Pause, links/rechts = Ziel,
   hoch = Coach, runter = Watt halten, Menü = beenden (zweimal). */
import SwiftUI
import WattbuchKern

struct FahrtAnsicht: View {
  @Environment(Modell.self) private var m
  @State private var endeFrage = false
  @FocusState private var fokus: Bool

  var body: some View {
    GeometryReader { g in
      let h = mass(g.size), z = m.z
      ZStack {
        if z.phase == .done { Ergebnisbild(h: h) } else { fahrt(h, z) }
        if z.phase == .count { Text(String(Int(z.count.rounded(.up)))).gross(h * 0.36).contentTransition(.numericText()).animation(.snappy, value: Int(z.count.rounded(.up))) }
      }
      .padding(.horizontal, g.size.width * 0.05).padding(.vertical, g.size.height * 0.05)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .focusable().focused($fokus).onAppear { fokus = true }
    #if os(tvOS)
    .onPlayPauseCommand { m.befehl(.pause()) }
    .onMoveCommand { r in
      switch r { case .left: m.befehl(.stufe(-10)); case .right: m.befehl(.stufe(10)); case .up: m.befehl(.coach); case .down: m.befehl(.halten); default: break }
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
    .font(.system(size: 17, weight: .semibold)).buttonStyle(.plain)
    .padding(.horizontal, 20).padding(.vertical, 10).background(Farbe.glas, in: Capsule()).overlay(Capsule().stroke(Farbe.linie)).padding(.top, 8)
  }
  #endif
  private func beenden() {
    if m.z.phase == .count { m.befehl(.abbruch) }
    else if m.z.phase == .done { m.befehl(.lobby) }
    else if endeFrage { endeFrage = false; m.befehl(.ende) }
    else { endeFrage = true; Task { try? await Task.sleep(for: .seconds(4)); endeFrage = false } }
  }

  @ViewBuilder private func fahrt(_ h: CGFloat, _ z: Zustand) -> some View {
    let watt = z.w ?? 0, lg = lage(watt, z.ziel)
    let farbe = z.phase != .ride || z.pause ? Farbe.fg : lg == .ok ? Farbe.gut : lg == .drunter ? Farbe.bernstein : Farbe.rot
    VStack(spacing: 0) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: h * 0.006) {
          Text(fmt(z.s / 1000, 1) + " km").gross(h * 0.06)
          if let b = m.bahn { Text("von " + fmt(b.dist / 1000, 1) + " · " + fmt(z.up) + " Hm").font(.system(size: h * 0.026, weight: .medium)).foregroundStyle(Farbe.fg2) }
          if let gap = z.gap { Text((gap <= 0 ? "−" : "+") + zeit(abs(gap)) + " zur Bestzeit").font(.system(size: h * 0.03, weight: .semibold)).foregroundStyle(gap <= 0 ? Farbe.gut : Farbe.fg2).padding(.top, h * 0.01) }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: h * 0.006) {
          Text(zeit(z.t)).gross(h * 0.09)
          if let st = z.testStufe { Text("Stufe \(st)").schild(h * 0.024) }
          else {
            Text(z.coach ? (z.warm > 0 ? "Einrollen · " + zeit(z.warm) : "Coach") : "Eigenes Ziel").schild(h * 0.022).foregroundStyle(z.coach ? Farbe.bernstein : Farbe.fg2)
          }
          Text(z.pause ? "Pause" : z.halten ? "Watt halten" : "").font(.system(size: h * 0.026, weight: .semibold)).foregroundStyle(z.pause ? Farbe.bernstein : Farbe.fg2)
          if endeFrage { Text("Nochmal drücken: beenden").font(.system(size: h * 0.026, weight: .semibold)).foregroundStyle(Farbe.rot) }
        }
      }
      Spacer(minLength: 0)
      /* Watt und Ziel */
      VStack(spacing: -h * 0.02) {
        HStack(alignment: .firstTextBaseline, spacing: h * 0.012) {
          Text(z.w.map { fmt($0) } ?? "–").gross(h * 0.3).foregroundStyle(farbe).contentTransition(.numericText()).animation(.easeOut(duration: 0.25), value: farbe)
          Text("W").font(.system(size: h * 0.06, weight: .semibold)).foregroundStyle(Farbe.fg2)
        }
        HStack(spacing: h * 0.02) {
          Text("Ziel " + fmt(z.ziel) + " W").font(.system(size: h * 0.05, weight: .semibold))
          if let s = z.mittel.w { Text("Ø " + fmt(s)).font(.system(size: h * 0.034, weight: .medium)).foregroundStyle(Farbe.fg2) }
        }
      }
      Spacer(minLength: 0)
      HStack(alignment: .bottom, spacing: h * 0.05) {
        Wert(wert: fmt(z.v * 3.6, 1), einheit: "km/h", schnitt: z.mittel.kmh.map { fmt($0, 1) }, farbe: z.v * 3.6 >= 38 ? Farbe.hell : Farbe.fg, h: h)
        Wert(wert: z.hr.map { fmt($0) } ?? "–", einheit: "Puls", schnitt: z.mittel.hr.map { fmt($0) }, farbe: Farbe.fg, h: h)
        Wert(wert: z.cad.map { fmt($0) } ?? "–", einheit: "U/min", schnitt: z.mittel.cad.map { fmt($0) }, farbe: Farbe.fg, h: h)
        Wert(wert: fmt(z.grade, 1), einheit: "%", schnitt: nil, farbe: z.grade >= 6 ? Farbe.rot : z.grade >= 2.5 ? Farbe.bernstein : z.grade <= -1 ? Farbe.kuehl : Farbe.fg, h: h)
        if let b = m.bahn { Profil(bahn: b, ort: z.s).frame(height: h * 0.16).frame(maxWidth: .infinity) }
      }
    }
  }
}

struct Wert: View {
  let wert: String, einheit: String, schnitt: String?, farbe: Color, h: CGFloat
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: h * 0.008) {
        Text(wert).gross(h * 0.1).foregroundStyle(farbe).contentTransition(.numericText())
        Text(einheit).font(.system(size: h * 0.026, weight: .medium)).foregroundStyle(Farbe.fg2)
      }
      Text(schnitt.map { "Ø " + $0 } ?? " ").font(.system(size: h * 0.028, weight: .medium)).foregroundStyle(Farbe.fg2)
    }
    .fixedSize()
  }
}

/* Vorläufig: nach der Fahrt das Ergebnis. Später geht es wie am Mac gleich in die Fahrten, mit ihr offen. */
struct Ergebnisbild: View {
  @Environment(Modell.self) private var m
  let h: CGFloat
  var body: some View {
    VStack(spacing: h * 0.03) {
      if let e = m.z.ergebnis {
        Text(e.testLief ? "FTP-Test" : e.ganz ? "Runde geschafft" : "Fahrt beendet").schild(h * 0.024)
        Text(e.ftpTest.map { fmt($0.ftp) + " W" } ?? zeit(Double(e.zeit))).gross(h * 0.2)
        if let d = e.abstand { Text(fmt(abs(d)) + " s " + (d < 0 ? "schneller als je zuvor" : "über deiner Bestzeit")).font(.system(size: h * 0.04, weight: .semibold)).foregroundStyle(d < 0 ? Farbe.gut : Farbe.fg2) }
        HStack(spacing: h * 0.06) {
          Zahl(wert: fmt(e.km, 1), einheit: "km", h: h); Zahl(wert: fmt(e.hm), einheit: "Hm", h: h); Zahl(wert: fmt(e.avgW), einheit: "W im Schnitt", h: h)
        }
      }
      Button("Weiter") { m.befehl(.lobby) }.buttonStyle(Knopf(h: h, haupt: true)).padding(.top, h * 0.03)
    }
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
    m.z.phase == .lobby ? h * 0.05 : 64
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
            Text(e.text).font(.system(size: h * 0.036, weight: .semibold))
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
