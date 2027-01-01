/* Die Karte einer Fahrt: dieselben Zahlen wie am Mac (src/kern/karte.ts), dazu was es nur hier gibt: Stravas Polyline und
   welche Runde zu einer Fahrt gehört. Alle Wege sind erfunden. */
import Foundation
import Testing
@testable import WattbuchKern

@Test func karteWieAmMac() {
  func paar(_ p: (x: Double, y: Double)) -> [Double] { [p.x, p.y] }
  let wege: [Any] = alleStrecken().map { st -> [String: Any] in
    let rt = bahn(st), w = weg(rt.line)!, e = einpassung(w, breite: 300, hoehe: 200, rand: 11), t = stueck(w, von: 0.2, bis: 0.63), p = Profil(ele: rt.ele, dist: rt.dist)
    return ["n": w.s.count, "passt": [e.m, e.dx, e.dy], "stellen": [-1, 0, 0.1, 0.37, 0.5, 0.92, 1, 2].map { paar(stelle(w, $0)) }, "stueck": [Double(t.count)] + paar(t[0]) + paar(t[t.count - 1]),
            "hoehe": [0, 0.13, 0.5, 0.77, 1].map { hoeheBei(p, $0) }, "steigung": [0, 0.13, 0.5, 0.77, 1].map { steigungBei(p, $0) }]
  }
  let ohne: [Any] = [weg(nil), weg([]), weg([[50, 10], [50.1, 10]]), weg([[50, 10], [50, 10], [50, 10]])].map { $0 == nil ? NSNull() : "Weg" as Any }
  let hoehe: [[Double]] = (0...200).map { [Double($0) * 50, 100 + 30 * sin(Double($0) / 9)] }, p = profilAus(hoehe, n: 60)!
  let kurz: [Any] = [profilAus(nil), profilAus([[0, 1], [50, 2]])].map { $0 == nil ? NSNull() : "Profil" as Any }
  pruefe("karte", ["wege": wege, "ohne": ohne, "gefahren": [(5.9, 8400.0), (8.38, 8400), (16.8, 8400), (0, 8400), (3, 0)].map { let g = gefahren(km: $0.0, dist: $0.1); return [g.bis, g.runden] },
                   "profil": ["ele": p.ele, "dist": p.dist] as [String: Any], "zuKurz": kurz, "schritt": [(8.4, 6.0), (102, 6), (2.5, 6), (900, 4), (33, 3)].map { kmSchritt($0.0, platz: $0.1) }] as [String: Any], tol: 1e-7)
}
@Test func polylineAusStrava() {
  #expect(ausPolyline("_p~iF~ps|U_ulLnnqC_mqNvxq`@") == [[38.5, -120.2], [40.7, -120.95], [43.252, -126.453]])   // Googles eigenes Beispiel
  #expect(ausPolyline("").isEmpty); #expect(ausPolyline("_p~iF").isEmpty); #expect(ausPolyline("_p~iF~ps|U_ulL").count == 1)   // abgerissen: was da ist, bleibt
}
@Test func welcheRundeWarEs() {
  let st = alleStrecken()[0], b = bahn(st)
  func fahrt(_ meter: Double, _ hoch: (Double) -> Double) -> FahrtDetail {
    var r = Fahrt(id: "r1", start: "2027-01-15T08:00:00.000Z", name: "Erfunden", p: Array(repeating: 150, count: 101), gain: 0, trainer: true, ftp: 200, weight: 75)
    r.dist = (0...100).map { meter * Double($0) / 100 }; r.alt = (0...100).map { hoch(Double($0)) }; return detail(r)
  }
  let weg: [[Double]] = [[50, 10], [50.02, 10], [50.02, 10.03], [50, 10]]
  /* auf der Rolle, zwei Drittel der Strecke: ihre Karte und ihr Profil, das Stück ist kürzer */
  let teil = rundenkarte(fahrt(b.dist * 2 / 3) { _ in 0 }, bahn: b, eigen: nil, draussen: false)
  #expect(teil.weg?.x.count == b.line.count && teil.strecke == st.id && abs(teil.bis - 2.0 / 3) < 0.001); #expect(teil.profil?.dist == b.dist)
  /* draußen zählt der eigene Weg, auch wenn die Fahrt zu einer Strecke gehört; das Profil kommt aus der Fahrt */
  let aussen = rundenkarte(fahrt(9000) { 100 + $0 }, bahn: b, eigen: weg, draussen: true)
  #expect(aussen.weg?.x.count == 4 && aussen.strecke == nil && aussen.bis == 1); #expect(aussen.profil?.dist == 9000)
  /* freie Fahrt: keine Karte, und flach auch kein Profil */
  #expect(rundenkarte(fahrt(9000) { _ in 100 }, bahn: nil, eigen: nil, draussen: false).leer)
}
@Test func wegeAusDerListeUndAbgleich() async throws {
  let linie: [[Double]] = [[50.12345, 10], [50.02, -10.5], [49.9, 10.03001]], p = alsPolyline(linie)
  #expect(ausPolyline(p) == linie)
  let j: [[String: Any]] = [["id": 101, "sport_type": "Ride", "start_date": "2027-05-10T16:00:00Z", "map": ["summary_polyline": p]], ["id": 102, "sport_type": "Run", "start_date": "2027-05-10T16:00:00Z", "map": ["summary_polyline": p]],
                            ["id": 103, "sport_type": "Ride", "start_date": "2027-05-10T16:00:00Z", "map": ["summary_polyline": ""]], ["id": 104, "sport_type": "VirtualRide", "external_id": "wattbuch-1", "start_date": "2027-05-10T16:00:00Z", "map": ["summary_polyline": p]]]
  #expect(wegeAus(j.compactMap(StravaAktivitaet.init)) == ["101": p])            // nur Radfahrten mit Weg, nichts Eigenes
  /* Draußen: dieselben, aber ohne Rolle und Zwift und erst ab fünf Minuten */
  func a(_ id: Int, _ mehr: [String: Any] = [:]) -> [String: Any] { ["id": id, "sport_type": "GravelRide", "start_date": "2024-05-10T16:00:00Z", "moving_time": 1800, "distance": 12345.6, "map": ["summary_polyline": p]].merging(mehr) { _, n in n } }
  let d = draussenAus((j + [a(201), a(202, ["trainer": true]), a(203, ["sport_type": "VirtualRide"]), a(204, ["moving_time": 200]), a(205, ["external_id": "wattbuch-9.tcx"]), a(206, ["map": ["summary_polyline": ""]])]).compactMap(StravaAktivitaet.init))
  #expect(d == ["201": Draussen(start: "2024-05-10T16:00:00Z", meter: 12346)])

  let wolke = Scheinwolke(), o = (0..<2).map { _ in FileManager.default.temporaryDirectory.appendingPathComponent("wb-wege-" + UUID().uuidString, isDirectory: true) }
  defer { for u in o { try? FileManager.default.removeItem(at: u) } }
  let handy = Speicher(ordner: o[0]), tv = Speicher(ordner: o[1])
  #expect(handy.wege() == nil); #expect(!handy.wegeDazu([:])); #expect(handy.wegeDazu(["101": p])); #expect(!handy.wegeDazu(["101": p])); #expect(handy.wegeDazu(["105": "x"]) && handy.wege() == ["101": p, "105": "x"])
  try await Abgleich(ordner: o[0], wolke: wolke).lauf()
  /* Der Fernseher lief noch mit der alten Fassung, als die Wege kamen: Sie hat sie überlesen, ihre Marke steht dahinter.
     Die neue holt einmal von vorn, danach ist Ruhe. */
  let marke = try await wolke.hole(seit: nil).marke!
  try JSONSerialization.data(withJSONObject: ["marke": marke.base64EncodedString(), "datei": [String: String]()] as [String: Any]).write(to: o[1].appendingPathComponent("abgleich.json"))
  #expect(try await Abgleich(ordner: o[1], wolke: wolke).lauf().geholt == ["wege.json"] && tv.wege()?["101"] == p)
  #expect(try await Abgleich(ordner: o[1], wolke: wolke).lauf() == Abgleich.Ergebnis())
  /* die Liste der Draußen-Fahrten bleibt auf diesem Gerät; was am Fernseher gelöscht wurde, weiß auch das iPhone */
  #expect(handy.draussen().isEmpty && handy.draussenDazu(d) && !handy.draussenDazu(d) && handy.draussen() == d)
  #expect(try await Abgleich(ordner: o[0], wolke: wolke).lauf().gesendet.isEmpty)
  #expect(handy.draussenDazu(["7": Draussen(start: "2024-01-01T10:00:00Z", meter: 1)]) && handy.draussen().count == 2 && handy.draussenDazu(d, ganz: true) && handy.draussen() == d)
  #expect(Abgleich.geloeschteFahrten(ordner: o[0]).isEmpty)
  await Abgleich(ordner: o[1], wolke: wolke).loesche("fahrten/sv201.json"); #expect(Abgleich.geloeschteFahrten(ordner: o[1]) == ["sv201"])
  try await Abgleich(ordner: o[1], wolke: wolke).lauf(); try await Abgleich(ordner: o[0], wolke: wolke).lauf()
  #expect(Abgleich.geloeschteFahrten(ordner: o[0]) == ["sv201"])
}
