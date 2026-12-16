// Mac and AI usage dashboard for the 3.5" USB-C display.
import Darwin
import Foundation

let usageText = """
    usage: turing-dashboard [--rotate 90|270] [--brightness 0-100] [--preview FILE.png]
                            [--config FILE.json] [--demo 0-16] [--language en|ko]
      --rotate      counterclockwise rotation of the portrait layout (default 90)
      --brightness  default 40
      --preview     render one frame to a file after 5 s; do not touch the display
      --config      default ~/.config/turing-dashboard/config.json
      --demo        show made-up data with this many AI accounts
      --language    overrides the config file and the system language
    """
var rotation = 90, brightness = 40, preview: String?, configPath: String?, demo: Int?, language: String?
var arguments = CommandLine.arguments.dropFirst()
while let flag = arguments.popFirst() {
    let value = arguments.popFirst()
    switch (flag, value, value.flatMap { Int($0) }) {
    case let ("--rotate", _, n?) where n == 90 || n == 270: rotation = n
    case let ("--brightness", _, n?) where (0...100).contains(n): brightness = n
    case let ("--demo", _, n?) where (0...Layout.maxAccounts).contains(n): demo = n
    case let ("--language", code?, _) where ["en", "ko"].contains(code): language = code
    case let ("--config", path?, _): configPath = path
    case let ("--preview", path?, _): preview = path
    default:
        fputs(usageText + "\n", stderr)
        exit(flag == "--help" || flag == "-h" ? 0 : 2)
    }
}

setlinebuf(stdout)
var stopRequested: sig_atomic_t = 0
for s in [SIGTERM, SIGINT] { signal(s) { _ in stopRequested = 1 } }

let config = demo == nil ? Config.load(configPath) : Config()
let title = demo == nil ? config.title ?? Config.modelName() : Demo.title
Dashboard.strings = Strings.named(language ?? config.language)
let metrics = demo == nil ? Metrics() : nil
let aiUsage = config.usageEndpoint.map { Usage(url: $0) }

func nextFrame(_ tick: Int, _ now: Date) -> Dashboard.Frame {
    if let demo { return Dashboard.render(Demo.sample(tick), demo > 0 ? Demo.usage(demo, at: now) : nil, title: title, now) }
    var usage = aiUsage?.snapshot
    if let reported = usage?.accounts { usage!.accounts = config.arrange(reported) }
    return Dashboard.render(metrics!.sample(), usage, title: title, now)
}

if let preview {
    for _ in 0..<5 where demo == nil && stopRequested == 0 { _ = metrics?.sample(); sleep(1) }
    let frame = nextFrame(0, demo == nil ? Date() : Demo.date)
    metrics?.stop()
    do { try frame.canvas.savePNG(preview) } catch { fputs("\(error)\n", stderr); exit(1) }
    exit(0)
}

var display: Display?, previous: Dashboard.Frame?, waiting = false, frames = 0
sleep(2)  // first macmon sample
while stopRequested == 0 {
    let start = monotonic()
    var pause = 1.0
    autoreleasepool {
        let frame = nextFrame(frames, Date())
        do {
            if display == nil {
                let d = try Display(brightness: brightness)
                print("connected: \(d.port) hello=\(d.hello.map { String(format: "%02x", $0) }.joined())")
                (display, previous, waiting) = (d, nil, false)
            }
            try Dashboard.push(frame, previous: previous, rotation: rotation, to: display!)
            previous = frame
            frames += 1
            if [1, 2, 10].contains(frames) { print(String(format: "frame %d: %.2fs", frames, monotonic() - start)) }
        } catch {
            if !waiting { print("display unavailable, retrying: \(error)") }
            (display, waiting, pause) = (nil, true, 3)
        }
    }
    let left = pause - (monotonic() - start)
    if left > 0 && stopRequested == 0 { usleep(UInt32(left * 1e6)) }  // a signal ends this early
}
metrics?.stop()
try? display?.screenOff()
