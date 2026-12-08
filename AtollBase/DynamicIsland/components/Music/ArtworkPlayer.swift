import AppKit
import Combine
import Defaults
import SwiftUI

@MainActor
final class ArtworkPlayer: NSObject {
    static let shared = ArtworkPlayer()
    private var player: NSWindow?
    private var panels: [NSPanel] = []
    private var subscriptions = Set<AnyCancellable>()

    func restoreLights() {
        Defaults.publisher(.beatSideLights)
            .combineLatest(Defaults.publisher(.movingEdgeLight))
            .map { $0.newValue || $1.newValue }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshPanels() }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.refreshPanels() }
            .store(in: &subscriptions)
    }

    func show() {
        if player == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 560),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Draggle"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = .black
            window.minSize = NSSize(width: 360, height: 380)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ArtworkPlayerView())
            window.center()
            player = window
        }
        NSApp.activate(ignoringOtherApps: true)
        player?.makeKeyAndOrderFront(nil)
    }

    private func refreshPanels() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        guard Defaults[.beatSideLights] || Defaults[.movingEdgeLight] else { return }
        for screen in NSScreen.screens {
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .statusBar + 1
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.contentView = NSHostingView(rootView: DisplayLighting())
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }
}

private struct ArtworkPlayerView: View {
    @ObservedObject var music = MusicManager.shared
    @State private var settings = false

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: music.albumArt)
                .resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 8)
            Text(music.songTitle).font(.title2.bold()).lineLimit(1)
            Text(music.artistName).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 22) {
                control("backward.fill", "Previous track", music.previousTrack)
                control(music.isPlaying ? "pause.fill" : "play.fill",
                        music.isPlaying ? "Pause" : "Play", music.togglePlay)
                control("forward.fill", "Next track", music.nextTrack)
            }
            Button { settings.toggle() } label: {
                Label("Подсветка", systemImage: "lightbulb")
            }
            .popover(isPresented: $settings) { LightingSettings() }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .preferredColorScheme(.dark)
    }

    private func control(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 32, height: 32)
        }
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text(label))
    }
}

private struct LightingSettings: View {
    @Default(.beatSideLights) var sides
    @Default(.movingEdgeLight) var edge
    @AppStorage("lightIntensity") var intensity = 0.75
    @AppStorage("lightThickness") var thickness = 6.0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle("Боковая подсветка в такт музыке", isOn: $sides)
            Toggle("Движение света по контуру", isOn: $edge)
            Slider(value: $intensity, in: 0...1) { Text("Яркость") }
            Slider(value: $thickness, in: 1...24) { Text("Ширина") }
        }
        .toggleStyle(.switch)
        .padding(20).frame(width: 330)
    }
}

private struct DisplayLighting: View {
    @ObservedObject var music = MusicManager.shared
    @Default(.beatSideLights) var sides
    @Default(.movingEdgeLight) var edge
    @AppStorage("lightIntensity") var intensity = 0.75
    @AppStorage("lightThickness") var thickness = 6.0
    @State private var tint = Color.white

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !edge && !music.isPlaying)) { frame in
            ZStack {
                if sides && music.isPlaying {
                    let bass = Double(AudioTap.shared.getSmoothedMagnitudes().prefix(2).max() ?? 0)
                    HStack(spacing: 0) {
                        LinearGradient(colors: [tint, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: thickness * 6)
                        Spacer()
                        LinearGradient(colors: [.clear, tint], startPoint: .leading, endPoint: .trailing)
                            .frame(width: thickness * 6)
                    }
                    .opacity(min(1, bass * 2))
                }
                if edge {
                    let angle = frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 8) * 45
                    let gradient = AngularGradient(colors: [tint, tint.opacity(0.12), tint.opacity(0.35), tint],
                                                   center: .center, angle: .degrees(angle))
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(gradient, lineWidth: thickness)
                        .shadow(color: tint.opacity(0.7), radius: thickness)
                }
            }
            .opacity(intensity)
        }
        .ignoresSafeArea()
        .onReceive(music.$albumArt) { tint = Color(nsColor: $0.quickAverageColor()) }
    }
}
