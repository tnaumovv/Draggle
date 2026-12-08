/// A hidden tab keeps its saved slot. A newly enabled tab joins the end.
enum NotchTabOrder {
    private static func merged(_ available: [String], saved: [String]) -> [String] {
        var seen = Set<String>()
        return (saved + available).filter { seen.insert($0).inserted }
    }

    static func visible(_ available: [String], saved: [String]) -> [String] {
        let availableIDs = Set(available)
        return merged(available, saved: saved).filter { availableIDs.contains($0) }
    }

    static func swapping(_ id: String, with neighbor: String, available: [String], saved: [String]) -> [String] {
        var order = merged(available, saved: saved)
        guard available.contains(id), available.contains(neighbor),
              let source = order.firstIndex(of: id), let destination = order.firstIndex(of: neighbor)
        else { return saved }
        order.swapAt(source, destination)
        return order
    }
}
