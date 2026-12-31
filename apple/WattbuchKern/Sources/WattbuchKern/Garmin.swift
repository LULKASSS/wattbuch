/* Garmin Connect über die persönliche Schnittstelle (Garmin Connect Personal API, seit Oktober 2026): Der Nutzer legt sich
   unter connect.garmin.com einen Schlüssel für seine eigenen Daten an, die App tauscht ihn gegen einen Zugang für 24 h
   und liest damit. Beschreibung: developer.garmin.com/gc-developer-program/personal/swagger-docs/.
   Hier: die Datenform, das Lesen der Antworten (nachsichtig: fehlende Felder bleiben leer) und der Abruf. Das Netz kommt
   von außen herein, damit die Tests nie mit dem echten Garmin reden. */
import Foundation

/* Ein Tag, wie Garmin ihn sieht. Schlaf und HRV gehören zu dem Tag, an dem man aufwacht. */
public struct GarminTag: Codable, Sendable, Equatable {
  public var ruhepuls: Double?
  public var hrv: Double?, hrvTief: Double?, hrvHoch: Double?          // Nachtmittel in ms und der ausgeglichene Bereich
  public var schlaf: Double?, tief: Double?, rem: Double?, leicht: Double?, wach: Double?   // Sekunden
  public var schlafNote: Double?, schlafVon: Double?, schlafBis: Double?   // Note 0–100; Uhrzeit in Minuten ab Mitternacht
  public var bbHoch: Double?, bbTief: Double?                          // Body Battery
  public var stress: Double?, schritte: Double?, atem: Double?, aktivKcal: Double?
  public var vo2: Double?, gewicht: Double?
  public init() {}
  /* Neues über Altes legen; was in der neuen Antwort fehlt, bleibt stehen */
  public mutating func nimm(_ n: GarminTag) {
    func f(_ k: WritableKeyPath<GarminTag, Double?>) { if let x = n[keyPath: k] { self[keyPath: k] = x } }
    [\.ruhepuls, \.hrv, \.hrvTief, \.hrvHoch, \.schlaf, \.tief, \.rem, \.leicht, \.wach, \.schlafNote, \.schlafVon, \.schlafBis,
     \.bbHoch, \.bbTief, \.stress, \.schritte, \.atem, \.aktivKcal, \.vo2, \.gewicht].forEach(f)
  }
}
/* Eine Aktivität aus Garmin, die Zusammenfassung ohne Sekundenwerte */
public struct GarminFahrt: Codable, Sendable, Equatable, Identifiable {
  public var id: String, start: String, name: String, sport: String
  public var rad: Bool, rolle: Bool
  public var zeit: Double, km: Double, hm: Double
  public var hr: Double?, hrMax: Double?, watt: Double?, wattMax: Double?, np: Double?, kadenz: Double?, kcal: Double?
  public var last: Double?, te: Double?, teAnaerob: Double?, wirkung: String?   // Trainingslast und Trainingseffekt
  public var bb: Double?, vo2: Double?, links: Double?                        // Body Battery ±, Anteil des linken Beins in Prozent
  public var b20: Double?, bestes: [Double?], zonen: [Double], pulsZonen: [Double]
  public init(id: String, start: String, name: String, sport: String, rad: Bool, rolle: Bool, zeit: Double, km: Double, hm: Double, hr: Double? = nil, hrMax: Double? = nil, watt: Double? = nil, wattMax: Double? = nil, np: Double? = nil, kadenz: Double? = nil, kcal: Double? = nil, last: Double? = nil, te: Double? = nil, teAnaerob: Double? = nil, wirkung: String? = nil, bb: Double? = nil, vo2: Double? = nil, links: Double? = nil, b20: Double? = nil, bestes: [Double?], zonen: [Double], pulsZonen: [Double]) {
    self.id = id; self.start = start; self.name = name; self.sport = sport; self.rad = rad; self.rolle = rolle; self.zeit = zeit; self.km = km; self.hm = hm; self.hr = hr; self.hrMax = hrMax; self.watt = watt; self.wattMax = wattMax; self.np = np; self.kadenz = kadenz; self.kcal = kcal; self.last = last; self.te = te; self.teAnaerob = teAnaerob; self.wirkung = wirkung; self.bb = bb; self.vo2 = vo2; self.links = links; self.b20 = b20; self.bestes = bestes; self.zonen = zonen; self.pulsZonen = pulsZonen
  }
}
public struct GarminBuch: Codable, Sendable, Equatable {
  public var tage: [Int: GarminTag] = [:]
  public var fahrten: [GarminFahrt] = []
  public var ab: Int?                // so weit zurück sind die Tage schon geholt
  public var bis: Int?               // und bis zu diesem Tag
  public var alleFahrten = false     // die Liste der Aktivitäten ist einmal ganz durch
  public var weiterAb: Int?          // sonst: ab dieser Stelle der Liste geht es weiter
  public var stand: Int?             // was beim Holen gelesen wurde; kommt ein Feld dazu, geht die Liste noch einmal durch
  public static let jetzt = 2
  public init() { stand = Self.jetzt }
  /* Aus einer älteren Fassung: alles behalten, die Aktivitäten aber noch einmal von vorn lesen */
  public mutating func auffrischen() { if stand != Self.jetzt { stand = Self.jetzt; alleFahrten = false; weiterAb = 0 } }
  public mutating func nimm(tage neu: [Int: GarminTag]) { for (t, g) in neu { tage[t, default: GarminTag()].nimm(g) } }
  public mutating func nimm(fahrten neu: [GarminFahrt]) {
    let ids = Set(neu.map(\.id)); fahrten = (fahrten.filter { !ids.contains($0.id) } + neu).sorted { $0.start > $1.start }
  }
}

/* ---------- Antworten lesen ---------- */
private typealias J = [String: Any]
private func z(_ x: Any?) -> Double? { (x as? NSNumber)?.doubleValue }
private func plus(_ x: Any?) -> Double? { z(x).flatMap { $0 > 0 ? $0 : nil } }
private func t(_ x: Any?) -> Int? { (x as? String).flatMap { $0.count >= 10 ? tagAus($0) : nil }.flatMap { $0 > 0 ? $0 : nil } }
/* Ortszeit als Minuten ab Mitternacht; Garmin gibt sie als Millisekunden oder als Text ohne Zeitzone */
private func minuten(_ x: Any?) -> Double? {
  if let ms = z(x) { return (ms / 60000).truncatingRemainder(dividingBy: 1440).rounded(.down) }
  guard let s = x as? String, let i = s.firstIndex(where: { $0 == "T" || $0 == " " }) else { return nil }
  let u = s[s.index(after: i)...].split(separator: ":").prefix(2).compactMap { Double($0) }
  return u.count == 2 ? u[0] * 60 + u[1] : nil
}
public enum GarminLesen {
  static func json(_ d: Data) -> Any? { d.isEmpty ? nil : try? JSONSerialization.jsonObject(with: d) }

  public static func tage(_ d: Data) -> [Int: GarminTag] {
    var out: [Int: GarminTag] = [:]
    for e in (json(d) as? J)?["data"] as? [J] ?? [] {
      guard let tag = t(e["calendarDate"]) else { continue }
      var g = GarminTag(); let b = e["bodyBattery"] as? J
      g.ruhepuls = plus((e["heartRate"] as? J)?["restingValue"]); g.stress = plus((e["stress"] as? J)?["avgLevel"])   // −1 und −2 heißen: zu wenig Daten
      g.bbHoch = plus(b?["maxValue"]); g.bbTief = plus(b?["minValue"])
      g.schritte = plus(((e["movement"] as? J)?["steps"] as? J)?["value"]); g.atem = plus((e["respiration"] as? J)?["avgValue"])
      g.aktivKcal = plus((e["calories"] as? J)?["burnedActive"]); out[tag] = g
    }
    return out
  }
  public static func schlaf(_ d: Data) -> [Int: GarminTag] {
    var out: [Int: GarminTag] = [:]
    for e in json(d) as? [J] ?? [] {
      guard let tag = t(e["calendarDate"]), let s = plus(e["sleepTimeSeconds"]) else { continue }
      var g = GarminTag(); g.schlaf = s
      g.tief = z(e["deepSleepSeconds"]); g.rem = z(e["remSleepSeconds"]); g.leicht = z(e["lightSleepSeconds"]); g.wach = z(e["awakeSleepSeconds"])
      let n = e["sleepScores"] as? J; g.schlafNote = plus((n?["overall"] as? J)?["value"])
      g.schlafVon = minuten(e["sleepStartTimestampLocal"]); g.schlafBis = minuten(e["sleepEndTimestampLocal"]); out[tag] = g
    }
    return out
  }
  public static func hrv(_ d: Data) -> [Int: GarminTag] {
    var out: [Int: GarminTag] = [:]
    for e in (json(d) as? J)?["hrvSummaries"] as? [J] ?? [] {
      guard let tag = t(e["calendarDate"]), let h = plus(e["lastNightAvg"]) else { continue }
      var g = GarminTag(); let b = e["baseline"] as? J
      g.hrv = h; g.hrvTief = plus(b?["balancedLow"]); g.hrvHoch = plus(b?["balancedUpper"]); out[tag] = g
    }
    return out
  }
  /* VO2max: die fürs Rad geht vor */
  public static func vo2(_ d: Data) -> [Int: GarminTag] {
    var out: [Int: GarminTag] = [:]
    for e in json(d) as? [J] ?? [] {
      guard let v = [e["cycling"], e["generic"]].lazy.compactMap({ $0 as? J }).first(where: { z($0["vo2MaxPreciseValue"]) ?? z($0["vo2MaxValue"]) != nil }), let tag = t(v["calendarDate"]) else { continue }
      var g = GarminTag(); g.vo2 = plus(v["vo2MaxPreciseValue"]) ?? plus(v["vo2MaxValue"]); out[tag] = g
    }
    return out
  }
  public static func gewicht(_ d: Data) -> [Int: GarminTag] {
    var out: [Int: GarminTag] = [:]
    for e in (json(d) as? J)?["dailyWeightSummaries"] as? [J] ?? [] {
      guard let tag = t(e["summaryDate"]), let w = plus((e["latestWeight"] as? J)?["weight"]) else { continue }
      var g = GarminTag(); g.gewicht = w > 500 ? w / 1000 : w; out[tag] = g   // laut Beschreibung Kilogramm, Garmins eigene Seiten rechnen in Gramm
    }
    return out
  }

  private static let rollen: Set<String> = ["indoor_cycling", "virtual_ride"]
  private static let raeder: Set<String> = ["cycling", "road_biking", "mountain_biking", "gravel_cycling", "indoor_cycling", "virtual_ride", "cyclocross", "track_cycling", "recumbent_cycling",
                                            "downhill_biking", "e_bike_fitness", "e_bike_mountain", "bmx", "hand_cycling", "indoor_hand_cycling", "enduro_mtb"]
  public static func fahrten(_ d: Data) -> [GarminFahrt] {
    (json(d) as? [J] ?? []).compactMap { e in
      guard let id = (e["activityId"] as? NSNumber)?.stringValue, let gmt = e["startTimeGMT"] as? String, let dauer = plus(e["duration"]) else { return nil }
      /* „2026-12-20 09:12:33“ in Weltzeit */
      guard let start = datum(String(gmt.prefix(19)).replacingOccurrences(of: " ", with: "T") + "Z") else { return nil }
      let sport = (e["activityType"] as? J)?["typeKey"] as? String ?? "", name = (e["activityName"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Aktivität"
      let pz = (1...7).map { z(e["powerTimeInZone_\($0)"]) ?? 0 }, hz = (1...5).map { z(e["hrTimeInZone_\($0)"]) ?? 0 }
      return GarminFahrt(id: "ga" + id, start: isoText(start), name: name, sport: sport, rad: raeder.contains(sport), rolle: rollen.contains(sport),
        zeit: runde(plus(e["movingDuration"]) ?? dauer), km: (z(e["distance"]) ?? 0) / 1000, hm: runde(z(e["elevationGain"]) ?? 0),
        hr: plus(e["averageHR"]).map(runde), hrMax: plus(e["maxHR"]).map(runde), watt: plus(e["avgPower"]).map(runde), wattMax: plus(e["maxPower"]).map(runde), np: plus(e["normPower"]).map(runde),
        kadenz: plus(e["averageBikingCadenceInRevPerMinute"]).map(runde), kcal: plus(e["calories"]).map(runde),
        last: plus(e["activityTrainingLoad"]).map(runde), te: plus(e["aerobicTrainingEffect"]), teAnaerob: plus(e["anaerobicTrainingEffect"]), wirkung: e["trainingEffectLabel"] as? String,
        bb: z(e["differenceBodyBattery"]), vo2: plus(e["vO2MaxValue"]), links: plus(e["avgLeftBalance"]) ?? plus(e["leftBalance"]),
        b20: (plus(e["maxAvgPower_1200"]) ?? plus(e["max20MinPower"])).map(runde),
        /* Garmin nennt 10, 20 und 30 s, nicht 15: Die 20 s sind ein sicherer Wert nach unten */
        bestes: DAUERN.map { plus(e["maxAvgPower_\($0 == 15 ? 20 : $0)"]).map(runde) },
        zonen: pz.reduce(0, +) > 0 ? [pz[0], pz[1], pz[2], pz[3], pz[4], pz[5] + pz[6]] : [], pulsZonen: hz.reduce(0, +) > 0 ? hz : [])
    }
  }
}

/* ---------- Zusammenführen mit den eigenen Fahrten ---------- */
/* Zu jeder eigenen Fahrt die passende aus Garmin (Beginn höchstens zehn Minuten auseinander oder zur Hälfte überdeckt).
   Radfahrten, die es nur bei Garmin gibt, kommen als eigene Zeilen dazu: für Listen und Auswertung an iPhone und Apple TV,
   nie in den Speicher. Der Fernseher bekommt sie als GarminPaket. Die FTP dazu ist die, die damals galt. */
public func verbinde(_ eigene: [FahrtKurz], _ garmin: [GarminFahrt], ftp: Double) -> (zu: [String: GarminFahrt], alle: [FahrtKurz]) {
  let mein = eigene.compactMap { f in datum(f.start).map { (f, $0.timeIntervalSince1970) } }.sorted { $0.1 < $1.1 }
  var zu: [String: GarminFahrt] = [:], alle = eigene
  for g in garmin where g.rad {
    guard let a = datum(g.start)?.timeIntervalSince1970 else { continue }
    let treffer = mein.first { f, b in
      if zu[f.id] != nil { return false }
      let ueber = min(a + g.zeit, b + f.zeit) - max(a, b)
      return abs(a - b) <= 600 || ueber > min(g.zeit, f.zeit) * 0.5
    }
    if let treffer {
      zu[treffer.0.id] = g
      /* was der eigenen Fahrt fehlt, kommt dazu: der Puls (am Apple TV misst ihn oft nur die Uhr) */
      if let i = alle.firstIndex(where: { $0.id == treffer.0.id }) {
        alle[i].hr = alle[i].hr ?? g.hr; alle[i].hrMax = alle[i].hrMax ?? g.hrMax; if alle[i].pulsBild.isEmpty && alle[i].pulsFertig.isEmpty { alle[i].pulsFertig = g.pulsZonen }
        alle[i].spitze = alle[i].spitze ?? g.wattMax
      }
      continue
    }
    if g.zeit < 300 { continue }
    let gilt = mein.last { $0.1 <= a }?.0.ftp ?? mein.first?.0.ftp ?? ftp
    alle.append(kurz(g, ftp: gilt)); zu[g.id] = g
  }
  alle.sort { $0.start > $1.start }
  return (zu, alle)
}
/* Punkte je Stunde in den fünf Pulszonen, für Fahrten ohne Leistungsmessung (grobe Übersetzung in Punkte an der FTP) */
let PULSPUNKTE = [30.0, 50, 70, 95, 120]
public func kurz(_ g: GarminFahrt, ftp: Double) -> FahrtKurz {
  let n = g.np ?? g.watt, tss = n.map { g.zeit * $0 * $0 / (ftp * ftp) / 36 } ?? zip(g.pulsZonen, PULSPUNKTE).reduce(0) { $0 + $1.0 / 3600 * $1.1 }
  var k = FahrtKurz(id: g.id, start: g.start, name: g.name, zeit: g.zeit, km: g.km, hm: g.hm, avgW: g.watt, tss: runde(tss), b20: g.b20, ftp: ftp, rolle: g.rolle)
  k.np = g.np; k.hr = g.hr; k.hrMax = g.hrMax; k.spitze = g.wattMax; k.pulsFertig = g.pulsZonen; k.bestes = g.bestes; k.zonen = g.zonen; k.tag = tagNr(g.start); return k
}

/* ---------- Abruf ---------- */
public enum GarminFehler: Error, Equatable { case schluessel, zuViel, antwort(Int) }
public typealias Netz = @Sendable (URLRequest) async throws -> (Data, Int)

public actor GarminAbruf {
  public static let basis = "https://personal.connectapi.garmin.com"
  public static let schluesselSeite = URL(string: "https://connect.garmin.com/app/settings/personalApiToken")!
  public static let spanne = 28   // Tage je Abruf; Garmin erlaubt beim Schlaf höchstens 31
  private let schluessel: String, netz: Netz, uhr: @Sendable () -> Double, pause: Duration
  private var zugang: (text: String, bis: Double)?

  public init(schluessel: String, pause: Duration = .milliseconds(250), uhr: @escaping @Sendable () -> Double = { Date().timeIntervalSince1970 }, netz: @escaping Netz) {
    self.schluessel = schluessel.trimmingCharacters(in: .whitespacesAndNewlines); self.pause = pause; self.uhr = uhr; self.netz = netz
  }
  /* Schlüssel gegen Zugang tauschen; er gilt 24 h, eine Stunde vorher gibt es einen neuen */
  private func hole(neu: Bool = false) async throws -> String {
    if !neu, let z = zugang, z.bis - uhr() > 3600 { return z.text }
    var r = URLRequest(url: URL(string: GarminAbruf.basis + "/personalapitoken-service/personal-api/personal-api-key/token")!, timeoutInterval: 30)
    r.httpMethod = "POST"; r.setValue("ApiKey " + schluessel, forHTTPHeaderField: "Authorization"); r.setValue("*/*", forHTTPHeaderField: "Accept")
    let (d, c) = try await netz(r)
    if c == 429 { throw GarminFehler.zuViel }
    if [400, 401, 403, 404].contains(c) { throw GarminFehler.schluessel }
    guard (200..<300).contains(c) else { throw GarminFehler.antwort(c) }
    /* Die Antwort ist der Zugang selbst (JWT); wann er endet, steht darin */
    let t = String(decoding: d, as: UTF8.self).trimmingCharacters(in: CharacterSet(charactersIn: "\" \n\r\t"))
    let teile = t.split(separator: "."); guard teile.count == 3 else { throw GarminFehler.antwort(c) }
    var b = teile[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); b += String(repeating: "=", count: (4 - b.count % 4) % 4)
    let exp = Data(base64Encoded: b).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }.flatMap { ($0["exp"] as? NSNumber)?.doubleValue }
    zugang = (t, exp ?? uhr() + 7200); return t
  }
  /* Prüft, ob der Schlüssel angenommen wird */
  public func pruefe() async throws { _ = try await hole(neu: true) }

  private func lies(_ pfad: String) async throws -> Data {
    for versuch in 0..<2 {
      let t = try await hole(neu: versuch > 0)
      var r = URLRequest(url: URL(string: GarminAbruf.basis + pfad)!, timeoutInterval: 30)
      r.setValue("Bearer " + t, forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Accept")
      let (d, c) = try await netz(r)
      if c == 401 && versuch == 0 { continue }   // vorzeitig ungültig: einmal neu tauschen
      if c == 429 { throw GarminFehler.zuViel }
      guard (200..<300).contains(c) else { throw GarminFehler.antwort(c) }
      if pause > .zero { try await Task.sleep(for: pause) }
      return d
    }
    throw GarminFehler.schluessel
  }
  /* Die Tageswerte von … bis (höchstens `spanne` Tage). Fällt eine Quelle aus (etwa keine HRV am Gerät), kommen die
     anderen trotzdem; scheitern alle, scheitert der Abruf. */
  public func tage(von: Int, bis: Int) async throws -> [Int: GarminTag] {
    let a = isoTag(von), b = isoTag(bis)
    let quellen: [(String, @Sendable (Data) -> [Int: GarminTag])] = [
      ("/usersummary-service/v2/dailysummaries?startDate=\(a)&endDate=\(b)", { GarminLesen.tage($0) }),
      ("/sleep-service/sleep/dailySleepSummariesByDate?startDate=\(a)&endDate=\(b)", { GarminLesen.schlaf($0) }),
      ("/hrv-service/hrv/daily/\(a)/\(b)", { GarminLesen.hrv($0) }),
      ("/metrics-service/metrics/maxmet/daily/\(a)/\(b)", { GarminLesen.vo2($0) }),
      ("/weight-service/weight/range/\(a)/\(b)?includeAll=false", { GarminLesen.gewicht($0) })]
    var buch = GarminBuch(), fehler: GarminFehler?, gut = 0
    for (pfad, liesAus) in quellen {
      do { buch.nimm(tage: liesAus(try await lies(pfad))); gut += 1 }
      catch let f as GarminFehler { if f == .schluessel || f == .zuViel { throw f }; fehler = f }
    }
    if gut == 0, let fehler { throw fehler }
    return buch.tage
  }
  /* Aktivitäten, die jüngsten zuerst; weniger als `n` heißt: Ende erreicht */
  public func fahrten(ab: Int = 0, n: Int = 50) async throws -> (liste: [GarminFahrt], ende: Bool) {
    let d = try await lies("/activitylist-service/activities/search/activities?start=\(ab)&limit=\(n)")
    let roh = (GarminLesen.json(d) as? [Any])?.count ?? 0
    return (GarminLesen.fahrten(d), roh < n)
  }
}
