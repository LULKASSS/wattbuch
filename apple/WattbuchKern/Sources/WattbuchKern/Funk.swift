/* Bluetooth ohne Bluetooth: Pakete von Rolle (FTMS 0x1826, sonst Leistungsmesser 0x1818), Powermeter (0x1818), Pulsgurt (0x180D) und
   Trittfrequenzsensor (0x1816) lesen, Werte glätten, Befehle an die Rolle bilden. Auswertung wie in der alten App.
   Alles hier ist reine Rechnung mit hereingereichter Uhr (Sekunden), damit es sich ohne Geräte testen lässt. */

public struct Messwert: Sendable, Equatable {
  public var pow: Double?, cad: Double?, hr: Double?
  public init(pow: Double? = nil, cad: Double? = nil, hr: Double? = nil) { self.pow = pow; self.cad = cad; self.hr = hr }
}
public struct Kurbelstand: Sendable, Equatable { public var rev: Int, t: Int }

public enum Paket {
  private struct Kaputt: Error {}
  private static func u8(_ b: [UInt8], _ o: Int) throws -> Int { guard o >= 0, o < b.count else { throw Kaputt() }; return Int(b[o]) }
  private static func u16(_ b: [UInt8], _ o: Int) throws -> Int { try u8(b, o) | (try u8(b, o + 1) << 8) }
  private static func i16(_ b: [UInt8], _ o: Int) throws -> Int { Int(Int16(truncatingIfNeeded: try u16(b, o))) }

  /* Indoor Bike Data (0x2AD2): Trittfrequenz, Leistung, Puls. nil = kaputtes Paket, überspringen */
  public static func indoorBike(_ b: [UInt8]) -> Messwert? {
    do {
      let f = try u16(b, 0); var o = 2, r = Messwert()
      if f & 1 == 0 { o += 2 }
      if f & 2 != 0 { o += 2 }
      if f & 4 != 0 { r.cad = runde(Double(try u16(b, o)) / 2); o += 2 }
      if f & 8 != 0 { if f & 4 == 0 { r.cad = runde(Double(try u16(b, o)) / 2) }; o += 2 }
      if f & 16 != 0 { o += 3 }
      if f & 32 != 0 { o += 2 }
      if f & 64 != 0 { r.pow = Double(try i16(b, o)); o += 2 }
      if f & 128 != 0 { o += 2 }
      if f & 256 != 0 { o += 5 }
      if f & 512 != 0 { r.hr = Double(try u8(b, o)) }
      return r
    } catch { return nil }
  }
  /* Cycling Power Measurement (0x2A63): Leistung und Kurbelumdrehungen */
  public static func leistung(_ b: [UInt8]) -> (pow: Double, kurbel: Kurbelstand?)? {
    do {
      let f = try u16(b, 0), p = Double(try i16(b, 2)); var o = 4
      if f & 1 != 0 { o += 1 }; if f & 4 != 0 { o += 2 }; if f & 16 != 0 { o += 6 }
      return (p, f & 32 != 0 ? Kurbelstand(rev: try u16(b, o), t: try u16(b, o + 2)) : nil)
    } catch { return nil }
  }
  /* CSC Measurement (0x2A5B): Kurbelumdrehungen */
  public static func kurbel(_ b: [UInt8]) -> Kurbelstand? {
    do {
      let f = try u8(b, 0); var o = 1
      if f & 1 != 0 { o += 6 }
      return f & 2 != 0 ? Kurbelstand(rev: try u16(b, o), t: try u16(b, o + 2)) : nil
    } catch { return nil }
  }
  /* Heart Rate Measurement (0x2A37) */
  public static func puls(_ b: [UInt8]) -> Double? { (try? (u8(b, 0) & 1 != 0 ? u16(b, 1) : u8(b, 1))).map(Double.init) }
  /* Antwort des Control Point (0x2AD9): Rolle verweigert die Steuerung */
  public static func abgelehnt(_ b: [UInt8]) -> Bool { b.count >= 3 && b[0] == 0x80 && b[1] == 0x00 && b[2] != 1 }
}

/* Kurbelumdrehungen mit Zeitstempel (1/1024 s) → Trittfrequenz */
public struct Kurbel: Sendable {
  private var letzte: (rev: Int, t: Int, at: Double)?
  public init() {}
  public mutating func aus(_ k: Kurbelstand, jetzt: Double) -> Double? {
    var cad: Double?
    if let L = letzte, k.rev != L.rev {
      let dr = (k.rev - L.rev + 65536) % 65536, dt = Double((k.t - L.t + 65536) % 65536) / 1024
      if dt > 0 && dr < 10 { cad = runde(Double(dr) / dt * 60) }
    } else if let L = letzte, jetzt - L.at > 2.5 { cad = 0 }
    if letzte == nil || k.rev != letzte!.rev { letzte = (k.rev, k.t, jetzt) }
    return cad
  }
}

/* Die letzten Werte der Geräte: Leistung über 5 s, Puls, Trittfrequenz.
   Ist ein Powermeter verbunden, zählt seine Leistung; die der Rolle dient dann nur noch dem Abgleich (unten).
   Trittfrequenz: eigener Sensor vor Powermeter vor Rolle, je nachdem, wer in den letzten 3 s etwas geliefert hat. */
public struct Messpuffer: Sendable {
  private var raw: [(t: Double, v: Double)] = [], rolle: [(t: Double, v: Double)] = []
  private var hr = 0.0, tH = 0.0, cadGesehen = false
  private var cad: [GeraetArt: (v: Double, t: Double)] = [:]
  public private(set) var faktor = 1.0      // Rolle durch Powermeter, langsam geglättet
  public init() {}
  /* Puls der Rolle zählt nur, solange kein Gurt verbunden ist */
  public mutating func feed(_ r: Messwert, von: GeraetArt, stand: [GeraetArt: GeraetStand], jetzt: Double) {
    let pm = stand[.leistung] == .an
    if let p = r.pow, p.isFinite {
      if von == .leistung || !pm { raw.append((jetzt, max(0, p))) } else { rolle.append((jetzt, max(0, p))) }
      if von == .leistung && pm { gleicheAb(jetzt) }
    }
    if let c = r.cad, c.isFinite { cad[von] = (c, jetzt); if c > 0 { cadGesehen = true } }
    if let h = r.hr, h.isFinite, h > 0, von == .puls || stand[.puls] != .an { hr = h; tH = jetzt }
    while let e = raw.first, jetzt - e.t > 5 { raw.removeFirst() }
    while let e = rolle.first, jetzt - e.t > 5 { rolle.removeFirst() }
  }
  public mutating func leereWatt() { raw = []; rolle = [] }
  private static func seit(_ l: [(t: Double, v: Double)], _ s: Double, _ jetzt: Double) -> Double? {
    var sum = 0.0, n = 0.0
    for x in l where jetzt - x.t <= s { sum += x.v; n += 1 }
    return n > 0 ? sum / n : nil
  }
  private func seit(_ s: Double, _ jetzt: Double) -> Double? { Self.seit(raw, s, jetzt) }
  /* Abgleich: Die Rolle regelt „Watt halten“ nach ihrer eigenen Messung. Misst sie anders als das Powermeter, wird
     ihr Ziel um das Verhältnis beider verschoben, damit das Powermeter das Ziel zeigt. Nur im Tritt (beide ≥ 80 W),
     über etwa eine halbe Minute geglättet, höchstens ±15 %. */
  private mutating func gleicheAb(_ jetzt: Double) {
    guard let r = Self.seit(rolle, 3, jetzt), let p = seit(3, jetzt), r >= 80, p >= 80 else { return }
    faktor = min(1.15, max(0.85, faktor + (r / p - faktor) * 0.02))
  }
  /* Was der Rolle als Zielleistung geschickt wird, damit das Powermeter `ziel` zeigt */
  public func ergFuer(_ ziel: Double, powermeter: Bool) -> Double { powermeter ? runde(ziel * faktor) : ziel }
  /* Sekunden seit dem letzten Wert der Leistung (für den Wachhund) */
  public func stilleWatt(_ jetzt: Double) -> Double? { raw.last.map { jetzt - $0.t } }
  /* Misst die Rolle neben dem Powermeter gerade Tritt (≥ 30 W in den letzten 3 s)? Dann ist ein stummes Powermeter weg. */
  public func rolleTritt(_ jetzt: Double) -> Bool { (Self.seit(rolle, 3, jetzt) ?? 0) >= 30 }
  /* Angezeigte Leistung: Schnitt der letzten 2 s */
  public func watt(rolleAn: Bool, _ jetzt: Double) -> Double? { rolleAn ? seit(2, jetzt) ?? 0 : nil }
  /* Letzter gemeldeter Wert, ohne Glättung (für schnelle Entscheidungen wie den Abbruch im Countdown) */
  public func wattJetzt(rolleAn: Bool, _ jetzt: Double) -> Double? {
    guard rolleAn else { return nil }
    if let l = raw.last, jetzt - l.t < 1.5 { return l.v }
    return 0
  }
  /* Leistung für die Aufnahme: letzte gute Sekunde */
  public func wattSekunde(_ jetzt: Double) -> Double { (seit(1.1, jetzt) ?? seit(3, jetzt)).map(runde) ?? 0 }
  public func puls(_ jetzt: Double) -> Double? { hr > 0 && jetzt - tH <= 5 ? hr : nil }
  public func kadenz(_ jetzt: Double) -> Double? {
    guard cadGesehen else { return nil }
    for a in [GeraetArt.kadenz, .leistung, .rolle] { if let c = cad[a], jetzt - c.t <= 3 { return c.v } }
    return nil
  }
}

/* Steuerung der Rolle (FTMS Control Point): Steigung der Strecke (Prozent, schon mit Steigungsstärke) oder feste
   Zielleistung. Beides zugleich geht nicht: erg gesetzt = Zielleistung, sonst Steigung. Gibt die Befehle zurück, die
   jetzt zu schreiben sind (leer = nichts Neues). */
public struct Steuerung: Sendable {
  private enum Gesendet: Equatable { case nichts, erg(Double), grade(Double) }
  private var ctrl = false, gesendet = Gesendet.nichts, tGesendet = 0.0
  public private(set) var verweigert = false
  public init() {}
  public mutating func abgelehnt() { ctrl = false; verweigert = true }
  public mutating func neu() { ctrl = false; verweigert = false; gesendet = .nichts }
  public mutating func befehle(grade: Double, erg: Double?, jetzt: Double) -> [[UInt8]] {
    if verweigert { return [] }
    var out: [[UInt8]] = [], force = false
    if !ctrl { out += [[0x00], [0x07]]; ctrl = true; force = true }   // Steuerung anfordern, starten
    if let erg {
      if force || gesendet != .erg(erg) {
        let t = Int(min(2000, max(0, runde(erg))))
        out.append([0x05, UInt8(t & 255), UInt8((t >> 8) & 255)]); gesendet = .erg(erg); tGesendet = jetzt
      }
    } else {
      let g = runde(grade * 10) / 10
      var alt: Double?; if case .grade(let x) = gesendet { alt = x }
      if force || alt == nil || abs(g - alt!) >= 0.2 || (jetzt - tGesendet > 8 && g != alt!) {
        let gi = Int(runde(g * 100)) & 0xffff   // 0,01 %, int16
        out.append([0x11, 0, 0, UInt8(gi & 255), UInt8((gi >> 8) & 255), 40, 51]); gesendet = .grade(g); tGesendet = jetzt   // Wind 0, Crr 0,004, Cw 0,51
      }
    }
    return out
  }
}
