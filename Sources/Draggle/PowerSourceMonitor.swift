import Foundation
import IOKit.ps

enum PowerSource: Equatable, Sendable {
    case battery
    case external
}

@MainActor
final class PowerSourceMonitor {
    private let onUpdate: @MainActor (PowerSource?) -> Void
    private let notification = PowerSourceNotification()

    init(onUpdate: @escaping @MainActor (PowerSource?) -> Void) {
        self.onUpdate = onUpdate
    }

    deinit {
        // Keep the callback context alive until the main run loop removes its source.
        let notification = notification
        DispatchQueue.main.async { notification.stop() }
    }

    func start() {
        guard !notification.isRegistered else { return }
        notification.start { [weak self] in self?.publishSource() }
        publishSource()
    }

    func stop() {
        notification.stop()
    }

    private func publishSource() {
        onUpdate(Self.currentSource())
    }

    private static func currentSource() -> PowerSource? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [AnyObject]
        else { return nil }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                .takeUnretainedValue() as? [String: Any],
                description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                description[kIOPSIsPresentKey] as? Bool != false
            else { continue }

            switch description[kIOPSPowerSourceStateKey] as? String {
            case kIOPSBatteryPowerValue: return .battery
            case kIOPSACPowerValue: return .external
            default: continue
            }
        }

        return nil
    }
}

@MainActor
private final class PowerSourceNotification {
    private var source: CFRunLoopSource?
    private var onChange: (@MainActor () -> Void)?

    var isRegistered: Bool { source != nil }

    func start(onChange: @escaping @MainActor () -> Void) {
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            // IOKit invokes this callback on the run loop that owns the source.
            MainActor.assumeIsolated {
                let notification = Unmanaged<PowerSourceNotification>.fromOpaque(context).takeUnretainedValue()
                notification.onChange?()
            }
        }, context)?.takeRetainedValue() else { return }

        self.onChange = onChange
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    func stop() {
        if let source { CFRunLoopSourceInvalidate(source) }
        source = nil
        onChange = nil
    }
}
