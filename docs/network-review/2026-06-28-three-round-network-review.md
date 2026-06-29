# Mavio 网络框架 · 三轮评审总文档

> Historical review record. This document is a point-in-time synthesis from 2026-06-28 and is not the live runtime contract. Start from `docs/network-review/README.md` for current source-of-truth pointers and issue status.

- 日期：2026-06-28
- 范围：iOS `MavioNetwork`（核心 + app 胶水）与 Android 复刻端 `mavio-network` + `mavio-app-networking`
- 性质：只读评审 + 自我核验。**本文档不修改任何生产代码。**
- 说明：核心代码在两端均为 git 子模块（iOS `Packages/MavioNetwork`、Android `mavio-network` 指向 `github.com/LeoQingit/MavioNetworkAndroid.git`）。

---

## 0. 三轮是怎么递进的（含一次重要纠错）

| 轮次 | 视角 | 主要价值 |
|---|---|---|
| Round 1 | 6 维度全面评审（架构/并发内存/网络安全/Android 核心/复刻/测试治理） | 建立问题面板 C1–C18 |
| Round 2 | red-team / 验证视角复审 | **证伪了 Round 1 的 C1/C3/C9**，把风险换成更高价值的一批（生产超时、查询编码、所有权、供应链） |
| Round 3 | 验证 Codex 的代码修正（基于当前工作区） | 确认哪些修好了、哪些"只加文档没改行为"、哪些未提交导致失效 |

**教训**：单轮 LLM 评审会有假阳性。Round 1 的三条 P1（iOS 重定向未按方法门控、漏封 6to4 anycast、传输重试未按 replay 门控）经 Round 2 两个独立 agent + 人工读码三方证伪——代码两轮间未改动，是 Round 1 读错了。**验证轮是必要的，结论必须落到 file:line 的人工核验。**

---

## 1. 已核验发现清单（逐条核验结果）

图例：✅已人工读码核验 · 🤖agent 验证（推理充分，未逐行人读） · 状态：REFUTED 证伪 / CONFIRMED 确认 / RESOLVED 已修复 / DEFERRED 用户暂缓

| ID | 端 | 描述 | 状态 | 核验 | 位置 |
|---|---|---|---|---|---|
| C1 | iOS | 重定向"未按方法门控→非幂等重放" | **REFUTED** | ✅ | `URLSessionSafetyDelegates.swift:209-226`（拒 upload task + 要求 GET + 无 body） |
| C3 | iOS | SSRF 漏封 `192.88.99.0/24` | **REFUTED** | ✅ | `NetworkDestination.swift:190` 已封 |
| C9 | iOS | `.retryTransientFailures` 无条件重试 | **REFUTED** | ✅ | `TransportRetryPolicy.swift:33` 按 `allowsReplay` 门控 |
| — | — | "完全没有 CI" | **REFUTED** | ✅ | `.github/workflows/network-unit.yml` + `network-real-backend.yml` 存在 |
| C2 | iOS | 上传 URL 无端口限制（应只 443） | **CONFIRMED / DEFERRED** | ✅ | `UploadURLValidator.swift:5-13` 仅 pin host + 校验 path，无 port 检查 |
| C17 | iOS | `NetworkEnvironment` https 分支不做 SSRF host 校验 | **CONFIRMED / DEFERRED** | ✅ | `NetworkEnvironment.swift:30-41` https → `return true` |
| C8 | iOS | `NetworkClient` 是 struct 无 `close()`，便利 init 拥有的 session 只能靠 deinit 释放 → 泄漏 | **CONFIRMED / DEFERRED** | ✅ | `Core/NetworkClient.swift:12,25-47`（无 close/invalidate/deinit）；2026-06-29 用户选择暂不改公开 API |
| C12 | Android | 核心 close 正确（`ownsTransport` 门控）；app-glue 注入同一个共享 owner 时，多个独立 app client 需要按最后一个 close 才释放底层 owner，final close 开始后同 owner 不允许再 acquire | **RESOLVED（Option C）** | ✅ | `MavioAPIClient.kt` 增加 weak-key identity lease registry；`MavioAPIClientTest` 覆盖默认/custom auth/异常/并发 close/closing acquire 拒绝 |
| C14 | Android | 取消上传仍报 1.0 | **RESOLVED** | ✅ | `finish()` 抽出，仅 `resumeSuccessfulAttempt(shouldFinishUpload)` 内、cancel 检查后调用；重定向传 `false`。`OkHttpNetworkTransport.kt:250-300` |
| C6 | Android | close 先关 executor 再排空回调 → continuation 挂起 | **RESOLVED** | 🤖 | 每个 continuation 在动 executor 前已 resume；`!ownsClient` 安全 |
| — | Android | app auth close/commit 竞态 | **SAFE / COVERED** | ✅ | `AppAuthSessionCoordinatorTest` 覆盖 commit 已消费 token 后 close drain、close 先赢后的 stale commit、commit 内重入 close 不死锁 |
| — | both | callTimeout 改 60s；上传专用档**未接生产** | **CONFIRMED** | ✅ | iOS `uploadOptimized/largeFileUploadOptimized` 仅见于 docs/定义/测试；生产用 `.default`（`Mavio/Networking/NetworkClient.swift:48`）。Android app-glue 不选非 Default |
| — | iOS | 上传进度可中途冒 1.0（Android 封顶 `nextDown(1.0)`） | **CONFIRMED 分歧** | ✅ | iOS `UploadProgressReporter.swift:54` `min(1,max(0,value))` 无 nextDown；Android `UploadProgressRequestBody.kt:52,64` |
| — | both | query 值百分号编码两端不一致 | **CONFIRMED 仍分歧** | ✅ | fixture `query-encoding.json:62-64` 两列不同 + `platformDifferenceReason` 自述"未改运行时编码" |
| — | both | `X-App-Time` 格式（秒 vs 毫秒/小数秒） | **CONFIRMED / DEFERRED（Option B：文档化）** | ✅ | iOS `EndpointRequestPreparer.swift:137` `Date().formatted(.iso8601)`；Android `:154` `Instant.now().toString()`；2026-06-29 决策：暂不改运行时 |
| — | both | 重定向跳数上限（iOS ~16 隐式 vs Android 5） | **CONFIRMED / DEFERRED（Option B：文档化）** | ✅ | Android `OkHttpNetworkTransport.kt` `MaxRedirectCount=5`；iOS 无显式上限；2026-06-29 决策：暂不改运行时 |
| — | Android | `gradle.lockfile` 未提交（locking 形同虚设） | **RESOLVED / VERIFIED** | ✅ | 2026-06-29 复核：父 Android 仓库追踪 `mavio-app-networking` / `mavio-real-backend-test-support` / `mavio-android-test-host` 三个 lockfile；`mavio-network` 是 submodule，当前父仓 gitlink 指向的子仓提交追踪 `gradle.lockfile` |
| — | both | CI 覆盖率只采集、无门槛 | **CONFIRMED** | ✅ | `Scripts/run-network-coverage.sh` 只 `swift test --enable-code-coverage` + `xccov view`，无阈值/`exit 1` |

### 已修复 / 已对齐（不要在后续重构里碰坏）
- iOS header policy 集中化（`NetworkHeaderPolicies.swift`），与 Android 集合一致。
- replay-safety 真值表两端一致。
- 重定向规则（同源 + GET + 无 body）两端一致并由 fixture 驱动。
- 上传 `finish()` 时序两端对齐（响应收完 + 取消检查后才发终值）。
- 单飞 token 刷新：continuation 恰好一次 resume、提交期不可取消、失败上报 gate 恰好一次（两端经交错分析证明正确）。
- gradle wrapper 已加 `distributionSha256Sum`；CI actions 已改 SHA 钉死、`permissions: contents:read`、`persist-credentials:false`。
- iOS 上传取消不发 `1.0` 已由 URLSession 行为测试覆盖；脆弱源码字符串探针已删除。
- Android app auth close/commit drain 语义已由确定性交错测试覆盖。

---

## 2. 专题说明：query 值编码两端不一致（应你要求详细解释）

### 是什么
当某个端点往 URL 上拼查询参数（`?key=value`）时，两端对 value 的百分号编码规则不同：
- **iOS** 用 Foundation `URLComponents`（`urlQueryAllowed` 字符集），会把 `: / ? @ ! $ ' ( ) * , ;` 等**保留字符留在 query 里不转义**。
- **Android** 自己实现，只保留 unreserved（`A-Za-z0-9-._~`），**其余字节一律百分号转义**。

于是同一个逻辑值，上线字节不同。实测（来自 `NetworkContractFixtures/query-encoding.json`）：

| 值 | iOS 上线 | Android 上线 |
|---|---|---|
| `a/b` | `a/b` | `a%2Fb` |
| `x:y@z` | `x:y@z` | `x%3Ay%40z` |
| `:/?#[]@!$&'()*+,;=` | `:/?%23%5B%5D@!$%26'()*%2B,;%3D` | `%3A%2F%3F%23%5B%5D%40%21%24%26%27%28%29%2A%2B%2C%3B%3D` |

### 会造成什么影响
- **大多数情况无害**：服务端 URL-decode 后两端得到同一个值。
- **会出问题的场景**：
  1. 服务端对 **raw query 字符串做签名/HMAC**（如某些 S3/GCS 风格签名）——两端编码字节不同 → 签名在某一端必然不匹配。
  2. 服务端把 `%2F` 与 `/` **区别对待**（path-like 参数）。
  3. 任何对 raw query 的**精确字符串匹配/缓存键**。
- **当前实际暴露 = 0**：现有生产端点（Mavio / GCS / Gemini）**都不带用户可控的 query items**；外部签名 URL 的既有 raw query 两端**原样保留、完全一致**（fixture 第 102-103 行 iOS/Android 两列相同）。所以这是**潜在**问题——一旦未来新增一个带保留字符 query 的端点，两端就会在网线上分叉。
- **Codex 的"修复"只加了 fixture 文档**（两列分别记录、各测各列，没有任何"iOS == Android"的跨端断言），**没有对齐编码器**。

### 决策（需你拍板，二选一）
- **A（推荐）对齐 iOS 到 unreserved-only**：iOS query items 改用与 `FormURLEncoder` 同款的 unreserved-only 编码，使两端上线字节一致；并把 fixture 改成跨端 `assertEquals(iOS, Android)`。代价：iOS 一处编码器改动 + 测试。
- **B 正式降级契约为"解码值一致"**：在契约里写明 raw query 字节两端**有意不同**，仅保证服务端解码后等价。**前提**：后端确认永不对 raw query 做签名/HMAC/精确匹配。零代码改动，但把风险显式转移给后端约定。

---

## 3. 决策备忘：60s 整体超时 vs 多 GB 上传（应你要求只出决策说明）

### 机制
`callTimeout` 是 OkHttp 的**整通调用**硬墙（DNS→连接→请求体→响应体全程）。Mavio 上传把整个文件体放在**一次** `UploadData/UploadFile` 调用里发，网络层**无分片**。所以任何一次 >60s 的上传会被直接掐断。

### 当前状态（已核验）
- Android：`callTimeout` 由 `Duration.ZERO`（无上限）改为 `60.seconds`（`NetworkSessionConfiguration.kt`）。
- iOS：生产 `MavioAPIClient.shared` 用 `SessionConfiguration.default`，`timeoutIntervalForResource = 60s`——**同样是 60s**。
- 两端都**定义了**上传专用长档（iOS `uploadOptimized`=600s / `largeFileUploadOptimized`=3600s；Android 那个"profile"实际只是个 `"release"` 字符串），但**只在测试里用过，从未接到生产上传端点**。

### 风险评估
- 这**不是 Android 独有 bug**——Codex 让两端"一致"了，但一致地留下一个**共享的产品级隐患**。
- 量级：100MB @ 2MB/s ≈ 50s（勉强）；1GB @ 2MB/s ≈ 500s ≫ 60s。该 app 要传多 GB 视频，弱网/蜂窝下 60s 墙**必然失败**。
- `Duration.ZERO` 逃生口仍有效（可显式关掉 callTimeout），但这是全局开关，不是 per-endpoint。

### 选项（仅说明，待你决策）
- **A（推荐）两端给上传端点接长档（≥600s）**：
  - iOS：把已存在的 `uploadOptimized/largeFileUploadOptimized` 真正路由到 GCS/Gemini 上传端点（机制已有，只差接线）。
  - Android：**需要先建** per-endpoint/上传会话档机制（目前连机制都没有），再给上传端点用长 `callTimeout`。
  - 代价：Android 中等（新增机制 + 接线 + 测试）；iOS 小（接线 + 测试）。
- **B 显式接受 60s 上限**：在契约写明上传也受 60s 整体约束。**仅当产品确认不会有 >60s 上传时可行**（对多 GB 视频不现实）。
- **C 折中**：上传端点用一个有限但更大的 `callTimeout`（如 600s）+ app 层"N 秒无字节进展则取消"的 stall 检测，避免又退回"无上限"被慢响应钉死。

> 你已选择"先只出决策说明"，故此处不动代码。等你定方向后再实施。

---

## 4. 剩余开放项（按优先级）

### P0/P1 — 投产前
- **上传超时决策**（见 §3）：不定方向，上传功能上线即炸。
- **iOS 会话所有权 [C8]**：`NetworkClient` 加 `close()/invalidate()` + `ownsSession` 标志，与 Android `AutoCloseable`/`ownsTransport` 对称；便利 init 的 owned session 可确定性失效，借用 init 不失效。
- **CI 覆盖率门槛**：已完成；Android `mavio-network` 通过 Jacoco 对关键网络安全类族设置 aggregate 90% line coverage gate，iOS 解析 `xccov --json` 后按阈值 `exit 1`。
- **提交 `gradle.lockfile`**：已复核收口；root 三个模块 lockfile 已在父仓 Git 树中，`mavio-network/gradle.lockfile` 由 submodule 自身追踪，父仓指针已指向包含该 lockfile 的子仓提交。

### P2
- **Android app-glue 共享 owner over-close [C12]**：已按 Option C 引入 app 层 weak-key identity owner lease registry；多个独立 app client 共享同一 `NetworkSessionOwner` 时，仅最后一个 close 调用底层 closer；final close 已开始或完成后，同一 owner 再创建 app client 会抛 `NetworkError.InvalidRequest`。
- **query 编码对齐 / 降级契约**（见 §2）。
- **iOS 上传进度中途 1.0**：对 `UploadProgressReporter.report` 加 `min(value, nextafter(1.0,0))`，1.0 只由 `finish()` 发。
- **重定向跳数上限差异**：2026-06-29 选择 Option B，仅文档化差异；Android 保持显式 5 跳上限，iOS 保持 URLSession 平台机制 + 同源/GET/无 body guard，暂不加多跳 fixture 或运行时对齐。
- **auth close/commit 补 3 个并发测试**（见测试清单文档）。
- **CI required-check 钉死 + 跨仓 Android checkout 钉 SHA**：已完成本地 workflow 收口；Android checkout 需要 `MAVIO_ANDROID_REF` 40 位 SHA，CI 显式传合同 fixtures，并新增 `Network CI config gate`。GitHub branch protection/ruleset 配置仍需管理员在仓库侧启用。

### P3
- `X-App-Time` 格式差异：2026-06-29 选择 Option B，仅文档化差异；后端应按 ISO-8601 instant 解析，不依赖 raw string 精度或字节相等。
- iOS C14 的源码字符串测试换成行为测试：已完成，见测试清单 A4。
- Android `mavio-network/build.gradle.kts` 里多余的 `allprojects{}`（与 root 重复）：已完成，模块重复块已删除，并由 `GradleSmokeTest` 防回归。
- 开 iOS `-strict-concurrency=complete` + lint（detekt/ktlint/SwiftLint）+ warnings-as-errors。

### 已暂缓（用户明确）— URL/host/path/baseURL 输入防御类
- C2（iOS 上传 URL 端口）、C17（iOS NetworkEnvironment SSRF）。已记入
  `mavio_ios/docs/superpowers/issues/2026-06-28-network-deferred-url-input-defense-backlog.md`。

---

## 5. 值得保留的硬核（多轮一致点名，勿在重构中碰坏）
`NetworkDestination` 的 SSRF/host 安全、`URLSessionSafetyDelegates` 同源重定向拦截、`TokenRefreshCoordinator` 单飞刷新（提交期不可取消 + once-only 失败上报 gate）、响应体上限按解压后字节封顶（抗 gzip 炸弹）、ByteArray 防御性拷贝、日志 origin-only 脱敏、编译期 `#if DEBUG` + host/port 不变式锁死明文 HTTP。
