import AlarmKit
import SwiftUI

/// Schedules the throwaway test alarms and logs every alarm state change the system reports.
@MainActor
@Observable
final class SpikeModel {
    private(set) var authorization = "unknown"
    private(set) var alarms: [Alarm] = []
    private(set) var busy: String?

    private var lastStates: [Alarm.ID: Alarm.State] = [:]
    private var started = false
    private var quietUntil = Date.distantPast
    private let manager = AlarmManager.shared
    private let log = SpikeLog.shared

    func start() async {
        guard !started else { return }
        started = true
        authorization = describe(manager.authorizationState)
        refresh()
        Task { for await state in manager.authorizationUpdates { authorization = describe(state) } }
        Task { for await update in manager.alarmUpdates { apply(update) } }
    }

    func requestPermission() async {
        do {
            authorization = describe(try await manager.requestAuthorization())
            log.note("Permission: \(authorization)")
        } catch {
            log.note("Permission request failed: \(error)")
        }
    }

    // MARK: 1. Wrist stop and snooze (issue 10)

    /// One fixed-date alarm with a snooze button and no app intents: pure system behaviour.
    func scheduleWristTest(inSeconds delay: TimeInterval) async {
        await schedule(title: "Wrist test", experiment: "wrist", at: Date.now.addingTimeInterval(delay),
                       snooze: true, intents: false, tint: .orange)
        refresh()
    }

    // MARK: 2. Pending alarm cap and horizon (issue 11)

    /// Books one "canary" alarm 2 minutes out, then dated alarms a month ahead, one a minute,
    /// until the system refuses or the safety stop is reached.
    func fillToLimit(safetyStop: Int = 2000) async {
        busy = "Filling…"
        defer { busy = nil }
        let before = ((try? manager.alarms) ?? []).count
        log.note("FILL started with \(before) already pending")
        let canary = await schedule(title: "Canary", experiment: "cap", at: Date.now.addingTimeInterval(120),
                                    snooze: false, intents: true, tint: .green)
        var accepted = canary ? 1 : 0
        let base = Date.now.addingTimeInterval(30 * 24 * 3600)
        var failure: String?
        let began = Date.now
        while accepted < safetyStop {
            let date = base.addingTimeInterval(Double(accepted) * 60)
            do {
                let id = UUID()
                _ = try await manager.schedule(id: id, configuration: configuration(
                    id: id, title: "Cap test", experiment: "cap", at: date, snooze: false, intents: true, tint: .gray))
                accepted += 1
                if accepted % 25 == 0 { busy = "Filling… \(accepted)" }
            } catch {
                failure = "\(error)"
                break
            }
        }
        let seconds = Int(Date.now.timeIntervalSince(began))
        if let failure {
            log.note("FILL refused after \(accepted) accepted (\(before) were pending before), \(seconds)s: \(failure)")
        } else {
            log.note("FILL reached the safety stop: \(accepted) accepted with no refusal, \(seconds)s")
        }
        let pending = ((try? manager.alarms) ?? []).count
        log.note("FILL system now lists \(pending) pending alarms")
        refresh()
    }

    /// One alarm each at 1 month, 3 months, 6 months, 1 year and 2 years ahead.
    func scheduleFarFuture() async {
        let day: TimeInterval = 24 * 3600
        for (name, days) in [("1 month", 30.0), ("3 months", 91), ("6 months", 182), ("1 year", 365), ("2 years", 730)] {
            let ok = await schedule(title: "Far future", experiment: "horizon", at: Date.now.addingTimeInterval(days * day),
                                    snooze: false, intents: true, tint: .gray, quiet: true)
            log.note("HORIZON \(name) ahead: \(ok ? "accepted" : "REFUSED")")
        }
        refresh()
    }

    // MARK: 3. Live Activity driven by alarm stops (issue 14)

    /// Three alarms 1, 3 and 5 minutes from now on a 7-minute "day". The timeline
    /// Live Activity is not started here: the first stop or snooze has to start it.
    func scheduleRiggedDay() async {
        await TimelineDriver.endAll()
        let start = Date.now
        let ticks = [60.0, 180, 300].map { start.addingTimeInterval($0) }
        TimelineDriver.plan = .init(start: start, end: start.addingTimeInterval(420), ticks: ticks)
        UserDefaults.standard.set(0, forKey: "timelineUpdates")
        for (index, date) in ticks.enumerated() {
            await schedule(title: "Timeline \(index + 1) of 3", experiment: "timeline", at: date,
                           snooze: true, intents: true, tint: .blue)
        }
        refresh()
    }

    // MARK: 4. Two alarms in the same minute (issue 15)

    /// Two alarms for the exact same instant: the next whole minute at least 45 seconds away.
    func scheduleSameMinute() async {
        let calendar = Calendar.current
        let earliest = Date.now.addingTimeInterval(45)
        let date = calendar.nextDate(after: earliest, matching: DateComponents(second: 0), matchingPolicy: .nextTime) ?? earliest
        await schedule(title: "Same minute A", experiment: "pair-A", at: date, snooze: true, intents: true, tint: .red)
        await schedule(title: "Same minute B", experiment: "pair-B", at: date, snooze: true, intents: true, tint: .purple)
        refresh()
    }

    // MARK: Shared

    func cancelAll() async {
        busy = "Cancelling…"
        defer { busy = nil }
        let all = (try? manager.alarms) ?? []
        for alarm in all {
            try? manager.cancel(id: alarm.id)
        }
        log.note("Cancelled \(all.count) alarms")
        // The system reports a bulk cancel in many small updates; keep them out of the log.
        if all.count > 5 { quietUntil = Date.now.addingTimeInterval(30) }
        refresh()
    }

    func refresh() {
        apply((try? manager.alarms) ?? [])
    }

    @discardableResult
    private func schedule(title: String, experiment: String, at date: Date, snooze: Bool, intents: Bool,
                          tint: Color, quiet: Bool = false) async -> Bool {
        let id = UUID()
        do {
            _ = try await manager.schedule(id: id, configuration: configuration(
                id: id, title: title, experiment: experiment, at: date, snooze: snooze, intents: intents, tint: tint))
            if !quiet {
                log.note("Scheduled \(short(id)) \"\(title)\" for \(date.formatted(date: .omitted, time: .standard))")
            }
            return true
        } catch {
            log.note("Schedule of \"\(title)\" failed: \(error)")
            return false
        }
    }

    private func configuration(id: UUID, title: String, experiment: String, at date: Date, snooze: Bool,
                               intents: Bool, tint: Color) -> AlarmManager.AlarmConfiguration<SpikeMetadata> {
        let alert = snooze
            ? AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title),
                secondaryButton: AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz"),
                secondaryButtonBehavior: .countdown)
            : AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title))
        let attributes = AlarmAttributes<SpikeMetadata>(
            presentation: AlarmPresentation(alert: alert, countdown: snooze ? .init(title: "Snoozed") : nil),
            metadata: SpikeMetadata(experiment: experiment),
            tintColor: tint
        )
        return AlarmManager.AlarmConfiguration<SpikeMetadata>(
            countdownDuration: snooze ? .init(preAlert: nil, postAlert: TimelineDriver.snoozeSeconds) : nil,
            schedule: .fixed(date),
            attributes: attributes,
            stopIntent: intents ? SpikeStopIntent(alarmID: id.uuidString, experiment: experiment) : nil,
            secondaryIntent: intents && snooze ? SpikeSnoozeIntent(alarmID: id.uuidString, experiment: experiment) : nil
        )
    }

    private func apply(_ update: [Alarm]) {
        var changes: [String] = []
        for alarm in update where lastStates[alarm.id] != alarm.state && alarm.state != .scheduled {
            changes.append("\(short(alarm.id)) is now \(describe(alarm.state))")
        }
        let current = Set(update.map(\.id))
        for id in lastStates.keys where !current.contains(id) {
            changes.append("\(short(id)) is gone (stopped or cancelled)")
        }
        if Date.now < quietUntil {
            changes.removeAll { $0.hasSuffix("cancelled)") }
        }
        if changes.count > 5 {
            log.note("\(changes.count) alarms changed state or went away")
        } else {
            changes.forEach(log.note)
        }
        lastStates = Dictionary(update.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        alarms = update
    }

    func short(_ id: Alarm.ID) -> String { String(id.uuidString.prefix(4)) }

    func describe(_ state: Alarm.State) -> String {
        switch state {
        case .scheduled: "scheduled"
        case .countdown: "counting down (snoozed)"
        case .paused: "paused"
        case .alerting: "ALERTING"
        @unknown default: "unknown"
        }
    }

    private func describe(_ state: AlarmManager.AuthorizationState) -> String {
        switch state {
        case .notDetermined: "not asked yet"
        case .authorized: "allowed"
        case .denied: "denied"
        @unknown default: "unknown"
        }
    }
}
