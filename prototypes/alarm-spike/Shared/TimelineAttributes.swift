import ActivityKit
import Foundation

/// The app's own Live Activity for experiment 3: a fixed bar across a rigged "day"
/// with a tick per alarm, driven only by alarm stop and snooze intents.
struct TimelineAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var nextAlarm: Date?
        var lastEvent: String
        var updateCount: Int
    }

    var start: Date
    var end: Date
    var ticks: [Date]
}
