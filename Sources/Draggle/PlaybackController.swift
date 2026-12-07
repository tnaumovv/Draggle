import Foundation

@MainActor
final class PlaybackController {
    private enum Request {
        case read(allowPrompt: Bool)
        case command(MusicCommand)
    }

    var onUpdate: (() -> Void)?
    var isExpanded = false
    private(set) var state: MediaState = .disabled
    private(set) var pending = false
    private(set) var enabled = false

    private let transport: any MusicTransport
    private var process: pid_t?
    private var suspended = false
    private var revision: UInt64 = 0
    private var inFlight = false
    private var next: Request?
    private var poll: Task<Void, Never>?

    init(transport: any MusicTransport = AppleMusicClient()) {
        self.transport = transport
    }

    func setProcess(_ process: pid_t?) {
        guard process != self.process else { return }
        self.process = process
        reset()
    }

    func setEnabled(_ enabled: Bool, prompt: Bool = false) {
        if enabled != self.enabled {
            self.enabled = enabled
            reset(prompt: prompt)
        } else if enabled && prompt {
            guard state != .connecting else { return }
            requestRead(allowPrompt: true)
        }
    }

    func setSuspended(_ suspended: Bool) {
        guard suspended != self.suspended else { return }
        self.suspended = suspended
        reset()
    }

    func refresh() {
        requestRead(allowPrompt: false)
    }

    func perform(_ action: DraggleCommand) {
        guard enabled, !suspended, !pending, let track = state.track else { return }
        let command: MusicCommand
        switch action {
        case .previous: command = .previous
        case .toggle: command = track.isPlaying ? .pause : .play
        case .next: command = .next
        }
        pending = true
        next = .command(command)
        onUpdate?()
        runNext()
    }

    private func reset(prompt: Bool = false) {
        revision &+= 1
        poll?.cancel()
        poll = nil
        next = nil
        pending = false
        if !enabled || suspended {
            state = .disabled
        } else if process == nil {
            state = .closed
        } else {
            state = .connecting
            next = .read(allowPrompt: prompt)
        }
        onUpdate?()
        runNext()
    }

    private func requestRead(allowPrompt: Bool) {
        guard enabled, !suspended, !pending, process != nil else { return }
        next = .read(allowPrompt: allowPrompt)
        if allowPrompt {
            state = .connecting
            onUpdate?()
        }
        runNext()
    }

    private func runNext() {
        guard !inFlight, enabled, !suspended, let process, let request = next else { return }
        poll?.cancel()
        poll = nil
        next = nil
        inFlight = true
        let revision = revision
        let transport = transport
        Task { [weak self] in
            let result: Result<DraggleTrack?, Error>
            do {
                switch request {
                case .read(let allowPrompt):
                    result = .success(try await transport.snapshot(pid: process, allowPrompt: allowPrompt))
                case .command(let command):
                    try await transport.send(command, pid: process)
                    result = .success(try await transport.snapshot(pid: process, allowPrompt: false))
                }
            } catch {
                result = .failure(error)
            }
            self?.finish(result, request: request, revision: revision)
        }
    }

    private func finish(_ result: Result<DraggleTrack?, Error>, request: Request, revision: UInt64) {
        inFlight = false
        guard revision == self.revision else {
            runNext()
            return
        }
        let oldState = state
        let wasPending = pending
        if case .command = request { pending = false }
        switch result {
        case .success(let track):
            state = track.map(MediaState.track) ?? .empty
        case .failure(let error):
            switch error as? MusicClientError {
            case .permissionRequired: state = .permissionRequired
            case .permissionDenied: state = .permissionDenied
            case .notRunning: state = .closed
            default: state = .failed
            }
            if case .command = next {
                next = nil
                pending = false
            }
        }
        if oldState != state || wasPending != pending { onUpdate?() }
        if next != nil { runNext() }
        else { schedulePoll() }
    }

    private func schedulePoll() {
        let interval: Duration
        switch state {
        case .track(let track): interval = isExpanded || track.isPlaying ? .seconds(1) : .seconds(3)
        case .empty, .failed: interval = .seconds(3)
        default: return
        }
        poll = Task { [weak self] in
            do { try await Task.sleep(for: interval) } catch { return }
            self?.requestRead(allowPrompt: false)
        }
    }
}
