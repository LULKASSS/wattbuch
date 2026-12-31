/* Fahrten: links alle, rechts die, auf der der Fokus steht. Ein Klick geht hinüber zu „Nochmal fahren“ und „Löschen“,
   Zurück wieder in die Liste. Die Farbe sagt, wie hart sie war, wie am iPhone. Rechts im Helden steht die Karte der Runde,
   das gefahrene Stück kräftig, darunter in einer Kachel ihr Höhenprofil (Karte.swift). Was Garmin über eine Fahrt weiß,
   steht unten rechts; Fahrten, die es nur dort gibt, haben keine Werte je Sekunde und keine Karte. */
#if os(tvOS)
import SwiftUI
import WattbuchKern

struct Fernfahrten: View {
  @Environment(Modell.self) private var m
  @Environment(Fernweg.self) private var weg
  @State private var aktiv: String?
  @State private var blick: Modell.FahrtBlick?
  @State private var gezeigt: String?
  @State private var sicher = false
  @FocusState private var zeile: String?
  @FocusState private var tat: Int?
  private struct Monat: Identifiable { let id: Int, name: String, km: Double, fahrten: [FahrtKurz] }
  private var monate: [Monat] {
    let k = Calendar.current
    let g = Dictionary(grouping: m.alle) { f in let d = k.dateComponents([.year, .month], from: datum(f.start) ?? .distantPast); return (d.year ?? 0) * 100 + (d.month ?? 0) }
    return g.keys.sorted(by: >).map { id in let f = g[id]!; return Monat(id: id, name: datum(f[0].start).map { Fern.text($0, "MMMM yyyy") } ?? "", km: f.reduce(0) { $0 + $1.km }, fahrten: f) }
  }
  var body: some View {
    if m.alle.isEmpty { Text("Noch keine Fahrt").font(.breit(54, .bold)).foregroundStyle(Ton.fg2).frame(maxWidth: .infinity, maxHeight: .infinity) }
    else {
      HStack(alignment: .top, spacing: 36) {
        liste.frame(width: 660).focusSection()
        Group {
          if let f = m.alle.first(where: { $0.id == gezeigt }) { if let b = blick, b.d.id == f.id { einzeln(b, f) } else if let g = m.garminZu[f.id] { nurGarmin(g, f) } else { Color.clear } } else { Color.clear }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).focusSection()
      }
      .onAppear {
        if aktiv == nil { aktiv = m.alle.first?.id }
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments; if let i = a.firstIndex(of: "-tvfahrt"), a.indices.contains(i + 1), let n = Int(a[i + 1]), m.alle.indices.contains(n) { aktiv = m.alle[n].id }   // zum Ansehen: die n-te Fahrt
        #endif
      }
      .onChange(of: zeile) { _, z in if let z { aktiv = z } }
      .onChange(of: tat) { _, t in if t != 1 { sicher = false } }
      .task(id: aktiv) {   // beim Durchlaufen nur die Fahrt laden, auf der man stehen bleibt
        sicher = false
        if gezeigt != nil { try? await Task.sleep(for: .milliseconds(160)) }
        guard !Task.isCancelled, let a = aktiv else { return }
        let neu = m.fahrtBlick(a); withAnimation(.easeOut(duration: 0.2)) { blick = neu; gezeigt = a }
      }
    }
  }
  private var liste: some View {
    ScrollView(showsIndicators: false) {
      LazyVStack(alignment: .leading, spacing: 8) {
        ForEach(monate) { mo in
          HStack(alignment: .firstTextBaseline) { Text(mo.name).font(.s(28, .semibold)); Spacer(); Text(fmt(mo.km) + " km").font(.s(25)).foregroundStyle(Ton.fg2) }.padding(.top, mo.id == monate.first?.id ? 4 : 26).padding(.bottom, 4).padding(.horizontal, 18)
          ForEach(mo.fahrten) { f in
            Button { tat = f.routeId.flatMap { r in m.runden.firstIndex { $0.id == r } } == nil ? 1 : 0 } label: {
              HStack(spacing: 20) {
                Fahrtmarke(f: f, gross: 76)
                VStack(alignment: .leading, spacing: 1) { Text(f.name).font(.s(28, .medium)); Text("\(Haerte(f).name), \(wann(f.start))").font(.s(23)).foregroundStyle(Ton.fg2) }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) { Ziffer(zahl: fmt(f.km, 1), einheit: "km", pt: 30); Text(zeit(f.zeit)).font(.s(23)).foregroundStyle(Ton.fg2) }.fixedSize()
              }.lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(Fernkarte(gewaehlt: f.id == aktiv, rund: 28, wachse: 1.02, innen: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 24)))
            .focused($zeile, equals: f.id).disabled(zeile == nil && f.id != aktiv)
          }
        }
      }
      .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 60)
    }
    .padding(.horizontal, -20)
    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.02), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom).padding(.horizontal, -40))
  }
  private func einzeln(_ b: Modell.FahrtBlick, _ f: FahrtKurz) -> some View {
    let d = b.d, runde = f.routeId.flatMap { r in m.runden.firstIndex { $0.id == r } }
    let beste = b.beste.filter { [60, 300, 1200].contains($0.dauer) }, karte = b.karte
    return VStack(alignment: .leading, spacing: Fern.spalt) {
      Fernheld(saat: d.name.unicodeScalars.reduce(3) { ($0 * 31 + Int($1.value)) % 97 }) {
        HStack(alignment: .top, spacing: 30) {
          VStack(alignment: .leading, spacing: 0) {
            Text("\(Haerte(f).name), \(wann(d.start))" + (datum(d.start).map { ", " + Fern.text($0, "HH:mm") } ?? "")).font(.s(28, .medium)).foregroundStyle(Auf.fg2).lineLimit(1)
            Text(d.name).font(.breit(52, .bold)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.5).frame(height: 62).padding(.top, 2)
            /* neben der Karte zu dritt, ohne sie in einer Reihe */
            let z = zahlen(b, f), eng = karte.weg != nil
            VStack(alignment: .leading, spacing: 10) {
              ForEach(Array(stride(from: 0, to: z.count, by: eng ? 3 : z.count)), id: \.self) { r in
                HStack(alignment: .top, spacing: eng ? 12 : 46) { ForEach(0..<(eng ? 3 : z.count), id: \.self) { s in
                  if r + s < z.count { let x = z[r + s]; Fernzahl(schild: x.schild, zahl: x.zahl, einheit: x.einheit, pt: 48, held: true).frame(maxWidth: eng ? .infinity : nil, alignment: .leading) } else { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                } }
              }
            }.fixedSize(horizontal: false, vertical: true).padding(.top, 12)
          }.frame(maxWidth: .infinity, alignment: .leading)
          if let w = karte.weg {
            VStack(alignment: .trailing, spacing: 6) {
              Landkarte(w: w, bis: karte.bis, held: true, mass: Fern.mass).frame(width: 370, height: 262)
              if let t = karte.wieWeit { Text(t).font(.s(25)).foregroundStyle(Auf.fg2) }
            }
          }
        }.fixedSize(horizontal: false, vertical: true)
        kurve(b).padding(.top, 14)
      }.environment(\.stimmung, Haerte(f).stimmung).id(d.id)
      HStack(spacing: Fern.spalt) {
        if let p = karte.profil { Streckenprofil(p: p, bis: karte.bis, mass: Fern.mass).padding(.horizontal, Fern.innen).padding(.vertical, 20).frame(maxWidth: .infinity, maxHeight: .infinity).background(Ton.karte, in: RoundedRectangle(cornerRadius: Fern.rund, style: .continuous)) }
        if b.zonen.reduce(0, +) > 0 { Fernkachel { zonen(b.zonen) } }
        if karte.profil == nil, !beste.isEmpty { Fernkachel { HStack(alignment: .top, spacing: 20) { ForEach(beste, id: \.dauer) { x in Fernzahl(schild: (x.dauer == beste[0].dauer ? "Beste " : "") + dauerText(x.dauer), zahl: fmt(x.watt), einheit: "W", pt: 42).frame(maxWidth: .infinity, alignment: .leading) } } } }
      }.frame(height: 200)
      HStack(spacing: 20) {
        if let i = runde { Button("Nochmal fahren") { m.waehle(i, rev: f.rev); weg.seite = .fahren }.buttonStyle(Fernknopf(haupt: true)).focused($tat, equals: 0) }
        Button(sicher ? "Wirklich löschen" : "Löschen") { if sicher { loesche(d.id) } else { sicher = true } }.buttonStyle(Fernknopf(rot: sicher)).focused($tat, equals: 1)
        Spacer(minLength: 20)
        if let g = m.garminZu[f.id] { garmin(g) }
      }
    }
    .onExitCommand { zeile = aktiv }
  }
  /* Eine Fahrt, die es nur bei Garmin gibt: ihre Zahlen, die besten Dauern als Säulen, die Zonen (ohne Watt die vom Puls) */
  private func nurGarmin(_ g: GarminFahrt, _ f: FahrtKurz) -> some View {
    let z = [("Zeit", zeit(g.zeit), ""), ("Strecke", fmt(g.km, 1), "km")] + [g.watt.map { ("Schnitt", fmt($0), "W") }, g.hr.map { ("Puls", fmt($0), "") }, g.hm >= 5 ? ("Höhe", fmt(g.hm), "m") : nil, g.kadenz.map { ("Kadenz", fmt($0), "") }].compactMap { $0 }
    let beste = DAUERN.indices.compactMap { i in f.bestes.indices.contains(i) ? f.bestes[i].map { (DAUERN[i], $0) } : nil }, watt = g.zonen.reduce(0, +) > 0, puls = pulsZonen(f, maxPuls: maxPuls(m.alle) ?? 190)
    return VStack(alignment: .leading, spacing: Fern.spalt) {
      Fernheld(saat: g.name.unicodeScalars.reduce(3) { ($0 * 31 + Int($1.value)) % 97 }) {
        Text("\(Haerte(f).name), \(wann(g.start))" + (datum(g.start).map { ", " + Fern.text($0, "HH:mm") } ?? "") + ", Garmin").font(.s(28, .medium)).foregroundStyle(Auf.fg2).lineLimit(1)
        Text(g.name).font(.breit(52, .bold)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.5).frame(height: 62).padding(.top, 2)
        HStack(alignment: .top, spacing: 46) { ForEach(z, id: \.0) { x in Fernzahl(schild: x.0, zahl: x.1, einheit: x.2, pt: 48, held: true) } }.padding(.top, 12)
        if beste.count > 2 { Fernsaeulen(saeulen: beste.map { d, w in .init(name: dauerText(d), wert: w, zahl: fmt(w), hell: d == 1200) }, breite: 34, held: true).padding(.top, 26) } else { Spacer(minLength: 0) }
      }.environment(\.stimmung, Haerte(f).stimmung).id(g.id)
      if watt || puls.reduce(0, +) > 0 { Fernkachel { if watt { zonen(g.zonen) } else { zonen(puls, namen: PULSZONEN.map(\.name), ab: 1) } }.frame(height: 200) }
      HStack(spacing: 20) {
        Button(sicher ? "Wirklich ausblenden" : "Ausblenden") { if sicher { loesche(g.id) } else { sicher = true } }.buttonStyle(Fernknopf(rot: sicher)).focused($tat, equals: 1)
        Spacer(minLength: 20); garmin(g)
      }
    }
    .onExitCommand { zeile = aktiv }
  }
  /* Was Garmin über die Fahrt sagt, in einer Zeile neben den Knöpfen; wird es eng, fällt etwas weg, statt klein zu werden */
  private func garmin(_ g: GarminFahrt) -> some View {
    let w = [garminWort(g.wirkung).map { ("Wirkung", $0) }, g.te.map { ("Aerob", fmt($0, 1)) }, g.last.map { ("Last", fmt($0)) }, g.bb.map { ("Body Battery", wandel($0)) }].compactMap { $0 }
    return ViewThatFits(in: .horizontal) {
      ForEach([[], ["Wirkung"], ["Wirkung", "Body Battery"]], id: \.self) { ohne in
        HStack(spacing: 34) { ForEach(w.filter { !ohne.contains($0.0) }, id: \.0) { x in HStack(spacing: 10) { Text(x.0).foregroundStyle(Ton.fg2); Text(x.1).fontWeight(.semibold) } } }.font(.s(26)).lineLimit(1).fixedSize().padding(.trailing, 8)
      }
    }
  }
  private func zahlen(_ b: Modell.FahrtBlick, _ f: FahrtKurz) -> [(schild: String, zahl: String, einheit: String)] {
    let d = b.d; var z = [("Zeit", zeit(d.dauer), ""), ("Strecke", fmt(d.km, 1), "km")]
    if let w = d.avgW { z.append((d.geschaetzt ? "Geschätzt" : "Schnitt", fmt(w), "W")) }
    if let h = d.hr ?? f.hr { z.append(("Puls", fmt(h), "")) }          // ohne Gurt der von der Uhr
    if d.hm >= 5 { z.append(("Höhe", fmt(d.hm), "m")) }
    /* Steht unten das Profil, haben die besten Dauern dort keinen Platz: Die längste kommt hier herauf */
    if b.karte.profil != nil, let x = b.beste.last(where: { [60, 300, 1200].contains($0.dauer) }) { z.append(("Beste " + dauerText(x.dauer), fmt(x.watt), "W")) }
    return z.map { (schild: $0.0, zahl: $0.1, einheit: $0.2) }
  }
  /* Die Leistung als Striche über die Zeit; ohne Wattmessung und ohne Profil die Höhe */
  @ViewBuilder private func kurve(_ b: Modell.FahrtBlick) -> some View {
    let roh = b.watt.count > 1 ? b.watt : b.karte.profil == nil ? b.hoehe : [], n = 96
    if roh.count > 1 {
      let w = (0..<n).map { i -> Double in let a = i * roh.count / n, e = max(a + 1, (i + 1) * roh.count / n); return roh[a..<min(e, roh.count)].reduce(0, +) / Double(max(1, min(e, roh.count) - a)) }
      let tief = b.watt.count > 1 ? 0 : (w.min() ?? 0) - 10
      Fernstriche(s: w.map { Strich(max(0.01, $0 - tief), Auf.fg.opacity(0.62)) }, an: w.indices.max { w[$0] < w[$1] })
    } else { Spacer(minLength: 0) }
  }
  /* Danach steht die nächste Fahrt da, mit dem Fokus in der Liste */
  private func loesche(_ id: String) {
    let i = m.alle.firstIndex { $0.id == id } ?? 0
    if id.hasPrefix("ga") { m.blendeAus(id) } else { m.loescheFahrt(id) }
    let n = m.alle.isEmpty ? nil : m.alle[min(i, m.alle.count - 1)].id
    sicher = false; aktiv = n; blick = nil; Task { zeile = n }
  }
  /* Zeit je Zone in Minuten, jede Farbe mit ihrem Namen */
  private func zonen(_ z: [Double], namen: [String] = ZONEN.map(\.name), ab: Int = 0) -> some View {
    let da = z.indices.filter { z[$0] >= 30 }, alles = max(1, da.reduce(0) { $0 + z[$1] })
    return VStack(alignment: .leading, spacing: 14) {
      GeometryReader { g in HStack(spacing: 5) { ForEach(da, id: \.self) { i in Capsule().fill(Ton.zonen[i + ab]).frame(width: max(14, (g.size.width - 5 * CGFloat(da.count - 1)) * CGFloat(z[i] / alles) - 2)) } } }.frame(height: 16)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .leading), count: 2), alignment: .leading, spacing: 6) { ForEach(da, id: \.self) { i in HStack(spacing: 9) { Circle().fill(Ton.zonen[i + ab]).frame(width: 14, height: 14); Text("\(namen[i]) \(fmt(z[i] / 60))").font(.s(24)).foregroundStyle(Ton.fg2) } } }.lineLimit(1).minimumScaleFactor(0.8)
    }
  }
}
#endif
