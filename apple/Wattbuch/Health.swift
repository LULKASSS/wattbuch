/* Apple Health am iPhone, nur lesend (Wunsch von Lukas, 23.12.2026): Schlaf, HRV, Ruhepuls, VO2max, Gewicht, Atmung,
   Schritte, Radfahrten und zu Fahrten ohne eigenen Puls der von der Uhr. Nichts davon wird gespeichert oder verlässt das
   iPhone, auch nicht über iCloud: Health hat es ja, geholt wird es bei jedem Öffnen neu (höchstens alle zehn Minuten).
   Ob der Nutzer das Lesen erlaubt hat, verrät das System nicht: Ohne Freigabe kommt einfach nichts. Nie mit simulierter
   Rolle; `-healthprobe` schreibt im Simulator erfundene Messungen nach Health und liest sie wirklich wieder. */
#if os(iOS)
import Foundation
import HealthKit
import WattbuchKern

@MainActor @Observable final class Health {
  enum Stand: Equatable { case aus, laedt, da, leer }
  private(set) var stand = Stand.aus
  private(set) var verbunden = false
  private(set) var tage: [Int: GarminTag] = [:]
  private(set) var fahrten: [GarminFahrt] = []
  private(set) var puls: [String: [Float]] = [:]      // je Fahrt das Pulsbild; leer = nachgesehen, nichts da
  @ObservationIgnored var geaendert: (() -> Void)?
  @ObservationIgnored var ohnePuls: (() -> [FahrtKurz])?
  @ObservationIgnored private let speicher = HKHealthStore()
  @ObservationIgnored private let gesperrt: Bool
  @ObservationIgnored private var lauf: Task<Void, Never>?
  @ObservationIgnored private var am = Date.distantPast
  private static let merker = "healthVerbunden"
  static var gibtEs: Bool { HKHealthStore.isHealthDataAvailable() }
  private static let probe: Bool = {
    #if DEBUG && targetEnvironment(simulator)
    return ProcessInfo.processInfo.arguments.contains("-healthprobe")
    #else
    return false
    #endif
  }()

  private static let schlag = HKUnit.count().unitDivided(by: .minute())
  private static let lesen: Set<HKObjectType> = [HKCategoryType(.sleepAnalysis), HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.restingHeartRate), HKQuantityType(.vo2Max), HKQuantityType(.bodyMass),
                                                 HKQuantityType(.respiratoryRate), HKQuantityType(.stepCount), HKQuantityType(.heartRate), HKQuantityType(.distanceCycling), HKObjectType.workoutType()]

  init(sim: Bool) {
    gesperrt = (sim && !Self.probe) || !Self.gibtEs
    if !gesperrt { verbunden = UserDefaults.standard.bool(forKey: Self.merker) }
  }
  #if DEBUG
  func beispiel(_ t: [Int: GarminTag]) { tage = t; verbunden = true; stand = .da }
  #endif

  var anzubieten: Bool { !verbunden && !gesperrt }
  /* Fragt das System um Erlaubnis (sein eigenes Blatt) und holt dann */
  func verbinde() async {
    guard !gesperrt else { return }
    do {
      #if DEBUG && targetEnvironment(simulator)
      if Self.probe { try await probeSchreiben() }
      #endif
      try await speicher.requestAuthorization(toShare: [], read: Self.lesen)
    } catch { return }
    UserDefaults.standard.set(true, forKey: Self.merker); verbunden = true; hole(sofort: true)
  }
  func trenne() {
    lauf?.cancel(); lauf = nil; UserDefaults.standard.set(false, forKey: Self.merker)
    verbunden = false; stand = .aus; tage = [:]; fahrten = []; puls = [:]; geaendert?()
  }

  func hole(sofort: Bool = false) {
    guard verbunden, !gesperrt, lauf == nil, -am.timeIntervalSinceNow > (sofort ? 20 : 600) else { return }
    stand = .laedt
    lauf = Task {
      let t = await leseTage(), f = await leseFahrten(); guard !Task.isCancelled else { return }
      tage = t; fahrten = f; geaendert?()
      /* Der Puls der Uhr kommt oft erst Stunden später in Health an: bei jungen Fahrten noch einmal nachsehen */
      let jung = tagNr(Date()) - 3, offen = (ohnePuls?() ?? []).filter { puls[$0.id] == nil || (puls[$0.id]!.isEmpty && tagVon($0) >= jung) }.prefix(300)
      var neu = puls
      for x in offen { neu[x.id] = await lesePuls(x) ?? []; if Task.isCancelled { return } }
      puls = neu; am = Date(); stand = t.isEmpty && f.isEmpty && !neu.values.contains { !$0.isEmpty } ? .leer : .da; lauf = nil; geaendert?()
    }
  }

  /* ---------- Tageswerte: ein gutes Jahr zurück ---------- */
  private func leseTage() async -> [Int: GarminTag] {
    let kal = Calendar.current, ende = Date(), von = kal.date(byAdding: .day, value: -400, to: kal.startOfDay(for: ende))!
    let zeit = HKQuery.predicateForSamples(withStart: von, end: ende)
    var out: [Int: GarminTag] = [:]
    let s = (try? await HKSampleQueryDescriptor(predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: zeit)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: speicher)) ?? []
    out = naechte(s.compactMap { x in
      let art: SchlafStueck.Art? = switch HKCategoryValueSleepAnalysis(rawValue: x.value) { case .asleepDeep: .tief; case .asleepREM: .rem; case .asleepCore: .leicht; case .awake: .wach; case .asleepUnspecified: .schlaf; default: nil }
      return art.map { SchlafStueck(von: x.startDate, bis: x.endDate, art: $0, quelle: x.sourceRevision.source.bundleIdentifier) }
    })
    let quellen: [(HKQuantityTypeIdentifier, HKUnit, HKStatisticsOptions, WritableKeyPath<GarminTag, Double?>, Double)] = [
      (.heartRateVariabilitySDNN, .secondUnit(with: .milli), .discreteAverage, \.hrv, 1), (.restingHeartRate, Self.schlag, .discreteAverage, \.ruhepuls, 1), (.vo2Max, HKUnit(from: "ml/kg*min"), .mostRecent, \.vo2, 10),
      (.bodyMass, .gramUnit(with: .kilo), .mostRecent, \.gewicht, 10), (.respiratoryRate, Self.schlag, .discreteAverage, \.atem, 1), (.stepCount, .count(), .cumulativeSum, \.schritte, 1)]
    for (art, einheit, wie, feld, genau) in quellen {
      let q = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(art), predicate: zeit), options: wie, anchorDate: von, intervalComponents: DateComponents(day: 1))
      guard let c = try? await q.result(for: speicher) else { continue }
      for x in c.statistics() {
        guard let w = (wie == .cumulativeSum ? x.sumQuantity() : wie == .mostRecent ? x.mostRecentQuantity() : x.averageQuantity())?.doubleValue(for: einheit), w > 0 else { continue }
        out[tagNr(x.startDate, kal), default: GarminTag()][keyPath: feld] = (w * genau).rounded() / genau
      }
    }
    return out
  }
  /* ---------- Radfahrten der letzten drei Jahre ---------- */
  private func leseFahrten() async -> [GarminFahrt] {
    let von = Date().addingTimeInterval(-3 * 365 * 86400)
    let p = NSCompoundPredicate(andPredicateWithSubpredicates: [HKQuery.predicateForWorkouts(with: .cycling), HKQuery.predicateForSamples(withStart: von, end: nil)])
    let w = (try? await HKSampleQueryDescriptor(predicates: [.workout(p)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]).result(for: speicher)) ?? []
    return ohneDoppelte(w.map { x in
      let innen = x.metadata?[HKMetadataKeyIndoorWorkout] as? Bool ?? false, h = x.statistics(for: HKQuantityType(.heartRate))
      return GarminFahrt(id: "hk" + x.uuid.uuidString, start: isoText(x.startDate), name: innen ? "Indoor-Radfahrt" : "Radfahrt", sport: "cycling", rad: true, rolle: innen, zeit: runde(x.duration),
                         km: (x.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()?.doubleValue(for: .meter()) ?? 0) / 1000,
                         hm: runde((x.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter()) ?? 0),
                         hr: h?.averageQuantity().map { runde($0.doubleValue(for: Self.schlag)) }, hrMax: h?.maximumQuantity().map { runde($0.doubleValue(for: Self.schlag)) }, bestes: [], zonen: [], pulsZonen: [])
    })
  }
  /* ---------- Der Puls während einer Fahrt ---------- */
  private func lesePuls(_ f: FahrtKurz) async -> [Float]? {
    guard let a = datum(f.start), f.zeit > 60 else { return nil }
    let q = HKQuantitySeriesSampleQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: HKQuery.predicateForSamples(withStart: a, end: a.addingTimeInterval(f.zeit))))
    var m: [(sek: Double, puls: Double)] = []
    do { for try await x in q.results(for: speicher) { m.append((x.dateInterval.start.timeIntervalSince(a), x.quantity.doubleValue(for: Self.schlag))) } } catch { return nil }
    return pulsBild(messungen: m, dauer: f.zeit)
  }

  #if DEBUG && targetEnvironment(simulator)
  /* Vier Wochen erfundene Messungen, einmal, nur im Simulator */
  private func probeSchreiben() async throws {
    let arten: Set<HKSampleType> = [HKCategoryType(.sleepAnalysis), HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.restingHeartRate), HKQuantityType(.vo2Max), HKQuantityType(.bodyMass), HKQuantityType(.respiratoryRate), HKQuantityType(.stepCount), HKQuantityType(.heartRate)]
    try await speicher.requestAuthorization(toShare: arten, read: Self.lesen)
    guard !UserDefaults.standard.bool(forKey: "healthProbe") else { return }
    let null = Calendar.current.startOfDay(for: Date()); var alles: [HKSample] = []
    func wert(_ t: HKQuantityTypeIdentifier, _ e: HKUnit, _ w: Double, _ d: Date, _ bis: Date? = nil) { alles.append(HKQuantitySample(type: HKQuantityType(t), quantity: HKQuantity(unit: e, doubleValue: w), start: d, end: bis ?? d)) }
    for i in 0..<28 {
      let tag = null.addingTimeInterval(Double(-i) * 86400), k = Double((i * 7) % 5); var z = tag.addingTimeInterval(-3600 + k * 600)
      for (art, min) in [(HKCategoryValueSleepAnalysis.asleepCore, 100.0), (.asleepDeep, 70), (.awake, 8), (.asleepCore, 90), (.asleepREM, 80 + k * 6)] { let e = z.addingTimeInterval(min * 60); alles.append(HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: art.rawValue, start: z, end: e)); z = e }
      wert(.heartRateVariabilitySDNN, .secondUnit(with: .milli), 52 + k * 3, tag.addingTimeInterval(3600)); wert(.restingHeartRate, Self.schlag, 50 + k, tag.addingTimeInterval(5 * 3600)); wert(.respiratoryRate, Self.schlag, 13.4, tag.addingTimeInterval(7200))
      wert(.stepCount, .count(), 5000 + k * 900, tag.addingTimeInterval(-40000), tag.addingTimeInterval(-39000)); if i % 6 == 0 { wert(.bodyMass, .gramUnit(with: .kilo), 74.2 + k * 0.1, tag); wert(.vo2Max, HKUnit(from: "ml/kg*min"), 51.3, tag) }
    }
    for f in (ohnePuls?() ?? []).prefix(6) { if let a = datum(f.start) { for s in stride(from: 0.0, to: f.zeit, by: 15) { wert(.heartRate, Self.schlag, 132 + 24 * sin(s / 300), a.addingTimeInterval(s)) } } }
    try await speicher.save(alles); UserDefaults.standard.set(true, forKey: "healthProbe")
  }
  #endif
}
#endif
