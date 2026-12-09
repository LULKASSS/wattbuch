/* Zahlen, Zeiten und Tage als Text, deutsch */
import Foundation

/* 1.234,5 */
public func fmt(_ n: Double, _ d: Int = 0) -> String {
  let f = pow(10, Double(d)), r = abs(runde(abs(n) * f) / f)
  var kopf = String(Int(r.rounded(.down))), out = ""
  while kopf.count > 3 { out = "." + kopf.suffix(3) + out; kopf = String(kopf.dropLast(3)) }
  out = kopf + out
  if d > 0 { let bruch = Int(runde((r - r.rounded(.down)) * f)); out += "," + String(repeating: "0", count: max(0, d - String(bruch).count)) + String(bruch) }
  return (n < 0 && r > 0 ? "-" : "") + out
}
/* 57:48 oder 1:11:20 */
public func zeit(_ sek: Double) -> String {
  let t = max(0, ganz(sek)), h = t / 3600, m = t % 3600 / 60
  let s = String(format: "%02d", t % 60)
  return h > 0 ? "\(h):\(String(format: "%02d", m)):\(s)" : "\(m):\(s)"
}
/* 9. Dezember */
public func tag(_ iso: String) -> String {
  guard let d = datum(iso) else { return "" }
  let f = DateFormatter(); f.locale = Locale(identifier: "de_DE"); f.dateFormat = "d. MMMM"
  return f.string(from: d)
}
/* Zeitpunkte wie in den Dateien: 2026-12-09T17:00:00.000Z */
public func datum(_ iso: String) -> Date? {
  (try? Date(iso, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted))) ?? (try? Date(iso, strategy: .iso8601))
}
public func isoText(_ d: Date) -> String { d.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)) }
