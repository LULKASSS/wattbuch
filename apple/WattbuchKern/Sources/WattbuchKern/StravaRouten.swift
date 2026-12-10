/* Eigene Rad-Routen aus Strava als Strecken sx<Routen-ID>, wie app/stravalauf.cjs: welche geholt werden (markierte
   zuerst, dann die jüngsten, zusammen höchstens 20, gelöschte kommen nicht wieder) und wie aus Stravas Punkten eine
   Strecke wird. Reine Rechnung; das Netz macht die App. */
import Foundation

public struct StravaRoute: Sendable, Equatable {
  public var nr: String, name: String, rad: Bool, meter: Double, markiert: Bool, stand: String
  public var id: String { "sx" + nr }
  /* aus einem Eintrag von /athletes/<id>/routes; die Nummer als Text, weil sie für Zahlen in JSON zu lang sein kann */
  public init?(_ j: [String: Any]) {
    guard let nr = j["id_str"] as? String ?? (j["id"] as? NSNumber)?.stringValue, !nr.isEmpty else { return nil }
    self.nr = nr; name = String((j["name"] as? String ?? "").prefix(60)); if name.isEmpty { name = "Strava-Route" }
    rad = (j["type"] as? NSNumber)?.intValue == 1 || j["type"] as? String == "1"
    meter = (j["distance"] as? NSNumber)?.doubleValue ?? 0; markiert = (j["starred"] as? NSNumber)?.boolValue ?? false
    stand = j["updated_at"] as? String ?? j["created_at"] as? String ?? ""
  }
}
/* Welche Routen neu zu holen sind. da = Kennungen der Strecken, die es schon gibt; weg = gelöschte */
public func neueRouten(_ liste: [StravaRoute], da: Set<String>, weg: Set<String>, hoechstens: Int = 20) -> [StravaRoute] {
  let rad = liste.filter { $0.rad && $0.meter > 1000 && $0.meter < 300_000 && !weg.contains($0.id) }
  let frei = hoechstens - rad.filter { da.contains($0.id) }.count
  let neu = rad.enumerated().filter { !da.contains($0.element.id) }.sorted { a, b in
    if a.element.markiert != b.element.markiert { return a.element.markiert }
    if a.element.stand != b.element.stand { return a.element.stand > b.element.stand }
    return a.offset < b.offset
  }
  return Array(neu.map(\.element).prefix(max(0, frei)))
}
/* Stravas Punkte einer Route (latlng und altitude, als Liste oder nach Art sortiert) → Strecke; nil, wenn sie nichts taugen */
public func streckeAus(_ r: StravaRoute, streams: Any) -> Strecke? {
  var nach: [String: Any] = streams as? [String: Any] ?? [:]
  if let l = streams as? [[String: Any]] { for s in l { if let t = s["type"] as? String { nach[t] = s } } }
  guard let L = (nach["latlng"] as? [String: Any])?["data"] as? [[NSNumber]], let A = (nach["altitude"] as? [String: Any])?["data"] as? [NSNumber],
        L.count == A.count, L.count > 10, !L.contains(where: { $0.count < 2 }) else { return nil }
  guard var s = try? ausPunkten(r.name, L.indices.map { [L[$0][0].doubleValue, L[$0][1].doubleValue, A[$0].doubleValue] }) else { return nil }
  s.id = r.id; return s
}
