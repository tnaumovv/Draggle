import SwiftUI

struct DraggleTrack: Equatable, Sendable {
    let title: String
    let artist: String?
    let isPlaying: Bool

    var displayTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Трек без названия" : title
    }

    var description: String {
        [displayTitle, artist, isPlaying ? "Воспроизводится" : "На паузе"]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

enum DraggleCommand: Hashable, CaseIterable {
    case previous, toggle, next
}

struct DraggleCompactPlayer: View {
    let style: DraggleStyle
    let track: DraggleTrack
    let open: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: open) {
            HStack(spacing: style.space(.sm)) {
                SignalTile(style: style, glyph: .audio, size: style.tokens.layout.tile)
                TrackLabels(style: style, track: track, compact: true)
                Spacer(minLength: style.space(.xs))
                DraggleGlyph.expand.ink(size: 16)
                    .foregroundStyle(style.color(.muted))
                    .padding(.trailing, style.space(.xs))
            }
            .padding(.horizontal, style.space(.sm))
            .frame(minHeight: style.tokens.layout.compactHeight)
        }
        .buttonStyle(DraggleButtonStyle(style: style, role: .compact, focused: focused))
        .frame(maxWidth: style.tokens.layout.compactWidth)
        .focused($focused)
        .accessibilityLabel("Открыть плеер")
        .accessibilityValue(track.description)
        .help("Открыть плеер")
    }
}

struct DragglePlayer: View {
    let style: DraggleStyle
    let track: DraggleTrack
    var commands = Set(DraggleCommand.allCases)
    var pending = false
    var powerConnected = false
    let perform: (DraggleCommand) -> Void
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: style.space(.md)) {
            HStack(spacing: style.space(.md)) {
                SignalTile(style: style, glyph: .audio, size: style.tokens.layout.mark)
                TrackLabels(style: style, track: track, compact: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(track.description)
                    .help(track.description)
                DraggleAction(style: style, label: "Свернуть плеер", glyph: .close,
                              role: .bare, action: close)
            }
            HStack(spacing: style.space(.sm)) {
                Text(pending ? "Ожидаем ответ" : "Музыка")
                    .font(style.font(.xs))
                    .foregroundStyle(style.color(.muted))
                    .lineLimit(1)
                Spacer(minLength: 0)
                HStack(spacing: style.space(.xs)) {
                    transport(.previous, label: "Предыдущий трек", glyph: .previous)
                    transport(.toggle, label: track.isPlaying ? "Пауза" : "Воспроизвести",
                              glyph: track.isPlaying ? .pause : .play, role: .primary)
                    transport(.next, label: "Следующий трек", glyph: .next)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Управление воспроизведением")
            }
            if powerConnected {
                DragglePowerStatus(style: style, inline: true)
            }
        }
        .padding(style.space(.lg))
        .frame(maxWidth: style.tokens.layout.expandedWidth)
        .draggleSurface(style, expanded: true)
    }

    private func transport(_ command: DraggleCommand, label: String, glyph: DraggleGlyph,
                           role: DraggleButtonRole = .quiet) -> some View {
        DraggleAction(style: style, label: label, glyph: glyph, role: role) { perform(command) }
            .disabled(pending || !commands.contains(command))
    }
}

struct DragglePowerStatus: View {
    let style: DraggleStyle
    var inline = false

    var body: some View {
        if inline {
            HStack(spacing: style.space(.sm)) {
                DraggleGlyph.power.ink(size: 14)
                title
            }
            .foregroundStyle(style.color(.success))
            .padding(.horizontal, style.space(.sm))
            .frame(maxWidth: .infinity, minHeight: style.tokens.layout.statusHeight, alignment: .leading)
            .background(style.color(.successBackground),
                        in: RoundedRectangle(cornerRadius: style.tokens.radius.sm))
        } else {
            HStack(spacing: style.space(.sm)) {
                SignalTile(style: style, glyph: .power, size: style.tokens.layout.tile, power: true)
                title.foregroundStyle(style.color(.success))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, style.space(.sm))
            .frame(maxWidth: style.tokens.layout.compactWidth, minHeight: style.tokens.layout.compactHeight)
            .draggleSurface(style)
        }
    }

    private var title: some View {
        Text("Питание подключено")
            .font(style.font(.sm))
            .fontWeight(.semibold)
            .fixedSize(horizontal: false, vertical: true)
    }
}

enum DraggleRecovery: CaseIterable {
    case connect, loading, closed, permission, empty, error

    var copy: (title: String, detail: String?, action: String?) {
        switch self {
        case .connect:
            ("Подключите «Музыку»", "macOS попросит разрешить управление воспроизведением.", "Подключить")
        case .loading:
            ("Подключаем «Музыку»…", nil, nil)
        case .closed:
            ("«Музыка» закрыта", nil, "Открыть «Музыку»")
        case .permission:
            ("Требуется разрешение", "Разрешите Draggle управлять «Музыкой» в разделе «Автоматизация».", "Открыть настройки")
        case .empty:
            ("Трек не выбран", "Запустите воспроизведение в «Музыке».", "Открыть «Музыку»")
        case .error:
            ("«Музыка» не ответила", nil, "Повторить")
        }
    }
}

struct DraggleRecoveryPanel: View {
    let style: DraggleStyle
    let state: DraggleRecovery
    var powerConnected = false
    let recover: () -> Void
    let close: () -> Void

    var body: some View {
        let copy = state.copy
        VStack(alignment: .leading, spacing: style.space(.md)) {
            HStack(alignment: .top, spacing: style.space(.sm)) {
                VStack(alignment: .leading, spacing: style.space(.xs)) {
                    Text(copy.title)
                        .font(style.font(.base))
                        .foregroundStyle(style.color(.text))
                        .accessibilityAddTraits(.isHeader)
                    if let detail = copy.detail {
                        Text(detail)
                            .font(style.font(.sm))
                            .foregroundStyle(style.color(.muted))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                DraggleAction(style: style, label: "Свернуть плеер", glyph: .close,
                              role: .bare, action: close)
            }
            if let action = copy.action {
                DraggleAction(style: style, label: action, glyph: nil, role: .primary, action: recover)
            }
            if powerConnected {
                DragglePowerStatus(style: style, inline: true)
            }
        }
        .padding(style.space(.lg))
        .frame(maxWidth: style.tokens.layout.expandedWidth, alignment: .leading)
        .draggleSurface(style, expanded: true)
    }
}

private struct TrackLabels: View {
    let style: DraggleStyle
    let track: DraggleTrack
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 0 : style.space(.xs)) {
            Text(track.displayTitle)
                .font(style.font(compact ? .sm : .lg))
                .fontWeight(.semibold)
                .foregroundStyle(style.color(.text))
                .frame(minHeight: style.line(compact ? .sm : .lg), alignment: .leading)
            if let artist = track.artist, !artist.isEmpty {
                Text(artist)
                    .font(style.font(compact ? .xs : .sm))
                    .foregroundStyle(style.color(.muted))
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .layoutPriority(1)
    }
}

private struct SignalTile: View {
    let style: DraggleStyle
    let glyph: DraggleGlyph
    let size: CGFloat
    var power = false

    var body: some View {
        glyph.ink(size: size * 0.54)
            .foregroundStyle(style.color(power ? .success : .accent))
            .frame(width: size, height: size)
            .background(style.color(power ? .successBackground : .subtle), in:
                RoundedRectangle(cornerRadius: style.tokens.radius.sm))
            .accessibilityHidden(true)
    }
}

private enum DraggleButtonRole {
    case primary, quiet, bare, compact
}

private struct DraggleAction: View {
    let style: DraggleStyle
    let label: String
    let glyph: DraggleGlyph?
    let role: DraggleButtonRole
    let action: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            if let glyph {
                glyph.ink(size: 17)
                    .frame(width: style.tokens.layout.control, height: style.tokens.layout.control)
            } else {
                Text(label)
                    .font(style.font(.sm))
                    .fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, style.space(.md))
                    .frame(minHeight: style.tokens.layout.control)
            }
        }
        .buttonStyle(DraggleButtonStyle(style: style, role: role, focused: focused))
        .focused($focused)
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct DraggleButtonStyle: ButtonStyle {
    let style: DraggleStyle
    let role: DraggleButtonRole
    let focused: Bool

    func makeBody(configuration: Configuration) -> some View {
        Chrome(style: style, role: role, focused: focused,
               pressed: configuration.isPressed, label: configuration.label)
    }

    private struct Chrome<Label: View>: View {
        let style: DraggleStyle
        let role: DraggleButtonRole
        let focused: Bool
        let pressed: Bool
        let label: Label
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovered = false

        var body: some View {
            let corner = role == .compact ? style.tokens.radius.md : style.tokens.radius.sm
            let shape = RoundedRectangle(cornerRadius: corner)
            label
                .foregroundStyle(style.color(ink))
                .background {
                    if role == .compact {
                        SurfaceChrome(style: style, expanded: false, background: fill)
                    } else if let fill {
                        shape.fill(style.color(fill))
                    }
                }
                .contentShape(shape)
                .overlay {
                    if focused && enabled {
                        RoundedRectangle(cornerRadius: corner + style.tokens.layout.focusOffset)
                            .strokeBorder(style.color(.focus), lineWidth: style.tokens.layout.focusWidth)
                            .padding(-style.tokens.layout.focusOffset - style.tokens.layout.focusWidth)
                            .allowsHitTesting(false)
                    }
                }
                .onHover { hovered = $0 }
                .animation(reduceMotion ? nil : style.hoverAnimation, value: hovered)
        }

        private var ink: DraggleColor {
            if !enabled { return .muted }
            return role == .primary ? .onAccent : .text
        }

        private var fill: DraggleColor? {
            if !enabled { return .subtle }
            if role == .primary {
                if pressed { return .accentPressed }
                return hovered ? .accentHover : .accent
            }
            if pressed { return .pressed }
            if hovered { return .hover }
            switch role {
            case .bare: return nil
            case .compact: return .surface
            default: return .subtle
            }
        }
    }
}

private struct SurfaceChrome: View {
    let style: DraggleStyle
    let expanded: Bool
    var background: DraggleColor? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: expanded ? style.tokens.radius.lg : style.tokens.radius.md)
        let shadow = style.tokens.shadow[expanded ? "pop" : "card"]
        shape.fill(style.color(background ?? .surface))
            .overlay { shape.strokeBorder(style.color(.border), lineWidth: 1) }
            .shadow(color: shadow.map { DraggleStyle.color(hex: $0.color).opacity($0.opacity) } ?? .clear,
                    radius: shadow?.radius ?? 0, x: shadow?.x ?? 0, y: shadow?.y ?? 0)
    }
}

private extension View {
    func draggleSurface(_ style: DraggleStyle, expanded: Bool = false) -> some View {
        background { SurfaceChrome(style: style, expanded: expanded) }
    }
}
