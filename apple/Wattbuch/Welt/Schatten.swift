/* Schatten der Bäume, Häuser und Schilder: ein Bild von oben (320 m weit, wiederholt sich), in das jeder Schatten als weicher
   Fleck gemalt wird. Boden und Straße lesen es an ihrer Stelle. Neu gemalt wird nur alle paar Meter, neben der Oberfläche.
   Wie src/buehne/welt/schatten.ts. */
import RealityKit
import Metal
import WattbuchKern

private let N = 1024, M = 1024.0 / 320
struct Schattenbild: Sendable {
  private(set) var d = [UInt8](repeating: 0, count: N * N)
  private static let L = (SONNE.x * SONNE.x + SONNE.z * SONNE.z).squareRoot(), WX = -SONNE.x / L, WZ = -SONNE.z / L
  private mutating func punkt(_ a: Int, _ b: Int, _ k: Double) { let o = (b & (N - 1)) * N + (a & (N - 1)), w = UInt8(min(255, k * 255)); if w > d[o] { d[o] = w } }
  /* form(u, v): u entlang des Schattens, v quer, beide in Metern; gibt 0…1 */
  private mutating func male(_ x: Double, _ z: Double, _ von: Double, _ bis: Double, _ quer: Double, _ form: (Double, Double) -> Double) {
    let WX = Schattenbild.WX, WZ = Schattenbild.WZ, e = [(von, -quer), (von, quer), (bis, -quer), (bis, quer)].map { (x + WX * $0 - WZ * $1, z + WZ * $0 + WX * $1) }
    let x0 = Int((e.map(\.0).min()! * M).rounded(.down)), x1 = Int((e.map(\.0).max()! * M).rounded(.up)), z0 = Int((e.map(\.1).min()! * M).rounded(.down)), z1 = Int((e.map(\.1).max()! * M).rounded(.up))
    for b in z0...z1 { for a in x0...x1 { let dx = (Double(a) + 0.5) / M - x, dz = (Double(b) + 0.5) / M - z, k = form(dx * WX + dz * WZ, -dx * WZ + dz * WX); if k > 0 { punkt(a, b, k) } } }
  }
  /* hoch = Höhe des Dings, breit = halbe Breite */
  mutating func wirf(_ x: Double, _ z: Double, _ hoch: Double, _ breit: Double, _ art: Schattenart) {
    let l = hoch * JE_HOEHE, w = 0.45
    switch art {
    case .ohne: return
    case .krone: let m = l * 0.66, a = l * 0.33; male(x, z, -breit, l + 1, breit + 1) { u, v in max(1 - weich(0.62, 1.05, hypot((u - m) / a, v / breit)), u > 0 && u < m ? 1 - weich(0.12, 0.5, abs(v)) : 0, 0.7 * (1 - weich(0.1, 1, hypot(u, v) / breit))) }
    case .spitz: male(x, z, -breit, l + 1, breit + 1) { u, v in let b = breit * (1 - max(0, u - l * 0.12) / (l * 0.88)); return max(u > l * 0.08 && b > 0 ? 1 - weich(b * 0.55, b + 0.35, abs(v)) : 0, 0.7 * (1 - weich(0.1, 1, hypot(u, v) / breit))) }
    case .klotz: male(x, z, -breit - 2, l + 2, breit + 2) { u, v in (1 - weich(breit - w, breit + w * 2, abs(v))) * weich(-breit - 1.2, -breit, u) * (1 - weich(l - 1.5, l + 0.8, u)) }
    case .stab: male(x, z, -0.4, l + 0.4, breit + 0.5) { u, v in (1 - weich(breit * 0.4, breit + 0.25, abs(v))) * weich(-0.3, 0.1, u) * (1 - weich(l * 0.8, l, u)) * 0.8 }
    }
  }
  /* Rechteck entlang einer Richtung, z. B. die Straße im Tunnel */
  mutating func decke(_ q: Decke) {
    let r = hypot(q.lang, q.breit), x0 = Int(((q.x - r) * M).rounded(.down)), x1 = Int(((q.x + r) * M).rounded(.up)), z0 = Int(((q.z - r) * M).rounded(.down)), z1 = Int(((q.z + r) * M).rounded(.up))
    for b in z0...z1 { for a in x0...x1 { let dx = (Double(a) + 0.5) / M - q.x, dz = (Double(b) + 0.5) / M - q.z, k = (1 - weich(q.lang - 2, q.lang, abs(dx * q.tx + dz * q.tz))) * (1 - weich(q.breit - 1, q.breit, abs(-dx * q.tz + dz * q.tx))); if k > 0 { punkt(a, b, k) } } }
  }
}
struct Decke: Sendable { var x: Double, z: Double, tx: Double, tz: Double, lang: Double, breit: Double }

@MainActor final class Schattenkarte {
  let tafel: TextureResource; private let bild: LowLevelTexture, schlange: any MTLCommandQueue, puffer: [any MTLBuffer]; private var platz = 0
  init?() {
    guard let g = MTLCreateSystemDefaultDevice(), let s = g.makeCommandQueue(), let b = try? LowLevelTexture(descriptor: .init(textureType: .type2D, pixelFormat: .r8Unorm, width: N, height: N, mipmapLevelCount: 8, textureUsage: [.shaderRead, .shaderWrite, .renderTarget])), let t = try? TextureResource(from: b) else { return nil }
    bild = b; tafel = t; schlange = s; puffer = (0..<2).compactMap { _ in g.makeBuffer(length: N * N, options: .storageModeShared) }; if puffer.count < 2 { return nil }; setze(Schattenbild())
  }
  func setze(_ b: Schattenbild) {
    platz = 1 - platz; let p = puffer[platz]; b.d.withUnsafeBytes { p.contents().copyMemory(from: $0.baseAddress!, byteCount: N * N) }
    guard let c = schlange.makeCommandBuffer(), let e = c.makeBlitCommandEncoder() else { return }; let t = bild.replace(using: c)
    e.copy(from: p, sourceOffset: 0, sourceBytesPerRow: N, sourceBytesPerImage: N * N, sourceSize: MTLSize(width: N, height: N, depth: 1), to: t, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin()); e.generateMipmaps(for: t); e.endEncoding(); c.commit()
  }
}
