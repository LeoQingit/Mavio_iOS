# Volosophy iOS API 接入盘点

> 盘点基线：仓库提交 `ffbe830f9d485b6695c795d3a0d6ae8a14291dfa` 加当前工作树中的注册完成页邀请码兑换实现，后端 Scalar 规范抓取时间见下文。本报告把“SDK 已定义”和“App 产品功能已调用”分开，避免把只有 endpoint factory / DTO / 测试的接口误算成已经接入。

## 0. OpenAPI 0.8.0 增量同步（2026-07-28）

> 本节是当前有效的增量结论；下文保留 2026-07-27 的 0.7.2 全量盘点作为历史基线。0.8.0 的官方契约抓取、字段级差异和证据见 [`2026-07-28-volosophy-openapi-0.8.0-audit.md`](./2026-07-28-volosophy-openapi-0.8.0-audit.md)。

0.8.0 新增 3 个 operation，iOS SDK 已全部同步，因此当前合计 21 个
operation：**产品已接入 12 个、仅 SDK 接入 9 个、完全缺失 0 个**。

| Method / Path | 当前状态 | SDK 定义 | App 产品上下文 |
|---|---|---|---|
| `POST /emails/availability` | **仅 SDK 接入** | `MavioUserAPI.emailAvailability(_:)`，公开请求，JSON `{ email }`，成功为空响应 | 本期只完成契约接入；注册/登录界面没有独立邮箱可用性预检。 |
| `GET /usernames/availability` | **仅 SDK 接入** | `MavioUserAPI.usernameAvailability(_:)`，可刷新认证，query `username`，成功为空响应 | 本期只完成契约接入；Profile 尚无用户名编辑/可用性检查功能。 |
| `POST /users/password/reset/check` | **产品已接入** | `MavioUserAPI.checkResetCode(email:code:)`，公开请求，JSON `{ email, code }`，成功为空响应；禁用 transport retry，避免错误尝试被隐式重放 | Forgot Password 请求验证码后进入六位验证码页。只有点击 Verify 才调用；成功静默进入 `Create a new password`，失败留在验证码页并优先展示后端非空 `msg`。第二页只输入 New Password / Confirm New Password；返回、重发和最终 code rejection 的状态恢复均由 `AuthenticationFlowModel` 管理。 |

同时同步了 0.8.0 的 `AuthPayload` 收窄：

- Email 注册请求不再携带 `username`；Apple 请求只携带
  `identity_token`。
- 注册成功后的用户名和 user id 以首次 `GET /users/me` 返回的
  `UserView` 为准。真实后端/XCUI/CLI smoke fixture 不再根据客户端候选
  username 猜测身份，清理前会校验服务端 email 与捕获的 user id。
- 原下文 10.2 关于 Apple payload 仍暴露可选 `username` 的风险已消除；
  该段仅代表 0.7.2 历史状态。

## 1. 官方契约结论

- 抓取时间：2026-07-27 01:12:56 UTC（2026-07-27 09:12:56 Asia/Shanghai）。
- 官方文档：[https://api.volosophy.ai/scalar](https://api.volosophy.ai/scalar)。
- 文档访问方式：HTTP Basic；凭据未写入本文、仓库或引用 URL。
- 规范：OpenAPI `3.1.0`，`info.title = Volobackend`，`info.version = 0.7.2`。
- 规模：15 个 path、18 个 operation、25 个 component schema。
- 分类：`session` 5 个、`user` 13 个。
- API 鉴权：15 个 operation 要求 Bearer JWT **或** `volobackend_token` Cookie；3 个 operation 公开。
- 当前规范的所有 operation 都没有 `summary`；下表的“功能说明”来自官方 `description`。

证据位置：[官方 Scalar](https://api.volosophy.ai/scalar) 中内嵌规范的 `#/openapi`、`#/info/title`、`#/info/version`、`#/paths`、`#/components/schemas`。

### 1.1 规范实际交付位置

OpenAPI JSON 直接内嵌在 `/scalar` 返回页面的 `Scalar.createApiReference(..., { content: {...} })` 配置中；页面的下载功能基于这个 `content` 生成文档。未发现独立 JSON/YAML 规范端点。2026-07-27 核查的以下候选地址均返回 404：

- `https://api.volosophy.ai/openapi.json`
- `https://api.volosophy.ai/api-docs/openapi.json`
- `https://api.volosophy.ai/scalar/openapi.json`
- `https://api.volosophy.ai/openapi.yaml`
- `https://api.volosophy.ai/api/openapi.json`
- `https://api.volosophy.ai/swagger.json`

因此本文把 [https://api.volosophy.ai/scalar](https://api.volosophy.ai/scalar) 作为官方规范证据 URL，而不虚构一个独立 OpenAPI 下载 URL。为本次盘点提取的原始内嵌 JSON SHA-256 为 `4a6c84a39ff88bbb261bf367283a7d73b96eefdcfe27f29d7ae5c6810a7fb1ee`。

### 1.2 `servers` 与 API origin

规范没有声明 `servers`，也没有根级 `security`。`https://api.volosophy.ai` 只能根据官方文档所在 origin 推断为生产 API origin，并非来自 `#/servers` 的明文契约。后续客户端 base URL 对账应把这点标为“文档 origin 推断”，不能表述成 OpenAPI `servers` 声明。

证据位置：[官方 Scalar](https://api.volosophy.ai/scalar) 的 `#/servers`（缺失）、`#/security`（缺失）。

### 1.3 API 鉴权方案

| 名称 | 类型 | 传递方式 | 规范位置 |
|---|---|---|---|
| `bearer` | HTTP Bearer，`bearerFormat: JWT` | `Authorization: Bearer <JWT>` | [官方 Scalar](https://api.volosophy.ai/scalar) `#/components/securitySchemes/bearer` |
| `cookie` | `apiKey` | Cookie `volobackend_token` | [官方 Scalar](https://api.volosophy.ai/scalar) `#/components/securitySchemes/cookie` |

受保护 operation 的 `security` 是两个对象组成的数组，即 Bearer 与 Cookie 是 **OR**，不是 AND。`POST /sessions`、`POST /users/password/reset`、`POST /verifications` 的 operation 级 `security` 为空数组，属于公开 API。Scalar 页面自身的 HTTP Basic 只保护文档访问，不能与业务 API 的 JWT/Cookie 鉴权混为一谈。

## 2. 全部官方 operations

表中 `JSON` 表示 `application/json`；`octets` 表示 `application/octet-stream`；“无响应 schema”表示该状态只声明了 description，没有 `content`。每一行都给出官方 URL 和对应 RFC 6901 JSON Pointer。

| # | Tag | Method / Path | operationId | 功能说明（官方 `description`） | 鉴权 | 请求 | 响应 | 官方证据 |
|---:|---|---|---|---|---|---|---|---|
| 1 | session | `GET /sessions` | `list_sessions` | 按最近活跃倒序列出当前用户的活跃设备会话 | Bearer 或 Cookie | 无参数、无 body | `200 JSON: SessionView[]` | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1sessions/get` |
| 2 | session | `POST /sessions` | `sign_in` | Email/密码登录、Email 注册、Apple 登录或注册；返回 JWT 并下发会话 Cookie | 公开 | 可选 header：`X-App-Code`、`X-App-Version`、`X-App-Platform`、`X-App-Platform-Version`、`X-App-Time`；必填 `JSON: AuthPayload` | `200 JSON: JwtDetail`；`400/401/409/429/503` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1sessions/post` |
| 3 | session | `DELETE /sessions/current` | `sign_out` | 吊销当前会话并清除 Cookie | Bearer 或 Cookie | 无参数、无 body | `200` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1sessions~1current/delete` |
| 4 | session | `POST /sessions/current/refresh` | `refresh_session` | 重签 JWT 并续期当前会话 | Bearer 或 Cookie | 无参数、无 body | `200 JSON: JwtDetail`；`401` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1sessions~1current~1refresh/post` |
| 5 | session | `DELETE /sessions/{id}` | `revoke_session` | 吊销指定设备会话 | Bearer 或 Cookie | 必填 path `id: UUID`；无 body | `200/404` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1sessions~1{id}/delete` |
| 6 | user | `GET /users/me` | `me` | 获取当前用户，并在本地日历日首次拉取时发放 10 Credit | Bearer 或 Cookie | 可选 header `X-App-Time`；无 body | `200 JSON: UserView` | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me/get` |
| 7 | user | `DELETE /users/me` | `delete_account` | 注销并删除当前账号 | Bearer 或 Cookie | 无参数、无 body | `200` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me/delete` |
| 8 | user | `PATCH /users/me` | `update_profile` | 部分更新个人资料；仅更新提供的字段，不支持清空；邮箱另走专用接口 | Bearer 或 Cookie | 必填 `JSON: UpdateProfilePayload` | `200 JSON: UserView` | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me/patch` |
| 9 | user | `PUT /users/me/avatar` | `upload_avatar` | 上传/替换 JPEG、PNG 或 WebP 头像；原始字节不超过 5 MB | Bearer 或 Cookie | 必填 `octets: AvatarBytes`；服务端按字节识别格式 | `200 JSON: UserView`；`413/422/503` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1avatar/put` |
| 10 | user | `GET /users/me/credits` | `list_credits` | Credit 变更记录倒序游标分页；不带 `last` 时会顺带标记已读 | Bearer 或 Cookie | 可选 query `last: UUID`、`limit: Int64`（默认 50，最大 200）；无 body | `200 JSON: CreditChangeView[]`；`422` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1credits/get` |
| 11 | user | `GET /users/me/credits/notices` | `credit_notice` | 获取一条未读 Credit 汇总通知；无未读时为 `null`；GET 不标记已读 | Bearer 或 Cookie | 无参数、无 body | `200 JSON: CreditNoticeView \| null` | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1credits~1notices/get` |
| 12 | user | `POST /users/me/credits/notices/read` | `mark_credit_notice_read` | 回传通知 id，推进 Credit 通知已读进度 | Bearer 或 Cookie | 必填 `JSON: MarkCreditNoticeReadPayload` | `200` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1credits~1notices~1read/post` |
| 13 | user | `PUT /users/me/email` | `change_email` | 使用新邮箱验证码修改邮箱 | Bearer 或 Cookie | 必填 `JSON: ChangeEmailPayload` | `200 JSON: UserView`；`400/409` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1email/put` |
| 14 | user | `POST /users/me/email/bind` | `bind_email` | Apple-only 用户绑定邮箱和密码；已设密码者拒绝 | Bearer 或 Cookie | 必填 `JSON: BindEmailPayload` | `200 JSON: UserView`；`400/409` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1email~1bind/post` |
| 15 | user | `POST /users/me/invite/redeem` | `redeem_invite` | 兑换他人邀请码；本人和邀请人获得 Credit | Bearer 或 Cookie | 必填 `JSON: RedeemInvitePayload` | `200 JSON: UserView`；`400/409` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1invite~1redeem/post` |
| 16 | user | `PUT /users/me/password` | `change_password` | 校验旧密码后修改密码，并吊销该用户全部会话 | Bearer 或 Cookie | 必填 `JSON: ChangePasswordPayload` | `200/400` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1password/put` |
| 17 | user | `POST /users/password/reset` | `reset_password` | 使用 ResetPassword 邮箱验证码重置密码，并吊销该用户全部会话 | 公开 | 必填 `JSON: ResetPasswordPayload` | `200/400` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1password~1reset/post` |
| 18 | user | `POST /verifications` | `request_code` | 请求注册、改邮箱或重置密码验证码；重置用途不泄露账户是否存在 | 公开 | 必填 `JSON: RequestCodePayload` | `200/429` 无响应 schema | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1verifications/post` |

## 3. 请求契约速查

| Schema / 参数 | 官方字段要求 | 规范位置 |
|---|---|---|
| `AuthPayload` | `oneOf` 三种带外层变体 key 的对象：`EmailPassword { email, password_hash }`；`EmailRegister { email, password_hash, code, username }`；`Apple { identity_token }`。登录密码由客户端先做 SHA-256，形成 64 位十六进制值 | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/AuthPayload` |
| 登录设备 header | `X-App-Code`、`X-App-Version`、`X-App-Platform`、`X-App-Platform-Version`、`X-App-Time` 均可选 | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1sessions/post/parameters` |
| `UpdateProfilePayload` | 所有字段可选：`birthday`、`dominant_hand`、`gender`、`height`、`ntrp`、`username`、`weight`；仅更新出现的字段，接口说明明确“不支持清空” | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/UpdateProfilePayload` |
| `AvatarBytes` | binary string；实际请求 content type 为 `application/octet-stream`；JPEG/PNG/WebP，最大 5 MB | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/AvatarBytes`、`#/paths/~1users~1me~1avatar/put/requestBody` |
| Credit 分页 | `last` 可选 UUID；`limit` 可选 Int64，默认 50、最大 200 | [Scalar](https://api.volosophy.ai/scalar) `#/paths/~1users~1me~1credits/get/parameters` |
| `MarkCreditNoticeReadPayload` | 必填 `id: UUID` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/MarkCreditNoticeReadPayload` |
| `ChangeEmailPayload` | 必填 `email`、`code` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/ChangeEmailPayload` |
| `BindEmailPayload` | 必填 `email`、`password_hash`、`code` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/BindEmailPayload` |
| `RedeemInvitePayload` | 必填 `code` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/RedeemInvitePayload` |
| `ChangePasswordPayload` | 必填 `old_password_hash`、`new_password_hash` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/ChangePasswordPayload` |
| `ResetPasswordPayload` | 必填 `email`、`code`、`new_password_hash` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/ResetPasswordPayload` |
| `RequestCodePayload` | 必填 `email`、`purpose`；`purpose` 枚举为 `Register`、`ChangeEmail`、`ResetPassword` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/RequestCodePayload`、`#/components/schemas/CodePurpose` |

## 4. 响应契约速查

| Schema | 关键字段 | 规范位置 |
|---|---|---|
| `JwtDetail` | 必填 `token`、`token_type`、`expires_at`；`expires_at` 是 Unix 秒 | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/JwtDetail` |
| `SessionView` | 必填 `id`、`device_label`、`created_at`、`last_seen_at`、`current` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/SessionView` |
| `UserView` | 必填 `id`、`username`、`apple_linked`、`has_password`、`credit_balance`、`invite_code`、`invite_redeemed`、`created_at`、`updated_at`；`avatar`、`email`、`birthday`、`dominant_hand`、`gender`、`height`、`ntrp`、`weight` 可空 | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/UserView` |
| `CreditChangeView` | 必填 `id`、`delta`、`reason`、`description`、`balance_after`、`created_at` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/CreditChangeView` |
| `CreditNoticeView` | 必填 `id`、`detail`；接口整体允许返回 JSON `null` | [Scalar](https://api.volosophy.ai/scalar) `#/components/schemas/CreditNoticeView`、`#/paths/~1users~1me~1credits~1notices/get/responses/200` |

## 5. 错误响应与对账注意点

规范 `info.description` 声明错误统一为 `{ code, detail, msg }`，并在 `#/components/schemas/Error` 列出错误类别；但各 operation 的 4xx/5xx response 目前只写了 description，没有声明 `content` 或 `$ref: Error`。因此：

- iOS 可以按全局文档约定尝试解析 `msg`，但在“严格 OpenAPI 响应 schema 覆盖率”统计中，这些错误状态应记为“无 operation 级响应 body schema”。
- `GET /sessions` 和 `GET /users/me/credits` 的 200 响应是数组，不是单个 component 对象。
- `GET /users/me/credits/notices` 的 200 响应是 `CreditNoticeView | null`。
- `DELETE/POST/PUT` 的多项成功响应只声明状态与 description，没有 JSON body；源码对账时不要误判为应解码某个空对象。
- 时间通常按 RFC 3339；`JwtDetail.expires_at` 明确例外，为 Unix 秒。

证据位置：[官方 Scalar](https://api.volosophy.ai/scalar) 的 `#/info/description`、`#/components/schemas/Error` 以及上表逐 operation 的 `responses` Pointer。

## 6. iOS 对账口径与总览

本报告使用三档状态：

- **产品已接入**：`MavioNetwork` 有 endpoint，`Mavio/` 生产代码存在实际调用点，并能追到 App 生命周期、界面动作或后台运行功能。
- **仅 SDK 接入**：有 endpoint、DTO 和契约测试，但 `Mavio/` 生产代码没有调用点；用户在正式 App 内无法触发对应后端能力。
- **完全缺失**：官方 operation 在 SDK 中也没有表示。

结论：

| 状态 | 数量 | 占 18 operations | 结论 |
|---|---:|---:|---|
| 产品已接入 | 11 | 61.1% | 有生产调用链和明确功能上下文 |
| 仅 SDK 接入 | 7 | 38.9% | 网络契约已准备，但产品功能尚未落地 |
| 完全缺失 | 0 | 0% | 当前官方 18 个 operation 全部已有 iOS endpoint |

SDK 全集由 [`MavioAuthAPI`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L3)、[`MavioUserAPI`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L3) 和 [`MavioVerificationAPI`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift#L3) 覆盖。对 `Mavio/` 与 `Packages/MavioNetwork/Sources` 的生产调用点扫描找到 11 个 operation 对应的调用；7 个“仅 SDK 接入”符号在 endpoint 定义文件之外没有生产引用。

## 7. 18 个 operation 的 iOS 接入矩阵

| # | Method / Path | 状态 | SDK 定义 | 生产调用上下文与实际功能 |
|---:|---|---|---|---|
| 1 | `GET /sessions` | **仅 SDK 接入** | [`MavioAuthAPI.listSessions`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L16) | 正式 App 无调用点、无设备会话列表页面；只在契约/真实后端测试中使用。 |
| 2 | `POST /sessions` | **产品已接入** | [`MavioAuthAPI.signIn`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L4) | Live Adapter 在 [`AuthenticationSupport.swift`](../../Mavio/App/AuthenticationSupport.swift#L20) 发请求；承载 Email 密码登录、Email 验证码注册和 Apple 登录。三个入口分别在 [`submitLogin`](../../Mavio/App/AuthenticationFlowModel.swift#L436)、[`submitRegistration`](../../Mavio/App/AuthenticationFlowModel.swift#L335) 和 [`submitApple`](../../Mavio/App/AuthenticationFlowModel.swift#L125)。成功后提交 JWT/Keychain 并进入账号态；本地提交失败会吊销刚创建的远端会话。 |
| 3 | `DELETE /sessions/current` | **产品已接入** | [`MavioAuthAPI.signOut`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L25) | Profile 的 Log out 动作进入 [`AppSessionViewState.logout`](../../Mavio/App/AppSessionViewState.swift#L327)，先退休本地账号态，再用捕获的 JWT 发送注销；底层请求构造见 [`sendRetiredSessionSignOut`](../../Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift#L15)。同一接口也用于登录/注册远端成功但本地凭据提交失败时的补偿吊销，入口见 [`sendUncommittedSessionRevoke`](../../Mavio/Networking/NetworkClient.swift#L212)。 |
| 4 | `POST /sessions/current/refresh` | **产品已接入** | [`MavioAuthAPI.refreshSession`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L36) | 无独立 UI；由共享网络客户端的认证协调器在受保护请求需要续期或 401 恢复时自动调用，装配点见 [`NetworkClient.swift`](../../Mavio/Networking/NetworkClient.swift#L114)。功能是 JWT 续期、原请求认证恢复和终态失效处理。 |
| 5 | `DELETE /sessions/{id}` | **仅 SDK 接入** | [`MavioAuthAPI.revokeSession`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L47) | 正式 App 无调用点、无“其他设备会话”管理页面；只在 SDK/真实后端生命周期测试中验证。 |
| 6 | `GET /users/me` | **产品已接入** | [`MavioUserAPI.me`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L4) | [`AppSessionViewState`](../../Mavio/App/AppSessionViewState.swift#L108) 的账号快照权威来源：已存 JWT 启动后的后台恢复、登录/注册后的账号加载、身份准入时补拉、Credits 页面下拉刷新、Credit Notice 展示后的余额刷新。结果供 Home、Profile、Credits 共享用户名、余额、邀请码和真实 user ID；`avatar` URL 已保存但当前 presentation 未消费，见 10.3。单飞/代际防旧响应逻辑见 [`refreshCurrentUser`](../../Mavio/App/AppSessionViewState.swift#L206)。 |
| 7 | `DELETE /users/me` | **产品已接入** | [`MavioUserAPI.deleteAccount`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L29) | Profile 的 Delete Account 按钮与确认层触发；生产闭包在 [`AppSessionViewState`](../../Mavio/App/AppSessionViewState.swift#L123)，完整删除、凭据退休和本地账号数据清理流程在 [`deleteAccount`](../../Mavio/App/AppSessionViewState.swift#L388)。 |
| 8 | `PATCH /users/me` | **仅 SDK 接入** | [`MavioUserAPI.updateProfile`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L13) | 正式 App 无调用点。当前 Profile 是只读展示，没有用户名、生日、性别、惯用手、身高、体重或 NTRP 编辑流程。 |
| 9 | `PUT /users/me/avatar` | **仅 SDK 接入** | [`MavioUserAPI.uploadAvatar`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L53) | 正式 App 无调用点。Profile 能显示服务端头像，但头像没有选择、压缩/格式校验、5 MB 限制检查或上传交互。 |
| 10 | `GET /users/me/credits` | **产品已接入** | [`MavioUserAPI.listCredits`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L40) | [`MavioCreditsDataSource`](../../Mavio/Features/Credits/CreditsDataSource.swift#L9) 把后端记录映射为 UI history；Credits 页面首次进入、下拉刷新及游标分页都会调用，页面生命周期见 [`CreditsView`](../../Mavio/Features/Credits/CreditsView.swift#L225)。余额本身不取 history 的 `balance_after`，而由并行的 `/users/me` 共享快照提供。 |
| 11 | `GET /users/me/credits/notices` | **产品已接入** | [`MavioUserAPI.creditNotice`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L66) | [`CreditsNoticeCoordinator`](../../Mavio/Features/Credits/CreditsNoticeCoordinator.swift#L47) 在账号存在、App 前台 active 且未被录制/播放/破坏性确认阻挡时轮询；循环间隔 60 秒，见 [`restartLoopIfPossible`](../../Mavio/Features/Credits/CreditsNoticeCoordinator.swift#L162)。获取未读通知后展示 App 内 Banner。 |
| 12 | `POST /users/me/credits/notices/read` | **产品已接入** | [`MavioUserAPI.markCreditNoticeRead`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L75) | Banner 完全可见后回传 notice id 确认已读，同时刷新 `/users/me` 余额；触发点见 [`bannerDidBecomeFullyVisible`](../../Mavio/Features/Credits/CreditsNoticeCoordinator.swift#L140)。失败的 acknowledgement 会在重新 active 时重试。 |
| 13 | `PUT /users/me/email` | **仅 SDK 接入** | [`MavioUserAPI.changeEmail`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L99) | 正式 App 无调用点、无改邮箱页面。`CodePurpose.changeEmail` 虽有模型和编码测试，但产品验证码流程只使用 Register 与 ResetPassword。 |
| 14 | `POST /users/me/email/bind` | **仅 SDK 接入** | [`MavioUserAPI.bindEmail`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L111) | 正式 App 无调用点；Apple-only 用户没有绑定邮箱/设置密码的账号设置流程。 |
| 15 | `POST /users/me/invite/redeem` | **产品已接入** | [`MavioUserAPI.redeemInvite`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L87) | Email 注册验证成功后的 [`SignUpSuccessView`](../../Mavio/App/SignUpSuccessView.swift) 已把 `Enter your code` 浮窗的 Verify 动作接到 [`AuthenticationFlowModel.submitReferralCode`](../../Mavio/App/AuthenticationFlowModel.swift)。输入会 trim 并转大写；成功后发布返回的 `UserView`、关闭浮窗、Toast 并隐藏本页入口，失败保留浮窗并优先展示后端非空 `msg`；401 例外地交由统一 session-expired 路由处理，避免 Toast 竞争。Live Adapter 在 [`AuthenticationSupport.swift`](../../Mavio/App/AuthenticationSupport.swift)，共享账号快照发布在 [`AppSessionViewState.publishRegistrationReferralRedemption`](../../Mavio/App/AppSessionViewState.swift)。该入口仅属于注册完成流程；Profile 仍只展示/复制自己的邀请码。 |
| 16 | `PUT /users/me/password` | **仅 SDK 接入** | [`MavioUserAPI.changePassword`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L123) | 正式 App 无调用点、无登录态“修改密码”页面。注意它与已经接入的忘记密码接口不是同一个 operation。 |
| 17 | `POST /users/password/reset` | **产品已接入** | [`MavioUserAPI.resetPassword`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L138) | Forgot Password 流程先请求 ResetPassword 验证码，再提交六位 code 与即时 SHA-256 后的新密码；Live Adapter 见 [`AuthenticationSupport.swift`](../../Mavio/App/AuthenticationSupport.swift#L32)，提交与成功回到 Login 的逻辑见 [`submitPasswordReset`](../../Mavio/App/AuthenticationFlowModel.swift#L255)。 |
| 18 | `POST /verifications` | **产品已接入（用途部分覆盖）** | [`MavioVerificationAPI.requestCode`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioVerificationAPI.swift#L4) | Live Adapter 见 [`AuthenticationSupport.swift`](../../Mavio/App/AuthenticationSupport.swift#L27)。已用于注册验证码（[`requestRegistrationCode`](../../Mavio/App/AuthenticationFlowModel.swift#L295)）和重置密码验证码（[`requestPasswordResetCode`](../../Mavio/App/AuthenticationFlowModel.swift#L195)）；`ChangeEmail` purpose 未形成产品流程。 |

## 8. 已接入功能按产品上下文归纳

### 8.1 认证与会话运行时

- Email 密码登录、Email 验证码注册、Apple 登录统一复用 `POST /sessions`。
- JWT 只在远端认证成功且本地安全存储提交成功后发布；失败补偿复用 `DELETE /sessions/current`。
- Profile 手动退出使用 `DELETE /sessions/current`；认证失效恢复由 `POST /sessions/current/refresh` 自动完成。
- `GET /users/me` 是登录后账号身份和展示数据的唯一后端快照来源，不是每个页面各自保存一份 user。

上述生产 Adapter 统一装配在 [`AuthenticationSupport.swift`](../../Mavio/App/AuthenticationSupport.swift#L11)，App 路由把认证态与主界面连接在 [`ContentView.swift`](../../Mavio/App/ContentView.swift#L99)。

### 8.2 Profile 与账号生命周期

- Profile 已接入当前用户展示、邀请码复制、退出和账号删除。
- Profile 的用户名、Credit 余额、邀请码来自 `GET /users/me`；服务端头像 URL 虽进入 snapshot，但当前 Profile 仍显示用户名首字母头像。Sessions、Clips 和 Review saved 属于当前用户的本地分析数据统计，并非本 Scalar 后端的 session/clip API。
- 删除账号在后端成功后还会退休本地凭据、切回认证页并清理本地账号目录；不是单发一个 `DELETE` 就结束。

Profile 正式入口及 Credits 导航见 [`MainTabView.swift`](../../Mavio/App/MainTabView.swift#L263)，退出/删除的动作编排见同文件 [`performLogout` / `performDeleteAccount`](../../Mavio/App/MainTabView.swift#L622)。

### 8.3 Credits

- Credit 余额由 `GET /users/me` 提供。
- Credit 历史由 `GET /users/me/credits` 提供，支持首次加载、下拉刷新和 `last` 游标分页。
- 未读 Credit 通知由 `GET /users/me/credits/notices` 在前台每 60 秒轮询；Banner 可见后用 `POST /users/me/credits/notices/read` 确认，并再拉 `/users/me` 更新余额。
- Scalar 0.7.2 明确：`GET /users/me` 可能在本地日历日首次调用时发 10 Credit；因此 profile refresh 也是可能产生服务端 Credit 变更的调用，并非绝对只读查询。

全局 Banner host 与前后台状态连接在 [`ContentView.swift`](../../Mavio/App/ContentView.swift#L146)。

### 8.4 注册完成页邀请码兑换

- Email 注册成功后的 `Enter your code` 浮窗使用 `POST /users/me/invite/redeem` 兑换他人邀请码；Login、Profile 和其他页面没有新增入口。
- Verify 会规范化输入并防重复提交；空输入在本地拦截。请求期间 Verify 显示加载态且不可重复点击，Close 仍可用。
- 失败保持浮窗打开，非空后端 `msg` 优先；没有 `msg` 时按无效邀请码、离线和未知故障分别使用本地兜底。401 不显示邀请码 Toast，继续由统一 session-expired 路由处理。
- 成功响应的 `UserView` 经当前账号生命周期代际校验后发布到共享快照，避免旧注册后 `/users/me` 预取覆盖新的 Credit 余额；随后关闭浮窗、显示成功 Toast，并隐藏本页兑换入口。
- Close 或离开注册完成页会取消在途任务并阻止迟到结果改变本地账号/UI 状态。

## 9. 尚未接入的产品功能

7 个“仅 SDK 接入”可合并为三个产品能力包：

| 能力包 | 未接入 operations | 当前缺口 | 实施时的关键上下文 |
|---|---|---|---|
| 设备会话管理 | `GET /sessions`、`DELETE /sessions/{id}` | 无会话列表、当前设备标识、其他设备吊销交互 | 已有 `SessionView` 与 endpoint；需要账号设置页面、刷新/删除状态、不能误用当前会话的退休逻辑 |
| 资料与头像编辑 | `PATCH /users/me`、`PUT /users/me/avatar` | Profile 只读；无表单、图片选择/压缩/校验/上传进度 | 更新成功后应通过 `UserCore`/`AppSessionViewState` 发布同一权威快照；头像必须 JPEG/PNG/WebP 且 ≤ 5 MB |
| 邮箱与密码设置 | `PUT /users/me/email`、`POST /users/me/email/bind`、`PUT /users/me/password` | 无改邮箱、Apple-only 绑定邮箱、登录态改密码页面 | 改邮箱需接通 `POST /verifications` 的 `ChangeEmail` purpose；改密码会吊销该用户全部会话，成功后的本地会话终态必须明确处理 |

这些剩余缺口是此前批准设计明确排除的范围，不是偶然漏掉的调用：设计列出了 avatar/profile edit、email/password 和 session management 均不在当期范围内，见 [`2026-07-18-ios-account-session-auth-profile-credits-design.md`](../superpowers/specs/2026-07-18-ios-account-session-auth-profile-credits-design.md#L44)；实施计划再次要求不添加这些 UI，见 [`2026-07-19-ios-account-session-auth-profile-credits.md`](../superpowers/plans/2026-07-19-ios-account-session-auth-profile-credits.md#L507)。同一旧设计也曾排除邀请码兑换，但该决定已被 [`2026-07-27-ios-registration-referral-redemption.md`](../superpowers/issues/2026-07-27-ios-registration-referral-redemption.md) 的确认范围取代。

## 10. 契约漂移与风险

### 10.1 仓库文档版本已落后

当前 Scalar 是 Volobackend `0.7.2`，内嵌 JSON SHA-256 为 `4a6c84a39ff88bbb261bf367283a7d73b96eefdcfe27f29d7ae5c6810a7fb1ee`；仓库真实后端测试文档仍宣称 `0.5.1` 和旧 hash，见 [`docs/network-real-backend-testing.md`](../network-real-backend-testing.md#L5)。好消息是 15 paths / 18 operations 的 method/path 集合没有变化；坏消息是当前测试只证明手写的旧契约预期仍自洽，不证明它与 0.7.2 每个 schema 字段完全一致。

### 10.2 Apple payload 的 SDK 表面比 0.7.2 更宽

0.7.2 的 `AuthPayload.Apple` 速查只声明 `identity_token`；iOS `AppleAuthPayload` 仍保留可选 `username`。当前生产流程固定传 `username: nil`，见 [`AuthenticationFlowModel.swift`](../../Mavio/App/AuthenticationFlowModel.swift#L141)，所以实际线上请求会省略该字段并符合当前文档；但 SDK 调用者如果传非空 username，会产生当前 OpenAPI 未记录的字段。应在下次契约同步时确认后端是否仍接受该扩展，再决定删除还是保留。

### 10.3 SDK-only 不等于可以直接上 UI

- 头像 endpoint 接受任意 `Data`，factory 本身不验证格式和 5 MB 上限，见 [`MavioUserAPI.swift`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L53)。
- `listCredits(last:limit:)` 的 Swift 参数是自由 `String` / `Int`，factory 不在本地验证 UUID、默认 50 或最大 200，见 [`MavioUserAPI.swift`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioUserAPI.swift#L40)。
- `revokeSession(id:)` 做路径安全校验但不验证 UUID 语义，见 [`MavioAuthAPI.swift`](../../Packages/MavioNetwork/Sources/MavioNetwork/MavioAuthAPI.swift#L47)。

当前 Credits 生产调用的 cursor 来自后端响应 id，page size 固定为 50；另外两个 endpoint 尚无产品调用。因此现状不会把任意用户输入直接送到这些宽类型 factory，但新增 UI 时需要在功能 Adapter/Model 层约束输入。

### 10.4 `/users/me` 的头像字段只接到了状态层

`CurrentUserSnapshot` 会保存 `UserView.avatar`，见 [`CurrentUserSnapshot.swift`](../../Mavio/Domain/CurrentUserSnapshot.swift#L14)；但 `CurrentUserPresentation` 没有 avatar URL 字段，而是无条件生成用户名首字母，见同文件 [`init(snapshot:)`](../../Mavio/Domain/CurrentUserSnapshot.swift#L52)。Profile 的 avatar view 也只在“用户名首字母”和本地默认 asset 之间选择，见 [`MainTabView.swift`](../../Mavio/App/MainTabView.swift#L1803)。所以当前状态是：

- `/users/me` operation 已接入；
- `avatar` response 字段已解码、已进入 snapshot；
- 服务端头像展示尚未接入。

这也意味着未来即使只补 `PUT /users/me/avatar` 的上传按钮，不补 presentation/图片加载，用户仍看不到服务端头像结果。

更广义地看，`/users/me` 的响应消费也只覆盖账号主流程需要的子集：`id`、`username`、`credit_balance`、`invite_code` 已进入实际功能；`email`、`avatar`、`apple_linked`、`has_password` 只保存在 snapshot，暂无正式 UI 消费；`birthday`、`gender`、`dominant_hand`、`height`、`weight`、`ntrp` 虽由 `UserView` 解码，但没有进入 App 的 `CurrentUserSnapshot`。这与当前只读 Profile、无账号设置/资料编辑的范围一致。

### 10.5 鉴权策略是有意的 Bearer-only 子集

后端允许 Bearer 或 Cookie；iOS endpoint 全部使用 Bearer auth policy，Mavio 请求准备会禁用 Cookie。这不是缺接口，而是客户端会话架构选择。不要为了“完全照 OpenAPI”同时启用 Cookie，否则会形成两套账号会话权威。

## 11. 验证记录

### 11.1 静态生产调用点

2026-07-27 对以下目录扫描 endpoint 使用：

```text
Mavio/
Packages/MavioNetwork/Sources/
```

排除三个 endpoint 定义文件后，生产调用只出现于：

```text
Mavio/App/AppSessionViewState.swift
Mavio/App/AuthenticationSupport.swift
Mavio/Features/Credits/CreditsDataSource.swift
Mavio/Features/Credits/CreditsNoticeCoordinator.swift
Mavio/Networking/NetworkClient.swift
Packages/MavioNetwork/Sources/MavioNetwork/Core/NetworkClient+EndpointPipeline.swift
```

`listSessions`、`revokeSession`、`updateProfile`、`uploadAvatar`、`changeEmail`、`bindEmail`、`changePassword` 在 endpoint 定义之外均无生产命中；`redeemInvite` 已在 `AuthenticationSupport.swift` 的生产 Live Adapter 中命中。

### 11.2 契约测试

执行：

```bash
swift test --package-path Packages/MavioNetwork --filter MavioBackendAPITests
```

结果：`MavioBackendAPITests` 25 tests 全部通过，0 failures。它覆盖当前手写 endpoint 的 path、method、auth policy、请求编码、主要响应 DTO、空响应、Credit notice `null` 和 upload content type。由于测试 fixture 仍以仓库手写预期为准，本结果应与上面的 0.7.2 文档漂移风险一起理解。

### 11.3 安全检查

- Scalar HTTP Basic 凭据没有写入本报告、源码、测试或引用 URL。
- 未发现独立 OpenAPI JSON/YAML URL；规范来自官方 `/scalar` 页面内嵌 `content`。
- `git diff --check` 在官方契约提取阶段通过；最终报告完成后再次复核。

## 12. 建议优先级

如果下一步要补齐产品接入，建议按依赖与用户价值排序：

1. **P1：更新 0.7.2 契约基线与 hash gate。** 先消除文档/CI 对 0.5.1 的错误陈述，并逐 schema diff；否则后续 UI 会建立在未经确认的旧 fixture 上。
2. **P1：邮箱/密码设置。** 这是账号可恢复性和 Apple-only 账号完整性的核心；必须连同 `ChangeEmail` 验证码 purpose 与“改密码吊销全部会话”的本地终态一起设计。
3. **P2：设备会话管理。** 两个 endpoint 已齐，主要工作是页面和并发/当前会话语义。
4. **P2：资料与头像编辑。** 需要共享 `UserView` 快照回写、表单规则、图片格式/尺寸/体积约束。
这里的优先级是基于依赖和账号风险的审计建议，不代表已有产品排期。
