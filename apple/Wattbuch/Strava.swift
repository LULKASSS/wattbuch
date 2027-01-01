/* Strava wie am Mac (app/strava.cjs, app/stravalauf.cjs): gemeinsame Strava-App, Tokens über die Supabase-Funktion strava-token.
   Jede Rollenfahrt geht 15 s nach dem Speichern hoch (TCX, dann Virtual Ride), Fehlschläge bis viermal später.
   Der Zugang liegt im Schlüsselbund (am Apple TV überlebt er so das Räumen des Zwischenspeichers). Liegt im Datenordner
   eine strava.json (vom Mac herübergelegt), wird sie einmal in den Schlüsselbund übernommen und gelöscht.
   Anmelden geht nur am iPhone/iPad: Strava leitet auf http://localhost:<port>/strava zurück, dort hört die App selbst. */
import Foundation
import Network
import Security
import WattbuchKern
#if os(iOS)
import AuthenticationServices
import UIKit
#endif

struct StravaZugang: Codable {
  struct Athlet: Codable { var id: Int?; var name: String? }
  var access: String
  var refresh: String
  var expires: Double
  var scope: String?
  var athlete: Athlet?
}

@MainActor @Observable final class Strava {
  private static let zentral = (id: "286463", token: URL(string: "https://nysoyxbsdsxdvyknnkbc.supabase.co/functions/v1/strava-token")!, key: "sb_publishable_ezMnvUv2bU521KyvyqrD7w_-Lh7TJnx")
  private static let dienst = "de.rueckborn.wattbuch.strava"
  private(set) var zugang: StravaZugang?
  private(set) var meldet: Ereignis?          // was die Oberfläche einmal zeigen soll
  var verbunden: Bool { zugang != nil }

  private struct Offen: Codable { var versuche = 0; var naechst = 0.0 }
  @ObservationIgnored private let datei: URL
  @ObservationIgnored private var offen: [String: Offen] = [:]
  @ObservationIgnored private var laeuft = false
  @ObservationIgnored private let fahrt: (String) -> Fahrt?

  init(ordner: URL, fahrt: @escaping (String) -> Fahrt?) {
    self.fahrt = fahrt
    datei = ordner.appendingPathComponent("strava-offen.json")
    offen = (try? JSONDecoder().decode([String: Offen].self, from: Data(contentsOf: datei))) ?? [:]
    zugang = Self.lies()
    let alt = ordner.appendingPathComponent("strava.json")
    if let d = try? Data(contentsOf: alt), let z = try? JSONDecoder().decode(StravaZugang.self, from: d) {
      zugang = z; Self.schreib(z); try? FileManager.default.removeItem(at: alt)
    }
    Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.lauf() } }
  }

  func gezeigt() { meldet = nil }

  /* Der Zugang wandert über den Abgleich zu den anderen Geräten (am Apple TV kann man sich nicht anmelden).
     teile bekommt jeden neuen Stand; uebernimm nimmt einen fremden, wenn er jünger ist. */
  @ObservationIgnored var teile: ((Data) -> Void)?
  var zumTeilen: Data? { zugang.flatMap { try? JSONEncoder().encode($0) } }
  func uebernimm(_ d: Data) {
    guard let z = try? JSONDecoder().decode(StravaZugang.self, from: d), zugang == nil || z.expires > zugang!.expires else { return }
    zugang = z; Self.schreib(z); lauf()
  }

  /* ---------- Hochladen ---------- */
  /* Eine eben gespeicherte Rollenfahrt vormerken (nie mit simulierter Rolle, nie ohne Watt) */
  func merke(_ r: Fahrt) {
    guard r.trainer, r.noW != true, r.p.contains(where: { $0 > 0 }) else { return }
    /* Hochgeladen wird erst, wenn das Ergebnis weggedrückt ist („Weiter“, oder von selbst nach fünf Minuten): Bis
       dahin lässt sich die Fahrt verwerfen. Die Frist hier greift nur, wenn die App vorher beendet wurde. */
    offen[r.id] = Offen(versuche: 0, naechst: Date().timeIntervalSince1970 + 360)
    sichern()
  }
  /* Das Ergebnis ist weggedrückt: jetzt hochladen */
  func gibFrei() {
    let jetzt = Date().timeIntervalSince1970
    for (id, o) in offen where o.versuche == 0 && o.naechst > jetzt { offen[id]?.naechst = jetzt }
    sichern(); lauf()
  }
  /* Die Fahrt wurde verworfen: nicht hochladen */
  func vergiss(_ id: String) { offen[id] = nil; sichern() }
  private func sichern() { if let d = try? JSONEncoder().encode(offen) { try? d.write(to: datei, options: .atomic) } }

  func lauf() {
    guard verbunden, !laeuft else { return }
    let jetzt = Date().timeIntervalSince1970
    guard let (id, o) = offen.first(where: { $0.value.naechst <= jetzt }) else { return }
    guard let r = fahrt(id) else { offen[id] = nil; sichern(); return }
    laeuft = true
    Task {
      defer { laeuft = false }
      do {
        let aktivitaet = try await hochladen(r)
        offen[id] = nil
        if aktivitaet != nil { meldet = Ereignis(.hinweis, kopf: "Strava", "Hochgeladen", ms: 4000) }
      } catch {
        var n = o; n.versuche += 1; n.naechst = Date().timeIntervalSince1970 + pow(2, Double(n.versuche)) * 60
        offen[id] = n.versuche >= 4 ? nil : n
        if n.versuche >= 4 { meldet = Ereignis(.hinweis, kopf: "Strava", "Nicht hochgeladen", ms: 5000) }
      }
      sichern()
      lauf()
    }
  }

  private func hochladen(_ r: Fahrt) async throws -> String? {
    let t = try await token()
    var form = Formular()
    form.feld("data_type", "tcx"); form.feld("name", r.name); form.feld("trainer", "1"); form.feld("external_id", "wattbuch-" + r.id)
    form.feld("description", "Mit Wattbuch auf der Rolle\(r.route.map { " · Strecke \($0)" } ?? "")\nNormalized Power \(Int(np(r.p).rounded())) W")
    form.datei("file", "wattbuch-\(r.id).tcx", "application/vnd.garmin.tcx+xml", Data(tcx(r).utf8))
    var up = try await api("POST", "/api/v3/uploads", token: t, form: form)
    for _ in 0..<20 where up["activity_id"] as? Int == nil && (up["error"] as? String) == nil {
      try await Task.sleep(for: .seconds(1.5))
      up = try await api("GET", "/api/v3/uploads/\(up["id_str"] as? String ?? "\(up["id"] ?? "")")", token: t)
    }
    if let a = up["activity_id"] as? Int { await virtuell(t, a); return String(a) }
    if let f = up["error"] as? String {
      if let m = f.range(of: #"duplicate of .*?(\d{6,})"#, options: [.regularExpression, .caseInsensitive]) {
        let nr = f[m].components(separatedBy: CharacterSet.decimalDigits.inverted).filter { $0.count >= 6 }.last ?? ""
        if let a = Int(nr) { await virtuell(t, a) }; return nr
      }
      throw Fehler(f)
    }
    return nil   // Strava verarbeitet noch; sie erscheint trotzdem
  }
  private func virtuell(_ t: String, _ id: Int) async {
    _ = try? await api("PUT", "/api/v3/activities/\(id)", token: t, json: ["sport_type": "VirtualRide", "trainer": true])
  }

  /* ---------- Eigene Rad-Routen als Strecken (Auswahl und Umrechnung im Paket, StravaRouten.swift) ---------- */
  func routen(da: Set<String>, weg: Set<String>) async throws -> [Strecke] {
    let t = try await token()
    var ath = zugang?.athlete?.id
    if ath == nil { ath = try await api("GET", "/api/v3/athlete", token: t)["id"] as? Int }
    guard let ath else { return [] }
    var liste: [StravaRoute] = []
    for seite in 1..<10 {
      let a = try await roh("/api/v3/athletes/\(ath)/routes?page=\(seite)&per_page=100", t) as? [[String: Any]] ?? []
      liste += a.compactMap(StravaRoute.init); if a.count < 100 { break }
    }
    var out: [Strecke] = []
    /* eine Route ohne Linie oder ohne Zugriff (privat, alte Freigabe) wird übersprungen */
    for r in neueRouten(liste, da: da, weg: weg) { if let sm = try? await roh("/api/v3/routes/\(r.nr)/streams", t), let s = streckeAus(r, streams: sm) { out.append(s) } }
    return out
  }
  /* Neue Radfahrten aus Strava (höchstens 40 je Lauf, zwei Seiten der Liste): Fahrten und der Start der jüngsten Aktivität */
  func fahrten(da: [(id: String, start: String)], weg: Set<String>, seit: Double, ftp: Double, weight: Double) async throws -> (neu: [Fahrt], letzte: Double, wege: [String: String], draussen: [String: Draussen]) {
    let t = try await token()
    var liste: [StravaAktivitaet] = []
    for seite in 1...2 {
      let a = try await roh("/api/v3/athlete/activities?after=\(Int(seit))&page=\(seite)&per_page=100", t) as? [[String: Any]] ?? []
      liste += a.compactMap(StravaAktivitaet.init); if a.count < 100 { break }
    }
    var out: [Fahrt] = []
    for a in neueFahrten(liste, da: da, weg: weg, seit: seit) {
      let sm = try await roh("/api/v3/activities/\(a.nr)/streams?keys=time,watts,heartrate,cadence,distance,altitude,moving&key_by_type=true", t)
      if let r = fahrtAus(a, streams: sm, ftp: ftp, weight: weight) { out.append(r) }
    }
    return (out, liste.map(\.zeit).max() ?? seit, wegeAus(liste), draussenAus(liste))
  }
  /* Einmal für alles, was bei Strava liegt: wo die Radfahrten langgingen und welche draußen waren (höchstens 3000 Aktivitäten, die jüngsten zuerst) */
  func wege() async throws -> (wege: [String: String], draussen: [String: Draussen]) {
    let t = try await token()
    var liste: [StravaAktivitaet] = []
    for seite in 1...15 {
      let a = try await roh("/api/v3/athlete/activities?page=\(seite)&per_page=200", t) as? [[String: Any]] ?? []
      liste += a.compactMap(StravaAktivitaet.init); if a.count < 200 { break }
    }
    return (wegeAus(liste), draussenAus(liste))
  }
  /* Der genaue Weg einer einzelnen Aktivität, für die Karte am iPhone; nil, wenn es keinen gibt oder sie bei Strava gelöscht ist */
  func spur(_ nr: String) async throws -> String? {
    do { return genauerWeg(try await roh("/api/v3/activities/\(nr)", token()) as? [String: Any] ?? [:]) } catch let f as Fehler where f.code == 404 { return nil }
  }
  private func roh(_ pfad: String, _ token: String) async throws -> Any {
    var q = URLRequest(url: URL(string: "https://www.strava.com" + pfad)!); q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    let (d, a) = try await URLSession.shared.data(for: q)
    guard (a as? HTTPURLResponse)?.statusCode == 200 else {
      #if DEBUG
      print("Strava:", pfad.split(separator: "?")[0].replacingOccurrences(of: #"\d{4,}"#, with: "<nr>", options: .regularExpression), String(data: d.prefix(300), encoding: .utf8) ?? "", "Freigabe:", zugang?.scope ?? "-", "Athlet bekannt:", zugang?.athlete?.id != nil)
      #endif
      let code = (a as? HTTPURLResponse)?.statusCode ?? 0; throw Fehler("Strava antwortet \(code)", code)
    }
    return try JSONSerialization.jsonObject(with: d)
  }

  /* ---------- Zugang ---------- */
  private func token() async throws -> String {
    guard let z = zugang else { throw Fehler("Nicht mit Strava verbunden") }
    if z.expires > Date().timeIntervalSince1970 + 120 { return z.access }
    let neu = try await tausche(["refresh_token": z.refresh])
    guard let a = neu["access_token"] as? String else { throw Fehler("Kein Zugang") }
    var n = z; n.access = a; n.refresh = neu["refresh_token"] as? String ?? z.refresh; n.expires = neu["expires_at"] as? Double ?? Double(neu["expires_at"] as? Int ?? 0)
    zugang = n; Self.schreib(n); zumTeilen.map { teile?($0) }
    return a
  }
  private func tausche(_ body: [String: String]) async throws -> [String: Any] {
    var q = URLRequest(url: Self.zentral.token); q.httpMethod = "POST"
    q.setValue("application/json", forHTTPHeaderField: "Content-Type"); q.setValue(Self.zentral.key, forHTTPHeaderField: "apikey")
    q.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (d, a) = try await URLSession.shared.data(for: q)
    let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    guard (a as? HTTPURLResponse)?.statusCode == 200 else { throw Fehler(j["error"] as? String ?? "Anmeldedienst antwortet nicht") }
    return j
  }
  private func api(_ methode: String, _ pfad: String, token: String, form: Formular? = nil, json: [String: Any]? = nil) async throws -> [String: Any] {
    var q = URLRequest(url: URL(string: "https://www.strava.com" + pfad)!); q.httpMethod = methode
    q.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    if let form { q.setValue("multipart/form-data; boundary=\(form.grenze)", forHTTPHeaderField: "Content-Type"); q.httpBody = form.fertig() }
    if let json { q.setValue("application/json", forHTTPHeaderField: "Content-Type"); q.httpBody = try JSONSerialization.data(withJSONObject: json) }
    let (d, a) = try await URLSession.shared.data(for: q)
    let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
    let code = (a as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(code) else { throw Fehler(j["message"] as? String ?? "Strava antwortet \(code)") }
    return j
  }

  /* ---------- Anmelden (iPhone, iPad) ---------- */
  #if os(iOS)
  @ObservationIgnored private var sitzung: ASWebAuthenticationSession?
  @ObservationIgnored private var hoerer: NWListener?
  @ObservationIgnored private let fenster = Fensterwahl()
  private(set) var meldetAn = false

  func verbinden() {
    if meldetAn { sitzung?.cancel(); sitzung = nil; ende(nil) }   // nochmal getippt: frisch anfangen
    guard let l = try? NWListener(using: .tcp, on: .any) else { return }
    meldetAn = true; hoerer = l
    let zustand = UUID().uuidString
    l.newConnectionHandler = { [weak self] c in
      c.start(queue: .main)
      c.receive(minimumIncompleteLength: 1, maximumLength: 8192) { d, _, _, _ in
        let zeile = d.flatMap { String(data: $0, encoding: .utf8) }?.components(separatedBy: "\r\n").first ?? ""
        let teile = zeile.split(separator: " "), pfad = teile.count > 1 ? String(teile[1]) : ""
        let q = URLComponents(string: "http://localhost" + pfad)?.queryItems ?? []
        let wert = { (n: String) in q.first { $0.name == n }?.value }
        let html = "<html><body style=\"background:#1b1626;color:#f5efe6;font:600 28px -apple-system;text-align:center;padding-top:30vh\">Verbunden</body></html>"
        c.send(content: Data("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\nContent-Length: \(html.utf8.count)\r\n\r\n\(html)".utf8), completion: .contentProcessed { _ in c.cancel() })
        guard pfad.hasPrefix("/strava"), wert("state") == zustand else { return }
        MainActor.assumeIsolated { self?.fertig(code: wert("code"), scope: wert("scope") ?? "") }
      }
    }
    l.stateUpdateHandler = { [weak self] s in
      guard case .ready = s, let port = l.port?.rawValue else { if case .failed = s { MainActor.assumeIsolated { self?.ende(nil) } }; return }
      MainActor.assumeIsolated { self?.oeffne(port: port, zustand: zustand) }
    }
    l.start(queue: .main)
  }
  private func oeffne(port: UInt16, zustand: String) {
    var u = URLComponents(string: "https://www.strava.com/oauth/authorize")!
    u.queryItems = [.init(name: "client_id", value: Self.zentral.id), .init(name: "response_type", value: "code"), .init(name: "redirect_uri", value: "http://localhost:\(port)/strava"),
                    .init(name: "approval_prompt", value: "auto"), .init(name: "scope", value: "read,read_all,activity:write,activity:read_all"), .init(name: "state", value: zustand)]
    let s = ASWebAuthenticationSession(url: u.url!, callbackURLScheme: "wattbuch") { [weak self] _, _ in MainActor.assumeIsolated { if self?.meldetAn == true && self?.zugang == nil { self?.ende(nil) } } }
    s.presentationContextProvider = fenster; s.prefersEphemeralWebBrowserSession = false
    sitzung = s
    if !s.start() { ende(nil) }
  }
  private func fertig(code: String?, scope: String) {
    sitzung?.cancel(); sitzung = nil
    guard let code, scope.contains("activity:write") else { ende(Ereignis(.hinweis, kopf: "Strava", "Ohne Hochladen geht es nicht", ms: 5000)); return }
    Task {
      do {
        let t = try await tausche(["code": code])
        guard let a = t["access_token"] as? String, let r = t["refresh_token"] as? String else { throw Fehler("Kein Zugang") }
        let ath = t["athlete"] as? [String: Any]
        let z = StravaZugang(access: a, refresh: r, expires: t["expires_at"] as? Double ?? Double(t["expires_at"] as? Int ?? 0), scope: scope,
                             athlete: .init(id: ath?["id"] as? Int, name: [ath?["firstname"], ath?["lastname"]].compactMap { $0 as? String }.joined(separator: " ")))
        zugang = z; Self.schreib(z); zumTeilen.map { teile?($0) }
        ende(Ereignis(.hinweis, kopf: "Strava", "Verbunden", ms: 4000)); lauf()
      } catch { ende(Ereignis(.hinweis, kopf: "Strava", "Nicht verbunden", ms: 5000)) }
    }
  }
  private func ende(_ e: Ereignis?) { hoerer?.cancel(); hoerer = nil; meldetAn = false; if let e { meldet = e } }
  #endif

  /* ---------- Schlüsselbund ---------- */
  private static func frage() -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: dienst, kSecAttrAccount as String: "zugang"] }
  private static func lies() -> StravaZugang? {
    var q = frage(); q[kSecReturnData as String] = true; var d: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &d) == errSecSuccess, let data = d as? Data else { return nil }
    return try? JSONDecoder().decode(StravaZugang.self, from: data)
  }
  private static func schreib(_ z: StravaZugang) {
    guard let d = try? JSONEncoder().encode(z) else { return }
    SecItemDelete(frage() as CFDictionary)
    var q = frage(); q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    SecItemAdd(q as CFDictionary, nil)
  }
}

struct Fehler: Error { let text: String, code: Int?; init(_ t: String, _ c: Int? = nil) { text = t; code = c } }

#if os(iOS)
private final class Fensterwahl: NSObject, ASWebAuthenticationPresentationContextProviding {
  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    MainActor.assumeIsolated {
      UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }
  }
}
#endif

/* multipart/form-data von Hand */
private struct Formular {
  let grenze = "wattbuch-" + UUID().uuidString
  private var d = Data()
  mutating func feld(_ n: String, _ v: String) { d += Data("--\(grenze)\r\nContent-Disposition: form-data; name=\"\(n)\"\r\n\r\n\(v)\r\n".utf8) }
  mutating func datei(_ n: String, _ name: String, _ typ: String, _ inhalt: Data) {
    d += Data("--\(grenze)\r\nContent-Disposition: form-data; name=\"\(n)\"; filename=\"\(name)\"\r\nContent-Type: \(typ)\r\n\r\n".utf8); d += inhalt; d += Data("\r\n".utf8)
  }
  func fertig() -> Data { d + Data("--\(grenze)--\r\n".utf8) }
}

/* TCX einer Fahrt, ein Punkt pro Sekunde mit Watt (wie tcx() in app/stravalauf.cjs) */
func tcx(_ r: Fahrt) -> String {
  let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  let t0 = datum(r.start) ?? Date(), n = r.p.count, mitWeg = r.dist != nil || r.spd != nil
  let hv = (r.hr ?? []).filter { $0 > 0 }, kj = r.p.reduce(0, +) / 1000
  var weg = 0.0, pts = ""
  pts.reserveCapacity(n * 220)
  for i in 0..<n {
    if let d = r.dist { weg = i < d.count && d[i] > 0 ? d[i] : weg } else if let s = r.spd, i < s.count { weg += s[i] / 3.6 }
    var p = "<Trackpoint><Time>\(f.string(from: t0.addingTimeInterval(Double(i))))</Time>"
    if let a = r.alt, i < a.count, let h = a[i] { p += "<AltitudeMeters>\(zahlText(h))</AltitudeMeters>" }
    if mitWeg { p += "<DistanceMeters>\(String(format: "%.1f", weg))</DistanceMeters>" }
    if let h = r.hr, i < h.count, h[i] > 0 { p += "<HeartRateBpm><Value>\(Int(h[i]))</Value></HeartRateBpm>" }
    if let c = r.cad, i < c.count { p += "<Cadence>\(min(254, Int(c[i])))</Cadence>" }
    p += "<Extensions><ns3:TPX><ns3:Watts>\(Int(r.p[i].rounded()))</ns3:Watts></ns3:TPX></Extensions></Trackpoint>\n"
    pts += p
  }
  let iso = f.string(from: t0)
  let puls = hv.isEmpty ? "" : "<AverageHeartRateBpm><Value>\(Int((hv.reduce(0, +) / Double(hv.count)).rounded()))</Value></AverageHeartRateBpm><MaximumHeartRateBpm><Value>\(Int(hv.max()!))</Value></MaximumHeartRateBpm>"
  return """
  <?xml version="1.0" encoding="UTF-8"?>
  <TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2" xmlns:ns3="http://www.garmin.com/xmlschemas/ActivityExtension/v2">
  <Activities><Activity Sport="Biking"><Id>\(iso)</Id>
  <Lap StartTime="\(iso)"><TotalTimeSeconds>\(n)</TotalTimeSeconds><DistanceMeters>\(String(format: "%.1f", weg))</DistanceMeters><Calories>\(Int(kj.rounded()))</Calories>\(puls)<Intensity>Active</Intensity><TriggerMethod>Manual</TriggerMethod>
  <Track>
  \(pts)</Track></Lap><Creator><Name>Wattbuch</Name></Creator></Activity></Activities></TrainingCenterDatabase>
  """
}

/* Normalized Power: 30-s-Mittel, vierte Potenz */
func np(_ p: [Double]) -> Double {
  if p.count < 30 { return p.isEmpty ? 0 : p.reduce(0, +) / Double(p.count) }
  var s = 0.0, sum = 0.0, n = 0.0
  for i in p.indices { s += p[i]; if i >= 30 { s -= p[i - 30] }; if i >= 29 { sum += pow(s / 30, 4); n += 1 } }
  return pow(sum / n, 0.25)
}
