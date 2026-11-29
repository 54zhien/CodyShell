# ChatGPT 壳 + Minis 内核（Valdi 宿主方案）

状态：设计稿（M0 未开工）
日期：2026-11-29
对象仓库：本仓库（OpenMinis iOS）
相关取证：`D:\OrcaWorkspace\_re\chatgpt-ipa\`（ChatGPT 1.2026.321，iOS）

---

## 1. 结论

可以，而且比"照着截图重写 UI"便宜一个数量级 —— 因为 ChatGPT iOS 的界面不是编译进
`ChatGPT.framework` 的 SwiftUI，而是一层 **Valdi（TS/JS → 原生视图）** 的模块包：

- IPA 内 `OpenAIXPlat.framework/` 下有 **120 个 `.valdimodule`**，已还原成 **8,274 个 JS 文件 / 25.1 MiB**；
- 这些 JS 内部 import **只有 61 个模块** 解析不到（就是宿主必须提供的原生桥），其余全部自洽；
- Valdi 本身是 **MIT 开源**（`Snapchat/Valdi`，iOS 为 Tier 1），支持把 Valdi 嵌进既有原生 App、
  支持用 `.d.ts` + `@ExportModule` 声明"polyglot 模块"由 ObjC/Swift 实现；
- Agent 侧的"功能"另有第二条更干净的缝：UI 用 **JSON-RPC app-server 协议**（73 个方法）
  跟引擎通信，方法名/参数类型都完整暴露在 `codex_protocol` / `codex_core` 里。

所以正确的做法不是去改那个 213 MB 的 Mach-O（做不到、也不该做），而是：

> **把 Valdi 运行时装进我们的 App，跑 ChatGPT 那套 UI 模块；把原生桥和 app-server 换成 minis 的实现。**

壳是真壳（不是仿制），功能是真功能（minis 的 agent、iSH 沙箱、providers、记忆、工具）。

---

## 2. 事实基础

### 2.1 包里到底有什么

| 层 | 位置 | 体量 | 说明 |
|---|---|---|---|
| 原生宿主 | `ChatGPT.framework/ChatGPT` | 213 MiB Mach-O | Swift/ObjC，含 Valdi 运行时引用（`ValdiRootView`、`ValdiRuntime`、`Sidebar`） |
| 跨平台 UI 运行时 | `OpenAIXPlat.framework/` | 17.5 MiB + 120 个 `.valdimodule` | Valdi 运行时 + 全部 UI 模块；`valdi_api_version` = **535** |
| UI 源码 | 上述 `.valdimodule` 解包 | 8,274 JS / 25.1 MiB | 组件、样式、字符串（60+ 语言）、导航、屏幕 |
| 资源 | `Assets.car`（5.9 MiB）等 | — | 图标、图片、字体 |

JS 里有 `isVersionAtLeast(461)`、`isVersionAtLeast(195)` 之类的守卫，说明这份包本身
**就是按"运行时可能更老"写的**，可以在低于 535 的 Valdi 运行时上降级运行 —— 对我们有利。

### 2.2 模块自洽度（`analysis/valdi/`）

- 120 个模块、8,274 个 JS、25.1 MiB；
- 解析不到的 import：**61 个 specifier**（去歧义后成员引用 **954 处**）；
- 其中多数是 Valdi 官方模块（`valdi_http`、`valdi_webview`、`valdi_platform_alert`、
  `valdi_platform_browser`、`valdi_navigation`、`valdi_ui_theme`、`coreutils`、`drawing`…），
  开源仓库里就有实现，等于白送；
- 真正属于 OpenAI 私有的只有十来个：`NativeHTTPClient`、`NativeChatGPTApplication`、
  `oai_authentication*`、`oai_metrics_service`、`oai_tracing`、`oai_device_integrity`、
  `oai_crypto`、`client_sql`、`persistence` 等。

### 2.3 Agent 引擎的缝

`codex_core/src/clients/api/AppServerClient` + `AppServerTransport`：JSON-RPC，
方法形如 `thread/read`、`thread/turns/list`、`turn/start`、`turn/steer`、`item/*`、
`command/exec`、`fs/*`、`model/list`、`item/commandExecution/requestApproval`。
扫出 **73 个方法/通知**，全部参数类型在 `codex_protocol/src/app_server/*`。

这套语义和 minis 的能力几乎是 1:1：

| app-server 概念 | minis 现成实现 |
|---|---|
| `thread/*`（列表、读、归档、改名、fork） | `ChatStore`（actor）、`SessionTree`、`SessionDuplicateTitle` |
| `turn/start`、`turn/interrupt`、`item/*/delta` | `AgentRuntime` 流式事件、`ChatMessage` |
| `item/commandExecution/*`、`command/exec` | iSH shell 执行、`ToolBlockStatus` |
| `item/commandExecution/requestApproval` | 工具审批流程（permission） |
| `fs/readFile|writeFile|readDirectory` | workspace 挂载点（`minis://workspace/`） |
| `model/list`、`config/read` | `Providers`、`ProviderConfig*` |
| `thread/tokenUsage/updated` | 用量统计 |

---

## 3. 架构

```
┌──────────────────────────────────────────────────────────────┐
│  Shell（原样复用，8,274 JS）                                  │
│  oai_ui / valdi_ui / widgets / dil_* / oai_conversation       │
│  codex_ui（thread_page、composer、thread_list、settings）      │
└───────────────▲──────────────────────────▲───────────────────┘
                │ Valdi 原生桥（61 个）      │ app-server JSON-RPC（73 方法）
┌───────────────┴──────────────┐  ┌────────┴───────────────────┐
│ Bridge（ObjC/Swift）          │  │ Engine（Swift，新增）        │
│ · Valdi OSS 自带：直接引      │  │ MinisAppServer              │
│ · OpenAI 私有：重写           │  │  ├─ thread/*  → ChatStore   │
│   - NativeHTTPClient → 不用   │  │  ├─ turn/*    → AgentRuntime│
│   - NativeChatGPTApplication  │  │  ├─ item/*    → 流式映射     │
│   - auth/metrics/tracing → 空 │  │  ├─ command/* → iSH         │
└───────────────┬──────────────┘  │  └─ fs/*      → workspace   │
                │                 └────────┬───────────────────┘
┌───────────────▼──────────────────────────▼───────────────────┐
│  Minis Core（不动）                                            │
│  Agent / Providers / iSH 沙箱 / Tools / Memory / Sync / Jobs   │
└──────────────────────────────────────────────────────────────┘
```

两条缝，优先级不同：

- **Seam B（app-server）先做** —— 用户看到的一切"功能"都从这里进；写 Swift 实现，
  不碰 JS，壳零改动。
- **Seam A（原生桥）按需做** —— 先把 Valdi OSS 的实现接上，缺哪个补哪个。

### 3.1 接入点（本仓库内）

- 根视图：`src/ios/MinisApp.swift` L225 `WindowGroup { ContentView() }`；
  M0 起加一个开关，走 `ValdiRootView`（`UIViewControllerRepresentable` 包住 Valdi 的 root VC）
  替代 `ContentView()`，其余 SwiftUI 页面（onboarding、权限、后台任务）保留。
- 最低系统：工程是 `IPHONEOS_DEPLOYMENT_TARGET = 26.2`，远高于 Valdi 要求的 15.0，无兼容负担。
- 沙箱/执行：`src/ios/Agent/ISH`、`src/ios/iSH`；会话存储：`src/ios/Agent/Chat`（`ChatStore`）。
- 新代码落位建议：`src/ios/Valdi/`（宿主 + 桥）、`src/ios/Agent/AppServer/`（协议映射）。

### 3.2 为什么不是"改二进制"

- 主二进制是 213 MiB 的 Swift/ObjC 混合体，没有可替换的"功能插槽"；
- SwiftUI 视图是代码不是 nib，壳的价值在**可运行的 JS**，不在 Swift；
- 重签名 + 注入 dylib 只能换入口，换不了功能，且每次壳升级都要重来。

---

## 4. 模块政策

按 `analysis/valdi/classification.json`（启发式，后面会人工复核）：

| 类 | 模块数 | 体量 | 处理 |
|---|---:|---:|---|
| **KEEP**（纯 UI / 设计系统 / 运行时） | 54 | 17.1 MiB | 原样打包：`valdi_*`、`oai_ui`、`widgets`、`dil_*`、`oai_core`、`markdown*`、`math_jax`、`latex`、`lottie`、`svg`、`drawing`、`code_highlight` |
| **ADAPT**（屏幕在，数据源要换） | 44 | 5.1 MiB | 保留界面，接 minis：`codex_ui`(1.9 MiB)、`codex_core`(1.1 MiB)、`oai_conversation`(0.28 MiB)、`chatgpt_library`、`personalization_settings_ui`、`memory_settings_ui`、`custom_instructions_ui`、`chatgpt_services` |
| **DROP**（没有后端就是死页） | 22 | 2.8 MiB | 不打包：`chatgpt_wallet*`、`chatgpt_shopping`、`chatgpt_finance*`、`chatgpt_subscription_pricing*`、`chatgpt_ads`、`chatgpt_multiplayer`、`chatgpt_health*`、`chatgpt_family`、`chatgpt_maps`、`chatgpt_explore_feed`、`chatgpt_global_search`、`olympic_*` |

具体到"聊天界面用哪套"：

1. `codex_ui/thread_page`：**推荐主用**。它本来就是"带工具调用的 agent 对话"——
   命令输出块、文件变更、审批、模型选择、上下文用量、plan mode，全都在 JS 里；
   这正是 minis 的形态（沙箱命令 + 工具 + 审批）。
2. `oai_conversation`（`ConversationView` / `MessageComposerView` / 模型滑块 / 附件托盘）：
   长得最像 ChatGPT，作为 composer 的组件来源，或作为"纯聊天"模式。

两者都是同一套 `valdi_ui`/`widgets` 组件，混用成本低。

---

## 5. 里程碑

### M0 — 宿主可行性验证（1–2 天，**止损点**）

目标：证明"我们的 App 能跑这份 UI"。

1. `npm i -g @snap/valdi`，用公开 Valdi 起一个 hello world iOS app；
2. 把 120 个 `.valdimodule` 放进 bundle，用 Valdi 的 bundle 加载 API 挂上；
3. 在 ObjC 里实现最小一组桥（`ApplicationBridge`、`DeviceBridge`、`NativeLogging`），
   让 `oai_ui/src/components/Sidebar` 能渲染出来；
4. 记录：公开运行时的 API 版本、加载器差异、缺哪个桥、崩溃点。

**判定**：能出现侧边栏（哪怕是空数据）= 通过；拿不到 `/sidebar` 的实测结果 = 转 §7 退路。

### M1 — 走通一条消息（1–2 周）

- `MinisAppServer`（Swift）：`initialize`、`thread/start|list|read`、`turn/start`、
  `item/*/delta`、`turn/completed`、`turn/interrupt`；
- 一个 provider（先用用户自己的 key），流式输出接到 `codex_ui` 的 transcript；
- 侧边栏列表接 `ChatStore` 的会话。

**判定**：在 ChatGPT 壳里发出一句话，看到 minis 的流式回复，会话能落库、能重开。

### M2 — 工具与沙箱（2–4 周）

- `command/exec` + `item/commandExecution/outputDelta` → iSH；
- `item/commandExecution/requestApproval` → 现有审批 UI，接壳里的审批卡片；
- `fs/*` → workspace；`item/fileChange/patchUpdated` → 真实 diff；
- `model/list` / `config/read|batchWrite` → providers + 设置。

**判定**：让 agent 在壳里跑一条 `ls`/装包/改文件，审批卡片是壳的样式。

### M3 — 设置与外围（3–4 周）

- 设置树：`personalization_settings_ui`、`memory_settings_ui`、`custom_instructions_ui`
  换成 minis 的存储；丢弃 DROP 模块的入口；
- 语音/附件/图片/分享扩展；`valdi_http` 替成 minis 的网络栈（若保留某些 JS 请求）。

### M4 — 打磨与分发

- 图标/启动图/应用名替换；移除 OpenAI 品牌资产；
- 构建脚本：`scripts/valdi/` 里加"从 IPA 重新解包 + 生成 bundle"的一键流程；
- 分发形态见 §6。

---

## 6. 约束与风险

| 风险 | 影响 | 处置 |
|---|---|---|
| 公开 Valdi 运行时与 535 的 API 差异 | 部分组件降级/崩溃 | M0 先测；JS 已有 `isVersionAtLeast` 守卫；必要时给我们自己的 Valdi 打补丁（MIT 允许） |
| bundle 加载器不同（OpenAI 是自建 loader） | 起不来 | M0 验证；退路是用 `valdi build` 把我们需要的模块重新编译成自己的 bundle（有 JS 源，可编译） |
| JS 是压缩过的 | 可维护性差 | **不手改**；视为 vendored 产物，只替换 service 层（`codex_core/clients/*`、`chatgpt_services/*`），维护一份 patch 清单 |
| 部分屏幕其实是原生 Swift | 视觉不连续 | M0 用 Valdi 调试器枚举根组件，列出原生页清单，逐个用 Valdi 重做或删 |
| 体积 | 安装包 +25 MiB（JS）+ 资源 + Valdi runtime | 可接受；DROP 后约 +20 MiB |
| 许可 | OpenMinis 是 GPLv3；Valdi 是 MIT；ChatGPT 的 JS/资源是 OpenAI 的 | 自用/侧载无碍；上架需替换品牌资产与壳代码来源，这条在 M4 前定 |
| App Store 审核 | 二进制里有别人的 UI 资源 | 同上；现实分发是侧载/TestFlight 内测 |

---

## 7. 退路（M0 不通过时）

不放弃这个方向，只换执行方式：**把 JS 当规格，不把它当运行时。**

- 我们已经有真组件源码（`oai_ui/components/*`、`dil_*` 设计系统、`widgets`）、
  真字符串表、真样式常量、真尺寸；
- 用它们生成 SwiftUI 组件库（而不是照截图猜），Cody 现有的逐屏复刻路线会快很多，
  且保真度显著高于"看图仿"；
- agent 侧仍然走 `MinisAppServer` 的思路（协议变成 Swift 内部接口），这部分工作不浪费。

---

## 8. 本次已产出

```
scripts/valdi/analyze.mjs          # 模块清单 + import 图 + 外部面
scripts/valdi/native-surface.mjs   # 原生桥成员面（启发式）
analysis/valdi/modules.json        # 120 模块 / 8,274 文件 / 25.1 MiB
analysis/valdi/graph.json          # 解析后的依赖图 + 61 个外部 specifier
analysis/valdi/native-surface.md   # 61 个原生模块 / 954 个成员引用
analysis/valdi/classification.json # KEEP / ADAPT / DROP
```

复现：

```powershell
node scripts/valdi/analyze.mjs D:\OrcaWorkspace\_re\chatgpt-ipa\valdi analysis\valdi
node scripts/valdi/native-surface.mjs D:\OrcaWorkspace\_re\chatgpt-ipa\valdi analysis\valdi
```

---

## 9. 下一步（M0 的具体动作）

1. `npm i -g @snap/valdi && valdi dev_setup`；
2. `valdi bootstrap` 一个空工程，`valdi install ios`，确认能跑；
3. 把 `oai_ui` + `valdi_ui` + `widgets` + `dil_*` 的 `.valdimodule` 拷进资源，
   写 20 行加载代码，试着 `require('oai_ui/src/components/Sidebar')`；
4. 报错清单就是 M0 的产出。
