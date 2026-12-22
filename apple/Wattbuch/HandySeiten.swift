/* Fahrten und Strecken: zwei Listen auf einer Seite, dazu eine Strecke im Einzelnen (Leistung über dem Profil, Anstiege,
   Versuche). Die einzelne Fahrt steht in HandyFahrt.swift. */
#if os(iOS)
import SwiftUI
import WattbuchKern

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
  @State private var was = 0
  var body: some View {
    VStack(spacing: 10) {
      Titel(text: was == 0 ? "Fahrten" : "Strecken")
      Wahlreihe(namen: ["Fahrten", "Strecken"], wahl: $was)
      if was == 0 { liste } else { StreckenListe() }
    }
  }
  private var liste: some View {
    let f = DateFormatter(); let _ = (f.locale = Locale(identifier: "de_DE"), f.dateFormat = "MMMM yyyy")
    let liste = filter == 0 ? m.alle : m.alle.filter { $0.rolle == (filter == 1) }
    let monate = Dictionary(grouping: liste) { String($0.start.prefix(7)) }.sorted { $0.key > $1.key }
    return LazyVStack(spacing: 10) {
      if m.alle.contains(where: { !$0.rolle }) {
        HStack(spacing: 8) {
          ForEach(["Alle", "Rolle", "Draußen"].indices, id: \.self) { i in
            Button { filter = i } label: { Text(["Alle", "Rolle", "Draußen"][i]).font(.manrope(13, .bold)).foregroundStyle(i == filter ? Farbe.fg : Farbe.fg2.opacity(0.7)).padding(.horizontal, 14).padding(.vertical, 7).background(i == filter ? Farbe.fg.opacity(0.14) : .clear, in: Capsule()) }.buttonStyle(.plain)
          }
          Spacer()
        }.padding(.top, 2)
      }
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
struct StreckenListe: View {
  @Environment(Modell.self) private var m
  var body: some View {
    VStack(spacing: 10) {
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
            AchseText(texte: ["0", "\(fmt(bahn.dist / 2000, 1))", "\(fmt(bahn.dist / 1000, 1)) km"])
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
