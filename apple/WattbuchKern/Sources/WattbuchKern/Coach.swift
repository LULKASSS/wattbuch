/* Coach: sagt in jeder Sekunde, welche Leistung jetzt passt (Rechnung aus der alten App übernommen).
   Im Flachen eine Grundleistung, die mit der Steigung voraus mitgeht (+5 % je Prozent, höchstens +15 % / −25 %).
   Anstiege sind vorab erkannt: Am Berg gibt es mehr, kurze vertragen viel (+25 %), lange wenig (+8 %); über der FTP
   nur so viel, wie die Reserve bis hinter die Kuppe hergibt. Am Anfang wird kurz eingerollt (je kürzer die Runde,
   desto kürzer), und auch dabei geht das Ziel schon mit der Steigung. */
import Foundation

public func w5(_ w: Double) -> Double { runde(w / 5) * 5 }
/* Einrollen in Sekunden: 6 % der Fahrzeit, mindestens 90 s, höchstens 5 min und nie mehr als ein Viertel der Runde */
public func einrollzeit(_ T: Double) -> Double { runde(min(300, max(90, T * 0.06), T / 4)) }
/* Annahme: Grundleistung für eine zügige Runde = 70 % der FTP */
public func grundleistung(_ ftp: Double) -> Double { w5(ftp * 0.7) }
/* Ohne Saison richtet sich die Grundleistung nach der Fahrzeit: bis 30 min 85 % der FTP, ab 90 min 70 %, dazwischen
   gleichmäßig. minuten = Fahrzeit der Runde bei 70 % der FTP. */
public func grundFuer(_ ftp: Double, minuten: Double) -> Double { w5(ftp * (0.7 + 0.15 * clamp((90 - minuten) / 60, 0, 1))) }
public func zielEinfach(_ basis: Double, _ gradeVoraus: Double) -> Double { w5(basis * (1 + clamp(gradeVoraus * 0.05, -0.25, 0.15))) }
/* Liegt die Leistung im Ziel (±5 %), darunter oder darüber? */
public enum Lage: String, Sendable { case ok, drunter, drueber }
public func lage(_ w: Double, _ ziel: Double) -> Lage {
  let d = (w - ziel) / max(ziel, 1)
  return abs(d) <= 0.05 ? .ok : d < 0 ? .drunter : .drueber
}
public func zone(_ w: Double, _ ftp: Double) -> String {
  let z = w / max(ftp, 1)
  return z < 0.56 ? "Erholung" : z < 0.76 ? "Grundlage" : z < 0.91 ? "Tempo" : z < 1.06 ? "Schwelle" : "Über Schwelle"
}

/* FTP-Test als Rampe: jede Minute 20 W mehr, Start bei der halben FTP (mindestens 100 W). Schluss, wenn die Leistung
   8 s unter 80 % der Stufe bleibt oder die Kadenz unter 50 fällt (frühestens nach 90 s). FTP = 75 % der besten Minute. */
public struct Rampe: Sendable {
  public static let stufeW = 20.0, sek = 60.0
  public let start: Double
  public private(set) var schwach = 0, fertig = false
  public init(ftp: Double) { start = max(100, runde(ftp * 0.5 / 10) * 10) }
  public func stufe(_ t: Double) -> Int { Int((t / Rampe.sek).rounded(.down)) }
  public func ziel(_ t: Double) -> Double { start + Double(stufe(t)) * Rampe.stufeW }
  /* einmal pro Sekunde: true, wenn es nicht mehr geht */
  public mutating func sekunde(_ t: Double, watt: Double?, kadenz: Double?) -> Bool {
    let zuWenig = watt.map { $0 < ziel(t) * 0.8 } ?? true, zuLangsam = kadenz.map { $0 > 0 && $0 < 50 } ?? false
    schwach = t > 90 && (zuWenig || zuLangsam) ? schwach + 1 : 0
    if schwach >= 8 { fertig = true }
    return fertig
  }
  public static func ergebnis(_ p: [Double]) -> (ftp: Double, best: Double)? {
    if p.count < 120 { return nil }
    var s = 0.0, best = 0.0
    for i in p.indices { s += p[i]; if i >= 60 { s -= p[i - 60] }; if i >= 59 && s > best { best = s } }
    return best > 0 ? (ftp: runde(best / 60 * 0.75), best: runde(best / 60)) : nil
  }
}

public struct CoachAnsage: Sendable, Equatable { public var kopf: String, text: String }
public struct Coach: Sendable {
  public struct Berg: Sendable, Equatable { public var a: Anstieg; public var w: Double; public var t: Double }
  public let rt: Bahn, ftp: Double, m: Double, wStrich: Double
  public var basis: Double, oben: Double
  public private(set) var climbs: [Berg] = []
  public private(set) var warm = 0.0          // Sekunden zum Einrollen
  private var wbal: Double
  private var gesagt = Set<String>()

  /* basis und oben in Watt: Grundleistung und was am Berg höchstens verlangt wird. wStrich: Reserve über der FTP in
     Joule (18 kJ). */
  public init(_ rt: Bahn, ftp: Double, m: Double, basis: Double, oben: Double, wStrich: Double = 18000) {
    self.rt = rt; self.ftp = ftp; self.m = m; self.basis = basis; self.oben = oben; self.wStrich = wStrich; wbal = wStrich
    /* Einrollen: 6 % der Fahrzeit, mindestens 90 s, höchstens 5 min und nie mehr als ein Viertel der Runde */
    let T = zeit(0, rt.dist, basis)
    warm = einrollzeit(T)
    climbs = anstiege(rt).map { c in let w = amBerg(c.s, c); return Berg(a: c, w: w, t: zeit(c.s, c.top, w)) }
  }
  public func zeit(_ d0: Double, _ d1: Double, _ P: Double) -> Double { fahrzeit(rt, d0, d1, P, m) }
  public var reserve: Double { wbal / wStrich }
  /* jede gefahrene Sekunde: Reserve leeren (über der FTP) oder füllen (Skiba 2015) */
  public mutating func sekunde(_ p: Double) {
    if p > ftp { wbal = max(0, wbal - (p - ftp)) }
    else { wbal += (wStrich - wbal) * (1 - exp(-1 / (546 * exp(-0.01 * (ftp - p)) + 316))) }
  }
  private func amBerg(_ d: Double, _ c: Anstieg) -> Double {
    let base = basis
    var w = base * 1.1, t = zeit(d, c.over, w)
    for _ in 0..<3 {
      let up = t <= 120 ? 0.25 : t <= 300 ? 0.18 : t <= 900 ? 0.12 : 0.08, last = t <= 40
      w = min(base * (1 + up), oben * (last ? 1.1 : 1))
      if w > ftp { w = max(ftp, min(w, ftp + (last ? 0.9 : 0.75) * wbal / max(t, 15))) }
      t = zeit(d, c.over, w)
    }
    return w5(max(w, base))
  }
  private func einrollen(_ el: Double) -> Double { let a = min(ftp * 0.5, basis); return a + (basis - a) * clamp(el / max(warm, 1), 0, 1) }
  /* Liegt d an einem Anstieg (vom Fuß bis hinter die Kuppe)? Dort gelten keine Wechsel. */
  public func amAnstieg(_ d: Double) -> Bool { climbs.contains { d >= $0.a.s && d < $0.a.over } }
  /* Sekunden, die das Einrollen noch dauert */
  public func rest(_ el: Double) -> Double { max(0, warm - el) }
  /* Zielleistung an der Stelle d nach el gefahrenen Sekunden */
  public func ziel(_ d: Double, _ el: Double) -> Double {
    let warmJetzt = el < warm, ww = einrollen(el)
    if let c = climbs.first(where: { d < $0.a.over }), d >= c.a.s { let cw = amBerg(d, c.a); return warmJetzt ? min(cw, w5(ww * 1.25)) : cw }
    let g = (gradeAt(rt, d + 40) + gradeAt(rt, d + 100)) / 2
    if warmJetzt { return w5(ww * (1 + clamp(0.05 * g, -0.25, 0.15))) }
    return w5(clamp(basis * (1 + clamp(0.05 * g, -0.25, 0.15)), ftp * 0.45, max(oben, basis)))
  }
  /* Was der Coach an dieser Stelle zu sagen hat (jede Ansage nur einmal) */
  public mutating func ansage(_ d: Double, _ el: Double) -> CoachAnsage? {
    func min_(_ t: Double) -> String { t < 90 ? "\(ganz(t)) s" : "\(ganz(t / 60)) min" }
    if el >= 2 && warm >= 60 && el < warm, gesagt.insert("w").inserted { return CoachAnsage(kopf: "Coach", text: "Einrollen · \(min_(warm))") }
    if let c = climbs.first(where: { d < $0.a.over }), d >= c.a.s, d < c.a.top, c.t >= 40 {
      let w = ziel(d, el), tOver = zeit(d, c.a.over, w)
      if tOver <= 45 { return gesagt.insert("\(c.a.s)k").inserted ? CoachAnsage(kopf: "Coach", text: "Noch \(ganz(tOver / 5) * 5) s drücken") : nil }
      return gesagt.insert("\(c.a.s)s").inserted ? CoachAnsage(kopf: "Coach", text: "Jetzt \(Int(w)) W · \(min_(c.t)) bis oben") : nil
    }
    if let vor = climbs.last(where: { $0.a.over <= d }), vor.t >= 40, d - vor.a.over < 400, gradeAt(rt, d) <= -2.5 {
      return gesagt.insert("\(vor.a.s)r").inserted ? CoachAnsage(kopf: "Coach", text: "Jetzt erholen") : nil
    }
    return nil
  }
}
