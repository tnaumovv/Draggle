import SwiftUI
import Defaults

struct AirPodsConnectionHUD: View {
    let device: BluetoothAudioDevice
    let cameraHeight: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Default(.useBluetoothHUD3DIcon) private var use3DIcon
    @State private var showsBattery = false
    @State private var fillsBars = false
    @State private var levels = AirPodsBatteryLevels()

    static func size(cameraHeight: CGFloat) -> CGSize {
        CGSize(width: 330, height: cameraHeight + 76)
    }

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if use3DIcon, !reduceMotion, let url = device.deviceType.inlineHUDAnimationURL {
                    LoopingVideoIcon(url: url, size: CGSize(width: 82, height: 82), rate: 0.75)
                } else {
                    Image(systemName: device.deviceType.sfSymbol)
                        .font(.system(size: 35, weight: .medium))
                }
            }
            .frame(width: 82, height: 76)
            .accessibilityHidden(true)

            ZStack(alignment: .leading) {
                if showsBattery {
                    batteryRow.transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: device.name)
                            .font(.system(size: 22, weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.tail)
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            Text("AirPods connected").foregroundStyle(.secondary)
                        }
                        .font(.system(size: 14, weight: .medium))
                    }
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, cameraHeight)
        .frame(width: Self.size(cameraHeight: cameraHeight).width, height: Self.size(cameraHeight: cameraHeight).height)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { showsBattery = true }
            do { try await Task.sleep(for: .milliseconds(60)) } catch { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) { fillsBars = true }
        }
        .task {
            let manager = BluetoothAudioManager.shared
            let initial = await manager.airPodsBatteryLevels(for: device.address, refresh: false)
            guard !Task.isCancelled else { return }
            levels = initial
            let complete = device.deviceType == .airpodsMax ? initial.main != nil
                : initial.left != nil && initial.right != nil && initial.chargingCase != nil
            guard !complete else { return }
            do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
            let updated = await manager.airPodsBatteryLevels(for: device.address, refresh: true)
            guard !Task.isCancelled else { return }
            levels = updated
        }
    }

    private var batteryRow: some View {
        HStack(spacing: 8) {
            if device.deviceType == .airpodsMax || (levels.left == nil && levels.right == nil && levels.main != nil) {
                battery(symbol: device.deviceType.sfSymbol, label: "AirPods", level: levels.main)
            } else {
                battery(symbol: "airpod.gen3.left", label: "Left earbud", level: levels.left)
                battery(symbol: "airpod.gen3.right", label: "Right earbud", level: levels.right)
            }
            if device.deviceType != .airpodsMax {
                battery(symbol: "airpods.gen3.chargingcase.wireless", label: "Charging case", level: levels.chargingCase)
            }
        }
    }

    private func battery(symbol: String, label: LocalizedStringKey, level: Int?) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .frame(height: 18)
                .foregroundStyle(.secondary)
            Text(verbatim: level.map { "\($0)%" } ?? "—")
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
            if let level {
                Capsule().fill(.white.opacity(0.22))
                    .frame(width: 36, height: 3)
                    .overlay(alignment: .leading) {
                        Capsule().fill(.green)
                            .frame(width: fillsBars ? 36 * CGFloat(level) / 100 : 0, height: 3)
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: level)
            } else {
                Color.clear.frame(width: 36, height: 4)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(level.map { Text(verbatim: "\($0)%") } ?? Text("Battery unavailable"))
    }
}
