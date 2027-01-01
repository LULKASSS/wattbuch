/* Fahrten und Strecken: zwei Listen auf einer Seite, dazu eine Strecke im Einzelnen (Profil, Leistung darüber, Anstiege,
   Versuche). Eine Strecke erkennt man an ihrem Umriss, eine freie Fahrt an ihrer Leistung. Die einzelne Fahrt steht in HandyFahrt.swift. */
#if os(iOS)
import SwiftUI
import WattbuchKern

struct FahrtenSeite: View {
  @Environment(Modell.self) private var m
  @State private var filter = 0
  @State private var was = 0
  @State private var stelle: Int?
  var body: some View {
    Blatt { Titel(text: was == 0 ? "Fahrten" : "Strecken") } inhalt: {
      Wahlreihe(namen: ["Fahrten", "Strecken"], wahl: $was)
      if was == 0 { liste } else { strecken }
    }
  }
  @ViewBuilder private var liste: some View {
    let alle = filter == 0 ? m.alle : m.alle.filter { $0.rolle == (filter == 1) }
    if let f = m.alle.first { letzte(f) } else { Kachel { Zeile(bild: "bicycle", text: "Noch keine Fahrt", unter: "Gefahren wird am Apple TV", pfeil: false) } }
    KartenKachel()
    if m.alle.contains(where: { !$0.rolle }) && m.alle.contains(where: \.rolle) { Wahlreihe(namen: ["Alle", "Rolle", "Draußen"], wahl: $filter) }
    LazyVStack(spacing: SPALT) {
      ForEach(Dictionary(grouping: alle) { String($0.start.prefix(7)) }.sorted { $0.key > $1.key }, id: \.key) { monat in
        Kachel {
          VStack(alignment: .leading, spacing: 2) {
            Kopf(text: datum(monat.value[0].start).map { tagText(tagNr($0), "MMMM yyyy") } ?? monat.key, rechts: "\(fmt(monat.value.reduce(0) { $0 + $1.km })) km, \(stunden(monat.value.reduce(0) { $0 + $1.zeit })) h").padding(.bottom, 6)
            ForEach(monat.value) { Fahrtzeile(f: $0) }
          }
        }
      }
    }
  }
  /* Die letzte Fahrt als Held: ihre Leistung vom ersten bis zum letzten Tritt */
  private func letzte(_ f: FahrtKurz) -> some View {
    Held(name: "Letzte Fahrt, \(wann(f.start))", zahl: fmt(f.km, 1), einheit: "km", unter: "\(f.name), \(Haerte(f).name.lowercased())", wohin: .fahrt(f.id)) { EmptyView() } bild: {
      if f.spur.contains(where: { $0 > 0 }) {
        VStack(spacing: 8) {
          Striche(s: f.spur.map { Strich($0, Auf.fg.opacity(0.85)) }, wahl: $stelle, ruhe: f.spur.indices.max { f.spur[$0] < f.spur[$1] }, breit: 7) { i in Blase(zahl: fmt(f.spur[i]), einheit: "W", unter: "bei \(zeit(f.zeit * Double(i) / Double(max(1, f.spur.count))))") }.frame(height: 160)
          AchseText(texte: ["0:00", zeit(f.zeit)], held: true)
        }
      }
    }.environment(\.stimmung, Haerte(f).stimmung)
  }
  private func stand(_ id: String) -> String {
    let st = m.rundenStand[id], n = st?.n ?? 0
    return n == 0 ? "Noch nicht gefahren" : st?.best.map { "Bestzeit \(zeit(Double($0)))" } ?? (n == 1 ? "1 Fahrt" : "\(n) Fahrten")
  }
  @ViewBuilder private var strecken: some View {
    if m.runden.isEmpty { Kachel { Zeile(bild: "map", text: "Noch keine Strecke", pfeil: false) } }
    LazyVStack(spacing: SPALT) {
      Raster(daten: m.runden) { r in
        Kachel(wohin: .strecke(r.id)) {
          VStack(alignment: .leading, spacing: 0) {
            Umriss(line: r.line, farbe: .white, dick: 2.2, start: true).equatable().padding(14).frame(maxWidth: .infinity).frame(height: 128)
              .background { Ausschnitt(t: .strecke(hm: r.gain, meter: r.dist), rund: 14).overlay { Hoehenlinien(saat: r.id.unicodeScalars.reduce(5) { ($0 * 31 + Int($1.value)) % 97 }, kraft: 0.12).equatable().clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) } }.padding(-6)
            Text(r.name).font(.s(15.5, .semibold)).lineLimit(1).padding(.top, 18)
            Text("\(fmt(r.dist / 1000, 1)) km, \(fmt(r.gain)) Hm").font(.s(13.5)).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 2)
            Text(stand(r.id)).font(.s(13.5)).foregroundStyle(Ton.fg2).lineLimit(1).minimumScaleFactor(0.8)
          }
        }
      }
    }
  }
}
/* Eine Strecke: der Held ist ihr Profil mit der Bestzeit, daneben der Umriss */
struct StreckeSeite: View {
  let id: String
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @State private var b: Modell.StreckeBlick?
  @State private var stelle: Int?
  @State private var wahl: Int?
  var body: some View {
    let r = m.runden.first { $0.id == id }
    Unterseite(klein: r.map { "\(fmt($0.dist / 1000, 1)) km, \(fmt($0.gain)) Hm" } ?? "", titel: r?.name ?? "") {
      if let b {
        held(b)
        if b.beste.contains(where: { $0 != nil }) { leistung(b) }
        if !b.anstiege.isEmpty { anstiege(b) }
        if !b.laeufe.isEmpty { laeufe(b) }
        Zweimal(text: "Strecke entfernen", sicher: "Wirklich entfernen") { m.loescheRunde(id); zurueck() }.padding(.top, 8)
      }
    }
    .environment(\.stimmung, r.map { .strecke(hm: $0.gain, meter: $0.dist) } ?? .tanne)
    .task { b = m.streckeBlick(id) }
  }
  private func held(_ b: Modell.StreckeBlick) -> some View {
    let ganz = b.laeufe.filter { $0.zeit != nil }.sorted { $0.start < $1.start }, best = b.laeufe.first?.zeit, schneller = ganz.count > 1 ? (ganz[0].zeit ?? 0) - (best ?? 0) : 0
    let bahn = b.bahn, n = 72, tief = bahn.ele.min() ?? 0, hoch = max((bahn.ele.max() ?? 1) - tief, 20), h = (0..<n).map { eleAt(bahn, (Double($0) + 0.5) / Double(n) * bahn.dist) - tief }
    return Held(name: best == nil ? "Dauert etwa" : "Bestzeit", zahl: best.map { zeit($0) } ?? fmt(b.minuten), einheit: best == nil ? "min" : "", um: schneller >= 1 ? Um(text: zeit(schneller), hoch: true, gut: true) : nil, unter: schneller >= 1 ? "schneller als beim ersten Mal" : best == nil ? "Noch nicht gefahren" : "") {
      Umriss(line: bahn.line, farbe: Auf.fg, dick: 2, start: true).frame(width: 74, height: 74)
    } bild: {
      VStack(spacing: 8) {
        /* ein Sockel, damit auch der tiefste Punkt ein Strich ist */
        Striche(s: h.map { Strich($0 + hoch * 0.12, Auf.fg.opacity(0.85)) }, wahl: $stelle, ruhe: h.indices.max { h[$0] < h[$1] }) { i in Blase(zahl: fmt(h[i] + tief), einheit: "m", unter: "bei km \(fmt((Double(i) + 0.5) / Double(n) * bahn.dist / 1000, 1))") }.frame(height: 170)
        AchseText(texte: ["0", "\(fmt(bahn.dist / 1000, 1)) km"], held: true)
      }
    }
  }
  private func leistung(_ b: Modell.StreckeBlick) -> some View {
    let n = b.beste.count, w = { (r: [Double?]) -> String? in wahl.flatMap { r.indices.contains($0) ? r[$0] : nil }.map { "\(fmt($0)) W" } }
    return Kachel {
      VStack(alignment: .leading, spacing: 12) {
        Kopf(text: "Leistung", rechts: wahl.map { "km \(fmt(Double($0) / Double(max(1, n - 1)) * b.bahn.dist / 1000, 1))" })
        Diagramm(reihen: (b.letzte.isEmpty ? [] : [Reihe(werte: b.letzte, farbe: Ton.fg3, breite: 1.4)]) + [Reihe(werte: b.beste, farbe: Ton.fg, breite: 2, flaeche: true)], unten: ["0", "\(fmt(b.bahn.dist / 2000, 1))", "\(fmt(b.bahn.dist / 1000, 1)) km"], lo: 0, jetzt: false, wahl: $wahl).frame(height: 170)
        Schluessel(teile: [("Beste " + (w(b.beste) ?? "Fahrt"), Ton.fg)] + (b.letzte.isEmpty ? [] : [("Letzte " + (w(b.letzte) ?? "Fahrt"), Ton.fg3)]))
      }
    }
  }
  private func anstiege(_ b: Modell.StreckeBlick) -> some View {
    Kachel {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: "Anstiege", rechts: "Bestzeit").padding(.bottom, 6)
        ForEach(b.anstiege, id: \.seg.id) { a in
          HStack(spacing: 12) {
            Text("\(fmt(a.seg.g, 1)) %").font(.s(14, .semibold)).foregroundStyle(a.seg.g >= 6 ? Ton.rot : a.seg.g >= 2.5 ? Ton.achtung : Ton.fg).frame(width: 58, height: 34).background(Ton.mulde, in: Capsule())
            VStack(alignment: .leading, spacing: 1) { Text("\(fmt(a.seg.len / 1000, 1)) km, \(fmt(a.seg.gain)) Hm").font(.s(15.5, .medium)); Text("ab km \(fmt(a.seg.von / 1000, 1))").font(.s(13.5)).foregroundStyle(Ton.fg2) }
            Spacer(); Text(a.best.map { zeit($0) } ?? "–").font(.s(17, .medium)).foregroundStyle(a.best == nil ? Ton.fg3 : Ton.fg)
          }.lineLimit(1).frame(height: 54)
        }
      }
    }
  }
  private func laeufe(_ b: Modell.StreckeBlick) -> some View {
    Kachel {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: b.laeufe.count == 1 ? "1 Fahrt" : "\(b.laeufe.count) Fahrten").padding(.bottom, 6)
        ForEach(Array(b.laeufe.prefix(12).enumerated()), id: \.element.id) { i, l in
          NavigationLink(value: Wohin.fahrt(l.id)) {
            HStack {
              Text(l.zeit != nil ? "\(i + 1)" : "–").font(.s(14.5, .medium)).foregroundStyle(i == 0 && l.zeit != nil ? Ton.gut : Ton.fg3).frame(width: 24, alignment: .leading)
              Text(wann(l.start)).font(.s(15.5, .medium)); Spacer()
              Text(l.watt.map { "\(fmt($0)) W" } ?? "").font(.s(14)).foregroundStyle(Ton.fg2)
              Text(l.zeit.map { zeit($0) } ?? "\(fmt(l.km, 1)) km").font(.s(16, .medium)).foregroundStyle(l.zeit == nil ? Ton.fg2 : i == 0 ? Ton.gut : Ton.fg).frame(width: 78, alignment: .trailing)
            }.lineLimit(1).frame(height: 44).contentShape(Rectangle())
          }.buttonStyle(Griff())
        }
      }
    }
  }
}
#endif
