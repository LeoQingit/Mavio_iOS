import CoreMedia

struct PersistedMediaTime: Codable, Equatable, Sendable {
    let value: Int64
    let timescale: Int32

    init(_ time: CMTime) {
        value = time.value
        timescale = time.timescale
    }

    var cmTime: CMTime {
        CMTime(value: value, timescale: timescale)
    }
}

struct PersistedMediaTimeRange: Codable, Equatable, Sendable {
    let start: PersistedMediaTime
    let duration: PersistedMediaTime

    init(_ range: CMTimeRange) {
        start = PersistedMediaTime(range.start)
        duration = PersistedMediaTime(range.duration)
    }

    var cmTimeRange: CMTimeRange {
        CMTimeRange(start: start.cmTime, duration: duration.cmTime)
    }
}
