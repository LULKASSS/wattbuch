/* Setzt das App-Symbol und das Top-Shelf-Bild zusammen: Himmel mit Wolke (hinten), Hügel (Mitte), Fuchs auf dem Rad (vorn).
   Aufruf aus dem Repo-Ordner: swift apple/scripts/symbol.swift
   Schreibt den Asset-Katalog für iPhone und Apple TV und build/icon.icns, build/icon.ico für Mac und Windows.
   Die vier Bilder in apple/scripts/symbol/ kommen aus Higgsfield (30.12.2026, von Lukas gewählt: „Hügel“). */
import AppKit
import ImageIO
import UniformTypeIdentifiers

let wurzel = URL(fileURLWithPath: "apple/Wattbuch/Assets.xcassets"), quelle = URL(fileURLWithPath: "apple/scripts/symbol"), RGB = CGColorSpace(name: CGColorSpace.sRGB)!
func lade(_ n: String) -> CGImage { CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(quelle.appendingPathComponent(n) as CFURL, nil)!, 0, nil)! }
let fuchs = lade("fuchs.png"), huegel = lade("huegel.png"), himmel = lade("himmel.jpg"), wolke = lade("wolke.png")
func farbe(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a) }
func blatt(_ b: Int, _ h: Int, dicht: Bool = false) -> CGContext {
  let c = CGContext(data: nil, width: b, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: RGB, bitmapInfo: (dicht ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
  c.interpolationQuality = .high; return c
}

/* Oberkante des Hügels je Spalte, von oben gemessen, in Anteilen der Bildbreite */
let kante: [CGFloat] = {
  let b = 600, h = b * huegel.height / huegel.width, c = blatt(b, h); c.draw(huegel, in: CGRect(x: 0, y: 0, width: b, height: h))
  let d = c.data!.assumingMemoryBound(to: UInt8.self), z = c.bytesPerRow
  return (0..<b).map { x in CGFloat((0..<h).first { d[$0 * z + x * 4 + 3] > 128 } ?? h) / CGFloat(b) }
}()
/* wo die Räder im Bild des Fuchses stehen (Anteile, von oben) */
let RAD_H = CGPoint(x: 0.287, y: 0.972), RAD_V = CGPoint(x: 0.735, y: 0.884)

/* Aufbau eines Bildes: Kante des Fuchs-Quadrats und seine linke obere Ecke, Breite des Hügels, Wolken (Mitte, Breite), alles in Anteilen der Höhe */
struct Aufbau { var fuchs: CGFloat, ecke: CGPoint, huegel: CGFloat, wolken: [(CGPoint, CGFloat)] }
enum Ebene { case hinten, mitte, vorn }

func zeichne(_ b: Int, _ h: Int, _ ebene: Ebene, _ a: Aufbau) -> CGImage {
  let W = CGFloat(b), H = CGFloat(h), c = blatt(b, h, dicht: ebene == .hinten)
  func male(_ i: CGImage, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) { let hh = w * CGFloat(i.height) / CGFloat(i.width); c.draw(i, in: CGRect(x: x, y: H - y - hh, width: w, height: hh)) }
  let s = a.fuchs * H, e = CGPoint(x: a.ecke.x * H, y: a.ecke.y * H)
  let r1 = CGPoint(x: e.x + RAD_H.x * s, y: e.y + RAD_H.y * s), r2 = CGPoint(x: e.x + RAD_V.x * s, y: e.y + RAD_V.y * s)
  switch ebene {
  case .hinten:
    let k = max(W / CGFloat(himmel.width), H / CGFloat(himmel.height)), bb = CGFloat(himmel.width) * k; male(himmel, W - bb, 0, bb)
    for (m, w) in a.wolken { let w = w * H; male(wolke, m.x * H - w / 2, m.y * H - w / 2, w) }
  case .mitte:
    /* die Stelle des Hügels suchen, deren Hang zu den Rädern passt */
    let hb = a.huegel * H, n = CGFloat(kante.count), weite = (r2.x - r1.x) / hb, fall = (r1.y - r2.y) / hb
    func y(_ x: CGFloat) -> CGFloat { kante[min(kante.count - 1, max(0, Int(x * n)))] }
    let x0 = stride(from: CGFloat(0.02), to: 0.98 - weite, by: 0.002).min { abs(y($0) - y($0 + weite) - fall) < abs(y($1) - y($1 + weite) - fall) }!
    let links = r1.x - x0 * hb, oben = r1.y - y(x0) * hb - H * 0.006
    male(huegel, links, oben, hb)
    /* reicht das Bild nicht bis unten, geht seine letzte Zeile weiter */
    let unten = oben + hb * CGFloat(huegel.height) / CGFloat(huegel.width)
    if unten < H, let z = huegel.cropping(to: CGRect(x: 0, y: huegel.height - 2, width: huegel.width, height: 2)) { c.draw(z, in: CGRect(x: links, y: 0, width: hb, height: H - unten + 1)) }
    /* Schatten der Räder, nur auf dem Hügel */
    c.saveGState(); c.setBlendMode(.sourceAtop); c.translateBy(x: (r1.x + r2.x) / 2 - s * 0.05, y: H - (r1.y + r2.y) / 2 - s * 0.03); c.rotate(by: atan2(r1.y - r2.y, r2.x - r1.x)); c.scaleBy(x: 1, y: 0.13)
    c.drawRadialGradient(CGGradient(colorsSpace: RGB, colors: [farbe(0x1C3B16, 0.62), farbe(0x1C3B16, 0.34), farbe(0x1C3B16, 0)] as CFArray, locations: [0, 0.55, 1])!, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: s * 0.44, options: [])
    c.restoreGState()
  case .vorn: male(fuchs, e.x, e.y, s)
  }
  return c.makeImage()!
}
func alles(_ b: Int, _ h: Int, _ a: Aufbau, schrift: CGFloat? = nil) -> CGImage {
  let c = blatt(b, h, dicht: true), r = CGRect(x: 0, y: 0, width: b, height: h), H = CGFloat(h)
  for e in [Ebene.hinten, .mitte, .vorn] { c.draw(zeichne(b, h, e, a), in: r) }
  if let x = schrift {
    let f = NSFont.systemFont(ofSize: H * 0.17, weight: .bold, width: .expanded)
    let z = CTLineCreateWithAttributedString(NSAttributedString(string: "Wattbuch", attributes: [.font: f, .foregroundColor: NSColor(cgColor: farbe(0x0B2A3A))!, .kern: -H * 0.005]))
    c.textPosition = CGPoint(x: x * H, y: H * 0.56); CTLineDraw(z, c)
  }
  return c.makeImage()!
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

let quadrat = Aufbau(fuchs: 0.93, ecke: CGPoint(x: 0.025, y: 0.03), huegel: 1.9, wolken: [(CGPoint(x: 0.86, y: 0.2), 0.27)])
let fernseher = Aufbau(fuchs: 0.88, ecke: CGPoint(x: 0.38, y: 0.045), huegel: 2.6, wolken: [(CGPoint(x: 1.4, y: 0.24), 0.3), (CGPoint(x: 0.24, y: 0.34), 0.2)])
func oben(_ breit: CGFloat) -> Aufbau { Aufbau(fuchs: 0.84, ecke: CGPoint(x: breit * 0.62, y: 0.09), huegel: breit * 1.3, wolken: [(CGPoint(x: breit * 0.93, y: 0.26), 0.28), (CGPoint(x: breit * 0.53, y: 0.16), 0.17)]) }

/* tvOS: Symbol als Bildstapel (die Ebenen bewegen sich beim Auswählen), Top Shelf normal und breit */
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
    let l = s.appendingPathComponent("\(name).imagestacklayer"), set = l.appendingPathComponent("Content.imageset")
    json(["info": info], l.appendingPathComponent("Contents.json"))
    var bilder: [[String: Any]] = []
    for k in skalen {
      let datei = "\(name.lowercased())\(k == 1 ? "" : "@\(k)x").png"
      schreib(zeichne(b * k, h * k, ebene, fernseher), set.appendingPathComponent(datei)); bilder.append(["filename": datei, "idiom": "tv", "scale": "\(k)x"])
    }
    json(["info": info, "images": bilder], set.appendingPathComponent("Contents.json"))
  }
}
for (name, b, h) in [("Top Shelf Image.imageset", 1920, 720), ("Top Shelf Image Wide.imageset", 2320, 720)] {
  let set = marke.appendingPathComponent(name), breit = CGFloat(b) / CGFloat(h)
  var bilder: [[String: Any]] = []
  for k in [1, 2] {
    let datei = "oben\(k == 1 ? "" : "@\(k)x").png"
    schreib(alles(b * k, h * k, oben(breit), schrift: breit * 0.075), set.appendingPathComponent(datei)); bilder.append(["filename": datei, "idiom": "tv", "scale": "\(k)x"])
  }
  json(["info": info, "images": bilder], set.appendingPathComponent("Contents.json"))
}
/* iPhone und iPad: ein Bild 1024 × 1024, ohne Durchsicht */
let ios = wurzel.appendingPathComponent("AppIcon.appiconset"), symbol = alles(1024, 1024, quadrat)
schreib(symbol, ios.appendingPathComponent("symbol.png"))
json(["info": info, "images": [["filename": "symbol.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]], ios.appendingPathComponent("Contents.json"))

/* Mac: abgerundet mit Rand und Schatten, wie Apple es vorgibt (824 von 1024). Windows: abgerundet bis an den Rand. */
func rund(_ g: Int, rand: CGFloat, schatten: Bool) -> CGImage {
  let G = CGFloat(g), c = blatt(g, g), r = CGRect(x: 0, y: 0, width: G, height: G).insetBy(dx: G * rand, dy: G * rand), p = CGPath(roundedRect: r, cornerWidth: r.width * 0.225, cornerHeight: r.width * 0.225, transform: nil)
  if schatten { c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -G * 0.01), blur: G * 0.022, color: farbe(0, 0.3)); c.addPath(p); c.setFillColor(farbe(0x9CC9E2)); c.fillPath(); c.restoreGState() }
  c.addPath(p); c.clip(); c.draw(symbol, in: r); return c.makeImage()!
}
let build = URL(fileURLWithPath: "build"), satz = FileManager.default.temporaryDirectory.appendingPathComponent("wattbuch.iconset")
try? FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
for g in [16, 32, 128, 256, 512] { for k in [1, 2] { schreib(rund(g * k, rand: 100.0 / 1024, schatten: true), satz.appendingPathComponent("icon_\(g)x\(g)\(k == 1 ? "" : "@2x").png")) } }
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil"); p.arguments = ["-c", "icns", satz.path, "-o", build.appendingPathComponent("icon.icns").path]; try! p.run(); p.waitUntilExit()
try? FileManager.default.removeItem(at: satz)
/* ICO: Kopf, je Größe ein Eintrag, dann die Bilder als PNG */
func png(_ i: CGImage) -> Data { let d = NSMutableData(), z = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil)!; CGImageDestinationAddImage(z, i, nil); CGImageDestinationFinalize(z); return d as Data }
func klein<T: FixedWidthInteger>(_ x: T) -> Data { withUnsafeBytes(of: x.littleEndian) { Data($0) } }
let groessen = [16, 24, 32, 48, 64, 128, 256], daten = groessen.map { png(rund($0, rand: 0, schatten: false)) }
var ico = klein(UInt16(0)) + klein(UInt16(1)) + klein(UInt16(groessen.count)), stelle = 6 + 16 * groessen.count
for (g, d) in zip(groessen, daten) { ico += Data([UInt8(g % 256), UInt8(g % 256), 0, 0]) + klein(UInt16(1)) + klein(UInt16(32)) + klein(UInt32(d.count)) + klein(UInt32(stelle)); stelle += d.count }
for d in daten { ico += d }
try! ico.write(to: build.appendingPathComponent("icon.ico"))
print("fertig")
