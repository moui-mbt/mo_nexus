# ADR-0007：UI 与 MoUI 边界

- 状态：Accepted
- 日期：2026-11-25
- 修订：2026-11-25 依赖升级到 MoUI 0.9.2（`moui_skia_renderer` 0.4.0 → 0.9.2）
- 修订：2026-11-27 依赖升级到 MoUI 0.10.1（输入光标行盒修复，MoUI #53）
- 修订：2026-11-28 依赖升级到 MoUI 0.10.2（`CommandIntent::Interrupt`，MoUI #54）
- 修订：2026-11-28 依赖升级到 MoUI 0.10.3（光标 overlay 预扫描修复，MoUI #56）
- 修订：2026-11-30 依赖升级到 MoUI 0.10.5（`moui`/`moui_skia_renderer`/`moui_terminal`/`moui_richtext` 统一 0.10.5）
- 修订：2026-12-16 依赖升级到 MoUI 0.11.0（`moui`/`moui_skia_renderer`/`moui_terminal`/`moui_richtext` 统一 0.11.0；0.11 移除 Carbon/Primer 预设，MoNexus 未使用，无需迁移）
- 修订：2026-12-16 `moui.project.json` 的 `id` 由 `monexus-desktop` 改为 `monexus_desktop`（MoUI CLI 要求 id 只含字母/数字/下划线，旧值一直无法通过 `moui doctor`/`moui build` 校验）；同时把本机 `moui` CLI 升到 0.11.0（0.7.2 的 Skia 完整性检查只认 `build.js`，0.11 包已改为 `build.mbtx`）
- 修订：2026-12-18 依赖升级到 MoUI 0.11.2（`moui`/`moui_skia_renderer`/`moui_terminal`/`moui_richtext` 统一 0.11.2；0.11.2 新增 CLI renderer 选择轴，MoNexus 不启用，Skia 仍是默认；无公共符号移除，无需源码迁移）。`moui` CLI 同步升到 0.11.2；该版本按 module 路径解析桌面构建产物，macOS 打包脚本移除临时产物路径 shim
- 修订：2026-12-25 依赖升级到 MoUI 0.11.3（`moui`/`moui_skia_renderer`/`moui_terminal`/`moui_richtext` 统一 0.11.3；0.11.3 新增 capability-gated show/unminimize、quit intent 与 clipboard change event 可选接线、doctor provenance 和 Vulkan soname 探测，并调整 packaging/CLI 可选参数与 manifest 校验）。MoNexus 未直接构造受影响字面量，也未新增可选服务接线；本次只同步依赖与 `moui` CLI pin，源码无需迁移
- 修订：2026-12-28 依赖升级到 MoUI 0.11.4（`moui`/`moui_skia_renderer`/`moui_terminal`/`moui_richtext` 统一 0.11.4；0.11.4 新增 animation timeline damage/keyed bindings、retained-layer sample fields、TransitionSpec overlay transitions、immediate button press feedback 与 macOS AppKit external event loop）。MoNexus 的 macOS external loop 与 overlay 过渡已通过上游 PR #189/#195 验证并发布；本次同步依赖、CI 与打包脚本的 `moui` CLI pin（本机 `moui` CLI 同步升到 0.11.4），移除 `moon.work` 的 vendor 覆盖，源码无需迁移
- 修订：2026-11-30 Bot/Chat 模型（ADR-0017）后页面收敛为 Workroom、Bot、Inbox、Tasks、Manage、Search、Settings
- 依据：`docs/architecture.md` r5 §10、§15、MoUI `docs/vendor-workflow.md`

## 背景

桌面端用 MoUI 0.11.4；框架缺能力时不能 fork，也不能让 vendor 覆盖进入提交。

## 决策

1. **独立仓库消费发布版**：`wzzc-dev/moui@0.11.4` 及子包；`apps/desktop` 用 `moui new` 结构，平台入口只做薄接线。
2. **TEA 结构**：`Model = HostProjection + UiState`；RPC 是 Effect，事件订阅是 Subscription；UI 不直接碰 ssh/文件/模型。
3. **MoUI 缺能力走官方 vendor 流程**：clone 到 `vendor/MoUI`（gitignored）、在 `moon.work` 做本地覆盖、验证并跑 MoUI gate、向上游提 PR；上游发布后 bump 版本并移除覆盖。禁止提交 `vendor/`，禁止孤儿补丁。
4. **页面**：Home（收件箱 + 全局任务）、Machines、Projects/Workspaces/Worktrees、Agents/Sessions、Tasks、Activity、Search、Settings。
5. **复用**：orca-moui 仅参考信息架构与视觉，确认许可前不复制代码；MoSpace（Apache-2.0）可复用交互模式并注明来源。
6. **V0.1 不做**：完整代码编辑器、插件市场、嵌入式浏览器、AI 操作 UI。

## 后果

- CI 只用注册表版本；vendor 覆盖只在本地开发时启用。
- UI 可在 host 不可用时显示最后投影并提示重连。
