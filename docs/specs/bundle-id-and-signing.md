# Bundle ID 与签名：改动范围清单

适用：把 ChatGPT 的 Valdi 壳装进 Minis 之后要出包（自签 / TestFlight / App Store）

---

## 0. 先说结论

**能改。** 但有两条完全不同的路径，代价差很多：

| 路径 | 改法 | 代价 |
|---|---|---|
| **A. 从 minis 源码构建（我们这条路）** | 改 4 个 target 的 `PRODUCT_BUNDLE_IDENTIFIER` + entitlements 里 3 类字符串 | 一次改完，之后随便换 |
| **B. 直接改签 ChatGPT 的 IPA** | 改主 app + 每个 appex 的 Info.plist、重写 entitlements、按序重签 | 每次壳更新都要重做一遍，且受证书能力限制 |

只要走 A，bundle ID 就只是工程里的一个字符串，**Valdi 壳完全不关心**（运行时按模块名加载，不看 bundle id）。

---

## 1. 路径 A：本仓库要改的地方

现有值：

```
com.openminis.app                 # 主 app
com.openminis.app.AgentWidget     # 扩展
com.openminis.app.FileProvider    # 扩展
com.openminis.app.ShareExtension  # 扩展
```

改成一个新 ID 时，**必须成套改**。本仓库已于 2026-11-29 按 `com.imzhien.cody` 整套落地：

| 位置 | 内容 | 规则 |
|---|---|---|
| `src/ios/Minis.xcodeproj/project.pbxproj` | 4 个 `PRODUCT_BUNDLE_IDENTIFIER` | 扩展必须是 `主ID.后缀`，Apple 强制前缀匹配 |
| `src/ios/Minis.entitlements` | `iCloud.com.openminis.app`、`group.com.openminis.app` | 已改为 `iCloud.com.imzhien.cody` / `group.com.imzhien.cody`，需在 provisioning profile 里注册 |
| `src/ios/FileProvider/FileProvider.entitlements`、`ShareExtension/ShareExtension.entitlements`、`AgentWidget/AgentWidget.entitlements` | 同一个 App Group | 与主 app 保持一致，否则扩展读不到共享容器 |
| `src/ios/Info.plist` | `com.openminis.app.liveactivity-refresh`、`com.openminis.app.continued.*`、`com.openminis.app.minisbak`、`minis://` | 建议同步改成 `<新ID>.*`；不改也能跑，但会和旧版本共享 UTI 关联 |
| `src/ios/*/Info.plist`（扩展） | 扩展自己的 UTI / scheme | 同上 |
| 代码里的硬编码 | **129 处 / 约 30 个文件** | 主要是 App Group 容器路径；见 §1.1 |

改完直接 `xcodebuild` / `valdi install ios` 即可，不需要动任何壳内 JS。

> 注意：`com.apple.developer.healthkit`、`homekit`、`nfc`、`weatherkit`、`aps-environment`、`iCloud`、`App Groups`
> 这些能力**必须在开发者账号里为该 App ID 勾选**。免费个人账号没有 App Groups / iCloud / Push，
> 侧载时要临时把这些 entitlement 删掉（功能会降级，但能装）。

### 1.1 硬编码分布（实测 129 处）

| 文件 | 次数 | 内容 |
|---|---:|---|
| `Minis.xcodeproj/project.pbxproj` | 14 | 4 个 target 的 bundle id + 测试 target |
| `Providers/ProviderConfigStore.swift` | 11 | App Group 容器路径 |
| `Providers/ProviderMigration.swift` | 7 | 迁移时读旧容器 |
| `MinisApp.swift` | 6 | URL scheme / Live Activity |
| `Debug/DebugJSONRPC.swift` | 6 | 调试 RPC 的 bonjour 服务名 |
| `Info.plist` | 5 | UTI、URL scheme、Live Activity |
| `WebApp/WebAppAddToHomeSheet.swift` | 4 | Web App 标识 |
| `FileProvider/FileProviderExtension.swift` | 4 | 共享容器 |
| `Views/ContentView/.../DeepLinkRouter.swift` | 4 | deep link |
| `Providers/GeminiOAuthManager.swift` | 3 | OAuth 回调 scheme |

**做法**：先在 xcconfig 里定义 `APP_BUNDLE_ID` / `APP_GROUP_ID`，把 Swift 侧换成读常量，
再一次性替换。这样以后再换 ID 只改 2 行，而不是再扫 129 处。

---

## 2. 路径 B：改签 ChatGPT 的 IPA

只在你需要"直接把现成 IPA 换个身份安装"时才走这条。要改的是一整套，不是一处：

### 2.1 必改

1. `Payload/ChatGPT.app/Info.plist`
   - `CFBundleIdentifier` → 新 ID（例 `com.imzhien.cody`）
   - `CFBundleDisplayName` / `CFBundleName` → 显示名
   - `CFBundleURLTypes` → 换掉 `chatgpt://` 之类，否则与真 ChatGPT 抢 scheme
2. `Payload/ChatGPT.app/PlugIns/*.appex/Info.plist`（本包有 700+ 项，含 `Widgets.appex`、`ChatGPTSearchSafariExtension.appex` 等）
   - `CFBundleIdentifier` **必须**是 `<新ID>.<后缀>`；不满足前缀规则，安装直接报错
3. `Payload/ChatGPT.app/Extensions/*`、`Frameworks/*.framework/Info.plist`
   - framework 的 `CFBundleIdentifier` 可以不动（不是 App ID），但**签名必须重做**
4. entitlements（原包在 `_CodeSignature` 之外没有独立 .entitlements，需从 profile 反推）
   - `application-identifier` = `<TeamID>.<新ID>`
   - `com.apple.security.application-groups` → 新 group（或整段删除）
   - `keychain-access-groups` → 默认跟随 App ID，改名后旧 keychain 数据读不到（这是好事，等于清空）
   - `aps-environment` / `com.apple.developer.icloud-container-identifiers` / `associated-domains` → 与 profile 一致或删除
5. 重签顺序（顺序错了会 `code object is not signed at all`）：
   ```bash
   # 1) 所有嵌套二进制
   find Payload/ChatGPT.app/Frameworks -name "*.dylib" -o -name "*.framework" | while read f; do
     codesign -f -s "$CERT" --timestamp=none "$f"
   done
   # 2) 所有扩展
   for appex in Payload/ChatGPT.app/PlugIns/*.appex; do
     codesign -f -s "$CERT" --entitlements ext.entitlements --timestamp=none "$appex"
   done
   # 3) 主 app
   codesign -f -s "$CERT" --entitlements app.entitlements --timestamp=none Payload/ChatGPT.app
   # 4) 校验
   codesign -vvv --deep --strict Payload/ChatGPT.app
   ```
   `_CodeSignature/CodeResources` 由 `codesign` 自动重写，不要手改。

### 2.2 改完会变成什么

- 壳里的 `NativeChatGPTApplication.getChatGPTApplicationInfo().applicationIdentifier`
  拿到的会是非白名单值 → JS 判定为 `Other` 分发渠道（`ChatGPTApplicationTypes`），
  埋点/追踪自动关闭，其它 UI 不受影响；
- 与 OpenAI 相关的 StoreKit / 收据校验 / 推送全部失效（本来也要删）；
- 如果保留 App Group 原值，会和真 ChatGPT 共用容器 → 必须改成新 group 或删掉。

---

## 3. 建议

- **主推路径 A**：已落地 `com.imzhien.cody`，扩展 `com.imzhien.cody.{AgentWidget,FileProvider,ShareExtension}`，
  iCloud/App Group 同步改。壳是资源，不参与签名决策。
- 需要和现网 minis、真 ChatGPT 三者共存时：三者 bundle id、URL scheme、App Group 全部错开，否则互相覆盖/抢跳转。
- 上架前再换一次 ID 也不疼（路径 A 只是改字符串 + 在开发者后台注册一次）。
