//
//  IsItAITests.swift
//  IsItAITests
//
//  Created by Rork on October 6, 2026.
//

import Foundation
import Testing
@testable import IsItAI

struct IsItAITests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
    }

}

struct IslandFeatureTests {
    @Test func lifetimeIsSevenHoursFiftyMinutes() {
        #expect(IslandPresence.lifetime == 28_200)
        let start = Date(timeIntervalSince1970: 1_000_000)
        #expect(IslandPresence.staleDate(startedAt: start).timeIntervalSince(start) == 28_200)
        #expect(!IslandPresence.isExpired(startedAt: start, now: start.addingTimeInterval(28_199)))
        #expect(IslandPresence.isExpired(startedAt: start, now: start.addingTimeInterval(28_200)))
    }

    @Test func readyDisplayText() {
        let display = IslandDisplay(state: .ready, style: .standard)
        #expect(display.isReady)
        #expect(!display.isChecking)
        #expect(display.word == "READY")
        #expect(display.compact == "Ready")
        #expect(display.headline == "Ready to check")
        #expect(display.label == "READY")
    }

    @Test func relevanceScoresRiseForChecks() {
        #expect(IslandPresence.score(for: .ready) == IslandPresence.readyScore)
        #expect(IslandPresence.score(for: .checking) == IslandPresence.checkingScore)
        #expect(IslandPresence.score(for: .done) == IslandPresence.verdictScore)
        #expect(IslandPresence.score(for: .failed) == IslandPresence.verdictScore)
        #expect(IslandPresence.readyScore < IslandPresence.checkingScore)
        #expect(IslandPresence.checkingScore < IslandPresence.verdictScore)
    }

    @Test func checkingPhaseKeepsItsOwnStartAndStyle() {
        let started = Date(timeIntervalSince1970: 3_000_000)
        let stamped = CheckActivityAttributes.ContentState.checking.stamped(style: .standard, at: started)
        #expect(stamped.displayStartedAt(or: .distantPast) == started)
        #expect(stamped.presentedStyle(or: .standard) == .standard)
        let fallback = Date(timeIntervalSince1970: 10)
        #expect(CheckActivityAttributes.ContentState.checking.displayStartedAt(or: fallback) == fallback)
    }

    @Test func onlyFreshScreenshotsAreAccepted() {
        let now = Date(timeIntervalSince1970: 2_000_000)
        #expect(FreshScreenshotRule.isFresh(createdAt: now.addingTimeInterval(-2), now: now))
        #expect(FreshScreenshotRule.isFresh(createdAt: now.addingTimeInterval(-8), now: now))
        #expect(!FreshScreenshotRule.isFresh(createdAt: now.addingTimeInterval(-8.1), now: now))
        #expect(!FreshScreenshotRule.isFresh(createdAt: now.addingTimeInterval(-30), now: now))
        #expect(!FreshScreenshotRule.isFresh(createdAt: nil, now: now))
        #expect(!FreshScreenshotRule.isFresh(createdAt: now.addingTimeInterval(2), now: now))

        #expect(FreshScreenshotRule.acceptedIndexes(
            createdDates: [now.addingTimeInterval(-1)],
            wantsSecond: false,
            now: now
        ) == [0])
        #expect(FreshScreenshotRule.acceptedIndexes(
            createdDates: [now.addingTimeInterval(-40)],
            wantsSecond: false,
            now: now
        ).isEmpty)
        #expect(FreshScreenshotRule.acceptedIndexes(
            createdDates: [now.addingTimeInterval(-1), now.addingTimeInterval(-2)],
            wantsSecond: true,
            now: now
        ) == [0, 1])
        #expect(FreshScreenshotRule.acceptedIndexes(
            createdDates: [now.addingTimeInterval(-1), now.addingTimeInterval(-60)],
            wantsSecond: true,
            now: now
        ) == [0])
        #expect(FreshScreenshotRule.acceptedIndexes(
            createdDates: [now.addingTimeInterval(-1), now.addingTimeInterval(-2)],
            wantsSecond: false,
            now: now
        ) == [0])
    }
}

struct CredentialMaterialTests {
    @Test func assembledCredentialIsScrambledAtRest() {
        // Must never appear as a contiguous plaintext literal in Shared sources.
        #expect(CredentialMaterial.assembledByteCount == 24)
        let value = CredentialMaterial.assemble()
        #expect(value.count == 24)
        #expect(value.hasSuffix("=="))
        #expect(value.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || "+/=".contains(Character($0)) })
        // Guard against accidental reintroduction of a cleartext assignment in HiveService.
        let hive = try? String(contentsOfFile: #filePath
            .replacingOccurrences(of: "IsItAITests/IsItAITests.swift", with: "Shared/HiveService.swift"),
            encoding: .utf8)
        #expect(hive?.contains("apiKey = \"") != true)
        #expect(hive?.contains(value) != true)
    }
}

struct RedesignDisplayTests {
    @Test func aiLikelihoodKeepsHumanNearZeroOnGauge() {
        let prior = CheckSettings.realPercentages
        defer { CheckSettings.realPercentages = prior }

        CheckSettings.realPercentages = false
        let human = CheckRecord(
            id: UUID(), date: Date(), verdict: .real, confidence: 1,
            aiScore: 0.04, deepfakeScore: 0.01, likelyTool: nil, source: .library
        )
        #expect(human.aiLikelihoodPercent == 0)
        #expect(human.shownPercent == 100)

        let ai = CheckRecord(
            id: UUID(), date: Date(), verdict: .ai, confidence: 1,
            aiScore: 0.96, deepfakeScore: 0.1, likelyTool: nil, source: .library
        )
        #expect(ai.aiLikelihoodPercent == 100)

        CheckSettings.realPercentages = true
        #expect(human.aiLikelihoodPercent == 4)
        #expect(ai.aiLikelihoodPercent == 96)
    }
}
