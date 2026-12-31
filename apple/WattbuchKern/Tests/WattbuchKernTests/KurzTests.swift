/* Gemerkte Kennzahlen: Beim Start liest die App nicht jede Fahrt, sondern nur, was neu oder anders ist. Alle Fahrten sind erfunden. */
import Foundation
import Testing
@testable import WattbuchKern

private func erfunden(_ id: String, _ tag: Int, watt: Double, ftp: Double = 200) -> Fahrt {
  var r = Fahrt(id: id, start: String(format: "2027-01-%02dT12:00:00.000Z", tag), name: "Erfunden " + id, p: (0..<1500).map { watt + 20 * sin(Double($0) / 40) }, gain: 40, trainer: true, ftp: ftp, weight: 75)
  r.routeId = "g1"; r.hr = Array(repeating: 130, count: 1500); r.dist = (0..<1500).map { Double($0) * 8 }; r.alt = (0..<1500).map { 200 + 10 * sin(Double($0) / 90) }; return r
}
private func neuerOrdner() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("wb-kurz-" + UUID().uuidString, isDirectory: true) }

@Test func gemerkteKennzahlenSindDieselben() throws {
  let ordner = neuerOrdner(); defer { try? FileManager.default.removeItem(at: ordner) }
  let sp = Speicher(ordner: ordner)
  sp.fahrtSpeichern(erfunden("b", 3, watt: 180)); sp.fahrtSpeichern(erfunden("a", 5, watt: 150)); sp.fahrtSpeichern(erfunden("c", 4, watt: 160, ftp: 0))
  func soll(_ ftp: Double) -> [FahrtKurz] { Speicher(ordner: ordner).fahrten().map { kurz($0, ftpJetzt: ftp) } }
  #expect(sp.kurze(ftpJetzt: 200) == soll(200) && sp.kurze(ftpJetzt: 200).map(\.id) == ["b", "c", "a"])
  #expect(Speicher(ordner: ordner).kurze(ftpJetzt: 200) == soll(200))          // aus dem Merker
  #expect(Speicher(ordner: ordner).kurze(ftpJetzt: 230) == soll(230))          // die FTP von heute zählt bei Fahrten ohne eigene
  sp.fahrtSpeichern(erfunden("a", 5, watt: 170)); #expect(sp.kurze(ftpJetzt: 230) == soll(230))   // dieselbe Fahrt, neu geschrieben
  sp.fahrtLoeschen("b"); #expect(sp.kurze(ftpJetzt: 230).map(\.id) == ["c", "a"])
  /* Gelesen wird wirklich aus dem Merker: eine kaputte Datei mit gleicher Größe und Zeit fällt nicht auf, ein kaputter Merker schadet nicht */
  let d = ordner.appendingPathComponent("fahrten/a.json"), am = try FileManager.default.attributesOfItem(atPath: d.path)[.modificationDate]!, n = try Data(contentsOf: d).count
  let vorher = sp.kurze(ftpJetzt: 230); try Data(repeating: 32, count: n).write(to: d); try FileManager.default.setAttributes([.modificationDate: am], ofItemAtPath: d.path)
  #expect(Speicher(ordner: ordner).kurze(ftpJetzt: 230) == vorher)
  sp.fahrtSpeichern(erfunden("a", 5, watt: 170)); try Data("kaputt".utf8).write(to: ordner.appendingPathComponent("kurz.json")); #expect(Speicher(ordner: ordner).kurze(ftpJetzt: 230) == soll(230))
}
@Test func volleFahrtenAusDemHintergrund() {
  let ordner = neuerOrdner(); defer { try? FileManager.default.removeItem(at: ordner) }
  let sp = Speicher(ordner: ordner); sp.fahrtSpeichern(erfunden("a", 1, watt: 150)); sp.fahrtSpeichern(erfunden("b", 2, watt: 150))
  let l = sp.ladung(); #expect(!sp.voll && l.fahrten.map(\.id) == ["a", "b"])
  sp.uebernimm(l); #expect(sp.voll && sp.fahrten() == Speicher(ordner: ordner).fahrten())
  /* Kommt währenddessen eine Fahrt dazu, zählt das Gelesene nicht mehr */
  sp.neuLesen(); let alt = sp.ladung(); sp.fahrtSpeichern(erfunden("c", 3, watt: 150)); sp.uebernimm(alt)
  #expect(!sp.voll && sp.fahrten().map(\.id) == ["a", "b", "c"])
}
