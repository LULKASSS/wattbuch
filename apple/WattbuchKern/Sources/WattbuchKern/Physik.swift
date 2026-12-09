/* Fahrphysik: Leistung gegen Rollwiderstand, Luft und Hangabtrieb (unverändert aus der alten App) */
import Foundation

public enum Phys { public static let g = 9.81, rho = 1.225, cda = 0.32, crr = 0.005 }
@inlinable public func clamp(_ x: Double, _ a: Double, _ b: Double) -> Double { min(b, max(a, x)) }

/* Ein Zeitschritt: neues Tempo in m/s aus Leistung P (W), Steigung in Prozent, Masse m (Fahrer + Rad) */
public func schritt(_ v: Double, _ P: Double, _ grade: Double, _ m: Double, _ dt: Double) -> Double {
  /* unter 0,4 m/s wird die Antriebskraft begrenzt (sonst unendlich) */
  let th = atan(grade / 100), drive = P / max(v, 0.4)
  let res = m * Phys.g * (Phys.crr * cos(th) + sin(th)) + 0.5 * Phys.rho * Phys.cda * v * v
  return clamp(v + (drive - res) / (m + 1.5) * dt, 0, 25)
}
/* Gleichgewichtstempo bei Leistung P und Steigung (ohne Beschleunigung) */
public func tempoBei(_ P: Double, _ grade: Double, _ m: Double) -> Double {
  let th = atan(grade / 100), A = m * Phys.g * (Phys.crr * cos(th) + sin(th)), B = 0.5 * Phys.rho * Phys.cda
  func f(_ v: Double) -> Double { v * (A + B * v * v) }
  if f(25) <= P { return 25 }
  var lo = 0.3, hi = 25.0
  for _ in 0..<30 { let v = (lo + hi) / 2; if f(v) < P { lo = v } else { hi = v } }
  return max(lo, 1)
}
