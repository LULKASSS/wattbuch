/* Heute, das Dashboard: was der Tag vorsieht und wie bereit man ist, was auffällt, jeder Wert als Kachel mit Kurve zum
   Hineingehen, die letzten Fahrten, wie weit die Saison ist, die Belastung Tag für Tag. Und die Saison selbst: alle Wochen, das Ziel einstellen. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct HeuteSeite: View {
  @Environment(Modell.self) private var m
  @Binding var seite: Int
  @State private var ziel = false
  @State private var garmin = false
  @State private var tag: Int?
  var body: some View {
    let heute = heuteTag()
    VStack(spacing: 14) {
      kopf(heute)
      if !m.auffaelliges.isEmpty { auffaellig }
      kacheln(heute)
      if !m.garmin.verbunden && !m.sim { Button { garmin = true } label: { Karte(eng: true) { Hinweiszeile(bild: "applewatch", text: "Garmin verbinden", wert: "", farbe: Farbe.bernstein) } }.buttonStyle(.plain) }
      if !m.alle.isEmpty { zuletzt }
      if let s = m.saison, m.plan != nil { NavigationLink(value: Wohin.saison) { SaisonKarte(s: s, heute: heute) }.buttonStyle(.plain) }
      if !m.alle.isEmpty { KalenderKarte(je: punkteJeTag(m.alle), heute: heute, wahl: $tag) }
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
    .sheet(isPresented: $garmin) { GarminBlatt() }
  }

  /* Oben im Himmel: mit Saison die Fahrt für heute, sonst die Woche; rechts die Bereitschaft; darunter die Woche Tag für Tag */
  @ViewBuilder private func kopf(_ heute: Int) -> some View {
    let woche = summe(m.alle, von: montag(heute), bis: heute), tage = Set(m.alle.map { tagVon($0) }.filter { $0 >= montag(heute) && $0 <= heute }).count
    VStack(alignment: .leading, spacing: 0) {
      Text(tagText(heute, "EEEE, d. MMMM")).font(.manrope(13, .bold)).foregroundStyle(Farbe.fg.opacity(0.85)).shadow(color: .black.opacity(0.3), radius: 6)
      Spacer(minLength: 0)
      HStack(alignment: .bottom, spacing: 12) {
        VStack(alignment: .leading, spacing: 0) {
          if let p = m.plan {
            Text("Woche \(p.woche.nr) von \(p.wochen)").schild(11)
            Text(p.art == .frei ? (p.erledigt ? "Geschafft" : "Frei") : p.art.name).gross(48).foregroundStyle(p.erledigt ? Farbe.gut : Farbe.fg).lineLimit(1).minimumScaleFactor(0.5)
            Text(p.art == .test ? "25 min · bis nichts mehr geht" : p.art != .frei ? "\(fmt(p.minuten)) min · \(fmt(p.watt)) W" : p.erledigt ? " " : "\(p.fahrtenIst) von \(p.fahrtenSoll) Fahrten").font(.manrope(17, .semibold)).foregroundStyle(Farbe.hell).lineLimit(1).minimumScaleFactor(0.7)
          } else {
            Text("Diese Woche").schild(11)
            HStack(alignment: .firstTextBaseline, spacing: 6) { Text(fmt(woche.km)).gross(56); Text("km").font(.manrope(20)).foregroundStyle(Farbe.fg2) }
            Text(tage == 0 ? "Noch keine Fahrt" : "\(tage == 1 ? "1 Fahrtag" : "\(tage) Fahrtage") · \(stunden(woche.sek)) h").font(.manrope(17, .semibold)).foregroundStyle(Farbe.hell).lineLimit(1).minimumScaleFactor(0.7)
          }
        }
        Spacer(minLength: 0)
        if let r = m.bereit {
          NavigationLink(value: Wohin.bereit) {
            VStack(spacing: 5) { Ring(anteil: r.wert / 100, farbe: bereitFarbe(r.wert), dick: 8).frame(width: 84, height: 84).overlay { Text(fmt(r.wert)).gross(28) }; Text(r.wort).font(.manrope(12.5, .bold)) }.contentShape(Rectangle())
          }.buttonStyle(.plain)
        } else if m.plan == nil { saisonKnopf }
      }
      if let s = m.saison, m.plan != nil { WocheReihe(tage: wochenplan(s, m.fahrten, heute: heute, ftp: m.werte.ftp, mitTest: true)).padding(.top, 18) }
      else {
        WocheReihe(tage: (0..<7).map { i in
          let t = montag(heute) + i, am = m.alle.filter { tagVon($0) == t }
          return Plantag(tag: t, heute: t == heute, gefahren: !am.isEmpty, art: .frei, minuten: runde(am.reduce(0) { $0 + $1.zeit } / 60), watt: 0, km: am.reduce(0) { $0 + $1.km })
        }).padding(.top, 18)
        if m.bereit != nil { saisonKnopf.padding(.top, 14) }
      }
    }
    .frame(maxWidth: .infinity, minHeight: 268, alignment: .leading).padding(.top, 6).padding(.bottom, 4)
  }
  private var saisonKnopf: some View { Button { ziel = true } label: { Text("Saison starten").font(.manrope(14, .bold)).foregroundStyle(Ton.grund).padding(.horizontal, 16).padding(.vertical, 9).background(Farbe.fg, in: Capsule()) }.buttonStyle(.plain) }

  /* Was seit Kurzem anders ist: Gutes grün, zu Beachtendes bernstein; jede Zeile führt zur Kurve dahinter */
  private var auffaellig: some View {
    Karte {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Fällt auf")
        ForEach(m.auffaelliges) { a in
          NavigationLink(value: weg(a.ziel)) { Hinweiszeile(bild: a.gut ? "arrow.up.right" : "exclamationmark", text: a.text, wert: a.wert, farbe: a.gut ? Farbe.gut : Farbe.bernstein) }.buttonStyle(.plain)
        }
      }
    }
  }
  private func weg(_ z: Auffaellig.Ziel) -> Wohin { switch z { case .kurve: .kurve; case .fitness: .belastung; case .effizienz: .effizienz; case .hrv: .mess(.hrv); case .puls: .mess(.puls); case .schlaf: .mess(.schlaf); case .vo2: .mess(.vo2) } }

  private func kacheln(_ heute: Int) -> some View {
    let v = formVerlauf(m.alle, heute: heute, tage: 42), t = v.last, d = v.count > 28 ? v[v.count - 1].fitness - v[v.count - 29].fitness : 0
    let woche = summe(m.alle, von: montag(heute), bis: heute), folge = serie(m.alle, heute: heute), wochen = zeitraeume(m.alle, .woche, heute: heute, n: 13).dropLast().map(\.km), b = m.garmin.buch
    let stufen = ftpVerlauf(m.fahrten, ftpJetzt: m.werte.ftp).flatMap { [$0.ftp, $0.ftp] }
    return LazyVGrid(columns: [GridItem(spacing: 10), GridItem()], spacing: 10) {
      NavigationLink(value: Wohin.belastung) { Kachel(schild: "Fitness", zahl: fmt(t?.fitness ?? 0), unter: "\(wandel(runde(d))) in vier Wochen", farbe: d > 0.5 ? Farbe.gut : Farbe.fg, spur: v.map(\.fitness)) }.buttonStyle(.plain)
      NavigationLink(value: Wohin.belastung) { Kachel(schild: "Form", zahl: wandel(runde(t?.form ?? 0)), unter: anfangGross(formWort(t?.form ?? 0)), farbe: formFarbe(t?.form ?? 0), spur: v.map(\.form)) }.buttonStyle(.plain)
      NavigationLink(value: Wohin.kurve) { Kachel(schild: "FTP", zahl: fmt(m.werte.ftp), einheit: "W", unter: "\(fmt(m.werte.ftp / max(m.werte.weight, 1), 2)) W/kg", spur: stufen) }.buttonStyle(.plain)
      Button { seite = 1 } label: { Kachel(schild: "Diese Woche", zahl: fmt(woche.km), einheit: "km", unter: folge > 1 ? "\(folge) Wochen in Folge" : "\(stunden(woche.sek)) h", spur: wochen) }.buttonStyle(.plain)
      ForEach([Messart.hrv, .schlaf, .puls, .vo2], id: \.self) { a in
        if let w = b.letzter(a, heute: heute, tage: a == .vo2 ? 60 : 2) { NavigationLink(value: Wohin.mess(a)) { MessKachel(a: a, jetzt: w, b: b, heute: heute) }.buttonStyle(.plain) }
      }
    }
  }

  private var zuletzt: some View {
    Karte {
      VStack(spacing: 14) {
        Button { seite = 3 } label: { Kopf(text: "Zuletzt gefahren", pfeil: true).contentShape(Rectangle()) }.buttonStyle(.plain)
        ForEach(m.alle.prefix(3)) { f in
          NavigationLink(value: Wohin.fahrt(f.id)) {
            HStack(spacing: 14) {
              VStack(alignment: .leading, spacing: 3) {
                Text(f.name).font(.sora(16.5, .semibold)).lineLimit(1)
                Text("\(wann(f.start)) · \(fmt(f.km, 1)) km" + (f.avgW.map { " · \(fmt($0)) W" } ?? "")).font(.manrope(13)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.8)
              }
              Spacer(minLength: 4)
              Funke(spur: f.spur).frame(width: 84, height: 36)
            }.contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
      }
    }
  }
}

/* Die Woche als sieben Felder: gefahren grün mit Minuten, geplant mit der Art, heute hervorgehoben */
struct WocheReihe: View {
  let tage: [Plantag]
  private static let kurz = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
  var body: some View {
    HStack(spacing: 6) {
      ForEach(Array(tage.enumerated()), id: \.element.tag) { i, t in
        let geplant = !t.gefahren && t.minuten > 0
        VStack(spacing: 5) {
          Text(WocheReihe.kurz[i % 7]).font(.manrope(10.5, .bold)).foregroundStyle(t.heute ? Farbe.fg : Farbe.fg2.opacity(0.75))
          ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(t.gefahren ? Farbe.gut.opacity(0.9) : geplant ? Farbe.fg.opacity(0.10) : Color.black.opacity(0.22))
            if t.heute && !t.gefahren { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Farbe.bernstein, lineWidth: 1.5) }
            if t.gefahren { Text(fmt(t.minuten)).font(.sora(14, .bold)).foregroundStyle(Ton.grund) }
            else if geplant { Text(t.art == .test ? "FTP" : fmt(t.minuten)).font(.sora(t.art == .test ? 11 : 14, .semibold)).foregroundStyle(t.heute ? Farbe.bernstein : Farbe.fg.opacity(0.75)) }
          }
          .frame(height: 42)
        }
        .frame(maxWidth: .infinity)
      }
    }
  }
}
struct MeilensteinZeile: View {
  let x: Meilenstein
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: x.art == .test ? "bolt.fill" : x.art == .km ? "road.lanes" : x.art == .watt ? "flame.fill" : "rosette").font(.system(size: 15, weight: .bold)).foregroundStyle(Ton.grund).frame(width: 34, height: 34).background(Farbe.gut, in: Circle())
      let t = x.text.components(separatedBy: ": ")
      VStack(alignment: .leading, spacing: 1) { Text(t[0]).font(.manrope(15.5, .semibold)).lineLimit(1); Text(wann(x.start)).font(.manrope(12.5)).foregroundStyle(Farbe.fg2) }
      Spacer()
      if t.count > 1 { Text(t[1]).font(.sora(17, .bold)).foregroundStyle(Farbe.gut) }
    }.contentShape(Rectangle())
  }
}

/* ---------- Saison ---------- */
/* Was eine Saison bis heute gebracht hat */
struct SaisonStand {
  var km = 0.0, sek = 0.0, hm = 0.0, n = 0, anteil = 0.0, jetzt = 0.0, rest = 0
  init(_ s: Saison, _ fahrten: [FahrtKurz], ftp: Double, heute: Int) {
    for f in fahrten where tagVon(f) >= tagAus(s.von) { km += f.km; sek += f.zeit; hm += f.hm; n += 1 }
    let f = fortschritt(s, fahrten, ftp: ftp); anteil = f.anteil; jetzt = f.jetzt; rest = max(0, tagAus(s.bis) - heute)
  }
}
struct SaisonKarte: View {
  @Environment(Modell.self) private var m
  let s: Saison, heute: Int
  var body: some View {
    let st = SaisonStand(s, m.fahrten, ftp: m.werte.ftp, heute: heute), p = m.plan
    Karte {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Saison bis \(tagText(tagAus(s.bis), "d. MMMM"))", rechts: st.rest == 0 ? "Heute" : st.rest == 1 ? "noch 1 Tag" : st.rest < 21 ? "noch \(st.rest) Tage" : "noch \(st.rest / 7) Wochen", pfeil: true)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(fmt(st.jetzt)).gross(40).foregroundStyle(st.anteil > 0 ? Farbe.gut : Farbe.fg)
          Image(systemName: "arrow.right").font(.system(size: 15, weight: .bold)).foregroundStyle(Farbe.fg2)
          Text(fmt(s.ziel)).gross(40).foregroundStyle(Farbe.fg2)
          Text(s.art == .ftp ? "W" : "km").font(.manrope(17)).foregroundStyle(Farbe.fg2)
        }
        Bahnbalken(anteil: st.anteil, farbe: Farbe.gut)
        HStack {
          Kennwert(zahl: fmt(st.km), einheit: "km", schild: "In der Saison", pt: 22)
          Kennwert(zahl: String(st.n), einheit: "", schild: "Fahrten", pt: 22)
          Kennwert(zahl: stunden(st.sek), einheit: "h", schild: "Im Sattel", pt: 22)
        }
        if let p, p.soll > 0 {
          let da = p.ist >= p.soll
          VStack(alignment: .leading, spacing: 6) {
            HStack { Text("Wochenziel").font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2); Spacer(); Text(da ? "geschafft" : "\(fmt(min(99, p.ist / p.soll * 100))) %").font(.manrope(12.5, .bold)).foregroundStyle(da ? Farbe.gut : Farbe.fg) }
            Bahnbalken(anteil: p.ist / p.soll, farbe: da ? Farbe.gut : Farbe.bernstein, hoehe: 6)
          }
        }
      }
    }
  }
}

/* Die ganze Saison: Ziel, alle Wochen als Balken (Soll und Ist), die Tage der gewählten Woche */
struct SaisonSeite: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var wahl = -1
  @State private var aendern = false
  var body: some View {
    let heute = heuteTag()
    Unterseite(himmel: true) {
      if let s = m.saison {
        let W = wochen(s), jetzt = W.firstIndex { $0.mo == montag(heute) } ?? (heute < W[0].mo ? 0 : W.count - 1), w = W[wahl >= 0 && wahl < W.count ? wahl : jetzt]
        let st = SaisonStand(s, m.fahrten, ftp: m.werte.ftp, heute: heute)
        VStack(alignment: .leading, spacing: 2) {
          Text(s.art == .ftp ? "Saison · FTP" : "Saison · Tour").schild(11)
          Text("\(fmt(s.ziel)) \(s.art == .ftp ? "W" : "km")").gross(48)
          Text("bis \(tagText(tagAus(s.bis), "d. MMMM yyyy"))").font(.manrope(16, .semibold)).foregroundStyle(Farbe.hell)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 34).padding(.bottom, 12)
        Karte {
          VStack(alignment: .leading, spacing: 14) {
            HStack {
              Kennwert(zahl: fmt(st.jetzt), einheit: s.art == .ftp ? "W" : "km", schild: s.art == .ftp ? "FTP jetzt" : "Längste Fahrt", farbe: st.anteil > 0 ? Farbe.gut : Farbe.fg)
              Kennwert(zahl: fmt(st.km), einheit: "km", schild: "In der Saison")
            }
            Bahnbalken(anteil: st.anteil, farbe: Farbe.gut)
            HStack {
              Kennwert(zahl: String(st.n), einheit: "", schild: "Fahrten", pt: 22)
              Kennwert(zahl: stunden(st.sek), einheit: "h", schild: "Im Sattel", pt: 22)
              Kennwert(zahl: fmt(st.hm), einheit: "Hm", schild: "Höhe", pt: 22)
            }
          }
        }
        Karte {
          VStack(alignment: .leading, spacing: 12) {
            let ist = wocheIst(m.fahrten, mo: w.mo)
            Kopf(text: "Woche \(w.nr) von \(W.count)", rechts: w.art == .ruhe ? "ruhig" : w.art == .ziel ? "Zielwoche" : w.mo == montag(heute) ? "läuft" : nil, farbe: Farbe.hell)
            Wochenbalken(wochen: W, ist: W.map { wocheIst(m.fahrten, mo: $0.mo).punkte }, jetzt: jetzt, wahl: Binding(get: { wahl >= 0 && wahl < W.count ? wahl : jetzt }, set: { wahl = $0 })).frame(height: 96)
            HStack {
              Kennwert(zahl: fmt(w.soll > 0 ? ist.punkte / w.soll * 100 : 0), einheit: "%", schild: "Wochenziel", farbe: ist.punkte >= w.soll ? Farbe.gut : Farbe.fg, pt: 22)
              Kennwert(zahl: fmt(ist.km), einheit: "km", schild: "Gefahren", pt: 22)
              Kennwert(zahl: String(ist.tage), einheit: "", schild: "Fahrtage", pt: 22)
            }
            Trenner()
            ForEach(planTage(s, m.fahrten, heute: heute, ftp: m.werte.ftp, von: w.mo, bis: w.mo + 6, mitTest: true)) { t in
              HStack {
                Text(tagText(t.tag, "EE d.M.")).font(.manrope(14, .semibold)).foregroundStyle(t.heute ? Farbe.bernstein : Farbe.fg2).frame(width: 86, alignment: .leading)
                if t.gefahren { Text("\(fmt(t.minuten)) min · \(fmt(t.km, 1)) km").font(.manrope(14.5, .bold)).foregroundStyle(Farbe.gut) }
                else if t.minuten > 0 { Text(t.art == .test ? "FTP-Test" : "\(t.art.name) · \(fmt(t.minuten)) min · \(fmt(t.watt)) W").font(.manrope(14.5, .semibold)) }
                else { Text(t.tag < heute ? "–" : "frei").font(.manrope(14.5)).foregroundStyle(Farbe.fg2.opacity(0.6)) }
                Spacer()
              }
            }
          }
        }
        Button { aendern = true } label: { Text("Ziel ändern").font(.manrope(16, .bold)).foregroundStyle(Ton.grund).frame(maxWidth: .infinity).padding(.vertical, 15).background(Farbe.fg, in: Capsule()) }.buttonStyle(.plain).padding(.top, 4)
      }
    }
    .sheet(isPresented: $aendern) { SaisonZiel() }
    .onChange(of: m.saison == nil) { _, weg in if weg { zurueck() } }
  }
}
/* Alle Wochen der Saison: Soll als blasser Balken, darin was gefahren wurde */
struct Wochenbalken: View {
  let wochen: [Woche], ist: [Double], jetzt: Int; @Binding var wahl: Int
  var body: some View {
    let hoch = max(wochen.map(\.soll).max() ?? 1, ist.max() ?? 1, 1)
    GeometryReader { g in
      HStack(alignment: .bottom, spacing: wochen.count > 16 ? 2 : 5) {
        ForEach(wochen.indices, id: \.self) { i in
          let voll = ist[i] >= wochen[i].soll
          ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Farbe.fg.opacity(i == wahl ? 0.22 : 0.09)).frame(height: max(4, g.size.height * CGFloat(wochen[i].soll / hoch)))
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(voll ? Farbe.gut : i == jetzt ? Farbe.bernstein : Farbe.hell.opacity(0.6)).frame(height: ist[i] > 0 ? max(4, g.size.height * CGFloat(min(ist[i], hoch) / hoch)) : 0)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
          .overlay(alignment: .top) { if i == wahl { Circle().fill(Farbe.fg).frame(width: 5, height: 5).offset(y: -9) } }
          .contentShape(Rectangle()).onTapGesture { withAnimation(.easeOut(duration: 0.15)) { wahl = i } }
        }
      }
    }.padding(.top, 10)
  }
}

/* Das Ziel einstellen: Art, Wert, Tag, Fahrten pro Woche und Minuten je Fahrt; die Schätzung rechnet mit */
struct SaisonZiel: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zu
  @State private var art = 0
  @State private var ziel = 0.0
  @State private var bis = Date()
  @State private var tage = 3.0
  @State private var minuten = 45.0
  @State private var sicher = false
  @State private var bereit = false
  var body: some View {
    let heute = heuteTag(), wochenBis = max(0, Double(tagNr(bis) - heute) / 7), fit = form(m.fahrten, heute: heute).fitness
    let schaetzung = schaetzeFtp(m.werte.ftp, fitness: fit, tage: tage, minuten: minuten, wochenBis: wochenBis)
    ScrollView {
      VStack(spacing: 14) {
        HStack {
          Text(m.saison == nil ? "Neue Saison" : "Ziel").gross(30); Spacer()
          Button { zu() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36).background(Ton.karte2, in: Circle()) }.buttonStyle(.plain)
        }.padding(.top, 22)
        Karte {
          VStack(spacing: 16) {
            Wahlreihe(namen: ["FTP", "Lange Tour"], wahl: Binding(get: { art }, set: { if $0 != art { art = $0; ziel = $0 == 0 ? runde(m.werte.ftp * 1.05) : 100 } }))
            HStack { Text(art == 0 ? "Ziel-FTP" : "Länge").font(.manrope(16, .semibold)); Spacer(); Stufen(zahl: fmt(ziel), einheit: art == 0 ? "W" : "km") { ziel = art == 0 ? min(500, max(80, ziel + $0)) : min(400, max(30, ziel + $0 * 5)) } }
            Trenner()
            HStack {
              Text("Bis").font(.manrope(16, .semibold)); Spacer()
              DatePicker("", selection: $bis, in: Date().addingTimeInterval(7 * 86400)..., displayedComponents: .date).labelsHidden().environment(\.locale, Locale(identifier: "de_DE")).tint(Farbe.bernstein)
            }
          }
        }
        Karte {
          VStack(spacing: 16) {
            HStack { Text("Fahrten je Woche").font(.manrope(16, .semibold)).lineLimit(1).fixedSize(); Spacer(); Stufen(zahl: fmt(tage), einheit: "") { tage = min(7, max(1, tage + $0)) } }
            Trenner()
            HStack { Text("Minuten je Fahrt").font(.manrope(16, .semibold)).lineLimit(1).fixedSize(); Spacer(); Stufen(zahl: fmt(minuten), einheit: "") { minuten = min(180, max(20, minuten + $0 * 5)) } }
            Trenner()
            HStack(alignment: .top) {
              Kennwert(zahl: stunden(tage * minuten * 60), einheit: "h", schild: "Je Woche", pt: 24)
              if art == 0 {
                Kennwert(zahl: fmt(schaetzung), einheit: "W", schild: "Reicht etwa für", farbe: schaetzung >= ziel ? Farbe.gut : Farbe.bernstein, pt: 24)
                if schaetzung < ziel { Kennwert(zahl: stundenFuer(m.werte.ftp, fitness: fit, zielFtp: ziel, wochenBis: wochenBis).map { stunden($0 * 3600) } ?? "20+", einheit: "h", schild: "Ziel braucht", pt: 24) }
              } else { Kennwert(zahl: fmt(wochenBis), einheit: "", schild: "Wochen", pt: 24) }
            }
          }
        }
        Button { speichern(heute) } label: { Text(m.saison == nil ? "Saison starten" : "Übernehmen").font(.manrope(16, .bold)).foregroundStyle(Ton.grund).frame(maxWidth: .infinity).padding(.vertical, 15).background(Farbe.fg, in: Capsule()) }.buttonStyle(.plain).padding(.top, 4)
        if m.saison != nil {
          Button(sicher ? "Wirklich beenden" : "Saison beenden") { if sicher { m.setze(saison: nil); zu() } else { sicher = true } }
            .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 12)
        }
      }
      .padding(.horizontal, 18).padding(.bottom, 24)
    }
    .background(Ton.grund.ignoresSafeArea()).foregroundStyle(Farbe.fg).monospacedDigit().preferredColorScheme(.dark)
    .presentationDetents([.large]).presentationDragIndicator(.visible)
    .onAppear {
      guard !bereit else { return }; bereit = true
      if let s = m.saison {
        art = s.art == .ftp ? 0 : 1; ziel = s.ziel; bis = Date(timeIntervalSince1970: Double(tagAus(s.bis)) * 86400 + 43200); tage = s.tage ?? 3; minuten = s.minuten ?? 45
      } else {
        ziel = runde(m.werte.ftp * 1.05); bis = Date().addingTimeInterval(84 * 86400)
        var n = 0; for k in 1...6 { n += wocheIst(m.fahrten, mo: montag(heuteTag()) - 7 * k).tage }
        tage = min(5, max(2, runde(Double(n) / 6)))
      }
    }
  }
  private func speichern(_ heute: Int) {
    var s = m.saison ?? Saison(art: .ftp, ziel: ziel, bis: "", von: isoTag(heute), ftp0: m.werte.ftp, last0: gewohnt(m.fahrten, heute: heute))
    s.art = art == 0 ? .ftp : .tour; s.ziel = ziel; s.bis = isoTag(tagNr(bis)); s.tage = tage; s.minuten = minuten
    m.setze(saison: s); zu()
  }
}
#endif
