import AppKit
import CoreGraphics
import SwiftUI

enum PanelGeometry {
    static func frame(size: CGSize, centerX: CGFloat, top: CGFloat, visible: CGRect) -> CGRect? {
        let upperEdge = min(top, visible.maxY)
        guard size.width > 0, size.height > 0,
              size.width <= visible.width, upperEdge - size.height >= visible.minY else { return nil }
        let leftEdge = max(visible.minX, min(centerX - size.width / 2, visible.maxX - size.width))
        return CGRect(x: leftEdge, y: upperEdge - size.height, width: size.width, height: size.height)
    }
}

struct OverlayContent: View {
    @Environment(\.colorScheme) private var scheme
    let tokens: DraggleTokens
    let presentation: OverlayPresentation
    let open: () -> Void
    let close: () -> Void
    let recover: () -> Void
    let perform: (DraggleCommand) -> Void

    var body: some View {
        let style = DraggleStyle(tokens: tokens, scheme: scheme)
        switch presentation {
        case .hidden:
            EmptyView()
        case let .compact(track):
            DraggleCompactPlayer(style: style, track: track, open: open)
        case let .player(track, pending, power):
            DragglePlayer(style: style, track: track, pending: pending, powerConnected: power,
                          perform: perform, close: close)
        case let .recovery(state, power):
            DraggleRecoveryPanel(style: style, state: state, powerConnected: power, recover: recover, close: close)
        case .power:
            DragglePowerStatus(style: style)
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

    init() {
        window.title = "Draggle"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.isFloatingPanel = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isMovable = false
        host.sizingOptions = [.intrinsicContentSize]
        window.contentView = host
    }

    func present(_ content: OverlayContent) {
        guard content.presentation != .hidden, let screen = Self.preferredScreen else {
            hide()
            return
        }
        let layout = content.tokens.layout
        let margin = layout.screenGap
        let preferredWidth: CGFloat
        switch content.presentation {
        case .compact, .power: preferredWidth = layout.compactWidth
        default: preferredWidth = layout.expandedWidth
        }
        let visible = screen.visibleFrame
        let width = min(preferredWidth, visible.width - 2 * margin)
        guard width >= layout.minimumWidth else {
            hide()
            return
        }
        host.rootView = AnyView(content.frame(width: width).padding(margin).fixedSize())
        // NSHostingView's fitting size uses the width of this root view at the current scale.
        host.invalidateIntrinsicContentSize()
        let height = host.fittingSize.height
        let safeTop = screen.frame.maxY - screen.safeAreaInsets.top
        guard let frame = PanelGeometry.frame(
            size: CGSize(width: width + 2 * margin, height: height),
            centerX: Self.anchor(for: screen),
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

    private static func anchor(for screen: NSScreen) -> CGFloat {
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
           left.maxX < right.minX {
            return (left.maxX + right.minX) / 2
        }
        return screen.visibleFrame.midX
    }
}

private final class OverlayWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class OverlayHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
