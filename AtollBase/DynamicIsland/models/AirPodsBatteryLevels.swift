import Foundation
import CoreFoundation

/// Each value comes from the currently connected device's Bluetooth report.
struct AirPodsBatteryLevels: Equatable {
    var left: Int?
    var right: Int?
    var chargingCase: Int?
    var main: Int?

    static func read(from report: [String: Any], address: String) -> Self {
        let target = normalizedAddress(address)
        guard target.count == 12, target.allSatisfy(\.isHexDigit),
              let groups = report["device_connected"] as? [[String: [String: Any]]] else { return Self() }
        for payload in groups.flatMap(\.values) {
            let addresses = ["device_address", "device_mac_address"].compactMap { payload[$0] as? String }
            guard addresses.contains(where: { normalizedAddress($0) == target }) else { continue }
            func level(_ keys: String...) -> Int? {
                for key in keys {
                    let value: Int?
                    if let number = payload[key] as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
                        value = Int(exactly: number.doubleValue)
                    } else if let raw = payload[key] as? String {
                        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        let digits = trimmed.hasSuffix("%") ? String(trimmed.dropLast()) : trimmed
                        value = Int(digits.trimmingCharacters(in: .whitespaces))
                    } else { continue }
                    if let value, (0...100).contains(value) { return value }
                }
                return nil
            }
            return Self(left: level("device_batteryLevelLeft", "Left Battery Level"),
                        right: level("device_batteryLevelRight", "Right Battery Level"),
                        chargingCase: level("device_batteryLevelCase", "Case Battery Level"),
                        main: level("device_batteryLevelMain", "device_batteryLevelCombined", "device_batteryLevel", "device_batteryPercentCombined"))
        }
        return Self()
    }

    private static func normalizedAddress(_ address: String) -> String {
        address.lowercased().filter { $0 != ":" && $0 != "-" && !$0.isWhitespace }
    }
}
