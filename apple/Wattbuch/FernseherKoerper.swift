/* Körper am Fernseher (Wunsch von Lukas, 31.12.2026): dieselben Werte der Uhr wie am iPhone, ohne Hineingehen. Links der Held:
   die letzte Nacht, dahinter die zwei Wochen davor, oben die Bereitschaft. Rechts je Wert eine Kachel: die Zahl, ob das üblich ist,
   die letzten vierzehn Tage vor dem eigenen Bereich. Geholt wird am iPhone, hierher kommen sie über iCloud (Modell.gibGarmin). */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernkoerper: View {
  @Environment(Modell.self) private var m
  private static let naechte = 14
  var body: some View {
    let heute = heuteTag(), b = m.koerper
    let k = [Messart.hrv, .puls, .bb, .stress, .vo2, .gewicht, .atem, .schritte].compactMap { b.stand($0, heute: heute) }
    if b.tage.isEmpty { Leer(text: "Noch keine Werte vom iPhone") }
    else {
      HStack(spacing: Fern.spalt) {
        nacht(b, heute)
        if !k.isEmpty {
          VStack(spacing: Fern.spalt) {
            ForEach(Array(stride(from: 0, to: k.count, by: 2)), id: \.self) { i in HStack(spacing: Fern.spalt) { ForEach(k[i..<min(i + 2, k.count)]) { kachel($0, eng: k.count > 6) } } }
          }.frame(width: 860)
        }
      }
    }
  }
  private func nacht(_ b: GarminBuch, _ heute: Int) -> some View {
    let von = heute - Self.naechte + 1, da = (von...heute).filter { b.tage[$0]?.schlaf != nil }, t = da.last, g = t.flatMap { b.tage[$0] }
    let e = t.flatMap { einordnung(b.werte(.schlaf, von: $0 - 60, bis: $0), mindestens: Messart.schlaf.spiel) }, r = bereitschaft(b.tage, heute: heute, form: m.alle.isEmpty ? nil : form(m.alle, heute: heute, tage: 1).form)
    return Fernheld(saat: 89) {
      HStack(alignment: .top) {
        Fernheldkopf(name: t == nil ? "Schlaf" : t == heute ? "Letzte Nacht" : "Nacht auf \(tagText(t!, "EEEE"))", zahl: g?.schlaf.map(stunden) ?? "–", einheit: "h", unter: e.map { $0.lage > 1 ? "mehr als sonst" : $0.lage < -1 ? "weniger als sonst" : "wie sonst" } ?? "")
        Spacer(minLength: 20)
        if let r { VStack(alignment: .trailing, spacing: 2) { Text("Bereitschaft").font(.s(29, .medium)).foregroundStyle(Auf.fg2); Ziffer(zahl: fmt(r.wert), pt: 60, farbe: Auf.fg); Text(r.wort).font(.s(27, .semibold)).foregroundStyle(r.wert >= 75 ? Auf.gut : r.wert >= 50 ? Auf.fg : Auf.achtung) }.lineLimit(1) }
      }
      if da.count > 2 {
        Fernstriche(s: (von...heute).map { nachtStrich(b.tage[$0]) }, an: t.map { $0 - von }, breit: 30).padding(.top, 26)
        Fernfuss(links: tagText(von), rechts: "Heute")
      } else { Spacer(minLength: 0) }
      if let p = schlafphasen(g) {
        HStack(alignment: .top) { ForEach(SCHLAF.indices, id: \.self) { i in
          VStack(alignment: .leading, spacing: 2) { HStack(spacing: 9) { Circle().fill(SCHLAF[i].auf).frame(width: 14, height: 14); Text(SCHLAF[i].name).font(.s(25)).foregroundStyle(Auf.fg2) }; Ziffer(zahl: stunden(p[i]), pt: 38, farbe: Auf.fg) }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        } }.padding(.top, 22)
      }
    }.environment(\.stimmung, .nacht)
  }
  /* Grün oder Bernstein nur, wenn der Wert aus dem eigenen Bereich fällt; das Wort steht immer dabei */
  private func kachel(_ s: Messstand, eng: Bool) -> some View {
    let aus = s.e.map { abs($0.lage) > 1 } ?? false, gut = s.e.flatMap { e in s.a.gutHoch.map { (e.lage > 0) == $0 } }, farbe = aus && gut != nil ? (gut! ? Ton.gut : Ton.achtung) : Ton.fg
    let d = s.damals.map { s.wert - $0 } ?? 0, wort = s.e.map { aus ? $0.wort : "wie sonst" } ?? (s.damals == nil ? "zuletzt" : abs(d) >= s.a.spiel * 0.4 ? "\(s.a.delta(d)) in 3 Monaten" : "wie vor 3 Monaten")
    return HStack(spacing: 20) {
      Fernzahl(schild: s.a.name, zahl: s.a.text(s.wert), einheit: s.a.einheit, unter: wort, unterFarbe: aus && gut != nil ? farbe : Ton.fg2, pt: eng ? 50 : 60).minimumScaleFactor(0.7).frame(width: 196, alignment: .leading)
      Bandlinie(werte: s.spur, band: s.e.map { ($0.tief, $0.hoch) }, farbe: farbe, mass: Fern.mass, hoehe: nil).frame(maxHeight: 110)
    }
    .padding(.horizontal, 28).padding(.vertical, 16).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ton.karte, in: RoundedRectangle(cornerRadius: Fern.rund, style: .continuous))
    .environment(\.stimmung, .nacht)
  }
}
#endif
