/* Rivale: ein früherer Versuch auf derselben Strecke. Aus seinen Metern pro Sekunde (dist) lässt sich ablesen,
   wo er zu einer Zeit war und wann er an einer Stelle war. */
public struct Rivale: Sendable, Equatable {
  public let start: String
  public let dist: [Double]
  public init(start: String, dist: [Double]) { self.start = start; self.dist = dist }
  public var dauer: Int { dist.count }
  /* Strecke in m nach t Sekunden */
  public func ort(_ t: Double) -> Double {
    let d = dist, n = d.count
    if t <= 0 || n == 0 { return 0 }
    if t >= Double(n) { return d[n - 1] }
    let i = Int(t.rounded(.down)), a = i > 0 ? d[i - 1] : 0
    return a + (d[i] - a) * (t - Double(i))
  }
  /* Zeit in s, zu der er bei s Metern war (danach: seine Endzeit) */
  public func wann(_ s: Double) -> Double {
    let d = dist, n = d.count
    if n == 0 || s <= 0 { return 0 }
    if s >= d[n - 1] { return Double(n) }
    var lo = 0, hi = n - 1
    while lo < hi { let m = (lo + hi) >> 1; if d[m] < s { lo = m + 1 } else { hi = m } }
    let a = lo > 0 ? d[lo - 1] : 0
    return Double(lo) + (d[lo] > a ? (s - a) / (d[lo] - a) : 0)
  }
}
