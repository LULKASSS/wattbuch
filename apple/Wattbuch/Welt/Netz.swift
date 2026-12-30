/* Kleiner Netzbauer für alles, was sich der Straße anpasst (Tunnel, Brücken, Wimpel): runde Rohre, weiche Flächen. Gebaut
   wird neben der Oberfläche; erst `koerper` legt das Netz auf die Grafikkarte. Wie src/buehne/welt/netz.ts. */
import RealityKit
import Metal
import WattbuchKern

let HOCH = V3(0, 1, 0)
func normiert(_ a: V3) -> V3 { let l = simd_length(a); return l > 0 ? a / l : a }
/* s = Meter auf der Runde, q = Meter rechts der Mitte; dazu Richtung vor und rechts */
struct Ort: Sendable { var p: V3, t: V3, r: V3 }
extension Kurve {
  func ort(_ s: Double, _ q: Double = 0) -> Ort {
    let (i, f) = stelle(self, s), t = normiert(V3(mische(tx[i], tx[i + 1], f), 0, mische(tz[i], tz[i + 1], f))), r = V3(-t.z, 0, t.x)
    return Ort(p: V3(mische(x[i], x[i + 1], f), mische(y[i], y[i + 1], f), mische(z[i], z[i + 1], f)) + r * q, t: t, r: r)
  }
}

/* Ein Eckpunkt der Dinge: Ort, Richtung, dann Glut, Wind, Fach und die Farbe. Beim Gelände steht die Farbe im ersten Vierer */
struct Punkt: Sendable { var x: Float, y: Float, z: Float, nor: SIMD4<Int8>, mal: SIMD4<UInt8>, farbe: SIMD4<UInt8>
  init(_ p: V3, _ n: V3, mal: SIMD4<UInt8>, farbe: SIMD4<UInt8>) { x = Float(p.x); y = Float(p.y); z = Float(p.z); nor = SIMD4(Int8(n.x * 127), Int8(n.y * 127), Int8(n.z * 127), 0); self.mal = mal; self.farbe = farbe } }
/* Eckpunkt mit freiem Vierer in voller Genauigkeit (Straße, Wasser, Linie, Flecken) */
struct Bahnecke: Sendable { var x: Float, y: Float, z: Float, nx: Float, ny: Float, nz: Float, w: (Float, Float, Float, Float)
  init(_ p: V3, _ n: V3, _ a: Double, _ b: Double = 0, _ c: Double = 0, _ d: Double = 0) { x = Float(p.x); y = Float(p.y); z = Float(p.z); nx = Float(n.x); ny = Float(n.y); nz = Float(n.z); w = (Float(a), Float(b), Float(c), Float(d)) } }
func byte(_ c: V3) -> SIMD4<UInt8> { func b(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v * 255))) }; return SIMD4(b(c.x), b(c.y), b(c.z), 255) }

@MainActor func netzAus<E, I: FixedWidthInteger>(_ ecken: [E], _ idx: [I], rahmen: BoundingBox? = nil) -> MeshResource? {
  let fein = E.self == Punkt.self, a: [LowLevelMesh.Attribute] = fein
    ? [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .char4Normalized, offset: 12), .init(semantic: .uv2, format: .uchar4Normalized, offset: 16), .init(semantic: .uv3, format: .uchar4Normalized, offset: 20)]
    : [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12), .init(semantic: .uv2, format: .float4, offset: 24)]
  let je = MemoryLayout<E>.stride
  guard !idx.isEmpty, let m = try? LowLevelMesh(descriptor: .init(vertexCapacity: ecken.count, vertexAttributes: a, vertexLayouts: [.init(bufferIndex: 0, bufferStride: je)], indexCapacity: idx.count, indexType: I.bitWidth == 16 ? .uint16 : .uint32)) else { return nil }
  ecken.withUnsafeBytes { q in m.replaceUnsafeMutableBytes(bufferIndex: 0) { $0.copyMemory(from: q) } }
  idx.withUnsafeBytes { q in m.replaceUnsafeMutableIndices { $0.copyMemory(from: q) } }
  var b = rahmen ?? BoundingBox()
  if rahmen == nil { ecken.withUnsafeBytes { q in for i in 0..<ecken.count { let f = q.baseAddress!.advanced(by: i * je).assumingMemoryBound(to: Float.self), p = SIMD3<Float>(f[0], f[1], f[2]); b.min = simd_min(b.min, p); b.max = simd_max(b.max, p) } } }
  m.parts.replaceAll([.init(indexOffset: 0, indexCount: idx.count, topology: .triangle, materialIndex: 0, bounds: b)])
  return try? MeshResource(from: m)
}

struct Netz: Sendable {
  private(set) var ecken: [Punkt] = [], idx: [UInt32] = []
  var leer: Bool { idx.isEmpty }
  @discardableResult mutating func ecke(_ p: V3, _ n: V3, _ f: V3, _ g: Double = 0) -> UInt32 { ecken.append(Punkt(p, n, mal: SIMD4(UInt8(g * 255), 0, 0, 0), farbe: byte(f))); return UInt32(ecken.count - 1) }
  /* Fläche aus Reihen von Punkten mit weichen Normalen; nach = zeigt sie nach außen? (Stelle → Richtung) */
  mutating func gitter(_ z: [[V3]], _ f: (V3, V3, Int, Int) -> V3, nach: (V3) -> V3, glut: Double = 0) {
    let R = z.count, S = z[0].count, ab = UInt32(ecken.count); var sinn = 0.0, n = z
    for i in 0..<R { for j in 0..<S { n[i][j] = normiert(simd_cross(z[min(R - 1, i + 1)][j] - z[max(0, i - 1)][j], z[i][min(S - 1, j + 1)] - z[i][max(0, j - 1)])); sinn += simd_dot(n[i][j], nach(z[i][j])) } }
    let v = sinn >= 0 ? 1.0 : -1
    for i in 0..<R { for j in 0..<S { let m = n[i][j] * v; ecke(z[i][j], m, f(z[i][j], m, i, j), glut) } }
    for i in 0..<(R - 1) { for j in 0..<(S - 1) { let a = ab + UInt32(i * S + j), b = a + 1, c = a + UInt32(S) + 1, d = a + UInt32(S); idx += v > 0 ? [a, d, b, b, d, c] : [a, b, d, b, c, d] } }
  }
  /* Rohr entlang von Punkten, Enden zu */
  mutating func rohr(_ p: [V3], _ r: Double, _ f: (Int) -> V3, _ n: Int = 10, glut: Double = 0) {
    let ab = UInt32(ecken.count), L = p.count - 1, d0 = p[1] - p[0]; var q = simd_cross(normiert(d0), abs(d0.y) < 0.9 * simd_length(d0) ? HOCH : V3(1, 0, 0))
    func ring(_ i: Int, _ m: V3, _ rr: Double, _ t: V3, _ kappe: Double, _ s: inout Netz) {
      q = normiert(q - t * simd_dot(q, t)); let b = simd_cross(t, q), c = f(i)
      for j in 0..<n { let w = 2 * Double.pi * Double(j) / Double(n), a = q * cos(w) + b * sin(w); s.ecke(m + a * rr, kappe != 0 ? normiert(a + t * kappe) : a, c, glut) }
    }
    func dir(_ i: Int) -> V3 { normiert(p[min(L, i + 1)] - p[max(0, i - 1)]) }
    ring(0, p[0] - dir(0) * r * 0.35, r * 0.55, dir(0), -1.6, &self); for i in 0...L { ring(i, p[i], r, dir(i), 0, &self) }; ring(L, p[L] + dir(L) * r * 0.35, r * 0.55, dir(L), 1.6, &self)
    let N = UInt32(n)
    for i in 0..<UInt32(L + 2) { for j in 0..<N { let a = ab + i * N + j, b = ab + i * N + (j + 1) % N; idx += [a, b, b + N, a, b + N, a + N] } }
    for j in 1..<(N - 1) { let e = ab + UInt32(L + 2) * N; idx += [ab, ab + j + 1, ab + j, e, e + j, e + j + 1] }
  }
  mutating func rohr(_ p: [V3], _ r: Double, _ f: V3, _ n: Int = 10, glut: Double = 0) { rohr(p, r, { _ in f }, n, glut: glut) }
  /* Pfeiler mit runden Kanten: Mitte m, halbe Breite a entlang r und b entlang t, von y0 bis y1 */
  mutating func pfeiler(_ m: V3, _ r: V3, _ a: Double, _ t: V3, _ b: Double, _ y0: Double, _ y1: Double, _ f: V3) {
    func reihe(_ y: Double, _ k: Double) -> [V3] { (0...16).map { j in let w = 2 * Double.pi * Double(j) / 16, c = cos(w), s = sin(w), u = (c < 0 ? -1 : 1) * pow(abs(c), 0.38) * a * k, v = (s < 0 ? -1 : 1) * pow(abs(s), 0.38) * b * k; return V3(m.x + r.x * u + t.x * v, y, m.z + r.z * u + t.z * v) } }
    gitter([reihe(y0, 1.12), reihe(y0 + (y1 - y0) * 0.4, 1.02), reihe(y1, 1)], { _, _, i, _ in f * (i == 0 ? 0.84 : 1) }, nach: { V3($0.x - m.x, 0, $0.z - m.z) })
  }
  /* Dreieck, von beiden Seiten zu sehen */
  mutating func wimpel(_ a: V3, _ b: V3, _ c: V3, _ f: V3) { let n = normiert(simd_cross(b - a, c - a)); idx += [ecke(a, n, f), ecke(b, n, f), ecke(c, n, f)]; idx += [ecke(a, -n, f), ecke(c, -n, f), ecke(b, -n, f)] }
}
