/* Fahrten und Strecken: zwei Listen auf einer Seite, dazu eine Strecke im Einzelnen (Leistung über dem Profil, Anstiege,
   Versuche). Die einzelne Fahrt steht in HandyFahrt.swift. */
#if os(iOS)
import SwiftUI
import WattbuchKern

/* ---------- Fahrten: oben die letzte als großes Bild, darunter alle nach Monat, jede mit ihrer eigenen Landschaft ---------- */
struct FahrtenSeite: View {
  @Environment(Modell.self) private var m
  @State private var filter = 0
  @State private var was = 0
  var body: some View {
    let f = m.alle.first, b = m.profile.first
    let bild = was == 0 ? f.map { Landschaft(licht: .um($0.start), zug: $0.zug, hitze: $0.hitze, kamm: 224, saat: $0.saat, spalten: 22) } : b.map { Landschaft(licht: .um(Date()), zug: $0.zug, hitze: [0.6, 0.6], kamm: 224, saat: 4, spalten: 22) }
    Blatt(bild: bild ?? Landschaft(licht: .um(Date()), zug: .huegel(3), kamm: 200, linie: false), hoehe: 420) {
      VStack(alignment: .leading, spacing: 26) {
        Wahlreihe(namen: ["Fahrten", "Strecken"], wahl: $was).padding(.top, 4)
        if was == 0, let f {
          NavigationLink(value: Wohin.fahrt(f.id)) { Himmelwort(klein: "\(f.name), \(wann(f.start))", unter: [zeit(f.zeit), f.avgW.map { "\(fmt($0)) W" }].compactMap { $0 }.joined(separator: " mit "), gross: fmt(f.km, 1), einheit: "km", pt: 74).frame(maxHeight: .infinity, alignment: .top).contentShape(Rectangle()) }.buttonStyle(Griff())
        } else if was == 1, let b, let r = m.runden.first {
          NavigationLink(value: Wohin.strecke(r.id)) { Himmelwort(klein: "\(fmt(b.dist / 1000, 1)) km, \(fmt(b.gain)) Hm", unter: stand(r.id), gross: b.name).frame(maxHeight: .infinity, alignment: .top).contentShape(Rectangle()) }.buttonStyle(Griff())
        } else { Himmelwort(gross: was == 0 ? "Noch keine Fahrt" : "Noch keine Strecke") }
      }
    } inhalt: { if was == 0 { liste } else { strecken } }
    .id(was)
  }
  private var liste: some View {
    let f = DateFormatter(); let _ = (f.locale = Locale(identifier: "de_DE"), f.dateFormat = "MMMM yyyy")
    let alle = filter == 0 ? m.alle : m.alle.filter { $0.rolle == (filter == 1) }, erste = m.alle.first?.id
    let monate = Dictionary(grouping: alle) { String($0.start.prefix(7)) }.sorted { $0.key > $1.key }
    return LazyVStack(alignment: .leading, spacing: 12) {
      if m.alle.contains(where: { !$0.rolle }) && m.alle.contains(where: \.rolle) { Wahlreihe(namen: ["Alle", "Rolle", "Draußen"], wahl: $filter) }
      ForEach(monate, id: \.key) { monat in
        Kopf(text: datum(monat.value[0].start).map { f.string(from: $0) } ?? monat.key, rechts: "\(fmt(monat.value.reduce(0) { $0 + $1.km })) km, \(stunden(monat.value.reduce(0) { $0 + $1.zeit })) h").padding(.top, 22).padding(.bottom, 2)
        ForEach(monat.value.filter { filter != 0 || $0.id != erste }) { FahrtBild(f: $0) }
      }
    }
  }
  private func stand(_ id: String) -> String {
    let st = m.rundenStand[id], n = st?.n ?? 0
    return n == 0 ? "Noch nicht gefahren" : (n == 1 ? "1 Fahrt" : "\(n) Fahrten") + (st?.best.map { ", Bestzeit \(zeit(Double($0)))" } ?? "")
  }
  private var strecken: some View {
    LazyVStack(spacing: 12) {
      ForEach(Array(m.runden.enumerated()).dropFirst(), id: \.element.id) { i, r in
        let form = RoundedRectangle(cornerRadius: 26, style: .continuous)
        NavigationLink(value: Wohin.strecke(r.id)) {
          Bildchen(licht: .um(Date()), zug: m.profile.indices.contains(i) ? m.profile[i].zug : .huegel(Double(i)), hitze: [0.6, 0.6], saat: Double(i) * 1.7 + 4).equatable().frame(height: 138)
            .overlay(alignment: .top) {
              HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) { Text(r.name).font(.sora(18, .semibold)).tracking(-0.3).lineLimit(1); Text(stand(r.id)).font(.manrope(13.5, .semibold)).foregroundStyle(Farbe.fg.opacity(0.85)).lineLimit(1) }
                Spacer(minLength: 8); HStack(alignment: .firstTextBaseline, spacing: 3) { Text(fmt(r.dist / 1000, 1)).gross(25); Text("km").font(.manrope(13.5, .semibold)) }.fixedSize()
              }.padding(.horizontal, 18).padding(.top, 14).shadow(color: .black.opacity(0.35), radius: 8)
            }
            .overlay(alignment: .bottomLeading) { Text("\(fmt(r.gain)) Hm").font(.manrope(13.5, .bold)).padding(.horizontal, 18).padding(.bottom, 12).shadow(color: .black.opacity(0.5), radius: 5) }
            .clipShape(form).contentShape(form)
        }.buttonStyle(Griff())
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
    Unterseite(bild: Landschaft(licht: .um(Date()), zug: b?.bahn.zug ?? .huegel(4), hitze: [0.6, 0.6], kamm: 224, saat: 4, linie: b != nil, spalten: 22), hoehe: 380) {
      Himmelwort(klein: "Strecke", gross: b?.bahn.name ?? "", pt: 44)
    } inhalt: {
      if let b {
        let bahn = b.bahn, best = b.laeufe.first?.zeit
        Abschnitt {
          HStack(alignment: .top) {
            Kennwert(zahl: fmt(bahn.dist / 1000, 1), einheit: "km", schild: "Länge", pt: 30)
            Kennwert(zahl: fmt(bahn.gain), einheit: "Hm", schild: "Höhe", pt: 30)
            if let best { Kennwert(zahl: zeit(best), einheit: "", schild: "Bestzeit", farbe: Farbe.gut, pt: 30) } else { Kennwert(zahl: fmt(b.minuten), einheit: "min", schild: "Etwa", pt: 30) }
          }
        }
        /* der erste ganze Versuch gegen die Bestzeit */
        let ganz = b.laeufe.filter { $0.zeit != nil }.sorted { $0.start < $1.start }
        if ganz.count > 1, let erste = ganz.first?.zeit, let best {
          let letzte = ganz.last?.zeit ?? best
          Abschnitt {
            VStack(alignment: .leading, spacing: 14) {
              Kopf(text: "Dein Fortschritt hier")
              Antwort(wort: best < erste ? "\(zeit(erste - best)) schneller" : "Noch wie am Anfang", farbe: best < erste ? Farbe.gut : Farbe.fg, satz: letzte == best ? "Die letzte ganze Runde war deine schnellste" : "Zuletzt \(zeit(letzte - best)) hinter deiner Bestzeit")
              VonBis(damals: zeit(erste), jetzt: zeit(best), wann: "Zum ersten Mal", jetztName: "Bestzeit", wandel: "\(ganz.count) Fahrten")
            }
          }
        }
        if !b.beste.isEmpty { Abschnitt {   // ungefahren steht das Profil schon oben im Bild
          VStack(alignment: .leading, spacing: 10) {
            let hoch = (b.beste + b.letzte).compactMap { $0 }.max().map { $0 * 1.08 }
            Kopf(text: "Leistung auf der Strecke")
            ZStack {
              Hoehe(ele: bahn.ele)
              if !b.letzte.isEmpty { Linie(mitLuecken: b.letzte, farbe: Farbe.fg.opacity(0.45), abNull: true, flaeche: false, breite: 1.4, hoch: hoch) }
              if !b.beste.isEmpty { Linie(mitLuecken: b.beste, farbe: Farbe.bernstein, abNull: true, flaeche: false, hoch: hoch) }
            }.frame(height: 150)
            AchseText(texte: ["0", "\(fmt(bahn.dist / 2000, 1))", "\(fmt(bahn.dist / 1000, 1)) km"])
            Schluessel(teile: [("Beste", Farbe.bernstein)] + (b.letzte.isEmpty ? [] : [("Letzte", Farbe.fg.opacity(0.45))]))
          }
        } }
        if !b.anstiege.isEmpty {
          Abschnitt {
            VStack(alignment: .leading, spacing: 12) {
              Kopf(text: "Anstiege")
              ForEach(Array(b.anstiege.enumerated()), id: \.element.seg.id) { i, a in
                HStack(alignment: .firstTextBaseline) {
                  VStack(alignment: .leading, spacing: 1) {
                    Text("Anstieg \(i + 1) · km \(fmt(a.seg.von / 1000, 1))").font(.manrope(15, .semibold))
                    Text("\(fmt(a.seg.len / 1000, 1)) km · \(fmt(a.seg.gain)) Hm · \(fmt(a.seg.g, 1)) %").font(.manrope(13.5)).foregroundStyle(a.seg.g >= 6 ? Farbe.rot : a.seg.g >= 2.5 ? Farbe.bernstein : Farbe.fg2)
                  }
                  Spacer()
                  if let z = a.best { Text(zeit(z)).gross(20) } else { Text("–").gross(20).foregroundStyle(Farbe.fg2) }
                }
              }
            }
          }
        }
        if !b.laeufe.isEmpty {
          Abschnitt {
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
                }.buttonStyle(Griff())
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
