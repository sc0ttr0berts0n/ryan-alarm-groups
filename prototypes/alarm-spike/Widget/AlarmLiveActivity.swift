import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

@main
struct SpikeWidgetBundle: WidgetBundle {
    var body: some Widget {
        AlarmLiveActivity()
        TimelineLiveActivity()
    }
}

/// The Live Activity the system needs for a snoozed (counting down) alarm.
/// Deliberately plain: the spike only needs it to exist.
struct AlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<SpikeMetadata>.self) { context in
            HStack {
                Image(systemName: "alarm.fill")
                Text(context.attributes.metadata?.experiment ?? "alarm")
                Spacer()
                StatusText(mode: context.state.mode)
                    .font(.title2.monospacedDigit())
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "alarm.fill")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StatusText(mode: context.state.mode).monospacedDigit()
                }
            } compactLeading: {
                Image(systemName: "alarm.fill")
            } compactTrailing: {
                StatusText(mode: context.state.mode)
                    .monospacedDigit()
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "alarm.fill")
            }
        }
    }
}

private struct StatusText: View {
    let mode: AlarmPresentationState.Mode

    var body: some View {
        switch mode {
        case .countdown(let countdown):
            Text(timerInterval: Date.now...max(Date.now, countdown.fireDate), countsDown: true)
                .multilineTextAlignment(.trailing)
        case .paused:
            Text("Paused")
        case .alert:
            Text("Ringing")
        @unknown default:
            Text("?")
        }
    }
}

/// Experiment 3: a fixed bar across the rigged day. The fill is a system timer
/// progress view (moves with no updates); the ticks are drawn over it.
struct TimelineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimelineAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(context.state.nextAlarm == nil ? "No more alarms" : "Next alarm in")
                    Spacer()
                    NextAlarmText(next: context.state.nextAlarm)
                        .font(.title2.monospacedDigit())
                }
                TimelineBar(attributes: context.attributes)
                Text("#\(context.state.updateCount)  \(context.state.lastEvent)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "calendar.day.timeline.left")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    NextAlarmText(next: context.state.nextAlarm).monospacedDigit()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    TimelineBar(attributes: context.attributes)
                }
            } compactLeading: {
                Image(systemName: "calendar.day.timeline.left")
            } compactTrailing: {
                NextAlarmText(next: context.state.nextAlarm)
                    .monospacedDigit()
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "calendar.day.timeline.left")
            }
        }
    }
}

private struct NextAlarmText: View {
    let next: Date?

    var body: some View {
        if let next, next > .now {
            Text(timerInterval: Date.now...next, countsDown: true)
                .multilineTextAlignment(.trailing)
        } else {
            Text("--:--")
        }
    }
}

private struct TimelineBar: View {
    let attributes: TimelineAttributes

    var body: some View {
        ProgressView(timerInterval: attributes.start...attributes.end, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(.orange)
        .frame(height: 16)
        .overlay {
            GeometryReader { geometry in
                let span = attributes.end.timeIntervalSince(attributes.start)
                ForEach(attributes.ticks, id: \.self) { tick in
                    Capsule()
                        .fill(.blue)
                        .frame(width: 3, height: 16)
                        .position(
                            x: geometry.size.width * tick.timeIntervalSince(attributes.start) / span,
                            y: geometry.size.height / 2
                        )
                }
            }
        }
    }
}
