import CoreGraphics
import Foundation

enum ClipsSummaryFormatting {
    static func clock(_ seconds: Double) -> String {
        let total = wholeSeconds(seconds)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    static func compact(_ seconds: Double) -> String {
        let total = wholeSeconds(seconds)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(hours) + "h " + String(minutes) + "m " + String(seconds) + "s"
        }
        return String(minutes) + "m " + String(seconds) + "s"
    }

    static func roundedMinutes(_ seconds: Double) -> String {
        "\(max(Int((finiteNonnegative(seconds) / 60).rounded()), 0))m"
    }

    static func axis(_ seconds: Double) -> String {
        let total = wholeSeconds(seconds)
        if total < 60 {
            return String(total) + " sec"
        }
        if total < 3_600 {
            return String(total / 60) + " min"
        }
        return String(total / 3_600) + "h " + String((total % 3_600) / 60) + "m"
    }

    static func foundShots(_ count: Int) -> String {
        count == 1 ? "1 shot found" : String(count) + " shots found"
    }

    static func activeSegments(_ count: Int) -> String {
        count == 1 ? "1 active segment" : String(count) + " active segments"
    }

    static func longestClip(shots: Int, seconds: Double) -> String {
        peakShots(shots) + " • " + clock(seconds)
    }

    static func peakRange(bucketIndex: Int) -> String {
        "min \(bucketIndex)-\(bucketIndex + 1)"
    }

    static func peakShots(_ count: Int) -> String {
        count == 1 ? "1 shot" : String(count) + " shots"
    }

    private static func wholeSeconds(_ seconds: Double) -> Int {
        Int(floor(finiteNonnegative(seconds)))
    }

    private static func finiteNonnegative(_ seconds: Double) -> Double {
        seconds.isFinite && seconds >= 0 ? seconds : 0
    }
}

struct ClipsSummaryTimelineLayout: Equatable {
    let barWidth: CGFloat
    let gap: CGFloat

    var barCornerRadius: CGFloat {
        barWidth / 2
    }

    static func make(bucketCount: Int, availableWidth: CGFloat) -> Self {
        guard bucketCount > 0, availableWidth > 0 else {
            return .init(barWidth: 0, gap: 0)
        }
        let count = CGFloat(bucketCount)
        let units = count * 5 + max(count - 1, 0) * 6
        let barWidth = min(availableWidth / units * 5, 12)
        let gap = bucketCount > 1
            ? (availableWidth - count * barWidth) / (count - 1)
            : 0
        return .init(barWidth: barWidth, gap: gap)
    }

    static func height(count: Int, maximum: Int) -> CGFloat {
        guard count > 0, maximum > 0 else { return 0 }
        return CGFloat(count) / CGFloat(maximum) * 128
    }
}

enum ClipsSummaryProgressLabelLayout {
    static func leading(fillX: CGFloat, labelWidth: CGFloat, trackWidth: CGFloat) -> CGFloat {
        min(max(fillX - labelWidth / 2, 0), max(trackWidth - labelWidth, 0))
    }

    static func topOffset(trackHeight: CGFloat, gap: CGFloat) -> CGFloat {
        trackHeight + gap
    }
}
