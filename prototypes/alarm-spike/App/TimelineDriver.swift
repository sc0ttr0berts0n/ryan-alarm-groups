import ActivityKit
import Foundation

/// Starts, updates or restarts the timeline Live Activity. Called from the alarm
/// intents, so it has to work with the app in the background or freshly launched.
@MainActor
enum TimelineDriver {
    struct Plan: Codable {
        var start: Date
        var end: Date
        var ticks: [Date]
    }

    static let snoozeSeconds: TimeInterval = 60

    static var plan: Plan? {
        get {
            UserDefaults.standard.data(forKey: "timelinePlan").flatMap { try? JSONDecoder().decode(Plan.self, from: $0) }
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "timelinePlan")
        }
    }

    static var restartOnEachEvent: Bool {
        UserDefaults.standard.bool(forKey: "restartOnStop")
    }

    static var activityCount: Int {
        Activity<TimelineAttributes>.activities.count
    }

    static func alarmEvent(_ action: String) async {
        let log = SpikeLog.shared
        guard let plan else {
            log.note("  timeline: no plan stored")
            return
        }
        let count = UserDefaults.standard.integer(forKey: "timelineUpdates") + 1
        UserDefaults.standard.set(count, forKey: "timelineUpdates")

        var next = plan.ticks.first { $0 > .now }
        if action == "snooze" {
            let snoozeEnd = Date.now.addingTimeInterval(snoozeSeconds)
            next = min(next ?? snoozeEnd, snoozeEnd)
        }
        let state = TimelineAttributes.ContentState(
            nextAlarm: next,
            lastEvent: "\(action) at \(Date.now.formatted(date: .omitted, time: .standard))",
            updateCount: count
        )
        let content = ActivityContent(state: state, staleDate: nil)
        let existing = Activity<TimelineAttributes>.activities

        if let activity = existing.first, !restartOnEachEvent {
            await activity.update(content)
            log.note("  timeline: updated activity (#\(count))")
            return
        }
        for activity in existing {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        if !existing.isEmpty {
            log.note("  timeline: ended \(existing.count) activity")
        }
        do {
            _ = try Activity.request(
                attributes: TimelineAttributes(start: plan.start, end: plan.end, ticks: plan.ticks),
                content: content,
                pushType: nil
            )
            log.note("  timeline: started activity (#\(count))")
        } catch {
            log.note("  timeline: start FAILED: \(error) (activities enabled: \(ActivityAuthorizationInfo().areActivitiesEnabled))")
        }
    }

    static func endAll() async {
        for activity in Activity<TimelineAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        SpikeLog.shared.note("Ended timeline activities")
    }
}
