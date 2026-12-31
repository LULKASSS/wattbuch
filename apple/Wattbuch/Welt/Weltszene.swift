/* Die Welt hinter Lobby und Fahrt am Apple TV, dieselbe wie in der Mac-App (Wunsch von Lukas, 30.12.2026). In der Vorschau
   fliegt die Kamera langsam und halb herangezoomt an der Strecke entlang, die Straße leuchtet. Beim Countdown geht es im
   Sturzflug hinter den Fuchs, in der Fahrt folgt sie ihm. Während der Fahrt wandert das Licht vom Tag über den Abend in die
   Nacht und zurück. Sprünge (andere Runde, Ende der Vorschau) gehen durch Dunst, nie durch ein Schwarzbild. */
import RealityKit
import Metal
import WattbuchKern

/* Detailstufen, die von selbst greifen: Schafft das Gerät keine 45 Bilder je Sekunde, geht es eine Stufe hinunter.
   K = wie früh das Gelände feiner wird, baeume = Umkreis des Waldes, fern = bis dahin stehen dahinter noch große Bäume,
   fein = bis dahin die feinen Modelle, klein = wie weit Gras und Blumen reichen, bild = Bildgröße der Welt gegen den Schirm
   (in 4K kosten vor allem die Bildpunkte; Schrift und Oberfläche bleiben scharf), licht = 2 Schein und Sonnenstrahlen,
   1 nur Schein, 0 keins von beidem (`Leuchten`) */
struct Stufe: Sendable { var K: Double, sicht: Double, baeume: Double, fern: Double, fein: Double, klein: Double, bild: Double, licht: Int
  static let alle = [Stufe(K: 1.35, sicht: 5200, baeume: 800, fern: 3600, fein: 110, klein: 1.1, bild: 0.8, licht: 2), Stufe(K: 1.15, sicht: 4200, baeume: 600, fern: 2800, fein: 85, klein: 1, bild: 0.67, licht: 2),
                     Stufe(K: 1.0, sicht: 3200, baeume: 420, fern: 1800, fein: 60, klein: 0.8, bild: 0.5, licht: 1), Stufe(K: 0.85, sicht: 2400, baeume: 300, fern: 1000, fein: 45, klein: 0.6, bild: 0.42, licht: 0)] }

/* Alles, was zu einer Strecke gehört */
@MainActor final class Land {
  let k: Kurve, form: Gelaendeform, gel: Gelaende, str: Strasse, bau: Bau, leben: Leben, wurzel = Entity(), start: Double, rund: Bool, endlos: Bool
  private init(_ r: Roh, _ d: Dinge, endlos: Bool) {
    k = r.form.k; form = r.form; gel = Gelaende(r.form, d.stoffe.boden); str = Strasse(r.strasse, ziel: r.ziel, d.stoffe); bau = Bau(r.plan, d); leben = Leben(r.form, r.plan.szenen, d, tore: r.plan.tore); rund = r.form.k.rund; self.endlos = endlos
    /* Los geht der Flug ein Stück vor der ersten schönen Stelle, sonst am Start */
    start = r.plan.szenen.first { [.bruecke, .dorf, .viadukt, .tunnel, .windrad].contains($0.art) && $0.s > 420 }.map { $0.s - 380 } ?? 0
    for e in [gel.wurzel, str.wurzel, bau.wurzel, leben.wurzel] { wurzel.addChild(e) }
  }
  private struct Roh: Sendable { var form: Gelaendeform, plan: Bauplan, strasse: Strassenbau, ziel: Double }
  static func baue(_ rt: Bahn) async -> Land? {
    guard let d = await Dinge.lade() else { return nil }; let kat = d.katalog, endlos = rt.id == "frei"
    let r = await Task.detached(priority: .userInitiated) { () -> Roh in
      let k = weltkurve(rt), sz = szenen(rt, k), l = landschaft(rt.id, rt.gain / max(1, rt.dist / 1000), k.max[1] - k.min[1])
      let senken = sz.filter { $0.art == .bruecke }.map { e in let o = k.ort(e.mitte); return Senke(x: o.p.x, z: o.p.z, tx: o.t.x, tz: o.t.z, tief: 11) }
      var h: UInt32 = 7; for c in rt.id.utf16 { h = h &* 31 &+ UInt32(c) }
      let form = Gelaendeform(k, Naehe(k), saat: Double(h % 1000), l, senken); var tore = endlos ? [] : [rt.dist - 10]; if let a = anstiege(rt).max(by: { $0.gain < $1.gain }) { tore += [a.s, a.top] }
      return Roh(form: form, plan: Bauplan(form, sz, kat, id: rt.id, tore: tore.filter { $0 > 0 && $0 < k.len }), strasse: Strassenbau(k), ziel: endlos ? -9e6 : rt.dist - 10)
    }.value
    return Land(r, d, endlos: endlos)
  }
  func schliesse() { gel.schliesse(); bau.schliesse(); wurzel.removeFromParent() }

  func wo(_ s: Double) -> Double { endlos && k.len > 0 ? (s.truncatingRemainder(dividingBy: k.len) + k.len).truncatingRemainder(dividingBy: k.len) : min(max(s, 0), k.len) }
  func an(_ s: Double, _ q: Double = 0) -> V3 { k.ort(wo(s), q).p }
  func tangente(_ s0: Double) -> V3 { let s = wo(s0), (i, _) = stelle(k, s); return normiert(k.ort(s).t + V3(0, (k.y[i + 1] - k.y[i]) / k.ds, 0)) }
  func kruemmung(_ s: Double) -> Double { let (i, f) = stelle(k, wo(s)); return mische(k.c[i], k.c[i + 1], f) }
  func spur(_ s: Double) -> Double { 2.1 - leben.schlenker(wo(s)) }

  /* ---------- Vorschau: Mittel der Straße um s, damit der Flug nicht jede Kurve mitmacht ---------- */
  private func mittel(_ s: Double) -> V3 {
    var m = V3.zero; for i in -4...4 { let x = s + Double(i) * 45, w = rund ? (x.truncatingRemainder(dividingBy: k.len) + k.len).truncatingRemainder(dividingBy: k.len) : min(max(x, 0), k.len); m += k.ort(w).p; if !rund && w != x { m += tangente(w) * (x - w) } }; return m / 9
  }
  func flugPose(_ s: Double, _ uhr: Double) -> (V3, V3) {
    var l = mittel(s + 280), p = mittel(s - 150); let v = V3(l.x - p.x, 0, l.z - p.z), d = max(simd_length(v), 1), seit = sin(uhr * 0.07) * 70, n = v / d
    p += V3(-n.z, 0, n.x) * seit; p.y = max(p.y + 88, form.hoehe(p.x, p.z, 16) + 50, form.hoehe(p.x + n.x * 90, p.z + n.z * 90, 16) + 40); l.y = mische(l.y, p.y - 88, 0.5) + 4; return (p, l)
  }
  /* Hinter dem Fuchs. Die Kamera gleicht die Steigung nur zur Hälfte aus: bergauf steigt die Straße im Bild sichtbar an */
  func verfolger(_ s: Double) -> (V3, V3) {
    let t = tangente(s), q = mische(0.75, spur(s), 0.35), v = normiert(V3(t.x, 0, t.z)), hinten = s > 6.4 || endlos ? an(s - 6.4, q) : an(0, q) + v * (s - 6.4) + V3(0, t.y * (s - 6.4), 0)
    var p = hinten; p.y = max(p.y, an(s).y - 6.4 * max(0, t.y)) + 2.7
    let s2 = endlos ? s + 19 : min(s + 19, k.len), y0 = an(s).y; var l = an(s2, 0.9); l.y -= 0.35 + (l.y - y0) * 0.55; if s2 - s < 19 { l += v * (19 - (s2 - s)) }; return (p, l)
  }
}

/* So weit hebt sich das Bild in der Fahrt (Anteil der Höhe), damit der Fuchs über dem Tacho fährt; am Mac heißt es `hoch` */
private let HEBT = 0.125

@MainActor final class Weltszene {
  let wurzel = Entity(); private let kamera = Entity(), linse = Entity(), himmel = ModelEntity(), wolkenhalt = Entity(), ich = Figur(geist: false), rivale = Figur(geist: true), kegel = ModelEntity()
  private var land: Land?, dinge: Dinge?, wolken: [Vorrat?] = [], luft: Luft?, wolke: [(t: Int, x: Double, z: Double, y: Double, g: Double, w: Double)] = []
  var abo: EventSubscription?, seiten = 16.0 / 9
  private(set) var stufe = 1 { didSet { if stufe != oldValue { neueStufe?(stufe) } } }; var neueStufe: ((Int) -> Void)?; private var bilder = 0, zeit = 0.0; private(set) var bildrate = 60.0
  private var flug = 0.0, sturz = 0.0, uhr = 0.0, neuSeit = 0.0, sAnz = 0.0, qVor = 0.0, neige = 0.0, dunkel = 0.0, gsVor: Double?, gv = 0.0, vor = Phase.lobby
  private var camP = V3(0, 300, 0), camL = V3.zero, oP = V3.zero, oL = V3.zero, schub = 0.22, hoch = 0.0, fov = 44.0, roll = 0.0, sicht = 3000.0
  /* Sprung durch den Dunst: steigt, dann `tu`, wartet, bis dort etwas steht, und klart wieder auf */
  private var nebel = 0.0, sprung: (() -> Void)?, wartet = 0.0
  var bereit: Bool { land != nil }
  /* Schein und Sonnenstrahlen; `Weltbild` hängt es an das Bild, solange die Stufe es hergibt. RealityKit hängt es an die
     Kamera und stürzt ab, wenn sie noch nie gezeichnet hat: darum erst, wenn sie `warm` ist; `gezeichnet` sagt Bescheid */
  let leuchten = Leuchtwerk(); var leuchtet = false, gezeichnet: (() -> Void)?; private var bisher = 0; var warm: Bool { bisher >= 30 }
  func neueAnsicht() { leuchtet = false; bisher = 0 }

  #if DEBUG
  /* für den Prüfstand: feste Stufe, Vorschau an einer Stelle */
  var stufeFest: Int { get { stufe } set { stufe = newValue } }; func stelleFlug(_ s: Double) { if let l = land { flug = s; (camP, camL) = l.flugPose(s, uhr) } }
  #endif
  init() {
    for e in [kamera, himmel, wolkenhalt, ich.wurzel, rivale.wurzel] as [Entity] { wurzel.addChild(e) }; kamera.addChild(linse); ich.wurzel.isEnabled = false; rivale.wurzel.isEnabled = false
    /* Weit hinten Türme, dicht über den Bergen und ungleich verteilt, davor und darüber einzelne kleine Wolken; gewürfelt wie am Mac */
    var x: UInt32 = 21; func rr() -> Double { x = x &* 1664525 &+ 1013904223; return Double(x) / 4294967296 }
    func da(_ t: Int, _ a: Double, _ d: Double, _ y: Double, _ g: Double) { wolke.append((t, cos(a) * d, sin(a) * d, y, g, (rr() - 0.5) * 1.3)) }
    for i in 0..<11 { let a = (Double(i) + rr() * 0.9) / 11 * 6.283, d = 2.15 + rr() * 0.5, y = 0.10 + rr() * 0.10; da(i % 3, a, d, y, 0.068 + rr() * 0.050) }
    for i in 0..<13 { let d = 1.15 + rr() * 0.9, a = (Double(i) + rr() * 0.8) / 13 * 6.283, y = 0.26 + rr() * 0.34 + d * 0.06; da(3 + i % 2, a, d, y, 0.026 + rr() * 0.030) }
    if let g = MTLCreateSystemDefaultDevice() { leuchten.bereite(g) }
  }
  private func richteEin(_ d: Dinge) {
    dinge = d; let s = d.stoffe; himmel.model = ModelComponent(mesh: .generateSphere(radius: 1), materials: [s.himmelstoff]); himmel.scale = F3(repeating: 9000)
    wolken = ["turm1", "turm2", "turm3", "wolke3", "wolke1"].map { d.vorrat(d.katalog[$0], .ohne, .ohne, wolke: true) }; for v in wolken { if let v { wolkenhalt.addChild(v.e) } }
    let luft = Luft(s, kamera: kamera); self.luft = luft; wurzel.addChild(luft.wurzel)
    if let n = s.fleckNetz { kegel.model = ModelComponent(mesh: n, materials: [s.kegel]); kegel.position = [0, 0.06, -7.2]; kegel.scale = [2.1, 1, 6.4]; ich.wurzel.addChild(kegel) }
    /* Bis die erste Welt steht, ist schon Himmel da, nie Schwarz */
    let T = s.tafel; T.setze(Tageslicht.nach(120), dunkel: 0, gross: 0.02); T[.dunst] = F4(25, 1, 0, 0); T.fertig()
  }
  /* Neue Runde: neben der Oberfläche bauen, erst zeigen, wenn dort etwas steht */
  func lade(_ bahn: Bahn) async {
    #if DEBUG
    let ab = ContinuousClock.now; func messe(_ was: String) { print("Welt laden:", was, Int(ab.duration(to: .now) / .milliseconds(1)), "ms") }
    #else
    func messe(_ was: String) {}
    #endif
    let figur = Task { await Figur.lade() }
    if dinge == nil, let d = await Dinge.lade() { richteEin(d) }; guard let d = dinge else { return }; messe("Stoffe und Dinge")
    guard let neu = await Land.baue(bahn), !Task.isCancelled else { return }; messe("Land"); let (p, _) = neu.flugPose(neu.start, 0), G = Stufe.alle[stufe], o = neu.an(neu.start); neu.wurzel.isEnabled = false; wurzel.addChild(neu.wurzel)
    for i in 0..<300 { neu.gel.update(p, K: G.K, sicht: 9000, dt: 0); neu.bau.update(o.x, o.z, SIMD2(neu.tangente(neu.start).x, neu.tangente(neu.start).z), G, hinten: 330); if i > 4 && neu.gel.offen == 0 && (neu.bau.offen < 12 || i > 120) { break }; try? await Task.sleep(for: .milliseconds(12)); if Task.isCancelled { neu.schliesse(); return } }
    messe("Kacheln"); if !ich.da { await figur.value; ich.ziehAn(d.stoffe); rivale.ziehAn(d.stoffe) }; messe("Fuchs")
    let tausche = { [self] in land?.schliesse(); land = neu; neu.wurzel.isEnabled = true; neu.bau.zeige(); flug = neu.start; sAnz = 0; neuSeit = uhr; (camP, camL) = neu.flugPose(flug, uhr); vor = .lobby }
    if land == nil { tausche(); nebel = 1; wartet = 0.2 } else { blende(tausche) }
  }
  private func blende(_ tu: @escaping () -> Void) { if let alt = sprung { alt() }; sprung = tu }
  private func dunst(_ dt: Double) {
    if let tu = sprung { nebel = min(1, nebel + dt / 0.45); if nebel >= 1 { sprung = nil; tu(); wartet = 1.6 } }
    else if wartet > 0 { wartet -= dt; if wartet < 1.45, let l = land, l.gel.offen == 0 { wartet = 0 } } else if nebel > 0 { nebel = max(0, nebel - dt / 0.8) }
  }

  /* Ein Bild: dt in Sekunden, z = Zustand der Fahrt */
  func bild(dt: Double, z: Zustand) {
    guard let L = land, let d = dinge else { return }; let k = L.k, S = d.stoffe, G = Stufe.alle[stufe], lobby = z.phase == .lobby
    uhr += dt; dunst(dt); messe(dt, z.phase == .ride); func nach(_ r: Double) -> Double { 1 - exp(-dt * r) }
    if z.phase == .count && vor != .count {
      sturz = 0; oP = camP; oL = camL; sAnz = 0
      /* Ist die Vorschau weit weg vom Start, erst durch den Dunst dorthin, dann hinunter */
      if simd_distance(L.verfolger(0).0, camP) > 900 { blende { [self] in if vor == .count, let l = land { (camP, camL) = l.flugPose(0, uhr); oP = camP; oL = camL } } }
    }
    if lobby && vor != .lobby { flug = L.wo(sAnz); sAnz = 0; L.leben.raeume() }; vor = z.phase
    let faehrt = z.phase == .ride && !z.pause; var zielSchub = 0.22, zielHoch = 0.0, zielFov = 44.0, zielRoll = 0.0, tag = L.form.land.tag, s = 0.0
    if lobby {
      flug += dt * 17; if flug > k.len { if L.rund { flug -= k.len } else { flug = k.len; if sprung == nil && nebel == 0 { blende { [self] in if vor == .lobby, let l = land { flug = 0; (camP, camL) = l.flugPose(0, uhr) } } } } }
      let (p, l) = L.flugPose(flug, uhr); camP += (p - camP) * nach(1.6); camL += (l - camL) * nach(1.6); s = flug
    } else if z.phase == .count {
      let e0 = sprung == nil ? min(1, sturz + dt / 2.6) : 0; sturz = e0; let e = e0 < 0.5 ? 4 * e0 * e0 * e0 : 1 - pow(-2 * e0 + 2, 3) / 2, (p, l) = L.verfolger(0); tag = mische(tag, 120, e)
      if sprung == nil { camP = mische(oP, p, e) + HOCH * (sin(e * .pi) * 26); camL = mische(oL, l, e) } else { s = flug }; zielSchub = mische(0.22, 0, e); schub = zielSchub; zielHoch = HEBT * e; hoch = zielHoch; zielFov = mische(44, 58, e); fov = zielFov
    } else {
      /* zwischen den Takten (zehn pro Sekunde) weiterrollen, damit die Fahrt nicht ruckelt */
      if faehrt { sAnz += z.v * dt; sAnz += (z.s - sAnz) * (abs(z.s - sAnz) > 60 ? 1 : nach(4)) } else { sAnz = z.s }
      s = L.endlos ? max(sAnz, 0) : min(max(sAnz, 0), k.len); let (p, l) = L.verfolger(s), sprang = simd_distance(p, camP) > 60; camP += (p - camP) * (sprang ? 1 : nach(7)); camL += (l - camL) * (sprang ? 1 : nach(9))
      if z.phase == .done { zielSchub = 0.2 } else { zielSchub = 0; zielHoch = HEBT }; zielFov = 58 + min(12, max(0, z.v - 6)) * 1.5; zielRoll = min(0.18, max(-0.18, -L.kruemmung(s + 6) * 18)); tag = 120 + z.t   // unten in der Mitte steht der Tacho, der Fuchs fährt darüber; nach der Fahrt steht links das Ergebnis
    }
    schub = mische(schub, zielSchub, nach(3)); hoch = mische(hoch, zielHoch, nach(3)); fov = mische(fov, zielFov, nach(3)); roll = mische(roll, zielRoll, nach(2.5)); sicht = mische(sicht, lobby ? G.sicht * 1.05 : G.sicht * 0.6, nach(2.5))
    kamera.look(at: F3(camL), from: F3(camP), relativeTo: nil); if abs(roll) > 0.001 { kamera.orientation *= simd_quatf(angle: Float(roll), axis: [0, 0, 1]) }
    stelleLinse(lobby ? 2 : 0.4); himmel.position = F3(camP)

    /* Tageszeit, Dunst, Licht */
    let so = L.wo(s), l = Tageslicht.nach(tag), auf = weich(0, 1.1, uhr - neuSeit), n2 = nebel * nebel; dunkel = mische(dunkel, lobby ? 0 : L.leben.tunnel(so), nach(6))
    let T = S.tafel; T.setze(l, dunkel: dunkel, gross: max(0.02, auf)); let strahl = lobby ? 0 : max(l.nacht, dunkel * 0.5), linie = (lobby ? 0.85 : z.phase == .count ? 0.85 * (1 - weich(0.35, 0.8, sturz)) : 0) * (1 - nebel)
    T[.dunst] = F4(Float(mische(sicht, 25, 1 - (1 - n2) * (1 - n2))), Float(mische(0.92, 1, min(1, nebel * 1.5))), Float(0.42 * (1 - l.nacht * 0.75) * (1 - dunkel)), Float(linie)); let an = leuchtet && G.licht > 0 && leuchten.bereit
    T[.mitte].z = Float((luft?.kraft.z ?? 0) * (1 - nebel)); T[.band] = F4(an ? BAND : 1, Float((luft?.kraft.x ?? 0) * (1 - nebel)), 0, 0); T[.mitte].w = Float(strahl * 0.55); T.fertig()
    /* Schein und Strahlen: wo die Sonne im Bild steht, wie viel von ihr da ist */
    let zur = kamera.orientation.inverse.act(F3(simd_normalize(V3(SONNE.x, 0.20, SONNE.z)))), wo = sonnenort(zu: V3(zur), fov: fov, seiten: seiten, schub: schub, hoch: hoch), gl = T[.glanz]
    leuchten.lage = Leuchtlage(strahlen: G.licht > 1, hell: Float((1 - l.nacht) * (1 - dunkel)), da: Float(wo.da * (1 - nebel)), sonne: SIMD2(Float(wo.x), Float(wo.y)), farbe: F3(gl.x, gl.y, gl.z))
    if !warm { bisher += 1; if warm { gezeichnet?() } }
    L.str.leuchtet = linie > 0.01; kegel.isEnabled = strahl > 0.02; wolkenZug(lobby ? 0.38 : z.phase == .count ? mische(0.38, 1, sturz) : 1)

    L.gel.update(camP, K: G.K, sicht: lobby || z.phase == .count ? 9000 : G.sicht * 1.6, dt: dt)
    let o = k.ort(so), v = V3(camL.x - camP.x, 0, camL.z - camP.z), oben = lobby || z.phase == .count && sturz < 0.6, blick = oben ? normiert(v) : o.t; L.bau.update(o.p.x, o.p.z, SIMD2(blick.x, blick.z), G, hinten: oben ? 330 : 45)

    /* Fahrer, Rivale */
    ich.wurzel.isEnabled = !lobby && ich.da
    if !lobby {
      let sf = z.phase == .count ? 0 : s, q = L.spur(sf), lenkt = dt > 0 && faehrt ? (q - qVor) / dt : 0; qVor = q; neige = mische(neige, min(0.4, max(-0.4, L.kruemmung(sf) * z.v * 1.6 + min(4, max(-4, lenkt)) * 0.10)), nach(7))
      setze(L, ich, sf, q, dt, faehrt ? z.v : 0, faehrt ? z.cad : 0, z.grade, neige, Float(L.leben.blick(so)))
    }
    let geistDa = (z.phase == .ride || z.phase == .done) && z.gs != nil; rivale.wurzel.isEnabled = geistDa && rivale.da
    if let gs = z.gs, geistDa {
      if let a = gsVor, faehrt, gs != a { gv = mische(gv, max(0, min(25, (gs - a) / 0.1)), 0.2) }   // Tempo des Rivalen aus seinem Weg je Takt
      gsVor = gs; let g = min(max(gs, 0), k.len); setze(L, rivale, g, 0.85 - L.leben.schlenker(g), faehrt ? dt : 0, gv, nil, 0, L.kruemmung(g) * gv * 1.6, 0)
    } else { gsVor = nil }

    L.leben.bild(z.pause ? 0 : dt, Leben.Lage(s: so, v: faehrt ? z.v : 0, faehrt: faehrt, nacht: l.nacht, dunkel: dunkel, endlos: L.endlos))
    /* Pollen, Blätter, Fahrtwind */
    luft?.bild(dt, von: F3(camP), blick: F3(camL - camP), dreh: kamera.orientation, Luft.Lage(v: z.v, faehrt: faehrt, pause: z.pause, nacht: l.nacht, dunkel: dunkel, hoch: z.phase == .ride || z.phase == .done ? 1 : z.phase == .count ? weich(0.6, 1, sturz) : 0))
  }
  /* Kommt das Gerät nicht mit, reicht die Sicht weniger weit (in Stufen, bis es wieder läuft); eine Lücke (App im Hintergrund) zählt nicht */
  private func messe(_ dt: Double, _ faehrt: Bool) {
    if dt > 0.5 { bilder = 0; zeit = 0; return }; bilder += 1; zeit += dt; if zeit < 5 { return }
    bildrate = Double(bilder) / zeit; bilder = 0; zeit = 0; if bildrate < 45 && uhr - neuSeit > 6 && stufe < Stufe.alle.count - 1 { stufe += 1 }
    #if DEBUG
    print("Welt:", Int(bildrate.rounded()), "Bilder/s, Stufe", stufe, "Leuchten", leuchten.messung, "Kacheln", land?.gel.kacheln ?? 0, "Dinge", land?.bau.dichte ?? 0)
    #endif
  }
  /* Eigene Abbildung: Die Mitte des Bildes rückt zur Seite und nach oben, ohne dass sich die Perspektive verzieht */
  private func stelleLinse(_ nah: Double) {
    let f = 1 / tan(fov * .pi / 360); linse.components.set(ProjectiveTransformCameraComponent(projectionMatrix: simd_float4x4([Float(f / seiten), 0, 0, 0], [0, Float(f), 0, 0], [Float(-2 * schub), Float(-2 * hoch), 0, -1], [0, 0, Float(nah), 0])))
  }
  private func wolkenZug(_ tief: Double) {
    let D = 2600.0, zug = uhr * 0.0011, c = cos(zug), s = sin(zug); var l = [[simd_float4x4]](repeating: [], count: wolken.count)
    /* Die breite Seite zeigt immer ungefähr hierher */
    for w in wolke where w.t < l.count { let x = w.x * c - w.z * s, z = w.x * s + w.z * c, q = atan2(-z, -x) + w.w, g = Float(w.g * D), a = Float(cos(q)), b = Float(sin(q)); l[w.t].append(simd_float4x4([b * g, 0, -a * g, 0], [0, g, 0, 0], [a * g, 0, b * g, 0], [Float(camP.x + x * D), Float(camP.y + w.y * D * tief), Float(camP.z + z * D), 1])) }
    for (v, m) in zip(wolken, l) { v?.setze(m) }
  }
  /* Figur auf die Straße stellen: s = Stelle, q = Meter rechts der Mitte */
  private func setze(_ L: Land, _ f: Figur, _ s: Double, _ q: Double, _ dt: Double, _ v: Double, _ cad: Double?, _ grade: Double, _ neige: Double, _ blickt: Float) {
    let t = L.tangente(s), p = L.an(s, q) + V3(0, 0.12, 0), quer = (L.spur(s + 1) - L.spur(s - 1)) / 2, r = V3(-t.z, 0, t.x)
    f.wurzel.look(at: F3(p + t + r * quer), from: F3(p), relativeTo: nil); f.lege(schraeg: Float(neige)); f.stelle(dt: Float(dt), v: Float(v), cad: cad.map { Float($0) }, grade: Float(grade), blickt: blickt)
  }
}
