/* Das iPhone fährt nicht (Wunsch von Lukas, 10.12.2026): Hier steht der Stand, alle Fahrten mit Auswertung, die
   Strecken und die Verbindungen. Gefahren wird am Apple TV; was dort gefahren wurde, kommt über iCloud. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct Handy: View {
  @Environment(Modell.self) private var m
  @Environment(\.scenePhase) private var lage
  var body: some View {
    TabView {
      Tab("Stand", systemImage: "chart.line.uptrend.xyaxis") { Seite { StandSeite() } }
      Tab("Fahrten", systemImage: "list.bullet") { Seite { FahrtenSeite() } }
      Tab("Strecken", systemImage: "point.topleft.down.to.point.bottomright.curvepath") { Seite { StreckenSeite() } }
      Tab("Profil", systemImage: "person") { Seite { ProfilSeite() } }
    }
    .tint(Farbe.bernstein).foregroundStyle(Farbe.fg).monospacedDigit()
    .overlay(alignment: .top) {
      if let e = m.hinweis {
        VStack(spacing: 2) { if let k = e.kopf { Text(k).schild(11) }; Text(e.text).font(.manrope(16, .semibold)) }
          .padding(.horizontal, 22).padding(.vertical, 12).background(Farbe.tinte, in: Capsule()).overlay(Capsule().stroke(Farbe.linie))
          .padding(.top, 6).transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.easeOut(duration: 0.3), value: m.hinweis)
    .onChange(of: lage) { _, neu in if neu == .active { m.gleicheAb() } }   // beim Öffnen nachsehen, was der Fernseher gebracht hat
  }
}

/* Jede Seite: dunkler Grund, eigener Stapel zum Hineingehen, zum Auffrischen ziehen */
private struct Seite<Inhalt: View>: View {
  @Environment(Modell.self) private var m
  @ViewBuilder let inhalt: Inhalt
  var body: some View {
    NavigationStack {
      ScrollView { inhalt.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32).frame(maxWidth: 640).frame(maxWidth: .infinity) }
        .refreshable { m.gleicheAb(); m.holeRouten(sofort: true); try? await Task.sleep(for: .seconds(1.2)) }
        .background(Farbe.grund.ignoresSafeArea())
        .navigationDestination(for: String.self) { FahrtSeite(id: $0) }
        .toolbar(.hidden, for: .navigationBar)
    }
  }
}
private struct Titel: View { let text: String; var body: some View { Text(text).gross(34).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14).padding(.bottom, 6) } }
private struct Tafel<Inhalt: View>: View {
  @ViewBuilder let inhalt: Inhalt
  var body: some View { inhalt.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Farbe.tinte, in: RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Farbe.linie)) }
}
private struct Kennwert: View {
  let zahl: String, einheit: String, schild: String; var farbe = Farbe.fg; var klein = false
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(schild).schild(10.5)
      HStack(alignment: .firstTextBaseline, spacing: 4) { Text(zahl).gross(klein ? 24 : 38).foregroundStyle(farbe); Text(einheit).font(.manrope(klein ? 12 : 14)).foregroundStyle(Farbe.fg2) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
private func heuteTag() -> Int { tagNr(Date()) }
private func wann(_ iso: String) -> String {
  guard let d = datum(iso) else { return "" }
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "EE d. MMMM" : "d. MMMM yyyy"
  return f.string(from: d)
}

/* ---------- Stand ---------- */
private struct StandSeite: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let heute = heuteTag(), fo = form(m.fahrten, heute: heute), woche = wocheIst(m.fahrten, mo: montag(heute))
    let jahr = Calendar.current.component(.year, from: Date()), jahrKm = m.fahrten.filter { $0.start.hasPrefix(String(jahr)) || Calendar.current.component(.year, from: datum($0.start) ?? .distantPast) == jahr }.reduce(0) { $0 + $1.km }
    let steigt = fo.verlauf.count > 7 && fo.verlauf[fo.verlauf.count - 1] > fo.verlauf[fo.verlauf.count - 8] + 0.05, folge = serie(m.fahrten, heute: heute)
    VStack(spacing: 14) {
      Titel(text: "Stand")
      if let l = m.fahrten.first {
        NavigationLink(value: l.id) {
          Tafel {
            VStack(alignment: .leading, spacing: 10) {
              HStack { Text("Letzte Fahrt").schild(10.5); Spacer(); Text(wann(l.start)).font(.manrope(13)).foregroundStyle(Farbe.fg2) }
              Text(l.name).gross(22).lineLimit(1)
              HStack { Kennwert(zahl: fmt(l.km, 1), einheit: "km", schild: "Strecke", klein: true); Kennwert(zahl: zeit(l.zeit), einheit: "", schild: "Zeit", klein: true); Kennwert(zahl: l.avgW.map { fmt($0) } ?? "–", einheit: "W", schild: "Schnitt", klein: true) }
            }
          }
        }.buttonStyle(.plain)
      }
      Tafel {
        VStack(spacing: 18) {
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(fo.fitness), einheit: formWort(fo.form), schild: "Fitness", farbe: steigt ? Farbe.gut : Farbe.fg)
            Kennwert(zahl: fmt(woche.km), einheit: "km", schild: "Diese Woche", farbe: woche.tage > 0 ? Farbe.fg : Farbe.fg2)
          }
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(m.werte.ftp), einheit: "W", schild: "FTP")
            Kennwert(zahl: fmt(jahrKm), einheit: "km", schild: String(jahr))
          }
        }
      }
      if m.fahrten.count > 1 {
        Tafel {
          VStack(alignment: .leading, spacing: 10) {
            Text("Fitness, 12 Wochen").schild(10.5)
            Linie(werte: fo.verlauf, farbe: steigt ? Farbe.gut : Farbe.hell).frame(height: 96)
          }
        }
        Tafel {
          VStack(alignment: .leading, spacing: 10) {
            HStack { Text("km je Woche").schild(10.5); Spacer(); if folge > 0 { Text(folge == 1 ? "1 Woche in Folge" : "\(folge) Wochen in Folge").font(.manrope(13, .semibold)).foregroundStyle(Farbe.gut) } }
            Wochen(fahrten: m.fahrten, heute: heute).frame(height: 110)
          }
        }
        let beste = bestwerte(m.fahrten)
        if !beste.isEmpty {
          Tafel {
            VStack(spacing: 12) {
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
      } else if m.fahrten.isEmpty {
        Text("Noch keine Fahrt").font(.manrope(16)).foregroundStyle(Farbe.fg2).padding(.top, 40)
      }
    }
  }
}
/* Eine Kurve mit weicher Fläche darunter; marke = waagerechte Linie (etwa die FTP) */
private struct Linie: View {
  let werte: [Double]; var farbe = Farbe.hell; var marke: Double? = nil; var abNull = false
  var body: some View {
    Canvas { c, g in
      guard werte.count > 1 else { return }
      let hi = max(werte.max() ?? 1, marke ?? 0) * 1.08, lo = abNull ? 0 : (werte.min() ?? 0) * 0.92, sp = max(hi - lo, 0.001)
      func p(_ i: Int) -> CGPoint { CGPoint(x: g.width * CGFloat(i) / CGFloat(werte.count - 1), y: g.height * (1 - CGFloat((werte[i] - lo) / sp))) }
      var l = Path(); l.move(to: p(0)); for i in 1..<werte.count { l.addLine(to: p(i)) }
      var f = l; f.addLine(to: CGPoint(x: g.width, y: g.height)); f.addLine(to: CGPoint(x: 0, y: g.height)); f.closeSubpath()
      c.fill(f, with: .linearGradient(Gradient(colors: [farbe.opacity(0.26), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: g.height)))
      c.stroke(l, with: .color(farbe), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
      if let m = marke { let y = g.height * (1 - CGFloat((m - lo) / sp)); var q = Path(); q.move(to: CGPoint(x: 0, y: y)); q.addLine(to: CGPoint(x: g.width, y: y)); c.stroke(q, with: .color(Farbe.fg2.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
    }
  }
}
/* km der letzten zwölf Wochen als Balken, die laufende hell */
private struct Wochen: View {
  let fahrten: [FahrtKurz], heute: Int
  var body: some View {
    let km = (0..<12).map { i in wocheIst(fahrten, mo: montag(heute) - 7 * (11 - i)).km }, hoch = max(km.max() ?? 1, 1)
    GeometryReader { g in
      HStack(alignment: .bottom, spacing: 6) {
        ForEach(0..<12, id: \.self) { i in
          VStack(spacing: 4) {
            Text(km[i] > 0 ? fmt(km[i]) : "").font(.manrope(9.5)).foregroundStyle(Farbe.fg2).lineLimit(1).fixedSize()
            RoundedRectangle(cornerRadius: 4).fill(i == 11 ? Farbe.bernstein : Farbe.hell.opacity(0.45)).frame(height: max(3, (g.size.height - 18) * CGFloat(km[i] / hoch)))
          }.frame(maxWidth: .infinity)
        }
      }.frame(maxHeight: .infinity, alignment: .bottom)
    }
  }
}

/* ---------- Fahrten ---------- */
private struct FahrtenSeite: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let f = DateFormatter(); let _ = (f.locale = Locale(identifier: "de_DE"), f.dateFormat = "MMMM yyyy")
    let monate = Dictionary(grouping: m.fahrten) { String($0.start.prefix(7)) }.sorted { $0.key > $1.key }
    LazyVStack(spacing: 10) {
      Titel(text: "Fahrten")
      if m.fahrten.isEmpty { Text("Noch keine Fahrt").font(.manrope(16)).foregroundStyle(Farbe.fg2).padding(.top, 40) }
      ForEach(monate, id: \.key) { monat in
        HStack {
          Text(datum(monat.value[0].start).map { f.string(from: $0) } ?? monat.key).schild(11)
          Spacer()
          Text("\(fmt(monat.value.reduce(0) { $0 + $1.km })) km").font(.manrope(13)).foregroundStyle(Farbe.fg2)
        }.padding(.top, 14)
        ForEach(monat.value) { r in
          NavigationLink(value: r.id) {
            HStack(spacing: 12) {
              VStack(alignment: .leading, spacing: 3) {
                Text(r.name).font(.sora(16, .semibold)).lineLimit(1)
                Text(wann(r.start)).font(.manrope(12.5)).foregroundStyle(Farbe.fg2)
              }
              Spacer(minLength: 8)
              VStack(alignment: .trailing, spacing: 3) {
                Text("\(fmt(r.km, 1)) km").font(.sora(16, .semibold))
                Text(zeit(r.zeit) + (r.avgW.map { " · \(fmt($0)) W" } ?? "")).font(.manrope(12.5)).foregroundStyle(Farbe.fg2)
              }
            }
            .padding(.horizontal, 16).padding(.vertical, 13).background(Farbe.tinte, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(Farbe.linie))
          }.buttonStyle(.plain)
        }
      }
    }
  }
}
/* Eine Fahrt: Kennzahlen, Leistung und Höhe als Kurve, Bestwerte als Balken; Löschen in zwei Tipps */
private struct FahrtSeite: View {
  let id: String
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var d: FahrtDetail?
  @State private var sicher = false
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        HStack {
          Button { zurueck() } label: { Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).frame(width: 40, height: 40).background(Farbe.tinte, in: Circle()).overlay(Circle().stroke(Farbe.linie)) }.buttonStyle(.plain)
          Spacer()
        }
        if let d {
          VStack(alignment: .leading, spacing: 4) { Text(d.name).gross(28).lineLimit(2); Text(wann(d.start)).font(.manrope(14)).foregroundStyle(Farbe.fg2) }.frame(maxWidth: .infinity, alignment: .leading)
          Tafel {
            VStack(spacing: 18) {
              HStack(alignment: .top) { Kennwert(zahl: fmt(d.km, 1), einheit: "km", schild: "Strecke"); Kennwert(zahl: zeit(d.dauer), einheit: "", schild: "Zeit") }
              HStack(alignment: .top) { Kennwert(zahl: d.avgW.map { fmt($0) } ?? "–", einheit: "W", schild: d.geschaetzt ? "Schnitt, geschätzt" : "Schnitt"); Kennwert(zahl: fmt(d.tss), einheit: "", schild: "Punkte") }
              HStack(alignment: .top) {
                Kennwert(zahl: d.np.map { fmt($0) } ?? "–", einheit: "W", schild: "Gewichtet", klein: true)
                Kennwert(zahl: d.anteil.map { fmt($0) } ?? "–", einheit: "%", schild: "der FTP", klein: true)
                Kennwert(zahl: d.kmh.map { fmt($0, 1) } ?? "–", einheit: "km/h", schild: "Tempo", klein: true)
              }
              HStack(alignment: .top) {
                Kennwert(zahl: fmt(d.hm), einheit: "Hm", schild: "Höhe", klein: true)
                Kennwert(zahl: d.hr.map { fmt($0) } ?? "–", einheit: "", schild: "Puls", klein: true)
                Kennwert(zahl: d.cad.map { fmt($0) } ?? "–", einheit: "", schild: "Kadenz", klein: true)
              }
            }
          }
          if d.kurve.count > 1 {
            Tafel { VStack(alignment: .leading, spacing: 10) { HStack { Text("Leistung").schild(10.5); Spacer(); Text("FTP \(fmt(d.ftp)) W").font(.manrope(12)).foregroundStyle(Farbe.fg2) }; Linie(werte: d.kurve, farbe: Farbe.bernstein, marke: d.ftp, abNull: true).frame(height: 120) } }
          }
          if let h = d.hoehe, h.count > 1, d.hm >= 5 {
            Tafel { VStack(alignment: .leading, spacing: 10) { Text("Höhe").schild(10.5); Linie(werte: h.map { $0[1] }, farbe: Farbe.hell).frame(height: 80) } }
          }
          let beste: [(String, Double?)] = [("5 s", d.b5), ("1 min", d.b60), ("5 min", d.b300), ("20 min", d.b1200)], hoch = d.b5 ?? 1
          if beste.contains(where: { $0.1 != nil }) {
            Tafel {
              VStack(alignment: .leading, spacing: 10) {
                Text("Bestwerte").schild(10.5)
                ForEach(beste.filter { $0.1 != nil }, id: \.0) { b in
                  HStack(spacing: 10) {
                    Text(b.0).font(.manrope(13)).foregroundStyle(Farbe.fg2).frame(width: 48, alignment: .leading)
                    GeometryReader { g in RoundedRectangle(cornerRadius: 5).fill(Farbe.bernstein.opacity(0.75)).frame(width: max(4, g.size.width * CGFloat((b.1 ?? 0) / max(hoch, 1)))) }.frame(height: 12)
                    Text("\(fmt(b.1 ?? 0)) W").font(.sora(14, .semibold)).frame(width: 64, alignment: .trailing)
                  }
                }
              }
            }
          }
          Button(sicher ? "Wirklich löschen" : "Fahrt löschen") { if sicher { m.loescheFahrt(id); zurueck() } else { sicher = true } }
            .font(.manrope(15, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).padding(.vertical, 18)
        }
      }
      .padding(.horizontal, 20).padding(.bottom, 32).frame(maxWidth: 640).frame(maxWidth: .infinity)
    }
    .background(Farbe.grund.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar).foregroundStyle(Farbe.fg)
    .task { d = m.fahrtDetail(id) }
  }
}

/* ---------- Strecken ---------- */
private struct StreckenSeite: View {
  @Environment(Modell.self) private var m
  @State private var offen: String?
  @State private var sicher = false
  var body: some View {
    VStack(spacing: 10) {
      Titel(text: "Strecken")
      ForEach(Array(m.runden.enumerated()), id: \.element.id) { i, r in
        let st = m.rundenStand[r.id]
        Button { withAnimation(.easeOut(duration: 0.2)) { offen = offen == r.id ? nil : r.id; sicher = false } } label: {
          VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
              Text(r.name).font(.sora(17, .semibold)).lineLimit(1)
              Spacer(minLength: 8)
              Text("\(fmt(r.dist / 1000, 1)) km · \(fmt(r.gain)) Hm").font(.manrope(13)).foregroundStyle(Farbe.fg2)
            }
            if m.profile.indices.contains(i) { Profil(bahn: m.profile[i], ort: nil).frame(height: offen == r.id ? 110 : 46) }
            HStack {
              Text((st?.n ?? 0) == 0 ? "Noch nicht gefahren" : (st?.n == 1 ? "1 Fahrt" : "\(st?.n ?? 0) Fahrten")).font(.manrope(12.5)).foregroundStyle(Farbe.fg2)
              Spacer()
              if let b = st?.best { Text("Bestzeit \(zeit(Double(b)))").font(.manrope(12.5, .semibold)).foregroundStyle(Farbe.hell) }
            }
            if offen == r.id {
              Button(sicher ? "Wirklich entfernen" : "Strecke entfernen") { if sicher { m.loescheRunde(r.id); offen = nil; sicher = false } else { sicher = true } }
                .font(.manrope(14, .semibold)).foregroundStyle(sicher ? Farbe.rot : Farbe.fg2).frame(maxWidth: .infinity).padding(.top, 2)
            }
          }
          .padding(16).background(Farbe.tinte, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(offen == r.id ? Farbe.bernstein.opacity(0.6) : Farbe.linie))
        }.buttonStyle(.plain)
      }
    }
  }
}

/* ---------- Profil: Werte und Verbindungen ---------- */
private struct ProfilSeite: View {
  @Environment(Modell.self) private var m
  var body: some View {
    VStack(spacing: 14) {
      Titel(text: "Profil")
      Tafel {
        VStack(spacing: 18) {
          Regler(schild: "FTP", zahl: fmt(m.werte.ftp), einheit: "W") { m.setze(ftp: m.werte.ftp + $0) }
          Rectangle().fill(Farbe.linie).frame(height: 1)
          Regler(schild: "Gewicht", zahl: fmt(m.werte.weight, 1), einheit: "kg") { m.setze(gewicht: m.werte.weight + $0 * 0.5) }
        }
      }
      Tafel {
        VStack(spacing: 16) {
          HStack {
            VStack(alignment: .leading, spacing: 3) { Text("Strava").font(.sora(17, .semibold)); Text(m.strava.verbunden ? "Verbunden" : "Nicht verbunden").font(.manrope(13)).foregroundStyle(m.strava.verbunden ? Farbe.gut : Farbe.fg2) }
            Spacer()
            if !m.strava.verbunden && !m.sim { Button("Verbinden") { m.strava.verbinden() }.font(.manrope(15, .bold)).foregroundStyle(Farbe.tinte).padding(.horizontal, 18).padding(.vertical, 10).background(Farbe.bernstein, in: Capsule()) }
          }
          Rectangle().fill(Farbe.linie).frame(height: 1)
          HStack {
            VStack(alignment: .leading, spacing: 3) {
              Text("iCloud").font(.sora(17, .semibold))
              TimelineView(.periodic(from: .now, by: 30)) { _ in
                Text(m.wolke == false ? "Nicht angemeldet" : m.abgleichAm.map { "Abgeglichen " + $0.formatted(.relative(presentation: .named).locale(Locale(identifier: "de_DE"))) } ?? "Noch nicht abgeglichen")
                  .font(.manrope(13)).foregroundStyle(m.abgleichAm != nil ? Farbe.gut : Farbe.fg2)
              }
            }
            Spacer()
          }
        }
      }
    }
  }
}
private struct Regler: View {
  let schild: String, zahl: String, einheit: String, um: (Double) -> Void
  var body: some View {
    HStack {
      Kennwert(zahl: zahl, einheit: einheit, schild: schild)
      ForEach([-1.0, 1.0], id: \.self) { r in
        Button { um(r) } label: { Image(systemName: r < 0 ? "minus" : "plus").font(.system(size: 18, weight: .semibold)).frame(width: 50, height: 50).background(Farbe.grund, in: Circle()).overlay(Circle().stroke(Farbe.linie)) }
          .buttonStyle(.plain).buttonRepeatBehavior(.enabled)
      }
    }
  }
}

/* Erfundene Fahrten zum Ansehen im Simulator (nur mit -sim -beispiel, nur in den Ordner der simulierten Fahrten) */
#if DEBUG
func beispielFahrten(_ speicher: Speicher, runden: [Strecke]) {
  guard speicher.fahrt("b0") == nil else { return }
  for i in 0..<46 {
    let vor = Double(160 - i * 3 - (i % 4 == 0 ? 1 : 0)) * 86400 - 3600 * Double(i % 5), n = 1500 + (i * 211) % 2400
    let p = (0..<n).map { s -> Double in (130 + Double(i) + 45 * sin(Double(s) / 60 + Double(i)) + Double((s * 7 + i) % 23)).rounded() }
    var r = Fahrt(id: "b\(i)", start: isoText(Date().addingTimeInterval(-vor)), name: i % 3 == 0 ? "Freie Fahrt" : runden.isEmpty ? "Runde" : runden[i % runden.count].name, p: p, gain: Double((i * 37) % 260), trainer: true, ftp: 200 + Double(i / 12) * 4, weight: 75)
    var weg = 0.0; r.dist = p.map { w in weg += 5.5 + w / 60; return (weg * 10).rounded() / 10 }
    r.alt = (0..<n).map { 180 + 30 * sin(Double($0) / 400) }; r.hr = p.map { 100 + $0 / 4 }; r.cad = p.map { _ in 86 }
    if i % 3 != 0, !runden.isEmpty { r.routeId = runden[i % runden.count].id; r.rev = false }
    speicher.fahrtSpeichern(r)
  }
}
#endif
#endif
