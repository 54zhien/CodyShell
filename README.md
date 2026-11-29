# CodyShell

ChatGPT 的壳 + Minis 的内核。

- **壳**：ChatGPT iOS 的 Valdi UI（`shell/modules/`，95 个模块 / 5,450 个 JS 文件 / 26.5 MB），原样复用。
- **内核**：OpenMinis（本仓库的 `src/`、`deps/`），agent、providers、iSH 沙箱、工具、记忆。
- **接缝**：Valdi 原生桥（61 个）+ Codex app-server JSON-RPC（73 个方法），由我们实现，壳内 JS 不改。

设计文档见 `docs/specs/`：

| 文档 | 内容 |
|---|---|
| `chatgpt-shell-on-minis.md` | 三层架构、两条缝、里程碑与止损点 |
| `shell-parity-matrix.md` | 保留 / 改造 / 删除 / 新增 四张对账表 |
| `bundle-id-and-signing.md` | bundle id 改动范围与重签清单 |

Bundle 身份已落到 `com.imzhien.cody`（扩展 `com.imzhien.cody.{AgentWidget,FileProvider,ShareExtension}`，
容器 `group.com.imzhien.cody` / `iCloud.com.imzhien.cody`）。

---

## 当前阶段：M0

M0 只回答一个问题：**Valdi 运行时能否在 GitHub 的 macOS runner 上跑起来，并加载这套壳模块。**

| 步骤 | 状态 |
|---|---|
| 工具链探测（Valdi CLI / Xcode / bootstrap / build） | 由 `.github/workflows/valdi-probe.yml` 执行；本机是 Windows，一切构建都在 Actions |
| 最小宿主工程（Valdi root + 壳模块） | 待 M0 探测通过后落地 |
| 侧边栏渲染 | M0 判定标准 |

没有 Mac 也能走完全程：runner 上装 Valdi、选 Xcode 26.5、编出 `Payload/*.app`，
产物签名为 unsigned IPA，下载到 Windows 后用 Sideloadly / AltStore 自签装机。

---

## 仓库结构

```
src/                OpenMinis 源码（iOS + Android）
deps/               原生依赖（iSH / PRoot / FFmpeg / Alpine …，按 BUILDING.md 构建）
shell/modules/      ChatGPT 的 Valdi UI 模块（原样导入，不手改）
shell/modules.manifest.json
scripts/valdi/      壳分析工具（模块图、原生桥面）
scripts/ci/         CI 脚本
analysis/valdi/     分析产物（模块清单、依赖图、原生桥面）
docs/specs/         设计与对账文档
```

## 与上游同步

```bash
git remote add upstream https://github.com/OpenMinis/OpenMinis.git
git fetch upstream && git merge upstream/main
```

本仓库不是 GitHub Fork（fork 会继承上游公开性），壳资源只放在私有仓库。

## 构建

- **M0（现在）**：Actions → `valdi-probe` → 看日志与工件。
- **M1 起**：`deps/build_*.sh` + `src/ios/Minis.xcodeproj`，由 Actions 的 `macos-26` 跑；
  首次全量构建包含 iSH / FFmpeg / Alpine rootfs，耗时以小时计，需要缓存。
