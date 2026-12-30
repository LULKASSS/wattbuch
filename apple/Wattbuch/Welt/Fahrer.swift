/* Der Fahrer: ein Fuchs auf dem Rennrad, rund und freundlich wie eine Spielzeugfigur (Wunsch von Lukas, 30.12.2026; Entwurf
   aus Higgsfield, gebaut in Blender mit scripts/fuchs.py, liegt als Fuchs.usdz bei). Das Modell bringt Haut und Gelenke mit,
   bewegt wird es hier: Die Beine treten mit der echten Trittfrequenz, die Räder drehen mit dem Tempo, der Oberkörper wiegt
   mit, am steilen Berg geht er aus dem Sattel. Schwanz, Ohren und Schal hängen an Federn und reagieren auf Tempo, Kurve und
   Tritt. Der Geist nutzt dieselbe Figur, durchscheinend. Licht und Glanz rechnet derselbe Stoff wie in der Mac-App (`Stoffe.figur`). */
import RealityKit
import Metal
import simd

typealias F3 = SIMD3<Float>

/* Der Schatten der Figur auf der Straße, selbst gerechnet: Jedes Teil ist eine Kapsel, ihr Umriss wird entlang der Sonne
   auf den Boden gelegt. Alles in einem Netz, jedes Stück eine Spur tiefer als das vorige: So deckt sich nichts doppelt. */
@MainActor final class Schattenwurf {
  static let ecken = 14, platz = 64
  let koerper = ModelEntity(); private let netz: LowLevelMesh
  init?(_ stoff: ShaderGraphMaterial) {
    let E = Schattenwurf.ecken, n = Schattenwurf.platz
    guard let netz = try? LowLevelMesh(descriptor: .init(vertexCapacity: n * E, vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0)], vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<F3>.stride)], indexCapacity: n * (E - 2) * 3, indexType: .uint32)) else { return nil }
    self.netz = netz
    netz.withUnsafeMutableIndices { b in let p = b.bindMemory(to: UInt32.self); var o = 0; for i in 0..<n { for j in 1..<(E - 1) { for x in [0, j + 1, j] { p[o] = UInt32(i * E + x); o += 1 } } } }
    netz.parts.replaceAll([.init(indexOffset: 0, indexCount: n * (E - 2) * 3, materialIndex: 0, bounds: BoundingBox(min: [-9, -1, -9], max: [9, 1, 9]))])
    guard let r = try? MeshResource(from: netz) else { return nil }
    koerper.model = ModelComponent(mesh: r, materials: [stoff])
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

/* Maße der Figur in der Ruhelage, in Metern: x zur Seite, y hoch, z nach vorn. Dieselben Zahlen stehen in
   scripts/fuchs.py (dort wird sie gebaut); wer eine ändert, ändert beide. */
enum Fuchsmass {
  static let tretlager = F3(0, 0.30, -0.05), kurbel: Float = 0.15, vorn = F3(0, 0.353, 0.53), hinten = F3(0, 0.353, -0.50)
  static let huefte = F3(0, 1.02, -0.23), hals = F3(0, 1.44, 0.12), schulter = F3(0.175, 1.335, 0.10), hand = F3(0.2, 1.07, 0.50), oberarm: Float = 0.265, unterarm: Float = 0.265
  static let bein = F3(0.10, 0.99, -0.20), schenkel: Float = 0.40, wade: Float = 0.40, knoechel = F3(0, 0.10, -0.045), kopfmass: Float = 1.08
  static let ohr = hals + (F3(0.165, 1.885, 0.10) - hals) * kopfmass
  static let schwanz = F3(0, 1.03, -0.36), schwanzglied: Float = 0.08, fahne = F3(0.05, 1.44, 0), fahnenglied: Float = 0.09
  static let kniepol = F3(0.10, 0.25, 1), ellpol = F3(0.75, -0.75, -0.25)
  static func seite(_ v: F3, _ s: Float) -> F3 { [v.x * s, v.y, v.z] }
  /* Zwei Glieder von a nach b: Das Gelenk dazwischen weicht zum Pol aus */
  static func beuge(_ a: F3, _ b: F3, _ la: Float, _ lb: Float, _ pol: F3) -> F3 {
    let d = b - a, D = min(simd_length(d), (la + lb) * 0.995), n = simd_normalize(d), k = (D * D + la * la - lb * lb) / (2 * D)
    return a + n * k + simd_normalize(pol - n * simd_dot(pol, n)) * max(la * la - k * k, 0).squareRoot()
  }
  static func pedal(_ s: Float, _ a: Float) -> F3 { [s * 0.125, tretlager.y + kurbel * sin(a), tretlager.z + kurbel * cos(a)] }
}

@MainActor final class Figur {
  /* Reihenfolge der Gelenke wie in scripts/fuchs.py */
  private static let namen = ["leib", "kopf"] + ["ohr", "oarm", "uarm", "hand", "obein", "ubein", "fuss"].flatMap { [$0 + "L", $0 + "R"] } + (0..<10).map { "schwanz\($0)" } + (0..<5).map { "fahne\($0)" }
  private static let LEIB = 0, KOPF = 1, OHR = 2, OARM = 4, UARM = 6, HAND = 8, OBEIN = 10, UBEIN = 12, FUSS = 14, SCHWANZ = 16, FAHNE = 26
  private static var vorlage: Entity?

  let wurzel = Entity()                 // steht auf der Straße, Blick nach −z
  private let neig = Entity()           // legt sich in die Kurve
  private let g = Entity()              // die Figur selbst, gebaut mit Blick nach +z
  private let geist: Bool
  private var leib: ModelEntity?, platz: [Int] = [], lage: [Transform]
  private var raeder: [Entity] = [], pedale: [Entity] = [], kurbel: Entity?
  /* Richtungen der Glieder in der Ruhelage: Aus ihnen ergibt sich, wie weit sich ein Gelenk gedreht hat */
  private let ruhe: [(arm: (F3, F3), bein: (F3, F3))]
  /* Kette aus Gliedern, die einander folgen: Schwanz und Schal */
  private struct Kette { let ab: Int, laenge: Float; var winkel: [SIMD2<Float>] }
  private var schwanz = Kette(ab: Figur.SCHWANZ, laenge: Fuchsmass.schwanzglied, winkel: Array(repeating: [0, 0], count: 10)), schal = Kette(ab: Figur.FAHNE, laenge: Fuchsmass.fahnenglied, winkel: Array(repeating: [0, 0], count: 5))
  private var ph: Float = 0, steh: Float = 0, dreh: Float = 0, uhr: Float = 0, schraeg: Float = 0, blick: Float = 0, ohr = SIMD2<Float>(0, 0)
  private(set) var wurf: Schattenwurf?
  var da: Bool { leib != nil }

  /* geist = der Rivale: eine Farbe, durchscheinend, ohne Schatten */
  init(geist: Bool, groesse: Float = 1.12) {
    self.geist = geist; lage = Array(repeating: Transform(), count: Figur.namen.count)
    ruhe = [Float(1), -1].map { s in
      let sh = Fuchsmass.seite(Fuchsmass.schulter, s), ha = Fuchsmass.seite(Fuchsmass.hand, s), e = Fuchsmass.beuge(sh, ha, Fuchsmass.oberarm, Fuchsmass.unterarm, Fuchsmass.seite(Fuchsmass.ellpol, s))
      let h = Fuchsmass.seite(Fuchsmass.bein, s), f = Fuchsmass.pedal(s, 0) + Fuchsmass.knoechel, k = Fuchsmass.beuge(h, f, Fuchsmass.schenkel, Fuchsmass.wade, Fuchsmass.seite(Fuchsmass.kniepol, s))
      return ((simd_normalize(e - sh), simd_normalize(ha - e)), (simd_normalize(k - h), simd_normalize(f - k)))
    }
    wurzel.addChild(neig); neig.addChild(g)
    g.orientation = simd_quatf(angle: .pi, axis: [0, 1, 0]); g.scale = F3(repeating: groesse)
  }

  /* Das Modell aus der App holen, einmal für beide Figuren */
  static func lade() async {
    guard vorlage == nil else { return }
    do { vorlage = try await Entity(named: "Fuchs", in: nil) } catch { print("Fuchs fehlt:", error) }
  }
  func ziehAn(_ s: Stoffe) {
    guard leib == nil, let v = Figur.vorlage else { return }
    if !geist { wurf = Schattenwurf(s.wurf); if let w = wurf { wurzel.addChild(w.koerper) } }
    func hole(_ n: String) -> Entity? { guard let e = v.findEntity(named: n)?.clone(recursive: true) else { return nil }; e.transform = Transform(); male(e, licht: n == "Licht", s); g.addChild(e); return e }
    func mitGelenken(_ e: Entity) -> ModelEntity? { if let m = e as? ModelEntity, !m.jointNames.isEmpty { return m }; for c in e.children { if let m = mitGelenken(c) { return m } }; return nil }
    guard let e = hole("Leib"), let m = mitGelenken(e) else { print("Fuchs ohne Gelenke"); return }
    let hat = m.jointNames.map { $0.split(separator: "/").last.map(String.init) ?? $0 }; platz = hat.map { Figur.namen.firstIndex(of: $0) ?? -1 }; leib = m
    _ = hole("Rad"); if !geist { _ = hole("Licht") }
    for o in [Fuchsmass.vorn, Fuchsmass.hinten] { if let r = hole("Lauf") { r.position = o; raeder.append(r) } }
    kurbel = hole("Kurbel"); kurbel?.position = Fuchsmass.tretlager; for _ in 0..<2 { if let p = hole("Pedal") { pedale.append(p) } }
    stelle(dt: 0, v: 0, cad: 0, grade: 0)
  }
  private func male(_ e: Entity, licht: Bool, _ s: Stoffe) {
    if var m = e.components[ModelComponent.self] {
      m.materials = m.materials.map { alt in if licht { return s.dingstoff(.fest(0xFF4A4A), .ohne) }; guard let p = alt as? PhysicallyBasedMaterial, let f = p.baseColor.texture?.resource else { return alt }; return s.figurstoff(f, geist: geist) }
      e.components.set(m)
    }
    for c in e.children { male(c, licht: licht, s) }
  }

  /* Glieder von a aus aneinanderhängen: jedes dreht sich dem vorigen nach. ziel = (seitlich, hoch) je Glied */
  private func haenge(_ k: inout Kette, _ a: F3, _ dt: Float, zieh: Float, _ ziel: (Int) -> SIMD2<Float>) {
    var p = a
    for i in k.winkel.indices {
      k.winkel[i] += (ziel(i) - k.winkel[i]) * (dt == 0 ? 1 : min(1, dt * zieh / (1 + Float(i) * 0.12))); let w = k.winkel[i], r = F3(sin(w.x) * cos(w.y), sin(w.y), -cos(w.x) * cos(w.y))
      lage[k.ab + i] = Transform(rotation: simd_quatf(from: [0, 0, -1], to: r), translation: p); p += r * k.laenge
    }
  }

  /* Ein Bild: Tempo in m/s, Trittfrequenz (nil = aus dem Tempo geschätzt), Steigung in %, blickt = wohin er schaut (−1 links … 1 rechts) */
  func stelle(dt: Float, v: Float, cad: Float?, grade: Float, blickt: Float = 0) {
    guard let leib else { return }
    typealias M = Fuchsmass
    func quer(_ w: Float) -> simd_quatf { simd_quatf(angle: w, axis: [1, 0, 0]) }
    uhr += dt; dreh = (dreh + v * dt / 0.353).truncatingRemainder(dividingBy: 2 * .pi)
    for r in raeder { r.orientation = quer(dreh) }
    let rpm = cad ?? (v > 0.5 ? 60 + v * 3 : 0), tempo = min(1, v / 11), still = 1 - min(1, v / 1.5)
    ph = (ph - dt * rpm / 60 * .pi * 2).truncatingRemainder(dividingBy: 2 * .pi)
    /* ab 7 % aus dem Sattel, weich hinein und heraus */
    steh += ((grade > 7 && rpm > 20 ? 1 : 0) - steh) * min(1, dt * 2.5)
    let kraft = min(1, rpm / 50), wieg = sin(ph) * (0.03 + steh * 0.06) * kraft, wipp = abs(cos(ph)) * 0.012 * kraft, atem = sin(uhr * 2.2) * 0.006 * still
    let oP = M.huefte + F3(wieg * 0.7, steh * 0.05 + wipp + atem, steh * 0.13), oQ = quer(steh * 0.12 + tempo * 0.1) * simd_quatf(angle: wieg, axis: [0, 0, 1])
    func am(_ p: F3) -> F3 { oP + oQ.act(p - M.huefte) }   // Stelle am Leib
    lage[Figur.LEIB] = Transform(rotation: oQ, translation: oP)
    /* Der Kopf bleibt ruhig, wenn der Leib wiegt, und dreht sich zu dem, was am Weg ist */
    blick += (blickt - blick) * min(1, dt * 4)
    let kQ = oQ * simd_quatf(angle: -blick * 0.85, axis: [0, 1, 0]) * simd_quatf(angle: -wieg * 1.4 - blick * 0.08, axis: [0, 0, 1]) * quer(-tempo * 0.06 - steh * 0.10), kP = am(M.hals)
    lage[Figur.KOPF] = Transform(rotation: kQ, translation: kP)
    let zielOhr = -tempo * 0.32 + sin(ph * 2) * 0.07 * kraft - steh * 0.06   // im Wind angelegt, sie federn mit dem Tritt
    ohr.y += ((zielOhr - ohr.x) * 160 - ohr.y * 12) * min(dt, 0.03); ohr.x += ohr.y * min(dt, 0.03)
    kurbel?.orientation = quer(-ph)
    var ell: [F3] = [], knie: [F3] = [], fuss: [F3] = [], schulter: [F3] = [], ansatz: [F3] = []
    for (i, s) in [Float(1), -1].enumerated() {
      lage[Figur.OHR + i] = Transform(rotation: kQ * quer(ohr.x) * simd_quatf(angle: sin(uhr * 0.9 + s) * 0.03, axis: [0, 0, 1]), translation: kP + kQ.act(M.seite(M.ohr, s) - M.hals))
      let sh = am(M.seite(M.schulter, s)), ha = M.seite(M.hand, s), e = M.beuge(sh, ha, M.oberarm, M.unterarm, M.seite(M.ellpol, s))
      lage[Figur.OARM + i] = Transform(rotation: simd_quatf(from: ruhe[i].arm.0, to: simd_normalize(e - sh)), translation: sh); lage[Figur.UARM + i] = Transform(rotation: simd_quatf(from: ruhe[i].arm.1, to: simd_normalize(ha - e)), translation: e); lage[Figur.HAND + i] = Transform(translation: ha)
      let a = ph + (s > 0 ? 0 : .pi), ped = M.pedal(s, a), neigt = quer(0.10 + sin(a) * 0.2), h = am(M.seite(M.bein, s)), f = ped + neigt.act(M.knoechel), k = M.beuge(h, f, M.schenkel, M.wade, M.seite(M.kniepol, s))
      lage[Figur.OBEIN + i] = Transform(rotation: simd_quatf(from: ruhe[i].bein.0, to: simd_normalize(k - h)), translation: h); lage[Figur.UBEIN + i] = Transform(rotation: simd_quatf(from: ruhe[i].bein.1, to: simd_normalize(f - k)), translation: k); lage[Figur.FUSS + i] = Transform(rotation: neigt, translation: f)
      if i < pedale.count { pedale[i].transform = Transform(rotation: neigt, translation: ped) }
      ell.append(e); knie.append(k); fuss.append(f); schulter.append(sh); ansatz.append(h)
    }
    /* Schwanz: steht im Stand hoch und wedelt langsam, streckt sich mit dem Tempo und schwingt mit dem Tritt */
    let u = uhr, p = ph, s = schraeg
    haenge(&schwanz, am(M.schwanz), dt, zieh: 9) { i in
      let f = Float(i) * 0.8, seitlich = sin(p + Float.pi / 2 - f * 0.42) * (0.08 + 0.035 * f) * kraft + sin(u * 2.4 - f * 0.4) * 0.054 * f * still - s * 0.16 * f
      return [seitlich, 0.15 + (0.98 - tempo * 0.62) * sin(min(1, f / 3.6) * .pi * 0.5) - max(0, f - 4.2) * (0.10 + tempo * 0.06) + sin(u * 5 - f * 0.7) * 0.05 * tempo]
    }
    haenge(&schal, am(M.fahne), dt, zieh: 14) { i in
      let f = Float(i)
      return [sin(u * (5 + tempo * 7) - f * 0.95) * (0.10 + 0.05 * f) * (0.25 + tempo) + 0.18 - s * 0.2, -1.15 + tempo * 1.45 + sin(u * (6 + tempo * 8) - f * 1.1) * 0.13 * (0.2 + tempo)]
    }
    leib.jointTransforms = platz.map { $0 < 0 ? Transform() : lage[$0] }
    guard let wurf else { return }
    let zu = neig.orientation, gr = g.scale.x, B = { (p: F3) -> F3 in zu.act([-p.x * gr, p.y * gr, -p.z * gr]) }, K = { (p: F3) -> F3 in B(kP + kQ.act((p - M.hals) * M.kopfmass)) }; var l: [(F3, F3, Float)] = []
    for z in [M.vorn.z, M.hinten.z] { for i in 0..<9 { let a = Float(i) / 9 * 2 * .pi, b = Float(i + 1) / 9 * 2 * .pi; l.append((B([0, 0.353 + sin(a) * 0.315, z + cos(a) * 0.315]), B([0, 0.353 + sin(b) * 0.315, z + cos(b) * 0.315]), 0.05)) } }
    l += [(B(M.tretlager), B([0, 0.735, 0.378]), 0.045), (B(M.tretlager), B([0, 0.925, -0.243]), 0.035), (B([0, 0.80, -0.205]), B([0, 0.905, 0.335]), 0.035), (B(M.vorn), B([0, 0.985, 0.415]), 0.035), (B(M.tretlager), B(M.hinten), 0.03)]
    l += [(B(am([0, 1.06, -0.20])), B(am([0, 1.33, 0.02])), 0.235), (K([0, 1.67, 0.16]), K([0, 1.74, 0.15]), 0.36), (K([0.18, 1.90, 0.10]), K([0.24, 2.10, 0.06]), 0.09), (K([-0.18, 1.90, 0.10]), K([-0.24, 2.10, 0.06]), 0.09), (K([0, 1.61, 0.40]), K([0, 1.62, 0.52]), 0.09)]
    for i in 0..<2 {
      l += [(B(schulter[i]), B(ell[i]), 0.095), (B(ell[i]), B(M.seite(M.hand, i == 0 ? 1 : -1)), 0.07), (B(ansatz[i]), B(knie[i]), 0.12), (B(knie[i]), B(fuss[i]), 0.08), (B(fuss[i] + [0, -0.05, -0.05]), B(fuss[i] + [0, -0.06, 0.13]), 0.055)]
    }
    let dick: [Float] = [0.08, 0.14, 0.16, 0.13, 0.05]
    for i in 0..<5 { let a = lage[Figur.SCHWANZ + i * 2], b = a.translation + a.rotation.act([0, 0, -2 * M.schwanzglied]); l.append((B(a.translation), B(b), dick[i] * gr)) }
    wurf.lege(l, sonne: wurzel.orientation.inverse.act(F3(SONNE)))
  }
  /* Schräglage in der Kurve (Bogenmaß, positiv = nach rechts in Fahrtrichtung) */
  func lege(schraeg w: Float) { schraeg = w; neig.orientation = simd_quatf(angle: -w, axis: [0, 0, 1]) }
}
