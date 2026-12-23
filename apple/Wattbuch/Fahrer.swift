/* Der Fahrer: ein kleiner Fuchs auf dem Rennrad, aus einfachen runden Körpern gebaut (kein fremdes Modell; Wunsch von
   Lukas, 23.12.2026: wie eine Spielfigur). Die Beine treten mit der echten Trittfrequenz, die Räder drehen mit dem Tempo,
   der Oberkörper wiegt mit, am steilen Berg geht er aus dem Sattel. Schwanz, Ohren und Schal hängen an Federn und
   reagieren auf Tempo, Kurve und Tritt. Der Geist nutzt dieselbe Figur, durchscheinend.
   Die Figur ist beleuchtet (eigene Lichter), damit sie Körper hat. */
import RealityKit
import SwiftUI
import Metal
import simd

typealias F3 = SIMD3<Float>

struct Figurfarben { var fell, hell, dunkel, trikot, hose, helm, schal, rahmen, metall, reifen, auge: any RealityKit.Material; var licht: (any RealityKit.Material)? }

/* Einfache Körper, auch für Tiere und Dinge am Weg */
@MainActor enum Koerper {
  static let zyl = MeshResource.generateCylinder(height: 1, radius: 1), kugel = MeshResource.generateSphere(radius: 1), kegel = MeshResource.generateCone(height: 1, radius: 1)
  @discardableResult static func ball(_ zu: Entity, _ p: F3, _ mass: F3, _ m: any RealityKit.Material) -> ModelEntity { let e = ModelEntity(mesh: kugel, materials: [m]); e.position = p; e.scale = mass; zu.addChild(e); return e }
  @discardableResult static func kasten(_ zu: Entity, _ p: F3, _ mass: F3, _ m: any RealityKit.Material, rund: Float = 0) -> ModelEntity { let e = ModelEntity(mesh: .generateBox(size: mass, cornerRadius: rund), materials: [m]); e.position = p; zu.addChild(e); return e }
  @discardableResult static func spitze(_ zu: Entity, _ p: F3, r: Float, h: Float, tief: Float? = nil, _ m: any RealityKit.Material) -> ModelEntity { let e = ModelEntity(mesh: kegel, materials: [m]); e.position = p; e.scale = [r, h, tief ?? r]; zu.addChild(e); return e }
  @discardableResult static func stab(_ zu: Entity, _ a: F3, _ b: F3, _ r: Float, _ m: any RealityKit.Material) -> ModelEntity { let e = ModelEntity(mesh: zyl, materials: [m]); lege(e, a, b, r); zu.addChild(e); return e }
  static func lege(_ e: Entity, _ a: F3, _ b: F3, _ r: Float) {
    let d = b - a, L = max(simd_length(d), 0.0001), n = d / L
    e.position = a + d * 0.5; e.orientation = n.y < -0.9999 ? simd_quatf(angle: .pi, axis: [1, 0, 0]) : simd_quatf(from: [0, 1, 0], to: n); e.scale = [r, L, r]
  }
  /* weicher dunkler Fleck unter Tieren und Dingen */
  static let fleck: UnlitMaterial = { var m = leucht(0x2A1430); m.blending = .transparent(opacity: .init(floatLiteral: 0.32)); m.writesDepth = false; return m }()
  static func schatten(_ zu: Entity, _ b: Float, _ t: Float) { let e = ModelEntity(mesh: zyl, materials: [fleck]); e.scale = [b, 0.004, t]; e.position.y = 0.05; zu.addChild(e) }
  static func ton(_ h: UInt32) -> UIColor { UIColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1) }
  /* glut = Anteil der eigenen Farbe, der auch im Schatten bleibt: hält die Figuren weich und bunt */
  static func stoff(_ c: UInt32, glut: Float = 0.26, rau: Float = 0.75, metall: Float = 0) -> PhysicallyBasedMaterial {
    var m = PhysicallyBasedMaterial(); m.baseColor = .init(tint: ton(c)); m.roughness = .init(floatLiteral: rau); m.metallic = .init(floatLiteral: metall)
    m.emissiveColor = .init(color: ton(c)); m.emissiveIntensity = glut; return m
  }
  static func leucht(_ c: UInt32) -> UnlitMaterial { var m = UnlitMaterial(applyPostProcessToneMap: false); m.color = .init(tint: ton(c)); return m }
}

/* Der buschige Schwanz: ein Schlauch aus Ringen, jedes Bild neu durch seine Punkte gelegt; vorn Fell, die Spitze hell */
@MainActor final class Schlauch {
  static let seiten = 14
  let koerper = ModelEntity(); var punkte: [F3]; private let netz: LowLevelMesh, ringe: Int; let dick: [Float]
  init?(ringe n: Int, spitzeAb: Int, _ m: [any RealityKit.Material]) {
    ringe = n; punkte = Array(repeating: .zero, count: n); let S = Schlauch.seiten, st = MemoryLayout<F3>.stride
    dick = (0..<n).map { let t = Float($0) / Float(n - 1); return t >= 0.999 ? 0.004 : 0.035 + 0.125 * pow(max(0, sin(pow(t, 0.8) * .pi * 0.97)), 0.8) }
    let d = LowLevelMesh.Descriptor(vertexCapacity: n * (S + 1), vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: st)], vertexLayouts: [.init(bufferIndex: 0, bufferStride: 2 * st)], indexCapacity: (n - 1) * S * 6, indexType: .uint32)
    guard let netz = try? LowLevelMesh(descriptor: d) else { return nil }; self.netz = netz
    netz.withUnsafeMutableIndices { b in let p = b.bindMemory(to: UInt32.self); var o = 0
      for i in 0..<(n - 1) { for j in 0..<S { let a = UInt32(i * (S + 1) + j), c = a + UInt32(S + 1); for x in [a, c, a + 1, a + 1, c, c + 1] { p[o] = x; o += 1 } } } }
    let box = BoundingBox(min: [-1.5, -1, -2.5], max: [1.5, 3, 1]), jeRing = S * 6
    netz.parts.replaceAll([.init(indexOffset: 0, indexCount: spitzeAb * jeRing, materialIndex: 0, bounds: box), .init(indexOffset: spitzeAb * jeRing * 4, indexCount: (n - 1 - spitzeAb) * jeRing, materialIndex: 1, bounds: box)])
    guard let r = try? MeshResource(from: netz) else { return nil }; koerper.model = ModelComponent(mesh: r, materials: m)
  }
  func lege() {
    let S = Schlauch.seiten
    netz.withUnsafeMutableBytes(bufferIndex: 0) { b in let p = b.bindMemory(to: F3.self)
      for i in 0..<ringe {
        let v = simd_normalize(punkte[min(ringe - 1, i + 1)] - punkte[max(0, i - 1)] + [0, 0, -0.00001]), q = simd_normalize(simd_cross(v, [0, 1, 0.01])), o = simd_cross(q, v), steil = (dick[min(ringe - 1, i + 1)] - dick[max(0, i - 1)]) / 0.124
        for j in 0...S { let w = Float(j) / Float(S) * 2 * .pi, n = q * cos(w) + o * sin(w), k = (i * (S + 1) + j) * 2; p[k] = punkte[i] + n * dick[i]; p[k + 1] = simd_normalize(n - v * steil) }
      } }
  }
}

/* Der Schatten der Figur auf der Straße, selbst gerechnet: Jedes Teil ist eine Kapsel, ihr Umriss wird entlang der Sonne
   auf den Boden gelegt. Alles in einem Netz, jedes Stück eine Spur tiefer als das vorige: So deckt sich nichts doppelt. */
@MainActor final class Schattenwurf {
  static let ecken = 14, platz = 64
  let koerper = ModelEntity(); private let netz: LowLevelMesh
  init?() {
    let E = Schattenwurf.ecken, n = Schattenwurf.platz
    guard let netz = try? LowLevelMesh(descriptor: .init(vertexCapacity: n * E, vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0)], vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<F3>.stride)], indexCapacity: n * (E - 2) * 3, indexType: .uint32)) else { return nil }
    self.netz = netz
    netz.withUnsafeMutableIndices { b in let p = b.bindMemory(to: UInt32.self); var o = 0; for i in 0..<n { for j in 1..<(E - 1) { for x in [0, j + 1, j] { p[o] = UInt32(i * E + x); o += 1 } } } }
    netz.parts.replaceAll([.init(indexOffset: 0, indexCount: n * (E - 2) * 3, materialIndex: 0, bounds: BoundingBox(min: [-9, -1, -9], max: [9, 1, 9]))])
    guard let r = try? MeshResource(from: netz) else { return nil }
    var m = Koerper.leucht(0x2A1430); m.blending = .transparent(opacity: .init(floatLiteral: 0.5)); m.faceCulling = .none; koerper.model = ModelComponent(mesh: r, materials: [m])
  }
  func lege(_ kapseln: [(F3, F3, Float)], sonne: F3) {
    let E = Schattenwurf.ecken, y = max(sonne.y, 0.2), weg = SIMD2<Float>(-sonne.x, -sonne.z) / y, L = max(simd_length(weg), 0.001), v = weg / L, q = SIMD2<Float>(-v.y, v.x), lang = (1 + L * L).squareRoot()
    netz.withUnsafeMutableBytes(bufferIndex: 0) { b in let p = b.bindMemory(to: F3.self)
      for i in 0..<Schattenwurf.platz {
        guard i < kapseln.count else { for j in 0..<E { p[i * E + j] = .zero }; continue }
        let (a, c, r) = kapseln[i], A = SIMD2<Float>(a.x, a.z) + weg * max(0, a.y), C = SIMD2<Float>(c.x, c.z) + weg * max(0, c.y), d = C - A, h = 0.075 - Float(i) * 0.0005
        for j in 0..<E { let w = Float(j) / Float(E) * 2 * .pi, s = sin(w), k = cos(w), u = (simd_dot(d, v) * k / lang + simd_dot(d, q) * s > 0 ? C : A) + v * (k * r * lang) + q * (s * r); p[i * E + j] = [u.x, h, u.y] }
      } }
  }
}

@MainActor final class Figur {
  let wurzel = Entity()                 // steht auf der Straße, Blick nach −z
  private let neig = Entity()           // legt sich in die Kurve
  private let g = Entity()              // die Figur selbst, gebaut mit Blick nach +z
  private let ober = Entity(), kopf = Entity()
  private var raeder: [Entity] = [], ohren: [Entity] = []
  private struct Bein { let x: Float; let th, sh, cr, knie, pd, ft: ModelEntity }
  private struct Arm { let x: Float; let o, u, ell, hand: ModelEntity }
  private var beine: [Bein] = [], arme: [Arm] = []
  /* Kette aus Gliedern, die einander folgen: Schwanz und Schal */
  private struct Kette { var glieder: [ModelEntity]; var winkel: [SIMD2<Float>]; let laenge: Float }
  private var schwanz = Kette(glieder: [], winkel: [], laenge: 0.062), pelz: Schlauch?, schal = Kette(glieder: [], winkel: [], laenge: 0.085)
  private var ph: Float = 0, steh: Float = 0, dreh: Float = 0, uhr: Float = 0, schraeg: Float = 0, blick: Float = 0, ohr = SIMD2<Float>(0, 0)
  private let BB = F3(0, 0.30, -0.05)
  private(set) var wurf: Schattenwurf?

  /* Ring um die x-Achse (Reifen, Felge) */
  private static func ring(_ R: Float, _ r: Float, flach: Float = 1) -> MeshResource? {
    let nu = 40, nv = 10; var pos: [F3] = [], nor: [F3] = [], idx: [UInt32] = []
    for i in 0...nu { let a = Float(i) / Float(nu) * 2 * .pi; for j in 0...nv {
      let b = Float(j) / Float(nv) * 2 * .pi, c = cos(b), s = sin(b)
      pos.append([s * r * flach, cos(a) * (R + c * r), sin(a) * (R + c * r)]); nor.append(simd_normalize([s, cos(a) * c, sin(a) * c]))
    } }
    for i in 0..<nu { for j in 0..<nv { let a = UInt32(i * (nv + 1) + j), b = a + UInt32(nv + 1); idx += [a, b, a + 1, a + 1, b, b + 1] } }
    var d = MeshDescriptor(); d.positions = MeshBuffers.Positions(pos); d.normals = MeshBuffers.Normals(nor); d.primitives = .triangles(idx)
    return try? MeshResource.generate(from: [d])
  }

  init(_ M: Figurfarben, groesse: Float = 1, schatten: Bool = false) {
    typealias K = Koerper
    if schatten { wurf = Schattenwurf(); if let w = wurf { wurzel.addChild(w.koerper) } }
    wurzel.addChild(neig); neig.addChild(g)
    g.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0]); g.scale = F3(repeating: groesse)
    /* Laufräder: dicker Reifen, Felge in Rahmenfarbe, Speichen */
    let reifen = Figur.ring(0.315, 0.038), felge = Figur.ring(0.268, 0.024, flach: 0.8)
    for z in [Float(0.53), -0.5] {
      let w = Entity(); w.position = [0, 0.353, z]
      if let reifen { w.addChild(ModelEntity(mesh: reifen, materials: [M.reifen])) }
      if let felge { w.addChild(ModelEntity(mesh: felge, materials: [M.schal])) }
      for i in 0..<5 { let sp = K.kasten(w, .zero, [0.012, 0.52, 0.014], M.metall); sp.orientation = simd_quatf(angle: Float(i) * .pi / 5, axis: [1, 0, 0]) }
      K.stab(w, [-0.05, 0, 0], [0.05, 0, 0], 0.035, M.metall)
      g.addChild(w); raeder.append(w)
    }
    /* Rahmen: kräftige Rohre */
    let RA = F3(0, 0.353, -0.5), FA = F3(0, 0.353, 0.53), SC = F3(0, 0.74, -0.2), HT = F3(0, 0.80, 0.34), HB = F3(0, 0.66, 0.38), SD = F3(0, 0.86, -0.23), BAR = F3(0, 0.90, 0.42)
    K.stab(g, BB, SC, 0.027, M.rahmen); K.stab(g, SC, HT, 0.026, M.rahmen); K.stab(g, BB, HB, 0.034, M.rahmen); K.stab(g, HB, HT, 0.032, M.rahmen); K.stab(g, SC, SD, 0.018, M.metall); K.stab(g, HT, BAR, 0.02, M.metall)
    for x in [Float(-0.055), 0.055] {
      K.stab(g, [x * 0.4, BB.y, BB.z], [x, RA.y, RA.z], 0.016, M.rahmen); K.stab(g, [x * 0.4, SC.y, SC.z], [x, RA.y, RA.z], 0.013, M.rahmen); K.stab(g, [x * 0.5, HB.y, HB.z], [x, FA.y, FA.z], 0.018, M.rahmen)
    }
    K.kasten(g, [0, 0.885, -0.25], [0.15, 0.05, 0.27], M.dunkel, rund: 0.024)
    K.stab(g, [-0.2, 0.9, 0.44], [0.2, 0.9, 0.44], 0.018, M.dunkel)
    for x in [Float(-0.2), 0.2] { K.stab(g, [x, 0.9, 0.44], [x, 0.885, 0.55], 0.019, M.dunkel); K.stab(g, [x, 0.885, 0.55], [x, 0.78, 0.53], 0.019, M.dunkel); K.ball(g, [x, 0.885, 0.55], F3(repeating: 0.021), M.dunkel) }
    K.stab(g, [0.05, BB.y, BB.z], [0.066, BB.y, BB.z], 0.1, M.metall)
    if let l = M.licht { K.ball(g, [0, 0.80, -0.33], F3(repeating: 0.034), l) }

    /* Oberkörper um die Hüfte: kleiner runder Leib, großer Kopf */
    ober.position = [0, 0.95, -0.2]; g.addChild(ober)
    let rumpf = K.ball(ober, [0, 0.16, 0.10], [0.205, 0.285, 0.185], M.trikot); rumpf.orientation = simd_quatf(angle: 0.72, axis: [1, 0, 0])
    K.ball(ober, [0, 0.0, -0.02], [0.2, 0.15, 0.19], M.hose)
    let band = K.ball(ober, [0, 0.13, 0.075], [0.209, 0.07, 0.196], M.schal); band.orientation = simd_quatf(angle: 0.72, axis: [1, 0, 0])
    K.ball(ober, [0, 0.335, 0.27], [0.135, 0.075, 0.13], M.schal)   // der Schal um den Hals
    kopf.position = [0, 0.42, 0.33]; ober.addChild(kopf)
    K.ball(kopf, [0, 0.12, 0.01], [0.235, 0.215, 0.215], M.fell)
    for x in [Float(-1), 1] {
      K.ball(kopf, [x * 0.112, 0.035, 0.085], [0.115, 0.09, 0.115], M.hell)
      K.ball(kopf, [x * 0.1, 0.125, 0.192], [0.03, 0.042, 0.022], M.auge); K.ball(kopf, [x * 0.1 + 0.009, 0.142, 0.211], F3(repeating: 0.0095), M.hell)
      /* Ohren stecken durch den Helm: außen Fell, Spitze dunkel, innen hell */
      let o = Entity(); o.position = [x * 0.135, 0.27, -0.01]; o.orientation = simd_quatf(angle: -x * 0.34, axis: [0, 0, 1])
      K.spitze(o, [0, 0.085, 0], r: 0.085, h: 0.23, tief: 0.05, M.fell); K.spitze(o, [0, 0.163, 0], r: 0.031, h: 0.084, tief: 0.02, M.dunkel); K.spitze(o, [0, 0.07, 0.022], r: 0.052, h: 0.15, tief: 0.034, M.hell)
      kopf.addChild(o); ohren.append(o)
    }
    K.ball(kopf, [0, 0.055, 0.2], [0.075, 0.058, 0.135], M.hell); K.ball(kopf, [0, 0.082, 0.19], [0.058, 0.05, 0.125], M.fell)
    K.ball(kopf, [0, 0.082, 0.325], [0.034, 0.028, 0.026], M.auge)
    /* Helm: flache Schale mit drei Rippen */
    let helm = Entity(); helm.position = [0, 0.195, -0.035]; helm.orientation = simd_quatf(angle: -0.16, axis: [1, 0, 0]); kopf.addChild(helm)
    K.ball(helm, .zero, [0.236, 0.16, 0.25], M.helm)
    for x in [Float(-0.095), 0, 0.095] { K.ball(helm, [x, 0.028 - abs(x) * 0.2, -0.012], [0.02, 0.148 - abs(x) * 0.25, 0.256 - abs(x) * 0.3], M.dunkel) }

    for x in [Float(-1), 1] {
      arme.append(Arm(x: x, o: K.stab(ober, .zero, [0, 1, 0], 0.06, M.trikot), u: K.stab(ober, .zero, [0, 1, 0], 0.047, M.fell), ell: K.ball(ober, .zero, F3(repeating: 0.058), M.trikot), hand: K.ball(ober, .zero, [0.058, 0.055, 0.065], M.dunkel)))
      K.ball(ober, [x * 0.15, 0.26, 0.22], F3(repeating: 0.075), M.trikot)
    }
    /* Beine und Kurbel, jedes Bild neu gestellt */
    for x in [Float(-1), 1] {
      beine.append(Bein(x: x, th: K.stab(g, .zero, [0, 1, 0], 0.085, M.hose), sh: K.stab(g, .zero, [0, 1, 0], 0.056, M.fell), cr: K.stab(g, .zero, [0, 1, 0], 0.016, M.metall),
                        knie: K.ball(g, .zero, F3(repeating: 0.07), M.fell), pd: K.kasten(g, .zero, [0.1, 0.024, 0.08], M.reifen), ft: K.kasten(g, .zero, [0.105, 0.085, 0.235], M.dunkel, rund: 0.04)))
    }
    /* Schwanz: dick und buschig, zur Spitze weiß. Schal: zwei Enden im Wind */
    schwanz.winkel = Array(repeating: [0, 0], count: 15); pelz = Schlauch(ringe: 16, spitzeAb: 12, [M.fell, M.hell]); if let p = pelz { g.addChild(p.koerper) }
    for i in 0..<5 { schal.glieder.append(K.kasten(g, .zero, [0.085 - Float(i) * 0.004, 0.02, 0.1], M.schal, rund: 0.008)); schal.winkel.append([0, 0]) }
    stelle(dt: 0, v: 0, cad: 0, grade: 0)
  }

  /* Glieder von a aus aneinanderhängen: jedes dreht sich dem vorigen nach. ziel = (seitlich, hoch) je Glied */
  private func haenge(_ k: inout Kette, _ a: F3, _ dt: Float, zieh: Float, _ ziel: (Int) -> SIMD2<Float>) {
    var p = a, w = SIMD2<Float>(0, 0)
    for i in k.winkel.indices {
      k.winkel[i] += (ziel(i) - k.winkel[i]) * min(1, dt * zieh / (1 + Float(i) * 0.12)); w = k.winkel[i]
      let r = F3(sin(w.x) * cos(w.y), sin(w.y), -cos(w.x) * cos(w.y))
      if k.glieder.isEmpty { pelz?.punkte[i] = p; p += r * k.laenge; if i == k.winkel.count - 1 { pelz?.punkte[i + 1] = p }; continue }
      let e = k.glieder[i]
      e.position = p + r * k.laenge * 0.5; e.orientation = simd_quatf(from: [0, 0, -1], to: r); p += r * k.laenge
    }
  }

  /* Ein Bild: Tempo in m/s, Trittfrequenz (nil = aus dem Tempo geschätzt), Steigung in %, blickt = wohin er schaut (−1 links … 1 rechts) */
  func stelle(dt: Float, v: Float, cad: Float?, grade: Float, blickt: Float = 0) {
    uhr += dt; dreh = (dreh + v * dt / 0.353).truncatingRemainder(dividingBy: 2 * .pi)
    for w in raeder { w.orientation = simd_quatf(angle: dreh, axis: [1, 0, 0]) }
    let rpm = cad ?? (v > 0.5 ? 60 + v * 3 : 0), tempo = min(1, v / 11), ruhe = 1 - min(1, v / 1.5)
    ph = (ph - dt * rpm / 60 * .pi * 2).truncatingRemainder(dividingBy: 2 * .pi)
    /* ab 7 % aus dem Sattel, weich hinein und heraus */
    steh += ((grade > 7 && rpm > 20 ? 1 : 0) - steh) * min(1, dt * 2.5)
    let kraft = min(1, rpm / 50), wieg = sin(ph) * (0.03 + steh * 0.06) * kraft, wipp = abs(cos(ph)) * 0.014 * kraft
    let atem = sin(uhr * 2.2) * 0.006 * ruhe
    let oP = F3(wieg * 0.7, 0.95 + steh * 0.05 + wipp + atem, -0.2 + steh * 0.13), oQ = simd_quatf(angle: steh * 0.12 + tempo * 0.1, axis: [1, 0, 0]) * simd_quatf(angle: wieg, axis: [0, 0, 1])
    ober.position = oP; ober.orientation = oQ
    /* Der Kopf bleibt ruhig, wenn der Leib wiegt, und dreht sich zu dem, was am Weg ist */
    blick += (blickt - blick) * min(1, dt * 4)
    kopf.orientation = simd_quatf(angle: -blick * 0.85, axis: [0, 1, 0]) * simd_quatf(angle: -wieg * 1.4 - blick * 0.08, axis: [0, 0, 1]) * simd_quatf(angle: -tempo * 0.06, axis: [1, 0, 0])
    let zielOhr = -tempo * 0.5 + sin(ph * 2) * 0.1 * kraft - steh * 0.1   // im Wind angelegt, sie federn mit dem Tritt
    ohr.y += ((zielOhr - ohr.x) * 160 - ohr.y * 12) * min(dt, 0.03); ohr.x += ohr.y * min(dt, 0.03)
    for (i, o) in ohren.enumerated() { let x: Float = i == 0 ? -1 : 1; o.orientation = simd_quatf(angle: ohr.x, axis: [1, 0, 0]) * simd_quatf(angle: -x * (0.34 + sin(uhr * 0.9 + x) * 0.03), axis: [0, 0, 1]) }
    for A in arme {
      let sh = F3(A.x * 0.16, 0.25, 0.23), ha = oQ.inverse.act(F3(A.x * 0.2, 0.925, 0.52) - oP)
      var el = sh + (ha - sh) * 0.5; el.x += A.x * 0.07; el.y -= 0.05 - steh * 0.03; el.z -= 0.02
      Koerper.lege(A.o, sh, el, 0.06); Koerper.lege(A.u, el, ha, 0.047); A.ell.position = el; A.hand.position = ha
    }
    for L in beine {
      let a = ph + (L.x > 0 ? 0 : .pi)
      let ped = F3(L.x * 0.125, BB.y + 0.15 * sin(a), BB.z + 0.15 * cos(a))
      Koerper.lege(L.cr, [L.x * 0.07, BB.y, BB.z], ped, 0.016); L.pd.position = ped
      var foot = F3(L.x * 0.125, ped.y + 0.055, ped.z + 0.03); L.ft.position = foot; L.ft.orientation = simd_quatf(angle: 0.25 + sin(a) * 0.2, axis: [1, 0, 0])
      let hip = F3(L.x * 0.105 + oP.x, oP.y - 0.02, oP.z + 0.02)
      foot.z -= 0.05
      let dy = foot.y - hip.y, dz = foot.z - hip.z, A: Float = 0.41, D = min(hypot(dy, dz), A * 1.98), k = D / 2, h = max(A * A - k * k, 0).squareRoot(), ny = dy / D, nz = dz / D
      let knee = F3(L.x * 0.135, hip.y + ny * k + h * nz, hip.z + nz * k - h * ny)
      Koerper.lege(L.th, hip, knee, 0.085); Koerper.lege(L.sh, knee, foot, 0.056); L.knie.position = knee
    }
    /* Schwanz: steht im Stand hoch und wedelt langsam, streckt sich mit dem Tempo und schwingt mit dem Tritt */
    let u = uhr, p = ph, s = schraeg
    haenge(&schwanz, oP + oQ.act([0, -0.02, -0.15]), dt, zieh: 9) { i in
      let f = Float(i) * 0.53
      return [sin(p + Float.pi / 2 - f * 0.42) * (0.10 + 0.045 * f) * kraft + sin(u * 2.4 - f * 0.4) * 0.09 * f * ruhe * 0.6 - s * 0.16 * f, 0.25 + (1.0 - tempo * 0.55) * sin(min(1, f / 3) * .pi * 0.5) - max(0, f - 3) * (0.16 + tempo * 0.16) + sin(u * 5 - f * 0.7) * 0.05 * tempo]
    }
    pelz?.lege()
    if let wurf {
      let zu = neig.orientation, gr = g.scale.x, M = { (p: F3) -> F3 in zu.act([-p.x * gr, p.y * gr, -p.z * gr]) }, O = { (p: F3) -> F3 in M(oP + oQ.act(p)) }; var l: [(F3, F3, Float)] = []
      for z in [Float(0.53), -0.5] { for i in 0..<9 { let a = Float(i) / 9 * 2 * .pi, b = Float(i + 1) / 9 * 2 * .pi; l.append((M([0, 0.353 + sin(a) * 0.315, z + cos(a) * 0.315]), M([0, 0.353 + sin(b) * 0.315, z + cos(b) * 0.315]), 0.05)) } }
      l += [(M(BB), M([0, 0.80, 0.34]), 0.04), (M(BB), M([0, 0.86, -0.23]), 0.035), (M([0, 0.74, -0.2]), M([0, 0.80, 0.34]), 0.035), (M([0, 0.353, 0.53]), M([0, 0.90, 0.42]), 0.035), (M(BB), M([0, 0.353, -0.5]), 0.03)]
      l += [(O([0, 0, -0.02]), O([0, 0.27, 0.2]), 0.24), (O([0, 0.52, 0.3]), O([0, 0.60, 0.33]), 0.29), (O([-0.13, 0.75, 0.3]), O([-0.2, 0.95, 0.24]), 0.05), (O([0.13, 0.75, 0.3]), O([0.2, 0.95, 0.24]), 0.05), (O([0, 0.48, 0.5]), O([0, 0.49, 0.64]), 0.08)]
      for A in arme { l.append((M(oP + oQ.act(A.ell.position)), M(oP + oQ.act(A.hand.position)), 0.075)); l.append((O([A.x * 0.16, 0.25, 0.23]), M(oP + oQ.act(A.ell.position)), 0.08)) }
      for L in beine { l.append((O([L.x * 0.105, -0.02, 0.02]), M(L.knie.position), 0.1)); l.append((M(L.knie.position), M(L.ft.position), 0.075)) }
      if let q = pelz { for i in stride(from: 0, to: q.punkte.count - 2, by: 2) { l.append((M(q.punkte[i]), M(q.punkte[i + 2]), 0.8 * q.dick[i + 1] * gr)) } }
      wurf.lege(l, sonne: wurzel.orientation.inverse.act(F3(Palette.sonne)))
    }
    haenge(&schal, oP + oQ.act([0.05, 0.34, 0.15]), dt, zieh: 14) { i in
      let f = Float(i)
      return [sin(u * (5 + tempo * 7) - f * 0.95) * (0.10 + 0.05 * f) * (0.25 + tempo) + 0.18 - s * 0.2, -1.25 + tempo * 1.55 + sin(u * (6 + tempo * 8) - f * 1.1) * 0.13 * (0.2 + tempo)]
    }
  }
  /* Schräglage in der Kurve (Bogenmaß, positiv = nach rechts in Fahrtrichtung) */
  func lege(schraeg w: Float) { schraeg = w; neig.orientation = simd_quatf(angle: -w, axis: [0, 0, 1]) }

  /* Der eigene Fahrer: Fuchs mit cremefarbenem Trikot, weinrotem Schal, bernsteinfarbenem Helm */
  static func ich() -> Figur {
    typealias K = Koerper
    return Figur(Figurfarben(fell: K.stoff(0xE2752F), hell: K.stoff(0xFFF1DE, glut: 0.28), dunkel: K.stoff(0x3A2233, glut: 0.1), trikot: K.stoff(0xF6ECDD, glut: 0.26), hose: K.stoff(0x5A3150), helm: K.stoff(0xF2B04E, rau: 0.3),
                             schal: K.stoff(0xB3304F, glut: 0.2), rahmen: K.stoff(0x2F7F86, rau: 0.3), metall: K.stoff(0xCFC4C8, rau: 0.35, metall: 0.4), reifen: K.stoff(0x231A2A, glut: 0.08, rau: 0.9), auge: K.stoff(0x1B0F18, glut: 0, rau: 0.15), licht: K.leucht(0xFF4A4A)), groesse: 1.3, schatten: true)
  }
  /* Der Rivale als Geist: eine Farbe, durchscheinend */
  static func geist() -> Figur {
    var m = Koerper.leucht(0xFFB8CC); m.blending = .transparent(opacity: .init(floatLiteral: 0.34))
    return Figur(Figurfarben(fell: m, hell: m, dunkel: m, trikot: m, hose: m, helm: m, schal: m, rahmen: m, metall: m, reifen: m, auge: m, licht: nil), groesse: 1.3)
  }
}
