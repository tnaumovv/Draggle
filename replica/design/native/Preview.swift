import AppKit
import SwiftUI

@main
struct DragglePreview {
    @MainActor
    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else {
            throw PreviewError.usage
        }
        let tokens = try DraggleTokens.load(from: URL(fileURLWithPath: arguments[1]))
        if arguments[2] == "--window" {
            showWindow(tokens: tokens)
            return
        }
        let output = URL(fileURLWithPath: arguments[2], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try verifyLayout(tokens: tokens)
        try save(Gallery(tokens: tokens), at: output.appendingPathComponent("preview.png"))
        try save(StateGallery(tokens: tokens), at: output.appendingPathComponent("states.png"))
    }

    @MainActor
    private static func save<Content: View>(_ content: Content, at url: URL) throws {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = true
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw PreviewError.render
        }
        try data.write(to: url, options: .atomic)
        print("\(url.lastPathComponent): \(image.width) × \(image.height) px")
    }

    @MainActor
    private static func verifyLayout(tokens: DraggleTokens) throws {
        let style = DraggleStyle(tokens: tokens, scheme: .light)
        let track = Gallery.longTrack
        let layout = tokens.layout
        for width in [layout.minimumWidth, layout.expandedWidth] {
            let compact = try measure(DraggleCompactPlayer(style: style, track: track, open: {}), width: width)
            let player = try measure(DragglePlayer(style: style, track: track, perform: { _ in }, close: {}), width: width)
            let live = try measure(DragglePlayer(style: style, track: track, powerConnected: true,
                                                 perform: { _ in }, close: {}), width: width)
            guard compact.width <= width, compact.height == layout.compactHeight,
                  player.width == live.width, player.width <= width,
                  live.height - player.height == layout.statusHeight + style.space(.md) else {
                throw PreviewError.layout
            }
        }
        print("SwiftUI layout verified at \(Int(layout.minimumWidth)) and \(Int(layout.expandedWidth)) pt.")
    }

    @MainActor
    private static func measure<Content: View>(_ content: Content, width: CGFloat) throws -> CGSize {
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        guard let image = renderer.cgImage else { throw PreviewError.render }
        return CGSize(width: image.width, height: image.height)
    }

    @MainActor
    private static func showWindow(tokens: DraggleTokens) {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 888, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Draggle · Компоненты"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView:
            ScrollView([.vertical, .horizontal]) { Gallery(tokens: tokens) })
        let close = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification,
                                                           object: window, queue: .main) { _ in
            MainActor.assumeIsolated { NSApplication.shared.stop(nil) }
        }
        defer { NotificationCenter.default.removeObserver(close) }
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate()
        app.run()
    }

    private enum PreviewError: LocalizedError {
        case usage, render, layout

        var errorDescription: String? {
            switch self {
            case .usage: "Usage: draggle-preview tokens.json OUTPUT_DIRECTORY | --window"
            case .render: "SwiftUI could not render the preview."
            case .layout: "A panel overflowed or the power row changed the player geometry."
            }
        }
    }
}

private struct Gallery: View {
    let tokens: DraggleTokens

    static let longTrack = DraggleTrack(
        title: "Дорога на север, живая запись на студии у моря",
        artist: "Тихая линия и Станция рассвета",
        isPlaying: false
    )

    var body: some View {
        let style = DraggleStyle(tokens: tokens, scheme: .light)
        VStack(alignment: .leading, spacing: style.space(.xl)) {
            VStack(alignment: .leading, spacing: style.space(.xs)) {
                Text("Draggle")
                    .font(style.font(.display))
                    .tracking(-1.2)
                    .foregroundStyle(style.color(.text))
                Text("Панель для macOS")
                    .font(style.font(.sm))
                    .foregroundStyle(style.color(.muted))
            }
            HStack(alignment: .top, spacing: style.space(.lg)) {
                ThemeGallery(style: style, title: "Светлая тема")
                ThemeGallery(style: DraggleStyle(tokens: tokens, scheme: .dark), title: "Тёмная тема")
            }
        }
        .padding(style.space(.xxl))
        .background(style.color(.surface))
    }
}

private struct ThemeGallery: View {
    let style: DraggleStyle
    let title: String
    @State private var playing = true
    @State private var firstTrack = true
    @State private var expanded = true

    private var track: DraggleTrack {
        .init(title: firstTrack ? "Дорога на север" : "Голоса воды",
              artist: firstTrack ? "Тихая линия" : "Станция рассвета", isPlaying: playing)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: style.space(.xl)) {
            Text(title)
                .font(style.font(.base))
                .foregroundStyle(style.color(.text))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: style.space(.xl)) {
                specimen("Компактная панель") {
                    DraggleCompactPlayer(style: style, track: track) { expanded = true }
                }
                specimen("Плеер со статусом питания") {
                    if expanded {
                        DragglePlayer(style: style, track: track, powerConnected: true,
                                      perform: perform, close: { expanded = false })
                    } else {
                        DraggleCompactPlayer(style: style, track: track) { expanded = true }
                    }
                }
                specimen("Уведомление о питании") {
                    DragglePowerStatus(style: style)
                }
            }
        }
        .frame(width: style.tokens.layout.expandedWidth, alignment: .leading)
        .padding(style.space(.xl))
        .background(style.color(.bg), in: RoundedRectangle(cornerRadius: style.tokens.radius.lg))
        .environment(\.colorScheme, style.scheme)
    }

    private func specimen<Content: View>(_ name: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: style.space(.md)) {
            Text(name).font(style.font(.xs)).foregroundStyle(style.color(.muted))
            content()
        }
    }

    private func perform(_ command: DraggleCommand) {
        switch command {
        case .toggle: playing.toggle()
        case .previous, .next: firstTrack.toggle()
        }
    }
}

private struct StateGallery: View {
    let tokens: DraggleTokens

    var body: some View {
        let light = DraggleStyle(tokens: tokens, scheme: .light)
        let dark = DraggleStyle(tokens: tokens, scheme: .dark)
        VStack(alignment: .leading, spacing: light.space(.xl)) {
            Text("Состояния плеера")
                .font(light.font(.xl))
                .foregroundStyle(light.color(.text))
            Grid(alignment: .topLeading, horizontalSpacing: light.space(.page),
                 verticalSpacing: light.space(.xl)) {
                GridRow {
                    recovery(.connect, style: light)
                    recovery(.permission, style: dark)
                }
                GridRow {
                    recovery(.closed, style: light)
                    recovery(.empty, style: dark)
                }
                GridRow {
                    recovery(.loading, style: light)
                    recovery(.error, style: dark)
                }
                GridRow {
                    DraggleCompactPlayer(style: light, track: Gallery.longTrack, open: {})
                        .frame(width: tokens.layout.minimumWidth)
                    DragglePlayer(style: dark, track: Gallery.longTrack, commands: [.previous, .toggle],
                                  perform: { _ in }, close: {})
                        .frame(width: tokens.layout.minimumWidth)
                }
            }
            .padding(light.space(.xl))
            .background {
                HStack(spacing: light.space(.lg)) {
                    RoundedRectangle(cornerRadius: tokens.radius.lg).fill(light.color(.bg))
                    RoundedRectangle(cornerRadius: tokens.radius.lg).fill(dark.color(.bg))
                }
            }
        }
        .padding(light.space(.xxl))
        .background(light.color(.surface))
    }

    private func recovery(_ state: DraggleRecovery, style: DraggleStyle) -> some View {
        DraggleRecoveryPanel(style: style, state: state, recover: {}, close: {})
            .frame(width: style.tokens.layout.expandedWidth)
            .environment(\.colorScheme, style.scheme)
    }
}
