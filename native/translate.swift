// The tongue of "Read the Screen": puts texts into another language with the
// translator of macOS, on this Mac. Only Swift reaches it, so it is a program of
// its own, as the ear of dictation: tools/app.sh leaves it beside Vlad, translate.m
// opens it for each screen, and its model is let go with it.
//
//   vlad-tongue es|en
//   vlad-tongue es|en get FROM TO
//   vlad-tongue es|en ready FROM TO
//
// The language is that of the interface. In: a JSON list of texts. What is in
// another language goes to that one; if hardly anything is, all goes from it to
// the other of the two. Out, a JSON a line:
//   {"from": "en", "to": "es"}
//   {"at": 3, "text": "…"}          the text 3 of the list, in the order given; one
//                                   that is in that language already never comes
//   {"slow": "en"}                 there is a quicker one for that language, that is
//                                   not on this Mac yet
//   {"error": "missing"|"unsupported"|"failed", "tongue": "fr"}
//   {"done": true}
//
// With "get" it asks macOS for that pair of languages, the quick ones if it has them:
// a window with the sheet of the system, where one chooses what to download. That is
// the only thing here that uses the network, and nothing of the screen goes in it.
//
// With "ready" it says how that pair stands, and asks nobody:
//   {"ready": "here"|"there"|"old"}  the quick ones are on this Mac; there is
//                                    something to download; this macOS has none quicker
import AppKit
import Foundation
import NaturalLanguage
import SwiftUI
import Translation

func tell(_ what: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: what) else { return }
    FileHandle.standardOutput.write(data + Data([10]))
}

func letters(_ text: String) -> Int { text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count }

/// "pt" and not "pt-BR"; Chinese keeps how it is written.
func plain(_ tongue: NLLanguage) -> String {
    tongue.rawValue.hasPrefix("zh") ? tongue.rawValue : String(tongue.rawValue.prefix { $0 != "-" })
}

/// The language of a text if it is long enough to be sure of it.
func surely(_ text: String) -> String? {
    guard letters(text) >= 12 else { return nil }
    let it = NLLanguageRecognizer()
    it.processString(text)
    guard let (tongue, sure) = it.languageHypotheses(withMaximum: 1).first, sure > 0.6, tongue != .undetermined else { return nil }
    return plain(tongue)
}

/// Which of two a few words are more likely in.
func either(_ text: String, _ a: String, _ b: String) -> String {
    let it = NLLanguageRecognizer()
    it.languageConstraints = [NLLanguage(a), NLLanguage(b)]
    it.processString(text)
    return it.dominantLanguage.map(plain) == a ? a : b
}

/// From which language each text goes, or nil if it stays, and to which.
func plan(_ texts: [String], home: String) -> (from: [String?], to: String) {
    let known = texts.map(surely)
    var share: [String: Int] = [:]
    for (text, tongue) in zip(texts, known) { if let tongue { share[tongue, default: 0] += letters(text) } }
    let all = share.values.reduce(0, +), ours = share[home] ?? 0
    // The order of a dictionary changes: between two alike, always the same.
    let foreign = share.filter { $0.key != home }.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    if let foreign, (all - ours) * 8 >= all {
        return (zip(texts, known).map { text, tongue in
            let it = tongue ?? either(text, home, foreign)
            return it == home ? nil : it
        }, home)
    }
    let other = home == "es" ? "en" : "es"
    // Only a few words: they say which of the two they are.
    if all == 0 {
        let said = either(texts.joined(separator: "\n"), home, other)
        return (texts.map { _ in said }, said == home ? other : home)
    }
    return (texts.map { _ in home }, other)
}

/// Whether macOS has a quicker one for them that is not on this Mac.
func quicker(_ from: String, _ to: String) async -> Bool {
    guard #available(macOS 26.4, *) else { return false }
    return await LanguageAvailability(preferredStrategy: .lowLatency)
        .status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: to)) == .supported
}

/// How a pair stands: see "ready" above.
func ready(_ from: String, _ to: String) async -> String {
    let a = Locale.Language(identifier: from), b = Locale.Language(identifier: to)
    if #available(macOS 26.4, *) {
        switch await LanguageAvailability(preferredStrategy: .lowLatency).status(from: a, to: b) {
        case .installed: return "here"
        case .supported: return "there"
        default: break
        }
    }
    return await LanguageAvailability().status(from: a, to: b) == .supported ? "there" : "old"
}

/// The quick one if its languages are here, and if not the one that is; an error if
/// there is none.
func session(_ from: String, _ to: String) async -> (TranslationSession?, String) {
    let a = Locale.Language(identifier: from), b = Locale.Language(identifier: to)
    if #available(macOS 26.4, *), await LanguageAvailability(preferredStrategy: .lowLatency).status(from: a, to: b) == .installed {
        return (TranslationSession(installedSource: a, target: b, preferredStrategy: .lowLatency), "")
    }
    switch await LanguageAvailability().status(from: a, to: b) {
    case .installed: return (TranslationSession(installedSource: a, target: b), "")
    case .supported: return (nil, "missing")
    default: return (nil, "unsupported")
    }
}

/// What is asked for, under the sheet of the system.
struct Getting: View {
    let from: String, to: String, spanish: Bool
    @State private var wanted: TranslationSession.Configuration?
    @State private var said = ""

    var body: some View {
        VStack(spacing: 8) {
            Text(spanish ? "Traducción en este Mac" : "Translation on this Mac").font(.headline)
            Text(said).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(width: 380, height: 130)
        .task { await ask() }
        .translationTask(wanted) { session in
            try? await session.prepareTranslation()
            NSApplication.shared.terminate(nil)
        }
    }

    func ask() async {
        let a = Locale.Language(identifier: from), b = Locale.Language(identifier: to)
        said = spanish ? "Descarga los dos idiomas. Lo que traduces no sale de tu Mac." : "Download both languages. What you translate never leaves your Mac."
        if #available(macOS 26.4, *), await quicker(from, to) {
            wanted = .init(source: a, target: b, preferredStrategy: .lowLatency)
        } else if await LanguageAvailability().status(from: a, to: b) == .supported {
            wanted = .init(source: a, target: b)
        } else {
            said = spanish ? "No queda nada que descargar: ya se usa la más rápida que hay para estos idiomas." : "There is nothing left to download: the fastest there is for these languages is in use."
        }
    }
}

@MainActor final class Window: NSObject, NSWindowDelegate {
    func windowWillClose(_ note: Notification) { NSApplication.shared.terminate(nil) }

    static func open(_ from: String, _ to: String, spanish: Bool) {
        let app = NSApplication.shared, keeper = Window()
        app.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 130), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Vlad"
        window.isReleasedWhenClosed = false
        window.delegate = keeper
        window.level = .floating
        window.contentView = NSHostingView(rootView: Getting(from: from, to: to, spanish: spanish))
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate()
        withExtendedLifetime(keeper) { app.run() }
    }
}

@main struct Tongue {
    static func main() async {
        let said = CommandLine.arguments
        if said.count == 5, said[2] == "get" {
            Window.open(said[3], said[4], spanish: said[1] == "es")
            return
        }
        if said.count == 5, said[2] == "ready" {
            tell(["ready": await ready(said[3], said[4])])
            return
        }
        let home = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "en"
        guard let texts = try? JSONSerialization.jsonObject(with: FileHandle.standardInput.readDataToEndOfFile()) as? [String], !texts.isEmpty else {
            tell(["done": true])
            return
        }
        let (from, to) = plan(texts, home: home)
        if let first = from.compactMap({ $0 }).first { tell(["from": first, "to": to]) }
        var open: [String: TranslationSession] = [:], none: Set<String> = [], had: [String: String] = [:]
        for (at, text) in texts.enumerated() {
            guard let tongue = from[at], !none.contains(tongue) else { continue }
            if open[tongue] == nil {
                let (one, why) = await session(tongue, to)
                guard let one else {
                    none.insert(tongue)
                    tell(["error": why, "tongue": tongue])
                    continue
                }
                open[tongue] = one
                if await quicker(tongue, to) { tell(["slow": tongue]) }
            }
            do {
                // What is several times on a screen is only put once.
                let said = if let kept = had[text] { kept } else { try await open[tongue]!.translate(text).targetText }
                had[text] = said
                if said != text { tell(["at": at, "text": said]) }
            } catch {
                none.insert(tongue)
                tell(["error": "failed", "tongue": tongue])
            }
        }
        tell(["done": true])
    }
}
