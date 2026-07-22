import CoreMedia
import Foundation

enum ClipsFormatting {
    static func timestamp(_ time: CMTime) -> String {
        timestamp(seconds: time.seconds)
    }

    static func timestamp(seconds: Double) -> String {
        let total = wholeSeconds(seconds)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func clipDuration(_ time: CMTime) -> String {
        let total = wholeSeconds(time.seconds)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func compactDuration(_ time: CMTime) -> String {
        let total = wholeSeconds(time.seconds)
        guard total > 0 else { return "0s" }
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        return [
            hours > 0 ? "\(hours)h" : nil,
            minutes > 0 ? "\(minutes)m" : nil,
            seconds > 0 ? "\(seconds)s" : nil
        ]
        .compactMap { $0 }
        .joined(separator: " ")
    }

    static func ordinal(_ value: Int) -> String {
        value < 100 ? String(format: "%02d", value) : String(value)
    }

    static func shots(_ count: Int) -> String {
        count == 1 ? "1 shot" : "\(count) shots"
    }

    static func reviewReduction(original: CMTime, active: CMTime) -> Int {
        guard original.seconds > 0 else { return 0 }
        let fraction = (original.seconds - max(active.seconds, 0)) / original.seconds
        return min(max(Int((fraction * 100).rounded()), 0), 100)
    }

    static func roundedMinutes(_ time: CMTime) -> Int {
        max(Int((time.seconds / 60).rounded()), 0)
    }

    private static func wholeSeconds(_ seconds: Double) -> Int {
        guard seconds.isFinite else { return 0 }
        return max(Int(floor(seconds)), 0)
    }
}
