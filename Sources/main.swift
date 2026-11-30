import Cocoa

/// 单实例保护。
///
/// 通过 `open` 打开 app 时，LaunchServices 保证只有一个实例；但 LaunchAgent、
/// 终端里直接执行二进制、以及安装脚本里的 `open` 都会绕过这层保证。两个进程
/// 各建一个状态项，菜单栏就会出现两个图标 —— 看着像数字重复，其实是两个 app。
///
/// 为什么用文件锁而不是 `NSRunningApplication` 检查：后者依赖 LaunchServices
/// 的记账，直接执行二进制时结果并不可靠。flock 由内核维护，进程退出（包括崩溃）
/// 时自动释放，不会留下需要人工清理的死锁。
private var instanceLock: Int32 = -1

private func claimSingleInstance() {
    let env = ProcessInfo.processInfo.environment
    // 截图 / 调试模式是离屏渲染，不建状态项，也不该和日常实例抢锁
    if env["POINTSBAR_DEMO"] != nil || env["POINTSBAR_SHOW"] != nil || env["POINTSBAR_DUMP"] != nil {
        return
    }

    let dir = ("~/Library/Application Support/PointsBar" as NSString).expandingTildeInPath
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let path = dir + "/instance.lock"

    let fd = Darwin.open(path, O_CREAT | O_RDWR, 0o600)
    // 拿不到锁文件时宁可放行，也不要把 app 拦在门外
    guard fd >= 0 else { return }

    if flock(fd, LOCK_EX | LOCK_NB) != 0 {
        // 已有实例在跑：请它把面板露出来，然后安静退出
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("cn.local.integra.bar.activate"),
            object: nil,
            userInfo: nil,
            deliverImmediately: true)
        exit(0)
    }
    // 故意保持打开：锁随进程生命周期存在，进程结束由内核释放
    instanceLock = fd
}

claimSingleInstance()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
