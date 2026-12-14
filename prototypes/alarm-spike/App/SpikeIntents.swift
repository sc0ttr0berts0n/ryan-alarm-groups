import AlarmKit
import AppIntents
import UIKit

/// Runs when a spike alarm is stopped. Logs that it ran (and in what app state),
/// then drives the timeline Live Activity if the alarm belongs to that experiment.
struct SpikeStopIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop spike alarm"

    @Parameter(title: "Alarm ID") var alarmID: String
    @Parameter(title: "Experiment") var experiment: String

    init() {
        alarmID = ""
        experiment = ""
    }

    init(alarmID: String, experiment: String) {
        self.alarmID = alarmID
        self.experiment = experiment
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await SpikeIntentHandler.handle(action: "stop", alarmID: alarmID, experiment: experiment)
        return .result()
    }
}

/// Runs when a spike alarm is snoozed.
struct SpikeSnoozeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Snooze spike alarm"

    @Parameter(title: "Alarm ID") var alarmID: String
    @Parameter(title: "Experiment") var experiment: String

    init() {
        alarmID = ""
        experiment = ""
    }

    init(alarmID: String, experiment: String) {
        self.alarmID = alarmID
        self.experiment = experiment
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await SpikeIntentHandler.handle(action: "snooze", alarmID: alarmID, experiment: experiment)
        return .result()
    }
}

@MainActor
enum SpikeIntentHandler {
    static func handle(action: String, alarmID: String, experiment: String) async {
        let appState = switch UIApplication.shared.applicationState {
        case .active: "foreground"
        case .inactive: "inactive"
        case .background: "background"
        @unknown default: "unknown"
        }
        let locked = UIApplication.shared.isProtectedDataAvailable ? "unlocked" : "locked"
        let log = SpikeLog.shared
        log.note("INTENT \(action) ran for \(alarmID.prefix(4)) [\(experiment)], app \(appState), phone \(locked)")

        // Does the app need to act on the alarm itself, or has the system already done it?
        if let id = UUID(uuidString: alarmID) {
            do {
                if action == "stop" {
                    try AlarmManager.shared.stop(id: id)
                } else {
                    try AlarmManager.shared.countdown(id: id)
                }
                log.note("  own \(action) call succeeded")
            } catch {
                log.note("  own \(action) call threw: \(error)")
            }
        }

        if experiment == "timeline" {
            await TimelineDriver.alarmEvent(action)
        }
    }
}
