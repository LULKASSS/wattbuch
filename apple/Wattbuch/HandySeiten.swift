/* Verlauf (Fitness, Kilometer, FTP, Bestwerte, Geschafftes), Fahrten (Liste und eine Fahrt im Einzelnen) und
   Strecken (Liste und eine Strecke mit der Leistung über dem Profil, Anstiegen und Versuchen). */
#if os(iOS)
import SwiftUI
import WattbuchKern

/* ---------- Verlauf ---------- */
struct VerlaufSeite: View {
  @Environment(Modell.self) private var m
  @State private var spanne = 1
  @State private var zeitArt = 0
  @State private var balken = 11
  var body: some View {
    let heute = heuteTag()
    VStack(spacing: 14) {
      Titel(text: "Verlauf")
      if m.fahrten.isEmpty { Text("Noch keine Fahrt").font(.manrope(16)).foregroundStyle(Farbe.fg2).padding(.top, 40) }
      else {
        fitness(heute)
        kilometer(heute)
        ftp
        let beste = bestwerte(m.fahrten)
        if !beste.isEmpty {
          Karte {
            VStack(spacing: 12) {
              Kopf(text: "Bestwerte")
              ForEach(beste, id: \.name) { b in
                HStack(alignment: .firstTextBaseline) {
                  VStack(alignment: .leading, spacing: 1) { Text(b.name).font(.manrope(15, .semibold)); Text(wann(b.start)).font(.manrope(12)).foregroundStyle(Farbe.fg2) }
                  Spacer()
                  Text(b.art == .zeit ? zeit(b.wert) : fmt(b.wert, b.art == .km || b.art == .kmh ? 1 : 0)).gross(22)
                  Text(b.art == .km ? "km" : b.art == .kmh ? "km/h" : b.art == .watt ? "W" : b.art == .hm ? "Hm" : "").font(.manrope(13)).foregroundStyle(Farbe.fg2)
                }
              }
            }
          }
        }
        let ms = meilensteine(m.fahrten, hoechstens: 12)
        if !ms.isEmpty {
          Karte { VStack(alignment: .leading, spacing: 12) { Kopf(text: "Geschafft"); ForEach(ms) { x in NavigationLink(value: Wohin.fahrt(x.fahrt)) { MeilensteinZeile(x: x) }.buttonStyle(.plain) } } }
        }
      }
    }
  }
  private func fitness(_ heute: Int) -> some View {
    let tage = [42, 91, 365][spanne], fo = form(m.fahrten, heute: heute, tage: tage), v = fo.verlauf
    let vor = v.count > 28 ? v[v.count - 29] : v.first ?? 0, d = fo.fitness - vor
    return Karte {
      VStack(alignment: .leading, spacing: 14) {
        HStack(alignment: .top) {
          Kennwert(zahl: fmt(fo.fitness), einheit: "", schild: "Fitness", farbe: d > 0.5 ? Farbe.gut : Farbe.fg, pt: 40)
          Kennwert(zahl: fmt(fo.ermuedung), einheit: "", schild: "Ermüdung", pt: 24)
          Kennwert(zahl: (fo.form > 0 ? "+" : fo.form < -0.5 ? "−" : "") + fmt(abs(fo.form)), einheit: "", schild: formWort(fo.form).prefix(1).uppercased() + formWort(fo.form).dropFirst(), pt: 24)
        }
        Linie(v, farbe: d > 0.5 ? Farbe.gut : Farbe.hell, abNull: true).frame(height: 120)
        HStack {
          Wahlreihe(namen: ["6 Wochen", "3 Monate", "1 Jahr"], wahl: $spanne)
        }
        if abs(d) >= 0.5 { Text("\(d > 0 ? "+" : "−")\(fmt(abs(d))) in vier Wochen").font(.manrope(13, .semibold)).foregroundStyle(d > 0 ? Farbe.gut : Farbe.fg2) }
      }
    }
  }
  private func kilometer(_ heute: Int) -> some View {
    let art = ZeitArt.allCases[zeitArt], n = art == .jahr ? 5 : 12, z = zeitraeume(m.fahrten, art, heute: heute, n: n), i = min(max(balken, 0), z.count - 1), w = z[i]
    return Karte {
      VStack(alignment: .leading, spacing: 14) {
        Kopf(text: "Kilometer", rechts: w.name, farbe: Farbe.hell)
        HStack(alignment: .top) {
          Kennwert(zahl: fmt(w.km), einheit: "km", schild: w.n == 1 ? "1 Fahrt" : "\(w.n) Fahrten", pt: 40)
          Kennwert(zahl: stunden(w.sek), einheit: "h", schild: "Im Sattel", pt: 24)
          Kennwert(zahl: fmt(w.hm), einheit: "Hm", schild: "Höhe", pt: 24)
        }
        Balken(werte: z.map(\.km), namen: z.enumerated().map { k, x in art == .woche && k % 2 == 1 ? "" : x.kurz }, wahl: Binding(get: { i }, set: { balken = $0 })).frame(height: 130)
        Wahlreihe(namen: ["Woche", "Monat", "Jahr"], wahl: Binding(get: { zeitArt }, set: { zeitArt = $0; balken = $0 == 2 ? 4 : 11 }))
      }
    }
  }
  /* Die FTP als Treppe über die Zeit */
  private var ftp: some View {
    let v = ftpVerlauf(m.fahrten, ftpJetzt: m.werte.ftp), erst = v.first?.ftp ?? m.werte.ftp, d = m.werte.ftp - erst
    return Karte {
      VStack(alignment: .leading, spacing: 14) {
        HStack(alignment: .top) {
          Kennwert(zahl: fmt(m.werte.ftp), einheit: "W", schild: "FTP", farbe: d > 0 ? Farbe.gut : Farbe.fg, pt: 40)
          Kennwert(zahl: fmt(m.werte.ftp / max(m.werte.weight, 1), 2), einheit: "W/kg", schild: "Je Kilo", pt: 24)
          if d != 0 { Kennwert(zahl: (d > 0 ? "+" : "−") + fmt(abs(d)), einheit: "W", schild: "seit \(datum(v[0].start).map { tagText(tagNr($0), "MMM yy") } ?? "")", farbe: d > 0 ? Farbe.gut : Farbe.fg, pt: 24) }
        }
        if v.count > 1 { Treppe(punkte: v).frame(height: 90) }
      }
    }
  }
}
struct Treppe: View {
  let punkte: [FtpPunkt]
  var body: some View {
    Canvas { c, g in
      let t = punkte.map { datum($0.start)?.timeIntervalSince1970 ?? 0 }, t0 = t.first ?? 0, t1 = max(Date().timeIntervalSince1970, t.last ?? 1), sp = max(t1 - t0, 1)
      let lo = (punkte.map(\.ftp).min() ?? 0) - 6, hi = (punkte.map(\.ftp).max() ?? 1) + 4
      func x(_ z: Double) -> CGFloat { g.width * CGFloat((z - t0) / sp) }
      func y(_ w: Double) -> CGFloat { g.height * (1 - CGFloat((w - lo) / max(hi - lo, 1))) }
      var l = Path(); l.move(to: CGPoint(x: 0, y: y(punkte[0].ftp)))
      for i in 1..<punkte.count { l.addLine(to: CGPoint(x: x(t[i]), y: y(punkte[i - 1].ftp))); l.addLine(to: CGPoint(x: x(t[i]), y: y(punkte[i].ftp))) }
      l.addLine(to: CGPoint(x: g.width, y: y(punkte.last!.ftp)))
      var f = l; f.addLine(to: CGPoint(x: g.width, y: g.height)); f.addLine(to: CGPoint(x: 0, y: g.height)); f.closeSubpath()
      c.fill(f, with: .linearGradient(Gradient(colors: [Farbe.gut.opacity(0.28), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      c.stroke(l, with: .color(Farbe.gut), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
    }
  }
}

/* ---------- Fahrten ---------- */
struct FahrtenSeite: View {
  @Environment(Modell.self) private var m
  @State private var filter = 0
  var body: some View {
    let f = DateFormatter(); let _ = (f.locale = Locale(identifier: "de_DE"), f.dateFormat = "MMMM yyyy")
    let liste = filter == 0 ? m.fahrten : m.fahrten.filter { $0.rolle == (filter == 1) }
    let monate = Dictionary(grouping: liste) { String($0.start.prefix(7)) }.sorted { $0.key > $1.key }
    LazyVStack(spacing: 10) {
      Titel(text: "Fahrten")
      if m.fahrten.contains(where: { !$0.rolle }) { Wahlreihe(namen: ["Alle", "Rolle", "Draußen"], wahl: $filter) }
      if liste.isEmpty { Text("Noch keine Fahrt").font(.manrope(16)).foregroundStyle(Farbe.fg2).padding(.top, 40) }
      ForEach(monate, id: \.key) { monat in
        HStack(alignment: .firstTextBaseline) {
          Text(datum(monat.value[0].start).map { f.string(from: $0) } ?? monat.key).schild(11)
          Spacer()
          Text("\(fmt(monat.value.reduce(0) { $0 + $1.km })) km · \(stunden(monat.value.reduce(0) { $0 + $1.zeit })) h").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2)
        }.padding(.top, 14).padding(.horizontal, 4)
        ForEach(monat.value) { r in NavigationLink(value: Wohin.fahrt(r.id)) { FahrtZeile(r: r) }.buttonStyle(.plain) }
      }
    }
  }
}
struct FahrtZeile: View {
  let r: FahrtKurz
  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        Text(r.name).font(.sora(16, .semibold)).lineLimit(1)
        Text(wann(r.start) + (r.rolle ? "" : " · draußen")).font(.manrope(12.5)).foregroundStyle(Farbe.fg2).lineLimit(1).minimumScaleFactor(0.8)
      }
      Spacer(minLength: 6)
      Funke(spur: r.spur, farbe: Farbe.hell.opacity(0.8)).frame(width: 52, height: 28)
      VStack(alignment: .trailing, spacing: 3) {
        Text("\(fmt(r.km, 1)) km").font(.sora(16, .semibold))
        Text(zeit(r.zeit) + (r.avgW.map { " · \(fmt($0)) W" } ?? "")).font(.manrope(12.5)).foregroundStyle(Farbe.fg2)
      }.frame(minWidth: 96, alignment: .trailing)
    }
    .padding(.horizontal, 16).padding(.vertical, 13).background(Ton.karte, in: RoundedRectangle(cornerRadius: 18, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Farbe.fg.opacity(0.07)))
  }
}
/* Eine Fahrt: Kennzahlen, Leistung über der Zeit und über der Strecke, Zonen, Bestwerte; Löschen in zwei Tipps */
struct FahrtSeite: View {
  let id: String
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var b: Modell.FahrtBlick?
  @State private var sicher = false
  var body: some View {
    Unterseite(himmel: true) {
      if let b {
        let d = b.d
        VStack(alignment: .leading, spacing: 4) {
          Text(wann(d.start) + (b.rolle ? "" : " · draußen") + (b.strava ? " · Strava" : "")).schild(11)
          Text(d.name).gross(34).lineLimit(2).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 12)
        Karte {
          VStack(spacing: 16) {
            HStack(alignment: .top) { Kennwert(zahl: fmt(d.km, 1), einheit: "km", schild: "Strecke", pt: 36); Kennwert(zahl: zeit(d.dauer), einheit: "", schild: "Zeit", pt: 36) }
            HStack(alignment: .top) { Kennwert(zahl: d.avgW.map { fmt($0) } ?? "–", einheit: "W", schild: d.geschaetzt ? "Schnitt, geschätzt" : "Schnitt", pt: 36); Kennwert(zahl: fmt(d.tss), einheit: "", schild: "Punkte", pt: 36) }
            Trenner()
            HStack(alignment: .top) {
              Kennwert(zahl: d.np.map { fmt($0) } ?? "–", einheit: "W", schild: "Gewichtet", pt: 21)
              Kennwert(zahl: d.anteil.map { fmt($0) } ?? "–", einheit: "%", schild: "der FTP", pt: 21)
              Kennwert(zahl: d.kmh.map { fmt($0, 1) } ?? "–", einheit: "km/h", schild: "Tempo", pt: 21)
            }
            HStack(alignment: .top) {
              Kennwert(zahl: fmt(d.hm), einheit: "Hm", schild: "Höhe", pt: 21)
              Kennwert(zahl: d.hr.map { fmt($0) } ?? "–", einheit: "", schild: "Puls", pt: 21)
              Kennwert(zahl: d.cad.map { fmt($0) } ?? "–", einheit: "", schild: "Kadenz", pt: 21)
            }
          }
        }
        if d.kurve.count > 1 {
          Karte { VStack(alignment: .leading, spacing: 10) { Kopf(text: "Leistung", rechts: "FTP \(fmt(d.ftp)) W"); Linie(d.kurve, farbe: Farbe.bernstein, marke: d.ftp, abNull: true).frame(height: 130); achse(zeit(0), zeit(d.dauer / 2), zeit(d.dauer)) } }
        }
        if let bahn = b.bahn, b.ueber.contains(where: { $0 != nil }) {
          NavigationLink(value: Wohin.strecke(bahn.id)) {
            Karte {
              VStack(alignment: .leading, spacing: 10) {
                Kopf(text: "Auf der Strecke", rechts: bahn.name, pfeil: true)
                ZStack { Hoehe(ele: bahn.ele); Linie(mitLuecken: b.ueber, farbe: Farbe.bernstein, abNull: true, flaeche: false) }.frame(height: 130)
                achse("0", "\(fmt(bahn.dist / 2000, 1))", "\(fmt(bahn.dist / 1000, 1)) km")
              }
            }
          }.buttonStyle(.plain)
        } else if let h = d.hoehe, h.count > 1, d.hm >= 5 {
          Karte { VStack(alignment: .leading, spacing: 10) { Kopf(text: "Höhe", rechts: "\(fmt(d.hm)) Hm"); Hoehe(ele: h.map { $0[1] }).frame(height: 80) } }
        }
        let summe = b.zonen.reduce(0, +)
        if summe > 0 { Karte { VStack(alignment: .leading, spacing: 10) { Kopf(text: "Zonen"); ZonenListe(sek: b.zonen, ftp: d.ftp) } } }
        let beste: [(String, Double?)] = [("5 s", d.b5), ("1 min", d.b60), ("5 min", d.b300), ("20 min", d.b1200)], hoch = d.b5 ?? 1
        if beste.contains(where: { $0.1 != nil }) {
          Karte {
            VStack(alignment: .leading, spacing: 10) {
              Kopf(text: "Bestwerte")
              ForEach(beste.filter { $0.1 != nil }, id: \.0) { x in
                HStack(spacing: 10) {
                  Text(x.0).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2).frame(width: 48, alignment: .leading)
                  Bahnbalken(anteil: (x.1 ?? 0) / max(hoch, 1), farbe: Farbe.bernstein.opacity(0.85), hoehe: 10)
                  Text("\(fmt(x.1 ?? 0)) W").font(.sora(14, .semibold)).frame(width: 64, alignment: .trailing)
                }
              }
            }
          }
        }
        Button(sicher ? "Wirklich löschen" : "Fahrt löschen") { if sicher { m.loescheFahrt(id); zurueck() } else { sicher = true } }
          .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 18)
      }
    }
    .task { b = m.fahrtBlick(id) }
  }
}
private func achse(_ a: String, _ b: String, _ c: String) -> some View {
  HStack { Text(a); Spacer(); Text(b); Spacer(); Text(c) }.font(.manrope(11, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.7))
}
/* Zeit in den Zonen: Name, Bereich in Watt, Balken, Zeit */
struct ZonenListe: View {
  let sek: [Double], ftp: Double
  var body: some View {
    let hoch = max(sek.max() ?? 1, 1)
    VStack(spacing: 8) {
      ForEach(ZONEN.indices, id: \.self) { i in
        let von = i == 0 ? 0 : runde(ZONEN[i - 1].bis * ftp), bis = ZONEN[i].bis.isFinite ? runde(ZONEN[i].bis * ftp) : 0
        HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 0) {
            Text(ZONEN[i].name).font(.manrope(13, .bold))
            Text(bis > 0 ? "\(fmt(von))–\(fmt(bis)) W" : "ab \(fmt(von)) W").font(.manrope(11)).foregroundStyle(Farbe.fg2)
          }.frame(width: 92, alignment: .leading)
          Bahnbalken(anteil: sek[i] / hoch, farbe: sek[i] > 0 ? Ton.zonen[i] : .clear, hoehe: 10)
          Text(sek[i] > 0 ? zeit(sek[i]) : "–").font(.sora(13, .semibold)).foregroundStyle(sek[i] > 0 ? Farbe.fg : Farbe.fg2.opacity(0.5)).frame(width: 56, alignment: .trailing)
        }
      }
    }
  }
}

/* ---------- Strecken ---------- */
struct StreckenSeite: View {
  @Environment(Modell.self) private var m
  var body: some View {
    VStack(spacing: 10) {
      Titel(text: "Strecken")
      ForEach(Array(m.runden.enumerated()), id: \.element.id) { i, r in
        let st = m.rundenStand[r.id]
        NavigationLink(value: Wohin.strecke(r.id)) {
          Karte(eng: true) {
            VStack(alignment: .leading, spacing: 10) {
              HStack(alignment: .firstTextBaseline) {
                Text(r.name).font(.sora(18, .semibold)).lineLimit(1)
                Spacer(minLength: 8)
                Text("\(fmt(r.dist / 1000, 1)) km · \(fmt(r.gain)) Hm").font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2)
              }
              if m.profile.indices.contains(i) { Hoehe(ele: m.profile[i].ele).frame(height: 52) }
              HStack {
                Text((st?.n ?? 0) == 0 ? "Noch nicht gefahren" : (st?.n == 1 ? "1 Fahrt" : "\(st?.n ?? 0) Fahrten")).font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.fg2)
                Spacer()
                if let b = st?.best { Text("Bestzeit \(zeit(Double(b)))").font(.manrope(12.5, .bold)).foregroundStyle(Farbe.hell) }
              }
            }
          }
        }.buttonStyle(.plain)
      }
    }
  }
}
/* Eine Strecke: Profil mit der Leistung der besten und der letzten Fahrt darüber, die Anstiege, alle Versuche */
struct StreckeSeite: View {
  let id: String
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var b: Modell.StreckeBlick?
  @State private var sicher = false
  var body: some View {
    Unterseite(himmel: true) {
      if let b {
        let bahn = b.bahn, best = b.laeufe.first?.zeit
        VStack(alignment: .leading, spacing: 4) {
          Text("Strecke").schild(11)
          Text(bahn.name).gross(34).lineLimit(2).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 30).padding(.bottom, 12)
        Karte {
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(bahn.dist / 1000, 1), einheit: "km", schild: "Länge", pt: 26)
            Kennwert(zahl: fmt(bahn.gain), einheit: "Hm", schild: "Höhe", pt: 26)
            if let best { Kennwert(zahl: zeit(best), einheit: "", schild: "Bestzeit", farbe: Farbe.gut, pt: 26) } else { Kennwert(zahl: fmt(b.minuten), einheit: "min", schild: "Etwa", pt: 26) }
          }
        }
        Karte {
          VStack(alignment: .leading, spacing: 10) {
            let hoch = (b.beste + b.letzte).compactMap { $0 }.max().map { $0 * 1.08 }
            Kopf(text: b.beste.isEmpty ? "Profil" : "Leistung auf der Strecke")
            ZStack {
              Hoehe(ele: bahn.ele)
              if !b.letzte.isEmpty { Linie(mitLuecken: b.letzte, farbe: Farbe.fg.opacity(0.45), abNull: true, flaeche: false, breite: 1.4, hoch: hoch) }
              if !b.beste.isEmpty { Linie(mitLuecken: b.beste, farbe: Farbe.bernstein, abNull: true, flaeche: false, hoch: hoch) }
            }.frame(height: 150)
            achse("0", "\(fmt(bahn.dist / 2000, 1))", "\(fmt(bahn.dist / 1000, 1)) km")
            if !b.beste.isEmpty {
              HStack(spacing: 14) {
                HStack(spacing: 6) { Capsule().fill(Farbe.bernstein).frame(width: 14, height: 3); Text("Beste").font(.manrope(12, .semibold)).foregroundStyle(Farbe.fg2) }
                if !b.letzte.isEmpty { HStack(spacing: 6) { Capsule().fill(Farbe.fg.opacity(0.45)).frame(width: 14, height: 3); Text("Letzte").font(.manrope(12, .semibold)).foregroundStyle(Farbe.fg2) } }
              }
            }
          }
        }
        if !b.anstiege.isEmpty {
          Karte {
            VStack(alignment: .leading, spacing: 12) {
              Kopf(text: "Anstiege")
              ForEach(Array(b.anstiege.enumerated()), id: \.element.seg.id) { i, a in
                HStack(alignment: .firstTextBaseline) {
                  VStack(alignment: .leading, spacing: 1) {
                    Text("Anstieg \(i + 1) · km \(fmt(a.seg.von / 1000, 1))").font(.manrope(15, .semibold))
                    Text("\(fmt(a.seg.len / 1000, 1)) km · \(fmt(a.seg.gain)) Hm · \(fmt(a.seg.g, 1)) %").font(.manrope(12.5)).foregroundStyle(a.seg.g >= 6 ? Farbe.rot : a.seg.g >= 2.5 ? Farbe.bernstein : Farbe.fg2)
                  }
                  Spacer()
                  if let z = a.best { Text(zeit(z)).gross(20) } else { Text("–").gross(20).foregroundStyle(Farbe.fg2) }
                }
              }
            }
          }
        }
        if !b.laeufe.isEmpty {
          Karte {
            VStack(alignment: .leading, spacing: 12) {
              Kopf(text: b.laeufe.count == 1 ? "1 Fahrt" : "\(b.laeufe.count) Fahrten")
              ForEach(Array(b.laeufe.prefix(12).enumerated()), id: \.element.id) { i, l in
                NavigationLink(value: Wohin.fahrt(l.id)) {
                  HStack(alignment: .firstTextBaseline) {
                    Text(l.zeit != nil ? "\(i + 1)" : "·").font(.sora(14, .bold)).foregroundStyle(i == 0 && l.zeit != nil ? Farbe.gut : Farbe.fg2).frame(width: 22, alignment: .leading)
                    Text(wann(l.start)).font(.manrope(15, .semibold))
                    Spacer()
                    Text(l.watt.map { "\(fmt($0)) W" } ?? "").font(.manrope(13)).foregroundStyle(Farbe.fg2)
                    Text(l.zeit.map { zeit($0) } ?? "\(fmt(l.km, 1)) km").font(.sora(16, .semibold)).foregroundStyle(l.zeit == nil ? Farbe.fg2 : i == 0 ? Farbe.gut : Farbe.fg).frame(width: 84, alignment: .trailing)
                  }.contentShape(Rectangle())
                }.buttonStyle(.plain)
              }
            }
          }
        }
        Button(sicher ? "Wirklich entfernen" : "Strecke entfernen") { if sicher { m.loescheRunde(id); zurueck() } else { sicher = true } }
          .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 18)
      }
    }
    .task { b = m.streckeBlick(id) }
  }
}
#endif
