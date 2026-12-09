/* Die Ecke: die Anzeige der Fahrt als kleines Bild über dem, was sonst am Fernseher läuft (Wunsch von Lukas,
   09.12.2026). Fremde Apps lassen sich am Apple TV nicht überdecken; der einzige Weg ist Bild-in-Bild. Dafür wird
   die Anzeige ein paarmal pro Sekunde als Bild gezeichnet und wie ein Video in die Bild-in-Bild-Ecke des Systems
   gegeben. Solange die Ecke läuft, läuft auch die App weiter (Bluetooth, Aufnahme, Journal). */
import SwiftUI
import AVKit
import WattbuchKern

@MainActor final class Ecke: NSObject, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
  let schicht = AVSampleBufferDisplayLayer()
  private var pip: AVPictureInPictureController?
  private(set) var an = false
  private(set) var moeglich = false
  private var will = false
  private var nr = 0

  override init() {
    super.init()
    schicht.videoGravity = .resizeAspect
    moeglich = AVPictureInPictureController.isPictureInPictureSupported()
    guard moeglich else { return }
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)   // der Ton der anderen App läuft weiter
    try? AVAudioSession.sharedInstance().setActive(true)
    let p = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: schicht, playbackDelegate: self))
    p.delegate = self
    #if os(iOS)
    p.canStartPictureInPictureAutomaticallyFromInline = true
    #endif
    pip = p
  }
  /* an = die Ecke soll zu sehen sein (Rolle verbunden) */
  func setze(_ soll: Bool) {
    will = soll
    guard let pip else { return }
    if soll && !pip.isPictureInPictureActive && pip.isPictureInPicturePossible { pip.startPictureInPicture() }
    if !soll && pip.isPictureInPictureActive { pip.stopPictureInPicture() }
  }
  /* Ein neues Bild der Anzeige */
  func zeige(_ z: Zustand, strecke: String) {
    let r = ImageRenderer(content: EckeBild(z: z, strecke: strecke).frame(width: 640, height: 360))
    r.scale = 1
    guard let bild = r.cgImage, let puffer = Ecke.puffer(bild) else { return }
    if schicht.sampleBufferRenderer.status == .failed { schicht.sampleBufferRenderer.flush() }
    schicht.sampleBufferRenderer.enqueue(puffer)
    if will { setze(true) }
    #if DEBUG
    nr += 1; if nr % 20 == 1 { print("Ecke: geht", moeglich, "bereit", pip?.isPictureInPicturePossible ?? false, "an", pip?.isPictureInPictureActive ?? false, "schicht", schicht.sampleBufferRenderer.status.rawValue, schicht.sampleBufferRenderer.error?.localizedDescription ?? "") }
    #endif
  }
  private static func puffer(_ bild: CGImage) -> CMSampleBuffer? {
    var pb: CVPixelBuffer?
    let attr: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
    CVPixelBufferCreate(nil, bild.width, bild.height, kCVPixelFormatType_32BGRA, attr as CFDictionary, &pb)
    guard let pb else { return nil }
    CVPixelBufferLockBaseAddress(pb, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: bild.width, height: bild.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    ctx?.draw(bild, in: CGRect(x: 0, y: 0, width: bild.width, height: bild.height))
    CVPixelBufferUnlockBaseAddress(pb, [])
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

  nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) { Task { @MainActor in self.an = true } }
  nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) { Task { @MainActor in self.an = false } }
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) { print("Ecke:", error.localizedDescription) }
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying playing: Bool) {}
  nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange { CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
  nonisolated func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize s: CMVideoDimensions) {}
  nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval i: CMTime, completion: @escaping @Sendable () -> Void) { completion() }
}

/* Die Schicht muss im Fenster liegen, sonst gibt das System keine Ecke her */
struct EckeAnker: UIViewRepresentable {
  let ecke: Ecke
  func makeUIView(context: Context) -> UIView { let v = UIView(); v.layer.addSublayer(ecke.schicht); return v }
  func updateUIView(_ v: UIView, context: Context) { ecke.schicht.frame = v.bounds }
}

/* Was in der Ecke steht: Watt in Signalfarbe, Ziel, Uhr, Puls, Kadenz, Strecke */
struct EckeBild: View {
  let z: Zustand, strecke: String
  var body: some View {
    let w = z.w ?? 0, lg = lage(w, z.ziel), faehrt = z.phase == .ride && !z.pause
    let farbe = !faehrt ? Farbe.fg : lg == .ok ? Farbe.gut : lg == .drunter ? Farbe.bernstein : Farbe.rot
    VStack(spacing: 0) {
      HStack(alignment: .firstTextBaseline) {
        Text(z.phase == .lobby ? "Tritt los" : z.pause ? "Pause" : fmt(z.s / 1000, 1) + " km").font(.system(size: 30, weight: .semibold)).foregroundStyle(z.pause ? Farbe.bernstein : Farbe.fg2)
        Spacer()
        Text(zeit(z.t)).font(.system(size: 44, weight: .bold))
      }
      Spacer(minLength: 0)
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(z.w.map { fmt($0) } ?? "–").font(.system(size: 150, weight: .bold)).tracking(-5).foregroundStyle(farbe)
        Text("W").font(.system(size: 40, weight: .semibold)).foregroundStyle(Farbe.fg2)
      }
      Text(z.phase == .lobby ? strecke : "Ziel " + fmt(z.ziel) + " W").font(.system(size: 34, weight: .semibold)).lineLimit(1)
      Spacer(minLength: 0)
      HStack {
        Text((z.hr.map { fmt($0) } ?? "–") + " Puls"); Spacer(); Text((z.cad.map { fmt($0) } ?? "–") + " U/min"); Spacer(); Text(fmt(z.grade, 1) + " %")
      }
      .font(.system(size: 30, weight: .semibold)).foregroundStyle(Farbe.fg2)
    }
    .padding(26).foregroundStyle(Farbe.fg).monospacedDigit().background(Farbe.grund)
  }
}
