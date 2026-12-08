/*
 * Atoll (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import Defaults
import SwiftUI

struct DynamicIslandHeader: View {
    @EnvironmentObject var vm: DynamicIslandViewModel
    @EnvironmentObject var webcamManager: WebcamManager
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var coordinator = DynamicIslandViewCoordinator.shared
    @ObservedObject var clipboardManager = ClipboardManager.shared
    @ObservedObject var shelfState = ShelfStateViewModel.shared
    @ObservedObject var timerManager = TimerManager.shared
    @ObservedObject var doNotDisturbManager = DoNotDisturbManager.shared
    @ObservedObject var screenCleaningManager = ScreenCleaningManager.shared
    @ObservedObject var keyboardCleaningManager = KeyboardCleaningManager.shared
    @State private var showClipboardPopover = false
    @State private var showColorPickerPopover = false
    @State private var showTimerPopover = false
    @State private var showPerAppVolumePopover = false
    private var quickActions = HeaderActions()
    @Default(.showBatteryIndicator) var showBatteryIndicator
    @Default(.showBatteryPercentInside) var showBatteryPercentInside
    @Default(.showMinimalisticBatteryIndicator) var showMinimalisticBatteryIndicator
    @Default(.enableMinimalisticUI) var enableMinimalisticUI
    @Default(.tabBarPosition) var tabBarPosition
    
    /// Point size per symbol, so the row reads as one size.
    ///
    /// Equal point size is equal *cap height*, which is not equal optical size.
    /// Measured at 15pt medium: `gearshape` covers 289pt² of ink against
    /// `web.camera`'s 208 — 39% more — and `list.clipboard` stands 19pt tall
    /// against `timer`'s 16. These sizes were solved so every glyph lands on
    /// 16pt of ink height, which is what actually makes a mixed row look even.
    private static let headerGlyphSizes: [String: CGFloat] = [
        "web.camera": 14.5,
        "list.clipboard": 13,
        "eyedropper": 14.3,
        "timer": 14.4,
        "gearshape": 14.2,
        // Not solved against measured ink the way the others were: the three
        // sliders stand slightly taller than `timer`, so this trims to match.
        "slider.vertical.3": 13.8
    ]

    /// One glyph in the header row, on a common centre.
    ///
    /// The 20pt box clears the largest frame any of these symbols asks for
    /// (19pt, `list.clipboard`), so none of them is clipped — a smaller box
    /// silently cuts the tall ones.
    private func headerGlyph(_ name: String, color: Color = .white) -> some View {
        Image(systemName: name)
            .foregroundColor(color)
            .font(.system(size: Self.headerGlyphSizes[name] ?? 14.4, weight: .medium))
            .frame(width: 20, height: 20)
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack {
                // With the tab bar on the left it is drawn beside the content
                // instead, so the header keeps only its trailing controls.
                if !enableMinimalisticUI && tabBarPosition == .top {
                    let shouldShowTabs = coordinator.alwaysShowTabs || vm.notchState == .open || !shelfState.items.isEmpty
                    if shouldShowTabs {
                        TabSelectionView()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(vm.notchState == .closed ? 0 : 1)
            .blur(radius: vm.notchState == .closed ? 20 : 0)
            .animation(.smooth.delay(0.1), value: vm.notchState)
            .zIndex(2)
            .padding(8)

            if vm.notchState == .open {
                let spacerWidth = min(vm.closedNotchSize.width, 300)
                Rectangle()
                    .fill(enableMinimalisticUI ? .clear : (NSScreen.screen(named: coordinator.selectedScreen)?.safeAreaInsets.top ?? 0 > 0 ? .black : .clear))
                    .frame(width: spacerWidth)
                    .mask {
                        NotchShape()
                    }
            }

            // 30pt targets sitting 4pt apart read as one run of buttons rather
            // than as separate ones; 8 is the gap Apple leaves between controls
            // of this size.
            HStack(spacing: 8) {
                if vm.notchState == .open && !enableMinimalisticUI {
                    ForEach(quickActions.visible, id: \.self) { action in
                        quickActionButton(action)
                            .accessibilityLabel(action.title)
                    }

                    // Screen Recording Indicator
                    if Defaults[.enableScreenRecordingDetection] && Defaults[.showRecordingIndicator] && !shouldSuppressStatusIndicators {
                        RecordingIndicator()
                            .frame(width: 30, height: 30) // Same size as other header elements
                    }

                    if Defaults[.enableDoNotDisturbDetection]
                        && Defaults[.showDoNotDisturbIndicator]
                        && doNotDisturbManager.isDoNotDisturbActive
                        && !shouldSuppressStatusIndicators {
                        FocusIndicator()
                            .frame(width: 30, height: 30)
                            .transition(.opacity)
                    }
                }

                if vm.notchState == .open && showBatteryIndicator {
                    if enableMinimalisticUI {
                        // In minimalistic notch mode, show the battery pill only when
                        // showMinimalisticBatteryIndicator is enabled (and not DI mode).
                        if !shouldUseDynamicIslandMode(for: vm.screen) && showMinimalisticBatteryIndicator {
                            MinimalisticBatteryView(
                                levelBattery: batteryModel.levelBattery,
                                isPluggedIn: batteryModel.isPluggedIn,
                                isCharging: batteryModel.isCharging,
                                isInLowPowerMode: batteryModel.isInLowPowerMode,
                                bodyWidth: 28,
                                bodyHeight: 14,
                                isForNotification: false,
                                showPercentInside: showBatteryPercentInside
                            )
                            .padding(.trailing, 4)
                            .transition(.opacity.combined(with: .scale(scale: 0.85)))
                        }
                    } else {
                        DynamicIslandBatteryView(
                            batteryWidth: 30,
                            isCharging: batteryModel.isCharging,
                            isInLowPowerMode: batteryModel.isInLowPowerMode,
                            isPluggedIn: batteryModel.isPluggedIn,
                            levelBattery: batteryModel.levelBattery,
                            maxCapacity: batteryModel.maxCapacity,
                            timeToFullCharge: batteryModel.timeToFullCharge,
                            isForNotification: false
                        )
                    }
                }
            }
            .font(.system(.headline, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .opacity(vm.notchState == .closed ? 0 : 1)
            .blur(radius: vm.notchState == .closed ? 20 : 0)
            .animation(.smooth.delay(0.1), value: vm.notchState)
            .zIndex(2)
        }
        .foregroundColor(.gray)
        .environmentObject(vm)
        .onChange(of: coordinator.shouldToggleClipboardPopover) { _ in
            // Only toggle if clipboard is enabled
            if Defaults[.enableClipboardManager] {
                if ClipboardProviderManager.handleClipboardTrigger() { return }
                switch quickActions.clipboardDisplayMode {
                case .panel:
                    ClipboardPanelManager.shared.toggleClipboardPanel()
                case .popover:
                    showClipboardPopover.toggle()
                case .separateTab:
                    if coordinator.currentView == .notes {
                        coordinator.currentView = .home
                    } else {
                        coordinator.currentView = .notes
                    }
                case .notchTab:
                    // Same as the header button: don't let the armed auto-close fire after
                    // we switch into the clipboard tab.
                    AppDelegate.shared?.cancelPendingNotchAutoClose()
                    if coordinator.currentView == .clipboard {
                        coordinator.currentView = .home
                    } else {
                        coordinator.currentView = .clipboard
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("ToggleClipboardPopover"))) { _ in
            // Handle keyboard shortcut for popover mode
            if Defaults[.enableClipboardManager] && quickActions.clipboardDisplayMode == .popover {
                showClipboardPopover.toggle()
            }
        }
        .onChange(of: quickActions.enablePerAppVolume) { _, newValue in
            if !newValue {
                showPerAppVolumePopover = false
                vm.isPerAppVolumePopoverActive = false
            }
        }
        .onChange(of: quickActions.enableTimerFeature) { _, newValue in
            if !newValue {
                showTimerPopover = false
                vm.isTimerPopoverActive = false
            }
        }
        .onChange(of: quickActions.timerDisplayMode) { _, mode in
            if mode == .tab {
                showTimerPopover = false
                vm.isTimerPopoverActive = false
            }
        }
    }
}

private extension DynamicIslandHeader {
    func headerButton(_ action: HeaderAction, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Capsule()
                .fill(.black)
                .frame(width: 30, height: 30)
                .overlay { headerGlyph(action.symbol) }
        }
        .buttonStyle(PlainButtonStyle())
    }

    @ViewBuilder
    func quickActionButton(_ action: HeaderAction) -> some View {
        switch action {
        case .camera:
            headerButton(action) {
                vm.toggleCameraPreview()
            }
        case .clipboard:
            headerButton(action) {
                // An external clipboard app takes the tap instead of Atoll's own UI.
                if ClipboardProviderManager.handleClipboardTrigger() { return }

                // Switch behavior based on display mode
                switch quickActions.clipboardDisplayMode {
                case .panel:
                    ClipboardPanelManager.shared.toggleClipboardPanel()
                case .popover:
                    showClipboardPopover.toggle()
                case .separateTab:
                    coordinator.currentView = .notes
                case .notchTab:
                    // Cancel the auto-close armed by toggleNotchOpen so it can't
                    // close the notch shortly after we switch into the clipboard tab.
                    AppDelegate.shared?.cancelPendingNotchAutoClose()
                    // Toggle: a second tap on the clipboard button leaves the tab.
                    coordinator.currentView = (coordinator.currentView == .clipboard) ? .home : .clipboard
                }
            }
            .popover(isPresented: $showClipboardPopover, arrowEdge: .bottom) {
                ClipboardPopover()
            }
            .onChange(of: showClipboardPopover) { isActive in
                vm.isClipboardPopoverActive = isActive

                // If popover was closed, trigger a hover recheck
                if !isActive {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        vm.shouldRecheckHover.toggle()
                    }
                }
            }
            .onAppear {
                // Skip polling while another app owns the clipboard history.
                if ClipboardProviderManager.usesBuiltInClipboard && !clipboardManager.isMonitoring {
                    clipboardManager.startMonitoring()
                }
            }
        case .colorPicker:
            headerButton(action) {
                switch Defaults[.colorPickerDisplayMode] {
                case .panel:
                    ColorPickerPanelManager.shared.toggleColorPickerPanel()
                case .popover:
                    showColorPickerPopover.toggle()
                }
            }
            .popover(isPresented: $showColorPickerPopover, arrowEdge: .bottom) {
                ColorPickerPopover()
            }
            .onChange(of: showColorPickerPopover) { isActive in
                vm.isColorPickerPopoverActive = isActive

                // If popover was closed, trigger a hover recheck
                if !isActive {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        vm.shouldRecheckHover.toggle()
                    }
                }
            }
        case .timer:
            headerButton(action) {
                withAnimation(.smooth) {
                    showTimerPopover.toggle()
                }
            }
            .popover(isPresented: $showTimerPopover, arrowEdge: .bottom) {
                TimerPopover()
            }
            .onChange(of: showTimerPopover) { isActive in
                vm.isTimerPopoverActive = isActive
                if !isActive {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        vm.shouldRecheckHover.toggle()
                    }
                }
            }
        case .appVolume:
            headerButton(action) {
                withAnimation(.smooth) {
                    showPerAppVolumePopover.toggle()
                }
            }
            .popover(isPresented: $showPerAppVolumePopover, arrowEdge: .bottom) {
                PerAppVolumePopover()
            }
            .onChange(of: showPerAppVolumePopover) { isActive in
                vm.isPerAppVolumePopoverActive = isActive

                if !isActive {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        vm.shouldRecheckHover.toggle()
                    }
                }
            }
        case .cleanScreen:
            QuickToggleButton(
                isActive: screenCleaningManager.isActive,
                help: "Clean screen",
                action: { screenCleaningManager.toggle() }
            ) {
                headerGlyph(
                    action.symbol,
                    color: screenCleaningManager.isActive ? .accentColor : .white
                )
            }
        case .cleanKeyboard:
            QuickToggleButton(
                isActive: keyboardCleaningManager.isActive,
                help: "Clean keyboard",
                action: { keyboardCleaningManager.toggle() }
            ) {
                headerGlyph(
                    action.symbol,
                    color: keyboardCleaningManager.isActive ? .accentColor : .white
                )
            }
        case .settings:
            headerButton(action) {
                SettingsWindowController.shared.showWindow()
            }
        }
    }

    var shouldSuppressStatusIndicators: Bool {
        Defaults[.settingsIconInNotch]
            && Defaults[.enableClipboardManager]
            && Defaults[.showClipboardIcon]
            && Defaults[.showColorPickerIcon]
            && Defaults[.enableTimerFeature]
    }
}

/// Quick toggle button in the notch: same capsule styling as the existing camera/clipboard/color-picker
/// buttons, just with an added "active" highlight state.
private struct QuickToggleButton<Glyph: View>: View {
    let isActive: Bool
    let help: LocalizedStringKey
    let action: () -> Void
    @ViewBuilder let glyph: Glyph

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(.black)
                .frame(width: 30, height: 30)
                .overlay { glyph }
        }
        .buttonStyle(PlainButtonStyle())
        .help(help)
        // The active state is conveyed only by icon color, which VoiceOver can't hear; add a
        // selected trait so it announces the toggle state.
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }
}

#Preview {
    DynamicIslandHeader()
        .environmentObject(DynamicIslandViewModel())
        .environmentObject(WebcamManager.shared)
}
