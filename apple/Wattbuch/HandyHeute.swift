/* Heute: was der Tag vorsieht, wie die Woche steht, wie weit die Saison ist, die letzten Fahrten, der Stand in vier
   Zahlen und was zuletzt geschafft wurde. Und die Saison selbst: alle Wochen, das Ziel einstellen. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct HeuteSeite: View {
  @Environment(Modell.self) private var m
  @Binding var seite: Int
  @State private var ziel = false
  var body: some View {
    let heute = heuteTag()
    VStack(spacing: 14) {
      kopf(heute)
      if let s = m.saison, m.plan != nil { NavigationLink(value: Wohin.saison) { SaisonKarte(s: s, heute: heute) }.buttonStyle(.plain) }
      if !m.fahrten.isEmpty { zuletzt }
      zahlen(heute)
      let ms = meilensteine(m.fahrten, hoechstens: 3)
      if !ms.isEmpty {
        Karte {
          VStack(alignment: .leading, spacing: 12) {
            Button { seite = 1 } label: { Kopf(text: "Geschafft", pfeil: true) }.buttonStyle(.plain)
            ForEach(ms) { x in NavigationLink(value: Wohin.fahrt(x.fahrt)) { MeilensteinZeile(x: x) }.buttonStyle(.plain) }
          }
        }
      }
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
  }

  /* Oben im Himmel: mit Saison die Fahrt für heute, sonst die Woche; darunter die Woche Tag für Tag */
  @ViewBuilder private func kopf(_ heute: Int) -> some View {
    let woche = wocheIst(m.fahrten, mo: montag(heute)), sek = m.fahrten.filter { let t = tagVon($0); return t >= montag(heute) && t <= heute }.reduce(0) { $0 + $1.zeit }
    VStack(alignment: .leading, spacing: 0) {
      Text(tagText(heute, "EEEE, d. MMMM")).font(.manrope(13, .bold)).foregroundStyle(Farbe.fg.opacity(0.85)).shadow(color: .black.opacity(0.3), radius: 6)
      Spacer(minLength: 0)
      if let p = m.plan, let s = m.saison {
        Text("Woche \(p.woche.nr) von \(p.wochen)").schild(11)
        Text(p.art == .frei ? (p.erledigt ? "Geschafft" : "Frei") : p.art.name).gross(52).foregroundStyle(p.erledigt ? Farbe.gut : Farbe.fg).lineLimit(1).minimumScaleFactor(0.6)
        if p.art != .frei { Text(p.art == .test ? "25 min · bis nichts mehr geht" : "\(fmt(p.minuten)) min · \(fmt(p.watt)) W").font(.manrope(17, .semibold)).foregroundStyle(Farbe.hell) }
        else if !p.erledigt { Text("\(p.fahrtenIst) von \(p.fahrtenSoll) Fahrten").font(.manrope(17, .semibold)).foregroundStyle(Farbe.hell) }
        WocheReihe(tage: wochenplan(s, m.fahrten, heute: heute, ftp: m.werte.ftp, mitTest: true)).padding(.top, 18)
      } else {
        Text("Diese Woche").schild(11)
        HStack(alignment: .firstTextBaseline, spacing: 6) { Text(fmt(woche.km)).gross(56); Text("km").font(.manrope(20)).foregroundStyle(Farbe.fg2) }
        HStack {
          Text(woche.tage == 0 ? "Noch keine Fahrt" : "\(woche.tage == 1 ? "1 Fahrtag" : "\(woche.tage) Fahrtage") · \(stunden(sek)) h").font(.manrope(17, .semibold)).foregroundStyle(Farbe.hell)
          Spacer()
          Button { ziel = true } label: { Text("Saison starten").font(.manrope(14, .bold)).foregroundStyle(Ton.grund).padding(.horizontal, 16).padding(.vertical, 9).background(Farbe.fg, in: Capsule()) }.buttonStyle(.plain)
        }
        WocheReihe(tage: (0..<7).map { i in
          let t = montag(heute) + i, am = m.fahrten.filter { tagVon($0) == t }
          return Plantag(tag: t, heute: t == heute, gefahren: !am.isEmpty, art: .frei, minuten: runde(am.reduce(0) { $0 + $1.zeit } / 60), watt: 0, km: am.reduce(0) { $0 + $1.km })
        }).padding(.top, 18)
      }
    }
    .frame(maxWidth: .infinity, minHeight: 268, alignment: .leading).padding(.top, 6).padding(.bottom, 4)
  }

  private var zuletzt: some View {
    VStack(spacing: 10) {
      ForEach(m.fahrten.prefix(2)) { f in
        NavigationLink(value: Wohin.fahrt(f.id)) {
          Karte(eng: true) {
            HStack(spacing: 14) {
              VStack(alignment: .leading, spacing: 4) {
                Text(wann(f.start)).font(.manrope(12, .bold)).foregroundStyle(Farbe.hell)
                Text(f.name).font(.sora(18, .semibold)).lineLimit(1)
                Text("\(fmt(f.km, 1)) km · \(zeit(f.zeit))" + (f.avgW.map { " · \(fmt($0)) W" } ?? "")).font(.manrope(13.5)).foregroundStyle(Farbe.fg2)
              }
              Spacer(minLength: 4)
              Funke(spur: f.spur).frame(width: 96, height: 44)
            }
          }
        }.buttonStyle(.plain)
      }
    }
  }

  private func zahlen(_ heute: Int) -> some View {
    let fo = form(m.fahrten, heute: heute, tage: 42), steigt = fo.verlauf.count > 7 && fo.verlauf[fo.verlauf.count - 1] > fo.verlauf[fo.verlauf.count - 8] + 0.05
    let jahr = tagText(heute, "yyyy"), j0 = tagAus("\(jahr)-01-01"), jahrKm = m.fahrten.filter { tagVon($0) >= j0 }.reduce(0) { $0 + $1.km }
    let folge = serie(m.fahrten, heute: heute), woche = wocheIst(m.fahrten, mo: montag(heute))
    return VStack(spacing: 10) {
      HStack(spacing: 10) {
        Button { seite = 1 } label: {
          Karte(eng: true) {
            VStack(alignment: .leading, spacing: 6) {
              Kennwert(zahl: fmt(fo.fitness), einheit: formWort(fo.form), schild: "Fitness", farbe: steigt ? Farbe.gut : Farbe.fg)
              Linie(fo.verlauf, farbe: steigt ? Farbe.gut : Farbe.hell, breite: 1.6).frame(height: 30)
            }
          }
        }.buttonStyle(.plain)
        Button { seite = 4 } label: {
          Karte(eng: true) {
            VStack(alignment: .leading, spacing: 6) {
              Kennwert(zahl: fmt(m.werte.ftp), einheit: "W", schild: "FTP")
              Text("\(fmt(m.werte.ftp / max(m.werte.weight, 1), 1)) W/kg").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2).frame(height: 30, alignment: .bottomLeading)
            }
          }
        }.buttonStyle(.plain)
      }
      HStack(spacing: 10) {
        Karte(eng: true) {
          VStack(alignment: .leading, spacing: 6) {
            Kennwert(zahl: fmt(m.saison != nil ? woche.km : jahrKm), einheit: "km", schild: m.saison != nil ? "Diese Woche" : jahr)
            Text(m.saison != nil ? "\(fmt(jahrKm)) km in \(jahr)" : "\(m.fahrten.filter { tagVon($0) >= j0 }.count) Fahrten").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2)
          }
        }
        Karte(eng: true) {
          VStack(alignment: .leading, spacing: 6) {
            Kennwert(zahl: String(folge), einheit: folge == 1 ? "Woche" : "Wochen", schild: "Serie", farbe: folge > 0 ? Farbe.gut : Farbe.fg2)
            Text("in Folge").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2)
          }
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
