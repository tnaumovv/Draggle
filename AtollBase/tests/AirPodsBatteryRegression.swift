import Foundation

@main
enum AirPodsBatteryRegression {
    static func main() {
        let target = "AA-BB-CC-DD-EE-FF"
        let other = ["device_address": "00:00:00:00:00:00", "device_batteryLevelCase": "99%"]
        func read(_ fields: [String: Any]) -> AirPodsBatteryLevels {
            let payload = fields.merging(["device_address": "aa:bb:cc:dd:ee:ff"]) { value, _ in value }
            // Accessories may have identical display names. Only the connected address is authoritative.
            let report = ["device_connected": [["AirPods": other], ["AirPods": payload]],
                          "device_not_connected": [["AirPods": other]]]
            return .read(from: report, address: target)
        }
        precondition(read(["device_batteryLevelLeft": "1%", "device_batteryLevelRight": 0,
                           "device_batteryLevelCase": "74 %"]) == .init(left: 1, right: 0, chargingCase: 74))
        precondition(read(["device_batteryLevelRight": 85]) == .init(right: 85))
        precondition(read(["device_batteryLevelMain": "100%"]) == .init(main: 100))
        precondition(read(["device_batteryLevelLeft": true, "device_batteryLevelRight": 101,
                           "device_batteryLevelCase": "unknown"]) == .init())
        precondition(read(["device_address": "00:00:00:00:00:01", "device_batteryLevelCase": 85]) == .init())
        print("AirPods battery readings passed")
    }
}
