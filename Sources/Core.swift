import Foundation

// MARK: - 日期工具

private let _dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd"
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .current
    return f
}()

func dayKey(_ d: Date) -> String { _dayFormatter.string(from: d) }
func dateFromDayKey(_ s: String) -> Date? { _dayFormatter.date(from: s) }
func startOfDay(_ d: Date) -> Date { Calendar.current.startOfDay(for: d) }

func numAny(_ v: Any?) -> Double {
    if let d = v as? Double { return d }
    if let i = v as? Int { return Double(i) }
    if let n = v as? NSNumber { return n.doubleValue }
    if let s = v as? String { return Double(s) ?? 0 }
    return 0
}

// MARK: - 偏好设置

final class Prefs {
    static let shared = Prefs()
    private let d = UserDefaults.standard

    private func dbl(_ k: String, _ def: Double) -> Double {
        d.object(forKey: k) == nil ? def : d.double(forKey: k)
    }
    private func intv(_ k: String, _ def: Int) -> Int {
        d.object(forKey: k) == nil ? def : d.integer(forKey: k)
    }
    private func bool(_ k: String, _ def: Bool) -> Bool {
        d.object(forKey: k) == nil ? def : d.bool(forKey: k)
    }

    /// 余额校准点，元素为 (时刻, 该时刻的余额)
    var calibrations: [(Date, Double)] {
        get {
            guard let arr = d.array(forKey: "calibrations") as? [[Double]] else { return [] }
            return arr.compactMap { p -> (Date, Double)? in
                guard p.count >= 2 else { return nil }
                return (Date(timeIntervalSince1970: p[0]), p[1])
            }.sorted { $0.0 < $1.0 }
        }
        set {
            d.set(newValue.map { [$0.0.timeIntervalSince1970, $0.1] }, forKey: "calibrations")
        }
    }

    func addCalibration(balance: Double, at date: Date = Date()) {
        var list = calibrations
        list.append((date, balance))
        list.sort { $0.0 < $1.0 }
        calibrations = list
    }

    func clearCalibrations() { d.removeObject(forKey: "calibrations") }

    var expireDate: Date? {
        get {
            let t = dbl("expireDate", 0)
            return t > 0 ? Date(timeIntervalSince1970: t) : nil
        }
        set { d.set(newValue?.timeIntervalSince1970 ?? 0, forKey: "expireDate") }
    }

    var warnDays: Int {
        get { intv("warnDays", 7) }
        set { d.set(newValue, forKey: "warnDays") }
    }
    var lowBalance: Double {
        get { dbl("lowBalance", 50) }
        set { d.set(newValue, forKey: "lowBalance") }
    }
    var refreshInterval: Double {
        get { max(15, dbl("refreshInterval", 60)) }
        set { d.set(newValue, forKey: "refreshInterval") }
    }
    var displayMode: String {
        get { d.string(forKey: "displayMode") ?? "balance" }
        set { d.set(newValue, forKey: "displayMode") }
    }
    var autoRefresh: Bool {
        get { bool("autoRefresh", true) }
        set { d.set(newValue, forKey: "autoRefresh") }
    }
    var notifyEnabled: Bool {
        get { bool("notifyEnabled", true) }
        set { d.set(newValue, forKey: "notifyEnabled") }
    }
    var lastExpireNotice: String {
        get { d.string(forKey: "lastExpireNotice") ?? "" }
        set { d.set(newValue, forKey: "lastExpireNotice") }
    }
    var lastLowNotice: String {
        get { d.string(forKey: "lastLowNotice") ?? "" }
        set { d.set(newValue, forKey: "lastLowNotice") }
    }
}

// MARK: - 数据模型

struct UsageRecord {
    let requestId: String
    let sessionId: String
    let credit: Double
    let date: Date
    let title: String
}

struct DailyStat {
    let key: String
    let date: Date
    var spent: Double
    var gained: Double
    var requests: Int
}

struct SessionStat {
    let id: String
    var title: String
    var spent: Double
    var count: Int
    var last: Date
}

struct Snapshot {
    var records: [UsageRecord] = []
    var days: [DailyStat] = []
    var totalSpent: Double = 0
    var todaySpent: Double = 0
    var todayGained: Double = 0
    var monthSpent: Double = 0
    var balance: Double? = nil
    /// 余额是否来自服务端实时接口（true）还是校准推算（false）
    var balanceIsLive: Bool = false
    var totalQuota: Double? = nil
    var isPaidUser: Bool = false
    var remoteError: String? = nil
    var expireDate: Date? = nil
    var daysLeft: Int? = nil
    var recent: [UsageRecord] = []
    var sessions: [SessionStat] = []
    var sessionCountToday: Int = 0
    /// 签到板块数据；未登录或接口失败时为 nil
    var checkin: CheckinSnapshot? = nil
    /// 最早到期的那笔积分：数量、到期时间、来源（如「Buddy 加油站签到」）
    var expiringCredits: Double? = nil
    var expiringDate: Date? = nil
    var expiringReason: String = ""
    /// 还有剩余的积分批次数，用于交叉校验余额
    var liveBatches: Int = 0
    var updatedAt: Date = Date()
}

// MARK: - 审计日志索引（requestId -> 日期）

final class AuditIndex {
    static let shared = AuditIndex()

    private(set) var map: [String: String] = [:]
    private var loaded = false
    private let dir = NSString(string: "~/.workbuddy/audit-log").expandingTildeInPath
    private let cacheDir = NSString(string: "~/Library/Application Support/PointsBar").expandingTildeInPath
    private var cacheURL: URL { URL(fileURLWithPath: cacheDir + "/audit-cache.json") }

    private struct Cache: Codable {
        var files: [String: Double] = [:]
        var map: [String: String] = [:]
    }

    func loadIfNeeded(force: Bool = false) {
        if loaded && !force { return }
        loaded = true

        var cache = readCache()
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir) else {
            map = cache.map
            return
        }

        var changed = false
        for name in names where name.hasSuffix(".jsonl") {
            let path = dir + "/" + name
            let attrs = try? fm.attributesOfItem(atPath: path)
            let mt = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            if let old = cache.files[name], abs(old - mt) < 1 { continue }
            let key = String(name.dropLast(6)) // 去掉 .jsonl
            scan(path: path, key: key, into: &cache.map)
            cache.files[name] = mt
            changed = true
        }
        if changed { writeCache(cache) }
        map = cache.map
    }

    private func scan(path: String, key: String, into map: inout [String: String]) {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return }
        let text = String(decoding: data, as: UTF8.self)
        let ns = text as NSString
        let pattern = "requestId\"\\s*:\\s*\"([0-9A-Za-z_\\-]+)\""
        guard let re = try? NSRegularExpression(pattern: pattern) else { return }
        re.enumerateMatches(in: text, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m = m, m.numberOfRanges > 1 else { return }
            map[ns.substring(with: m.range(at: 1))] = key
        }
    }

    private func readCache() -> Cache {
        guard let data = try? Data(contentsOf: cacheURL),
              let c = try? JSONDecoder().decode(Cache.self, from: data) else { return Cache() }
        return c
    }

    private func writeCache(_ c: Cache) {
        try? FileManager.default.createDirectory(atPath: cacheDir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(c) {
            try? data.write(to: cacheURL)
        }
    }
}

// MARK: - 数据加载

final class DataStore {
    static let shared = DataStore()
    private let dbPath = NSString(string: "~/.workbuddy/workbuddy.db").expandingTildeInPath

    private func query(_ sql: String) -> [[String: Any]] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        p.arguments = ["-json", dbPath, sql]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return [] }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard !data.isEmpty,
              let obj = try? JSONSerialization.jsonObject(with: data),
              let rows = obj as? [[String: Any]] else { return [] }
        return rows
    }

    func load() -> Snapshot {
        var snap = Snapshot()

        AuditIndex.shared.loadIfNeeded()
        let index = AuditIndex.shared.map

        let rows = query("""
        SELECT su.session_id AS sid, su.updated_at AS ts, IFNULL(su.credit_json,'{}') AS cj, \
        IFNULL(NULLIF(s.custom_title,''), IFNULL(s.title,'')) AS title \
        FROM session_usage su LEFT JOIN sessions s ON s.id = su.session_id
        """)

        var records: [UsageRecord] = []
        records.reserveCapacity(rows.count * 8)

        for row in rows {
            let sid = row["sid"] as? String ?? ""
            let title = (row["title"] as? String) ?? ""
            let cj = row["cj"] as? String ?? "{}"
            let fallback = Date(timeIntervalSince1970: numAny(row["ts"]) / 1000)
            guard let data = cj.data(using: .utf8),
                  let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            for (rid, v) in dict {
                let credit = numAny(v)
                guard credit > 0 else { continue }
                var when = fallback
                if let k = index[rid], let dd = dateFromDayKey(k) {
                    when = dd.addingTimeInterval(12 * 3600)
                }
                records.append(UsageRecord(requestId: rid, sessionId: sid,
                                           credit: credit, date: when,
                                           title: title.isEmpty ? "未命名会话" : title))
            }
        }

        snap.records = records
        snap.totalSpent = records.reduce(0) { $0 + $1.credit }

        // 按天聚合
        var dayMap: [String: DailyStat] = [:]
        for r in records {
            let k = dayKey(r.date)
            var s = dayMap[k] ?? DailyStat(key: k, date: startOfDay(r.date), spent: 0, gained: 0, requests: 0)
            s.spent += r.credit
            s.requests += 1
            dayMap[k] = s
        }
        var days = dayMap.values.sorted { $0.key < $1.key }

        // 余额曲线 + 每日增加推算
        let calibs = Prefs.shared.calibrations
        if !calibs.isEmpty {
            let calibList = calibs
            func spentBetween(_ a: Date, _ b: Date) -> Double {
                guard b > a else { return 0 }
                return records.reduce(0) { acc, r in
                    (r.date > a && r.date <= b) ? acc + r.credit : acc
                }
            }
            func balanceAt(_ t: Date) -> Double? {
                if let k = calibList.last(where: { $0.0 <= t }) {
                    return k.1 - spentBetween(k.0, t)
                }
                guard let k = calibList.first else { return nil }
                return k.1 + spentBetween(t, k.0)
            }

            for i in 0..<days.count {
                let start = days[i].date
                let end = start.addingTimeInterval(24 * 3600 - 1)
                if let b0 = balanceAt(start), let b1 = balanceAt(end) {
                    days[i].gained = (b1 - b0) + days[i].spent
                }
            }

            snap.balance = balanceAt(Date())
        }

        snap.days = days

        let todayK = dayKey(Date())
        if let t = dayMap[todayK] {
            snap.todaySpent = t.spent
            snap.todayGained = t.gained
            snap.sessionCountToday = Set(records.filter { dayKey($0.date) == todayK }.map { $0.sessionId }).count
        }

        // 本月
        let comps = Calendar.current.dateComponents([.year, .month], from: Date())
        let monthPrefix = String(format: "%04d-%02d", comps.year ?? 2026, comps.month ?? 1)
        snap.monthSpent = days.filter { $0.key.hasPrefix(monthPrefix) }.reduce(0) { $0 + $1.spent }

        // 到期
        if let exp = Prefs.shared.expireDate {
            snap.expireDate = exp
            let interval = exp.timeIntervalSince(Date())
            snap.daysLeft = max(0, Int(ceil(interval / 86400)))
        }

        // 会话聚合
        var sessMap: [String: SessionStat] = [:]
        for r in records {
            var e = sessMap[r.sessionId] ?? SessionStat(id: r.sessionId, title: r.title,
                                                        spent: 0, count: 0, last: r.date)
            e.spent += r.credit
            e.count += 1
            if r.date >= e.last { e.last = r.date; e.title = r.title }
            sessMap[r.sessionId] = e
        }
        snap.sessions = sessMap.values.sorted { $0.spent > $1.spent }

        // 最近记录
        snap.recent = records.sorted { $0.date > $1.date }.prefix(8).map { $0 }
        snap.updatedAt = Date()
        return snap
    }
}
