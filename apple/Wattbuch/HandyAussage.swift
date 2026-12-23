/* Bausteine der Auswertung, die auf mehreren Seiten stehen. Gerechnet wird in WattbuchKern/Fortschritt.swift, gezeichnet in
   HandyBilder.swift. Regel (Lukas, 23.12.2026): Das Bild sagt es, daneben stehen Zahlen und einzelne Worte, keine Sätze. */
#if os(iOS)
import SwiftUI
import WattbuchKern

extension Spanne { var zurueck: Int? { switch self { case .wochen6: 42; case .monate3: 91; case .jahr: 365; case .alles: nil } } }
/* „vor 3 Monaten“; reichen die Fahrten nicht so weit zurück, der Monat, an dem gemessen wird */
func womit(_ s: Spanne, _ tag: Int, _ heute: Int) -> String {
  if s.zurueck == heute - tag { return switch s { case .wochen6: "vor 6\u{00A0}Wochen"; case .monate3: "vor 3\u{00A0}Monaten"; default: "vor einem\u{00A0}Jahr" } }
  return heute - tag < 45 ? "am \(tagText(tag))" : "im \(tagText(tag, heute - tag > 300 ? "MMMM yyyy" : "MMMM"))"
}
extension Modell { func fortschritt(_ s: Spanne, _ heute: Int) -> Fortschritt { WattbuchKern.fortschritt(alle, koerper.tage, heute: heute, tage: s.zurueck, ftp: werte.ftp) } }
extension Schritt {
  var name: String { switch art { case .fitness: "Fitness"; case .ftp: "FTP"; case .sprint: "Sprint"; case .antritt: "Antritt"; case .berg: "Berg"; case .ausdauer: "Ausdauer"; case .puls: "Ruhepuls"; case .vo2: "VO2max" } }
  private var stellen: Int { art == .vo2 ? 1 : 0 }
  var zahl: String { fmt(jetzt, stellen) }
  /* um wie viel, ohne Vorzeichen; nil = gleich geblieben */
  var um: String? { let d = art == .vo2 ? jetzt - damals : runde(jetzt) - runde(damals); return abs(d) < (art == .vo2 ? 0.05 : 0.5) ? nil : fmt(abs(d), stellen) }
  var wohin: Wohin { switch art { case .fitness: .belastung; case .puls: .mess(.puls); case .vo2: .mess(.vo2); default: .kurve } }
}
/* Damals → heute, der Unterschied daneben */
struct VonBis: View {
  let damals: String, jetzt: String; var einheit = ""; let wann: String; var jetztName = "Heute"; let wandel: String; var farbe = Farbe.fg2
  var body: some View {
    HStack(alignment: .bottom, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) { Text(anfangGross(wann)).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85)); Text(damals).gross(26).foregroundStyle(Ton.geist).frame(height: 44, alignment: .bottom) }
      Image(systemName: "arrow.right").font(.system(size: 15, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)).padding(.bottom, 8)
      VStack(alignment: .leading, spacing: 2) { Text(jetztName).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85)); HStack(alignment: .firstTextBaseline, spacing: 3) { Text(jetzt).gross(38); if !einheit.isEmpty { Text(einheit).font(.manrope(15)).foregroundStyle(Farbe.fg2) } }.frame(height: 48, alignment: .bottom).padding(.top, -4) }
      Spacer(minLength: 4)
      Text(wandel).font(.sora(17, .bold)).foregroundStyle(farbe).padding(.bottom, 6)
    }.lineLimit(1).minimumScaleFactor(0.6)
  }
}
extension Wochenlast.Lage { var farbe: Color { switch self { case .wenig: Farbe.kuehl; case .haelt: Farbe.hell; case .auf: Farbe.gut; case .viel: Farbe.rot } } }
/* Die letzten sieben Tage */
struct LastKarte: View {
  @Environment(Modell.self) private var m
  var pfeil = false
  var body: some View {
    let heute = heuteTag(), l = wochenlast(m.alle, heute: heute), f = m.alle.filter { tagVon($0) > heute - 7 && tagVon($0) <= heute }.sorted { $0.start < $1.start }.map { Tacho.Stueck(punkte: $0.tss, haerte: $0.haerte, name: tagText(tagVon($0), "EE").replacingOccurrences(of: ".", with: "")) }
    VStack(alignment: .leading, spacing: 12) {
      KopfWeg(text: "Training", rechts: "7 Tage", wohin: pfeil ? .belastung : nil)
      Tacho(l: l, fahrten: f)
    }
  }
}
/* „So fit wie zuletzt im Mai“ */
func rangText(_ r: Rang?) -> String? {
  switch r { case nil: nil; case .nie: "so hoch wie nie"; case let .zuletzt(t): "zuletzt so im \(tagText(t, heuteTag() - t > 300 ? "MMMM yyyy" : "MMMM"))"; case let .anteil(a): "\(fmt(a * 100)) % deiner Bestform" }
}
#endif
