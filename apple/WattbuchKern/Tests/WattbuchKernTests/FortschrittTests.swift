/* Was die Zahlen heißen (nur Apple). Alle Fahrten erfunden. */
import Foundation
import Testing
@testable import WattbuchKern

private let H = 20_000
private func fahrt(_ vor: Int, punkte: Double = 50, watt: Double = 200, ftp: Double = 200, dauer: Double = 3600) -> FahrtKurz {
  var f = FahrtKurz(id: "f\(vor)", start: isoTag(H - vor) + "T10:00:00.000Z", name: "Test", zeit: dauer, km: 30, hm: 100, tss: punkte)
  f.tag = H - vor; f.ftp = ftp; f.bestes = FORM.map { runde(watt * $0) }; return f
}
/* alle zwei Tage eine Fahrt; was = Punkte und Watt je Tag vor heute */
private func reihe(_ bis: Int, _ was: (Int) -> (Double, Double)) -> [FahrtKurz] { stride(from: bis, through: 0, by: -2).map { let w = was($0); return fahrt($0, punkte: w.0, watt: w.1) } }

@Test func fortschrittSagtWasSichGeaendertHat() {
  let gleich = fortschritt(reihe(300) { _ in (60, 200) }, [:], heute: H, tage: 91, ftp: 200)
  #expect(gleich.urteil == .haelt && gleich.mehrTraining == nil)
  let stark = fortschritt(reihe(300) { $0 < 50 ? (90, 212) : (60, 200) }, [:], heute: H, tage: 91, ftp: 200)
  #expect(stark.urteil == .staerker && stark.mehrTraining == true && abs(stark.kraft - 0.06) < 0.004)
  let berg = stark.schritte.first { $0.art == .berg }
  #expect(berg?.damals == 230 && berg?.jetzt == 244 && abs((berg?.besser ?? 0) - 0.061) < 0.001)
  #expect(fortschritt(reihe(300) { $0 < 50 ? (90, 200) : (60, 200) }, [:], heute: H, tage: 91, ftp: 200).urteil == .aufbau)
  #expect(fortschritt(reihe(300) { $0 < 50 ? (25, 200) : (60, 200) }, [:], heute: H, tage: 91, ftp: 200).urteil == .abbau)
  /* nur die FTP gestiegen */
  #expect(fortschritt(reihe(300) { _ in (60, 200) }, [:], heute: H, tage: 91, ftp: 210).urteil == .staerker)
}
@Test func fortschrittBrauchtZeitUndFasstDasDamalsNieVorDenAnfang() {
  #expect(fortschritt([], [:], heute: H, tage: 91, ftp: 200).urteil == .frueh)
  #expect(fortschritt(reihe(40) { _ in (60, 200) }, [:], heute: H, tage: 42, ftp: 200).urteil == .frueh)
  #expect(fortschritt(reihe(100) { _ in (60, 200) }, [:], heute: H, tage: 365, ftp: 200).tag == H - 100 + FENSTER - 1)
  #expect(fortschritt(reihe(300) { _ in (60, 200) }, [:], heute: H, tage: nil, ftp: 200).tag == H - 300 + FENSTER - 1)
}
@Test func ruhepulsZaehltUmgekehrt() {
  var w: [Int: GarminTag] = [:]; for i in 0..<200 { var g = GarminTag(); g.ruhepuls = i < 50 ? 48 : 52; w[H - i] = g }
  let p = fortschritt(reihe(300) { _ in (60, 200) }, w, heute: H, tage: 91, ftp: 200).schritte.first { $0.art == .puls }
  #expect(p?.damals == 52 && p?.jetzt == 48 && (p?.besser ?? 0) > 0)
}
@Test func rangGegenDieEigeneVergangenheit() {
  #expect(rang(reihe(60) { _ in (60, 200) }, heute: H) == nil)
  #expect(rang(reihe(300) { $0 < 60 ? (90, 200) : (50, 200) }, heute: H) == .nie)
  if case let .zuletzt(t)? = rang(reihe(400) { $0 > 250 ? (90, 200) : $0 > 60 ? (30, 200) : (70, 200) }, heute: H) { #expect(H - t > 150 && H - t < 260) } else { Issue.record("erwartet: so fit wie zuletzt") }
  if case let .anteil(a)? = rang(reihe(400) { $0 > 100 ? (90, 200) : (30, 200) }, heute: H) { #expect(a > 0.3 && a < 0.6) } else { Issue.record("erwartet: Anteil der Bestform") }
}
@Test func standNachWattJeKilo() {
  let s = stand(ftp: 200, gewicht: 75)   // 2,67
  #expect(s.name == "Trainiert" && s.naechste == "Stark" && s.fehlt == 40)
  #expect(stand(ftp: 100, gewicht: 80).name == "Einstieg" && stand(ftp: 400, gewicht: 70).naechste == nil)
  #expect(stand(ftp: 400, gewicht: 70).anteil <= 1)
}
@Test func wochenlastGegenDasGewohnte() {
  #expect(wochenlast(reihe(300) { $0 < 7 ? (0, 200) : (60, 200) }, heute: H).lage == .wenig)
  let h = wochenlast(reihe(300) { _ in (60, 200) }, heute: H); #expect(h.lage == .haelt || h.lage == .auf)
  #expect(wochenlast(reihe(300) { $0 < 7 ? (120, 200) : (60, 200) }, heute: H).lage == .viel)
  let leer = wochenlast([], heute: H); #expect(leer.lage == .wenig && leer.minuten == 135)
}
@Test func tageswertGegenDasNormale() {
  let w = (0..<30).map { Tageswert(tag: H - 30 + $0, wert: 50 + Double($0 % 3)) }
  #expect(einordnung(w + [Tageswert(tag: H, wert: 51)], mindestens: 1)?.wort == "wie sonst")
  #expect(einordnung(w + [Tageswert(tag: H, wert: 56)], mindestens: 1)?.wort == "höher als sonst")
  #expect(einordnung(Array(w.prefix(5)), mindestens: 1) == nil)
}
@Test func wirkungEinerFahrt() {
  let alt = reihe(80) { _ in (50, 200) }.filter { tagVon($0) < H - 1 }, f = fahrt(0, punkte: 85, watt: 220)
  let w = wirkung(f, alt + [f])
  #expect(w.wort == "Hart" && w.staerkste.count == DAUERN.count && w.haerterAls == 1)
  #expect(wirkung(fahrt(0, punkte: 36), alt).wort == "Erholung")
}
@Test func gleicheFtpHebtEinMinusNichtAuf() {
  let gleichViel = fortschritt(reihe(300) { $0 < 50 ? (60, 170) : (60, 200) }, [:], heute: H, tage: 91, ftp: 200)
  #expect(abs(gleichViel.kraft + 0.15) < 0.01 && gleichViel.mehrTraining != false)
  let weniger = fortschritt(reihe(300) { $0 < 50 ? (15, 170) : (60, 200) }, [:], heute: H, tage: 91, ftp: 170)
  #expect(weniger.kraft < -0.1 && weniger.mehrTraining == false)
}
@Test func haerteAlsGebirge() {
  var f = fahrt(3); f.zonen = [0, 600, 0, 0, 0, 0]; f.pulsBild = pulsBild([(puls: 150, sek: 600)])
  let w = haerteBild([f], maxPuls: nil), p = haerteBild([f], maxPuls: 200)
  #expect(w.count == ZONEN.count * 8 && p.count == PULSZONEN.count * 8)
  #expect((8..<16).contains(w.indices.max { w[$0] < w[$1] }!))        // zweite Zone
  #expect((16..<24).contains(p.indices.max { p[$0] < p[$1] }!))       // 75 % des Maximalpulses: dritte Zone
  #expect(Verteilung([0, 0, 0, 100, 0])?.rat.weniger == 1 && Verteilung([100, 0, 0, 0, 0])?.rat.mehr == 2)
}
