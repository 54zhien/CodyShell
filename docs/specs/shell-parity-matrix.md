# 壳/功能 对账表（ChatGPT 壳 × Minis 内核）

状态：对账稿，供 M0 前定范围
规则来源：用户 2026-11-29 的口径

---

## 0. 你的规则，形式化

| 编号 | 规则 | 我的实现方式 |
|---|---|---|
| **R1** | 外观/资产全用 ChatGPT 的 | Valdi JS 屏幕 + `Assets.car` + `dil_icon_assets` + 字体 + Lottie + 布局/间距/字号常量，原样打包 |
| **R2** | 后端服务全部去掉，换 minis 源码 | 删掉所有打 OpenAI 后端的 client（`chatgpt_services`、`codex_core/clients/*`、`oai_platform_services`、auth、wallet…），在 app-server 协议层接 minis 的 `ChatStore` / `AgentRuntime` / iSH / Tools / Providers |
| **R3** | ChatGPT 有、minis 没有的入口 → 去掉 | 见 §3 删除表 |
| **R4** | minis 有、ChatGPT 没有的入口 → 按同一套设计新增 | 见 §5 新增表：挂在哪个导航节点、用什么组件模板、对应哪个 minis 源文件 |

这三条合起来就是"壳 100% ChatGPT，功能 100% minis"，其中 R4 是唯一**需要设计**的部分，
而且不是"从零设计"——壳自带完整设计系统（`dil_core`/`dil_widgets`/`dil_generated_components`
+ `oai_ui/components/settings/*`），新增页面就是拿这些积木拼。

---

## 1. 可行性：壳分三层，保留度不同

| 层 | 规模 | 保留方式 | 需要动的工作 |
|---|---|---|---|
| **A. Valdi JS 屏幕** | 120 模块 / 8,274 JS / 25.1 MiB | **原样跑**（Valdi 运行时 MIT 开源） | 0 行改动，只接数据 |
| **B. 原生自定义视图** | JS 里显式要的只有 **5 个工厂**：`FilePreview`、`GlassPillPicker`、`InlineVideo`、`Lottie`、`NativeList` | ObjC/Swift 重新实现（`<custom-view>` 按名解析） | 5 个类，Lottie 可直接用开源库 |
| **C. 原生控制器** | 229 个 UI 类（含 Stripe/相机/Metal 头像/语音会话/Sites 预览） | **不是壳的主干**：是弹层、相机、支付、语音 orb 这类功能件 | 按 R3 删（支付、Sites、Bazaar），按 R4 重建（语音 → minis Speech） |

关键数字：**壳的屏幕几乎全在 A 层**。二进制里 229 个 UI 类看着多，但真正被 JS 当"零件"点名的只有 5 个工厂；
其余是 App 自己的原生弹层/相机/支付页，属于"功能件"而非"外观"。

`SCValdi*`（`SCValdiView`、`SCValdiTextView`、`SCValdiScrollView`、`SCValdiBlurView`、
`SCValdiGlassView`、`SCValdiWebView`、`SCValdiVideoView`…）是 Valdi 运行时自带的，开源仓库直接给。

---

## 2. 保留（形同、源也可留）

| 壳内入口 | 证据 | 处理 |
|---|---|---|
| 设计系统 | `dil_core`、`dil_widgets`、`dil_generated_components`、`dil_text`、`dil_charts`、`dil_icon_assets` | 原样 |
| 基础组件 | `oai_ui/src/components/*`（Text/Button/Icon/Row/Column/Sheet/SegmentedControl/Toggle…） | 原样 |
| 设置骨架 | `oai_ui/src/components/settings/Settings{Row,List,Section,ToggleRow,MenuRow,TextInputRow,ActionRow}` | 原样，作为 R4 的模板 |
| 侧边栏/导航 | `oai_ui` Sidebar、`valdi_navigation`、`valdi_ui` Subscreen | 原样，换数据源 |
| 内容渲染 | `markdown`、`markdown_diff`、`code_highlight`、`math_jax`、`latex`、`svg`、`lottie`、`drawing` | 原样 |
| 通用页面 | `settings_text_editor/TextEditorScreen`、`oai_web_launcher/WebPage`、`oai_conversation/media/ImageViewerPage` | 原样 |

---

## 3. 删除（壳有、minis 无）

模块级删除，共 **22 个模块 / 2.8 MiB**：

`chatgpt_wallet`、`chatgpt_wallet_core`、`chatgpt_wallet_approval`、`chatgpt_wallet_strings`、
`chatgpt_shopping`、`chatgpt_finance`、`chatgpt_finance_accounts`、`chatgpt_finance_connections`、
`chatgpt_finance_transactions`、`chatgpt_subscription_pricing`、`chatgpt_subscription_pricing_artwork`、
`chatgpt_family`、`chatgpt_health`、`chatgpt_health_preview`、`chatgpt_learning`、`chatgpt_explore_feed`、
`chatgpt_ads`、`chatgpt_multiplayer`、`chatgpt_maps`、`chatgpt_commerce_reporting`、
`chatgpt_beacon_artwork`、`olympic_*`

原生侧同步删除：Stripe 支付页、`ChatGPTBazaar*`（广告/展示位）、`ChatGPTSites*`（网页标注）、
`ChatGPTHealth*`（HealthKit 同步专属）、`ChatGPTAvatar*`（语音头像 orbs）。

> 判定口径：这些入口的全部数据都来自 OpenAI 账号体系（钱包、订阅、家人、购物、健康共享）。
> minis 没有对应后端，留着就是永远转圈的空页，按 R3 去掉。

---

## 4. 改造（形保留、源换 minis）

| 壳内入口 | 现在连的 | 改成 | minis 源 |
|---|---|---|---|
| `codex_ui/thread_list` 会话列表 | app-server `thread/list` | `thread/*` → `ChatStore` | `Agent/Chat/ChatStore`、`SessionTree` |
| `codex_ui/thread_page` 对话页（transcript、命令块、diff、审批卡、plan） | `turn/*`、`item/*`、`command/exec` | 事件流映射到 `AgentRuntime` | `Agent/Session`、`Agent/MessageList`、`Agent/ISH` |
| `codex_ui/composer`（模型选择、权限选择、附件、目标、队列） | `model/list`、`thread/settings`、`thread/queue/*`、`thread/goal/*` | Providers + 审批策略 + `Agent/Jobs` | `Providers/*`、`Agent/Jobs` |
| `codex_ui/settings` + `CodexProfile/Usage` | 账号、连接、用量 | 本机设置 + 用量统计 | `Views/Settings`、`Views/Chat/UsageStatsView` |
| `oai_conversation`（ConversationView / MessageComposer / 模型滑块） | ChatGPT 会话 | 纯聊天模式（无工具），或并到 thread_page | `Agent/Chat` |
| `memory_settings_ui` | ChatGPT 记忆 | minis 记忆 | `Views/Chat/SessionMemoryView`、`Views/Settings/MemoryManagementView` |
| `custom_instructions_ui` | 自定义指令 | minis Soul/系统提示 | `Views/Settings/SoulSettingsView` |
| `personalization_settings_ui` | 个性化选项 | 人格/语调设置 | `Views/Settings/AppearanceSettingsView` + Soul |
| `chatgpt_global_search` | 服务端搜索 | 本机全文搜索 | `Agent/Chat/ChatSearch*` |
| `chatgpt_library` | 云端文件库 | 工作区/挂载文件浏览 | `Views/Settings/MountedFolders*`、workspace |
| `oai_platform_services/AccountSettings` | OpenAI 账号 | 本机账户/关于 | `Views/Settings/AboutView` |

---

## 5. 新增（minis 有、壳无；按壳的设计新增入口）

挂在壳已有的两个导航节点下：**设置根**（`SettingsSection` + `SettingsNavigationAccessory` + `Subscreen`）
和 **Codex 设置页**（`CodexSettingsPage` 的分区结构）。

| minis 能力 | 新增入口 | 组件模板 | minis 源 |
|---|---|---|---|
| 技能 | 设置 › 技能（列表 + 启停 + 来源） | `SettingsList` + `Subscreen` | `Views/Skills/SkillsManagementView`、`Agent/Session/SkillStore`、`Views/Chat/SessionSkillsView` |
| MCP 集成 | 设置 › 集成 › MCP 服务器（增删改 / JSON 导入 / 会话级启用） | `SettingsSection` + 表单 | `Views/MCP/*` |
| 模型服务商（多实例、密钥、额度、思考规则、语音模型） | 设置 › 模型 › 服务商（列表 → 详情 → 额度） | `CodexSettingsContent` 结构 | `Views/Providers/*`、`Providers/*` |
| 挂载文件夹 / 共享文件夹 | 设置 › 数据 › 文件位置 | `SettingsRow` + 详情页 | `Views/Settings/MountedFoldersSettingsView`、`SharedFoldersSettingsView` |
| 环境变量 / Rclone 远端 | 设置 › 数据 › 环境与远端 | 表单页 | `EnvironmentVariablesView`、`RcloneAddServerView` |
| 存储管理 / Rootfs | 设置 › 数据 › 存储 | `StorageManagementView` 结构 | `Views/Rootfs`、`StorageManagementView` |
| 备份与恢复 | 设置 › 数据 › 备份 | 列表 + 目的地选择 | `BackupAndRestoreView`、`Backup*` |
| iCloud 同步 | 设置 › 数据 › 同步 | 开关 + 状态行 | `CloudSyncSettingsView`、`Agent/Sync` |
| 设备集成（健康/日历/提醒/通讯录/HomeKit/蓝牙） | 设置 › 集成 › 设备 | 权限列表（壳的 connector 页可作模板） | `Agent/Intents`、`NativeOffloads` |
| 语音（TTS/STT 引擎、声音） | 设置 › 语音 | 选择器 + 试听行 | `Providers/Voice`、`Agent/Speech` |
| 定时任务 | 复用 thread 的队列/目标入口（`thread/queue/*`、`goal`），指向 `Agent/Jobs` | 现有队列 UI | `Agent/Jobs`、`Views/Chat/ScheduledTaskDetailView` |
| 终端 / 根文件系统 | 复用 thread 里的命令块与 `command/exec` 终端视图；补一个"打开终端"入口 | 现有 terminal 视图 | `Agent/ISH`、`Agent/Shell` |
| 后台执行 / 增强后台 | 设置 › 高级 | 开关 + 说明 | `Agent/Background`、`EnhancedBackgroundSettingsView` |
| 网络出口（Tailscale 等） | 设置 › 网络（可选，v1 可略） | 表单 + 状态行 | `Shared/NetworkMonitor`、Go 网络层 |
| 日志 / 崩溃诊断 | 设置 › 关于 › 诊断 | 列表 | `LogManagementView`、`CrashDiagnosticsView` |
| 应用锁 / Face ID | 设置 › 隐私 | 开关 | `FaceIDProtectionSettingsView`、`AppLockOverlay` |

> 这些页面**不是新设计**：每一行都指定了壳里已有的组件模板（`SettingsRow`/`SettingsList`/`Subscreen`），
> 排版、字号、间距、圆角、动效全部继承，视觉上与 ChatGPT 原生设置页无法区分。

---

## 6. 冲突与边界

1. **同名不同义**：壳的 "Memory"（ChatGPT 记忆）与 minis 的 "Memory"（会话记忆 + 管理页）
   → 保留壳的入口与文案骨架，数据接 minis，删除"参考聊天记录"这类 OpenAI 专属选项。
2. **品牌位**：`Assets.car` 里的 OpenAI logo / wordmark / 应用图标 / 启动图是全套资产里唯一必须换的
   （否则装到手机上还是"ChatGPT"）。其余图片、图标、插画、动效原样保留。
3. **账号体系**：壳里所有"登录/订阅/额度"相关行（`AccountSettings`、paywall、`rateLimits`）
   → 删除或替换为"本机模型服务商"状态行；不做假登录。
4. **埋点**：`oai_metrics_service`、`oai_tracing` 保留接口、空实现，避免壳里的调用点报错。
5. **压缩代码**：壳 JS 是 minified，**不做手工编辑**；只替换 service 层模块（`codex_core/clients/*`、
   `chatgpt_services/*`、`oai_platform_services/*`），维护一份 patch 清单。

---

## 7. 结论

- **可行**。"全壳"成立的前提是把壳拆成 A/B/C 三层看：A 层（屏幕）几乎 100% 原样复用，
  B 层（自定义视图）只有 5 个工厂要重写，C 层（原生功能件）按 R3/R4 处理。
- **工作量集中在两处**：① app-server 73 个方法的 minis 实现；② §5 那批新增入口（约 16 个页面，
  全部用壳的组件模板拼）。
- **不需要**做的事：照图重写 UI、逆向 SwiftUI 布局、改 213 MiB 主二进制。
