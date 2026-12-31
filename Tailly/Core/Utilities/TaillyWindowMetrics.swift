import UIKit

/// Window-level metrics for full-screen views that draw their own background.
/// SwiftUI's GeometryReader safe-area values are not available outside its
/// layout pass, so small full-screen overlays use the key window's insets.
enum TaillyWindowMetrics {
    static var safeAreaInsets: UIEdgeInsets {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        return windows.first(where: \.isKeyWindow)?.safeAreaInsets ?? .zero
    }
}
