import MikanWire

// Only the small value types used by the shared scheduler are needed on
// WASI. Wall time is UTC seconds; local dates and DST belong to Windows.
struct Date: Comparable, Codable {
    let seconds: Double
    static let distantFuture = Date(seconds:253402300799)
    static let distantPast = Date(seconds:-62135596800)
    static func < (a: Date, b: Date) -> Bool { a.seconds < b.seconds }
    func addingTimeInterval(_ s: Double) -> Date { Date(seconds:seconds+s) }
    func timeIntervalSince(_ d: Date) -> Double { seconds-d.seconds }
}

struct Calendar {
    enum Component { case hour }
    static let autoupdatingCurrent = Calendar()
    func component(_ what: Component, from d: Date) -> Int {
        Int(mikan_calendar(d.seconds,-1,0,0))
    }
    func next(_ rule: ReminderRule, after now: Date) -> Date? {
        func nextLocal(_ minutes: Int, day: Int = 0) -> Date? {
            let s = mikan_calendar(now.seconds,Int32(minutes/60),Int32(minutes%60),Int32(day))
            return s > now.seconds ? Date(seconds:s) : nil
        }
        switch rule.schedule {
        case .interval(let minutes):
            guard minutes > 0 else { return nil }
            let d = now.addingTimeInterval(Double(minutes)*60)
            guard let hours = rule.activeHours, !hours.contains(component(.hour,from:d)) else { return d }
            let s = mikan_calendar(d.seconds,Int32(hours.lowerBound),0,0)
            return s > d.seconds ? Date(seconds:s) : nil
        case .daily(let h,let m):
            return ([60*h+m]+rule.additionalTimes).compactMap { nextLocal($0) }.min()
        case .weekly(let days,let h,let m):
            return days.compactMap { nextLocal(60*h+m,day:$0) }.min()
        }
    }
}

// Random IDs are used only for in-memory cards and drafts. Local rules
// have stable IDs persisted by the native host.
struct UUID {
    let uuidString = String(UInt64.random(in:0...UInt64.max),radix:16) + "-" +
                     String(UInt64.random(in:0...UInt64.max),radix:16)
}

struct URL: Codable, Equatable {
    let absoluteString: String
    let scheme, host: String?
    init?(string: String) {
        guard let colon = string.firstIndex(of:":"), colon != string.startIndex,
              string.utf16.count < 2048, !string.unicodeScalars.contains(where:{
                $0.properties.isWhitespace || $0.properties.generalCategory == .control ||
                    $0.value == 34 || $0.value == 92
              }) else { return nil }
        let name = string[..<colon].lowercased()
        let path = string[string.index(after:colon)...]
        guard !path.isEmpty else { return nil }
        absoluteString = string
        scheme = name
        host = path.hasPrefix("//") ? String(path.dropFirst(2).prefix { $0 != "/" && $0 != "?" && $0 != "#" }) : nil
    }
}
