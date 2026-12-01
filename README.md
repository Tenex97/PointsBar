<div align="center">
<img src="docs/icon.png" width="128" height="128" alt="PointsBar icon">
<h1>PointsBar</h1>
<a href="https://github.com/Tenex97/PointsBar/actions/workflows/ci.yml"><img src="https://github.com/Tenex97/PointsBar/actions/workflows/ci.yml/badge.svg" alt="ci"></a> <a href="https://github.com/Tenex97/PointsBar/releases/latest"><img src="https://img.shields.io/github/v/release/Tenex97/PointsBar?color=0FC29B" alt="release"></a> <img src="https://img.shields.io/badge/macOS-12%2B-1a1a1a?logo=apple&amp;logoColor=white" alt="macOS 12+"> <img src="https://img.shields.io/badge/binary-arm64%20%7C%20x86__64-0FC29B" alt="universal"> <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-3D87ED" alt="MIT"></a>
</div>

WorkBuddy 积分的 macOS 菜单栏小工具。点菜单栏图标展开面板：余额与剩余百分比、最近到期的一笔积分（数量 / 时间 / 剩余天数）、今日消耗、每日签到（今日状态 / 活动剩余天数 / 累计天数 / 累计积分，未签到时点一下卡片就直接签到，悬停会亮起一层绿色微光）、每日趋势图、按会话/按请求的用量明细、到期与低余额提醒。

![panel](docs/panel.png)

<sub>截图里的余额、会话名、日期均为**虚构示例**，由 `scripts/screenshot.sh` 用内置演示数据渲染，与本机真实用量无关。</sub>

> **非官方项目**，与 WorkBuddy / CodeBuddy 官方无关。
> 它读取本机 WorkBuddy 的数据文件，并调用一个**未公开**的计费接口——官方改动即可能失效，请自行评估风险。

## 数据来源（先看这个）

面板里的数字来自两条完全不同的通道，缺一条就会有一半是空的：

| 显示内容 | 来源 | 前提 |
|---|---|---|
| 余额 / 额度总量 / 剩余百分比 | `POST https://www.workbuddy.cn/billing/meter/get-user-resource-summary`（带你的登录态） | 在面板里登录一次 |
| 最近到期（数量 / 时间 / 剩余天数） | `POST .../get-user-resource-free-packages` 与 `.../paid-packages`，入参见下 | 同上 |
| 签到（今日是否签到 / 活动剩余 / 累计天数 / 累计积分） | `POST https://www.workbuddy.cn/billing/meter/checkin-activity-status` | 同上 |
| 每日消耗 / 区间合计 / 日均 / 趋势图 | 本机 `~/.workbuddy/workbuddy.db` 表 `session_usage.credit_json` | **必须在本机装过 WorkBuddy 并使用过** |
| 用量明细（会话 / 单次请求） | 本机 `~/.workbuddy/audit-log/*.jsonl` | 同上 |

「最近到期」为什么要单独拉一次：积分是分批发放的，签到每天给的 100 分各自成为一批、各自 30 天后过期，所以整个账号并没有一个统一的到期日。先把 summary 里的 `Packages[].PackageCode` 取出来，再调批次接口：

```
POST /billing/meter/get-user-resource-free-packages
{"PackageCodes": ["..."], "pageNumber": 1, "pageSize": 100}
```

缺 `pageNumber` / `pageSize` 会直接报 `invalid pagination`。返回的每个 `Account` 是一笔发放记录，面板取「剩余量 > 0 且 `CycleEndTime` 最早」的那笔。注意别用 `ExpiredTime`：它只在批次用完之后才填值，恰好是最没用的时机。

结论：

- **只登录、不装 WorkBuddy** → 余额卡和签到卡有数字，趋势图和明细是空的。
- 明细只来自本机日志，**多台电脑之间不汇总**；换台机器看到的消耗记录是那台机器自己的。
- 未登录时按本地消耗 + 手动校准推算余额，数字会偏，仅供参考。

## 安装

### 直接用（下载 Release）

1. 到 [Releases](../../releases/latest) 下载 `PointsBar-x.y.z.dmg`（或 `.zip`）
2. 打开 dmg，把 **PointsBar** 拖进 `Applications`
3. 首次启动被拦时：右键点图标 → **打开**，或执行
   ```zsh
   xattr -dr com.apple.quarantine /Applications/PointsBar.app
   ```
   Release 包没做 Apple 公证（需要付费开发者账号），所以首次要手动放行一次。

### 从源码编译

需要 macOS 12+ 与 Xcode Command Line Tools（`xcode-select --install`）。

```zsh
./build.sh            # 编译 arm64 + x86_64 通用二进制，打包 build/PointsBar.app
open build/PointsBar.app
./install.sh          # 安装到 ~/Applications 并尝试注册开机自启
./uninstall.sh        # 移除开机自启
```

`install.sh` 要写 `~/Library/LaunchAgents`，在受限终端里可能被拒；被拒就直接 `open` 也会正常常驻菜单栏。

## 使用

- 点菜单栏图标展开面板；**点面板外任意位置或按 Esc 收起**
- 底栏「登录」→ 内嵌 `workbuddy.cn` 登录页，扫码或账号登录一次，之后长期读取实时余额
- 「校准」手动填一个余额基准，作为未登录时的兜底
- 「设置」切换菜单栏显示（余额 / 今日消耗 / 到期天数）、刷新间隔、到期与低余额提醒

菜单栏图标是模板图，浅色自动转黑、深色转白；余额低于阈值或临期时换成警示图标。

## 隐私

- 登录态 cookie 存**钥匙串**，同时留一份 `~/Library/Application Support/PointsBar/session.bin`（`0600`，仅当前用户可读）作兜底——自行编译的 ad-hoc 签名每次重建都会变，钥匙串会拒绝新的二进制，没有兜底就得每次重新登录。
- 旧版本存在 UserDefaults 里的明文 cookie 会在首次启动时自动迁移走并删除。
- 只向 `workbuddy.cn` 发请求，不向任何第三方上传数据。
- 对 WorkBuddy 的文件只读，不写入、不修改。

## 实现备注

- 余额没有走客户端 token：token 以 AES-256-GCM 信封存在 `~/Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop.info`，密钥由原生模块运行时提供、不落盘，外部解不出。改用网页登录态。
- 「是否已登录」以**接口真实返回**为准（HTTP 200 且无 `error`），不看本地有没有残留 cookie——过期 cookie 曾导致误判。
- WebView 的 session cookie 是内存级，进程退出即丢；纯菜单栏 app 启动时没有 WebView 时 `WKWebsiteDataStore` 也不会把磁盘 cookie 载入内存，所以启动时先建一个 1×1 隐藏 WebView 预热再读。
- 面板是自绘的无边框 `NSPanel`，不是 `NSPopover`。后者会给内容外套一层 13pt 的毛玻璃 chrome，系统框与内容视图各算一套坐标，一旦不同步就会在顶部/右侧露出半透明窄条。自绘面板窗口尺寸 == 内容尺寸，圆角 13pt、0.5pt 描边、透明角 + 系统阴影。
- 窗口层级用 `.floating`，低于系统截图（⌘⇧4）遮罩层，截图时不会浮在选区上面变成双层错位。

## 打包与发布

本地出发布件（zip + dmg + SHA256SUMS）：

```zsh
VERSION=1.1.0 ./scripts/package.sh          # 产物在 dist/
SKIP_DMG=1 VERSION=1.1.0 ./scripts/package.sh   # 只出 zip
```

发版走 GitHub Actions，打 tag 即自动跑：

```zsh
git tag v1.1.0 && git push origin v1.1.0
```

`.github/workflows/release.yml` 会：在 `macos-15` 上编译 universal → 注入 tag 版本号 → 签名 → 出 zip/dmg → 上传 Actions artifact → 建 GitHub Release（Release notes 自动生成）。也可以在 Actions 页面 `Run workflow` 手动指定版本号。

`.github/workflows/ci.yml` 在每次推 `main` 或开 PR 时跑同样的构建做回归验证，产物留在 artifact（7 天）。

### 可选：签名与公证

不配任何 secret 时打的是 **ad-hoc 签名 + 未公证**包，别人下载后需手动放行（见上文）。想让用户双击就能开，需要 Apple 开发者账号，然后在仓库 `Settings → Secrets and variables → Actions` 里配：

| Secret | 说明 |
|---|---|
| `MACOS_SIGN_IDENTITY` | 如 `Developer ID Application: 你的名字 (TEAMID)` |
| `MACOS_CERT_P12` | 导出的 `.p12` 证书，`base64 -i cert.p12 \| pbcopy` 后的单行内容 |
| `MACOS_CERT_PASSWORD` | 导出 `.p12` 时设的密码 |
| `APPLE_ID` / `APPLE_TEAM_ID` / `APPLE_APP_PASSWORD` | 公证用；`APPLE_APP_PASSWORD` 是 appleid.apple.com 生成的 App 专用密码 |

六个都齐了才会走「Developer ID 签名 → notarytool 公证 → staple」，缺任意一项自动回退到 ad-hoc，构建不会失败。

## 目录

```
Sources/Core.swift     数据层：sqlite 查询、审计日志索引、日聚合、会话聚合、余额推算
Sources/Billing.swift  计费与签到接口客户端、网页登录窗口、凭证存储
Sources/UI.swift       菜单栏、面板、图表、明细表、设置窗口、通知
Sources/main.swift     入口
Sources/Demo.swift     文档截图用的虚构数据（仅 POINTSBAR_DEMO 下生效）
tools/MakeIcon.py      生成 AppIcon.icns（需要 Pillow）
scripts/package.sh     出 zip/dmg/SHA256，CI 与本地共用
scripts/screenshot.sh  用虚构数据重新生成 docs/panel.png
build.sh               编译 + 打包 .app
install.sh             安装与开机自启
.github/workflows/     release.yml（打 tag 发版）、ci.yml（推 main / PR 回归）
```

## 已知限制

- 依赖未公开接口，官方改动即失效，不做可用性承诺。
- 签到接口只返回**连续**签到天数和累计积分，「累计签到天数」是按 `累计积分 ÷ 每日积分` 反推的。目前每日固定 100 分、无连续奖励，算出来与实际情况一致；将来若加连续签到奖励，这个数字会偏大。
- 「最近到期」按批次的 `CycleEndTime` 计算，取剩余量大于 0 的批次里最早到期的那笔。签到积分是每天一批、30 天有效，所以这个日期通常远早于「套餐总量到期」。同一账号下可能同时存在十几笔有效批次，面板只展示最早的一笔，不做逐笔列表。
- 消耗日期以审计日志为准，日粒度；首次启动要扫历史日志（十几 MB），约 1–2 秒，之后增量更新。
- 明细是单次请求粒度，只有积分、时间与所属会话；接口不返回 token 输入/输出拆分。
- 登录窗是内嵌 WKWebView，微信扫码在 iframe 里加载，首次出码可能要 1–2 秒。
- 偏好设置与校准历史在 `~/Library/Preferences/cn.local.integra.bar.plist`（Bundle ID 沿用早期代号，未改，避免升级丢配置）。

## License

MIT，见 [LICENSE](LICENSE)。自用、修改、二次开发、商用都可以，保留版权声明即可。图标为自绘，未使用 Apple SF Symbols 素材。
