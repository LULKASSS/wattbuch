/* Saison, übertragen aus src/kern/saison.ts: ein Ziel (eine FTP bis zu einem Datum oder eine lange Tour), daraus Wochen
   mit einem Pensum in Punkten und für jeden Tag eine Fahrt: eine Art (locker, Grundlage, zügig, lang), eine Zielleistung
   und eine Dauer. Der Plan steht nicht fest im Kalender: Jeden Tag wird aus dem, was diese Woche wirklich gefahren wurde,
   neu gerechnet, was heute passt. Dazu der Rest aus src/kern/form.ts: Meilensteine, Entwicklung der FTP, Zeiträume. */
import Foundation

public struct Saison: Codable, Sendable, Equatable {
  public enum Art: String, Codable, Sendable { case ftp, tour }
  public var art: Art
  public var ziel: Double            // Watt oder Kilometer
  public var bis: String             // Tag des Ziels, JJJJ-MM-TT
  public var von: String             // Tag, an dem die Saison angelegt wurde
  public var ftp0: Double            // FTP zu Beginn
  public var last0: Double           // Punkte pro Woche, die zu Beginn gewohnt waren
  public var tage: Double?           // eigene Vorgabe: Fahrten pro Woche …
  public var minuten: Double?        // … und Minuten je Fahrt
  public init(art: Art, ziel: Double, bis: String, von: String, ftp0: Double, last0: Double, tage: Double? = nil, minuten: Double? = nil) {
    self.art = art; self.ziel = ziel; self.bis = bis; self.von = von; self.ftp0 = ftp0; self.last0 = last0; self.tage = tage; self.minuten = minuten
  }
  var eigen: Bool { (tage ?? 0) != 0 && (minuten ?? 0) != 0 }
}
public struct Woche: Sendable, Equatable {
  public enum Art: String, Sendable { case aufbau, ruhe, ziel }
  public var nr: Int, mo: Int, soll: Double, art: Art
}
public enum Tagesart: String, Sendable, CaseIterable {
  case frei, locker, grundlage, zuegig, lang, test
  public var name: String { switch self { case .frei: "Frei"; case .locker: "Locker"; case .grundlage: "Grundlage"; case .zuegig: "Zügig"; case .lang: "Lang"; case .test: "FTP-Test" } }
  public var anteil: Double { switch self { case .frei: 0.6; case .locker: 0.62; case .grundlage: 0.72; case .zuegig: 0.85; case .lang: 0.68; case .test: 0.5 } }
  public var oben: Double { switch self { case .frei, .locker: 0.75; case .grundlage: 0.85; case .zuegig: 1; case .lang: 0.8; case .test: 1.5 } }
  /* wofür die Fahrt gut ist, und woran man merkt, dass man richtig liegt */
  public var bringt: String { switch self { case .frei: "Pausen machen dich stärker"; case .locker: "Erholt die Beine"; case .grundlage: "Baut Ausdauer auf"; case .zuegig: "Hebt deine FTP"; case .lang: "Macht dich ausdauernd"; case .test: "Misst deine FTP" } }
  public var gefuehl: String { switch self { case .frei: ""; case .locker: "Reden geht ganz leicht"; case .grundlage, .lang: "Reden geht in ganzen Sätzen"; case .zuegig: "Reden geht nur in kurzen Sätzen"; case .test: "Am Ende geht nichts mehr" } }
  var min: (Double, Double) { switch self { case .frei: (30, 45); case .locker: (30, 60); case .grundlage: (40, 100); case .zuegig: (35, 75); case .lang: (75, 180); case .test: (25, 25) } }
}
/* Warum der Plan an einem Tag genau das vorsieht. Die Worte passen auf heute und auf kommende Tage der Vorschau. */
public enum Grund: String, Sendable {
  case gefahren, genug, muede, pause, messen, zielnah, schonen, nachhart, hart, lang, ziel, basis
  public var text: String {
    switch self {
    case .gefahren: "Heute schon gefahren"; case .genug: "Für diese Woche reicht es"; case .muede: "Die Beine sind sehr müde"; case .pause: "Zwei Fahrtage liegen davor"
    case .messen: "Ruhige Woche, gut zum Messen"; case .zielnah: "Dein Ziel ist fast da"; case .schonen: "Die Beine sind noch müde"; case .nachhart: "Der Tag davor ist hart"
    case .hart: "Eine harte Fahrt fehlt noch"; case .lang: "Die lange Fahrt der Woche"; case .ziel: "Zielwoche, da bleibst du frisch"; case .basis: "Genug Hartes in dieser Woche"
    }
  }
}
public struct Tagesplan: Sendable, Equatable {
  public var woche: Woche, wochen: Int, soll: Double, ist: Double, fahrtenSoll: Int, fahrtenIst: Int
  public var art: Tagesart, erledigt: Bool, anteil: Double   // Anteil der FTP als Grundleistung
  public var watt: Double, minuten: Double, vorbei: Bool, grund: Grund   // grund: warum gerade das
}

/* Tag aus JJJJ-MM-TT und zurück */
public func tagAus(_ iso: String) -> Int {
  let t = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
  guard t.count == 3 else { return 0 }
  var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
  return Int((utc.date(from: DateComponents(year: t[0], month: t[1], day: t[2]))!.timeIntervalSince1970 / 86400).rounded())
}
public func isoTag(_ tag: Int) -> String { String(isoText(Date(timeIntervalSince1970: Double(tag) * 86400)).prefix(10)) }

/* Gewohntes Pensum: Punkte pro Woche im Schnitt der letzten sechs ganzen Wochen */
public func gewohnt(_ fahrten: [FahrtKurz], heute: Int, _ kal: Calendar = .current) -> Double {
  let mo = montag(heute); var s = 0.0
  for k in 1...6 { s += wocheIst(fahrten, mo: mo - 7 * k, kal).punkte }
  return s / 6
}
public let PKT_H = 55.0   // Punkte je Stunde im Mittel der Tagesarten
/* Wochen der Saison: drei Wochen Aufbau (je +6 %), dann eine ruhigere (60 %), die Woche des Ziels halb. Mit eigener
   Vorgabe bleibt die Zeit je Woche gleich (Fahrten × Minuten), ohne wächst das Pensum. */
public func wochen(_ s: Saison) -> [Woche] {
  let a = montag(tagAus(s.von)), b = montag(max(tagAus(s.bis), tagAus(s.von))), n = ganz(Double(b - a) / 7) + 1
  let eigen = s.eigen ? s.tage! * s.minuten! / 60 * PKT_H : 0
  let basis = eigen != 0 ? eigen : clamp(s.last0 * 1.1, 150, 700)
  var out: [Woche] = [], stufe = 0
  for i in 0..<n {
    let art: Woche.Art = i == n - 1 && n > 1 ? .ziel : i % 4 == 3 ? .ruhe : .aufbau
    let voll = eigen != 0 ? eigen : basis * min(1.6, pow(1.06, Double(stufe)))
    out.append(Woche(nr: i + 1, mo: a + 7 * i, soll: runde(voll * (art == .ziel ? 0.5 : art == .ruhe ? 0.6 : 1)), art: art))
    if art == .aufbau { stufe += 1 }
  }
  return out
}
private func anteilVon(_ f: FahrtKurz) -> Double { f.zeit > 0 ? (f.tss * 36 / f.zeit).squareRoot() : 0 }

/* mitTest: der Plan darf einen FTP-Test hinlegen (ruhige Woche, kurz vor dem Ziel) */
public func tagesplan(_ s: Saison, _ fahrten: [FahrtKurz], heute: Int, ftp: Double, mitTest: Bool = false, _ kal: Calendar = .current) -> Tagesplan {
  let W = wochen(s), w = W.first { $0.mo == montag(heute) } ?? (heute < W[0].mo ? W[0] : W[W.count - 1])
  let vorbei = heute > tagAus(s.bis), mo = montag(heute), wt = wochentag(heute)
  let ist = wocheIst(fahrten, mo: mo, bis: heute, kal), F = form(fahrten, heute: heute, kal)
  func am(_ t: Int) -> [FahrtKurz] { fahrten.filter { tagVon($0, kal) == t } }
  /* Fahrtage pro Woche: wie zuletzt gewohnt, zwischen drei und fünf */
  var tage = 0; for k in 1...6 { tage += wocheIst(fahrten, mo: mo - 7 * k, kal).tage }
  let gew = runde(Double(tage) / 6)
  let fahrtenSoll = Int(s.eigen ? clamp(runde(s.tage!), 1, 7) : clamp(gew == 0 ? 3 : gew, 3, 5)), eigen = s.eigen ? s.minuten! : 0
  let rest = w.soll - ist.punkte, uebrig = 7 - wt, offen = max(0, fahrtenSoll - ist.tage)
  let erledigt = !am(heute).isEmpty
  func hart(_ t: Int) -> Bool { am(t).contains { anteilVon($0) >= 0.8 } }
  var art: Tagesart, punkte = 0.0, grund = Grund.pause
  if erledigt || offen == 0 || rest < (eigen != 0 ? 4 : 15) || F.form < -30 { art = .frei; grund = erledigt ? .gefahren : F.form < -30 ? .muede : .genug }
  else if offen < uebrig && !am(heute - 1).isEmpty && !am(heute - 2).isEmpty { art = .frei }   // nach zwei Tagen ein Ruhetag, wenn die Woche es hergibt
  else {
    punkte = clamp(rest / Double(min(offen, uebrig)), eigen != 0 ? 5 : 30, 140)   // mehr Fahrten als Tage gehen nicht mehr: die übrigen werden länger
    let letzterTest = fahrten.filter { ($0.ftpTest ?? 0) != 0 }.map { tagVon($0, kal) }.max() ?? -1_000_000_000
    let zuegig = fahrten.filter { let t = tagVon($0, kal); return t >= mo && t <= heute && anteilVon($0) >= 0.8 }.count
    if mitTest && s.art == .ftp && w.art != .aufbau && heute - letzterTest > 21 && F.form > -15 && (w.art == .ruhe ? wt >= 4 : tagAus(s.bis) - heute <= 3) { art = .test; grund = w.art == .ruhe ? .messen : .zielnah }
    else if F.form < -18 || hart(heute - 1) { art = .locker; grund = F.form < -18 ? .schonen : .nachhart }
    else if zuegig < (s.art == .ftp ? 2 : 1) && w.art != .ziel { art = .zuegig; grund = .hart }
    else if (wt >= 5 || offen == 1) && w.art == .aufbau { art = .lang; grund = .lang; punkte = min(max(rest, 30), punkte * 1.5) }
    else { art = .grundlage; grund = w.art == .ziel ? .ziel : .basis }
  }
  let lang = s.art == .tour && art == .lang ? 240 : art.min.1
  /* mit eigener Vorgabe bleibt jede Fahrt nah an den gewünschten Minuten (die lange bis zum Anderthalbfachen) */
  let lo = eigen != 0 ? max(10, eigen * 0.75) : art.min.0, hi = eigen != 0 ? eigen * (art == .lang ? 1.5 : 1.2) : lang
  let minuten = art == .frei ? 30 : art == .test ? 25 : max(10, runde(clamp(punkte / (art.anteil * art.anteil * 100) * 60, lo, hi) / 5) * 5)
  return Tagesplan(woche: w, wochen: W.count, soll: w.soll, ist: runde(ist.punkte), fahrtenSoll: fahrtenSoll, fahrtenIst: ist.tage, art: art, erledigt: erledigt, anteil: art.anteil, watt: w5(ftp * art.anteil), minuten: minuten, vorbei: vorbei, grund: grund)
}

/* Plan von `von` bis `bis` (Tage). Vergangene Tage zeigen, was gefahren wurde; heute und die kommenden, was der Plan
   vorsieht. Die kommenden sind eine Vorschau: Es wird angenommen, dass jede geplante Fahrt so gefahren wird. */
public struct Plantag: Sendable, Equatable, Identifiable {
  public var tag: Int, heute: Bool, gefahren: Bool, art: Tagesart, minuten: Double, watt: Double, km: Double, grund: Grund?   // grund: nur wo der Plan etwas vorsieht
  public var id: Int { tag }
  public init(tag: Int, heute: Bool, gefahren: Bool, art: Tagesart, minuten: Double, watt: Double, km: Double, grund: Grund? = nil) { self.grund = grund; self.tag = tag; self.heute = heute; self.gefahren = gefahren; self.art = art; self.minuten = minuten; self.watt = watt; self.km = km }
}
public func planTage(_ s: Saison, _ fahrten: [FahrtKurz], heute: Int, ftp: Double, von: Int, bis: Int, mitTest: Bool = false, _ kal: Calendar = .current) -> [Plantag] {
  var out: [Plantag] = [], F = fahrten
  guard von <= bis else { return out }
  for d in von...bis {
    let am = fahrten.filter { tagVon($0, kal) == d }
    if !am.isEmpty { out.append(Plantag(tag: d, heute: d == heute, gefahren: true, art: .frei, minuten: runde(am.reduce(0) { $0 + $1.zeit } / 60), watt: 0, km: am.reduce(0) { $0 + $1.km })); continue }
    if d < heute || d > tagAus(s.bis) { out.append(Plantag(tag: d, heute: false, gefahren: false, art: .frei, minuten: 0, watt: 0, km: 0)); continue }
    let p = tagesplan(s, F, heute: d, ftp: ftp, mitTest: mitTest, kal), frei = p.art == .frei
    out.append(Plantag(tag: d, heute: d == heute, gefahren: false, art: p.art, minuten: frei ? 0 : p.minuten, watt: frei ? 0 : p.watt, km: 0, grund: p.grund))
    if !frei {   // ein geplanter Test zählt als gemacht, sonst stünde er morgen wieder da
      var f = FahrtKurz(id: "plan\(d)", start: isoTag(d) + "T12:00:00.000Z", name: "", zeit: p.minuten * 60, km: 0, hm: 0, avgW: p.watt, tss: p.minuten / 60 * p.anteil * p.anteil * 100, ftpTest: p.art == .test ? 1 : nil)
      f.tag = d; F.append(f)
    }
  }
  return out
}
public func wochenplan(_ s: Saison, _ fahrten: [FahrtKurz], heute: Int, ftp: Double, mitTest: Bool = false, _ kal: Calendar = .current) -> [Plantag] {
  planTage(s, fahrten, heute: heute, ftp: ftp, von: montag(heute), bis: montag(heute) + 6, mitTest: mitTest, kal)
}
/* Eine geplante Fahrt zum Anschauen: was der Coach daraus macht (Einrollen in Sekunden), der Deckel am Berg und die Punkte */
public struct Einheit: Sendable, Equatable {
  public var einrollen: Double, von: Double, watt: Double, oben: Double, punkte: Double
  /* Zielleistung in der Minute m (nur fürs Bild) */
  public func ziel(_ m: Double) -> Double { watt == 0 ? von + 20 * m.rounded(.down) : von + (watt - von) * clamp(m * 60 / max(einrollen, 1), 0, 1) }
}
public func einheit(_ t: Plantag, ftp: Double) -> Einheit? {
  guard !t.gefahren, t.minuten > 0, t.art != .frei else { return nil }
  if t.art == .test { return Einheit(einrollen: 0, von: Rampe(ftp: ftp).start, watt: 0, oben: 0, punkte: 0) }
  return Einheit(einrollen: einrollzeit(t.minuten * 60), von: w5(min(ftp * 0.5, t.watt)), watt: t.watt, oben: runde(ftp * t.art.oben), punkte: runde(t.minuten / 60 * t.art.anteil * t.art.anteil * 100))
}
/* Wie sich die Fitness weiter entwickelt, wenn jede geplante Fahrt gefahren wird: ein Wert je Tag ab morgen, höchstens
   bis zum Ende der Saison (nur Apple, für den Weg vor einem am iPhone) */
public func fitnessVoraus(_ s: Saison, _ fahrten: [FahrtKurz], heute: Int, ftp: Double, tage: Int, _ kal: Calendar = .current) -> [Double] {
  let bis = min(tagAus(s.bis), heute + tage); guard bis > heute else { return [] }
  var c = form(fahrten, heute: heute, tage: 1, kal).fitness, out: [Double] = []
  for t in planTage(s, fahrten, heute: heute, ftp: ftp, von: heute, bis: bis, kal) {
    let p = t.gefahren ? 0 : t.minuten / 60 * pow(t.watt / max(ftp, 1), 2) * 100
    if t.tag == heute { c += p / 42 } else { c += (p - c) / 42; out.append(c) }   // die Punkte von heute fehlen noch, der Tag selbst ist schon gerechnet
  }
  return out
}
/* Wohin die FTP mit einer Vorgabe (Fahrten pro Woche, Minuten je Fahrt) bis zum Zieltag etwa kommt. Bewusst vorsichtig
   und nur eine Schätzung: je Punkt Fitness mehr 0,6 % FTP, höchstens 20 % und höchstens 1 % je Woche; je Punkt weniger
   0,4 % Verlust, höchstens 10 %. */
public func schaetzeFtp(_ ftp: Double, fitness: Double, tage: Double, minuten: Double, wochenBis: Double) -> Double {
  let ziel = tage * minuten / 60 * PKT_H / 7, dann = ziel + (fitness - ziel) * exp(-wochenBis * 7 / 42), d = dann - fitness
  let anteil = d >= 0 ? min(d * 0.006, 0.2, wochenBis * 0.01) : max(d * 0.004, -0.1)
  return runde(ftp * (1 + anteil))
}
/* Umgekehrt: wie viele Stunden je Woche es für ein FTP-Ziel etwa braucht (nil: in der Zeit nicht zu schaffen) */
public func stundenFuer(_ ftp: Double, fitness: Double, zielFtp: Double, wochenBis: Double) -> Double? {
  if zielFtp <= ftp { return 0 }
  var h = 0.5
  while h <= 20 { if schaetzeFtp(ftp, fitness: fitness, tage: 1, minuten: h * 60, wochenBis: wochenBis) >= zielFtp { return h }; h += 0.25 }
  return nil
}
/* Wie weit das Ziel ist (0 bis 1): FTP zwischen Start und Ziel, bei der Tour die längste Fahrt seit Beginn */
public func fortschritt(_ s: Saison, _ fahrten: [FahrtKurz], ftp: Double, _ kal: Calendar = .current) -> (anteil: Double, jetzt: Double) {
  if s.art == .ftp { return (s.ziel > s.ftp0 ? clamp((ftp - s.ftp0) / (s.ziel - s.ftp0), 0, 1) : 1, ftp) }
  var km = 0.0; for f in fahrten where tagVon(f, kal) >= tagAus(s.von) && f.km > km { km = f.km }
  return (clamp(km / max(s.ziel, 1), 0, 1), runde(km))
}

/* ---------- Aus form.ts ---------- */
/* Was unterwegs geschafft wurde, neueste zuerst: längste Fahrt, beste 20 Minuten, FTP-Tests, runde Zahlen */
public struct Meilenstein: Sendable, Equatable, Identifiable {
  public enum Art: String, Sendable { case test, km, watt, zahl }
  public var start: String, text: String, art: Art, fahrt: String
  public var id: String { fahrt + art.rawValue }
}
public func meilensteine(_ fahrten: [FahrtKurz], hoechstens: Int = 6) -> [Meilenstein] {
  var out: [Meilenstein] = [], km = 0.0, b20 = 0.0, n = 0
  for f in fahrten.sorted(by: { $0.start < $1.start }) {
    n += 1
    if let t = f.ftpTest, t != 0 { out.append(Meilenstein(start: f.start, text: "FTP-Test: \(fmt(t)) W", art: .test, fahrt: f.id)) }
    if f.km >= 20 && f.km > km * 1.05 { if km != 0 { out.append(Meilenstein(start: f.start, text: "Längste Fahrt: \(fmt(f.km)) km", art: .km, fahrt: f.id)) }; km = f.km }
    if let b = f.b20, b != 0, b > b20 * 1.02 { if b20 != 0 { out.append(Meilenstein(start: f.start, text: "Beste 20 Minuten: \(fmt(b)) W", art: .watt, fahrt: f.id)) }; b20 = b }
    if n % 50 == 0 { out.append(Meilenstein(start: f.start, text: "\(n). Fahrt", art: .zahl, fahrt: f.id)) }
  }
  return Array(out.reversed().prefix(hoechstens))
}
/* Wofür die besten 20 Minuten der letzten sechs Wochen sprechen (95 %), wenn das über der eingetragenen FTP liegt.
   seit: nur Fahrten nach diesem Zeitpunkt (seit die FTP zuletzt gesetzt wurde). */
public func ftpHinweis(_ fahrten: [FahrtKurz], heute: Int, ftp: Double, seit: String? = nil, _ kal: Calendar = .current) -> Double? {
  var b = 0.0
  for f in fahrten { if let x = f.b20, tagVon(f, kal) > heute - 42, x > b, seit == nil || seit!.isEmpty || f.start > seit! { b = x } }
  let w = runde(b * 0.95)
  return w >= ftp + 3 ? w : nil
}
/* Entwicklung der FTP: jede Änderung, abgelesen an der FTP, die bei den Fahrten galt, am Ende der heutige Wert */
public struct FtpPunkt: Sendable, Equatable { public var start: String, ftp: Double }
public func ftpVerlauf(_ fahrten: [FahrtKurz], ftpJetzt: Double, jetzt: String = isoText(Date())) -> [FtpPunkt] {
  var out: [FtpPunkt] = []
  for f in fahrten.sorted(by: { $0.start < $1.start }) where f.ftp != 0 && out.last?.ftp != f.ftp { out.append(FtpPunkt(start: f.start, ftp: f.ftp)) }
  if out.last?.ftp != ftpJetzt { out.append(FtpPunkt(start: jetzt, ftp: ftpJetzt)) }
  return out
}
/* Fahrten nach Woche, Monat oder Jahr zusammengezählt: die letzten n Zeiträume bis heute, der älteste zuerst */
public enum ZeitArt: String, Sendable, CaseIterable { case woche, monat, jahr }
public struct Zeitraum: Sendable, Equatable, Identifiable {
  public var name: String, kurz: String, von: Int, bis: Int, km = 0.0, sek = 0.0, hm = 0.0, n = 0
  public var id: Int { von }
}
public func zeitraeume(_ fahrten: [FahrtKurz], _ art: ZeitArt, heute: Int, n: Int, _ kal: Calendar = .current) -> [Zeitraum] {
  var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
  let c = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(heute) * 86400)), J = c.year!, M = c.month! - 1
  func tag(_ j: Int, _ m: Int, _ t: Int) -> Int { Int((utc.date(from: DateComponents(year: j, month: m + 1, day: t))!.timeIntervalSince1970 / 86400).rounded()) }
  let MON = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
  func kurzTag(_ t: Int) -> String { let d = utc.dateComponents([.month, .day], from: Date(timeIntervalSince1970: Double(t) * 86400)); return "\(d.day!).\(d.month!)." }
  var out: [Zeitraum] = []
  for i in stride(from: n - 1, through: 0, by: -1) {
    switch art {
    case .woche: let von = montag(heute) - 7 * i; out.append(Zeitraum(name: "\(kurzTag(von)) bis \(kurzTag(von + 6))", kurz: kurzTag(von), von: von, bis: von + 6))
    case .monat:
      let m = M - i, j = J + Int((Double(m) / 12).rounded(.down)), mm = ((m % 12) + 12) % 12
      out.append(Zeitraum(name: "\(MON[mm]) \(j)", kurz: String(MON[mm].prefix(3)), von: tag(j, mm, 1), bis: tag(mm == 11 ? j + 1 : j, (mm + 1) % 12, 1) - 1))
    case .jahr: out.append(Zeitraum(name: String(J - i), kurz: String(J - i), von: tag(J - i, 0, 1), bis: tag(J - i, 11, 31)))
    }
  }
  for f in fahrten { let t = tagVon(f, kal); if let k = out.firstIndex(where: { t >= $0.von && t <= $0.bis }) { out[k].km += f.km; out[k].sek += f.zeit; out[k].hm += f.hm; out[k].n += 1 } }
  return out
}
