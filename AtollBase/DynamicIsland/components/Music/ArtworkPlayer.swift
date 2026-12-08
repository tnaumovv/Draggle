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
        if UserDefaults.standard.object(forKey: "lightGlow") == nil {
            let previousWidth = UserDefaults.standard.object(forKey: "lightThickness") as? Double ?? 6
            UserDefaults.standard.set(previousWidth, forKey: "lightGlow")
        }
        refreshPanels()
        Defaults.publisher(keys: [Defaults.Keys.beatSideLights, Defaults.Keys.movingEdgeLight], options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateLightingVisibility() }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.refreshPanels() }
            .store(in: &subscriptions)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateLightingVisibility() }
            .store(in: &subscriptions)
    }

    func show() {
        if player == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 610),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Draggle"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.backgroundColor = .black
            window.collectionBehavior.insert(.fullScreenPrimary)
            window.isMovableByWindowBackground = true
            window.minSize = NSSize(width: 360, height: 380)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ArtworkPlayerView())
            window.center()
            player = window
        }
        NSApp.activate(ignoringOtherApps: true)
        player?.makeKeyAndOrderFront(nil)
        updateLightingVisibility()
    }

    func selectDisplay(_ identifier: String) {
        Defaults[.lightingDisplay] = identifier
        refreshPanels()
    }

    private func refreshPanels() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
        updateLightingVisibility()
    }

    func updateLightingVisibility() {
        guard Defaults[.beatSideLights] || Defaults[.movingEdgeLight] else {
            panels.forEach { $0.orderOut(nil) }
            panels.removeAll()
            return
        }
        guard panels.isEmpty else {
            panels.forEach { $0.orderFrontRegardless() }
            return
        }
        let target = Defaults[.lightingDisplay]
        for screen in NSScreen.screens where target == "all" || screen.displayUUID == target {
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.hidesOnDeactivate = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .screenSaver
            panel.animationBehavior = .none
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            let content = NSHostingView(rootView: DisplayLighting())
            content.sizingOptions = []
            panel.contentView = content
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }
}

@MainActor
private final class CoverPalette: ObservableObject {
    static let shared = CoverPalette()
    @Published private(set) var colors = [Color.gray, Color.white]
    private var changes: AnyCancellable?
    private init() {
        changes = MusicManager.shared.$albumArt
            .receive(on: DispatchQueue.main)
            .sink { [weak self] image in
                image.prominentOpposingColors { first, second in
                    guard MusicManager.shared.albumArt === image else { return }
                    self?.colors = [Color(nsColor: first), Color(nsColor: second)]
                }
            }
    }
}

private func rgbColor(_ rgb: Int) -> Color {
    Color(.sRGB, red: Double((rgb >> 16) & 255) / 255,
          green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
}

private struct ArtworkPlayerView: View {
    @ObservedObject private var music = MusicManager.shared
    @ObservedObject private var palette = CoverPalette.shared
    @State private var inspector = false
    @State private var expandedArt = true
    @Environment(\.accessibilityReduceMotion) private var reduceArtMotion
    @State private var popover = false
    @AppStorage("lightAutoColor") private var automatic = true
    @AppStorage("lightPrimaryRGB") private var primary = 0x86D5CA

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 760
            HStack(spacing: 0) {
                VStack(spacing: 14) {
                    HStack {
                        Spacer()
                        Button {
                            if wide { inspector.toggle() } else { popover.toggle() }
                        } label: { Label("Подсветка", systemImage: "slider.horizontal.3") }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .popover(isPresented: $popover) { LightingSettings().frame(width: 300) }
                    }
                    Spacer(minLength: 0)
                    Button {
                        withAnimation(reduceArtMotion ? nil : .easeInOut(duration: 0.4)) { expandedArt.toggle() }
                    } label: {
                        GeometryReader { area in
                            let side = min(area.size.width, area.size.height) * (expandedArt ? 1 : 0.63)
                            ZStack {
                                if expandedArt {
                                    ForEach([-1.0, 1.0], id: \.self) { direction in
                                        Image(nsImage: music.albumArt).resizable().scaledToFill()
                                            .frame(width: side, height: side).clipped()
                                            .scaleEffect(x: -1, y: 1)
                                            .blur(radius: max(14, side * 0.075))
                                            .mask(LinearGradient(stops: [
                                                .init(color: .clear, location: 0),
                                                .init(color: .white, location: 0.28),
                                                .init(color: .white, location: 0.72),
                                                .init(color: .clear, location: 1)
                                            ], startPoint: .top, endPoint: .bottom))
                                            .opacity(0.57)
                                            .offset(x: direction * (area.size.width / 2 + side * 0.32))
                                    }
                                }
                                Image(nsImage: music.albumArt).resizable().scaledToFit()
                                    .frame(width: side, height: side)
                                    .clipShape(RoundedRectangle(cornerRadius: expandedArt ? 4 : 16))
                            }.frame(width: area.size.width, height: area.size.height).clipped()
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, -24)
                    .accessibilityLabel(expandedArt ? "Уменьшить обложку" : "Развернуть обложку")
                    Text(music.songTitle).font(.system(size: 24, weight: .bold))
                        .lineLimit(1).help(music.songTitle)
                    Text(music.artistName).foregroundStyle(.secondary).lineLimit(1)
                    HStack(spacing: 12) {
                        transport("gobackward.15", "Назад на 15 секунд") { music.seek(by: -15) }
                        transport("backward.fill", "Предыдущий трек", action: music.previousTrack)
                        transport(music.isPlaying ? "pause.fill" : "play.fill",
                                  music.isPlaying ? "Пауза" : "Воспроизвести", main: true, action: music.togglePlay)
                        transport("forward.fill", "Следующий трек", action: music.nextTrack)
                        transport("goforward.15", "Вперёд на 15 секунд") { music.seek(by: 15) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RadialGradient(colors: [(automatic ? palette.colors[0] : rgbColor(primary)).opacity(0.34), .black],
                                           center: .center, startRadius: 12, endRadius: max(260, geometry.size.height * 0.7)))
                if wide && inspector {
                    Divider()
                    ScrollView { LightingSettings() }
                        .frame(width: 300).background(Color(white: 0.075))
                }
            }
        }.background(.black).preferredColorScheme(.dark)
    }

    private func transport(_ symbol: String, _ label: String, main: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: main ? 20 : 16, weight: .semibold))
                .frame(width: main ? 54 : 38, height: main ? 54 : 38)
                .foregroundStyle(main ? Color.black : .white)
                .background(main ? Color.white : .white.opacity(0.10), in: Circle())
        }.buttonStyle(.plain).accessibilityLabel(label).help(label)
    }
}

private struct LightingSettings: View {
    @Default(.beatSideLights) var sides
    @Default(.movingEdgeLight) var edge
    @Default(.lightingMotion) var motion
    @Default(.lightingDisplay) var display
    @AppStorage("lightIntensity") var intensity = 0.75
    @AppStorage("lightThickness") var thickness = 6.0
    @AppStorage("lightGlow") var glow = 6.0
    @AppStorage("lightAutoColor") var automatic = true
    @AppStorage("lightPrimaryRGB") var primary = 0x86D5CA
    @AppStorage("lightSecondaryRGB") var secondary = 0xFFAE78
    @State private var screens = NSScreen.displayPickerItems()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Подсветка").font(.title2.bold())
            Toggle("Свет по контуру", isOn: $edge)
            Picker("Движение", selection: $motion) {
                Text("По ритму").tag("music")
                Text("Плавно").tag("idle")
                Text("Покой").tag("static")
            }.pickerStyle(.segmented).labelsHidden().disabled(!edge)
            Toggle("Боковые огни в такт", isOn: $sides)
            Divider()
            parameter("Линия", $thickness, 1...24, "\(Int(thickness)) пт")
            parameter("Ореол", $glow, 0...64, "\(Int(glow)) пт")
            parameter("Яркость", $intensity, 0...1, "\(Int(intensity * 100)) %")
            Divider()
            Toggle("Цвета обложки", isOn: $automatic)
            if !automatic {
                HStack {
                    ColorPicker("Первый", selection: binding($primary), supportsOpacity: false)
                    Spacer()
                    ColorPicker("Второй", selection: binding($secondary), supportsOpacity: false)
                }
            }
            Picker("Экран", selection: Binding(get: { display }, set: ArtworkPlayer.shared.selectDisplay)) {
                Text("Все экраны").tag("all")
                ForEach(screens, id: \.uuid) { Text($0.label).tag($0.uuid) }
                if display != "all" && !screens.contains(where: { $0.uuid == display }) {
                    Text("Экран отключён").tag(display)
                }
            }
        }
        .toggleStyle(.switch).padding(20)
        .onChange(of: sides) { _, _ in ArtworkPlayer.shared.updateLightingVisibility() }
        .onChange(of: edge) { _, _ in ArtworkPlayer.shared.updateLightingVisibility() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            screens = NSScreen.displayPickerItems()
        }
    }

    private func binding(_ rgb: Binding<Int>) -> Binding<Color> {
        Binding(get: { rgbColor(rgb.wrappedValue) }, set: { value in
            guard let c = NSColor(value).usingColorSpace(.sRGB) else { return }
            func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
            rgb.wrappedValue = (byte(c.redComponent) << 16) | (byte(c.greenComponent) << 8) | byte(c.blueComponent)
        })
    }

    private func parameter(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>,
                           _ readout: String) -> some View {
        VStack(spacing: 4) {
            HStack { Text(name); Spacer(); Text(readout).foregroundStyle(.secondary).monospacedDigit() }
            Slider(value: value, in: range) { Text(name) }.labelsHidden().accessibilityValue(readout)
        }
    }
}

private struct DisplayLighting: View {
    @ObservedObject private var palette = CoverPalette.shared
    @Default(.beatSideLights) var sides
    @Default(.movingEdgeLight) var edge
    @Default(.lightingMotion) var motion
    @AppStorage("lightIntensity") var intensity = 0.75
    @AppStorage("lightThickness") var thickness = 6.0
    @AppStorage("lightGlow") var glow = 6.0
    @AppStorage("lightAutoColor") var automatic = true
    @AppStorage("lightPrimaryRGB") var primary = 0x86D5CA
    @AppStorage("lightSecondaryRGB") var secondary = 0xFFAE78
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let colors = automatic ? palette.colors : [rgbColor(primary), rgbColor(secondary)]
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || (!sides && (!edge || motion == "static")))) { frame in
            let bass = min(1, 2 * Double(AudioTap.shared.getSmoothedMagnitudes().prefix(2).max() ?? 0))
            ZStack {
                if sides {
                    GeometryReader { area in
                        let reach = min(area.size.width * 0.22, 48 + glow * 1.6 + thickness * 2)
                        HStack(spacing: 0) {
                            ForEach(0..<2) { index in
                                if index == 1 { Spacer(minLength: 0) }
                                Ellipse().fill(RadialGradient(colors: [colors[index], colors[index].opacity(0.42), .clear],
                                                            center: .center, startRadius: 0, endRadius: 50))
                                    .frame(width: 100, height: 100)
                                    .scaleEffect(x: reach / 50, y: area.size.height / 135)
                                    .frame(width: 0, height: area.size.height)
                            }
                        }.opacity(reduceMotion ? 0.25 : bass)
                    }
                }
                if edge {
                    GeometryReader { area in
                        let seconds = frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12)
                        let phase = reduceMotion || motion == "static" ? 0 : seconds * .pi / 6
                        let energy = motion == "music" && !reduceMotion ? bass : 0.72
                        let band = min(min(area.size.width, area.size.height) / 2,
                                       thickness * 2 + 20 + glow * 2 + 8 * sqrt(glow))
                        Rectangle().strokeBorder(.white, lineWidth: band)
                            .colorEffect(ShaderLibrary.ambientRim(.float2(area.size), .color(colors[0]), .color(colors[1]),
                                                                .float(phase), .float(thickness), .float(glow), .float(energy)))
                    }
                }
            }.opacity(intensity)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea()
    }
}
