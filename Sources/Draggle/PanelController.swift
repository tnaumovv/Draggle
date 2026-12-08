import AppKit
import CoreGraphics
import SwiftUI

enum PanelGeometry {
    static func notchBounds(screen: CGRect, topInset: CGFloat, left: CGRect?, right: CGRect?) -> CGRect? {
        guard topInset > 0, let left, let right, left.maxX < right.minX else { return nil }
        return CGRect(x: left.maxX, y: screen.maxY - topInset,
                      width: right.minX - left.maxX, height: topInset)
    }

    static func frame(size: CGSize, centerX: CGFloat, top: CGFloat, visible: CGRect) -> CGRect? {
        let upperEdge = min(top, visible.maxY)
        guard size.width > 0, size.height > 0,
              size.width <= visible.width, upperEdge - size.height >= visible.minY else { return nil }
        let leftEdge = max(visible.minX, min(centerX - size.width / 2, visible.maxX - size.width))
        return CGRect(x: leftEdge, y: upperEdge - size.height, width: size.width, height: size.height)
    }
}

struct OverlayContent: View {
    let tokens: DraggleTokens
    let presentation: OverlayPresentation
    let close: () -> Void
    let recover: () -> Void
    let perform: (DraggleCommand) -> Void

    var cutoutHeight: CGFloat = 0

    var body: some View {
        panelBody
            .padding(.horizontal, 10)
            .padding(.top, cutoutHeight)
            .background(NotchShape(topCornerRadius: 10, bottomCornerRadius: 24).fill(.black))
    }

    @ViewBuilder private var panelBody: some View {
        let style = DraggleStyle(tokens: tokens, scheme: .dark)
        switch presentation {
        case .hidden:
            EmptyView()
        case let .player(track, pending, power):
            DragglePlayer(style: style, track: track, pending: pending, powerConnected: power,
                          perform: perform, close: close)
        case let .recovery(state, power):
            DraggleRecoveryPanel(style: style, state: state, powerConnected: power, recover: recover, close: close)
        }
    }
}

@MainActor
final class PanelController {
    private let window = OverlayWindow(
        contentRect: .zero,
        styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered,
        defer: true
    )
    private let host = OverlayHostingView(rootView: AnyView(EmptyView()))

    private let notchWindow = OverlayWindow(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: true
    )
    private let notchButton = NSButton()
    private let toggle: () -> Void

    init(toggle: @escaping () -> Void) {
        self.toggle = toggle
        notchWindow.title = "Draggle · Вырез"
        notchWindow.isReleasedWhenClosed = false
        notchWindow.isFloatingPanel = true
        notchWindow.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        notchWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        notchWindow.hidesOnDeactivate = false
        notchWindow.isOpaque = false
        notchWindow.backgroundColor = NSColor.black.withAlphaComponent(0.02)
        notchWindow.hasShadow = false
        notchWindow.isMovable = false
        notchButton.isBordered = false
        notchButton.isTransparent = true
        notchButton.setAccessibilityLabel("Открыть или свернуть Draggle")
        notchButton.target = self
        notchButton.action = #selector(toggleNotch)
        notchWindow.contentView = notchButton
        window.title = "Draggle"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.isFloatingPanel = true
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovable = false
        host.sizingOptions = [.intrinsicContentSize]
        window.contentView = host
    }

    var hasNotch: Bool {
        Self.preferredScreen.flatMap { Self.notchBounds(for: $0) } != nil
    }

    @objc private func toggleNotch() { toggle() }

    func present(_ content: OverlayContent, active: Bool = true) {
        if active, let screen = Self.preferredScreen, var notch = Self.notchBounds(for: screen) {
            notch.origin.y -= content.tokens.layout.screenGap
            notch.size.height += content.tokens.layout.screenGap
            if notchWindow.frame != notch { notchWindow.setFrame(notch, display: true) }
            if !notchWindow.isVisible { notchWindow.orderFrontRegardless() }
        } else {
            notchWindow.orderOut(nil)
        }
        guard content.presentation != .hidden, let screen = Self.preferredScreen else {
            hide()
            return
        }
        let layout = content.tokens.layout
        let margin = layout.screenGap
        let notch = Self.notchBounds(for: screen)
        let visible = notch == nil ? screen.visibleFrame : screen.frame
        let width = min(layout.expandedWidth, visible.width - 2 * margin)
        guard width >= layout.minimumWidth else {
            hide()
            return
        }
        var surface = content
        surface.cutoutHeight = notch?.height ?? 0
        host.rootView = AnyView(surface.frame(width: width)
            .padding([.horizontal, .bottom], margin)
            .padding(.top, notch == nil ? margin : 0)
            .environment(\.colorScheme, .dark)
            .fixedSize())
        // NSHostingView's fitting size uses the width of this root view at the current scale.
        host.invalidateIntrinsicContentSize()
        let height = host.fittingSize.height
        let safeTop = visible.maxY
        guard let frame = PanelGeometry.frame(
            size: CGSize(width: width + 2 * margin, height: height),
            centerX: notch?.midX ?? visible.midX,
            top: safeTop,
            visible: visible
        ) else {
            hide()
            return
        }
        if window.frame != frame { window.setFrame(frame, display: true) }
        if !window.isVisible { window.orderFrontRegardless() }
    }

    func hide() {
        if window.isVisible { window.orderOut(nil) }
    }

    private static var preferredScreen: NSScreen? {
        let screens = NSScreen.screens
        return screens.first { screen in
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            return number.map { CGDisplayIsBuiltin(CGDirectDisplayID($0.uint32Value)) != 0 } ?? false
        } ?? screens.first
    }

    private static func notchBounds(for screen: NSScreen) -> CGRect? {
        PanelGeometry.notchBounds(screen: screen.frame, topInset: screen.safeAreaInsets.top,
                                  left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea)
    }
}

private final class OverlayWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class OverlayHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
