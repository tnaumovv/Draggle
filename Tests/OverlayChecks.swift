import AppKit
import SwiftUI

@main
struct OverlayChecks {
    @MainActor
    static func main() async throws {
        let track = DraggleTrack(title: "Дорога на север", artist: "Тихая линия", isPlaying: true)
        var state = OverlayState()
        check(state.presentation == .hidden, "idle panel is hidden")
        state.media = .track(track)
        check(state.presentation == .hidden, "a new track cannot reveal the closed panel")
        state.expanded = true
        check(state.presentation == .player(track, pending: false, power: false), "compact panel expands")

        state.receivePower(.external)
        check(state.notice == nil, "starting on AC does not display a notice")
        state.receivePower(.battery)
        state.receivePower(.external)
        let first = try require(state.notice, "battery to AC produces a notice")
        check(state.presentation == .player(track, pending: false, power: true), "expanded transport keeps the power notice inline")
        state.receivePower(.external)
        check(state.notice == first, "duplicate IOKit events do not restart the notice")
        state.expanded = false
        check(state.presentation == .hidden, "power cannot reveal the closed panel")
        state.expireNotice(first)
        check(state.presentation == .hidden, "expired notice leaves the player closed")

        state.receivePower(.battery)
        state.receivePower(nil)
        state.receivePower(.external)
        let second = try require(state.notice, "reconnection produces a new notice")
        check(second != first, "notice identifiers are unique across connections")
        state.expireNotice(first)
        check(state.notice == second, "stale expiration leaves the current status visible")
        state.setPowerNotices(false)
        check(state.notice == nil, "disabling power display dismisses the notice immediately")
        state.setPowerNotices(true)
        check(state.notice == nil, "re-enabling does not replay an old connection")

        state.media = .permissionDenied
        state.expanded = true
        check(state.presentation == .recovery(.permission, power: false), "denial has recovery UI")
        state.receivePower(.battery)
        state.receivePower(.external)
        check(state.presentation == .recovery(.permission, power: true), "recovery keeps its action during charging")
        state.suspend()
        check(state.presentation == .hidden && state.notice == nil, "sleep hides and clears the notice")
        state.resume()
        state.receivePower(.external)
        check(state.notice == nil, "wake establishes a fresh initial AC state")

        let screen = CGRect(x: -1_440, y: 0, width: 1_440, height: 900)
        let visible = CGRect(x: -1_440, y: 50, width: 1_440, height: 826)
        check(PanelGeometry.notchBounds(screen: screen, topInset: 0, left: nil, right: nil) == nil, "no notch leaves the menu fallback")
        let notch = PanelGeometry.notchBounds(screen: screen, topInset: 38,
            left: CGRect(x: -1_440, y: 862, width: 620, height: 38),
            right: CGRect(x: -620, y: 862, width: 620, height: 38))
        check(notch == CGRect(x: -820, y: 862, width: 200, height: 38), "hit area follows the actual cutout")
        let centered = try require(
            PanelGeometry.frame(size: CGSize(width: 336, height: 171), centerX: screen.midX,
                                top: visible.maxY, visible: visible),
            "screen without a notch can fit the panel"
        )
        check(centered.midX == screen.midX && centered.maxY == visible.maxY, "negative origin is handled and the window is top-anchored")
        let clipped = try require(
            PanelGeometry.frame(size: centered.size, centerX: -1_440, top: visible.maxY, visible: visible),
            "off-center notch can fit by clamping horizontally"
        )
        check(clipped.minX == visible.minX, "panel never extends off the usable screen")
        check(PanelGeometry.frame(size: centered.size, centerX: 0, top: 30, visible: visible) == nil,
              "unusable area falls back to the menu")
        try await verifyPlayback()
        if CommandLine.arguments.count == 3 {
            let tokens = try DraggleTokens.load(from: URL(fileURLWithPath: CommandLine.arguments[1]))
            try verifyPanels(tokens: tokens, track: track, output: URL(fileURLWithPath: CommandLine.arguments[2]))
        }
        print("Overlay transitions and display geometry passed.")
    }

    @MainActor
    private static func verifyPlayback() async throws {
        let transport = FixtureMusic()
        let playback = PlaybackController(transport: transport)
        playback.setProcess(123)
        playback.setEnabled(true)
        try await eventually("background reads stop for consent") { playback.state == .permissionRequired }
        playback.setEnabled(true, prompt: true)
        try await eventually("explicit consent loads track") { playback.state.track?.isPlaying == true }
        playback.perform(.toggle)
        playback.perform(.toggle)
        try await eventually("pause refreshes track state") { playback.state.track?.isPlaying == false }
        let pauseCount = await transport.commands.count
        check(pauseCount == 1, "a second press waits for the first response")
        playback.perform(.toggle)
        try await eventually("play refreshes track state") { playback.state.track?.isPlaying == true }
        playback.perform(.next)
        try await eventually("next changes the displayed track") { playback.state.track?.title == "Второй трек" }
        playback.perform(.previous)
        try await eventually("previous restores the track") { playback.state.track?.title == "Первый трек" }
        playback.setProcess(nil)
        check(playback.state == .closed, "closing Music clears the track")
        playback.setEnabled(false)
        check(playback.state == .disabled, "disconnect clears the integration state")
        print("Playback consent, pause, resume, next, previous and Music closure passed against the test transport.")
    }

    @MainActor
    private static func eventually(_ scenario: String, _ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let until = clock.now + .seconds(2)
        while !condition() {
            guard clock.now < until else { throw CheckFailure(scenario: scenario) }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @MainActor
    private static func verifyPanels(tokens: DraggleTokens, track: DraggleTrack, output: URL) throws {
        let app = NSApplication.shared
        var toggleCount = 0
        let panel = PanelController { toggleCount += 1 }
        let expanded = content(.player(track, pending: false, power: false), tokens: tokens)
        let inline = content(.player(track, pending: false, power: true), tokens: tokens)
        panel.present(content(.hidden, tokens: tokens))
        if let trigger = app.windows.first(where: { $0.title == "Draggle · Вырез" && $0.isVisible }) {
            let button = try require(trigger.contentView as? NSButton, "cutout uses a native button")
            button.performClick(nil)
            check(toggleCount == 1 && !trigger.canBecomeKey, "cutout activates without taking key focus")
            panel.present(content(.hidden, tokens: tokens), active: false)
            check(!trigger.isVisible, "the cutout stops receiving input during sleep")
        }
        panel.present(expanded)
        let window = try require(app.windows.first { $0.title == "Draggle" }, "Draggle NSPanel exists")
        if !NSScreen.screens.isEmpty {
            check(window.isVisible && !window.canBecomeKey, "compiled panel opens as a non-key window")
            if panel.hasNotch, let trigger = app.windows.first(where: { $0.title == "Draggle · Вырез" }) {
                check(window.frame.maxY == trigger.frame.maxY, "expanded silhouette touches the display edge")
                check(trigger.level.rawValue > window.level.rawValue, "cutout remains clickable over the player")
            }
            let top = window.frame.maxY
            panel.present(expanded)
            let original = window.frame
            panel.present(inline)
            check(window.frame.maxY == top && window.frame.width == original.width &&
                  window.frame.height > original.height, "inline charging grows downward while controls keep their anchor")
            panel.hide()
            check(!window.isVisible, "panel can be dismissed")
        }
        var observedInitialPower = false
        let powerMonitor = PowerSourceMonitor { _ in observedInitialPower = true }
        powerMonitor.start()
        powerMonitor.stop()
        check(observedInitialPower, "real IOKit adapter delivers an initial snapshot")

        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for (name, view, width) in [
            ("S02", expanded, tokens.layout.expandedWidth),
            ("S03", content(.player(track, pending: false, power: true), tokens: tokens), tokens.layout.expandedWidth),
            ("S02-permission", content(.recovery(.permission, power: false), tokens: tokens), tokens.layout.expandedWidth),
        ] {
            let image = ImageRenderer(content: view.frame(width: width).padding(tokens.layout.screenGap)
                .environment(\.colorScheme, .dark))
            image.scale = 2
            let pixels = try require(image.cgImage, "renders \(name)")
            let data = try require(NSBitmapImageRep(cgImage: pixels).representation(using: .png, properties: [:]),
                                   "encodes \(name)")
            try data.write(to: output.appendingPathComponent("\(name).png"), options: .atomic)
        }
        print("Native window, IOKit initial reading and three screen captures passed.")
    }

    @MainActor
    private static func content(_ presentation: OverlayPresentation, tokens: DraggleTokens) -> OverlayContent {
        OverlayContent(tokens: tokens, presentation: presentation, close: {}, recover: {}, perform: { _ in })
    }

    private static func check(_ condition: @autoclosure () -> Bool, _ scenario: String) {
        precondition(condition(), scenario)
    }

    private static func require<T>(_ value: T?, _ scenario: String) throws -> T {
        guard let value else { throw CheckFailure(scenario: scenario) }
        return value
    }

    private struct CheckFailure: Error {
        let scenario: String
    }
}

private actor FixtureMusic: MusicTransport {
    private var consent = false
    private var playing = true
    private var firstTrack = true
    private(set) var commands: [MusicCommand] = []

    func snapshot(pid: pid_t, allowPrompt: Bool) async throws -> DraggleTrack? {
        if allowPrompt { consent = true }
        guard consent else { throw MusicClientError.permissionRequired }
        return DraggleTrack(title: firstTrack ? "Первый трек" : "Второй трек", artist: nil, isPlaying: playing)
    }

    func send(_ command: MusicCommand, pid: pid_t) async throws {
        commands.append(command)
        switch command {
        case .play: playing = true
        case .pause: playing = false
        case .next: firstTrack = false
        case .previous: firstTrack = true
        }
    }
}
