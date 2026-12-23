/* Fahrten: links alle, rechts die, auf der der Fokus steht. Ein Klick geht hinüber zu „Nochmal fahren“ und „Löschen“,
   Zurück wieder in die Liste. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernfahrten: View {
  @Environment(Modell.self) private var m
  @State private var aktiv: String?
  @State private var blick: Modell.FahrtBlick?
  @State private var sicher = false
  @FocusState private var zeile: String?
  @FocusState private var tat: Int?
  private struct Monat: Identifiable { let id: Int, name: String, km: Double, fahrten: [FahrtKurz] }
  private var monate: [Monat] {
    let k = Calendar.current
    let g = Dictionary(grouping: m.fahrten) { f in let d = k.dateComponents([.year, .month], from: datum(f.start) ?? .distantPast); return (d.year ?? 0) * 100 + (d.month ?? 0) }
    return g.keys.sorted(by: >).map { id in let f = g[id]!; return Monat(id: id, name: datum(f[0].start).map { Fern.text($0, "MMMM yyyy") } ?? "", km: f.reduce(0) { $0 + $1.km }, fahrten: f) }
  }
  var body: some View {
    if m.fahrten.isEmpty { Text("Noch keine Fahrt").gross(64).frame(maxWidth: .infinity, maxHeight: .infinity) }
    else {
      HStack(alignment: .top, spacing: 70) {
        liste.frame(width: 690).focusSection()
        Group { if let b = blick { einzeln(b) } else { Color.clear } }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).focusSection()
      }
      .onAppear { if aktiv == nil { aktiv = m.fahrten.first?.id } }
      .onChange(of: zeile) { _, z in if let z { aktiv = z } }
      .onChange(of: tat) { _, t in if t != 1 { sicher = false } }
      .task(id: aktiv) {   // beim Durchlaufen nur die Fahrt laden, auf der man stehen bleibt
        sicher = false
        if blick != nil { try? await Task.sleep(for: .milliseconds(160)) }
        guard !Task.isCancelled, let a = aktiv else { return }
        let neu = m.fahrtBlick(a); withAnimation(.easeOut(duration: 0.2)) { blick = neu }
      }
    }
  }
  private var liste: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(alignment: .leading, spacing: 10) {
        ForEach(monate) { mo in
          HStack(alignment: .firstTextBaseline) { Text(mo.name).font(.sora(32, .semibold)); Spacer(); Text(fmt(mo.km) + " km").font(.manrope(26, .semibold)).foregroundStyle(Farbe.fg2) }.padding(.top, 22).padding(.horizontal, 26)
          ForEach(mo.fahrten) { f in
            Button { tat = f.routeId.flatMap { r in m.runden.firstIndex { $0.id == r } } == nil ? 1 : 0 } label: {
              HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 0) { Text(f.name).font(.manrope(31, .bold)); Text(Fern.wann(f.start)).font(.manrope(25)).foregroundStyle(Farbe.fg2) }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) { Text(fmt(f.km, 1) + " km").font(.sora(30, .semibold)); Text(zeit(f.zeit)).font(.manrope(25)).foregroundStyle(Farbe.fg2) }.fixedSize()
              }.lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(Fernkarte(gewaehlt: f.id == aktiv, wachse: 1.02, innen: EdgeInsets(top: 12, leading: 26, bottom: 12, trailing: 26)))
            .focused($zeile, equals: f.id).disabled(zeile == nil && f.id != aktiv)
          }
        }
      }
      .padding(.horizontal, 20).padding(.bottom, 60)
    }
    .padding(.horizontal, -20)
    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.03), .init(color: .black, location: 0.93), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -40))
  }
  private func einzeln(_ b: Modell.FahrtBlick) -> some View {
    let d = b.d, runde = m.fahrten.first { $0.id == d.id }?.routeId.flatMap { r in m.runden.firstIndex { $0.id == r } }
    return VStack(alignment: .leading, spacing: 0) {
      Text(Fern.wann(d.start) + (datum(d.start).map { ", " + Fern.text($0, "HH:mm") } ?? "")).font(.manrope(28, .semibold)).foregroundStyle(Farbe.hell)
      Text(d.name).gross(64).lineLimit(1).minimumScaleFactor(0.5)
      HStack(alignment: .top, spacing: 44) {
        Fernzahl(schild: "Zeit", zahl: zeit(d.dauer), pt: 50)
        Fernzahl(schild: "Strecke", zahl: fmt(d.km, 1), einheit: "km", pt: 50)
        if let w = d.avgW { Fernzahl(schild: d.geschaetzt ? "Geschätzt" : "Schnitt", zahl: fmt(w), einheit: "W", pt: 50) }
        if let h = d.hr { Fernzahl(schild: "Puls", zahl: fmt(h), pt: 50) }
        Fernzahl(schild: "Höhe", zahl: fmt(d.hm), einheit: "m", pt: 50)
      }.padding(.top, 14)
      if b.watt.count > 1 || b.hoehe.count > 1 {
        ZStack {
          if b.hoehe.count > 1, let lo = b.hoehe.min(), let hi = b.hoehe.max() { Fernlinie(werte: b.hoehe, farbe: Fern.rose, tief: lo - 4, hoch: lo + max(hi - lo, 30) * 1.7, breite: 2) }
          if b.watt.count > 1 { Fernlinie(werte: b.watt, farbe: Farbe.bernstein, flaeche: b.hoehe.isEmpty, breite: 3) }
        }.frame(height: 200).padding(.top, 26)
      }
      if b.zonen.reduce(0, +) > 0 { zonen(b.zonen).padding(.top, 26) }
      if !b.beste.isEmpty {
        HStack(alignment: .top, spacing: 44) { ForEach(b.beste.filter { [5, 60, 300, 1200].contains($0.dauer) }, id: \.dauer) { x in Fernzahl(schild: "Beste " + dauerText(x.dauer), zahl: fmt(x.watt), einheit: "W", pt: 42) } }.padding(.top, 26)
      }
      Spacer(minLength: 20)
      HStack(spacing: 26) {
        if let i = runde { Button("Nochmal fahren") { m.waehle(i, rev: m.fahrten.first { $0.id == d.id }?.rev ?? false); weg.seite = .fahren }.buttonStyle(Fernknopf(haupt: true)).focused($tat, equals: 0) }
        Button(sicher ? "Wirklich löschen" : "Löschen") { if sicher { loesche(d.id) } else { sicher = true } }.buttonStyle(Fernknopf(rot: sicher)).focused($tat, equals: 1)
      }
    }
    .onExitCommand { zeile = aktiv }
  }
  @Environment(Fernweg.self) private var weg
  /* Danach steht die nächste Fahrt da, mit dem Fokus in der Liste */
  private func loesche(_ id: String) {
    let i = m.fahrten.firstIndex { $0.id == id } ?? 0
    m.loescheFahrt(id)
    let n = m.fahrten.isEmpty ? nil : m.fahrten[min(i, m.fahrten.count - 1)].id
    sicher = false; aktiv = n; blick = nil; Task { zeile = n }
  }
  private func zonen(_ z: [Double]) -> some View {
    let da = z.indices.filter { z[$0] >= 30 }, alles = max(1, da.reduce(0) { $0 + z[$1] })
    return VStack(alignment: .leading, spacing: 12) {
      GeometryReader { g in HStack(spacing: 5) { ForEach(da, id: \.self) { i in Capsule().fill(Fern.zonen[i]).frame(width: max(14, (g.size.width - 5 * CGFloat(da.count - 1)) * CGFloat(z[i] / alles) - 2)) } } }.frame(height: 18)
      HStack(spacing: 30) { ForEach(da, id: \.self) { i in HStack(spacing: 9) { Circle().fill(Fern.zonen[i]).frame(width: 14, height: 14); Text("\(ZONEN[i].name) \(fmt(z[i] / 60))").font(.manrope(24, .semibold)).foregroundStyle(Farbe.fg2) } } }.lineLimit(1).fixedSize()
    }
  }
}
#endif
