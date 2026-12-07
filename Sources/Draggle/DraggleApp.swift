import AppKit
import SwiftUI
import os

@main
struct DraggleApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = DraggleAppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class DraggleAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let logger = Logger(subsystem: "com.tnaumovv.draggle", category: "app")
    private let defaults = UserDefaults.standard
    private let musicID = "com.apple.Music"
    private let mediaKey = "mediaEnabled"
    private let powerKey = "showPowerConnection"
    private let launchKey = "hasLaunched"
    private let playback = PlaybackController()
    private var overlay = OverlayState()
    private var panel: PanelController?
    private var statusItem: NSStatusItem?
    private var tokens: DraggleTokens?
    private var noticeTimer: Task<Void, Never>?
    private var sleeping = false
    private var sessionInactive = false
    private lazy var power = PowerSourceMonitor { [weak self] source in
        self?.receivePower(source)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let url = Bundle.main.url(forResource: "tokens", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            tokens = try DraggleTokens.load(from: url)
        } catch {
            logger.error("Could not load design tokens: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            alert.messageText = "Draggle не удалось запустить"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        defaults.register(defaults: [mediaKey: false, powerKey: true])
        overlay.setPowerNotices(defaults.bool(forKey: powerKey))
        panel = PanelController()
        setupMenu()
        observeSystem()
        playback.onUpdate = { [weak self] in self?.render() }
        updateMusicProcess()
        playback.setEnabled(defaults.bool(forKey: mediaKey))
        power.start()
        if !defaults.bool(forKey: launchKey) {
            defaults.set(true, forKey: launchKey)
            setExpanded(true)
        }
        logger.notice("Draggle started")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        setExpanded(true)
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        power.stop()
        noticeTimer?.cancel()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func setupMenu() {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let size = tokens?.layout.statusIcon {
            let renderer = ImageRenderer(content: DraggleGlyph.audio.ink(size: size).foregroundStyle(.black))
            renderer.scale = 2
            if let image = renderer.nsImage {
                image.isTemplate = true
                item.button?.image = image
            } else {
                item.button?.title = "Draggle"
            }
        }
        item.button?.setAccessibilityLabel("Draggle")
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(overlay.expanded ? "Свернуть плеер" : "Открыть плеер", #selector(togglePanel), to: menu)
        if let track = playback.state.track {
            menu.addItem(.separator())
            let title = track.displayTitle
            let label = title.count > 60 ? String(title.prefix(59)) + "…" : title
            let info = NSMenuItem(title: label, action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
            add("Предыдущий трек", #selector(previous), to: menu, enabled: !playback.pending)
            add(track.isPlaying ? "Пауза" : "Воспроизвести", #selector(togglePlaying),
                to: menu, enabled: !playback.pending)
            add("Следующий трек", #selector(next), to: menu, enabled: !playback.pending)
        }
        menu.addItem(.separator())
        switch playback.state {
        case .disabled, .permissionRequired:
            add("Подключить «Музыку»", #selector(connectMusic), to: menu)
        case .permissionDenied:
            add("Открыть настройки автоматизации", #selector(openAutomationSettings), to: menu)
            add("Проверить доступ", #selector(connectMusic), to: menu)
        case .closed, .empty:
            add("Открыть «Музыку»", #selector(openMusic), to: menu)
        case .connecting:
            add("Подключаем «Музыку»…", #selector(connectMusic), to: menu, enabled: false)
        case .failed:
            add("Повторить подключение", #selector(recoverMusic), to: menu)
        case .track:
            break
        }
        if playback.enabled {
            add("Отключить «Музыку»", #selector(disconnectMusic), to: menu)
        }
        let power = add("Показывать подключение питания", #selector(togglePower), to: menu)
        power.state = overlay.showsPower ? .on : .off
        menu.addItem(.separator())
        add("Выйти из Draggle", #selector(quit), to: menu, key: "q")
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu,
                     enabled: Bool = true, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.isEnabled = enabled
        menu.addItem(item)
        return item
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(musicProcessChanged(_:)), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sessionEnded),
                              name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(sessionBegan),
                              name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(render), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(render),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func musicProcessChanged(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == musicID else { return }
        updateMusicProcess()
    }

    private func updateMusicProcess() {
        let process = NSRunningApplication.runningApplications(withBundleIdentifier: musicID)
            .first { !$0.isTerminated }?.processIdentifier
        playback.setProcess(process)
    }

    @objc private func willSleep() { sleeping = true; updateSession() }
    @objc private func didWake() { sleeping = false; updateSession() }
    @objc private func sessionEnded() { sessionInactive = true; updateSession() }
    @objc private func sessionBegan() { sessionInactive = false; updateSession() }

    private func updateSession() {
        if sleeping || sessionInactive {
            overlay.suspend()
            noticeTimer?.cancel()
            noticeTimer = nil
            power.stop()
            playback.setSuspended(true)
        } else {
            overlay.resume()
            updateMusicProcess()
            playback.setSuspended(false)
            power.start()
        }
        render()
    }

    private func receivePower(_ source: PowerSource?) {
        let previous = overlay.notice
        overlay.receivePower(source)
        guard overlay.notice != previous else { return }
        noticeTimer?.cancel()
        noticeTimer = nil
        if let identifier = overlay.notice {
            logger.notice("Showing external power notice")
            noticeTimer = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(3)) } catch { return }
                self?.overlay.expireNotice(identifier)
                self?.render()
                self?.logger.notice("External power notice expired")
            }
        }
        render()
    }

    @objc private func render() {
        guard let tokens else { return }
        overlay.media = playback.state
        overlay.commandPending = playback.pending
        panel?.present(OverlayContent(
            tokens: tokens,
            presentation: overlay.presentation,
            open: { [weak self] in self?.setExpanded(true) },
            close: { [weak self] in self?.setExpanded(false) },
            recover: { [weak self] in self?.recoverMusic() },
            perform: { [weak self] in self?.playback.perform($0) }
        ))
    }

    @objc private func togglePanel() { setExpanded(!overlay.expanded) }
    @objc private func previous() { playback.perform(.previous) }
    @objc private func togglePlaying() { playback.perform(.toggle) }
    @objc private func next() { playback.perform(.next) }
    @objc private func quit() { NSApp.terminate(nil) }

    private func setExpanded(_ expanded: Bool) {
        overlay.expanded = expanded
        playback.isExpanded = expanded
        render()
    }

    @objc private func connectMusic() {
        defaults.set(true, forKey: mediaKey)
        playback.setEnabled(true, prompt: true)
        setExpanded(true)
    }

    @objc private func disconnectMusic() {
        defaults.set(false, forKey: mediaKey)
        playback.setEnabled(false)
    }

    @objc private func recoverMusic() {
        switch playback.state {
        case .disabled, .permissionRequired: connectMusic()
        case .closed, .empty: openMusic()
        case .permissionDenied: openAutomationSettings()
        case .failed: playback.refresh()
        case .connecting, .track: break
        }
    }

    @objc private func openMusic() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: musicID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    @objc private func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func togglePower() {
        let enabled = !overlay.showsPower
        defaults.set(enabled, forKey: powerKey)
        overlay.setPowerNotices(enabled)
        if !enabled {
            noticeTimer?.cancel()
            noticeTimer = nil
        }
        render()
    }
}
