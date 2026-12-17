// AI account usage, read from a local service that does all the collecting (format: see README).
import Foundation

struct Account {
    var id, label, provider: String
    var stale: Bool
    var fiveHour, weekly: Double?  // used, 0...100 %
    var fiveHourReset, weeklyReset: Date?  // when each window starts over
}

struct UsageSnapshot {
    var at: Date?
    var accounts: [Account] = []
    var online = false

    /// The service collects every 10 minutes; anything older than 30 is not current.
    func isOld(_ now: Date) -> Bool { !online || at.map { now.timeIntervalSince($0) > 1800 } ?? true }
}

final class Usage {
    private let url: URL
    private let lock = NSLock()
    private var state = UsageSnapshot()

    init(url: URL) {
        self.url = url
        Thread.detachNewThread { [self] in loop() }
    }

    var snapshot: UsageSnapshot { lock.withLock { state } }

    private func loop() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.urlCache = nil
        config.connectionProxyDictionary = [:]
        let session = URLSession(configuration: config)
        var reported = false
        while true {
            let ok = autoreleasepool { () -> Bool in
                do {
                    let new = try Self.parse(fetch(session))
                    lock.withLock { state = new }
                    return true
                } catch {  // keep the last values; the screen marks them as old
                    if !reported { print("usage: \(error.localizedDescription)") }
                    lock.withLock { state.online = false }
                    return false
                }
            }
            reported = !ok
            sleep(ok ? 30 : 10)
        }
    }

    private func fetch(_ session: URLSession) throws -> Data {
        var result: Result<Data, Error> = .failure(URLError(.unknown))
        let done = DispatchSemaphore(value: 0)
        session.dataTask(with: url) { data, response, error in
            if let data, (response as? HTTPURLResponse)?.statusCode == 200 { result = .success(data) }
            else { result = .failure(error ?? URLError(.badServerResponse)) }
            done.signal()
        }.resume()
        done.wait()
        return try result.get()
    }

    private struct Payload: Decodable {
        struct Info: Decodable { let remaining: Double?; let reset: String? }
        struct Item: Decodable {
            let id: String, provider: String?
            let five_hour, weekly: Info?
            let stale: Bool?
        }
        let updated_at: String?
        let accounts: [Item]
        let errors: [String: String]?
    }

    static func parse(_ data: Data) throws -> UsageSnapshot {
        let p = try JSONDecoder().decode(Payload.self, from: data)
        func used(_ i: Payload.Info?) -> Double? { i?.remaining.map { 100 - min(100, max(0, $0)) } }
        return UsageSnapshot(at: date(p.updated_at), accounts: p.accounts.map { a in
            Account(id: a.id, label: a.id, provider: (a.provider ?? "").lowercased(),
                    stale: a.stale == true || p.errors?[a.id] != nil, fiveHour: used(a.five_hour), weekly: used(a.weekly),
                    fiveHourReset: date(a.five_hour?.reset), weeklyReset: date(a.weekly?.reset))
        }, online: true)
    }

    private static let iso = ISO8601DateFormatter()
    /// Drops fractional seconds, which the service sends with microseconds.
    private static func date(_ s: String?) -> Date? {
        s.flatMap { iso.date(from: $0.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)) }
    }
}
