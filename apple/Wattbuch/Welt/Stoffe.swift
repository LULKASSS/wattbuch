/* Licht, Himmel und Stoffe der Welt. Alles ist weich und matt wie der Fuchs: eine warme Sonne, blaues Licht von oben, ein
   samtiger Rand und Dunst, der in den Himmel übergeht. Ein Tag dauert 44 Minuten Fahrt: Tag, Abend, Nacht. Farben und
   Rechnung wie in der Mac-App (src/buehne/welt/stoff.ts). Licht und Dunst werden je Punkt gerechnet und über die Fläche
   gezogen, das reicht bei den runden Formen und hält den Fernseher schnell. Was sich mit der Zeit ändert, liegt in einem
   winzigen Bild (`Lichttafel`), das alle Stoffe lesen: So muss je Bild kein Stoff angefasst werden.
   dunst = Weite, Stärke, Kraft der Flecken, Kraft der Leuchtlinie; mitte = Ort der Schatten, Fahrtwind, Licht am Rad;
   band = Helligkeit alles Matten, Kraft der Pollen.
   Was von selbst leuchtet (Sonne, Lampen, Glitzern, Rand der Wolken), muss `Leuchten.swift` erkennen. Am Mac steht das im
   Deckfeld, RealityKit setzt das aber immer auf 1. Darum bleibt hier alles Matte unter `band.x`, nur Leuchtendes darf darüber
   (`matt`, `leucht`); am Ende zieht `Leuchten` das Bild wieder auf volle Helligkeit. */
import RealityKit
import Metal
import CoreGraphics
import Foundation
import WattbuchKern

typealias V3 = SIMD3<Double>
typealias F4 = SIMD4<Float>
func farbe(_ h: UInt32) -> V3 { V3(Double((h >> 16) & 255) / 255, Double((h >> 8) & 255) / 255, Double(h & 255) / 255) }
func mische(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
let SONNE = simd_normalize(V3(-0.62, 0.42, -0.66)), JE_HOEHE = (SONNE.x * SONNE.x + SONNE.z * SONNE.z).squareRoot() / SONNE.y

/* ---------- Die Lichttafel: ein Bild aus elf Punkten ---------- */
@MainActor final class Lichttafel {
  enum Feld: Int, CaseIterable { case hor, mit, zen, sonne, oben, unten, glanz, zeit, dunst, mitte, band }; private static let N = Feld.allCases.count, B = N * 16
  private static func lin(_ h: UInt32, _ k: Double = 1) -> V3 { let f = farbe(h); return V3(pow(f.x, 2.2), pow(f.y, 2.2), pow(f.z, 2.2)) * k }
  private static let zeiten: [[V3]] = [
    [lin(0xFFE9C6), lin(0x9AD2F4), lin(0x2478E4), lin(0xFFD592, 1.68), lin(0xAFC8FF, 0.52), lin(0xE6CFA4, 0.44), lin(0xFFC878, 0.62)],
    [lin(0xFFC66E), lin(0xF7A08C), lin(0x4F62C8), lin(0xFFBC78, 1.66), lin(0xB2BAEC, 0.50), lin(0xD2B08C, 0.42), lin(0xFF9440, 0.95)],
    [lin(0x6A7AC4), lin(0x36459A), lin(0x131A4C), lin(0xA9C2FF, 0.44), lin(0x7F92F0, 0.40), lin(0x5E5EA6, 0.24), lin(0x9DB4FF, 0.30)]]
  private let bild: LowLevelTexture, puffer: any MTLBuffer, schlange: any MTLCommandQueue; let tafel: TextureResource
  private var werte = [F4](repeating: .zero, count: N), alt: [F4] = []
  init?() {
    guard let g = MTLCreateSystemDefaultDevice(), let s = g.makeCommandQueue(), let p = g.makeBuffer(length: Lichttafel.B * 3, options: .storageModeShared),
          let b = try? LowLevelTexture(descriptor: .init(textureType: .type2D, pixelFormat: .rgba32Float, width: Lichttafel.N, height: 1, mipmapLevelCount: 1, textureUsage: [.shaderRead])), let t = try? TextureResource(from: b) else { return nil }
    bild = b; puffer = p; schlange = s; tafel = t; self[.band] = F4(1, 0, 0, 0)
  }
  subscript(_ f: Feld) -> F4 { get { werte[f.rawValue] } set { werte[f.rawValue] = newValue } }
  /* dunkel = im Tunnel; gross = so weit ist eine neue Welt gewachsen */
  func setze(_ l: Tageslicht, dunkel: Double, gross: Double) {
    for i in 0..<7 { let c = mische(mische(Lichttafel.zeiten[0][i], Lichttafel.zeiten[1][i], l.abend), Lichttafel.zeiten[2][i], l.nacht); werte[i] = F4(Float(c.x), Float(c.y), Float(c.z), 1) }
    self[.zeit] = F4(Float(max(l.abend * 0.75, l.nacht)), Float(l.nacht), Float(dunkel), Float(gross))
  }
  /* Neue Werte auf die Grafikkarte, nur wenn sich etwas geändert hat. Reihum drei Plätze, damit nichts überschrieben wird, was gerade gelesen wird */
  private var platz = 0
  func fertig() {
    if !alt.isEmpty, zip(alt, werte).allSatisfy({ simd_distance($0, $1) < 0.0008 }) { return }; alt = werte
    guard let c = schlange.makeCommandBuffer(), let b = c.makeBlitCommandEncoder() else { return }; platz = (platz + 1) % 3; let ab = platz * Lichttafel.B
    werte.withUnsafeBytes { puffer.contents().advanced(by: ab).copyMemory(from: $0.baseAddress!, byteCount: Lichttafel.B) }
    b.copy(from: puffer, sourceOffset: ab, sourceBytesPerRow: Lichttafel.B, sourceBytesPerImage: Lichttafel.B, sourceSize: MTLSize(width: Lichttafel.N, height: 1, depth: 1), to: bild.replace(using: c), destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin()); b.endEncoding(); c.commit()
  }
}

/* ---------- Was alle Stoffe rechnen ---------- */
@MainActor private func L(_ f: Lichttafel.Feld) -> K { Quelle.punkt("uLicht", f.rawValue) }
@MainActor private func linear(_ c: K) -> K { khoch(kmax(c, 0), 2.2) }
@MainActor private func lin(_ h: UInt32, _ k: Double = 1) -> K { let f = farbe(h); return v3(K(pow(f.x, 2.2) * k), K(pow(f.y, 2.2) * k), K(pow(f.z, 2.2) * k)) }
@MainActor private var sonneFlach: K { let s = simd_normalize(V3(SONNE.x, 0.20, SONNE.z)); return v3(K(s.x), K(s.y), K(s.z)) }
@MainActor private var sonne: K { v3(K(SONNE.x), K(SONNE.y), K(SONNE.z)) }
/* Himmelsfarbe in eine Richtung */
@MainActor private func himmel(_ d: K) -> K {
  let y = kmax(d.y, 0), c = kmix(kmix(L(.hor).xyz, L(.mit).xyz, kstufe(-0.03, 0.15, y)), L(.zen).xyz, kstufe(0.07, 0.52, y)), s = kmax(kdot(d, sonneFlach), 0)
  return c + L(.glanz).xyz * (khoch(s, 5) * 0.40 + khoch(s, 48) * 0.45)
}
/* Dunst an einer Stelle: Farbe mal Anteil und der Anteil. Er liegt in den Tälern, Gipfel ragen heraus. Erst wird alles blau,
   ganz hinten nimmt es die Farbe des Horizonts an: So steht jede Bergkette für sich */
@MainActor private func dunst(_ p: K) -> K {
  let r = p - Quelle.kamera, d = klang(r), e = r / kmax(d, 0.01), D = L(.dunst), hoch = kexp(kmax(r.y, 0) / -260), f = D.y * (1 - kexp(-khoch(d / D.x * kmix(0.62, 1.12, hoch), 1.35)))
  let h = himmel(knorm(v3(e.x, kmax(e.y, 0) * 0.7 + 0.015, e.z))), c = kmix(kmix(L(.mit).xyz * v3(0.62, 0.80, 0.98), h, 0.25), h, kstufe(0.18, 0.80, f)) * f
  return v4(c.x, c.y, c.z, f)
}
/* Letzter Schliff: Lichter laufen weich aus, Schatten und Mitten stehen etwas kräftiger da. Wurzel statt hoch 1/2,2 wie am Mac, das sieht man nicht */
@MainActor private func ton(_ c0: K) -> K {
  let c = c0 * 1.04, w = kwurzel(kklemm(kmix(c, 1 - kexp(c * -1.15), 0.55))), k = kmix(w, w * w * (3 - w * 2), 0.34), s = kklemm(kmix(v3(1, 1, 1) * kdot(k, v3(0.30, 0.55, 0.15)), k, 1.04)); return s * s
}
/* Fertige Farbe: matt, oder g = so stark leuchtet sie von selbst */
@MainActor private func matt(_ c: K) -> K { c * L(.band).x }
@MainActor private func hell(_ g: K) -> K { kmix(L(.band).x, 1, kklemm(g)) }
@MainActor private func leucht(_ c: K, _ g: K) -> K { c * hell(g) }
@MainActor private func fertig(_ c: K, _ nebel: K) -> K { ton(c * (1 - nebel.w) + nebel.xyz) }
/* Licht je Punkt: Sonne weich herum, gegen die Sonne ein goldener Rand; dazu das Licht rundum mit samtigem Rand */
@MainActor private func sonnenlicht(_ n: K, _ p: K) -> K {
  let v = knorm(Quelle.kamera - p), r = 1 - kmax(kdot(n, v), 0), g = kmax(kdot(v, sonneFlach) * -1, 0); return L(.sonne).xyz * kstufe(-0.12, 0.86, kdot(n, sonne)) + L(.glanz).xyz * (g * g * g * r * r * 1.5)
}
@MainActor private func rundum(_ n: K, _ p: K) -> K { let v = knorm(Quelle.kamera - p), r = 1 - kmax(kdot(n, v), 0); return kmix(L(.unten).xyz, L(.oben).xyz, n.y * 0.5 + 0.5) * (r * r * r * 0.7 + 1) }
/* Schatten der Wolken: ein großes Muster aus Flecken, das mit dem Wind über Land, Straße und Bäume zieht; nachts keiner.
   ecke = in der Ecke eines Netzes, dort liest es den nächsten Punkt des Bildes */
@MainActor private func wolkenAn(_ p: K, ecke: Bool = false) -> K {
  let t = Quelle.zeit, q = p.xz + v2(t * 11, t * 6), z = L(.zeit); func w(_ u: K) -> K { ecke ? { let k = krest(kganz(u * 256), 256); return Quelle.punkt("uWiese", k.x, k.y) }() : Quelle.bild("uWiese", u) }
  return kstufe(0.495, 0.56, w(q / 830).x * 0.62 + w(v2(q.y, q.x) / 2900 + 0.37).x * 0.38) * 0.66 * (1 - z.y) * (1 - z.z)
}
@MainActor private func beide(_ a: K, _ b: K) -> K { 1 - (1 - a) * (1 - b) }
@MainActor private func voll(_ v: K, _ w: K) -> K { v4(v.x, v.y, v.z, w) }
/* Schatten der Bäume und Häuser auf Boden und Straße (`Schattenkarte`) */
@MainActor private func schattenAn(_ p: K) -> K { let M = L(.mitte), d = klang(p.xz - M.xy); return Quelle.bild("uSchatten", p.xz / 320).x * (1 - kstufe(100, 148, d)) }

/* Farben, aus denen jedes Ding nach seiner Stelle eine bekommt: Farbreihe je Sorte, 16 Spalten */
enum Farbreihe: Int { case nadel, laub, bunt, buntwald, wand, dach, bluete, beere, wimpel, gras }
/* Glut einer Fläche, die von selbst hell ist, aber keinen Schein wirft (Wand im Tunnel); 1 = Lampe */
let SANFT = 0.97
enum Dingfarbe: Hashable, Sendable { case ohne, reihe(Farbreihe), fest(UInt32) }

@MainActor final class Stoffe {
  static private(set) var da: Stoffe?
  let tafel: Lichttafel, schatten: Schattenkarte
  private(set) var boden, strasse, ding, netz, wolke, wasser, himmelstoff, figur, geist, linie, fleck, kegel, wurf, wind, pollen: ShaderGraphMaterial; let fleckNetz: MeshResource?
  private var gefaerbt: [String: ShaderGraphMaterial] = [:]

  static func lade() async -> Stoffe? { if da == nil { do { da = try await Stoffe() } catch { print("Stoffe fehlen:", error) } }; return da }

  private init() async throws {
    guard let t = Lichttafel(), let s = Schattenkarte() else { throw CocoaError(.featureUnsupported) }
    tafel = t; schatten = s
    /* Bilder und Stoffe entstehen nebeneinander, sonst wartet der Start auf jedes einzeln */
    let wieseNeu = Task { try await Stoffe.bild(await Task.detached(priority: .userInitiated) { Stoffe.wiese() }.value, 256, 256, stufen: true) }, farbenNeu = Task { try await Stoffe.bild(Stoffe.farbtafel(), 16, 16, stufen: false) }
    /* Dinge (Vorräte aus `Dinge.bin` und gebaute Netze): Farbe je Punkt, Fach 1 und 2 färbt die App ein */
    func dinge(viele: Bool, wolke: Bool = false) -> Task<ShaderGraphMaterial, Error> {
      stoffAus(ecke: {
        let mal = Quelle.uv(2), roh = Quelle.uv(3).xyz, zeit = L(.zeit), o = Netzplan.jetzt.ursprung, uhr = Quelle.zeit, p0 = Quelle.ortObjekt
        @MainActor func gewaehlt(_ name: String, _ schritt: Double) -> K {
          let r = kganz(o * 4 + 0.5), w = Quelle.wert(name, .v4, "(1, 1, 1, -1)"), z = kbruch(ksin(r.x * 1.271 + r.z * 3.117 + K(schritt)) * 437.585), c = Quelle.punkt("uFarben", kganz(z * 16), kganz(w.w + 0.5)).xyz, heller = kbruch(z * 57) * 0.2 + 0.9
          return kwenn(w.w, groesser: -0.5, c * heller, w.xyz)
        }
        let f = mal.z * 255, eigen = viele ? kwenn(f, groesser: 1.5, gewaehlt("uB", 5.1), kwenn(f, groesser: 0.5, gewaehlt("uA", 0), v3(1, 1, 1))) : v3(1, 1, 1), farbe = linear(roh * eigen)
        var schub: K?; let ort = Quelle.ort
        if viele && !wolke { let wx = ksin(uhr * 1.5 + o.x * 0.13 + p0.y * 0.35) + ksin(uhr * 3.1 + o.z * 0.4 + p0.x) * 0.5, wz = ksin(uhr * 1.2 + o.z * 0.17 + p0.y * 0.3) * 0.8, k = mal.y * 0.13; schub = v3(wx * k, 0, wz * k) + p0 * (zeit.w - 1) }
        let n = Quelle.norm
        if wolke {
          /* oben hell, unten kühl; der Rand zur Sonne leuchtet, die Kanten laufen in den Himmel aus */
          let r = knorm(ort - Quelle.kamera), h = himmel(r), rand = 1 - kmax(kdot(n, r) * -1, 0), saum = khoch(kmax(kdot(r, sonneFlach), 0), 5) * kstufe(0.35, 1, rand)
          let c = farbe * (L(.sonne).xyz * (kstufe(-0.40, 0.85, kdot(n, sonne)) * 0.70) + kmix(L(.unten).xyz, L(.oben).xyz, n.y * 0.5 + 0.5) * 0.95 + L(.hor).xyz * 0.20) + L(.glanz).xyz * (saum * 1.5)
          return Eckteil(schub: nil, weiter: [2: voll(kmix(kmix(c, h, (1 - kstufe(0, 0.13, r.y)) * 0.42 + 0.05), h, kstufe(0.80, 1, rand) * 0.42), hell(saum * 0.35))])
        }
        /* Glut 1 = Lampe; knapp darunter (`SANFT`) = hell, aber ohne Schein. Licht wird nachts warm, grünes und blaues bleibt, wie es ist.
           Lampen strahlen erst im Dunkeln: Am Tag zögen helle Fenster vor der Sonne sonst eigene Sonnenstrahlen */
        let gluht = kwenn(mal.x, groesser: 0.96, 1, 0), wand = kwenn(0.985, groesser: mal.x, gluht, 0), g = kwenn(mal.x, groesser: 0.96, 1, mal.x * zeit.x), kalt = kstufe(0, 0.3, kmax(farbe.y, farbe.z) - farbe.x)
        let lampe = farbe * kmix(v3(1.7, 1.7, 1.7), v3(1.85, 1.12, 0.46), kmax(zeit.y * 0.9, zeit.z * 0.45) * (1 - kalt)), c = kmix(farbe * (sonnenlicht(n, ort) * (1 - wolkenAn(ort, ecke: true)) + rundum(n, ort)), kmix(lampe, farbe * 1.15, wand), g)
        return Eckteil(schub: schub, weiter: [2: voll(c, hell(g * 0.9 * (1 - wand * 0.94) * (kmax(zeit.y, zeit.z) * 0.94 + 0.06))), 3: dunst(ort)])
      }, flaeche: { let f = Quelle.uv(2); return ((wolke ? ton(f.xyz) : fertig(f.xyz, Quelle.uv(3))) * f.w, nil) })
    }
    let dingNeu = dinge(viele: true), netzNeu = dinge(viele: false), wolkeNeu = dinge(viele: true, wolke: true)
    /* Gelände: Farbe je Punkt, darüber Flecken und feine Halme, die in der Ferne verschwinden */
    let bodenNeu = stoffAus(ecke: {
      let p = Quelle.ort, n = Quelle.norm; return Eckteil(schub: nil, weiter: [2: voll(sonnenlicht(n, p), klang(p - Quelle.kamera)), 3: voll(rundum(n, p), 0), 4: dunst(p), 5: voll(linear(Quelle.uv(2).xyz), 0)])
    }, flaeche: {
      let p = Quelle.ort, s = Quelle.uv(2), d = s.w, a = Quelle.bild("uWiese", p.xz / 170).x, b = Quelle.bild("uWiese", p.xz / 31).x, h = Quelle.bild("uWiese", p.xz / 7.3).y
      let c = Quelle.uv(5).xyz * ((a - 0.5) * 0.34 + (b - 0.5) * 0.26 * (1 - kstufe(200, 900, d)) + (h - 0.5) * 0.42 * (1 - kstufe(20, 120, d)) + 1)
      return (matt(fertig(c * (s.xyz * (1 - beide(schattenAn(p) * 0.84, wolkenAn(p))) + Quelle.uv(3).xyz), Quelle.uv(4))), nil)
    })
    /* Straße: heller weicher Belag, runde Mittelstriche, Rand in der Farbe der Steigung */
    let strasseNeu = stoffAus(ecke: {
      let p = Quelle.ort, n = Quelle.norm; return Eckteil(schub: nil, weiter: [2: voll(sonnenlicht(n, p), klang(p - Quelle.kamera)), 3: voll(rundum(n, p), 0), 4: dunst(p), 5: Quelle.uv(2)])
    }, flaeche: {
      let p = Quelle.ort, l = Quelle.uv(2), B = Quelle.uv(5), q = B.x, s = B.y, g = B.z, aq = kabs(q), w = kmax(kbreit(q), 0.004), creme = lin(0xFFF6E3)
      let korn = Quelle.bild("uWiese", p.xz / 5).y, fleck = Quelle.bild("uWiese", p.xz / 43).x
      var c = v3(0.325, 0.296, 0.331) * ((fleck - 0.5) * 0.30 + (korn - 0.5) * 0.16 * (1 - kstufe(10, 70, l.w)) + 1)
      let f = (aq - 2.1) * 1.5; c = c * (kexp(-(f * f)) * 0.10 + 1)                      // Fahrspuren etwas heller
      let m = kmax(kabs(krest(s, 9) - 4.5) - 1.65, 0); c = kmix(c, creme, 1 - kstufe(0.12 - w, w + 0.12, klang(v2(q, m))))
      var bord = kmix(creme * 0.92, lin(0xFFB84D), kstufe(2, 3.2, g)); bord = kmix(bord, lin(0xF25C4D), kstufe(5.2, 6.6, g)); bord = kmix(bord, lin(0x78BDED), 1 - kstufe(-3.2, -1.8, g))
      c = kmix(c, bord, kstufe(4.12 - w, w + 4.12, aq))
      let z = Quelle.wert("uZiel", .f, "-9999") - s, karo = krest(kganz(q / 0.8) + kganz(z / 0.8), 2), drin = kwenn(z, groesser: 0, kwenn(1.6, groesser: z, kwenn(4.1, groesser: aq, 1, 0), 0), 0); c = kmix(c, kmix(lin(0x3D3347), creme, karo), drin)
      return (matt(fertig(c * (l.xyz * (1 - beide(schattenAn(p) * 0.80, wolkenAn(p) * 0.9)) + Quelle.uv(3).xyz), Quelle.uv(4))), nil)
    })
    let wasserNeu = stoffAus(ecke: { let p = Quelle.ort; return Eckteil(schub: nil, weiter: [4: dunst(p), 5: Quelle.uv(2)]) }, flaeche: {
      let P = Quelle.ort, v = knorm(Quelle.kamera - P), t = Quelle.zeit, p = P.xz, tief = Quelle.uv(5).x
      let a = Quelle.bild("uWiese", p / 21 + v2(t * 0.012, t * 0.007)).x, b = Quelle.bild("uWiese", p / 13 - v2(t * 0.010, t * -0.013)).x, m = (a + b) * 0.5, k = kstufe(0.565, 0.60, m) * (1 - kstufe(0.60, 0.64, m))
      let n = knorm(v3((a - 0.5) * 0.35, 1, (b - 0.5) * 0.35)), nv = kdot(n, v), r = n * (nv * 2) - v, f = khoch(1 - kmax(nv, 0), 3), hell = L(.sonne).xyz + L(.oben).xyz
      var c = kmix(lin(0x8CDBD6), lin(0x3899B3), tief) * (L(.sonne).xyz * 0.62 + L(.oben).xyz * 0.9); c = kmix(c, himmel(v3(r.x, kabs(r.y), r.z)), f * 0.55 + 0.18); c = c + hell * (k * 0.22)
      c = kmix(c, hell * 0.75, (1 - kstufe(0, 0.10, tief + (a - 0.5) * 0.10)) * 0.8)
      /* Glitzern: kleine Wellen werfen die Sonne zurück */
      let wa = Quelle.bild("uWiese", p / 3.1 + v2(t * 0.05, t * -0.03)), wb = Quelle.bild("uWiese", p / 2.3 - v2(t * 0.04, t * 0.06)), wn = knorm(v3((wa.y + wb.y - 1) * 0.42, 1, (wa.z + wb.z - 1) * 0.42)), wr = wn * (kdot(wn, v) * 2) - v
      let gl = kstufe(0.955, 0.995, kdot(knorm(v3(wr.x, kabs(wr.y), wr.z)), sonneFlach)); c = c + (L(.glanz).xyz * 2 + L(.sonne).xyz * 0.6) * gl
      return (leucht(fertig(c, Quelle.uv(4)), gl * 0.8), nil)
    })
    /* Himmel mit Sonne oder Mond, nachts Sterne */
    let himmelstoffNeu = stoffAus(ecke: { nil }, flaeche: {
      let d = knorm(Quelle.ort - Quelle.kamera), nacht = L(.zeit).y, md = simd_normalize(V3(SONNE.x, 0.36, SONNE.z)), M = v3(K(md.x), K(md.y), K(md.z)), m2 = simd_normalize(md + V3(0.022, 0.010, 0))
      @MainActor func zuf(_ p: K) -> K { kbruch(ksin(kdot(p, v3(127.1, 311.7, 74.7))) * 43758.5453) }
      let s = kdot(d, sonneFlach), s0 = kmax(s, 0), tag = 1 - nacht, hof = khoch(s0, 260) * 0.75, rund = kstufe(0.99905, 0.99935, s); var gl = (rund + hof * 0.55 + khoch(s0, 30) * 0.16) * tag
      var c = himmel(d) + (L(.glanz).xyz * 1.6 + 0.25) * (hof * tag); c = kmix(c, v3(1.9, 1.72, 1.35), rund * tag); let m = kdot(d, M), sichel = kstufe(0.99885, 0.99905, m) * (1 - kstufe(0.99885, 0.99905, kdot(d, v3(K(m2.x), K(m2.y), K(m2.z)))) * 0.85) * nacht
      c = c + L(.glanz).xyz * (khoch(kmax(m, 0), 90) * 0.8 * nacht); c = kmix(c, v3(1.15, 1.12, 0.98), sichel); gl = gl + sichel * 0.55
      let g = d * 70, z = kganz(g), h = zuf(z), o = v3(zuf(z + 1), zuf(z + 2), zuf(z + 3)) * 0.6 + 0.2, r = klang(g - z - o)
      c = c + v3(1, 0.97, 0.88) * (kwenn(h, groesser: 0.965, 1, 0) * (1 - kstufe(0.04, zuf(z + 5) * 0.10 + 0.11, r)) * nacht * kstufe(0.05, 0.35, d.y) * (ksin(Quelle.zeit * 2 + h * 900) * 0.4 + 0.6))
      let korn = zuf(d * 913) - 0.5; return (leucht(ton(c) * (korn * 0.016 + 1), gl + korn * 0.09 * gl), nil)   // etwas Korn, sonst stehen im Himmel Stufen
    })
    /* Figuren mit Haut und Farbbild: dasselbe Licht, dazu ein weicher Glanz. Der Geist: eine Farbe, durchscheinend */
    let figurNeu = stoffAus(ecke: { nil }, flaeche: {
      let p = Quelle.ort, n = Quelle.norm, v = knorm(Quelle.kamera - p), zeit = L(.zeit), f = Quelle.farbbild("uFarbe").xyz, h = knorm(v + sonne)
      let licht = sonnenlicht(n, p) * (1 - beide(zeit.z * 0.8, wolkenAn(p) * 0.8)) + rundum(n, p), c = f * (licht * (1 - zeit.y * 0.35) + v3(1, 0.92, 0.82) * (kmax(zeit.y, zeit.z) * 0.34 * (kmax(kdot(n, v), 0) * 0.5 + 0.5))) + L(.sonne).xyz * (khoch(kmax(kdot(n, h), 0), 26) * 0.10)
      return (matt(ton(c * 1.06)), nil)
    })
    let geistNeu = stoffAus(ecke: { nil }, flaeche: {
      let n = Quelle.norm, v = knorm(Quelle.kamera - Quelle.ort), r = 1 - kmax(kdot(n, v), 0), g = kdot(Quelle.farbbild("uFarbe").xyz, v3(0.3, 0.5, 0.2))
      return (matt(ton(kmix(v3(0.62, 0.82, 1), v3(1, 1, 1), r) * ((g * 0.6 + 0.55) * (1 - L(.zeit).y * 0.25)) * 1.3)), r * r * 0.5 + 0.42)
    })
    /* Leuchtlinie der Vorschau: so breit, wie es die Entfernung verlangt; uv2 = quer (−1 … 1) */
    let linieNeu = stoffAus(ecke: { let p = Quelle.ort, d = klang(p - Quelle.kamera), b = kmin(d * 0.0042, 6); return Eckteil(schub: Quelle.norm * (Quelle.uv(2).x * b) + v3(0, 1, 0) * (b * 0.5 + 1), weiter: [2: Quelle.uv(2)]) },
      flaeche: { (matt(v3(1, 0.94, 0.80)), (1 - kstufe(0.62, 1, kabs(Quelle.uv(2).x))) * 0.80 * L(.dunst).w) })
    /* Schatten unter Tieren und das Licht vor dem Rad: weiche Ovale auf dem Boden; uv2 = −1 … 1 */
    let fleckNeu = stoffAus(ecke: { nil }, flaeche: { let a = 1 - kstufe(0.35, 1, klang(Quelle.uv(2).xy)); return (matt(lin(0x2B2148)), a * L(.dunst).z) })
    let kegelNeu = stoffAus(ecke: { nil }, flaeche: { let a = 1 - kstufe(0, 1, klang(Quelle.uv(2).xy)); return (matt(v3(1, 0.86, 0.62)), a * L(.mitte).w) })
    let wurfNeu = stoffAus(ecke: { nil }, flaeche: { (matt(lin(0x2B2148)), L(.dunst).z * 1.15) })
    /* Was in der Luft liegt (`Luft.swift`); uv2 = −1 … 1. Fahrtwind: weiche Striche, vorn und hinten laufen sie aus. Pollen: Punkte, die gegen die Sonne aufleuchten */
    let windNeu = stoffAus(ecke: { nil }, flaeche: {
      let u = Quelle.uv(2), q = 1 - kabs(u.y), d = klang(Quelle.ort - Quelle.kamera), nah = kstufe(4, 10, d) * (1 - kstufe(38, 64, d)); return (matt(ton(L(.sonne).xyz * 0.6 + L(.oben).xyz * 0.9)), (1 - u.x * u.x) * q * q * nah * L(.mitte).z * 0.38)
    })
    let pollenNeu = stoffAus(ecke: { nil }, flaeche: {
      let r = Quelle.ort - Quelle.kamera, d = klang(r), g = kmax(kdot(r / kmax(d, 0.01), sonneFlach), 0), a = (1 - kstufe(0, 1, klang(Quelle.uv(2).xy))) * kstufe(1.2, 4, d) * (g * g * g * 0.90 + 0.10) * L(.band).y; return (leucht(ton(v3(1.7, 1.12, 0.42) * (L(.sonne).xyz * 0.6 + 0.4)), 1), a * 0.85)
    })
    /* Übersetzt werden alle nebeneinander, hier wird gewartet */
    ding = try await dingNeu.value; netz = try await netzNeu.value; wolke = try await wolkeNeu.value; boden = try await bodenNeu.value; strasse = try await strasseNeu.value; wasser = try await wasserNeu.value; himmelstoff = try await himmelstoffNeu.value; figur = try await figurNeu.value; geist = try await geistNeu.value; linie = try await linieNeu.value; fleck = try await fleckNeu.value; kegel = try await kegelNeu.value; wurf = try await wurfNeu.value; wind = try await windNeu.value; pollen = try await pollenNeu.value
    geist.writesDepth = false; linie.readsDepth = false; linie.writesDepth = false; linie.faceCulling = .none; fleck.writesDepth = false; fleck.faceCulling = .none; kegel.writesDepth = false; kegel.faceCulling = .none; wurf.faceCulling = .none; wind.writesDepth = false; wind.faceCulling = .none; pollen.writesDepth = false; pollen.faceCulling = .none
    fleckNetz = netzAus([(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { Bahnecke(V3($0.0, 0, $0.1), HOCH, $0.0, $0.1) }, [0, 2, 1, 0, 3, 2] as [UInt16])
    strasse.faceCulling = .none; wasser.faceCulling = .none; himmelstoff.faceCulling = .none
    let wiese = try await wieseNeu.value, farben = try await farbenNeu.value
    func lege(_ m: inout ShaderGraphMaterial) throws { let n = Set(m.parameterNames); for (name, t) in [("uLicht", tafel.tafel), ("uSchatten", schatten.tafel), ("uWiese", wiese), ("uFarben", farben)] where n.contains(name) { try m.setParameter(name: name, value: .textureResource(t)) } }
    try lege(&ding); try lege(&netz); try lege(&wolke); try lege(&boden); try lege(&strasse); try lege(&wasser); try lege(&himmelstoff); try lege(&figur); try lege(&geist); try lege(&linie); try lege(&fleck); try lege(&kegel); try lege(&wurf); try lege(&wind); try lege(&pollen)
  }

  /* Ding in den gewählten Farben; je Auswahl ein Stoff */
  func dingstoff(_ a: Dingfarbe, _ b: Dingfarbe) -> ShaderGraphMaterial {
    let k = "\(a)|\(b)"; if let m = gefaerbt[k] { return m }; var m = ding
    for (n, f) in [("uA", a), ("uB", b)] { let w: F4 = switch f { case .ohne: F4(1, 1, 1, -1); case .reihe(let r): F4(1, 1, 1, Float(r.rawValue)); case .fest(let h): { let c = farbe(h); return F4(Float(c.x), Float(c.y), Float(c.z), -1) }() }; try? m.setParameter(name: n, value: .simd4Float(w)) }
    gefaerbt[k] = m; return m
  }
  func figurstoff(_ farbe: TextureResource, geist: Bool) -> ShaderGraphMaterial { var m = geist ? self.geist : figur; try? m.setParameter(name: "uFarbe", value: .textureResource(farbe)); return m }

  private static func bild(_ px: [UInt8], _ b: Int, _ h: Int, stufen: Bool) async throws -> TextureResource {
    guard let q = CGDataProvider(data: Data(px) as CFData), let c = CGImage(width: b, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: b * 4, space: CGColorSpace(name: CGColorSpace.linearSRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: q, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { throw CocoaError(.featureUnsupported) }
    return try await TextureResource(image: c, options: .init(semantic: .raw, mipmapsMode: stufen ? .allocateAndGenerateAll : .none))
  }
  private static func farbtafel() -> [UInt8] {
    let laub: [UInt32] = [0x8CC552, 0x6FB54E, 0xA9D05A, 0x5BA65C, 0x7FBF62], bunt: [UInt32] = [0xF5A95C, 0xF6A9BC, 0xF8D264, 0xEE8468], voll = laub + laub + laub
    let r: [[UInt32]] = [[0x44977A, 0x55A67F, 0x398674, 0x6BB283], laub, voll.prefix(14) + [bunt[0], bunt[1]], voll.prefix(10) + bunt + bunt.prefix(2), [0xFFF3DF, 0xFFDDB0, 0xF9C2A6, 0xCFE6E2, 0xF3D3DC, 0xE4E9C6], [0xE0705A, 0xD98548, 0xB85A72, 0x6D86B4, 0x4F9C95],
      [0xFF9DB4, 0xFFF6E6, 0x9A8FF0, 0xFFB24D], [0xDE6A55, 0xF7D05A, 0xFFFFFF], [0xE2556B, 0xF7BE57, 0xFFF3DF, 0x4FA9A4], [0xA9D05A, 0x8CC552, 0x6FB54E, 0x9ACB56]]
    var px = [UInt8](repeating: 255, count: 16 * 16 * 4)
    for (y, f) in r.enumerated() { for x in 0..<16 { let c = f[x % f.count], o = (y * 16 + x) * 4; px[o] = UInt8(c >> 16 & 255); px[o + 1] = UInt8(c >> 8 & 255); px[o + 2] = UInt8(c & 255) } }
    return px
  }
  /* Kachelbares Rauschen: große Flecken, feine Halme, Körnung */
  private nonisolated static func wiese() -> [UInt8] {
    let N = 256; var px = [UInt8](repeating: 255, count: N * N * 4)
    func h(_ x: Int, _ y: Int, _ s: Double) -> Double { let n = sin(Double(x) * 127.1 + Double(y) * 311.7 + s * 74.7) * 43758.5453; return n - n.rounded(.down) }
    func r(_ x: Int, _ y: Int, _ p: Int, _ s: Double) -> Double { let a = Double(x) / Double(N) * Double(p), b = Double(y) / Double(N) * Double(p), i = Int(a), j = Int(b), u = weich(0, 1, a - Double(i)), v = weich(0, 1, b - Double(j)); func w(_ q: Int, _ t: Int) -> Double { h((i + q) % p, (j + t) % p, s) }; return (w(0, 0) * (1 - u) + w(1, 0) * u) * (1 - v) + (w(0, 1) * (1 - u) + w(1, 1) * u) * v }
    for y in 0..<N { for x in 0..<N { let o = (y * N + x) * 4; px[o] = UInt8(255 * (r(x, y, 4, 1) * 0.5 + r(x, y, 8, 2) * 0.3 + r(x, y, 16, 3) * 0.2)); px[o + 1] = UInt8(255 * (r(x, y, 32, 4) * 0.45 + r(x, y, 64, 5) * 0.55)); px[o + 2] = UInt8(255 * r(x, y, 128, 6)) } }
    return px
  }
}
