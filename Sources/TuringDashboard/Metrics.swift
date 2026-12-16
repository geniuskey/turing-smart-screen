// System metrics: macmon (CPU/GPU/temperature/power, no sudo), the kernel (disk/network) and ps (top app).
import Darwin
import Foundation
import IOKit

let historyLength = 60

/// The fields used from `macmon pipe`.
struct SoC: Decodable {
    struct Core: Decodable { let active_ratio: Double }
    struct Fan: Decodable { let rpm: Double }
    struct Temp: Decodable { let cpu_temp_avg, gpu_temp_avg: Double }
    struct Memory: Decodable { let ram_total, ram_usage, swap_usage: Double }
    let cpu_active_ratio, gpu_active_ratio: Double
    let ecpu_cores, pcpu_cores: [Core]
    let fans: [Fan]?
    let memory: Memory
    let temp: Temp
    var sys_power: Double

    var memoryPercent: Double { 100 * memory.ram_usage / memory.ram_total }
}

struct Sample {
    var soc: SoC?  // nil when sensor data is missing or stale
    var top: (name: String, percent: Double)?
    var down = 0.0, up = 0.0, io = 0.0  // bytes/s
    var diskFree = 0.0, diskPercent = 0.0
    var uptime = 0
    var history: [Series: [Double?]] = [:]
    enum Series: CaseIterable { case cpu, gpu, power, down, up }
}

final class Metrics {
    private let lock = NSLock()
    private var soc: SoC?, socAt = 0.0
    private var top: (name: String, percent: Double)?
    private var power: [Double] = []
    private var macmon: Process?
    private var stopping = false

    private var history: [Sample.Series: [Double?]] = [:]
    private var previous = Counters.now()

    init() {
        Thread.detachNewThread { [self] in macmonLoop() }
        Thread.detachNewThread { [self] in topLoop() }
    }

    func stop() {
        lock.withLock {
            stopping = true
            if let macmon, macmon.isRunning { macmon.terminate() }
        }
    }

    func sample() -> Sample {
        var s = Sample()
        let now = Counters.now(), dt = max(now.time - previous.time, 1e-3)
        s.down = max(0, now.down - previous.down) / dt
        s.up = max(0, now.up - previous.up) / dt
        s.io = max(0, now.disk - previous.disk) / dt
        previous = now

        var fs = statfs()
        if statfs("/System/Volumes/Data", &fs) == 0 {
            let used = Double(fs.f_blocks - fs.f_bfree), free = Double(fs.f_bavail)
            s.diskFree = free * Double(fs.f_bsize)
            s.diskPercent = 100 * used / max(used + free, 1)
        }
        var boot = timeval(), size = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 { s.uptime = time(nil) - boot.tv_sec }

        lock.withLock {
            s.top = top
            if monotonic() - socAt < 5 { s.soc = soc }  // never show stale sensor data as live
        }
        let values: [Sample.Series: Double?] = [
            .cpu: s.soc.map { 100 * $0.cpu_active_ratio }, .gpu: s.soc.map { 100 * $0.gpu_active_ratio },
            .power: s.soc?.sys_power, .down: s.down, .up: s.up,
        ]
        for (k, v) in values { history[k] = ((history[k] ?? []) + [v]).suffix(historyLength) }
        s.history = history
        return s
    }

    private func macmonLoop() {
        let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let exe = (paths + ["/opt/homebrew/bin"]).map { $0 + "/macmon" }
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/opt/homebrew/bin/macmon"
        while true {
            let p = Process(), pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: exe)
            p.arguments = ["pipe", "-i", "1000"]
            p.standardOutput = pipe
            do {
                try lock.withLock {
                    if stopping { return }
                    try p.run()
                    macmon = p
                }
                var buffer = Data(), failed = false
                while true {
                    let more = autoreleasepool { () -> Bool in
                        let chunk = pipe.fileHandleForReading.availableData
                        buffer.append(chunk)
                        while let end = buffer.firstIndex(of: 10) {
                            do { try accept(JSONDecoder().decode(SoC.self, from: buffer[..<end])) } catch {
                                if !failed { print("macmon: unexpected output: \(error)") }
                                failed = true
                            }
                            buffer = Data(buffer[(end + 1)...])
                        }
                        return !chunk.isEmpty
                    }
                    if !more { break }
                }
                p.waitUntilExit()
            } catch {
                print("macmon: \(error.localizedDescription)")
            }
            if lock.withLock({ stopping }) { return }
            sleep(3)
        }
    }

    private func accept(_ new: SoC) {
        lock.withLock {
            // macmon's CPU energy counter arrives in bursts, so sys_power jumps to ~5x for one
            // sample every 10 s or so. A short median removes that.
            power = (power + [new.sys_power]).suffix(5)
            soc = new
            soc!.sys_power = power.sorted()[(power.count - 1) / 2]
            socAt = monotonic()
        }
    }

    /// Uses ps because it is privileged: the kernel hides other users' processes from us.
    private func topLoop() {
        let cpus = Double(ProcessInfo.processInfo.processorCount)
        while true {
            autoreleasepool {
                let p = Process(), pipe = Pipe()
                p.executableURL = URL(fileURLWithPath: "/bin/ps")
                p.arguments = ["-Aro", "pcpu=,comm="]
                p.standardOutput = pipe
                do {
                    try p.run()
                    let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    p.waitUntilExit()
                    if let (name, pct) = Self.busiest(out) { lock.withLock { top = (name, pct / cpus) } }
                } catch { print("ps: \(error.localizedDescription)") }
            }
            sleep(5)
        }
    }

    /// Sums usage per app; helper processes count toward their outermost .app bundle.
    static func busiest(_ ps: String) -> (String, Double)? {
        var usage: [String: Double] = [:]
        for line in ps.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let pct = Double(parts[0]) else { continue }
            let path = parts[1].trimmingCharacters(in: .whitespaces)
            let app = path.range(of: ".app/").map { String(path[..<$0.lowerBound]) } ?? path
            usage[app.split(separator: "/").last.map(String.init) ?? app, default: 0] += pct
        }
        return usage.max { $0.value < $1.value }.map { ($0.key, $0.value) }
    }
}

func monotonic() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }

struct Counters {
    var time = monotonic(), down = 0.0, up = 0.0, disk = 0.0

    static func now() -> Counters {
        var c = Counters()
        readNetwork(&c)
        readDisk(&c)
        return c
    }

    private static func readNetwork(_ c: inout Counters) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0], size = 0
        guard sysctl(&mib, 6, nil, &size, nil, 0) == 0 else { return }
        size += size / 8  // room for interfaces that appear in between
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 6, &buf, &size, nil, 0) == 0 else { return }
        buf.withUnsafeBytes { raw in
            var at = 0
            while at + MemoryLayout<if_msghdr>.size <= size {
                let head = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr.self)
                guard head.ifm_msglen > 0 else { break }
                if Int32(head.ifm_type) == RTM_IFINFO2, at + MemoryLayout<if_msghdr2>.size <= size {
                    let m = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr2.self)
                    var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                    if if_indextoname(UInt32(m.ifm_index), &name) != nil, String(cString: name).hasPrefix("en") {
                        c.down += Double(m.ifm_data.ifi_ibytes)
                        c.up += Double(m.ifm_data.ifi_obytes)
                    }
                }
                at += Int(head.ifm_msglen)
            }
        }
    }

    private static func readDisk(_ c: inout Counters) {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &it) == KERN_SUCCESS
        else { return }
        defer { IOObjectRelease(it) }
        while case let drive = IOIteratorNext(it), drive != 0 {
            defer { IOObjectRelease(drive) }
            let stats = IORegistryEntryCreateCFProperty(drive, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any]
            for key in ["Bytes (Read)", "Bytes (Write)"] { c.disk += (stats?[key] as? NSNumber)?.doubleValue ?? 0 }
        }
    }
}
