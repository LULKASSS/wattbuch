/* Wo man draußen wie oft gefahren ist (Wunsch von Lukas, 01.01.2027: Heatmap), am Mac ebenso (src/kern/spuren.ts). Aus den Wegen vieler
   Fahrten wird ein Netz: Jede Straße steht einmal darin und weiß, von wie vielen Fahrten sie befahren wurde.
   Zwei Fahrten auf derselben Straße liegen nie genau übereinander (GPS, vereinfachte Wege), darum zählt ein Raster aus
   20-m-Feldern samt Nachbarn. Reine Rechnung, gezeichnet wird in Wattbuch/HandyKarte.swift. */
import Foundation

public struct Wegpunkt: Sendable, Equatable {
  public var b: Double, l: Double               // Breite und Länge in Grad
  public init(_ b: Double, _ l: Double) { self.b = b; self.l = l }
}
/* Ab so vielen Fahrten beginnt die nächste Stufe */
public let OFT = [1, 2, 4, 8, 16]
public func oftStufe(_ n: Int) -> Int { (OFT.lastIndex { n >= $0 }) ?? 0 }
public func oftName(_ i: Int) -> String { i == 0 ? "1×" : i == OFT.count - 1 ? "ab \(OFT[i])×" : "\(OFT[i])–\(OFT[i + 1] - 1)×" }

/* Das Jahr, mit dem die Karte aufgeht (jahre: eins je Fahrt): das jüngste mit mindestens zehn Fahrten, sonst das mit den meisten.
   Sonst stünde nach der ersten Runde an Neujahr eine fast leere Karte da. nil = keine Fahrten */
public func kartenjahr(_ jahre: [Int]) -> Int? {
  let l = Dictionary(grouping: jahre) { $0 }.mapValues(\.count).sorted { $0.key > $1.key }
  return (l.first { $0.value >= 10 } ?? l.first { $0.value == l.map(\.value).max() })?.key
}

public struct Spurnetz: Sendable, Equatable {
  public var stufen: [[[Wegpunkt]]] = Array(repeating: [], count: OFT.count)   // je Stufe ihre Linien
  public var meist = 0                                                     // so oft kam man an der beliebtesten Stelle vorbei
  public var von = Wegpunkt(0, 0), bis = Wegpunkt(0, 0)                              // die Gegend, in der die meisten Fahrten beginnen (Südwest, Nordost)
  public var leer: Bool { stufen.allSatisfy(\.isEmpty) }
  public init() {}
}

private let GRAD = 111320.0, FELD = 20.0, SCHRITT = 12.0
private func abstand(_ a: Wegpunkt, _ c: Wegpunkt) -> Double { hypot((c.b - a.b) * GRAD, (c.l - a.l) * GRAD * cos(a.b * .pi / 180)) }
/* Punkte im Abstand von höchstens SCHRITT, dichtere fallen weg */
func verdichtet(_ weg: [[Double]]) -> [Wegpunkt] {
  let w = weg.filter { $0.count >= 2 && abs($0[0]) < 85 && abs($0[1]) <= 180 && ($0[0] != 0 || $0[1] != 0) }.map { Wegpunkt($0[0], $0[1]) }
  guard var alt = w.first else { return [] }
  var out = [alt]
  for p in w.dropFirst() {
    let d = abstand(alt, p); if d < SCHRITT * 0.7 { continue }
    let n = max(1, Int((d / SCHRITT).rounded(.up)))
    for k in 1...n { let f = Double(k) / Double(n); out.append(Wegpunkt(alt.b + (p.b - alt.b) * f, alt.l + (p.l - alt.l) * f)) }
    alt = p
  }
  return out
}
/* Das Feld einer Stelle, und die neun um sie herum. Die Spalten hängen an der Breite der Zeile, damit ein Feld überall 20 m hat. */
private func zeile(_ b: Double) -> Int { Int((b * GRAD / FELD).rounded(.down)) }
private func spalte(_ l: Double, _ z: Int) -> Int { Int((l * GRAD * cos(Double(z) * FELD / GRAD * .pi / 180) / FELD).rounded(.down)) }
private func nummer(_ z: Int, _ s: Int) -> Int { z << 32 | (s & 0xFFFF_FFFF) }
private func feld(_ o: Wegpunkt) -> Int { let z = zeile(o.b); return nummer(z, spalte(o.l, z)) }
private func umfeld(_ o: Wegpunkt, _ tu: (Int) -> Void) {
  let z = zeile(o.b); for dz in -1...1 { let s = spalte(o.l, z + dz); for ds in -1...1 { tu(nummer(z + dz, s + ds)) } }
}
/* Ein Stück gilt erst, wenn es lang genug ist: kürzere bekommen den Wert davor */
private func ohneKurze(_ a: [Bool], _ wert: Bool, unter n: Int) -> [Bool] {
  var out = a, i = 0
  while i < a.count { var j = i; while j < a.count && a[j] == a[i] { j += 1 }; if a[i] == wert && j - i < n && i > 0 && j < a.count { for k in i..<j { out[k] = !wert } }; i = j }
  return out
}

/* wege: je Fahrt [[Breite, Länge]]. Wo mehrere Fahrten dieselbe Straße haben, zeichnet die vorderste sie, die genauesten also nach vorn. */
public func spurnetz(_ wege: [[[Double]]]) -> Spurnetz {
  let alle = wege.map(verdichtet).filter { $0.count >= 3 }
  var netz = Spurnetz(); guard !alle.isEmpty else { return netz }
  /* 1. Zählen: jede Fahrt höchstens einmal je Feld, auch wenn sie hin und zurück oder zehn Runden fuhr */
  var zahl: [Int: Int] = [:]
  for w in alle {
    var hier = Set<Int>(), zuletzt = Int.min
    for o in w { let f = feld(o); if f != zuletzt { umfeld(o) { hier.insert($0) }; zuletzt = f } }
    for f in hier { zahl[f, default: 0] += 1 }
  }
  /* 2. Zeichnen: was eine frühere Fahrt schon hat, nicht noch einmal */
  var da = Set<Int>()
  for w in alle {
    let n = w.count
    /* Mitte aus 13 Stellen (gut 150 m), sonst leuchtet jede Kreuzung mit einer beliebten Straße auf */
    let roh = w.map { zahl[feld($0)] ?? 1 }, oft = (0..<n).map { i in let t = roh[max(0, i - 6)...min(n - 1, i + 6)].sorted(); return t[(t.count - 1) / 2] }
    netz.meist = max(netz.meist, oft.max() ?? 0)
    /* eigen: dieselbe Fahrt war hier schon (Rückweg, nächste Runde); in einer Kehre liegt das nah beieinander und zählt nicht */
    var eigen: [Int: Int] = [:]
    var neu = (0..<n).map { i in let f = feld(w[i]); if da.contains(f) { return false }; if let e = eigen[f] { return i - e < 15 }; eigen[f] = i; return true }
    neu = ohneKurze(neu, false, unter: 10); if !da.isEmpty { neu = ohneKurze(neu, true, unter: 5) }
    var i = 0
    while i < n {
      guard neu[i] else { i += 1; continue }
      var j = i; while j + 1 < n && neu[j + 1] { j += 1 }
      for k in i...j { umfeld(w[k]) { da.insert($0) } }
      /* an beiden Enden ein Stück in die Straße hinein, die schon da ist, damit keine Lücke bleibt */
      let a = max(0, i - 2), e = min(n - 1, j + 2); var von = a
      if e > a { for k in a..<e where k + 1 == e || oftStufe(oft[k + 1]) != oftStufe(oft[von]) { let st = oftStufe(oft[von]); netz.stufen[st].append(Array(w[von...(k + 1)])); von = k + 1 } }
      i = j + 1
    }
  }
  /* 3. Die Gegend: alle Fahrten, die höchstens 40 km vom mittleren Start beginnen; die Urlaubsrunde macht die Karte sonst winzig */
  func mitte(_ a: [Double]) -> Double { a.sorted()[(a.count - 1) / 2] }
  let m = Wegpunkt(mitte(alle.map { $0[0].b }), mitte(alle.map { $0[0].l })), nah = alle.filter { abstand(m, $0[0]) < 40000 }, punkte = (nah.isEmpty ? [alle[0]] : nah).joined()
  netz.von = punkte.reduce(m) { Wegpunkt(min($0.b, $1.b), min($0.l, $1.l)) }; netz.bis = punkte.reduce(m) { Wegpunkt(max($0.b, $1.b), max($0.l, $1.l)) }
  return netz
}

/* Der genaue Weg einer Aktivität (Nummer → Polyline): In der Liste schickt Strava nur einen groben, der Kurven abschneidet */
public func genauerWeg(_ j: [String: Any]) -> String? { ((j["map"] as? [String: Any])?["polyline"] as? String).flatMap { $0.isEmpty ? nil : $0 } }
