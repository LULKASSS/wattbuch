/* Lobby: die gewählte Runde groß, ihr Höhenprofil, die Geräte. Lostreten startet. */
import SwiftUI
import WattbuchKern

struct Lobby: View {
  @Environment(Modell.self) private var m
  @State private var blatt = false
  @FocusState private var fokus: Int?
  var body: some View {
    GeometryReader { g in
      let h = mass(g.size), st = m.runden.indices.contains(m.wahl) ? m.runden[m.wahl] : nil
      VStack(alignment: .leading, spacing: h * 0.02) {
        HStack {
          Spacer()
          Button { blatt = true } label: { GeraeteZeile() }.buttonStyle(Zeilenknopf())
        }
        Spacer()
        if let st {
          Text(m.rev ? "Runde · andersherum" : "Runde").schild(h * 0.02)
          Text(st.name).gross(h * 0.11).lineLimit(1).minimumScaleFactor(0.5)
          HStack(spacing: h * 0.04) {
            Zahl(wert: fmt(st.dist / 1000, 1), einheit: "km", h: h)
            Zahl(wert: fmt(st.gain), einheit: "Hm", h: h)
            if let r = m.rivaleDauer { Zahl(wert: zeit(Double(r)), einheit: "Bestzeit", h: h) }
          }
          if let b = m.bahn { Profil(bahn: b, ort: nil).frame(height: h * 0.2).padding(.top, h * 0.02) }
        }
        /* Die Runden nebeneinander: Am Fernseher wählt schon der Fokus, sonst ein Tipp */
        ScrollViewReader { rolle in
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: h * 0.016) {
              ForEach(Array(m.runden.enumerated()), id: \.element.id) { i, r in
                Button { if fokus == i { m.losfahren() } else { m.waehle(i) } } label: {   // am Fernseher wählt der Fokus, der Klick fährt los
                  VStack(alignment: .leading, spacing: h * 0.004) {
                    Text(r.name).font(.system(size: h * 0.026, weight: .semibold)).lineLimit(1)
                    Text(fmt(r.dist / 1000, 1) + " km · " + fmt(r.gain) + " Hm").font(.system(size: h * 0.02, weight: .medium)).opacity(0.75)
                  }
                  .frame(width: h * 0.3, alignment: .leading)
                }
                .buttonStyle(Rundenknopf(h: h, gewaehlt: i == m.wahl)).focused($fokus, equals: i).id(i)
              }
            }
            .padding(.vertical, h * 0.015).padding(.horizontal, h * 0.01)
          }
          .onChange(of: fokus) { _, i in if let i, i != m.wahl { m.waehle(i) }; if let i { withAnimation { rolle.scrollTo(i, anchor: .center) } } }
        }
        .padding(.horizontal, -h * 0.01).padding(.top, h * 0.01)
        HStack(spacing: h * 0.025) {
          Button("Losfahren") { m.losfahren() }.buttonStyle(Knopf(h: h, haupt: true))
          Button("Andersherum") { m.waehle(m.wahl, rev: !m.rev) }.buttonStyle(Knopf(h: h))
          Button("Geräte") { blatt = true }.buttonStyle(Knopf(h: h))
        }
        .padding(.top, h * 0.012)
      }
      .padding(.horizontal, g.size.width * 0.05).padding(.vertical, g.size.height * 0.05)
    }
    .defaultFocus($fokus, m.wahl)
    .sheet(isPresented: $blatt) { GeraeteBlatt() }
    .onAppear { if let g = m.geraete, g.gemerkt[.rolle] == nil { blatt = true } }   // erster Start: gleich die Rolle wählen
  }
}

struct Zahl: View {
  let wert: String, einheit: String, h: CGFloat
  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: h * 0.008) {
      Text(wert).gross(h * 0.05)
      Text(einheit).font(.system(size: h * 0.022, weight: .medium)).foregroundStyle(Farbe.fg2)
    }
  }
}

/* Eine Runde in der Reihe: gewählt = heller Rand, im Fokus = gefüllt */
struct Rundenknopf: ButtonStyle {
  let h: CGFloat, gewaehlt: Bool
  @Environment(\.isFocused) private var fokus
  func makeBody(configuration c: Configuration) -> some View {
    c.label.padding(.horizontal, h * 0.024).padding(.vertical, h * 0.016)
      .foregroundStyle(fokus ? Farbe.grund : gewaehlt ? Farbe.fg : Farbe.fg2)
      .background(fokus ? Farbe.bernstein : Farbe.glas, in: RoundedRectangle(cornerRadius: h * 0.022))
      .overlay(RoundedRectangle(cornerRadius: h * 0.022).stroke(gewaehlt ? Farbe.bernstein : Farbe.linie, lineWidth: gewaehlt ? 2 : 1))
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
    c.label.font(.system(size: h * 0.026, weight: .semibold))
      .padding(.horizontal, h * 0.035).padding(.vertical, h * 0.018)
      .foregroundStyle(fokus ? Farbe.grund : haupt ? Farbe.bernstein : Farbe.fg)
      .background(fokus ? Farbe.bernstein : Farbe.glas, in: Capsule())
      .overlay(Capsule().stroke(haupt ? Farbe.bernstein : Farbe.linie, lineWidth: haupt ? 2 : 1))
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
