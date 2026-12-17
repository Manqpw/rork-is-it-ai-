import Foundation

/// Ready Dynamic Island presence and the priority used while a check is on screen.
nonisolated enum IslandPresence {
    /// 7 hours 50 minutes, just under the eight-hour Live Activity limit.
    static let lifetime: TimeInterval = 7 * 60 * 60 + 50 * 60

    /// Idle ready presence. High enough to stay ahead of this app's other activities.
    static let readyScore: Double = 800
    /// Checking expands the Island and ranks above the idle presence.
    static let checkingScore: Double = 900
    /// The verdict ranks above every other state from this app.
    static let verdictScore: Double = 1000

    static func isExpired(startedAt: Date, now: Date = Date()) -> Bool {
        now.timeIntervalSince(startedAt) >= lifetime
    }

    static func staleDate(startedAt: Date) -> Date {
        startedAt.addingTimeInterval(lifetime)
    }

    static func score(for phase: CheckActivityAttributes.Phase) -> Double {
        switch phase {
        case .ready: readyScore
        case .checking: checkingScore
        case .done, .failed: verdictScore
        }
    }
}

/// Accepts a Photos screenshot only when it was created within the last few seconds.
nonisolated enum FreshScreenshotRule {
    /// A screenshot counts as the one just taken when it is at most this old.
    static let freshnessWindow: TimeInterval = 8

    static func isFresh(createdAt: Date?, now: Date = Date(), window: TimeInterval = freshnessWindow) -> Bool {
        guard let createdAt else { return false }
        let age = now.timeIntervalSince(createdAt)
        // Allow a second of clock skew, and reject anything older than the window.
        return age >= -1 && age <= window
    }

    /// `createdDates` is newest first. Returns the indexes that are fresh enough to check.
    static func acceptedIndexes(createdDates: [Date?], wantsSecond: Bool, now: Date = Date()) -> [Int] {
        guard let first = createdDates.first, isFresh(createdAt: first, now: now) else { return [] }
        if wantsSecond, createdDates.count > 1, isFresh(createdAt: createdDates[1], now: now) {
            return [0, 1]
        }
        return [0]
    }
}
