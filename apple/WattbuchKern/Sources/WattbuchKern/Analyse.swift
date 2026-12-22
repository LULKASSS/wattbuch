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

/* ---------- Effizienz: gewichtete Leistung je Herzschlag ---------- */
/* Zählt ab 20 Minuten mit Puls. Steigt sie über Wochen, bringt derselbe Puls mehr Watt. */
public func effizienz(_ f: FahrtKurz) -> Double? {
  guard f.zeit >= 1200, let n = f.np, let h = f.hr, h >= 80, n > 0 else { return nil }
  return n / h
}
/* Wie weit Puls und Leistung in der zweiten Hälfte auseinanderlaufen, in Prozent; unter 5 gilt als ausdauernd.
   Die ersten fünf Minuten zählen nicht, unter 30 Minuten gibt es keinen Wert. */
public func entkopplung(_ p: [Double], _ hr: [Double]?) -> Double? {
  guard let hr, min(p.count, hr.count) >= 1800 + 300 else { return nil }
  let n = min(p.count, hr.count), m = 300 + (n - 300) / 2
  func teil(_ r: Range<Int>) -> Double? {
    let h = hr[r].filter { $0 > 60 }; guard Double(h.count) > Double(r.count) * 0.8, let x = mittel(h) else { return nil }
    return gewichtet(Array(p[r])) / x
  }
  guard let a = teil(300..<m), let b = teil(m..<n), a > 0 else { return nil }
  return (a - b) / a * 100
}
/* Schnitt der letzten vier Wochen gegen die vier davor, in Prozent; braucht je zwei Fahrten */
public func effizienzTrend(_ fahrten: [FahrtKurz], heute: Int, _ kal: Calendar = .current) -> Double? {
  func im(_ a: Int, _ b: Int) -> [Double] { fahrten.filter { let t = tagVon($0, kal); return t > a && t <= b }.compactMap(effizienz) }
  let neu = im(heute - 28, heute), alt = im(heute - 56, heute - 28)
  guard neu.count >= 2, alt.count >= 2, let a = mittel(alt), let b = mittel(neu), a > 0 else { return nil }
  return (b / a - 1) * 100
}

/* ---------- Intensität je Woche ---------- */
/* locker = Erholung und Grundlage, mittel = Tempo und Schwelle, hart = VO2 und Spitze; in Sekunden */
public struct ZonenWoche: Sendable, Equatable, Identifiable {
  public var mo: Int, locker = 0.0, mittel = 0.0, hart = 0.0
  public var id: Int { mo }
  public var summe: Double { locker + mittel + hart }
}
public func zonenWochen(_ fahrten: [FahrtKurz], heute: Int, n: Int, _ kal: Calendar = .current) -> [ZonenWoche] {
  var out = (0..<n).map { ZonenWoche(mo: montag(heute) - 7 * (n - 1 - $0)) }
  for f in fahrten where f.zonen.count == ZONEN.count {
    let k = (montag(tagVon(f, kal)) - out[0].mo) / 7
    guard montag(tagVon(f, kal)) >= out[0].mo, out.indices.contains(k) else { continue }
    out[k].locker += f.zonen[0] + f.zonen[1]; out[k].mittel += f.zonen[2] + f.zonen[3]; out[k].hart += f.zonen[4] + f.zonen[5]
  }
  return out
}

/* ---------- Zeitraum gegen den davor ---------- */
public struct Summe: Sendable, Equatable { public var n = 0, km = 0.0, sek = 0.0, hm = 0.0, punkte = 0.0 }
public func summe(_ fahrten: [FahrtKurz], von: Int, bis: Int, _ kal: Calendar = .current) -> Summe {
  var s = Summe()
  for f in fahrten { let t = tagVon(f, kal); if t >= von && t <= bis { s.n += 1; s.km += f.km; s.sek += f.zeit; s.hm += f.hm; s.punkte += f.tss } }
  return s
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
  public enum Ziel: String, Sendable { case kurve, fitness, effizienz, hrv, puls, schlaf, vo2 }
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
  if let e = effizienzTrend(fahrten, heute: heute, kal), abs(e) >= 3 { out.append(.init(text: e > 0 ? "Mehr Watt je Herzschlag" : "Weniger Watt je Herzschlag", wert: "\(e > 0 ? "+" : "−")\(fmt(abs(e))) %", gut: e > 0, ziel: .effizienz)) }
  if let a = (heute - 13...heute).reversed().compactMap({ tage[$0]?.vo2 }).first, let b = (heute - 104...heute - 76).reversed().compactMap({ tage[$0]?.vo2 }).first, abs(a - b) >= 1 {
    out.append(.init(text: a > b ? "VO2max gestiegen" : "VO2max gesunken", wert: "\(a > b ? "+" : "−")\(fmt(abs(a - b), 1))", gut: a > b, ziel: .vo2))
  }
  return Array(out.prefix(hoechstens))
}
