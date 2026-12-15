/* Eine ganze Fahrt ohne Geräte, ohne Uhr, ohne Oberfläche: Start beim Tritt, Countdown, Runde, Auto-Pause, Ergebnis.
   Dazu die Bluetooth-Pakete und die Steuerung der Rolle. Alle Daten erfunden. */
import Foundation
import Testing
@testable import WattbuchKern

/* 3 km mit einem Hügel, damit eine ganze Runde schnell durch ist (wie in test/app.spec.js) */
func kurzeStrecke() -> Strecke {
  let ele = (0...120).map { i -> Double in let d = Double(i) * 25; return runde((150 + (d > 800 && d < 2200 ? 45 * sin((d - 800) / 1400 * .pi) : 0)) * 10) / 10 }
  let line = (0...60).map { i -> [Double] in [50 + sin(Double(i) / 60 * 2) * 0.004, 10 + Double(i) * 50 / 71500] }
  return Strecke(id: "test-kurz", name: "Testrunde", dist: 3000, step: 25, gain: 45, ele: ele, line: line)
}
func eingang(_ w: Double?, kadenz: Double? = 85, puls: Double? = 130) -> Eingang {
  var e = Eingang(); e.watt = w; e.wattJetzt = w; e.wattSekunde = w ?? 0; e.kadenz = w == nil ? nil : kadenz; e.puls = puls
  e.stand = [.rolle: w == nil ? .aus : .an, .puls: .an, .kadenz: .an]
  return e
}
struct Lauf_ { var ereignisse: [Ereignis] = []; var journal: [Journal] = []; var erg: [Double] = []; var grade: [Double] = [] }
/* sek Sekunden lang treten; watt bekommt den Zustand und sagt, was der Fahrer tritt */
func fahre(_ f: inout Fahrwerk, sek: Double, _ lauf: inout Lauf_, watt: (Zustand) -> Double?) {
  for _ in 0..<Int(sek * 10) {
    let a = f.takt(dt: 0.1, eingang(watt(f.zustand)), jetzt: Date(timeIntervalSince1970: 1_800_000_000))
    lauf.ereignisse += a.ereignisse; lauf.journal += a.journal
    if let e = a.erg { lauf.erg.append(e) }; lauf.grade.append(a.grade)
  }
}

@Test func ganzeRundeVomErstenTrittBisZumErgebnis() {
  var f = Fahrwerk(strecken: [kurzeStrecke(), testbahn()]), lauf = Lauf_()
  f.befehl(.wahl(streckeId: "test-kurz", rev: false))
  fahre(&f, sek: 2, &lauf) { _ in 0 }
  #expect(f.zustand.phase == .lobby)
  fahre(&f, sek: 3.2, &lauf) { _ in 150 }                 // 3 s treten: Countdown
  #expect(f.zustand.phase == .count)
  fahre(&f, sek: 3.2, &lauf) { _ in 150 }
  #expect(f.zustand.phase == .ride)
  #expect(lauf.journal.first == .start(Fahrtkopf(start: "2027-01-15T08:00:00.000Z", streckeId: "test-kurz", rev: false, route: "Testrunde", ftp: 200, weight: 75, trainer: true)))
  fahre(&f, sek: 900, &lauf) { z in z.phase == .ride ? z.ziel : 0 }   // tritt genau das Ziel, bis die Runde zu Ende ist
  let z = f.zustand
  #expect(z.phase == .done)
  let e = try! #require(z.ergebnis)
  #expect(e.ganz && abs(e.km - 3) < 0.001 && e.hm >= 44 && e.hm <= 46 && e.zeit > 200 && e.zeit < 600)
  guard case let .fertig(fahrt) = lauf.journal.last else { Issue.record("keine Fahrt gespeichert"); return }
  #expect(fahrt.p.count == e.zeit && fahrt.dist!.last! > 2980 && fahrt.routeId == "test-kurz" && fahrt.ganz == true && fahrt.app == "neu" && fahrt.trainer)
  #expect(fahrt.id == e.id && fahrt.id.hasPrefix("r1800000000000"))
  #expect(lauf.journal.filter { if case .sekunde = $0 { true } else { false } }.count == e.zeit)   // jede Sekunde stand sofort im Journal
  /* Watt halten ist an, solange nicht abgeschaltet: die Rolle bekam die Zielleistung; am Hügel gab es Meldungen */
  #expect(lauf.erg.count > 1000 && lauf.erg.allSatisfy { $0 >= 60 })
  #expect(lauf.ereignisse.contains { $0.text == "Los" } && lauf.ereignisse.contains { $0.kopf == "Anstieg voraus" } && lauf.ereignisse.contains { $0.text.hasPrefix("Einrollen") })
  /* nach der Runde startet Ausrollen keine neue: erst nach 10 s Ruhe wieder scharf */
  f.befehl(.lobby); fahre(&f, sek: 5, &lauf) { _ in 120 }
  #expect(f.zustand.phase == .lobby)
  fahre(&f, sek: 11, &lauf) { _ in 0 }; fahre(&f, sek: 3.2, &lauf) { _ in 120 }
  #expect(f.zustand.phase == .count)
}

@Test func autoPauseKuerztUndFaehrtWeiter_abbruchImCountdown_zuKurzWirdVerworfen() {
  var f = Fahrwerk(strecken: [kurzeStrecke()]), lauf = Lauf_()
  f.befehl(.wahl(streckeId: "test-kurz", rev: true))
  fahre(&f, sek: 3.2, &lauf) { _ in 150 }; fahre(&f, sek: 1.2, &lauf) { _ in 0 }   // aufhören bricht den Countdown ab
  #expect(f.zustand.phase == .lobby)
  fahre(&f, sek: 6.5, &lauf) { _ in 150 }
  #expect(f.zustand.phase == .ride && f.zustand.rev)
  fahre(&f, sek: 5, &lauf) { _ in 150 }; f.befehl(.ende)   // unter 10 s: keine Fahrt, kein Wort dazu
  fahre(&f, sek: 0.1, &lauf) { _ in 0 }                    // was ein Befehl auslöst, kommt mit dem nächsten Takt heraus
  #expect(f.zustand.phase == .lobby && lauf.journal.last == .weg && !lauf.ereignisse.contains { $0.text.contains("nicht gespeichert") })
  /* unter zwei Minuten: auch keine Fahrt, aber mit Hinweis */
  f.befehl(.start(streckeId: "test-kurz", rev: false, basis: 180, oben: 240)); fahre(&f, sek: 3.1, &lauf) { _ in 0 }
  fahre(&f, sek: 100, &lauf) { _ in 180 }; f.befehl(.ende); fahre(&f, sek: 0.1, &lauf) { _ in 0 }
  #expect(f.zustand.phase == .lobby && lauf.journal.last == .weg && lauf.ereignisse.last?.text == "Unter 2 Minuten: nicht gespeichert")

  f.befehl(.start(streckeId: "test-kurz", rev: false, basis: 180, oben: 240))
  fahre(&f, sek: 3.1, &lauf) { _ in 0 }                    // von Hand gestartet: Stillstand bricht nicht ab
  fahre(&f, sek: 130, &lauf) { _ in 180 }
  #expect(f.zustand.phase == .ride && f.zustand.basis == 180)
  fahre(&f, sek: 8, &lauf) { _ in 0 }
  #expect(f.zustand.pause && f.zustand.auto && f.rec.n < 131 && lauf.journal.contains { if case .kuerze = $0 { true } else { false } })
  let t = f.zustand.t
  fahre(&f, sek: 5, &lauf) { _ in 0 }; #expect(f.zustand.t == t)   // die Uhr steht
  fahre(&f, sek: 3, &lauf) { _ in 180 }; #expect(!f.zustand.pause)
  f.befehl(.pause()); fahre(&f, sek: 4, &lauf) { _ in 180 }; #expect(f.zustand.pause && !f.zustand.auto)   // von Hand bleibt pausiert
  f.befehl(.pause()); f.befehl(.coach); #expect(!f.zustand.coach)
  let ziel = f.zustand.ziel; f.befehl(.stufe(10)); #expect(f.zustand.ziel == ziel + 10)
  f.befehl(.halten); fahre(&f, sek: 1, &lauf) { _ in 180 }
  #expect(!f.zustand.halten && lauf.grade.last! != 0 || f.zustand.grade == 0)
  f.befehl(.ende)
  #expect(f.zustand.phase == .done && f.zustand.ergebnis?.ganz == false)
}

@Test func rivaleSegmenteUndFortsetzenNachAbsturz() {
  var f = Fahrwerk(strecken: [kurzeStrecke()]), lauf = Lauf_()
  /* ein früherer, langsamer Versuch: 5 m/s */
  let alt = (1...600).map { Double($0) * 5 }
  f.vorwissen[Fahrwerk.schluessel("test-kurz", false)] = Vorwissen(laeufe: [Lauf(id: "x", start: "2026-11-01T17:00:00.000Z", dist: alt)], rivale: Rivale(start: "2026-11-01T17:00:00.000Z", dist: alt))
  f.befehl(.start(streckeId: "test-kurz", rev: false)); fahre(&f, sek: 3.1, &lauf) { _ in 200 }
  fahre(&f, sek: 100, &lauf) { _ in 230 }
  #expect(f.zustand.gs != nil && f.zustand.gap != nil && f.zustand.gap! < 0)   // schneller als der Rivale
  /* Absturz: ein neues Fahrwerk setzt aus dem Journal fort */
  var kopf: Fahrtkopf?; var sek: [Sekunde] = []
  for j in lauf.journal { switch j { case let .start(k): kopf = k; case let .sekunde(x): sek.append(x); case let .kuerze(n): sek = Array(sek.prefix(n)); default: break } }
  var g = Fahrwerk(strecken: [kurzeStrecke()])
  g.setzeFort(kopf!, sek)
  var lauf2 = Lauf_(); fahre(&g, sek: 0.1, &lauf2) { _ in 230 }
  #expect(g.zustand.phase == .ride && abs(g.zustand.s - f.zustand.s) < 12 && g.rec.n == f.rec.n)
  fahre(&f, sek: 600, &lauf) { z in z.phase == .ride ? 230 : 0 }
  let e = try! #require(f.zustand.ergebnis)
  #expect(e.ganz && e.abstand! < 0 && e.rivaleDauer == 600 && e.bestzeiten == 0, "\(e)")   // am Hügel war der alte Versuch (5 m/s bergauf) schneller
  #expect(lauf.ereignisse.contains { $0.text.hasSuffix("über deiner Bestzeit") })
  #expect(lauf.ereignisse.contains { $0.text == "Vorbei" } && lauf.ereignisse.contains { $0.text == "Kuppe" } && lauf.ereignisse.contains { $0.kopf == "Segment geschafft" })
}

@Test func ftpTestHaeltDieStufeUndSetztDasErgebnis() {
  var f = Fahrwerk(strecken: [kurzeStrecke(), testbahn()]), lauf = Lauf_()
  f.befehl(.test); #expect(f.zustand.phase == .lobby)      // ohne Rolle kein Test
  fahre(&f, sek: 0.1, &lauf) { _ in 0 }; #expect(lauf.ereignisse.last?.text == "Erst die Rolle wecken")
  f.befehl(.test); fahre(&f, sek: 3.1, &lauf) { _ in 150 }
  #expect(f.zustand.phase == .ride && f.zustand.testStufe == 1 && f.zustand.ziel == 100)
  fahre(&f, sek: 1500, &lauf) { z in z.phase == .ride ? min(z.ziel, 310) : 0 }   // mehr als 310 W geht nicht
  let e = try! #require(f.zustand.ergebnis)
  #expect(e.testLief && e.ftpTest != nil && e.ftpTest!.best >= 300 && e.ftpTest!.best <= 310 && e.ftpTest!.ftp == runde(e.ftpTest!.best * 0.75))
  guard case let .fertig(fahrt) = lauf.journal.last else { Issue.record("keine Fahrt"); return }
  #expect(fahrt.name == "FTP-Test" && fahrt.routeId == nil && fahrt.ftpTest?.before == 200)
}

@Test func bluetoothPakete() {
  /* Indoor Bike Data: Tempo, Trittfrequenz 88 (×2), Leistung 180, Puls 132 */
  #expect(Paket.indoorBike([0x44, 0x02, 0x4e, 0x0c, 176, 0, 180, 0, 132]) == Messwert(pow: 180, cad: 88, hr: 132))
  #expect(Paket.indoorBike([0x44, 0x02, 0x4e]) == nil)                    // abgeschnitten
  #expect(Paket.indoorBike([0x40, 0x00, 0, 0, 0xfb, 0xff])?.pow == -5)    // negative Leistung kommt an, der Puffer macht 0 daraus
  #expect(Paket.puls([0, 141]) == 141); #expect(Paket.puls([1, 0x2c, 0x01]) == 300); #expect(Paket.puls([]) == nil)
  let l = Paket.leistung([0x20, 0, 250, 0, 10, 0, 0, 4])
  #expect(l?.pow == 250 && l?.kurbel == Kurbelstand(rev: 10, t: 1024))
  #expect(Paket.kurbel([2, 11, 0, 0x55, 0x06]) == Kurbelstand(rev: 11, t: 0x655))
  #expect(Paket.kurbel([1, 0, 0, 0, 0, 0, 0]) == nil)
  #expect(Paket.abgelehnt([0x80, 0x00, 0x05]) && !Paket.abgelehnt([0x80, 0x00, 0x01]) && !Paket.abgelehnt([0x80, 0x05, 0x02]))
  /* Kurbel: eine Umdrehung in 2/3 s = 90 U/min, auch über den Überlauf; 2,5 s ohne neue Umdrehung = 0 */
  var k = Kurbel()
  #expect(k.aus(Kurbelstand(rev: 65535, t: 65000), jetzt: 0) == nil)
  #expect(k.aus(Kurbelstand(rev: 0, t: (65000 + 683) % 65536), jetzt: 0.7) == 90)
  #expect(k.aus(Kurbelstand(rev: 0, t: 147), jetzt: 1.5) == nil)
  #expect(k.aus(Kurbelstand(rev: 0, t: 147), jetzt: 3.3) == 0)
}

@Test func messpufferUndSteuerung() {
  var m = Messpuffer(); let an: [GeraetArt: GeraetStand] = [.rolle: .an, .puls: .an, .kadenz: .aus]
  #expect(m.watt(rolleAn: false, 0) == nil && m.watt(rolleAn: true, 0) == 0)
  for i in 0..<20 { m.feed(Messwert(pow: i < 10 ? 100 : 200, cad: 80, hr: 150), von: .rolle, stand: an, jetzt: Double(i) * 0.5) }
  #expect(m.watt(rolleAn: true, 9.5) == 200 && m.wattSekunde(9.5) == 200 && m.wattJetzt(rolleAn: true, 9.5) == 200)
  #expect(m.kadenz(9.5) == 80)       // Trittfrequenz der Rolle zählt, solange kein eigener Sensor verbunden ist
  #expect(m.puls(9.5) == nil)        // Puls der Rolle zählt nicht, wenn ein Gurt verbunden ist
  m.feed(Messwert(hr: 141), von: .puls, stand: an, jetzt: 9.6); #expect(m.puls(10) == 141 && m.puls(15) == nil)
  #expect(m.wattJetzt(rolleAn: true, 12) == 0 && m.kadenz(13) == nil && m.stilleWatt(12) == 2.5)
  /* Steuerung: erst anfordern und starten, dann Steigung nur bei Änderung ab 0,2 %, Zielleistung nur bei neuem Wert */
  var s = Steuerung()
  #expect(s.befehle(grade: 2.54, erg: nil, jetzt: 0) == [[0x00], [0x07], [0x11, 0, 0, 250, 0, 40, 51]])
  #expect(s.befehle(grade: 2.6, erg: nil, jetzt: 1).isEmpty && s.befehle(grade: 2.6, erg: nil, jetzt: 9) == [[0x11, 0, 0, 4, 1, 40, 51]])
  #expect(s.befehle(grade: -1, erg: nil, jetzt: 10) == [[0x11, 0, 0, 0x9c, 0xff, 40, 51]])
  #expect(s.befehle(grade: 0, erg: 185, jetzt: 11) == [[0x05, 185, 0]] && s.befehle(grade: 3, erg: 185, jetzt: 12).isEmpty)
  #expect(s.befehle(grade: 0, erg: 300, jetzt: 13) == [[0x05, 0x2c, 0x01]])
  s.abgelehnt(); #expect(s.befehle(grade: 5, erg: nil, jetzt: 14).isEmpty && s.verweigert)
  s.neu(); #expect(s.befehle(grade: 5, erg: nil, jetzt: 15).count == 3)
}

@Test func powermeterVorRolle() {
  /* Mit Powermeter zählen seine Watt und seine Kadenz; die Rolle misst 10 % mehr, also bekommt sie mehr Ziel geschickt */
  var m = Messpuffer(); let an: [GeraetArt: GeraetStand] = [.rolle: .an, .leistung: .an, .puls: .aus, .kadenz: .aus]
  #expect(m.ergFuer(200, powermeter: true) == 200)
  for i in 0..<1200 {
    let t = Double(i) * 0.25
    m.feed(Messwert(pow: 220, cad: 70), von: .rolle, stand: an, jetzt: t)
    m.feed(Messwert(pow: 200, cad: 90), von: .leistung, stand: an, jetzt: t + 0.1)
  }
  #expect(m.watt(rolleAn: true, 300) == 200 && m.wattSekunde(300) == 200 && m.kadenz(300) == 90)
  #expect(abs(m.faktor - 1.1) < 0.01 && m.ergFuer(200, powermeter: true) == 220 && m.ergFuer(200, powermeter: false) == 200)
  /* Powermeter schweigt: Kadenz kommt wieder von der Rolle; ist es weg, zählen auch die Watt der Rolle wieder */
  m.feed(Messwert(pow: 220, cad: 70), von: .rolle, stand: an, jetzt: 303.5)
  #expect(m.kadenz(303.6) == 70)
  var weg = an; weg[.leistung] = .sucht
  for i in 0..<12 { m.feed(Messwert(pow: 220), von: .rolle, stand: weg, jetzt: 304 + Double(i) * 0.25) }
  #expect(m.watt(rolleAn: true, 307) == 220)
  /* Abgleich nur im Tritt und höchstens ±15 % */
  var n = Messpuffer()
  for i in 0..<2000 { let t = Double(i) * 0.25; n.feed(Messwert(pow: 400), von: .rolle, stand: an, jetzt: t); n.feed(Messwert(pow: 200), von: .leistung, stand: an, jetzt: t) }
  #expect(n.faktor == 1.15)
  var k = Messpuffer()
  for i in 0..<400 { let t = Double(i) * 0.25; k.feed(Messwert(pow: 60), von: .rolle, stand: an, jetzt: t); k.feed(Messwert(pow: 40), von: .leistung, stand: an, jetzt: t) }
  #expect(k.faktor == 1)
  /* Wachhund: Ein stummes Powermeter ist nur weg, wenn die Rolle derweil Tritt misst; im Stand schweigt es normal */
  var w = Messpuffer()
  #expect(!w.rolleTritt(1))
  w.feed(Messwert(pow: 0), von: .rolle, stand: an, jetzt: 1); #expect(!w.rolleTritt(1.5))
  w.feed(Messwert(pow: 150), von: .rolle, stand: an, jetzt: 2); #expect(w.rolleTritt(2.5) && !w.rolleTritt(6))
}

@Test func speicherJournalUndRivale() throws {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wattbuch-swift-test-\(UUID().uuidString)")
  defer { try? FileManager.default.removeItem(at: dir) }
  let sp = Speicher(ordner: dir), st = kurzeStrecke()
  sp.streckeSpeichern(st); #expect(sp.strecken() == [st])
  var w = sp.werte(); #expect(w.ftp == 200 && w.diff == 0.5); w.ftp = 240; sp.werteSpeichern(w); #expect(sp.werte().ftp == 240)
  /* eine Fahrt fahren, das Journal läuft mit; mittendrin „stürzt die App ab“ */
  var f = Fahrwerk(werte: w, strecken: [st]), lauf = Lauf_()
  f.befehl(.start(streckeId: st.id, rev: false))
  for _ in 0..<600 { sp.verarbeite(f.takt(dt: 0.1, eingang(200), jetzt: Date(timeIntervalSince1970: 1_800_000_000)).journal) }
  let j = try #require(Speicher(ordner: dir).journalLesen())
  #expect(j.kopf.streckeId == st.id && j.kopf.ftp == 240 && j.sek.count == f.rec.n && j.sek.last?.dist == f.rec.dist.last)
  /* weiterfahren bis zum Ende: die Fahrt liegt als Datei da, das Journal ist weg */
  var fertig: Fahrt?
  for _ in 0..<9000 where fertig == nil { fertig = sp.verarbeite(f.takt(dt: 0.1, eingang(200)).journal) }
  let r = try #require(fertig)
  #expect(sp.fahrt(r.id) == r && sp.journalLesen() == nil && r.ganz == true)
  /* nächste Runde: die gefahrene ist Rivale und Versuch; in der Gegenrichtung nicht */
  let v = sp.vorwissen(st, rev: false)
  #expect(v.laeufe.count == 1 && v.rivale?.dauer == r.p.count && sp.vorwissen(st, rev: true).rivale == nil)
  /* Absturz ohne Fortsetzen: aus dem liegen gebliebenen Journal wird eine Fahrt */
  var g = Fahrwerk(werte: w, strecken: [st]); g.befehl(.start(streckeId: st.id, rev: true))
  for _ in 0..<1500 { sp.verarbeite(g.takt(dt: 0.1, eingang(180)).journal) }   // gut zwei Minuten: darunter wäre es keine Fahrt
  let rest = try #require(Speicher(ordner: dir).journalRetten())
  #expect(rest.gerettet == true && rest.rev == true && rest.p.count == g.rec.n && sp.journalLesen() == nil && sp.fahrten().count == 2)
  _ = lauf
}

@Test func kurveDerWelt() {
  let rt = bahn(erzeuge(GEN_START[0].0, seed: GEN_START[0].1), rev: false), k = kurve(rt)
  #expect(k.n == Int(runde(rt.dist / 5)) + 1)
  #expect(abs((k.y.min() ?? 0) - 30) < 0.5)                         // tiefster Punkt liegt auf 30
  #expect(abs(k.ds - 5) < 0.6)                                      // Punkte etwa alle 5 m
  for i in stride(from: 0, to: k.n, by: 50) { #expect(abs(hypot(k.tx[i], k.tz[i]) - 1) < 1e-6) }
  let (i, f) = stelle(k, rt.dist / 2)
  #expect(i == (k.n - 1) / 2 || i == (k.n - 1) / 2 - 1); #expect(f >= 0 && f < 1)
}

@Test func freieFahrtHatKeinEndeUndGehoertZuKeinerRunde_streckeStartetOhneCoach() {
  var f = Fahrwerk(strecken: [kurzeStrecke(), freibahn()]), lauf = Lauf_()
  let lang = bahn(freibahn()).dist
  f.befehl(.wahl(streckeId: "frei", rev: false))
  fahre(&f, sek: 6.5, &lauf) { _ in 150 }                  // lostreten startet, der Coach führt
  #expect(f.zustand.phase == .ride && f.zustand.frei && f.zustand.coach && f.zustand.gs == nil)
  fahre(&f, sek: lang / 8, &lauf) { _ in 330 }             // weiter als die Schleife lang ist
  #expect(f.zustand.phase == .ride && f.zustand.s > lang && f.zustand.grade == 0)
  f.befehl(.ende); fahre(&f, sek: 0.1, &lauf) { _ in 0 }
  guard case let .fertig(r)? = lauf.journal.last else { Issue.record("keine Fahrt"); return }
  #expect(r.name == "Freie Fahrt" && r.routeId == nil && r.route == nil && r.ganz == false && (r.dist?.last ?? 0) > lang)

  f.befehl(.lobby)
  f.befehl(.wahl(streckeId: "test-kurz", rev: false, coach: false))   // eine gewählte Strecke startet ohne Coach, er bleibt schaltbar
  fahre(&f, sek: 12, &lauf) { _ in 0 }; fahre(&f, sek: 6.5, &lauf) { _ in 150 }
  #expect(f.zustand.phase == .ride && !f.zustand.coach && !f.zustand.frei)
  f.befehl(.coach); fahre(&f, sek: 0.1, &lauf) { _ in 150 }
  #expect(f.zustand.coach)
}

@Test func rolleFaehrtWeichAnUndGibtBeiNiedrigerKadenzNach() {
  var f = Fahrwerk(strecken: [kurzeStrecke()]), lauf = Lauf_()
  f.befehl(.start(streckeId: "test-kurz", rev: false, basis: 200, oben: 260, coach: false))      // eigenes Ziel: 200 W, ohne Einrollen
  fahre(&f, sek: 3.1, &lauf) { _ in 150 }; lauf.erg = []
  fahre(&f, sek: 0.2, &lauf) { _ in 150 }
  #expect(f.zustand.phase == .ride && !f.zustand.coach && f.zustand.ziel == 200 && lauf.erg.first! <= 105)   // erst die Hälfte, die Anzeige zeigt das volle Ziel
  fahre(&f, sek: 7.5, &lauf) { _ in 150 }; #expect(lauf.erg.last! >= 140 && lauf.erg.last! <= 160)
  fahre(&f, sek: 9, &lauf) { _ in 150 }; #expect(lauf.erg.last == 200)
  #expect(zip(lauf.erg, lauf.erg.dropFirst()).allSatisfy { $0 <= $1 })                             // nur aufwärts
  /* niedrige Kadenz: die Rolle gibt nach, mit 85 hält sie wieder das Ziel */
  for _ in 0..<5 { lauf.erg.append(f.takt(dt: 0.1, eingang(150, kadenz: 45)).erg ?? -1) }
  #expect(lauf.erg.last == 150)
  for _ in 0..<5 { lauf.erg.append(f.takt(dt: 0.1, eingang(150, kadenz: 20)).erg ?? -1) }
  #expect(lauf.erg.last == 100)
  fahre(&f, sek: 1, &lauf) { _ in 200 }; #expect(lauf.erg.last == 200)
  /* nach einer Pause wieder weich */
  f.befehl(.pause()); fahre(&f, sek: 2, &lauf) { _ in 0 }; let n = lauf.erg.count
  f.befehl(.pause()); fahre(&f, sek: 0.2, &lauf) { _ in 150 }
  #expect(lauf.erg.count > n && lauf.erg.last! <= 105)
}

@Test func wechselGebenDemCoachLeben() {
  /* Plan: gleicher Wurf, gleiche Stücke; hart und locker im Wechsel, nie zweimal dieselbe Art, Ruhe vor dem Ende */
  let a = Wechsel(wurf: 7, ab: 90, dauer: 900), b = Wechsel(wurf: 7, ab: 90, dauer: 900)
  #expect(a.stuecke == b.stuecke && a.stuecke.filter(\.hart).count >= 3)   // auch 15 Minuten bieten etwas
  #expect(a.stuecke.first!.von >= 120 && a.stuecke.last!.bis <= 810)
  for (x, y) in zip(a.stuecke, a.stuecke.dropFirst()) { #expect(x.bis <= y.von && x.hart != y.hart) }
  let harte = a.stuecke.filter(\.hart).map(\.art)
  for (x, y) in zip(harte, harte.dropFirst()) { #expect(x != y) }
  for w in 0..<40 { #expect(Wechsel(wurf: UInt64(w), ab: 300, dauer: 3600).stuecke.allSatisfy { $0.dauer >= 20 && $0.dauer <= 180 }) }
  let treppe = Wechsel.Stueck(art: .treppe, von: 100, bis: 190, gruppe: 0, stufen: [1.06, 1.12, 1.18])
  #expect(treppe.faktor(100) == 1.06 && treppe.faktor(135) == 1.12 && treppe.faktor(189) == 1.18)

  /* Fahrt: in der freien Fahrt (flach) bleibt das Ziel nicht stehen, Wechsel werden angesagt und angezeigt */
  var f = Fahrwerk(strecken: [freibahn()]), lauf = Lauf_(); f.wurf = 3
  f.befehl(.wahl(streckeId: "frei", rev: false))
  fahre(&f, sek: 6.5, &lauf) { _ in 150 }
  #expect(f.zustand.phase == .ride)
  var ziele: [Double] = [], namen = Set<String>(), gleich = false
  for _ in 0..<(15 * 60) {
    fahre(&f, sek: 1, &lauf) { z in z.ziel }
    let z = f.zustand; ziele.append(z.ziel)
    if let w = z.wechsel { namen.insert(w); gleich = gleich || z.wechselGleich }
  }
  let basis = f.zustand.basis
  #expect(ziele.max()! >= basis * 1.1 && ziele.min()! <= basis * 0.85)
  /* nach dem Harten stückweise zurück: kein Sturz von Antritt auf Locker in einer Sekunde, aber Stufen dazwischen */
  let faelle = zip(ziele, ziele.dropFirst()).map { $0 - $1 }
  #expect(faelle.max()! <= basis * 0.18 + 5)
  #expect(faelle.filter { $0 > max(15, basis * 0.08) }.count >= 3)
  #expect(namen.contains("Locker") && namen.count >= 3 && gleich)
  #expect(lauf.ereignisse.contains { $0.kopf?.hasPrefix("Gleich · ") == true })
  #expect(lauf.ereignisse.contains { $0.art == .gross && ["Antritt", "Tempo", "Treppe"].contains($0.text) })
  /* eigenes Ziel: keine Wechsel */
  f.befehl(.coach); fahre(&f, sek: 120, &lauf) { z in z.ziel }
  #expect(f.zustand.wechsel == nil)
}

@Test func endspurtInDerLetztenMinute() {
  /* 12 km flach, ab FTP 200 knapp 25 min: in der letzten Minute Endspurt, einmal groß angesagt */
  let ele = [Double](repeating: 100, count: 481)
  let line = (0...60).map { i -> [Double] in [50 + Double(i) * 0.0018, 10] }
  let st = Strecke(id: "flach", name: "Flach", dist: 12000, step: 25, gain: 0, ele: ele, line: line)
  var f = Fahrwerk(strecken: [st]), lauf = Lauf_(); f.wurf = 1
  f.befehl(.start(streckeId: "flach", rev: false))
  fahre(&f, sek: 3.2, &lauf) { _ in 150 }
  var endspurt = false
  while f.zustand.phase == .ride {
    fahre(&f, sek: 1, &lauf) { z in z.phase == .ride ? z.ziel : 0 }
    if f.zustand.wechsel == "Endspurt" { endspurt = true; #expect(f.zustand.ziel >= f.zustand.basis * 1.1 && f.zustand.wechselRest <= 61) }
  }
  #expect(endspurt && lauf.ereignisse.filter { $0.art == .gross && $0.text == "Endspurt" }.count == 1)
}
