/* Was sich in der Welt bewegt: Schafe, Publikum, Vögel, rollende Heuballen, Zug, Windräder, Ballons, goldene Kugeln, dazu
   Funken, Blätter und Glühwürmchen. Jede Szene lebt nur, solange der Fahrer in der Nähe ist. Reines Bild, gerechnet wird
   damit nichts. Gleiches Verhalten wie src/buehne/welt/leben.ts. */
import RealityKit
import WattbuchKern

private func zufall(_ a: Double, _ b: Double) -> Double { .random(in: a...b) }
/* Drehung im eigenen Maß: erst um z, dann y, dann x */
private func um(_ x: Double, _ y: Double, _ z: Double) -> simd_double3x3 { func q(_ w: Double, _ a: V3) -> simd_quatd { simd_quatd(angle: w, axis: a) }; return simd_double3x3(q(x, V3(1, 0, 0)) * q(y, V3(0, 1, 0)) * q(z, V3(0, 0, 1))) }

@MainActor final class Leben {
  enum Sorte: UInt32 { case funke = 0xFFE39A, gruen = 0x8FEBA6, rot = 0xE2556B, blau = 0x4FA9A4, creme = 0xFFF3DF, staub = 0xE6CDB0, dampf = 0xFFF8F0, blatt = 0xF0A64E, blattRot = 0xDE6A55, wurm = 0xEAFF9C
    var flach: Bool { switch self { case .rot, .blau, .creme, .blatt, .blattRot: true; default: false } }
    var leuchtet: Bool { self == .funke || self == .gruen || self == .wurm } }
  private struct Teil { var sorte: Sorte, p: V3, v: V3, alter = 0.0, dauer: Double, r: Double, fall: Double, dreh = zufall(2, 9), waechst: Bool }
  private struct Schluessel: Hashable { var t: Int, farbe: Dingfarbe }
  struct Lage { var s: Double, v: Double, faehrt: Bool, gut: Bool, nacht: Double, dunkel: Double, endlos: Bool }
  private typealias Tu = (_ dt: Double, _ vor: Double, _ v: Double) -> Void

  let wurzel = Entity(); private let k: Kurve, form: Gelaendeform, szenen: [Szene], tore: [Double], dinge: Dinge
  private var akte: [Int: Tu] = [:], uhr = 0.0, blattZeit = 0.0, sVor = 0.0, teile: [Teil] = [], voll: [Schluessel: [simd_float4x4]] = [:], vorraete: [Schluessel: Vorrat] = [:], nummern: [String: Int] = [:], flecken: [simd_float4x4] = []
  private let fleckVorrat: Vorrat?
  init(_ f: Gelaendeform, _ szenen: [Szene], _ d: Dinge, tore: [Double]) {
    k = f.k; form = f; self.szenen = szenen; dinge = d; self.tore = tore; fleckVorrat = d.stoffe.fleckNetz.map { Vorrat($0, d.stoffe.fleck) }; if let v = fleckVorrat { v.e.components.set(ModelSortGroupComponent(group: ModelSortGroup(depthPass: nil), order: 1)); wurzel.addChild(v.e) }
  }
  /* Meter nach links, um einem Hindernis auszuweichen */
  func schlenker(_ s: Double) -> Double { var q = 0.0; for e in szenen where abs(e.mitte - s) < 40 { q += ausweichen(e, s) }; return q }
  /* Wohin der Fuchs schaut: zum Nächsten, was am Weg ist (−1 links … 1 rechts) */
  func blick(_ s: Double) -> Double { for e in szenen { let d = e.mitte - s; if d > 4 && d < 42 && [.schafe, .windrad, .ballone, .dorf, .heuballen, .viadukt].contains(e.art) { return e.seite } }; return 0 }
  /* 0 draußen, 1 mitten im Tunnel */
  func tunnel(_ s: Double) -> Double { szenen.reduce(0) { $1.art == .tunnel ? max($0, weich($1.s - 3, $1.s + 16, s) * (1 - weich($1.ende - 16, $1.ende + 1, s))) : $0 } }

  private func boden(_ s: Double, _ q: Double) -> V3 { let p = k.ort(min(max(s, 0), k.len), q).p; return V3(p.x, abs(q) < 4.6 ? p.y + 0.12 : form.hoehe(p.x, p.z), p.z) }
  /* Ding hinstellen: Ort, Blickrichtung (Modell schaut nach +z), Größe, dazu eine Drehung im eigenen Maß */
  private func stell(_ t: String, _ p: V3, _ vorn: V3, _ g: Double, _ a: Dingfarbe = .ohne, _ dreh: simd_double3x3? = nil, mass: V3 = V3(1, 1, 1)) {
    let nr = nummern[t] ?? { let n = dinge.katalog[t]; nummern[t] = n; return n }(); if nr < 0 { return }
    let z = normiert(vorn), x = normiert(simd_cross(HOCH, z)); var m = simd_double3x3(x, simd_cross(z, x), z); if let dreh { m = m * dreh }; let g3 = mass * g
    voll[Schluessel(t: nr, farbe: a), default: []].append(simd_float4x4(SIMD4(F3(m.columns.0 * g3.x), 0), SIMD4(F3(m.columns.1 * g3.y), 0), SIMD4(F3(m.columns.2 * g3.z), 0), SIMD4(F3(p), 1)))
  }
  /* Schatten eines Tiers: weich, lang, weg von der Sonne */
  private func fleck(_ p: V3, _ hoch: Double, _ breit: Double) {
    if flecken.count >= 80 { return }; let l = hypot(SONNE.x, SONNE.z), d = V3(-SONNE.x / l, 0, -SONNE.z / l), q = simd_cross(HOCH, d), lang = hoch * JE_HOEHE * 0.5 + breit * 0.5, m = p + d * (lang - breit) + HOCH * 0.035
    flecken.append(simd_float4x4(SIMD4(F3(q * breit), 0), SIMD4(0, 1, 0, 0), SIMD4(F3(d * lang), 0), SIMD4(F3(m), 1)))
  }
  private func wirf(_ s: Sorte, _ p: V3, _ v: V3, _ r: Double, _ dauer: Double, fall: Double = 6, waechst: Bool = false) { if teile.count > 260 { teile.removeFirst() }; teile.append(Teil(sorte: s, p: p, v: v, dauer: dauer, r: r, fall: fall, waechst: waechst)) }
  private func konfetti(_ p: V3, _ n: Int, _ auf: Double) { for i in 0..<n { wirf([.rot, .blau, .creme, .blatt][i % 4], p, V3(zufall(-4, 4), zufall(auf * 0.5, auf), zufall(-4, 4)), zufall(0.07, 0.13), zufall(1.6, 3), fall: 5) } }
  func raeume() { teile = []; akte = [:]; sVor = 0 }

  func bild(_ dt: Double, _ l: Lage) {
    let s = l.s, v = l.v; uhr += dt; for i in voll.keys { voll[i]!.removeAll(keepingCapacity: true) }; flecken = []
    for e in szenen {
      var a = e.mitte - s; if l.endlos { if a > k.len / 2 { a -= k.len } else if a < -k.len / 2 { a += k.len } }   // in der freien Fahrt geht es am Ende der Schleife vorn weiter
      let fern = e.art == .windrad || e.art == .ballone, weit = fern ? 1100.0 : e.art == .viadukt ? 460 : 300
      if a < weit && a > (fern ? -260 : -90) { if akte[e.id] == nil { akte[e.id] = neu(e) }; akte[e.id]?(dt, a, v) } else { akte[e.id] = nil }
    }
    /* Goldene Kugeln auf der eigenen Spur, alle 40 m; im Ziel platzen sie grün */
    let AB = 40.0, erste = (s / AB).rounded(.up)
    if l.faehrt || s < 1 { for i in 0..<6 { let nr = erste + Double(i), x = nr * AB; if x > k.len - 20 || x < 30 { continue }; stell("kugel", k.ort(x, 2.1 - schlenker(x)).p + HOCH * (1.05 + sin(uhr * 2 + nr) * 0.12), V3(0, 0, 1), 0.17 * (1 + sin(uhr * 5 + nr * 1.7) * 0.12), .fest(0xFFD55E)) } }
    if l.faehrt {
      let o = k.ort(s), ich = k.ort(s, 2.1 - schlenker(s)).p + HOCH * 0.12
      if (s / AB).rounded(.down) == (sVor / AB).rounded(.down) + 1 { for _ in 0..<(l.gut ? 16 : 8) { wirf(l.gut ? .gruen : .funke, ich + HOCH * 1.1, V3(zufall(-3, 3), zufall(0.5, 4.5), zufall(-3, 3)) + o.t * (v * 0.8), zufall(0.03, 0.07), zufall(0.4, 0.9), fall: 5) } }
      for x in tore where sVor < x && s >= x && s - sVor < 40 { konfetti(ich + o.t * 6 + HOCH * 3, 60, 9) }
      blattZeit -= dt
      if blattZeit <= 0 && l.dunkel < 0.3 {
        blattZeit = l.nacht > 0.5 ? 0.12 : 0.22; let p = k.ort(min(k.len, s + zufall(14, 38)), zufall(-9, 9)).p + HOCH * zufall(0.6, 4.5)
        if l.nacht > 0.5 { wirf(.wurm, p, V3(zufall(-0.4, 0.4), zufall(0, 0.3), zufall(-0.4, 0.4)), 0.035, 4, fall: 0) } else { wirf(Bool.random() ? .blatt : .blattRot, p, V3(zufall(0.5, 3), 0.4, zufall(0.5, 2)), zufall(0.05, 0.09), 4, fall: 0.9) }
      }
    }
    sVor = s
    for i in teile.indices {
      teile[i].alter += dt; teile[i].v.y -= teile[i].fall * dt; if teile[i].sorte.flach { teile[i].v *= 1 - min(1, dt * 1.6) }; teile[i].p += teile[i].v * dt
      let x = teile[i], u = x.alter / x.dauer; if u >= 1 { continue }; let flach = x.sorte.flach, r = x.r * (x.waechst ? (0.4 + 1.6 * u) * min(1, (1 - u) * 3) : min(1, (1 - u) * 2.5))
      stell(flach ? "schnipsel" : x.sorte.leuchtet ? "funke" : "puff", x.p, V3(0, 0, 1), r, .fest(x.sorte.rawValue), flach ? simd_double3x3(simd_quatd(angle: x.alter * x.dreh, axis: normiert(V3(0.6, 0.5, sin(x.dreh))))) : nil)
    }
    teile.removeAll { $0.alter >= $0.dauer }
    for (q, m) in voll { if m.isEmpty { vorraete[q]?.setze([]); continue }; if vorraete[q] == nil { vorraete[q] = dinge.vorrat(q.t, q.farbe, .ohne); if let x = vorraete[q] { wurzel.addChild(x.e) } }; vorraete[q]?.setze(m) }
    fleckVorrat?.setze(flecken)
  }

  /* ---------- Die Szenen ---------- */
  private func neu(_ e: Szene) -> Tu {
    let k = k, o = k.ort(e.mitte), t = o.t, r = o.r; var w = Zufall(Int(e.saat)), uhr = w.r(0, 6)
    func f(_ a: Double, _ b: Double) -> Double { w.r(a, b) }
    switch e.art {
    case .schafe:
      struct Schaf { var s: Double, q0: Double, q1: Double, takt: Double, g: Double, weg = 0.0 }
      var herde = (0..<6).map { i in let seite = w.rnd() < 0.5 ? -1.0 : 1; return Schaf(s: e.mitte + f(-9, 9), q0: f(-2.6, 3.2), q1: seite * f(6.4, 9.8), takt: f(0, 6), g: i == 5 ? 0.75 : f(1, 1.25)) }
      return { [unowned self] dt, vor, v in
        uhr += dt; let weicht = vor < 22 + v * 3.2
        for i in herde.indices {
          if weicht { herde[i].weg = min(1, herde[i].weg + dt * (0.5 + Double(i) * 0.05)) }; let h = herde[i], u = h.weg, q = mische(h.q0, h.q1, u * u * (3 - 2 * u)), laeuft = u > 0 && u < 1, p = self.boden(h.s, q)
          let zu = laeuft ? r * (h.q1 > h.q0 ? 1 : -1) : normiert(r * (sin(h.takt + uhr * 0.2) * 0.5) - t)
          self.fleck(p, 0.9 * h.g, 0.5 * h.g); self.stell("schaf", p + HOCH * (laeuft ? abs(sin(uhr * 11 + h.takt)) * 0.28 : 0), zu, h.g, .ohne, laeuft ? um(sin(uhr * 11 + h.takt) * 0.12, 0, 0) : nil)
        }
      }
    case .publikum:
      struct Fan { var p: V3, s: Double, takt: Double, art: String, g: Double, zu: V3, fahne: Bool, hemd: Dingfarbe }
      let hemd: [UInt32] = [0xE2556B, 0x4FA9A4, 0xF7BE57, 0x9A8FF0]
      let fans = (0..<max(18, Int((e.laenge / 4).rounded()))).map { i in let s = mische(e.s, e.ende, w.rnd()), q = (i % 2 == 1 ? 1 : -1) * f(6.1, 7.9), x = k.ort(s), nr = Int(w.rnd() * 3.99); return Fan(p: self.boden(s, q), s: s, takt: f(0, 6), art: "fan\(1 + nr)", g: f(0.95, 1.35), zu: normiert(x.r * (q > 0 ? -1 : 1) - x.t * 0.4), fahne: i % 4 == 0, hemd: .fest(hemd[(nr + i / 4) % 4])) }
      return { [unowned self] dt, vor, _ in
        uhr += dt; let hier = e.mitte - vor
        for x in fans { let nah = weich(75, 12, abs(x.s - hier)), p = x.p + HOCH * (abs(sin(uhr * 6 + x.takt)) * (0.05 + 0.45 * nah)), dreh = um(0, 0, sin(uhr * 6 + x.takt) * 0.10 * nah); self.stell(x.art, p, x.zu, x.g, x.hemd, dreh); if x.fahne { self.stell("fahne", p + simd_cross(HOCH, x.zu) * (0.43 * x.g), x.zu, x.g, x.hemd, dreh) } }
        if abs(vor) < e.laenge / 2 + 20 && zufall(0, 1) < dt * 6, let x = fans.filter({ abs($0.s - hier) < 30 }).randomElement() { self.konfetti(x.p + HOCH * 1.6, 5, 5) }
      }
    case .voegel:
      struct Vogel { var p: V3, v: V3, takt: Double, luft = 0.0 }
      var schwarm = (0..<12).map { _ in let p = self.boden(e.mitte + f(-7, 7), f(-4, 4.5)), v = t * f(3, 8) + r * f(-5, 5) + HOCH * f(4, 7); return Vogel(p: p, v: v, takt: f(0, 6)) }
      return { [unowned self] dt, vor, v in
        uhr += dt
        for i in schwarm.indices {
          if vor < 14 + v * 1.7 + schwarm[i].takt { schwarm[i].luft += dt }; let x = schwarm[i], l = x.luft; if l > 9 { continue }; let fl = l > 0 ? sin(uhr * 26 + x.takt) * 0.95 : -0.95
          let p = x.p + x.v * l + HOCH * (l > 0 ? sin(uhr * 7 + x.takt) * 0.12 : max(0, sin(uhr * 2.4 + x.takt * 3) - 0.8) * 0.25), zu = l > 0 ? normiert(V3(x.v.x, 0, x.v.z)) : normiert(r * cos(x.takt) + t * sin(x.takt)), q = simd_cross(HOCH, zu), g = 1.35
          self.stell("vogel", p, zu, g); for a in [1.0, -1] { self.stell("fluegel", p + HOCH * (0.21 * g) + q * (a * 0.06 * g), zu, g, .ohne, a > 0 ? um(0, 0, fl) : um(0, .pi, 0) * um(0, 0, fl)) }
        }
      }
    case .heuballen:
      var lauf = 0.0
      return { [unowned self] dt, vor, v in
        if vor < 26 + v * 3.4 { lauf += dt }
        for (weit, spaet) in [(0.0, 0.0), (7, 0.9)] {
          let u = max(0, lauf - spaet), q = e.seite * (25 - min(48, 8.5 * u + 0.45 * u * u)), p = self.boden(e.mitte + weit, q), rollt = u > 0 && q * e.seite > -22
          self.fleck(p, 2.1, 1.1); let m = p + HOCH * (1.05 + (rollt ? abs(sin(u * 5)) * 0.18 : 0)), w2 = (25 * e.seite - q) / 1.05, x = simd_cross(HOCH, t)
          /* Der Ballen hat seinen Ursprung am Boden: um die eigene Achse drehen heißt, ihn um seine Mitte zu versetzen */
          self.stell("ballen", V3(m.x + x.x * sin(w2) * 1.05, m.y - cos(w2) * 1.05, m.z + x.z * sin(w2) * 1.05), t, 1, .ohne, um(0, 0, w2))
          if rollt && zufall(0, 1) < dt * 16 { self.wirf(.staub, p + HOCH * 0.2, V3(zufall(-1, 1), zufall(0.5, 2), zufall(-1, 1)), 0.16, 0.8, fall: 1, waechst: true) }
        }
      }
    case .viadukt:
      let y = o.p.y + 11.55, vorn = r * e.seite, farbe: [Dingfarbe] = [.fest(0xE2556B), .fest(0xFFF3DF), .fest(0xE2556B), .fest(0x4FA9A4)]; var weg = -VIADUKT - 6, dampf = 0.0
      return { [unowned self] dt, vor, v in
        if vor < 105 + v * 8 { weg += dt * 17 }; func da(_ u: Double) -> Bool { abs(u) < VIADUKT + 5 }; func p(_ u: Double) -> V3 { V3(o.p.x + vorn.x * u, y, o.p.z + vorn.z * u) }
        for i in 0..<6 { let u = weg - Double(i) * 9.3; if da(u) { self.stell(i > 0 ? "wagen" : "lok", p(u), vorn, 1, farbe[i % 4]) } }
        dampf -= dt; if dampf < 0 && da(weg) && vor < 105 + v * 8 { dampf = 0.10; self.wirf(.dampf, p(weg) + vorn * 2.6 + HOCH * 4.4, vorn * 5 + V3(zufall(-0.5, 0.5), 2.6, zufall(-0.5, 0.5)), 0.75, 1.9, fall: -0.5, waechst: true) }
      }
    case .windrad:
      let raeder = (0..<4).map { (p: windradOrt(form, e, $0), muehle: istMuehle(e, $0), tempo: f(0.8, 1.25)) }, vorn = normiert(r * (-e.seite * 0.5) - t), front = normiert(r * -e.seite - t)
      return { [unowned self] dt, _, _ in uhr += dt; for x in raeder {
        if x.muehle { self.stell("muehlrad", x.p + HOCH * (9.1 * 1.5) + front * (2.75 * 1.5), front, 1.5, .ohne, um(0, 0, uhr * x.tempo * 0.7)); continue }
        let m = x.p + HOCH * (WINDMAST + 0.5); self.stell("gondel", m, vorn, 1); for a in 0..<3 { self.stell("blatt", m + vorn * 1.45, vorn, 1, .ohne, um(0, 0, uhr * x.tempo + Double(a) * 2 * .pi / 3)) }
      } }
    case .ballone:
      let farbe: [UInt32] = [0xE2556B, 0xF7BE57, 0x4FA9A4, 0xEE8468, 0x9A8FF0]
      let alle = (0..<5).map { i in (p: k.ort(min(k.len, e.s + e.laenge * Double(i) / 4), (i % 2 == 1 ? -e.seite : e.seite) * f(34, 130)).p + HOCH * f(20, 58), a: f(0, 6), farbe: Dingfarbe.fest(farbe[i])) }
      return { [unowned self] dt, _, _ in uhr += dt; for x in alle { self.stell("ballon", x.p + V3(sin(uhr * 0.12 + x.a) * 7, uhr * 0.35 + sin(uhr * 0.5 + x.a) * 0.9, cos(uhr * 0.1 + x.a) * 6), V3(sin(uhr * 0.08 + x.a), 0, cos(uhr * 0.08 + x.a)), 1, x.farbe, um(sin(uhr * 0.6 + x.a) * 0.04, 0, 0)) } }
    default: return { _, _, _ in }
    }
  }
}
