/* Schein und Sonnenstrahlen wie am Mac (src/buehne/welt/leuchten.ts), hier als Nachbearbeitung des fertigen Bildes. Was
   leuchtet, erkennt sie daran, dass es heller ist als `BAND`: Alles Matte bleibt darunter (`matt` und `leucht` in Stoffe.swift).
   Daraus wird ein kleines Bild, das in Stufen weicher wird (Schein) und von der Sonne weg verwischt (Strahlen: Was vor ihr
   steht, wirft einen Schatten hinein). Am Ende kommt beides weich dazu, und das Bild geht wieder auf volle Helligkeit.
   Der Shader steht als Text da und wird beim Start auf dem Gerät übersetzt, so braucht das Bauen kein Metal-Werkzeug. Bis er
   fertig ist, geht das Bild unverändert durch. Kosten: ein volles Bild, alles andere läuft in einem Viertel der Größe und kleiner. */
import RealityKit
@preconcurrency import Metal
import Synchronization

let BAND: Float = 0.90
private let STUFEN = 4

private let SHADER = """
#include <metal_stdlib>
using namespace metal;
struct A { float4 p [[position]]; float2 u; };
struct W { float2 punkt, sonne; float weit, k, schein, strahl; float3 farbe; };
constexpr sampler S(filter::linear, address::clamp_to_edge);
vertex A ecke(uint i [[vertex_id]]) { float2 q = float2(i == 1 ? 3 : -1, i == 2 ? 3 : -1); return { float4(q, 0, 1), float2(q.x, -q.y) * .5 + .5 }; }
static float2 eck(int i) { return float2(i & 1, i >> 1) * 2 - 1; }
// Vier Griffe decken jeden Bildpunkt ab: Kleine Lichter flackern nicht, wenn die Kamera fährt
fragment float4 raus(A a [[stage_in]], texture2d<float> b [[texture(0)]], constant W &w [[buffer(0)]]) {
  float3 s = 0; for (int i = 0; i < 4; i++) { float3 c = b.sample(S, a.u + w.punkt * eck(i)).rgb; float g = saturate((max(c.r, max(c.g, c.b)) - BAND - .008) / (.992 - BAND)); s += min(c / mix(BAND, 1., g), 1.) * g; }
  return float4(s * .25, 1); }
fragment float4 runter(A a [[stage_in]], texture2d<float> b [[texture(0)]], constant W &w [[buffer(0)]]) {
  float3 s = b.sample(S, a.u).rgb * 4; for (int i = 0; i < 4; i++) s += b.sample(S, a.u + w.punkt * eck(i)).rgb; return float4(s * .125, 1); }
fragment float4 hoch(A a [[stage_in]], texture2d<float> b [[texture(0)]], constant W &w [[buffer(0)]]) {
  float3 s = 0; for (int i = 0; i < 4; i++) { float2 q = eck(i); s += b.sample(S, a.u + w.punkt * q).rgb * 2; s += b.sample(S, a.u + w.punkt * (i < 2 ? float2(q.x * 2, 0) : float2(0, (i - 2.5) * 4))).rgb; } return float4(s / 12 * w.k, 1); }
// Verwischen zur Sonne hin, zweimal: erst fein, dann in großen Schritten, zusammen 64 Griffe weit
fragment float4 wisch(A a [[stage_in]], texture2d<float> b [[texture(0)]], constant W &w [[buffer(0)]]) {
  float2 d = (w.sonne - a.u) * w.weit; float3 s = 0; float n = 0; for (int i = 0; i < 8; i++) { float g = 1 - i * .07; s += b.sample(S, a.u + d * i).rgb * g; n += g; } return float4(s / n, 1); }
static float zuf(float2 p) { return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453); }
fragment float4 ende(A a [[stage_in]], texture2d<float> b [[texture(0)]], texture2d<float> schein [[texture(1)]], texture2d<float> strahlen [[texture(2)]], constant W &w [[buffer(0)]]) {
  float3 c = sqrt(min(b.read(uint2(a.p.xy)).rgb / BAND, 1)), l = schein.sample(S, a.u).rgb * w.schein;
  if (w.strahl > .001) l += w.farbe * dot(strahlen.sample(S, a.u).rgb, float3(.34)) * w.strahl;
  c = 1 - (1 - c) * exp(-l) + (zuf(a.p.xy) - .5) / 255; c = max(c, 0); return float4(c * c, 1); }
"""

/* Was die Welt je Bild dazu sagt (`Weltszene`); gezeichnet wird auf dem Faden von RealityKit */
struct Leuchtlage: Sendable { var strahlen = true, hell: Float = 1, da: Float = 0, sonne = SIMD2<Float>(0.5, 0.5), farbe = SIMD3<Float>(1, 0.8, 0.5) }

final class Leuchtwerk: Sendable {
  private struct Werte { var punkt = SIMD2<Float>.zero, sonne = SIMD2<Float>.zero, weit: Float = 0, k: Float = 1, schein: Float = 0, strahl: Float = 0, farbe = SIMD3<Float>.zero }
  private struct Zuege { var raus, runter, hoch, wisch: any MTLRenderPipelineState; var ende: any MTLRenderPipelineState, format: MTLPixelFormat }
  private struct Bilder { var klein: [any MTLTexture], strahl: [any MTLTexture], b: Int, h: Int }
  private struct Stand { var lage = Leuchtlage(), zuege: Zuege?, bilder: Bilder?, baut = false, ziel = Leuchtwerk.ZIEL }
  private let stand = Mutex(Stand())
  var lage: Leuchtlage { get { stand.withLock { $0.lage } } set { stand.withLock { $0.lage = newValue } } }
  /* So liefert RealityKit das Bild: am Apple TV mit 10 Bit je Farbe (der Simulator kann das nicht und stürzt damit ab).
     Kommt es anders, wird dafür noch einmal übersetzt */
  #if os(tvOS) && !targetEnvironment(simulator)
  private static let ZIEL = MTLPixelFormat.bgra10_xr_srgb
  #else
  private static let ZIEL = MTLPixelFormat.bgra8Unorm_srgb
  #endif
  /* Sind die Shader übersetzt? Erst dann dürfen die Stoffe Matt und Leuchtend trennen */
  var bereit: Bool { stand.withLock { $0.zuege?.format == $0.ziel } }

  /* Nebenher übersetzen; ruft man es für ein anderes Zielformat noch einmal, wird neu gebaut */
  func bereite(_ g: any MTLDevice, _ format: MTLPixelFormat = ZIEL) {
    guard stand.withLock({ s in s.ziel = format; if s.baut || s.zuege?.format == format { return false }; s.baut = true; return true }) else { return }
    Task.detached(priority: .userInitiated) { [self] in
      var z: Zuege?
      do {
        let q = SHADER.replacingOccurrences(of: "BAND", with: "\(BAND)f"), lib = try await g.makeLibrary(source: q, options: nil), ecke = lib.makeFunction(name: "ecke")
        func zug(_ n: String, _ f: MTLPixelFormat, plus: Bool = false) async throws -> any MTLRenderPipelineState {
          let d = MTLRenderPipelineDescriptor(); d.vertexFunction = ecke; d.fragmentFunction = lib.makeFunction(name: n); let c = d.colorAttachments[0]!; c.pixelFormat = f
          if plus { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one }; return try await g.makeRenderPipelineState(descriptor: d)
        }
        let F = Leuchtwerk.F; z = try await Zuege(raus: zug("raus", F), runter: zug("runter", F), hoch: zug("hoch", F, plus: true), wisch: zug("wisch", F), ende: zug("ende", format), format: format)
      } catch { print("Leuchten fehlt:", error) }
      stand.withLock { $0.zuege = z ?? $0.zuege; $0.baut = false }
    }
  }
  private static let F = MTLPixelFormat.rg11b10Float
  private static func bilder(_ g: any MTLDevice, _ b: Int, _ h: Int) -> Bilder? {
    func bild(_ t: Int) -> (any MTLTexture)? { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: F, width: max(2, (b + t - 1) / t), height: max(2, (h + t - 1) / t), mipmapped: false); d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private; return g.makeTexture(descriptor: d) }
    let k = (0..<STUFEN).compactMap { bild(4 << $0) }, s = (0..<2).compactMap { _ in bild(4) }; return k.count == STUFEN && s.count == 2 ? Bilder(klein: k, strahl: s, b: b, h: h) : nil
  }

  #if DEBUG
  /* Wie lange die Grafikkarte an einem Bild sitzt, und in welcher Größe (steht im Log neben der Bildrate) */
  private let mess = Mutex((summe: 0.0, n: 0, was: ""))
  func miss(_ c: any MTLCommandBuffer, _ q: any MTLTexture, _ z: any MTLTexture) {
    let was = "\(q.width)×\(q.height) Art \(q.pixelFormat.rawValue) → \(z.pixelFormat.rawValue)"
    c.addCompletedHandler { @Sendable [weak self] b in let ms = (b.gpuEndTime - b.gpuStartTime) * 1000; self?.mess.withLock { $0.summe += ms; $0.n += 1; $0.was = was } }
  }
  var messung: String { mess.withLock { m in let t = m.n > 0 ? String(format: "%.1f ms, ", m.summe / Double(m.n)) + m.was : "aus"; m = (0, 0, ""); return t } }
  #endif

  /* Gibt false zurück, solange es nichts zeichnen kann; dann muss der Aufrufer das Bild selbst durchreichen */
  func zeichne(_ c: any MTLCommandBuffer, von q: any MTLTexture, nach ziel: any MTLTexture) -> Bool {
    let (l, z, x) = stand.withLock { s -> (Leuchtlage, Zuege?, Bilder?) in
      if s.bilder?.b != q.width || s.bilder?.h != q.height { s.bilder = Leuchtwerk.bilder(q.device, q.width, q.height) }; return (s.lage, s.zuege, s.bilder)
    }
    guard let z, z.format == ziel.pixelFormat, let x else { bereite(q.device, ziel.pixelFormat); return false }
    var w = Werte()
    func zug(_ p: any MTLRenderPipelineState, _ von: [any MTLTexture], _ nach: any MTLTexture, weite: Float, dazu: Bool = false) {
      let r = MTLRenderPassDescriptor(), a = r.colorAttachments[0]!; a.texture = nach; a.loadAction = dazu ? .load : .dontCare; a.storeAction = .store
      guard let e = c.makeRenderCommandEncoder(descriptor: r) else { return }
      w.punkt = SIMD2(weite / Float(von[0].width), weite / Float(von[0].height)); e.setRenderPipelineState(p); for (i, t) in von.enumerated() { e.setFragmentTexture(t, index: i) }
      e.setFragmentBytes(&w, length: MemoryLayout<Werte>.stride, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    }
    zug(z.raus, [q], x.klein[0], weite: 1)
    let da = l.strahlen ? l.da * l.hell : 0
    if da > 0.004 { w.sonne = l.sonne; w.weit = 0.88 / 64; zug(z.wisch, [x.klein[0]], x.strahl[0], weite: 1); w.weit = 0.88 / 8; zug(z.wisch, [x.strahl[0]], x.strahl[1], weite: 1) }
    for i in 1..<STUFEN { zug(z.runter, [x.klein[i - 1]], x.klein[i], weite: 1) }
    w.k = 1.05; for i in stride(from: STUFEN - 1, to: 0, by: -1) { zug(z.hoch, [x.klein[i]], x.klein[i - 1], weite: 0.5, dazu: true) }
    w.schein = 0.42 + 0.50 * (1 - l.hell); w.strahl = da * 6.5; w.farbe = l.farbe; zug(z.ende, [q, x.klein[0], x.strahl[1]], ziel, weite: 1); return true
  }
}

/* So hängt es in der Ansicht (`Weltbild`) */
struct Leuchten: PostProcessEffect {
  let werk: Leuchtwerk
  nonisolated func prepare(for g: any MTLDevice) {}   // übersetzt wird schon beim Start der Welt
  nonisolated func postProcess(context c: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
    let q = c.sourceColorTexture, z = c.targetColorTexture
    #if DEBUG
    werk.miss(c.commandBuffer, q, z)
    #endif
    if werk.zeichne(c.commandBuffer, von: q, nach: z) { return }
    if let e = c.commandBuffer.makeBlitCommandEncoder() { e.copy(from: q, to: z); e.endEncoding() }
  }
}
