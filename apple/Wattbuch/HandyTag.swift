/* Ein Tag des Plans zum Anschauen (Wunsch von Lukas, 30.12.2026: Wer in der Woche auf einen Tag tippt, will wissen, was für
   eine Fahrt das ist): oben, wie sie verläuft, darunter der Ablauf, wofür sie gut ist, wie sie sich anfühlt und warum sie
   an diesem Tag liegt. Gefahrene Tage führen gleich zur Fahrt. */
#if os(iOS)
import SwiftUI
import WattbuchKern

/* Wohin ein Tag der Woche führt: gefahren zur (längsten) Fahrt, geplant zur Erklärung, sonst nirgends */
extension Modell {
  func ziel(_ t: Plantag) -> Wohin? {
    if t.gefahren { return alle.filter { tagVon($0) == t.tag }.max { $0.zeit < $1.zeit }.map { .fahrt($0.id) } }
    return plan != nil && t.grund != nil ? .tag(t.tag) : nil
  }
}

struct TagSeite: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  let tag: Int
  @State private var stelle: Int?
  var body: some View {
    let heute = heuteTag(), ftp = m.werte.ftp
    if tag >= heute, let s = m.saison, let t = planTage(s, m.fahrten, heute: heute, ftp: ftp, von: heute, bis: tag, mitTest: true).last, let g = t.grund, !t.gefahren {
      let name = tag == heute ? "Heute" : "Vorschau"
      Unterseite(klein: tagText(tag, "EEEE, d. MMMM"), titel: t.art.name) {
        if let e = einheit(t, ftp: ftp) {
          held(t, e, name, ftp)
          wofuer(t, g, heute)
          if t.art == .test { ablaufTest(e, ftp) } else { ablauf(t, e) }
          if tag == heute { Kachel { Zeile(bild: "appletv", text: t.art == .test ? "FTP-Test wählen" : "Freie Fahrt wählen", unter: "Am Apple TV, der Coach kennt den Plan", pfeil: false) } }
        } else {
          Held(name: name, zahl: "Frei", wort: true, unter: g.text) { EmptyView() } bild: { EmptyView() }
          Kachel { Zeile(bild: "arrow.up.right", text: t.art.bringt, unter: "Was es bringt", pfeil: false) }
        }
      }.environment(\.stimmung, t.art == .frei ? .tanne : Haerte(t.art).stimmung)
    } else { Color.clear.onAppear { zurueck() } }
  }

  /* jede Minute ein Strich, die Linie ist die FTP */
  private func bild(_ e: Einheit, _ n: Int, _ ftp: Double) -> some View {
    let w = (0..<max(1, n)).map { e.ziel(Double($0) + 0.5) }
    return VStack(spacing: 8) {
      Striche(s: w.map { Strich($0, Auf.fg.opacity(0.85)) }, wahl: $stelle, ruhe: w.count - 1, hoch: max(ftp, w.max() ?? 0) * 1.04, marken: [ftp]) { i in Blase(zahl: fmt(w[i]), einheit: "W", unter: "Minute \(i + 1)") }.frame(height: 172)
      AchseText(texte: ["Start", "Linie: FTP \(fmt(ftp)) W", "\(n) min"], held: true)
    }
  }
  /* der Test so weit, wie man mit der jetzigen FTP etwa kommt: die beste Minute liegt dann bei FTP / 0,75 */
  private func testMin(_ e: Einheit, _ ftp: Double) -> Int { max(3, Int((ftp / 0.75 - e.von) / 20) + 1) }
  private func held(_ t: Plantag, _ e: Einheit, _ name: String, _ ftp: Double) -> some View {
    let test = t.art == .test
    return Held(name: name, zahl: test ? "+20" : fmt(t.minuten), einheit: test ? "W" : "min", unter: test ? "jede Minute, bis nichts mehr geht" : "mit \(fmt(t.watt)) W") { EmptyView() } bild: { bild(e, test ? testMin(e, ftp) : Int(t.minuten), ftp) }
  }
  private func ablauf(_ t: Plantag, _ e: Einheit) -> some View {
    let ein = (e.einrollen / 60).rounded(), w = m.werte, ohne = Set(w.wechselOhne ?? []), arten = ["Antritt", "Tempo", "Treppe"].filter { !ohne.contains($0.lowercased()) }, mal = Int((((w.coachMal ?? 1) - 1) * 100).rounded())
    return Kachel {
      VStack(alignment: .leading, spacing: 4) {
        Kopf(text: "Ablauf").padding(.bottom, 4)
        schritt("Einrollen", "\(fmt(ein)) min, ab \(fmt(e.von)) W")
        schritt("Dann", "\(fmt(t.minuten - ein)) min mit \(fmt(e.watt)) W")
        if w.wechsel != 0 && !arten.isEmpty { schritt("Zwischendurch", arten.joined(separator: ", ")) }
        schritt("Am Berg", "höchstens \(fmt(e.oben)) W")
        if mal != 0 { schritt("Dein Coach", "\(abs(mal)) % \(mal > 0 ? "strenger" : "milder")") }
        if let p = m.plan, tag <= p.woche.mo + 6 { schritt("Punkte", "\(fmt(e.punkte)) von \(fmt(p.soll)) dieser Woche") }
      }
    }
  }
  private func ablaufTest(_ e: Einheit, _ ftp: Double) -> some View {
    Kachel {
      VStack(alignment: .leading, spacing: 4) {
        Kopf(text: "Ablauf").padding(.bottom, 4)
        schritt("Start", "\(fmt(e.von)) W"); schritt("Mit deiner FTP", "etwa \(testMin(e, ftp)) min"); schritt("Neue FTP", "75 % der besten Minute")
      }
    }
  }
  private func schritt(_ was: String, _ wie: String) -> some View {
    HStack(spacing: 10) { Text(was).font(.s(15.5)).foregroundStyle(Ton.fg2); Spacer(minLength: 8); Text(wie).font(.s(15.5, .medium)).minimumScaleFactor(0.8) }.lineLimit(1).frame(height: 34)
  }
  private func wofuer(_ t: Plantag, _ g: Grund, _ heute: Int) -> some View {
    Kachel {
      VStack(alignment: .leading, spacing: 4) {
        Kopf(text: "Wofür").padding(.bottom, 4)
        Zeile(bild: "arrow.up.right", text: t.art.bringt, unter: "Was es bringt", pfeil: false).padding(.vertical, 5)
        Zeile(bild: "bubble.left", text: t.art.gefuehl, unter: "So fühlt es sich richtig an", pfeil: false).padding(.vertical, 5)
        Zeile(bild: "calendar", text: g.text, unter: t.tag == heute ? "Warum heute" : "Warum an diesem Tag", pfeil: false).padding(.vertical, 5)
      }
    }
  }
}
#endif
