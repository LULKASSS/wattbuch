/* Die Modelle aus Dinge.bin (gebaut mit apple/scripts/welt.py, dieselbe Datei wie am Mac) und Vorräte davon: Jede Sorte wird
   in einem Zug gezeichnet, egal wie oft sie dasteht. Nah am Fahrer das feine Modell, weiter weg das einfache (`_fern`). */
import RealityKit
import Foundation
import WattbuchKern

/* Aufbau der Datei: Länge des Kopfes (4 Byte), Kopf als JSON (Stelle und Anzahl je Feld), dann die Felder */
struct Dingnetz: Sendable { var name: String, ecken: [Punkt], idx: [UInt16] }
func liesDinge(_ d: Data) -> [Dingnetz] {
  func zahl<T>(_ o: Int, _: T.Type) -> T { d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: T.self) } }
  let n = Int(zahl(0, UInt32.self)), ab = 4 + n; guard let k = try? JSONDecoder().decode([String: [String: [Int]]].self, from: d[4..<ab]) else { return [] }
  return k.sorted { $0.key < $1.key }.map { name, t in
    let p = ab + t["pos"]![0], r = ab + t["nor"]![0], f = ab + t["farbe"]![0], m = ab + t["mal"]![0], i = ab + t["idx"]![0]
    let ecken: [Punkt] = (0..<(t["pos"]![1] / 3)).map { e in var x = Punkt(V3(Double(zahl(p + e * 12, Float.self)), Double(zahl(p + e * 12 + 4, Float.self)), Double(zahl(p + e * 12 + 8, Float.self))), .zero, mal: zahl(m + e * 4, SIMD4<UInt8>.self), farbe: zahl(f + e * 4, SIMD4<UInt8>.self)); x.nor = zahl(r + e * 4, SIMD4<Int8>.self); return x }
    return Dingnetz(name: name, ecken: ecken, idx: (0..<t["idx"]![1]).map { zahl(i + $0 * 2, UInt16.self) })
  }
}

/* Alle Sorten mit fester Nummer: So reicht neben der Oberfläche eine Zahl */
struct Katalog: Sendable {
  let namen: [String], fern: [Int]; private let nr: [String: Int]
  init(_ d: [Dingnetz]) { namen = d.map(\.name); let q = Dictionary(uniqueKeysWithValues: d.enumerated().map { ($1.name, $0) }); nr = q; fern = d.map { q[$0.name + "_fern"] ?? -1 } }
  subscript(_ n: String) -> Int { nr[n] ?? -1 }
  /* Was in Fach 1 und 2 für Farben stehen, je Sorte */
  static func farben(_ n: String, spaet: Bool) -> (Dingfarbe, Dingfarbe) {
    switch n.replacingOccurrences(of: "_fern", with: "") {
    case "tanne1", "tanne2", "tanne3": (.reihe(.nadel), .ohne)
    case "baum1", "baum2", "baum3", "birke": (.reihe(spaet ? .buntwald : .bunt), .ohne)
    case "pappel", "stamm": (.reihe(.laub), .ohne)
    case "busch1", "busch2": (.reihe(.laub), .reihe(.beere))
    case "gras": (.reihe(.gras), .ohne)
    case "blume1", "blume2": (.reihe(.bluete), .ohne)
    case "haus1", "haus2", "laden": (.reihe(.wand), .reihe(.dach))
    case "kirche": (.fest(0xFFF3DF), .reihe(.dach))
    case "bogen", "boot": (.reihe(.wimpel), .ohne)
    default: (.ohne, .ohne)
    }
  }
}

/* Ein Ding, das irgendwo steht: Sorte (−1 = nur sein Schatten), Lage, wie weit man es sieht, sein Schatten */
enum Schattenart: UInt8, Sendable { case ohne, krone, spitz, klotz, stab }
struct Satz: Sendable {
  var t: Int32, ort: SIMD3<Float>, vor: SIMD2<Float>, g: Float, gy: Float, weit: Float, art: Schattenart, schHoch: Float, schBreit: Float
  /* Das Modell schaut nach +z */
  var lage: simd_float4x4 { let a = vor.x, b = vor.y; return simd_float4x4([b * g, 0, -a * g, 0], [0, gy, 0, 0], [a * g, 0, b * g, 0], [ort.x, ort.y, ort.z, 1]) }
  /* fester Würfel je Ding, 0 … 1 */
  var los: Float { abs(ort.x * 7.13 + ort.z * 3.7).truncatingRemainder(dividingBy: 1) }
}

/* Viele Stücke einer Sorte */
/* raster: Dinge, deren Farbe aus ihrer Stelle kommt, stehen auf vollen Viertelmetern. Der Stoff rundet genauso, sonst
   sprängen ihre Farben mit der Rechengenauigkeit von Bild zu Bild. */
@MainActor final class Vorrat {
  let e: ModelEntity; private let netz: MeshResource, raster: Bool; private var d: LowLevelInstanceData?, voll = 0
  init(_ netz: MeshResource, _ m: any RealityKit.Material, raster: Bool = false) { self.netz = netz; self.raster = raster; e = ModelEntity(mesh: netz, materials: [m]); e.isEnabled = false }
  func setze(_ roh: [simd_float4x4]) {
    let l = raster ? roh.map { var m = $0; m.columns.3.x = (m.columns.3.x * 4).rounded() / 4; m.columns.3.z = (m.columns.3.z * 4).rounded() / 4; return m } : roh
    guard !l.isEmpty else { if e.isEnabled { e.isEnabled = false }; return }
    if l.count > voll || d == nil {
      voll = max(16, l.count * 3 / 2); d = try? LowLevelInstanceData(instanceCount: l.count, instanceCapacity: voll); guard let d else { return }
      d.replaceMutableTransforms { p in for i in l.indices { p[i] = l[i] } }
      if let c = try? MeshInstancesComponent(mesh: netz, instances: d, bounds: BoundingBox(min: F3(repeating: -60000), max: F3(repeating: 60000))) { e.components.set(c) }
    } else if let d { d.instanceCount = l.count; d.replaceMutableTransforms { p in for i in l.indices { p[i] = l[i] } } }
    if !e.isEnabled { e.isEnabled = true }
  }
}
@MainActor final class Dinge {
  static private(set) var da: Dinge?
  let katalog: Katalog, netze: [MeshResource?], stoffe: Stoffe
  static func lade() async -> Dinge? {
    if let da { return da }; guard let u = Bundle.main.url(forResource: "Dinge", withExtension: "bin") ?? ProcessInfo.processInfo.environment["DINGE"].map({ URL(fileURLWithPath: $0) }) else { return nil }
    let lesen = Task.detached(priority: .userInitiated) { (try? Data(contentsOf: u)).map { liesDinge($0) + kleinteile() } ?? [] }   // neben den Stoffen her
    guard let s = await Stoffe.lade() else { return nil }; da = Dinge(await lesen.value, s); return da
  }
  private init(_ l: [Dingnetz], _ s: Stoffe) { katalog = Katalog(l); netze = l.map { netzAus($0.ecken, $0.idx) }; stoffe = s }
  func vorrat(_ nr: Int, _ a: Dingfarbe, _ b: Dingfarbe, wolke: Bool = false) -> Vorrat? { guard nr >= 0, let n = netze[nr] else { return nil }; func gewuerfelt(_ f: Dingfarbe) -> Bool { if case .reihe = f { true } else { false } }; return Vorrat(n, wolke ? stoffe.wolke : stoffe.dingstoff(a, b), raster: gewuerfelt(a) || gewuerfelt(b)) }
}
/* Kugeln und Schnipsel für alles, was fliegt; Glut 1 = leuchtet selbst */
private func kleinteile() -> [Dingnetz] {
  func rund(_ name: String, _ a: Int, _ b: Int, _ glut: UInt8) -> Dingnetz {
    var e: [Punkt] = [], i: [UInt16] = []
    for y in 0...b { for x in 0...a { let v = Double(y) / Double(b) * .pi, u = Double(x) / Double(a) * 2 * .pi, p = V3(-cos(u) * sin(v), cos(v), sin(u) * sin(v)); e.append(Punkt(p, p, mal: SIMD4(glut, 0, 1, 0), farbe: SIMD4(repeating: 255))) } }
    for y in 0..<b { for x in 0..<a { let q = UInt16(y * (a + 1) + x), w = UInt16(a + 1); i += [q, q + w, q + 1, q + 1, q + w, q + w + 1] } }
    return Dingnetz(name: name, ecken: e, idx: i)
  }
  func kasten(_ name: String, _ m: V3, _ glut: UInt8) -> Dingnetz {
    var e: [Punkt] = [], i: [UInt16] = []
    for achse in 0..<3 { for s in [-1.0, 1] { var n = V3.zero, a = V3.zero; n[achse] = s; a[(achse + 1) % 3] = 1; let b = simd_cross(n, a), q = UInt16(e.count); for (u, v) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] { e.append(Punkt((n + a * u + b * v) * m / 2, n, mal: SIMD4(glut, 0, 1, 0), farbe: SIMD4(repeating: 255))) }; i += [q, q + 1, q + 2, q, q + 2, q + 3] } }
    return Dingnetz(name: name, ecken: e, idx: i)
  }
  return [rund("funke", 7, 5, 255), rund("puff", 10, 8, 0), kasten("schnipsel", V3(1.6, 0.12, 1), 0), kasten("strich", V3(0.025, 0.025, 1), 255)]
}
