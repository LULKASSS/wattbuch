/* Karte und Höhenprofil einer Fahrt (Wunsch von Lukas, 30.12.2026: „damit ich checke, welche Runde das war“), für iPhone und
   Apple TV, dieselben Regeln wie am Mac (landkarte und streckenprofil in src/buehne/bild.ts): die ganze Runde halb
   durchsichtig, das gefahrene Stück kräftig, Anstiege bernstein ab 2,5 %, rot ab 6 %. Die Rechnung steht in
   WattbuchKern/Karte.swift. mass macht alles am Fernseher größer. */
import SwiftUI
import WattbuchKern

struct Landkarte: View {
  let w: Weg; var bis = 1.0; var zeiger: Double? = nil; var held = false; var mass: CGFloat = 1
  var body: some View {
    Canvas { c, g in
      let e = einpassung(w, breite: g.width, hoehe: g.height, rand: 11 * mass), farbe = held ? Auf.fg : Ton.fg, dick = 3.2 * mass
      func ort(_ p: (x: Double, y: Double)) -> CGPoint { CGPoint(x: p.x * e.m + e.dx, y: p.y * e.m + e.dy) }
      func zug(_ b: Double, _ f: Color, _ breite: CGFloat) { var l = Path(); l.addLines(stueck(w, von: 0, bis: b).map(ort)); c.stroke(l, with: .color(f), style: StrokeStyle(lineWidth: breite, lineCap: .round, lineJoin: .round)) }
      func punkt(_ a: Double, _ r: CGFloat, _ innen: Color, _ rand: Color, _ breite: CGFloat) {
        let p = ort(stelle(w, a)), k = Path(ellipseIn: CGRect(x: p.x - r * mass, y: p.y - r * mass, width: 2 * r * mass, height: 2 * r * mass)); c.fill(k, with: .color(innen)); c.stroke(k, with: .color(rand), lineWidth: breite * mass)
      }
      if held { zug(1, .black.opacity(0.22), dick + 5 * mass) }                // dunkler Saum, damit sich der Weg von den Höhenlinien abhebt
      if bis < 1 { zug(1, farbe.opacity(held ? 0.42 : 0.3), dick) }
      zug(bis, farbe, dick)
      punkt(0, 4.5, held ? Auf.tinte : Ton.karte, farbe, 2.2)                  // Start
      if bis < 1 { punkt(bis, 5.5, farbe, held ? .black.opacity(0.35) : Ton.karte, 2) }
      if let z = zeiger { punkt(z, 6.5, Ton.heute, held ? .white : Ton.karte, 2.2) }
    }.accessibilityHidden(true)
  }
}

/* Das Profil der ganzen Strecke mit Kilometern darunter: gefahren kräftig, der Rest halb durchsichtig */
struct Streckenprofil: View {
  let p: WattbuchKern.Profil; var bis = 1.0; var zeiger: Double? = nil; var mass: CGFloat = 1
  var body: some View {
    Canvas { c, g in
      let fuss = 18 * mass, unten = g.height - fuss, kopf = 7 * mass, lo = p.ele.min() ?? 0, sp = max((p.ele.max() ?? 1) - lo, 30), n = max(2, min(360, Int(g.width / (3 * mass)))), tanne = Stimmung.tanne.akzent
      func x(_ a: Double) -> CGFloat { mass + a * (g.width - 2 * mass) }
      func y(_ a: Double) -> CGFloat { unten - 4 * mass - (hoeheBei(p, a) - lo) / sp * (unten - kopf - 4 * mass) }
      func ort(_ i: Int) -> CGPoint { CGPoint(x: x(Double(i) / Double(n)), y: y(Double(i) / Double(n))) }
      func art(_ i: Int) -> Int { let s = steigungBei(p, (Double(i) + 0.5) / Double(n)); return s >= 6 ? 2 : s >= 2.5 ? 1 : 0 }
      let farben = [tanne, Ton.achtung, Ton.rot]
      var flaeche = Path(); flaeche.move(to: CGPoint(x: x(0), y: unten)); for i in 0...n { flaeche.addLine(to: ort(i)) }; flaeche.addLine(to: CGPoint(x: x(1), y: unten)); flaeche.closeSubpath()
      /* gleiche Farbe am Stück, sonst sieht man die Nähte */
      var stuecke: [(Path, Color)] = [], i = 0
      while i < n { let a = art(i); var j = i + 1; while j < n && art(j) == a { j += 1 }; var l = Path(); l.addLines((i...j).map(ort)); stuecke.append((l, farben[a])); i = j }
      func teil(_ a: Double, _ b: Double, _ stark: Double) {
        guard b > a else { return }
        c.drawLayer { k in
          let links = a > 0 ? x(a) : 0, rechts = b < 1 ? x(b) : g.width
          k.clip(to: Path(CGRect(x: links, y: 0, width: rechts - links, height: g.height))); k.opacity = stark
          k.fill(flaeche, with: .linearGradient(Gradient(colors: [tanne.opacity(0.3), tanne.opacity(0.02)]), startPoint: CGPoint(x: 0, y: kopf), endPoint: CGPoint(x: 0, y: unten)))
          for (l, f) in stuecke { k.stroke(l, with: .color(f), style: StrokeStyle(lineWidth: 2.4 * mass, lineCap: .round, lineJoin: .round)) }
        }
      }
      teil(bis, 1, 0.36); teil(0, bis, 1)
      /* Kilometer darunter, rechts die ganze Länge */
      let km = p.dist / 1000, st = kmSchritt(km, platz: max(2, floor(Double(g.width / (76 * mass)))))
      func text(_ t: String) -> Text { Text(t).font(.s(12 * mass)).foregroundStyle(Ton.fg2) }
      for k in stride(from: 0, to: km, by: st) where x(k / km) < g.width - 62 * mass { c.draw(text(fmt(k, st < 1 ? 1 : 0)), at: CGPoint(x: x(k / km), y: g.height), anchor: k == 0 ? .bottomLeading : .bottom) }
      c.draw(text("\(fmt(km, 1)) km"), at: CGPoint(x: g.width, y: g.height), anchor: .bottomTrailing)
      func punkt(_ a: Double, _ r: CGFloat, _ f: Color) { for (q, h) in [(r + 2.2, Ton.karte), (r, f)] { c.fill(Path(ellipseIn: CGRect(x: x(a) - q * mass, y: y(a) - q * mass, width: 2 * q * mass, height: 2 * q * mass)), with: .color(h)) } }
      if bis < 1 { punkt(bis, 4.2, Ton.fg) }
      if let z = zeiger { c.fill(Path(CGRect(x: x(z) - 0.5, y: 0, width: 1, height: unten)), with: .color(Ton.fg3)); punkt(z, 5.5, Ton.heute) }
    }.accessibilityHidden(true)
  }
}

extension Rundenkarte {
  /* „70 % gefahren“ oder „1,9 Runden“; eine ganze Runde sagt nichts */
  var wieWeit: String? { strecke == nil ? nil : bis < 1 ? "\(fmt(bis * 100)) % gefahren" : runden >= 1.05 ? "\(fmt(runden, 1)) Runden" : nil }
}

#if DEBUG
/* Zum Ansehen (-sim -beispiel): eine erfundene Fahrt draußen mit erfundenem Weg, wie sie aus Strava käme */
func draussenBeispiel(_ r: inout Fahrt, _ i: Int, _ sp: Speicher) {
  let nr = "9000\(i)", n = 260, ganz = (r.dist?.last ?? 20000) / 1000 / 111.32 / 6.6
  r.id = "sv" + nr; r.name = ["Feierabendrunde", "Zum See", "Große Schleife"][i % 3]; r.routeId = nil; r.rev = nil; r.trainer = false; r.src = "strava"
  let d = r.dist ?? []; r.alt = d.map { x in let a = x / max(d.last ?? 1, 1) * 2 * .pi; return (210 + 85 * sin(a - 1.2) + 34 * sin(a * 3 + Double(i)) + 12 * sin(a * 9)).rounded() }; r.gain = 340
  sp.wegeDazu([nr: alsPolyline((0...n).map { k in
    let a = Double(k) / Double(n) * 2 * .pi, w = ganz * (1 + 0.32 * sin(a * 2 + Double(i)) + 0.13 * sin(a * 5 + 1) + 0.05 * sin(a * 11)); return [50.5 + w * sin(a), 9.5 + w * 1.5 * cos(a)]
  })])
}
#endif
