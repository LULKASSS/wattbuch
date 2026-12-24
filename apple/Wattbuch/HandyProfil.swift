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
  @State private var zone = 1
  var body: some View {
    Blatt { Titel(text: "Profil") } inhalt: {
      Kachel {
        VStack(spacing: 10) {
          Einstellung(name: "FTP", unter: "\(fmt(m.werte.ftp / max(m.werte.weight, 1), 2)) W/kg") { Stufen(zahl: fmt(m.werte.ftp), einheit: "W") { m.setze(ftp: m.werte.ftp + $0) } }
          Trenner()
          Einstellung(name: "Gewicht", unter: "Rad \(fmt(m.werte.bike, 1)) kg") { Stufen(zahl: fmt(m.werte.weight, 1), einheit: "kg") { m.setze(gewicht: m.werte.weight + $0 * 0.5) } }
          if let g = m.koerper.letzter(.gewicht, heute: heuteTag(), tage: 30)?.wert, abs(g - m.werte.weight) >= 0.5 { Hauptknopf(text: "Gewogene \(fmt(g, 1)) kg übernehmen") { m.setze(gewicht: (g * 10).rounded() / 10) }.padding(.top, 4) }
        }
      }
      zonen
      coach
      if let s = m.saison, m.plan != nil { Kachel(wohin: .saison) { Zeile(bild: "flag", text: "Saison", unter: "\(fmt(s.ziel)) \(s.art == .ftp ? "W" : "km") bis \(tagText(tagAus(s.bis), "d. MMMM"))") } }
      else { Button { ziel = true } label: { Kachel { Zeile(bild: "flag", text: "Saison starten", unter: "Ziel und Tage setzen") } }.buttonStyle(Griff()) }
      verbindungen
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
    .sheet(isPresented: $garmin) { GarminBlatt() }
  }
  /* Zu sind es die Grenzen auf einen Blick, auf stehen sie einzeln da, dazu der Maximalpuls */
  private var zonen: some View {
    let a = Zonenart(rawValue: zone) ?? .watt
    return Kachel {
      VStack(alignment: .leading, spacing: 14) {
        Button { withAnimation(.snappy(duration: 0.3)) { zonenAuf.toggle() } } label: {
          VStack(alignment: .leading, spacing: 14) {
            HStack { Text("Zonen").font(.s(15, .semibold)); Spacer(); Image(systemName: "chevron.down").font(.s(12, .semibold)).foregroundStyle(Ton.fg3).rotationEffect(.degrees(zonenAuf ? 180 : 0)) }
            if !zonenAuf { HStack(spacing: 3) { ForEach(ZONEN.indices, id: \.self) { i in VStack(spacing: 6) { Capsule().fill(Ton.zonen[i]).frame(height: 8); Text(ZONEN[i].bis.isFinite ? fmt(runde(ZONEN[i].bis * m.werte.ftp)) : " ").font(.s(13)).foregroundStyle(Ton.fg2).frame(maxWidth: .infinity, alignment: .trailing) } } } }
          }.contentShape(Rectangle())
        }.buttonStyle(Griff())
        if zonenAuf {
          Wahlreihe(namen: Zonenart.allCases.map(\.name), wahl: $zone, innen: true)
          VStack(spacing: 0) { ForEach(a.namen.indices, id: \.self) { i in HStack(spacing: 10) { RoundedRectangle(cornerRadius: 2).fill(a.farben[i]).frame(width: 4, height: 20); Text(a.namen[i]).font(.s(15.5, .medium)); Spacer(); Text(a.grenze(i, a.basis(m))).font(.s(15.5)).foregroundStyle(Ton.fg2) }.frame(height: 36) } }
          if a == .puls { Trenner(); Maxpuls() }
        }
      }
    }
  }
  /* Der Coach: wie hoch er ansetzt, ob und wie oft er wechselt, was die Rolle tut */
  private var coach: some View {
    let w = m.werte, mal = w.coachMal ?? 1, stufe = Int(((mal - 1) * 100).rounded()), art = w.wechsel ?? 1, ohne = Set(w.wechselOhne ?? [])
    let niveau = m.plan.flatMap { $0.art == .test ? nil : $0.watt } ?? grundFuer(w.ftp, minuten: 60)
    return Kachel {
      VStack(alignment: .leading, spacing: 10) {
        Kopf(text: "Coach")
        Einstellung(name: "Niveau heute", unter: stufe == 0 ? "wie berechnet" : stufe > 0 ? "\(stufe) % strenger" : "\(-stufe) % milder", farbe: stufe == 0 ? Ton.fg2 : Ton.achtung) {
          Stufen(zahl: fmt(max(60, w5(niveau * mal))), einheit: "W") { r in m.aendere { $0.coachMal = min(1.15, max(0.85, (Double(stufe) + r * 5) / 100 + 1)) } }
        }
        Trenner()
        Text("Wechsel").font(.s(16, .medium)).padding(.top, 4)
        Wahlreihe(namen: ["Aus", "Normal", "Oft"], wahl: Binding(get: { art }, set: { n in m.aendere { $0.wechsel = n } }), innen: true)
        if art != 0 {
          HStack(spacing: 6) {
            ForEach(["Antritt", "Tempo", "Treppe"], id: \.self) { n in
              let k = n.lowercased(), an = !ohne.contains(k)
              Button { m.aendere { x in var o = Set(x.wechselOhne ?? []); if an { if o.count < 2 { o.insert(k) } } else { o.remove(k) }; x.wechselOhne = o.sorted() } } label: {
                HStack(spacing: 5) { if an { Image(systemName: "checkmark").font(.s(11, .bold)) }; Text(n).font(.s(14, an ? .semibold : .regular)) }.foregroundStyle(an ? Ton.fg : Ton.fg3).frame(maxWidth: .infinity).frame(height: 38).background(Ton.mulde.opacity(an ? 1 : 0.45), in: Capsule())
              }.buttonStyle(Griff()).accessibilityAddTraits(an ? .isSelected : [])
            }
          }
        }
        Trenner().padding(.top, 4)
        Schalter(name: "Endspurt", unter: "letzte Minute einer Runde", an: w.endspurt != false) { m.aendere { $0.endspurt = w.endspurt == false } }
        Trenner()
        Schalter(name: "Watt halten", unter: "die Rolle regelt aufs Ziel", an: w.erg != false) { m.aendere { $0.erg = w.erg == false } }
        Trenner()
        Einstellung(name: "Steigung", unter: "so stark spürt man sie") { Stufen(zahl: fmt(w.diff * 100), einheit: "%") { r in m.aendere { $0.diff = min(1, max(0, (($0.diff + r * 0.1) * 10).rounded() / 10)) } } }
      }
    }
  }
  /* Garmin: Stand, neu verbinden, wenn der Schlüssel abgelaufen ist, Trennen in zwei Tipps */
  private var verbindungen: some View {
    let g = m.garmin, h = m.health
    return Kachel {
      VStack(alignment: .leading, spacing: 10) {
        Kopf(text: "Verbindungen")
        verbindung("applewatch", "Garmin", garminText(g), g.stand == .schluessel) {
          if !m.sim && (!g.verbunden || g.stand == .schluessel) { Nebenknopf(text: "Verbinden") { garmin = true } }
          else if g.verbunden { leise(trennen ? "Wirklich trennen" : "Trennen", trennen) { if trennen { g.trenne(); trennen = false } else { trennen = true } } }
        }
        Trenner()
        verbindung("heart", "Apple Health", healthText(h), h.stand == .leer) {
          if h.anzubieten { Nebenknopf(text: "Verbinden") { Task { await h.verbinde() } } } else if h.verbunden { leise("Trennen", false) { h.trenne() } }
        }
        Trenner()
        verbindung("figure.outdoor.cycle", "Strava", m.strava.verbunden ? "Verbunden" : "Nicht verbunden", false) { if !m.strava.verbunden && !m.sim { Nebenknopf(text: "Verbinden") { m.strava.verbinden() } } }
        Trenner()
        TimelineView(.periodic(from: .now, by: 30)) { _ in
          verbindung("icloud", "iCloud", m.wolke == false ? "Nicht angemeldet" : m.abgleichAm.map { "Abgeglichen " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Noch nicht abgeglichen", m.wolke == false) { EmptyView() }
        }
      }
    }
  }
  private func verbindung<V: View>(_ bild: String, _ name: String, _ stand: String, _ achtung: Bool, @ViewBuilder _ rechts: () -> V) -> some View {
    let r = rechts()
    return HStack(spacing: 12) { Marke(bild: bild); VStack(alignment: .leading, spacing: 1) { Text(name).font(.s(15.5, .medium)); Text(stand).font(.s(13.5)).foregroundStyle(achtung ? Ton.achtung : Ton.fg2) }.lineLimit(1).minimumScaleFactor(0.8); Spacer(minLength: 6); r }.frame(minHeight: 48)
  }
  private func leise(_ t: String, _ rot: Bool, _ tipp: @escaping () -> Void) -> some View { Button(t, action: tipp).font(.s(14.5)).foregroundStyle(rot ? Ton.rot : Ton.fg2).frame(minHeight: 44) }
}
#endif
