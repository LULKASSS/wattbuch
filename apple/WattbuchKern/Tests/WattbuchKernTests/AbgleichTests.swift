/* Abgleich zwischen zwei Geräten über eine nachgebaute Wolke (nie die echte): Fahrten wandern, Gelöschtes verschwindet
   überall und kommt nicht wieder, bei den Werten gewinnt die letzte Änderung, Geheimes kommt an, Eigenes bleibt hier. */
import Foundation
import Testing
@testable import WattbuchKern

/* Wolke im Speicher: jede Änderung bekommt eine laufende Nummer, die Marke ist die letzte gesehene */
final class Scheinwolke: Wolke, @unchecked Sendable {
  private let schloss = NSLock()
  private var saetze: [(nr: Int, satz: Wolkensatz)] = [], nr = 0
  var aus = false
  struct Weg: Error {}
  func hole(seit: Data?) async throws -> (saetze: [Wolkensatz], marke: Data?) {
    try schloss.withLock {
      if aus { throw Weg() }
      let ab = seit.flatMap { Int(String(decoding: $0, as: UTF8.self)) } ?? 0
      return (saetze.filter { $0.nr > ab }.map(\.satz), Data(String(nr).utf8))
    }
  }
  func sende(_ neu: [Wolkensatz]) async throws {
    try schloss.withLock {
      if aus { throw Weg() }
      for s in neu { nr += 1; saetze.removeAll { $0.satz.name == s.name }; saetze.append((nr, s)) }
    }
  }
}
private func ordner() -> URL {
  let u = FileManager.default.temporaryDirectory.appendingPathComponent("wattbuch-abgleich-" + UUID().uuidString, isDirectory: true)
  for n in ["fahrten", "strecken"] { try! FileManager.default.createDirectory(at: u.appendingPathComponent(n), withIntermediateDirectories: true) }
  return u
}
private func gibt(_ o: URL, _ n: String) -> Bool { FileManager.default.fileExists(atPath: o.appendingPathComponent(n).path) }

@Test func abgleichZwischenZweiGeraeten() async throws {
  let wolke = Scheinwolke(), tv = ordner(), handy = ordner()
  let a = Abgleich(ordner: tv, wolke: wolke), b = Abgleich(ordner: handy, wolke: wolke)
  /* am Fernseher gefahren: Fahrt, Strecke und Werte gehen hoch, was nur dem Gerät gehört, nicht */
  let sp = Speicher(ordner: tv)
  sp.streckeSpeichern(kurzeStrecke())
  sp.fahrtSpeichern(Fahrt(id: "r1", start: "2027-01-15T08:00:00.000Z", name: "Testrunde", p: [100, 110], gain: 0, trainer: true, ftp: 200, weight: 75, app: "neu"))
  var w = Werte(); w.ftp = 210; sp.werteSpeichern(w)
  try Data("{}".utf8).write(to: tv.appendingPathComponent("geraete.json")); try Data("x".utf8).write(to: tv.appendingPathComponent("laufend.jsonl"))
  await a.setze(geheim: "strava", Data("zugang-1".utf8))
  let erst = try await a.lauf()
  #expect(erst.gesendet == ["fahrten/r1.json", "geheim/strava", "strecken/test-kurz.json", "werte.json"] && erst.geholt.isEmpty)
  #expect(try await a.lauf() == Abgleich.Ergebnis())                       // nichts Neues: nichts geht hin und her

  /* das Handy bekommt alles, auch das Geheime, und schickt nichts zurück */
  let an = try await b.lauf()
  #expect(an.geholt.sorted() == ["fahrten/r1.json", "strecken/test-kurz.json", "werte.json"] && an.gesendet.isEmpty)
  #expect(an.geheim == ["strava": Data("zugang-1".utf8)] && !gibt(handy, "geraete.json") && !gibt(handy, "laufend.jsonl"))
  #expect(Speicher(ordner: handy).fahrt("r1")?.p == [100, 110] && Speicher(ordner: handy).werte().ftp == 210)
  #expect(try await b.lauf() == Abgleich.Ergebnis())

  /* Werte am Handy geändert: Die letzte Änderung gewinnt, auch wenn der Fernseher gerade nicht erreichbar war */
  try await Task.sleep(for: .milliseconds(20))
  var w2 = Speicher(ordner: handy).werte(); w2.ftp = 225; Speicher(ordner: handy).werteSpeichern(w2)
  wolke.aus = true
  await #expect(throws: Scheinwolke.Weg.self) { try await b.lauf() }
  wolke.aus = false
  #expect(try await b.lauf().gesendet == ["werte.json"])
  #expect(try await a.lauf().geholt == ["werte.json"] && Speicher(ordner: tv).werte().ftp == 225)

  /* Fahrt am Handy gelöscht: am Fernseher weg, und sie kommt von dort nicht wieder */
  await b.loesche("fahrten/r1.json")
  #expect(try await b.lauf().gesendet == ["fahrten/r1.json"] && !gibt(handy, "fahrten/r1.json"))
  #expect(try await a.lauf().geholt == ["fahrten/r1.json"] && !gibt(tv, "fahrten/r1.json"))
  #expect(try await a.lauf() == Abgleich.Ergebnis())
  #expect(try await b.lauf() == Abgleich.Ergebnis())

  /* ein drittes, neues Gerät: bekommt die Strecke und die Werte, die gelöschte Fahrt nicht; neuer Zugang kommt überall an */
  let mac = ordner(), c = Abgleich(ordner: mac, wolke: wolke)
  await b.setze(geheim: "strava", Data("zugang-2".utf8)); _ = try await b.lauf()
  let neu = try await c.lauf()
  #expect(neu.geholt.sorted() == ["strecken/test-kurz.json", "werte.json"] && neu.geheim == ["strava": Data("zugang-2".utf8)])
  #expect(try await a.lauf().geheim == ["strava": Data("zugang-2".utf8)])
  #expect(try await a.lauf() == Abgleich.Ergebnis())                       // der alte Zugang geht von hier nicht wieder hoch
  /* nach einem Neustart weiß das Gerät noch, was abgeglichen ist */
  #expect(try await Abgleich(ordner: tv, wolke: wolke).lauf() == Abgleich.Ergebnis())
}

/* Garmin vom iPhone zum Fernseher: verschlüsselt über denselben Weg wie der Strava-Zugang, nie als Datei des Abgleichs */
@Test func garminKommtAmFernseherAn() async throws {
  let wolke = Scheinwolke(), handy = ordner(), tv = ordner()
  var b = GarminBuch(), t = GarminTag(); t.hrv = 61; t.schlaf = 27000
  b.tage = [20800: t]; b.fahrten = [GarminFahrt(id: "ga1", start: "2026-12-10T10:00:00.000Z", name: "Runde", sport: "road_biking", rad: true, rolle: false, zeit: 3600, km: 30, hm: 200, bestes: [], zonen: [], pulsZonen: [])]
  try JSONEncoder().encode(b).write(to: handy.appendingPathComponent("garmin.json"))
  let a = Abgleich(ordner: handy, wolke: wolke), c = Abgleich(ordner: tv, wolke: wolke), erst = try #require(GarminPaket(b).gepackt())
  await a.setze(geheim: GarminPaket.name, erst)
  #expect(try await a.lauf().gesendet == ["geheim/garmin"])                 // die Datei selbst geht nicht mit
  let da = try await c.lauf()
  #expect(da.geholt.isEmpty && da.geheim["garmin"].flatMap(GarminPaket.init(gepackt:)) == GarminPaket(b) && !gibt(tv, "garmin.json"))

  /* neue Werte am iPhone, bevor es sein eigenes Paket wiedergesehen hat: Das neue geht trotzdem gleich hinauf */
  t.hrv = 64; b.tage[20801] = t; let zweit = try #require(GarminPaket(b).gepackt())
  await a.setze(geheim: GarminPaket.name, zweit)
  #expect(try await a.lauf().gesendet == ["geheim/garmin"])
  #expect(try await c.lauf().geheim == ["garmin": zweit])
  #expect(try await a.lauf() == Abgleich.Ergebnis())
  #expect(try await c.lauf() == Abgleich.Ergebnis())

  /* Zwischenspeicher am Fernseher weg (oder von einer älteren Fassung überlesen): noch einmal von vorn, sonst nichts doppelt */
  await c.fehlt(geheim: GarminPaket.name)
  #expect(try await c.lauf().geheim == ["garmin": zweit])
  await c.fehlt(geheim: "gibtesnicht")
  #expect(try await c.lauf() == Abgleich.Ergebnis())

  /* am iPhone getrennt: Es kommt ein leeres Paket */
  await a.setze(geheim: GarminPaket.name, try #require(GarminPaket().gepackt())); _ = try await a.lauf()
  #expect(try await c.lauf().geheim["garmin"].flatMap(GarminPaket.init(gepackt:))?.leer == true)
}

@Test func geloeschteFahrtIstWegUndDieListeStimmt() {
  let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("wb-loeschen-" + UUID().uuidString, isDirectory: true)
  defer { try? FileManager.default.removeItem(at: ordner) }
  let sp = Speicher(ordner: ordner)
  var a = Fahrt(id: "a/1", start: "2027-01-02T12:00:00.000Z", name: "Eins", p: Array(repeating: 150, count: 1300), gain: 10, trainer: true, ftp: 200, weight: 75); a.routeId = "r"
  let b = Fahrt(id: "b", start: "2027-01-03T12:00:00.000Z", name: "Zwei", p: [100, 110], gain: 0, trainer: true, ftp: 200, weight: 75)
  sp.fahrtSpeichern(a); sp.fahrtSpeichern(b)
  #expect(sp.fahrten().map(\.id) == ["a/1", "b"])
  let k = kurz(a, ftpJetzt: 250)
  #expect(k.km == 0 && k.zeit == 1300 && k.avgW == 150 && k.b20 == 150 && k.routeId == "r" && k.ftp == 200)
  #expect(sp.fahrtLoeschen("a/1") == "fahrten/a_1.json")     // der Name, unter dem der Abgleich sie als gelöscht markiert
  #expect(sp.fahrten().map(\.id) == ["b"] && sp.fahrt("a/1") == nil)
}

@Test func stravaRoutenAuswahlUndStrecke() throws {
  /* erfundene Antwort von Strava */
  let text = """
  [{"id_str":"11","name":"Alt","type":1,"distance":30000,"starred":false,"updated_at":"2026-01-01T10:00:00Z"},
   {"id_str":"12","name":"Markiert","type":1,"distance":42000,"starred":true,"updated_at":"2025-06-01T10:00:00Z"},
   {"id":13,"name":"Lauf","type":2,"distance":8000,"starred":true},
   {"id_str":"14","name":"Neu","type":"1","distance":55000,"starred":false,"updated_at":"2026-05-01T10:00:00Z"},
   {"id_str":"15","name":"Zu kurz","type":1,"distance":900},
   {"id_str":"16","name":"Schon da","type":1,"distance":20000},
   {"id_str":"17","name":"Gelöscht","type":1,"distance":20000,"starred":true},
   {"id":18,"name":"","type":1,"distance":20000,"created_at":"2024-01-01T10:00:00Z"}]
  """
  let liste = (try JSONSerialization.jsonObject(with: Data(text.utf8)) as! [[String: Any]]).compactMap(StravaRoute.init)
  #expect(liste.count == 8)
  #expect(neueRouten(liste, da: ["sx16"], weg: ["sx17"]).map(\.id) == ["sx12", "sx14", "sx11", "sx18"])     // markierte zuerst, dann die jüngsten
  #expect(neueRouten(liste, da: ["sx16"], weg: ["sx17"], hoechstens: 3).map(\.name) == ["Markiert", "Neu"])   // eine ist schon da: zwei Plätze frei
  #expect(neueRouten(liste, da: ["sx16"], weg: [], hoechstens: 1).isEmpty)
  #expect(liste[7].name == "Strava-Route")

  var ll: [[Double]] = [], hoch: [Double] = []
  for i in 0..<200 { ll.append([50 + Double(i) * 0.0003, 10 + sin(Double(i) / 30) * 0.004]); hoch.append(200 + 40 * sin(Double(i) / 25)) }
  let alsListe: Any = [["type": "latlng", "data": ll], ["type": "altitude", "data": hoch], ["type": "distance", "data": [0]]]
  let s = try #require(streckeAus(liste[1], streams: alsListe))
  #expect(s.id == "sx12" && s.name == "Markiert" && s.dist > 6000 && s.dist < 7500 && s.ele.count > 100 && s.gain > 40)
  #expect(streckeAus(liste[1], streams: ["latlng": ["data": ll], "altitude": ["data": hoch]]) == s)          // nach Art sortiert geht auch
  #expect(streckeAus(liste[1], streams: ["latlng": ["data": ll], "altitude": ["data": Array(hoch.dropLast())]]) == nil)
  #expect(streckeAus(liste[1], streams: [String: Any]()) == nil)
}

@Test func stravaFahrtenAuswahlUndFahrt() throws {
  /* erfundene Antwort von Strava */
  let text = """
  [{"id":101,"name":"Feierabend","sport_type":"Ride","start_date":"2026-05-10T16:00:00Z","moving_time":3600,"total_elevation_gain":320.4,"device_watts":true,"average_watts":181.6},
   {"id":102,"name":"Lauf","sport_type":"Run","start_date":"2026-05-11T16:00:00Z","moving_time":3600},
   {"id":103,"name":"Kurz","sport_type":"Ride","start_date":"2026-05-12T16:00:00Z","moving_time":200},
   {"id":104,"name":"Von hier","sport_type":"VirtualRide","start_date":"2026-05-13T16:00:00Z","moving_time":3000,"external_id":"wattbuch-r1.tcx"},
   {"id":105,"name":"Gleiche Zeit","sport_type":"VirtualRide","start_date":"2026-05-14T16:04:00Z","moving_time":3000},
   {"id":106,"name":"Schon da","sport_type":"Ride","start_date":"2026-05-15T16:00:00Z","moving_time":3000},
   {"id":107,"name":"Gelöscht","sport_type":"Ride","start_date":"2026-05-16T16:00:00Z","moving_time":3000},
   {"id":108,"name":"","type":"Ride","start_date":"2026-05-17T16:00:00Z","moving_time":3000,"device_watts":false,"average_watts":150},
   {"id":109,"name":"Alt","sport_type":"Ride","start_date":"2026-04-01T16:00:00Z","moving_time":3000}]
  """
  let liste = (try JSONSerialization.jsonObject(with: Data(text.utf8)) as! [[String: Any]]).compactMap(StravaAktivitaet.init)
  #expect(liste.count == 9)
  let da = [(id: "sv106", start: "2026-05-15T16:00:00.000Z"), (id: "r1", start: "2026-05-14T16:00:00.000Z")]
  let seit = datum("2026-05-01T00:00:00Z")!.timeIntervalSince1970
  #expect(neueFahrten(liste, da: da, weg: ["sv107"], seit: seit).map(\.id) == ["sv108", "sv101"])   // die jüngsten zuerst
  #expect(neueFahrten(liste, da: da, weg: [], seit: seit, hoechstens: 1).map(\.id) == ["sv108"])

  /* 100 s fahren, 30 s stehen, eine Lücke von 60 s, 48 s fahren: 148 Sekunden Bewegung */
  var zeit: [Int] = [], watt: [Any] = [], puls: [Int] = [], weit: [Double] = [], hoch: [Double] = [], bewegt: [Bool] = []
  for i in 0...130 { zeit.append(i); watt.append(i == 5 ? NSNull() : 200 as Any); puls.append(140); weit.append(Double(min(i, 100)) * 8); hoch.append(100 + Double(i) / 10); bewegt.append(i <= 100) }
  for i in 0..<25 { zeit.append(190 + i * 2); watt.append(180); puls.append(150); weit.append(800 + Double(i + 1) * 16); hoch.append(120); bewegt.append(true) }
  let sm: Any = ["time": ["data": zeit], "watts": ["data": watt], "heartrate": ["data": puls], "distance": ["data": weit], "altitude": ["data": hoch], "moving": ["data": bewegt]]
  let r = try #require(fahrtAus(liste[0], streams: sm, ftp: 210, weight: 74))
  #expect(r.id == "sv101" && r.name == "Feierabend" && r.src == "strava" && !r.trainer && r.gain == 320 && r.ftp == 210 && r.noW == nil)
  #expect(r.p.count == 148 && r.hr?.count == 148 && r.dist?.count == 148 && r.alt?.count == 148 && r.cad == nil)
  #expect(r.p[4] == 0 && r.p[0] == 200 && r.p.last == 180 && r.dist?.last == 1200 && r.dist?[100] == 824)
  #expect(datum(r.start) == datum("2026-05-10T16:00:00Z"))
  /* ohne Wattmesser: Dauer und Stravas Schätzung */
  let o = try #require(fahrtAus(liste[7], streams: sm, ftp: 210, weight: 74))
  #expect(o.name == "Ausfahrt" && o.p.isEmpty && o.noW == true && o.dur == 148 && o.estW == 150)
  #expect(fahrtAus(liste[0], streams: ["time": ["data": Array(0..<40)]], ftp: 210, weight: 74) == nil)   // unter einer Minute
}
