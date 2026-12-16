// Settings kept outside the repository: ~/.config/turing-dashboard/config.json
import Foundation
import IOKit

struct Config: Decodable {
    struct Entry: Decodable { let id: String, label: String? }
    var title: String?
    var language: String?  // "en" or "ko"; nil follows the system
    var usageURL: String?  // no URL: the AI section is hidden
    var accounts: [Entry]?  // which accounts to show, in this order; nil shows all

    static let defaultPath = NSHomeDirectory() + "/.config/turing-dashboard/config.json"

    /// A missing file means defaults. A broken one is reported, then treated the same, so the Mac part still works.
    static func load(_ path: String?) -> Config {
        let file = path ?? defaultPath
        guard path != nil || FileManager.default.fileExists(atPath: file) else { return Config() }
        do { return try JSONDecoder().decode(Config.self, from: Data(contentsOf: URL(fileURLWithPath: file))) } catch {
            print("config: ignoring \(file): \(error)")
            return Config()
        }
    }

    var usageEndpoint: URL? {
        guard let usageURL, !usageURL.isEmpty else { return nil }
        guard let url = URL(string: usageURL), ["http", "https"].contains(url.scheme ?? "") else {
            print("config: usageURL must be an http(s) address")
            return nil
        }
        return url
    }

    /// Picks, orders and labels accounts. Listed accounts the service does not report stay visible, without values.
    func arrange(_ reported: [Account]) -> [Account] {
        guard let accounts, !reported.isEmpty else { return reported }
        let byID = Dictionary(reported.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return accounts.map { e in
            var a = byID[e.id] ?? Account(id: e.id, label: e.id, provider: "", stale: true)
            if let label = e.label, !label.isEmpty { a.label = label }
            return a
        }
    }

    /// Marketing name without the year or size, e.g. "Mac Studio".
    static func modelName() -> String {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        defer { if entry != 0 { IOObjectRelease(entry) } }
        guard entry != 0, let data = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Data else { return "Mac" }
        let name = String(decoding: data.prefix { $0 != 0 }, as: UTF8.self)
        return name.components(separatedBy: " (")[0]
    }
}
