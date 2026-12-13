/* Gemeinsame Datenformen. Fahrten bleiben im Format der alten App (ein Wert pro Sekunde), damit alle Apps
   dieselben Zeilen im Konto lesen können. Die Namen der Felder sind die der JSON-Dateien. */
import Foundation

public struct Strecke: Codable, Sendable, Equatable, Identifiable {
  public struct Fav: Codable, Sendable, Equatable { public var n: Double }
  public struct Teil: Codable, Sendable, Equatable { public var aus: String; public var von: Double; public var bis: Double }
  public var id: String
  public var name: String
  public var dist: Double            // Länge in m
  public var step: Double?           // Abstand der Höhenpunkte in m (25)
  public var gain: Double            // Höhenmeter
  public var ele: [Double]           // Höhe alle step Meter
  public var line: [[Double]]        // Breite, Länge (ausgedünnt)
  public var gen: String?
  public var fav: Fav?
  public var teil: Teil?             // Teilrunde: Abschnitt einer langen Strecke
  public var plan: Bool?             // für einen Tag der Saison angelegt und noch nie gefahren
  public var test: Bool?             // flache Bahn für den FTP-Test, keine Runde der Lobby
  public var frei: Bool?             // freie Fahrt: flache Schleife ohne Ende, keine Runde der Lobby

  public init(id: String, name: String, dist: Double, step: Double? = 25, gain: Double, ele: [Double], line: [[Double]], gen: String? = nil, test: Bool? = nil, frei: Bool? = nil) {
    self.id = id; self.name = name; self.dist = dist; self.step = step; self.gain = gain; self.ele = ele; self.line = line; self.gen = gen; self.test = test; self.frei = frei
  }
}

public struct Fahrt: Codable, Sendable, Equatable, Identifiable {
  public struct FtpTest: Codable, Sendable, Equatable { public var ftp: Double; public var best: Double; public var before: Double; public init(ftp: Double, best: Double, before: Double) { self.ftp = ftp; self.best = best; self.before = before } }
  public var id: String
  public var start: String
  public var name: String
  public var p: [Double]
  public var hr: [Double]?
  public var cad: [Double]?
  public var spd: [Double]?
  public var dist: [Double]?
  public var alt: [Double?]?
  public var route: String?
  public var gain: Double
  public var trainer: Bool
  public var ftp: Double
  public var weight: Double
  public var routeId: String?
  public var rev: Bool?
  public var ganz: Bool?
  public var app: String?
  public var src: String?
  public var noW: Bool?
  public var dur: Double?
  public var estW: Double?           // ohne Wattmessung: Stravas geschätzter Schnitt
  public var ftpTest: FtpTest?
  public var gerettet: Bool?         // nach einem Absturz aus dem Journal entstanden
}

public extension Fahrt {
  /* das Nötigste; alles Weitere wird danach gesetzt */
  init(id: String, start: String, name: String, p: [Double], gain: Double, trainer: Bool, ftp: Double, weight: Double) {
    self.init(id: id, start: start, name: name, p: p, hr: nil, cad: nil, spd: nil, dist: nil, alt: nil, route: nil, gain: gain, trainer: trainer, ftp: ftp, weight: weight, routeId: nil, rev: nil, ganz: nil, app: nil, src: nil, noW: nil, dur: nil, estW: nil, ftpTest: nil, gerettet: nil)
  }
}

public struct Werte: Codable, Sendable, Equatable {
  public var ftp: Double = 200
  public var weight: Double = 75
  public var bike: Double = 9
  public var diff: Double = 0.5      // Steigungsstärke
  public var erg: Bool?              // Watt halten
  public var ftpAm: String?          // seit wann die FTP gilt
  public var ftpVor: Double?         // was vorher galt
  /* Der Coach nach eigenem Geschmack (nur Apple, eingestellt am iPhone): */
  public var coachMal: Double?       // sein Niveau mal diesen Wert (0,85 bis 1,15)
  public var wechsel: Int?           // Wechsel: 0 aus, 1 wie gewohnt, 2 oft
  public var wechselOhne: [String]?  // Arten, die er weglässt: antritt, tempo, treppe
  public var endspurt: Bool?         // Endspurt in der letzten Minute (aus = false)
  public init() {}
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    ftp = try c.decodeIfPresent(Double.self, forKey: .ftp) ?? 200
    weight = try c.decodeIfPresent(Double.self, forKey: .weight) ?? 75
    bike = try c.decodeIfPresent(Double.self, forKey: .bike) ?? 9
    diff = try c.decodeIfPresent(Double.self, forKey: .diff) ?? 0.5
    erg = try c.decodeIfPresent(Bool.self, forKey: .erg)
    ftpAm = try c.decodeIfPresent(String.self, forKey: .ftpAm)
    ftpVor = try c.decodeIfPresent(Double.self, forKey: .ftpVor)
    coachMal = try c.decodeIfPresent(Double.self, forKey: .coachMal)
    wechsel = try c.decodeIfPresent(Int.self, forKey: .wechsel)
    wechselOhne = try c.decodeIfPresent([String].self, forKey: .wechselOhne)
    endspurt = try c.decodeIfPresent(Bool.self, forKey: .endspurt)
  }
}

public enum Phase: String, Codable, Sendable { case lobby, count, ride, done }
public enum GeraetStand: String, Codable, Sendable { case aus, sucht, an }
public enum GeraetArt: String, Codable, Sendable, CaseIterable { case rolle, leistung, puls, kadenz }   // leistung = Powermeter am Rad

public struct Ergebnis: Sendable, Equatable {
  public struct Test: Sendable, Equatable { public var ftp: Double; public var best: Double; public var vorher: Double }
  public var zeit: Int
  public var ganz: Bool
  public var km: Double
  public var hm: Double
  public var avgW: Double
  public var bestzeiten = 0          // Segment-Bestzeiten dieser Fahrt (ohne die Runde selbst)
  public var id: String?
  public var testLief = false
  public var ftpTest: Test?          // FTP-Test: Ergebnis, nil = zu kurz
  public var rivaleStart: String?
  public var rivaleDauer: Int?
  public var abstand: Double?        // Sekunden zum Rivalen, negativ = schneller
}

/* Was das Fahrwerk zehnmal pro Sekunde an die Oberfläche gibt */
public struct Zustand: Sendable, Equatable {
  public struct Mittel: Sendable, Equatable { public var w: Double?; public var kmh: Double?; public var hr: Double?; public var cad: Double? ; public init() {} }
  public var phase = Phase.lobby
  public var pause = false
  public var auto = false
  public var geraete: [GeraetArt: GeraetStand] = [:]
  public var w: Double?
  public var hr: Double?
  public var cad: Double?
  public var v = 0.0, s = 0.0, t = 0.0, grade = 0.0, up = 0.0
  public var ziel = 0.0
  public var coach = true
  public var basis = 0.0
  public var ftp = 0.0
  public var warm = 0.0              // Sekunden, die der Coach noch einrollen lässt
  public var wechsel: String?        // Wechsel des Coachs: läuft gerade (oder kommt gleich) – Antritt, Tempo, Treppe, Locker, Endspurt
  public var wechselRest = 0.0       // Sekunden bis zum Ende (oder bis zum Beginn, wenn gleich)
  public var wechselGleich = false
  public var mittel = Mittel()       // Schnitt der Fahrt bis hierher
  public var halten = false          // die Rolle hält die Zielleistung
  public var testStufe: Int?         // FTP-Test läuft
  public var frei = false            // freie Fahrt: kein Ziel in Metern, die Schleife wiederholt sich
  public var count = 0.0
  public var streckeId: String?
  public var rev = false
  public var gs: Double?             // wo der Rivale gerade ist (m)
  public var gap: Double?            // Sekunden zum Rivalen
  public var rivaleStart: String?
  public var ergebnis: Ergebnis?
  public init() {}
}

public struct Ereignis: Sendable, Equatable {
  public enum Art: Sendable { case hinweis, gross }
  public var art: Art
  public var kopf: String?
  public var text: String
  public var ms: Int?
  public init(_ art: Art, kopf: String? = nil, _ text: String, ms: Int? = nil) { self.art = art; self.kopf = kopf; self.text = text; self.ms = ms }
}

public enum Befehl: Sendable {
  case start(streckeId: String, rev: Bool, basis: Double? = nil, oben: Double? = nil, coach: Bool = true)
  case wahl(streckeId: String, rev: Bool, basis: Double? = nil, oben: Double? = nil, coach: Bool = true)   // coach = ob er beim Start führt (in der Fahrt jederzeit schaltbar)
  case test, halten, abbruch, ende, lobby, coach
  case pause(an: Bool? = nil)
  case stufe(Double)
}

/* Runden wie JavaScript (halbe immer nach oben), damit beide Fassungen auf dieselben Zahlen kommen */
@inlinable public func runde(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
@inlinable public func ganz(_ x: Double) -> Int { Int(runde(x)) }
/* Zahl als Text wie in JavaScript: 12 statt 12.0 */
public func zahlText(_ x: Double) -> String { x == x.rounded() && abs(x) < 1e15 ? String(Int(x)) : String(x) }
