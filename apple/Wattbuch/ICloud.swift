/* Die Wolke des Abgleichs: der private Bereich von iCloud (CloudKit). Jede Datei ist ein Satz in der Zone „Wattbuch“,
   der Name der Datei ist der Name des Satzes; der Inhalt hängt als Datei an, Geheimes liegt verschlüsselt im Satz.
   Geholt wird, was sich seit der letzten Marke geändert hat; dafür braucht es keine Suchfelder in iCloud.
   Niemand meldet sich an: Es gilt das iCloud-Konto des Geräts. Ohne iCloud läuft alles, nur eben je Gerät. */
import CloudKit
import WattbuchKern

final class ICloud: Wolke, @unchecked Sendable {
  static let behaelter = "iCloud.de.rueckborn.wattbuch"
  private let db = CKContainer(identifier: ICloud.behaelter).privateCloudDatabase
  private let zone = CKRecordZone.ID(zoneName: "Wattbuch", ownerName: CKCurrentUserDefaultName)
  private var zoneDa = UserDefaults.standard.bool(forKey: "icloud-zone")
  struct Ohne: Error {}

  /* Ist auf dem Gerät ein iCloud-Konto angemeldet? */
  static func bereit() async -> Bool { (try? await CKContainer(identifier: behaelter).accountStatus()) == .available }

  private func sorgeFuerZone() async throws {
    if zoneDa { return }
    _ = try await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zone)], deleting: [])
    zoneDa = true; UserDefaults.standard.set(true, forKey: "icloud-zone")
  }
  func hole(seit: Data?) async throws -> (saetze: [Wolkensatz], marke: Data?) {
    try await sorgeFuerZone()
    var marke = seit.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0) }
    var saetze: [Wolkensatz] = [], mehr = true
    while mehr {
      let a: (modificationResultsByID: [CKRecord.ID: Result<CKDatabase.RecordZoneChange.Modification, any Error>], deletions: [CKDatabase.RecordZoneChange.Deletion], changeToken: CKServerChangeToken, moreComing: Bool)
      do { a = try await db.recordZoneChanges(inZoneWith: zone, since: marke) }
      catch let f as CKError where f.code == .changeTokenExpired { marke = nil; saetze = []; continue }   // Marke zu alt: von vorn
      catch let f as CKError where f.code == .zoneNotFound || f.code == .userDeletedZone { zoneDa = false; try await sorgeFuerZone(); marke = nil; continue }
      for (id, r) in a.modificationResultsByID {
        guard let s = try? r.get().record else { continue }
        let weg = (s["weg"] as? Int ?? 0) == 1
        var d = s.encryptedValues["geheim"] as? Data
        if d == nil, let u = (s["datei"] as? CKAsset)?.fileURL { d = try? Data(contentsOf: u) }
        saetze.append(Wolkensatz(name: id.recordName, daten: weg ? nil : d, geloescht: weg))
      }
      marke = a.changeToken; mehr = a.moreComing
    }
    return (saetze, marke.flatMap { try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true) })
  }
  func sende(_ saetze: [Wolkensatz]) async throws {
    try await sorgeFuerZone()
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("wolke-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    var i = 0
    while i < saetze.count {   // in kleinen Packen: Eine Fahrt hat einige hundert kB
      var packen: [CKRecord] = []
      for (n, s) in saetze[i..<min(i + 20, saetze.count)].enumerated() {
        let r = CKRecord(recordType: "Datei", recordID: CKRecord.ID(recordName: s.name, zoneID: zone))
        r["weg"] = s.geloescht ? 1 : 0
        if let d = s.daten, !s.geloescht {
          if s.name.hasPrefix(Abgleich.geheim) { r.encryptedValues["geheim"] = d }
          else { let u = tmp.appendingPathComponent("\(i + n)"); try d.write(to: u); r["datei"] = CKAsset(fileURL: u) }
        }
        packen.append(r)
      }
      let a = try await db.modifyRecords(saving: packen, deleting: [], savePolicy: .allKeys, atomically: false)   // allKeys: überschreibt, was dort liegt
      for (_, r) in a.saveResults { _ = try r.get() }
      i += 20
    }
  }
}
