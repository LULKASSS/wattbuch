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
@Test func bestesStueckReserveUndEntkopplung() {
  let p = (0..<3900).map { $0 >= 1000 && $0 < 1300 ? 300.0 : 150.0 }
  #expect(bestesStueck(p, 300)?.von == 1000 && bestesStueck(p, 300)?.watt == 300 && bestesStueck(p, 5000) == nil)
  let r = reserveKurve(p, ftp: 240)
  #expect(r[999] == 1 && abs(r[1299] - 0) < 0.001 && r[3899] > 0.9)              // 300 s × 60 W = 18 kJ: leer
  let gleich = [Double](repeating: 180, count: 3900)
  #expect(abs(entkopplung(gleich, gleich.map { _ in 140 })!) < 0.001)
  #expect(entkopplung(gleich, (0..<3900).map { $0 < 2100 ? 140 : 154 })! > 8)
  #expect(entkopplung(Array(gleich.prefix(1500)), Array(gleich.prefix(1500))) == nil)
}
@Test func formVerlaufRechnetWieForm() {
  let heute = tagAus("2026-12-22"), f = (0..<40).map { i in rad("r\(i)", isoTag(heute - i * 3) + "T12:00:00.000Z", tss: 40 + Double(i)) }
  let v = formVerlauf(f, heute: heute, tage: 90), alt = form(f, heute: heute, tage: 90)
  #expect(abs(v.last!.fitness - alt.fitness) < 0.0001 && abs(v.last!.form - alt.form) < 0.0001 && v.count == 90)
  let s = summe(f, von: heute - 27, bis: heute); #expect(s.n == 10 && s.km == 300)
}
@Test func zonenWochenUndEffizienz() {
  let heute = tagAus("2026-12-22")   // ein Dienstag
  var a = rad("a", "2026-12-21T12:00:00.000Z"); a.zonen = [600, 600, 300, 300, 60, 40]; a.np = 180; a.hr = 144
  var b = rad("b", "2026-12-20T12:00:00.000Z"); b.zonen = [100, 0, 0, 0, 0, 0]
  let w = zonenWochen([a, b], heute: heute, n: 4)
  #expect(w.count == 4 && w[3].locker == 1200 && w[3].mittel == 600 && w[3].hart == 100 && w[2].locker == 100 && w[0].summe == 0)
  #expect(effizienz(a) == 1.25 && effizienz(b) == nil)
  func e(_ vor: Int, _ np: Double) -> FahrtKurz { var f = rad("e\(vor)", isoTag(heute - vor) + "T12:00:00.000Z"); f.np = np; f.hr = 100; return f }
  #expect(abs(effizienzTrend([e(2, 110), e(9, 110), e(30, 100), e(40, 100)], heute: heute)! - 10) < 0.001)
  #expect(effizienzTrend([e(2, 110), e(30, 100), e(40, 100)], heute: heute) == nil)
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
