/* Die Ecke: die Anzeige der Fahrt als kleines Bild über dem, was sonst am Fernseher läuft (Wunsch von Lukas,
   09.12.2026). Fremde Apps lassen sich am Apple TV nicht überdecken; der einzige Weg ist Bild-in-Bild.
   - iPhone und iPad: Die Anzeige wird ein paarmal pro Sekunde als Bild gezeichnet und direkt in die Bild-in-Bild-
     Ecke gegeben.
   - Apple TV: Das lässt tvOS nicht zu (dort gibt es Bild-in-Bild nur für einen echten Videospieler, bestätigt von
     Apple im Juni 2026). Deshalb macht die App aus den Bildern einen kleinen Live-Videostrom (`Sendung`), reicht
     ihn auf diesem Gerät an sich selbst weiter und spielt ihn ab. Der Preis: Die Ecke hinkt ein paar Sekunden nach.
   Solange die Ecke läuft, läuft auch die App weiter (Bluetooth, Aufnahme, Journal). */
import SwiftUI
import AVKit
import VideoToolbox
import WattbuchKern
#if os(tvOS)
import Network
import MediaPlayer
#endif

@MainActor final class Ecke: NSObject, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
  #if os(tvOS)
  private let spieler = AVPlayer()
  private let schicht: AVPlayerLayer
  private let sendung = Sendung()
  private var laeuft = false
  private var ohneBild = 0
  private var stelle = -1.0, stelleSeit = 0.0, gespielt = 0.0, neustarts = 0, wartetAufStrom = false
  private var sitzung: MPNowPlayingSession?
  #else
  private let schicht = AVSampleBufferDisplayLayer()
  #endif
  var flaeche: CALayer { schicht }
  private var pip: AVPictureInPictureController?
  private(set) var an = false
  private(set) var moeglich = false
  private var will = false
  private var nr = 0, leer = 0, anstoss = 0, gesprungen = 0.0
  private var vorn = true, soll = false   // vorn = Wattbuch selbst ist zu sehen
  private var warAn = false, verlassen = 0.0
  private var anteil = 1.0   // Leistung gegen das Ziel, geglättet
  private let geburt = CACurrentMediaTime()
  private var zwang = ProcessInfo.processInfo.arguments.contains("-ecke")   // Probe: auch ohne Rolle
  private let spaet = ProcessInfo.processInfo.arguments.contains("-eckespaet") // Probe: die Rolle gilt erst nach 20 s als da, etwa wenn schon eine andere App vorn ist

  override init() {
    #if os(tvOS)
    schicht = AVPlayerLayer(player: spieler)
    #endif
    super.init()
    schicht.videoGravity = .resizeAspect
    schicht.isOpaque = false; schicht.backgroundColor = UIColor.clear.cgColor
    moeglich = AVPictureInPictureController.isPictureInPictureSupported() || ProcessInfo.processInfo.arguments.contains("-sendung")   // -sendung: Videostrom auch im Simulator, zum Prüfen
    guard moeglich else { return }
    do {
      try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)   // der Ton der anderen App läuft weiter
      try AVAudioSession.sharedInstance().setActive(true)
    } catch { print("Ecke: Ton", error.localizedDescription) }
    #if os(tvOS)
    sendung.starte()
    let n = NotificationCenter.default
    n.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.vorn = false; self?.setze(self?.soll ?? false) } }
    n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.vorn = true; self?.setze(self?.soll ?? false) } }
    #else
    var uhr: CMTimebase?
    CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &uhr)
    if let uhr { CMTimebaseSetTime(uhr, time: CMClockGetTime(CMClockGetHostTimeClock())); CMTimebaseSetRate(uhr, rate: 1); schicht.controlTimebase = uhr }
    #endif
  }
  /* Erst anlegen, wenn die Schicht im Fenster liegt und ein Bild hat */
  private func lege() {
    guard pip == nil, moeglich, schicht.superlayer != nil else { return }
    #if os(tvOS)
    guard sendung.bereit else { return }
    if !laeuft {
      laeuft = true
      spiele()
      let s = MPNowPlayingSession(players: [spieler])   // ohne das gibt tvOS keine Ecke her
      s.nowPlayingInfoCenter.nowPlayingInfo = [MPMediaItemPropertyTitle: "Wattbuch", MPNowPlayingInfoPropertyIsLiveStream: true]
      s.becomeActiveIfPossible { _ in }
      sitzung = s
    }
    guard let p = AVPictureInPictureController(playerLayer: schicht) else { return }
    #else
    let p = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: schicht, playbackDelegate: self))
    p.canStartPictureInPictureAutomaticallyFromInline = true
    #endif
    p.delegate = self
    pip = p
  }
  #if os(tvOS)
  /* Den Strom frisch abspielen: beim ersten Mal und immer, wenn er abgerissen ist */
  private func spiele() {
    let stueck = AVPlayerItem(url: URL(string: "http://127.0.0.1:\(Sendung.port)/live.m3u8?\(neustarts)")!)
    stueck.automaticallyPreservesTimeOffsetFromLive = false   // von selbst bleibt er drei Sekunden hinten; näher holt ihn der Wachhund
    stueck.preferredForwardBufferDuration = 1
    spieler.replaceCurrentItem(with: stueck)
    spieler.automaticallyWaitsToMinimizeStalling = false
    spieler.isMuted = true
    spieler.play()
    stelle = -1; stelleSeit = CACurrentMediaTime(); gespielt = CACurrentMediaTime()
  }
  /* Der Strom kann abreißen: Die App hat im Hintergrund geschlafen, der Kodierer wurde ihr genommen, der Spieler hat
     aufgegeben. Dann blieb die Ecke schwarz, bis man die App neu startete (10.12.2026). Jetzt: Kommen drei Sekunden
     lang keine neuen Stücke, setzt die Sendung neu auf; ist der Spieler gescheitert oder kommt er vier Sekunden nicht
     voran, bekommt er den Strom frisch. Höchstens alle fünf Sekunden. */
  private func wache() {
    guard laeuft else { return }
    let jetzt = CACurrentMediaTime()
    if sendung.stockt { if jetzt - gespielt > 5 { gespielt = jetzt; sendung.neu(); wartetAufStrom = true; neustarts += 1; print("Ecke: Sendung neu") }; return }
    if wartetAufStrom { if sendung.bereit { wartetAufStrom = false; spiele(); print("Ecke: Spieler neu (Sendung)") }; return }
    let it = spieler.currentItem, t = it?.currentTime().seconds ?? -1
    if t != stelle { stelle = t; stelleSeit = jetzt }
    if (it == nil || it?.status == .failed || jetzt - stelleSeit > 4) && jetzt - gespielt > 5 {
      /* Spielt er das Video mit Durchsicht nicht, geht es deckend weiter wie früher */
      if sendung.durchsichtig { ohneBild += 1; if ohneBild >= 2 { print("Ecke: ohne Durchsicht (Spieler)"); sendung.ohneDurchsicht(); wartetAufStrom = true; gespielt = jetzt; return } }
      neustarts += 1; spiele(); print("Ecke: Spieler neu")
    }
  }
  #endif
  /* an = die Ecke soll zu sehen sein (Rolle verbunden) */
  /* an = Rolle verbunden, gemerkt = es gibt eine Rolle, die sich verbinden wird.
     Im Hintergrund schläft die App ein, solange keine Ecke läuft, und merkt die Rolle dann nicht mehr. Deshalb kommt die
     Ecke beim Verlassen schon, wenn eine Rolle gemerkt ist, und wartet dort („Tritt los“). Sie geht, wenn die Rolle nach
     der Fahrt ausgeht oder sich zehn Minuten lang keine gemeldet hat. */
  func setze(_ an: Bool, gemerkt: Bool) {
    let an = an && !(spaet && CACurrentMediaTime() - geburt < 20)   // Probe: Rolle „kommt“ erst nach 20 s
    if vorn { warAn = false; verlassen = CACurrentMediaTime() } else if an { warAn = true }
    setze(an || (gemerkt && !warAn && CACurrentMediaTime() - verlassen < 600))
  }
  private func setze(_ soll: Bool) {
    self.soll = soll
    will = soll || zwang
    guard let pip else { return }
    #if os(tvOS)
    /* Solange Wattbuch selbst vorn ist, braucht es keine Ecke (sonst fragt die Home-Taste erst nach ihr statt die
       App zu verlassen): Sie kommt beim Verlassen und geht beim Zurückkommen. */
    let zeigen = will && (!vorn || zwang)
    #else
    let zeigen = will
    #endif
    if zeigen && !pip.isPictureInPictureActive && pip.isPictureInPicturePossible { pip.startPictureInPicture() }
    if !zeigen && pip.isPictureInPictureActive { pip.stopPictureInPicture() }
  }
  /* Ein neues Bild der Anzeige */
  func zeige(_ z: Zustand, name: String) {
    #if os(tvOS)
    let glasig = sendung.durchsichtig
    #else
    let glasig = false
    #endif
    /* Der Grund folgt der Leistung mit etwas Ruhe, damit er an der Grenze zum Ziel nicht flackert */
    let soll = z.ziel > 0 ? (z.w ?? 0) / z.ziel : 1; anteil += (soll - anteil) * 0.25
    let r = ImageRenderer(content: EckeBild(z: z, name: name, anteil: anteil, durchsichtig: glasig))
    r.scale = 1; r.isOpaque = false
    guard let bild = r.cgImage, let pb = Ecke.pixel(bild) else { leer += 1; return }
    #if os(tvOS)
    sendung.bild(pb)
    #else
    guard let puffer = Ecke.puffer(pb) else { return }
    if schicht.sampleBufferRenderer.status == .failed { schicht.sampleBufferRenderer.flush() }
    schicht.sampleBufferRenderer.enqueue(puffer)
    #endif
    lege()
    #if os(tvOS)
    wache()
    /* Wachhund: Bleibt der Spieler stehen (er hält bei jedem Aussetzer an und läuft nicht von selbst weiter),
       springt er ans Live-Ende und spielt weiter. Sonst friert die Ecke ein. */
    if laeuft, spieler.rate == 0, let ende = spieler.currentItem?.seekableTimeRanges.last?.timeRangeValue.end, ende.isNumeric {
      spieler.seek(to: CMTimeSubtract(ende, CMTime(value: 6, timescale: 10)), toleranceBefore: .zero, toleranceAfter: .positiveInfinity) { [weak self] _ in Task { @MainActor in self?.spieler.play() } }
      anstoss += 1
    } else if laeuft, spieler.rate > 0, let it = spieler.currentItem, let geladen = it.loadedTimeRanges.last?.timeRangeValue.end.seconds,
              geladen - it.currentTime().seconds > 1.0, CACurrentMediaTime() - gesprungen > 1.5 {
      /* Der Spieler hält drei Sekunden Abstand zum Live-Ende, hat die Bilder aber längst: an das Ende des Geladenen springen */
      gesprungen = CACurrentMediaTime()
      spieler.seek(to: CMTime(seconds: geladen - 0.3, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    #endif
    if will { setze(true) }
    #if DEBUG
    nr += 1
    if nr % 20 == 1 {
      var mehr = ""
      #if os(tvOS)
      let it = spieler.currentItem
      print("Ecke-Spieler: anstöße", anstoss, "stücke", sendung.dauern, "zeit", it?.currentTime().seconds ?? -1, "rate", spieler.rate, "geladen", it?.loadedTimeRanges.last.map { $0.timeRangeValue.end.seconds } ?? -1, "suchbar", it?.seekableTimeRanges.last.map { $0.timeRangeValue.end.seconds } ?? -1, "haelt", it?.isPlaybackLikelyToKeepUp ?? false, "fehler", it?.error?.localizedDescription ?? "-", it?.errorLog()?.events.last?.errorComment ?? "")
      mehr = "verzug \(String(format: "%.1f", sendung.laeuftSeit - (spieler.currentItem?.currentTime().seconds ?? 0))) s sendung \(sendung.stand) spieler \(spieler.status.rawValue) \(spieler.timeControlStatus.rawValue) \(spieler.currentItem?.status.rawValue ?? -1) \(spieler.currentItem?.error?.localizedDescription ?? "") \(spieler.error?.localizedDescription ?? "")"
      #endif
      print("Ecke: leer", leer, "vorn", UIApplication.shared.applicationState == .active, "w", z.w ?? -1, "rolle", z.geraete[.rolle] == .an, "puls", z.hr ?? -1, "phase", z.phase, "geht", moeglich, "bereit", pip?.isPictureInPicturePossible ?? false, "an", pip?.isPictureInPictureActive ?? false, mehr)
    }
    #endif
  }
  private static func pixel(_ bild: CGImage) -> CVPixelBuffer? {
    var pb: CVPixelBuffer?
    let attr: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
    CVPixelBufferCreate(nil, bild.width, bild.height, kCVPixelFormatType_32BGRA, attr as CFDictionary, &pb)
    guard let pb else { return nil }
    CVPixelBufferLockBaseAddress(pb, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: bild.width, height: bild.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    ctx?.clear(CGRect(x: 0, y: 0, width: bild.width, height: bild.height))   // der Speicher ist nicht leer, und das Bild hat durchsichtige Stellen
    ctx?.draw(bild, in: CGRect(x: 0, y: 0, width: bild.width, height: bild.height))
    CVPixelBufferUnlockBaseAddress(pb, [])
    return pb
  }
  #if !os(tvOS)
  private static func puffer(_ pb: CVPixelBuffer) -> CMSampleBuffer? {
    var form: CMVideoFormatDescription?
    CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pb, formatDescriptionOut: &form)
    guard let form else { return nil }
    var zeit = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 4), presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)
    var sb: CMSampleBuffer?
    CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pb, formatDescription: form, sampleTiming: &zeit, sampleBufferOut: &sb)
    if let sb, let a = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: true), CFArrayGetCount(a) > 0 {
      let d = unsafeBitCast(CFArrayGetValueAtIndex(a, 0), to: CFMutableDictionary.self)
      CFDictionarySetValue(d, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
    }
    return sb
  }
  #endif

  nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) { print("Ecke: an"); Task { @MainActor in self.an = true } }
  nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) { print("Ecke: aus"); Task { @MainActor in self.an = false } }
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) { print("Ecke:", error.localizedDescription) }
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {}
  nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange { CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
  nonisolated func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize s: CMVideoDimensions) {}
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval i: CMTime, completion: @escaping @Sendable () -> Void) { completion() }
}

#if os(tvOS)
/* Die Sendung: aus den Bildern der Anzeige wird ein Live-Videostrom, den die App nur auf diesem Gerät an sich selbst
   ausliefert. Alles bleibt im Speicher, nichts verlässt das Apple TV.
   Low-Latency-HLS: Jedes Stück ist eine Fünftelsekunde lang und zugleich sein eigenes Teilstück (EXT-X-PART). Der Spieler
   fragt die Liste blockierend ab (_HLS_msn) und holt das nächste Stück vorab (PRELOAD-HINT); beides hält der Lauscher an,
   bis es da ist. So bleibt der Spieler drei Teilstücke (0,6 s) hinter dem Ende statt drei ganze Stücke (3 s). */
final class Sendung: NSObject, AVAssetWriterDelegate, @unchecked Sendable {
  static let port: UInt16 = 48211
  private let schloss = NSLock()
  private var kopf = Data()
  private var stuecke: [(nr: Int, dauer: Double, ab: Double, daten: Data)] = []
  private var zuletzt: CVPixelBuffer?
  private var takt: DispatchSourceTimer?
  private let beginn = Date()
  private var naechste = 0
  private var schreiber: AVAssetWriter?
  private var eingang: AVAssetWriterInput?
  private var start = 0.0
  private var letzte = -1.0
  private var lauscher: NWListener?
  private var folge = 0            // zählt die Neuanfänge: Bilder eines alten Kodierers werden verworfen
  private var neuNoetig = false
  private var stueckUm = CACurrentMediaTime()
  private let stoer = ProcessInfo.processInfo.arguments.contains("-eckestoer")   // Probe: von Sekunde 15 bis 40 kommt kein Bild

  var dauern: String { schloss.withLock { stuecke.suffix(4).map { String(format: "%.2f", $0.dauer) }.joined(separator: " ") } }
  var bereit: Bool { schloss.withLock { stuecke.count >= 10 } }
  /* seit drei Sekunden kein neues Stück */
  var stockt: Bool { schloss.withLock { CACurrentMediaTime() - stueckUm > 3 } }
  /* Versuch (Wunsch von Lukas, 10.12.2026: runde Ecken, Glas): Video mit Durchsicht (HEVC mit Alphakanal). Geht der
     Kodierer, der Schreiber oder der Spieler damit nicht, läuft die Ecke deckend mit H.264 wie zuvor. Ob das Fenster
     des Systems die Durchsicht zeigt, sieht man nur am echten Apple TV. */
  private var alpha = ProcessInfo.processInfo.arguments.contains("-eckedurchsicht")   // deckend als Vorgabe: mit Durchsicht startete die Ecke bei Lukas nicht (13.12.2026)
  private var fehlKodiert = 0
  var durchsichtig: Bool { schloss.withLock { alpha } }
  func ohneDurchsicht() { schloss.withLock { alpha = false; neuNoetig = true } }
  /* von vorn: neuer Kodierer, neuer Schreiber, leere Liste (geschieht im Takt der Sendung) */
  func neu() { schloss.withLock { neuNoetig = true } }
  var laeuftSeit: Double { CACurrentMediaTime() - start }
  var stand: String { schloss.withLock { "schreiber hinkt \(String(format: "%.1f", CACurrentMediaTime() - start - (stuecke.last.map { $0.ab + $0.dauer } ?? 0))) s, \(naechste) Stücke, Schreiber \(schreiber?.status.rawValue ?? -1) \(schreiber?.error?.localizedDescription ?? "")" } }

  /* Kodiert wird von Hand im Echtzeitmodus (jedes Bild ein Schlüsselbild, nichts zurückgehalten): Der Kodierer des
     AVAssetWriter hielt rund drei Sekunden Bilder zurück. Der Schreiber packt nur noch in Stücke. */
  private var kodierer: VTCompressionSession?
  func starte() {
    baueKodierer()
    let t = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "ecke.takt", qos: .userInteractive))
    t.schedule(deadline: .now(), repeating: .milliseconds(200), leeway: .milliseconds(5))
    t.setEventHandler { [weak self] in self?.schreibe() }
    t.resume(); takt = t
    lausche()
  }
  private func baueKodierer() {
    var vt: VTCompressionSession?
    if durchsichtig {
      VTCompressionSessionCreate(allocator: nil, width: Int32(EckeBild.groesse.width), height: Int32(EckeBild.groesse.height), codecType: kCMVideoCodecType_HEVCWithAlpha,
                                 encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &vt)
      if let vt {
        let props: [CFString: Any] = [kVTCompressionPropertyKey_RealTime: true, kVTCompressionPropertyKey_AllowFrameReordering: false, kVTCompressionPropertyKey_MaxKeyFrameInterval: 1,
                                      kVTCompressionPropertyKey_ExpectedFrameRate: 5, kVTCompressionPropertyKey_AverageBitRate: 4_000_000,
                                      kVTCompressionPropertyKey_AlphaChannelMode: kVTAlphaChannelMode_PremultipliedAlpha, kVTCompressionPropertyKey_TargetQualityForAlpha: 0.9]
        for (k, v) in props { VTSessionSetProperty(vt, key: k, value: v as CFTypeRef) }
        VTCompressionSessionPrepareToEncodeFrames(vt)
        kodierer = vt; start = CACurrentMediaTime(); letzte = -1; fehlKodiert = 0
        print("Ecke: Kodierer mit Durchsicht"); return
      }
      print("Ecke: ohne Durchsicht (kein Kodierer)"); schloss.withLock { alpha = false }
    }
    /* Jedes Bild ist ein Vollbild (sonst wartet der Spieler): 4 Mbit/s sind rund 100 KB je Bild, damit Zahlen und Verlauf sauber
       bleiben. Der Strom verlässt das Gerät nie. Mit 0,6 Mbit/s waren es 15 KB, das sah matschig aus. */
    let spez = [kVTVideoEncoderSpecification_EnableLowLatencyRateControl: true] as CFDictionary
    VTCompressionSessionCreate(allocator: nil, width: Int32(EckeBild.groesse.width), height: Int32(EckeBild.groesse.height), codecType: kCMVideoCodecType_H264,
                               encoderSpecification: spez, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &vt)
    if vt == nil {   // ohne Regelung für wenig Verzug (gibt es nicht überall, etwa im Simulator)
      VTCompressionSessionCreate(allocator: nil, width: Int32(EckeBild.groesse.width), height: Int32(EckeBild.groesse.height), codecType: kCMVideoCodecType_H264,
                                 encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil, compressionSessionOut: &vt)
    }
    guard let vt else { print("Ecke: kein Kodierer"); return }
    let props: [CFString: Any] = [kVTCompressionPropertyKey_RealTime: true, kVTCompressionPropertyKey_AllowFrameReordering: false, kVTCompressionPropertyKey_MaxKeyFrameInterval: 1,
                                  kVTCompressionPropertyKey_ExpectedFrameRate: 5, kVTCompressionPropertyKey_AverageBitRate: 4_000_000, kVTCompressionPropertyKey_ProfileLevel: kVTProfileLevel_H264_Main_AutoLevel]
    for (k, v) in props { VTSessionSetProperty(vt, key: k, value: v as CFTypeRef) }
    VTCompressionSessionPrepareToEncodeFrames(vt)
    kodierer = vt; start = CACurrentMediaTime(); letzte = -1
  }
  /* Das neueste Bild der Anzeige; kodiert wird im festen Takt (alle 0,2 s, notfalls dasselbe Bild nochmal),
     damit jedes Stück genau so lang ist wie angesagt, auch wenn das Zeichnen mal stockt */
  func bild(_ pb: CVPixelBuffer) { schloss.withLock { zuletzt = pb } }
  private func schreibe() {
    if schloss.withLock({ let n = neuNoetig; neuNoetig = false; return n }) {
      if let k = kodierer { VTCompressionSessionInvalidate(k) }
      kodierer = nil; schreiber?.cancelWriting(); schreiber = nil; eingang = nil
      schloss.withLock { folge += 1; stuecke = []; kopf = Data(); naechste = 0; stueckUm = CACurrentMediaTime() }
      baueKodierer()
    }
    #if DEBUG
    if stoer, (15...40).contains(Date().timeIntervalSince(beginn)) { return }
    #endif
    let f = schloss.withLock { folge }
    guard let kodierer, let pb = schloss.withLock({ zuletzt }) else { return }
    let n = ((CACurrentMediaTime() - start) / 0.2).rounded()
    guard n > letzte else { return }
    letzte = n
    VTCompressionSessionEncodeFrame(kodierer, imageBuffer: pb, presentationTimeStamp: CMTime(value: CMTimeValue(n), timescale: 5), duration: CMTime(value: 1, timescale: 5),
                                    frameProperties: [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary, infoFlagsOut: nil) { [weak self] status, _, sb in
      if status != noErr || sb == nil, let self, self.durchsichtig { self.fehlKodiert += 1; if self.fehlKodiert == 10 { print("Ecke: ohne Durchsicht (Kodierer)", status); self.ohneDurchsicht() } }
      guard status == noErr, let sb, let self, self.schloss.withLock({ self.folge }) == f else { return }
      self.packe(sb)
    }
    VTCompressionSessionCompleteFrames(kodierer, untilPresentationTimeStamp: CMTime(value: CMTimeValue(n), timescale: 5))   // sofort herausgeben, nichts sammeln
  }
  /* Den Schreiber erst mit dem ersten fertigen Bild anlegen: er braucht dessen Format */
  private func packe(_ sb: CMSampleBuffer) {
    #if DEBUG
    if Int(sb.presentationTimeStamp.seconds * 5) % 25 == 0 { print("Ecke: kodierer hinkt", String(format: "%.2f", CACurrentMediaTime() - start - sb.presentationTimeStamp.seconds)) }
    #endif
    if schreiber == nil {
      let w = AVAssetWriter(contentType: .mpeg4Movie)
      w.outputFileTypeProfile = .mpeg4AppleHLS
      w.preferredOutputSegmentInterval = CMTime(value: 1, timescale: 5)   // Fünftelsekunden: ein Bild je Stück
      w.initialSegmentStartTime = sb.presentationTimeStamp
      w.delegate = self
      let e = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: sb.formatDescription)
      e.expectsMediaDataInRealTime = true
      guard w.canAdd(e) else { print("Ecke: Schreiber nimmt das Format nicht"); if durchsichtig { ohneDurchsicht() }; return }
      w.add(e)
      guard w.startWriting() else { print("Ecke: Schreiber", w.error?.localizedDescription ?? ""); if durchsichtig { ohneDurchsicht() }; return }
      w.startSession(atSourceTime: sb.presentationTimeStamp)
      schreiber = w; eingang = e
    }
    if let eingang, eingang.isReadyForMoreMediaData { eingang.append(sb) }
  }

  func assetWriter(_ writer: AVAssetWriter, didOutputSegmentData daten: Data, segmentType: AVAssetSegmentType, segmentReport: AVAssetSegmentReport?) {
    guard writer === schreiber else { return }   // Nachzügler eines abgelösten Schreibers
    schloss.withLock {
      if segmentType == .initialization { kopf = daten; return }
      let r = segmentReport?.trackReports.first, d = r?.duration.seconds ?? 0.2, ab = r?.earliestPresentationTimeStamp.seconds ?? 0
      stuecke.append((naechste, d.isFinite && d > 0 ? d : 0.2, ab.isFinite ? ab : 0, daten)); naechste += 1; stueckUm = CACurrentMediaTime()
      if stuecke.count > 90 { stuecke.removeFirst(stuecke.count - 90) }
    }
  }
  private func liste() -> Data {
    schloss.withLock {
      let zeigt = stuecke.suffix(60)   // zwölf Sekunden
      let teil = max(0.2, zeigt.map(\.dauer).max() ?? 0.2)
      var t = "#EXTM3U\n#EXT-X-VERSION:9\n#EXT-X-TARGETDURATION:1\n#EXT-X-PART-INF:PART-TARGET=\(String(format: "%.3f", teil))\n"
      t += "#EXT-X-SERVER-CONTROL:CAN-BLOCK-RELOAD=YES,PART-HOLD-BACK=\(String(format: "%.3f", teil * 3))\n"
      t += "#EXT-X-MEDIA-SEQUENCE:\(zeigt.first?.nr ?? 0)\n#EXT-X-INDEPENDENT-SEGMENTS\n#EXT-X-MAP:URI=\"kopf.mp4\"\n"
      for s in zeigt {
        let d = String(format: "%.3f", s.dauer)
        t += "#EXT-X-PROGRAM-DATE-TIME:\(uhr.string(from: beginn.addingTimeInterval(s.ab)))\n"   // bei Low-Latency Pflicht
        t += "#EXT-X-PART:DURATION=\(d),URI=\"stueck\(s.nr).m4s\",INDEPENDENT=YES\n#EXTINF:\(d),\nstueck\(s.nr).m4s\n"
      }
      t += "#EXT-X-PRELOAD-HINT:TYPE=PART,URI=\"stueck\(naechste).m4s\"\n"
      return Data(t.utf8)
    }
  }
  private let uhr: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
  /* höchstens drei Sekunden warten, bis es so weit ist */
  private func warte(_ bis: () -> Bool) {
    for _ in 0..<300 { if schloss.withLock(bis) { return }; usleep(10_000) }
  }
  private func lausche() {
    let p = NWParameters.tcp
    p.allowLocalEndpointReuse = true
    p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Sendung.port)!)
    guard let l = try? NWListener(using: p) else { print("Ecke: kein Lauscher"); DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [weak self] in self?.lausche() }; return }
    /* fällt der Lauscher aus (etwa nach langem Schlaf der App), kommt er wieder */
    l.stateUpdateHandler = { [weak self] z in
      switch z { case .failed: print("Ecke: Lauscher neu"); l.cancel(); DispatchQueue.global().asyncAfter(deadline: .now() + 1) { self?.lausche() }; default: break }
    }
    l.newConnectionHandler = { [weak self] v in
      v.start(queue: .global())
      v.receive(minimumIncompleteLength: 1, maximumLength: 8192) { daten, _, _, _ in
        guard let self, let daten, let zeile = String(data: daten, encoding: .utf8)?.split(separator: "\r\n").first else { v.cancel(); return }
        let teile = zeile.split(separator: " ")
        let voll = teile.count > 1 ? String(teile[1]) : ""
        let pfad = String(voll.split(separator: "?").first ?? ""), frage = URLComponents(string: "http://x" + voll)?.queryItems ?? []
        var inhalt: Data?, art = "video/mp4"
        if pfad == "/live.m3u8" {
          /* blockierend: erst antworten, wenn das gewünschte Stück da ist (Teil 1 eines Stücks heißt: das nächste) */
          if let msn = frage.first(where: { $0.name == "_HLS_msn" })?.value.flatMap(Int.init) {
            let bis = msn + ((frage.first { $0.name == "_HLS_part" }?.value.flatMap(Int.init) ?? 0) > 0 ? 1 : 0)
            self.warte { self.naechste > bis }
          }
          inhalt = self.liste(); art = "application/vnd.apple.mpegurl"
        }
        else if pfad == "/kopf.mp4" { inhalt = self.schloss.withLock { self.kopf } }
        else if pfad.hasPrefix("/stueck"), let n = Int(pfad.dropFirst(7).dropLast(4)) {
          self.warte { self.naechste > n }   // vorab angefragt: halten, bis es geschrieben ist
          inhalt = self.schloss.withLock { self.stuecke.first { $0.nr == n }?.daten }
        }
        var antwort: Data
        if let inhalt { antwort = Data("HTTP/1.1 200 OK\r\nContent-Type: \(art)\r\nContent-Length: \(inhalt.count)\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n".utf8); antwort.append(inhalt) }
        else { antwort = Data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8) }
        v.send(content: antwort, completion: .contentProcessed { _ in v.cancel() })
      }
    }
    l.start(queue: .global())
    lauscher = l
  }
}
#endif

/* Die Schicht muss im Fenster liegen und eine Größe haben, sonst gibt das System keine Ecke her */
struct EckeAnker: UIViewRepresentable {
  let ecke: Ecke
  final class Flaeche: UIView {
    var schicht: CALayer?
    override func layoutSubviews() { super.layoutSubviews(); schicht?.frame = bounds }
  }
  func makeUIView(context: Context) -> Flaeche { let v = Flaeche(); v.schicht = ecke.flaeche; v.layer.addSublayer(ecke.flaeche); return v }
  func updateUIView(_ v: Flaeche, context: Context) { v.setNeedsLayout() }
}

/* Was in der Ecke steht. Sie liegt klein über einem Film und wird aus dem Augenwinkel gelesen, deshalb sagt schon der Grund,
   ob es passt: grün im Ziel, bernstein darunter, rot darüber, blau in der Pause (Wunsch von Lukas, 31.12.2026: „grafisch noch
   ein bisschen schöner, schönere Zahlen“). Darauf die Watt so groß wie es geht, rechts das Ziel, dazwischen der Balken mit dem
   Strich am Ziel (wie am Tacho), unten km, km/h, Ø Watt und Steigung. Durchsichtig geht nicht, Bild-in-Bild ist immer ein
   Videobild. */
struct EckeBild: View {
  nonisolated static let groesse = CGSize(width: 960, height: 272)
  let z: Zustand, name: String
  var anteil: Double? = nil, durchsichtig = false
  private var faehrt: Bool { z.phase == .ride && !z.pause && z.w != nil }
  private var watt: Double? { z.phase == .done ? z.mittel.w : z.w }
  var body: some View {
    let t = faehrt ? EckeBild.stimmung(anteil ?? (z.ziel > 0 ? (z.w ?? 0) / z.ziel : 1)) : .nacht
    Group { if z.phase == .lobby || z.phase == .count { davor } else { fahrt } }
      .padding(.horizontal, 34).frame(width: EckeBild.groesse.width, height: EckeBild.groesse.height)
      .background { grund(t) }
      .foregroundStyle(.white).monospacedDigit().lineLimit(1)
  }
  private var fahrt: some View {
    VStack(spacing: 0) {
      HStack(alignment: .center, spacing: 0) {
        HStack(alignment: .lastTextBaseline, spacing: 12) { Text(watt.map { fmt($0) } ?? "–").font(.breit(166, .bold)).tracking(-7); Text(z.phase == .done ? "Ø W" : "W").font(.s(58, .semibold)).opacity(0.85) }.fixedSize()
        Spacer(minLength: 20)
        if z.phase == .done { Text("Fertig").font(.breit(76, .bold)) }
        else if z.w == nil { Text("Rolle wecken").font(.s(58, .bold)) }
        else if z.pause { Text("Pause").font(.breit(76, .bold)) }
        else {
          /* Das Ziel: da müsste ich sein (Wunsch von Lukas, 10.12.2026) */
          VStack(alignment: .trailing, spacing: -12) {
            Text(z.testStufe.map { "Stufe \($0)" } ?? (z.coach ? (z.wechselGleich ? nil : z.wechsel) ?? "Coach" : "Ziel")).font(.s(42, .semibold)).opacity(0.9)
            Text(fmt(z.ziel)).font(.breit(94, .bold)).tracking(-4)
          }.fixedSize()
        }
      }
      .frame(height: 142).offset(y: faehrt ? 0 : 10)
      balken.opacity(faehrt ? 1 : 0).padding(.top, 12).padding(.bottom, 4)
      HStack(alignment: .lastTextBaseline, spacing: 0) {
        klein(fmt(z.s / 1000, 1), "km"); Spacer(minLength: 12); klein(fmt(z.v * 3.6, 1), "km/h"); Spacer(minLength: 12)
        klein(z.mittel.w.map { fmt($0) } ?? "–", "W", vor: "Ø"); Spacer(minLength: 12); klein(minus(fmt(z.grade, 1)), "%")
      }
      .frame(height: 56)
    }
  }
  private var davor: some View {
    VStack(alignment: .leading, spacing: -2) {
      Text(z.phase == .count ? String(Int(z.count.rounded(.up))) : "Tritt los").font(.breit(124, .bold)).tracking(-5)
      HStack(alignment: .lastTextBaseline, spacing: 34) {
        Text(name).font(.s(50, .semibold)).opacity(0.9).minimumScaleFactor(0.6); Spacer(minLength: 0)
        if let w = z.w { klein(fmt(w), "W") }; if let p = z.hr { klein(fmt(p), "Puls") }
      }
    }
  }
  /* Wie am Tacho: voll bei dem Anderthalbfachen des Ziels, der Strich steht am Ziel */
  private var balken: some View {
    let b = EckeBild.groesse.width - 68, voll = min(1, (z.w ?? 0) / max(z.ziel * 1.5, 1))
    return ZStack(alignment: .leading) {
      Capsule().fill(.white.opacity(0.26)).frame(height: 14); Capsule().fill(.white).frame(width: max(14, b * voll), height: 14)
      Capsule().fill(.white).padding(4).background(Color.black.opacity(0.55), in: Capsule()).frame(width: 18, height: 34).offset(x: b / 1.5 - 9)
    }
    .frame(width: b, height: 34)
  }
  private func klein(_ zahl: String, _ was: String, vor: String = "") -> some View {
    HStack(alignment: .lastTextBaseline, spacing: 9) { if !vor.isEmpty { Text(vor).font(.s(38, .medium)).opacity(0.85) }; Text(zahl).font(.s(54, .bold)); Text(was).font(.s(38, .medium)).opacity(0.85) }.fixedSize()
  }
  @ViewBuilder private func grund(_ t: Stimmung) -> some View {
    let form = RoundedRectangle(cornerRadius: durchsichtig ? 46 : 0, style: .continuous)
    LinearGradient(colors: [t.mitte, t.unten], startPoint: .top, endPoint: .bottom)
      .overlay { RadialGradient(colors: [t.licht.opacity(0.34), .clear], center: .topTrailing, startRadius: 0, endRadius: 620) }
      .overlay { if let l = EckeBild.linien { Image(decorative: l, scale: 1) } }
      .opacity(durchsichtig ? 0.8 : 1).clipShape(form)
  }
  /* Höhenlinien wie auf dem Helden, einmal gezeichnet: Die Ecke entsteht fünfmal je Sekunde neu */
  @MainActor private static let linien: CGImage? = zeichneLinien()
  @MainActor private static func zeichneLinien() -> CGImage? { ImageRenderer(content: Hoehenlinien(saat: 29, kraft: 0.11, mass: 2).frame(width: groesse.width, height: groesse.height)).cgImage }
  /* Farbe der Lage: im Ziel (±5 %) grün, bis 12 % daneben weich hinüber. Weiße Schrift hat überall mindestens 4,5 : 1. */
  static func stimmung(_ anteil: Double) -> Stimmung {
    let ab = min(1, max(0, (abs(anteil - 1) - 0.05) / 0.07)), z = anteil < 1 ? drunter : drueber
    if ab == 0 { return .tanne }; if ab == 1 { return z }
    let v = Stimmung.tanne; return Stimmung(oben: v.oben.mix(with: z.oben, by: ab), mitte: v.mitte.mix(with: z.mitte, by: ab), unten: v.unten.mix(with: z.unten, by: ab), licht: v.licht.mix(with: z.licht, by: ab), akzent: z.akzent)
  }
  private static let drunter = Stimmung(oben: Color(red: 0.16, green: 0.10, blue: 0), mitte: Color(red: 0.45, green: 0.28, blue: 0), unten: Color(red: 0.61, green: 0.39, blue: 0), licht: Color(red: 1, green: 0.82, blue: 0.3), akzent: Farbe.bernstein)
  private static let drueber = Stimmung(oben: Color(red: 0.16, green: 0.03, blue: 0.03), mitte: Color(red: 0.46, green: 0.07, blue: 0.07), unten: Color(red: 0.70, green: 0.14, blue: 0.11), licht: Color(red: 1, green: 0.5, blue: 0.42), akzent: Farbe.rot)
}
