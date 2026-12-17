import SwiftUI

/// Dark orange design system used across the app, widget and share extension.
nonisolated enum Palette {
    static let canvas = Color(red: 0, green: 0, blue: 0)
    static let surface = Color(red: 18 / 255, green: 18 / 255, blue: 20 / 255)
    static let surfaceRaised = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
    static let surfaceElevated = Color(red: 36 / 255, green: 36 / 255, blue: 38 / 255)
    static let text = Color.white
    static let textSecondary = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)
    /// Primary action orange from the redesign mockups.
    static let accent = Color(red: 1, green: 92 / 255, blue: 28 / 255)
    static let accentSoft = Color(red: 1, green: 120 / 255, blue: 48 / 255)
    /// Human / safe.
    static let signal = Color(red: 52 / 255, green: 199 / 255, blue: 89 / 255)
    /// AI / fake.
    static let alarm = Color(red: 1, green: 69 / 255, blue: 58 / 255)
    /// Uncertain / medium.
    static let caution = Color(red: 1, green: 179 / 255, blue: 64 / 255)
    static let hairline = Color.white.opacity(0.10)
    static let hairlineStrong = Color.white.opacity(0.16)
}
