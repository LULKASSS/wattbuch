/* Was die Zahlen heißen (Wunsch von Lukas, 23.12.2026: „1000 Graphen, aber so richtig eine Info kriege ich nicht“). Regel für
   alle Seiten: Zuerst steht die Antwort in Worten, dann damals und heute, und ein Bild gibt es nur, wo es die Antwort
   belegt. Hier die Bausteine dafür; gerechnet wird in WattbuchKern/Fortschritt.swift. */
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

/* Die Antwort eines Abschnitts: ein Wort oder kurzer Satz, darunter was es heißt */
struct Antwort: View {
  let wort: String; var farbe = Farbe.fg; var satz = ""; var pt: CGFloat = 32
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(wort).gross(pt).foregroundStyle(farbe).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
      if !satz.isEmpty { Text(satz).font(.manrope(15.5, .semibold)).foregroundStyle(Farbe.fg2).fixedSize(horizontal: false, vertical: true) }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
/* Damals → heute, der Unterschied daneben */
struct VonBis: View {
  let damals: String, jetzt: String; var einheit = ""; let wann: String; var jetztName = "Heute"; let wandel: String; var farbe = Farbe.fg2
  var body: some View {
    HStack(alignment: .bottom, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) { Text(anfangGross(wann)).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85)); Text(damals).gross(26).foregroundStyle(Farbe.fg2).frame(height: 44, alignment: .bottom) }
      Image(systemName: "arrow.right").font(.system(size: 15, weight: .bold)).foregroundStyle(Farbe.fg2.opacity(0.6)).padding(.bottom, 8)
      VStack(alignment: .leading, spacing: 2) { Text(jetztName).font(.manrope(13, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.85)); HStack(alignment: .firstTextBaseline, spacing: 3) { Text(jetzt).gross(38); if !einheit.isEmpty { Text(einheit).font(.manrope(15)).foregroundStyle(Farbe.fg2) } }.frame(height: 48, alignment: .bottom).padding(.top, -4) }
      Spacer(minLength: 4)
      Text(wandel).font(.sora(17, .bold)).foregroundStyle(farbe).padding(.bottom, 6)
    }.lineLimit(1).minimumScaleFactor(0.6)
  }
}

/* ---------- Was sich verändert hat: eine Mittellinie, nach rechts besser, nach links weniger ---------- */
extension Schritt {
  var name: String { switch art { case .fitness: "Fitness"; case .ftp: "FTP"; case .sprint: "Sprint, 15 s"; case .antritt: "Antritt, 1 min"; case .berg: "Berg, 5 min"; case .ausdauer: "Ausdauer, 20 min"; case .puls: "Ruhepuls"; case .vo2: "VO2max" } }
  private var stellen: Int { art == .vo2 ? 1 : 0 }
  private var einheit: String { switch art { case .fitness, .puls, .vo2: ""; default: " W" } }
  var weg: String { "\(fmt(damals, stellen)) → \(fmt(jetzt, stellen))\(einheit)" }
  var um: String { let d = art == .vo2 ? jetzt - damals : runde(jetzt) - runde(damals); return abs(d) < (art == .vo2 ? 0.05 : 0.5) ? "gleich" : wandel(d, stellen) + einheit }
  var wohin: Wohin { switch art { case .fitness: .belastung; case .puls: .mess(.puls); case .vo2: .mess(.vo2); default: .kurve } }
}
struct Wegbild: View {
  let schritte: [Schritt]
  var body: some View {
    let weit = min(0.25, max(0.08, schritte.map { abs($0.besser) }.max() ?? 0))   // was darüber hinausgeht, füllt die halbe Bahn
    VStack(spacing: 0) {
      HStack(spacing: 12) { Color.clear.frame(width: 128, height: 1); HStack { Text("weniger"); Spacer(); Text("besser") }.font(.manrope(12, .semibold)).foregroundStyle(Farbe.fg2.opacity(0.7)); Color.clear.frame(width: 62, height: 1) }
      ForEach(schritte) { x in
        let gut = x.besser >= 0.01, a = CGFloat(min(1, abs(x.besser) / weit))
        NavigationLink(value: x.wohin) {
          HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) { Text(x.name).font(.manrope(15.5, .bold)); Text(x.weg).font(.manrope(13.5)).foregroundStyle(Farbe.fg2) }.lineLimit(1).minimumScaleFactor(0.75).frame(width: 128, alignment: .leading)
            GeometryReader { g in
              let m = g.size.width / 2, b = max(4, m * a)
              Capsule().fill(Farbe.fg.opacity(0.07)).frame(height: 14).frame(maxHeight: .infinity)
              if abs(x.besser) >= 0.01 { Capsule().fill(gut ? Farbe.gut : Farbe.hell.opacity(0.5)).frame(width: b, height: 14).position(x: x.besser > 0 ? m + b / 2 : m - b / 2, y: g.size.height / 2) }
              Rectangle().fill(Farbe.fg.opacity(0.55)).frame(width: 2, height: 24).position(x: m, y: g.size.height / 2)
            }
            Text(x.um).font(.sora(15, .bold)).foregroundStyle(gut ? Farbe.gut : Farbe.fg2).lineLimit(1).minimumScaleFactor(0.7).frame(width: 62, alignment: .trailing)
          }.frame(height: 54).contentShape(Rectangle())
        }.buttonStyle(Griff())
      }
    }
  }
}

/* ---------- Skala aus gleich breiten Stufen, der Punkt sagt, wo man steht ---------- */
struct Skala: View {
  let teile: [(name: String, farbe: Color)], stelle: Double, an: Int; var namen = true   // stelle 0…1 über alles
  var body: some View {
    GeometryReader { g in
      let n = CGFloat(teile.count), w = g.size.width / n
      ForEach(teile.indices, id: \.self) { i in
        let m = w * (CGFloat(i) + 0.5)
        Capsule().fill(teile[i].farbe.opacity(i == an ? 0.95 : 0.28)).frame(width: w - 3, height: 8).position(x: m, y: 10)
        if namen { Text(teile[i].name).font(.manrope(12.5, i == an ? .bold : .semibold)).foregroundStyle(i == an ? Farbe.fg : Farbe.fg2.opacity(0.7)).fixedSize().position(x: m, y: 29) }
      }
      Circle().fill(Farbe.fg).frame(width: 16, height: 16).overlay(Circle().stroke(Ton.grund, lineWidth: 3)).position(x: min(max(8, g.size.width * CGFloat(stelle)), g.size.width - 8), y: 10)
    }.frame(height: namen ? 38 : 20)
  }
}

/* ---------- Trainierst du genug? ---------- */
extension Wochenlast.Lage { var farbe: Color { switch self { case .wenig: Farbe.kuehl; case .haelt: Farbe.hell; case .auf: Farbe.gut; case .viel: Farbe.rot } } }
extension Wochenlast {
  var stelle: Double { let g = [0, 0.8, 1.1, 1.5, 2.1], i = lage.rawValue; return (Double(i) + min(1, max(0, (anteil - g[i]) / (g[i + 1] - g[i])))) / 4 }
  var satz: String {
    switch lage {
    case .wenig, .haelt: minuten > 240 ? "Zum Aufbauen fehlen noch einige Fahrten" : "Noch \(fmt(minuten)) lockere Minuten, dann baust du auf"
    case .auf: "Etwas mehr als gewohnt, genau so wächst die Fitness"
    case .viel: "\(fmt(anteil, 1))-mal so viel wie gewohnt, jetzt ruhiger"
    }
  }
}
struct LastKarte: View {
  @Environment(Modell.self) private var m
  var pfeil = false
  var body: some View {
    let l = wochenlast(m.alle, heute: heuteTag())
    Abschnitt {
      VStack(alignment: .leading, spacing: 14) {
        KopfWeg(text: "Trainierst du genug?", rechts: "letzte 7 Tage", wohin: pfeil ? .belastung : nil)
        Antwort(wort: l.lage.name, farbe: l.lage == .haelt ? Farbe.fg : l.lage.farbe, satz: l.satz)
        Skala(teile: Wochenlast.Lage.allCases.map { ($0.name, $0.farbe) }, stelle: l.stelle, an: l.lage.rawValue)
      }
    }
  }
}

/* ---------- Wo du stehst ---------- */
struct StandKarte: View {
  @Environment(Modell.self) private var m
  var body: some View {
    let s = stand(ftp: m.werte.ftp, gewicht: m.werte.weight), t = fahrertyp(leistungskurve(m.alle, ab: heuteTag() - 90), ftp: m.werte.ftp) ?? fahrertyp(leistungskurve(m.alle), ftp: m.werte.ftp)
    let toene = [Farbe.kuehl, Farbe.kuehl, Farbe.gut, Farbe.gut, Farbe.bernstein, Farbe.bernstein]
    Abschnitt {
      VStack(alignment: .leading, spacing: 14) {
        KopfWeg(text: "Wo du stehst", wohin: .kurve)
        Antwort(wort: s.name, satz: s.naechste.map { "Noch \(fmt(s.fehlt)) W FTP bis „\($0)“" } ?? "Mehr Stufen gibt es nicht")
        Skala(teile: STUFEN.indices.map { (STUFEN[$0].name, toene[$0]) }, stelle: s.anteil, an: s.stufe, namen: false)
        HStack(alignment: .top) {
          Kennwert(zahl: fmt(m.werte.ftp), einheit: "W", schild: "FTP", pt: 26); Kennwert(zahl: fmt(m.werte.ftp / max(m.werte.weight, 1), 2), einheit: "W/kg", schild: "Je Kilo", pt: 26)
        }
        if let t, t.staerke != nil || t.luecke != nil {
          HStack(alignment: .top) {
            if let x = t.staerke { Kennwert(zahl: x.name, einheit: x.spanne, schild: "Deine Stärke", farbe: Farbe.gut, pt: 22) }
            if let x = t.luecke { Kennwert(zahl: x.name, einheit: x.spanne, schild: "Luft nach oben", farbe: Farbe.bernstein, pt: 22) }
          }
        }
      }
    }
  }
}
/* „So fit wie zuletzt im Mai“ */
func rangText(_ r: Rang?) -> String? {
  switch r { case nil: nil; case .nie: "So fit wie noch nie"; case let .zuletzt(t): "So fit wie zuletzt im \(tagText(t, heuteTag() - t > 300 ? "MMMM yyyy" : "MMMM"))"; case let .anteil(a): "\(fmt(a * 100)) % deiner Bestform" }
}

/* ---------- Ein Tageswert im eigenen Normalbereich: Mitte = üblich ---------- */
struct Normalband: View {
  let e: Einordnung; let farbe: Color
  var body: some View {
    Canvas { c, g in
      let y = g.height / 2, x = { (l: Double) -> CGFloat in g.width * CGFloat((min(max(l, -2.5), 2.5) + 2.75) / 5.5) }
      c.fill(Path(roundedRect: CGRect(x: 0, y: y - 2, width: g.width, height: 4), cornerRadius: 2), with: .color(Farbe.fg.opacity(0.10)))
      c.fill(Path(roundedRect: CGRect(x: x(-1), y: y - 5, width: x(1) - x(-1), height: 10), cornerRadius: 5), with: .color(Farbe.fg.opacity(0.20)))
      c.fill(Path(ellipseIn: CGRect(x: x(e.lage) - 7, y: y - 7, width: 14, height: 14)), with: .color(Ton.grund)); c.fill(Path(ellipseIn: CGRect(x: x(e.lage) - 5, y: y - 5, width: 10, height: 10)), with: .color(farbe))
    }.frame(width: 82, height: 24)
  }
}
#endif
