/* Kleine Sprache für die Stoffe der Welt: Rechnungen wie in einem Shader, hier in Swift hingeschrieben. Daraus wird ein
   Netz aus Knoten (MaterialX) als Text, den RealityKit beim Start selbst übersetzt. So braucht die App keinen eigenen
   Metal-Code und keine Metal-Werkzeuge beim Bauen, und der Fernseher rechnet dasselbe Licht wie die Mac-App. */
import RealityKit
import Foundation

enum Art: String { case f = "float", v2 = "vector2", v3 = "vector3", v4 = "vector4", i = "integer", m4 = "matrix44", bild = "filename"
  var usd: String { switch self { case .f: "float"; case .v2: "float2"; case .v3: "float3"; case .v4: "float4"; case .i: "int"; case .m4: "matrix4d"; case .bild: "asset" } }
}

@MainActor final class Netzplan {
  static var jetzt = Netzplan()
  fileprivate var zeilen: [String] = [], bekannt: [String: String] = [:], werte: [String: String] = [:], n = 0
  /* Ein Knoten: Kennung, Art des Ergebnisses, Eingänge; gleiche Knoten gibt es nur einmal */
  fileprivate func knoten(_ id: String, _ art: Art, _ ein: [(String, K)], fest: [String] = [], aus: String = "out") -> K {
    let e = ein.map { "\($0.1.art.usd) inputs:\($0.0)\($0.1.fest ? " = \($0.1.t)" : ".connect = <\($0.1.t)>")" } + fest, schluessel = id + aus + "|" + e.joined(separator: "|")
    let name = bekannt[schluessel] ?? { n += 1; let k = "k\(n)"; bekannt[schluessel] = k
      zeilen.append("def Shader \"\(k)\" {\n uniform token info:id = \"\(id)\"\n " + e.joined(separator: "\n ") + "\n \(art.usd) outputs:\(aus)\n}"); return k }()
    return K(t: "/W/S/\(name).outputs:\(aus)", art: art, fest: false)
  }
  fileprivate func wert(_ name: String, _ art: Art, _ vor: String?) -> K { werte[name] = "\(art.usd) inputs:\(name)" + (vor.map { " = \($0)" } ?? ""); return K(t: "/W/S.inputs:\(name)", art: art, fest: false) }
}

/* Ein Wert in der Rechnung: fest hingeschrieben oder Ergebnis eines Knotens */
@MainActor struct K: @preconcurrency ExpressibleByFloatLiteral, @preconcurrency ExpressibleByIntegerLiteral {
  let t: String, art: Art, fest: Bool
  init(t: String, art: Art, fest: Bool) { self.t = t; self.art = art; self.fest = fest }
  init(floatLiteral v: Double) { self.init(t: "\(v)", art: .f, fest: true) }
  init(integerLiteral v: Int) { self.init(t: "\(Double(v))", art: .f, fest: true) }
  init(_ v: Double) { self.init(floatLiteral: v) }
  static func + (a: K, b: K) -> K { zwei("add", a, b) }
  static func - (a: K, b: K) -> K { a.art == .f && b.art != .f ? b * -1 + a : zwei("subtract", a, b) }
  static func * (a: K, b: K) -> K { zwei("multiply", a, b) }
  static func / (a: K, b: K) -> K { zwei("divide", a, b) }
  static prefix func - (a: K) -> K { a * -1 }
  private static func zwei(_ was: String, _ a: K, _ b: K) -> K {
    if a.art == b.art { return Netzplan.jetzt.knoten("ND_\(was)_\(a.art.rawValue)", a.art, [("in1", a), ("in2", b)]) }
    let (v, f) = a.art == .f ? (b, a) : (a, b); return Netzplan.jetzt.knoten("ND_\(was)_\(v.art.rawValue)FA", v.art, [("in1", v), ("in2", f)])
  }
  private func teil(_ i: Int) -> K { Netzplan.jetzt.knoten("ND_separate\(art == .v2 ? 2 : art == .v3 ? 3 : 4)_\(art.rawValue)", .f, [("in", self)], aus: ["outx", "outy", "outz", "outw"][i]) }
  var x: K { teil(0) }; var y: K { teil(1) }; var z: K { teil(2) }; var w: K { teil(3) }
  var xz: K { v2(x, z) }; var xy: K { v2(x, y) }; var xyz: K { v3(x, y, z) }
}
@MainActor func v2(_ x: K, _ y: K) -> K { Netzplan.jetzt.knoten("ND_combine2_vector2", .v2, [("in1", x), ("in2", y)]) }
@MainActor func v3(_ x: K, _ y: K, _ z: K) -> K { x.fest && y.fest && z.fest ? K(t: "(\(x.t), \(y.t), \(z.t))", art: .v3, fest: true) : Netzplan.jetzt.knoten("ND_combine3_vector3", .v3, [("in1", x), ("in2", y), ("in3", z)]) }
@MainActor func v4(_ x: K, _ y: K, _ z: K, _ w: K) -> K { Netzplan.jetzt.knoten("ND_combine4_vector4", .v4, [("in1", x), ("in2", y), ("in3", z), ("in4", w)]) }
@MainActor private func eins(_ was: String, _ a: K) -> K { Netzplan.jetzt.knoten("ND_\(was)_\(a.art.rawValue)", a.art, [("in", a)]) }
@MainActor func kmix(_ a: K, _ b: K, _ t: K) -> K { Netzplan.jetzt.knoten("ND_mix_\(a.art.rawValue)", a.art, [("bg", a), ("fg", b), ("mix", t)]) }
@MainActor func kstufe(_ a: K, _ b: K, _ x: K) -> K { Netzplan.jetzt.knoten("ND_smoothstep_float", .f, [("in", x), ("low", a), ("high", b)]) }
@MainActor func kmax(_ a: K, _ b: K) -> K { a.art == b.art ? Netzplan.jetzt.knoten("ND_max_\(a.art.rawValue)", a.art, [("in1", a), ("in2", b)]) : Netzplan.jetzt.knoten("ND_max_\(a.art.rawValue)FA", a.art, [("in1", a), ("in2", b)]) }
@MainActor func kmin(_ a: K, _ b: K) -> K { a.art == b.art ? Netzplan.jetzt.knoten("ND_min_\(a.art.rawValue)", a.art, [("in1", a), ("in2", b)]) : Netzplan.jetzt.knoten("ND_min_\(a.art.rawValue)FA", a.art, [("in1", a), ("in2", b)]) }
@MainActor func khoch(_ a: K, _ b: K) -> K { a.art == .f ? Netzplan.jetzt.knoten("ND_power_float", .f, [("in1", a), ("in2", b)]) : Netzplan.jetzt.knoten("ND_power_\(a.art.rawValue)FA", a.art, [("in1", a), ("in2", b)]) }
@MainActor func kdot(_ a: K, _ b: K) -> K { Netzplan.jetzt.knoten("ND_dotproduct_\(a.art.rawValue)", .f, [("in1", a), ("in2", b)]) }
@MainActor func kkreuz(_ a: K, _ b: K) -> K { Netzplan.jetzt.knoten("ND_crossproduct_vector3", .v3, [("in1", a), ("in2", b)]) }
@MainActor func klang(_ a: K) -> K { Netzplan.jetzt.knoten("ND_magnitude_\(a.art.rawValue)", .f, [("in", a)]) }
@MainActor func knorm(_ a: K) -> K { eins("normalize", a) }
@MainActor func ksin(_ a: K) -> K { eins("sin", a) }
@MainActor func kexp(_ a: K) -> K { eins("exp", a) }
@MainActor func kabs(_ a: K) -> K { eins("absval", a) }
@MainActor func kganz(_ a: K) -> K { eins("floor", a) }
@MainActor func kwurzel(_ a: K) -> K { eins("sqrt", a) }
@MainActor func kbruch(_ a: K) -> K { a - kganz(a) }
@MainActor func krest(_ a: K, _ b: K) -> K { a - kganz(a / b) * b }
@MainActor func kklemm(_ a: K) -> K { Netzplan.jetzt.knoten("ND_clamp_\(a.art.rawValue)", a.art, [("in", a)]) }
@MainActor func kwenn(_ a: K, groesser b: K, _ ja: K, _ nein: K) -> K { Netzplan.jetzt.knoten("ND_ifgreater_\(ja.art.rawValue)", ja.art, [("value1", a), ("value2", b), ("in1", ja), ("in2", nein)]) }
@MainActor func kbreit(_ a: K) -> K { Netzplan.jetzt.knoten("ND_MTL_fwidth_float", .f, [("p", a)]) }

/* Was RealityKit mitbringt */
@MainActor enum Quelle {
  static func welt(_ was: String) -> K { Netzplan.jetzt.knoten("ND_\(was)_vector3", .v3, [], fest: ["string inputs:space = \"world\""]) }
  static var ort: K { welt("position") }
  static var norm: K { knorm(welt("normal")) }
  static var ortObjekt: K { Netzplan.jetzt.knoten("ND_position_vector3", .v3, [], fest: ["string inputs:space = \"object\""]) }
  static var kamera: K { welt("realitykit_cameraposition") }
  static func uv(_ i: Int) -> K { Netzplan.jetzt.knoten(i < 2 ? "ND_texcoord_vector2" : "ND_texcoord_vector4", i < 2 ? .v2 : .v4, [], fest: ["int inputs:index = \(i)"]) }
  static func wert(_ name: String, _ art: Art = .f, _ vor: String? = nil) -> K { Netzplan.jetzt.wert(name, art, vor) }
  static func bild(_ name: String, _ uv: K, wieder: Bool = true, scharf: Bool = false, stufen: Bool = true) -> K {
    let u = wieder ? "repeat" : "clamp_to_edge"
    return Netzplan.jetzt.knoten("ND_RealityKitTexture2D_vector4", .v4, [("file", wert(name, .bild)), ("texcoord", uv)], fest: ["string inputs:u_wrap_mode = \"\(u)\"", "string inputs:v_wrap_mode = \"\(u)\"", "string inputs:mag_filter = \"\(scharf ? "nearest" : "linear")\"", "string inputs:min_filter = \"\(scharf ? "nearest" : "linear")\"", "string inputs:mip_filter = \"\(stufen ? "linear" : "none")\"", "int inputs:max_anisotropy = \(stufen ? 4 : 1)"])
  }
  /* Farbbild einer Figur auf seiner eigenen Abwicklung */
  static func farbbild(_ name: String) -> K { Netzplan.jetzt.knoten("ND_RealityKitTexture2D_vector4", .v4, [("file", wert(name, .bild)), ("texcoord", uv(0))], fest: ["string inputs:mip_filter = \"linear\"", "int inputs:max_anisotropy = 4", "bool inputs:no_flip_v = 1"]) }
  /* Ein einzelner Punkt eines kleinen Bildes, auch in der Ecke eines Netzes lesbar */
  static func punkt(_ name: String, _ x: Int, _ y: Int = 0) -> K { Netzplan.jetzt.knoten("ND_RealityKitTextureRead_vector4", .v4, [("file", wert(name, .bild))], fest: ["int inputs:x = \(x)", "int inputs:y = \(y)"]) }
  static func punkt(_ name: String, _ x: K, _ y: K) -> K {
    func ganz(_ k: K) -> K { Netzplan.jetzt.knoten("ND_convert_float_integer", .i, [("in", k)]) }
    return Netzplan.jetzt.knoten("ND_RealityKitTextureRead_vector4", .v4, [("file", wert(name, .bild)), ("x", ganz(x)), ("y", ganz(y))])
  }
  static var zeit: K { Netzplan.jetzt.knoten("ND_time_float", .f, []) }
}

/* Was in der Ecke gerechnet und an die Fläche weitergegeben wird: Verschiebung im eigenen Maß und bis zu sechs Viererwerte (uv2 … uv7) */
struct Eckteil { var schub: K?; var weiter: [Int: K] = [:] }
/* Baut den Stoff; farbe = fertige Farbe, deckt = Deckkraft (nil = undurchsichtig) */
/* Der Text entsteht sofort, übersetzt wird nebenher: So warten die Stoffe beim Start nicht aufeinander */
@MainActor func stoffAus(ecke: () -> Eckteil?, flaeche: () -> (farbe: K, deckt: K?)) -> Task<ShaderGraphMaterial, Error> {
  let g = Netzplan(); Netzplan.jetzt = g; let e = ecke()
  g.bekannt = [:]   // Fläche und Ecke teilen keine Knoten: uv2 heißt in beiden gleich, ist aber hinein und heraus nicht dasselbe
  let (f0, d) = flaeche()
  /* Am Apple TV liest RealityKit die Farben als P3 und rechnet sie selbst nach sRGB um: Bernstein wird Gelb, Grün zu satt,
     und Mattes rutscht über `BAND` und leuchtet. Darum gehen sie hier schon als P3 hinaus, dann kommen sie an wie am Mac */
  #if os(tvOS)
  let f = v3(kdot(f0, v3(0.8224622, 0.1775380, 0)), kdot(f0, v3(0.0331942, 0.9668058, 0)), kdot(f0, v3(0.0170826, 0.0723974, 0.9105199)))
  #else
  let f = f0
  #endif
  let c = g.knoten("ND_combine3_color3", .v3, [("in1", f.x), ("in2", f.y), ("in3", f.z)]); var aus = g.zeilen
  /* Der Farbknoten liefert color3, nicht vector3 */
  if let i = aus.firstIndex(where: { $0.contains("ND_combine3_color3") }) { aus[i] = aus[i].replacingOccurrences(of: "float3 outputs:out", with: "color3f outputs:out") }
  var t = "#usda 1.0\ndef Xform \"W\" {\ndef Material \"S\" {\n" + g.werte.values.sorted().joined(separator: "\n") + "\ntoken outputs:mtlx:surface.connect = </W/S/F.outputs:out>\n"
  if e != nil { t += "token outputs:realitykit:vertex.connect = </W/S/E.outputs:out>\n" }
  t += "def Shader \"F\" {\nuniform token info:id = \"ND_realitykit_unlit_surfaceshader\"\ncolor3f inputs:color.connect = <\(c.t)>\nbool inputs:applyPostProcessToneMap = 0\n"
  if let d { t += d.fest ? "float inputs:opacity = \(d.t)\n" : "float inputs:opacity.connect = <\(d.t)>\n" }
  t += "token outputs:out\n}\n"
  if let e {
    t += "def Shader \"E\" {\nuniform token info:id = \"ND_realitykit_geometrymodifier_2_0_vertexshader\"\n"
    if let s = e.schub { t += "float3 inputs:modelPositionOffset.connect = <\(s.t)>\n" }
    for (i, k) in e.weiter.sorted(by: { $0.key < $1.key }) { t += "float\(i < 2 ? 2 : 4) inputs:uv\(i).connect = <\(k.t)>\n" }
    t += "token outputs:out\n}\n"
  }
  t += aus.joined(separator: "\n") + "\n}\n}\n"
  #if DEBUG
  if let p = ProcessInfo.processInfo.environment["STOFF_ABLAGE"] { try? t.write(toFile: p + "/stoff-\(abs(t.hashValue) % 10000).usda", atomically: true, encoding: .utf8) }
  #endif
  let d8 = Data(t.utf8); return Task { try await ShaderGraphMaterial(named: "/W/S", from: d8) }
}
extension Netzplan {
  /* Wo das Ding in der Welt steht (Ursprung seines eigenen Maßes), auch je Instanz */
  var ursprung: K { knoten("ND_transformmatrix_vector3M4", .v3, [("in", v3(0, 0, 0)), ("mat", knoten("ND_realitykit_geometry_modifier_model_to_world", .m4, [], aus: "modelToWorld"))]) }
}
