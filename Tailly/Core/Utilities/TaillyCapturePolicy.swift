import Foundation

enum TaillyCapturePolicy {
    /// Matches the Android story shutter: a short tap takes a photo and a
    /// longer press (220 ms) turns the same gesture into video recording.
    static let holdThresholdNanoseconds: UInt64 = 220_000_000

    static func startsVideoOnPress(mode: CreateMode) -> Bool {
        switch mode {
        case .clip:
            return true
        case .post, .story:
            return false
        }
    }

    static func startsVideoAfterHold(mode: CreateMode) -> Bool {
        switch mode {
        case .story:
            return true
        case .post, .clip:
            return false
        }
    }

    static func takesPhotoAfterRelease(mode: CreateMode, videoIntent: Bool) -> Bool {
        !videoIntent && mode != .clip
    }

    static func progress(duration: TimeInterval, maximumSeconds: Int) -> Double {
        guard maximumSeconds > 0 else { return 0 }
        return min(1, max(0, duration / Double(maximumSeconds)))
    }

    static func formattedDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
