/* Worte und kleine Kacheln der Auswertung, die auf mehreren Seiten stehen. Gerechnet wird in WattbuchKern/Fortschritt.swift,
   gezeichnet in HandyHeld.swift. Regel (Lukas, 23.12.2026): Zahlen und einzelne Worte, keine Sätze. */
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
extension Wochenlast.Lage { var farbe: Color { switch self { case .wenig: Ton.achtung; case .haelt: Ton.fg; case .auf: Ton.gut; case .viel: Ton.rot } } }
extension Wochenlast {
  /* wo die Woche auf der Leiste steht, jede der vier Stufen gleich breit */
  static func stelle(_ a: Double) -> Double { let g = [0, 0.8, 1.1, 1.5, 2.1], i = a < g[1] ? 0 : a < g[2] ? 1 : a < g[3] ? 2 : 3; return (Double(i) + min(1, max(0, (a - g[i]) / (g[i + 1] - g[i])))) / 4 }
  var stelle: Double { Self.stelle(anteil) }
  var kurz: String { switch lage { case .wenig, .haelt: minuten > 240 ? "letzte 7 Tage" : "noch \(fmt(minuten)) min"; case .auf: "genau richtig"; case .viel: "jetzt ruhiger" } }
}
/* Die letzten sieben Tage gegen das Gewohnte */
struct LastKarte: View {
  @Environment(Modell.self) private var m
  var pfeil = false
  var body: some View {
    let l = wochenlast(m.alle, heute: heuteTag())
    Kachel(wohin: pfeil ? .belastung : nil) {
      VStack(alignment: .leading, spacing: 0) {
        Kopf(text: "Training", rechts: "7 Tage", pfeil: pfeil)
        HStack(alignment: .firstTextBaseline, spacing: 8) { Text(l.lage.name).font(.s(28, .medium)).tracking(-0.8).foregroundStyle(l.lage.farbe); Text(l.kurz).font(.s(15)).foregroundStyle(Ton.fg2) }.lineLimit(1).padding(.top, 10).padding(.bottom, 12)
        Leiste(stufen: 4, stelle: l.stelle, farbe: l.lage.farbe, namen: Wochenlast.Lage.allCases.map(\.name))
      }
    }
  }
}
/* „So fit wie zuletzt im Mai“ */
func rangText(_ r: Rang?) -> String? {
  switch r { case nil: nil; case .nie: "so hoch wie nie"; case let .zuletzt(t): "zuletzt so im \(tagText(t, heuteTag() - t > 300 ? "MMMM yyyy" : "MMMM"))"; case let .anteil(a): "\(fmt(a * 100)) % deiner Bestform" }
}
#endif
