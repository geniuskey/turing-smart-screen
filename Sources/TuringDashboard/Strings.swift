// On-screen text in English and Korean.
import Foundation

struct Strings {
    let up: (_ days: Int, _ hours: Int) -> String
    let date: (_ month: Int, _ day: Int, _ weekday: Int) -> String  // weekday: 0 is Sunday
    let wait, top, fan, power, memory, swap, disk, free, download, upload: String
    let aiUsed, fiveHour, weekly, waiting, offline: String

    static let english = Strings(
        up: { "Up \($0)d \($1)h" },
        date: { m, d, w in
            let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
            let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            return "\(days[w]), \(months[m - 1]) \(d)"
        },
        wait: "Wait", top: "Top", fan: "Fan", power: "Power", memory: "Memory", swap: "Swap", disk: "Disk", free: "Free",
        download: "Down", upload: "Up", aiUsed: "AI used %", fiveHour: "5h", weekly: "Week", waiting: "Waiting", offline: "Offline")

    static let korean = Strings(
        up: { "가동 \($0)일 \($1)시간" },
        date: { m, d, w in "\(m)/\(d) \(Array("일월화수목금토")[w])" },
        wait: "대기", top: "최다", fan: "팬", power: "전력", memory: "메모리", swap: "스왑", disk: "디스크", free: "여유",
        download: "받기", upload: "보내기", aiUsed: "AI 사용%", fiveHour: "5시간", weekly: "주간", waiting: "대기", offline: "끊김")

    /// "en" or "ko"; anything else follows the system language.
    static func named(_ language: String?) -> Strings {
        let code = language ?? Locale.preferredLanguages.first ?? "en"
        return code.hasPrefix("ko") ? korean : english
    }
}
