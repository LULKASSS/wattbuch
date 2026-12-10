/* Fahrer und Rennrad, aus einfachen Körpern gebaut (kein fremdes Modell), nach src/buehne/welt/fahrer.ts:
   Die Beine treten mit der echten Trittfrequenz, die Räder drehen mit dem Tempo, der Oberkörper wiegt mit,
   am steilen Berg geht er aus dem Sattel. Der Geist nutzt dieselbe Figur, durchscheinend.
   Die Figur ist als einziges in der Welt beleuchtet (eigene Lichter), damit sie Körper hat. */
import RealityKit
import SwiftUI
import simd

private typealias F3 = SIMD3<Float>

struct Figurfarben { var frame, rim, tire, jersey, short, skin, helmet, shoe, akzent: any RealityKit.Material; var licht: (any RealityKit.Material)? }

@MainActor final class Figur {
  let wurzel = Entity()                 // steht auf der Straße, Blick nach −z
  private let neig = Entity()           // legt sich in die Kurve
  private let g = Entity()              // die Figur selbst, gebaut mit Blick nach +z wie am Mac
  private let ober = Entity()
  private var raeder: [Entity] = []
  private struct Rohr { let e: ModelEntity; let r: Float; let r2: Float }
  private struct Bein { let x: Float; let th, sh, cr: Rohr; let knie, pd, ft: ModelEntity }
  private struct Arm { let x: Float; let o, u: Rohr; let ell: ModelEntity }
  private var beine: [Bein] = [], arme: [Arm] = []
  private var ph: Float = 0, steh: Float = 0, dreh: Float = 0
  private static let zyl = MeshResource.generateCylinder(height: 1, radius: 1), kugel = MeshResource.generateSphere(radius: 1)
  private let BB = F3(0, 0.29, -0.07)

  /* Rohr zwischen zwei Punkten legen */
  private func lege(_ m: Rohr, _ a: F3, _ b: F3) {
    let d = b - a, L = max(simd_length(d), 0.0001), n = d / L
    m.e.position = a + d * 0.5
    m.e.orientation = n.y < -0.9999 ? simd_quatf(angle: .pi, axis: [1, 0, 0]) : simd_quatf(from: [0, 1, 0], to: n)
    m.e.scale = [m.r, L, m.r2]
  }
  private func rohr(_ a: F3, _ b: F3, _ r: Float, _ mat: any RealityKit.Material, _ r2: Float? = nil, zu: Entity? = nil) -> Rohr {
    let m = Rohr(e: ModelEntity(mesh: Figur.zyl, materials: [mat]), r: r, r2: r2 ?? r); lege(m, a, b); (zu ?? g).addChild(m.e); return m
  }
  private func ball(_ r: Float, _ p: F3, _ mat: any RealityKit.Material, zu: Entity? = nil, mass: F3 = [1, 1, 1]) -> ModelEntity {
    let e = ModelEntity(mesh: Figur.kugel, materials: [mat]); e.position = p; e.scale = mass * r; (zu ?? g).addChild(e); return e
  }
  private func kasten(_ w: Float, _ h: Float, _ l: Float, _ p: F3, _ mat: any RealityKit.Material, rund: Float = 0, zu: Entity? = nil) -> ModelEntity {
    let e = ModelEntity(mesh: .generateBox(size: [w, h, l], cornerRadius: rund), materials: [mat]); e.position = p; (zu ?? g).addChild(e); return e
  }
  /* Ring um die x-Achse (Reifen, Felge) */
  private static func ring(_ R: Float, _ r: Float, flach: Float = 1) -> MeshResource? {
    let nu = 40, nv = 8; var pos: [F3] = [], nor: [F3] = [], idx: [UInt32] = []
    for i in 0...nu { let a = Float(i) / Float(nu) * 2 * .pi; for j in 0...nv {
      let b = Float(j) / Float(nv) * 2 * .pi, c = cos(b), s = sin(b)
      pos.append([s * r * flach, cos(a) * (R + c * r), sin(a) * (R + c * r)]); nor.append(simd_normalize([s, cos(a) * c, sin(a) * c]))
    } }
    for i in 0..<nu { for j in 0..<nv { let a = UInt32(i * (nv + 1) + j), b = a + UInt32(nv + 1); idx += [a, b, a + 1, a + 1, b, b + 1] } }
    var d = MeshDescriptor(); d.positions = MeshBuffers.Positions(pos); d.normals = MeshBuffers.Normals(nor); d.primitives = .triangles(idx)
    return try? MeshResource.generate(from: [d])
  }

  init(_ M: Figurfarben, groesse: Float = 1) {
    wurzel.addChild(neig); neig.addChild(g)
    g.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0]); g.scale = F3(repeating: groesse)
    /* Laufräder: Reifen, hohe Felge, Speichen, Nabe */
    let reifen = Figur.ring(0.322, 0.024), felge = Figur.ring(0.285, 0.022, flach: 0.55)
    for z in [Float(0.53), -0.5] {
      let w = Entity(); w.position = [0, 0.34, z]
      if let reifen { w.addChild(ModelEntity(mesh: reifen, materials: [M.tire])) }
      if let felge { w.addChild(ModelEntity(mesh: felge, materials: [M.rim])) }
      for i in 0..<9 { let sp = ModelEntity(mesh: .generateBox(size: [0.005, 0.56, 0.007]), materials: [M.rim]); sp.orientation = simd_quatf(angle: Float(i) * .pi / 9, axis: [1, 0, 0]); w.addChild(sp) }
      let nabe = ModelEntity(mesh: Figur.zyl, materials: [M.rim]); nabe.scale = [0.022, 0.09, 0.022]; nabe.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]); w.addChild(nabe)
      g.addChild(w); raeder.append(w)
    }
    /* Rahmen */
    let RA = F3(0, 0.34, -0.5), FA = F3(0, 0.34, 0.53), SC = F3(0, 0.8, -0.21), HT = F3(0, 0.86, 0.33), HB = F3(0, 0.7, 0.37), SD = F3(0, 0.95, -0.25), BAR = F3(0, 0.93, 0.43)
    _ = rohr(BB, SC, 0.021, M.frame, 0.017); _ = rohr(SC, HT, 0.02, M.frame, 0.016); _ = rohr(BB, HB, 0.028, M.frame, 0.02); _ = rohr(HB, HT, 0.024, M.frame)
    _ = rohr(SC, SD, 0.014, M.akzent); _ = rohr(HT, BAR, 0.016, M.akzent)
    for x in [Float(-0.045), 0.045] {
      _ = rohr([x * 0.4, BB.y, BB.z], [x, RA.y, RA.z], 0.012, M.frame); _ = rohr([x * 0.4, SC.y, SC.z], [x, RA.y, RA.z], 0.009, M.frame); _ = rohr([x * 0.5, HB.y, HB.z], [x, FA.y, FA.z], 0.014, M.frame, 0.01)
    }
    /* Sattel, Lenker mit Bügeln, Flasche, Kettenblatt, Rücklicht */
    _ = kasten(0.11, 0.035, 0.25, [0, 0.968, -0.26], M.short, rund: 0.017)
    _ = rohr([-0.2, 0.93, 0.45], [0.2, 0.93, 0.45], 0.013, M.rim)
    for x in [Float(-0.2), 0.2] { _ = rohr([x, 0.93, 0.45], [x, 0.905, 0.56], 0.013, M.rim); _ = rohr([x, 0.905, 0.56], [x, 0.8, 0.545], 0.013, M.rim); _ = ball(0.013, [x, 0.905, 0.56], M.rim) }
    _ = rohr([0, 0.42, 0.02], [0, 0.6, 0.13], 0.034, M.akzent)
    let blatt = ModelEntity(mesh: Figur.zyl, materials: [M.rim]); blatt.scale = [0.09, 0.008, 0.09]; blatt.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]); blatt.position = [0.05, BB.y, BB.z]; g.addChild(blatt)
    if let l = M.licht { _ = ball(0.034, [0, 0.86, -0.36], l) }

    /* Oberkörper als eigene Gruppe um die Hüfte, damit er wiegen und aus dem Sattel gehen kann */
    ober.position = [0, 1.0, -0.2]; g.addChild(ober)
    let HIP = F3(0, 0, 0), NECK = F3(0, 0.3, 0.44)
    _ = rohr(HIP, NECK, 0.15, M.jersey, 0.1, zu: ober); _ = ball(1, NECK, M.jersey, zu: ober, mass: [0.15, 0.1, 0.1]); _ = ball(1, [0, -0.01, -0.02], M.short, zu: ober, mass: [0.155, 0.11, 0.12])
    _ = rohr([0, 0.29, 0.43], [0, 0.36, 0.51], 0.045, M.skin, zu: ober)
    _ = ball(0.095, [0, 0.41, 0.54], M.skin, zu: ober)
    let helm = ball(0.118, [0, 0.432, 0.525], M.helmet, zu: ober, mass: [1, 0.86, 1.38]); helm.orientation = simd_quatf(angle: 0.38, axis: [1, 0, 0])
    for x in [Float(-1), 1] {
      arme.append(Arm(x: x, o: rohr(.zero, [0, 1, 0], 0.046, M.jersey, zu: ober), u: rohr(.zero, [0, 1, 0], 0.036, M.skin, zu: ober), ell: ball(0.044, .zero, M.jersey, zu: ober)))
      _ = ball(0.05, [x * 0.17, 0.27, 0.4], M.jersey, zu: ober)
    }
    /* Beine und Kurbel, jedes Bild neu gestellt */
    for x in [Float(-1), 1] {
      beine.append(Bein(x: x, th: rohr(.zero, [0, 1, 0], 0.072, M.short, 0.066), sh: rohr(.zero, [0, 1, 0], 0.048, M.skin, 0.044), cr: rohr(.zero, [0, 1, 0], 0.012, M.rim),
                        knie: ball(0.056, .zero, M.skin), pd: kasten(0.09, 0.02, 0.07, .zero, M.tire), ft: kasten(0.085, 0.06, 0.24, .zero, M.shoe, rund: 0.025)))
    }
    stelle(dt: 0, v: 0, cad: 0, grade: 0)
  }

  /* Ein Bild: Tempo in m/s, Trittfrequenz (nil = aus dem Tempo geschätzt), Steigung in % */
  func stelle(dt: Float, v: Float, cad: Float?, grade: Float) {
    dreh = (dreh + v * dt / 0.34).truncatingRemainder(dividingBy: 2 * .pi)
    for w in raeder { w.orientation = simd_quatf(angle: dreh, axis: [1, 0, 0]) }
    let rpm = cad ?? (v > 0.5 ? 60 + v * 3 : 0)
    ph = (ph - dt * rpm / 60 * .pi * 2).truncatingRemainder(dividingBy: 2 * .pi)
    /* ab 7 % aus dem Sattel, weich hinein und heraus */
    steh += ((grade > 7 && rpm > 20 ? 1 : 0) - steh) * min(1, dt * 2.5)
    let wieg = sin(ph) * (0.014 + steh * 0.05) * min(1, rpm / 50)
    let oP = F3(wieg * 0.6, 1.0 + steh * 0.025, -0.2 + steh * 0.13), oQ = simd_quatf(angle: steh * 0.1, axis: [1, 0, 0]) * simd_quatf(angle: wieg, axis: [0, 0, 1])
    ober.position = oP; ober.orientation = oQ
    for A in arme {
      let sh = F3(A.x * 0.17, 0.27, 0.4), ha = oQ.inverse.act(F3(A.x * 0.2, 0.9, 0.54) - oP)
      var el = sh + (ha - sh) * 0.5; el.x += A.x * 0.04; el.y -= 0.05 - steh * 0.03; el.z -= 0.04
      lege(A.o, sh, el); lege(A.u, el, ha); A.ell.position = el
    }
    for L in beine {
      let a = ph + (L.x > 0 ? 0 : .pi)
      let ped = F3(L.x * 0.12, BB.y + 0.17 * sin(a), BB.z + 0.17 * cos(a))
      lege(L.cr, [L.x * 0.07, BB.y, BB.z], ped); L.pd.position = ped
      var foot = F3(L.x * 0.12, ped.y + 0.045, ped.z + 0.03); L.ft.position = foot; L.ft.orientation = simd_quatf(angle: 0.25 + sin(a) * 0.2, axis: [1, 0, 0])
      let hip = F3(L.x * 0.095 + oP.x, oP.y - 0.01, oP.z)
      let dy = foot.y - hip.y, dz = foot.z - 0.06 - hip.z, D = min(hypot(dy, dz), 0.875), A: Float = 0.44, k = D / 2, h = max(A * A - k * k, 0).squareRoot(), ny = dy / D, nz = dz / D
      let knee = F3(L.x * 0.11, hip.y + ny * k + h * nz, hip.z + nz * k - h * ny)
      lege(L.th, hip, knee); foot.z -= 0.06; lege(L.sh, knee, foot); L.knie.position = knee
    }
  }
  /* Schräglage in der Kurve (Bogenmaß, positiv = nach rechts in Fahrtrichtung) */
  func lege(schraeg: Float) { neig.orientation = simd_quatf(angle: -schraeg, axis: [0, 0, 1]) }

  private static func stoff(_ c: UInt32, _ e: UInt32 = 0, rau: Float = 0.6, metall: Float = 0.1) -> PhysicallyBasedMaterial {
    func ui(_ h: UInt32) -> UIColor { UIColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
    var m = PhysicallyBasedMaterial(); m.baseColor = .init(tint: ui(c)); m.roughness = .init(floatLiteral: rau); m.metallic = .init(floatLiteral: metall)
    if e != 0 { m.emissiveColor = .init(color: ui(e)); m.emissiveIntensity = 1 }
    return m
  }
  /* Der eigene Fahrer: helles Trikot, bernsteinfarbener Helm, rotes Rücklicht */
  static func ich() -> Figur {
    var rot = UnlitMaterial(color: UIColor(red: 1, green: 0.29, blue: 0.29, alpha: 1)); rot.blending = .opaque
    return Figur(Figurfarben(frame: stoff(0x2a2233, 0x0d0a12, rau: 0.3, metall: 0.5), rim: stoff(0x9a8f9c, 0x1a161d, rau: 0.35, metall: 0.6), tire: stoff(0x0c0a10, 0x060508, rau: 0.9),
                             jersey: stoff(0xf6f0e6, 0x4a4038, rau: 0.7), short: stoff(0x1c1524, 0x08060b, rau: 0.8), skin: stoff(0xd9a184, 0x3a261c, rau: 0.8),
                             helmet: stoff(0xf3b56b, 0x5a3a14, rau: 0.35), shoe: stoff(0xf6f0e6, 0x3a332c, rau: 0.5), akzent: stoff(0xf3b56b, 0x5a3a14, rau: 0.4), licht: rot), groesse: 1.12)
  }
  /* Der Rivale als Geist: eine Farbe, durchscheinend */
  static func geist() -> Figur {
    var m = UnlitMaterial(color: UIColor(red: 1, green: 0.62, blue: 0.75, alpha: 1)); m.blending = .transparent(opacity: .init(floatLiteral: 0.3))
    return Figur(Figurfarben(frame: m, rim: m, tire: m, jersey: m, short: m, skin: m, helmet: m, shoe: m, akzent: m, licht: nil), groesse: 1.12)
  }
}
