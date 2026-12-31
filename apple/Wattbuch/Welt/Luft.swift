/* Was in der Luft liegt, wie am Mac (src/buehne/welt/luft.ts): Pollen, die gegen die Sonne aufleuchten, Blätter im Wind, die
   sich ab und zu zu einem Wirbel sammeln, und Fahrtwind, wenn es schnell wird. Jedes Teilchen hat nur vier gewürfelte Zahlen,
   wo es gerade ist, ergibt sich aus der Uhr. Die Wolke wandert mit der Kamera mit: Wer hinten hinausfällt, kommt vorn wieder
   herein, steht aber fest in der Welt, solange man ihn sieht. Reines Bild; im Tunnel ist nichts, in der Pause legt sich der
   Fahrtwind. Gerechnet wird hier und nicht auf der Grafikkarte: Es sind nur ein paar hundert Stück, und jede Sorte ist ein Zug. */
import RealityKit
import Foundation
import WattbuchKern

@MainActor final class Luft {
  struct Lage { var v: Double, faehrt: Bool, pause: Bool, nacht: Double, dunkel: Double, hoch: Double }   // hoch = 1 in der Fahrt, 0 in der Vorschau (von oben sähe man nur Krümel)
  private static let POLLEN = 520, BLAETTER = 84, WIND = 70, K = F3(46, 15, 46)
  let wurzel = Entity(); private let pollen: Vorrat?, wind: Vorrat?, blatt: [Vorrat?]
  private let p: [F4], b: [F4], w: [F4]; private var uhr: Float = 0, weg = 0.0
  private(set) var kraft = SIMD3<Double>(0, 0, 0)   // Pollen, Blätter, Fahrtwind

  /* Der Fahrtwind hängt an der Kamera, der Rest steht in der Welt */
  init(_ s: Stoffe, kamera: Entity) {
    var r = Zufall(11); func wuerfel(_ n: Int) -> [F4] { (0..<n).map { _ in F4(Float(r.rnd()), Float(r.rnd()), Float(r.rnd()), Float(r.rnd())) } }
    p = wuerfel(Luft.POLLEN); b = wuerfel(Luft.BLAETTER); w = wuerfel(Luft.WIND)
    let feld = netzAus([(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { Bahnecke(V3($0.0, $0.1, 0), V3(0, 0, 1), $0.0, $0.1) }, [0, 1, 2, 0, 2, 3] as [UInt16])
    pollen = feld.map { Vorrat($0, s.pollen) }; wind = feld.map { Vorrat($0, s.wind) }
    /* Ein gewölbtes Blatt, von beiden Seiten zu sehen */
    var e: [Punkt] = [], idx: [UInt16] = []; let S = 4
    for seite in [1.0, -1] { let ab = UInt16(e.count)
      for i in 0...S { let u = Double(i) / Double(S) * 2 - 1, h = 0.55 * (1 - u * u) + 0.02; for v in [-h, 0, h] { e.append(Punkt(V3(u, v, 0.30 * u * u), normiert(V3(-0.6 * u, 0, 1)) * seite, mal: SIMD4(0, 0, 1, 0), farbe: SIMD4(repeating: 255))) } }
      for i in 0..<UInt16(S) { for j in 0..<UInt16(2) { let a = ab + i * 3 + j; idx += seite > 0 ? [a, a + 3, a + 4, a, a + 4, a + 1] : [a, a + 4, a + 3, a, a + 1, a + 4] } }
    }
    let netz = netzAus(e, idx); blatt = [0xF19C61, 0xF7C765, 0xCDCA6F].map { f in netz.map { Vorrat($0, s.dingstoff(.fest(f), .ohne)) } }
    for v in blatt + [pollen] { if let v { wurzel.addChild(v.e) } }; if let v = wind { kamera.addChild(v.e) }
  }

  private static func rest(_ a: Float, _ b: Float) -> Float { a - (a / b).rounded(.down) * b }
  private static func sanft(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
  func bild(_ dt: Double, von cam: F3, blick: F3, dreh: simd_quatf, _ l: Lage) {
    let frei = 1 - l.dunkel, ziel = SIMD3(l.hoch * frei * (1 - l.nacht * 0.85), l.hoch * frei * (1 - l.nacht), (l.faehrt ? windstaerke(l.v) : 0) * frei * (1 - l.nacht * 0.55) * 0.8)
    kraft += (ziel - kraft) * (1 - exp(-dt * 2.5)); uhr += Float(dt * (l.pause ? 0.25 : 1)); weg += (l.faehrt ? l.v : 0) * dt * 1.7
    /* Mitte des Kastens, in dem alles schwebt: ein Stück vor der Kamera */
    let K = Luft.K, t = uhr, flach = simd_normalize(F3(blick.x, 0, blick.z) + F3(0, 0, 1e-6)), m = cam + flach * 19 + F3(0, 2.2, 0), rechts = dreh.act([1, 0, 0]), hoch = dreh.act([0, 1, 0]), her = dreh.act([0, 0, 1])
    func imKasten(_ q: F3) -> F3 { let r = q - m + K / 2; return F3(Luft.rest(r.x, K.x), Luft.rest(r.y, K.y), Luft.rest(r.z, K.z)) - K / 2 + m }
    func amRand(_ q: F3) -> Float { let r = simd_abs(q - m) / (K / 2); return 1 - Luft.sanft(0.72, 1, max(r.x, r.y, r.z)) }
    func lage(_ x: F3, _ y: F3, _ z: F3, _ o: F3) -> simd_float4x4 { simd_float4x4(F4(x, 0), F4(y, 0), F4(z, 0), F4(o, 1)) }
    pollen?.setze(kraft.x < 0.01 ? [] : p.map { x in
      let a = x.w * 6.283, q = imKasten(F3(x.x, x.y, x.z) * K + t * F3(0.55, 0.10, 0.35) + F3(sin(t * 0.7 + a), sin(t * 0.9 + a * 3) * 0.6, cos(t * 0.6 + a * 2)) * 0.55), d = simd_distance(q, cam)
      let g = max(0.012 + 0.050 * x.w * x.w * x.w, d * 0.0021) * amRand(q) * (0.75 + 0.25 * sin(t * (1 + x.w) + a * 5)); return lage(rechts * g, hoch * g, her * g, q)
    })
    var l3: [[simd_float4x4]] = [[], [], []]
    if kraft.y > 0.01 {
      let boe = 0.6 + 0.4 * sin(t * 0.21)
      for x in b {
        let a = x.w * 6.283; var q: F3
        if x.w < 0.45 {   // Wirbel: ein Dutzend Blätter dreht sich um eine Achse und steigt
          let n = (x.w * 6.67).rounded(.down), h = Luft.rest(x.y + t * 0.10, 1), w = t * (2.3 + x.x) + x.z * 6.283; q = imKasten(F3(n * 17 + t * 1.3, 0, n * 29 + t * 0.9)); q.y = cam.y - 2.6; q += F3(cos(w) * (0.5 + h * 1.5), h * 4.6, sin(w) * (0.5 + h * 1.5))
        } else { q = imKasten(F3(x.x, x.y, x.z) * K + t * F3(2.1, -0.42, 1.4) + F3(sin(t * 1.1 + a) * 1.3, sin(t * 1.9 + a * 2) * 0.45, cos(t * 0.9 + a * 3) * 1.3) * boe) }
        let g = (0.055 + 0.05 * x.x) * Float(kraft.y) * Luft.sanft(0, 0.25, amRand(q)) * Luft.sanft(1.5, 3, simd_distance(q, cam)); if g < 0.002 { continue }
        let r = simd_float3x3(simd_quatf(angle: t * (1.6 + x.x * 2.4) + a, axis: [0, 0, 1]) * simd_quatf(angle: t * (1.1 + x.z * 1.8) + a * 2, axis: [1, 0, 0])) * g; l3[min(2, Int(x.z * 3))].append(lage(r.columns.0, r.columns.1, r.columns.2, q))
      }
    }
    for (v, l) in zip(blatt, l3) { v?.setze(l) }
    /* Die Mitte bleibt frei, dort fährt der Fuchs */
    let lang = Float(1.2 + l.v * 0.22), s = weg
    wind?.setze(kraft.z < 0.01 ? [] : w.map { x in
      let z = Float((Double(x.z) * 64 + s * (1 + 0.5 * Double(x.w))).truncatingRemainder(dividingBy: 66)) - 64, a = x.x * 6.283, r = 4.2 + x.y * 10, o = F3(cos(a) * r * 1.35, sin(a) * r * 0.8 + 1.2, z), q = simd_normalize(F3(-o.y, o.x, 0)), b = (0.07 + 0.12 * x.y) * (0.45 + 0.55 * x.w)
      return lage(F3(0, 0, -lang * (0.6 + x.w)), q * b, simd_cross(F3(0, 0, -1), q), o)
    })
  }
}
