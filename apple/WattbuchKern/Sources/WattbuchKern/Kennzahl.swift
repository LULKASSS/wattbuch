/* Kennzahlen einer Fahrt und die Form aus allen Fahrten, übertragen aus app/kennzahl.cjs und src/kern/form.ts:
   gewichtete Leistung (30-s-Mittel hoch 4), Belastung in Punkten (eine Stunde an der FTP = 100), bester Schnitt über
   eine Dauer; Fitness (träge, 42 Tage), Ermüdung (schnell, 7 Tage), Form = Fitness − Ermüdung, Serie, Bestwerte.
   Gespeichert wird davon nichts, es lässt sich aus den Fahrten jederzeit neu ausrechnen. */
import Foundation

public func gewichtet(_ p: [Double]) -> Double {
  let n = p.count; if n == 0 { return 0 }
  if n < 30 { return p.reduce(0, +) / Double(n) }
  var s = 0.0, q = 0.0, c = 0.0
  for i in 0..<n { s += p[i]; if i >= 30 { s -= p[i - 30] }; if i >= 29 { let m = s / 30; q += m * m * m * m; c += 1 } }
  return pow(q / c, 0.25)
}
public func besterSchnitt(_ p: [Double], _ d: Int) -> Double? {
  if p.count < d { return nil }
  var s = 0.0, best = 0.0
  for i in p.indices { s += p[i]; if i >= d { s -= p[i - d] }; if i >= d - 1 && s > best { best = s } }
  return best / Double(d)
}
public func punkte(_ r: Fahrt, ftpJetzt: Double = 200) -> Double {
  let ftp = r.ftp > 0 ? r.ftp : ftpJetzt
  if r.noW == true { let IF = (r.estW ?? 0) / ftp; return IF != 0 ? (r.dur ?? 0) * IF * IF / 36 : 0 }
  let n = Double(r.p.count); if n == 0 { return 0 }
  let x = gewichtet(r.p)
  return n * x * (x / ftp) / (ftp * 36)
}

/* Eine Fahrt in der Liste: das Wenige, das Stand und Fahrtenliste brauchen */
public struct FahrtKurz: Sendable, Equatable, Identifiable {
  public var id: String, start: String, name: String
  public var zeit: Double, km: Double, hm: Double
  public var avgW: Double?, tss: Double, b20: Double?, ftpTest: Double?, ftp: Double
  public var rolle: Bool
  public var routeId: String?
  public var rev = false
  public var tag: Int?               // Kalendertag in Ortszeit, einmal ausgerechnet (das Datum zu lesen ist teuer)
  public var spur: [Double] = []     // Leistung in 32 Stücken, für die kleine Kurve in Listen
  public init(id: String, start: String, name: String, zeit: Double, km: Double, hm: Double, avgW: Double? = nil, tss: Double, b20: Double? = nil, ftpTest: Double? = nil, ftp: Double = 200, rolle: Bool = true) {
    self.id = id; self.start = start; self.name = name; self.zeit = zeit; self.km = km; self.hm = hm; self.avgW = avgW; self.tss = tss; self.b20 = b20; self.ftpTest = ftpTest; self.ftp = ftp; self.rolle = rolle
  }
}
public func kurz(_ r: Fahrt, ftpJetzt: Double = 200) -> FahrtKurz {
  let p = r.noW == true ? [] : r.p, n = p.count
  var k = FahrtKurz(id: r.id, start: r.start, name: r.name, zeit: n > 0 ? Double(n) : r.dur ?? 0, km: (r.dist?.last ?? 0) / 1000, hm: runde(r.gain),
                   avgW: n > 0 ? runde(p.reduce(0, +) / Double(n)) : r.estW, tss: runde(punkte(r, ftpJetzt: ftpJetzt)), b20: besterSchnitt(p, 1200).map(runde),
                   ftpTest: r.ftpTest?.ftp, ftp: r.ftp > 0 ? r.ftp : ftpJetzt, rolle: r.trainer)
  k.routeId = r.routeId; k.rev = r.rev ?? false; k.tag = tagNr(r.start)
  if n >= 64 { let st = n / 32; k.spur = (0..<32).map { i in runde(p[(i * st)..<((i + 1) * st)].reduce(0, +) / Double(st)) } }
  return k
}

/* Alles, was die Ansicht einer einzelnen Fahrt zeigt: Kennzahlen, die Leistung als Kurve (höchstens 240 Punkte)
   und Höhe über Strecke (höchstens 1500 Punkte) */
public struct FahrtDetail: Sendable, Equatable {
  public var id: String, start: String, name: String
  public var dauer: Double, km: Double, hm: Double, ftp: Double
  public var avgW: Double?, np: Double?, anteil: Double?, tss: Double, kj: Double?, maxW: Double?
  public var b5: Double?, b60: Double?, b300: Double?, b1200: Double?
  public var hr: Double?, hrMax: Double?, cad: Double?, kmh: Double?
  public var geschaetzt: Bool
  public var kurve: [Double], hoehe: [[Double]]?
}
public func detail(_ r: Fahrt, ftpJetzt: Double = 200) -> FahrtDetail {
  let ftp = r.ftp > 0 ? r.ftp : ftpJetzt, p = r.noW == true ? [] : r.p, n = p.count, dauer = n > 0 ? Double(n) : r.dur ?? 0
  func mittel(_ a: [Double]?) -> Double? { let v = (a ?? []).filter { $0 > 0 }; return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }
  func hoch(_ a: [Double]?) -> Double? { let m = (a ?? []).max() ?? 0; return m > 0 ? m : nil }
  let km = (r.dist?.last ?? 0) / 1000, x = n > 0 ? gewichtet(p) : 0, summe = p.reduce(0, +)
  var kurve: [Double] = []
  if n > 0 { let st = max(1, Int((Double(n) / 240).rounded(.up))); for i in stride(from: 0, to: n, by: st) { let teil = p[i..<min(n, i + st)]; kurve.append(runde(teil.reduce(0, +) / Double(teil.count))) } }
  var hoehe: [[Double]]?
  if let d = r.dist, d.count > 1 { let st = max(1, Int((Double(d.count) / 1500).rounded(.up))); hoehe = stride(from: 0, to: d.count, by: st).map { i in [d[i], (r.alt.flatMap { $0.indices.contains(i) ? $0[i] : nil }) ?? 0] } }
  return FahrtDetail(id: r.id, start: r.start, name: r.name, dauer: dauer, km: km, hm: runde(r.gain), ftp: ftp,
                     avgW: n > 0 ? runde(summe / Double(n)) : r.estW, np: n > 0 ? runde(x) : nil, anteil: n > 0 ? runde(x / ftp * 100) : nil,
                     tss: runde(punkte(r, ftpJetzt: ftpJetzt)), kj: n > 0 ? runde(summe / 1000) : nil, maxW: hoch(p).map(runde),
                     b5: besterSchnitt(p, 5).map(runde), b60: besterSchnitt(p, 60).map(runde), b300: besterSchnitt(p, 300).map(runde), b1200: besterSchnitt(p, 1200).map(runde),
                     hr: mittel(r.hr).map(runde), hrMax: hoch(r.hr).map(runde), cad: mittel(r.cad).map(runde), kmh: km > 0 && dauer > 0 ? runde(km / dauer * 36000) / 10 : nil,
                     geschaetzt: r.noW == true, kurve: kurve, hoehe: hoehe)
}

/* ---------- Tage und Wochen in Ortszeit: Tag = Nummer des Kalendertags, Woche beginnt am Montag ---------- */
public func tagNr(_ d: Date, _ kal: Calendar = .current) -> Int {
  let c = kal.dateComponents([.year, .month, .day], from: d)
  var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
  return Int((utc.date(from: c)!.timeIntervalSince1970 / 86400).rounded())
}
public func tagNr(_ iso: String, _ kal: Calendar = .current) -> Int { tagNr(datum(iso) ?? Date(timeIntervalSince1970: 0), kal) }
public func wocheNr(_ tag: Int) -> Int { Int((Double(tag + 3) / 7).rounded(.down)) }
public func wochentag(_ tag: Int) -> Int { ((tag + 3) % 7 + 7) % 7 }   // 0 = Montag
public func montag(_ tag: Int) -> Int { tag - wochentag(tag) }
@inlinable public func tagVon(_ f: FahrtKurz, _ kal: Calendar = .current) -> Int { f.tag ?? tagNr(f.start, kal) }

public struct Form: Sendable, Equatable { public var fitness: Double, ermuedung: Double, form: Double, verlauf: [Double] }
/* verlauf: Fitness der letzten `tage` Tage bis heute */
public func form(_ fahrten: [FahrtKurz], heute: Int, tage: Int = 84, _ kal: Calendar = .current) -> Form {
  var je: [Int: Double] = [:], erster = heute
  for f in fahrten { let t = tagVon(f, kal); if t > heute { continue }; je[t, default: 0] += f.tss; erster = min(erster, t) }
  var c = 0.0, a = 0.0, verlauf: [Double] = []
  for t in max(erster, heute - 400)...heute { let x = je[t] ?? 0; c += (x - c) / 42; a += (x - a) / 7; if t > heute - tage { verlauf.append(c) } }
  while verlauf.count < tage { verlauf.insert(0, at: 0) }
  return Form(fitness: c, ermuedung: a, form: c - a, verlauf: verlauf)
}
public func formWort(_ f: Double) -> String { f > 5 ? "frisch" : f >= -10 ? "ausgeglichen" : f >= -25 ? "im Aufbau" : "müde" }

/* Punkte, km und Fahrtage einer Woche (Montag bis Sonntag) */
public func wocheIst(_ fahrten: [FahrtKurz], mo: Int, bis: Int? = nil, _ kal: Calendar = .current) -> (punkte: Double, km: Double, tage: Int) {
  var punkte = 0.0, km = 0.0, tage = Set<Int>()
  for f in fahrten { let t = tagVon(f, kal); if t < mo || t > min(bis ?? mo + 6, mo + 6) { continue }; punkte += f.tss; km += f.km; tage.insert(t) }
  return (punkte, km, tage.count)
}
/* Wochen in Folge mit mindestens zwei Fahrtagen; die laufende Woche zählt mit, sobald sie so weit ist */
public func serie(_ fahrten: [FahrtKurz], heute: Int, _ kal: Calendar = .current) -> Int {
  var je: [Int: Set<Int>] = [:]
  for f in fahrten { let t = tagVon(f, kal); je[wocheNr(t), default: []].insert(t) }
  func voll(_ w: Int) -> Bool { (je[w]?.count ?? 0) >= 2 }
  var w = wocheNr(heute), n = 0
  if !voll(w) { w -= 1 }
  while voll(w) { n += 1; w -= 1 }
  return n
}
/* Die wichtigsten Bestwerte: längste Fahrt, schnellster Schnitt (ab 20 Minuten), beste 20 Minuten, meiste Höhenmeter, längste Zeit */
public struct Bestwert: Sendable, Equatable { public enum Art: String, Sendable { case km, kmh, watt, hm, zeit }; public var name: String, wert: Double, art: Art, start: String }
public func bestwerte(_ fahrten: [FahrtKurz]) -> [Bestwert] {
  var out: [Bestwert] = []
  func beste(_ name: String, _ art: Bestwert.Art, _ w: (FahrtKurz) -> Double) {
    var b: FahrtKurz?, x = 0.0
    for f in fahrten { let v = w(f); if v > x { x = v; b = f } }
    if let b { out.append(Bestwert(name: name, wert: x, art: art, start: b.start)) }
  }
  beste("Längste Fahrt", .km) { $0.km }
  beste("Schnellster Schnitt", .kmh) { $0.zeit >= 1200 && $0.km >= 5 ? $0.km / $0.zeit * 3600 : 0 }
  beste("Beste 20 Minuten", .watt) { $0.b20 ?? 0 }
  beste("Meiste Höhenmeter", .hm) { $0.hm }
  beste("Längste Zeit", .zeit) { $0.zeit }
  return out
}

/* ---------- Nur Apple: was das iPhone zusätzlich zeigt ---------- */
/* Zeit in den Leistungszonen (Anteil der FTP: bis 55, 75, 90, 105, 120 %, darüber), in Sekunden */
public let ZONEN: [(name: String, bis: Double)] = [("Erholung", 0.55), ("Grundlage", 0.75), ("Tempo", 0.9), ("Schwelle", 1.05), ("VO2", 1.2), ("Spitze", .infinity)]
public func zonen(_ p: [Double], ftp: Double) -> [Double] {
  var out = [Double](repeating: 0, count: ZONEN.count)
  guard ftp > 0 else { return out }
  for w in p { out[ZONEN.firstIndex { w / ftp < $0.bis } ?? ZONEN.count - 1] += 1 }
  return out
}
/* Leistung über der Strecke statt über der Zeit: n gleich lange Stücke bis `laenge` Meter, je Stück der Schnitt der
   Sekunden, die dort gefahren wurden (nil, wo die Fahrt nicht hinkam). So liegt die Leistung auf dem Höhenprofil. */
public func ueberStrecke(_ p: [Double], _ dist: [Double], laenge: Double, n: Int = 120) -> [Double?] {
  var sum = [Double](repeating: 0, count: n), zahl = [Double](repeating: 0, count: n)
  guard laenge > 0, n > 0 else { return [] }
  for i in 0..<min(p.count, dist.count) { let k = Int(dist[i] / laenge * Double(n)); if k >= 0 && k < n { sum[k] += p[i]; zahl[k] += 1 } }
  var out: [Double?] = (0..<n).map { zahl[$0] > 0 ? runde(sum[$0] / zahl[$0]) : nil }
  /* sehr schnelle Stücke können leer bleiben: zwischen zwei gefahrenen den Nachbarn nehmen */
  if n > 2 { for k in 1..<(n - 1) where out[k] == nil { if let a = out[k - 1], out[(k + 1)...].contains(where: { $0 != nil }) { out[k] = a } } }
  return out
}
