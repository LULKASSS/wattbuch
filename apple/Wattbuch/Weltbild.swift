/* Die Ansicht der Welt: liegt hinter allem und folgt dem Zustand der Fahrt (gebaut in `Welt/`) */
import SwiftUI
import RealityKit
import WattbuchKern

struct Weltbild: View {
  @Environment(Modell.self) private var m
  @State private var szene = Weltszene()
  @State private var stufe = 1
  @State private var steht = false   // die erste Welt ist gebaut
  @State private var gezeichnet = 0   // zählt hoch, sobald die Kamera der Ansicht ihre ersten Bilder gemacht hat
  var body: some View {
    /* Die Welt rechnet kleiner als der Schirm und wird hochgezogen, siehe `Stufe.bild`; aufgerundet, sonst bleibt am Rand ein dunkler Strich */
    GeometryReader { g in let f = Stufe.alle[stufe].bild
      welt.frame(width: (g.size.width * f).rounded(.up), height: (g.size.height * f).rounded(.up)).scaleEffect(1 / f).frame(width: g.size.width, height: g.size.height)
        .onAppear { szene.seiten = g.size.width / max(1, g.size.height) }.onChange(of: g.size) { _, n in szene.seiten = n.width / max(1, n.height) }
    }
    .clipped()
    .overlay { if !steht { Kulisse().transition(.opacity) } }.animation(.easeInOut(duration: 0.9), value: steht)
    .task(id: (m.bahn?.id ?? "") + (m.bahn?.rev == true ? "<" : ">")) { if let b = m.bahn { if szene.bereit { try? await Task.sleep(for: .milliseconds(350)) }; if !Task.isCancelled { await szene.lade(b); if szene.bereit { steht = true } } } }   // beim schnellen Durchschalten nur die Runde bauen, auf der man stehen bleibt
    .allowsHitTesting(false)
  }
  private var welt: some View {
    RealityView { inhalt in
      inhalt.camera = .virtual
      szene.neueAnsicht(); szene.gezeichnet = { gezeichnet += 1 }; inhalt.add(szene.wurzel); stufe = szene.stufe; szene.neueStufe = { stufe = $0 }
      szene.abo = inhalt.subscribe(to: SceneEvents.Update.self) { e in szene.bild(dt: e.deltaTime, z: m.z) }
    } update: { inhalt in
      let an = gezeichnet > 0 && szene.warm && Stufe.alle[stufe].licht > 0; if an == szene.leuchtet { return }
      szene.leuchtet = an; inhalt.renderingEffects.customPostProcessing = an ? .effect(Leuchten(werk: szene.leuchten)) : .none
    }
  }
}
