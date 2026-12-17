import SwiftUI

struct CheckDetailView: View {
    let record: CheckRecord
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var fullImage: UIImage?
    /// History shows what was actually checked — the cropped area. Tap to see the full screenshot instead.
    @State private var showCrop: Bool = true
    @State private var showScoreInfo: Bool = false
    @State private var outlineDrawn: Bool = false
    @State private var gaugeProgress: Double = 0
    @State private var confirmDelete: Bool = false
    @State private var scanLine: CGFloat = 0.18

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                screenshot
                gauge
                whyWeThinkSo
                if model.realPercentages {
                    scoreFootnote
                }
                actions
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(ScanlineBackground(tint: record.verdict.color))
        .navigationTitle("Verdict")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .onAppear {
            image = model.image(for: record)
            fullImage = model.fullImage(for: record)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75).delay(0.25)) { outlineDrawn = true }
            withAnimation(.easeOut(duration: 1.05).delay(0.12)) {
                // Gauge runs Human (0) → AI (1); always use AI likelihood, not shownPercent.
                gaugeProgress = Double(record.aiLikelihoodPercent) / 100
            }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                scanLine = 0.72
            }
        }
        .sensoryFeedback(trigger: gaugeProgress) { _, value in
            value > 0.05 ? (record.verdict.isFake ? .impact(weight: .heavy) : .impact(weight: .light)) : nil
        }
        .confirmationDialog("Delete this check?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                model.delete(record)
                dismiss()
            }
        }
    }

    private var screenshot: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let fullImage, let crop = record.crop, crop.isCropped {
                    outlined(fullImage, crop: crop)
                } else if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 24, style: .continuous))
                } else {
                    Palette.surface
                        .frame(height: 320)
                        .clipShape(.rect(cornerRadius: 24, style: .continuous))
                }
            }
            .frame(maxHeight: 420)
            .frame(maxWidth: .infinity)
            .overlay {
                GeometryReader { geo in
                    let y = geo.size.height * scanLine
                    LinearGradient(
                        colors: [.clear, Palette.accent.opacity(0.95), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(height: 2)
                    .shadow(color: Palette.accent.opacity(0.85), radius: 8)
                    .offset(y: y)
                    .allowsHitTesting(false)

                    ForEach(Array(heatSpots.enumerated()), id: \.offset) { _, spot in
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [Palette.accent.opacity(0.55), Palette.accent.opacity(0)],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: 28
                                )
                            )
                            .frame(width: 56, height: 56)
                            .position(x: geo.size.width * spot.x, y: geo.size.height * spot.y)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
            }

            Text(record.displayFileName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.black.opacity(0.45), in: .capsule)
                .padding(12)
        }
        .padding(.top, 4)
    }

    /// Deterministic soft hotspots so the scan overlay feels intentional.
    private var heatSpots: [(x: CGFloat, y: CGFloat)] {
        let seed = abs(record.id.hashValue)
        let pairs: [(CGFloat, CGFloat)] = [
            (0.32 + CGFloat(seed % 17) / 100, 0.34),
            (0.58 + CGFloat((seed / 3) % 13) / 100, 0.28),
            (0.46, 0.52 + CGFloat((seed / 7) % 11) / 100)
        ]
        return pairs
    }

    /// The cropped area first; tap for the full screenshot, dimmed, with the checked area bracketed in the verdict colour.
    private func outlined(_ full: UIImage, crop: CropInfo) -> some View {
        let color = record.verdict.color
        return ZStack(alignment: .bottomTrailing) {
            Group {
                if showCrop, let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .overlay(alignment: .bottomTrailing) {
                            MiniOverview(full: full, crop: crop, color: color)
                                .padding(10)
                                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        }
                } else {
                    Image(uiImage: full)
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            GeometryReader { geo in
                                let rect = CGRect(
                                    x: crop.x * geo.size.width, y: crop.y * geo.size.height,
                                    width: crop.width * geo.size.width, height: crop.height * geo.size.height
                                )
                                Path { path in
                                    path.addRect(CGRect(origin: .zero, size: geo.size))
                                    path.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
                                }
                                .fill(Color.black.opacity(outlineDrawn ? 0.62 : 0), style: FillStyle(eoFill: true))
                                CornerBrackets(rect: rect.insetBy(dx: outlineDrawn ? 0 : -14, dy: outlineDrawn ? 0 : -14))
                                    .stroke(color, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                                    .shadow(color: color.opacity(0.7), radius: 8)
                                    .opacity(outlineDrawn ? 1 : 0)
                            }
                        }
                        .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 24, style: .continuous))

            HStack(spacing: 6) {
                Image(systemName: showCrop ? "rectangle.dashed" : crop.method.symbol)
                Text(showCrop ? "Sent to the detector" : crop.method.tag)
            }
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: .capsule)
            .padding(12)
            .contentTransition(.opacity)
        }
        .contentShape(.rect)
        .onTapGesture {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showCrop.toggle() }
        }
        .sensoryFeedback(.selection, trigger: showCrop)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(showCrop ? "Checked image. Tap to show the full screenshot." : "Full screenshot with the checked area outlined. Tap to show only the checked image.")
    }

    private var gauge: some View {
        VStack(spacing: 10) {
            VerdictGauge(progress: gaugeProgress, percent: Int((gaugeProgress * 100).rounded()), headline: record.resultHeadline)
                .frame(height: 168)
                .padding(.horizontal, 8)

            if let tool = record.likelyTool {
                Label("Likely \(tool)", systemImage: "wand.and.stars")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
            }
        }
    }

    private var whyWeThinkSo: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "Why we think so")
            VStack(spacing: 14) {
                ForEach(record.analysisMarkers) { marker in
                    AnalysisMarkerRow(marker: marker)
                }
            }
            .padding(16)
            .glassCard(cornerRadius: 22)
        }
    }

    @ViewBuilder
    private var scoreFootnote: some View {
        Button {
            withAnimation(.snappy) { showScoreInfo.toggle() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: showScoreInfo ? "info.circle.fill" : "info.circle")
                Text(showScoreInfo ? "Hide score notes" : "What's this score?")
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        if showScoreInfo {
            Text("The detector's raw estimate for this image, not a certainty. Detection scores can be off by about ±10 points either way, so read it as a strong signal — not proof.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            ShareLink(item: shareText) {
                Label("Share Result", systemImage: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Palette.surfaceRaised, in: .capsule)
                    .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
            }
            .buttonStyle(PressableStyle())

            Button {
                dismiss()
            } label: {
                Label("Scan Another", systemImage: "viewfinder")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.text)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(
                        LinearGradient(colors: [Palette.accentSoft, Palette.accent], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .capsule
                    )
            }
            .buttonStyle(PressableStyle())
        }
        .contextMenu {
            Button("Delete", systemImage: "trash", role: .destructive) {
                confirmDelete = true
            }
        }
    }

    private var shareText: String {
        var text = "\(record.aiLikelihoodPercent)% AI — \(record.resultHeadline)"
        if let tool = record.likelyTool { text += " (likely \(tool))" }
        return text + ". Checked with Is it AI?"
    }
}

/// Semi-circular Human → AI gauge matching the Verdict mockup.
private struct VerdictGauge: View {
    let progress: Double
    let percent: Int
    let headline: String

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let radius = min(width * 0.48, height * 0.92)
            let center = CGPoint(x: width / 2, y: height * 0.92)

            ZStack {
                GaugeArc(progress: 1)
                    .stroke(Palette.surfaceElevated, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)

                GaugeArc(progress: 1)
                    .stroke(
                        AngularGradient(
                            colors: [Palette.signal, Palette.caution, Palette.alarm],
                            center: .center,
                            startAngle: .degrees(180),
                            endAngle: .degrees(360)
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)

                let angle = Angle.degrees(180 + 180 * max(0, min(progress, 1)))
                let pin = CGPoint(
                    x: center.x + cos(angle.radians) * radius,
                    y: center.y + sin(angle.radians) * radius
                )
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
                    Circle()
                        .fill(progress >= 0.55 ? Palette.alarm : progress <= 0.35 ? Palette.signal : Palette.caution)
                        .frame(width: 12, height: 12)
                }
                .position(pin)

                VStack(spacing: 4) {
                    Text("\(percent)%")
                        .font(.system(size: 52, weight: .black).monospacedDigit())
                        .foregroundStyle(progress >= 0.55 ? Palette.alarm : progress <= 0.35 ? Palette.signal : Palette.text)
                        .contentTransition(.numericText(value: Double(percent)))
                    Text(headline)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
                .position(x: width / 2, y: height * 0.62)

                Text("Human")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .position(x: center.x - radius + 8, y: center.y + 16)
                Text("AI")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                    .position(x: center.x + radius - 4, y: center.y + 16)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent) percent. \(headline)")
    }
}

private struct GaugeArc: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(180),
            endAngle: .degrees(180 + 180 * max(0, min(progress, 1))),
            clockwise: false
        )
        return path
    }
}

private struct AnalysisMarkerRow: View {
    let marker: AnalysisMarker

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(marker.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(marker.strength.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(marker.strength.color)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.surfaceElevated)
                    Capsule()
                        .fill(marker.strength.color)
                        .frame(width: max(8, geo.size.width * marker.strength.fill))
                }
            }
            .frame(height: 6)
        }
    }
}

/// One row in the Verdict "why" breakdown.
struct AnalysisMarker: Identifiable {
    enum Strength {
        case strong, medium, light

        var title: String {
            switch self {
            case .strong: "Strong"
            case .medium: "Medium"
            case .light: "Light"
            }
        }

        var color: Color {
            switch self {
            case .strong: Palette.alarm
            case .medium: Palette.caution
            case .light: Palette.textSecondary
            }
        }

        var fill: CGFloat {
            switch self {
            case .strong: 0.92
            case .medium: 0.58
            case .light: 0.28
            }
        }

        static func from(score: Double) -> Strength {
            if score >= 0.72 { return .strong }
            if score >= 0.4 { return .medium }
            return .light
        }
    }

    var id: String { title }
    let title: String
    let strength: Strength
}

extension CheckRecord {
    /// Score-backed markers for the Verdict breakdown — only claims Hive actually returns.
    var analysisMarkers: [AnalysisMarker] {
        var markers = [
            AnalysisMarker(title: "AI-generation score", strength: .from(score: aiScore)),
            AnalysisMarker(title: "Deepfake score", strength: .from(score: deepfakeScore))
        ]
        switch source {
        case .shortcut:
            markers.append(AnalysisMarker(title: "Checked via screenshot", strength: .medium))
        case .share:
            markers.append(AnalysisMarker(title: "Checked via share sheet", strength: .medium))
        case .library:
            markers.append(AnalysisMarker(title: "Checked from photo library", strength: .light))
        }
        if let tool = likelyTool {
            markers.append(AnalysisMarker(title: "Likely \(tool)", strength: .from(score: max(aiScore, deepfakeScore))))
        } else if samples ?? 1 >= 2 {
            markers.append(AnalysisMarker(title: "Averaged 2 screenshots", strength: .medium))
        }
        return markers
    }
}

/// Small picture-in-picture of the full screenshot with the checked area bracketed, shown over the crop.
private struct MiniOverview: View {
    let full: UIImage
    let crop: CropInfo
    let color: Color

    var body: some View {
        Image(uiImage: full)
            .resizable()
            .scaledToFit()
            .frame(width: 76)
            .overlay {
                GeometryReader { geo in
                    let rect = CGRect(
                        x: crop.x * geo.size.width, y: crop.y * geo.size.height,
                        width: crop.width * geo.size.width, height: crop.height * geo.size.height
                    )
                    CornerBrackets(rect: rect)
                        .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .shadow(color: color.opacity(0.7), radius: 2)
                }
            }
            .clipShape(.rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
            .accessibilityLabel("Full screenshot with the checked area outlined. Tap to show it.")
    }
}

/// Four rounded L-shaped corners around a rect, in place of a plain box.
private struct CornerBrackets: Shape {
    var rect: CGRect

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(rect.origin.x, rect.origin.y), AnimatablePair(rect.size.width, rect.size.height)) }
        set { rect = CGRect(x: newValue.first.first, y: newValue.first.second, width: newValue.second.first, height: newValue.second.second) }
    }

    func path(in _: CGRect) -> Path {
        let arm = max(10, min(28, min(rect.width, rect.height) * 0.22))
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        path.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        path.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        return path
    }
}
