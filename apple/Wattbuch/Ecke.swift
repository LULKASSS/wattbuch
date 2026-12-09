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
  private var sitzung: MPNowPlayingSession?
  #else
  private let schicht = AVSampleBufferDisplayLayer()
  #endif
  var flaeche: CALayer { schicht }
  private var pip: AVPictureInPictureController?
  private(set) var an = false
  private(set) var moeglich = false
  private var will = false
  private var nr = 0, leer = 0, anstoss = 0
  private var vorn = true, soll = false   // vorn = Wattbuch selbst ist zu sehen
  private var warAn = false, verlassen = 0.0
  private let geburt = CACurrentMediaTime()
  private var zwang = ProcessInfo.processInfo.arguments.contains("-ecke")   // Probe: auch ohne Rolle
  private let spaet = ProcessInfo.processInfo.arguments.contains("-eckespaet") // Probe: die Rolle gilt erst nach 20 s als da, etwa wenn schon eine andere App vorn ist

  override init() {
    #if os(tvOS)
    schicht = AVPlayerLayer(player: spieler)
    #endif
    super.init()
    schicht.videoGravity = .resizeAspect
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
      let stueck = AVPlayerItem(url: URL(string: "http://127.0.0.1:\(Sendung.port)/live.m3u8")!)
      stueck.automaticallyPreservesTimeOffsetFromLive = true
      stueck.configuredTimeOffsetFromLive = CMTime(value: 3, timescale: 1)   // näher lässt der Spieler nicht zu
      spieler.replaceCurrentItem(with: stueck)
      spieler.automaticallyWaitsToMinimizeStalling = false
      spieler.isMuted = true
      spieler.play()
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
  func zeige(_ z: Zustand, name: String, bahn: Bahn?) {
    let r = ImageRenderer(content: EckeBild(z: z, name: name, bahn: bahn))
    r.scale = 1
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
    /* Wachhund: Bleibt der Spieler stehen (er hält bei jedem Aussetzer an und läuft nicht von selbst weiter),
       springt er ans Live-Ende und spielt weiter. Sonst friert die Ecke ein. */
    if laeuft, spieler.rate == 0, let ende = spieler.currentItem?.seekableTimeRanges.last?.timeRangeValue.end, ende.isNumeric {
      spieler.seek(to: CMTimeSubtract(ende, CMTime(value: 1, timescale: 2)), toleranceBefore: .zero, toleranceAfter: .positiveInfinity) { [weak self] _ in Task { @MainActor in self?.spieler.play() } }
      anstoss += 1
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
/* Die Sendung: aus den Bildern der Anzeige wird ein Live-Videostrom (HLS, Stücke von einer halben Sekunde), den die App
   nur auf diesem Gerät an sich selbst ausliefert. Alles bleibt im Speicher, nichts verlässt das Apple TV. */
final class Sendung: NSObject, AVAssetWriterDelegate, @unchecked Sendable {
  static let port: UInt16 = 48211
  private let schloss = NSLock()
  private var kopf = Data()
  private var stuecke: [(nr: Int, dauer: Double, daten: Data)] = []
  private var naechste = 0
  private var schreiber: AVAssetWriter?
  private var eingang: AVAssetWriterInput?
  private var adapter: AVAssetWriterInputPixelBufferAdaptor?
  private var start = 0.0
  private var letzte = -1.0
  private var lauscher: NWListener?

  var dauern: String { schloss.withLock { stuecke.suffix(4).map { String(format: "%.2f", $0.dauer) }.joined(separator: " ") } }
  var bereit: Bool { schloss.withLock { stuecke.count >= 10 } }
  var laeuftSeit: Double { CACurrentMediaTime() - start }
  var stand: String { schloss.withLock { "\(naechste) Stücke, Schreiber \(schreiber?.status.rawValue ?? -1) \(schreiber?.error?.localizedDescription ?? "")" } }

  func starte() {
    let w = AVAssetWriter(contentType: .mpeg4Movie)
    w.outputFileTypeProfile = .mpeg4AppleHLS
    w.preferredOutputSegmentInterval = CMTime(value: 1, timescale: 2)   // halbe Sekunden: weniger Verzug in der Ecke
    w.initialSegmentStartTime = .zero
    w.delegate = self
    let druck: [String: Any] = [AVVideoAverageBitRateKey: 500_000, AVVideoMaxKeyFrameIntervalDurationKey: 0.5, AVVideoAllowFrameReorderingKey: false]
    let e = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(EckeBild.groesse.width), AVVideoHeightKey: Int(EckeBild.groesse.height), AVVideoCompressionPropertiesKey: druck])
    e.expectsMediaDataInRealTime = true
    let a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: e, sourcePixelBufferAttributes: nil)
    w.add(e)
    guard w.startWriting() else { print("Ecke: Schreiber", w.error?.localizedDescription ?? ""); return }
    w.startSession(atSourceTime: .zero)
    schreiber = w; eingang = e; adapter = a; start = CACurrentMediaTime()
    lausche()
  }
  func bild(_ pb: CVPixelBuffer) {
    guard let eingang, let adapter, eingang.isReadyForMoreMediaData else { return }
    let t = CACurrentMediaTime() - start
    guard t > letzte + 0.05 else { return }
    letzte = t
    adapter.append(pb, withPresentationTime: CMTime(seconds: t, preferredTimescale: 600))
  }
  func assetWriter(_ writer: AVAssetWriter, didOutputSegmentData daten: Data, segmentType: AVAssetSegmentType, segmentReport: AVAssetSegmentReport?) {
    schloss.withLock {
      if segmentType == .initialization { kopf = daten; return }
      let d = segmentReport?.trackReports.first?.duration.seconds ?? 0.5
      stuecke.append((naechste, d.isFinite && d > 0 ? d : 0.5, daten)); naechste += 1
      if stuecke.count > 30 { stuecke.removeFirst(stuecke.count - 30) }
    }
  }
  private func liste() -> Data {
    schloss.withLock {
      /* genug Stücke für das Fenster des Spielers: Er bleibt drei Zieldauern hinter dem Ende, darunter spielt er nicht */
      let zeigt = stuecke.suffix(20)
      /* Die Zieldauer muss jedes Stück abdecken, sonst bleibt der Spieler stehen */
      let ziel = max(1, Int(ceil(zeigt.map(\.dauer).max() ?? 1)))
      var t = "#EXTM3U\n#EXT-X-VERSION:7\n#EXT-X-TARGETDURATION:\(ziel)\n#EXT-X-MEDIA-SEQUENCE:\(zeigt.first?.nr ?? 0)\n#EXT-X-INDEPENDENT-SEGMENTS\n#EXT-X-MAP:URI=\"kopf.mp4\"\n"
      for s in zeigt { t += "#EXTINF:\(String(format: "%.3f", s.dauer)),\nstueck\(s.nr).m4s\n" }
      return Data(t.utf8)
    }
  }
  private func lausche() {
    let p = NWParameters.tcp
    p.allowLocalEndpointReuse = true
    p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: Sendung.port)!)
    guard let l = try? NWListener(using: p) else { print("Ecke: kein Lauscher"); return }
    l.newConnectionHandler = { [weak self] v in
      v.start(queue: .global())
      v.receive(minimumIncompleteLength: 1, maximumLength: 8192) { daten, _, _, _ in
        guard let self, let daten, let zeile = String(data: daten, encoding: .utf8)?.split(separator: "\r\n").first else { v.cancel(); return }
        let teile = zeile.split(separator: " ")
        let pfad = teile.count > 1 ? String(teile[1]) : ""
        var inhalt: Data?, art = "video/mp4"
        if pfad.hasPrefix("/live.m3u8") { inhalt = self.liste(); art = "application/vnd.apple.mpegurl" }
        else if pfad == "/kopf.mp4" { inhalt = self.schloss.withLock { self.kopf } }
        else if pfad.hasPrefix("/stueck"), let n = Int(pfad.dropFirst(7).dropLast(4)) { inhalt = self.schloss.withLock { self.stuecke.first { $0.nr == n }?.daten } }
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

/* Was in der Ecke steht. Flach gehalten, damit sie wenig vom Programm verdeckt (die Breite gibt das System vor):
   links die Watt in Signalfarbe mit dem Ziel des Coachs, rechts Uhr, Coach und die kleinen Werte, dahinter das
   Höhenprofil mit der Stelle des Fahrers. Vor der Fahrt: die Runde und „Tritt los“. */
struct EckeBild: View {
  static let groesse = CGSize(width: 720, height: 288)
  let z: Zustand, name: String, bahn: Bahn?
  var body: some View {
    let w = z.w ?? 0, lg = lage(w, z.ziel), faehrt = z.phase == .ride && !z.pause
    let farbe = !faehrt ? Farbe.fg : lg == .ok ? Farbe.gut : lg == .drunter ? Farbe.bernstein : Farbe.rot
    ZStack(alignment: .bottom) {
      LinearGradient(colors: [Color(red: 0.09, green: 0.07, blue: 0.16), Farbe.grund], startPoint: .top, endPoint: .bottom)
      if let bahn { Profil(bahn: bahn, ort: z.phase == .lobby ? nil : z.s).frame(height: 96).opacity(0.55) }
      HStack(alignment: .top, spacing: 0) {
        VStack(alignment: .leading, spacing: 0) {
          if z.phase == .lobby {
            Text("Tritt los").schild(24)
            Text(name).font(.system(size: 58, weight: .bold)).tracking(-2).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 6)
            if let bahn { Text(fmt(bahn.dist / 1000, 1) + " km · " + fmt(bahn.gain) + " Hm").font(.system(size: 32, weight: .semibold)).foregroundStyle(Farbe.fg2).padding(.top, 4) }
          } else if z.phase == .count {
            Text(String(Int(z.count.rounded(.up)))).font(.system(size: 170, weight: .bold)).padding(.top, -24)
          } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text(z.w.map { fmt($0) } ?? "–").font(.system(size: 168, weight: .bold)).tracking(-7).foregroundStyle(farbe)
              Text("W").font(.system(size: 40, weight: .semibold)).foregroundStyle(Farbe.fg2)
            }
            .padding(.top, -30)
            Text(z.phase == .done ? "Fertig" : "Ziel " + fmt(z.ziel) + " W").font(.system(size: 40, weight: .bold)).padding(.top, -22)
          }
        }
        Spacer(minLength: 12)
        VStack(alignment: .trailing, spacing: 5) {
          if z.phase == .lobby {
            HStack(spacing: 12) {
              ForEach(GeraetArt.allCases, id: \.self) { a in
                let st = z.geraete[a] ?? .aus
                Circle().fill(st == .an ? Farbe.gut : st == .sucht ? Farbe.bernstein : Farbe.linie).frame(width: 18, height: 18)
              }
            }
            .padding(.top, 8)
            if let w = z.w { Text(fmt(w) + " W").font(.system(size: 44, weight: .bold)) }
          } else {
            Text(zeit(z.t)).font(.system(size: 62, weight: .bold)).tracking(-2)
            if let st = z.testStufe { Text("Stufe \(st)").schild(24) }
            else { Text(z.pause ? "Pause" : z.coach ? (z.warm > 0 ? "Einrollen · " + zeit(z.warm) : z.halten ? "Coach hält" : "Coach") : "Eigenes Ziel").schild(24).foregroundStyle(z.pause || z.coach ? Farbe.bernstein : Farbe.fg2) }
            if let gap = z.gap { Text((gap <= 0 ? "−" : "+") + zeit(abs(gap))).font(.system(size: 34, weight: .bold)).foregroundStyle(gap <= 0 ? Farbe.gut : Farbe.fg2) }
            HStack(spacing: 16) {
              if let hr = z.hr { HStack(spacing: 5) { Image(systemName: "heart.fill").font(.system(size: 22)).foregroundStyle(Farbe.rot); Text(fmt(hr)) } }
              if let c = z.cad { Text(fmt(c)) }
              Text(fmt(z.grade, 1) + " %").foregroundStyle(z.grade >= 6 ? Farbe.rot : z.grade >= 2.5 ? Farbe.bernstein : z.grade < -0.5 ? Farbe.kuehl : Farbe.fg)
            }
            .font(.system(size: 34, weight: .bold))
            Text(fmt(z.s / 1000, 1) + " km").font(.system(size: 28, weight: .semibold)).foregroundStyle(Farbe.fg2)
          }
        }
      }
      .padding(.horizontal, 26).padding(.top, 18).frame(maxHeight: .infinity, alignment: .top)
    }
    .frame(width: EckeBild.groesse.width, height: EckeBild.groesse.height)
    .foregroundStyle(Farbe.fg).monospacedDigit()
  }
}
