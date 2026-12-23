/* Heute: oben der Weg. Der Kamm ist die eigene Fitness der letzten zwölf Wochen, der helle Punkt ist heute, gepunktet geht
   es weiter, wenn man nach Plan fährt. Im Himmel steht, was der Tag vorsieht, und die Sonne (nachts der Mond) trägt die
   Bereitschaft. Darunter die Woche, was auffällt, der Stand als Zeilen (Zahl, was sie heißt, ob sie üblich ist), die letzten Fahrten, Saison. Und die
   Saison selbst: alle Wochen, das Ziel einstellen. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct HeuteSeite: View {
  @Environment(Modell.self) private var m
  @Binding var seite: Int
  @State private var ziel = false
  @State private var garmin = false
  @State private var stelle: Int?
  private static let schritt = 3
  var body: some View {
    let heute = heuteTag(), v = formVerlauf(m.alle, heute: heute, tage: 84), licht = Licht.um(Date())
    let st = stride(from: v.count - 1, through: 0, by: -Self.schritt).reversed().map { v[$0] }, vor = m.plan == nil ? [] : m.voraus
    let kommt = stride(from: Self.schritt - 1, to: vor.count, by: Self.schritt).map { vor[$0] }, jetztX: CGFloat = kommt.isEmpty ? 0.86 : 0.70
    let alle = st.map(\.fitness) + kommt, lo = alle.min() ?? 0, hi = alle.max() ?? 1, sp = max(hi - lo, hi * 0.3, 4), u = (lo + hi - sp) / 2
    let zug = Zug.aus(st.count > 1 ? st.map(\.fitness) : [lo, lo], lo: u, hi: u + sp, bis: jetztX, unten: 0.40, oben: 0.90)
    let weiter = kommt.isEmpty ? nil : Zug.aus([st.last?.fitness ?? lo] + kommt, lo: u, hi: u + sp, von: jetztX, bis: 0.965, unten: 0.40, oben: 0.90)
    let amZiel = m.saison.map { tagAus($0.bis) <= heute + 28 } ?? false, i = stelle.map { min($0, max(0, st.count - 1)) }
    Blatt(bild: Landschaft(licht: licht, zug: zug, voraus: weiter, ziel: amZiel, stelle: i.map { jetztX * CGFloat($0) / CGFloat(max(1, st.count - 1)) }, kamm: 216, saat: 2), hoehe: 448) {
      ZStack(alignment: .topLeading) {
        GeometryReader { g in Color.clear.abfahren(st.count, $stelle, rechts: g.size.width * (1 - jetztX)) }.frame(height: 190).padding(.horizontal, -RAND).frame(maxHeight: .infinity, alignment: .bottom)
        himmel(heute, licht)
        fitness(i.map { st[$0] } ?? st.last, v, frei: i == nil).frame(maxHeight: .infinity, alignment: .bottom)
      }
    } inhalt: {
      woche(heute)
      if !m.auffaelliges.isEmpty { auffaellig }
      werte(heute, v)
      if m.health.anzubieten || (!m.garmin.verbunden && !m.sim) { VStack(spacing: 10) { Verbinden(garmin: $garmin) } }
      if !m.alle.isEmpty { zuletzt }
      if let s = m.saison, m.plan != nil { NavigationLink(value: Wohin.saison) { SaisonKarte(s: s, heute: heute) }.buttonStyle(Griff()) }
    }
    .sheet(isPresented: $ziel) { SaisonZiel() }
    .sheet(isPresented: $garmin) { GarminBlatt() }
  }

  /* Im Himmel: mit Saison die Fahrt für heute, sonst die Woche; rechts die Sonne mit der Bereitschaft */
  private func himmel(_ heute: Int, _ licht: Licht) -> some View {
    let woche = summe(m.alle, von: montag(heute), bis: heute), datum = tagText(heute, "EEEE, d. MMMM")
    return VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top) {
        Text(datum).font(.manrope(15, .semibold)).foregroundStyle(Farbe.fg.opacity(0.85)).padding(.top, 10); Spacer()
        if let r = m.bereit {
          NavigationLink(value: Wohin.bereit) { VStack(spacing: 7) { Gestirn(wert: r.wert, mond: licht.rand.x < 0.45); Text(r.wort).font(.manrope(14, .bold)) }.contentShape(Rectangle()) }.buttonStyle(Griff()).padding(.top, 6)
        } else if m.plan == nil { saisonKnopf.padding(.top, 2) }
      }.frame(height: 128, alignment: .top)
      if let p = m.plan {
        Himmelwort(unter: p.art == .test ? "25 min, bis nichts mehr geht" : p.art != .frei ? "\(fmt(p.minuten)) min mit \(fmt(p.watt)) W" : "\(p.fahrtenIst) von \(p.fahrtenSoll) Fahrten diese Woche",
                   gross: p.art == .frei ? (p.erledigt ? "Geschafft" : "Frei") : p.art.name, pt: 60)
      } else {
        Himmelwort(unter: woche.n == 0 ? "Noch keine Fahrt diese Woche" : "diese Woche, \(stunden(woche.sek)) h im Sattel", gross: fmt(woche.km), einheit: "km", pt: 60)
      }
    }
  }
  private var saisonKnopf: some View { Button { ziel = true } label: { Text("Saison starten").font(.manrope(15, .bold)).padding(.horizontal, 18).frame(height: 44) }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: Capsule()) }

  /* Auf dem Berg: die Fitness, beim Abfahren die des Tages unter dem Finger */
  private func fitness(_ t: FormTag?, _ v: [FormTag], frei: Bool) -> some View {
    let d = v.count > 28 ? v[v.count - 1].fitness - v[v.count - 29].fitness : 0
    return NavigationLink(value: Wohin.belastung) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(fmt(t?.fitness ?? 0)).gross(34).contentTransition(.numericText())
        Text("Fitness").font(.manrope(15, .bold)); Text(frei ? rangText(rang(m.alle, heute: heuteTag())) ?? "\(wandel(runde(d))) in vier Wochen" : t.map { tagText($0.tag, "d. MMMM") } ?? "").font(.manrope(14, .semibold)).foregroundStyle(frei && d >= 1 && !(rangText(rang(m.alle, heute: heuteTag())) ?? "").contains("%") ? Farbe.gut : Farbe.fg.opacity(0.8))
      }.lineLimit(1).shadow(color: .black.opacity(0.45), radius: 6).padding(.vertical, 8).contentShape(Rectangle())
    }.buttonStyle(Griff())
  }
  private func woche(_ heute: Int) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      if let s = m.saison, m.plan != nil { WocheReihe(tage: wochenplan(s, m.fahrten, heute: heute, ftp: m.werte.ftp, mitTest: true)) }
      else {
        WocheReihe(tage: (0..<7).map { i in
          let t = montag(heute) + i, am = m.alle.filter { tagVon($0) == t }
          return Plantag(tag: t, heute: t == heute, gefahren: !am.isEmpty, art: .frei, minuten: runde(am.reduce(0) { $0 + $1.zeit } / 60), watt: 0, km: am.reduce(0) { $0 + $1.km })
        })
        if m.bereit != nil { saisonKnopf }
      }
    }
  }

  /* Was seit Kurzem anders ist: Gutes grün, zu Beachtendes bernstein; jede Zeile führt zur Kurve dahinter */
  private var auffaellig: some View {
    VStack(alignment: .leading, spacing: 8) {
      Kopf(text: "Fällt auf")
      VStack(spacing: 0) {
        ForEach(m.auffaelliges) { a in
          NavigationLink(value: weg(a.ziel)) { Hinweiszeile(bild: a.gut ? "arrow.up.right" : "exclamationmark", text: a.text, wert: a.wert, farbe: a.gut ? Farbe.gut : Farbe.bernstein).padding(.vertical, 9) }.buttonStyle(Griff())
        }
      }
    }
  }
  private func weg(_ z: Auffaellig.Ziel) -> Wohin { switch z { case .kurve: .kurve; case .fitness: .belastung; case .hrv: .mess(.hrv); case .puls: .mess(.puls); case .schlaf: .mess(.schlaf); case .vo2: .mess(.vo2) } }

  private func werte(_ heute: Int, _ v: [FormTag]) -> some View {
    let t = v.last, woche = summe(m.alle, von: montag(heute), bis: heute), folge = serie(m.alle, heute: heute), b = m.koerper, l = wochenlast(m.alle, heute: heute), s = stand(ftp: m.werte.ftp, gewicht: m.werte.weight)
    return VStack(alignment: .leading, spacing: 4) {
      Kopf(text: "Dein Stand")
      VStack(spacing: 0) {
        NavigationLink(value: Wohin.belastung) { Wertzeile(schild: "Form", zahl: anfangGross(formWort(t?.form ?? 0)), unter: formRat(t?.form ?? 0), farbe: formFarbe(t?.form ?? 0), wort: true) }.buttonStyle(Griff()); Trenner()
        NavigationLink(value: Wohin.belastung) { Wertzeile(schild: "Training", zahl: l.lage.name, unter: l.satz, farbe: l.lage == .haelt ? Farbe.fg : l.lage.farbe, wort: true) }.buttonStyle(Griff()); Trenner()
        NavigationLink(value: Wohin.kurve) { Wertzeile(schild: "FTP", zahl: fmt(m.werte.ftp), einheit: "W", unter: s.naechste.map { "\(s.name), noch \(fmt(s.fehlt)) W bis „\($0)“" } ?? s.name) }.buttonStyle(Griff()); Trenner()
        NavigationLink(value: Wohin.umfang) { Wertzeile(schild: "Diese Woche", zahl: fmt(woche.km), einheit: "km", unter: folge > 1 ? "\(folge) Wochen in Folge" : "\(stunden(woche.sek)) h") }.buttonStyle(Griff())
        ForEach([Messart.hrv, .schlaf, .puls, .vo2], id: \.self) { a in
          if let w = b.letzter(a, heute: heute, tage: a == .vo2 ? 60 : 2) { Trenner(); NavigationLink(value: Wohin.mess(a)) { MessZeile(a: a, jetzt: w, b: b, heute: heute) }.buttonStyle(Griff()) }
        }
      }
    }
  }

  private var zuletzt: some View {
    VStack(alignment: .leading, spacing: 16) {
      Button { seite = 3 } label: { Kopf(text: "Zuletzt gefahren", pfeil: true).contentShape(Rectangle()) }.buttonStyle(Griff())
      ScrollView(.horizontal) {
        LazyHStack(spacing: 12) { ForEach(m.alle.prefix(8)) { f in FahrtBild(f: f, hoehe: 188).containerRelativeFrame(.horizontal) { w, _ in min(330, w * 0.82) } } }.scrollTargetLayout()
      }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).contentMargins(.horizontal, RAND, for: .scrollContent).scrollClipDisabled().frame(height: 188).padding(.horizontal, -RAND)
    }
  }
}

/* Die Woche als sieben Tage: gefahren gefüllt mit Minuten, geplant als Ring, frei nur ein Punkt, heute heller */
struct WocheReihe: View {
  let tage: [Plantag]
  private static let kurz = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(tage.enumerated()), id: \.element.tag) { i, t in
        let geplant = !t.gefahren && t.minuten > 0
        VStack(spacing: 9) {
          Text(WocheReihe.kurz[i % 7]).font(.manrope(13, t.heute ? .bold : .semibold)).foregroundStyle(t.heute ? Farbe.fg : Farbe.fg2.opacity(0.7))
          ZStack {
            if t.gefahren { Circle().fill(Farbe.gut); Text(fmt(t.minuten)).font(.sora(14, .bold)).foregroundStyle(Ton.grund) }
            else if geplant {
              Circle().strokeBorder(t.heute ? Farbe.bernstein : Farbe.fg.opacity(0.28), lineWidth: t.heute ? 2.5 : 1.5)
              Text(t.art == .test ? "FTP" : fmt(t.minuten)).font(.sora(t.art == .test ? 11.5 : 14, .semibold)).foregroundStyle(t.heute ? Farbe.bernstein : Farbe.fg.opacity(0.85))
            } else { Circle().fill(Farbe.fg.opacity(t.heute ? 0.8 : 0.22)).frame(width: 6, height: 6) }
          }.frame(width: 42, height: 42)
        }.frame(maxWidth: .infinity)
      }
    }.padding(.horizontal, -4)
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
    Abschnitt {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Saison bis \(tagText(tagAus(s.bis), "d. MMMM"))", rechts: st.rest == 0 ? "Heute" : st.rest == 1 ? "noch 1 Tag" : st.rest < 21 ? "noch \(st.rest) Tage" : "noch \(st.rest / 7) Wochen", pfeil: true)
        HStack(alignment: .firstTextBaseline, spacing: 5) {
          Text(fmt(st.jetzt)).gross(44).foregroundStyle(st.anteil > 0 ? Farbe.gut : Farbe.fg); Spacer(); Text(fmt(s.ziel)).gross(44)
          Text(s.art == .ftp ? "W" : "km").font(.manrope(17)).foregroundStyle(Farbe.fg2)
        }
        Zielweg(anteil: st.anteil)
        HStack {
          Kennwert(zahl: fmt(st.km), einheit: "km", schild: "In der Saison", pt: 22)
          Kennwert(zahl: String(st.n), einheit: "", schild: "Fahrten", pt: 22)
          Kennwert(zahl: stunden(st.sek), einheit: "h", schild: "Im Sattel", pt: 22)
        }
        if let p, p.soll > 0 {
          let da = p.ist >= p.soll
          VStack(alignment: .leading, spacing: 6) {
            HStack { Text("Wochenziel").font(.manrope(14, .semibold)).foregroundStyle(Farbe.fg2); Spacer(); Text(da ? "geschafft" : "\(fmt(min(99, p.ist / p.soll * 100))) %").font(.manrope(14, .bold)).foregroundStyle(da ? Farbe.gut : Farbe.fg) }
            Bahnbalken(anteil: p.ist / p.soll, farbe: da ? Farbe.gut : Farbe.bernstein, hoehe: 6)
          }
        }
      }
    }
  }
}

/* Der Weg zum Ziel: was geschafft ist, leuchtet, der Rest ist gepunktet, am Ende die Fahne */
struct Zielweg: View {
  let anteil: Double
  var body: some View {
    let a = CGFloat(min(max(anteil, 0.0), 1)), zug = Zug([CGPoint(x: 0.02, y: 0.22), CGPoint(x: 0.25, y: 0.34), CGPoint(x: 0.45, y: 0.30), CGPoint(x: 0.7, y: 0.52), CGPoint(x: 0.95, y: 0.62)]), x = 0.02 + 0.93 * a
    ZStack {
      Weiter(zug: Zug((0...20).map { k in let u = x + (0.95 - x) * CGFloat(k) / 20; return CGPoint(x: u, y: zug.y(u)) }), ziel: true)
      Leuchtlinie(zug: zug, hitze: [0.3, 0.9], bis: Double(a), dick: 3)
    }.frame(height: 62)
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
    if let s = m.saison {
      let W = wochen(s), jetzt = W.firstIndex { $0.mo == montag(heute) } ?? (heute < W[0].mo ? 0 : W.count - 1), w = W[wahl >= 0 && wahl < W.count ? wahl : jetzt]
      let st = SaisonStand(s, m.fahrten, ftp: m.werte.ftp, heute: heute), steig = aufstieg(W, heute)
      Unterseite(bild: Landschaft(licht: .um(Date()), zug: steig.da, hitze: [0.25, 0.85], voraus: steig.weiter, ziel: true, kamm: 230, saat: 5), hoehe: 400) {
        Himmelwort(klein: s.art == .ftp ? "Ziel-FTP" : "Ziel: lange Tour", unter: "bis \(tagText(tagAus(s.bis), "d. MMMM yyyy"))", gross: fmt(s.ziel), einheit: s.art == .ftp ? "W" : "km", pt: 72)
      } inhalt: {
        Abschnitt {
          VStack(alignment: .leading, spacing: 14) {
            HStack {
              Kennwert(zahl: fmt(st.jetzt), einheit: s.art == .ftp ? "W" : "km", schild: s.art == .ftp ? "FTP jetzt" : "Längste Fahrt", farbe: st.anteil > 0 ? Farbe.gut : Farbe.fg, pt: 36)
              Kennwert(zahl: fmt(st.km), einheit: "km", schild: "In der Saison")
            }
            HStack {
              Kennwert(zahl: String(st.n), einheit: "", schild: "Fahrten", pt: 22)
              Kennwert(zahl: stunden(st.sek), einheit: "h", schild: "Im Sattel", pt: 22)
              Kennwert(zahl: fmt(st.hm), einheit: "Hm", schild: "Höhe", pt: 22)
            }
          }
        }
        Abschnitt {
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
        Button { aendern = true } label: { Text("Ziel ändern").font(.manrope(16, .bold)).foregroundStyle(Ton.grund).frame(maxWidth: .infinity).padding(.vertical, 15).background(Farbe.fg, in: Capsule()) }.buttonStyle(Griff()).padding(.top, 4)
      }
      .sheet(isPresented: $aendern) { SaisonZiel() }
      .onChange(of: m.saison == nil) { _, weg in if weg { zurueck() } }
    } else { Color.clear.onAppear { zurueck() } }
  }
  /* Die Saison als Aufstieg: jede Woche so viel höher, wie sie Punkte vorsieht; bis heute leuchtet der Weg */
  private func aufstieg(_ W: [Woche], _ heute: Int) -> (da: Zug, weiter: Zug) {
    var auf = [0.0]; for w in W { auf.append(auf.last! + w.soll) }
    let ganz = max(auf.last ?? 1, 1), n = CGFloat(W.count), p = auf.enumerated().map { i, v in CGPoint(x: 0.94 * CGFloat(i) / n, y: 0.20 + 0.66 * CGFloat(v / ganz)) }, z = Zug(p)
    let x = min(0.94, max(0.05, 0.94 * CGFloat(heute - W[0].mo) / (7 * n))), da = p.filter { $0.x < x - 0.01 } + [CGPoint(x: x, y: z.y(x))]
    return (Zug(da.count > 1 ? da : [CGPoint(x: 0, y: p[0].y)] + da), Zug([CGPoint(x: x, y: z.y(x))] + p.filter { $0.x > x + 0.01 }))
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
          Button { zu() } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 36, height: 36).background(Ton.feld, in: Circle()) }.buttonStyle(Griff())
        }.padding(.top, 22)
        Feld {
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
        Feld {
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
        Button { speichern(heute) } label: { Text(m.saison == nil ? "Saison starten" : "Übernehmen").font(.manrope(16, .bold)).foregroundStyle(Ton.grund).frame(maxWidth: .infinity).padding(.vertical, 15).background(Farbe.fg, in: Capsule()) }.buttonStyle(Griff()).padding(.top, 4)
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
