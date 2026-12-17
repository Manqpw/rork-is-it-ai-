import ActivityKit
import Foundation

/// Live Activity model for a single check: ready presence, "Checking…", then the verdict.
nonisolated struct CheckActivityAttributes: ActivityAttributes {
    nonisolated enum Phase: String, Codable, Hashable, Sendable {
        case ready
        case checking
        case done
        case failed
    }

    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var phase: Phase
        var verdict: Verdict?
        var confidence: Double
        var likelyTool: String?
        var message: String?
        /// When this phase began. Checking timers use this instead of the ready presence start.
        var phaseStartedAt: Date? = nil
        /// Style chosen when this phase was written, so a long-lived presence picks up later setting changes.
        var presentedStyle: IslandStyle? = nil

        func presentedStyle(or fallback: IslandStyle) -> IslandStyle {
            presentedStyle ?? fallback
        }

        func displayStartedAt(or fallback: Date) -> Date {
            phaseStartedAt ?? fallback
        }

        func stamped(style: IslandStyle, at date: Date = Date()) -> ContentState {
            var copy = self
            copy.phaseStartedAt = date
            copy.presentedStyle = style
            return copy
        }

        static let ready = ContentState(phase: .ready, verdict: nil, confidence: 0, likelyTool: nil, message: nil)

        static let checking = ContentState(phase: .checking, verdict: nil, confidence: 0, likelyTool: nil, message: nil)

        static func done(_ record: CheckRecord) -> ContentState {
            ContentState(phase: .done, verdict: record.verdict, confidence: record.shownConfidence, likelyTool: record.likelyTool, message: nil)
        }

        static func sample(_ verdict: Verdict, tool: String?) -> ContentState {
            ContentState(phase: .done, verdict: verdict, confidence: verdict.ringProgress, likelyTool: tool, message: nil)
        }

        static func failed(_ message: String) -> ContentState {
            ContentState(phase: .failed, verdict: nil, confidence: 0, likelyTool: nil, message: message)
        }
    }

    let startedAt: Date
    /// The look chosen in Advanced Settings when this check started.
    let style: IslandStyle
}
