# shell/

ChatGPT iOS 的 Valdi UI 模块，原样导入。

- 来源：`ChatGPT_1.2026.321.ipa` → `Frameworks/OpenAIXPlat.framework/*.valdimodule`（120 个）
- 已解包为每个模块一个目录，文件名 `src__a__b.js` 对应模块内路径 `src/a/b`
- 本仓库保留 **95 个**（去掉 22 个只有 OpenAI 后端才成立的模块 + 3 个 olympic_*），共 5,450 个 JS / 26.5 MB
- `modules.manifest.json` 记录每个模块的文件数与字节数

## 不改这里的东西

壳 JS 是压缩产物，**不做手工编辑**。功能替换发生在两处：

1. **原生桥**：`*Native` 模块由 Swift/ObjC 实现（Valdi polyglot module，`@ExportModule` + `VALDI_REGISTER_MODULE`）
2. **引擎协议**：`codex_core/src/clients/*` 背后的 app-server JSON-RPC 由 `MinisAppServer` 实现

需要改壳行为时，优先在 Swift 侧满足同名接口；实在要改 JS，单独维护 patch 清单并记录 diff。

## 被移除的模块

```
chatgpt_wallet* chatgpt_shopping chatgpt_finance* chatgpt_subscription_pricing*
chatgpt_family chatgpt_health chatgpt_health_preview chatgpt_learning
chatgpt_explore_feed chatgpt_ads chatgpt_multiplayer chatgpt_maps
chatgpt_commerce_reporting chatgpt_beacon_artwork olympic_*
```

重新导入（在解包机器上）：

```powershell
node scripts/valdi/analyze.mjs D:\OrcaWorkspace\_re\chatgpt-ipa\valdi analysis\valdi
node scripts/valdi/native-surface.mjs D:\OrcaWorkspace\_re\chatgpt-ipa\valdi analysis\valdi
```

## 许可

这些模块来自 ChatGPT 应用，属 OpenAI 的代码与资源。本仓库为私有，仅用于个人构建。
引入前请确认你的分发方式（自用侧载 / TestFlight 内测 / 上架）与相应条款相符。
