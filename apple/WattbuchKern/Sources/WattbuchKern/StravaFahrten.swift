/* Radfahrten aus Strava als Fahrt sv<Strava-ID>, wie app/stravalauf.cjs: welche neu sind und wie aus Stravas
   Messreihen eine Fahrt mit einem Wert je Sekunde Bewegung wird (Pausen fallen raus). Reine Rechnung. */
import Foundation

public struct StravaAktivitaet: Sendable, Equatable {
  public var nr: String, name: String, sport: String, start: String, bewegt: Double, rolle: Bool, extern: String
  public var hm: Double, meter: Double, wattGemessen: Bool, wattSchnitt: Double?
  public var weg: String?               // wo es langging, als Polyline
  public var id: String { "sv" + nr }
  public var zeit: Double { datum(start)?.timeIntervalSince1970 ?? 0 }
  /* aus einem Eintrag von /athlete/activities */
  public init?(_ j: [String: Any]) {
    guard let n = (j["id"] as? NSNumber)?.stringValue, let s = j["start_date"] as? String, datum(s) != nil else { return nil }
    nr = n; start = s; name = j["name"] as? String ?? ""; if name.isEmpty { name = "Ausfahrt" }
    sport = j["sport_type"] as? String ?? j["type"] as? String ?? "Ride"
    bewegt = (j["moving_time"] as? NSNumber)?.doubleValue ?? 0
    rolle = (j["trainer"] as? NSNumber)?.boolValue == true || sport == "VirtualRide"
    extern = j["external_id"] as? String ?? ""
    hm = ((j["total_elevation_gain"] as? NSNumber)?.doubleValue ?? 0).rounded()
    meter = ((j["distance"] as? NSNumber)?.doubleValue ?? 0).rounded()
    wattGemessen = (j["device_watts"] as? NSNumber)?.boolValue != false
    wattSchnitt = (j["average_watts"] as? NSNumber).map { $0.doubleValue.rounded() }
    weg = ((j["map"] as? [String: Any])?["summary_polyline"] as? String).flatMap { $0.isEmpty ? nil : $0 }
  }
}
private let radArten: Set<String> = ["Ride", "VirtualRide", "GravelRide", "MountainBikeRide", "EBikeRide", "EMountainBikeRide", "Velomobile", "Handcycle"]

/* Welche Aktivitäten neu zu holen sind. da = was es schon gibt (Kennung und Start), weg = gelöschte Kennungen,
   seit = ältere bleiben liegen. Was Wattbuch selbst hochgeladen hat, kommt nicht zurück: erkannt an der external_id
   oder daran, dass eine eigene Fahrt höchstens zehn Minuten daneben beginnt. Die jüngsten zuerst. */
public func neueFahrten(_ liste: [StravaAktivitaet], da: [(id: String, start: String)], weg: Set<String>, seit: Double, hoechstens: Int = 40) -> [StravaAktivitaet] {
  let ids = Set(da.map(\.id)), eigene = da.filter { !$0.id.hasPrefix("sv") }.compactMap { datum($0.start)?.timeIntervalSince1970 }
  return Array(liste.filter { a in
    radArten.contains(a.sport) && a.bewegt >= 300 && a.zeit > seit && !ids.contains(a.id) && !weg.contains(a.id)
      && !a.extern.contains("wattbuch-") && !eigene.contains { abs($0 - a.zeit) < 600 }
  }.sorted { $0.zeit > $1.zeit }.prefix(hoechstens))
}

/* Die Wege aller Radfahrten einer Liste, für die Karte (Nummer → Polyline) */
public func wegeAus(_ liste: [StravaAktivitaet]) -> [String: String] {
  liste.reduce(into: [:]) { w, a in if radArten.contains(a.sport), !a.extern.contains("wattbuch-"), let p = a.weg { w[a.nr] = p } }
}

/* Die Draußen-Fahrten einer Liste (Nummer → wann und wie weit): So kennt die Karte auch Fahrten, die Wattbuch selbst nicht hat,
   etwa weil sie älter sind als die App. Regeln wie `draussenAus` in app/stravalauf.cjs. */
public struct Draussen: Codable, Sendable, Equatable {
  public var start: String, meter: Double
  public init(start: String, meter: Double) { self.start = start; self.meter = meter }
}
public func draussenAus(_ liste: [StravaAktivitaet]) -> [String: Draussen] {
  liste.reduce(into: [:]) { d, a in if radArten.contains(a.sport), !a.rolle, a.bewegt >= 300, !a.extern.contains("wattbuch-"), a.weg != nil { d[a.nr] = Draussen(start: a.start, meter: a.meter) } }
}

/* Stravas Messreihen (nach Art sortiert oder als Liste) → Fahrt; nil unter einer Minute Bewegung */
public func fahrtAus(_ a: StravaAktivitaet, streams: Any, ftp: Double, weight: Double) -> Fahrt? {
  var nach: [String: Any] = streams as? [String: Any] ?? [:]
  if let l = streams as? [[String: Any]] { for s in l { if let t = s["type"] as? String { nach[t] = s } } }
  func reihe(_ k: String) -> [Double]? { ((nach[k] as? [String: Any])?["data"] as? [Any])?.map { ($0 as? NSNumber)?.doubleValue ?? 0 } }
  guard let T = reihe("time"), T.count >= 2 else { return nil }
  let W = reihe("watts"), H = reihe("heartrate"), C = reihe("cadence"), D = reihe("distance"), A = reihe("altitude"), M = reihe("moving")
  func an(_ r: [Double]?, _ i: Int) -> Double { r.map { i < $0.count ? $0[i] : 0 } ?? 0 }
  let mitWatt = a.wattGemessen && (W?.contains { $0 > 0 } ?? false)
  var p: [Double] = [], hr: [Double] = [], cad: [Double] = [], dist: [Double] = [], alt: [Double?] = []
  for i in 1..<T.count {
    let dt = Int(T[i] - T[i - 1]); if dt <= 0 || dt > 10 || (M != nil && an(M, i) == 0) { continue }
    for k in 1...dt {
      if mitWatt { p.append(an(W, i).rounded()) }
      hr.append(an(H, i).rounded()); cad.append(an(C, i).rounded())
      if D != nil { dist.append((an(D, i - 1) + (an(D, i) - an(D, i - 1)) * Double(k) / Double(dt)).rounded()) }
      if A != nil { alt.append(an(A, i).rounded()) }
    }
  }
  let n = hr.count; guard n >= 60 else { return nil }
  var r = Fahrt(id: a.id, start: datum(a.start).map(isoText) ?? a.start, name: a.name, p: p, gain: a.hm, trainer: a.rolle, ftp: ftp, weight: weight)
  r.hr = hr.contains { $0 > 0 } ? hr : nil; r.cad = cad.contains { $0 > 0 } ? cad : nil
  r.dist = D != nil ? dist : nil; r.alt = A != nil ? alt : nil; r.src = "strava"
  if !mitWatt { r.noW = true; r.dur = Double(n); r.estW = a.wattSchnitt }
  return r
}
