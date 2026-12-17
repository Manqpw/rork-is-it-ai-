import SwiftUI

/// Black canvas with a soft orange top glow.
struct ScanlineBackground: View {
    var tint: Color = Palette.accent

    var body: some View {
        ZStack {
            Palette.canvas
            RadialGradient(colors: [tint.opacity(0.18), .clear], center: UnitPoint(x: 0.5, y: 0.0), startRadius: 20, endRadius: 420)
            RadialGradient(colors: [Color.white.opacity(0.03), .clear], center: .bottom, startRadius: 0, endRadius: 280)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Squishes on press with a light haptic.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
    }
}

extension View {
    /// Soft raised card used across Scan, History and Verdict.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 24, tint: Color? = nil) -> some View {
        self
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Palette.surfaceRaised)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(tint.opacity(0.10))
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(Palette.hairline, lineWidth: 1)
                    }
            }
    }
}

/// Uppercase label used above sections.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 12, weight: .bold))
            .kerning(1.4)
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Number that counts up from zero when it appears.
struct CountUpText: View {
    let value: Int
    var suffix: String = ""
    var size: CGFloat = 40
    var color: Color = Palette.text

    @State private var shown: Int = 0

    var body: some View {
        Text("\(shown)\(suffix)")
            .font(.system(size: size, weight: .black).monospacedDigit())
            .foregroundStyle(color)
            .contentTransition(.numericText(value: Double(shown)))
            .onAppear {
                withAnimation(.snappy(duration: 0.8).delay(0.1)) { shown = value }
            }
            .onChange(of: value) { _, newValue in
                withAnimation(.snappy) { shown = newValue }
            }
    }
}

/// Async thumbnail loaded from the shared history folder.
struct RecordThumbnail: View {
    let record: CheckRecord
    var size: CGFloat = 56

    @State private var image: UIImage?

    var body: some View {
        Palette.surfaceElevated
            .frame(width: size, height: size)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(Palette.textSecondary)
                }
            }
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .task(id: record.id) {
                let url = HistoryRepository.imageURL(for: record)
                let loaded = await Task.detached(priority: .utility) { () -> UIImage? in
                    guard let data = try? Data(contentsOf: url) else { return nil }
                    return UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 180, height: 180))
                }.value
                image = loaded
            }
    }
}

/// Row used on Home and History.
struct RecordRow: View {
    let record: CheckRecord
    var showsRelativeTime: Bool = false

    var body: some View {
        HStack(spacing: 14) {
            RecordThumbnail(record: record, size: 54)
            VStack(alignment: .leading, spacing: 4) {
                Text(record.displayFileName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .lineLimit(1)
                Text(showsRelativeTime ? record.relativeTimeLabel : record.date.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 8)
            ResultBadge(record: record)
        }
        .padding(12)
        .contentShape(.rect)
    }
}

extension CheckRecord {
    var displayFileName: String {
        let stamp = date.formatted(.dateTime.hour().minute())
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: " ", with: "_")
        switch source {
        case .shortcut: return "Screenshot_\(stamp).jpg"
        case .share: return "Shared_\(stamp).jpg"
        case .library: return "Photo_\(stamp).jpg"
        }
    }

    var relativeTimeLabel: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    var resultHeadline: String {
        switch verdict {
        case .real: "Likely human"
        case .ai, .deepfake: "Likely AI-generated"
        case .unclear: "Uncertain"
        }
    }
}

/// One live permission row: icon, title, reason, status and a Fix button.
struct PermissionRowView: View {
    let row: PermissionRow
    let onFix: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: row.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(row.status == .on ? Palette.text : row.status.color)
                .frame(width: 36, height: 36)
                .background(Palette.surfaceElevated, in: .rect(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Text(row.detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            if let fix = row.fixTitle {
                Button(fix, action: onFix)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(row.status == .off ? Palette.text : Palette.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(row.status == .off ? Palette.accent : Palette.surfaceElevated, in: .capsule)
                    .buttonStyle(PressableStyle())
            }
            Image(systemName: row.status.symbol)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(row.status.color)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 22)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// Green/red/amber verdict pill.
struct VerdictTag: View {
    let verdict: Verdict
    var percent: Int = 100

    var body: some View {
        ResultBadge(verdict: verdict, percent: percent)
    }
}

/// Result badge matching the redesign mockups.
struct ResultBadge: View {
    let verdict: Verdict
    var percent: Int = 100
    var compact: Bool = false

    init(verdict: Verdict, percent: Int = 100, compact: Bool = false) {
        self.verdict = verdict
        self.percent = percent
        self.compact = compact
    }

    init(record: CheckRecord, compact: Bool = false) {
        self.verdict = record.verdict
        // Badges label "% AI", so use AI likelihood — not shownPercent (which is human share for .real).
        self.percent = record.aiLikelihoodPercent
        self.compact = compact
    }

    var body: some View {
        switch verdict {
        case .ai, .deepfake:
            Text("\(percent)% AI")
                .font(.system(size: 13, weight: .heavy).monospacedDigit())
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Palette.alarm, in: .capsule)
        case .real:
            VStack(spacing: 0) {
                Text("\(percent)% AI")
                    .font(.system(size: 13, weight: .heavy).monospacedDigit())
                if !compact {
                    Text("Human")
                        .font(.system(size: 10, weight: .semibold))
                }
            }
            .foregroundStyle(Palette.signal)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(Capsule().strokeBorder(Palette.signal.opacity(0.7), lineWidth: 1.5))
        case .unclear:
            Text("\(percent)% Uncertain")
                .font(.system(size: 12, weight: .heavy).monospacedDigit())
                .foregroundStyle(Palette.caution)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .overlay(Capsule().strokeBorder(Palette.caution.opacity(0.75), lineWidth: 1.5))
        }
    }
}

/// Soft status pill used in headers.
struct StatusPill: View {
    let title: String
    var color: Color = Palette.signal

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Palette.surfaceRaised, in: .capsule)
        .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
    }
}
