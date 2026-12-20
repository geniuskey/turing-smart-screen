// The 320x480 portrait dashboard: drawing and partial updates.
import CoreGraphics
import Foundation

enum Dashboard {
    static let width = 320, height = 480
    static var strings = Strings.named(nil)

    private static let background = rgb(0x0D0D0D), card = rgb(0x191919), track = rgb(0x383838)
    private static let ink = rgb(0xEFEFEF), ink2 = rgb(0xBBBBBB), white = rgb(0xFFFFFF)
    private static let blue = rgb(0x338CED), orange = rgb(0xE76624), aqua = rgb(0x00A888)
    private static let warning = rgb(0xFBB315), critical = rgb(0xDC3C3D)
    private static let unusableCard = rgb(0x7A2626), bestCard = rgb(0x123D24)  // AI cards: out of use / most room
    private static let providers = ["claude": rgb(0xD97757), "codex": rgb(0x2FB59A)], otherProvider = rgb(0x9887EF)

    private static let calendar = Calendar(identifier: .gregorian)

    // MARK: Drawing

    struct Frame {
        let canvas: Canvas, pixels: [UInt16], regions: [Rect]
    }

    /// `usage` is nil when no usage service is configured.
    static func render(_ m: Sample, _ usage: UsageSnapshot?, title: String, _ now: Date) -> Frame {
        let layout = Layout(accounts: usage?.accounts.count)
        let c = Canvas(width: width, height: height)
        c.fill(Rect(x0: 0, y0: 0, x1: width, y1: height), background)
        for r in [layout.cpu] + layout.tiles + layout.cards { c.fill(r, card, radius: 6) }
        drawHead(c, m, title, now)
        drawCPU(c, m, layout.cpu)
        drawTiles(c, m, layout.tiles)
        if let usage, let heading = layout.heading { drawAI(c, usage, now, heading, layout.cards) }
        return Frame(canvas: c, pixels: c.rgb565(), regions: layout.regions)
    }

    private static func num(_ v: Double?, _ digits: Int = 0) -> String { v.map { String(format: "%.\(digits)f", $0) } ?? "--" }

    private static func level(_ percent: Double, _ warn: Double, _ crit: Double) -> CGColor {
        percent >= crit ? critical : percent >= warn ? warning : blue
    }

    private static func fit(_ s: String, _ px: Int, _ width: Double, _ w: Weight = .regular) -> String {
        if Canvas.textWidth(s, px, w) <= width { return s }
        var s = s
        while !s.isEmpty && Canvas.textWidth(s + "…", px, w) > width { s.removeLast() }
        return s + "…"
    }

    static func rate(_ bytes: Double) -> (String, String) {
        var n = bytes, units = ["B/s", "KB/s", "MB/s", "GB/s"][...]
        while n >= 999.5 && units.count > 1 { n /= 1000; units.removeFirst() }
        return (num(n, n >= 9.95 || units.count == 4 ? 0 : 1), units.first!)
    }

    private static func clock(_ d: Date, seconds: Bool = false) -> String {
        let p = calendar.dateComponents([.hour, .minute, .second], from: d)
        return String(format: "%02d:%02d", p.hour!, p.minute!) + (seconds ? String(format: ":%02d", p.second!) : "")
    }

    private static func drawHead(_ c: Canvas, _ m: Sample, _ title: String, _ now: Date) {
        let p = calendar.dateComponents([.month, .day, .weekday], from: now)
        let date = strings.date(p.month!, p.day!, p.weekday! - 1)
        let uptime = strings.up(m.uptime / 86400, m.uptime % 86400 / 3600)
        let dateX = 244 - Canvas.textWidth(date, 12), title = fit(title, 14, dateX - 18, .bold)
        c.text(title, 8, 17, 14, ink, .bold)
        let x = max(90, 18 + Canvas.textWidth(title, 14, .bold))
        if x + Canvas.textWidth(uptime, 12) < dateX - 6 { c.text(uptime, x, 17, ink2) }
        c.text(date, 244, 17, ink2, right: true)
        c.text(clock(now, seconds: true), 312, 17, 15, ink, .bold, right: true)
    }

    /// Number on the left; cores and 60 s history on the right; busiest app below.
    private static func drawCPU(_ c: Canvas, _ m: Sample, _ r: Rect) {
        let x = r.x0, y = r.y0, left = x + 100, right = r.x1 - 8, foot = r.y1 - 8
        let extra = r.y1 - r.y0 - 82, px = min(42, 36 + extra / 4), barsEnd = y + 28 + extra * 2 / 5  // 82 px is the compact height
        c.text("CPU", Double(x + 8), y + 16, 12, ink2, .semibold)
        c.text(m.soc.map { num($0.temp.cpu_temp_avg) + "°C" } ?? strings.wait, Double(left - 12), y + 16, ink2, right: true)
        let value = num(m.soc.map { 100 * $0.cpu_active_ratio })
        c.text(value, Double(x + 8), y + 52 + min(extra / 2, 14), px, ink, .bold)
        let unitX = Double(x + 10) + Canvas.textWidth(value, px, .bold)
        let unitPx = (13...px / 2).last { unitX + Canvas.textWidth("%", $0, .bold) <= Double(left - 4) } ?? 13  // "100" leaves less room
        c.text("%", unitX, y + 52 + min(extra / 2, 14), unitPx, ink2, .bold)
        if let soc = m.soc {
            let cores = soc.ecpu_cores.map { ($0.active_ratio, aqua) } + soc.pcpu_cores.map { ($0.active_ratio, blue) }
            let step = Double(right - left + 3) / Double(max(cores.count, 1)), base = barsEnd, h = barsEnd - y - 8
            for (i, (v, color)) in cores.enumerated() {
                let a = left + Int((Double(i) * step).rounded()), b = left + Int((Double(i + 1) * step).rounded()) - 3
                c.fill(Rect(x0: a, y0: base - h, x1: b, y1: base), track)
                if v > 0.03 { c.fill(Rect(x0: a, y0: base - Int((Double(h) * min(v, 1)).rounded()), x1: b, y1: base), color) }
            }
            var kx = right
            for (label, color) in [("P\(soc.pcpu_cores.count)", blue), ("E\(soc.ecpu_cores.count)", aqua)] {
                c.text(label, Double(kx), foot, ink2, right: true)
                kx -= Int(Canvas.textWidth(label, 12)) + 11
                c.fill(Rect(x0: kx, y0: foot - 8, x1: kx + 8, y1: foot), color)
                kx -= 8
            }
        }
        c.spark(Rect(x0: left, y0: barsEnd + 4, x1: right, y1: foot - 16), m.history[.cpu] ?? [], blue, top: 100, axis: track)
        if let top = m.top {
            let tail = " \(num(top.percent))%"
            c.text(strings.top + " " + fit(top.name, 12, 170 - Canvas.textWidth(tail, 12)) + tail, Double(x + 8), foot, ink2)
        }
    }

    private enum Graph {
        case spark(Sample.Series, CGColor, top: Double?)
        case meter(Double?, warn: Double, crit: Double, caption: String)  // a fill level, not history
    }

    /// Tiles share one anatomy: label and note on top, number on the left, graph or meter on the right.
    /// Tall tiles put the graph or meter below the number, across the full width, and the meter's caption beside the number.
    private static func drawTiles(_ c: Canvas, _ m: Sample, _ tiles: [Rect]) {
        let soc = m.soc, gib = 1073741824.0
        let down = rate(m.down), up = rate(m.up)
        let net = max([Sample.Series.down, .up].flatMap { m.history[$0] ?? [] }.compactMap { $0 }.max() ?? 0, 100_000)
        let fans = soc?.fans ?? []
        // Rounded to 10 rpm so sensor jitter does not cause redraws
        let rpm = fans.isEmpty ? "" : "\(strings.fan) \(Int((fans.map(\.rpm).reduce(0, +) / Double(fans.count) / 10).rounded()) * 10)"
        // Network is secondary, so its numbers are smaller
        let content: [(label: String, number: String, unit: String, note: String, px: Int, graph: Graph)] = [
            ("GPU", num(soc.map { 100 * $0.gpu_active_ratio }), "%", soc.map { num($0.temp.gpu_temp_avg) + "°C" } ?? "", 30,
             .spark(.gpu, blue, top: 100)),
            (strings.power, num(soc?.sys_power), "W", rpm, 30, .spark(.power, orange, top: nil)),
            (strings.memory, num(soc?.memoryPercent), "%",
             soc.map { "\(num($0.memory.ram_usage / gib))/\(num($0.memory.ram_total / gib))G" } ?? "", 30,
             .meter(soc?.memoryPercent, warn: 80, crit: 92, caption: soc.map { "\(strings.swap) \(num($0.memory.swap_usage / gib, 1))G" } ?? "")),
            (strings.disk, num(m.diskPercent), "%", "\(strings.free) \(num(m.diskFree / 1e9))G", 30,
             .meter(m.diskPercent, warn: 85, crit: 95, caption: "")),
            (strings.download, down.0, down.1, "", 18, .spark(.down, blue, top: net)),  // down and up share one scale
            (strings.upload, up.0, up.1, "", 18, .spark(.up, orange, top: net)),
        ]
        for (r, t) in zip(tiles, content) {
            let x = Double(r.x0 + 8), tall = r.y1 - r.y0 >= 72, big = t.px == 30
            let gx0 = r.x0 + (tall ? 8 : 78), gx1 = r.x1 - 8, bottom = r.y1 - (tall ? 9 : 6)
            let px = tall ? t.px + 4 : t.px, base = tall ? r.y0 + 46 : r.y1 - (big ? 6 : 10)
            c.text(t.label, x, r.y0 + 15, 12, ink2, .semibold)
            c.text(t.note, Double(gx1), r.y0 + 15, ink2, right: true)
            c.text(t.number, x, base, px, ink, .bold)
            // Big units tell % from W at a distance
            c.text(t.unit, x + 2 + Canvas.textWidth(t.number, px, .bold), base, big ? px * 11 / 20 : 13, ink2, .bold)
            switch t.graph {
            case let .spark(series, color, top):
                c.spark(Rect(x0: gx0, y0: tall ? r.y0 + 53 : r.y0 + (t.note.isEmpty ? 9 : 20), x1: gx1, y1: bottom),
                        m.history[series] ?? [], color, top: top, axis: track)
            case let .meter(percent, warn, crit, caption):
                let p = percent ?? 0, color = level(p, warn, crit)
                if tall { c.text(caption, Double(gx1), base, ink2, right: true) }
                c.cells(Rect(x0: gx0, y0: tall ? r.y0 + 53 : r.y0 + 21, x1: gx1, y1: bottom), p / 100, color, track)
                if p >= warn { c.warningSign(x + 4 + Canvas.textWidth(t.label, 12, .semibold), r.y0 + 15, color) }
            }
        }
    }

    /// Column names appear once, in the heading; each card is then label, 5-hour and weekly use.
    private static func drawAI(_ c: Canvas, _ usage: UsageSnapshot, _ now: Date, _ heading: Rect, _ cards: [Rect]) {
        let old = usage.isOld(now), base = heading.y0 + 15
        let columns: [(String, KeyPath<Account, Double?>, KeyPath<Account, Date?>, TimeInterval, Int, Int)] = [
            (strings.fiveHour, \.fiveHour, \.fiveHourReset, 5 * 3600, 48, 92), (strings.weekly, \.weekly, \.weeklyReset, 7 * 86400, 100, 144)]
        c.text(strings.aiUsed, 14, base, 12, ink2, .semibold)
        let status = usage.online ? usage.at.map { clock($0) } ?? strings.waiting : usage.at == nil ? strings.waiting : strings.offline
        if old { c.warningSign(170, base, warning) }
        c.text(status, old ? 185 : 170, base, old ? ink : ink2)
        for card in cards.prefix(2) {
            for (name, _, _, _, _, x1) in columns { c.text(name, Double(card.x0 + x1), base, ink2, right: true) }
        }

        // Per provider, the account with the most room in its tighter window: the obvious one to use next.
        // None when even that one is at the bars' warning level (80 %), as there is no real room left.
        func exhausted(_ a: Account) -> Bool { (a.fiveHour ?? 0) >= 100 || (a.weekly ?? 0) >= 100 }
        let best: Set<String> = old || usage.accounts.count < 2 ? [] : Set(Dictionary(grouping: usage.accounts
            .filter { !$0.stale && ($0.fiveHour != nil || $0.weekly != nil) && max($0.fiveHour ?? 0, $0.weekly ?? 0) < 80 }, by: \.provider)
            .values.compactMap { group in
                group.min { a, b in
                    let (ma, mb) = (max(a.fiveHour ?? 0, a.weekly ?? 0), max(b.fiveHour ?? 0, b.weekly ?? 0))
                    return ma != mb ? ma < mb : (a.weekly ?? 0) < (b.weekly ?? 0)
                }?.id
            })

        for (a, r) in zip(usage.accounts, cards) {
            let h = r.y1 - r.y0
            let (px, cap, gap, bar) = h >= 28 ? (19, 14, h >= 40 ? 6 : 5, 6) : (15, 11, 3, 4)
            let stale = a.stale || old, y = r.y0 + (h - cap - gap - bar + 1) / 2 + cap
            let full = exhausted(a)
            let color = stale || full ? ink2 : ink  // unusable accounts recede
            if !stale && full { c.fill(r, unusableCard, radius: 6) } else if best.contains(a.id) { c.fill(r, bestCard, radius: 6) }
            c.fill(Rect(x0: r.x0 + 8, y0: y - cap, x1: r.x0 + 11, y1: y), stale ? ink2 : providers[a.provider] ?? otherProvider)
            let room = 31.0, labelPx = (12...px).last { Canvas.textWidth(a.label, $0, .semibold) <= room } ?? 12
            c.text(fit(a.label, labelPx, room, .semibold), Double(r.x0 + 15), y, labelPx, color, .semibold)
            for (_, key, resetKey, window, from, to) in columns {
                let x0 = r.x0 + from, x1 = r.x0 + to, used = a[keyPath: key]
                // Rounded down, so 100 always means exhausted
                c.text(used.map { String(Int($0)) } ?? "--", Double(x1), y, px, color, .bold, right: true)
                c.fill(Rect(x0: x0, y0: y + gap, x1: x1, y1: y + gap + bar), track, radius: 2)
                if let used, used > 0 {
                    let w = max(2, Int((Double(x1 - x0) * used / 100).rounded()))
                    c.fill(Rect(x0: x0, y0: y + gap, x1: x0 + w, y1: y + gap + bar), stale ? ink2 : level(used, 80, 95), radius: 2)
                }
                // Target: the share of the window that has passed, so use left of the mark is on pace
                if !stale, let reset = a[keyPath: resetKey], reset > now {
                    let target = min(1, max(0, 1 - reset.timeIntervalSince(now) / window))
                    let tx = min(max(x0, x0 + Int((Double(x1 - x0) * target).rounded()) - 1), x1 - 2)
                    c.fill(Rect(x0: tx, y0: y + gap - 1, x1: tx + 2, y1: y + gap + bar + 1), white)
                }
            }
        }
    }

    // MARK: Sending

    /// Sends the parts of `new` that differ from `old`, rotated onto the landscape panel.
    static func push(_ new: Frame, previous old: Frame?, rotation: Int, to sink: PixelSink) throws {
        let frame = new.pixels
        guard let old, old.regions == new.regions else {
            return try send(frame, Rect(x0: 0, y0: 0, x1: width, y1: height), rotation, sink)
        }
        let previous = old.pixels
        for r in new.regions {
            var box: Rect?
            for y in r.y0..<r.y1 {
                for x in r.x0..<r.x1 where frame[y * width + x] != previous[y * width + x] {
                    let b = box ?? Rect(x0: x, y0: y, x1: x + 1, y1: y + 1)
                    box = Rect(x0: min(b.x0, x), y0: b.y0, x1: max(b.x1, x + 1), y1: y + 1)
                }
            }
            if let box { try send(frame, box, rotation, sink) }
        }
    }

    private static func send(_ frame: [UInt16], _ r: Rect, _ rotation: Int, _ sink: PixelSink) throws {
        var out: [UInt16] = []
        out.reserveCapacity((r.x1 - r.x0) * (r.y1 - r.y0))
        let ccw = rotation == 90
        for x in ccw ? Array((r.x0..<r.x1).reversed()) : Array(r.x0..<r.x1) {
            for y in ccw ? Array(r.y0..<r.y1) : Array((r.y0..<r.y1).reversed()) { out.append(frame[y * width + x]) }
        }
        try sink.draw(out, x: ccw ? r.y0 : height - r.y1, y: ccw ? width - r.x1 : r.x0, width: r.y1 - r.y0, height: r.x1 - r.x0)
    }
}
