/* Fahrwerk: alles, was eine Fahrt ausmacht, als reine Rechnung: Start beim Tritt, Countdown, Fahrphysik, Aufnahme,
   Coach, FTP-Test, Meldungen. Gegenstück zum Maschinenraum (src/maschine/maschine.ts). Es kennt keine Uhr, kein
   Bluetooth, keine Dateien und keine Grafik: takt() bekommt die vergangene Zeit und die Werte der Geräte und gibt
   zurück, was daraus folgt (Zustand, Meldungen, Zeilen fürs Journal, Befehl an die Rolle). So lässt sich eine ganze
   Fahrt in Millisekunden testen, und eine Fahrt hängt nie an der Oberfläche. */
import Foundation

public struct Eingang: Sendable {
  public var watt: Double?            // geglättet (2 s), nil = keine Rolle
  public var wattJetzt: Double?       // letzter Wert, ungeglättet
  public var wattSekunde = 0.0        // für die Aufnahme
  public var puls: Double?
  public var kadenz: Double?
  public var stand: [GeraetArt: GeraetStand] = [:]
  public init() {}
  public var rolleAn: Bool { stand[.rolle] == .an }
}
/* Kopf einer laufenden Fahrt im Journal */
public struct Fahrtkopf: Codable, Sendable, Equatable { public var start: String; public var streckeId: String; public var rev: Bool; public var route: String; public var ftp: Double; public var weight: Double; public var trainer: Bool }
/* Was ins Journal geht, in dieser Reihenfolge. Die Sekunde steht sofort drin, nicht erst am Ende der Fahrt. */
public enum Journal: Sendable, Equatable {
  case start(Fahrtkopf)
  case sekunde(Sekunde)
  case kuerze(Int)        // Auto-Pause: die stehenden Sekunden fallen wieder raus
  case fertig(Fahrt)      // speichern, Journal leeren
  case weg                // zu kurz: verwerfen
}
/* Was die Oberfläche über eine Runde vorab weiß: frühere Versuche und der schnellste ganze als Rivale */
public struct Vorwissen: Sendable { public var laeufe: [Lauf]; public var rivale: Rivale?; public init(laeufe: [Lauf] = [], rivale: Rivale? = nil) { self.laeufe = laeufe; self.rivale = rivale } }

public struct Fahrwerk: Sendable {
  public struct Ausgang: Sendable {
    public var ereignisse: [Ereignis] = []
    public var journal: [Journal] = []
    public var grade = 0.0              // an die Rolle, schon mit Steigungsstärke
    public var erg: Double?             // Watt halten: Zielleistung statt Steigung
  }
  public struct Wahl: Sendable { public var id: String; public var rev: Bool; public var basis: Double?; public var oben: Double?; public var coach = true }

  public var werte: Werte { didSet { if phase == .lobby || phase == .done { basis = grundleistung(werte.ftp); hand = basis; if phase == .lobby, let w = wahl { befehl(.wahl(streckeId: w.id, rev: w.rev, basis: w.basis, oben: w.oben, coach: w.coach)) } } } }
  public var strecken: [Strecke]
  public var vorwissen: [String: Vorwissen] = [:]     // Schlüssel: schluessel(id, rev)
  public private(set) var wahl: Wahl?
  public private(set) var zustand = Zustand()
  public private(set) var rt: Bahn?
  public private(set) var rec = Aufnahme()

  private var phase = Phase.lobby, count = 0.0, durchTritt = false
  private var climbs: [Anstieg] = []
  private var startISO = "", t = 0.0, s = 0.0, v = 0.0, up = 0.0, lastAlt: Double?
  private var coach = true, basis = 140.0, hand = 140.0, obenMal = 1.3, co: Coach?
  private var halten = false, test: Rampe?, stufe = 0, frei = false
  private var wechsel: Wechsel?, wechselAn = Set<Int>(), dauer = 0.0
  private var abstieg: (von: Double, seit: Double)?, zuletzt = 0.0   // stückweise zurück nach dem Harten
  public var wurf: UInt64?            // fester Würfel für die Wechsel (Tests); sonst jede Fahrt neu
  private var rivale: Rivale?, vorn = false
  private var segs: [(seg: Segment, best: Double?, n: Int)] = [], bestzeiten = 0
  private var gesagt = Set<String>(), ergebnis: Ergebnis?
  private var tritt = TrittStart(), abbruch = CountAbbruch()
  private var sek = 0.0, mitN = -1, mit = Zustand.Mittel()
  private var aus = Ausgang()
  private var letzter = Eingang()

  public init(werte: Werte = Werte(), strecken: [Strecke]) {
    self.werte = werte; self.strecken = strecken
    basis = grundleistung(werte.ftp); hand = basis
  }
  public static func schluessel(_ id: String, _ rev: Bool) -> String { id + (rev ? ":r" : ":h") }
  public static let anlaufS = 15.0     // so lange steigt die Rolle nach Start und Pause aufs Ziel
  private var anlauf = 0.0
  public static let mindestens = 120   // so viele aufgenommene Sekunden braucht eine Fahrt
  private mutating func sag(_ e: Ereignis) { aus.ereignisse.append(e) }
  private var masse: Double { werte.weight + werte.bike }

  /* Zielleistung: im FTP-Test die Stufe, mit Coach seine Rechnung (um das Niveau verschoben), sonst von Hand */
  private mutating func ziel() -> Double {
    if let test { abstieg = nil; return test.ziel(t) }
    if !coach { abstieg = nil; zuletzt = 0; return hand }
    guard co != nil, phase != .lobby else { return basis }
    co!.basis = basis; co!.oben = basis * obenMal
    let z = co!.ziel(ort, t)
    guard let w = wechselJetzt() else { return phase == .ride ? stufig(z) : z }
    let roh = w5(min(z * w.faktor, max(z, werte.ftp * 1.25)))
    return phase == .ride ? stufig(roh) : roh
  }
  /* Nach dem Harten stückweise zurück (Wunsch von Lukas, 13.12.2026, nur Apple): Fällt das Ziel des Coachs auf einmal
     um mehr als 8 % der Grundleistung (Ende eines Antritts, einer Treppe, hinter der Kuppe), geht es in drei Stufen zu
     je 8 s hinunter. Nach oben und bei kleinen Änderungen sofort. Wird mehrmals je Takt gerufen, rechnet nur mit t. */
  private mutating func stufig(_ roh: Double) -> Double {
    if let a = abstieg {
      let k = Int(((t - a.seit) / Fahrwerk.abstiegStufe).rounded(.down)) + 1
      if k >= 3 || roh >= zuletzt { abstieg = nil }
      else { zuletzt = max(roh, w5(a.von - (a.von - roh) * Double(k) / 3)); return zuletzt }
    }
    if zuletzt > 0 && roh < zuletzt - max(15, basis * 0.08) {
      abstieg = (zuletzt, t); zuletzt = max(roh, w5(zuletzt - (zuletzt - roh) / 3)); return zuletzt
    }
    zuletzt = roh; return roh
  }
  public static let abstiegStufe = 8.0

  /* ---------- Wechsel des Coachs ---------- */
  /* Was gerade läuft: ein Stück, das angesagt wurde, oder der Endspurt der letzten Minute einer Runde. Nicht beim
     Einrollen, nicht am Berg (dort führt die Rechnung des Coachs), nicht im FTP-Test und nicht mit eigenem Ziel. */
  private func wechselJetzt() -> (art: String, rest: Double, faktor: Double)? {
    guard coach, test == nil, phase == .ride, let co, co.rest(t) <= 0, !co.amAnstieg(ort) else { return nil }
    if let r = endspurt() { return ("Endspurt", r, 1.15) }
    guard let st = wechsel?.stueck(t), wechselAn.contains(st.gruppe) else { return nil }
    return (st.art.rawValue, st.bis - t, st.faktor(t))
  }
  /* Letzte Minute einer Runde, die mindestens acht Minuten dauert: Sekunden bis zum Ziel */
  private func endspurt() -> Double? {
    guard !frei, werte.endspurt != false, dauer >= 480, let rt, let co, rt.dist - s < 1500 else { return nil }
    let r = co.zeit(s, rt.dist, basis)
    return r <= 60 ? r : nil
  }
  /* Ansagen: 10 s vor einem harten Stück entscheidet sich, ob es kommt (nicht am Berg, genug Reserve), dann „Gleich“;
     zu Beginn groß sein Name, zum Locker ein Hinweis. Der Endspurt einmal groß. */
  private mutating func wechselAnsagen() {
    guard let co, co.rest(t) <= 0 else { return }
    if let r = endspurt(), !co.amAnstieg(ort), gesagt.insert("ws").inserted {
      sag(Ereignis(.gross, "Endspurt")); sag(Ereignis(.hinweis, kopf: "Endspurt", "\(ganz(r)) s · alles raus", ms: 3500)); return
    }
    guard let w = wechsel else { return }
    if let n = w.naechstes(t), n.hart, n.von - t <= 10, gesagt.insert("wg\(n.gruppe)").inserted {
      let voraus = s + max(v, 5) * (n.von - t)
      if !co.amAnstieg(voraus) && !co.amAnstieg(ort) && co.reserve >= 0.35 && endspurt() == nil {
        wechselAn.insert(n.gruppe)
        let hoch = w5(basis * (n.stufen.max() ?? 1)), lang = n.dauer < 90 ? "\(ganz(n.dauer)) s" : zeit(n.dauer)
        sag(Ereignis(.hinweis, kopf: "Gleich · \(n.art.rawValue)", "\(lang) · \(n.art == .treppe ? "bis " : "")\(Int(hoch)) W", ms: 4000))
      }
    }
    if let st = w.stueck(t), wechselAn.contains(st.gruppe), !co.amAnstieg(ort), gesagt.insert("wl\(st.gruppe)\(st.art.rawValue)").inserted {
      if st.hart { sag(Ereignis(.gross, st.art.rawValue)) }
      else { sag(Ereignis(.hinweis, kopf: "Locker", "\(ganz(st.dauer)) s durchatmen", ms: 3500)) }
    }
  }

  /* Stelle auf der Bahn: in der freien Fahrt wiederholt sich die Schleife */
  private var ort: Double { frei && rt != nil && rt!.dist > 0 ? s.truncatingRemainder(dividingBy: rt!.dist) : s }

  /* ---------- Start, Ende ---------- */
  /* Niveau des Coachs für eine Bahn: vorgegeben (Saison) oder nach ihrer Fahrzeit, freie Fahrt wie für eine Stunde;
     dazu der eigene Geschmack vom iPhone (etwas milder oder strenger) */
  private func niveau(_ bahn: Bahn, _ b: Double?) -> Double {
    let frei = strecken.first { $0.id == bahn.id }?.frei == true
    let n = (b ?? 0) >= 60 ? b! : grundFuer(werte.ftp, minuten: frei ? 60 : fahrzeit(bahn, 0, bahn.dist, grundleistung(werte.ftp), masse) / 60)
    return max(60, w5(n * clamp(werte.coachMal ?? 1, 0.85, 1.15)))
  }
  private mutating func start(_ id: String, _ rev: Bool, durchTritt: Bool, basis b: Double? = nil, oben: Double? = nil, alsTest: Bool = false, mitCoach: Bool = true) {
    guard let st = strecken.first(where: { $0.id == id }), phase == .lobby else { return }
    if st.test == true && !alsTest { starteTest(durchTritt: durchTritt); return }
    let bahn = bahn(st, rev: rev)
    rt = bahn; climbs = anstiege(bahn); frei = st.frei == true
    phase = .count; count = 3; self.durchTritt = durchTritt; rec = Aufnahme(); t = 0; s = 0; up = 0; lastAlt = eleAt(bahn, 0); coach = mitCoach
    basis = niveau(bahn, b)
    halten = werte.erg != false; test = nil; stufe = 0; vorn = false; gesagt = []; ergebnis = nil; bestzeiten = 0; mitN = -1
    /* Segmente der Runde mit der bisherigen Bestzeit aus allen früheren Versuchen */
    let w = vorwissen[Fahrwerk.schluessel(id, rev)]
    segs = segmente(bahn).filter { $0.art == .anstieg }.map { seg in let v = versuche(seg, w?.laeufe ?? []); return (seg, v.first?.zeit, v.count) }
    rivale = frei ? nil : w?.rivale
    obenMal = (b ?? 0) > 0 && (oben ?? 0) > (b ?? 0) ? oben! / b! : 1.3
    co = Coach(bahn, ftp: werte.ftp, m: masse, basis: basis, oben: basis * obenMal)
    hand = basis; abbruch = CountAbbruch()
    wuerfle()
  }
  private mutating func wuerfle() {
    guard let rt, let co else { return }
    dauer = frei ? 0 : co.zeit(0, rt.dist, basis)
    wechsel = werte.wechsel == 0 ? nil : Wechsel(wurf: wurf ?? UInt64.random(in: 0...UInt64.max), ab: co.warm, dauer: frei ? nil : dauer, oft: werte.wechsel == 2, ohne: Set(werte.wechselOhne ?? [])); wechselAn = []; abstieg = nil; zuletzt = 0
  }
  /* FTP-Test: flache Bahn, die Rolle hält die Stufe, jede Minute 20 W mehr */
  private mutating func starteTest(durchTritt: Bool = false) {
    guard let st = strecken.first(where: { $0.test == true }), phase == .lobby else { return }
    if !letzter.rolleAn { sag(Ereignis(.hinweis, kopf: "FTP-Test", "Erst die Rolle wecken")); return }
    start(st.id, false, durchTritt: durchTritt, alsTest: true)
    test = Rampe(ftp: werte.ftp); coach = false; halten = true; rivale = nil
  }
  private mutating func los(_ jetzt: Date) {
    guard let rt else { return }
    phase = .ride; startISO = isoText(jetzt)
    aus.journal.append(.start(Fahrtkopf(start: startISO, streckeId: rt.id, rev: rt.rev, route: rt.name, ftp: werte.ftp, weight: werte.weight, trainer: true)))
    sag(Ereignis(.gross, "Los"))
  }
  private mutating func ende(_ ganzeRunde: Bool) {
    guard phase == .ride, let rt else { return }
    let R = rec, n = R.n
    phase = .done; tritt.entschaerfen()
    /* Unter zwei Minuten ist es keine Fahrt (kurz aufgestiegen, jemandem etwas gezeigt): nicht speichern, nichts zu Strava
       (Wunsch von Lukas, 10.12.2026). Eine ganz gefahrene Runde zählt immer. */
    if n < Fahrwerk.mindestens && !ganzeRunde {
      aus.journal.append(.weg); ergebnis = nil; test = nil; phase = .lobby
      if n >= 10 { sag(Ereignis(.hinweis, "Unter 2 Minuten: nicht gespeichert", ms: 4000)) }
      return
    }
    func falls(_ a: [Double]) -> [Double]? { a.contains { $0 > 0 } ? a : nil }
    var ganzGefahren = ganzeRunde
    let name = rt.name + (rt.rev ? " (umgekehrt)" : ""), ohneRunde = test != nil || frei   // gehört zu keiner Strecke
    let ms = Int(((datum(startISO) ?? Date()).timeIntervalSince1970 * 1000).rounded())
    var r = Fahrt(id: "r\(ms)" + String((0..<4).map { _ in "0123456789abcdefghijklmnopqrstuvwxyz".randomElement()! }), start: startISO, name: name,
                  p: R.p, hr: falls(R.hr), cad: falls(R.cad), spd: falls(R.spd), dist: falls(R.dist), alt: R.alt.contains { $0 != nil } ? R.alt : nil,
                  route: ohneRunde ? nil : name, gain: runde(up), trainer: letzter.rolleAn, ftp: werte.ftp, weight: werte.weight,
                  routeId: ohneRunde ? nil : rt.id, rev: rt.rev, ganz: ganzeRunde && !ohneRunde, app: "neu")
    /* FTP-Test: 75 % der besten Minute, hängt an der Fahrt und gilt gleich als neue FTP */
    var e = Ergebnis(zeit: n, ganz: false, km: s / 1000, hm: runde(up), avgW: runde(schnitt(R.p)))
    if test != nil {
      e.testLief = true
      if let x = Rampe.ergebnis(R.p) { e.ftpTest = .init(ftp: x.ftp, best: x.best, vorher: werte.ftp); r.ftpTest = .init(ftp: x.ftp, best: x.best, before: werte.ftp) }
      r.name = "FTP-Test"; test = nil; ganzGefahren = false
    }
    e.ganz = ganzGefahren; e.bestzeiten = bestzeiten; e.id = r.id
    if let rv = rivale { e.rivaleStart = rv.start; e.rivaleDauer = rv.dauer; if ganzGefahren { e.abstand = Double(n - rv.dauer) } }
    ergebnis = e
    aus.journal.append(.fertig(r))
  }

  /* Nach einem Absturz: laufende Fahrt aus dem Journal fortsetzen */
  public mutating func setzeFort(_ kopf: Fahrtkopf, _ sekunden: [Sekunde]) {
    guard !sekunden.isEmpty, let st = strecken.first(where: { $0.id == kopf.streckeId }) else { return }
    let bahn = bahn(st, rev: kopf.rev)
    rt = bahn; climbs = anstiege(bahn); frei = st.frei == true
    co = Coach(bahn, ftp: werte.ftp, m: masse, basis: basis, oben: basis * obenMal)
    rec = Aufnahme(); for x in sekunden { rec.haengeAn(x) }
    startISO = kopf.start; t = Double(rec.n); s = rec.dist.last ?? 0; v = (rec.spd.last ?? 0) / 3.6; lastAlt = eleAt(bahn, ort); phase = .ride; up = 0
    halten = werte.erg != false; coach = true; hand = basis
    wuerfle()
    for i in 1..<max(1, rec.n) { if let a = rec.alt[i - 1], let b = rec.alt[i], b > a { up += b - a } }
  }

  /* ---------- Befehle der Oberfläche ---------- */
  public mutating func befehl(_ b: Befehl) {
    switch b {
    case let .wahl(id, rev, b, oben, coach):
      wahl = Wahl(id: id, rev: rev, basis: b, oben: oben, coach: coach)
      if phase == .lobby, let st = strecken.first(where: { $0.id == id }), st.test != true { basis = niveau(bahn(st, rev: rev), b); hand = basis }   // die Lobby zeigt schon, womit es losgeht
    case let .start(id, rev, basis, oben, coach): start(id, rev, durchTritt: false, basis: basis, oben: oben, mitCoach: coach)
    case .test: starteTest()
    case .halten:
      if phase == .ride && test == nil { halten.toggle(); sag(Ereignis(.hinweis, kopf: "Watt halten", halten ? "An · die Rolle hält das Ziel" : "Aus · du spürst die Steigung", ms: 2600)) }
    case .abbruch: if phase == .count { phase = .lobby; test = nil; tritt.entschaerfen() }
    case let .pause(an): if phase == .ride { rec.vonHand(an ?? !rec.pause) }
    case .ende: ende(false)
    case .lobby: if phase == .done { phase = .lobby; ergebnis = nil; s = 0; t = 0 }
    case .coach:
      if phase != .ride || test != nil { return }
      if coach { hand = ziel() }
      coach.toggle()
      sag(Ereignis(.hinweis, kopf: "Coach", coach ? "An · Ziel folgt der Strecke" : "Aus · du stellst das Ziel", ms: 2600))
    case let .stufe(d):
      if test != nil { return }
      if coach { basis = clamp(basis + d / 2, 60, 500) } else { hand = clamp(hand + d, 60, 600) }
    }
    sende()
  }

  /* Meldungen während der Fahrt: Anstieg voraus, Coach, Segmente, Rivale überholt */
  private mutating func meldungen() {
    for (i, c) in climbs.enumerated() {
      let d = c.s - s
      if d > 0 && d < 300 && gesagt.insert("a\(i)").inserted {
        let w = coach && co != nil && i < co!.climbs.count ? " · \(Int(co!.climbs[i].w)) W" : " im Schnitt"
        sag(Ereignis(.hinweis, kopf: "Anstieg voraus", "\(fmt(c.len / 1000, 1)) km · \(fmt(c.g, 1)) %\(w)"))
      }
    }
    if coach, let a = co?.ansage(s, t) { sag(Ereignis(.hinweis, kopf: a.kopf, a.text, ms: 4200)) }
    if coach { wechselAnsagen() }
    /* Segmente: am Fuß die Bestzeit ansagen, oben die eigene Zeit dagegenhalten */
    for x in segs {
      let k = x.seg.id
      if s >= x.seg.von && s < x.seg.bis && gesagt.insert("f" + k).inserted {
        sag(Ereignis(.gross, "Segment"))
        sag(Ereignis(.hinweis, kopf: "Anstieg · \(fmt(x.seg.len / 1000, 1)) km", x.best.map { "Bestzeit " + zeit($0) } ?? "Erste Zeit zählt", ms: 4200))
      }
      if gesagt.contains("f" + k) && s >= x.seg.bis && gesagt.insert("k" + k).inserted {
        sag(Ereignis(.gross, "Kuppe"))
        if let z = zeitAuf(x.seg, rec.dist + [s]) {
          let d = x.best.map { z - $0 }
          if d == nil || d! < 0 { bestzeiten += 1 }
          let text = d == nil ? "Erste Zeit " + zeit(z) : abs(d!) < 0.5 ? "Genau deine Bestzeit" : "\(fmt(abs(d!))) s \(d! < 0 ? "schneller als je zuvor" : "über deiner Bestzeit")"
          sag(Ereignis(.hinweis, kopf: "Segment geschafft", text, ms: 4200))
        }
      }
    }
    if let rv = rivale, t > 20 {
      let ort = rv.ort(t), jetztVorn = s > ort + 3
      if jetztVorn && !vorn && ort > 50 { sag(Ereignis(.gross, "Vorbei")); sag(Ereignis(.hinweis, kopf: "Rivale überholt", "Du liegst vor dir vom " + tag(rv.start))) }
      if jetztVorn || s < ort - 3 { vorn = jetztVorn }
    }
  }

  /* ---------- Takt ---------- */
  /* dt: vergangene Sekunden seit dem letzten Takt (die Oberfläche ruft zehnmal pro Sekunde) */
  public mutating func takt(dt roh: Double, _ e: Eingang, jetzt: Date = Date()) -> Ausgang {
    letzter = e
    let dt = min(max(roh, 0), 2), pow = e.watt, m = masse
    let faehrt = phase == .ride && !rec.pause
    let grade = rt != nil && phase != .lobby ? gradeAt(rt!, ort) : 0
    /* Physik in kleinen Schritten */
    var rest = dt
    while rest > 1e-6 {
      let h = min(0.25, rest); rest -= h
      v = pow == nil ? 0 : schritt(v, pow!, phase == .lobby || rt == nil ? 0 : gradeAt(rt!, ort), m, h)
      if faehrt, let rt {
        s = frei ? s + v * h : min(rt.dist, s + v * h); t += h
        let alt = eleAt(rt, ort)
        if let l = lastAlt, alt > l { up += alt - l }
        lastAlt = alt
      }
    }
    switch phase {
    case .lobby:
      if e.rolleAn && tritt.tritt(pow, e.kadenz, dt), let w = wahl { start(w.id, w.rev, durchTritt: true, basis: w.basis, oben: w.oben, mitCoach: w.coach) }
    case .count:
      count -= dt
      if durchTritt && abbruch.pruefe(e.wattJetzt, dt) { phase = .lobby; test = nil }
      else if count <= 0 { los(jetzt) }
    case .ride:
      guard let rt else { break }
      /* eine Zeile pro gefahrener Sekunde */
      while phase == .ride && !rec.pause && rec.n < Int(t.rounded(.down)) {
        let x = Sekunde(p: e.wattSekunde, hr: e.puls ?? 0, cad: e.kadenz ?? 0, spd: runde(v * 36) / 10, dist: runde(s * 10) / 10, alt: runde(eleAt(rt, ort) * 10) / 10)
        let folge = rec.sekunde(x)
        aus.journal.append(.sekunde(x))
        co?.sekunde(x.p)
        var pausiert = false
        if case let .pause(k) = folge { aus.journal.append(.kuerze(k)); t = Double(rec.n); pausiert = true }
        if test != nil {
          /* nächste Stufe ansagen; Schluss, wenn es nicht mehr geht (oder gar nicht mehr getreten wird) */
          let st = test!.stufe(t)
          if st != stufe { stufe = st; sag(Ereignis(.hinweis, kopf: "Stufe \(st + 1)", "\(Int(test!.ziel(t))) W", ms: 3000)) }
          if test!.sekunde(t, watt: x.p, kadenz: x.cad > 0 ? x.cad : nil) || pausiert { ende(false); break }
        }
      }
      /* automatisch pausiert: einmal pro Sekunde schauen, ob wieder getreten wird */
      sek += dt
      if sek >= 1 { sek = 0; _ = rec.warte(pow) }
      if phase == .ride && !rec.pause && test == nil { meldungen() }
      if phase == .ride && !frei && s >= rt.dist { ende(true) }
    case .done: break
    }
    /* Steigung an die Rolle (mit Steigungsstärke), in der Lobby flach. Watt halten: die Rolle regelt auf das Ziel. */
    aus.grade = phase == .ride || phase == .count ? grade * werte.diff : 0
    /* Weich anfahren (Wunsch von Lukas, 10.12.2026: beim Lostreten war die Rolle sofort viel zu schwer): Nach dem Start
       und nach jeder Pause verlangt die Rolle erst die Hälfte und steigt in 15 s aufs Ziel. Unter 60 Umdrehungen gibt
       sie im selben Maß nach, damit niedrige Kadenz nicht zum Festtreten wird. Nie unter 60 W, nicht im FTP-Test.
       Die Anzeige zeigt weiter das volle Ziel. */
    let regelt = halten && phase == .ride && !rec.pause
    anlauf = regelt ? min(Fahrwerk.anlaufS, anlauf + dt) : 0
    if regelt {
      let z = ziel()
      var teil = test != nil ? 1 : 0.5 + 0.5 * anlauf / Fahrwerk.anlaufS
      if test == nil, let k = e.kadenz, k > 0, k < 60 { teil = min(teil, max(0.5, k / 60)) }
      aus.erg = min(z, max(60, (z * teil / 5).rounded() * 5))
    } else { aus.erg = nil }
    sende()
    defer { aus = Ausgang() }
    return aus
  }

  /* Schnitt der Fahrt bis hierher, einmal je aufgenommener Sekunde gerechnet; Puls und Kadenz nur, wo gemessen wurde */
  private mutating func mittel() -> Zustand.Mittel {
    if rec.n != mitN {
      mitN = rec.n
      func pos(_ a: [Double]) -> Double? { let b = a.filter { $0 > 0 }; return b.isEmpty ? nil : runde(schnitt(b)) }
      mit.w = rec.n > 0 ? runde(schnitt(rec.p)) : nil; mit.hr = pos(rec.hr); mit.cad = pos(rec.cad)
    }
    var x = mit; x.kmh = t >= 5 ? s / t * 3.6 : nil
    return x
  }
  private mutating func sende() {
    let ride = phase == .ride, e = letzter
    var z = Zustand()
    z.phase = phase; z.pause = rec.pause; z.auto = rec.auto; z.geraete = e.stand
    z.w = e.watt; z.hr = e.puls; z.cad = e.kadenz; z.v = v; z.s = s; z.t = t; z.up = up
    z.grade = rt != nil && phase != .lobby ? gradeAt(rt!, ort) : 0
    z.ziel = ziel(); z.coach = coach; z.basis = basis; z.ftp = werte.ftp; z.count = max(0, count)
    z.warm = ride && coach && test == nil ? co?.rest(t) ?? 0 : 0
    if ride, let w = wechselJetzt() { z.wechsel = w.art; z.wechselRest = w.rest }
    else if ride && coach && test == nil, let n = wechsel?.naechstes(t), n.hart, wechselAn.contains(n.gruppe), n.von - t <= 10 {
      z.wechsel = n.art.rawValue; z.wechselRest = n.von - t; z.wechselGleich = true
    }
    z.mittel = ride || phase == .done ? mittel() : Zustand.Mittel()
    z.halten = halten && phase != .lobby
    z.testStufe = test != nil && phase != .lobby ? test!.stufe(t) + 1 : nil
    z.frei = frei && phase != .lobby
    z.streckeId = phase != .lobby ? rt?.id : nil; z.rev = rt?.rev ?? false
    if let rv = rivale { z.rivaleStart = rv.start; if ride { z.gs = rv.ort(t); z.gap = t - rv.wann(s) } }
    z.ergebnis = ergebnis
    zustand = z
  }
}
