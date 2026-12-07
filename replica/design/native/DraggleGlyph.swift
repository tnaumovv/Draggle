import SwiftUI

// Audio, chevron, dismiss and transport glyph geometry is adapted from Lucide 0.468.0.
// The upstream license is included in Lucide-LICENSE.txt.
enum DraggleGlyph: Shape {
    case audio, expand, close, play, pause, previous, next, power

    func path(in rect: CGRect) -> Path {
        var path = Path()

        func trace(_ points: [CGPoint], closed: Bool = false) {
            guard let start = points.first else { return }
            path.move(to: start)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
            if closed { path.closeSubpath() }
        }

        switch self {
        case .audio:
            for (x, top, bottom) in [(2, 10, 13), (6, 6, 17), (10, 3, 21),
                                     (14, 8, 15), (18, 5, 18), (22, 10, 13)] {
                trace([CGPoint(x: x, y: top), CGPoint(x: x, y: bottom)])
            }
        case .expand:
            trace([CGPoint(x: 6, y: 9), CGPoint(x: 12, y: 15), CGPoint(x: 18, y: 9)])
        case .close:
            trace([CGPoint(x: 6, y: 6), CGPoint(x: 18, y: 18)])
            trace([CGPoint(x: 18, y: 6), CGPoint(x: 6, y: 18)])
        case .play:
            trace([CGPoint(x: 6, y: 3), CGPoint(x: 20, y: 12), CGPoint(x: 6, y: 21)], closed: true)
        case .pause:
            for x in [6, 14] {
                path.addRoundedRect(in: CGRect(x: x, y: 4, width: 4, height: 16),
                                    cornerSize: CGSize(width: 1, height: 1))
            }
        case .previous:
            trace([CGPoint(x: 19, y: 20), CGPoint(x: 9, y: 12), CGPoint(x: 19, y: 4)], closed: true)
            trace([CGPoint(x: 5, y: 19), CGPoint(x: 5, y: 5)])
        case .next:
            trace([CGPoint(x: 5, y: 4), CGPoint(x: 15, y: 12), CGPoint(x: 5, y: 20)], closed: true)
            trace([CGPoint(x: 19, y: 5), CGPoint(x: 19, y: 19)])
        case .power:
            trace([CGPoint(x: 13, y: 3), CGPoint(x: 5, y: 13), CGPoint(x: 11, y: 13),
                   CGPoint(x: 10, y: 21), CGPoint(x: 19, y: 10), CGPoint(x: 13, y: 10)], closed: true)
        }

        return path
            .applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
            .applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }

    func ink(size: CGFloat) -> some View {
        stroke(style: StrokeStyle(lineWidth: size / 11, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
