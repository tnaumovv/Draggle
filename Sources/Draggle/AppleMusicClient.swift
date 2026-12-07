import AppKit
import CoreServices

enum MusicCommand: Sendable {
    case play, pause, previous, next
}

enum MusicClientError: Error, Equatable, Sendable {
    case permissionRequired, permissionDenied, notRunning, timeout
    case failed(Int32)
}

protocol MusicTransport: Sendable {
    func snapshot(pid: pid_t, allowPrompt: Bool) async throws -> DraggleTrack?
    func send(_ command: MusicCommand, pid: pid_t) async throws
}

struct AppleMusicClient: MusicTransport {
    private static let queue = DispatchQueue(label: "Draggle.AppleMusic", qos: .userInitiated)
    private static let bundleID = "com.apple.Music"
    private static let replyTimeoutTicks = 120
    private static let consentTimeoutTicks = 90 * 60

    func snapshot(pid: pid_t, allowPrompt: Bool) async throws -> DraggleTrack? {
        try await Self.withMusic(pid) { target in
            let application = NSAppleEventDescriptor.null()
            let state = try Self.property(
                Self.code("pPlS"), in: application, target: target, allowPrompt: allowPrompt
            )
            let isPlaying: Bool
            switch state?.enumCodeValue {
            case Self.code("kPSS"):
                return nil
            case Self.code("kPSP"), Self.code("kPSF"), Self.code("kPSR"):
                isPlaying = true
            case Self.code("kPSp"):
                isPlaying = false
            default:
                throw MusicClientError.failed(Int32(errAECoercionFail))
            }

            // Resolve the track once so that both metadata reads address the same track.
            do {
                guard let track = try Self.property(Self.code("pTrk"), in: application, target: target),
                      let title = try Self.property(Self.code("pnam"), in: track, target: target)?.stringValue
                else { return nil }

                let artist: String?
                do {
                    artist = try Self.property(Self.code("pArt"), in: track, target: target)?
                        .stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                } catch MusicClientError.failed(Int32(errAENoSuchObject)) {
                    artist = nil
                }
                return DraggleTrack(title: title, artist: artist == "" ? nil : artist, isPlaying: isPlaying)
            } catch MusicClientError.failed(Int32(errAENoSuchObject)) {
                return nil
            }
        }
    }

    func send(_ command: MusicCommand, pid: pid_t) async throws {
        try await Self.withMusic(pid) { target in
            let eventID: AEEventID
            switch command {
            case .play: eventID = Self.code("Play")
            case .pause: eventID = Self.code("Paus")
            case .previous: eventID = Self.code("Prev")
            case .next: eventID = Self.code("Next")
            }
            _ = try Self.sendEvent(Self.code("hook"), eventID, target: target)
        }
    }

    private static func withMusic<T: Sendable>(
        _ pid: pid_t,
        operation: @escaping @Sendable (NSAppleEventDescriptor) throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result {
                    guard pid > 0, let application = NSRunningApplication(processIdentifier: pid),
                          application.bundleIdentifier == bundleID, !application.isTerminated
                    else { throw MusicClientError.notRunning }
                    return try operation(NSAppleEventDescriptor(processIdentifier: pid))
                })
            }
        }
    }

    private static func property(
        _ property: OSType,
        in container: NSAppleEventDescriptor,
        target: NSAppleEventDescriptor,
        allowPrompt: Bool = false
    ) throws -> NSAppleEventDescriptor? {
        let selection = NSAppleEventDescriptor(typeCode: property)
        guard var containerDescriptor = container.aeDesc?.pointee,
              var selectionDescriptor = selection.aeDesc?.pointee
        else { throw MusicClientError.failed(Int32(errAENotAnObjSpec)) }

        var descriptor = AEDesc()
        let status = CreateObjSpecifier(
            DescType(cProperty), &containerDescriptor, DescType(formPropertyID),
            &selectionDescriptor, false, &descriptor
        )
        guard status == noErr else { throw error(for: OSStatus(status)) }
        let reply = try sendEvent(
            AEEventClass(kAECoreSuite), AEEventID(kAEGetData), target: target,
            directObject: NSAppleEventDescriptor(aeDescNoCopy: &descriptor),
            allowPrompt: allowPrompt
        )
        guard let value = reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)),
              value.descriptorType != DescType(typeNull),
              !(value.descriptorType == DescType(typeType) && value.typeCodeValue == code("msng"))
        else { return nil }
        return value
    }

    private static func sendEvent(
        _ eventClass: AEEventClass,
        _ eventID: AEEventID,
        target: NSAppleEventDescriptor,
        directObject: NSAppleEventDescriptor? = nil,
        allowPrompt: Bool = false
    ) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: eventClass, eventID: eventID, targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        if let directObject {
            event.setParam(directObject, forKeyword: AEKeyword(keyDirectObject))
        }

        var mode = AESendMode(kAEWaitReply | kAENeverInteract | kAEDontReconnect)
        if !allowPrompt { mode |= AESendMode(kAEDoNotPromptForUserConsent) }
        var reply = AppleEvent()
        let timeout = allowPrompt ? consentTimeoutTicks : replyTimeoutTicks
        let status = AESendMessage(event.aeDesc, &reply, mode, timeout)
        guard status == noErr else {
            AEDisposeDesc(&reply)
            throw error(for: status)
        }

        let descriptor = NSAppleEventDescriptor(aeDescNoCopy: &reply)
        if let replyError = descriptor.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber)),
           replyError.int32Value != noErr {
            throw error(for: replyError.int32Value)
        }
        return descriptor
    }

    private static func error(for status: OSStatus) -> MusicClientError {
        switch status {
        case OSStatus(errAEEventWouldRequireUserConsent): .permissionRequired
        case OSStatus(errAEEventNotPermitted): .permissionDenied
        case OSStatus(procNotFound), OSStatus(connectionInvalid): .notRunning
        case OSStatus(errAETimeout): .timeout
        default: .failed(status)
        }
    }

    // Apple event codes are four ASCII bytes written most significant byte first.
    private static func code(_ value: StaticString) -> OSType {
        value.withUTF8Buffer { bytes in
            precondition(bytes.count == 4)
            return bytes.reduce(0) { ($0 << 8) | OSType($1) }
        }
    }
}
