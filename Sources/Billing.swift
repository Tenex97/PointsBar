import Cocoa
import WebKit
import Security

// MARK: - 接口返回

struct BillingSnapshot {
    var total: Double
    var remain: Double
    var isPaid: Bool
    var at: Date
    /// 接口给的到期时间（若返回）。summary 目前不带这个字段，恒为 nil
    var endDate: Date?
    /// 该账号下的资源包编号，用于反查每笔积分的过期明细
    var packageCodes: [String]
}

// MARK: - 计费接口客户端

final class BillingClient {
    static let shared = BillingClient()

    private let session: URLSession
    private(set) var lastError: String?

    static let endpoint = URL(string: "https://www.workbuddy.cn/billing/meter/get-user-resource-summary")!

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
    }

    // MARK: 登录态

    /// 只取会话类 cookie，避免把埋点 cookie 一起塞进请求头
    private static let sessionCookieNames: Set<String> = [
        "session", "session_2", "uid", "token", "csrfToken", "x-token", "x-uid"
    ]

    /// 当前网页登录态的 session cookie 快照（用于判断是否发生变化）
    static func sessionFingerprint(_ completion: @escaping (Set<String>) -> Void) {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            let set = Set(cookies
                .filter { isOurDomain($0.domain) && sessionCookieNames.contains($0.name) && $0.value.count > 8 }
                .map { "\($0.name)=\($0.value)" })
            completion(set)
        }
    }

    private static func isOurDomain(_ d: String) -> Bool {
        d.contains("workbuddy.cn") || d.contains("codebuddy.cn")
    }

    fileprivate static func cookieHeader(_ completion: @escaping (String?) -> Void) {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            let list = cookies.filter { isOurDomain($0.domain) && !$0.value.isEmpty }
            let hasSession = list.contains { sessionCookieNames.contains($0.name) && $0.value.count > 8 }
            if ProcessInfo.processInfo.environment["POINTSBAR_LOG"] != nil {
                let names = list.filter { sessionCookieNames.contains($0.name) }.map { "\($0.name):\($0.value.count)" }
                let all = cookies.map { "\($0.domain)/\($0.name)" }.prefix(8).joined(separator: ",")
                dbgLog("bundle=\(Bundle.main.bundleIdentifier ?? "nil") allCookies=\(cookies.count) [\(all)] ours=\(list.count) session=\(names.joined(separator: ","))")
            }
            guard hasSession else { completion(nil); return }
            completion(list.map { "\($0.name)=\($0.value)" }.joined(separator: "; "))
        }
    }

    /// 真正打一次接口来判断是否已登录（不再只看 cookie 是否存在）
    static func checkLogin(_ completion: @escaping (Bool) -> Void) {
        BillingClient.shared.fetch { snap in
            DispatchQueue.main.async { completion(snap != nil) }
        }
    }

    static func logout() {
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                modifiedSince: .distantPast) {}
        CookieVault.clear()
        BillingClient.shared.lastError = "未登录"
    }

    // MARK: 拉取

    /// 拉取实时积分余额；未登录或失败时返回 nil，并把原因写进 lastError
    func fetch(_ completion: @escaping (BillingSnapshot?) -> Void) {
        BillingClient.cookieHeader { [weak self] header in
            guard let self = self else { return }
            guard let header = header else {
                self.lastError = "未登录"
                DispatchQueue.main.async { completion(nil) }
                return
            }

            var req = URLRequest(url: BillingClient.endpoint)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("https://www.workbuddy.cn/", forHTTPHeaderField: "Referer")
            req.setValue("https://www.workbuddy.cn", forHTTPHeaderField: "Origin")
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                         forHTTPHeaderField: "User-Agent")
            req.setValue(header, forHTTPHeaderField: "Cookie")
            req.httpBody = "{}".data(using: .utf8)

            self.session.dataTask(with: req) { data, resp, err in
                let result = BillingClient.parse(data: data, response: resp, error: err)
                if ProcessInfo.processInfo.environment["POINTSBAR_LOG"] != nil {
                    let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                    switch result {
                    case .success(let sn): dbgLog("api ok http=\(code) total=\(sn.total) remain=\(sn.remain)")
                    case .failure(let m): dbgLog("api fail http=\(code) err=\(m)")
                    }
                }
                switch result {
                case .success(let snap):
                    self.lastError = nil
                    DispatchQueue.main.async { completion(snap) }
                case .failure(let msg):
                    self.lastError = msg
                    DispatchQueue.main.async { completion(nil) }
                }
            }.resume()
        }
    }

    enum ParseResult {
        case success(BillingSnapshot)
        case failure(String)
    }

    /// 严格校验：HTTP 200 + 无 error 字段 + code == 0，才认为拿到了有效数据
    static func parse(data: Data?, response: URLResponse?, error: Error?) -> ParseResult {
        if let error = error { return .failure(error.localizedDescription) }
        guard let http = response as? HTTPURLResponse else { return .failure("无响应") }
        guard let data = data, !data.isEmpty else {
            return .failure(http.statusCode == 401 ? "登录态已失效" : "空响应(\(http.statusCode))")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure("响应解析失败(\(http.statusCode))")
        }

        // 服务端错误：401 body 里同样有 data，但装的是 msg
        let serverMsg = ((obj["data"] as? [String: Any])?["msg"] as? String)
            ?? (obj["error_description"] as? String)
            ?? (obj["msg"] as? String)

        if let e = obj["error"] as? String, !e.isEmpty {
            return .failure(serverMsg ?? e)
        }
        if let code = obj["code"] as? Int, code != 0 {
            return .failure(serverMsg ?? "code=\(code)")
        }
        if http.statusCode != 200 {
            return .failure(serverMsg ?? "HTTP \(http.statusCode)")
        }
        guard let d = obj["data"] as? [String: Any] else {
            return .failure(serverMsg ?? "响应缺少 data")
        }

        let packages = d["Packages"] as? [[String: Any]] ?? []
        var total = 0.0
        var remain = 0.0
        var end: Date?
        var codes: [String] = []
        for p in packages {
            total += numAny(p["CycleTotalCapacity"])
            remain += numAny(p["CycleRemainCapacity"])
            if end == nil, let t = timeAny(p["PackageEndTime"]) { end = t }
            if let c = p["PackageCode"] as? String, !c.isEmpty, !codes.contains(c) {
                codes.append(c)
            }
        }
        return .success(BillingSnapshot(total: total, remain: remain,
                                        isPaid: (d["IsPaidUser"] as? Bool) ?? false,
                                        at: Date(), endDate: end,
                                        packageCodes: codes))
    }
}

// MARK: - 积分批次（过期明细）

/// 一笔积分的发放记录。签到给的 100 分按天各自成批，每批从发放起 30 天有效，
/// 所以「积分什么时候过期」必须按批次算，不能用某个统一到期日。
struct CreditBatch {
    var remain: Double
    var size: Double
    var endDate: Date
    var reason: String
}

struct ExpiryInfo {
    /// 剩余量不为 0 的批次里最早到期的那笔
    var nextCredits: Double
    var nextDate: Date
    var nextReason: String
    /// 还有剩余的批次数与合计，可用来和余额接口交叉校验
    var liveBatches: Int
    var totalRemaining: Double
}

/// `/billing/meter/get-user-resource-{free,paid}-packages` 的客户端。
/// 两个接口入参都是 `{PackageCodes, pageNumber, pageSize}`，返回同样的 Accounts 结构；
/// 免费用户 paid 那边恒为空，但仍要请求 —— 一旦买了加量包，积分就在 paid 里。
final class ExpiryClient {
    static let shared = ExpiryClient()
    static let freeEndpoint = URL(string: "https://www.workbuddy.cn/billing/meter/get-user-resource-free-packages")!
    static let paidEndpoint = URL(string: "https://www.workbuddy.cn/billing/meter/get-user-resource-paid-packages")!

    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
    }

    func fetch(codes: [String], completion: @escaping (ExpiryInfo?) -> Void) {
        guard !codes.isEmpty else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        BillingClient.cookieHeader { [weak self] header in
            guard let self = self, let header = header else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            var merged: [[String: Any]] = []
            let lock = NSLock()
            let group = DispatchGroup()
            for url in [ExpiryClient.freeEndpoint, ExpiryClient.paidEndpoint] {
                group.enter()
                self.session.dataTask(with: self.request(url, cookie: header, codes: codes)) { data, _, _ in
                    let accounts = ExpiryClient.accounts(from: data)
                    lock.lock(); merged.append(contentsOf: accounts); lock.unlock()
                    group.leave()
                }.resume()
            }
            group.notify(queue: .main) {
                completion(ExpiryClient.summarize(merged))
            }
        }
    }

    private func request(_ url: URL, cookie: String, codes: [String]) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://www.workbuddy.cn/", forHTTPHeaderField: "Referer")
        req.setValue("https://www.workbuddy.cn", forHTTPHeaderField: "Origin")
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        req.setValue(cookie, forHTTPHeaderField: "Cookie")
        // 分页参数不能省：缺了会直接报 invalid pagination
        let body: [String: Any] = ["PackageCodes": codes, "pageNumber": 1, "pageSize": 100]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return req
    }

    static func accounts(from data: Data?) -> [[String: Any]] {
        guard let data = data,
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let d = obj["data"] as? [String: Any] else { return [] }
        return d["Accounts"] as? [[String: Any]] ?? []
    }

    /// 从批次的 `CycleEndTime`（"2026-12-17 10:12:21"，本地时区）取到期时间。
    /// 没用 `ExpiredTime`：那个字段只在批次用完（Status 3）后才填，恰好是最没用的时机。
    private static let endFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        return f
    }()

    static func summarize(_ accounts: [[String: Any]], now: Date = Date()) -> ExpiryInfo? {
        var best: CreditBatch?
        var live = 0
        var totalRemain = 0.0

        for a in accounts {
            // 精确值优先，没有就退回整数版
            var remain = numAny(a["CycleCapacityRemainPrecise"])
            if remain == 0 { remain = numAny(a["CycleCapacityRemain"]) }
            guard remain > 0.0001 else { continue }
            guard let endText = a["CycleEndTime"] as? String,
                  let end = endFormatter.date(from: endText),
                  end > now else { continue }

            var reason = ""
            for kv in (a["AccountAttributes"] as? [[String: Any]] ?? []) {
                if (kv["Key"] as? String) == "grantReason" {
                    reason = (kv["Value"] as? String) ?? ""
                }
            }
            let batch = CreditBatch(remain: remain,
                                    size: numAny(a["CycleCapacitySize"]),
                                    endDate: end,
                                    reason: reason)
            live += 1
            totalRemain += remain
            if best == nil || end < best!.endDate { best = batch }
        }

        guard let b = best else { return nil }
        return ExpiryInfo(nextCredits: b.remain,
                          nextDate: b.endDate,
                          nextReason: b.reason,
                          liveBatches: live,
                          totalRemaining: totalRemain)
    }
}

// MARK: - 签到接口

/// `/billing/meter/checkin-activity-status` 的返回。
/// 同目录下还有个 `/billing/meter/checkin-status`，那是另一套旧接口，字段常年全是
/// false/0，只有这条 activity 接口带真实的连续天数与累计积分。
struct CheckinSnapshot {
    var active: Bool
    var todayCheckedIn: Bool
    var streakDays: Int
    var dailyCredit: Int
    var totalCredits: Int
    var startTime: Date?
    var endTime: Date?
    var themeName: String
    var activityName: String
    var at: Date

    /// 活动剩余天数，按自然日算，不含今天；已结束返回负数
    var daysLeft: Int? {
        guard let end = endTime else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day],
                                  from: cal.startOfDay(for: Date()),
                                  to: cal.startOfDay(for: end)).day
    }

    /// 累计签到天数：接口只给连续天数，累计用「累计积分 ÷ 每日积分」反推。
    /// 断过签时连续天数会小于真实累计，所以取较大值。发连续奖励时会偏大，
    /// 但当前接口的 streak_bonus_credit 恒为 0，估算与实际一致。
    var totalDays: Int {
        guard dailyCredit > 0 else { return streakDays }
        return max(streakDays, Int((Double(totalCredits) / Double(dailyCredit)).rounded()))
    }
}

final class CheckinClient {
    static let shared = CheckinClient()
    static let endpoint = URL(string: "https://www.workbuddy.cn/billing/meter/checkin-activity-status")!
    static let claimEndpoint = URL(string: "https://www.workbuddy.cn/billing/meter/daily-checkin")!

    /// 签到成功后的回执
    struct CheckinClaim {
        var credit: Int
        var streakDays: Int
    }

    private let session: URLSession
    private(set) var lastError: String?

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
    }

    enum ParseResult {
        case success(CheckinSnapshot)
        case failure(String)
    }

    private func request(_ url: URL, cookie: String) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("https://www.workbuddy.cn/", forHTTPHeaderField: "Referer")
        req.setValue("https://www.workbuddy.cn", forHTTPHeaderField: "Origin")
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
                     forHTTPHeaderField: "User-Agent")
        req.setValue(cookie, forHTTPHeaderField: "Cookie")
        req.httpBody = "{}".data(using: .utf8)
        return req
    }

    func fetch(_ completion: @escaping (CheckinSnapshot?) -> Void) {
        BillingClient.cookieHeader { [weak self] header in
            guard let self = self else { return }
            guard let header = header else {
                self.lastError = "未登录"
                DispatchQueue.main.async { completion(nil) }
                return
            }

            let req = self.request(CheckinClient.endpoint, cookie: header)

            self.session.dataTask(with: req) { data, resp, err in
                switch CheckinClient.parse(data: data, response: resp, error: err) {
                case .success(let s):
                    self.lastError = nil
                    DispatchQueue.main.async { completion(s) }
                case .failure(let m):
                    self.lastError = m
                    DispatchQueue.main.async { completion(nil) }
                }
            }.resume()
        }
    }

    /// 签到。成功返回本次拿到多少分；失败直接把服务端的 msg 交给调用方展示，
    /// 例如今天已签到就是 code=10001「今天已签到，请明天再来」。
    /// 用 (结果, 错误文案) 两个参数而不是 Result，是因为错误本身就是给人看的字符串，
    /// 没必要为了满足 `Result` 的 `Failure: Error` 再包一层。
    func claim(_ completion: @escaping (CheckinClaim?, String?) -> Void) {
        BillingClient.cookieHeader { [weak self] header in
            guard let self = self else { return }
            guard let header = header else {
                self.lastError = "未登录"
                DispatchQueue.main.async { completion(nil, "未登录，先在面板里登录一次") }
                return
            }
            let req = self.request(CheckinClient.claimEndpoint, cookie: header)
            self.session.dataTask(with: req) { data, resp, err in
                let r = CheckinClient.parseClaim(data: data, response: resp, error: err)
                DispatchQueue.main.async { completion(r.0, r.1) }
            }.resume()
        }
    }

    static func parseClaim(data: Data?, response: URLResponse?, error: Error?) -> (CheckinClaim?, String?) {
        if let error = error { return (nil, error.localizedDescription) }
        guard let http = response as? HTTPURLResponse else { return (nil, "无响应") }
        guard let data = data, !data.isEmpty else {
            return (nil, http.statusCode == 401 ? "登录态已失效" : "空响应(\(http.statusCode))")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (nil, "响应解析失败(\(http.statusCode))")
        }
        let serverMsg = obj["msg"] as? String
        // 先看业务码：重复签到返回的是 HTTP 400 + code 10001，此时 msg 才是有用的那句
        if let code = obj["code"] as? Int, code != 0 {
            return (nil, serverMsg ?? "签到失败(code=\(code))")
        }
        if http.statusCode != 200 {
            return (nil, serverMsg ?? "HTTP \(http.statusCode)")
        }
        let d = obj["data"] as? [String: Any]
        return (CheckinClaim(credit: Int(numAny(d?["credit"])),
                             streakDays: Int(numAny(d?["streak_days"]))), nil)
    }

    /// 和余额接口同样的严格校验：HTTP 200 + 无 error + code == 0 才算有效
    static func parse(data: Data?, response: URLResponse?, error: Error?) -> ParseResult {
        if let error = error { return .failure(error.localizedDescription) }
        guard let http = response as? HTTPURLResponse else { return .failure("无响应") }
        guard let data = data, !data.isEmpty else {
            return .failure(http.statusCode == 401 ? "登录态已失效" : "空响应(\(http.statusCode))")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure("响应解析失败(\(http.statusCode))")
        }
        let serverMsg = (obj["msg"] as? String) ?? (obj["error_description"] as? String)
        if let e = obj["error"] as? String, !e.isEmpty { return .failure(serverMsg ?? e) }
        if let code = obj["code"] as? Int, code != 0 { return .failure(serverMsg ?? "code=\(code)") }
        if http.statusCode != 200 { return .failure(serverMsg ?? "HTTP \(http.statusCode)") }
        guard let d = obj["data"] as? [String: Any] else {
            return .failure(serverMsg ?? "响应缺少 data")
        }

        return .success(CheckinSnapshot(
            active: (d["active"] as? Bool) ?? false,
            todayCheckedIn: (d["today_checked_in"] as? Bool) ?? false,
            streakDays: Int(numAny(d["streak_days"])),
            dailyCredit: Int(numAny(d["daily_credit"])),
            totalCredits: Int(numAny(d["total_credits"])),
            startTime: timeAny(d["start_time"]),
            endTime: timeAny(d["end_time"]),
            themeName: (d["theme_name"] as? String) ?? "",
            activityName: (d["activity_name"] as? String) ?? "",
            at: Date()))
    }
}

func timeAny(_ v: Any?) -> Date? {
    // 字符串日期必须放在数字判断之前：numAny("2026-12-31 23:59:59") 会得到 0，
    // 旧写法先 `guard n > 0` 就返回 nil 了，签到接口的 end_time 永远解析不出来
    if let s = v as? String, !s.isEmpty {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let d = df.date(from: s) { return d }
        df.dateFormat = "yyyy-MM-dd"
        if let d = df.date(from: s) { return d }
    }
    let n = numAny(v)
    guard n > 0 else { return nil }
    // 毫秒 / 秒
    if n > 1_000_000_000_000 { return Date(timeIntervalSince1970: n / 1000) }
    if n > 1_000_000_000 { return Date(timeIntervalSince1970: n) }
    return nil
}

// MARK: - 调试日志

func dbgLog(_ msg: String) {
    guard let path = ProcessInfo.processInfo.environment["POINTSBAR_LOG"] else { return }
    let line = "[login] " + msg + "\n"
    if let h = FileHandle(forWritingAtPath: path) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile()
    } else {
        try? line.write(toFile: path, atomically: true, encoding: .utf8)
    }
}


// MARK: - WebKit 预热
// 纯菜单栏 app 启动时没有 WebView，WKWebsiteDataStore 的 cookie 不会从磁盘载入内存，
// getAllCookies 会返回空。先建一个 1x1 隐藏 WebView 触发网络进程。

final class WebWarmup {
    static let shared = WebWarmup()
    private var web: WKWebView?
    private var done = false

    func warm(_ completion: @escaping () -> Void) {
        if done { completion(); return }
        if web == nil {
            let cfg = WKWebViewConfiguration()
            cfg.websiteDataStore = .default()
            let w = WKWebView(frame: NSRect(x: 0, y: 0, width: 1, height: 1), configuration: cfg)
            w.loadHTMLString("<html><body></body></html>", baseURL: nil)
            web = w
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.done = true
            completion()
        }
    }
}

// MARK: - 凭证存储
//
// 登录态 cookie 等同账号权限，不能明文躺在 UserDefaults 里。
// 优先写钥匙串；自行编译（ad-hoc 签名）没有稳定签名身份时钥匙串会拒绝，
// 这时退回 0600 权限的本地文件，保证功能不残。

enum SecretStore {
    private static let service = "app.pointsbar.session"
    private static let account = "cookie-blob"

    private static var fileURL: URL {
        let dir = URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support/PointsBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("session.bin")
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read() -> Data? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
           let d = out as? Data, !d.isEmpty {
            return d
        }
        return try? Data(contentsOf: fileURL)
    }

    static func write(_ data: Data) {
        SecItemDelete(baseQuery as CFDictionary)
        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(query as CFDictionary, nil)
        if status != errSecSuccess { dbgLog("keychain write failed status=\(status)") }
        // 同时留一份 0600 兜底：自行编译的 ad-hoc 签名每次重建都会变，
        // 钥匙串条目会因此读不出来，没兜底就得每次重新登录
        try? data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    static func clear() {
        SecItemDelete(baseQuery as CFDictionary)
        try? FileManager.default.removeItem(at: fileURL)
    }
}

// MARK: - 登录态保管（WebView 的 session cookie 不落盘，进程退出即失效）

enum CookieVault {
    /// 旧版本把 cookie 明文存在 UserDefaults，读到就顺手迁移
    private static let legacyKey = "integraSavedCookies"

    struct Saved: Codable {
        var name: String
        var value: String
        var domain: String
        var path: String
        var expires: Double
    }

    static func isOurDomain(_ d: String) -> Bool {
        d.contains("workbuddy.cn") || d.contains("codebuddy.cn")
    }

    /// 登录成功或接口成功时，抄一份登录态
    static func save(from cookies: [HTTPCookie]) {
        let list = cookies
            .filter { isOurDomain($0.domain) && !$0.value.isEmpty }
            .map { Saved(name: $0.name, value: $0.value, domain: $0.domain,
                         path: $0.path, expires: $0.expiresDate?.timeIntervalSince1970 ?? 0) }
        guard !list.isEmpty else { return }
        if let d = try? JSONEncoder().encode(list) {
            SecretStore.write(d)
            UserDefaults.standard.removeObject(forKey: legacyKey)
        }
    }

    static func saveCurrent() {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            save(from: cookies)
        }
    }

    static func clear() {
        SecretStore.clear()
        UserDefaults.standard.removeObject(forKey: legacyKey)
    }

    private static func loadBlob() -> Data? {
        if let d = SecretStore.read() { return d }
        if let old = UserDefaults.standard.data(forKey: legacyKey) {
            SecretStore.write(old)
            UserDefaults.standard.removeObject(forKey: legacyKey)
            return old
        }
        return nil
    }

    /// 启动时把上次的登录态写回 WebView cookie store
    static func restore(_ completion: @escaping (Bool) -> Void) {
        guard let data = loadBlob(),
              let list = try? JSONDecoder().decode([Saved].self, from: data),
              !list.isEmpty else {
            completion(false)
            return
        }
        let store = WKWebsiteDataStore.default().httpCookieStore
        let group = DispatchGroup()
        var restored = 0
        for c in list {
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: c.name, .value: c.value, .domain: c.domain, .path: c.path
            ]
            if c.expires > 0 { props[.expires] = Date(timeIntervalSince1970: c.expires) }
            guard let cookie = HTTPCookie(properties: props) else { continue }
            group.enter()
            store.setCookie(cookie) {
                restored += 1
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(restored > 0) }
    }
}

// MARK: - 登录窗口

final class LoginWindowController: NSWindowController, WKNavigationDelegate, WKUIDelegate, NSWindowDelegate {
    var onLoggedIn: (() -> Void)?

    private var webView: WKWebView!
    private var pollTimer: Timer?
    private var statusLabel: NSTextField!
    private var spinner: NSProgressIndicator!
    private var baseline: Set<String> = []
    private var openedAt = Date()
    private var verifying = false
    private var finished = false

    private static let ua = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    convenience init() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 820),
                           styleMask: [.titled, .closable, .resizable, .miniaturizable],
                           backing: .buffered, defer: false)
        win.title = "登录 WorkBuddy"
        win.minSize = NSSize(width: 420, height: 520)
        self.init(window: win)
        win.delegate = self
        win.isReleasedWhenClosed = false
        build()
        win.center()
    }

    private func build() {
        guard let win = window else { return }
        let container = NSView(frame: win.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 580, height: 780))

        // 顶部状态条
        let bar = NSView(frame: NSRect(x: 0, y: container.bounds.height - 44, width: container.bounds.width, height: 44))
        bar.autoresizingMask = [.width, .minYMargin]
        bar.wantsLayer = true
        bar.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        spinner = NSProgressIndicator(frame: NSRect(x: 16, y: 14, width: 16, height: 16))
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.startAnimation(nil)
        bar.addSubview(spinner)

        statusLabel = makeLabel("正在打开登录页…", size: 11, color: .secondaryLabelColor)
        statusLabel.frame = NSRect(x: 40, y: 14, width: bar.bounds.width - 240, height: 16)
        statusLabel.autoresizingMask = [.width]
        bar.addSubview(statusLabel)

        let doneBtn = NSButton(title: "我已完成登录", target: self, action: #selector(manualVerify))
        doneBtn.bezelStyle = .rounded
        doneBtn.controlSize = .small
        doneBtn.keyEquivalent = "\r"
        doneBtn.frame = NSRect(x: bar.bounds.width - 116, y: 9, width: 100, height: 24)
        doneBtn.autoresizingMask = [.minXMargin]
        bar.addSubview(doneBtn)

        let cancelBtn = NSButton(title: "取消", target: self, action: #selector(cancel))
        cancelBtn.bezelStyle = .rounded
        cancelBtn.controlSize = .small
        cancelBtn.frame = NSRect(x: bar.bounds.width - 172, y: 9, width: 50, height: 24)
        cancelBtn.autoresizingMask = [.minXMargin]
        bar.addSubview(cancelBtn)

        let line = NSBox(frame: NSRect(x: 0, y: 0, width: bar.bounds.width, height: 1))
        line.boxType = .separator
        line.autoresizingMask = [.width]
        bar.addSubview(line)

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
        if #available(macOS 11.0, *) {
            cfg.defaultWebpagePreferences.allowsContentJavaScript = true
        }
        webView = WKWebView(frame: NSRect(x: 0, y: 0,
                                          width: container.bounds.width,
                                          height: container.bounds.height - 44),
                            configuration: cfg)
        webView.autoresizingMask = [.width, .height]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.customUserAgent = LoginWindowController.ua

        container.addSubview(webView)
        container.addSubview(bar)
        win.contentView = container

        webView.load(URLRequest(url: URL(string: "https://www.workbuddy.cn/login")!))
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        NSApp.activate(ignoringOtherApps: true)
        openedAt = Date()
        finished = false
        verifying = false
        status("正在打开登录页…", busy: true)
        // 记录打开前的 cookie，只有「新增或变化」才算真的登录过
        BillingClient.sessionFingerprint { [weak self] set in
            guard let self = self else { return }
            self.baseline = set
            dbgLog("opened, baseline=\(set.count) cookies, windowVisible=\(self.window?.isVisible ?? false)")
            self.startPolling()
            // 已经登录过就不必让用户再登一次
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self = self, !self.finished else { return }
                BillingClient.checkLogin { ok in
                    guard ok, !self.finished else { return }
                    self.status("已登录，正在读取积分…", busy: false)
                    self.finish()
                }
            }
        }
    }

    private func status(_ text: String, busy: Bool) {
        statusLabel.stringValue = text
        if busy {
            spinner.startAnimation(nil)
            spinner.isHidden = false
        } else {
            spinner.stopAnimation(nil)
            spinner.isHidden = true
        }
    }

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.probeIfNeeded()
        }
    }

    private func probeIfNeeded() {
        guard !finished, !verifying else { return }
        // 刚打开的前 2 秒不判，避免残留 cookie 误触发
        guard Date().timeIntervalSince(openedAt) > 2.0 else { return }

        BillingClient.sessionFingerprint { [weak self] set in
            guard let self = self, !self.finished else { return }
            let changed = set != self.baseline
            if !changed {
                self.status("请在新窗口中完成登录（扫码或账号密码）", busy: true)
                return
            }
            self.verify()
        }
    }

    private func verify() {
        guard !finished else { return }
        verifying = true
        status("正在校验登录态…", busy: true)
        BillingClient.shared.fetch { [weak self] snap in
            guard let self = self else { return }
            self.verifying = false
            guard !self.finished else { return }
            dbgLog("verify result: \(snap != nil ? "ok" : "fail:" + (BillingClient.shared.lastError ?? "-"))")
            if snap != nil {
                CookieVault.saveCurrent()
                self.status("登录成功，正在读取积分…", busy: false)
                self.finish()
            } else {
                let msg = BillingClient.shared.lastError ?? "未知错误"
                self.status("等待登录…（当前状态：\(msg)）", busy: true)
                // 把当前 cookie 当作新基线，避免同一个无效态反复触发校验
                BillingClient.sessionFingerprint { [weak self] set in
                    self?.baseline = set
                }
            }
        }
    }

    /// 关键：先关窗、再回调，避免回调里把 controller 置 nil 后被释放又调用 close()
    private func finish() {
        guard !finished else { return }
        finished = true
        pollTimer?.invalidate()
        pollTimer = nil
        webView.stopLoading()

        let cb = onLoggedIn
        onLoggedIn = nil
        // 保住自身生命周期直到窗口关闭完成
        let keepAlive = self
        keepAlive.close()
        dbgLog("finished, closing window")
        DispatchQueue.main.async { cb?() }
    }

    @objc private func manualVerify() { verify() }

    @objc private func cancel() {
        finished = true
        pollTimer?.invalidate()
        pollTimer = nil
        close()
    }

    // MARK: 导航

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        dbgLog("didFinish url=\(webView.url?.absoluteString ?? "-")")
        webView.evaluateJavaScript("document.title + ' || ' + (document.body ? document.body.innerText.slice(0,160) : 'no-body')") { v, _ in
            dbgLog("page=\(v ?? "nil")")
        }
        // 调试：进程内截取网页快照，绕开系统录屏权限
        if ProcessInfo.processInfo.environment["POINTSBAR_LOG"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.webView.takeSnapshot(with: nil) { img, err in
                    guard let img = img,
                          let tiff = img.tiffRepresentation,
                          let rep = NSBitmapImageRep(data: tiff),
                          let png = rep.representation(using: .png, properties: [:]) else {
                        dbgLog("snapshot failed: \(err?.localizedDescription ?? "-")")
                        return
                    }
                    let path = ProcessInfo.processInfo.environment["POINTSBAR_SHOT"] ?? "/tmp/login_page.png"
                    try? png.write(to: URL(fileURLWithPath: path))
                    dbgLog("snapshot saved \(path) \(Int(img.size.width))x\(Int(img.size.height))")
                }
            }
        }
        if !finished, !verifying {
            status("请在新窗口中完成登录（扫码或账号密码）", busy: true)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        status("页面加载失败：\(error.localizedDescription)", busy: false)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        status("页面加载失败：\(error.localizedDescription)", busy: false)
    }

    /// 登录页里 target=_blank / window.open 的跳转，直接在当前窗口打开，避免点了没反应
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func windowWillClose(_ notification: Notification) {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
