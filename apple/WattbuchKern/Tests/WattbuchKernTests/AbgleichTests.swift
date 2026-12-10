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
