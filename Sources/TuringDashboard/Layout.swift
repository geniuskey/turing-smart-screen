// Where everything goes, depending on how many AI accounts there are.

struct Layout {
    static let maxAccounts = 16

    let head = Rect(x0: 0, y0: 0, x1: 320, y1: 24)
    let cpu: Rect
    let tiles: [Rect]  // 2 x 3: GPU, power / memory, disk / down, up
    let heading: Rect?  // AI section; nil when it is off
    let cards: [Rect]  // two columns, same as the tiles

    /// Each region is compared and sent separately.
    var regions: [Rect] { [head, cpu] + tiles + (heading.map { [$0] } ?? []) + cards }

    /// `accounts` is nil when no usage service is configured.
    init(accounts: Int?) {
        let columns = [6, 162], tileWidth = 152, bottom = 476
        var macEnd = bottom
        if let accounts {
            let count = min(accounts, Self.maxAccounts), rows = (count + 1) / 2
            // Up to four rows keep their size and leave the rest to the Mac part; more rows get thinner.
            let pitch = rows <= 4 ? 49 : 196 / rows, gap = rows <= 6 ? 4 : 3
            let top = bottom - max(rows * pitch - gap, 0)
            cards = (0..<count).map { i in
                let x = columns[i % 2], y = top + i / 2 * pitch
                return Rect(x0: x, y0: y, x1: x + tileWidth, y1: y + pitch - gap)
            }
            heading = Rect(x0: 0, y0: top - 20, x1: 320, y1: top)
            macEnd = top - 22
        } else {
            cards = []
            heading = nil
        }
        // CPU takes 2/5 of the spare height, each tile row 1/5
        let extra = macEnd - 262, row = 48 + extra / 5
        let tilesTop = macEnd - 3 * row - 8
        cpu = Rect(x0: 6, y0: 24, x1: 314, y1: tilesTop - 4)
        tiles = (0..<3).flatMap { r in
            columns.map { Rect(x0: $0, y0: tilesTop + r * (row + 4), x1: $0 + tileWidth, y1: tilesTop + r * (row + 4) + row) }
        }
    }
}
