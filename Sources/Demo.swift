import Cocoa

/// 文档截图用的**虚构数据**。
///
/// 只有设置环境变量 `POINTSBAR_DEMO` 时才会走到这里，正常运行路径完全不碰它。
/// README 里的面板截图由 `./scripts/screenshot.sh` 用这份数据渲染，
/// 数值、会话名称、日期全部编造，与任何真实账号无关。
enum DemoData {

    static func snapshot(now: Date = Date()) -> Snapshot {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 1
        let today = cal.startOfDay(for: now)

        // 30 天日消耗，最后 7 个是面板默认展示的那一周
        let series: [Double] = [
            14.2, 8.6, 0, 22.4, 31.7, 12.9, 46.3,
            5.2, 18.8, 27.6, 9.4, 0, 33.1, 15.8,
            41.6, 7.3, 19.2, 0, 26.4, 11.7, 38.5,
            6.9, 24.3,
            13.2, 29.8, 96.4, 21.6, 118.9, 25.2, 63.4,
        ]

        let days: [DailyStat] = series.enumerated().map { i, spent in
            let back = series.count - 1 - i
            let date = cal.date(byAdding: .day, value: -back, to: today) ?? today
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            // 请求数与消耗大致同比例，避免出现「花了钱但 0 次请求」的怪数据
            let requests = spent <= 0 ? 0 : max(1, Int((spent / 3.4).rounded()))
            return DailyStat(key: f.string(from: date), date: date,
                             spent: spent, gained: 0, requests: requests)
        }

        // 会话：标题、总消耗、次数、最近一次是几天前
        let seeds: [(title: String, spent: Double, count: Int, daysAgo: Int)] = [
            ("产品需求评审纪要", 268.42, 28, 0),
            ("月度经营数据报表", 214.65, 24, 1),
            ("公众号推文改写", 152.30, 19, 2),
            ("接口联调问题排查", 96.18, 12, 4),
            ("培训课件大纲整理", 58.85, 9, 6),
        ]

        var sessions: [SessionStat] = []
        var records: [UsageRecord] = []
        for (idx, seed) in seeds.enumerated() {
            let sid = "demo-session-\(idx + 1)"
            let per = seed.spent / Double(seed.count)
            let last = cal.date(byAdding: .day, value: -seed.daysAgo, to: today)?
                .addingTimeInterval(9 * 3600 + Double(idx) * 1500) ?? now
            for n in 0..<seed.count {
                records.append(UsageRecord(
                    requestId: "\(sid)-req-\(n + 1)",
                    sessionId: sid,
                    credit: (per * 100).rounded() / 100,
                    date: last.addingTimeInterval(-Double(n) * 5400),
                    title: seed.title))
            }
            sessions.append(SessionStat(id: sid, title: seed.title,
                                        spent: seed.spent, count: seed.count, last: last))
        }

        var snap = Snapshot()
        snap.records = records
        snap.recent = records.sorted { $0.date > $1.date }
        snap.days = days
        snap.sessions = sessions.sorted { $0.spent > $1.spent }
        snap.totalSpent = days.reduce(0) { $0 + $1.spent }
        snap.todaySpent = series.last ?? 0
        snap.monthSpent = snap.totalSpent
        // 1326.5 / 3000 = 44%
        snap.balance = 1326.5
        snap.balanceIsLive = true
        snap.totalQuota = 3000
        snap.isPaidUser = true
        snap.sessionCountToday = 3
        // 签到卡也用编造值：连续 12 天、累计 18 天、共 1800 积分
        snap.checkin = CheckinSnapshot(
            active: true,
            todayCheckedIn: true,
            streakDays: 12,
            dailyCredit: 100,
            totalCredits: 1800,
            startTime: cal.date(byAdding: .day, value: -60, to: today),
            endTime: cal.date(byAdding: .day, value: 28, to: today),
            themeName: "Buddy加油站",
            activityName: "Buddy应用",
            at: today)
        // 最近一笔过期：9 天后到期、剩 86.5 分（比整笔 100 少一点，像用掉了零头）
        snap.expiringCredits = 86.5
        snap.expiringDate = cal.date(byAdding: .day, value: 9, to: today)?
            .addingTimeInterval(10 * 3600 + 12 * 60)
        snap.expiringReason = "Buddy 加油站签到"
        snap.liveBatches = 11
        // 固定成「今天 09:41」，不让截图带上生成时刻
        snap.updatedAt = today.addingTimeInterval(9 * 3600 + 41 * 60)
        return snap
    }
}
