/* Die Welt hinter Lobby und Fahrt (Wunsch von Lukas, 23.12.2026: neu, wie ein kleines Spiel). `WeltBau.swift` baut, was
   steht, `WeltLeben.swift` bewegt Tiere, Zug und Teilchen, `Fahrer.swift` ist der Fuchs. Hier: Kamera, Licht und Ablauf.
   In der Lobby steht der Fuchs am Start, beim Countdown schwenkt die Kamera hinter ihn, in der Fahrt folgt sie ihm.
   Während der Fahrt wandert das Licht vom goldenen Tag über den Abend in die Nacht und zurück. */
import SwiftUI
import RealityKit
import Metal
import WattbuchKern

/* Tageslicht: 0 Tag, 1 Abend, 2 Nacht, dazwischen gemischt */
struct Tageslicht {
  var ton: V3, abend: Double, nacht: Double
  /* t = Sekunden der Fahrt; ein ganzer Tag dauert 44 Minuten */
  static func nach(_ t: Double) -> Tageslicht {
    let u = (t / 2640).truncatingRemainder(dividingBy: 1), abend = weich(0.12, 0.34, u) * (1 - weich(0.90, 1, u)), nacht = weich(0.42, 0.56, u) * (1 - weich(0.74, 0.88, u))
    return Tageslicht(ton: mische(mische(V3(1, 1, 1), V3(0.96, 0.70, 0.68), abend), V3(0.33, 0.36, 0.66), nacht), abend: abend, nacht: nacht)
  }
}

@MainActor final class Weltszene {
  let wurzel = Entity()
  private struct Teil { let fest: ModelEntity?, licht: ModelEntity?, schatten: ModelEntity?; let ort: V3, weit: Double }
  private let land = Entity(), himmel = Entity(), kamera = PerspectiveCamera(), sonne = DirectionalLight(), fuell = DirectionalLight()
  private let ich = Figur.ich(), rivale = Figur.geist(), leben = Leben(), wind = Entity(), kegel = Entity()
  private var teile: [Teil] = [], weit: [ModelEntity] = [], wolken: ModelEntity?, abendHimmel: ModelEntity?, nachtHimmel: ModelEntity?, leucht: Entity?
  private var striche: [(ModelEntity, V3)] = [], windKraft = 0.0, gsVor: Double?, gv = 0.0
  private var k: Kurve?, tunnel: [Szene] = []
  var abo: EventSubscription?
  private var sturz = 0.0, fov = 40.0, roll = 0.0, schub = 0.0, sAnz = 0.0, uhr = 0.0, qVor = 0.0, neige = 0.0, dunkel = 0.0
  private var camP = V3(0, 100, 0), camL = V3.zero, oP = V3.zero, oL = V3.zero, tonIst = V3(-1, 0, 0), frisch = true
  private var vor = Phase.lobby
  private(set) var bereit = false
  private var sicht = 1.0, bilder = 0, zeit = 0.0, rund = false

  init() {
    for e in [land, himmel, kamera, ich.wurzel, rivale.wurzel, wind, leben.wurzel, sonne, fuell] as [Entity] { wurzel.addChild(e) }
    rivale.wurzel.isEnabled = false; ich.wurzel.isEnabled = false; baueBeiwerk()
  }
  /* Ort und Bildpunkt je Ecke ohne Umweg in den Speicher der Grafik: Über MeshDescriptor dauerte es um ein Vielfaches länger */
  private static func roh(_ n: Netz) -> MeshResource? {
    let e = n.pos.count, je = 20
    guard let m = try? LowLevelMesh(descriptor: .init(vertexCapacity: e, vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .uv0, format: .float2, offset: 12)], vertexLayouts: [.init(bufferIndex: 0, bufferStride: je)], indexCapacity: e, indexType: .uint32)) else { return nil }
    var lo = n.pos[0], hi = lo; let b = Float(Netz.breite), h = Float(n.hoehe)
    m.withUnsafeMutableBytes(bufferIndex: 0) { q in let f = q.bindMemory(to: Float.self)
      for i in 0..<e { let p = n.pos[i], t = i / 3; lo = simd_min(lo, p); hi = simd_max(hi, p); f[i * 5] = p.x; f[i * 5 + 1] = p.y; f[i * 5 + 2] = p.z; f[i * 5 + 3] = (Float(t % Netz.breite) + 0.5) / b; f[i * 5 + 4] = 1 - (Float(t / Netz.breite) + 0.5) / h } }
    m.withUnsafeMutableIndices { q in let f = q.bindMemory(to: UInt32.self); for i in 0..<e { f[i] = UInt32(i) } }
    m.parts.replaceAll([.init(indexOffset: 0, indexCount: e, materialIndex: 0, bounds: BoundingBox(min: lo, max: hi))])
    return try? MeshResource(from: m)
  }
  private static func koerper(_ n: Netz, obenauf: Bool = false, schatten: Bool = false) async -> ModelEntity? {
    guard n.anzahl > 0 else { return nil }
    var m = UnlitMaterial(applyPostProcessToneMap: false)
    if schatten { m.color = .init(tint: Koerper.ton(0x2A1430)); m.blending = .transparent(opacity: .init(floatLiteral: 0.46)); m.writesDepth = false }
    else {
      guard let bild = n.bild, let tex = try? await TextureResource(image: bild, options: .init(semantic: .color, mipmapsMode: .none)) else { return nil }
      m.color = .init(tint: .white, texture: .init(tex, sampler: .init(MTLSamplerDescriptor.punkt)))
    }
    guard let netz = roh(n) else { return nil }
    if obenauf { m.readsDepth = false; m.writesDepth = false }
    let e = ModelEntity(mesh: netz, materials: [m])
    if obenauf { e.components.set(ModelSortGroupComponent(group: ModelSortGroup(depthPass: nil), order: 10)) }
    return e
  }
  private static func kuppeln() async -> [ModelEntity] {
    let t = await Task.detached { baueHimmel() }.value; var out: [ModelEntity] = []
    var d = MeshDescriptor(); d.positions = MeshBuffers.Positions(t.pos); d.textureCoordinates = MeshBuffers.TextureCoordinates(t.uv); d.primitives = .triangles(t.idx)
    guard let netz = try? await MeshResource(from: [d]) else { return [] }
    for (i, px) in t.bilder.enumerated() {
      guard let bild = bildAus(px, t.b, t.h, weich: true), let tex = try? await TextureResource(image: bild, options: .init(semantic: .color, mipmapsMode: .none)) else { continue }
      var m = UnlitMaterial(applyPostProcessToneMap: false); m.color = .init(tint: .white, texture: .init(tex)); if i > 0 { m.blending = .transparent(opacity: .init(floatLiteral: 1)); m.writesDepth = false }
      let e = ModelEntity(mesh: netz, materials: [m]); e.scale = SIMD3<Float>(repeating: 1 - Float(i) * 0.02); out.append(e)
    }
    return out
  }
  /* Neue Runde: neben der Oberfläche bauen, dann in einem Zug tauschen */
  func lade(_ bahn: Bahn) async {
    let t = await Task.detached(priority: .userInitiated) { baueWelt(bahn) }.value
    if Task.isCancelled { return }
    sicht = 1; bilder = 0; zeit = 0
    var neu: [Teil] = [], fern: [ModelEntity] = []
    for s in t.stuecke {
      neu.append(Teil(fest: await Weltszene.koerper(s.fest), licht: await Weltszene.koerper(s.licht), schatten: await Weltszene.koerper(s.schatten, schatten: true), ort: s.ort, weit: s.weit))
      if Task.isCancelled { return }
    }
    for n in t.weit { if let e = await Weltszene.koerper(n) { fern.append(e) } }
    let w = await Weltszene.koerper(t.wolken), h = himmel.children.isEmpty ? await Weltszene.kuppeln() : []
    if Task.isCancelled { return }
    land.children.forEach { $0.removeFromParent() }
    for e in fern { land.addChild(e) }; for s in neu { for e in [s.fest, s.licht, s.schatten].compactMap({ $0 }) { land.addChild(e) } }
    teile = neu; weit = fern; wolken?.removeFromParent(); wolken = w; if let w { himmel.addChild(w) }
    if h.count == 3 { for e in h { himmel.addChild(e) }; abendHimmel = h[1]; nachtHimmel = h[2] }
    k = t.k; tunnel = t.szenen.filter { $0.art == .tunnel }; leben.lade(t, tore: weltTore(bahn, t.k)); tonIst = V3(-1, 0, 0); frisch = true; bereit = true
  }

  private func wo(_ s: Double) -> Double { let k = k!; return rund && k.len > 0 ? s.truncatingRemainder(dividingBy: k.len) : min(max(s, 0), k.len) }
  private func an(_ s: Double, _ q: Double = 0) -> V3 { k!.ort(wo(s), q).p }
  private func tangente(_ s0: Double) -> V3 { let s = wo(s0), k = k!, (i, _) = stelle(k, s), o = k.ort(s); return simd_normalize(o.t + V3(0, (k.y[i + 1] - k.y[i]) / k.ds, 0)) }
  private func kruemmung(_ s: Double) -> Double { let k = k!, (i, f) = stelle(k, wo(s)); return mische(k.c[i], k.c[i + 1], f) }
  private func spur(_ s: Double) -> Double { 2.1 - leben.schlenker(wo(s)) }

  /* Lobby: um den Fuchs herum, langsam hin und her, links bleibt Platz für die Schrift */
  private func held() -> (V3, V3) {
    let f = an(START, 2.1), t = k!.ort(START).t, r = V3(-t.z, 0, t.x), w = 0.62 + sin(uhr * 0.11) * 0.34, d = 6.3 + sin(uhr * 0.07) * 0.5
    return (f + t * (cos(w) * d) - r * (sin(w) * d) + V3(0, 1.25 + sin(uhr * 0.09) * 0.25, 0), f + V3(0, 0.86, 0))
  }
  private func verfolger(_ s: Double) -> (V3, V3) {
    let t = tangente(s), q = mische(0.75, spur(s), 0.35), v = V3(t.x, 0, t.z), hinten = s > 6 ? an(s - 5.6, q) : an(0, q) + v * (s - 5.6) + V3(0, t.y * (s - 5.6), 0)
    var p = hinten; p.y = max(p.y, an(s).y - 5.6 * max(0, t.y)) + 2.45
    let s2 = rund ? s + 17 : min(s + 17, k!.len); var l = an(s2, 0.9); let y0 = an(s).y; l.y -= 0.2 + (l.y - y0) * 0.55
    if s2 - s < 17 { l += v * (17 - (s2 - s)) }
    return (p, l)
  }
  private static let startplatz = 0.0
  private var START: Double { Weltszene.startplatz }

  /* Ein Bild: dt in Sekunden, z = Zustand der Fahrt */
  func bild(dt: Double, z: Zustand) {
    guard let k, bereit else { return }
    uhr += dt; rund = z.frei
    if dt > 0.5 { bilder = 0; zeit = 0 } else { bilder += 1; zeit += dt }   // eine Lücke (App im Hintergrund) zählt nicht
    if zeit >= 5 {   // kommt das Gerät nicht mit, reicht die Sicht weniger weit (in Stufen, bis es wieder läuft)
      let je = Double(bilder) / zeit; bilder = 0; zeit = 0; if je < 45 && z.phase == .ride { sicht = max(0.3, sicht * 0.7) }
      #if DEBUG
      print("Welt:", Int(je.rounded()), "Bilder/s, Sicht", sicht)
      #endif
    }
    func nach(_ r: Double) -> Double { 1 - exp(-dt * r) }
    if z.phase == .count && vor != .count { sturz = 0; oP = camP; oL = camL }
    if z.phase == .lobby && vor != .lobby { sAnz = 0; frisch = true; leben.raeume() }
    vor = z.phase
    let faehrt = z.phase == .ride && !z.pause
    var zielSchub = 0.0, zielFov = 40.0, zielRoll = 0.0
    if z.phase == .lobby {
      let (p, l) = held(); if frisch { camP = p; camL = l; frisch = false } else { camP += (p - camP) * nach(2.5); camL += (l - camL) * nach(2.5) }; zielSchub = 0.30
    } else if z.phase == .count {
      /* um den Fuchs herum nach hinten, nicht durch ihn hindurch */
      sturz = min(1, sturz + dt / 3); let e = weich(0, 1, sturz), (p, l) = verfolger(START), m = an(START, 2.1), a0 = atan2(oP.z - m.z, oP.x - m.x); var a1 = atan2(p.z - m.z, p.x - m.x); let r = V3(-k.ort(START).t.z, 0, k.ort(START).t.x), aussen = atan2(-r.z, -r.x)
      func naeher(_ a: Double, _ b: Double) -> Double { b + ((a - b) / (2 * .pi)).rounded() * 2 * .pi }
      let am = naeher(a0, aussen); a1 = naeher(am, a1); let w = e < 0.5 ? mische(a0, am, e * 2) : mische(am, a1, e * 2 - 1), d = mische(hypot(oP.x - m.x, oP.z - m.z), hypot(p.x - m.x, p.z - m.z), e) + sin(e * .pi) * 1.6
      camP = V3(m.x + cos(w) * d, mische(oP.y, p.y, e) + sin(e * .pi) * 1.1, m.z + sin(w) * d); camL = mische(oL, l, weich(0.35, 1, sturz)); zielSchub = mische(0.30, 0.13, e); schub = zielSchub; zielFov = mische(40, 58, e); fov = zielFov
    } else {
      /* zwischen den Takten (zehn pro Sekunde) weiterrollen, damit die Fahrt nicht ruckelt */
      if faehrt { sAnz += z.v * dt; sAnz += (z.s - sAnz) * (abs(z.s - sAnz) > 60 ? 1 : nach(4)) } else { sAnz = z.s }
      let ss = rund ? max(sAnz, 0) : min(max(sAnz, 0), k.len), (p, l) = verfolger(ss), sprang = simd_distance(p, camP) > 60
      camP += (p - camP) * (sprang ? 1 : nach(8)); camL += (l - camL) * (sprang ? 1 : nach(9)); let ruettel = min(1, z.v / 12) * (z.pause ? 0 : 0.012); camP += V3(sin(uhr * 13), sin(uhr * 17 + 1), sin(uhr * 11 + 2)) * ruettel
      zielSchub = 0.13   // links unten stehen die Werte, der Fuchs fährt rechts daneben
      zielFov = 56 + min(12, max(0, z.v - 6)) * 1.5; zielRoll = min(0.16, max(-0.16, -kruemmung(ss + 6) * 16))
    }
    schub = mische(schub, zielSchub, nach(3)); fov = mische(fov, zielFov, nach(3)); roll = mische(roll, zielRoll, nach(2.5))
    var blick = camL
    if schub > 0.002 { let v = simd_normalize(camL - camP), rechts = simd_normalize(simd_cross(v, V3(0, 1, 0))); blick -= rechts * (simd_length(camL - camP) * schub) }
    kamera.look(at: SIMD3<Float>(blick), from: SIMD3<Float>(camP), relativeTo: nil)
    if abs(roll) > 0.001 { kamera.orientation *= simd_quatf(angle: Float(roll), axis: [0, 0, 1]) }
    kamera.camera.fieldOfViewInDegrees = Float(fov); kamera.camera.near = 0.4; kamera.camera.far = 14000
    himmel.position = SIMD3<Float>(camP); himmel.scale = SIMD3<Float>(repeating: 12500); wolken?.orientation = simd_quatf(angle: Float(uhr * 0.0022), axis: [0, 1, 0])

    /* Fahrer, Rivale */
    let s = z.phase == .lobby || z.phase == .count ? START : rund ? max(sAnz, 0) : min(max(sAnz, 0), k.len), so = wo(s), q = spur(s)
    ich.wurzel.isEnabled = true
    let lenkt = dt > 0 && faehrt ? (q - qVor) / dt : 0; qVor = q; neige = mische(neige, min(0.4, max(-0.4, kruemmung(s) * z.v * 1.6 + min(4, max(-4, lenkt)) * 0.10)), nach(7))
    setze(ich, s, q, dt, faehrt ? z.v : 0, z.phase == .ride && !z.pause ? z.cad : 0, z.grade, neige, z.phase == .lobby ? Float(sin(uhr * 0.4) * 0.7) : leben.blickt(so, rund))
    let geistDa = z.phase == .ride || z.phase == .done ? z.gs != nil : false; rivale.wurzel.isEnabled = geistDa
    if let gs = z.gs, geistDa {
      if let a = gsVor, faehrt, gs != a { gv = mische(gv, max(0, min(25, (gs - a) / 0.1)), 0.2) }   // Tempo des Rivalen aus seinem Weg je Takt
      gsVor = gs; let g = min(max(gs, 0), k.len); setze(rivale, g, 0.5 - leben.schlenker(g), faehrt ? dt : 0, gv, nil, 0, kruemmung(g) * gv * 1.6, 0)
    } else { gsVor = nil }

    /* Licht: Tönung über alles Feste, Himmel, Lichter der Figuren; im Tunnel wird es um den Fuchs dunkler */
    let l = Tageslicht.nach(z.phase == .lobby ? 420 : z.phase == .count ? mische(420, 120, weich(0, 1, sturz)) : 120 + z.t)
    dunkel = mische(dunkel, tunnel.contains { so > $0.s + 3 && so < $0.ende - 3 } ? 1 : 0, nach(5))
    toene(l)
    sonne.light.intensity = Float(mische(mische(5400, 4300, l.abend), 1100, l.nacht) * (1 - dunkel * 0.8)); fuell.light.intensity = Float(mische(1900, 2300, l.nacht) * (1 + dunkel * 0.5))
    let sf = mische(mische(V3(1, 0.86, 0.68), V3(1, 0.66, 0.46), l.abend), V3(0.62, 0.70, 1), l.nacht), ff = mische(V3(0.80, 0.70, 1), V3(1, 0.72, 0.46), dunkel)
    sonne.light.color = UIColor(red: sf.x, green: sf.y, blue: sf.z, alpha: 1); fuell.light.color = UIColor(red: ff.x, green: ff.y, blue: ff.z, alpha: 1)
    let vom = camP + V3(0, 3, 0) - blick; fuell.look(at: SIMD3<Float>(-vom), from: .zero, relativeTo: nil)   // hellt auf, was man vom Fuchs sieht
    ich.wurf?.koerper.components.set(OpacityComponent(opacity: Float((1 - l.nacht * 0.75) * (1 - dunkel))))
    let strahl = max(l.nacht, dunkel * 0.7); kegel.isEnabled = strahl > 0.02; if kegel.isEnabled { kegel.components.set(OpacityComponent(opacity: Float(strahl))) }
    for t in teile {
      let nah = simd_distance(t.ort, camP) - t.weit
      t.fest?.isEnabled = nah < 2400 * sicht; t.licht?.isEnabled = nah < 1500 * sicht; t.schatten?.isEnabled = nah < 380 * sicht
    }

    let gut = z.w != nil && z.ziel > 0 && abs(z.w! - z.ziel) <= z.ziel * 0.05
    if z.phase != .lobby { leben.bild(dt: dt, s: so, v: faehrt ? z.v : 0, rund: rund, faehrt: faehrt, ich: ich.wurzel.position, gut: gut, nacht: l.nacht) }

    /* Fahrtwind: helle Striche, die ab etwa 25 km/h an der Kamera vorbeiziehen */
    windKraft = mische(windKraft, faehrt ? min(0.32, max(0, (z.v - 7) / 14)) : 0, nach(3))
    wind.isEnabled = windKraft > 0.01
    if wind.isEnabled {
      wind.transform = kamera.transform; wind.components.set(OpacityComponent(opacity: Float(windKraft)))
      let L = 0.3 + z.v * 0.13, weg = z.v * dt * 2.6
      for i in striche.indices { striche[i].1.z += weg; if striche[i].1.z > 2 { striche[i].1.z -= 70 }; let q = striche[i].1; striche[i].0.position = SIMD3<Float>(Float(q.x), Float(q.y), Float(q.z - L / 2)); striche[i].0.scale = [1, 1, Float(L)] }
    }
  }
  private func toene(_ l: Tageslicht) {
    guard simd_distance(l.ton, tonIst) > 0.004 else { return }
    tonIst = l.ton; let c = UIColor(red: l.ton.x, green: l.ton.y, blue: l.ton.z, alpha: 1)
    func faerbe(_ e: ModelEntity?, _ c: UIColor) { if var m = e?.model?.materials.first as? UnlitMaterial { m.color.tint = c; e?.model?.materials = [m] } }
    for t in teile { faerbe(t.fest, c); t.schatten?.components.set(OpacityComponent(opacity: Float(1 - l.nacht * 0.75))) }
    for e in weit { faerbe(e, c) }; faerbe(wolken, c)
    for (e, a) in [(abendHimmel, l.abend), (nachtHimmel, l.nacht)] { e?.isEnabled = a > 0.003; e?.components.set(OpacityComponent(opacity: Float(a))) }
  }
  /* Figur auf die Straße stellen: s = Stelle, q = Meter rechts der Mitte */
  private func setze(_ f: Figur, _ s: Double, _ q: Double, _ dt: Double, _ v: Double, _ cad: Double?, _ grade: Double, _ neige: Double, _ blickt: Float) {
    let t = tangente(s), p = an(s, q) + V3(0, 0.12, 0), quer = (spur(s + 1) - spur(s - 1)) / 2, r = V3(-t.z, 0, t.x)
    f.wurzel.look(at: SIMD3<Float>(p + t + r * quer), from: SIMD3<Float>(p), relativeTo: nil)
    f.lege(schraeg: Float(neige)); f.stelle(dt: Float(dt), v: Float(v), cad: cad.map { Float($0) }, grade: Float(grade), blickt: blickt)
  }

  /* Was zum Fahrer gehört: zwei Lichter nur für die Figuren (alles andere trägt fertige Farben), sein Schatten, Lichtkegel, Fahrtwind */
  private func baueBeiwerk() {
    sonne.look(at: SIMD3<Float>(-Palette.sonne), from: .zero, relativeTo: nil); fuell.look(at: [-0.5, -0.7, -0.6], from: .zero, relativeTo: nil)
    /* weiches Oval als Bild: Farbe mal Deckkraft, zum Rand hin aus */
    func oval(_ f: V3, _ kraft: Double, _ hoch: Double) -> UnlitMaterial? {
      let b = 128, h = 256; var px = [UInt8](repeating: 0, count: b * h * 4)
      for y in 0..<h { for x in 0..<b {
        let u = (Double(x) + 0.5) / Double(b) * 2 - 1, v = (Double(y) + 0.5) / Double(h) * 2 - 1, a = pow(max(0, 1 - (u * u + v * v).squareRoot()), hoch) * kraft, i = (y * b + x) * 4
        px[i] = UInt8(255 * f.x * a); px[i + 1] = UInt8(255 * f.y * a); px[i + 2] = UInt8(255 * f.z * a); px[i + 3] = UInt8(255 * a)
      } }
      guard let bild = bildAus(px, b, h, weich: true, deckend: false), let tex = try? TextureResource(image: bild, options: .init(semantic: .color)) else { return nil }
      var m = UnlitMaterial(applyPostProcessToneMap: false); m.color = .init(tint: .white, texture: .init(tex)); m.blending = .transparent(opacity: .init(floatLiteral: 1)); m.writesDepth = false
      return m
    }
    if let m = oval(V3(1, 0.86, 0.62), 0.62, 2.0) { let fleck = ModelEntity(mesh: .generatePlane(width: 10, depth: 38), materials: [m]); fleck.position = [-0.8, 0.09, -16]; kegel.addChild(fleck); ich.wurzel.addChild(kegel) }
    if let m = oval(V3(0.10, 0.04, 0.12), 0.45, 1.0) { let schatten = ModelEntity(mesh: .generatePlane(width: 1.3, depth: 2.9), materials: [m]); schatten.position = [0, 0.06, 0]; ich.wurzel.addChild(schatten) }
    var hell = Koerper.leucht(0xFFF2DB); hell.blending = .transparent(opacity: .init(floatLiteral: 1))
    let strich = MeshResource.generateBox(size: [0.025, 0.025, 1]); var w = Wurf(4)
    for _ in 0..<44 { var x = (w.r() - 0.5) * 34; x += x < 0 ? -6 : 6; let e = ModelEntity(mesh: strich, materials: [hell]); wind.addChild(e); striche.append((e, V3(x, (w.r() - 0.25) * 14, -w.r() * 70))) }
    wind.isEnabled = false
  }
}
private extension MTLSamplerDescriptor { static var punkt: MTLSamplerDescriptor { let d = MTLSamplerDescriptor(); d.minFilter = .nearest; d.magFilter = .nearest; return d } }

/* Die Ansicht: liegt hinter allem und folgt dem Zustand der Fahrt */
struct Weltbild: View {
  @Environment(Modell.self) private var m
  @State private var szene = Weltszene()
  var body: some View {
    RealityView { inhalt in
      inhalt.camera = .virtual
      inhalt.add(szene.wurzel)
      szene.abo = inhalt.subscribe(to: SceneEvents.Update.self) { e in szene.bild(dt: e.deltaTime, z: m.z) }
    }
    .task(id: (m.bahn?.id ?? "") + (m.bahn?.rev == true ? "<" : ">")) { if let b = m.bahn { if szene.bereit { try? await Task.sleep(for: .milliseconds(220)) }; if !Task.isCancelled { await szene.lade(b) } } }   // beim schnellen Durchschalten nur die Runde bauen, auf der man stehen bleibt
    .allowsHitTesting(false)
  }
}
