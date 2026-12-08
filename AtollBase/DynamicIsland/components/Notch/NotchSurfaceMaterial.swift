import Defaults
import SwiftUI

struct NotchSurfaceMaterial: View {
    let shape: AnyShape
    let glass: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if glass && !reduceTransparency {
            if #available(macOS 26.0, *) {
                shape.fill(.black.opacity(0.54))
                    .glassEffect(.regular, in: shape)
                    .environment(\.colorScheme, .dark)
            } else {
                shape.fill(.regularMaterial)
                    .environment(\.colorScheme, .dark)
            }
        } else {
            shape.fill(.black)
        }
    }
}

struct NotchGlassToggle: View {
    var body: some View {
        Defaults.Toggle(key: .useOpenNotchGlass) {
            if #available(macOS 26.0, *) {
                Text("Liquid Glass")
            } else {
                Text("Frosted Glass")
            }
        }
    }
}
