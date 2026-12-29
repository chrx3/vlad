// The ear of dictation: turns the sound that comes in by stdin into words, with
// SpeechAnalyzer, the speech recognition of macOS 26. It is on this Mac, and works
// with Siri and Dictation turned off in System Settings, which the older one that
// Objective-C reaches (SFSpeechRecognizer) does not. That is why this one piece is
// in Swift, and a program of its own: tools/app.sh leaves it beside Vlad, and
// dictate.m opens it for each dictation, so its model is let go with it.
//
//   vlad-ear es|en [ready]
//
// In: the rate as 4 bytes (UInt32, little endian) and then the sound, one channel
// of Float32. Out, a JSON a line:
//   {"loading": 0.4}                while macOS downloads the model of the language
//   {"closed": "…", "live": "…"}    the words so far: settled, and still a guess
//   {"done": true}                  at the end of the sound, with all of it told
//   {"error": "voice"|"model"|"sound"}
// With "ready" it reads nothing: {"locale": "es-CL", "installed": true}.
import AVFoundation
import Foundation
import Speech

func tell(_ what: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: what) else { return }
    FileHandle.standardOutput.write(data + Data([10]))
}

func fail(_ why: String) -> Never {
    tell(["error": why])
    exit(1)
}

/// The language as it is spoken where this Mac is, or another of the same.
func locale(_ tongue: String) async -> Locale? {
    let all = await SpeechTranscriber.supportedLocales.filter { $0.language.languageCode?.identifier == tongue }
    let here = Locale.current.region?.identifier
    let usual = tongue == "es" ? "ES" : "US"
    return all.first { $0.region?.identifier == here } ?? all.first { $0.region?.identifier == usual } ?? all.first
}

/// The model of the language, which macOS downloads the first time.
func install(_ ear: SpeechTranscriber) async throws {
    if await AssetInventory.status(forModules: [ear]) == .installed { return }
    guard let request = try await AssetInventory.assetInstallationRequest(supporting: [ear]) else { return }
    let progress = request.progress
    let teller = Task {
        while !Task.isCancelled {
            tell(["loading": progress.fractionCompleted])
            try? await Task.sleep(for: .milliseconds(300))
        }
    }
    defer { teller.cancel() }
    try await request.downloadAndInstall()
}

/// Up to "count" bytes, waiting for the first. Empty at the end.
func more(_ count: Int) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: count)
    let got = read(0, &bytes, count)
    return got > 0 ? Array(bytes[0..<got]) : []
}

/// Takes the sound to the format the model wants.
final class Tuner {
    let from: AVAudioFormat, to: AVAudioFormat, converter: AVAudioConverter
    var left: [UInt8] = []

    init?(rate: Double, to: AVAudioFormat) {
        guard (8000...384_000).contains(rate),
              let from = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: from, to: to) else { return nil }
        (self.from, self.to, self.converter) = (from, to, converter)
    }

    func feed(_ bytes: [UInt8]) -> AVAudioPCMBuffer? {
        // A sample may come cut in two.
        left += bytes
        let frames = left.count / 4
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: from, frameCapacity: AVAudioFrameCount(frames)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        left.withUnsafeBytes { _ = memcpy(buffer.floatChannelData![0], $0.baseAddress!, frames * 4) }
        left.removeFirst(frames * 4)
        return pass(buffer)
    }

    /// A moment of silence, that pushes the last word out of the converter.
    func rest() -> AVAudioPCMBuffer? { feed([UInt8](repeating: 0, count: Int(from.sampleRate * 0.3) * 4)) }

    private func pass(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let room = AVAudioFrameCount(Double(buffer.frameLength) * to.sampleRate / from.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: room) else { return nil }
        var fed = false
        let status = converter.convert(to: out, error: nil) { _, state in
            state.pointee = fed ? .noDataNow : .haveData
            defer { fed = true }
            return fed ? nil : buffer
        }
        return status == .error || out.frameLength == 0 ? nil : out
    }
}

@main
struct Ear {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count > 1, SpeechTranscriber.isAvailable, let spoken = await locale(args[1]) else { fail("voice") }
        let ear = SpeechTranscriber(locale: spoken, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if args.count > 2 {
            tell(["locale": spoken.identifier(.bcp47), "installed": await AssetInventory.status(forModules: [ear]) == .installed])
            return
        }
        // Read from the first moment, on a thread of its own: what is said while the
        // model loads waits here.
        let (sound, heard) = AsyncStream<[UInt8]>.makeStream()
        Thread.detachNewThread {
            while case let bytes = more(64 * 1024), !bytes.isEmpty { heard.yield(bytes) }
            heard.finish()
        }
        do { try await install(ear) } catch { fail("model") }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [ear]) else { fail("model") }
        let analyzer = SpeechAnalyzer(modules: [ear])
        let words = Task {
            var closed = ""
            for try await result in ear.results {
                let text = String(result.text.characters)
                if result.isFinal { closed += text }
                tell(["closed": closed, "live": result.isFinal ? "" : text])
            }
        }
        do {
            let (inputs, into) = AsyncStream<AnalyzerInput>.makeStream()
            try await analyzer.start(inputSequence: inputs)
            var head: [UInt8] = []
            var tuner: Tuner?
            for await var bytes in sound {
                if tuner == nil {
                    head += bytes
                    if head.count < 4 { continue }
                    let rate = head[0..<4].reversed().reduce(0) { $0 << 8 | UInt32($1) }
                    tuner = Tuner(rate: Double(rate), to: format)
                    if tuner == nil { fail("sound") }
                    bytes = Array(head[4...])
                }
                if let buffer = tuner?.feed(bytes) { into.yield(AnalyzerInput(buffer: buffer)) }
            }
            // With no sound at all the analyzer would wait for ever.
            if tuner == nil {
                tell(["done": true])
                exit(0)
            }
            if let buffer = tuner?.rest() { into.yield(AnalyzerInput(buffer: buffer)) }
            into.finish()
            try await analyzer.finalizeAndFinishThroughEndOfInput()
            try await words.value
        } catch { fail("model") }
        tell(["done": true])
    }
}
