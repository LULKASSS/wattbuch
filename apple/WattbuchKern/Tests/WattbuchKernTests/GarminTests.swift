/* Garmin und die Auswertung (nur Apple). Alle Werte erfunden; das Netz ist nachgebaut, nie das echte Garmin. */
import Foundation
import Testing
@testable import WattbuchKern

private func d(_ s: String) -> Data { Data(s.utf8) }
private func jwt(_ exp: Double) -> String { "eyJh." + d("{\"exp\":\(Int(exp))}").base64EncodedString().replacingOccurrences(of: "=", with: "") + ".sig" }
private func rad(_ id: String, _ start: String, zeit: Double = 3600, tss: Double = 50) -> FahrtKurz { FahrtKurz(id: id, start: start, name: id, zeit: zeit, km: 30, hm: 100, tss: tss, ftp: 210) }

/* Ein Garmin zum Testen: merkt sich die Anfragen und antwortet nach dem Anfang des Pfads */
private final class Nachbau: @unchecked Sendable {
  private let schloss = NSLock(); private var _an: [(String, String)] = []
  var antworten: [(String, Int, String)] = []
  var anfragen: [(pfad: String, auth: String)] { schloss.withLock { _an.map { (pfad: $0.0, auth: $0.1) } } }
  func netz(_ r: URLRequest) -> (Data, Int) {
    schloss.withLock {
      let pfad = r.url!.path + (r.url!.query.map { "?" + $0 } ?? ""); _an.append((pfad, r.value(forHTTPHeaderField: "Authorization") ?? ""))
      guard let i = antworten.firstIndex(where: { pfad.contains($0.0) }) else { return (Data(), 204) }
      let a = antworten[i]; if a.1 == 401 { antworten.remove(at: i) }   // einmal abgelehnt, danach die nächste Antwort
      return (d(a.2), a.1)
    }
  }
}
private func abruf(_ n: Nachbau, jetzt: Double = 1000) -> GarminAbruf { GarminAbruf(schluessel: " mein-test \n", pause: .zero, uhr: { jetzt }, netz: { n.netz($0) }) }

@Test func garminTagWirdAusAllenQuellenZusammengesetzt() async throws {
  let n = Nachbau(), t = tagAus("2026-12-20")
  n.antworten = [
    ("/token", 200, jwt(1000 + 86400)),
    ("dailysummaries", 200, #"{"data":[{"calendarDate":"2026-12-20","heartRate":{"restingValue":51},"stress":{"avgLevel":-1},"bodyBattery":{"maxValue":88,"minValue":22},"movement":{"steps":{"value":8123}}}]}"#),
    ("dailySleepSummariesByDate", 200, #"[{"calendarDate":"2026-12-20","sleepTimeSeconds":27000,"deepSleepSeconds":5400,"remSleepSeconds":6000,"lightSleepSeconds":15600,"awakeSleepSeconds":900,"sleepStartTimestampLocal":"2026-12-19T23:10:00.0","sleepEndTimestampLocal":1766214000000,"sleepScores":{"overall":{"value":81}}},{"calendarDate":"2026-12-19"}]"#),
    ("/hrv-service/", 200, #"{"hrvSummaries":[{"calendarDate":"2026-12-20","lastNightAvg":62,"baseline":{"balancedLow":55,"balancedUpper":71}}]}"#),
    ("/maxmet/", 500, ""),
    ("/weight-service/", 200, #"{"dailyWeightSummaries":[{"summaryDate":"2026-12-20","latestWeight":{"weight":74200}}]}"#)]
  let g = try #require(try await abruf(n).tage(von: t - 1, bis: t)[t])
  #expect(g.ruhepuls == 51 && g.hrv == 62 && g.hrvTief == 55 && g.hrvHoch == 71 && g.schlafNote == 81)
  #expect(g.stress == nil)                          // −1 heißt: keine Daten
  #expect(g.schlafVon == 23 * 60 + 10 && g.schlafBis == 7 * 60)
  #expect(g.gewicht == 74.2 && g.vo2 == nil)        // die ausgefallene Quelle fehlt nur
  #expect(n.anfragen[0].auth == "ApiKey mein-test" && n.anfragen[1].auth.hasPrefix("Bearer eyJh."))
  #expect(n.anfragen.filter { $0.pfad.contains("/token") }.count == 1)
  #expect(n.anfragen[1].pfad.hasSuffix("startDate=2026-12-19&endDate=2026-12-20"))
}
@Test func garminSchluesselUndGrenzen() async throws {
  let ab = Nachbau(); ab.antworten = [("/token", 403, "")]
  await #expect(throws: GarminFehler.schluessel) { try await abruf(ab).pruefe() }
  let viel = Nachbau(); viel.antworten = [("/token", 200, jwt(90000)), ("dailysummaries", 429, "")]
  await #expect(throws: GarminFehler.zuViel) { try await abruf(viel).tage(von: 1, bis: 2) }
  /* Zugang vorzeitig ungültig: einmal neu tauschen, dann weiter */
  let neu = Nachbau(); neu.antworten = [("/token", 200, jwt(90000)), ("/search/activities", 401, ""), ("/search/activities", 200, "[]")]
  let e = try await abruf(neu).fahrten()
  #expect(e.liste.isEmpty && e.ende && neu.anfragen.filter { $0.pfad.contains("/token") }.count == 2)
  /* läuft er in unter einer Stunde ab, holt der nächste Abruf einen neuen */
  let kurz = Nachbau(); kurz.antworten = [("/token", 200, jwt(2000)), ("/search/activities", 200, "[]")]
  let a = abruf(kurz); _ = try await a.fahrten(); _ = try await a.fahrten()
  #expect(kurz.anfragen.filter { $0.pfad.contains("/token") }.count == 2)
}
@Test func garminFahrtenLesenUndZuordnen() throws {
  let l = GarminLesen.fahrten(d(#"""
  [{"activityId":11,"activityName":"Feierabend","startTimeGMT":"2026-12-10 17:04:00","activityType":{"typeKey":"road_biking"},"duration":3700,"movingDuration":3600.4,"distance":31000,"averageHR":141.6,"avgPower":170,"normPower":189,"max20MinPower":201,"maxAvgPower_20":420,"maxAvgPower_300":240,"aerobicTrainingEffect":3.4,"activityTrainingLoad":122.3,"differenceBodyBattery":-14,"powerTimeInZone_1":600,"powerTimeInZone_6":30,"powerTimeInZone_7":12},
   {"activityId":12,"activityName":"","startTimeGMT":"2026-11-02 08:00:00","activityType":{"typeKey":"gravel_cycling"},"duration":3600,"distance":20000,"hrTimeInZone_2":3600},
   {"activityId":13,"startTimeGMT":"2026-12-11 08:00:00","activityType":{"typeKey":"running"},"duration":1800},
   {"activityName":"ohne Kennung"}]
  """#))
  #expect(l.map(\.id) == ["ga11", "ga12", "ga13"] && l[0].zeit == 3600 && l[0].hr == 142 && l[2].rad == false && l[1].name == "Aktivität")
  #expect(l[0].bestes[0] == 420 && l[0].bestes[4] == 240 && l[0].bestes[7] == nil && l[0].zonen == [600, 0, 0, 0, 0, 42])
  let (zu, alle) = verbinde([rad("r1", "2026-12-10T17:00:00.000Z"), rad("alt", "2026-10-01T10:00:00.000Z")], l, ftp: 230)
  #expect(zu["r1"]?.id == "ga11" && zu["ga12"] != nil && zu["ga13"] == nil)
  #expect(alle.map(\.id) == ["r1", "ga12", "alt"])       // Laufen zählt nicht als Radfahrt
  #expect(alle[1].tss == 50 && alle[1].ftp == 210)       // eine Stunde in Pulszone 2, FTP von damals
  var b = GarminBuch(); b.nimm(fahrten: l); b.nimm(fahrten: [l[0]]); #expect(b.fahrten.count == 3 && b.fahrten[0].id == "ga13")
  #expect(try JSONDecoder().decode(GarminBuch.self, from: JSONEncoder().encode(b)) == b)
}

@Test func kritischeLeistungAusDerKurve() throws {
  /* genau CP 220 W und 16 kJ */
  let k = try #require(kritisch(DAUERN.map { runde(220 + 16000 / Double($0)) }))
  #expect(abs(k.cp - 220) <= 1 && abs(k.wStrich - 16000) <= 300)
  #expect(k.dauer(200) == nil && abs(k.dauer(k.cp + 100)! - k.wStrich / 100) < 0.001)
  #expect(kritisch([nil, nil, nil, 300, 280, nil, nil, nil]) == nil)            // zu wenige Punkte
  #expect(kritisch([200, 200, 200, 200, 200, 200, 200, 200]) == nil)            // flach: keine vollen Versuche
}
@Test func bestesStueckUndReserve() {
  let p = (0..<3900).map { $0 >= 1000 && $0 < 1300 ? 300.0 : 150.0 }
  #expect(bestesStueck(p, 300)?.von == 1000 && bestesStueck(p, 300)?.watt == 300 && bestesStueck(p, 5000) == nil)
  let r = reserveKurve(p, ftp: 240)
  #expect(r[999] == 1 && abs(r[1299] - 0) < 0.001 && r[3899] > 0.9)              // 300 s × 60 W = 18 kJ: leer
}
@Test func formVerlaufRechnetWieForm() {
  let heute = tagAus("2026-12-22"), f = (0..<40).map { i in rad("r\(i)", isoTag(heute - i * 3) + "T12:00:00.000Z", tss: 40 + Double(i)) }
  let v = formVerlauf(f, heute: heute, tage: 90), alt = form(f, heute: heute, tage: 90)
  #expect(abs(v.last!.fitness - alt.fitness) < 0.0001 && abs(v.last!.form - alt.form) < 0.0001 && v.count == 90)
  let s = summe(f, von: heute - 27, bis: heute); #expect(s.n == 10 && s.km == 300)
}
@Test func zonenJeWocheAusWattUndPuls() throws {
  let heute = tagAus("2026-12-22")   // ein Dienstag
  var a = rad("a", "2026-12-21T12:00:00.000Z"); a.zonen = [600, 600, 300, 300, 60, 40]
  a.pulsBild = pulsBild([(100, 60), (120, 600), (150, 300), (180, 120), (40, 5), (250, 5)])
  var b = rad("b", "2026-12-20T12:00:00.000Z"); b.zonen = [100, 0, 0, 0, 0, 0]; b.pulsFertig = [1, 2, 3, 4, 5]
  let w = zonenWochen([a, b], heute: heute, n: 4, stufen: 6) { $0.zonen }
  #expect(w.count == 4 && w[3].sek == a.zonen && w[2].summe == 100 && w[0].summe == 0)
  /* Maximalpuls 200: 100 → erste, 120 → zweite, 150 → dritte, 180 → fünfte; unter 50 % zählt zur ersten */
  #expect(pulsZonen(a, maxPuls: 200) == [65, 600, 300, 0, 125])
  #expect(pulsZonen(a, maxPuls: 180) == [60 + 5, 600, 0, 300, 125])
  #expect(pulsZonen(b, maxPuls: 200) == [1, 2, 3, 4, 5] && pulsZonen(rad("c", "2026-12-20T12:00:00.000Z"), maxPuls: 200).isEmpty)
  a.hrMax = 188; b.hrMax = 231; #expect(maxPuls([a, b]) == 188 && maxPuls([b]) == nil)
  let v = try #require(Verteilung([600, 600, 100, 100, 0, 0])); #expect(abs(v.locker - 6.0 / 7) < 0.001 && v.wort == "Viel Grundlage")
  #expect(Verteilung([0, 0, 0, 0, 0]) == nil && Verteilung([10, 10, 10, 50, 5])?.wort == "Viel Tempo" && Verteilung([1, 1, 1, 0, 3])?.wort == "Viel hart")
  #expect(aufgelaufen([a, b], von: heute - 2, bis: heute) { $0.km } == [30, 60, 60])
}
@Test func pulsAusMessungen() throws {
  #expect(pulsBild(messungen: [(0, 120)], dauer: 600) == nil)
  let b = try #require(pulsBild(messungen: [(0, 120), (60, 140), (120, 140), (500, 130)], dauer: 600))
  #expect(b.reduce(0, +) == 60 + 60 + 120 + 100 && b[140 - PULS_AB] == 180)     // die Lücke zählt nur zwei Minuten
  #expect(pulsBild(messungen: [(0, 120), (10, 120)], dauer: 3600) == nil)        // zu dünn
  /* eine Fahrt ohne Watt bekommt ihre Punkte aus dem Puls, eine mit Punkten behält sie */
  let voll = pulsBild([(130, 3600)]), ohne = mitPuls(rad("a", "2026-12-20T12:00:00.000Z", tss: 0), voll, maxPuls: 200)
  #expect(ohne.hr == 130 && ohne.tss == 50 && mitPuls(rad("b", "2026-12-20T12:00:00.000Z", tss: 80), voll, maxPuls: 200).tss == 80)
}
@Test func naechteAusHealth() throws {
  var kal = Calendar(identifier: .gregorian); kal.timeZone = TimeZone(identifier: "Europe/Berlin")!
  func z(_ s: String) -> Date { datum(s)! }
  let uhr = [SchlafStueck(von: z("2026-12-19T22:10:00.000Z"), bis: z("2026-12-20T00:10:00.000Z"), art: .leicht, quelle: "uhr"), SchlafStueck(von: z("2026-12-20T00:10:00.000Z"), bis: z("2026-12-20T01:10:00.000Z"), art: .tief, quelle: "uhr"),
             SchlafStueck(von: z("2026-12-20T01:10:00.000Z"), bis: z("2026-12-20T01:20:00.000Z"), art: .wach, quelle: "uhr"), SchlafStueck(von: z("2026-12-20T01:20:00.000Z"), bis: z("2026-12-20T04:20:00.000Z"), art: .rem, quelle: "uhr"),
             SchlafStueck(von: z("2026-12-20T04:00:00.000Z"), bis: z("2026-12-20T04:20:00.000Z"), art: .rem, quelle: "uhr")]
  let handy = [SchlafStueck(von: z("2026-12-19T21:30:00.000Z"), bis: z("2026-12-20T06:00:00.000Z"), art: .schlaf, quelle: "handy")]
  let n = naechte(uhr + handy, kal), g = try #require(n[tagAus("2026-12-20")])
  #expect(n.count == 1 && g.schlaf == 6 * 3600 && g.tief == 3600 && g.rem == 3 * 3600 && g.wach == 600)   // die Uhr mit Phasen, nichts doppelt
  #expect(g.schlafVon == 23 * 60 + 10 && g.schlafBis == 5 * 60 + 20)
  #expect(naechte(handy, kal)[tagAus("2026-12-20")]?.schlaf == 8.5 * 3600)
}
@Test func healthFuelltWasGarminFehlt() {
  var b = GarminBuch(), g = GarminTag(); g.hrv = 60; g.ruhepuls = 50; b.tage[10] = g
  var h = GarminTag(); h.hrv = 40; h.ruhepuls = 55; h.schlaf = 25000; h.gewicht = 74
  let m = mische(b, [10: h, 11: h])
  #expect(m.tage[10]?.hrv == 60 && m.tage[10]?.ruhepuls == 50 && m.tage[10]?.schlaf == 25000 && m.tage[10]?.gewicht == 74)
  #expect(m.tage[11]?.hrv == nil && m.tage[11]?.ruhepuls == 55)                 // zwei Arten HRV kommen nie in eine Reihe
  #expect(mische(GarminBuch(), [11: h]).tage[11]?.hrv == 40)
  func f(_ id: String, _ start: String, km: Double) -> GarminFahrt { GarminFahrt(id: id, start: start, name: "Rad", sport: "cycling", rad: true, rolle: false, zeit: 3600, km: km, hm: 0, bestes: [], zonen: [], pulsZonen: []) }
  #expect(ohneDoppelte([f("a", "2026-12-20T10:00:00.000Z", km: 0), f("b", "2026-12-20T10:05:00.000Z", km: 30), f("c", "2026-12-21T10:00:00.000Z", km: 0)]).map(\.id) == ["c", "b"])
  /* Puls von der Uhr kommt an die eigene Fahrt, die keinen hat */
  var y = f("ga1", "2026-12-20T10:00:00.000Z", km: 30); y.hr = 140; y.hrMax = 181; y.wattMax = 812; y.pulsZonen = [0, 600, 2400, 600, 0]
  let v = verbinde([rad("r", "2026-12-20T10:01:00.000Z")], [y], ftp: 200).alle
  #expect(v.count == 1 && v[0].hr == 140 && v[0].spitze == 812 && pulsZonen(v[0], maxPuls: 190)[2] == 2400)
  var alt = GarminBuch(); alt.alleFahrten = true; alt.stand = nil; alt.auffrischen(); #expect(!alt.alleFahrten && alt.weiterAb == 0)
}
@Test func bereitschaftUndAuffaelliges() throws {
  let heute = 20000
  func buch(_ f: (Int, inout GarminTag) -> Void) -> [Int: GarminTag] { var o: [Int: GarminTag] = [:]; for i in 0..<60 { var g = GarminTag(); g.hrv = 60; g.hrvTief = 52; g.hrvHoch = 68; g.ruhepuls = 50; g.schlaf = 27000; g.schlafNote = 80; f(i, &g); o[heute - i] = g }; return o }
  let gut = buch { _, _ in }, schlecht = buch { i, g in if i < 4 { g.hrv = 44; g.ruhepuls = 58; g.schlaf = 18000; g.schlafNote = 41 } }
  let a = try #require(bereitschaft(gut, heute: heute, form: 0)), b = try #require(bereitschaft(schlecht, heute: heute, form: -20))
  #expect(a.wert >= 80 && a.wort == "Bereit" && a.teile.count == 4)
  #expect(b.wert < 50 && b.wort == "Schonen")
  #expect(bereitschaft([:], heute: heute, form: 5) == nil)                       // ohne Nacht keine Zahl
  #expect(auffaellig([], gut, heute: heute).isEmpty)
  let x = auffaellig([], schlecht, heute: heute)
  #expect(x.first?.ziel == .hrv && x.first?.gut == false && x.contains { $0.ziel == .puls })
  /* neue Bestleistung über 5 min */
  let t = tagAus("2026-12-22")
  func k(_ vor: Int, _ w: Double) -> FahrtKurz { var f = rad("k\(vor)", isoTag(t - vor) + "T12:00:00.000Z", tss: 30); f.bestes = [nil, nil, nil, nil, w, nil, nil, nil]; return f }
  let n = auffaellig([k(3, 280), k(30, 260), k(200, 300)], [:], heute: t)
  #expect(n.first?.text == "Stärkste 5 min seit 12 Wochen" && n.first?.wert == "280 W")
  #expect(auffaellig([k(3, 310), k(30, 260), k(200, 300)], [:], heute: t).first?.text == "5 min so stark wie nie")
}
/* Der Weg voraus: Wer nach Plan fährt, dessen Fitness steigt; das Bild einer Fahrt trägt ihre Höhe */
@Test func fitnessNachPlan() {
  let heute = tagAus("2026-12-23"), F = (0..<20).map { rad("f\($0)", isoTag(heute - 1 - $0 * 4) + "T12:00:00.000Z", tss: 45) }
  let s = Saison(art: .ftp, ziel: 220, bis: isoTag(heute + 30), von: isoTag(heute - 7), ftp0: 200, last0: 100, tage: 4, minuten: 60)
  let v = fitnessVoraus(s, F, heute: heute, ftp: 200, tage: 60), jetzt = form(F, heute: heute).fitness
  #expect(v.count == 30 && v.last! > jetzt && zip(v, v.dropFirst()).allSatisfy { abs($1 - $0) < 4 })
  #expect(fitnessVoraus(s, F, heute: heute, ftp: 200, tage: 10).count == 10 && fitnessVoraus(s, F, heute: heute + 40, ftp: 200, tage: 10).isEmpty)
  var r = Fahrt(id: "h", start: "2026-12-20T10:00:00.000Z", name: "Berg", p: [Double](repeating: 200, count: 2400), gain: 100, trainer: true, ftp: 200, weight: 75)
  r.alt = (0..<2400).map { Double($0) / 10 }
  let k = kurz(r).hoehen; #expect(k.count == 24 && k.first! < 6 && k.last! > 233)
}

@Test func garminPaketFuerDenFernseher() throws {
  func f(_ i: Int, rad: Bool = true) -> GarminFahrt { GarminFahrt(id: "ga\(i)", start: isoTag(20800 - i) + "T10:00:00.000Z", name: "Fahrt \(i)", sport: rad ? "road_biking" : "running", rad: rad, rolle: false, zeit: 3600 + Double(i), km: 30.123 + Double(i), hm: 200, hr: 140, watt: 180, bestes: [400, nil, 200], zonen: [1, 2, 3, 4, 5, 6], pulsZonen: [5, 4, 3, 2, 1]) }
  var b = GarminBuch(); for i in 0..<365 { var t = GarminTag(); t.hrv = 50 + Double(i % 17); t.schlaf = 25000 + Double((i * 7919) % 5000); t.ruhepuls = 48 + Double(i % 5); b.tage[20800 - i] = t }
  b.fahrten = (0..<300).map { f($0) } + [f(900, rad: false)]
  let p = GarminPaket(b, ohne: ["ga3"]), d = try #require(p.gepackt())
  #expect(p.fahrten.count == 299 && !p.fahrten.contains { $0.id == "ga3" || !$0.rad })          // ausgeblendet und andere Sportarten bleiben am iPhone
  #expect(GarminPaket(gepackt: d) == p && d.count < 200_000)
  #expect(GarminPaket(b, ohne: ["ga3"]).gepackt() == d)                                         // gleicher Inhalt, gleiche Bytes: nichts geht unnötig hin und her
  #expect(p.buch.tage == b.tage && p.buch.bis == 20800 && p.buch.ab == 20800 - 364)

  /* zu groß für einen Satz: Das Älteste fällt weg, das Neueste bleibt */
  let eng = try #require(p.gepackt(hoechstens: d.count / 3)), k = try #require(GarminPaket(gepackt: eng))
  #expect(eng.count <= d.count / 3 && k.fahrten.first?.id == "ga0" && k.tage[20800] == b.tage[20800] && k.tage.count < 365 && k.fahrten.count < 299)
  #expect(p.gepackt(hoechstens: 10) == nil && GarminPaket(gepackt: Data("kaputt".utf8)) == nil)
  #expect(GarminPaket(gepackt: try #require(GarminPaket().gepackt()))?.leer == true)

  /* Ausgeblendetes: nur Garmin, Apple Health bleibt am iPhone */
  let weg = try #require(GarminPaket.packe(weg: ["ga2", "ga1", "hkgeheim"]))
  #expect(GarminPaket.lies(weg: weg) == ["ga1", "ga2"] && GarminPaket.packe(weg: ["hk1"]) == nil && GarminPaket.lies(weg: Data("x".utf8)).isEmpty)
}
