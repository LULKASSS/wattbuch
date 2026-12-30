/* Bluetooth über CoreBluetooth: Rolle (FTMS 0x1826, sonst Leistungsmesser 0x1818), Powermeter (0x1818),
   Pulsgurt (0x180D), Trittfrequenzsensor (0x1816). Mit Powermeter misst es Leistung und Trittfrequenz, die Rolle
   wird nur noch gesteuert. Pakete und Steuerung rechnet WattbuchKern (Funk.swift).

   Wiederverbinden ist hier Sache des Systems, nicht einer eigenen Schleife: Für jedes gemerkte Gerät steht dauerhaft
   ein Verbindungswunsch. CoreBluetooth kennt dafür keine Frist: Schläft ein Sensor (Trittfrequenz nach einer Pause),
   wartet der Wunsch, und sobald der Sensor wieder sendet, ist er verbunden. Reißt eine Verbindung ab, wird der Wunsch
   sofort neu gestellt. Dazu ein Wachhund: Schweigt die Rolle oder der Gurt trotz Verbindung, wird neu verbunden.

   Ein Apple TV hält nur zwei Bluetooth-Geräte (neben der Fernbedienung). Sind mehr gemerkt, bekommen nur die ersten
   zwei einen Verbindungswunsch, die anderen ruhen. Sonst schnappt sich ein Gurt oder Kadenzsensor den Platz, und das
   Powermeter steht für immer auf „wird gesucht“ (Lukas, 15.12.2026). Vorn steht immer die Rolle, danach die Reihe
   Powermeter, Puls, Kadenz, bis man in den Einstellungen ein anderes vorzieht (`bevorzuge`, 30.12.2026): etwa den
   Gurt statt des Powermeters, dann kommen Watt und Kadenz wieder von der Rolle.

   Trittfrequenz kommt meist nicht von einem eigenen Sensor, sondern vom Powermeter oder der Rolle, und beide schweigen,
   solange niemand tritt. Deshalb merkt sich die App, welches Gerät schon einmal eine geliefert hat (`kadenzVon`). */
import Foundation
@preconcurrency import CoreBluetooth
import WattbuchKern

/* Was die App von den Geräten braucht, echt oder simuliert */
@MainActor public protocol Geraetequelle: AnyObject {
  var stand: [GeraetArt: GeraetStand] { get }
  var namen: [GeraetArt: String] { get }
  var kadenzVon: GeraetArt? { get }      // das verbundene Gerät, von dem die Trittfrequenz kommt (auch wenn gerade niemand tritt)
  func eingang() -> Eingang
  func steuere(grade: Double, erg: Double?)
}
/* Ein gefundenes Gerät für die Erstwahl */
public struct Fund: Identifiable, Sendable, Equatable {
  public var id: UUID; public var name: String; public var arten: Set<GeraetArt>
  public init(id: UUID, name: String, arten: Set<GeraetArt>) { self.id = id; self.name = name; self.arten = arten }
  /* Wofür die App es hält. Ein reiner Leistungsmesser ist ein Powermeter; nur eine alte Rolle ohne FTMS meldet sich genauso. */
  public var art: GeraetArt { arten.contains(.leistung) ? .leistung : arten.contains(.rolle) ? .rolle : arten.contains(.puls) ? .puls : .kadenz }
}
public struct Gemerkt: Codable, Sendable, Equatable { public var id: UUID; public var name: String }

private enum U {
  static let ftms = CBUUID(string: "1826"), cps = CBUUID(string: "1818"), csc = CBUUID(string: "1816"), hrs = CBUUID(string: "180D")
  static let ibd = CBUUID(string: "2AD2"), cp = CBUUID(string: "2AD9"), cpm = CBUUID(string: "2A63"), cscm = CBUUID(string: "2A5B"), hrm = CBUUID(string: "2A37")
  static func dienste(_ a: GeraetArt) -> [CBUUID] { switch a { case .rolle: [ftms, cps, csc]; case .leistung: [cps, csc]; case .puls: [hrs]; case .kadenz: [csc, cps] } }
  static let alle = [ftms, cps, csc, hrs]
}

@MainActor public final class Geraete: NSObject, Geraetequelle {
  public private(set) var stand: [GeraetArt: GeraetStand] = [.rolle: .aus, .leistung: .aus, .puls: .aus, .kadenz: .aus]
  public private(set) var namen: [GeraetArt: String] = [:]
  public private(set) var gemerkt: [GeraetArt: Gemerkt] = [:]
  public private(set) var funde: [Fund] = []            // nur während der Erstwahl gefüllt
  public private(set) var funkAn = false                // Bluetooth eingeschaltet und erlaubt

  private var central: CBCentralManager?
  private var per: [GeraetArt: CBPeripheral] = [:]
  private var merkmale: [GeraetArt: Set<CBUUID>] = [:]
  private var gesehen: [UUID: CBPeripheral] = [:]       // gefundene Geräte festhalten, sonst gibt das System sie frei
  private var puffer = Messpuffer(), kurbeln: [String: Kurbel] = [:], steuerung = Steuerung()
  private var cp: CBCharacteristic?, schlange: [[UInt8]] = [], schreibt = false
  private var letztes: [GeraetArt: Double] = [:]
  private var wahlOffen = false
  private let ablage: UserDefaults
  private var uhr: Double { ProcessInfo.processInfo.systemUptime }
  #if os(tvOS)
  public var platz = 2
  #else
  public var platz = 8
  #endif
  /* Gemerkte Geräte, die eine Verbindung bekommen, und die, die mangels Platz ruhen */
  public var dran: [GeraetArt] { Array(reihe.filter { gemerkt[$0] != nil }.prefix(platz)) }
  public var ruht: Set<GeraetArt> { Set(gemerkt.keys).subtracting(dran) }
  public private(set) var reihe: [GeraetArt] = [.rolle, .leistung, .puls, .kadenz]
  /* Dieses Gerät kommt gleich nach der Rolle; was dadurch keinen Platz mehr hat, ruht */
  public func bevorzuge(_ art: GeraetArt) {
    guard art != .rolle else { return }
    reihe = [.rolle, art] + reihe.filter { $0 != .rolle && $0 != art }
    ablage.set(reihe.map(\.rawValue), forKey: "geraeteReihe"); verbinde()
  }
  /* Wer weichen müsste, damit ein ruhendes Gerät dran ist */
  public func statt(_ art: GeraetArt) -> GeraetArt? { ruht.contains(art) ? dran.last { $0 != .rolle } : nil }

  private var kannKadenz: Set<String> = []      // Geräte, die schon einmal eine Trittfrequenz geliefert haben
  public var kadenzVon: GeraetArt? { [GeraetArt.kadenz, .leistung, .rolle].first { a in stand[a] == .an && (a == .kadenz || gemerkt[a].map { kannKadenz.contains($0.id.uuidString) } == true) } }
  func setzeStand(_ a: GeraetArt, _ s: GeraetStand) { stand[a] = s }   // nur für Tests
  func lieferteKadenz(_ a: GeraetArt) {
    guard let id = gemerkt[a]?.id.uuidString, !kannKadenz.contains(id) else { return }
    kannKadenz.insert(id); ablage.set(kannKadenz.sorted(), forKey: "kannKadenz")
  }

  public init(ablage: UserDefaults = .standard) {
    self.ablage = ablage
    super.init()
    if let d = ablage.data(forKey: "geraete"), let g = try? JSONDecoder().decode([String: Gemerkt].self, from: d) {
      for (k, v) in g { if let a = GeraetArt(rawValue: k) { gemerkt[a] = v } }
    }
    kannKadenz = Set(ablage.stringArray(forKey: "kannKadenz") ?? [])
    let r = (ablage.stringArray(forKey: "geraeteReihe") ?? []).compactMap(GeraetArt.init(rawValue:))
    if r.count == GeraetArt.allCases.count, Set(r).count == r.count, r.first == .rolle { reihe = r }
  }
  /* Bluetooth einschalten. Erst hier fragt das System nach der Erlaubnis. */
  public func starte() { if central == nil { central = CBCentralManager(delegate: self, queue: .main) } }

  /* ---------- Erstwahl ---------- */
  public func wahl(offen: Bool) { wahlOffen = offen; if !offen { funde = [] }; suche() }
  public func waehle(_ art: GeraetArt, _ fund: Fund) {
    vergiss(art)
    gemerkt[art] = Gemerkt(id: fund.id, name: fund.name); merke()
    if let weg = statt(art), weg != art { bevorzuge(art) } else { verbinde() }   // was man eben ausgesucht hat, soll auch drankommen
  }
  /* Gerät vergessen: trennen und nicht wieder verbinden */
  public func vergiss(_ art: GeraetArt) {
    if let p = per[art] { central?.cancelPeripheralConnection(p) }
    per[art] = nil; gemerkt[art] = nil; namen[art] = nil; merkmale[art] = nil; letztes[art] = nil; stand[art] = .aus
    if art == .rolle { rolleWeg() }
    merke(); verbinde()   // ein ruhendes Gerät rückt nach
  }
  private func merke() {
    var g: [String: Gemerkt] = [:]; for (k, v) in gemerkt { g[k.rawValue] = v }
    ablage.set(try? JSONEncoder().encode(g), forKey: "geraete")
  }

  /* ---------- Verbinden ---------- */
  /* Für jedes gemerkte Gerät einen Verbindungswunsch stellen. Kennt das System das Gerät nicht mehr, wird gesucht. */
  private func verbinde() {
    guard let c = central, c.state == .poweredOn else { return }
    let d = dran
    for a in ruht { if let p = per[a] { per[a] = nil; merkmale[a] = nil; letztes[a] = nil; stand[a] = .aus; namen[a] = nil; c.cancelPeripheralConnection(p) } }
    for (art, g) in gemerkt where per[art] == nil && d.contains(art) {
      if let p = c.retrievePeripherals(withIdentifiers: [g.id]).first ?? gesehen[g.id] { wuensche(art, p) }
    }
    suche()
  }
  private func wuensche(_ art: GeraetArt, _ p: CBPeripheral) {
    per[art] = p; p.delegate = self; stand[art] = .sucht
    central?.connect(p)
  }
  /* Gesucht wird nur, solange die Erstwahl offen ist oder ein gemerktes Gerät dem System unbekannt ist */
  private func suche() {
    guard let c = central, c.state == .poweredOn else { return }
    let noetig = wahlOffen || dran.contains { per[$0] == nil }
    if noetig && !c.isScanning { c.scanForPeripherals(withServices: U.alle) }
    if !noetig && c.isScanning { c.stopScan() }
  }
  private func art(_ p: CBPeripheral) -> GeraetArt? { per.first { $0.value.identifier == p.identifier }?.key }
  private func rolleWeg() { cp = nil; schlange = []; schreibt = false; steuerung.neu(); puffer.leereWatt() }
  private func getrennt(_ p: CBPeripheral) {
    guard let a = art(p) else { return }
    merkmale[a] = nil; letztes[a] = nil
    if a == .rolle { rolleWeg() }
    stand[a] = .sucht
    central?.connect(p)   // der Wunsch bleibt stehen, bis das Gerät wieder da ist
  }

  /* ---------- Werte ---------- */
  public func eingang() -> Eingang {
    let t = uhr; wachhund(t)
    var e = Eingang(); let an = stand[.rolle] == .an || stand[.leistung] == .an
    e.stand = stand; e.watt = puffer.watt(rolleAn: an, t); e.wattJetzt = puffer.wattJetzt(rolleAn: an, t); e.wattSekunde = puffer.wattSekunde(t)
    e.puls = puffer.puls(t); e.kadenz = puffer.kadenz(t)
    return e
  }
  /* Verbunden, aber stumm: 12 s ohne Paket von Rolle, Powermeter oder Gurt → trennen, der Wunsch verbindet neu.
     Ein Powermeter schweigt im Stand ganz normal; es gilt nur als stumm, wenn die Rolle derweil Tritt misst. Sonst
     wurde es alle 12 s getrennt, und in der Lücke nahm sich ein anderes Gerät den Platz (Lukas, 15.12.2026). */
  private func wachhund(_ t: Double) {
    for a in [GeraetArt.rolle, .leistung, .puls] where stand[a] == .an {
      if a == .leistung && !puffer.rolleTritt(t) { if letztes[a] != nil { letztes[a] = max(letztes[a]!, t - 9) }; continue }
      if let l = letztes[a], t - l > 12, let p = per[a] { letztes[a] = t; central?.cancelPeripheralConnection(p) }
    }
  }
  private func kadenzAus(_ k: Kurbelstand?, _ schluessel: String, _ a: GeraetArt) {
    guard let k else { return }
    if let c = kurbeln[schluessel, default: Kurbel()].aus(k, jetzt: uhr) { puffer.feed(Messwert(cad: c), von: a, stand: stand, jetzt: uhr); if c > 0 { lieferteKadenz(a) } }
  }

  /* ---------- Steuerung (FTMS Control Point) ---------- */
  public func steuere(grade: Double, erg: Double?) {
    guard stand[.rolle] == .an, cp != nil, schlange.isEmpty, !schreibt else { return }
    let pm = stand[.leistung] == .an
    schlange = steuerung.befehle(grade: grade, erg: erg.map { puffer.ergFuer($0, powermeter: pm) }, jetzt: uhr)
    pumpe()
  }
  private func pumpe() {
    guard !schreibt, let c = cp, let p = per[.rolle], !schlange.isEmpty else { return }
    schreibt = true
    p.writeValue(Data(schlange.removeFirst()), for: c, type: .withResponse)
  }
}

extension Geraete: @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
  public func centralManagerDidUpdateState(_ c: CBCentralManager) {
    funkAn = c.state == .poweredOn
    if funkAn { verbinde() } else { per = [:]; merkmale = [:]; rolleWeg(); for a in GeraetArt.allCases { stand[a] = .aus } }
  }
  public func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
    gesehen[p.identifier] = p
    let name = p.name ?? (ad[CBAdvertisementDataLocalNameKey] as? String) ?? "Unbekanntes Gerät"
    /* Gemerktes Gerät wiedererkennen: an seiner Kennung, sonst am Namen. Die Kennung vergibt das System, nach einer
       neuen Installation (TestFlight statt Xcode) kann sie eine andere sein; dann wird die neue gemerkt. */
    let frei = !per.values.contains { $0.identifier == p.identifier }, platzFuer = dran
    let offen = gemerkt.filter { platzFuer.contains($0.key) && per[$0.key] == nil }
    if frei, let a = offen.first(where: { $0.value.id == p.identifier })?.key
        ?? offen.first(where: { $0.value.name == name && name != "Unbekanntes Gerät" })?.key {
      if gemerkt[a]?.id != p.identifier { gemerkt[a]?.id = p.identifier; merke() }
      wuensche(a, p); suche()
    }
    guard wahlOffen else { return }
    let d = Set((ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? [])
    var arten = Set<GeraetArt>()
    if d.contains(U.ftms) || d.contains(U.cps) { arten.insert(.rolle) }
    if d.contains(U.cps) && !d.contains(U.ftms) { arten.insert(.leistung) }
    if d.contains(U.hrs) { arten.insert(.puls) }
    if d.contains(U.csc) || d.contains(U.cps) { arten.insert(.kadenz) }
    let f = Fund(id: p.identifier, name: name, arten: arten)
    if let i = funde.firstIndex(where: { $0.id == f.id }) { funde[i] = f } else { funde.append(f) }
  }
  public func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
    guard let a = art(p) else { c.cancelPeripheralConnection(p); return }
    p.discoverServices(U.dienste(a))
  }
  public func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { getrennt(p) }
  public func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) { getrennt(p) }

  public func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
    for s in p.services ?? [] { p.discoverCharacteristics(nil, for: s) }
  }
  public func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
    guard let a = art(p) else { return }
    for c in s.characteristics ?? [] where [U.ibd, U.cp, U.cpm, U.cscm, U.hrm].contains(c.uuid) {
      if c.uuid == U.cp { guard a == .rolle else { continue }; cp = c; steuerung.neu() }
      merkmale[a, default: []].insert(c.uuid)
      p.setNotifyValue(true, for: c)
    }
  }
  public func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
    guard let a = art(p), error == nil, c.isNotifying, c.uuid != U.cp else { return }
    stand[a] = .an; namen[a] = p.name ?? gemerkt[a]?.name ?? ""; letztes[a] = uhr
    if p.name != nil, gemerkt[a]?.name != p.name { gemerkt[a]?.name = p.name!; merke() }
  }
  public func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
    guard let a = art(p), let d = c.value else { return }
    let b = [UInt8](d), m = merkmale[a] ?? []
    letztes[a] = uhr
    switch c.uuid {
    case U.ibd: if let r = Paket.indoorBike(b) { puffer.feed(r, von: .rolle, stand: stand, jetzt: uhr); if let c = r.cad, c > 0 { lieferteKadenz(.rolle) } }
    case U.cpm:
      guard let l = Paket.leistung(b) else { return }
      /* Leistung vom Powermeter immer, von der Rolle nur ohne FTMS; Trittfrequenz nur ohne eigenen Kadenzdienst */
      if a == .leistung || (a == .rolle && !m.contains(U.ibd)) { puffer.feed(Messwert(pow: l.pow), von: a, stand: stand, jetzt: uhr) }
      if !m.contains(U.cscm) { kadenzAus(l.kurbel, a.rawValue + "p", a) }
    case U.cscm: kadenzAus(Paket.kurbel(b), a.rawValue + "c", a)
    case U.hrm: if let h = Paket.puls(b) { puffer.feed(Messwert(hr: h), von: .puls, stand: stand, jetzt: uhr) }
    case U.cp: if Paket.abgelehnt(b) { steuerung.abgelehnt(); schlange = [] }
    default: break
    }
  }
  public func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
    /* kurz Luft lassen, dann der nächste Befehl; ein Fehlschlag wird im nächsten Takt neu versucht */
    Task { @MainActor in try? await Task.sleep(for: .milliseconds(120)); self.schreibt = false; self.pumpe() }
  }
}
