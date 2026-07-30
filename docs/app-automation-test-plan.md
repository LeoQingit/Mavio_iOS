# Mavio 全 App 自动化测试方案

## 1. 目标

本方案用于建立一套覆盖 Mavio 主要用户旅程、业务状态、系统能力和真实后端契约的自动化测试体系，并能在 Pull Request、夜间构建和发布前验收中持续运行。

这里的“覆盖整个 App”指：

- 所有 P0/P1 用户旅程都有自动化保护；
- 每个业务功能的正常、失败、取消、恢复和账户隔离路径都有对应测试；
- 摄像头、麦克风、相册、后台恢复等系统边界在真机上验证；
- 网络协议、认证生命周期和真实后端分别有确定性测试与端到端验收；
- 测试失败能够提供 `xcresult`、截图、日志和必要的视频，便于定位。

它不等于追求 100% 行覆盖率。UI 动画、系统框架内部实现和不可控第三方行为以用户旅程、状态覆盖与契约覆盖衡量，核心领域逻辑才使用代码覆盖率门禁。

## 2. 当前基线与主要缺口

### 2.1 已有能力

仓库已经具有较强的内部测试基础：

- `MavioTests` 是 App 单元/集成测试 Target，覆盖认证、账户状态、录制、分析、剪辑、积分和网络装配等逻辑；
- `MavioInteractionUITests` 是现有 UI Testing Target，使用 `XCUIApplication` 验证真实手势交互；
- shared scheme `Mavio.xcodeproj/xcshareddata/xcschemes/Mavio.xcscheme` 已同时包含 `MavioTests` 和 `MavioInteractionUITests`；
- `Packages/MavioNetwork/Tests` 覆盖网络客户端、认证、协议和错误映射；
- `Packages/MavioTennisAnalysis/Tests` 覆盖分析核心、音频和视频剪辑；
- `Tools/MavioBackendSmoke/Tests` 覆盖后端 smoke 工具；
- 已有真实后端 CORE/EXTENDED 生命周期方案，并验证了固定验证码 `037941`；
- 已有 DEBUG-only automation launch contract、本地认证 fixture、稳定 accessibility
  identifier 和可重复的 Simulator UI smoke runner。

真实后端的环境变量、执行命令、清理策略和 CORE/EXTENDED 详细定义继续以
[网络真实后端测试方案](network-real-backend-test-plan.md) 为准；本文负责把它放进全 App 测试体系。

### 2.2 结构化测试库存快照（2026-07-23）

以下数字来自 Xcode 26.6/SwiftPM 的测试发现结果，不是按源码文本估算：

| 测试集合 | 类型与执行边界 | 已发现测试 | 当前自动 CI 边界 |
| --- | --- | ---: | --- |
| `MavioTests` | Xcode unit-test Target；包括 App 单元/集成测试及需要真实后端配置的 XCTest suite | 1,397 | `app-unit.yml` 通过 canonical runner 全量运行；network workflow 仍保留 213 项网络专项边界 |
| `MavioInteractionUITests` | Xcode UI-testing Target；通过 `XCUIApplication` 启动 App 并执行真实黑盒旅程/手势 | 11 | `app-ui-smoke.yml` 通过 canonical runner 在一次性 Simulator 上全量运行该 Target |
| `MavioNetworkTests` | Swift Package 单元/契约测试 | 674 | `app-unit.yml` 和 `network-unit.yml` 均通过各自 canonical runner 全量运行 |
| `MavioTennisAnalysis` 三个测试 Target | Swift Package 分析、音频、剪辑测试 | 29 | `app-unit.yml` 通过 canonical runner 全量运行 |
| `MavioBackendSmokeTests` | Swift Package smoke 工具单元测试 | 27 | `app-unit.yml` 和 `network-unit.yml` 均通过各自 canonical runner 全量运行 |

机器可读 evidence 保存在
[`app-automation-test-inventory.json`](app-automation-test-inventory.json)。它是使用文件中
记录的 toolchain 在 2026-07-23 生成的审计快照，不会假装持续动态发现；新增、删除或重命名
测试集合时，必须重新运行下列结构化发现命令并在同一个变更中更新 evidence 和本表。
`Scripts/validate-app-automation-plan.rb` 负责核对本表的正向 Target 行、count 与 evidence
一致，并 fail closed 地核对工程 Target、scheme `TestAction` 和真实交互测试源码。

Evidence 的 `sourceFingerprint` 是对下列输入按仓库相对路径确定排序后，以
`SHA-256(path-length:path + content-length:content)` 累积得到的摘要：

- `project.pbxproj`、shared `Mavio.xcscheme` 和全仓 `**/*.xctestplan`；
- `MavioTests`、`MavioInteractionUITests` 及三个 Package `Tests` 目录内的全部普通文件，
  包括 Swift 源码、JSON fixture、资源和未来新增的其他测试输入；
- `Packages/MavioNetwork/Package.swift`、`Packages/MavioTennisAnalysis/Package.swift`
  和 `Tools/MavioBackendSmoke/Package.swift`；
- `.github/workflows/**/*` 中全部普通文件，以及从这些 workflow 开始、根据文件内容中的
  仓库相对 `Scripts/...` 引用递归可达且实际存在的脚本。Fingerprint 明确排除
  `validate-app-automation-plan.rb` 及其 probe，避免 evidence 与负责验证 evidence 的实现
  自绑定；新增 workflow 本身仍会立即使旧 evidence 失效，其引用 runner 在 evidence
  刷新后也会持续受摘要保护。

Validator 每次重算该值；这些输入变化而 evidence 未刷新都会失败，并要求重跑结构化发现，
因此 Markdown 与 JSON 不能作为两份同时陈旧的数据一起 GREEN。Evidence 还记录并校验本次
Xcode 发现的 `xcodeDisabledTests=0`。Fingerprint 只证明上述测试发现输入及 CI 选择边界
未改变，不替代 Xcode/SwiftPM 的结构化发现，不验证 workflow 实际执行结果、真实后端可用性
或物理设备验收，也不从源码文本推断 test count。

Canonical runner `Scripts/run-app-unit-tests.sh` 在 Simulator 枚举、Xcode/SwiftPM 测试发现
和测试执行之前强制运行该 validator，并把结果保存在
`preflight/inventory-validation.log`。Validator、inventory 缺失、evidence 无效或
fingerprint 陈旧都会立即终止；coverage runner 复用同一 canonical runner，因此继承同一
fail-closed preflight，不能在 coverage 模式绕过。Runner 的内部 phase CLI 入口也会先执行
相同的固定 validator，不能绕过主入口；四个 phase 全部成功后、输出最终 summary 和返回 0
之前，还会再次校验并保存 `postflight/inventory-validation.log`。因此测试期间持续存在的
测试源码、Package、scheme、test plan、workflow 或 workflow-reachable runner 漂移会使
本次 gate 非零。Coverage wrapper 只会在 canonical unit gate 成功后调用
`xcodebuild -version` 和 `swift --version`，stale inventory 不能提前触发这些工具。
每个 coverage run directory 必须不存在或为空，避免复用旧 `.xcresult`；unit preflight
开始时删除精确 success marker，校验成功后再原子写入
`preflight/inventory-validation.success`。Coverage 只有看到本次 unit directory 的 marker
才允许调用 version 工具或导出 coverage。Coverage 在 provenance capture 前还会通过
canonical runner 的固定 `__validate_inventory` 入口预检，所以初始 stale inventory 不会
间接触发 `xcrun`；旧 bundle 和旧 marker 不能伪造本次 evidence。Coverage log path
必须是真实目录，不能是指向空目录、非空目录或不存在目标的 symlink。Runner 在空目录内以
原子 `mkdir .app-coverage-run.lock` 取得本次 ownership；正常 EXIT 只移除自己的空 lock
目录，不删除 artifact。并发运行或异常遗留 lock 都会在任何测试/provenance 工具前失败。

Xcode Target 的结构化发现命令及输出统计如下；目标 Simulator 可按 runner
实际安装版本替换，但不能改用源码正则来推断测试数量：

```bash
inventory_dir="$(mktemp -d "${TMPDIR:-/tmp}/mavio-app-test-inventory.XXXXXX")"
trap 'rm -rf "$inventory_dir"' EXIT
inventory_json="$inventory_dir/xcode-tests.json"

xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' \
  -enumerate-tests \
  -test-enumeration-style flat \
  -test-enumeration-format json \
  -test-enumeration-output-path "$inventory_json" \
  CODE_SIGNING_ALLOWED=NO

ruby -rjson -e '
  data = JSON.parse(File.read(ARGV.fetch(0)))
  values = data.fetch("values")
  ids = values.flat_map { |value| value.fetch("enabledTests") }
            .map { |test| test.fetch("identifier") }
  ids.group_by { |identifier| identifier.split("/").first }.sort.each do |target, tests|
    puts "#{target}=#{tests.length}"
  end
  puts "xcodeDisabledTests=#{values.sum { |value| value.fetch("disabledTests").length }}"
' "$inventory_json"
```

提交前刷新使用结构化 evidence：`MavioTests` 发现 1,397 项，
两次连续 UI gate 均发现并执行 11 项 `MavioInteractionUITests`，Xcode disabled tests
为 0。
三个 Swift Package 使用各自的公开发现命令：

```bash
swift test --package-path Packages/MavioNetwork list | tee /tmp/mavio-network-tests.txt
swift test --package-path Packages/MavioTennisAnalysis list | tee /tmp/mavio-tennis-analysis-tests.txt
swift test --package-path Tools/MavioBackendSmoke list | tee /tmp/mavio-backend-smoke-tests.txt
wc -l /tmp/mavio-network-tests.txt /tmp/mavio-tennis-analysis-tests.txt /tmp/mavio-backend-smoke-tests.txt
```

本次输出依次为 674、29、27。

因此当前每次 PR 的 deterministic canonical unit gate 合计为
`1397 + 674 + 29 + 27 = 2127` 项测试；该数字不包含独立的 11 项
`MavioInteractionUITests` 黑盒 UI 测试。对应结构化字段为
`canonicalDeterministicCount=2127`，validator 会强制它等于上述四个非 UI collection
之和，并与本方案一致。

P0 已验收的历史 checkpoint 保持不变：干净 checkout、唯一输出目录、完整执行 2,069 项、
5 个明确的真实后端 skip、discovery/result 一致、0 failure，以及有效的 61.72%
coverage（26,691/43,248，105 个产品文件）。2,069 是 P1 新增测试前的 P0 历史执行证据，
不是当前 inventory，不能用于替代上面的 2,127 项当前发现结果。

### 2.3 现有黑盒 UI 测试清单

`MavioInteractionUITests` 当前发现 11 项测试。其中
`InteractiveSwipeBackTests.swift` 保留 8 项手势测试：

- 短距离边缘拖拽停留在当前页；
- 达到阈值的边缘拖拽只返回一层；
- 根页面边缘拖拽不发生返回；
- 垂直边缘拖拽不发生返回；
- 非边缘水平拖拽不发生返回；
- 连续返回在根页面停止；
- Clips Summary 短拖拽保持当前页；
- Clips Summary 完整拖拽返回上一级。

P1 另外落地 3 条关键 `XCUIApplication` 黑盒旅程：

- 未登录冷启动，终止后再次启动仍停留在认证入口；
- 固定本地账户登录、进入 Home、切换 Profile、重启恢复、退出，以及错误密码恢复；
- 使用 DEBUG-only 本地注册/重置 fixture 完成注册、退出、错误验证码恢复、
  输入固定验证码 `037941` 重置密码，并用新密码重新登录。

`037941` 在这条 P1 UI 旅程中仅是用户授权的公开本地 fixture，用于注册和重置，
不连接真实后端，也不作为登录密码。现有 11 项 UI 测试仍未覆盖录制、分析、Clips
等 P2/P3 主旅程。`MavioTests/MavioUITests.swift` 虽然文件名包含 `UITests`，仍属于
unit-test Target，且没有使用 `XCUIApplication`，库存中不能把它计入黑盒 UI 测试。

2026-07-24 在 Leo 的 iPhone 15 Pro Max / iOS 26.5.2 上完成 P1 核心真机 smoke：
清理诊断探针后重新构建并串行执行上述 3 条关键旅程，结果为
`executed=passed=3`、`skip=0`、`failure=0`。此前第一次完整 Target 真机执行为
7 passed / 4 failed：除 3 项 committed swipe 外，注册/重置在系统通知打断后的
键盘输入检查处失败；第二次完整执行为 8 passed / 3 failed，注册/重置通过，只剩
相同 3 项 committed swipe。随后清洁构建的核心旅程 3/3 通过，因此首次注册失败保留
为待观察的真机 UI 稳定性信号，不归入系统边缘手势限制，也不静默删除。

两次完整执行均稳定暴露物理设备 XCTest 的边缘事件注入限制：8 项 swipe-back 中
5 项非提交手势通过，相同 3 项需要触发系统 `UIScreenEdgePanGestureRecognizer` 的
提交手势未收到 begin 回调；同一 DEBUG fixture 中，人工从左边缘滑动可由 Level 3
正常返回 Level 2。故这 3 项不归类为 App 故障，也不通过改坐标、阈值或条件 skip
伪装为真机自动通过：Simulator 继续全量自动执行 8 项手势测试，真机 P1 smoke
自动执行 3 条核心业务旅程，系统边缘手势保留人工验收。

### 2.4 当前 CI 边界与执行类型

- `.github/workflows/app-unit.yml` 是全 App deterministic PR 门禁：unit job 通过
  `Scripts/run-app-unit-tests.sh` 先校验 inventory fingerprint，再全量运行当前 2,127 项
  canonical tests；coverage job
  通过 `Scripts/run-app-coverage.sh` 复用同一 runner 并导出完整 App coverage evidence；
- 本地 branch-protection verifier 已把 `App deterministic unit gate` 和
  `App coverage baseline` 声明为 required contexts，并通过 `.github/CODEOWNERS`
  保护 App 自动化 trust root；远端 `main` 尚未启用这两项 required checks、
  up-to-date branch policy 和 CODEOWNERS review，因此它们仍是 P0-04 的人工配置门槛，
  不能表述为已经阻止远端合并；
- `.github/workflows/network-unit.yml` 继续作为网络专项门禁：App 阶段通过两个
  `-only-testing` 过滤器运行 213/1,397 项 `MavioTests`；Package 阶段运行全部
  `MavioNetworkTests` 和 `MavioBackendSmokeTests`；
- 同一 workflow 的 coverage 阶段全量覆盖 `MavioNetworkTests`，App coverage 只选择
  `MavioTests/NetworkWiringTests`；
- `.github/workflows/network-real-backend.yml` 仅支持手动 `workflow_dispatch`，运行
  网络真实后端 runner；iOS App 侧选择 `MavioTests` 中四个真实后端 suite，仍不是
  `XCUIApplication` UI Target；CORE/EXTENDED 的选择和跳过规则见真实后端专项方案；
- `.github/workflows/app-ui-smoke.yml` 是 P1 Simulator UI PR 门禁：先校验当前
  inventory，再由 `Scripts/run-app-ui-smoke.sh` 创建并清理一次性 Simulator，
  全量发现和执行 11 项 `MavioInteractionUITests`，并校验 discovery/result 集合一致、
  0 failure/skip/unknown，保存 `xcresult`、截图/层级附件、日志和结构化 summary；
- 当前 workflow 没有物理 iPhone runner。P1 的 3 条核心业务旅程已在已授权 Leo
  真机上通过本地 `xcodebuild` 自动执行，但仍不是 CI 门禁；真机上手动执行过的真实
  后端生命周期和系统边缘返回属于物理设备验收证据。相机、麦克风、相册和系统中断
  仍没有自动真机覆盖。

### 2.5 缺口

- P1 Simulator 门禁已覆盖未登录启动、登录/会话恢复、Home、Profile、
  本地注册/重置和原有 swipe-back，但还不是全 App 用户旅程覆盖；
- 缺少导入/录制、分析、剪辑和导出等 P2/P3 完整用户旅程；
- P1 已有稳定的 DEBUG-only 自动化启动协议和认证 fixture；媒体场景种子数据与
  系统权限预置策略仍待 P2/P3 落地；
- 摄像头、麦克风、横竖屏、中断、后台恢复、低存储等能力尚未形成真机测试矩阵；
- unit/coverage/UI smoke 已有结构化结果和失败证据；跨真机、媒体与真实后端层的
  统一 flaky 管理和发布门禁规则仍待建立。

## 3. 测试边界（实施前确认）

测试应只通过可观察的公共行为验证产品，不直接依赖私有字段或实现细节。建议固定以下六个测试缝：

| 测试缝 | 验证对象 | 允许的入口 | 不验证 |
| --- | --- | --- | --- |
| S1 领域/Package | 状态机、算法、协议、格式化 | public/internal API + `@testable` | SwiftUI 布局细节 |
| S2 Feature Model | 用户动作到状态/副作用 | Feature Model、Service protocol | 私有方法调用次数 |
| S3 App 集成 | 依赖装配、持久化、账户隔离、路由 | Composition root、持久化目录、公开通知 | View 内部层级 |
| S4 黑盒 UI | 用户可见文案、控件、导航和结果 | `XCUIApplication` + accessibility identifier | Swift 类型和对象地址 |
| S5 系统/真机 | 相机、麦克风、相册、方向、后台和存储 | iOS 公共系统行为 | 模拟器伪造硬件结论 |
| S6 真实后端 | API 契约和完整账户生命周期 | 测试环境 API | 将后端可用性当作所有 PR 的前置条件 |

后续写测试时遵循 TDD：先写一个失败的行为测试，确认失败原因，再实现最小修复并重构。
P1 已按上述六个测试缝完成；P2 及后续阶段继续沿用这些默认边界。

## 4. 分层策略

| 层级 | 内容 | 默认环境 | 触发频率 | 目标时长 |
| --- | --- | --- | --- | --- |
| L0 静态门禁 | 编译、Swift 并发检查、资源/配置校验 | macOS runner | 每次 PR | 5 分钟内 |
| L1 单元/组件 | Package、状态机、Feature Model、View presentation | macOS + iOS Simulator | 每次 PR | 10 分钟内 |
| L2 App 集成 | 依赖装配、持久化、账户切换、媒体管线、URLProtocol 替身 | iOS Simulator | 每次 PR | 15 分钟内 |
| L3 黑盒 UI | P0/P1 用户旅程和错误恢复 | iOS Simulator | PR smoke + nightly full | smoke 15 分钟内 |
| L4 系统能力 | 相机、麦克风、相册、方向、中断、后台和性能 | 物理 iPhone | nightly/release | 30 分钟内 |
| L5 真实后端 | 注册、验证码、登录、重置、上传/查询/清理 | Simulator 或物理 iPhone | 手动/nightly/release | 20 分钟内 |

原则：尽量在最低且稳定的层级发现问题。相同规则不需要在每层重复穷举；UI 层只覆盖关键旅程和少量代表性失败，组合爆炸留给 L1/L2。

## 5. 全功能覆盖矩阵

状态说明：`已有` 表示仓库已有相应测试基础；`补充` 表示需要扩展；`新建` 表示当前缺失。

| 功能域 | 必测行为 | L1/L2 | L3 模拟器 | L4 真机 | L5 后端 |
| --- | --- | --- | --- | --- | --- |
| 启动与会话 | launch gate、未登录/已登录、token 恢复、过期、账户切换 | 补充 | 新建 | 抽样 | 已有/补充 |
| 注册 | 表单校验、发送验证码、`037941`、成功页、重复账户、失败重试 | 已有/补充 | 新建 | - | 已有 |
| 登录 | 正常、错误密码、网络错误、重复点击、注销后重登 | 已有/补充 | 新建 | 抽样 | 已有 |
| 忘记密码 | 发送验证码、重置、旧密码失效、新密码登录 | 已有/补充 | 新建 | - | 已有 |
| Home | 空态、会话列表、进度、失败、完成、删除、路由恢复 | 已有/补充 | 新建 | - | 补充 |
| 视频导入 | picker 打开/取消、有效资产、无效资产、超大文件、权限变化 | 补充 | 新建 | 抽样 | 补充 |
| 录制引导 | tripod/height/zoom/reminders、前后翻页、跳过、已读状态 | 已有 | 新建 | 抽样 | - |
| 录制入口 | 相机/麦克风权限、设置返回、硬件不可用、空间不足 | 已有/补充 | 替身场景 | 新建 | - |
| 相机录制 | 初始化、预览、开始/停止、横屏、关闭、失败、中断 | 已有/补充 | 不作硬件结论 | 新建 | - |
| 分析管线 | 下载、准备、分析进度、完成、失败、取消、重试 | 已有/补充 | 新建 | 抽样 | 补充 |
| 后台恢复 | 杀进程重启、后台/前台、断网恢复、账户变化、陈旧任务 | 已有/补充 | 新建 | 新建 | 抽样 |
| Clips | 原片/片段播放、选中、多选、删除、下载、拼接、任务失败重试 | 已有/补充 | 新建 | 播放抽样 | 补充 |
| 导出相册 | 首次授权、拒绝、受限、成功保存、失败恢复 | 补充 | 替身场景 | 新建 | - |
| Profile | 用户信息、统计、邀请码复制、录制提示、About、积分入口 | 已有/补充 | 新建 | - | 补充 |
| Credits | 余额、分页、轮询、提示、前后台、账户隔离、失败重试 | 已有 | 新建 | 抽样 | 补充 |
| 退出登录 | 分析暂停、本地凭据清理、返回认证页、重新登录 | 已有 | 新建 | 抽样 | 已有 |
| 删除账户 | 二次确认、取消、成功、失败、残留清理、删除后不可登录 | 已有/补充 | 新建 | 抽样 | 已有/补充 |
| 网络横切 | 超时、离线、5xx、401、刷新竞争、重试、取消、日志脱敏 | 已有 | 代表场景 | 网络切换 | 已有 |
| 可访问性 | identifier、label、VoiceOver 顺序、动态字体、对比度 | 补充 | 新建 | 抽样 | - |
| 视觉与布局 | 小屏/大屏、深色、横竖屏、弹窗/Toast/键盘遮挡 | 已有 fixture | 新建快照 | 抽样 | - |
| 性能与稳定性 | 启动、内存、长视频、发热、连续录制/分析、崩溃/hang | 补充 | 基准 | 新建 | 抽样 |

## 6. P0 端到端用户旅程

以下旅程全部通过，才称为“核心 App 自动化覆盖完成”。

### E2E-01 首次启动与登录

1. 清空测试数据并启动 App；
2. 验证进入认证入口；
3. 输入已有测试账户并登录；
4. 验证进入 Home，Profile 展示当前账户；
5. 终止并重启 App，验证会话恢复。

### E2E-02 注册、验证码与重置密码

1. 使用唯一邮箱注册；
2. 输入测试环境固定验证码 `037941`；
3. 验证注册成功并进入 App；
4. 退出后执行忘记密码；
5. 再次输入 `037941`，设置新密码；
6. 验证旧密码失败、新密码成功；
7. 清理测试账户。

### E2E-03 导入视频到分析完成

1. 登录并选择仓库提供的短视频资产；
2. 启动分析；
3. 验证下载、准备、分析等进度状态；
4. 验证完成后自动或手动进入 Clips；
5. 重启 App，验证完成态和结果仍存在。

### E2E-04 录制到分析完成

1. 从 Home 进入录制；
2. 完成或跳过录制引导；
3. 授予相机和麦克风权限；
4. 横屏录制短视频并停止；
5. 验证草稿落盘、进入分析并最终生成片段。

该旅程必须在物理 iPhone 上执行；模拟器只验证替身场景、路由和提示，不对相机能力作通过结论。

### E2E-05 Clips 播放与导出

1. 打开已完成的 session；
2. 播放原片和单个片段；
3. 多选片段并执行下载/拼接；
4. 保存到相册；
5. 验证成功反馈和任务队列收敛；
6. 删除一个片段并验证持久化结果。

### E2E-06 中断与恢复

分别在下载、准备、分析、剪辑任务中：

1. 将 App 切到后台并恢复；
2. 终止进程并重启；
3. 临时断网并恢复；
4. 验证不会重复提交、串号、丢失终态或卡在假进度。

### E2E-07 会话失效与账户隔离

1. 在账户 A 创建进行中的 session；
2. 模拟 token 过期或服务端 401；
3. 验证只触发一次认证退出；
4. 登录账户 B；
5. 验证看不到 A 的数据、通知、积分和后台任务。

### E2E-08 退出与删除账户

1. 退出登录并验证本地凭据清理；
2. 重新登录，进入删除账户；
3. 先取消，再确认删除；
4. 验证返回认证页、本地数据清理、原凭据不可再登录；
5. 后端清理动作必须幂等。

## 7. 确定性自动化启动协议

复用现有 `MavioInteractionUITests` Target 和 shared `Mavio.xcscheme`，并只在
`DEBUG`/UITest 构建中扩展自动化启动参数。禁止另建重复 UI-testing Target，也禁止
在 Release 中保留绕过认证或任意注入账户的入口。

P1 已实现的认证 smoke 参数：

```text
--automation-mode
--automation-scenario <scenario-id>
--automation-reset-data
--automation-account <fixture-account-id>
```

已落地场景：

```text
logged-out
local-auth
local-registration
```

媒体与网络场景参数留到 P2，在实际 fixture 和旅程存在时再扩展契约。

实现约束：

- 通过现有 service/protocol 和 composition root 注入替身，不在 UI 测试中改写 View 私有状态；
- 网络确定性场景优先使用 `URLProtocol`/transport adapter，不建设不必要的完整 mock server；
- 时间、UUID、网络状态、文件目录和账户身份必须可控；
- 每个测试使用独立临时目录和固定 seed，测试结束清理；
- 测试视频、音频、缩略图和损坏媒体放在专用 fixture bundle，并记录来源、时长、编码和预期结果；
- 场景 ID 是测试契约，修改时必须同步测试与文档。

## 8. UI 自动化可测试性规范

所有关键交互使用稳定 identifier，不使用显示文案、坐标或 SwiftUI 层级作为唯一定位方式。

命名规则：

```text
mavio.<feature>.<screen>.<element>[.<stable-id>]
```

首批必须补齐：

- 认证：邮箱、密码、验证码、提交、错误提示、注册/登录/忘记密码入口；
- Tab：Home、Profile；
- Home：导入、录制、session row、进度、删除；
- 录制：权限提示、引导页、录制/停止/关闭；
- 分析：阶段、进度、失败、重试、取消；
- Clips：播放器、选择、全选、下载、拼接、删除、导出；
- Profile：积分、邀请码、录制提示、退出、删除账户；
- 全局：Toast、Dialog、loading blocker、网络错误。

测试等待条件只依赖“某个稳定 UI 状态出现/消失”，禁止固定 `sleep` 作为主同步机制。只有验证真实动画时才允许受控时间窗口。

## 9. 测试数据与账户

### 9.1 本地确定性数据

- `small-valid`: 小体积、支持编码、可快速完成分析；
- `long-valid`: 覆盖进度、后台和性能；
- `no-audio`: 无音轨；
- `unsupported-codec`: 不支持编码；
- `corrupt`: 损坏文件；
- `portrait-video`: 非预期方向；
- `existing-clips`: 已生成多个 clips 和统计数据。

媒体 fixture 必须小而有代表性。大文件仅在 nightly/release 下载或从受控缓存取得，不进入普通 PR 仓库历史。

### 9.2 真实后端账户

- 注册/重置类测试每次生成唯一邮箱；
- 固定验证码 `037941` 仅用于明确授权的测试环境；
- 凭据通过 CI Secret 或本地环境变量传入，不写入仓库和 `xcresult`；
- 创建账户的测试必须用 `defer`/清理日志保证失败后仍可回收；
- 清理失败要单独报错并保留 account ID，不能静默通过；
- 并行任务不得共享可变账户。

## 10. 设备、系统和网络矩阵

### 10.1 PR 模拟器

- 主设备：当前 Xcode 支持的标准尺寸 iPhone；
- 系统：项目最低支持 iOS 与当前稳定 iOS 至少各一条，PR smoke 可只跑当前稳定版本；
- 语言：首期 `en_US`，后续增加产品支持的本地化；
- 外观：默认深色/项目默认主题；nightly 补小屏、大屏和动态字体。

### 10.2 物理 iPhone

真机负责模拟器无法给出可信结论的项目：

- 后置摄像头、麦克风、真实帧率/编码；
- 横竖屏切换和 orientation lock；
- 相机/电话/音频会话中断；
- 相册授权与真实保存；
- 后台挂起、系统回收和热状态；
- 低存储、长时间录制、内存和发热；
- Wi-Fi/蜂窝切换（条件允许时）。

### 10.3 网络路由规则

1. PR 的 L1-L3 默认不依赖公网，始终可在模拟器执行；
2. L5 优先在模拟器运行；
3. 如果 Mac 代理、TUN、DNS 或网络策略阻止 Simulator/CLI 访问真实后端，则改用已授权的物理 iPhone；
4. 网络受限不应跳过 L1-L3，只影响 L5 的执行设备；
5. 真机也不可访问时，测试结果标为 `INFRA_BLOCKED`，不能伪装为通过或业务失败。

## 11. CI 与发布门禁

按阶段新增/调整以下工作流：

### `app-unit.yml` — 每次 PR（已落地）

- 构建 App；
- 运行所有 `MavioTests`，不再只选网络 wiring 用例；
- 运行两个 Swift Package 和 smoke tool 测试；
- 收集覆盖率和 `xcresult`；
- 任意计划内 suite 未执行时 fail closed。

### `app-ui-smoke.yml` — 每次 PR（P1 已落地）

- 创建并在结束时删除一次性 Simulator；
- 通过现有 `MavioInteractionUITests` Target 全量执行 11 项黑盒 UI 测试；
- 执行未登录冷启动、固定本地账户登录/Home/Profile/会话恢复/退出，以及使用
  `037941` 的 DEBUG-only 本地注册/重置旅程；
- fail closed 地核对 discovery/result、0 failure/skip/unknown；
- 上传 `xcresult`、截图/层级附件、日志和结构化 summary。

### `app-ui-nightly.yml` — 每晚

- 执行全部 L3 场景；
- 覆盖小屏/标准/大屏与最低/最新系统组合；
- 执行动态字体、关键视觉和可访问性检查；
- 调度物理 iPhone 执行 E2E-04、E2E-05、E2E-06；
- 条件满足时运行真实后端 CORE。

### `app-release-validation.yml` — 发布候选

- 使用与发布一致的签名和配置构建；
- 物理 iPhone 执行全部 P0 旅程；
- 执行真实后端 CORE + EXTENDED；
- 执行启动、长视频、内存、连续录制/分析性能门禁；
- 输出单一发布验收报告。

门禁规则：

- PR：L0-L2 全绿，L3 smoke 全绿；
- nightly：P0/P1 场景无回归，新增 flaky 必须建问题并限定 owner/到期日；
- release：所有 P0 全绿，不允许 quarantine；
- 测试重试默认关闭。只有明确判定为基础设施问题时，工作流可重跑一次，但首次失败仍保留在报告中；
- “未执行”“0 tests”“设备断开”和结果解析失败一律不视为成功。
- coverage evidence 必须记录测试前后的稳定 worktree provenance，包括 HEAD、
  dirty 状态、内容摘要和递归 submodule manifest；测试期间发生相关源码漂移时，
  即使测试与 xccov 本身通过也不得接受 evidence。
- provenance 的固定 scope 精确包含
  `docs/app-automation-test-inventory.json` 和
  `docs/app-automation-test-plan.md`，但不扩大到整个 `docs/`；两者必须是未被忽略的普通
  文件，路径、类型、mode 和内容 SHA-256 都参与 manifest digest 与 pre/post compare。
  Coverage metadata 同时审计记录固定 inventory 路径、经 canonical validator 验证的
  `sourceFingerprint` 和 `canonicalDeterministicCount`。

## 12. 覆盖率与完成度指标

### 12.1 代码覆盖率

先采集基线，再在不降低现有覆盖的前提下逐步提高：

- 网络、认证、领域状态机：目标行覆盖 ≥ 85%，分支覆盖 ≥ 75%；
- Feature Model、调度与持久化：目标行覆盖 ≥ 80%，分支覆盖 ≥ 70%；
- 纯 Swift 媒体算法：以 Package 当前基线为下限，对新增代码要求 ≥ 80%；
- SwiftUI View body、系统 adapter 和生成式桥接代码不设机械的全局行覆盖目标，以旅程/状态矩阵衡量。

任何阈值都应基于第一次完整 coverage 结果校准；不能为了达到数字编写不验证行为的测试。

### 12.2 行为覆盖

- P0 用户旅程自动化率：100%；
- P1 功能矩阵自动化率：≥ 90%；
- 所有对话框、错误态和恢复动作：100% 至少在 L1-L3 中有一层覆盖；
- 账户隔离、数据清理、认证失效：100% 有并发/重启场景；
- 真机系统能力：每个发布候选至少一台支持设备完整通过。

### 12.3 稳定性

- PR smoke 最近 30 次非业务 flaky 率 < 1%；
- nightly 单场景 flaky 率 < 2%；
- P0 测试不得长期 quarantine；
- 同一问题连续失败时只创建一个聚合问题，保留首次/最近证据。

## 13. 失败证据与诊断

每次失败至少保存：

- `.xcresult`；
- 当前屏幕截图和 accessibility hierarchy；
- App 结构化日志（必须脱敏包括 token、密码、验证码在内的所有敏感数据）；
- 测试场景 ID、seed、设备、iOS、App commit、后端环境；
- 网络请求 ID、状态码和阶段，不保存认证头；
- UI/真机场景的视频或关键步骤截图；
- 真实后端创建的临时账户 ID 与清理状态。

失败分类统一为：

- `PRODUCT_FAILURE`：产品行为不符合预期；
- `TEST_FAILURE`：测试代码或 fixture 错误；
- `INFRA_BLOCKED`：设备、签名、网络、runner 等环境阻塞；
- `BACKEND_FAILURE`：真实后端不可用或契约回归。

## 14. 分阶段落地

### P0：建立全量基线（1 个迭代）

- CI 全量运行 `MavioTests` 与所有 Package tests；
- 建立首份全 App coverage 基线；
- 加入测试数量/计划执行 fail-closed 校验；
- 为现有失败分类，禁止把历史失败简单忽略；
- 产出功能矩阵实际状态表。

完成标准：任意 PR 都能确定“完整单元/集成测试是否真正执行且通过”。

### P1：黑盒 UI 骨架与认证/Home smoke（1 个迭代）

- 已复用 `MavioInteractionUITests` Target 和 shared `Mavio.xcscheme`；
- 已建立 DEBUG-only automation launch contract、隔离存储和本地认证 fixture；
- 已补齐认证、Tab、Home、Profile 的关键 accessibility identifier；
- 已实现未登录冷启动、登录/Home/Profile/会话恢复/退出和本地注册/重置旅程；
- 已接入 fail-closed 的 `app-ui-smoke.yml`，两次连续一次性 Simulator 运行均为
  discovery=executed=passed=11、0 skip/failure/unknown。
- 已在 Leo 的 iPhone 15 Pro Max / iOS 26.5.2 上以清理后的构建串行执行 3 条核心
  业务旅程，结果为 3 passed、0 skipped、0 failed；人工边缘返回由 Level 3 正常
  到达 Level 2。物理设备 XCTest 无法触发同一系统 edge recognizer，因此 8 项
  swipe-back 自动化仍由 Simulator 负责。

完成标准：已达到。真机系统能力属于 P3，P2 媒体主链路仍待实施。

### P2：导入、分析、Clips 主链路（1–2 个迭代）

- 加入短视频 fixture 和确定性分析结果；
- 实现 E2E-03、E2E-05 本地版本；
- 覆盖分析失败/重试、Clips 任务失败、删除确认、相册拒绝替身；
- 实现杀进程重启和账户切换场景。

完成标准：不依赖真实后端即可覆盖“视频进入—分析—结果消费”的完整产品链路。

### P3：真机录制与系统恢复（1–2 个迭代）

- 建立可重复调度的物理 iPhone runner；
- 实现 E2E-04 和真机版 E2E-05/E2E-06；
- 覆盖权限矩阵、横竖屏、中断、后台和低存储；
- 固化真机媒体质量校验：轨道、时长、方向、分辨率、帧率和音频存在性。

完成标准：相机录制主链路在发布设备上自动验收。

### P4：可访问性、视觉与性能（1 个迭代）

- 关键页面 VoiceOver、动态字体和小屏布局；
- 使用现有 UI fixture 扩展稳定快照，不把像素快照作为唯一断言；
- 建立启动、长视频、连续录制/分析的基线和回归阈值。

完成标准：核心页面在支持的尺寸和辅助功能下无阻断问题，性能退化可检测。

### P5：真实后端发布门禁（1 个迭代）

- 将现有网络真实后端方案接入 App 发布验收；
- 实现真实 UI 注册/登录/重置/删除账户；
- 加入真实上传、状态查询和清理（后端能力具备时）；
- 完成 Simulator → 真机网络降级路由和 `INFRA_BLOCKED` 报告。

完成标准：发布候选可在授权测试环境完成 P0 生命周期，失败可明确归因。

## 15. 首批自动化清单

按以下顺序实施，避免先建设庞大框架：

1. 全量 `MavioTests` CI 与 coverage 基线；
2. 已在现有 `MavioInteractionUITests` 中增加 `logged-out` 冷启动测试；
3. 已覆盖登录成功 + 重启恢复；
4. 已覆盖 Home、Tab 切换、Profile 和退出；
5. 本地 fixture 视频导入到分析完成；
6. Clips 播放、选择、删除和导出替身；
7. 账户 A/B 隔离和 401 退出；
8. 真机权限、录制和相册保存；
9. 已用固定验证码 `037941` 覆盖 DEBUG-only 本地注册/重置；真实后端 UI 验收仍属 P5；
10. nightly 设备矩阵、可访问性和性能门禁。

每一项都按“失败测试 → 最小实现 → 全量回归”的小步方式提交；前一项稳定后再扩下一项。

## 16. 整体验收标准

全 App 自动化方案完成需同时满足：

- `MavioTests`、全部 Swift Package tests 和 smoke tests 在 CI 全量执行；
- P0 八条旅程全部自动化，且最近 30 次运行满足稳定性目标；
- 模拟器可离线完成核心业务回归；
- 真机完成录制、相册、方向、中断和后台恢复测试；
- 真实后端完成注册、`037941` 验证、登录、重置、退出和删除清理；
- 失败结果有完整证据并能归入四类之一；
- 发布流程不会把跳过、0 tests 或基础设施阻塞误判为通过；
- 新功能 PR 必须同步更新功能矩阵，并在最低合适层补充行为测试。
