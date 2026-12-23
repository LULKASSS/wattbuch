/* Was sich in der Welt bewegt: Tiere, Zug, Ballons, Windräder, rollende Heuballen, Publikum, dazu Funken und Blätter.
   Jede Szene (`Szenen.swift` im Paket) entsteht erst, wenn der Fahrer näher kommt, und verschwindet hinter ihm. */
import SwiftUI
import RealityKit
import WattbuchKern

/* ---------- Teilchen: ein fester Vorrat kleiner Körper, der reihum benutzt wird ---------- */
@MainActor final class Teilchen {
  let wurzel = Entity()
  enum Sorte: Int, CaseIterable { case funke, gruen, konfettiRot, konfettiBlau, creme, staub, dampf, blatt, blattRot, gluehwurm }
  private struct T { let e: ModelEntity; var p = F3.zero, v = F3.zero, alter: Float = 9, dauer: Float = 1, r: Float = 0.05, fall: Float = 0, dreh: Float = 0, flach = false, waechst = false }
  private var alle: [T] = [], naechstes = 0
  private let stoffe: [any RealityKit.Material], kugel = MeshResource.generateSphere(radius: 1), blatt = MeshResource.generateBox(size: [1.6, 0.12, 1])
  init(_ n: Int = 110) {
    stoffe = [0xFFE39A, 0x9BE3AE, 0xE2556B, 0x58B4B8, 0xFFF1DC, 0xD9B79A, 0xFFF3EA, 0xE8963F, 0xC9503F, 0xE9FF9C].map { Koerper.leucht($0) }
    for _ in 0..<n { let e = ModelEntity(mesh: kugel, materials: [stoffe[0]]); e.isEnabled = false; wurzel.addChild(e); alle.append(T(e: e)) }
  }
  func wirf(_ s: Sorte, _ p: F3, _ v: F3, r: Float, dauer: Float, fall: Float = 6, waechst: Bool = false) {
    let i = naechstes; naechstes = (i + 1) % alle.count
    let flach = [.konfettiRot, .konfettiBlau, .creme, .blatt, .blattRot].contains(s)
    alle[i].e.model?.mesh = flach ? blatt : kugel; alle[i].e.model?.materials = [stoffe[s.rawValue]]; alle[i].e.isEnabled = true
    alle[i].p = p; alle[i].v = v; alle[i].alter = 0; alle[i].dauer = dauer; alle[i].r = r; alle[i].fall = fall; alle[i].dreh = Float.random(in: 2...9); alle[i].flach = flach; alle[i].waechst = waechst
  }
  func bild(_ dt: Float) {
    for i in alle.indices where alle[i].alter < alle[i].dauer {
      alle[i].alter += dt; let t = alle[i], u = t.alter / t.dauer
      if u >= 1 { t.e.isEnabled = false; continue }
      alle[i].v.y -= t.fall * dt; if t.flach { alle[i].v *= 1 - min(1, dt * 1.6) }
      alle[i].p += alle[i].v * dt; t.e.position = alle[i].p
      t.e.scale = F3(repeating: t.r * (t.waechst ? (0.4 + 1.6 * u) * min(1, (1 - u) * 3) : min(1, (1 - u) * 2.5)))
      if t.flach { t.e.orientation = simd_quatf(angle: t.alter * t.dreh, axis: simd_normalize([0.6, 0.5, sin(t.dreh)])) }
    }
  }
  func leere() { for i in alle.indices { alle[i].alter = 99; alle[i].e.isEnabled = false } }
  func konfetti(_ p: F3, _ n: Int, _ auf: Float = 7) { for i in 0..<n { wirf([.konfettiRot, .konfettiBlau, .creme, .blatt][i % 4], p, [.random(in: -4...4), .random(in: auf * 0.5...auf), .random(in: -4...4)], r: .random(in: 0.07...0.13), dauer: .random(in: 1.6...3), fall: 5) } }
}

/* ---------- Eine Szene in Bewegung ---------- */
@MainActor final class Akt {
  let e: Szene, wurzel = Entity(); private let tu: (Float, Double, Double) -> Void
  init(_ e: Szene, _ tu: (Entity) -> (Float, Double, Double) -> Void) { self.e = e; self.tu = tu(wurzel) }
  func bild(_ dt: Float, _ vor: Double, _ v: Double) { tu(dt, vor, v) }        // vor = Meter bis zur Mitte der Szene
}

@MainActor final class Leben {
  let wurzel = Entity(), teilchen = Teilchen()
  private var akte: [Int: Akt] = [:]
  private var k: Kurve?, form: Landform?, szenen: [Szene] = [], tore: [Double] = []
  private var uhr: Float = 0, blattZeit: Float = 0, sVor = 0.0
  private var kugeln: [ModelEntity] = [], geholt = Set<Int>()
  init() {
    wurzel.addChild(teilchen.wurzel)
    let gold = Koerper.leucht(0xFFDD8A)
    for _ in 0..<7 { let e = ModelEntity(mesh: .generateSphere(radius: 0.16), materials: [gold]); e.isEnabled = false; wurzel.addChild(e); kugeln.append(e) }
  }
  func lade(_ t: Bauteile, tore: [Double]) { raeume(); k = t.k; form = t.form; szenen = t.szenen; self.tore = tore }
  func raeume() { for a in akte.values { a.wurzel.removeFromParent() }; akte = [:]; teilchen.leere(); for e in kugeln { e.isEnabled = false }; geholt = []; sVor = 0 }

  /* Meter nach vorn bis zu einer Stelle; in der freien Fahrt geht es am Ende der Schleife vorn weiter */
  private func vor(_ x: Double, _ s: Double, _ rund: Bool) -> Double { guard rund, let L = k?.len else { return x - s }; var d = x - s; if d > L / 2 { d -= L } else if d < -L / 2 { d += L }; return d }
  func schlenker(_ s: Double) -> Double { var q = 0.0; for e in szenen where abs(e.mitte - s) < 40 { q += ausweichen(e, s) }; return q }
  /* Wohin der Fuchs schaut: zum Nächsten, was am Weg ist */
  func blickt(_ s: Double, _ rund: Bool) -> Float {
    for e in szenen { let d = vor(e.mitte, s, rund); if d > 4 && d < 42, [.schafe, .windrad, .ballone, .dorf, .heuballen].contains(e.art) { return Float(e.seite) * 0.55 } }; return 0
  }

  /* s = Stelle auf der Runde, ich = Ort des Fahrers in der Welt, gut = tritt im Ziel */
  func bild(dt: Double, s: Double, v: Double, rund: Bool, faehrt: Bool, ich: F3, gut: Bool, nacht: Double) {
    guard let k else { return }
    let d = Float(dt); uhr += d
    for e in szenen {
      let a = vor(e.mitte, s, rund), weit: Double = e.art == .windrad || e.art == .ballone ? 900 : e.art == .viadukt ? 420 : 260, hinten: Double = e.art == .windrad || e.art == .ballone ? -160 : -70
      if a < weit && a > hinten { if akte[e.id] == nil, let n = neu(e) { akte[e.id] = n; wurzel.addChild(n.wurzel) }; akte[e.id]?.bild(d, a, v) }
      else if let alt = akte.removeValue(forKey: e.id) { alt.wurzel.removeFromParent() }
    }
    /* Goldene Kugeln auf der eigenen Spur, alle 40 m; im Ziel platzen sie grün */
    let abstand = 40.0, erste = Int((s / abstand).rounded(.up))
    for (i, e) in kugeln.enumerated() {
      let nr = erste + i, x = Double(nr) * abstand
      if x > k.len - 20 || x < 30 { e.isEnabled = false; continue }
      let o = k.ort(x, 2.1 - schlenker(x)), h = 1.05 + Double(sin(uhr * 2 + Float(nr))) * 0.12
      e.isEnabled = true; e.position = F3(o.p + V3(0, h, 0)); let puls = 1 + sin(uhr * 5 + Float(nr) * 1.7) * 0.12; e.scale = F3(repeating: puls)
    }
    if faehrt {
      let a = Int(sVor / abstand), b = Int(s / abstand)
      if b == a + 1 { for _ in 0..<(gut ? 14 : 7) { teilchen.wirf(gut ? .gruen : .funke, ich + [0, 1.1, 0], [.random(in: -3...3), .random(in: 0.5...4.5), .random(in: -3...3)] + vorwaerts(s) * Float(v) * 0.8, r: .random(in: 0.03...0.07), dauer: .random(in: 0.4...0.9), fall: 5) } }
      for t in tore where sVor < t && s >= t && s - sVor < 40 { teilchen.konfetti(ich + vorwaerts(s) * 6 + [0, 3, 0], 60, 9) }
      /* Blätter treiben über die Straße, nachts Glühwürmchen */
      blattZeit -= d
      if blattZeit <= 0 { blattZeit = nacht > 0.5 ? 0.16 : 0.24
        let o = k.ort(min(k.len, s + .random(in: 14...38)), .random(in: -9...9)), p = F3(o.p) + [0, .random(in: 0.6...4.5), 0]
        if nacht > 0.5 { teilchen.wirf(.gluehwurm, p, [.random(in: -0.4...0.4), .random(in: 0...0.3), .random(in: -0.4...0.4)], r: 0.035, dauer: 4, fall: 0) }
        else { teilchen.wirf(Bool.random() ? .blatt : .blattRot, p, [.random(in: 0.5...3), 0.4, .random(in: 0.5...2)], r: .random(in: 0.05...0.09), dauer: 4, fall: 0.9) }
      }
    }
    sVor = s; teilchen.bild(d)
  }
  private func vorwaerts(_ s: Double) -> F3 { F3(k!.ort(s).t) }

  /* ---------- Die Szenen ---------- */
  private func neu(_ e: Szene) -> Akt? {
    typealias K = Koerper
    guard let k, let form else { return nil }
    func amBoden(_ s: Double, _ q: Double) -> F3 { var p = k.ort(min(max(s, 0), k.len), q).p; p.y = abs(q) < 4.3 ? p.y + 0.12 : form.hoehe(p.x, p.z).y; return F3(p) }
    let o = k.ort(e.mitte), t = F3(o.t), r = F3(o.r); var w = Wurf(e.saat)
    func f(_ a: Double, _ b: Double) -> Float { Float(w.r(a, b)) }
    switch e.art {
    case .schafe:
      struct Schaf { let e: Entity; let s: Double, q0: Double, q1: Double; let takt: Float; var weg: Float = 0 }
      return Akt(e) { wurzel in
        let wolle = K.stoff(0xFFF4E6, glut: 0.3), dunkel = K.stoff(0x4A3448)
        var herde: [Schaf] = (0..<6).map { i in
          let x = Entity(); for p in [F3(0, 0.62, 0), F3(0.12, 0.7, 0.2), F3(-0.12, 0.7, -0.18), F3(0.1, 0.72, -0.24), F3(-0.1, 0.68, 0.24)] { K.ball(x, p, [0.33, 0.29, 0.34], wolle) }
          K.schatten(x, 0.42, 0.6); K.ball(x, [0, 0.82, -0.56], [0.14, 0.17, 0.2], dunkel); K.ball(x, [0, 0.95, -0.46], [0.15, 0.09, 0.13], wolle)
          for a in [Float(-1), 1] { K.ball(x, [a * 0.17, 0.86, -0.48], [0.1, 0.035, 0.05], dunkel); for b in [Float(-0.22), 0.22] { K.stab(x, [a * 0.15, 0, b], [a * 0.15, 0.45, b], 0.045, dunkel) } }
          x.scale = F3(repeating: i == 5 ? 0.75 : f(1.0, 1.25)); wurzel.addChild(x); let seite = w.r() < 0.5 ? -1.0 : 1
          return Schaf(e: x, s: e.mitte + w.r(-9, 9), q0: w.r(-2.6, 3.2), q1: seite * w.r(6.2, 9.5), takt: f(0, 6))
        }
        var uhr: Float = 0
        return { dt, vor, v in
          uhr += dt; let weicht = vor < 22 + v * 3.2
          for i in herde.indices {
            if weicht { herde[i].weg = min(1, herde[i].weg + dt * (0.5 + Float(i) * 0.05)) }
            let h = herde[i], u = Double(h.weg), q = mische(h.q0, h.q1, u * u * (3 - 2 * u)), laeuft = h.weg > 0 && h.weg < 1, p = amBoden(h.s, q)
            h.e.position = p + [0, laeuft ? abs(sin(uhr * 11 + h.takt)) * 0.28 : 0, 0]
            let zu = laeuft ? r * Float(h.q1 > h.q0 ? 1 : -1) : simd_normalize(-t + r * sin(h.takt + uhr * 0.2) * 0.5)
            h.e.orientation = simd_quatf(from: [0, 0, -1], to: simd_normalize(zu)) * simd_quatf(angle: laeuft ? sin(uhr * 11 + h.takt) * 0.12 : 0, axis: [1, 0, 0])
          }
        }
      }
    case .publikum:
      struct Fan { let e: Entity; let p: F3; let takt: Float, s: Double }
      return Akt(e) { wurzel in
        let felle: [UInt32] = [0xE2752F, 0xC98F62, 0xF3E3D0, 0x8C6A74, 0xB9B3C4], hemden: [UInt32] = [0xB3304F, 0x2F7F86, 0xF2B04E, 0x5A3150, 0xF6ECDD]
        let fell = felle.map { K.stoff($0) }, hemd = hemden.map { K.stoff($0) }, auge = K.stoff(0x1B0F18, glut: 0)
        let fans: [Fan] = (0..<18).map { i in
          let x = Entity(), a = fell[Int(w.r() * 5) % 5], h = hemd[Int(w.r() * 5) % 5], lang = w.r() > 0.5
          K.schatten(x, 0.34, 0.3); K.ball(x, [0, 0.42, 0], [0.24, 0.4, 0.2], h); K.ball(x, [0, 0.98, 0], [0.25, 0.23, 0.23], a)
          for q in [Float(-1), 1] { K.ball(x, [q * (lang ? 0.09 : 0.17), lang ? 1.32 : 1.16, 0], lang ? [0.06, 0.2, 0.045] : [0.09, 0.09, 0.05], a); K.ball(x, [q * 0.09, 1.01, -0.21], [0.03, 0.04, 0.02], auge); K.stab(x, [q * 0.2, 0.6, 0], [q * 0.42, 1.0, -0.05], 0.055, a) }
          if i % 3 == 0 { K.stab(x, [0.42, 0.9, -0.05], [0.5, 1.9, -0.05], 0.018, auge); K.kasten(x, [0.74, 1.72, -0.05], [0.46, 0.32, 0.02], h) }
          let s = mische(e.s, e.ende, w.r()), q = (i % 2 == 0 ? -1.0 : 1) * w.r(5.9, 7.4), p = amBoden(s, q); x.position = p; wurzel.addChild(x)
          x.orientation = simd_quatf(from: [0, 0, -1], to: simd_normalize(r * (q > 0 ? -1 : 1) - t * 0.4)); x.scale = F3(repeating: f(0.95, 1.35))
          return Fan(e: x, p: p, takt: f(0, 6), s: s)
        }
        var uhr: Float = 0
        return { [weak self] dt, vor, v in
          uhr += dt; let hier = e.mitte - vor
          for x in fans { let nah = Float(weich(75, 12, abs(x.s - hier))); x.e.position = x.p + [0, abs(sin(uhr * 6 + x.takt)) * (0.06 + 0.5 * nah), 0] }
          if abs(vor) < 45, Float.random(in: 0...1) < dt * 5, let x = fans.randomElement() { self?.teilchen.konfetti(x.p + [0, 1.6, 0], 5, 5) }
        }
      }
    case .voegel:
      struct Vogel { let e: Entity, a: Entity, b: Entity; let p: F3, v: F3; let takt: Float; var luft: Float = 0 }
      return Akt(e) { wurzel in
        let m = K.stoff(0x5A3150, glut: 0.2), g = K.stoff(0xF2B04E)
        var schwarm: [Vogel] = (0..<12).map { _ in
          let x = Entity(), a = Entity(), b = Entity(); K.ball(x, [0, 0.16, 0], [0.1, 0.1, 0.19], m); K.ball(x, [0, 0.26, -0.16], F3(repeating: 0.075), m); K.spitze(x, [0, 0.255, -0.25], r: 0.025, h: 0.08, g).orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
          for (q, y) in [(Float(-1), a), (1, b)] { y.position = [q * 0.06, 0.2, 0]; K.ball(y, [q * 0.17, 0, 0.02], [0.18, 0.018, 0.1], m); x.addChild(y) }
          x.scale = F3(repeating: 1.35); wurzel.addChild(x)
          return Vogel(e: x, a: a, b: b, p: amBoden(e.mitte + w.r(-7, 7), w.r(-4, 4.5)), v: t * f(3, 8) + r * f(-5, 5) + [0, f(4, 7), 0], takt: f(0, 6))
        }
        var uhr: Float = 0
        return { dt, vor, v in
          uhr += dt
          for i in schwarm.indices {
            if vor < 14 + v * 1.7 + Double(schwarm[i].takt) { schwarm[i].luft += dt }
            let x = schwarm[i], l = x.luft, fl = l > 0 ? sin(uhr * 26 + x.takt) * 0.95 : -0.75
            x.e.position = x.p + x.v * l + [0, l > 0 ? sin(uhr * 7 + x.takt) * 0.12 : max(0, sin(uhr * 2.4 + x.takt * 3) - 0.8) * 0.25, 0]
            x.a.orientation = simd_quatf(angle: -fl, axis: [0, 0, 1]); x.b.orientation = simd_quatf(angle: fl, axis: [0, 0, 1])
            x.e.orientation = simd_quatf(from: [0, 0, -1], to: simd_normalize(l > 0 ? F3(x.v.x, 0, x.v.z) : r * cos(x.takt) + t * sin(x.takt))); x.e.isEnabled = l < 9
          }
        }
      }
    case .heuballen:
      return Akt(e) { wurzel in
        let stroh = K.stoff(0xE6BC62, glut: 0.24), innen = K.stoff(0xC99746)
        let zwei: [(Entity, Double, Double)] = [(0.0, 0.0), (7.0, 0.9)].map { (weit, spaet) in
          let x = Entity(), z = ModelEntity(mesh: K.zyl, materials: [stroh]); z.scale = [1.05, 1.5, 1.05]; z.orientation = simd_quatf(from: [0, 1, 0], to: [0, 0, 1]); x.addChild(z)
          for q in [Float(-0.76), 0.76] { let d = ModelEntity(mesh: K.zyl, materials: [innen]); d.scale = [0.7, 0.02, 0.7]; d.position = [0, 0, q]; d.orientation = z.orientation; x.addChild(d); K.kasten(x, [0, 0, q * 1.02], [1.3, 0.1, 0.02], stroh) }
          wurzel.addChild(x); return (x, weit, spaet)
        }
        var lauf = 0.0
        return { [weak self] dt, vor, v in
          if vor < 26 + v * 3.4 { lauf += Double(dt) }
          for (x, weit, spaet) in zwei {
            let u = max(0, lauf - spaet), q = e.seite * (25 - min(48, 8.5 * u + 0.9 * u * u * 0.5)), p = amBoden(e.mitte + weit, q), rollt = u > 0 && q * e.seite > -22
            x.position = p + [0, 1.05 + (rollt ? abs(sin(Float(u) * 5)) * 0.18 : 0), 0]
            x.orientation = simd_quatf(from: [0, 0, 1], to: t) * simd_quatf(angle: Float((25 * e.seite - q) / 1.05), axis: [0, 0, 1])
            if rollt, Float.random(in: 0...1) < dt * 16 { self?.teilchen.wirf(.staub, p + [0, 0.2, 0], [.random(in: -1...1), .random(in: 0.5...2), .random(in: -1...1)], r: 0.14, dauer: 0.8, fall: 1, waechst: true) }
          }
        }
      }
    case .viadukt:
      return Akt(e) { wurzel in
        let rot = K.stoff(0xB3304F, rau: 0.4), creme = K.stoff(0xFFF1DC), dunkel = K.stoff(0x3A2A3C), hell = K.leucht(0xFFE3A0), gold = K.stoff(0xF2B04E, rau: 0.4)
        let y = Float(o.p.y + 11.5), sinn = Float(e.seite); var wagen: [Entity] = []
        for i in 0..<5 {
          let x = Entity(); K.kasten(x, [0, 0.55, 0], [2.3, 0.3, 8.6], dunkel)
          for z in [Float(-3), -1.9, 1.9, 3] { K.stab(x, [-1.1, 0.42, z], [1.1, 0.42, z], 0.42, dunkel) }
          if i == 0 {
            K.stab(x, [0, 1.75, -3.9], [0, 1.75, 1.4], 0.98, rot); K.stab(x, [0, 1.75, -4.1], [0, 1.75, -3.85], 0.8, dunkel); K.kasten(x, [0, 2.2, 2.7], [2.3, 2.9, 2.7], rot, rund: 0.1); K.kasten(x, [0, 3.72, 2.7], [2.6, 0.18, 3.1], dunkel)
            K.stab(x, [0, 2.6, -2.9], [0, 3.8, -2.9], 0.27, dunkel); K.stab(x, [0, 3.7, -2.9], [0, 3.95, -2.9], 0.38, gold); K.ball(x, [0, 2.75, -0.6], [0.42, 0.4, 0.42], gold); K.ball(x, [0, 1.75, -4.15], F3(repeating: 0.26), hell)
            for q in [Float(-1.17), 1.17] { K.kasten(x, [q, 2.6, 2.7], [0.04, 0.9, 1.6], hell) }
          } else {
            K.kasten(x, [0, 1.95, 0], [2.4, 2.5, 8.4], i % 2 == 0 ? creme : rot, rund: 0.18); K.kasten(x, [0, 3.25, 0], [2.6, 0.2, 8.6], dunkel, rund: 0.08); K.kasten(x, [0, 1.25, 0], [2.46, 0.18, 8.42], gold)
            for q in [Float(-1.21), 1.21] { for z in stride(from: Float(-3.2), through: 3.2, by: 1.6) { K.kasten(x, [q, 2.35, z], [0.04, 0.95, 1.0], hell) } }
          }
          x.orientation = simd_quatf(from: [0, 0, -1], to: r * sinn); wurzel.addChild(x); wagen.append(x)
        }
        var weg = -Float(VIADUKT) - 6, dampf: Float = 0
        return { [weak self] dt, vor, v in
          if vor < 105 + v * 8 { weg += dt * 17 }
          for (i, x) in wagen.enumerated() { let u = weg - Float(i) * 9.3; x.position = F3(Float(o.p.x), y, Float(o.p.z)) + r * (u * sinn); x.isEnabled = abs(u) < Float(VIADUKT) + 5 }
          dampf -= dt; if dampf < 0, wagen[0].isEnabled { dampf = 0.11; self?.teilchen.wirf(.dampf, wagen[0].position + r * sinn * 2.9 + [0, 4.2, 0], r * sinn * 5 + [.random(in: -0.5...0.5), 2.6, .random(in: -0.5...0.5)], r: 0.75, dauer: 1.9, fall: -0.5, waechst: true) }
        }
      }
    case .windrad:
      return Akt(e) { wurzel in
        let creme = K.stoff(0xFFF1DC, glut: 0.3), rot = K.stoff(0xB3304F); var raeder: [(Entity, Float)] = []
        for i in 0..<4 {
          let p = F3(windradOrt(e, i, k, form)) + [0, Float(WINDMAST) + 0.4, 0], x = Entity(), n = Entity(); x.position = p; x.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize(-t - r * Float(e.seite) * 0.5))
          K.ball(x, [0, 0, -0.6], [0.8, 0.75, 1.9], creme); n.position = [0, 0, 1.4]; K.ball(n, .zero, F3(repeating: 0.62), rot)
          for a in 0..<3 { let b = Entity(); b.orientation = simd_quatf(angle: Float(a) * 2 * .pi / 3, axis: [0, 0, 1]); K.ball(b, [0.25, 7.2, 0], [0.62, 7.2, 0.12], creme); K.ball(b, [0.25, 13.2, 0], [0.36, 1.3, 0.13], rot); n.addChild(b) }
          x.addChild(n); wurzel.addChild(x); raeder.append((n, f(0.8, 1.25)))
        }
        var uhr: Float = f(0, 6)
        return { dt, _, _ in uhr += dt; for (n, tempo) in raeder { n.orientation = simd_quatf(angle: uhr * tempo, axis: [0, 0, 1]) } }
      }
    case .ballone:
      return Akt(e) { wurzel in
        let farben: [(UInt32, UInt32)] = [(0xB3304F, 0xFFF1DC), (0xF2B04E, 0xB3304F), (0x2F7F86, 0xFFF1DC), (0xE2752F, 0x5A3150)], korb = K.stoff(0x9A6440), flamme = K.leucht(0xFFE08A); var alle: [(Entity, F3, Float)] = []
        for i in 0..<4 {
          let x = Entity(), (a, b) = farben[i], A = K.stoff(a, glut: 0.3), B = K.stoff(b, glut: 0.3), R: Float = 5.2
          K.ball(x, [0, 9, 0], [R, R * 1.08, R], A); for j in 0..<4 { let s = K.ball(x, [0, 9, 0], [R * 1.012, R * 1.09, R * 0.24], B); s.orientation = simd_quatf(angle: Float(j) * .pi / 4, axis: [0, 1, 0]) }
          K.spitze(x, [0, 3.7, 0], r: 3.0, h: 3.6, A).orientation = simd_quatf(angle: .pi, axis: [1, 0, 0]); K.kasten(x, [0, 0.6, 0], [1.5, 1.2, 1.5], korb, rund: 0.15); K.ball(x, [0, 1.9, 0], [0.22, 0.4, 0.22], flamme)
          let q = (i % 2 == 0 ? e.seite : -e.seite) * w.r(32, 110), s = e.s + e.laenge * Double(i) / 3, p = F3(k.ort(min(k.len, s), q).p) + [0, f(16, 44), 0]; wurzel.addChild(x); alle.append((x, p, f(0, 6)))
        }
        var uhr: Float = 0
        return { dt, _, _ in uhr += dt; for (x, p, a) in alle { x.position = p + [sin(uhr * 0.12 + a) * 7, uhr * 0.35 + sin(uhr * 0.5 + a) * 0.9, cos(uhr * 0.1 + a) * 6]; x.orientation = simd_quatf(angle: sin(uhr * 0.6 + a) * 0.04, axis: [1, 0, 0]) * simd_quatf(angle: uhr * 0.08 + a, axis: [0, 1, 0]) } }
      }
    default: return nil
    }
  }
}
