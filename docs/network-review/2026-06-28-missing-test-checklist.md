# Mavio 网络框架 · 缺失测试清单（可执行骨架）

> Historical test backlog. This checklist reflects review state from 2026-06-28 plus later annotations. Start from `docs/network-review/README.md` and the local issue files for current work status.

- 日期：2026-06-28
- 来源：三轮评审（见 `2026-06-28-three-round-network-review.md`）
- 性质：测试设计清单。**本文档不写测试代码、不改生产代码**——每条给出文件、用例名、setup、要强制的交错/输入、断言，供后续落地。
- 优先级：P1 = 守护高危修复或安全/正确性路径且当前无有效守护；P2/P3 递减。

---

## A. 并发 / 生命周期（最高价值）

### A1 [P1] auth commit 已消费 token 后并发 close → drain 完成并更新 UserCore - complete
- 文件：`mavio-app-networking/src/test/.../AppAuthSessionCoordinatorTest.kt`
- 用例：`commit that consumed token before close drains and updates user core`
- setup：通过 app-internal `UserSessionStore` 测试替身，其 `update()` 在一个 `CompletableDeferred` 上挂起。让 commit 抢到 app mutex、移除 staged token，停在 `userCore.update` 前。
- 强制交错：在另一 dispatcher 调 `close()` 并断言其返回；随后放行 `update`。
- 断言：commit 正常完成 **且** `userCore.currentToken() == "fresh"`（证明"已开始的提交排空到底，token 在 close 之后落库"——这是当前最反直觉、最该钉死的契约）。

### A2 [P1] close 先抢到锁 → 晚到的 commit 被放弃，UserCore 不变 - complete
- 文件：同上
- 用例：`close winning the lock abandons a later commit`
- 强制交错：先调用 `close()`，让 staged token 被清理并把 coordinator 标记为 closed；随后对已加载的 refresh result 执行 commit。
- 断言：commit 抛 `StaleRefreshCommit` **且** `userCore.currentToken()` 维持 `original`（无丢更新的有害后果，调用方得到刷新失败）。

### A3 [P2] app 层 commit 内重入 close 不死锁 - complete
- 文件：同上
- 用例：`reentrant close from within commit does not deadlock (app)`
- setup：`UserSessionStore.update(token)` 在提交窗口内同步调 `coordinator.close()`，跑在单线程 executor，`Future.get(1s)` 守住死锁。
- 断言：线程在 1s 内结束、token 已提交。（防"未来有人把 `userCore.update` 挪回锁内"导致 `runBlocking{mutex.withLock}` 与持锁提交线程互锁的回归。）

### A4 [P1] iOS 取消上传不报 1.0（行为测试，替换源码字符串测试）- complete
- 文件：`Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- 用例：
  - `testURLSessionUploadWithProgressCancellationCancelsTaskWithoutCompletingProgress`
  - `testURLSessionUploadWithProgressCancellationAfterUploadReturnDoesNotEmitFinalProgress`
- setup：用现有 URLProtocol/mock session，覆盖上传进行中取消，以及 URLProtocol 已准备完成但外层任务取消抢在 terminal progress 前的窗口。
- 断言：观察到的 progress 序列中 `1.0` 从未出现。与 Android `OkHttpTransportTest.kt:743,881,939,986`（`assertFalse(1.0 in progress)`）对齐。
- 2026-06-29：删除 `source.contains("reporter?.finish()")` / `withTaskCancellationHandler` 源码字符串探针，改由上述 URLSession 行为测试守取消语义。
- 注意：本条只声明 iOS URLSession 上传**取消**不发精确 `1.0`。HTTP 500 等“transport 已成功收完响应、随后 endpoint 状态判失败”的路径不是当前 iOS 契约的一部分。

### A5 [P2] 共享 owner 跨独立 client 的 over-close（Android）- complete
- 文件：`mavio-app-networking/src/test/.../MavioAPIClientTest.kt`
- 用例：
  - `independent clients sharing session owner close owner after final client closes`
  - `custom auth session clients sharing session owner close owner after final client closes`
  - `shared session owner close failure is raised only by final client close`
  - `acquiring shared session owner while final close is in progress is rejected`
  - `concurrent clients sharing session owner close owner once`
- setup：构造多个独立 app client，注入**同一个** `NetworkSessionOwner`，覆盖默认 coordinator、custom auth、异常和并发 close。
- 断言：关闭非最后一个 client 不调用底层 closer；最后一个 client close 才调用一次；重复 close 幂等；final close 进入底层 closer 后，同 owner 新 acquire 被拒绝。

### A6 [P2] iOS 便利 init 的 owned session 可确定性失效 / 不泄漏（historical）
- 文件：`Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- 用例：`testConvenienceInitClientInvalidatesOwnedSessionDeterministically`
- 历史前提：原计划依赖 C8 修复（给 `NetworkClient` 加 `close()`）。
- 历史断言：调用 `close()` 后 `ManagedURLSession` 被 invalidate（弱引用断言对象释放 / invalidation 状态）。
- 2026-07-06 更新：app-created `NetworkClient` session ownership 已由 `docs/superpowers/issues/2026-07-06-round4-phase-2-ios-app-owned-session-ownership.md` 关闭；本节保留为历史测试缺口记录，不再代表当前阻塞项。

### A7 [P2] 重定向多跳 fixture（deferred）
- 文件：`NetworkContractFixtures/redirect-policy.json` 与两端 fixture driver。
- 原缺口：共享 redirect fixture 覆盖同源/cross-origin/GET/body/upload，但没有覆盖多跳链。
- 2026-06-29 决策：用户选择 Option B，仅文档化跳数上限差异，暂不改运行时；因此多跳 fixture 暂缓，直到决定把 iOS 显式上限对齐 Android 5 或反向调整 Android 上限。
- 当前契约：Android 显式 5 跳上限；iOS 依赖 URLSession 平台重定向机制，并继续通过同源、GET、无 body guard 限制可跟随请求。

---

## B. 超时 / 上传（依赖 §3 决策）

### B1 [P1] 慢但在期限内的上传成功；超期上传被掐断（同一断言对照）
- 文件：`mavio-network/src/test/.../OkHttpTransportTest.kt`
- 用例：`upload within callTimeout succeeds and upload exceeding callTimeout aborts`
- setup：MockWebServer + 节流 dispatcher；一例 body 写入耗时 < callTimeout，一例 > callTimeout。
- 断言：前者成功、后者 `NetworkError.RequestFailed(InterruptedIOException)`。锁死"上传/期限"交互（现有测试分散覆盖，缺一个对照断言）。
- 关联：若决策为"上传接长档"，再加 `upload endpoint uses long-upload profile callTimeout` 断言上传端点拿到的是长档而非 60s。

### B2 [P2] iOS 上传长档专用 session 生命周期守护（已补 2026-06-29）
- 文件：`Packages/MavioNetwork/Tests/MavioNetworkTests/NetworkPipelineTests.swift`
- 用例：
  - `testUploadTimeoutProfileDedicatedSessionIsInvalidatedWithDefer`
  - `testUploadTimeoutProfileDedicatedSessionCompletesHTTPFailurePath`
  - `testUploadTimeoutProfileDedicatedSessionCompletesCancellationPath`
- 断言：非标准上传 timeout profile 仍走 dedicated URLSession，且专用 session 块保留 `defer { sessionOwner.finishTasksAndInvalidate() }`；HTTP failure 与 cancellation 路径用 URLProtocol 真实穿过长档上传路径。
- 备注：这只关闭第四轮提出的 per-upload session 测试缺口；A6/C8 的 `NetworkClient` owned-session `close()/invalidate()` API 所有权模型仍未关闭。

---

## C. 复刻一致性（跨端断言）

### C1 [P1] query 编码跨端 byte-equality（非分歧项）- complete
- 文件：`QueryEncodingContractFixtureTest.kt`（Android）/ `QueryEncodingContractFixtureTests.swift`（iOS）
- 2026-06-30 current state：已按"对齐 iOS 到 unreserved-only"实施。共享 fixture 仍保留 `expectedIOSPercentEncodedQuery` 与 `expectedAndroidRawQuery` 两列，但两端测试断言两列相等，且拒绝 `platformDifferenceReason`。
- 覆盖目标：防未来新增 query case 时重新引入跨端 raw-byte 分歧。

### C2 [P2] 重定向多跳上限跨端一致
- 文件：iOS/Android 各自 transport 测试 + 共享 `redirect-policy.json`
- 增补：加一个 6 跳同源 GET 重定向链 fixture。
- 断言：两端在同一跳数上限行为一致（当前 iOS ~16 / Android 5 会分叉）。需先做 §4 的"对齐重定向上限"。

### C3 [P3] X-App-Time 格式一致
- 文件：`EndpointPreparationTest.kt` / `EndpointPreparationTests.swift`
- 断言：两端 `X-App-Time` 匹配同一正则（建议统一到秒精度 `^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$`）。需先统一实现。

### C4 [P2] 敏感/剥离头集合跨端同步守卫
- 文件：新增 `NetworkHeaderPoliciesParityTest`
- 现状：iOS 已集中到 `NetworkHeaderPolicies`，但两端集合无机制保证同步。
- 断言：用共享 fixture 列出 managed/retired/ambient/sensitive 头名，两端都断言一致（防一端新增转发头另一端漏剥的头走私）。

---

## D. CI / Gate（让测试真正卡门）

### D1 [P1] 覆盖率门槛（merge-blocking）
- Android 已完成：`mavio-network/build.gradle.kts` 接入 Jacoco `jacocoTestCoverageVerification`，对 `NetworkDestination` / `EndpointRequestPreparer` / `EndpointReplayRules` / `TransportRetryPolicy` 关键类族设置 aggregate 90% line covered-ratio gate，并让 Android unit 脚本跑 `:mavio-network:check`。
- iOS 已完成：`Scripts/run-network-coverage.sh` 解析 `xccov view --report --json`，低于阈值 `exit 1`。

### D2 [P2] required-check + 跨仓钉死
- 已完成 workflow 收口：`network-unit.yml` / `network-real-backend.yml` 从 source-controlled pin 文件读取 Android checkout ref（iOS `.github/network-ci/android-ref.txt`，Android `.github/network-ci/ios-ref.txt`），CI 显式传 `MAVIO_NETWORK_CONTRACT_FIXTURES`，`network-unit.yml` 移除 PR path filter 以保证 required checks 稳定出现，并新增 `Network CI config gate` 守卫。剩余 human/GitHub-admin 动作：把 `Network Unit Tests / Network CI config gate`、`Network Unit Tests / iOS unit gate`、`Network Unit Tests / iOS coverage artifacts`、`Network Unit Tests / Android JVM unit gate` 配成 protected branch / release ruleset 的 required checks；`Network Real Backend Tests / Cross-platform real backend` 保持手动发布验证项。

---

## 已是强项（无需补，勿弱化）
- 单飞 token 刷新：两端 8 并发等待者共享一航班、提交一次、per-waiter 取消不杀航班、commit-fail 广播、once-only 失败上报——真并发断言、非 smoke。
- 体积上限边界：`==limit` 放行、`limit-1` 拒、`0/-1/Int.max`、流式中断——精确覆盖。
- SSRF 字面量：八/十六/十进制 IPv4、mapped/compatible IPv6、Teredo、6to4、NAT64、`%` 编码 authority、Unicode 点等价——由共享 fixture 驱动。
- callTimeout：有行为断言（500ms 延迟 + 100ms callTimeout → `InterruptedIOException`）+ `Duration.ZERO` 逃生口保留。
- 去掉固定 `sleep` 后用 `CompletableDeferred` 握手，确定性而非更 flaky。
