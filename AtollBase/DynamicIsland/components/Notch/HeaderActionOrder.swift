import Defaults
import SwiftUI

extension Defaults.Keys {
    static let headerActionOrder = Key<[String]>("headerActionOrder", default: [])
}

enum HeaderAction: String, CaseIterable {
    case camera, clipboard, colorPicker, timer, appVolume, cleanScreen, cleanKeyboard, settings

    var title: LocalizedStringKey {
        switch self {
        case .camera: "Camera"
        case .clipboard: "Clipboard"
        case .colorPicker: "Color Picker"
        case .timer: "Timer"
        case .appVolume: "App volume"
        case .cleanScreen: "Clean screen"
        case .cleanKeyboard: "Clean keyboard"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .camera: "web.camera"
        case .clipboard: "list.clipboard"
        case .colorPicker: "eyedropper"
        case .timer: "timer"
        case .appVolume: "slider.vertical.3"
        case .cleanScreen: "sparkles.tv.fill"
        case .cleanKeyboard: "keyboard.badge.eye"
        case .settings: "gearshape"
        }
    }
}

struct HeaderActions: DynamicProperty {
    @Default(.headerActionOrder) var savedOrder
    @Default(.showMirror) private var showMirror
    @Default(.enableClipboardManager) private var enableClipboardManager
    @Default(.showClipboardIcon) private var showClipboardIcon
    @Default(.clipboardProvider) private var clipboardProvider
    @Default(.clipboardDisplayMode) var clipboardDisplayMode
    @Default(.enableColorPickerFeature) private var enableColorPicker
    @Default(.showColorPickerIcon) private var showColorPickerIcon
    @Default(.enableTimerFeature) var enableTimerFeature
    @Default(.timerDisplayMode) var timerDisplayMode
    @Default(.enablePerAppVolume) var enablePerAppVolume
    @Default(.showPerAppVolumeIcon) private var showPerAppVolumeIcon
    @Default(.showScreenCleaningIcon) private var showScreenCleaningIcon
    @Default(.showKeyboardCleaningIcon) private var showKeyboardCleaningIcon
    @Default(.settingsIconInNotch) private var settingsIconInNotch

    var visible: [HeaderAction] {
        let available = HeaderAction.allCases.filter { action in
            switch action {
            case .camera: showMirror
            case .clipboard:
                enableClipboardManager && showClipboardIcon && (clipboardDisplayMode != .separateTab ||
                    (clipboardProvider.isExternal && ClipboardProviderManager.isInstalled(clipboardProvider)))
            case .colorPicker: enableColorPicker && showColorPickerIcon
            case .timer: enableTimerFeature && timerDisplayMode == .popover
            case .appVolume: enablePerAppVolume && showPerAppVolumeIcon
            case .cleanScreen: showScreenCleaningIcon
            case .cleanKeyboard: showKeyboardCleaningIcon
            case .settings: settingsIconInNotch
            }
        }
        return NotchTabOrder.visible(available.map(\.rawValue), saved: savedOrder)
            .compactMap(HeaderAction.init(rawValue:))
    }

    func move(_ action: HeaderAction, by offset: Int) {
        let ids = visible.map(\.rawValue)
        guard let current = ids.firstIndex(of: action.rawValue), ids.indices.contains(current + offset) else { return }
        savedOrder = NotchTabOrder.swapping(action.rawValue, with: ids[current + offset], available: ids, saved: savedOrder)
    }
}

struct HeaderActionOrderSettings: View {
    private var actions = HeaderActions()

    var body: some View {
        let visible = actions.visible
        Section {
            if visible.isEmpty {
                Text("No quick actions enabled").foregroundStyle(.secondary)
            }
            ForEach(Array(visible.enumerated()), id: \.element) { index, action in
                HStack {
                    Label(action.title, systemImage: action.symbol)
                    Spacer()
                    Button { actions.move(action, by: -1) } label: {
                        Label("Move earlier", systemImage: "chevron.up")
                    }
                    .labelStyle(.iconOnly)
                    .disabled(index == 0)
                    .help("Move earlier")
                    Button { actions.move(action, by: 1) } label: {
                        Label("Move later", systemImage: "chevron.down")
                    }
                    .labelStyle(.iconOnly)
                    .disabled(index == visible.count - 1)
                    .help("Move later")
                }
                .buttonStyle(.borderless)
            }
            Button("Reset quick action order") { actions.savedOrder = [] }
                .disabled(actions.savedOrder.isEmpty)
        } header: {
            Text("Quick action order")
        }
    }
}
