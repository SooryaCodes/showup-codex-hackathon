import AVFoundation
import AVKit
import Supabase
import SwiftUI
import UIKit

/// Transformation reel: the user's own check-in photos, one per beat, cut to an original
/// beat generated on device, exported as an MP4 they can share.
struct ReelNativeView: View {
    let navigate: (String) -> Void

    @State private var frames: [ReelFrame] = []
    @State private var loading = true
    @State private var error: String?
    @State private var building = false
    @State private var progress: Double = 0
    @State private var videoURL: URL?
    @State private var player: AVPlayer?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if loading {
                    ProgressView("Loading your photos…").frame(maxWidth: .infinity, minHeight: 320)
                } else if frames.count < 2 {
                    ContentUnavailableView {
                        Label("Two photos to go", systemImage: "photo.stack")
                    } description: {
                        Text("Add at least two photo check-ins and Showup will cut them into a reel with music.")
                    } actions: {
                        Button("Check in now") { navigate("Camera") }.buttonStyle(.borderedProminent)
                    }
                    .frame(minHeight: 360)
                } else {
                    preview
                    actions
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }
            }
            .padding(20)
        }
        .navigationTitle("Transformation reel")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onDisappear { player?.pause() }
    }

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black)
            if let player {
                VideoPlayer(player: player).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else if let first = frames.first?.image, let last = frames.last?.image {
                HStack(spacing: 4) {
                    Image(uiImage: first).resizable().scaledToFill().frame(maxWidth: .infinity).clipped()
                    Image(uiImage: last).resizable().scaledToFill().frame(maxWidth: .infinity).clipped()
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(alignment: .bottom) {
                    Text("Day \(frames.first!.day) → Day \(frames.last!.day)")
                        .font(.title2.weight(.light)).foregroundStyle(.white)
                        .padding(.vertical, 10).padding(.horizontal, 16)
                        .background(.black.opacity(0.55), in: Capsule()).padding(16)
                }
            }
        }
        .aspectRatio(9 / 16, contentMode: .fit)
        .frame(maxHeight: 520)
        .accessibilityLabel("Reel preview, \(frames.count) photos")
    }

    private var actions: some View {
        VStack(spacing: 12) {
            if building {
                ProgressView(value: progress) { Text("Making your reel…") }
            }
            if let videoURL {
                ShareLink(item: videoURL, preview: SharePreview("My Showup transformation")) {
                    Label("Share video", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                Button("Make it again") { Task { await build() } }.disabled(building)
            } else {
                Button { Task { await build() } } label: {
                    Label("Make my reel", systemImage: "sparkles").frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(building)
            }
            Text("\(frames.count) photos · about \(Int(ReelBuilder.duration(for: frames.count))) seconds · with music")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private struct Row: Decodable { let check_in_date: String; let photo_path: String?; let weight_kg: Double? }

    private func load() async {
        defer { loading = false }
        do {
            let client = try ShowupSupabaseService.client()
            guard let user = client.auth.currentSession?.user.id else { error = "Sign in to make your reel."; return }
            let rows: [Row] = try await client.from("check_ins")
                .select("check_in_date, photo_path, weight_kg")
                .eq("user_id", value: user)
                .order("check_in_date", ascending: true)
                .execute().value
            guard let firstDate = rows.first?.check_in_date else { return }
            let withPhotos = rows.filter { ($0.photo_path ?? "").isEmpty == false }
            let picked = ReelBuilder.sample(withPhotos, max: 36)
            let urls = await ShowupPhotos.signedURLs(picked.compactMap(\.photo_path))
            let formatter = DateFormatter(); formatter.dateFormat = "yyyy-MM-dd"
            let start = formatter.date(from: firstDate) ?? Date()
            var loaded: [ReelFrame] = []
            for row in picked {
                guard let path = row.photo_path else { continue }
                var image: UIImage?
                if let asset = ShowupPhotos.bundledAsset(for: path) { image = UIImage(named: asset) }
                if image == nil, let url = urls[path], let (data, _) = try? await URLSession.shared.data(from: url) { image = UIImage(data: data) }
                guard let image else { continue }
                let day = (Calendar.current.dateComponents([.day], from: start, to: formatter.date(from: row.check_in_date) ?? start).day ?? 0) + 1
                loaded.append(ReelFrame(image: image, day: day, weight: row.weight_kg))
            }
            frames = loaded
        } catch {
            self.error = "Couldn't load your photos. Check your connection and try again."
        }
    }

    private func build() async {
        building = true; progress = 0; error = nil; player?.pause(); player = nil
        defer { building = false }
        do {
            let url = try await ReelBuilder.make(frames: frames) { value in
                Task { @MainActor in progress = value }
            }
            videoURL = url
            let p = AVPlayer(url: url); player = p; p.play()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            self.error = "Couldn't make the video. Try again."
        }
    }
}

struct ReelFrame { let image: UIImage; let day: Int; let weight: Double? }

enum ReelBuilder {
    static let size = CGSize(width: 1080, height: 1920)
    static let beat = 0.5 // 120 BPM, one photo per beat
    static let fps: Int32 = 30
    static let violet = UIColor(red: 0x5B / 255, green: 0x3B / 255, blue: 1, alpha: 1)

    static func duration(for count: Int) -> Double { beat * Double(4 + count + 8) }

    static func sample<T>(_ items: [T], max: Int) -> [T] {
        guard items.count > max, max > 1 else { return items }
        return (0..<max).map { items[Int((Double($0) * Double(items.count - 1) / Double(max - 1)).rounded())] }
    }

    static func make(frames: [ReelFrame], progress: @escaping (Double) -> Void) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            let dir = FileManager.default.temporaryDirectory
            let silent = dir.appendingPathComponent("reel-video.mp4")
            let music = dir.appendingPathComponent("reel-music.caf")
            let output = dir.appendingPathComponent("showup-transformation.mp4")
            for url in [silent, music, output] { try? FileManager.default.removeItem(at: url) }
            let total = duration(for: frames.count)
            try writeVideo(frames: frames, total: total, to: silent) { progress($0 * 0.8) }
            try writeMusic(seconds: total, to: music)
            try await mux(video: silent, audio: music, to: output)
            progress(1)
            return output
        }.value
    }

    // MARK: Video

    private static func writeVideo(frames: [ReelFrame], total: Double, to url: URL, progress: (Double) -> Void) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        let count = Int(total * Double(fps))
        for index in 0..<count {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
            guard let pool = adaptor.pixelBufferPool else { break }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                   bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                ctx.translateBy(x: 0, y: size.height); ctx.scaleBy(x: 1, y: -1)
                UIGraphicsPushContext(ctx)
                draw(time: Double(index) / Double(fps), frames: frames)
                UIGraphicsPopContext()
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: fps))
            if index % 15 == 0 { progress(Double(index) / Double(count)) }
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    private static func ease(_ t: Double) -> Double { let c = min(max(t, 0), 1); return 1 - pow(1 - c, 3) }

    private static func cover(_ image: UIImage, in rect: CGRect, zoom: CGFloat = 1, alpha: CGFloat = 1) {
        let scale = max(rect.width / image.size.width, rect.height / image.size.height) * zoom
        let w = image.size.width * scale, h = image.size.height * scale
        UIGraphicsGetCurrentContext()?.saveGState()
        UIBezierPath(rect: rect).addClip()
        image.draw(in: CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h), blendMode: .normal, alpha: alpha)
        UIGraphicsGetCurrentContext()?.restoreGState()
    }

    private static func text(_ string: String, size: CGFloat, weight: UIFont.Weight, color: UIColor = .white, at point: CGPoint, align: NSTextAlignment) {
        let style = NSMutableParagraphStyle(); style.alignment = align
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: style, .kern: -size * 0.02]
        let width: CGFloat = 1000
        let x = align == .center ? point.x - width / 2 : (align == .right ? point.x - width : point.x)
        (string as NSString).draw(in: CGRect(x: x, y: point.y - size, width: width, height: size * 1.3), withAttributes: attrs)
    }

    private static func draw(time t: Double, frames: [ReelFrame]) {
        let W = size.width, H = size.height
        UIColor(white: 0.04, alpha: 1).setFill(); UIRectFill(CGRect(origin: .zero, size: size))
        let intro = beat * 4, middle = beat * Double(frames.count)
        guard let first = frames.first, let last = frames.last else { return }

        if t < intro {
            let p = ease(t / intro)
            cover(first.image, in: CGRect(origin: .zero, size: size), zoom: CGFloat(1.15 - 0.1 * p))
            UIColor(white: 0.04, alpha: 0.55).setFill(); UIRectFillUsingBlendMode(CGRect(origin: .zero, size: size), .normal)
            let a = UIColor.white.withAlphaComponent(CGFloat(p))
            text("My transformation", size: 64, weight: .light, color: a, at: CGPoint(x: W / 2, y: H / 2 - 40), align: .center)
            text("Day \(first.day) → \(last.day)", size: 140, weight: .light, color: a, at: CGPoint(x: W / 2, y: H / 2 + 130), align: .center)
        } else if t < intro + middle {
            let local = t - intro
            let i = min(frames.count - 1, Int(local / beat))
            let within = (local - Double(i) * beat) / beat
            cover(frames[i].image, in: CGRect(origin: .zero, size: size), zoom: CGFloat(1.04 + within * 0.05))
            if i > 0, within < 0.25 { cover(frames[i - 1].image, in: CGRect(origin: .zero, size: size), zoom: 1.09, alpha: CGFloat(1 - within / 0.25)) }
            if let ctx = UIGraphicsGetCurrentContext(),
               let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0.04, alpha: 0).cgColor, UIColor(white: 0.04, alpha: 0.78).cgColor] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: H * 0.62), end: CGPoint(x: 0, y: H), options: [])
            }
            text("DAY", size: 44, weight: .light, at: CGPoint(x: 80, y: H - 300), align: .left)
            text("\(frames[i].day)", size: 220, weight: .light, at: CGPoint(x: 70, y: H - 110), align: .left)
            if let kg = frames[i].weight, kg > 0 { text(String(format: "%.1f kg", kg), size: 56, weight: .regular, at: CGPoint(x: W - 80, y: H - 130), align: .right) }
            UIColor.white.withAlphaComponent(0.25).setFill(); UIRectFill(CGRect(x: 80, y: 90, width: W - 160, height: 8))
            violet.setFill(); UIRectFill(CGRect(x: 80, y: 90, width: (W - 160) * CGFloat((Double(i) + within) / Double(frames.count)), height: 8))
        } else {
            let p = ease((t - intro - middle) / (beat * 2))
            let gap: CGFloat = 16, half = (W - gap) / 2, top: CGFloat = 300, h: CGFloat = 1080
            cover(first.image, in: CGRect(x: -40 * CGFloat(1 - p), y: top, width: half, height: h))
            cover(last.image, in: CGRect(x: half + gap + 40 * CGFloat(1 - p), y: top, width: half, height: h))
            let a = UIColor.white.withAlphaComponent(CGFloat(p))
            text("DAY \(first.day)", size: 44, weight: .regular, color: a, at: CGPoint(x: half / 2, y: top - 30), align: .center)
            text("DAY \(last.day)", size: 44, weight: .regular, color: a, at: CGPoint(x: half + gap + half / 2, y: top - 30), align: .center)
            text("\(frames.count) check-ins.", size: 104, weight: .light, color: a, at: CGPoint(x: W / 2, y: top + h + 170), align: .center)
            text("Just show up.", size: 64, weight: .light, color: UIColor.white.withAlphaComponent(CGFloat(p) * 0.7), at: CGPoint(x: W / 2, y: top + h + 270), align: .center)
            if let mark = UIImage(named: "ShowupMark") { mark.draw(in: CGRect(x: W / 2 - 160, y: H - 210, width: 70, height: 70), blendMode: .normal, alpha: CGFloat(p)) }
            text("showup", size: 60, weight: .semibold, color: a, at: CGPoint(x: W / 2 - 70, y: H - 150), align: .left)
        }
    }

    // MARK: Music — an original beat (kick, hat, bass, pad) synthesised on device

    private static func writeMusic(seconds: Double, to url: URL) throws {
        let rate = 44_100.0
        let frames = AVAudioFrameCount(seconds * rate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let out = buffer.floatChannelData?[0] else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = frames
        let roots: [Double] = [55, 43.65, 48.99, 41.2]
        var seed: UInt32 = 7
        for n in 0..<Int(frames) {
            let t = Double(n) / rate
            let beatIndex = Int(t / beat), inBeat = t - Double(beatIndex) * beat
            let root = roots[(beatIndex / 4) % roots.count]
            var s = 0.0
            // kick
            if inBeat < 0.3 { let f = 42 + 98 * exp(-inBeat * 25); s += 0.9 * sin(2 * .pi * f * inBeat) * exp(-inBeat * 14) }
            // off-beat hat
            let hatT = inBeat - beat / 2
            if hatT >= 0, hatT < 0.05 { seed = seed &* 1_664_525 &+ 1_013_904_223; s += 0.12 * (Double(seed) / Double(UInt32.max) * 2 - 1) * (1 - hatT / 0.05) }
            // bass
            let bf = root * (beatIndex % 4 == 3 ? 1.5 : 1)
            let saw = 2 * (bf * t - floor(0.5 + bf * t))
            s += 0.18 * saw * exp(-inBeat * 4)
            // pad
            let barT = t - Double(beatIndex / 4) * beat * 4
            let env = min(barT / 0.4, 1) * max(0, 1 - barT / (beat * 4))
            s += 0.03 * env * (sin(2 * .pi * root * 4 * t) + sin(2 * .pi * root * 6 * t) + sin(2 * .pi * root * 5 * 1.2 * t))
            // fade out the last two seconds
            let fade = min(1, (seconds - t) / 2)
            out[n] = Float(tanh(s * 0.9) * 0.8 * fade)
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }

    private static func mux(video: URL, audio: URL, to output: URL) async throws {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: video), audioAsset = AVURLAsset(url: audio)
        let duration = try await videoAsset.load(.duration)
        if let track = try await videoAsset.loadTracks(withMediaType: .video).first,
           let target = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try target.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: track, at: .zero)
        }
        if let track = try await audioAsset.loadTracks(withMediaType: .audio).first,
           let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            let audioDuration = try await audioAsset.load(.duration)
            try target.insertTimeRange(CMTimeRange(start: .zero, duration: min(duration, audioDuration)), of: track, at: .zero)
        }
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else { throw CocoaError(.fileWriteUnknown) }
        export.outputURL = output
        export.outputFileType = .mp4
        await export.export()
        if export.status != .completed { throw export.error ?? CocoaError(.fileWriteUnknown) }
    }
}
