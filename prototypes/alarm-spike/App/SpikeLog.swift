import SwiftUI

/// Timestamped log shared by the screen and by the intents that run in the background.
@MainActor
@Observable
final class SpikeLog {
    static let shared = SpikeLog()

    private(set) var lines: [String] = UserDefaults.standard.stringArray(forKey: "log") ?? []

    func note(_ message: String) {
        lines.insert("\(Date.now.formatted(date: .omitted, time: .standard))  \(message)", at: 0)
        UserDefaults.standard.set(lines, forKey: "log")
    }

    func clear() {
        lines = []
        UserDefaults.standard.removeObject(forKey: "log")
    }
}
