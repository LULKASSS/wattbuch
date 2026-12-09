/* Aufnahme: ein Wert pro Sekunde, mit Auto-Pause.
   Auto-Pause: 4 s unter 5 W → Pause, die stehenden Sekunden fallen wieder raus (Schnitt und Zeit leiden nicht).
   2 s mit mindestens 30 W → weiter, aber nur wenn automatisch pausiert wurde. */
public struct Sekunde: Sendable, Equatable {
  public var p: Double, hr: Double, cad: Double, spd: Double, dist: Double, alt: Double?
  public init(p: Double, hr: Double, cad: Double, spd: Double, dist: Double, alt: Double?) { self.p = p; self.hr = hr; self.cad = cad; self.spd = spd; self.dist = dist; self.alt = alt }
}
public enum AufnahmeFolge: Sendable, Equatable { case pause(kuerze: Int), weiter }

public struct Aufnahme: Sendable {
  public private(set) var p: [Double] = [], hr: [Double] = [], cad: [Double] = [], spd: [Double] = [], dist: [Double] = [], alt: [Double?] = []
  public private(set) var pause = false, auto = false
  private var go = 0
  public var n: Int { p.count }
  public init() {}

  /* Eine Sekunde anhängen (nur wenn nicht pausiert). Meldet, wenn dabei automatisch pausiert wurde. */
  public mutating func sekunde(_ x: Sekunde) -> AufnahmeFolge? {
    if pause { return nil }
    haengeAn(x)
    let n = self.n; var z = 0
    while z < n && z < 10 && p[n - 1 - z] < 5 { z += 1 }
    if z < 4 || n - z < 10 { return nil }
    kuerze(n - z)
    pause = true; auto = true; go = 0
    return .pause(kuerze: n - z)
  }
  /* Während einer automatischen Pause einmal pro Sekunde mit der aktuellen Leistung aufrufen */
  public mutating func warte(_ pow: Double?) -> AufnahmeFolge? {
    if !pause || !auto { return nil }
    go = (pow ?? 0) >= 30 ? go + 1 : 0
    if go < 2 { return nil }
    pause = false; auto = false
    return .weiter
  }
  public mutating func vonHand(_ an: Bool) { pause = an; auto = false }
  public mutating func kuerze(_ n: Int) {
    let k = max(0, n)
    if p.count > k { p.removeLast(p.count - k); hr.removeLast(hr.count - k); cad.removeLast(cad.count - k); spd.removeLast(spd.count - k); dist.removeLast(dist.count - k); alt.removeLast(alt.count - k) }
  }
  /* Ohne Auto-Pause anhängen: beim Fortsetzen aus dem Journal */
  public mutating func haengeAn(_ x: Sekunde) { p.append(x.p); hr.append(x.hr); cad.append(x.cad); spd.append(x.spd); dist.append(x.dist); alt.append(x.alt) }
}
public func schnitt(_ a: [Double]) -> Double { a.isEmpty ? 0 : a.reduce(0, +) / Double(a.count) }
