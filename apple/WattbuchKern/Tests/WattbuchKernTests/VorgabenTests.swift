/* Die Swift-Fassung muss auf dieselben Zahlen kommen wie src/kern/ (TypeScript). Vorgaben/kern.json entsteht mit
   `npm run vorgaben` aus der TypeScript-Fassung; hier wird dasselbe gerechnet und verglichen. */
import Foundation
import Testing
@testable import WattbuchKern

let M = 84.0, FTP = 250.0

/* Vergleicht zwei JSON-Bäume; Zahlen dürfen um tol abweichen (Sinus und Co. sind nicht auf allen Systemen bitgleich) */
func vergleiche(_ soll: Any, _ ist: Any?, _ pfad: String, tol: Double, _ fehler: inout [String]) {
  if fehler.count > 12 { return }
  switch (soll, ist) {
  case (is NSNull, nil), (is NSNull, is NSNull): return
  case let (a as [String: Any], b as [String: Any]):
    for k in Set(a.keys).union(b.keys).sorted() {
      if let x = a[k] { vergleiche(x, b[k], pfad + "." + k, tol: tol, &fehler) } else { fehler.append("\(pfad).\(k): nur in Swift") }
    }
  case let (a as [Any], b as [Any]):
    if a.count != b.count { fehler.append("\(pfad): \(a.count) Einträge erwartet, \(b.count) bekommen"); return }
    for i in a.indices { vergleiche(a[i], b[i], "\(pfad)[\(i)]", tol: tol, &fehler) }
  case let (a as String, b as String): if a != b { fehler.append("\(pfad): „\(a)“ erwartet, „\(b)“ bekommen") }
  case let (a as NSNumber, b as Bool): if a.boolValue != b { fehler.append("\(pfad): \(a) erwartet, \(b) bekommen") }
  case let (a as NSNumber, b as NSNumber):
    if abs(a.doubleValue - b.doubleValue) > tol * max(1, abs(a.doubleValue)) { fehler.append("\(pfad): \(a) erwartet, \(b) bekommen") }
  default: fehler.append("\(pfad): \(soll) erwartet, \(String(describing: ist)) bekommen")
  }
}
func baum<T: Encodable>(_ x: T) -> Any { try! JSONSerialization.jsonObject(with: JSONEncoder().encode(x), options: .fragmentsAllowed) }
func n(_ x: Double?) -> Any { x.map { $0 as Any } ?? NSNull() }
func vorgaben() -> [String: Any] {
  let url = Bundle.module.url(forResource: "kern", withExtension: "json", subdirectory: "Vorgaben")!
  return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
}
func pruefe(_ teil: String, _ ist: Any, tol: Double = 1e-9) {
  var fehler: [String] = []
  vergleiche(vorgaben()[teil]!, ist, teil, tol: tol, &fehler)
  #expect(fehler.isEmpty, "\(fehler.joined(separator: "\n"))")
}

func alleStrecken() -> [Strecke] {
  let hoehe: [[Double]] = (0...200).map { i in let x = Double(i); return [x * 50, 100 + 30 * sin(x / 9)] }
  var pts: [[Double]] = []
  for i in 0...400 {
    let x = Double(i), lat: Double = 50 + x * 0.0002, lon: Double = 10 + sin(x / 40) * 0.01, h: Double = 200 + 40 * sin(x / 25) + Double(i % 7) * 0.3
    pts.append([lat, lon, h])
  }
  var alle: [Strecke] = GEN_START.map { erzeuge($0.0, seed: $0.1) }
  alle.append(erzeuge(.huegel, seed: 99, km: 12)); alle.append(ausFahrt("Aus Fahrt", hoehe, seed: 5)!); alle.append(try! ausPunkten("Aus Punkten", pts))
  return alle
}

@Test func physik() {
  var v = 0.0, schritte: [Double] = [], tempo: [Double] = []
  for i in 0..<600 { v = schritt(v, 150 + 100 * sin(Double(i) / 30), 5 * sin(Double(i) / 50), M, 0.25); if i % 10 == 0 { schritte.append(v) } }
  for P in stride(from: 50.0, through: 400, by: 50) { for g in stride(from: -8.0, through: 12, by: 2) { tempo.append(tempoBei(P, g, M)) } }
  pruefe("physik", ["schritt": schritte, "tempo": tempo])
}

@Test func streckenEntstehenGleich() {
  pruefe("strecken", alleStrecken().map(baum))
  let tb = testbahn()
  pruefe("testbahn", ["id": tb.id, "dist": tb.dist, "n": tb.ele.count, "line": tb.line] as [String: Any])
}

@Test func fahrtenMitCoachSegmentenUndVersuchen() {
  func fahre(_ st: Strecke, _ rev: Bool) -> [String: Any] {
    let rt = bahn(st, rev: rev)
    let proben = stride(from: 0.0, through: rt.dist, by: 137).map { [eleAt(rt, $0), gradeAt(rt, $0)] }
    let zeitRunde = fahrzeit(rt, 0, rt.dist, grundleistung(FTP), M), basis = grundFuer(FTP, minuten: zeitRunde / 60)
    var co = Coach(rt, ftp: FTP, m: M, basis: basis, oben: basis * 1.3)
    var lauf: [[Double]] = [], ansagen: [[Any]] = [], dist: [Double] = []
    var d = 0.0, el = 0
    while d < rt.dist && el < 20000 {
      let z = co.ziel(d, Double(el))
      if let a = co.ansage(d, Double(el)) { ansagen.append([el, a.kopf, a.text]) }
      if el % 20 == 0 { lauf.append([d, z, co.reserve, co.rest(Double(el))]) }
      co.sekunde(z); d = min(rt.dist, d + tempoBei(z, gradeAt(rt, d), M)); el += 1; dist.append(runde(d * 10) / 10)
    }
    let kurz = dist.enumerated().filter { $0.offset % 2 == 0 }.map { runde($0.element * 0.93 * 10) / 10 }
    let segs = segmente(rt), laeufe = [Lauf(id: "a", start: "2026-01-05T17:00:00.000Z", dist: dist), Lauf(id: "b", start: "2026-01-07T17:00:00.000Z", dist: kurz)]
    return [
      "id": st.id, "rev": rev, "dist": rt.dist, "loop": rt.loop, "proben": proben,
      "anstiege": anstiege(rt).map { ["s": $0.s, "top": $0.top, "over": $0.over, "gain": $0.gain, "len": $0.len, "g": $0.g] },
      "segmente": segs.map { ["id": $0.id, "art": $0.art.rawValue, "von": $0.von, "bis": $0.bis, "len": $0.len, "gain": $0.gain, "g": $0.g] as [String: Any] },
      "zeitRunde": zeitRunde, "basis": basis, "warm": co.warm, "climbs": co.climbs.map { [$0.w, $0.t] }, "lauf": lauf, "ansagen": ansagen, "dauer": el,
      "versuche": segs.map { s in versuche(s, laeufe).map { ["fahrt": $0.fahrt, "start": $0.start, "zeit": $0.zeit] as [String: Any] } },
      "zeiten": segs.map { [n(zeitAuf($0, dist)), n(zeitAuf($0, kurz))] },
    ]
  }
  /* etwas mehr Luft: hier laufen tausende Schritte mit Sinus, Exponent und Rundung auf 5 W hintereinander */
  pruefe("fahrten", alleStrecken().flatMap { [fahre($0, false), fahre($0, true)] }, tol: 1e-6)
}

@Test func kleineRechnungenDesCoachs() {
  pruefe("coach", [
    "grundFuer": [10.0, 30, 45, 60, 75, 90, 150].map { grundFuer(237, minuten: $0) },
    "zielEinfach": [-9, -3, -0.5, 0, 1, 2.4, 3, 8].map { zielEinfach(185, $0) },
    "lage": [[180.0, 200], [190, 200], [200, 200], [210, 200], [211, 200], [0, 0]].map { lage($0[0], $0[1]).rawValue },
    "zone": [100.0, 139, 140, 189, 190, 227, 228, 264, 265, 400].map { zone($0, 250) },
    "w5": [0, 2.4, 2.5, 7.5, 12.49, 187.5, 192.5].map(w5),
  ] as [String: Any])
}

@Test func ftpTestAlsRampe() {
  var r = Rampe(ftp: FTP), p: [Double] = [], verlauf: [[Any]] = []
  var t = 0
  while t < 1500 && !r.fertig {
    let z = r.ziel(Double(t)), watt = z <= 330 ? z + Double(t % 3) - 1 : 180, kad = z <= 330 ? 90.0 : 70
    p.append(watt); let f = r.sekunde(Double(t), watt: watt, kadenz: kad)
    if t % 30 == 0 || f { verlauf.append([t, r.stufe(Double(t)), z, f]) }
    t += 1
  }
  func erg(_ a: [Double]) -> Any { Rampe.ergebnis(a).map { ["ftp": $0.ftp, "best": $0.best] as Any } ?? NSNull() }
  pruefe("rampe", ["start": r.start, "verlauf": verlauf, "n": p.count, "ergebnis": erg(p), "zuKurz": erg(Array(p.prefix(100)))] as [String: Any])
}

@Test func aufnahmeMitAutoPause() {
  var R = Aufnahme(), folgen: [[Any]] = []
  func watt(_ i: Int) -> Double { i < 30 ? 150 : i < 40 ? 0 : i < 43 ? 20 : i < 60 ? 160 : i < 63 ? 2 : i < 90 ? 170 : 0 }
  for i in 0..<110 {
    let p = watt(i)
    if R.pause { if R.warte(p) != nil { folgen.append([i, "weiter", R.n]) }; continue }
    if case let .pause(k) = R.sekunde(Sekunde(p: p, hr: 130, cad: 85, spd: 30, dist: Double(i) * 8, alt: 100)) { folgen.append([i, "pause", k]) }
  }
  R.vonHand(true)
  pruefe("aufnahme", ["folgen": folgen, "n": R.n, "p": R.p, "hand": [R.pause, R.auto, R.warte(200) == nil]] as [String: Any])
}

@Test func startBeimTritt() {
  var t = TrittStart(), ab = CountAbbruch(), los: [Int] = [], abbruch: [Int] = []
  func watt(_ i: Int) -> Double { i < 20 ? 0 : i < 35 ? 60 : i < 45 ? 20 : i < 90 ? 120 : i < 200 ? 0 : 150 }
  for i in 0..<300 {
    let kad = i >= 45 && i < 60 ? 30.0 : 80
    if t.tritt(watt(i), i % 2 == 1 ? kad : (i >= 45 && i < 60 ? kad : nil), 0.1) { los.append(i); if los.count == 1 { t.entschaerfen() } }
    if ab.pruefe(i % 40 < 12 ? 4 : 50, 0.1) { abbruch.append(i) }
  }
  pruefe("start", ["los": los, "abbruch": Array(abbruch.prefix(12))])
}

@Test func rivaleOrtUndZeit() {
  var dist: [Double] = [], s = 0.0
  for i in 0..<400 { s += i > 100 && i < 130 ? 0 : 6 + 3 * sin(Double(i) / 17); dist.append(runde(s * 10) / 10) }
  let r = Rivale(start: "2026-01-05T17:00:00.000Z", dist: dist)
  pruefe("rivale", [
    "dist": dist, "dauer": r.dauer, "ort": [-1, 0, 0.5, 1, 99.25, 110, 250.75, 399.5, 400, 900].map(r.ort),
    "wann": [-5, 0, 3, 500, 700.5, 1500, s - 1, s, s + 50].map(r.wann), "wannSeg": [0, 3, 700.5, s - 2, s + 2, s + 50].map { n(wann(dist, $0)) },
  ] as [String: Any])
}

@Test func zeitenAlsText() {
  pruefe("format", [0, 59, 60, 61.4, 599.5, 3599, 3600, 4280, 36000, -5].map { zeit($0) })
  #expect(fmt(1234.56, 1) == "1.234,6"); #expect(fmt(7) == "7"); #expect(fmt(0.04, 1) == "0,0"); #expect(fmt(12.05, 2) == "12,05")
}

@Test func kennzahlenUndFormWieAmMac() {
  /* dieselben erfundenen Fahrten wie in scripts/vorgaben.ts */
  let p: [Double] = (0..<2700).map { (i: Int) -> Double in
    let welle: Double = 60 * sin(Double(i) / 47), stufe: Double = Double(i % 13) * 3, berg: Double = i > 1200 && i < 1500 ? 80 : 0
    return runde(160 + welle + stufe + berg)
  }
  var r = Fahrt(id: "k1", start: "2027-01-10T12:00:00.000Z", name: "Erfunden", p: p, gain: 42, trainer: true, ftp: 230, weight: 75)
  r.dist = p.indices.map { (i: Int) -> Double in runde(Double(i) * 7.3 * 10) / 10 }
  r.alt = p.indices.map { (i: Int) -> Double? in let h: Double = 120 + 20 * sin(Double(i) / 300); return runde(h * 10) / 10 }
  r.hr = p.indices.map { (i: Int) -> Double in i % 50 == 0 ? 0 : Double(120 + i % 30) }
  r.cad = p.map { _ in 88 }
  var ohne = r; ohne.ftp = 0
  var geschaetzt = Fahrt(id: "s", start: r.start, name: "", p: [], gain: 0, trainer: false, ftp: 200, weight: 75); geschaetzt.noW = true; geschaetzt.estW = 150; geschaetzt.dur = 3600
  let d = detail(r, ftpJetzt: 200)
  var det: [String: Any] = ["id": d.id, "start": d.start, "name": d.name, "geschaetzt": d.geschaetzt]
  det["dauer"] = d.dauer; det["km"] = d.km; det["hm"] = d.hm; det["ftp"] = d.ftp; det["tss"] = d.tss
  det["avgW"] = n(d.avgW); det["np"] = n(d.np); det["anteil"] = n(d.anteil); det["kj"] = n(d.kj); det["maxW"] = n(d.maxW)
  det["b5"] = n(d.b5); det["b60"] = n(d.b60); det["b300"] = n(d.b300); det["b1200"] = n(d.b1200)
  det["hr"] = n(d.hr); det["hrMax"] = n(d.hrMax); det["cad"] = n(d.cad); det["kmh"] = n(d.kmh)
  det["kurve"] = d.kurve.count; det["hoehe"] = d.hoehe!.count; det["kurve0"] = Array(d.kurve.prefix(5)); det["hoehe9"] = d.hoehe![9]
  let nps: [Double] = [gewichtet(p), gewichtet(Array(p.prefix(20))), gewichtet([])]
  let beste: [Any] = [5, 60, 300, 1200, 5000].map { n(besterSchnitt(p, $0)) }
  let pkt: [Double] = [punkte(r, ftpJetzt: 200), punkte(ohne, ftpJetzt: 210), punkte(geschaetzt, ftpJetzt: 200)]
  let kz: [String: Any] = ["np": nps, "best": beste, "punkte": pkt, "detail": det]
  pruefe("kennzahl", kz)

  var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
  let heute = tagNr("2027-02-18T12:00:00.000Z", utc)
  let fahrten = (0..<60).map { i -> FahrtKurz in
    let tag = heute - 150 + i * 2 + (i % 5 == 0 ? 1 : 0) + (i > 40 ? 30 : 0), iso = String(isoText(Date(timeIntervalSince1970: Double(tag) * 86400)).prefix(10)) + "T12:00:00.000Z"
    return FahrtKurz(id: "f\(i)", start: iso, name: "F\(i)", zeit: Double(1800 + i * 40), km: Double(12 + (i * 7) % 31), hm: Double((i * 37) % 400), avgW: Double(150 + i), tss: Double(30 + (i * 11) % 70), b20: i % 3 == 0 ? Double(180 + (i * 5) % 60) : nil, ftpTest: i == 30 ? 205 : nil, ftp: Double(195 + i / 20 * 5))
  }
  let f = form(fahrten, heute: heute, tage: 30, utc)
  let wochenIst: [[Double]] = [0, 7, 21, 63].map { w -> [Double] in let x = wocheIst(fahrten, mo: montag(heute) - w, utc); return [x.punkte, x.km, Double(x.tage)] }
  let bw: [[Any]] = bestwerte(fahrten).map { b -> [Any] in [b.name, b.wert, b.art.rawValue, b.start] }
  let worte: [String] = [8.0, 0, -12, -40].map { formWort($0) }
  let fo: [String: Any] = ["form": [f.fitness, f.ermuedung, f.form], "verlauf": f.verlauf, "wort": worte, "serie": [serie(fahrten, heute: heute, utc), serie(fahrten, heute: heute - 60, utc)], "woche": wochenIst, "beste": bw]
  pruefe("form", fo)

  /* Saison: dieselben Fahrten, dieselben Ziele wie in scripts/vorgaben.ts */
  let F = fahrten, von = "2027-02-01"
  let basis = Saison(art: .ftp, ziel: 230, bis: "2027-04-11", von: von, ftp0: 200, last0: gewohnt(F, heute: tagAus(von), utc))
  var eigen = basis; eigen.tage = 4; eigen.minuten = 50
  var tour = basis; tour.art = .tour; tour.ziel = 120; tour.bis = "2027-03-07"
  var kurz = basis; kurz.bis = "2027-02-20"; kurz.tage = 6; kurz.minuten = 30
  var leicht = basis; leicht.ziel = 190
  let alle = [basis, eigen, tour, kurz], tage = [-9, -3, 0, 1, 2, 3, 5, 9, 16, 30, 52, 60]
  var sa: [String: Any] = ["gewohnt": basis.last0]
  sa["wochen"] = alle.map { s -> [[Any]] in wochen(s).map { w -> [Any] in [w.nr, w.mo, w.soll, w.art.rawValue] } }
  sa["plan"] = alle.map { s -> [[Any]] in tage.map { d -> [Any] in
    let p = tagesplan(s, F, heute: heute + d, ftp: 205, mitTest: true, utc)
    return [p.art.rawValue, p.watt, p.minuten, p.soll, p.ist, p.fahrtenSoll, p.fahrtenIst, p.erledigt, p.vorbei, p.woche.nr, p.wochen, p.grund.text, p.art.bringt, p.art.gefuehl]
  } }
  sa["tage"] = alle.map { s -> [[Any]] in planTage(s, F, heute: heute, ftp: 205, von: montag(heute) - 7, bis: montag(heute) + 27, mitTest: true, utc).map { t -> [Any] in
    let e = einheit(t, ftp: 205).map { [$0.einrollen, $0.von, $0.watt, $0.oben, $0.punkte] as [Any] } ?? []
    return [t.tag, t.heute, t.gefahren, t.art.rawValue, t.minuten, t.watt, t.km, t.grund.map { $0.rawValue as Any } ?? NSNull()] + e
  } }
  let sch: [[Double]] = [[200, 30, 4, 60, 8], [200, 60, 2, 30, 8], [250, 10, 6, 90, 30], [200, 40, 3, 45, 0]]
  sa["schaetzung"] = sch.map { x -> Double in schaetzeFtp(x[0], fitness: x[1], tage: x[2], minuten: x[3], wochenBis: x[4]) }
  let stu: [[Double]] = [[200, 30, 210, 8], [200, 30, 200, 8], [200, 30, 300, 8], [220, 55, 228, 12]]
  sa["stunden"] = stu.map { x -> Any in n(stundenFuer(x[0], fitness: x[1], zielFtp: x[2], wochenBis: x[3])) }
  let fs = [fortschritt(basis, F, ftp: 212, utc), fortschritt(tour, F, ftp: 205, utc), fortschritt(leicht, F, ftp: 205, utc)]
  sa["fortschritt"] = fs.map { x -> [Double] in [x.anteil, x.jetzt] }
  sa["meilensteine"] = meilensteine(F, hoechstens: 40).map { m -> [String] in [m.start, m.text] }
  sa["hinweis"] = [n(ftpHinweis(F, heute: heute, ftp: 205, utc)), n(ftpHinweis(F, heute: heute, ftp: 240, utc)), n(ftpHinweis(F, heute: heute, ftp: 150, seit: "2027-02-10T00:00:00.000Z", utc)), n(ftpHinweis(F, heute: heute - 50, ftp: 190, utc))]
  sa["ftp"] = ftpVerlauf(F, ftpJetzt: 210, jetzt: "2027-02-18T12:00:00.000Z").map { x -> [Any] in [x.start, x.ftp] }
  sa["zeit"] = ZeitArt.allCases.map { a -> [[Any]] in zeitraeume(F, a, heute: heute, n: a == .jahr ? 3 : 15, utc).map { z -> [Any] in [z.name, z.kurz, z.von, z.bis, z.km, z.sek, z.hm, z.n] } }
  pruefe("saison", sa)
}

@Test func zonenUndLeistungUeberDerStrecke() {
  #expect(zonen([100, 100, 150, 170, 200, 230, 300], ftp: 200) == [2, 0, 2, 1, 1, 1])
  /* 10 m je Sekunde über 1 km, die zweite Hälfte doppelt so stark; danach kam die Fahrt nicht mehr */
  let p: [Double] = (0..<100).map { $0 < 50 ? 100 : 200 }, dist: [Double] = (0..<100).map { Double($0) * 10 }
  let u = ueberStrecke(p, dist, laenge: 2000, n: 20)
  #expect(u.count == 20); #expect(u[0] == 100); #expect(u[4] == 100); #expect(u[5] == 200); #expect(u[9] == 200); #expect(u[10] == nil); #expect(u[19] == nil)
}

@Test func coachNachGeschmack() {
  /* keine Wechsel, wenn alle Arten abgewählt sind; nur Antritte, wenn nur die bleiben; „oft“ bringt mehr Stücke */
  #expect(Wechsel(wurf: 7, ab: 120, dauer: 3600, ohne: ["antritt", "tempo", "treppe"]).stuecke.isEmpty)
  let nur = Wechsel(wurf: 7, ab: 120, dauer: 3600, ohne: ["tempo", "treppe"]).stuecke
  #expect(!nur.isEmpty); #expect(nur.allSatisfy { $0.art == .antritt || $0.art == .locker })
  #expect(Wechsel(wurf: 7, ab: 120, dauer: 3600, oft: true).stuecke.count > Wechsel(wurf: 7, ab: 120, dauer: 3600).stuecke.count)
  /* Werte mit den neuen Feldern kommen heil durch die Datei, alte Dateien ohne sie auch */
  var w = Werte(); w.coachMal = 1.1; w.wechsel = 2; w.wechselOhne = ["treppe"]; w.endspurt = false
  let zurueck = try! JSONDecoder().decode(Werte.self, from: JSONEncoder().encode(w))
  #expect(zurueck == w)
  #expect(try! JSONDecoder().decode(Werte.self, from: Data("{\"ftp\":210}".utf8)).wechsel == nil)
}
