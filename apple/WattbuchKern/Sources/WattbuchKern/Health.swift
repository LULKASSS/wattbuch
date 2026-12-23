/* Apple Health fürs iPhone (nur Apple, Wunsch von Lukas, 23.12.2026): aus einzelnen Messungen werden Tageswerte in
   derselben Form wie bei Garmin. Hier nur die Rechnung, das Lesen aus Health steht in Wattbuch/Health.swift. */
import Foundation

/* Ein Stück Schlaf, wie Health es liefert; mehrere Geräte schreiben dieselbe Nacht */
public struct SchlafStueck: Sendable, Equatable {
  public enum Art: Sendable { case tief, rem, leicht, wach, schlaf }   // schlaf = ohne Phase
  public var von: Date, bis: Date, art: Art, quelle: String
  public init(von: Date, bis: Date, art: Art, quelle: String) { self.von = von; self.bis = bis; self.art = art; self.quelle = quelle }
}
/* Nächte aus den Stücken: Eine Nacht gehört zu dem Tag, an dem man aufwacht (was nach 18 Uhr beginnt, zum nächsten).
   Je Nacht zählt eine Quelle, sonst wäre alles doppelt: die mit Phasen vor der ohne, dann die mit dem meisten Schlaf. */
public func naechte(_ stuecke: [SchlafStueck], _ kal: Calendar = .current) -> [Int: GarminTag] {
  func tag(_ d: Date) -> Int { tagNr(d.addingTimeInterval(6 * 3600), kal) }
  func min0(_ d: Date) -> Double { let c = kal.dateComponents([.hour, .minute], from: d); return Double(c.hour! * 60 + c.minute!) }
  var out: [Int: GarminTag] = [:]
  for (t, alle) in Dictionary(grouping: stuecke.filter { $0.bis > $0.von }, by: { tag($0.von) }) {
    var best: (phasen: Bool, schlaf: Double, g: GarminTag)?
    for (_, q) in Dictionary(grouping: alle, by: \.quelle) {
      var je: [SchlafStueck.Art: Double] = [:], ende = Date.distantPast, von: Date?, bis: Date?
      for s in q.sorted(by: { $0.von < $1.von }) {
        let a = max(s.von, ende); guard s.bis > a else { continue }   // überlappt mit dem davor: nur der Rest zählt
        je[s.art, default: 0] += s.bis.timeIntervalSince(a); ende = s.bis
        if s.art != .wach { von = von ?? a; bis = s.bis }
      }
      let schlaf = [.tief, .rem, .leicht, .schlaf].reduce(0.0) { $0 + (je[$1] ?? 0) }, phasen = je[.tief] != nil || je[.rem] != nil
      guard schlaf >= 3600, let von, let bis else { continue }
      if let b = best, b.phasen == phasen ? b.schlaf >= schlaf : b.phasen { continue }
      var g = GarminTag(); g.schlaf = runde(schlaf); g.schlafVon = min0(von); g.schlafBis = min0(bis)
      if phasen { g.tief = runde(je[.tief] ?? 0); g.rem = runde(je[.rem] ?? 0); g.leicht = runde((je[.leicht] ?? 0) + (je[.schlaf] ?? 0)); g.wach = runde(je[.wach] ?? 0) }
      best = (phasen, schlaf, g)
    }
    if let best { out[t] = best.g }
  }
  return out
}

/* Garmin und Health in einem Buch: Garmin geht vor, Health füllt, was fehlt. HRV und VO2max messen beide verschieden
   (Garmin das Nachtmittel als RMSSD, Apple einzelne SDNN-Werte): Kennt Garmin sie, bleibt Health ganz draußen. Eine
   Nacht kommt immer aus einer Quelle. */
public func mische(_ garmin: GarminBuch, _ health: [Int: GarminTag]) -> GarminBuch {
  var b = garmin; let hrv = garmin.tage.values.contains { $0.hrv != nil }, vo2 = garmin.tage.values.contains { $0.vo2 != nil }
  for (t, h) in health {
    var x = h; let g = garmin.tage[t]
    if hrv { x.hrv = nil }; if vo2 { x.vo2 = nil }
    if g?.schlaf != nil { x.schlaf = nil; x.tief = nil; x.rem = nil; x.leicht = nil; x.wach = nil; x.schlafVon = nil; x.schlafBis = nil }
    if let g { x.nimm(g) }
    b.tage[t] = x
  }
  return b
}
/* Dieselbe Fahrt schreiben mehrere Apps nach Health (Uhr, Strava, Garmin): von sich überdeckenden bleibt die mit dem
   meisten Inhalt */
public func ohneDoppelte(_ f: [GarminFahrt]) -> [GarminFahrt] {
  var da: [(g: GarminFahrt, a: Double)] = []
  for g in f.sorted(by: { ($0.km > 0 ? 1 : 0, $0.zeit) > ($1.km > 0 ? 1 : 0, $1.zeit) }) {
    guard let a = datum(g.start)?.timeIntervalSince1970 else { continue }
    if !da.contains(where: { min($0.a + $0.g.zeit, a + g.zeit) - max($0.a, a) > min($0.g.zeit, g.zeit) * 0.5 }) { da.append((g, a)) }
  }
  return da.map(\.g).sorted { $0.start > $1.start }
}
/* Den Puls aus Health an eine Fahrt legen, die keinen eigenen hat; kennt sie auch keine Leistung, geben die Pulszonen die Punkte */
public func mitPuls(_ f: FahrtKurz, _ bild: [Float], maxPuls: Double) -> FahrtKurz {
  guard f.pulsBild.isEmpty else { return f }
  var k = f; k.pulsBild = bild; k.pulsFertig = []; k.hr = f.hr ?? pulsMittel(bild).map(runde)
  if f.hrMax == nil { var s: Float = 0; k.hrMax = bild.indices.reversed().first { s += bild[$0]; return s >= 5 }.map { Double(PULS_AB + $0) } }   // fünf Sekunden, ein Ausreißer der Uhr zählt nicht
  if f.avgW == nil && f.np == nil && f.tss == 0 { k.tss = runde(zip(pulsZonen(k, maxPuls: maxPuls), PULSPUNKTE).reduce(0) { $0 + $1.0 / 3600 * $1.1 }) }
  return k
}
