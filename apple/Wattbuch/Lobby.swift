/* Lobby: die gewählte Runde groß, ihr Höhenprofil, die Geräte. Lostreten startet. */
import SwiftUI
import WattbuchKern

struct Lobby: View {
  @Environment(Modell.self) private var m
  @State private var blatt = false
  @FocusState private var fokus: Int?
  var body: some View {
    GeometryReader { g in
      let h = mass(g.size), st = m.art == .runde && m.runden.indices.contains(m.wahl) ? m.runden[m.wahl] : nil
      VStack(alignment: .leading, spacing: 0) {
        HStack {
          Spacer()
          Button { blatt = true } label: { GeraeteZeile() }.buttonStyle(Zeilenknopf())
        }
        Spacer(minLength: 0)
        if m.art == .frei {
          Text(m.plan.map { "Coach · heute \($0.art == .frei ? "locker" : $0.art.name)" } ?? "Coach").schild(h * 0.02)
          Text(m.titel).gross(h * 0.15).lineLimit(1).minimumScaleFactor(0.5).shadow(color: .black.opacity(0.35), radius: h * 0.02)
          HStack(alignment: .top, spacing: h * 0.05) { Stapel(wert: fmt(m.z.ziel), einheit: "Watt Niveau", h: h); Stapel(wert: fmt(m.z.ftp), einheit: "FTP", h: h) }.padding(.top, h * 0.01)
        } else if m.art == .test {
          Text("Rampe · jede Minute 20 Watt mehr").schild(h * 0.02)
          Text(m.titel).gross(h * 0.15).lineLimit(1).minimumScaleFactor(0.5).shadow(color: .black.opacity(0.35), radius: h * 0.02)
          HStack(alignment: .top, spacing: h * 0.05) { Stapel(wert: fmt(max(100, m.z.ftp / 2)), einheit: "Watt zum Start", h: h); Stapel(wert: fmt(m.z.ftp), einheit: "FTP bisher", h: h) }.padding(.top, h * 0.01)
        }
        if let st {
          Text(m.rev ? "Runde · andersherum" : "Runde").schild(h * 0.02)
          Text(st.name).gross(h * 0.15).lineLimit(1).minimumScaleFactor(0.5).shadow(color: .black.opacity(0.35), radius: h * 0.02)
          HStack(alignment: .top, spacing: h * 0.05) {
            Stapel(wert: fmt((m.bahn?.dist ?? st.dist) / 1000, 1), einheit: "km", h: h)
            Stapel(wert: fmt(m.bahn?.gain ?? st.gain), einheit: "Höhenmeter", h: h)
            if let min = m.minuten { Stapel(wert: String(min), einheit: "Minuten", h: h) }
            if let r = m.rivaleDauer { Stapel(wert: zeit(Double(r)), einheit: "Bestzeit", h: h) }
          }
          .padding(.top, h * 0.01)
        }
        HStack(spacing: h * 0.03) {
          Button("Losfahren") { m.losfahren() }.buttonStyle(Knopf(h: h, haupt: true))
          /* Ohne verbundene Rolle gleich daneben der Weg zu den Geräten (am Fernseher war er zu versteckt) */
          if !m.sim && m.z.geraete[.rolle] != .an { Button("Rolle verbinden") { blatt = true }.buttonStyle(Knopf(h: h)) }
          else { Text("oder einfach lostreten").font(.manrope(h * 0.024, .medium)).foregroundStyle(Farbe.fg2) }
        }
        .padding(.top, h * 0.045)
        Spacer(minLength: 0)
        /* Die Runden nebeneinander: Am Fernseher wählt schon der Fokus, ein Klick fährt los */
        ScrollViewReader { rolle in
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: h * 0.016) {
              Button { if fokus == -1 || m.art == .frei { m.losfahren() } else { m.waehleFrei() } } label: {
                VStack(alignment: .leading, spacing: h * 0.004) {
                  Text("Freie Fahrt").font(.manrope(h * 0.028, .bold)).lineLimit(1)
                  Text("Coach führt").font(.manrope(h * 0.02, .medium)).opacity(0.8)
                  Rectangle().fill(Farbe.hell).frame(height: max(2, h * 0.002)).frame(height: h * 0.055, alignment: .bottom).padding(.top, h * 0.008)
                }
                .frame(width: h * 0.22, alignment: .leading)
              }
              .buttonStyle(Rundenknopf(h: h, gewaehlt: m.art == .frei)).focused($fokus, equals: -1).id(-1)
              ForEach(Array(m.runden.enumerated()), id: \.element.id) { i, r in
                Button { if fokus == i { m.losfahren() } else { m.waehle(i) } } label: {
                  VStack(alignment: .leading, spacing: h * 0.004) {
                    Text(r.name).font(.manrope(h * 0.028, .bold)).lineLimit(1)
                    Text(fmt(r.dist / 1000, 1) + " km · " + fmt(r.gain) + " Hm").font(.manrope(h * 0.02, .medium)).opacity(0.8)
                    if m.profile.indices.contains(i) { Profil(bahn: m.profile[i], ort: nil).frame(height: h * 0.055).padding(.top, h * 0.008) }
                  }
                  .frame(width: h * 0.3, alignment: .leading)
                }
                .buttonStyle(Rundenknopf(h: h, gewaehlt: m.art == .runde && i == m.wahl)).focused($fokus, equals: i).id(i)
              }
              Button { if fokus == -2 || m.art == .test { m.losfahren() } else { m.waehleTest() } } label: {
                VStack(alignment: .leading, spacing: h * 0.004) {
                  Text("FTP-Test").font(.manrope(h * 0.028, .bold)).lineLimit(1)
                  Text("bis nichts mehr geht").font(.manrope(h * 0.02, .medium)).opacity(0.8)
                  HStack(alignment: .bottom, spacing: h * 0.004) { ForEach(0..<9, id: \.self) { i in Rectangle().fill(Farbe.hell.opacity(0.85)).frame(width: h * 0.012, height: h * 0.055 * CGFloat(i + 2) / 10) } }.frame(height: h * 0.055, alignment: .bottom).padding(.top, h * 0.008)
                }
                .frame(width: h * 0.22, alignment: .leading)
              }
              .buttonStyle(Rundenknopf(h: h, gewaehlt: m.art == .test)).focused($fokus, equals: -2).id(-2)
              if m.art == .runde { Button(m.rev ? "Andersherum ✓" : "Andersherum") { m.waehle(m.wahl, rev: !m.rev) }.buttonStyle(Knopf(h: h)).padding(.leading, h * 0.02) }
              Button("Geräte") { blatt = true }.buttonStyle(Knopf(h: h))
              #if os(iOS)
              if !m.strava.verbunden && !m.sim { Button("Strava") { m.strava.verbinden() }.buttonStyle(Knopf(h: h)) }
              #endif
            }
            .padding(.vertical, h * 0.02).padding(.horizontal, h * 0.012)
          }
          .onChange(of: fokus) { _, i in
            guard let i else { return }
            if i == -1 { if m.art != .frei { m.waehleFrei() } } else if i == -2 { if m.art != .test { m.waehleTest() } } else if m.art != .runde || i != m.wahl { m.waehle(i) }
            withAnimation { rolle.scrollTo(i, anchor: .center) }
          }
        }
        .padding(.horizontal, -h * 0.012)
      }
      .compositingGroup().shadow(color: .black.opacity(0.45), radius: h * 0.018, y: h * 0.005)   // hebt alles von der Welt ab
      .padding(.horizontal, g.size.width * 0.05).padding(.vertical, g.size.height * 0.05)
    }
    .defaultFocus($fokus, m.art == .frei ? -1 : m.art == .test ? -2 : m.wahl)
    .fullScreenCover(isPresented: $blatt) { GeraeteBlatt() }
    .onAppear { if let g = m.geraete, g.gemerkt[.rolle] == nil { blatt = true } }   // erster Start: gleich die Rolle wählen
  }
}

/* Große Zahl mit der Einheit darunter, wie in der Lobby am Mac */
struct Stapel: View {
  let wert: String, einheit: String, h: CGFloat
  var body: some View {
    VStack(alignment: .leading, spacing: h * 0.002) {
      Text(wert).gross(h * 0.055)
      Text(einheit).font(.manrope(h * 0.024, .medium)).foregroundStyle(Farbe.fg2)
    }
  }
}

struct Zahl: View {
  let wert: String, einheit: String, h: CGFloat
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: h * 0.008) {
      Text(wert).gross(h * 0.05)
      Text(einheit).font(.manrope(h * 0.022, .medium)).foregroundStyle(Farbe.fg2)
    }
  }
}

/* Eine Runde in der Reihe: gewählt = heller Rand, im Fokus = gefüllt */
struct Rundenknopf: ButtonStyle {
  let h: CGFloat, gewaehlt: Bool
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    c.label.padding(.horizontal, h * 0.024).padding(.vertical, h * 0.016)
      .foregroundStyle(fokus || gewaehlt ? Farbe.fg : Farbe.fg2)
      .background(Color(red: 28 / 255, green: 20 / 255, blue: 40 / 255).opacity(fokus || gewaehlt ? 0.82 : 0.6), in: RoundedRectangle(cornerRadius: h * 0.022))
      .overlay(RoundedRectangle(cornerRadius: h * 0.022).stroke(fokus || gewaehlt ? Farbe.bernstein : Farbe.linie, lineWidth: fokus ? 4 : gewaehlt ? 2 : 1))
      .offset(y: fokus || gewaehlt ? -h * 0.01 : 0)
      .scaleEffect(fokus ? 1.05 : c.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.2), value: fokus)
  }
}
/* Die Geräte-Zeile oben rechts als Knopf */
struct Zeilenknopf: ButtonStyle {
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    c.label.overlay(Capsule().stroke(Farbe.bernstein, lineWidth: fokus ? 3 : 0)).scaleEffect(fokus ? 1.06 : 1).animation(.easeOut(duration: 0.2), value: fokus)
  }
}

struct Knopf: ButtonStyle {
  let h: CGFloat; var haupt = false
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    c.label.font(.manrope(haupt ? h * 0.034 : h * 0.026, haupt ? .bold : .semibold))
      .padding(.horizontal, h * 0.035).padding(.vertical, h * 0.018)
      .padding(.horizontal, haupt ? h * 0.05 : 0).padding(.vertical, haupt ? h * 0.014 : 0)
      .foregroundStyle(fokus || haupt ? Farbe.tinte : Farbe.fg)
      .background(fokus ? Farbe.bernstein : haupt ? Farbe.fg : Farbe.glas, in: Capsule())
      .overlay(Capsule().stroke(haupt ? Farbe.bernstein : Farbe.linie, lineWidth: haupt ? 3 : 1))
      .scaleEffect(fokus ? 1.06 : c.isPressed ? 0.97 : 1)
      .animation(.easeOut(duration: 0.2), value: fokus)
  }
}

/* Höhenprofil der Runde; ort = wo der Fahrer ist (m) */
struct Profil: View {
  let bahn: Bahn, ort: Double?
  var body: some View {
    Canvas { ctx, size in
      let e = bahn.ele; guard e.count > 1, let lo = e.min(), let hi = e.max() else { return }
      let spanne = max(hi - lo, 30), n = min(e.count, 400)
      func punkt(_ k: Int) -> CGPoint {
        let i = k * (e.count - 1) / (n - 1)
        return CGPoint(x: size.width * CGFloat(k) / CGFloat(n - 1), y: size.height * (1 - 0.1 - 0.8 * CGFloat((e[i] - lo) / spanne)))
      }
      var linie = Path(); linie.move(to: punkt(0)); for k in 1..<n { linie.addLine(to: punkt(k)) }
      var flaeche = linie; flaeche.addLine(to: CGPoint(x: size.width, y: size.height)); flaeche.addLine(to: CGPoint(x: 0, y: size.height)); flaeche.closeSubpath()
      ctx.fill(flaeche, with: .linearGradient(Gradient(colors: [Farbe.bernstein.opacity(0.28), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
      ctx.stroke(linie, with: .color(Farbe.hell), lineWidth: max(2, size.height * 0.018))
      if let ort {   // schon gefahren: kräftiger gefüllt
        let x = size.width * CGFloat(min(max(ort / max(bahn.dist, 1), 0), 1))
        ctx.drawLayer { l in l.clip(to: Path(CGRect(x: 0, y: 0, width: x, height: size.height))); l.fill(flaeche, with: .color(Farbe.bernstein.opacity(0.35))) }
      }
    }
    .overlay(alignment: .topLeading) {
      if let ort {
        GeometryReader { g in
          let e = bahn.ele, lo = e.min() ?? 0, spanne = max((e.max() ?? 0) - lo, 30), r = g.size.height * 0.07
          Circle().fill(Farbe.fg).frame(width: r * 2, height: r * 2)
            .position(x: g.size.width * CGFloat(min(max(ort / max(bahn.dist, 1), 0), 1)), y: g.size.height * (1 - 0.1 - 0.8 * CGFloat((eleAt(bahn, ort) - lo) / spanne)))
        }
      }
    }
  }
}
