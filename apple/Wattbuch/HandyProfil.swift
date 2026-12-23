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
    Blatt(bild: Landschaft(licht: .um(Date()), zug: .huegel(17), kamm: 170, saat: 17, linie: false), hoehe: 300) {
      Himmelwort(klein: "FTP", unter: "\(fmt(m.werte.ftp / max(m.werte.weight, 1), 2)) W/kg", gross: fmt(m.werte.ftp), einheit: "W", pt: 74).padding(.top, 30)
    } inhalt: {
      VStack(spacing: 14) {
        einstellen("FTP", nil, fmt(m.werte.ftp), "W") { m.setze(ftp: m.werte.ftp + $0) }
        Trenner()
        einstellen("Gewicht", "Rad \(fmt(m.werte.bike, 1)) kg", fmt(m.werte.weight, 1), "kg") { m.setze(gewicht: m.werte.weight + $0 * 0.5) }
      }
      if let g = m.koerper.letzter(.gewicht, heute: heuteTag(), tage: 30)?.wert, abs(g - m.werte.weight) >= 0.5 {
        Button { m.setze(gewicht: (g * 10).rounded() / 10) } label: { Feld { Hinweiszeile(bild: "scalemass.fill", text: "\(fmt(g, 1)) kg gewogen", wert: "Übernehmen", farbe: Farbe.bernstein) } }.buttonStyle(Griff())
      }
      Abschnitt {
        VStack(alignment: .leading, spacing: 12) {
          Button { withAnimation(.snappy(duration: 0.3)) { zonenAuf.toggle() } } label: {
            VStack(alignment: .leading, spacing: 16) {
            HStack { Text("Zonen").font(.sora(21, .semibold)).tracking(-0.5); Spacer(); Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.7)).rotationEffect(.degrees(zonenAuf ? 180 : 0)) }
            HStack(spacing: 3) {
              ForEach(ZONEN.indices, id: \.self) { i in
                VStack(spacing: 5) {
                  Capsule().fill(Ton.zonen[i]).frame(height: 8)
                  Text(ZONEN[i].bis.isFinite ? fmt(runde(ZONEN[i].bis * m.werte.ftp)) : "+").font(.manrope(12.5, .bold)).foregroundStyle(Farbe.fg2).frame(maxWidth: .infinity, alignment: .trailing)
                }
              }
            }
            }.contentShape(Rectangle())
          }.buttonStyle(Griff())
          if zonenAuf {
            ForEach(Zonenart.allCases, id: \.self) { a in
              if a == .puls { Text("Puls").font(.manrope(14, .bold)).foregroundStyle(Farbe.fg2).padding(.top, 8) } else { Text("Watt").font(.manrope(14, .bold)).foregroundStyle(Farbe.fg2).padding(.top, 12) }
              ForEach(a.namen.indices, id: \.self) { i in
                HStack { Circle().fill(a.farben[i]).frame(width: 8, height: 8); Text(a.namen[i]).font(.manrope(14.5, .semibold)); Spacer(); Text(a.grenze(i, a.basis(m))).font(.sora(14, .semibold)).foregroundStyle(Farbe.fg2) }
              }
            }
          }
        }
      }
      if zonenAuf { MaxpulsKarte() }
      coach
      saison
      verbindungen
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
    .sheet(isPresented: $garmin) { GarminBlatt() }
  }
  private func einstellen(_ n: String, _ unter: String?, _ zahl: String, _ e: String, _ um: @escaping (Double) -> Void) -> some View {
    HStack { VStack(alignment: .leading, spacing: 2) { Text(n).font(.manrope(17, .semibold)); if let u = unter { Text(u).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) } }; Spacer(); Stufen(zahl: zahl, einheit: e, um: um) }
  }
  /* Garmin: Stand, neu verbinden, wenn der Schlüssel abgelaufen ist, Trennen in zwei Tipps */
  private var garminZeile: some View {
    let g = m.garmin, text = garminText(g)
    return HStack {
      VStack(alignment: .leading, spacing: 3) { Text("Garmin").font(.sora(17, .semibold)); Text(text).font(.manrope(14)).foregroundStyle(g.stand == .da ? Farbe.gut : g.stand == .schluessel ? Farbe.bernstein : Farbe.fg2).lineLimit(1) }
      Spacer()
      if !m.sim && (!g.verbunden || g.stand == .schluessel) { Button("Verbinden") { garmin = true }.font(.manrope(15, .bold)).foregroundStyle(Ton.grund).padding(.horizontal, 18).padding(.vertical, 10).background(Farbe.bernstein, in: Capsule()) }
      else if g.verbunden { Button(trennen ? "Wirklich trennen" : "Trennen") { if trennen { g.trenne(); trennen = false } else { trennen = true } }.font(.manrope(14, .semibold)).foregroundStyle(trennen ? Farbe.rot : Farbe.fg2).padding(.vertical, 8) }
    }
  }

  private var healthZeile: some View {
    let h = m.health
    return HStack {
      VStack(alignment: .leading, spacing: 3) { Text("Apple Health").font(.sora(17, .semibold)); Text(healthText(h)).font(.manrope(14)).foregroundStyle(h.stand == .da ? Farbe.gut : h.stand == .leer ? Farbe.bernstein : Farbe.fg2).lineLimit(1) }
      Spacer()
      if h.anzubieten { Button("Verbinden") { Task { await h.verbinde() } }.font(.manrope(15, .bold)).foregroundStyle(Ton.grund).padding(.horizontal, 18).padding(.vertical, 10).background(Farbe.bernstein, in: Capsule()) }
      else if h.verbunden { Button("Trennen") { h.trenne() }.font(.manrope(14, .semibold)).foregroundStyle(Farbe.fg2).padding(.vertical, 8) }
    }
  }

  /* Der Coach: wie hoch er ansetzt, ob und wie oft er wechselt, was die Rolle tut */
  private var coach: some View {
    let w = m.werte, mal = w.coachMal ?? 1, stufe = Int(((mal - 1) * 100).rounded()), art = w.wechsel ?? 1, ohne = Set(w.wechselOhne ?? [])
    let niveau = m.plan.flatMap { $0.art == .test ? nil : $0.watt } ?? grundFuer(w.ftp, minuten: 60)
    return Abschnitt {
      VStack(alignment: .leading, spacing: 16) {
        Kopf(text: "Coach")
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("Niveau heute").font(.manrope(16, .semibold))
            Text(stufe == 0 ? "wie berechnet" : stufe > 0 ? "\(stufe) % strenger" : "\(-stufe) % milder").font(.manrope(13.5)).foregroundStyle(stufe == 0 ? Farbe.fg2 : Farbe.bernstein)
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
                }.buttonStyle(Griff())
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
          VStack(alignment: .leading, spacing: 2) { Text("Steigung").font(.manrope(16, .semibold)); Text("so stark spürt man sie").font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }
          Spacer()
          Stufen(zahl: fmt(w.diff * 100), einheit: "%") { r in m.aendere { $0.diff = min(1, max(0, (($0.diff + r * 0.1) * 10).rounded() / 10)) } }
        }
      }
    }
  }
  @ViewBuilder private var saison: some View {
    if let s = m.saison, m.plan != nil {
      NavigationLink(value: Wohin.saison) {
        Abschnitt { HStack { VStack(alignment: .leading, spacing: 3) { Text("Saison").font(.sora(21, .semibold)).tracking(-0.5); Text("\(fmt(s.ziel)) \(s.art == .ftp ? "W" : "km") bis \(tagText(tagAus(s.bis), "d. MMMM"))").font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg2) }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Farbe.fg2) } }
      }.buttonStyle(Griff())
    } else {
      Button { ziel = true } label: {
        Abschnitt { HStack { VStack(alignment: .leading, spacing: 3) { Text("Saison").font(.sora(21, .semibold)).tracking(-0.5); Text("Ziel setzen").font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg2) }; Spacer(); Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Farbe.bernstein) } }
      }.buttonStyle(Griff())
    }
  }
  private var verbindungen: some View {
    Abschnitt {
      VStack(alignment: .leading, spacing: 16) {
        Kopf(text: "Verbindungen")
        garminZeile
        Trenner()
        healthZeile
        Trenner()
        HStack {
          VStack(alignment: .leading, spacing: 3) { Text("Strava").font(.sora(17, .semibold)); Text(m.strava.verbunden ? "Verbunden" : "Nicht verbunden").font(.manrope(14)).foregroundStyle(m.strava.verbunden ? Farbe.gut : Farbe.fg2) }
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
                .font(.manrope(14)).foregroundStyle(m.abgleichAm != nil ? Farbe.gut : Farbe.fg2)
            }
          }
          Spacer()
          if m.abgleichAm != nil { Circle().fill(Farbe.gut).frame(width: 9, height: 9) }
        }
      }
    }
  }
}
#endif
