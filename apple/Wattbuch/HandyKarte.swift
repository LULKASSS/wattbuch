/* Die Karte aller Draußen-Fahrten (Wunsch von Lukas, 01.01.2027: „ne heatmap … was ich dieses jahr gefahren bin, gern mit ner
   realistischen karte und da wo ich oft gefahren bin andere farben“). Satellitenbild von Apple, darauf jede Straße einmal, in der
   Farbe und Breite dafür, wie viele Fahrten sie schon hatten. Auf geht sie mit dem jüngsten Jahr, das zehn Fahrten hat
   (kartenjahr); drauf ist alles, was bei Strava liegt, auch was Wattbuch selbst nicht hat. Das Netz rechnet
   WattbuchKern/Spuren.swift; die Wege kommen aus Strava (Modell.kartenbuch). Apple erfährt nur, welchen Ausschnitt man ansieht. */
#if os(iOS)
import MapKit
import SwiftUI
import WattbuchKern

private let BREIT: [CGFloat] = [2, 2.4, 2.8, 3.3, 3.9], SAUM = UIColor.black.withAlphaComponent(0.5)
private func punkt(_ o: Wegpunkt) -> CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: o.b, longitude: o.l) }
private func gegend(_ n: Spurnetz) -> MKMapRect {
  let a = MKMapPoint(punkt(n.von)), b = MKMapPoint(punkt(n.bis)); return MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
}

/* ---------- Die Karte zum Schieben ---------- */
private final class Stufenzug: MKMultiPolyline { var stufe: Int? }          // nil = der Saum unter allen
private final class Kartenflaeche: MKMapView {
  var ziel: MKMapRect? { didSet { setNeedsLayout() } }                      // erst wenn die Fläche ihre Größe hat
  var rand = UIEdgeInsets.zero
  override func layoutSubviews() {
    super.layoutSubviews()
    if let z = ziel, bounds.width > 0 { ziel = nil; setVisibleMapRect(z, edgePadding: rand, animated: false) }
  }
}
private struct Netzkarte: UIViewRepresentable {
  let buch: Modell.Kartenbuch?, jahr: Int?, schlicht: Bool
  final class Zeichner: NSObject, MKMapViewDelegate {
    var marke: Int?, jahr: Int??, schlicht: Bool?
    func mapView(_ k: MKMapView, rendererFor o: any MKOverlay) -> MKOverlayRenderer {
      guard let z = o as? Stufenzug else { return MKOverlayRenderer(overlay: o) }
      let r = MKMultiPolylineRenderer(multiPolyline: z); r.lineCap = .round; r.lineJoin = .round
      r.strokeColor = z.stufe.map { UIColor(Ton.oft[$0]) } ?? SAUM; r.lineWidth = z.stufe.map { BREIT[$0] } ?? BREIT[2] + 2; return r
    }
  }
  func makeCoordinator() -> Zeichner { Zeichner() }
  func makeUIView(context: Context) -> Kartenflaeche {
    let k = Kartenflaeche(); k.delegate = context.coordinator; k.layoutMargins = UIEdgeInsets(top: 60, left: 14, bottom: 118, right: 14)   // Kompass und Apples Zeichen neben den Knöpfen
    k.rand = UIEdgeInsets(top: 14, left: 30, bottom: 84, right: 30); return k   // kommt zu den layoutMargins dazu: frei zwischen Knöpfen und Fußzeile, auch am kleinsten iPhone
  }
  func updateUIView(_ k: Kartenflaeche, context: Context) {
    let z = context.coordinator
    if z.schlicht != schlicht {
      z.schlicht = schlicht
      if schlicht { let c = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted); c.pointOfInterestFilter = .excludingAll; k.preferredConfiguration = c }
      else { let c = MKHybridMapConfiguration(elevationStyle: .realistic); c.pointOfInterestFilter = .excludingAll; k.preferredConfiguration = c }
    }
    guard let b = buch, z.marke != b.marke else { return }
    z.marke = b.marke; k.removeOverlays(k.overlays)
    let linien = b.netz.stufen.map { $0.map { l in MKPolyline(coordinates: l.map(punkt), count: l.count) } }
    k.addOverlay(Stufenzug(linien.flatMap { $0 }), level: .aboveRoads)
    for (i, l) in linien.enumerated() where !l.isEmpty { let s = Stufenzug(l); s.stufe = i; k.addOverlay(s, level: .aboveRoads) }   // oft liegt oben
    if z.jahr != .some(jahr), !b.netz.leer { z.jahr = .some(jahr); k.ziel = gegend(b.netz) }   // genauere Wege verschieben den Ausschnitt nicht
  }
}

struct KartenSeite: View {
  @Environment(Modell.self) private var m
  @Environment(\.dismiss) private var zurueck
  @AppStorage("karteSchlicht") private var schlicht = false
  @State private var wahl: Int?                                             // 0 = alle Jahre, nil = das, mit dem sie aufgeht
  @State private var buch: Modell.Kartenbuch?
  private struct Lage: Equatable { var jahr: Int?, stand: Int, fahrten: Int }
  var body: some View {
    let jahre = m.kartenjahre, j = wahl ?? m.kartenjahrVorn ?? 0, jahr = j == 0 ? nil : j
    Netzkarte(buch: buch, jahr: jahr, schlicht: schlicht).ignoresSafeArea()
      .overlay(alignment: .top) {
        HStack {
          rund("chevron.left", "Zurück") { zurueck() }
          Spacer()
          if jahre.count > 1 {
            Menu { Picker("Jahr", selection: Binding(get: { j }, set: { wahl = $0 })) { ForEach(jahre, id: \.self) { Text(String($0)).tag($0) }; Text("Alle Jahre").tag(0) } } label: {
              HStack(spacing: 6) { Text(name(jahr)); Image(systemName: "chevron.down").font(.s(12, .semibold)) }.font(.s(16, .semibold)).padding(.horizontal, 18).frame(height: 44).contentShape(Capsule())
            }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: Capsule())
          } else if let n = jahre.first { Text(String(n)).font(.s(16, .semibold)).padding(.horizontal, 18).frame(height: 44).glassEffect(.regular, in: Capsule()) }
          Spacer()
          rund(schlicht ? "globe.europe.africa.fill" : "map", schlicht ? "Satellit" : "Karte") { schlicht.toggle() }
        }.padding(.horizontal, RAND).padding(.top, 6)
      }
      .overlay(alignment: .bottom) { if let b = buch, !b.netz.leer { fuss(b).padding(.horizontal, RAND).padding(.bottom, 10) } }
      .foregroundStyle(Ton.fg).toolbar(.hidden, for: .navigationBar).sensoryFeedback(.selection, trigger: schlicht)
      .task(id: Lage(jahr: jahr, stand: m.spurenStand, fahrten: m.alle.count)) { let b = await m.kartenbuch(jahr); if !Task.isCancelled { buch = b; m.holeSpuren(jahr) } }
  }
  private func name(_ j: Int?) -> String { j.map { String($0) } ?? "Alle Jahre" }
  private func rund(_ bild: String, _ was: String, _ tipp: @escaping () -> Void) -> some View {
    Button(action: tipp) { Image(systemName: bild).font(.s(17, .semibold)).frame(width: 44, height: 44).contentShape(Circle()) }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: Circle()).accessibilityLabel(was)
  }
  /* Wie weit, wie oft, und welche Farbe was heißt */
  private func fuss(_ b: Modell.Kartenbuch) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(alignment: .firstTextBaseline) { Ziffer(zahl: fmt(b.km), einheit: "km", pt: 27, leise: Ton.fg2); Spacer(); Text(b.fahrten == 1 ? "1 Fahrt" : "\(b.fahrten) Fahrten").font(.s(15)).foregroundStyle(Ton.fg) }
      HStack(alignment: .top, spacing: 4) {
        ForEach(0...oftStufe(b.netz.meist), id: \.self) { i in
          VStack(spacing: 5) { Capsule().fill(Ton.oft[i]).frame(height: 7).overlay { Capsule().strokeBorder(.black.opacity(0.25), lineWidth: 0.5) }; Text(oftName(i)).font(.s(13)).foregroundStyle(Ton.fg).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity)
        }
      }
    }.padding(INNEN).glassEffect(.regular, in: RoundedRectangle(cornerRadius: RUND, style: .continuous)).accessibilityElement(children: .combine)
  }
}

/* ---------- Die Kachel bei den Fahrten: ein Bild der Karte, führt hinein ---------- */
struct KartenKachel: View {
  @Environment(Modell.self) private var m
  @State private var bild: UIImage?
  @State private var buch: Modell.Kartenbuch?
  @State private var breite: CGFloat = 0
  private struct Lage: Equatable { var fahrten: Int, stand: Int, breite: CGFloat }
  var body: some View {
    if let jahr = m.kartenjahrVorn {
      Kachel(wohin: .karte) {
        VStack(alignment: .leading, spacing: 0) {
          ZStack { Ton.mulde; if let b = bild { Image(uiImage: b).resizable().scaledToFill().transition(.opacity) } }
            .frame(maxWidth: .infinity).frame(height: 176).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { breite = $0 }.padding(-6)
          Kopf(text: "Karte \(String(jahr))", rechts: buch.map { "\(fmt($0.km)) km" }, pfeil: true).padding(.top, 18)
        }
      }
      .task(id: Lage(fahrten: m.alle.count, stand: m.spurenStand, breite: breite)) {
        guard breite > 0 else { return }
        let b = await m.kartenbuch(jahr); guard !Task.isCancelled, bild == nil || buch?.marke != b.marke else { return }
        buch = b; let neu = await kartenbild(b.netz, CGSize(width: breite, height: 176)); if !Task.isCancelled { withAnimation(.easeOut(duration: 0.3)) { bild = neu } }
      }
    }
  }
}
/* Satellitenbild mit dem Netz darauf; ohne Internet bleibt der Grund dunkel */
@MainActor private func kartenbild(_ n: Spurnetz, _ g: CGSize) async -> UIImage? {
  guard !n.leer else { return nil }
  var r = gegend(n); r = r.insetBy(dx: -max(r.width, 1000) * 0.06, dy: -max(r.height, 1000) * 0.08)
  let fehlt = r.width / r.height - g.width / g.height                       // auf das Seitenverhältnis der Kachel bringen
  r = fehlt > 0 ? r.insetBy(dx: 0, dy: (r.height - r.width * g.height / g.width) / 2) : r.insetBy(dx: (r.width - r.height * g.width / g.height) / 2, dy: 0)
  let o = MKMapSnapshotter.Options(); o.mapRect = r; o.size = g; o.preferredConfiguration = MKImageryMapConfiguration()
  let foto = try? await MKMapSnapshotter(options: o).start()
  func ort(_ x: Wegpunkt) -> CGPoint { if let f = foto { return f.point(for: punkt(x)) }; let p = MKMapPoint(punkt(x)); return CGPoint(x: (p.x - r.minX) / r.width * g.width, y: (p.y - r.minY) / r.height * g.height) }
  return UIGraphicsImageRenderer(size: g).image { c in
    if let f = foto { f.image.draw(in: CGRect(origin: .zero, size: g)); UIColor.black.withAlphaComponent(0.18).setFill(); c.cgContext.fill([CGRect(origin: .zero, size: g)]) } else { UIColor(Auf.tinte).setFill(); c.cgContext.fill([CGRect(origin: .zero, size: g)]) }
    /* so klein reicht jeder vierte Punkt */
    let wege = n.stufen.map { s in let w = UIBezierPath(); for l in s { for (i, x) in l.enumerated() where i % 4 == 0 || i == l.count - 1 { i == 0 ? w.move(to: ort(x)) : w.addLine(to: ort(x)) } }; w.lineCapStyle = .round; w.lineJoinStyle = .round; return w }
    SAUM.setStroke(); for (i, w) in wege.enumerated() { w.lineWidth = BREIT[i] * 0.8 + 1.6; w.stroke() }
    for (i, w) in wege.enumerated() { UIColor(Ton.oft[i]).setStroke(); w.lineWidth = BREIT[i] * 0.8; w.stroke() }
  }
}

#if DEBUG
/* Zum Ansehen (-sim -beispiel -kartenbeispiel): 60 erfundene Fahrten auf erfundenen Straßen, die vorn oft, hinten selten befahren sind */
func kartenBeispiel(_ sp: Speicher) {
  guard sp.fahrt("sv91000") == nil else { return }
  var aelter: [String: Draussen] = [:]
  let orte: [(Double, Double)] = [(0, 0), (4, 1), (7, 5), (3, 8), (-3, 7), (-5, 2), (11, 8), (13, 2), (8, -4), (1, -6), (-6, -5), (16, 11), (-11, 9)]   // km Ost, Nord
  let runden = [[0, 1, 2, 3, 4, 5, 0], [0, 1, 2, 3, 0], [0, 1, 7, 8, 9, 0], [0, 1, 2, 6, 11, 7, 1, 0], [0, 5, 12, 4, 5, 0], [0, 9, 10, 5, 0], [0, 1, 2, 1, 0]]
  func strasse(_ a: Int, _ b: Int) -> [[Double]] {                          // zwischen zwei Orten immer dieselbe, egal in welcher Richtung
    let (u, v) = a < b ? (a, b) : (b, a), p = orte[u], q = orte[v], l = hypot(q.0 - p.0, q.1 - p.1), n = Int(l * 30)
    let s = (0...n).map { k -> [Double] in
      let f = Double(k) / Double(n), huelle = sin(f * .pi), quer = huelle * (0.35 * sin(f * l * 1.7 + Double(u)) + 0.12 * sin(f * l * 6 + Double(v)))
      return [50.5 + (p.1 + (q.1 - p.1) * f + quer * (q.0 - p.0) / l) / 111.32, 9.5 + (p.0 + (q.0 - p.0) * f - quer * (q.1 - p.1) / l) / 70.8]
    }
    return a < b ? s : s.reversed()
  }
  for i in 0..<60 {                                                         // die letzten 16 kennt nur Strava, zwei Jahre davor
    let r = runden[[0, 1, 1, 6, 2, 1, 6, 0, 3, 1, 6, 4, 5, 1][i % 14]], nr = "9100\(i)", vor = Double(8 + i * 9 + (i < 44 ? 0 : 365)) * 86400, rausch = Double((i * 7) % 9 - 4) * 0.00002
    let w = zip(r, r.dropFirst()).flatMap { strasse($0, $1) }.map { [$0[0] + rausch, $0[1] + rausch] }
    let km = zip(w, w.dropFirst()).reduce(0) { $0 + hypot(($1.1[0] - $1.0[0]) * 111.32, ($1.1[1] - $1.0[1]) * 70.8) }, n = Int(km / 27 * 3600)
    if i >= 44 { aelter[nr] = Draussen(start: isoText(Date().addingTimeInterval(-vor)), meter: km * 1000); sp.wegeDazu([nr: alsPolyline(w)]); continue }
    var f = Fahrt(id: "sv" + nr, start: isoText(Date().addingTimeInterval(-vor)), name: ["Feierabendrunde", "Zum See", "Große Schleife"][i % 3], p: (0..<n).map { 150 + 30 * sin(Double($0) / 90) }, gain: km * 9, trainer: false, ftp: 210, weight: 75)
    f.dist = (0..<n).map { km * 1000 * Double($0 + 1) / Double(n) }; f.alt = (0..<n).map { 220 + 60 * sin(Double($0) / 700) }; f.src = "strava"
    sp.fahrtSpeichern(f); sp.wegeDazu([nr: alsPolyline(w)])
  }
  sp.draussenDazu(aelter)
}
#endif
#endif
