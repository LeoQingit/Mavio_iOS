import Foundation

actor RecordingGuideStore: RecordingGuideStateReading {
    private static let keyPrefix = "recording.guide.seen."

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func hasSeenGuide(userID: String) -> Bool {
        defaults.bool(forKey: key(for: userID))
    }

    func markSeen(userID: String) {
        defaults.set(true, forKey: key(for: userID))
    }

    func clear(userID: String) {
        defaults.removeObject(forKey: key(for: userID))
    }

    func setSeen(_ seen: Bool, userID: String) {
        if seen {
            markSeen(userID: userID)
        } else {
            clear(userID: userID)
        }
    }

    private func key(for userID: String) -> String {
        Self.keyPrefix + userID
    }
}
