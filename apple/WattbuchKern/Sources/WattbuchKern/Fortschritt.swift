/* Was die Zahlen heißen (nur Apple, Wunsch von Lukas, 23.12.2026: nicht tausend Kurven, sondern wie man sich entwickelt
   und wo man steht). Gemessen wird immer an einem selbst: die letzten sechs Wochen gegen die sechs Wochen, die vor dem
   gewählten Zeitraum endeten. Alles eigene Faustregeln, gespeichert wird nichts. */
import Foundation

public let FENSTER = 42

/* ---------- Damals und heute ---------- */
public struct Schritt: Sendable, Equatable, Identifiable {
  public enum Art: String, Sendable, CaseIterable { case fitness, ftp, sprint, antritt, berg, ausdauer, puls, vo2 }
  public var art: Art, damals: Double, jetzt: Double
  public var id: Art { art }
  /* Anteil, um den es besser wurde (beim Ruhepuls zählt weniger als besser) */
  public var besser: Double { damals > 0 ? (jetzt / damals - 1) * (art == .puls ? -1 : 1) : 0 }
}
public struct Fortschritt: Sendable, Equatable {
  public enum Urteil: String, Sendable { case staerker, aufbau, haelt, abbau, frueh }
  public var urteil: Urteil, schritte: [Schritt], tag: Int   // tag = das Damals, an dem gemessen wird
  public var mehrTraining: Bool?                             // Fitness deutlich höher, deutlich niedriger, sonst nil
  /* Um wie viel stärker (Anteil): die Mitte der vier Dauern, eine gestiegene FTP zählt, wenn sie mehr sagt. Eine gleich
     gebliebene FTP hebt ein Minus nicht auf (sie sinkt nie von selbst). Ein Minus ohne weniger Training heißt nur, dass
     zuletzt nichts voll ausgefahren wurde; das sagt die Anzeige anders als „schwächer“. */
  public var kraft = 0.0
}
/* Das Beste je Dauer aus den sechs Wochen bis zu einem Tag */
public func kurveUm(_ fahrten: [FahrtKurz], _ bis: Int, _ kal: Calendar = .current) -> [Double?] { leistungskurve(fahrten.filter { let t = tagVon($0, kal); return t > bis - FENSTER && t <= bis }, ab: nil, kal) }
/* tage = wie weit das Damals zurückliegt, nil = der Anfang */
public func fortschritt(_ fahrten: [FahrtKurz], _ werte: [Int: GarminTag], heute: Int, tage: Int?, ftp: Double, _ kal: Calendar = .current) -> Fortschritt {
  let erster = fahrten.map { tagVon($0, kal) }.min() ?? heute
  let damals = max(tage.map { heute - $0 } ?? Int.min, erster + FENSTER - 1)
  guard damals <= heute - 14 else { return Fortschritt(urteil: .frueh, schritte: [], tag: damals) }
  var out: [Schritt] = []
  let v = formVerlauf(fahrten, heute: heute, tage: heute - damals + 1, kal), a = v.first?.fitness ?? 0, b = v.last?.fitness ?? 0
  if a >= 1 { out.append(Schritt(art: .fitness, damals: a, jetzt: b)) }
  let ftpDamals = fahrten.filter { tagVon($0, kal) <= damals && $0.ftp > 0 }.max { $0.start < $1.start }?.ftp
  if let f = ftpDamals, ftp > 0 { out.append(Schritt(art: .ftp, damals: f, jetzt: ftp)) }
  let alt = kurveUm(fahrten, damals, kal), neu = kurveUm(fahrten, heute, kal); var kraft: [Double] = []
  for (art, i) in [(Schritt.Art.sprint, 0), (.antritt, 2), (.berg, 4), (.ausdauer, 6)] {
    if let x = alt[i], let y = neu[i], x > 0 { let s = Schritt(art: art, damals: x, jetzt: y); out.append(s); kraft.append(s.besser) }
  }
  func schnitt(_ bis: Int, _ n: Int, _ w: KeyPath<GarminTag, Double?>, ab: Int) -> Double? { let x = (bis - n + 1...bis).compactMap { werte[$0]?[keyPath: w] }; return x.count >= ab ? mittel(x) : nil }
  if let x = schnitt(damals, 14, \.ruhepuls, ab: 5), let y = schnitt(heute, 14, \.ruhepuls, ab: 5) { out.append(Schritt(art: .puls, damals: runde(x), jetzt: runde(y))) }
  if let x = schnitt(damals, 30, \.vo2, ab: 1), let y = schnitt(heute, 30, \.vo2, ab: 1) { out.append(Schritt(art: .vo2, damals: x, jetzt: y)) }
  kraft.sort()
  let mitte = kraft.isEmpty ? 0 : (kraft[(kraft.count - 1) / 2] + kraft[kraft.count / 2]) / 2, k = max(mitte, ftpDamals.map { ftp / $0 - 1 } ?? 0), mehrFtp = ftp > 0 ? ftpDamals.map { ftp / $0 - 1 } ?? 0 : 0
  let mehr: Bool? = b - a >= max(3, a * 0.1) ? true : a - b >= max(3, a * 0.12) ? false : nil
  return Fortschritt(urteil: k >= 0.02 ? .staerker : mehr == true ? .aufbau : mehr == false ? .abbau : .haelt, schritte: out, tag: damals, mehrTraining: mehr, kraft: kraft.isEmpty ? mehrFtp : mehrFtp > 0.005 ? max(mitte, mehrFtp) : mitte)
}

/* ---------- Wo man steht ---------- */
/* Fitness gegen die eigene Vergangenheit. Braucht vier Monate Fahrten, weil die Kurve vorher von null anläuft. */
public enum Rang: Sendable, Equatable { case nie, zuletzt(Int), anteil(Double) }
public func rang(_ fahrten: [FahrtKurz], heute: Int, _ kal: Calendar = .current) -> Rang? {
  guard let erster = fahrten.map({ tagVon($0, kal) }).min(), heute - erster >= 120 else { return nil }
  let v = formVerlauf(fahrten, heute: heute, tage: min(1500, heute - erster + 1), kal), jetzt = v.last?.fitness ?? 0
  guard jetzt >= 5, let hoch = v.map(\.fitness).max() else { return nil }
  guard let t = v.dropLast(28).last(where: { $0.fitness >= jetzt })?.tag else { return jetzt >= hoch * 0.97 ? .nie : .anteil(jetzt / hoch) }
  return heute - t >= 60 && jetzt >= (v.suffix(28).map(\.fitness).max() ?? 0) * 0.97 ? .zuletzt(t) : .anteil(jetzt / hoch)
}
/* Watt je Kilo an der FTP, grobe Stufen für Hobbyfahrer */
public let STUFEN: [(name: String, ab: Double)] = [("Einstieg", 0), ("Solide", 2.0), ("Trainiert", 2.6), ("Stark", 3.2), ("Sehr stark", 3.8), ("Rennfahrer", 4.5)]
public struct Stand: Sendable, Equatable {
  public var stufe: Int, name: String, naechste: String?, fehlt: Double   // fehlt = Watt bis zur nächsten Stufe
  public var anteil: Double                                               // 0…1 über alle Stufen, jede gleich breit
}
public func stand(ftp: Double, gewicht: Double) -> Stand {
  let k = ftp / max(gewicht, 1), i = STUFEN.lastIndex { k >= $0.ab } ?? 0, bis = i + 1 < STUFEN.count ? STUFEN[i + 1].ab : 5.5
  return Stand(stufe: i, name: STUFEN[i].name, naechste: i + 1 < STUFEN.count ? STUFEN[i + 1].name : nil, fehlt: i + 1 < STUFEN.count ? max(1, (bis * gewicht - ftp).rounded(.up)) : 0,
               anteil: (Double(i) + clamp((k - STUFEN[i].ab) / (bis - STUFEN[i].ab), 0, 1)) / Double(STUFEN.count))
}
extension Fahrertyp.Bereich {
  /* was diesen Bereich besser macht */
  public var hilft: String { ["6 × 15 s voll, dazwischen 3 min locker", "6 × 1 min hart, dazwischen 3 min locker", "4 × 4 min hart, dazwischen 3 min locker", "2 × 15 min zügig, dazwischen 5 min locker"][rawValue] }
}

/* ---------- Genug trainiert? ----------
   Die letzten sieben Tage gegen das Gewohnte (Fitness = Punkte je Tag über sechs Wochen). Darunter baut man ab, etwas
   darüber auf, ab dem Anderthalbfachen steigt es zu schnell. */
public struct Wochenlast: Sendable, Equatable {
  public enum Lage: Int, Sendable, CaseIterable { case wenig, haelt, auf, viel
    public var name: String { ["Zu wenig", "Hält", "Baut auf", "Zu viel"][rawValue] } }
  public var punkte: Double, gewohnt: Double
  public var anteil: Double { punkte / gewohnt }
  public var lage: Lage { anteil < 0.8 ? .wenig : anteil < 1.1 ? .haelt : anteil < 1.5 ? .auf : .viel }
  /* lockere Minuten (Grundlage, 52 Punkte je Stunde), bis es aufbaut */
  public var minuten: Double { max(0, ((1.1 * gewohnt - punkte) / 52 * 12).rounded(.up) * 5) }
}
public func wochenlast(_ fahrten: [FahrtKurz], heute: Int, _ kal: Calendar = .current) -> Wochenlast {
  let v = formVerlauf(fahrten, heute: heute, tage: 8, kal)
  return Wochenlast(punkte: v.suffix(7).reduce(0) { $0 + $1.punkte }, gewohnt: 7 * max(15, v.count == 8 ? v[0].fitness : 0))
}
/* Wovon mehr und wovon weniger gut täte (0 = locker, 1 = mittel, 2 = hart) */
extension Verteilung {
  public var rat: (mehr: Int?, weniger: Int?) { hart >= 0.25 ? (0, 2) : mittel >= 0.4 ? (0, 1) : locker >= 0.9 ? (2, nil) : (nil, nil) }
}
/* Wie hart eine Fahrt im Schnitt war: Anteil der FTP = √(Punkte je Stunde / 100) */
extension FahrtKurz { public var haerte: Double { zeit > 0 ? (tss / (zeit / 36)).squareRoot() : 0 }; public var stufe: Int { haerteStufe(haerte) } }
public let HAERTEN = ["Locker", "Grundlage", "Zügig", "Hart"]
public func haerteStufe(_ a: Double) -> Int { a < 0.65 ? 0 : a < 0.78 ? 1 : a < 0.9 ? 2 : 3 }
/* Die Zeit über der Härte als Gebirge: je Zone gleich viele Felder, nach Puls so fein wie der Puls selbst, nach Watt je Zone
   gleichmäßig; danach geglättet. Was unter der ersten Zone liegt, zählt zu ihrem Anfang. */
public func haerteBild(_ fahrten: [FahrtKurz], maxPuls: Double?, je: Int = 8) -> [Double] {
  let n = maxPuls == nil ? ZONEN.count : PULSZONEN.count; var out = [Double](repeating: 0, count: n * je)
  for f in fahrten {
    if let m = maxPuls, !f.pulsBild.isEmpty {
      for (i, s) in f.pulsBild.enumerated() where s > 0 { out[Int(clamp((Double(PULS_AB + i) / max(m, 1) - 0.5) * 10 * Double(je), 0, Double(n * je - 1)))] += Double(s) }
    } else {
      let z = maxPuls == nil ? f.zonen : f.pulsFertig; if z.count == n { for i in z.indices { for k in 0..<je { out[i * je + k] += z[i] / Double(je) } } }
    }
  }
  let weit = Double(je) * (maxPuls == nil ? 0.36 : 0.2)
  return out.indices.map { i in
    var s = 0.0, g = 0.0
    for j in out.indices { let w = exp(-pow(Double(i - j) / weit, 2) / 2); s += out[j] * w; g += w }
    return s / g
  }
}

/* ---------- Ein Tageswert gegen das eigene Normal ---------- */
public struct Einordnung: Sendable, Equatable {
  public var tief: Double, hoch: Double, wert: Double
  public init(tief: Double, hoch: Double, wert: Double) { self.tief = tief; self.hoch = hoch; self.wert = wert }
  /* −1 am unteren Rand des Üblichen, +1 am oberen */
  public var lage: Double { (wert - (tief + hoch) / 2) / max((hoch - tief) / 2, 0.001) }
  public var wort: String { lage > 1 ? "höher als sonst" : lage < -1 ? "niedriger als sonst" : "wie sonst" }
}
/* Schnitt ± Streuung der 60 Tage davor, ab 10 Werten; mindestens = kleinste halbe Breite */
public func einordnung(_ werte: [Tageswert], mindestens: Double) -> Einordnung? {
  guard let l = werte.last else { return nil }
  let v = werte.dropLast().filter { $0.tag >= l.tag - 60 }.map(\.wert); guard v.count >= 10, let m = mittel(v) else { return nil }
  let s = max(mindestens, (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)).squareRoot())
  return Einordnung(tief: m - s, hoch: m + s, wert: l.wert)
}

/* ---------- Was eine Fahrt gebracht hat ---------- */
public struct Wirkung: Sendable, Equatable {
  public var wort: String
  public var staerkste: [Int]        // Stellen aus DAUERN, an denen sie alles aus den 90 Tagen davor übertraf
  public var haerterAls: Double?     // Anteil der Fahrten der 90 Tage davor mit weniger Punkten
  public var davor: [Double?]        // das Beste je Dauer aus den 90 Tagen davor
}
public func wirkung(_ f: FahrtKurz, _ alle: [FahrtKurz], _ kal: Calendar = .current) -> Wirkung {
  let t = tagVon(f, kal), v = alle.filter { $0.id != f.id && $0.start < f.start && tagVon($0, kal) >= t - 90 }, davor = leistungskurve(v, ab: nil, kal)
  return Wirkung(wort: HAERTEN[f.stufe], staerkste: DAUERN.indices.filter { i in f.bestes.indices.contains(i) && f.bestes[i].map { x in davor[i].map { x > $0 } ?? false } ?? false },
                 haerterAls: v.count >= 5 ? Double(v.filter { $0.tss < f.tss }.count) / Double(v.count) : nil, davor: davor)
}
