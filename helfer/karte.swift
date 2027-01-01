/* Kartenhelfer für die Mac-App: macht Bilder von Apples Karte (Satellit oder schlicht) für die Karte aller Draußen-Fahrten.
   Electron selbst kennt keine Karte. Eigenes Programm, damit hier nichts eine Fahrt treffen kann; gestartet und befragt wird
   es nur von app/karte.cjs, gebaut von scripts/helfer.mjs. Apple erfährt dabei nur den angesehenen Ausschnitt, nie einen Weg.
   Frage: eine Zeile JSON {n, x, y, w, h, b, t, art, dunkel}: Ausschnitt der Welt als Quadrat von 0 bis 1 (Mercator, wie
   `aufKarte` in src/kern/spuren.ts), b × t Punkte, art „satellit“, „foto“ (ohne Namen) oder „karte“. Antwort: eine Zeile JSON {n, laenge}, danach so
   viele Bytes JPEG; geht es nicht, {n, fehler}. Ist die Eingabe zu Ende (App zu), endet auch der Helfer. */
import AppKit
@preconcurrency import MapKit

struct Frage: Decodable { let n: Int, x: Double, y: Double, w: Double, h: Double, b: Double, t: Double, art: String, dunkel: Bool }

func sag(_ kopf: [String: Any], _ bild: Data = Data()) {
  guard var aus = try? JSONSerialization.data(withJSONObject: kopf) else { return }
  aus.append(10); aus.append(bild); FileHandle.standardOutput.write(aus)
}
@MainActor func zeichne(_ f: Frage) {
  let welt = MKMapSize.world.width, zahlen = [f.x, f.y, f.w, f.h, f.b, f.t]
  guard zahlen.allSatisfy(\.isFinite), f.w > 0, f.h > 0, f.w <= 2, f.h <= 2, (40...4000).contains(f.b), (40...4000).contains(f.t) else { return sag(["n": f.n, "fehler": "Ausschnitt"]) }
  let o = MKMapSnapshotter.Options()
  o.mapRect = MKMapRect(x: f.x * welt, y: f.y * welt, width: f.w * welt, height: f.h * welt); o.size = CGSize(width: f.b, height: f.t)
  if f.art == "karte" { let k = MKStandardMapConfiguration(emphasisStyle: .muted); k.pointOfInterestFilter = .excludingAll; o.preferredConfiguration = k }
  else if f.art == "foto" { o.preferredConfiguration = MKImageryMapConfiguration() }
  else { let k = MKHybridMapConfiguration(); k.pointOfInterestFilter = .excludingAll; o.preferredConfiguration = k }
  o.appearance = NSAppearance(named: f.dunkel ? .darkAqua : .aqua)
  let s = MKMapSnapshotter(options: o)
  s.start(with: .main) { r, fehler in
    _ = s   // hält den Zeichner am Leben, bis er fertig ist
    var q = CGRect(origin: .zero, size: o.size)
    guard let r, let c = r.image.cgImage(forProposedRect: &q, context: nil, hints: nil), let d = NSBitmapImageRep(cgImage: c).representation(using: .jpeg, properties: [.compressionFactor: 0.82])
    else { return sag(["n": f.n, "fehler": fehler?.localizedDescription ?? "kein Bild"]) }
    sag(["n": f.n, "laenge": d.count], d)
  }
}
signal(SIGPIPE, SIG_IGN)
Thread.detachNewThread {
  while let z = readLine() {
    guard let f = try? JSONDecoder().decode(Frage.self, from: Data(z.utf8)) else { sag(["n": -1, "fehler": "Frage"]); continue }
    DispatchQueue.main.async { MainActor.assumeIsolated { zeichne(f) } }
  }
  exit(0)
}
RunLoop.main.run()
