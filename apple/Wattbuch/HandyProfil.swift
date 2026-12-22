/* Profil: die eigenen Werte (FTP, Gewicht, Zonen), der Coach nach eigenem Geschmack, die Saison und die Verbindungen.
   Was hier steht, geht über iCloud zum Apple TV und gilt dort ab der nächsten Fahrt. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct ProfilSeite: View {
  @Environment(Modell.self) private var m
  @State private var ziel = false
  @State private var zonenAuf = false
  @State private var garmin = false
  @State private var trennen = false
  var body: some View {
    VStack(spacing: 14) {
      Titel(text: "Profil")
      HStack(spacing: 10) {
        Karte(eng: true) {
          VStack(alignment: .leading, spacing: 12) {
            Kennwert(zahl: fmt(m.werte.ftp), einheit: "W", schild: "FTP", pt: 40)
            Text("\(fmt(m.werte.ftp / max(m.werte.weight, 1), 2)) W/kg").font(.manrope(13, .semibold)).foregroundStyle(Farbe.hell)
            Zweiknopf { m.setze(ftp: m.werte.ftp + $0) }
          }
        }
        Karte(eng: true) {
          VStack(alignment: .leading, spacing: 12) {
            Kennwert(zahl: fmt(m.werte.weight, 1), einheit: "kg", schild: "Gewicht", pt: 40)
            Text("Rad \(fmt(m.werte.bike, 1)) kg").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2)
            Zweiknopf { m.setze(gewicht: m.werte.weight + $0 * 0.5) }
          }
        }
      }
      if let g = m.garmin.buch.letzter(.gewicht, heute: heuteTag(), tage: 30)?.wert, abs(g - m.werte.weight) >= 0.5 {
        Button { m.setze(gewicht: (g * 10).rounded() / 10) } label: { Karte(eng: true) { Hinweiszeile(bild: "scalemass.fill", text: "\(fmt(g, 1)) kg laut Garmin", wert: "Übernehmen", farbe: Farbe.bernstein) } }.buttonStyle(.plain)
      }
      Karte {
        VStack(alignment: .leading, spacing: 12) {
          Button { withAnimation(.easeOut(duration: 0.2)) { zonenAuf.toggle() } } label: {
            HStack(spacing: 3) {
              ForEach(ZONEN.indices, id: \.self) { i in
                VStack(spacing: 5) {
                  Capsule().fill(Ton.zonen[i]).frame(height: 5)
                  Text(ZONEN[i].bis.isFinite ? fmt(runde(ZONEN[i].bis * m.werte.ftp)) : "+").font(.manrope(11, .bold)).foregroundStyle(Farbe.fg2).frame(maxWidth: .infinity, alignment: .trailing)
                }
              }
            }.contentShape(Rectangle())
          }.buttonStyle(.plain)
          if zonenAuf {
            ForEach(ZONEN.indices, id: \.self) { i in
              let von = i == 0 ? 0 : runde(ZONEN[i - 1].bis * m.werte.ftp)
              HStack { Circle().fill(Ton.zonen[i]).frame(width: 8, height: 8); Text(ZONEN[i].name).font(.manrope(14.5, .semibold)); Spacer(); Text(ZONEN[i].bis.isFinite ? "\(fmt(von))–\(fmt(runde(ZONEN[i].bis * m.werte.ftp))) W" : "ab \(fmt(von)) W").font(.sora(14, .semibold)).foregroundStyle(Farbe.fg2) }
            }
          }
        }
      }
      coach
      saison
      verbindungen
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
    .sheet(isPresented: $garmin) { GarminBlatt() }
  }
  /* Garmin: Stand, neu verbinden, wenn der Schlüssel abgelaufen ist, Trennen in zwei Tipps */
  private var garminZeile: some View {
    let g = m.garmin, text = switch g.stand { case .aus: "Nicht verbunden"; case .laedt: "Wird geholt"; case .schluessel: "Schlüssel abgelaufen"; case .warten: "Garmin bremst, später weiter"; case .fehler: "Gerade nicht erreichbar"; case .da: g.am.map { "Geholt " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Verbunden" }
    return HStack {
      VStack(alignment: .leading, spacing: 3) { Text("Garmin").font(.sora(17, .semibold)); Text(text).font(.manrope(13)).foregroundStyle(g.stand == .da ? Farbe.gut : g.stand == .schluessel ? Farbe.bernstein : Farbe.fg2).lineLimit(1) }
      Spacer()
      if !m.sim && (!g.verbunden || g.stand == .schluessel) { Button("Verbinden") { garmin = true }.font(.manrope(15, .bold)).foregroundStyle(Ton.grund).padding(.horizontal, 18).padding(.vertical, 10).background(Farbe.bernstein, in: Capsule()) }
      else if g.verbunden { Button(trennen ? "Wirklich trennen" : "Trennen") { if trennen { g.trenne(); trennen = false } else { trennen = true } }.font(.manrope(14, .semibold)).foregroundStyle(trennen ? Farbe.rot : Farbe.fg2).padding(.vertical, 8) }
    }
  }

  /* Der Coach: wie hoch er ansetzt, ob und wie oft er wechselt, was die Rolle tut */
  private var coach: some View {
    let w = m.werte, mal = w.coachMal ?? 1, stufe = Int(((mal - 1) * 100).rounded()), art = w.wechsel ?? 1, ohne = Set(w.wechselOhne ?? [])
    let niveau = m.plan.flatMap { $0.art == .test ? nil : $0.watt } ?? grundFuer(w.ftp, minuten: 60)
    return Karte {
      VStack(alignment: .leading, spacing: 16) {
        Kopf(text: "Coach")
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("Niveau heute").font(.manrope(16, .semibold))
            Text(stufe == 0 ? "wie berechnet" : stufe > 0 ? "\(stufe) % strenger" : "\(-stufe) % milder").font(.manrope(12.5)).foregroundStyle(stufe == 0 ? Farbe.fg2 : Farbe.bernstein)
          }
          Spacer()
          Stufen(zahl: fmt(max(60, w5(niveau * mal))), einheit: "W") { r in m.aendere { $0.coachMal = min(1.15, max(0.85, (Double(stufe) + r * 5) / 100 + 1)) } }
        }
        Trenner()
        VStack(alignment: .leading, spacing: 10) {
          Text("Wechsel").font(.manrope(16, .semibold))
          Wahlreihe(namen: ["Aus", "Normal", "Oft"], wahl: Binding(get: { art }, set: { n in m.aendere { $0.wechsel = n } }))
          if art != 0 {
            HStack(spacing: 8) {
              ForEach(["Antritt", "Tempo", "Treppe"], id: \.self) { n in
                let k = n.lowercased(), an = !ohne.contains(k)
                Button { m.aendere { x in var o = Set(x.wechselOhne ?? []); if an { if o.count < 2 { o.insert(k) } } else { o.remove(k) }; x.wechselOhne = o.sorted() } } label: {
                  Text(n).font(.manrope(13.5, .bold)).foregroundStyle(an ? Farbe.fg : Farbe.fg2.opacity(0.55)).frame(maxWidth: .infinity).padding(.vertical, 9)
                    .background(an ? Farbe.bernstein.opacity(0.22) : Ton.mulde, in: Capsule()).overlay(Capsule().strokeBorder(an ? Farbe.bernstein.opacity(0.7) : Farbe.linie))
                }.buttonStyle(.plain)
              }
            }
          }
        }
        Trenner()
        Schalter(name: "Endspurt", unter: "letzte Minute einer Runde", an: w.endspurt != false) { m.aendere { $0.endspurt = w.endspurt == false } }
        Trenner()
        Schalter(name: "Watt halten", unter: "die Rolle regelt aufs Ziel", an: w.erg != false) { m.aendere { $0.erg = w.erg == false } }
        Trenner()
        HStack {
          VStack(alignment: .leading, spacing: 2) { Text("Steigung").font(.manrope(16, .semibold)); Text("so stark spürt man sie").font(.manrope(12.5)).foregroundStyle(Farbe.fg2) }
          Spacer()
          Stufen(zahl: fmt(w.diff * 100), einheit: "%") { r in m.aendere { $0.diff = min(1, max(0, (($0.diff + r * 0.1) * 10).rounded() / 10)) } }
        }
      }
    }
  }
  @ViewBuilder private var saison: some View {
    if let s = m.saison, m.plan != nil {
      NavigationLink(value: Wohin.saison) {
        Karte { HStack { VStack(alignment: .leading, spacing: 3) { Text("Saison").schild(10.5); Text("\(fmt(s.ziel)) \(s.art == .ftp ? "W" : "km") bis \(tagText(tagAus(s.bis), "d. MMMM"))").font(.sora(17, .semibold)) }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Farbe.fg2) } }
      }.buttonStyle(.plain)
    } else {
      Button { ziel = true } label: {
        Karte { HStack { VStack(alignment: .leading, spacing: 3) { Text("Saison").schild(10.5); Text("Ziel setzen").font(.sora(17, .semibold)) }; Spacer(); Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Farbe.bernstein) } }
      }.buttonStyle(.plain)
    }
  }
  private var verbindungen: some View {
    Karte {
      VStack(spacing: 16) {
        garminZeile
        Trenner()
        HStack {
          VStack(alignment: .leading, spacing: 3) { Text("Strava").font(.sora(17, .semibold)); Text(m.strava.verbunden ? "Verbunden" : "Nicht verbunden").font(.manrope(13)).foregroundStyle(m.strava.verbunden ? Farbe.gut : Farbe.fg2) }
          Spacer()
          if !m.strava.verbunden && !m.sim { Button("Verbinden") { m.strava.verbinden() }.font(.manrope(15, .bold)).foregroundStyle(Ton.grund).padding(.horizontal, 18).padding(.vertical, 10).background(Farbe.bernstein, in: Capsule()) }
          else if m.strava.verbunden { Circle().fill(Farbe.gut).frame(width: 9, height: 9) }
        }
        Trenner()
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            Text("iCloud").font(.sora(17, .semibold))
            TimelineView(.periodic(from: .now, by: 30)) { _ in
              Text(m.wolke == false ? "Nicht angemeldet" : m.abgleichAm.map { "Abgeglichen " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Noch nicht abgeglichen")
                .font(.manrope(13)).foregroundStyle(m.abgleichAm != nil ? Farbe.gut : Farbe.fg2)
            }
          }
          Spacer()
          if m.abgleichAm != nil { Circle().fill(Farbe.gut).frame(width: 9, height: 9) }
        }
      }
    }
  }
}
/* − und + nebeneinander, über die ganze Breite */
private struct Zweiknopf: View {
  let um: (Double) -> Void
  var body: some View {
    HStack(spacing: 8) {
      ForEach([-1.0, 1.0], id: \.self) { r in
        Button { um(r) } label: { Image(systemName: r < 0 ? "minus" : "plus").font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity).frame(height: 40).background(Ton.mulde, in: Capsule()).overlay(Capsule().stroke(Farbe.linie)) }
          .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
      }
    }
  }
}
#endif
