// Made-up data for screenshots and layout work (--demo N).
import Foundation

enum Demo {
    static let title = "Mac Studio"
    static let date = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 1, day: 1, hour: 9, minute: 41).date!

    /// `tick` advances once per frame, so the graphs move on a real display.
    static func sample(_ tick: Int) -> Sample {
        func wave(_ t: Int, _ mid: Double, _ swing: Double, _ speed: Double) -> Double {
            let x = Double(t) * speed
            return max(0, mid + swing * (sin(x) + 0.6 * sin(2.7 * x + 1) + 0.3 * sin(7.1 * x)) / 1.9)
        }
        let series: [Sample.Series: (Int) -> Double] = [
            .cpu: { wave($0, 38, 24, 0.13) }, .gpu: { wave($0, 24, 16, 0.21) }, .power: { wave($0, 42, 14, 0.13) },
            .down: { wave($0, 2.4e6, 2e6, 0.31) }, .up: { wave($0, 6e5, 4e5, 0.23) },
        ]
        func core(_ i: Int, _ mid: Double) -> SoC.Core { .init(active_ratio: min(1, wave(tick + 17 * i, mid, 0.4, 0.2))) }
        let gib = 1073741824.0
        var s = Sample()
        s.history = series.mapValues { f in (tick..<tick + historyLength).map(f) }
        let now = { (k: Sample.Series) in s.history[k]!.last!! }
        s.soc = SoC(cpu_active_ratio: now(.cpu) / 100, gpu_active_ratio: now(.gpu) / 100,
                    ecpu_cores: (0..<4).map { core($0, 0.6) }, pcpu_cores: (4..<16).map { core($0, 0.35) },
                    fans: [.init(rpm: 1200)], memory: .init(ram_total: 64 * gib, ram_usage: 35 * gib, swap_usage: 1.2 * gib),
                    temp: .init(cpu_temp_avg: 52, gpu_temp_avg: 47), sys_power: now(.power))
        (s.down, s.up, s.io) = (now(.down), now(.up), 12.4e6)
        (s.top, s.diskFree, s.diskPercent, s.uptime) = (("Xcode", 21), 412e9, 59, 3 * 86400 + 5 * 3600)
        return s
    }

    static func usage(_ count: Int, at now: Date) -> UsageSnapshot {
        let values: [(Double, Double)] = [(12, 34), (48, 61), (5, 18), (83, 72), (0, 100), (27, 45), (64, 88), (36, 9)]
        return UsageSnapshot(at: now.addingTimeInterval(-240), accounts: (0..<count).map { i in
            let claude = count == 2 ? i == 0 : i % 4 < 2, v = values[i % values.count]
            return Account(id: "demo\(i)", label: (claude ? "cl" : "cx") + String(count == 2 ? 1 : i / 4 * 2 + i % 2 + 1),
                           provider: claude ? "claude" : "codex", stale: false, fiveHour: v.0, weekly: v.1,
                           fiveHourReset: now.addingTimeInterval(Double(1 + i % 4) * 3600),
                           weeklyReset: now.addingTimeInterval(Double(1 + i % 6) * 86400))
        }, online: true)
    }
}
