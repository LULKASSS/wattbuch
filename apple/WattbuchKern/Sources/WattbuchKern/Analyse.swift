/* Auswertung fürs iPhone (nur Apple, Wunsch von Lukas, 22.12.2026): was aus allen Fahrten und den Tageswerten von
   Garmin abzulesen ist. Reine Rechnung, gespeichert wird davon nichts. Faustregeln stehen jeweils dabei. */
import Foundation

func mittel(_ a: [Double]) -> Double? { a.isEmpty ? nil : a.reduce(0, +) / Double(a.count) }

/* ---------- Fitness, Ermüdung und Form Tag für Tag ---------- */
public struct FormTag: Sendable, Equatable, Identifiable {
  public var tag: Int, fitness: Double, ermuedung: Double, punkte: Double
  public var form: Double { fitness - ermuedung }
  public var id: Int { tag }
}
/* dieselbe Rechnung wie form(…), aber mit allen drei Werten je Tag */
public func formVerlauf(_ fahrten: [FahrtKurz], heute: Int, tage: Int, _ kal: Calendar = .current) -> [FormTag] {
  var je: [Int: Double] = [:], erster = heute
  for f in fahrten { let t = tagVon(f, kal); if t > heute { continue }; je[t, default: 0] += f.tss; erster = min(erster, t) }
  var c = 0.0, a = 0.0, out: [FormTag] = []
  for t in max(erster, heute - max(400, tage + 200))...heute {
    let x = je[t] ?? 0; c += (x - c) / 42; a += (x - a) / 7
    if t > heute - tage { out.append(FormTag(tag: t, fitness: c, ermuedung: a, punkte: x)) }
  }
  return out
}
/* Um wie viel die Fitness in den letzten sieben Tagen gestiegen ist; über 7 gilt als zu schnell */
public func rampe(_ v: [FormTag]) -> Double? { v.count > 7 ? v[v.count - 1].fitness - v[v.count - 8].fitness : nil }

/* ---------- Kritische Leistung ----------
   Arbeit = CP · Zeit + W′: eine Gerade durch die Bestwerte von 2 bis 20 Minuten. CP ist, was sich lange halten lässt,
   W′ die Reserve darüber in Joule. Stimmt nur so weit, wie die Bestwerte wirklich voll gefahren wurden. */
public struct Kritisch: Sendable, Equatable {
  public var cp: Double, wStrich: Double
  public func watt(_ sek: Double) -> Double { cp + wStrich / max(sek, 1) }
  /* wie lange eine Leistung zu halten ist (nil: unter CP, also „lange“) */
  public func dauer(_ w: Double) -> Double? { w > cp ? wStrich / (w - cp) : nil }
}
public func kritisch(_ kurve: [Double?]) -> Kritisch? {
  let pt = DAUERN.indices.compactMap { i -> (Double, Double)? in
    guard kurve.indices.contains(i), let w = kurve[i], DAUERN[i] >= 120, DAUERN[i] <= 1200 else { return nil }
    return (Double(DAUERN[i]), w * Double(DAUERN[i]))
  }
  guard pt.count >= 3, pt.last!.0 >= pt[0].0 * 4 else { return nil }
  let n = Double(pt.count), mx = pt.reduce(0) { $0 + $1.0 } / n, my = pt.reduce(0) { $0 + $1.1 } / n
  let cp = pt.reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / pt.reduce(0) { $0 + ($1.0 - mx) * ($1.0 - mx) }, w = my - cp * mx
  return cp > 50 && w >= 3000 && w <= 40000 ? Kritisch(cp: runde(cp), wStrich: runde(w / 100) * 100) : nil   // außerhalb davon waren es keine vollen Versuche
}
/* Die Reserve Sekunde für Sekunde als Anteil 0…1 (Skiba 2015, wie im Coach) */
public func reserveKurve(_ p: [Double], ftp: Double, wStrich: Double = 18000) -> [Double] {
  var b = wStrich
  return p.map { w in
    if w > ftp { b = max(0, b - (w - ftp)) } else { b += (wStrich - b) * (1 - exp(-1 / (546 * exp(-0.01 * (ftp - w)) + 316))) }
    return b / wStrich
  }
}
/* Wo der beste Abschnitt einer Dauer lag: Beginn in Sekunden und Schnitt */
public func bestesStueck(_ p: [Double], _ d: Int) -> (von: Int, watt: Double)? {
  guard d > 0, p.count >= d else { return nil }
  var s = 0.0, best = -1.0, von = 0
  for i in p.indices { s += p[i]; if i >= d { s -= p[i - d] }; if i >= d - 1 && s > best { best = s; von = i - d + 1 } }
  return (von, runde(best / Double(d)))
}

/* ---------- Puls ---------- */
/* Fünf Zonen nach dem Maximalpuls, wie Garmin sie vorgibt (50, 60, 70, 80, 90 %); was darunter liegt, zählt zur ersten */
public let PULSZONEN: [(name: String, ab: Double)] = [("Aufwärmen", 0.5), ("Leicht", 0.6), ("Aerob", 0.7), ("Schwelle", 0.8), ("Maximum", 0.9)]
public let PULS_AB = 60, PULS_BIS = 220
/* Wie lange welcher Puls: Sekunden je Schlag von PULS_AB bis PULS_BIS. So lassen sich die Zonen für jeden Maximalpuls
   ablesen, ohne die Fahrt neu zu lesen. */
public func pulsBild(_ werte: [(puls: Double, sek: Double)]) -> [Float] {
  var out = [Float](repeating: 0, count: PULS_BIS - PULS_AB + 1)
  for w in werte where w.puls > 30 && w.sek > 0 { out[Int(clamp(w.puls.rounded(), Double(PULS_AB), Double(PULS_BIS))) - PULS_AB] += Float(w.sek) }
  return out
}
/* Einzelne Messungen (Sekunde ab Beginn, Puls) als Bild: Jede gilt bis zur nächsten, höchstens zwei Minuten. Deckt das
   nicht wenigstens die halbe Fahrt, gibt es keins. */
public func pulsBild(messungen: [(sek: Double, puls: Double)], dauer: Double) -> [Float]? {
  let m = messungen.filter { $0.sek >= 0 && $0.sek < dauer }.sorted { $0.sek < $1.sek }; guard m.count > 1 else { return nil }
  let w = m.indices.map { i in (puls: m[i].puls, sek: min(120, (i + 1 < m.count ? m[i + 1].sek : dauer) - m[i].sek)) }
  return w.reduce(0) { $0 + $1.sek } >= dauer / 2 ? pulsBild(w) : nil
}
public func pulsMittel(_ b: [Float]) -> Double? {
  let s = b.reduce(0, +); guard s > 0 else { return nil }
  return b.indices.reduce(0.0) { $0 + Double(b[$1]) * Double(PULS_AB + $1) } / Double(s)
}
/* Sekunden je Pulszone: aus dem eigenen Bild, sonst was Garmin nennt; leer, wo es keinen Puls gibt */
public func pulsZonen(_ f: FahrtKurz, maxPuls: Double) -> [Double] {
  guard !f.pulsBild.isEmpty, maxPuls > 0 else { return f.pulsFertig.count == PULSZONEN.count ? f.pulsFertig : [] }
  var out = [Double](repeating: 0, count: PULSZONEN.count)
  for (i, s) in f.pulsBild.enumerated() where s > 0 { let a = Double(PULS_AB + i) / maxPuls; out[PULSZONEN.lastIndex { a >= $0.ab } ?? 0] += Double(s) }
  return out
}
/* Der höchste Puls aus allen Fahrten; darunter (ab 150) glaubwürdig, darüber (über 215) ein Messfehler */
public func maxPuls(_ fahrten: [FahrtKurz]) -> Double? { fahrten.compactMap(\.hrMax).filter { $0 >= 150 && $0 <= 215 }.max() }

/* ---------- Intensität je Woche ---------- */
public struct ZonenWoche: Sendable, Equatable, Identifiable { public var mo: Int, sek: [Double]; public var id: Int { mo }; public var summe: Double { sek.reduce(0, +) } }
/* Zeit in den Zonen Woche für Woche; `zonen` liest sie aus einer Fahrt (Watt oder Puls), leer = zählt nicht */
public func zonenWochen(_ fahrten: [FahrtKurz], heute: Int, n: Int, stufen: Int, _ kal: Calendar = .current, zonen: (FahrtKurz) -> [Double]) -> [ZonenWoche] {
  var out = (0..<n).map { ZonenWoche(mo: montag(heute) - 7 * (n - 1 - $0), sek: [Double](repeating: 0, count: stufen)) }
  for f in fahrten {
    let mo = montag(tagVon(f, kal)); guard mo >= out[0].mo, mo <= out[n - 1].mo else { continue }
    let z = zonen(f); if z.count == stufen { for i in z.indices { out[(mo - out[0].mo) / 7].sek[i] += z[i] } }
  }
  return out
}
/* Wie die Zeit verteilt ist, in einem Wort: locker (Watt bis 75 % der FTP, Puls unter 80 %), mittel, hart */
public struct Verteilung: Sendable, Equatable {
  public var locker: Double, mittel: Double, hart: Double   // Anteile 0…1
  public init?(_ z: [Double]) {
    let s = z.reduce(0, +); guard s > 0, z.count == ZONEN.count || z.count == PULSZONEN.count else { return nil }
    if z.count == ZONEN.count { locker = (z[0] + z[1]) / s; mittel = (z[2] + z[3]) / s; hart = (z[4] + z[5]) / s }
    else { locker = (z[0] + z[1] + z[2]) / s; mittel = z[3] / s; hart = z[4] / s }
  }
  public var wort: String {
    if hart >= 0.25 { return "Viel hart" }
    if mittel >= 0.4 { return "Viel Tempo" }
    if locker >= 0.9 { return "Fast nur locker" }
    return hart > mittel ? "Locker und hart" : locker >= 0.7 ? "Viel Grundlage" : "Gemischt"
  }
}

/* ---------- Zeitraum gegen den davor ---------- */
public struct Summe: Sendable, Equatable { public var n = 0, km = 0.0, sek = 0.0, hm = 0.0, punkte = 0.0 }
public func summe(_ fahrten: [FahrtKurz], von: Int, bis: Int, _ kal: Calendar = .current) -> Summe {
  var s = Summe()
  for f in fahrten { let t = tagVon(f, kal); if t >= von && t <= bis { s.n += 1; s.km += f.km; s.sek += f.zeit; s.hm += f.hm; s.punkte += f.tss } }
  return s
}

/* Aufgelaufen Tag für Tag, vom ersten bis zum letzten Tag des Zeitraums */
public func aufgelaufen(_ fahrten: [FahrtKurz], von: Int, bis: Int, _ kal: Calendar = .current, wert: (FahrtKurz) -> Double) -> [Double] {
  guard bis >= von else { return [] }
  var je = [Double](repeating: 0, count: bis - von + 1), s = 0.0
  for f in fahrten { let t = tagVon(f, kal); if t >= von && t <= bis { je[t - von] += wert(f) } }
  return je.map { s += $0; return s }
}

/* ---------- Tageswerte (Garmin) über die Zeit ---------- */
public struct Tageswert: Sendable, Equatable, Identifiable { public var tag: Int, wert: Double; public var id: Int { tag }; public init(tag: Int, wert: Double) { self.tag = tag; self.wert = wert } }
/* Schnitt am Morgen nach Fahrten gegen den nach freien Tagen (je mindestens vier) */
public func nachFahrten(_ werte: [Tageswert], _ fahrten: [FahrtKurz], _ kal: Calendar = .current) -> (gefahren: Double, frei: Double)? {
  let tage = Set(fahrten.filter { $0.tss >= 20 }.map { tagVon($0, kal) })
  let a = werte.filter { tage.contains($0.tag - 1) }.map(\.wert), b = werte.filter { !tage.contains($0.tag - 1) }.map(\.wert)
  guard a.count >= 4, b.count >= 4 else { return nil }
  return (mittel(a)!, mittel(b)!)
}
/* gleitender Schnitt über n Tage; braucht mindestens drei Werte im Fenster */
public func geglaettet(_ werte: [Tageswert], tage n: Int = 7) -> [Tageswert] {
  werte.compactMap { w in let x = werte.filter { $0.tag > w.tag - n && $0.tag <= w.tag }.map(\.wert); return x.count >= 3 ? Tageswert(tag: w.tag, wert: mittel(x)!) : nil }
}

/* ---------- Bereitschaft ----------
   Eine Zahl von 0 bis 100 aus der Nacht und der Belastung. Eigene Faustregel, nicht Garmins Trainingsbereitschaft (die
   gibt die Schnittstelle nicht heraus): HRV gegen den eigenen Bereich 35 %, Schlaf 30 %, Form 20 %, Ruhepuls gegen den
   Schnitt von vier Wochen 15 %. Was fehlt, fällt heraus; ohne HRV und Schlaf von heute gibt es keine Zahl. */
public struct Bereitschaft: Sendable, Equatable {
  public enum Teil: String, Sendable, CaseIterable { case hrv, schlaf, form, puls
    public var name: String { switch self { case .hrv: "HRV"; case .schlaf: "Schlaf"; case .form: "Form"; case .puls: "Ruhepuls" } }
    var gewicht: Double { switch self { case .hrv: 0.35; case .schlaf: 0.3; case .form: 0.2; case .puls: 0.15 } }
  }
  public var wert: Double, teile: [Teil: Double]
  public var wort: String { wert >= 75 ? "Bereit" : wert >= 50 ? "Mittel" : "Schonen" }
}
private func stufen(_ x: Double, _ p: [(Double, Double)]) -> Double {
  if x <= p[0].0 { return p[0].1 }
  for i in 1..<p.count where x <= p[i].0 { return p[i - 1].1 + (p[i].1 - p[i - 1].1) * (x - p[i - 1].0) / (p[i].0 - p[i - 1].0) }
  return p[p.count - 1].1
}
/* Der eigene Bereich der HRV: der von Garmin, sonst Schnitt ± Streuung aus 60 Tagen (ab 14 Werten) */
public func hrvBereich(_ tage: [Int: GarminTag], am t: Int) -> (tief: Double, hoch: Double)? {
  if let g = tage[t], let a = g.hrvTief, let b = g.hrvHoch, b > a { return (a, b) }
  let v = (t - 60..<t).compactMap { tage[$0]?.hrv }; guard v.count >= 14 else { return nil }
  let m = mittel(v)!, s = (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)).squareRoot()
  return (m - max(s, 2), m + max(s, 2))
}
public func bereitschaft(_ tage: [Int: GarminTag], heute: Int, form: Double?) -> Bereitschaft? {
  guard let g = tage[heute] else { return nil }
  var t: [Bereitschaft.Teil: Double] = [:]
  if let h = g.hrv, let b = hrvBereich(tage, am: heute) { t[.hrv] = stufen((h - (b.tief + b.hoch) / 2) / ((b.hoch - b.tief) / 2), [(-3, 0), (-1, 65), (0, 90), (1, 100)]) }
  if let n = g.schlafNote { t[.schlaf] = clamp(n, 0, 100) } else if let s = g.schlaf { t[.schlaf] = stufen(s / 3600, [(4, 15), (6, 55), (7, 78), (8, 95)]) }
  guard !t.isEmpty else { return nil }
  if let p = g.ruhepuls, let m = mittel((heute - 28..<heute).compactMap { tage[$0]?.ruhepuls }) { t[.puls] = stufen(p - m, [(-2, 100), (0, 88), (3, 60), (8, 10)]) }
  if let f = form { t[.form] = stufen(f, [(-35, 10), (-25, 40), (-10, 72), (0, 88), (5, 100)]) }
  let g0 = t.keys.reduce(0) { $0 + $1.gewicht }
  return Bereitschaft(wert: runde(t.reduce(0) { $0 + $1.value * $1.key.gewicht } / g0), teile: t.mapValues(runde))
}

/* ---------- Was auffällt ----------
   Kurze Sätze aus festen Regeln, das Wichtigste zuerst. gut = nil heißt weder gut noch schlecht. */
public struct Auffaellig: Sendable, Equatable, Identifiable {
  public enum Ziel: String, Sendable { case kurve, fitness, hrv, puls, schlaf, vo2 }
  public var text: String, wert: String, gut: Bool, ziel: Ziel
  public var id: String { ziel.rawValue }
}
public func auffaellig(_ fahrten: [FahrtKurz], _ tage: [Int: GarminTag], heute: Int, hoechstens: Int = 4, _ kal: Calendar = .current) -> [Auffaellig] {
  var out: [Auffaellig] = []
  /* Achtung zuerst: HRV an drei der letzten vier Tage unter dem Bereich, Ruhepuls erhöht, wenig Schlaf, zu schnelle Rampe */
  let unter = (heute - 3...heute).filter { t in if let h = tage[t]?.hrv, let b = hrvBereich(tage, am: t) { return h < b.tief }; return false }.count
  if unter >= 3, let h = tage[heute]?.hrv ?? tage[heute - 1]?.hrv { out.append(.init(text: "HRV unter deinem Bereich", wert: "\(fmt(h)) ms", gut: false, ziel: .hrv)) }
  func schnitt(_ a: Int, _ b: Int, _ w: KeyPath<GarminTag, Double?>, ab n: Int) -> Double? { let v = (a...b).compactMap { tage[$0]?[keyPath: w] }; return v.count >= n ? mittel(v) : nil }
  if let neu = schnitt(heute - 6, heute, \.ruhepuls, ab: 4), let alt = schnitt(heute - 34, heute - 7, \.ruhepuls, ab: 10) {
    if neu - alt >= 3 { out.append(.init(text: "Ruhepuls erhöht", wert: "+\(fmt(neu - alt))", gut: false, ziel: .puls)) }
    else if neu - alt <= -2 { out.append(.init(text: "Ruhepuls gesunken", wert: "−\(fmt(alt - neu))", gut: true, ziel: .puls)) }
  }
  if let s = schnitt(heute - 6, heute, \.schlaf, ab: 4), s < 6.5 * 3600 { let m = Int(s / 60); out.append(.init(text: "Wenig Schlaf diese Woche", wert: "\(m / 60):\(String(format: "%02d", m % 60)) h", gut: false, ziel: .schlaf)) }
  let v = formVerlauf(fahrten, heute: heute, tage: 9, kal)
  if let r = rampe(v), r > 7 { out.append(.init(text: "Belastung steigt schnell", wert: "+\(fmt(r)) je Woche", gut: false, ziel: .fitness)) }
  /* stärkste Dauer der letzten zwei Wochen gegen die zwölf davor */
  func beste(_ a: Int, _ b: Int) -> [Double?] { leistungskurve(fahrten.filter { let t = tagVon($0, kal); return t >= a && t <= b }, ab: nil, kal) }
  let neu = beste(heute - 13, heute), davor = beste(heute - 97, heute - 14), je = beste(-1_000_000, heute - 14)
  let plus = DAUERN.indices.compactMap { i -> (Int, Double)? in if let a = neu[i], let b = davor[i], a >= b * 1.02 { return (i, a / b) }; return nil }
  if let (i, _) = plus.max(by: { $0.1 < $1.1 }) { out.append(.init(text: (neu[i] ?? 0) > (je[i] ?? 0) ? "\(dauerText(DAUERN[i])) so stark wie nie" : "Stärkste \(dauerText(DAUERN[i])) seit 12 Wochen", wert: "\(fmt(neu[i]!)) W", gut: true, ziel: .kurve)) }
  if let a = (heute - 13...heute).reversed().compactMap({ tage[$0]?.vo2 }).first, let b = (heute - 104...heute - 76).reversed().compactMap({ tage[$0]?.vo2 }).first, abs(a - b) >= 1 {
    out.append(.init(text: a > b ? "VO2max gestiegen" : "VO2max gesunken", wert: "\(a > b ? "+" : "−")\(fmt(abs(a - b), 1))", gut: a > b, ziel: .vo2))
  }
  return Array(out.prefix(hoechstens))
}
