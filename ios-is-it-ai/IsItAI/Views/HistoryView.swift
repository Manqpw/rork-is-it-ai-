import SwiftUI

enum HistoryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case ai = "AI"
    case human = "Human"
    case text = "Text"

    var id: String { rawValue }

    func matches(_ record: CheckRecord) -> Bool {
        switch self {
        case .all: true
        case .ai: record.verdict.isFake
        case .human: record.verdict == .real
        case .text: false
        }
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var filter: HistoryFilter = .all

    private var sections: [(day: Date, records: [CheckRecord])] {
        let calendar = Calendar.current
        let filtered = model.records.filter { filter.matches($0) }
        let grouped = Dictionary(grouping: filtered) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    private var weekStats: (scans: Int, ai: Int, human: Int) {
        let calendar = Calendar.current
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let week = model.records.filter { $0.date >= weekAgo && $0.verdict != .unclear }
        return (week.count, week.filter(\.verdict.isFake).count, week.filter { $0.verdict == .real }.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 18, pinnedViews: []) {
                    summaryCard
                    filterBar

                    if sections.isEmpty {
                        emptyState
                    }

                    ForEach(sections, id: \.day) { section in
                        VStack(spacing: 10) {
                            SectionLabel(text: dayTitle(section.day))
                            VStack(spacing: 0) {
                                ForEach(section.records) { record in
                                    NavigationLink(value: record) {
                                        RecordRow(record: record)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                            model.delete(record)
                                        }
                                    }
                                    if record.id != section.records.last?.id {
                                        Divider().overlay(Palette.hairline).padding(.leading, 78)
                                    }
                                }
                            }
                            .glassCard(cornerRadius: 22)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
                .animation(.snappy, value: filter)
            }
            .scrollIndicators(.hidden)
            .background(ScanlineBackground(tint: Palette.accent))
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(for: CheckRecord.self) { record in
                CheckDetailView(record: record)
            }
        }
    }

    private var summaryCard: some View {
        let stats = weekStats
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("This week")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                Text("\(stats.scans) scans")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle().fill(Palette.hairline).frame(width: 1, height: 36)

            Text("\(stats.ai) AI")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Palette.alarm)
                .frame(maxWidth: .infinity)

            Rectangle().fill(Palette.hairline).frame(width: 1, height: 36)

            Text("\(stats.human) Human")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Palette.signal)
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .glassCard(cornerRadius: 22)
    }

    private var filterBar: some View {
        HStack(spacing: 4) {
            ForEach(HistoryFilter.allCases) { item in
                Button {
                    withAnimation(.snappy) { filter = item }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(filter == item ? Palette.text : Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 36)
                        .background {
                            if filter == item {
                                Capsule().fill(
                                    LinearGradient(colors: [Palette.accentSoft, Palette.accent], startPoint: .leading, endPoint: .trailing)
                                )
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Palette.surfaceRaised, in: .capsule)
        .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 1))
        .sensoryFeedback(.selection, trigger: filter)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            filter == .all ? "No scans yet" : "Nothing here",
            systemImage: "clock.arrow.circlepath",
            description: Text(filter == .all ? "Your verdicts will show up here." : filter == .text ? "Text checks are not available yet." : "No \(filter.rawValue) verdicts yet.")
        )
        .padding(.top, 40)
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month().day())
    }
}
