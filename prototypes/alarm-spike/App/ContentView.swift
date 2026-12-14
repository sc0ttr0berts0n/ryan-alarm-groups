import AlarmKit
import SwiftUI

struct ContentView: View {
    let model: SpikeModel
    private let log = SpikeLog.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("restartOnStop") private var restartOnStop = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section("Alarm permission") {
                    LabeledContent("Status", value: model.authorization)
                    Button("Ask for permission") { Task { await model.requestPermission() } }
                }

                Section {
                    Button("Alarm in 1 minute") { Task { await model.scheduleWristTest(inSeconds: 60) } }
                    Button("Alarm in 3 minutes") { Task { await model.scheduleWristTest(inSeconds: 180) } }
                } header: {
                    Text("1. Wrist stop and snooze")
                } footer: {
                    Text("One alarm with Snooze (rings again after 1 minute), no app code attached.")
                }

                Section {
                    Button("Fill until refused") { Task { await model.fillToLimit() } }
                    Button("Book far-future alarms") { Task { await model.scheduleFarFuture() } }
                } header: {
                    Text("2. Alarm cap and horizon")
                } footer: {
                    Text("Fill books a canary alarm 2 minutes out, then alarms a month ahead until the system refuses (safety stop at 2000). Cancel all alarms afterwards.")
                }

                Section {
                    Button("Rigged day: 3 alarms") { Task { await model.scheduleRiggedDay() } }
                    Toggle("Restart the activity on each stop", isOn: $restartOnStop)
                    Button("End timeline activity") { Task { await TimelineDriver.endAll() } }
                } header: {
                    Text("3. Live Activity from alarm stops")
                } footer: {
                    Text("Alarms at +1, +3 and +5 minutes on a 7-minute bar. The timeline should appear when the first alarm is stopped or snoozed.")
                }

                Section {
                    Button("Two alarms, same minute") { Task { await model.scheduleSameMinute() } }
                } header: {
                    Text("4. Same-minute alarms")
                } footer: {
                    Text("\"Same minute A\" and \"Same minute B\" at the next whole minute, both with Snooze.")
                }

                Section("Pending alarms: \(model.alarms.count)") {
                    if let busy = model.busy {
                        Label(busy, systemImage: "hourglass")
                    }
                    ForEach(model.alarms.prefix(8)) { alarm in
                        LabeledContent(model.short(alarm.id), value: model.describe(alarm.state))
                    }
                    if model.alarms.count > 8 {
                        Text("and \(model.alarms.count - 8) more").foregroundStyle(.secondary)
                    }
                    Button("Cancel all alarms", role: .destructive) { Task { await model.cancelAll() } }
                }

                Section("Log (newest first)") {
                    Button(copied ? "Copied" : "Copy log") {
                        UIPasteboard.general.string = log.lines.reversed().joined(separator: "\n")
                        copied = true
                    }
                    ForEach(Array(log.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption.monospaced())
                    }
                    Button("Clear log") { log.clear() }
                }
            }
            .navigationTitle("Alarm Spike")
            .disabled(model.busy != nil)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
            copied = false
        }
    }
}
