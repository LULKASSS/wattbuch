/* Start beim ersten Tritt. Schwelle gegen Fehlstarts (Rolle rollt nach, kurz aufgestiegen):
   3 s am Stück mindestens 40 W, mit bekannter Trittfrequenz zusätzlich mindestens 40 U/min.
   Nach einer Runde muss die Leistung erst 10 s unter 5 W liegen, damit Ausrollen keine neue Runde startet.
   Im Countdown (nur wenn der Tritt ihn ausgelöst hat): 1 s unter 10 W bricht ab. */
public struct TrittStart: Sendable {
  private var an = 0.0, ruhe = 0.0
  public private(set) var scharf = true
  public init() {}
  /* Nach einer Runde: erst wieder scharf, wenn Ruhe war */
  public mutating func entschaerfen() { scharf = false; ruhe = 0; an = 0 }
  /* dt in Sekunden; true, wenn der Countdown starten soll */
  public mutating func tritt(_ pow: Double?, _ cad: Double?, _ dt: Double) -> Bool {
    let p = pow ?? 0
    if !scharf { ruhe = p < 5 ? ruhe + dt : 0; if ruhe >= 10 { scharf = true }; return false }
    let ok = p >= 40 && (cad == nil || cad! >= 40)
    an = ok ? an + dt : 0
    if an >= 3 { an = 0; return true }
    return false
  }
}
public struct CountAbbruch: Sendable {
  private var still = 0.0
  public init() {}
  public mutating func pruefe(_ pow: Double?, _ dt: Double) -> Bool { still = (pow ?? 0) < 10 ? still + dt : 0; return still >= 1 }
}
