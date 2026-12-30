/* Heute: oben, was der Tag vorsieht, daneben die Bereitschaft. Der Held ist die eigene Fitness, ein Strich je Tag der letzten
   zwölf Wochen, blass dahinter, wie es mit dem Plan weitergeht. Darunter die Woche, was auffällt, das Wichtigste in kleinen
   Kacheln, die letzten Fahrten, die Saison. Und die Saison selbst: alle Wochen, das Ziel einstellen. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct HeuteSeite: View {
  @Environment(Modell.self) private var m
  @Binding var seite: Int
  @State private var ziel = false
  @State private var garmin = false
  @State private var stelle: Int?
  var body: some View {
    let heute = heuteTag()
    Blatt { kopf(heute) } inhalt: {
      if m.alle.isEmpty { Kachel { Zeile(bild: "bicycle", text: "Noch keine Fahrt", unter: "Gefahren wird am Apple TV", pfeil: false) } } else { held(heute) }
      woche(heute)
      if m.plan == nil { Button { ziel = true } label: { Kachel { Zeile(bild: "flag", text: "Saison starten", unter: "Ziel und Tage setzen") } }.buttonStyle(Griff()) }
      if !m.auffaelliges.isEmpty { auffaellig }
      werte(heute)
      if m.health.anzubieten || (!m.garmin.verbunden && !m.sim) { Verbinden(garmin: $garmin) }
      if !m.alle.isEmpty { zuletzt }
      if let s = m.saison, m.plan != nil { SaisonKarte(s: s, heute: heute) }
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
    .sheet(isPresented: $garmin) { GarminBlatt() }
  }

  /* Die Überschrift ist der Plan: Man liest sie und weiß Bescheid */
  private func kopf(_ heute: Int) -> some View {
    let p = m.plan, text = p.map { $0.art == .frei ? ($0.erledigt ? "Geschafft" : "Heute frei") : $0.art == .test ? "FTP-Test" : "\($0.art.name), \(fmt($0.minuten)) min" } ?? "Heute"
    return HStack(alignment: .center, spacing: 12) {
      let titel = Titel(klein: tagText(heute, "EEEE, d. MMMM"), text: text, unter: p.map { $0.art == .test ? "25 min, bis nichts mehr geht" : $0.art != .frei ? "mit \(fmt($0.watt)) W" : "\($0.fahrtenIst) von \($0.fahrtenSoll) Fahrten diese Woche" } ?? "", pfeil: p?.erledigt == false)
      if p?.erledigt == false { NavigationLink(value: Wohin.tag(heute)) { titel.contentShape(Rectangle()) }.buttonStyle(Griff()) } else { titel }
      if let r = m.bereit { NavigationLink(value: Wohin.bereit) { Bereitring(r: r).contentShape(Rectangle()) }.buttonStyle(Griff()) }
    }
  }
  private func held(_ heute: Int) -> some View {
    let v = formVerlauf(m.alle, heute: heute, tage: 84), vor = m.plan == nil ? [] : Array(m.voraus.prefix(28)), d = v.count > 28 ? runde(v[v.count - 1].fitness) - runde(v[v.count - 29].fitness) : 0
    let s = v.map { Strich($0.fitness, Auf.fg.opacity(0.85)) } + vor.map { Strich($0, Auf.blass) }
    /* ohne Finger: mit Plan, wohin es geht, sonst der Höchststand */
    let ruhe = vor.isEmpty ? v.indices.max { v[$0].fitness < v[$1].fitness } : s.count - 1
    return Held(name: "Fitness", zahl: fmt(v.last?.fitness ?? 0), um: d == 0 ? nil : Um(text: fmt(abs(d)), hoch: d > 0, gut: d > 0 ? true : nil), unter: d == 0 ? "wie vor vier Wochen" : "in vier Wochen", wohin: .belastung) { EmptyView() } bild: {
      VStack(spacing: 8) {
        Striche(s: s, wahl: $stelle, ruhe: ruhe) { i in
          let t = heute - v.count + 1 + i, x = i < v.count ? v[i].fitness : vor[i - v.count]
          return Blase(zahl: fmt(x), unter: stelle == nil ? ((vor.isEmpty ? "am " : "nach Plan am ") + tagText(t, "d. MMM")) : t == heute ? "Heute" : tagText(t, "EE d. MMM"))
        }.frame(height: 172)
        GeometryReader { g in
          let x = g.size.width * CGFloat(v.count) / CGFloat(max(1, s.count))
          Text(tagText(heute - v.count + 1, "d. MMM")).frame(maxWidth: .infinity, alignment: .leading)
          Text("Heute").fixedSize().frame(width: x, alignment: .trailing)
          if !vor.isEmpty { Text(tagText(heute + vor.count, "d. MMM")).frame(maxWidth: .infinity, alignment: .trailing) }
        }.font(.s(12)).foregroundStyle(Auf.fg2).frame(height: 15)
      }
    }
  }
  private func woche(_ heute: Int) -> some View {
    let tage: [Plantag] = if let s = m.saison, m.plan != nil { wochenplan(s, m.fahrten, heute: heute, ftp: m.werte.ftp, mitTest: true) } else {
      (0..<7).map { i in
        let t = montag(heute) + i, am = m.alle.filter { tagVon($0) == t }
        return Plantag(tag: t, heute: t == heute, gefahren: !am.isEmpty, art: .frei, minuten: runde(am.reduce(0) { $0 + $1.zeit } / 60), watt: 0, km: am.reduce(0) { $0 + $1.km })
      }
    }
    let w = summe(m.alle, von: montag(heute), bis: heute), folge = serie(m.alle, heute: heute)
    return Kachel {
      VStack(alignment: .leading, spacing: 14) {
        let oben = Kopf(text: "Diese Woche", rechts: w.n == 0 ? nil : "\(fmt(w.km)) km, \(stunden(w.sek)) h", pfeil: !m.alle.isEmpty)
        if m.alle.isEmpty { oben } else { NavigationLink(value: Wohin.umfang) { oben.contentShape(Rectangle()) }.buttonStyle(Griff()) }
        let art = tage.map { t in m.alle.filter { tagVon($0) == t.tag }.max { $0.tss < $1.tss }.map { Haerte($0) } ?? Haerte(t.art) }
        let da = Haerte.allCases.filter { h in tage.indices.contains { art[$0] == h && tage[$0].minuten > 0 && (tage[$0].gefahren || tage[$0].tag >= heute) } }
        WocheReihe(tage: tage, art: art, ziele: tage.map { m.ziel($0) })
        HStack(spacing: 8) {
          Schluessel(teile: da.map { ($0.name, $0.farbe) }); Spacer(minLength: 0)
          if folge > 1 { HStack(spacing: 4) { Image(systemName: "flame.fill").font(.s(12)).foregroundStyle(Haerte.hart.farbe); Text("\(folge) Wochen").font(.s(13.5, .medium)) }.fixedSize().accessibilityElement(children: .ignore).accessibilityLabel("\(folge) Wochen in Folge") }
        }
      }
    }
  }

  /* Was seit Kurzem anders ist: Gutes grün, zu Beachtendes bernstein; jede Zeile führt zur Kurve dahinter */
  private var auffaellig: some View {
    Kachel {
      VStack(alignment: .leading, spacing: 4) {
        Kopf(text: "Neu").padding(.bottom, 4)
        ForEach(m.auffaelliges) { a in NavigationLink(value: weg(a.ziel)) { Zeile(bild: a.gut ? "arrow.up.right" : "exclamationmark", text: a.text, wert: a.wert, farbe: a.gut ? Ton.gut : Ton.achtung).padding(.vertical, 5) }.buttonStyle(Griff()) }
      }
    }
  }
  private func weg(_ z: Auffaellig.Ziel) -> Wohin { switch z { case .kurve: .kurve; case .fitness: .belastung; case .hrv: .mess(.hrv); case .puls: .mess(.puls); case .schlaf: .mess(.schlaf); case .vo2: .mess(.vo2) } }

  /* Vier Kacheln: genug trainiert, geschlafen, HRV, Ruhepuls */
  @ViewBuilder private func werte(_ heute: Int) -> some View {
    let l = wochenlast(m.alle, heute: heute), k = [Messart.schlaf, .hrv, .puls].compactMap { m.koerper.stand($0, heute: heute) }
    if !m.alle.isEmpty && k.count != 1 {
      Paar {
        Kachel(wohin: .belastung) {
          VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Training").font(.s(15, .semibold)); Spacer(); Image(systemName: "gauge.with.needle").font(.s(14, .semibold)).foregroundStyle(Stimmung.glut.akzent) }
            Text(l.lage.name).font(.s(27, .medium)).tracking(-0.8).foregroundStyle(l.lage.farbe).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 12).padding(.bottom, 4)
            Text(l.kurz).font(.s(13.5)).foregroundStyle(Ton.fg2); Spacer(minLength: 10)
            Leiste(stufen: 4, stelle: l.stelle, farbe: l.lage.farbe)
          }
        }
        if let x = k.first { Messkachel(s: x) }
      }
      if k.count > 2 { Paar { Messkachel(s: k[1]); Messkachel(s: k[2]) } }
    } else if !m.alle.isEmpty { LastKarte(pfeil: true) }
  }
  private var zuletzt: some View {
    Kachel {
      VStack(alignment: .leading, spacing: 2) {
        Kopf(text: "Zuletzt gefahren").padding(.bottom, 6)
        ForEach(m.alle.prefix(3)) { Fahrtzeile(f: $0) }
        if m.alle.count > 3 { Button { seite = 3 } label: { Text("Alle \(m.alle.count) Fahrten").font(.s(14.5, .semibold)).frame(maxWidth: .infinity).frame(height: 42).background(Ton.mulde, in: Capsule()).contentShape(Capsule()) }.buttonStyle(Griff()).padding(.top, 8) }
      }
    }
  }
}
/* Bereitschaft als Ring, die Zahl darin */
struct Bereitring: View {
  let r: Bereitschaft; var gross: CGFloat = 64; var wort = true
  var body: some View {
    ZStack {
      Circle().stroke(Ton.zwei(0xDFE2DE, 0x282B2A), lineWidth: gross * 0.105)
      Circle().trim(from: 0, to: min(max(r.wert / 100, 0.01), 1)).stroke(AngularGradient(colors: [bereitFarbe(r.wert).opacity(0.45), bereitFarbe(r.wert)], center: .center, startAngle: .degrees(0), endAngle: .degrees(360 * r.wert / 100)), style: StrokeStyle(lineWidth: gross * 0.105, lineCap: .round)).rotationEffect(.degrees(-90))
      VStack(spacing: -1) { Text(fmt(r.wert)).font(.s(gross * (wort ? 0.34 : 0.38), .medium)).tracking(-0.6); if wort { Text(r.wort).font(.s(max(10.5, gross * 0.15))).foregroundStyle(Ton.fg2) } }
    }.padding(gross * 0.05).frame(width: gross, height: gross).accessibilityElement(children: .ignore).accessibilityLabel("Bereitschaft \(fmt(r.wert)), \(r.wort)")
  }
}

/* Die Woche als sieben Säulen: gefahren gefüllt, geplant als Umriss, die Farbe ist die Härte; die Höhe sind die Minuten.
   Jeder Tag führt hinein: gefahren zur Fahrt, geplant zur Erklärung */
struct WocheReihe: View {
  let tage: [Plantag], art: [Haerte], ziele: [Wohin?]
  private static let kurz = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
  var body: some View {
    let hoch = max(30, tage.map(\.minuten).max() ?? 30)
    HStack(alignment: .bottom, spacing: 6) {
      ForEach(Array(tage.enumerated()), id: \.element.tag) { i, t in
        let da = t.minuten > 0 && (t.gefahren || t.tag >= heuteTag()), h = da ? max(16, 72 * CGFloat(t.minuten / hoch)) : 6, form = RoundedRectangle(cornerRadius: min(9, h / 2), style: .continuous)
        let saeule = VStack(spacing: 6) {
          HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(da ? (t.art == .test && !t.gefahren ? "Test" : fmt(t.minuten)) : " ").font(.s(13, t.gefahren || t.heute ? .semibold : .regular))
            if da && (t.art != .test || t.gefahren) { Text("min").font(.s(10.5)) }
          }.lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(t.gefahren || t.heute ? Ton.fg : Ton.fg2)
          ZStack { if t.gefahren { form.fill(art[i].farbe) } else if da { form.fill(art[i].farbe.opacity(t.heute ? 0.16 : 0)); form.strokeBorder(art[i].farbe, style: StrokeStyle(lineWidth: t.heute ? 2 : 1.4, dash: t.heute ? [] : [3, 3])) } else { form.fill(Ton.mulde) } }.frame(height: h)
          Text(Self.kurz[i % 7]).font(.s(13, t.heute ? .semibold : .regular)).foregroundStyle(t.heute ? Ton.fg : Ton.fg2)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).contentShape(Rectangle())
        if let z = ziele[i] { NavigationLink(value: z) { saeule }.buttonStyle(Griff()) } else { saeule }
      }
    }.fixedSize(horizontal: false, vertical: true)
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
    let st = SaisonStand(s, m.fahrten, ftp: m.werte.ftp, heute: heute), e = s.art == .ftp ? "W" : "km"
    Kachel(wohin: .saison) {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Saison", rechts: st.rest == 0 ? "endet heute" : st.rest == 1 ? "noch 1 Tag" : st.rest < 21 ? "noch \(st.rest) Tage" : "noch \(st.rest / 7) Wochen", pfeil: true)
        HStack(alignment: .firstTextBaseline) { Ziffer(zahl: fmt(st.jetzt), einheit: e, pt: 30); Spacer(); Image(systemName: "flag").font(.s(15)).foregroundStyle(Ton.fg2); Ziffer(zahl: fmt(s.ziel), einheit: e, pt: 30) }
        Bahnbalken(anteil: st.anteil, farbe: Ton.gut)
      }
    }
  }
}
/* Die ganze Saison: das Ziel mit allen Wochen als Helden, der Stand, die Tage der gewählten Woche */
struct SaisonSeite: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var wahl: Int?
  @State private var aendern = false
  var body: some View {
    let heute = heuteTag()
    if let s = m.saison {
      let W = wochen(s), jetzt = W.firstIndex { $0.mo == montag(heute) } ?? (heute < W[0].mo ? 0 : W.count - 1), i = min(wahl ?? jetzt, W.count - 1), w = W[i], st = SaisonStand(s, m.fahrten, ftp: m.werte.ftp, heute: heute), e = s.art == .ftp ? "W" : "km"
      let ist = W.map { wocheIst(m.fahrten, mo: $0.mo) }
      Unterseite(titel: "Saison") {
        Held(name: s.art == .ftp ? "Ziel-FTP bis \(tagText(tagAus(s.bis), "d. MMMM"))" : "Lange Tour bis \(tagText(tagAus(s.bis), "d. MMMM"))", zahl: fmt(s.ziel), einheit: e, unter: s.ziel > st.jetzt ? "noch \(fmt(s.ziel - st.jetzt)) \(e)" : "geschafft") { EmptyView() } bild: {
          VStack(spacing: 8) {
            /* jede Woche: hell was gefahren ist, blass was sie vorsieht */
            Striche(s: W.indices.map { k in Strich([.init(wert: ist[k].punkte, farbe: ist[k].punkte >= W[k].soll ? Auf.gut : Auf.fg.opacity(0.9)), .init(wert: max(0, W[k].soll - ist[k].punkte), farbe: Auf.fg.opacity(0.24))]) }, wahl: $wahl, ruhe: jetzt, breit: 22) { k in
              Blase(zahl: fmt(W[k].soll > 0 ? ist[k].punkte / W[k].soll * 100 : 0), einheit: "% vom Plan", unter: "Woche \(W[k].nr)" + (W[k].art == .ruhe ? ", ruhig" : W[k].art == .ziel ? ", Ziel" : ""))
            }.frame(height: 170)
            AchseText(texte: [tagText(W[0].mo, "d. MMM"), tagText(tagAus(s.bis), "d. MMM")], held: true)
          }
        }
        Kachel {
          VStack(alignment: .leading, spacing: 4) {
            Kopf(text: "Woche \(w.nr) von \(W.count)", rechts: ist[i].tage == 0 ? nil : "\(fmt(ist[i].km)) km").padding(.bottom, 4)
            ForEach(planTage(s, m.fahrten, heute: heute, ftp: m.werte.ftp, von: w.mo, bis: w.mo + 6, mitTest: true)) { t in
              let z = m.ziel(t), zeile = HStack(spacing: 10) {
                Text(tagText(t.tag, "EE")).font(.s(15.5, t.heute ? .semibold : .regular)).foregroundStyle(t.heute ? Ton.fg : Ton.fg2).frame(width: 34, alignment: .leading)
                if t.gefahren { Text("Gefahren").font(.s(15.5, .medium)); Spacer(); Text("\(fmt(t.minuten)) min, \(fmt(t.km, 1)) km").font(.s(15.5)); Image(systemName: "checkmark").font(.s(12, .bold)).foregroundStyle(Ton.gut) }
                else if t.minuten > 0 { Text(t.art == .test ? "FTP-Test" : t.art.name).font(.s(15.5, .medium)); Spacer(); Text(t.art == .test ? "" : "\(fmt(t.minuten)) min, \(fmt(t.watt)) W").font(.s(15.5)).foregroundStyle(Ton.fg2) }
                else { Text(t.tag < heute ? "–" : "Frei").font(.s(15.5)).foregroundStyle(Ton.fg3); Spacer() }
                if z != nil { Image(systemName: "chevron.right").font(.s(12, .semibold)).foregroundStyle(Ton.fg3) }
              }.lineLimit(1).frame(height: 40).contentShape(Rectangle())
              if let z { NavigationLink(value: z) { zeile }.buttonStyle(Griff()) } else { zeile }
            }
          }
        }
        Kachel {
          VStack(spacing: 14) {
            HStack { Kennwert(zahl: fmt(st.jetzt), einheit: e, schild: s.art == .ftp ? "FTP jetzt" : "Längste Fahrt"); Kennwert(zahl: String(st.n), einheit: "", schild: "Fahrten") }
            HStack { Kennwert(zahl: fmt(st.km), einheit: "km", schild: "Gefahren"); Kennwert(zahl: stunden(st.sek), einheit: "h", schild: "Im Sattel") }
          }
        }
        Hauptknopf(text: "Ziel ändern") { aendern = true }.padding(.top, 6)
      }
      .sheet(isPresented: $aendern) { SaisonZiel() }
      .onChange(of: m.saison == nil) { _, weg in if weg { zurueck() } }
    } else { Color.clear.onAppear { zurueck() } }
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
  @State private var bereit = false
  var body: some View {
    let heute = heuteTag(), wochenBis = max(0, Double(tagNr(bis) - heute) / 7), fit = form(m.fahrten, heute: heute).fitness
    let schaetzung = schaetzeFtp(m.werte.ftp, fitness: fit, tage: tage, minuten: minuten, wochenBis: wochenBis)
    ScrollView {
      VStack(spacing: SPALT) {
        HStack {
          Text(m.saison == nil ? "Neue Saison" : "Ziel").font(.s(26, .semibold)).tracking(-0.7); Spacer()
          Button { zu() } label: { Image(systemName: "xmark").font(.s(14, .semibold)).frame(width: 44, height: 44).background(Ton.karte, in: Circle()) }.buttonStyle(Griff()).accessibilityLabel("Schließen")
        }.padding(.top, 22).padding(.horizontal, 6).padding(.bottom, 6)
        Kachel {
          VStack(spacing: 10) {
            Wahlreihe(namen: ["FTP", "Lange Tour"], wahl: Binding(get: { art }, set: { if $0 != art { art = $0; ziel = $0 == 0 ? runde(m.werte.ftp * 1.05) : 100 } }), innen: true)
            Einstellung(name: art == 0 ? "Ziel-FTP" : "Länge") { Stufen(zahl: fmt(ziel), einheit: art == 0 ? "W" : "km") { ziel = art == 0 ? min(500, max(80, ziel + $0)) : min(400, max(30, ziel + $0 * 5)) } }
            Trenner()
            Einstellung(name: "Bis") { DatePicker("", selection: $bis, in: Date().addingTimeInterval(7 * 86400)..., displayedComponents: .date).labelsHidden().environment(\.locale, Locale(identifier: "de_DE")).tint(Ton.fg) }
          }
        }
        Kachel {
          VStack(spacing: 10) {
            Einstellung(name: "Fahrten je Woche") { Stufen(zahl: fmt(tage), einheit: "") { tage = min(7, max(1, tage + $0)) } }
            Trenner()
            Einstellung(name: "Minuten je Fahrt") { Stufen(zahl: fmt(minuten), einheit: "") { minuten = min(180, max(20, minuten + $0 * 5)) } }
          }
        }
        Kachel {
          HStack(alignment: .top) {
            Kennwert(zahl: stunden(tage * minuten * 60), einheit: "h", schild: "Je Woche")
            if art == 0 {
              Kennwert(zahl: fmt(schaetzung), einheit: "W", schild: "Reicht etwa für", farbe: schaetzung >= ziel ? Ton.gut : Ton.achtung)
              if schaetzung < ziel { Kennwert(zahl: stundenFuer(m.werte.ftp, fitness: fit, zielFtp: ziel, wochenBis: wochenBis).map { stunden($0 * 3600) } ?? "20+", einheit: "h", schild: "Ziel braucht") }
            } else { Kennwert(zahl: fmt(wochenBis), einheit: "", schild: "Wochen") }
          }
        }
        Hauptknopf(text: m.saison == nil ? "Saison starten" : "Ziel übernehmen") { speichern(heute) }.padding(.top, 8)
        if m.saison != nil { Zweimal(text: "Saison beenden", sicher: "Wirklich beenden") { m.setze(saison: nil); zu() } }
      }
      .padding(.horizontal, RAND).padding(.bottom, 24)
    }
    .background(Ton.grund.ignoresSafeArea()).foregroundStyle(Ton.fg).monospacedDigit()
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
