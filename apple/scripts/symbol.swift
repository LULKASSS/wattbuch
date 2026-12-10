/* Zeichnet das App-Symbol und das Top-Shelf-Bild für Apple TV und iPhone in den Asset-Katalog.
   Aufruf: swift apple/scripts/symbol.swift   (aus dem Repo-Ordner)
   Ebenen wie am Mac: Himmel mit Abendlicht (hinten), kantiges rotes Gelände (Mitte), Höhenprofil in Bernstein (vorn).
   Das Profil ist erfunden, keine echte Strecke. */
import Foundation
import CoreGraphics
import simd
import CoreText
import ImageIO
import UniformTypeIdentifiers

let wurzel = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "apple/Wattbuch/Assets.xcassets")
CTFontManagerRegisterFontURLs([URL(fileURLWithPath: "apple/Wattbuch/Schrift/sora.woff2")] as CFArray, .process, true, nil)

func farbe(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
  CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func mische(_ a: UInt32, _ b: UInt32, _ t: Double) -> CGColor {
  func k(_ x: UInt32, _ s: UInt32) -> Double { Double((x >> s) & 255) / 255 }
  let t = min(1, max(0, t))
  return CGColor(srgbRed: k(a, 16) + (k(b, 16) - k(a, 16)) * t, green: k(a, 8) + (k(b, 8) - k(a, 8)) * t, blue: k(a, 0) + (k(b, 0) - k(a, 0)) * t, alpha: 1)
}
/* feste Zufallsfolge: jedes Mal dasselbe Bild */
struct Wuerfel { var s: UInt64; mutating func zahl() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 33) / Double(1 << 31) } }

/* Höhe des Geländes (0 = unten, 1 = oben) an der Stelle x in 0…1, für eine Reihe r (0 = hinten) */
func gelaende(_ x: Double, _ r: Double) -> Double {
  let a = 0.5 + 0.18 * sin(x * 5.1 + r * 2.3) + 0.12 * sin(x * 11.7 + r * 5.9 + 1.3) + 0.06 * sin(x * 23.0 + r * 3.1)
  return a
}
/* das Profil: lockeres Rollen, dann ein Anstieg zur Kuppe und eine Abfahrt */
func profil(_ x: Double) -> Double {
  let berg = exp(-pow((x - 0.66) / 0.16, 2)) * 0.62
  return 0.16 + berg + 0.05 * sin(x * 19) + 0.035 * sin(x * 41 + 0.7) + 0.08 * x
}

enum Ebene { case hinten, mitte, vorn, alles }

func zeichne(_ b: Int, _ h: Int, _ ebene: Ebene, schrift: Bool = false) -> CGImage {
  let W = CGFloat(b), H = CGFloat(h)
  let ctx = CGContext(data: nil, width: b, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)   // y nach unten wie am Bildschirm
  let horizont = H * 0.5
  if ebene == .hinten || ebene == .alles {
    /* Himmel: oben tiefes Weinrot, am Horizont glühendes Orange */
    let g = CGGradient(colorsSpace: nil, colors: [farbe(0x2a0f22), farbe(0x6b2230), farbe(0xc2552a), farbe(0xe98a3c)] as CFArray, locations: [0, 0.35, 0.8, 1])!
    ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: horizont + H * 0.06), options: [.drawsAfterEndLocation])
    /* Sonne als weiches Leuchten */
    let sonne = CGGradient(colorsSpace: nil, colors: [farbe(0xffe2b0, 0.85), farbe(0xffb347, 0.35), farbe(0xffb347, 0)] as CFArray, locations: [0, 0.25, 1])!
    ctx.drawRadialGradient(sonne, startCenter: CGPoint(x: W * 0.68, y: horizont - H * 0.02), startRadius: 0, endCenter: CGPoint(x: W * 0.68, y: horizont - H * 0.02), endRadius: H * 0.55, options: [])
    /* Sterne oben */
    var w = Wuerfel(s: 7)
    for _ in 0..<Int(W * H / 2600) {
      let x = w.zahl() * W, y = w.zahl() * horizont * 0.55, r = 0.6 + w.zahl() * 1.3 * (H / 480)
      ctx.setFillColor(farbe(0xfff2dd, 0.25 + w.zahl() * 0.5)); ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    /* ferne Bergkette im Dunst */
    ctx.beginPath(); ctx.move(to: CGPoint(x: 0, y: H))
    for i in 0...160 { let x = Double(i) / 160; ctx.addLine(to: CGPoint(x: CGFloat(x) * W, y: horizont - CGFloat(gelaende(x, 0) - 0.3) * H * 0.16)) }
    ctx.addLine(to: CGPoint(x: W, y: H)); ctx.closePath()
    ctx.setFillColor(farbe(0x9a4a63)); ctx.fillPath()
  }
  if ebene == .mitte || ebene == .alles {
    /* kantiges Gelände wie in der Welt: Gitter mit Höhen, jedes Dreieck bekommt sein Licht aus der echten Neigung
       (Sonne von hinten rechts), nach hinten versinkt es im warmen Dunst */
    let spalten = 30, reihen = 12
    var w = Wuerfel(s: 3)
    var p = [[(CGPoint, SIMD3<Double>)]](repeating: [], count: reihen + 1)
    for r in 0...reihen {
      let t = Double(r) / Double(reihen), z = 1 - t, yBasis = horizont + H * 0.01 + CGFloat(pow(t, 1.6)) * H * 0.62
      for c in -1...(spalten + 1) {
        let x = (Double(c) + (r % 2 == 0 ? 0 : 0.5)) / Double(spalten) + (w.zahl() - 0.5) * 0.4 / Double(spalten)
        let hoehe = gelaende(x * 1.3, z * 4) * (0.5 + 0.5 * t) + (w.zahl() - 0.5) * 0.12
        let y = yBasis - CGFloat(hoehe) * H * (0.05 + 0.2 * CGFloat(t))
        p[r].append((CGPoint(x: CGFloat(x) * W, y: y), SIMD3(x * 6, hoehe * 1.1, z * 4)))
      }
    }
    let sonne = simd_normalize(SIMD3<Double>(0.55, 0.62, 0.55))
    for r in 0..<reihen {
      let t = Double(r) / Double(reihen)
      for c in 0..<(p[r].count - 1) {
        let a = p[r][c], b2 = p[r][c + 1], c2 = p[r + 1][c + 1], d = p[r + 1][c]
        for tri in [[a, b2, c2], [a, c2, d]] {
          var n = simd_normalize(simd_cross(tri[1].1 - tri[0].1, tri[2].1 - tri[0].1)); if n.y < 0 { n = -n }
          let licht = min(1, max(0, simd_dot(n, sonne))) , l = 0.18 + 0.95 * pow(licht, 1.4)
          var c3 = l < 0.5 ? mische(0x1e0a1e, 0x8c2a3c, l * 2) : mische(0x8c2a3c, 0xf08a72, (l - 0.5) * 2)
          c3 = mische2(c3, farbe(0xb4566a), (1 - t) * 0.6)
          ctx.setFillColor(c3); ctx.setStrokeColor(c3); ctx.setLineWidth(1)
          ctx.beginPath(); ctx.move(to: tri[0].0); ctx.addLine(to: tri[1].0); ctx.addLine(to: tri[2].0); ctx.closePath(); ctx.drawPath(using: .fillStroke)
        }
      }
    }
    /* unten abdunkeln, damit das Profil davor leuchtet */
    let g = CGGradient(colorsSpace: nil, colors: [farbe(0x140a1c, 0), farbe(0x140a1c, 0.65)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: H * 0.62), end: CGPoint(x: 0, y: H), options: [])
  }
  if ebene == .vorn || ebene == .alles {
    /* Höhenprofil: Fläche mit warmem Verlauf, Linie in Bernstein mit Leuchten, ein Punkt als Fahrer */
    let x0 = W * (schrift ? 0.40 : 0.1), x1 = W * 0.9, unten = H * 0.86, hoch = H * (schrift ? 0.5 : 0.44)
    func pt(_ x: Double) -> CGPoint { CGPoint(x: x0 + CGFloat(x) * (x1 - x0), y: unten - CGFloat(profil(x)) * hoch) }
    let linie = CGMutablePath(); linie.move(to: pt(0)); for i in 1...240 { linie.addLine(to: pt(Double(i) / 240)) }
    let flaeche = CGMutablePath(); flaeche.addPath(linie); flaeche.addLine(to: CGPoint(x: x1, y: unten)); flaeche.addLine(to: CGPoint(x: x0, y: unten)); flaeche.closeSubpath()
    ctx.saveGState(); ctx.addPath(flaeche); ctx.clip()
    let g = CGGradient(colorsSpace: nil, colors: [farbe(0xffb347, 0.4), farbe(0xffb347, 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: unten - hoch * 0.75), end: CGPoint(x: 0, y: unten), options: [])
    ctx.restoreGState()
    let staerke = H / 480
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.saveGState(); ctx.setShadow(offset: .zero, blur: 22 * staerke, color: farbe(0xffb347, 0.9))
    ctx.addPath(linie); ctx.setStrokeColor(farbe(0xffc46b)); ctx.setLineWidth(9 * staerke); ctx.strokePath(); ctx.restoreGState()
    ctx.addPath(linie); ctx.setStrokeColor(farbe(0xffe2b0)); ctx.setLineWidth(3.5 * staerke); ctx.strokePath()
    let f = pt(0.42), r = 13 * staerke
    ctx.saveGState(); ctx.setShadow(offset: .zero, blur: 26 * staerke, color: farbe(0xffffff, 0.9))
    ctx.setFillColor(farbe(0xfff6ea)); ctx.fillEllipse(in: CGRect(x: f.x - r, y: f.y - r, width: 2 * r, height: 2 * r)); ctx.restoreGState()
  }
  if schrift {
    /* Schriftzug fürs Top Shelf, Sora fett */
    let font = CTFontCreateWithName("Sora-Regular_Bold" as CFString, H * 0.2, nil)
    let text = NSAttributedString(string: "Wattbuch", attributes: [kCTFontAttributeName as NSAttributedString.Key: font, kCTForegroundColorAttributeName as NSAttributedString.Key: farbe(0xf6efe4), kCTKernAttributeName as NSAttributedString.Key: -H * 0.006])
    let zeile = CTLineCreateWithAttributedString(text)
    ctx.saveGState(); ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    ctx.setShadow(offset: CGSize(width: 0, height: 4 * H / 720), blur: 24 * H / 720, color: farbe(0x000000, 0.45))
    ctx.textPosition = CGPoint(x: W * 0.07, y: H * 0.62); CTLineDraw(zeile, ctx); ctx.restoreGState()
  }
  return ctx.makeImage()!
}
func mische2(_ a: CGColor, _ b: CGColor, _ t: Double) -> CGColor {
  let x = a.components!, y = b.components!, t = CGFloat(t)
  return CGColor(srgbRed: x[0] + (y[0] - x[0]) * t, green: x[1] + (y[1] - x[1]) * t, blue: x[2] + (y[2] - x[2]) * t, alpha: 1)
}

func schreib(_ bild: CGImage, _ datei: URL) {
  try? FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
  let z = CGImageDestinationCreateWithURL(datei as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(z, bild, nil); CGImageDestinationFinalize(z)
}
func json(_ obj: Any, _ datei: URL) {
  try? FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
  try! JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]).write(to: datei)
}
let info = ["author": "xcode", "version": 1] as [String: Any]
json(["info": info], wurzel.appendingPathComponent("Contents.json"))

/* tvOS: Symbol als Bildstapel (Parallaxe), Top Shelf normal und breit */
let marke = wurzel.appendingPathComponent("App Icon & Top Shelf Image.brandassets")
json(["info": info, "assets": [
  ["filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"],
  ["filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"],
  ["filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"],
  ["filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"],
]], marke.appendingPathComponent("Contents.json"))
for (stapel, b, h, skalen) in [("App Icon.imagestack", 400, 240, [1, 2]), ("App Icon - App Store.imagestack", 1280, 768, [1])] {
  let s = marke.appendingPathComponent(stapel)
  json(["info": info, "layers": [["filename": "Vorn.imagestacklayer"], ["filename": "Mitte.imagestacklayer"], ["filename": "Hinten.imagestacklayer"]]], s.appendingPathComponent("Contents.json"))
  for (name, ebene) in [("Vorn", Ebene.vorn), ("Mitte", .mitte), ("Hinten", .hinten)] {
    let l = s.appendingPathComponent("\(name).imagestacklayer")
    json(["info": info], l.appendingPathComponent("Contents.json"))
    let set = l.appendingPathComponent("Content.imageset")
    var bilder: [[String: Any]] = []
    for k in skalen {
      let datei = "\(name.lowercased())\(k == 1 ? "" : "@\(k)x").png"
      schreib(zeichne(b * k, h * k, ebene), set.appendingPathComponent(datei))
      bilder.append(["filename": datei, "idiom": "tv", "scale": "\(k)x"])
    }
    json(["info": info, "images": bilder], set.appendingPathComponent("Contents.json"))
  }
}
for (name, b, h) in [("Top Shelf Image.imageset", 1920, 720), ("Top Shelf Image Wide.imageset", 2320, 720)] {
  let set = marke.appendingPathComponent(name)
  var bilder: [[String: Any]] = []
  for k in [1, 2] {
    let datei = "oben\(k == 1 ? "" : "@\(k)x").png"
    schreib(zeichne(b * k, h * k, .alles, schrift: true), set.appendingPathComponent(datei))
    bilder.append(["filename": datei, "idiom": "tv", "scale": "\(k)x"])
  }
  json(["info": info, "images": bilder], set.appendingPathComponent("Contents.json"))
}
/* iPhone und iPad: ein Bild 1024 × 1024, ohne Durchsicht */
let ios = wurzel.appendingPathComponent("AppIcon.appiconset")
schreib(zeichne(1024, 1024, .alles), ios.appendingPathComponent("symbol.png"))
json(["info": info, "images": [["filename": "symbol.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]], ios.appendingPathComponent("Contents.json"))
print("fertig:", wurzel.path)
