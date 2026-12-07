import SwiftUI

enum DraggleColor: String, CaseIterable {
    case bg, surface, border, text, accent, success, danger, warning, focus
    case subtle = "surface-subtle"
    case hover = "surface-hover"
    case pressed = "surface-pressed"
    case inputBorder = "border-input"
    case muted = "text-muted"
    case accentHover = "accent-hover"
    case accentPressed = "accent-pressed"
    case onAccent = "on-accent"
    case successBackground = "success-bg"
}

enum DraggleType: String, CaseIterable {
    case xs, sm, base, lg, xl, display
}

struct DraggleTokens: Decodable {
    struct TypeStyle: Decodable {
        let size: CGFloat
        let line: CGFloat
        let weight: Int
    }

    struct Radius: Decodable {
        let sm: CGFloat
        let md: CGFloat
        let lg: CGFloat
    }

    struct Shadow: Decodable {
        let color: String
        let opacity: Double
        let radius: CGFloat
        let x: CGFloat
        let y: CGFloat
    }

    struct Motion: Decodable {
        let fast: Double
        let base: Double
        let ease: [Double]
    }

    struct Layout: Decodable {
        let compactWidth: CGFloat
        let expandedWidth: CGFloat
        let minimumWidth: CGFloat
        let compactHeight: CGFloat
        let control: CGFloat
        let mark: CGFloat
        let tile: CGFloat
        let statusHeight: CGFloat
        let focusWidth: CGFloat
        let focusOffset: CGFloat
        let screenGap: CGFloat
        let statusIcon: CGFloat
    }

    private let color: [String: String]
    private let dark: [String: String]
    private let type: [String: TypeStyle]
    let radius: Radius
    let space: [CGFloat]
    let shadow: [String: Shadow]
    let motion: Motion
    let layout: Layout

    static func load(from url: URL) throws -> Self {
        let tokens = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        for palette in [tokens.color, tokens.dark] {
            for role in DraggleColor.allCases {
                guard let value = palette[role.rawValue],
                      value.hasPrefix("#"), value.count == 7,
                      UInt32(value.dropFirst(), radix: 16) != nil else {
                    throw TokenError.invalid(role.rawValue)
                }
            }
        }
        guard DraggleType.allCases.allSatisfy({ tokens.type[$0.rawValue] != nil }),
              tokens.space.count == DraggleSpace.allCases.count,
              tokens.motion.ease.count == 4,
              tokens.shadow["card"] != nil, tokens.shadow["pop"] != nil,
              tokens.layout.minimumWidth <= tokens.layout.compactWidth,
              tokens.layout.compactWidth <= tokens.layout.expandedWidth else {
            throw TokenError.invalid("typography or layout")
        }
        return tokens
    }

    func hex(_ role: DraggleColor, in scheme: ColorScheme) -> String {
        let palette = scheme == .dark ? dark : color
        return palette[role.rawValue, default: "#000000"]
    }

    func style(_ role: DraggleType) -> TypeStyle {
        type[role.rawValue, default: .init(size: 13, line: 18, weight: 500)]
    }

    enum TokenError: LocalizedError {
        case invalid(String)

        var errorDescription: String? {
            switch self {
            case .invalid(let role): "Invalid Draggle token: \(role)"
            }
        }
    }
}

enum DraggleSpace: Int, CaseIterable {
    case zero, xs, sm, md, lg, xl, xxl, xxxl, page
}

struct DraggleStyle {
    let tokens: DraggleTokens
    let scheme: ColorScheme

    func color(_ role: DraggleColor) -> Color {
        Self.color(hex: tokens.hex(role, in: scheme))
    }

    static func color(hex: String) -> Color {
        let rgb = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return Color(
            .sRGB,
            red: Double((rgb >> 16) & 255) / 255,
            green: Double((rgb >> 8) & 255) / 255,
            blue: Double(rgb & 255) / 255,
            opacity: 1
        )
    }

    func font(_ role: DraggleType) -> Font {
        let style = tokens.style(role)
        let weight: Font.Weight
        switch style.weight {
        case 700: weight = .bold
        case 600: weight = .semibold
        case 500: weight = .medium
        default: weight = .regular
        }
        return .system(size: style.size, weight: weight)
    }

    func line(_ role: DraggleType) -> CGFloat { tokens.style(role).line }
    func space(_ role: DraggleSpace) -> CGFloat { tokens.space[role.rawValue] }

    var hoverAnimation: Animation {
        let curve = tokens.motion.ease
        return .timingCurve(curve[0], curve[1], curve[2], curve[3], duration: tokens.motion.fast / 1_000)
    }
}
