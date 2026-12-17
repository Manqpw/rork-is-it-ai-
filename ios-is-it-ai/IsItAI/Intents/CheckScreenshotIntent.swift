import AppIntents
import UIKit
import UniformTypeIdentifiers
import Foundation

/// The Shortcuts action: "Take Screenshot" (×2 for Max Accuracy) → "Check Screenshot".
/// Runs in the background and shows the verdict in the Dynamic Island, so you never leave the app you're in.
struct CheckScreenshotIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Check Screenshot"
    static let description = IntentDescription(
        "Checks an image for AI generation or deepfakes and shows the verdict in the Dynamic Island.",
        categoryName: "Detection"
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Screenshot", description: "The image to check, e.g. the output of Take Screenshot.", supportedContentTypes: [.image])
    var screenshot: IntentFile

    @Parameter(
        title: "Second Screenshot",
        description: "Optional. A second screenshot taken right after the first, used by Max Accuracy mode.",
        supportedContentTypes: [.image]
    )
    var secondScreenshot: IntentFile?

    static var parameterSummary: some ParameterSummary {
        Summary("Check \(\.$screenshot) for AI") {
            \.$secondScreenshot
        }
    }

    /// Never throws and returns no text: a thrown error or a returned value makes Shortcuts show
    /// an alert or banner over whatever you're looking at. Everything is shown in the Dynamic Island instead.
    func perform() async throws -> some IntentResult {
        let second = secondScreenshot
        await ShortcutCheckRunner.run(
            data: screenshot.data,
            second: second?.data,
            version: second == nil ? 1 : 2
        )
        return .result()
    }
}

/// Preinstalled App Shortcut. Available as soon as the app is installed, including on the Action Button.
/// Checks the screenshot that was just saved to Photos. An older screenshot is left alone.
struct CheckScreenIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Check Screen For AI x1"
    static let description = IntentDescription(
        "Checks the screenshot you just took for AI generation or deepfakes and shows the verdict in the Dynamic Island.",
        categoryName: "Detection"
    )
    static let openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let wantsSecond = CheckSettings.maxAccuracy
        guard let shots = await LatestScreenshotLoader.loadFresh(wantsSecond: wantsSecond) else {
            let message = LatestScreenshotLoader.isDenied
                ? "Photos access is off. Allow Photos, or add the Take Screenshot shortcut in Setup."
                : "No new screenshot found. Take a screenshot, or use the Take Screenshot shortcut."
            await ShortcutCheckRunner.fail(message)
            return .result()
        }
        await ShortcutCheckRunner.run(
            data: shots.first,
            second: shots.second,
            version: shots.second == nil ? 1 : 2
        )
        return .result()
    }
}

/// Shared check path for the installed App Shortcut and the Take Screenshot fallback.
enum ShortcutCheckRunner {
    static func run(data: Data, second: Data?, version: Int) async {
        let began = ContinuousClock.now
        SetupState.markShortcutUsed(version: version)
        HiveService.warmUp()

        let style = IslandStyleStore.load()
        let smartCrop = CheckSettings.smartCrop
        let maxAccuracy = CheckSettings.maxAccuracy
        let liveEnabled = LiveActivityController.areActivitiesEnabled
        let appState = describe(UIApplication.shared.applicationState)

        // "Checking…" goes up while the screenshot is cropped and compressed.
        let islandTask = Task { () -> (IslandStart, Int) in
            let start = await LiveActivityController.start(style: style)
            return (start, elapsedMs(since: began))
        }

        let secondData = maxAccuracy ? second : nil
        var event = PressEvent(
            date: Date(), trigger: .actionButton, screenshotKB: data.count / 1024,
            intakeMs: elapsedMs(since: began), prepareMs: 0, detectorMs: nil, totalMs: 0,
            result: "Error", island: .delivered,
            liveActivitiesEnabled: liveEnabled, appState: appState, error: nil
        )
        event.shortcutVersion = version

        let state: CheckActivityAttributes.ContentState
        do {
            let prepStart = ContinuousClock.now
            let prepared = try await CheckEngine.prepare(data, source: .shortcut, smartCrop: smartCrop)
            var secondUpload: Data?
            if let secondData {
                secondUpload = await CheckEngine.prepareSecond(secondData, matching: prepared)
            }
            event.prepareMs = elapsedMs(since: prepStart)
            event.decodeMs = prepared.decodeMs
            event.cropMs = prepared.cropMs
            event.encodeMs = prepared.encodeMs
            if let report = prepared.report {
                event.cropKind = report.info.method.tag
                event.cropReason = report.reason
                event.cropCandidates = report.candidates
                event.aiAsked = report.askedIntelligence
                event.aiAnswered = report.intelligenceAnswered
            } else {
                event.cropKind = smartCrop ? nil : "Smart Crop off"
            }

            let outcome = try await CheckEngine.analyze(prepared, second: secondUpload, source: .shortcut)
            event.detectorMs = outcome.detectorMs
            event.result = outcome.record.verdict.shortLabel
            if maxAccuracy {
                event.samplesRequested = outcome.samplesRequested
                event.samplesUsed = outcome.samplesUsed
                event.sampleResults = outcome.sampleResults
            }
            ShortcutEvents.publish(.result(outcome.record))
            state = .done(outcome.record)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "Something went wrong. Try again."
            event.error = message
            ShortcutEvents.publish(.failed(message))
            state = .failed(message)
        }

        await finish(state: state, event: event, islandTask: islandTask, style: style, began: began)
    }

    /// Shows a failure on the Island when the preinstalled shortcut cannot read a fresh screenshot.
    static func fail(_ message: String) async {
        let began = ContinuousClock.now
        let style = IslandStyleStore.load()
        let islandTask = Task { () -> (IslandStart, Int) in
            let start = await LiveActivityController.start(style: style)
            return (start, elapsedMs(since: began))
        }
        var event = PressEvent(
            date: Date(), trigger: .actionButton, screenshotKB: 0,
            intakeMs: elapsedMs(since: began), prepareMs: 0, detectorMs: nil, totalMs: 0,
            result: "Error", island: .delivered,
            liveActivitiesEnabled: LiveActivityController.areActivitiesEnabled,
            appState: describe(UIApplication.shared.applicationState), error: message
        )
        event.shortcutVersion = 2
        ShortcutEvents.publish(.failed(message))
        await finish(state: .failed(message), event: event, islandTask: islandTask, style: style, began: began)
    }

    private static func finish(
        state: CheckActivityAttributes.ContentState,
        event: PressEvent,
        islandTask: Task<(IslandStart, Int), Never>,
        style: IslandStyle,
        began: ContinuousClock.Instant
    ) async {
        var event = event
        let (island, islandMs) = await islandTask.value
        event.islandStartMs = islandMs
        event.island = island.outcome ?? .delivered
        if let islandError = island.error, event.error == nil {
            event.error = "Island: \(islandError)"
        }
        event.totalMs = elapsedMs(since: began)

        guard let activity = island.activity else {
            if UIApplication.shared.applicationState != .active {
                event.notificationFired = await VerdictNotifier.send(state, style: style)
            }
            DiagnosticsLog.record(event)
            return
        }

        let backup = BackupFlag()
        let pending = event
        LiveActivityController.deliver(
            activity,
            state: state,
            after: LiveActivityController.shortcutHandoff,
            onUpdate: { outcome in
                guard outcome != .delivered, UIApplication.shared.applicationState != .active else { return }
                Task { backup.fired = await VerdictNotifier.send(state, style: style) }
            },
            completion: { outcome in
                var finished = pending
                finished.island = outcome
                if backup.fired { finished.notificationFired = true }
                DiagnosticsLog.record(finished)
            }
        )
    }

    private static func describe(_ state: UIApplication.State) -> String {
        switch state {
        case .active: "foreground"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
    }
}

/// Remembers whether the backup notification went out, for Diagnostics.
private final class BackupFlag: @unchecked Sendable {
    var fired = false
}

/// Registers the action with Siri and Spotlight. The first shortcut is installed with the app.
struct IsItAIShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CheckScreenIntent(),
            phrases: [
                "\(.applicationName)",
                "Check with \(.applicationName)",
                "\(.applicationName) check",
                "Check Screen For AI with \(.applicationName)"
            ],
            shortTitle: "Check Screen For AI x1",
            systemImageName: "eye.fill"
        )
        AppShortcut(
            intent: CheckScreenshotIntent(),
            phrases: [
                "Check screenshot with \(.applicationName)"
            ],
            shortTitle: "Check Screenshot",
            systemImageName: "eye.fill"
        )
    }
}
