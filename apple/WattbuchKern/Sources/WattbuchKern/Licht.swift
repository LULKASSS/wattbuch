/* Was am Licht der Welt reine Rechnung ist: Tageslauf, Fahrtwind und wo die Sonne im Bild steht. Wie `tageslicht` in
   src/buehne/welt/stoff.ts, `windstaerke` in luft.ts und `sonneImBild` in leuchten.ts. */
import Foundation

/* 0 Tag, 1 Abend, 2 Nacht, dazwischen gemischt; t = Sekunden der Fahrt. Ein Tag dauert 44 Minuten */
public struct Tageslicht: Sendable, Equatable {
  public var abend: Double, nacht: Double
  public init(abend: Double, nacht: Double) { self.abend = abend; self.nacht = nacht }
  public static func nach(_ t: Double) -> Tageslicht {
    let u = (t / 2640).truncatingRemainder(dividingBy: 1)
    return Tageslicht(abend: weich(0.10, 0.28, u) * (1 - weich(0.90, 1, u)), nacht: weich(0.42, 0.56, u) * (1 - weich(0.74, 0.88, u)))
  }
}
/* Fahrtwind: ab 27 km/h spürt man ihn, ab 54 ist er voll da (v in m/s) */
public func windstaerke(_ v: Double) -> Double { min(1, max(0, (v - 7.5) / 7.5)) }

/* Wo etwas weit Entferntes im Bild steht (0 … 1, y nach unten) und wie stark Strahlen von dort sind: hinter der Kamera 0,
   am Bildrand laufen sie aus. zu = Richtung im Maß der Kamera (x rechts, y hoch, −z voraus), fov = Bildwinkel in der Höhe,
   schub und hoch = so weit ist die Bildmitte verschoben (Anteil von Breite und Höhe) */
public func sonnenort(zu: SIMD3<Double>, fov: Double, seiten: Double, schub: Double, hoch: Double) -> (x: Double, y: Double, da: Double) {
  guard zu.z < -1e-6 else { return (0.5, 0.5, 0) }
  let f = 1 / tan(fov * .pi / 360), x = 0.5 + f / seiten * zu.x / -zu.z / 2 + schub, y = 0.5 - f * zu.y / -zu.z / 2 - hoch
  return (x, y, 1 - weich(0.55, 1.05, max(abs(x - 0.5), abs(y - 0.5))))
}
