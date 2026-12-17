import ActivityKit
import SwiftUI
import WidgetKit

/// Dynamic Island + Lock Screen presentation of a check, drawn in the style chosen in Advanced Settings.
struct CheckLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CheckActivityAttributes.self) { context in
            IslandLockScreenView(
                state: context.state,
                style: context.state.presentedStyle(or: context.attributes.style),
                startedAt: context.state.displayStartedAt(or: context.attributes.startedAt)
            )
                .activityBackgroundTint(Palette.canvas)
                .activitySystemActionForegroundColor(Palette.text)
        } dynamicIsland: { context in
            let state = context.state
            let style = state.presentedStyle(or: context.attributes.style)
            let start = state.displayStartedAt(or: context.attributes.startedAt)
            let display = IslandDisplay(state: state, style: style)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading, priority: 0.4) {
                    IslandRegionView(region: .leading, state: state, style: style, startedAt: start)
                }
                DynamicIslandExpandedRegion(.trailing, priority: 0.4) {
                    IslandRegionView(region: .trailing, state: state, style: style, startedAt: start)
                }
                DynamicIslandExpandedRegion(.center, priority: 0.8) {
                    IslandRegionView(region: .center, state: state, style: style, startedAt: start)
                }
                DynamicIslandExpandedRegion(.bottom, priority: 1) {
                    IslandRegionView(region: .bottom, state: state, style: style, startedAt: start)
                }
            } compactLeading: {
                IslandRegionView(region: .compactLeading, state: state, style: style, startedAt: start)
            } compactTrailing: {
                IslandRegionView(region: .compactTrailing, state: state, style: style, startedAt: start)
            } minimal: {
                IslandRegionView(region: .minimal, state: state, style: style, startedAt: start)
            }
            .keylineTint(display.isChecking ? Palette.text : display.color)
        }
    }
}
