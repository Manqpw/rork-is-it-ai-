import ActivityKit
import Foundation

/// What happened when we tried to put a verdict in the Dynamic Island.
nonisolated enum IslandOutcome: String, Codable, Sendable {
    case delivered
    case disabled
    case requestFailed
    case endedEarly

    var label: String {
        switch self {
        case .delivered: "Delivered"
        case .disabled: "Live Activities off"
        case .requestFailed: "Blocked by iOS"
        case .endedEarly: "Ended early"
        }
    }

    var isSuccess: Bool { self == .delivered }
}

/// Result of asking iOS for a new check activity.
struct IslandStart: @unchecked Sendable {
    let activity: Activity<CheckActivityAttributes>?
    let outcome: IslandOutcome?
    let error: String?
}

/// Starts, updates and ends the Dynamic Island / Lock Screen check activity.
enum LiveActivityController {
    typealias CheckActivity = Activity<CheckActivityAttributes>

    /// Pause between the shortcut finishing and the verdict alert. When a shortcut runs, the Shortcuts app
    /// shows its own progress/"done" tick in the Dynamic Island; firing our alert after that clears means
    /// nothing competes with the verdict for the expanded Island.
    static let shortcutHandoff: Duration = .milliseconds(650)

    /// Silent alert sound bundled with the app, used when the alert sound is turned off.
    private static let silentSound = "silence.caf"

    /// Whether the user allows Live Activities for this app (Settings → Is it AI? → Live Activities).
    static var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// Keeps one ready Live Activity on the Dynamic Island for 7 hours 50 minutes.
    /// Renews the window when the current presence is missing or older than that.
    static func ensureReadyPresence(style: IslandStyle = IslandStyleStore.load()) async {
        guard areActivitiesEnabled else { return }
        let activities = CheckActivity.activities
        let living = activities.filter { !IslandPresence.isExpired(startedAt: $0.attributes.startedAt) }
        if let current = living.first {
            for activity in activities where activity.id != current.id {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            if current.content.state.phase != .ready, current.activityState == .active {
                let phaseStart = current.content.state.displayStartedAt(or: current.attributes.startedAt)
                // Leave a check that is still running or still showing its verdict.
                if Date().timeIntervalSince(phaseStart) > 90 {
                    await current.update(readyContent(for: current, style: style))
                }
            } else if current.content.state.phase == .ready, current.activityState == .active,
                      current.content.state.presentedStyle != style {
                await current.update(readyContent(for: current, style: style))
            }
            return
        }
        for activity in activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        let startedAt = Date()
        let content = ActivityContent(
            state: CheckActivityAttributes.ContentState.ready.stamped(style: style, at: startedAt),
            staleDate: IslandPresence.staleDate(startedAt: startedAt),
            relevanceScore: IslandPresence.readyScore
        )
        do {
            _ = try CheckActivity.request(
                attributes: CheckActivityAttributes(startedAt: startedAt, style: style),
                content: content,
                pushType: nil
            )
        } catch {
            print("Ready Live Activity request failed: \(error.localizedDescription)")
        }
    }

    /// Shows "Checking…" right away, in the style chosen in Advanced Settings.
    /// Reuses the ready presence when one is still inside its 7 hour 50 minute window.
    static func start(style: IslandStyle = IslandStyleStore.load()) async -> IslandStart {
        guard areActivitiesEnabled else {
            return IslandStart(activity: nil, outcome: .disabled, error: nil)
        }
        await ensureReadyPresence(style: style)
        if let activity = CheckActivity.activities.first(where: {
            $0.activityState == .active && !IslandPresence.isExpired(startedAt: $0.attributes.startedAt)
        }) {
            let state = CheckActivityAttributes.ContentState.checking.stamped(style: style)
            let alert = AlertConfiguration(
                title: alertTitle(for: state, style: style),
                body: alertBody(for: state, style: style),
                sound: .named(silentSound)
            )
            await activity.update(
                ActivityContent(
                    state: state,
                    staleDate: IslandPresence.staleDate(startedAt: activity.attributes.startedAt),
                    relevanceScore: IslandPresence.checkingScore
                ),
                alertConfiguration: alert
            )
            return IslandStart(activity: activity, outcome: nil, error: nil)
        }
        let startedAt = Date()
        let content = ActivityContent(
            state: CheckActivityAttributes.ContentState.checking.stamped(style: style, at: startedAt),
            staleDate: IslandPresence.staleDate(startedAt: startedAt),
            relevanceScore: IslandPresence.checkingScore
        )
        do {
            let activity = try CheckActivity.request(
                attributes: CheckActivityAttributes(startedAt: startedAt, style: style),
                content: content,
                pushType: nil
            )
            return IslandStart(activity: activity, outcome: nil, error: nil)
        } catch {
            print("Live Activity request failed: \(error.localizedDescription)")
            return IslandStart(activity: nil, outcome: .requestFailed, error: error.localizedDescription)
        }
    }

    /// Pushes the result as an alerting update — that's what makes iOS expand the Dynamic Island
    /// (or drop a banner on iPhones without one) — then returns the Island to the ready presence.
    /// Returns immediately; extra background time keeps the app alive until the activity settles.
    static func deliver(
        _ activity: CheckActivity,
        state: CheckActivityAttributes.ContentState,
        after delay: Duration = .zero,
        onUpdate: ((IslandOutcome) -> Void)? = nil,
        completion: ((IslandOutcome) -> Void)? = nil
    ) {
        let keepAlive = BackgroundKeepAlive(name: "IsItAI.verdict")
        Task {
            let outcome = await deliverAndWait(activity, state: state, after: delay, onUpdate: onUpdate)
            completion?(outcome)
            keepAlive.finish()
        }
    }

    /// Same as `deliver`, but waits for the full show → linger → ready cycle. Used by the stress test.
    static func deliverAndWait(
        _ activity: CheckActivity,
        state: CheckActivityAttributes.ContentState,
        after delay: Duration = .zero,
        linger: Duration? = nil,
        silent: Bool = false,
        onUpdate: ((IslandOutcome) -> Void)? = nil
    ) async -> IslandOutcome {
        if delay > .zero {
            try? await Task.sleep(for: delay)
        }
        guard activity.activityState == .active else {
            onUpdate?(.endedEarly)
            return .endedEarly
        }
        let style = IslandStyleStore.load()
        let shown = state.stamped(style: style)
        let sound: AlertConfiguration.AlertSound = (silent || !style.alertSound) ? .named(silentSound) : .default
        let alert = AlertConfiguration(title: alertTitle(for: shown, style: style), body: alertBody(for: shown, style: style), sound: sound)
        await activity.update(
            ActivityContent(
                state: shown,
                staleDate: IslandPresence.staleDate(startedAt: activity.attributes.startedAt),
                relevanceScore: IslandPresence.score(for: state.phase)
            ),
            alertConfiguration: alert
        )
        let outcome: IslandOutcome = activity.activityState == .active ? .delivered : .endedEarly
        onUpdate?(outcome)
        try? await Task.sleep(for: linger ?? .seconds(style.lingerSeconds))
        if activity.activityState == .active {
            await settle(activity, finalState: state)
        }
        return outcome
    }

    /// Ends activities left over from a check that never finished, and any presence past 7 hours 50 minutes.
    static func endStale(olderThan age: TimeInterval = 90) async {
        for activity in CheckActivity.activities {
            let ageNow = Date().timeIntervalSince(activity.attributes.startedAt)
            if ageNow >= IslandPresence.lifetime {
                await activity.end(nil, dismissalPolicy: .immediate)
                continue
            }
            let phaseAge = Date().timeIntervalSince(activity.content.state.displayStartedAt(or: activity.attributes.startedAt))
            if activity.content.state.phase != .ready, phaseAge > age {
                await activity.update(readyContent(for: activity, style: IslandStyleStore.load()))
            }
        }
    }

    /// Ends check activities. A ready presence that is still inside its window stays on the Island.
    static func endAll() async {
        for activity in CheckActivity.activities {
            if activity.content.state.phase == .ready,
               !IslandPresence.isExpired(startedAt: activity.attributes.startedAt) {
                continue
            }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Ends every activity, including a ready presence. Used when Live Activities are being registered.
    static func endEverything() async {
        for activity in CheckActivity.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func settle(_ activity: CheckActivity, finalState: CheckActivityAttributes.ContentState) async {
        if IslandPresence.isExpired(startedAt: activity.attributes.startedAt) {
            await activity.end(ActivityContent(state: finalState, staleDate: nil), dismissalPolicy: .immediate)
            await ensureReadyPresence(style: IslandStyleStore.load())
            return
        }
        await activity.update(readyContent(for: activity, style: IslandStyleStore.load()))
    }

    private static func readyContent(for activity: CheckActivity, style: IslandStyle) -> ActivityContent<CheckActivityAttributes.ContentState> {
        ActivityContent(
            state: CheckActivityAttributes.ContentState.ready.stamped(style: style),
            staleDate: IslandPresence.staleDate(startedAt: activity.attributes.startedAt),
            relevanceScore: IslandPresence.readyScore
        )
    }

    private static func alertTitle(for state: CheckActivityAttributes.ContentState, style: IslandStyle) -> LocalizedStringResource {
        LocalizedStringResource(stringLiteral: IslandDisplay(state: state, style: style).headline)
    }

    private static func alertBody(for state: CheckActivityAttributes.ContentState, style: IslandStyle) -> LocalizedStringResource {
        LocalizedStringResource(stringLiteral: IslandDisplay(state: state, style: style).footnote)
    }
}
