enum MediaState: Equatable {
    case disabled, connecting, closed, permissionRequired, permissionDenied, empty, failed
    case track(DraggleTrack)

    var track: DraggleTrack? {
        if case let .track(track) = self { return track }
        return nil
    }

    var recovery: DraggleRecovery {
        switch self {
        case .disabled, .permissionRequired: .connect
        case .connecting: .loading
        case .closed: .closed
        case .permissionDenied: .permission
        case .empty: .empty
        case .failed: .error
        case .track: .empty
        }
    }
}

enum OverlayPresentation: Equatable {
    case hidden
    case compact(DraggleTrack)
    case player(DraggleTrack, pending: Bool, power: Bool)
    case recovery(DraggleRecovery, power: Bool)
    case power
}

struct OverlayState {
    var expanded = false
    var media: MediaState = .disabled
    var commandPending = false

    private(set) var notice: UInt64?
    private(set) var showsPower = true
    private var nextNoticeID: UInt64 = 0
    private var source: PowerSource?
    private var suspended = false

    var presentation: OverlayPresentation {
        guard !suspended else { return .hidden }
        if expanded {
            if let track = media.track {
                return .player(track, pending: commandPending, power: notice != nil)
            }
            return .recovery(media.recovery, power: notice != nil)
        }
        if notice != nil { return .power }
        if let track = media.track { return .compact(track) }
        return .hidden
    }

    mutating func receivePower(_ current: PowerSource?) {
        guard !suspended, let current else { return }
        if current == .battery {
            notice = nil
        } else if source == .battery && showsPower {
            nextNoticeID &+= 1
            notice = nextNoticeID
        }
        source = current
    }

    mutating func expireNotice(_ identifier: UInt64) {
        if notice == identifier { notice = nil }
    }

    mutating func setPowerNotices(_ enabled: Bool) {
        showsPower = enabled
        if !enabled { notice = nil }
    }

    mutating func suspend() {
        suspended = true
        source = nil
        notice = nil
    }

    mutating func resume() {
        suspended = false
    }
}
