import SwiftUI

/// Shared surfaces. On macOS 26 (newer toolchain) uses Liquid Glass;
/// otherwise a regular material so the project still builds with Xcode 16.4.
extension View {
    @ViewBuilder
    func copyDrawerSurface(cornerRadius: CGFloat = 10) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        #else
        self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        #endif
    }
}
