# 仓库地图（Repo Map）

> **读取时机**：首次接触本仓、需要定位某个功能的代码位置、或新增代码／依赖前判断
> 应该放进哪个模块时
> **适用路径**：按主题

本文只做**定位导航**：先按用户行为找生产入口、共享判据和测试，再按目录判断代码归属。
事实源是各目录的源码、`package.json` 与 README；发现本文与代码不一致时，以代码为准并顺手修正本文。
依赖方向与解耦约束见 [`architecture-invariants.md`](architecture-invariants.md)。

## 按用户行为定位

模块约束从 [Desktop](../../apps/desktop/AGENTS.md)、[Mobile](../../apps/mobile/AGENTS.md)、
[Harmony](../../apps/eno-harmony/项目鸿蒙端开发指南.md)、[maker-core](../../packages/maker-core/AGENTS.md) 进入；下表记录现有入口，不另建任务生命周期框架。
`register.ts` 仍负责部分宿主接线，按表中的函数／IPC 名定位即可，不必从头阅读。

| 用户行为 | 生产入口与共享判据 | 从哪些测试开始 |
| --- | --- | --- |
| 兑换礼品卡（输入兑换码、粘贴礼品卡链接或点开 `cindy://gift/<code>`） | 两端共用 [giftCard](../../packages/maker-shared/src/giftCard.ts)（兑换码归一、响应投影、失败原因）与 [giftCardAmount](../../packages/maker-shared/src/giftCardAmount.ts)（印在卡面上的金额）。Desktop：[GiftCardRedeemDialog](../../apps/desktop/src/renderer/features/billing/GiftCardRedeemDialog.tsx) 经 [billing/index.ts](../../apps/desktop/src/main/billing/index.ts) 的 `PREVIEW_GIFT_CARD` / `REDEEM_GIFT_CARD` 请求，链接由 [deepLink.ts](../../apps/desktop/src/main/deepLink.ts) 收下。Mobile：[GiftCardSheet](../../apps/mobile/src/gift-card/GiftCardSheet.tsx) 与 [useGiftCardRedeem](../../apps/mobile/src/gift-card/useGiftCardRedeem.ts)，链接由 [+native-intent.ts](../../apps/mobile/app/+native-intent.ts) 交给 [giftCardIntent](../../apps/mobile/src/gift-card/giftCardIntent.ts)，根级 [GiftCardHost](../../apps/mobile/src/gift-card/GiftCardHost.tsx) 呈现。兑换码只在内存与请求体里，不进路由、日志或存储；是否可领取以 model-access-server 为准。 | [共享判据](../../packages/maker-shared/src/__tests__/giftCard.test.ts)、[卡面金额](../../packages/maker-shared/src/__tests__/giftCardAmount.test.ts)、[Desktop 弹窗](../../apps/desktop/src/renderer/features/billing/__tests__/GiftCardRedeemDialog.test.tsx)、[Mobile 面板](../../apps/mobile/src/__tests__/GiftCardSheet.test.tsx)、[Mobile 链接](../../apps/mobile/src/__tests__/giftCardIntent.test.ts) |
| 发送、排队、插话、停止后继续 | [AgentInputCoordinator](../../apps/desktop/src/main/maker-ipc/agent-input-coordinator.ts) 持有输入事务；[register.ts](../../apps/desktop/src/main/maker-ipc/register.ts) 的 `sendToSessionInternal` 接宿主发送；[agentInputQueue](../../apps/desktop/src/shared/agentInputQueue.ts) 定义队列契约。个人 IM / 官方 hook 的调用方账本见 [IM 轮次流程](im-turn-flow.md)。 | [coordinator](../../apps/desktop/src/main/maker-ipc/__tests__/agent-input-coordinator.test.ts)、[队列契约](../../apps/desktop/src/main/__tests__/agentInputQueue.test.ts) |
| 普通任务、伙伴与群任务切换权限 | [register.ts](../../apps/desktop/src/main/maker-ipc/register.ts) 的 `SET_PERMISSION_MODE` 与 [sessionPermissionChange](../../apps/desktop/src/main/maker-ipc/sessionPermissionChange.ts) 处理运行期变更；未加载运行时的持久化走 [sessionPermissionPersistence](../../apps/desktop/src/main/maker-ipc/sessionPermissionPersistence.ts)，伙伴专线同步走 [botPermissionSync](../../apps/desktop/src/main/maker-ipc/botPermissionSync.ts)。[permissionMode](../../packages/maker-shared/src/permissionMode.ts) 统一客户端的未知档位与 Full access 确认判据；实际执行权限仍由宿主／引擎决定。 | [权限持久化与专线同步](../../apps/desktop/src/main/maker-ipc/__tests__/sessionPermissionPersistence.test.ts)、[引擎控制](../../packages/maker-core/src/session-control.test.ts)、[跨端权限判据](../../packages/maker-shared/src/__tests__/permissionMode.test.ts) |
| 重启后发现中断任务、运行中断后续跑 | 启动候选由 [sessionActiveTurn](../../apps/desktop/src/main/localDb/sessionActiveTurn.ts) 判定，[interruptedResumeCandidates](../../apps/desktop/src/main/localDb/interruptedResumeCandidates.ts) 补展示信息；运行期自动续跑由 [interruptedTurnAutoResume](../../apps/desktop/src/main/maker-ipc/interruptedTurnAutoResume.ts) 分类，再回输入协调器。两者不是同一触发条件。 | [启动中断判据](../../apps/desktop/src/main/localDb/__tests__/sessionActiveTurn.test.ts)、[启动恢复对话框](../../apps/desktop/src/renderer/features/cc-agent/__tests__/InterruptedTasksResumeDialog.test.tsx)、[自动续跑判据](../../apps/desktop/src/main/maker-ipc/__tests__/interruptedTurnAutoResume.test.ts) |
| 新任务与伙伴选择默认模型 | Desktop 的 [newMakerDefaultTuple](../../apps/desktop/src/shared/newMakerDefaultTuple.ts) 选择默认组合；[botDefaultModelChain](../../apps/desktop/src/shared/botDefaultModelChain.ts) 复用推荐，但伙伴设置与新任务输入框选择独立。Mobile 的 [useNewSessionDefaultSelection](../../apps/mobile/src/session/useNewSessionDefaultSelection.ts) 调用 [newSession](../../apps/mobile/src/session/newSession.ts) 中的 `resolveNewSessionAutoDefault`，被控端默认与缓存由 [useNewSessionHostDefaults](../../apps/mobile/src/session/useNewSessionHostDefaults.ts) 提供。模型目录示例见[模型目录](../examples/model-catalog.md)。 | [默认组合](../../apps/desktop/src/renderer/lib/__tests__/newMakerDefaultTuple.test.ts)、[伙伴默认](../../apps/desktop/src/shared/__tests__/botDefaultModelChain.test.ts)、[手机默认与缓存](../../apps/mobile/src/__tests__/newSessionHostDefaults.test.tsx) |
| 手机新建任务、创建中继续输入、失败回编辑 | [new.tsx](../../apps/mobile/app/sessions/new.tsx) 组装页面；[prepareNewSessionCreation](../../apps/mobile/src/session/prepareNewSessionCreation.ts) 先保存草稿与附件，再预建 worktree；[newSessionCreation](../../apps/mobile/src/session/newSessionCreation.ts) 持有跨页面的乐观创建管线；[useNewSessionDraftRecovery](../../apps/mobile/src/session/useNewSessionDraftRecovery.ts) 恢复草稿。 | [乐观创建](../../apps/mobile/src/__tests__/newSessionCreation.test.ts)、[真实恢复 hook](../../apps/mobile/src/__tests__/useNewSessionDraftRecovery.test.tsx)、[草稿持久化](../../apps/mobile/src/__tests__/newSessionCreationPersistence.test.ts) |
| 更换应用图标（Mac 的 Dock、iPhone 主屏幕）、项目图标的可选图形 | 两端共用一份数据：应用图标的清单与母版在 [maker-shared/app-icons](../../packages/maker-shared/app-icons/README.md)，改完运行 `pnpm generate:app-icons` 生成 Desktop 的 Dock 图、Mobile 的预览与 [appIcons](../../packages/maker-shared/src/appIcons.ts) 清单；Desktop 入口为 [DockIconPicker](../../apps/desktop/src/renderer/components/settings/DockIconPicker.tsx) 与 [app-icon.ts](../../apps/desktop/src/main/app-icon.ts)，Mobile 入口为 [AppIconSettings](../../apps/mobile/src/settings/AppIconSettings.tsx)、[appIcon.ts](../../apps/mobile/src/platform/appIcon.ts) 与原生的 [with-app-icons](../../apps/mobile/plugins/with-app-icons.js)。项目图标的图形清单是 [projectIcons](../../packages/maker-shared/src/projectIcons.ts) 的 `PROJECT_SYMBOLS`，改完运行 `pnpm generate:project-symbols`，两端的 `projectSymbolIcons.ts` 不再逐个登记。 | [generate-icons.test.mjs](../../apps/desktop/scripts/generate-icons.test.mjs)、[appIcons.test.ts](../../apps/mobile/src/__tests__/appIcons.test.ts)、[DockIconPicker.test.tsx](../../apps/desktop/src/renderer/components/settings/__tests__/DockIconPicker.test.tsx) |
| 订阅余量、Cindy 余额与用量汇总（菜单栏面板、手机与 Mac 桌面小组件） | [quota-overview/service.ts](../../apps/desktop/src/main/quota-overview/service.ts) 与平台无关，负责收集、缓存、其他电脑离线保留与重建节奏；面板持有（`acquire`），远程请求租用（`lease`）。视图模型在 [menubar/collect.ts](../../apps/desktop/src/main/menubar/collect.ts)、[menubar/snapshot.ts](../../apps/desktop/src/main/menubar/snapshot.ts)。面板逻辑（任务动态、远控指示、快见底提醒、面板里的各种操作）在 [panelController.ts](../../apps/desktop/src/main/quota-overview/panelController.ts)；展现层只负责画出视图、上报操作：macOS 是 [menubar/service.ts](../../apps/desktop/src/main/menubar/service.ts) 驱动的原生 helper，其他平台的面板实现同一个 `QuotaPanelPresenter` 接入。手机侧见 [usageWidgetSync](../../apps/mobile/src/widgets/usageWidgetSync.ts)；iOS 组件在 `apps/mobile/plugins/usage-widgets`（后台刷新在 `modules/cindy-usage-widgets/ios`），Android 组件在 `apps/mobile/modules/cindy-usage-widgets/android`。Mac 桌面小组件复用 iOS 组件源码，扩展与构建在 [native/desktop-widgets](../../apps/desktop/native/desktop-widgets/AGENTS.md)，数据由 [desktopWidgets.ts](../../apps/desktop/src/main/quota-overview/desktopWidgets.ts) 写入。 | [面板与小组件租用](../../apps/desktop/src/main/menubar/__tests__/quotaInvalidation.test.ts)、[视图模型](../../apps/desktop/src/main/menubar/__tests__/snapshot.test.ts)、[收集与离线保留](../../apps/desktop/src/main/menubar/__tests__/collect.test.ts)、[手机取数](../../apps/mobile/src/__tests__/usageWidgetSync.test.ts)、[Mac 组件写入与刷新](../../apps/desktop/src/main/quota-overview/__tests__/desktopWidgets.test.ts) |
| 插件执行引擎（ACP）与插件路由模型（选模、准入、切换、多账号、远控与手机） | 通用 ACP 引擎在 [agents/acp](../../packages/maker-core/src/agents/acp/index.ts)，类型在 [common.ts](../../packages/maker-core/src/types/common.ts)（`EngineKind` / `matchEngineKind`）与 [agentKindConversion.ts](../../apps/desktop/src/shared/agentKindConversion.ts)。Desktop 注册表与端点在 [pluginHarnesses.ts](../../apps/desktop/src/main/cindy-brain/pluginHarnesses.ts)、[ghostHarnessesEndpoint.ts](../../apps/desktop/src/main/cindy-brain/runtime/ghostHarnessesEndpoint.ts) 与 [ghostModelsEndpoint.ts](../../apps/desktop/src/main/cindy-brain/runtime/ghostModelsEndpoint.ts)；准入与切换在 [pluginEngineSessionAdmission.ts](../../apps/desktop/src/main/maker-ipc/pluginEngineSessionAdmission.ts)、[sessionAgentSwitchHandler.ts](../../apps/desktop/src/main/maker-ipc/sessionAgentSwitchHandler.ts) 与 [pluginEnginesIpc.ts](../../apps/desktop/src/main/maker-ipc/pluginEnginesIpc.ts)；多账号在 [plugin-engine-accounts/runtime.ts](../../apps/desktop/src/main/plugin-engine-accounts/runtime.ts)；桌面与手机选择器在 [PluginEnginesSection.tsx](../../apps/desktop/src/renderer/components/new-chat/PluginEnginesSection.tsx)、[PluginModelsSection.tsx](../../apps/desktop/src/renderer/components/new-chat/PluginModelsSection.tsx) 与 [mobile/pluginEngines.ts](../../apps/mobile/src/session/pluginEngines.ts)。工程正本见 [ACP 插件执行引擎](acp-plugin-harness.md)。 | [ACP 会话](../../packages/maker-core/src/agents/acp/acp-session.test.ts)、[注册表](../../apps/desktop/src/main/cindy-brain/__tests__/pluginHarnesses.test.ts)、[准入](../../apps/desktop/src/main/maker-ipc/__tests__/pluginEngineSessionAdmission.test.ts)、[切换](../../apps/desktop/src/main/maker-ipc/__tests__/pluginEngineSessionSwitch.test.ts)、[多账号](../../apps/desktop/src/main/plugin-engine-accounts/__tests__/runtime.test.ts)、[桌面选择器](../../apps/desktop/src/renderer/components/new-chat/__tests__/PluginEnginesSection.test.tsx)、[手机插件引擎](../../apps/mobile/src/__tests__/pluginEngines.test.ts) |

同一行为涉及普通任务、伙伴、群、调度、本机与远程入口时，从公共入口反查调用方，保留产品规则明确的差异。
手机新建页的[表单编辑与恢复](../../apps/mobile/src/session/newSessionForm.ts)、
[工作区选择](../../apps/mobile/src/session/useNewSessionWorkspace.ts)、
[worktree 偏好同步](../../apps/mobile/src/session/useNewSessionWorktreeSync.ts)、
[语音与光标](../../apps/mobile/src/session/newSessionVoiceInput.ts)、
[模型运行选项校准](../../apps/mobile/src/session/newSessionRuntimeReconciliation.ts)和
[待发消息的会话适配](../../apps/mobile/src/session/mobileOutboxSessionAdapter.ts)可直接测试；
创建前的附件与草稿写盘复用 [persistNewSessionCreationDraft](../../apps/mobile/src/session/persistNewSessionCreationDraft.ts)。
最小草稿、附件与异步夹具复用 [fixtures/newSession](../../apps/mobile/src/__tests__/fixtures/newSession.ts)。
测试优先直接 import 生产模块或挂载真实 hook；价值门槛与源码契约的适用范围见
[工程约定 §3.2](engineering-conventions.md#32-新增测试的价值门槛)，选测入口见[开发流程](development-workflow.md)。
创建中继续输入、离线历史与后台失败优先核对对应测试，鸿蒙回归入口见[验证清单](../../apps/eno-harmony/docs/verification-plan.md)。

### 公共入口速查

- **双启动器会话控制**：共享 [sessionControlService.ts](../../apps/desktop/src/main/maker-ipc/sessionControlService.ts)，由 [Desktop](../../apps/desktop/src/main/maker-ipc/register.ts) 与 [Node Host](../../apps/host/src/agent/session-control.ts) 分别装配。
- **Inbox 与首页任务分组**：[liveTaskPriority.ts](../../packages/maker-shared/src/liveTaskPriority.ts) 与 [mobileHome.ts](../../packages/maker-shared/src/mobileHome.ts) 是共享判据，Mobile 入口见 [HomeSurface.tsx](../../apps/mobile/src/session/HomeSurface.tsx)。
- **Orca Worker 注意力状态**：[workerAttentionStore.ts](../../apps/desktop/src/renderer/features/cc-agent/lib/workerAttentionStore.ts)。
- **机械门禁与规则检索**：[工程检查](../../scripts/check-engineering-guards.mjs)、[测试卫生](../../scripts/check-test-hygiene.mjs) 与[规则检索](../../scripts/rule-index.mjs)（`pnpm rules:for <路径…>`）。

## 顶层结构

| 路径        | 说明                                                                                                                           |
| ----------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `apps/`     | 终端产品（desktop、mobile、eno-harmony、harmony）与随包分发的二进制资产                                                                              |
| `packages/` | 客户端共享能力包（与 render／main 解耦，详见下表）                                                                             |
| `config/`   | 区域端点清单（CN / Global 的公共配置与本地 dev 模板）；新 worktree 的本地配置准备见[环境安装](environment-setup.md) |
| `scripts/`  | 仓库级工程脚本：dev 启动包装、agent 二进制拉取（`ensure-agent-binaries.mjs`）、i18n／endpoint／文档等校验 guard、worktree 管理 |
| `tools/`    | claude／codex／ripgrep／pi 四个 Desktop runtime 的版本 pin（`latest.json`）与更新器（`update.mjs`）                            |
| `docs/`     | 规则文档：`dev-rules/`（工程）、`product-rules/`（产品）、`design-rules/`（设计入口）、`legal/` 等                             |

## apps/

| 路径                                                         | 说明                                                                                                                                                                                                                                                                                                                            |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `apps/desktop`                                               | Cindy 桌面客户端（Electron + Vite），源码分 `main/`（主进程：业务逻辑、maker-host／maker-ipc、localDb、device-link、mcp-integrations、cindy-brain 等）、`renderer/`（纯渲染 UI：features、panels、themes、i18n 等）、`preload/`（最小桥接层）、`shared/`（主／渲染共享类型与常量）；SQLite migration 在 `apps/desktop/drizzle/` |
| `apps/mobile`                                                | Cindy 手机客户端（Expo / React Native）：同账号登录、发现并远程控制桌面设备、镜像会话                                                                                                                                                                                                                                           |
| `apps/eno-harmony` | Cindy HarmonyOS 原生客户端（ArkUI + ArkTS）：远程控制桌面 Cindy；独立 DevEco 工程，第一期聚焦认证、Device Link、任务消息、图片附件和核心交互 |
| `apps/harmony` | 上游官方原生鸿蒙手机控制端（Stage / ArkUI），`ets/pages` 为页面，`ets/services/workspace.js` 为账号与 Device Link 生命周期；入口见 [AGENTS.md](../../apps/harmony/AGENTS.md) 与 [harmony-development.md](harmony-development.md)。功能尚不完整，本 fork 不修改，现阶段也不作功能依据 |
| `apps/host` | 无头 Node Host 启动器，与 Desktop 共用 `*Core.ts` 业务主体，修改共享主体端口时须同步更新。 |
| `apps/cindy-headless` | 无头 CLI 与自动运行入口。 |
| `apps/remote-daemon` | 独立远端守护进程。 |
| `apps/web` | Web 端界面。 |
| `apps/claude-code-bin`、`apps/codex-bin`、`apps/ripgrep-bin`、`apps/pi-bin` | 随桌面端分发的预编译 CLI 二进制（按平台分目录）。不是构建包、不进 git 历史；版本由 `tools/<kind>/latest.json` pin，`pnpm install` postinstall 按需下载 |
| `apps/android-platform-tools-bin`                            | Android platform-tools（adb 等）二进制，当前仅 win32-x64，用于连接安卓设备                                                                                                                                                                                                                                                      |

## packages/

「主要使用方」按各 `package.json` 的 workspace 依赖核对；mobile 只直接依赖其中
5 个（auth-client、device-link、maker-shared、model-providers、voice-input-core）。

| 包                                                        | 一句话用途                                                                                                                                                            | 主要使用方                                                                         |
| --------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| `maker-core`                                              | Cindy 核心：agent 抽象（BaseAgent）、session 编排与事件流，零 Electron 依赖；改动前必读 [`maker-core-and-agent-behavior.md`](maker-core-and-agent-behavior.md)        | desktop、lizi-mcps、orca-workflow                                                  |
| [`design-tokens`](../../packages/design-tokens/package.json) | DTCG reference / semantic / 薄 component 字典与 Terrazzo 生成合同                                                                                                     | DS-8 已接 Desktop 生产颜色、主题与通用基础；DS-9 消费现有链路，Mobile 后续独立接管 |
| `maker-shared`                                            | 桌面与手机共享的展示层契约模型，零 React／Electron／Expo 依赖                                                                                                         | desktop + mobile                                                                   |
| `maker-cc-manager`                                        | cc-remote：跑在远程 SSH 机器上的 NDJSON RPC 守护进程，封装 Claude Agent SDK，向本地桌面暴露多会话／detach-reattach 能力                                               | desktop（remote-ssh）                                                              |
| `maker-pi-manager`                                        | pi-remote：跑在远程 SSH 机器上的 PI 单例 daemon（TS NDJSON RPC + unix socket bridge），持有 pi 会话、条件 restart、空闲回收                                           | desktop（remote-ssh）                                                              |
| `maker-remote-ssh`                                        | SSH remote：连接池、`~/.ssh/config` 读写、凭据解析，零 Electron 依赖                                                                                                  | desktop                                                                            |
| `maker-scheduler`                                         | 定时任务：cron 引擎 + storage／runner／notifier 接口                                                                                                                  | desktop、lizi-mcps                                                                 |
| `orca-workflow`                                           | Orca 多 worker 协同的 lead 侧：MCP 桥接 + lead prompt；入口见 [orca-workflow](../../packages/orca-workflow/package.json)                                            | desktop                                                                            |
| `device-link`                                             | 跨设备远程控制（同账号互联）：envelope 协议、IPC 隧道 allowlist、重连／心跳；零依赖，WS 实现由 host 注入                                                              | desktop + mobile                                                                   |
| `agent-net*` | 加密互联（直连与中转）、协议及原生传输。 | desktop + mobile + host + harmony |
| `model-compat` | 模型能力表与兼容层；协议转换分别由 `anthropic-*-bridge` 和 `responses-*-bridge` 处理。 | desktop + host |
| `plugin-protocol` | 插件清单与分发契约。 | desktop、cindy-tools |
| `frontmatter` | Markdown 头部的唯一解析与写回入口，只按纯数据解析；其他位置不直接使用 `gray-matter`。 | desktop、host、maker-core、project-context |
| `auth-client`                                             | 平台无关的 Cindy auth-server 客户端契约（zod）                                                                                                                        | desktop + mobile                                                                   |
| `model-providers`                                         | 模型供应商目录、Registry 资料合并与路由抽象；见[模型目录示例](../examples/model-catalog.md)                                                         | desktop + mobile                                                                   |
| `anthropic-compat-proxy` | 本地回环 HTTP／WebSocket 代理：剥离 Anthropic 专有字段供 Claude Code SDK 访问非 Anthropic 后端；Codex／Claude Code／Pi 共用请求大小控制与附件恢复 | desktop、host |
| `anthropic-responses-bridge`                              | 挂载在 `anthropic-compat-proxy` 回环 HTTP 代理内部的进程内协议转换处理器：作为 `RoutingDecision.localHandler` 完成 Anthropic Messages API ↔ OpenAI Responses API 转换 | desktop                                                                            |
| `responses-anthropic-bridge`                              | 本地 Responses → Anthropic Messages 桥：请求、图片／工具／thinking 转换与 Responses SSE 回译                                                                          | desktop                                                                            |
| `lizi-mcps`                                               | 可复用 MCP server 集合（Google 套件、GitHub／GitLab、浏览器、scheduler 等）                                                                                           | desktop                                                                            |
| `cindy-tools`                                             | 意识（Ghost）系统内部工具集（MCP），含 ghost 总机（`ghost_list` / `ghost_info` / `ghost_call`）                                                                       | desktop                                                                            |
| `browser-control-runtime`                                 | 浏览器自动化运行时适配层（playwright-core + MCP）                                                                                                                     | desktop、lizi-mcps                                                                 |
| `file-browser-core`                                       | 文件浏览核心：workdir 扫描、ignore 匹配、ripgrep 搜索；本地后端与远程守护进程共享                                                                                     | desktop、remote-file-service                                                       |
| `remote-file-service`                                     | 远程文件服务：跑在远程 SSH 机器上的 NDJSON RPC 守护进程，封装 file-browser-core                                                                                       | desktop                                                                            |
| `github-client` / `gitlab-client`                         | GitHub REST v3 ／ GitLab REST v4 客户端，零运行时依赖                                                                                                                 | desktop／lizi-mcps                                                                 |
| `embedding-client`                                        | OpenAI `/v1/embeddings` 兼容客户端（走网关）                                                                                                                          | desktop                                                                            |
| `heartbeat-client`                                        | 在线心跳：周期上报维持在线状态，零依赖                                                                                                                                | desktop                                                                            |
| `lizi-im`                                                 | IM 传输层（飞书等 WS 通道）：凭据存储、附件下载、统一发送 API；host 注入适配                                                                                          | desktop                                                                            |
| `project-context`                                         | agent 维护的项目知识层（commit 驱动的 markdown CLI）                                                                                                                  | desktop（maker-ipc）                                                               |
| `voice-input-core`                                        | 语音输入核心：供应商无关的听写状态机与润色守卫                                                                                                                        | desktop + mobile                                                                   |

## 本机应用 Agent 接入

Desktop 的 `main/local-agent/` 提供经 Cindy 主题确认授权的通用本机 Agent API，复用 maker-core 的引擎与内存 Session；应用自己的界面、记录、上下文和业务工具留在调用方。从[本机接入生产入口](../../apps/desktop/src/main/local-agent/)核对协议、存储和兼容边界，独立客户端示例在 `scripts/examples/`。

## 校验下载与工具安装

Desktop 发行资产统一走 `main/downloader/index.ts`；通用工具安装位于
`main/managed-tools/`；下载／安装进度统一为 `shared/downloadProgress.ts`，界面用
`components/ui/download-meter.tsx`。接入方法见[下载入口](../../apps/desktop/src/main/downloader/index.ts)与[受管工具安装](../../apps/desktop/src/main/managed-tools/)。
