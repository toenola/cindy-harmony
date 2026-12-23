# 行为对齐 Mobile（iOS / Android）的实现原则

> 状态：已决定（2026-08-04）；本文说明行为事实源与 Harmony 专属对齐要求，修改任何用户可见行为前阅读。
>
> 本文件是 Harmony 客户端**用户可见行为**的实现准绳：实现任何消息 / 交互 /
> 渲染 / 加载行为前，先读对应的 Mobile 或共享纯逻辑源码，确认语义后再写
> ArkTS；**禁止凭猜测或想当然发明行为**。

iOS 与 Android 行为不同时以 iOS 为准。上游官方鸿蒙端 `apps/harmony` 功能尚不完整，现阶段不作依据，见 [D-018](./decision-log.md#d-018功能对齐-ios暂不参考官方鸿蒙端)。

视觉与组件选型不按 iOS 皮肤迁移，以[鸿蒙界面规范](./harmony-ui-design.md)为准。下文的 iOS 样式案例记录存量依据，涉及视觉冲突时按鸿蒙界面规范收敛。

2026-12-22 用户改定鸿蒙语音输入。点麦克风展开输入框并开始录音，识别原话实时显示在光标或选区处，再点结束并润色本次语音。录音中点发送，等本次有效结果写入草稿后再发送。手动编辑结束录音并保留编辑后的文字，切换任务或退后台保留已显示内容。全屏输入和提问补充都使用点按。输入框随字数增减，顶部以标题栏为限，达到上限后正文滚动；手动拖出的高度是最低高度。

## 1. 为什么

- **三端体验一致**：Mobile（iOS / Android）本身是对齐 Desktop 行为实现的；
  Harmony 再对齐 Mobile，就能保证三个客户端展示与交互一致，用户换设备不困惑。
- **降低开发成本**：判定逻辑、阈值、状态机、数据模型都有现成权威实现，
  移植语义比重新设计快得多。
- **避免理解偏差**：曾因未读 Mobile 代码，误以为"粘贴文本块"由
  `pastedTextRanges` 驱动，实际是**视觉行数阈值折叠**
  （`userMessageCollapse.ts`），导致反复返工。对照源码可避免这类问题。

## 2. 强制流程

实现任何**用户可见行为**（消息展示、折叠、滚动、分页、发送状态、附件、
交互确认等）前，必须：

1. 在下方对照表中找到对应模块的 Mobile / 共享源文件；
2. **完整读懂**该文件的判定逻辑与状态机；
3. 确认行为语义（阈值、配对规则、降级路径、错误处理）后再写 ArkTS；
4. 实现后回看：鸿蒙端行为是否与 Mobile 在相同输入下一致。

纯 UI 视觉表现仍用 ArkUI 原生组件；对齐的是**行为语义**，不是 RN 代码。

## 3. 模块对照表

| 行为模块 | 权威参考源码（必须先读） | Harmony 对应 |
|---|---|---|
| 消息归一化（tool 配对 / content 预览 / kind 归一化） | `packages/maker-shared/src/messageNormalize.ts` | `core/messages/MessageRender.ets` |
| 渲染模型构建（message / thinking / tool_group / work_group / todo / media） | `packages/maker-shared/src/messageRender.ts` | `core/messages/MessageRender.ets` |
| 长消息自动收起（行数阈值） | `apps/mobile/src/session/userMessageCollapse.ts` | `core/messages/MessageRender.ets` |
| 消息渲染组件（气泡 / 折叠 / 动作栏 / 菜单） | `apps/mobile/src/session/MessageRenderer.tsx` | `pages/TaskPage.ets` |
| 历史加载 / 流式合并 / 去重 / push 应用 | `apps/mobile/src/session/remoteSessionStore.ts` | `core/messages/MessageStore.ets` |
| 断线补齐（gap healing） | `apps/mobile/src/session/historyWindowGap.ts` | `core/messages/HistoryGap.ets`、`HistoryWindowCoverage.ets`、`MessageStore.ets` |
| 消息滚动（分页触发 / 锚点 / 阅读位置） | `apps/mobile/src/session/messageScroll.ts` | `pages/TaskPage.ets`、`core/messages/MessagePaging.ets` |
| 回复后的输入建议 | `apps/mobile/src/session/usePromptRecommendation.ts`、`promptRecommendationPreference.ts`、`usePromptRecommendationVisibility.ts`、`PromptRecommendation.tsx` | `core/messages/PromptRecommendation*.ets`、`components/PromptRecommendationPanel.ets` |
| 输入投影（发送中 / 队列 / 失败重试 / 暂停） | `apps/mobile/src/session/inputProjection.ts` | `core/messages/InputQueueStore.ets`、`ComposerDocument.ets`；附件见 `core/attachments/` |
| 行内原子（quote / 粘贴段 / slash） | `apps/mobile/src/session/sentMessageAtoms.ts` | `core/messages/ComposerDocument.ets`、`MessageRender.ets` |
| Composer 文档模型（手打 / 粘贴 / 引用恢复） | `apps/mobile/src/session/composerDocument.ts` | `core/messages/ComposerDocument.ets`、`ComposerDraftStore.ets` |
| 用量概览（额度 / 30 天趋势 / 模型分组） | `apps/mobile/src/widgets/UsageDashboard.tsx`、`UsageQuotaColumns.tsx`、`usageWidgetSync.ts`；共享 `deviceLinkContract.ts` | `core/usage/UsageDashboard.ets`、`core/usage/UsageHistory.ets`、`components/UsageDashboardPanel.ets` |
| 图片 / 附件（选择 / 压缩 / 上传 / 恢复） | `apps/mobile/src/session/mobileImageAttachment.ts`、`mobileImagePreprocess.ts`、`mobileAttachmentUpload.ts`、`messageAttachments.ts` | `core/attachments/ComposerImageQueue.ets`、`ImagePreprocess.ets`、`AttachmentUpload.ets`；`core/messages/MessagePayload.ets` |
| 会话引用 / 历史窗口 | `apps/mobile/src/session/sessionReferences.ts` | `core/messages/HistoryViewAdapter.ets`、`pages/TaskPage.ets` |
| 交互确认（Permission / Ask User / Plan Review） | `apps/mobile/src/session/` 的交互实现；共享交互契约 | `core/interactions/InteractionStore.ets`、`InteractionPresentation.ets`、`pages/TaskPage.ets` |

## 4. 已踩坑案例（教训）

**粘贴文本块**：曾假设由消息数据里的 `pastedTextRanges` 标记驱动折叠，
开发了发送侧 diff 检测 + 渲染侧区间解析。实际 Mobile 的行为是
`userMessageCollapse.ts` 的**视觉行数阈值**（手打 14 行 / 自动化 4 行），
`pastedTextRanges` 只用于行内原子渲染。教训：行为差异先查源码，不猜数据。

## 5. 例外与边界

- 尚未移植的能力不因本规则自动进入开发范围；已经存在的入口仍须对齐，不再沿用一期排除清单判断现状；
- 若 Mobile 行为本身有 bug 或明显不适配鸿蒙（如依赖 iOS 私有能力），
  记录差异到 `decision-log.md` 再偏离；
- 跨端协议层（Device Link / 认证）仍以 `packages/device-link-protocol` 与
  `packages/device-link` 为权威，本文件只管客户端行为表现。

### 新建会话的远程模型发现

iOS 在 `apps/mobile/app/sessions/new.tsx:1584–1598` 检查被控电脑的供应商目录，只有至少一项
带布尔型 `remoteInvocationEnabled` 时才启用远程 Agent 目录。2026-12-20 用户确认鸿蒙在缺少
该标记时查询被控电脑的 `maker:model-catalog:read`（`op: locations`）。被控电脑可能没有任何
本机供应商，仍可使用同账号其他电脑上允许远程调用的模型。选模器打开时才读取目录，仅查询返回的
可用物理电脑。旧电脑不支持该查询时保留本机目录。

### 相册视频与任意文件

会话详情、新建会话及群聊的相册同时选图片与视频。视频保留原文件、文件名及可取得的 MIME，
经普通文件通道上传。图片沿用图片处理。参考 iOS 的
`useMobileLocalAttachments.ts`、`deferredPhotoLibrary.ts` 与 `mobileAttachmentUpload.ts`。
文件选择器接受任意扩展名。按 iOS `attachments.ts` 分类，未知扩展名归为 `file`，
无来源 MIME 时使用 `application/octet-stream`。系统分享经当前收件箱导入目标会话，
保留文件名及可取得的 MIME，未知类型按普通文件处理。

已上传文件的草稿恢复保留类别、文件名、MIME 和大小。消息使用已有的附件解析、预览与导出流程。
视频和音频复用文件浏览器的播放器。云端群消息用现有媒体接口在打开时解析附件，
首屏消息元数据未提供大小时不预取附件。草稿托盘点按文件后进入预览，视频、音频和普通文本直接显示，
其他文件在预览页提供保存操作。iOS 的入口见 `ComposerAttachmentTray.tsx` 与
`ComposerAttachmentPreview.tsx`。云端群聊沿用 iOS `chatServerUpload.ts` 的 100 MB 单文件上限，
鸿蒙通过系统文件传输服务向现有签名地址发单文件流式 PUT。草稿与会话消息的纯文本预览最多渲染前
256 KiB，截断时提示可打开完整文件。iOS `BotGroupTextAttachmentPreview.tsx` 的全文预览读取上限为
10 MiB，鸿蒙限制单个 ArkUI 文本节点的大小，以保持长文件预览的滚动响应。

鸿蒙例外：会话及托管群聊的附件当前需要将整个文件读入内存，并在加密链路上加密后上传，
因此都保持 30 MB 上限。iOS 的托管群聊复用会话 OSS 链路，两者的上限均为 2 GiB
（`OSS_ATTACHMENT_MAX_BYTES`）。这条电脑附件链路的流式或分块上传留待后续版本处理。

### 宽屏单栏会话宽度

iOS 会话的可读外框上限为 760pt（`apps/mobile/src/session/responsiveViewportLayout.ts`）。2026-12-20 用户确认，鸿蒙折叠屏展开成单栏后应充分利用栏宽，约 1105vp 的单栏只留两侧各 16vp 的标准页边距。宽屏单栏的消息和输入框共用宽度，栏宽超过 1280vp 时外框居中封顶在 1280vp，内容宽上限为 1248vp。窄屏和分栏沿用原有边距与上限。

### 设置里的设备、插件和礼品卡

v1.6.7 鸿蒙专属，2026-12-22 用户确认。三项作为设置项显示在展开屏的右侧，折叠时整页显示；正文是 `DeviceManagementPanel`、
`PluginMarketPanel`、`GiftCardPanel`，`DevicePage`、`PluginPage`、`GiftCardPage` 只做整页外壳。页面可见性和系统返回由外壳传入，
内页先处理返回。切换折叠状态时保留设置项和内页。

设备管理：

- 列表分在线、离线两组，样式参照电脑端。图标规则、信号格分档（40／100／220 毫秒）与 iOS 相同。边框直连为绿色，中转、忙碌和未允许远程控制为橙色，其余为中性，并始终配有文字或图标。
- 连接方式和延迟只读本地 `peerSnapshot`，页面可见且应用在前台时每 2 秒读一次，不发网络请求。没有读数时显示「路径待确认」，没有延迟就不显示；没走 Agent-Net 的设备显示中转，不标加密。手机端不提供切换线路。
- 机器状态仍为 15 秒一次，离开页面或转入后台后停止。

插件市场：

- 默认选中一台电脑：先用本次手动选过的，再用跳转参数指定的，再选第一台在线且允许远程控制的；都没有时选列表第一台并说明原因。
- 搜索、来源、分类与 iOS 一致：搜索时跨全部来源；分类只筛已加载条目，没有匹配时最多再取三页。数量来自电脑端的 `counts`，没有返回就不显示。
- 安装和更新必须先进详情，权限在电脑端检查安装包后的同意步骤里列出。

礼品卡卡面编号和样式使用服务端返回值，图片加载期间或失败时用随包卡面，默认 `cindy`；金额按卡面版式绘制，绘制不了时显示为文字。

## 6. 鸿蒙首页启动与用量入口

v1.6.5 鸿蒙专属规则适用于手机和宽屏。按账号记录上次实际查看的电脑和会话，首次列表加载期间显示占位。仅恢复仍可用的活跃会话，记录为空、会话删除或归档、所属电脑移除时显示 Hello。自动恢复保留完成提醒及未读状态，点进、滚动或互动才启用原有已读判断。收件箱处理后自动前进到下一条也采用被动打开，点标题栏列表按钮不算阅读。Hello 与新建草稿独立挂载，前者沿用上次选择，后者优先使用列表电脑范围。列表刷新不能替换 Hello 输入、选择器或已发送的会话。

v1.6.5 取代原底部三标签及用量占右栏的安排。2026-12-20 用户改定。抽屉底栏左侧头像和昵称整行打开设置首页，右侧只保留强调色新建会话按钮。设置和新建会话打开前先收起抽屉。设置页在通知上方列出「额度用量」，点击后在详情区域展示原用量面板，用量卡片等入口直接定位到此项。返回恢复原会话，列表保持收起。
原任务详情节点和选择保留，点击左侧任务可返回会话。品牌额度图标使用与 iOS 同源的
OpenAI / Anthropic provider path，不使用 CLI Agent mark；不展示底部 Cindy 余额行。

额度和桌面卡片复用 iOS 的 `device-link:usage-widget:snapshot:v1` 只读快照，额度和历史均由电脑端获取，
不在手机直连模型厂商。始终读取全部在线可控制电脑（优先 macOS，最多四台并行），不提供电脑切换；
快照里的 `usage.scope` 只影响桌面卡片取哪台电脑的合计。打开、手动刷新或连接恢复
时读取；在线候选电脑变化后可恢复读取，不对会话 push 重复拉取，也不增加网络定时轮询。

v1.6.7 鸿蒙专属：2026-12-22 用户改定，「方案剩余额度」不按电脑分组，也不沿用 iOS 的竖条和方案页签。
所有电脑的账号去重后汇成一个列表，样式与 4×4 桌面卡片一致：品牌图标加名字，下方「5 小时」和「本周」
两条品牌色横条并排；只有一个周期的账号显示一整条，没有这两种周期的账号按自己的周期显示。
列表不限数量；同品牌同名账号在名字后标出电脑名。窄屏或大字体下两条改为上下排列，重置时间放不下时换行。
账号行只展示，不可点开：2026-12-22 用户要求去掉展开箭头、圆环明细和「重置时可能仍有剩余」的感叹号。

「5 小时」显示本地 24 小时制的重置时刻（如「20:00 重置」），「本周」显示剩余时长；到期未更新显示「等待重置」，
未知则留空。快照每个账号只有一个重置时间，缺少的由 `core/usage/UsageResetTimes.ets` 在刷新用量时
补读：Claude、Codex 和插件账号读 `maker:subscription-accounts`，没有账号池的插件改读
`maker:get-plugin-engine-usage`，同一 provider 每次刷新只读一次账号池。分享账号、经其他电脑转来的账号和其余订阅
不补读。补读失败不影响额度显示；切换账号或中转后，迟到结果丢弃。桌面大卡片使用同一份投影和补读结果。

v1.6.7 鸿蒙专属：2026-12-22 用户改定，额度列表下方改为三张卡片，结构对齐电脑端「用量历史」，不沿用 iOS 的
时段切换、金额、日均和模型筛选：近 30 天每日 token（按模型堆叠，一条刻度线）、按 Agent / Harness、按模型
（列全，不合并成「其他」）。默认显示近 30 天合计；点某天后该柱保持原色、其他变淡，后两张卡片换成当天，
再点一次恢复。没有用量的日期也能点，显示空状态。

- 数据：只读通道 `maker:usage:device-rows`（`modelsOnly`，从今天往前 29 天起），不用快照里的 `models`。
  token 为输入、输出、缓存读、缓存写四项之和。日期按手机本地日历取 30 天。
- 归并：按 agentKind 加模型归并所有电脑，去掉计费、供应商前缀、上下文窗口和日期后缀。推理强度等后缀不合并，
  电脑端有模型目录可以判断，手机没有。按 Agent 的合计不含辅助请求，按模型的合计包含。
- 名称：先用新建任务时记下的模型名，没有再按电脑端 `formatModelShort` 的规则生成。返回里没有插件引擎的名称，
  所有插件引擎归为「插件引擎」一类。
- 颜色：按近 30 天用量排名固定，选中某天后不变。前 5 个用 `usage_chart_*` 原色，之后同色降低不透明度，第 16 个起颜色会重复。
- 读取：与快照共用一次刷新和四台并行上限，每台先读额度、再读明细。明细失败不影响额度，额度失败也不影响明细；
  桌面卡片在额度读完后即发布，后台刷新不读明细。刷新期间保留旧数据，读到一台合并一台。
- 离线、版本太旧、数据过大或读取失败的电脑不计入合计，在卡片下方列出名称，不用快照补。
  跨账号、设备范围或中转代次清空旧数据，迟到结果不得回写。

真机统一验收项：Light / Dark、折叠 / 展开、底栏切换、自动化对话及搜索、真实额度与历史、
手动刷新、离线恢复、电脑版本不支持、切换账号/设备/中转后的旧数据隔离。

## 7. 回复后的输入建议

设置里的「输入建议」仅保存在本手机，默认开启，可关闭或恢复默认。读取偏好失败时默认不开启，
避免覆盖原先关闭的选择；写入失败仍保留当前进程选择并明确告知未保存。

与 iOS 一致，复用电脑端 `maker:predict-prompt`：仅观察到正在运行→完成且完成版本推进时，
允许在 500ms 防抖后发起一次非 cache-only 请求。历史进入只查缓存；缓存未就绪最多在
1 / 3 / 5 秒后再读，不转成模型生成。请求失败等待连接恢复且只查缓存，普通重绘不得重复生成。
失败的回合不推荐，跨账号/设备/任务及退出后迟到响应失效。开关关闭取消尚未发出的请求；
已经发出的模型请求不重复发起，迟到结果不显示。

输入框上方显示单行建议胶囊，点击只填入草稿并聚焦，不自动发送；横向滑动忽略本次完成版本，
重进同一任务也不再次弹出。普通打字或聚焦只隐藏，不消费缓存；清空草稿或收起输入卡可恢复。
附件、引用、编辑消息/队列、待确认交互、发送中与隐藏任务详情不展示。输入建议不参与模型提示词
编写或工具协议修改，所有模型调用仍由电脑端完成。

真机统一验收项追加：设置本机开关、关闭/恢复默认、回复结束后建议显示、点击填入不发送、
横向滑动忽略、聚焦和输入/清空、附件和引用遮挡、历史不新生成、断线恢复、切任务/账号隔离。

## 8. 用量图形和提问面板布局

用量页品牌图标使用与 iOS 相同的 provider SVG 几何，分别提供 Light / Dark 原生图片资源，
不依赖 ArkUI Shape 子路径继承主题色；24vp 图标与 16vp 账号文字按中心对齐。走势图的
刻度线覆盖在柱形上方，位置按刻度值/峰值比例计算，不拦截柱形点击。

Ask User 提问面板根据扣除标题栏和键盘后的实际可用高度设置上限，按正文和底部操作的真实测量高度收缩。
短内容不得用固定高度或 layoutWeight 撑开正文；仅长内容超过上限时滚动。标题仅显示文字，不加图标。问题、选项、自定义回答和错误
提示在正文区域滚动，提交/下一题等操作固定在底部；底部主次按钮统一 44vp 点击高度、88vp 最小宽度和相同外边距，滚动正文显式顶部对齐，避免短问题被默认居中。不能把整张
提问卡再次包进固定 240vp 的外层 Scroll，导致确认按钮出现在裁剪区域外。多问题切换与原有
回答校验、取消和跳过语义不变。验收包括展开/合盖、长问题、多选项、键盘打开和底部确认按钮。

会话列表的 Claude / Codex 图标按用户指定复用用量页的 provider SVG，使用 24vp 图片置于 28vp 图标槽中，Light / Dark 跟随同源主题资源。

## 9. Ask User 的 iOS 分组样式

卡内只保留弱提示「等待回答」、问题标题和选项数/单多选/其他回答说明。按用户最新要求，
不显示方框外的队列说明行。选项与其他回答输入合成一个圆角分组，仅使用行间分隔线。
选项最小高度 46vp、14vp 正文、20vp 指示器，问题标题 15vp，与对话中的文字协调；
卡片内边距 16vp、区块间距 12vp。底部按钮统一 44vp 高度、88vp 最小宽度，禁用提交
使用弱化语义色。正文高度按测量值收缩，长内容才滚动，不用固定高度或权重撑出留白。
多题、约束选项、错误校验和回答提交仍走原有逻辑。

## 10. 弹层样式

菜单、底部表单、确认对话框和轻提示的视觉以鸿蒙系统弹层为准，信息组织借鉴 iOS（分组、当前值、二级箭头），
不再自造「Stack + 遮罩」浮层。具体 API、材质和迁移检查单见 [弹层标准](./overlay-standard.md)。

## 11. 伙伴协作任务

按用户决定，鸿蒙首页会话列表不展示伙伴协作任务。仅当协作任务待授权、待回复或出错时，伙伴头像右上角显示黄点。进入伙伴会话后，从标题栏打开「协作任务」面板，查看所有电脑上未完成且未归档的任务。没有这类任务时隐藏入口。打开任务沿用任务所属电脑，不切换首页选中的电脑。

### v1.6.3 会话打开位置

按用户要求，鸿蒙主动打开或切换会话时一律显示最新一页的最底部，即使没有新消息也不恢复上次离开的位置。iOS 会停在长回复开头。鸿蒙仅在浏览期间收到新的长回复时沿用这一行为。搜索、引用、收藏等带目标消息的入口仍定位到目标。折展、窗口变化、面板切换和应用回到前台属于同一次浏览，保留阅读位置。

## 12. 输入框「上下文」面板

按用户指定，鸿蒙与 iOS 的 `ContextSheetMediaViews.tsx` 有所不同。任务页和新建任务页用系统
`bindSheet` 承载无搜索框的最近照片条，左侧固定拍照按钮，选中后在条下显示「加入对话」。
下方依次为相册、文件、支持时显示的计划模式，以及仅任务页提供的目标模式。移除粘贴图片、
截图和独立拍照行，不另设图片粘贴入口。

新建任务页按 iOS `app/sessions/new.tsx` 将「协同」放在模式区末尾，可用时显示。已配置时标注「已启用」，
再次进入可编辑或移除。鸿蒙先关闭系统面板，再打开协同表单。单栏新建页的 HDS 返回图标在滚动前后
都使用系统正文主色，跟随深浅色切换。

按用户指定，鸿蒙与 iOS 的 `ComposerModelEffortPill.tsx` 不同。输入框内整颗模型胶囊打开模型列表，
思考强度和速度只在列表行调整。读屏名称保留当前思考强度。

## 13. 首页收件箱导航

v1.6.5 取代原三标签切换规则。列表按伙伴、自动化、对话、各项目排列，顶部范围菜单切换任务与收件箱。收件箱继续聚合各类任务，底栏共用新建入口，取消悬浮按钮。「自动化计划」仍从排序／筛选菜单打开。

## 14. 提问导航的历史阅读段

v1.6.6 起，提问导航读取整个会话的提问索引。电脑端支持历史视图时，跳到未加载的提问会打开独立阅读段，
行为与 iOS 的 `mobileQuestionJump.ts` 一致：只能向上继续加载，向下到段尾为止，点「回到最新」返回实时会话。
阅读段不写实时会话的分页、缓存和阅读位置。

鸿蒙与 iOS 有一处不同：历史视图的目标页里找不到该提问时，鸿蒙提示找不到并留在原位，不再像 iOS 那样
继续向前查找。电脑端不支持提问索引时，仍只列出已加载的提问。

## 15. 发送失败的核对与补发

电脑端支持投递回执时，状态不明的消息只显示「重试」，点一次先核对，确认电脑没收到才用原消息编号补发。
断线造成的不明状态会在 5 分钟内自动核对补发。iOS 实际补发一次后再失败就转为手动，鸿蒙在 5 分钟内会继续
核对补发，电脑端按消息编号去重。旧版电脑端仍需先核对、再重试。

## 16. 开屏、登录衔接与首次引导

v1.6.7 起，坐标、时长和曲线取自 iOS 的 `loginSkinLayout.ts`、`loginHandoff.ts`，引导取自 `app/onboarding.tsx`。
鸿蒙有以下不同：

- 不做首次启动的红底和强制浅色，始终跟随当前主题。
- 标语不压人物：手机和竖向展开放在头发左上方的空白处，横向放在人物脚下。
- 开屏最长等 2 秒，到时先淡出。之后才确认未登录的，登录页直接显示最终状态。
- 折叠态等偏方的窗口，开屏人物按 iOS 长屏的比例放大，衔接登录页时再缩到登录布局。
- 横向开屏整体在窗口里居中，字标和转圈在人物右侧。未登录时先移到登录布局，再出现登录面板；iOS 横向不移动。
- 矮横屏的转圈放在登录面板的位置，避免压住字标。
- 引导内容最宽 430vp 并居中，矮横屏改为左图右文，单页内容放不下时可以上下滚动。
- 开启减弱动态效果时，引导翻页不用弹簧。
- 设置的「关于」可以重看引导，重看不改变任何账号的记录。
- 有未处理的共享任务邀请或中转邀请时先处理它们，引导留到下次启动或登录时出现；iOS 在处理完后立即出现。

新账号以注册成功为准。标记随绑定、选择组织等后续步骤带到最终登录成功，返回或重新验证其他账号时清除。
