# Cindy 鸿蒙界面规范

本文件是鸿蒙端视觉、组件和折叠形态的设计正本。批次 0 落地共享色彩及字号基础，标题、组件和布局规则是后续迁移目标，不表示现有页面已全部遵循。

## 阅读路由

新增或修改鸿蒙 UI 前先读[已定交互与视觉约定](#已定交互与视觉约定2026-11-29-用户确认)，再按范围阅读本文的 Token、布局与验收章节，以及 [Mobile 行为对齐](./mobile-alignment.md)。

## 已定交互与视觉约定（2026-11-29 用户确认）

| 结论 | 适用范围 | 依据 |
| --- | --- | --- |
| 普通页面标题左对齐。会话详情标题组在所在栏居中。 | 页面、会话详情、选择面板与底部面板 | 用户分别于 2026-11-30 和 2026-12-20 确认。居中对话框按系统 AlertDialog 居中，见弹层标准 §3.3。 |
| 会话详情标题状态与群聊成员数使用标题右侧的小字，同排显示。 | 会话详情、托管群聊、云端群聊 | 2026-12-22 用户改定。标题独立居中，右侧剩余空间用于状态，优先省略状态，读屏合并朗读。 |
| 设置主页面和二级页面在窄屏、宽屏均铺满可用宽度，只留标准页边距；居中对话框仍按弹层规范限宽。 | 设置、设备名称、语音词典、账号注销及同类设置页 | 用户确认（2026-11-30），取消设置内容列限宽。 |
| 字号按角色使用 `fp`，跟随系统字号，不叠加应用缩放。 | 自绘文本与会话正文 | 用户确认，见 §2.2。 |
| 强调色使用系统 `brand`，不使用 Cindy 品牌色。 | 主操作、选中、链接及光标等强调语义 | 用户确认，见 §2.1。 |
| 多栏 HDS 标题栏保持玻璃态，设 `enableScrollEffect: false`，并给原始态与滚动态显式指定 `sys.color.font_primary` 主标题色。 | 首页、会话详情、协同详情、用量概览等多栏标题 | 用户确认，以会话页 HDS 配置为参考。 |
| 内容可滚至玻璃标题栏下，`HdsNavigation` 用百分比尺寸，固定宽度放外层，滚动容器到导航之间逐层 `clip(false)`，留意 `Refresh`、`TabContent` 和 `Swiper` 默认裁剪。 | 使用玻璃标题栏的滚动页面 | 用户确认，避免标题材质采不到滚动内容。 |
| 会话列表使用左侧 L1 临时层。详情及新建使用 `task_detail_surface`，并排 Worker 使用 `task_worker_surface`。标题叠色和输入区背板跟随所在栏。 | 首页、详情、新建及协同 | v1.6.5 取代原三栏约定。 |
| 会话与侧边面板之间的把手的端点固定在分隔线上，相距 64vp。越限预览时，中点沿拖动方向最多鼓出 20vp。减弱动态效果时，到阈值才从直线切成最大弧度。 | 侧边面板分隔条 | 用户确认（2026-12-01）。 |
| 多栏分隔线从标题栏下沿起画，不穿过玻璃标题区。 | 首页、协同等多栏边界 | 用户确认，以会话多栏为参考。 |
| Z 轴按内容无材质、贴内容悬浮按需常规模糊、常驻悬浮厚玻璃、临时弹层超厚玻璃区分。自绘层使用组件模糊，HDS 标题栏和底栏保留原生沉浸光感。 | 页面内容与覆盖层 | 用户确认，见 §3.3。 |
| 标题栏图标操作使用共享 40vp 圆形浮动材质按钮，「所有任务」保留文字。 | 标题栏图标操作及首页任务范围入口 | 用户确认，复用 `UiIconButton` 的 floating 变体。 |
| 宽屏单栏会话的消息和输入框共用 16vp 标准页边距。栏宽超过 1280vp 时将外框居中封顶在 1280vp，内容宽上限为 1248vp。 | 会话栏宽至少 600vp 且没有并排栏，按系统避让后的栏宽布局 | 用户确认（2026-12-20）。iOS 平板外框上限为 760pt。鸿蒙提高上限，使折叠屏展开后的约 1105vp 单栏能用足内容宽度。 |
| 浮动输入框使用第 3 档系统玻璃并保留描边。运行状态胶囊和跳底按钮分别使用第 4 档和第 3 档。 | 单栏、Lead / Worker、新建任务 | 用户确认（2026-12-20），见 §3.3。 |
| 随状态变化的样式直接绑定到组件属性，不经 `.background(@Builder)` 或 `@Builder` 按值参数传递。 | 按需模糊、选中态、可用态 | 模拟器实证；Builder 内按稳定 key 读取实时状态，或用 `$$` 单对象按引用传参，见 §3.3。 |
| 会话详情弹窗用底部厚玻璃 `UiPaneSheet`，盖到所在栏底边且只覆盖所在栏，「…」仍为锚定小菜单。 | 单栏及多栏会话详情的弹窗、菜单 | 用户确认。 |
| 收起的输入框为 52vp 高、26vp 圆角，不加抓手，可整体上拉。 | 会话编辑器收起态 | 用户确认。 |
| 用户消息附件与正文放在同一右对齐气泡内，缩略图和文件 chip 与正文左边缘对齐。 | 用户已发送消息及待发送气泡 | 用户确认，明确偏离 iOS。 |
| 长用户消息折叠与展开仅改变正文可见高度，不改变字号、行距或段距；附件始终完整展示。 | 会话已发送用户消息 | 用户确认，正文复用同一渲染，收起时底部渐隐。 |
| 分组默认展示 3 项，超出显示可整行点击的「展开更多（N）」，箭头放最右侧并指向末侧，展开后同位置朝上。 | 首页项目、自动化会话分组的更多入口 | 用户确认，整行至少 44vp，不加上下分隔线。 |
| 分组头箭头为次级色 20fp，收起时指向末侧，展开时旋转朝下。 | 项目、自动化及置顶分组头 | 用户确认，使用共享短动效并兼顾 RTL。 |
| 运行状态右侧依次显示用时、`↓ 输出累计 tok`、可靠且活跃时的 `tok/s`，无输出数据仅显示用时。 | 会话运行状态行，重试和后台子任务仍为仅用时 | 用户要求同时展示累计与速率，沿用 Mobile 的向下箭头及紧凑数字格式。 |
| 只在已确认电脑离线时弱化伙伴头像，缓存首帧或状态未知时不弱化。 | 首页伙伴紧凑与展开头像 | 用户确认，与 Mobile 的离线判定一致。 |
| 新建会话的电脑、项目与分支选择使用同一行样式，worktree 为独立开关。 | 新建会话页 | 用户确认。 |

## 1. 裁决顺序

| 设计问题 | 依据 |
| --- | --- |
| 怎么呈现 | 鸿蒙官方设计规范。颜色、字号、圆角、间距、图标、标题栏、列表、弹层、按钮和动效优先使用 HDS/ArkUI 系统能力。普通页面及权限/模型/电脑选择面板标题靠左。会话详情（含伙伴会话）标题组在所在栏居中。对称留位放不下标题时，标题在两侧按钮之间居中，超出可用宽度时单行省略。 |
| 呈现什么 | [Cindy DESIGN](../../../docs/design-rules/DESIGN.md) 决定产品叫法、信息结构、入口与危险操作语义。Cindy 品牌只用于 Logo、应用图标与启动页，品牌深褐 `#241C18`、米白 `#FAECDD`、橙点 `#DF582D` 不作界面强调色。 |
| 如何工作 | [Mobile 行为对齐](./mobile-alignment.md) 和对应 iOS/Mobile 源码决定状态及交互。去掉会话字号 0.84 倍缩放，改用跟随系统字号的角色字阶，不照搬 iOS 的视觉。 |
| 大屏怎么增强 | 鸿蒙自有规则决定三栏、分隔条拖到底全幅、协同展开和伙伴紧凑态。保留已认可的增强，按窗口可用区域、折痕和外设能力实现。 |

颜色和字阶参考华为[系统色彩](https://developer.huawei.com/consumer/cn/doc/doccenter-ux-design/color-0000001776857164)、[字体](https://developer.huawei.com/consumer/cn/doc/doccenter-ux-design/font-0000001828772001)，以及 HarmonyOS Design 的 Mobile Theme / Mobile Scale 与组件规格。工程侧以 API 26 SDK 的 ArkUI `ets-loader/sysResource.js` 为准，CSS 参考规格的 px 不直接当作 ArkUI 的 vp 或 fp。

## 2. 基础 Token

### 2.1 颜色和深浅色

系统强调色用于主操作、选中、链接和光标。存量 `app.color.*` 名称一律保留。能一对一对应的角色在 `resources/{base,dark}/element/color.json` 用 `$ohos:color:<名称>` 指向系统同一资源，不在 ArkTS 逐页替换，不在 dark 写死系统蓝。SDK 核对的是 `sys.color.*` 名称，颜色 JSON 使用资源编译器的系统引用语法，两者不要混写。如下的系统色 **无应用 HEX 回退**，两态交给系统解析。专用角色如选中容器不能全用 `accent`，新组件优先用系统控件默认；自绘场景按表选角色。

| 用途 | Harmony Token / API 26 名称（均加 `sys.color.`） | 已迁移 app 色 / 新组件规则 |
| --- | --- | --- |
| 主字、次字、辅助 | `font_primary / font_secondary / font_tertiary` | `text_primary / text_secondary / text_tertiary`；`code_text,message_action_text` 用主字，`chat_text_secondary` 用次字 |
| 输入占位 | `font_fourth` | `text_placeholder`，不要拿来显示必要说明或错误 |
| 页面 / 卡面 / 中性控件 / 代码底 | `background_primary / comp_background_primary / comp_background_secondary / background_tertiary` | `bg_page / bg_card / bg_chip / bg_code`；`task_list_group_surface,task_list_menu_surface,composer_surface` 为卡面 |
| 分隔线与边缘 | `comp_divider` | `border,message_action_border,chat_header_divider,chat_bubble_border,composer_border` |
| 通用强调、插入光标 | `brand`（鸿蒙资源的命名，不是 Cindy 品牌色） | `accent,chat_input_caret`，存量通用入口 |
| 链接 / 高亮字、选中容器、键盘焦点 | `font_emphasize / interactive_select / interactive_focus` | 新组件按用途选择，存量共享 accent 不在本批拆调用点 |
| 主操作底与其上前景 | `comp_background_emphasize / font_on_primary` | `chat_cta / chat_cta_text`，两者成对使用 |
| 危险 / 警告 / 成功 | `warning / alert / confirm` | `danger / warn / success`。此处 warning 为平台一级警示（红），alert 为二级警示（橙） |
| 运行/协同指示 | `alert` | `chat_status_accent`，保留运行/协同语义，须有文案/图标，不能仅以橙色与警告区分 |

以下是保留的 HEX / 平台能力暂未可替代项。值按 Light / Dark 顺序，适用范围不得扩大。

| app 色或内容角色 | 固定值或回退 | 原因 |
| --- | --- | --- |
| `start_window_background` | `#FAECDD / #241C18` | 启动窗口属于品牌面，橙点限品牌资产使用 |
| `overlay / task_list_overlay` | `#66262626 / #73000000`、`#59262626 / #73000000` | 旧自绘遮罩，后续迁原生弹层遮罩，不按相近颜色改透明度 |
| `message_action_surface / chat_header_surface` | `#F6F6F6 / #803B3B3B`、`#E6F8F8F6 / #CC1F1F1E` | 旧动作层和半透明标题底；页迁移时改系统材质而非冒充不透明卡色 |
| `composer_hairline / chat_fab_border` | `#59D7D7D4 / #593C3C3A` | 状态胶囊细边 |
| `glass_tint_*` | 见 §3.3 | 同档着色，仅用于玻璃上的内容层 |
| `glass_rim_top / glass_rim_side / glass_rim_bottom` | `#CCFFFFFF / #40FFFFFF`、`#59FFFFFF / #1AFFFFFF`、`#26FFFFFF / #0DFFFFFF` | 玻璃面的 1px 高光边，上亮下暗，用于弹层、卡片和胶囊 |
| `glass_shadow` | `#1F000000 / #66000000` | 玻璃面的柔和阴影，模糊半径 24、向下偏移 6 |
| `glass_float_rim_side / glass_float_rim_bottom` | `#1A000000 / #1AFFFFFF`、`#26000000 / #0DFFFFFF` | 独立浮控两侧和底边的细线 |
| `glass_float_shadow` | `#3D000000 / #66000000` | 独立浮控的阴影，模糊半径 24、向下偏移 6 |
| `chat_overlay_surface / chat_overlay_text` | 两态 `#E6000000 / #FFFFFF`（底/前景） | 图片等媒体覆盖层保持深底配浅字，禁用作一般 UI |
| `usage_chart_teal`、`usage_chart_pink`、`usage_chart_purple`、`usage_chart_other`、`usage_quota_plenty` | `#53a89d / #75bfb4`、`#df83b0 / #e79fc1`、`#ab7bc6`、`#969696`、`#14B8A6 / #2DD4BF` | 数据分类和额度刻度，不是操作色。分类与操作、警告语义分离 |
| `usage_chart_blue`、`usage_chart_amber` | `#3568BA / #80ACF6`、`#986018 / #F4B75C` | R15 独立数据系列颜色，选择仍以勾选标记表达，不跟随系统 brand 或告警色 |
| 文件批注墨色、品牌/来源图形 | 内容资产现有值，批注 `#ec4747` | 是输出内容/图形身份而非界面危险色，不随状态色替换 |
| `card_surface_top / card_surface_bottom`、`card_track`、`card_hairline` | `#FFFEFB→#F1F5FC / #202738→#111928`、`#14162037 / #24FFFFFF`、`#19203250 / #1AFFFFFF`（ARGB：前两位为不透明度，约 8%／10%） | 仅桌面服务卡片（v1.6.1 用量卡）：卡面 160° 渐变、额度条底轨与行间分隔，不进入应用内页面 |
| `card_reset_text` | `#737D8E / #AEB8C8` | 仅桌面服务卡片：重置倒计时小字，深色卡面上需高于系统三级字对比度 |
| `card_brand_claude / openai / gemini / other`、`card_trend_bar / card_trend_today` | `#D66A42 / #E8875F`、`#148579 / #2BB59F`、`#4779DC / #7FA6F5`、`#7A8494 / #A3ACBC`、`#C3CEDF / #9FB1CE`、`#EE7A45 / #FF9A66` | 仅桌面服务卡片：订阅品牌标识与额度条、今日趋势柱（今天高亮），同色的 `card_brand_*.svg` 分浅深两套，不作操作或告警色 |

各表面的颜色只在 `entry/src/main/resources/{base,dark}/element/color.json` 定义。以上模型弹层、分组卡、独立推荐胶囊为 **B**；来源标识见 §3.3。

| 新增语义色 | 浅／深 | 用途 |
| --- | --- | --- |
| `glass_l3_control_rim_top` | `#40FFFFFF / #26FFFFFF` | 卡内小控件的顶光为 25/15%，需底色时使用宿主的同档着色。 |
| `glass_l3_control_shadow` | `#14000000 / #33000000` | 卡内局部影 8/20%，C |

### 2.2 字阶和间距

自定义字阶使用 `UiKit.ets` 的显式 `fp` 或对应已核实的 `sys.float.*`，不要在开发侧叠乘系统的字号缩放。原生组件按默认字阶。深浅两态使用同一字阶，颜色分开映射。正文优先 ArkUI 默认行高，必须自定义时随 fp/字体一同伸缩，容器靠内容撑高并验证末行。原 `uiFontSize` / `uiLineHeight` 仍接受数值并取整、保留 8/10 的下限，不再乘 0.84。仅作为旧调用桥接，不试图从一个裸数字猜标题或正文。本批不改既有页面的字重、定高或调用点。

| 文本用途 | 鸿蒙字阶 / API 26（`sys.float.`） | 共享 fp 回退 / 字重 |
| --- | --- | --- |
| 大页标题 / 区域标题 / 常规标题栏 | `Title_L / Title_M / Title_S` | `UI_FONT_TITLE_L/M/S` 30 / 24 / 20，Bold |
| 列表主标题 | `Subtitle_L` | `UI_FONT_LIST_TITLE` 18，Medium |
| 按钮 / 紧凑按钮 | `Subtitle_M / Subtitle_S` | `UI_FONT_ACTION / UI_FONT_ACTION_SMALL` 16 / 14，Medium |
| 正文 / 次要信息 / 提示 | `Body_L / Body_M / Body_S` | `UI_FONT_BODY / UI_FONT_SECONDARY / UI_FONT_HINT` 16 / 14 / 12，Regular |
| 说明 / 次要说明 / 图表刻度 | `Caption_L / Caption_M / Caption_S` | `UI_FONT_CAPTION / UI_FONT_CAPTION_SMALL / UI_FONT_CHART_LABEL` 12 / 10 / 8，Medium |

| 用途 | 鸿蒙角色及 API 26 | 应用 Token / 回退与模式 |
| --- | --- | --- |
| 紧贴 / 行内 / 同组 / 页边 / 区块 | `sys.float.padding_level2/4/6/8/12` 类别 | `UI_SPACE_TIGHT/INLINE/GROUP/PAGE/SECTION` = 4/8/12/16/24vp。宽屏页边取栅格和栏宽约束；两态同值 |
| 圆角档 | 鸿蒙同类一致、按层选择，A | 0/4/8/12/16/20/24/32vp 及全圆（短边一半）。只从 `UiSurfaceTokens.ets` 选；原生默认不覆盖 |
| 圆角落位 | 小控件 8、常规输入和描边设置组 12（保留）、普通正文主卡可用 16、模型分组卡 20（B） | `UI_RADIUS_SMALL_CONTROL/CONTENT/CARD`。24 为自绘常规对话框候选（C），模型弹层上 32／贴底 0（B），原生菜单／对话框／Toast 仍由系统决定 |
| 裁切圆角 | 胶囊／圆按钮为全圆，A | `UI_RADIUS_CAPSULE` 为现有 999vp 夹限写法；52vp 输入框 R26 保留（B）。仅真正等距内缩的同一形状每角按 `max(0, 外圆角−内缩)` 算（C），不同容器不强制同心 |
| 深度与材质 | 系统深度 / HDS 材质，ArkUI `ShadowStyle` 与原生组件默认 | 不给常驻卡片套浮层阴影，仅真实浮层使用系统阴影；材质不可用时回退配对表面+分隔色，亮暗各验 |
| 标准 / 紧凑操作图标 | 系统 HMSymbol（`sys.symbol.*`）优先 | `UI_ICON_SIZE_STANDARD/COMPACT` = 24/20vp 视觉目标。24vp 自绘操作基线 `UI_ICON_CUSTOM_STROKE` = 2vp，按比例缩放，不硬套到 HMSymbol、品牌图形或业务图表 |
| 图标按钮热区 | 系统 Button 原生互动与辅助语义 | `UI_TOUCH_TARGET_MIN` = 44vp，常用按钮宽高均从这档起。glyph 不等于热区，扩展区不得抢相邻控件，带可朗读动作名、focus 与按压反馈。分隔把手例外需有等效操作 |
| 动效 | 首选系统 Navigation、Menu、Sheet、原生按压和系统偏好 | 自绘反馈 80ms、轻量显隐 150ms、布局 200ms、加载循环 1000ms，两态同值；`UI_MOTION_*_MS` 在 UiSurfaceTokens，UiKit 复导出现有名称。入场 EaseOut、退场 EaseIn、布局 EaseInOut，跟手不补间，弹性复位单独核对。没有通用 250ms 档。减弱动效时用轻淡入或立即完成，不影响状态提交 |

## 3. 组件选型表

先用系统组件的焦点、按压、选中、无障碍、深浅色和系统字号。封装只固定 Cindy 的语义、Token、状态输入和本地化文案，业务回调仍归调用方。仅在系统组件无法表达既定语义、内容槽或大屏状态时自组，并保留等效的触控、键鼠和读屏操作。没有额外语义就直接用原生，不为每种控件另造一个组件。

| 场景 | 原生首选与薄封装 | 存量迁移和允许的例外 |
| --- | --- | --- |
| 页面标题栏 | HdsNavigation/HdsNavDestination 原生 title，统一入口 `UiNavigation`；内嵌和选项面板用 `UiPanelHeading`（SubHeader） | 首页和新建会话使用 HDS 原生左侧标题。会话详情沿用 HDS 壳，使用居中标题组。不要为一个标题另建嵌套路由。编辑/选择/页签语义分别考虑 EditableTitleBar / SelectTitleBar / TabTitleBar，不拿来模拟通用标题栏。 |
| 一级、二级和危险按钮 | Button + EMPHASIZED / NORMAL / ERROR，`UiActionButton` | 替换各页不同样式的主次动作。危险色不替代 Cindy 的风险确认，成功与失败文案由调用处提供。异步真实进度可直接用 ProgressButton，不模拟百分比。 |
| 图标按钮 | Button + HMSymbol，`UiIconButton` | 替换 ChatIconButton 和各页透明圆按钮，44vp 是命中区。只用图标仍需本地化的行动名称，调用方可补禁用原因。 |
| 列表行 / 分组标题 | List/ListItem/ListItemGroup + ComposeListItem，`UiListRow / UiListGroup`（SubHeader） | HarmonySettingsRow/Group 调用迁移时换公共组件，当前先并存，不修改调用方。复杂任务行保留业务内容，需原生横滑操作可选 HdsListItem；整行与尾部独立动作要分别确认读屏和键盘。 |
| 卡片 | 列表专用卡优先 HdsListItemCard，任意内容容器用 `UiCard` | 用量或设置卡可逐步收敛，图表等保留自有内容；不叠加系统样式已有的阴影。 |
| 空状态、异常 | ExceptionPrompt 用于异常，`UiInlineError`；`UiEmptyState` 用原生 Text/Button 组合 | 空不等于错，说明下一步；错误重试由调用方在可恢复时提供，别将既有空态一起换成告警。 |
| 分段控件 | CapsuleSegmentButtonV2，`UiSegmented` | 替换 ChatSegmented。调用方控制选中索引，组件管输入和原生选中动画。不要用 Tabs 实现同一区域的短筛选。 |
| 搜索框、表单编辑 | Search / TextInput | 任务搜索直接使用原生 Search，普通输入使用 TextInput；保留搜索提交、清除与键盘行为。 |
| 开关 | Toggle(Switch) | 设置/伙伴/群聊开关保留原生语义；不要用颜色模拟开关状态。 |
| 标签与筛选 | Chip / ChipGroup、Filter | 可选 Chip 用原生选中，静态标签不做按钮。多个独立维度可用 Filter；复杂任务筛选仍可依弹层标准使用选择表单。 |
| 底部工具栏 | HdsActionBar / ToolBar；一级导航 HdsTabs | 通用操作栏与底部页签区分；不会用固定 ToolBar 替代含编辑、发送、锚定面板的 composer。 |
| 分栏容器 | 普通列表详情可用 Navigation Auto / HdsSideBar；本首页保留 TaskSplitLayout 与 `UiSplitHandle` | 侧边面板分隔线保留把手样式、键盘焦点、步进和读屏自定义动作。单击不弹菜单。见下节评估。 |
| 下拉刷新 | Refresh | 有刷新语义的列表优先系统控件，调用方继续控制刷新请求和并发，不能因为页面上拉而偷换成轮询。 |
| 操作菜单、底部表单、确认框、轻提示 | [现有弹层标准](./overlay-standard.md) | 沿用 UiOverlay。工具提示用 bindTips；若结果确需要立即执行另一个非危险动作，评估 HdsSnackBar，不替代纯轻提示或确认。 |
| 锚定提示/输入面板 | 短提示用 bindPopup，复杂内容可用原生 Popup/自定义 Builder | 输入区域自定义仅在锚定与上下文保持必须时允许，编辑/列表仍原生；不拿它代替确认。 |

会话详情保留 HDS MINI 外壳和左对齐的自定义标题槽。原生标题有主/副文案和菜单槽，但没有将伙伴头像、标题最小宽度、会话状态字色、分栏返回/展开和 Worker 滚轮组合在同一标题栏的契约。窄栏或放大字号时，项目文件夹移入更多操作，为标题保留空间。普通新建任务页不需要这些插槽，使用 HDS 原生标题与返回。

### 3.1 API 26 工程核对

本工程为 API 26 Stage。下表路径相对 SDK 的 `default/`。高级组件实际声明多数是 **.d.ets**，由对应 kit .d.ts 转导出。表中的版本为组件最早 SDK 声明或官方版本，较新的重载、Stage/设备或跨平台支持可另有起始版本。已核实符号与声明，不把它当作本批构建已通过。

| 组件 | 最早 API 与声明证据 | 本工程接入 |
| --- | --- | --- |
| SegmentButton / CapsuleSegmentButtonV2 | 11 / 18，`openharmony/ets/api/@ohos.arkui.advanced.{SegmentButton,SegmentButtonV2}.d.ets` | `@kit.ArkUI`，优先受控的 V2 |
| ComposeListItem / SubHeader | 10 / 10，同路径 `{ComposeListItem,SubHeader}.d.ets` | `@kit.ArkUI`；ComposeListItemV2 为 26，不是行迁移前置条件 |
| EditableTitleBar / SelectTitleBar / TabTitleBar | 10，各自同名高级声明 | `@kit.ArkUI`，限定对应语义 |
| ToolBar / Chip / ChipGroup | 10 / 11 / 12，各自同名高级声明 | `@kit.ArkUI`，不混用 Web 版 toolbar |
| ExceptionPrompt / Filter / ProgressButton | 11 / 10 / 10（SDK 历史声明，下同；SDK 当前声明块对应 12 / 22 / 22），各自同名高级声明 | `@kit.ArkUI`；本批异常样式使用 PromptOptions 的最小子集 |
| FoldSplitContainer / SplitLayout | 12 / 10（SplitLayout 的当前声明块为 22，官方手机文档覆盖 12+），各自同名高级声明 | `@kit.ArkUI`；前者适合折叠分区，后者是图文内容模板 |
| Popup / Dialog / DialogV2 | 11 / 10 / 18，各自同名高级声明（本 SDK ConfirmDialog 类型当前块标 18，V2 从 18 起） | `@kit.ArkUI`，正常弹层按项目标准选 API |
| HdsNavigation / HdsTabs | 18 / 20，`hms/ets/kits/@kit.UIDesignKit.d.ts` 与 HMS 编译器 `build-tools/ets-loader/components/{hdsnavigation,hds_tabs}.json` | `@kit.UIDesignKit`，已经用于现有页面 |
| HdsSideBar / HdsActionBar / HdsSnackBar / HdsListItem / HdsListItemCard | 均 20，`hms/ets/api/@hms.hds.{HdsSideBar,HdsActionBar,HdsSnackBar,HdsStyle}.d.ets`（最后两项在 HdsStyle），以及同 UIDesignKit 出口 | `@kit.UIDesignKit`，注意官方设备能力范围 |
| Button / Toggle / Search / TextInput / Refresh | 7 / 8 / 8 / 7 / 8，`openharmony/ets/component/{button,toggle,search,text_input,refresh}.d.ts`；ButtonStyleMode 11、ButtonRole 12 | 声明式全局组件，不额外 import |
| List / ListItem / ListItemGroup / Menu | 7 / 7 / 9 / 9，`openharmony/ets/component/{list,list_item,list_item_group,menu,menu_item}.d.ts` | 声明式全局组件 |
| bindMenu / bindSheet / bindTips / 键盘与悬停 | bindMenu 7（受控重载 11）/ 10 / 19，`openharmony/ets/component/common.d.ts`；KeyCode 在 `openharmony/ets/api/@ohos.multimodalInput.keyCode.d.ts` | 全局修饰器，KeyCode 从 `@kit.InputKit` 引入 |
| 对话框与 Toast | `openharmony/ets/component/{alert_dialog,custom_dialog_controller}.d.ts`，`openharmony/ets/api/@ohos.arkui.UIContext.d.ts` 的 `UIContext.getPromptAction`（10） | 项目用上下文的 PromptAction，不新增其他全局调用方式 |

DevEco 文档依据：[系统预置 UI 组件库](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/system-preset-ui-component-library)、[HDS 组件](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/ui-design-arkts-component)；CLI 读到的条目包括 HdsNavigation、HdsTabs、设置列表卡片样式、ComposeListItem、SegmentButtonV2、弹出框概述与折叠屏悬停态。

### 3.2 FoldSplitContainer 评估

**不作为首页双／三栏的替代容器。可以考虑仅在半折特定场景做小范围原型。** [FoldSplitContainer 官方参考](https://developer.huawei.com/consumer/cn/doc/doccenter-references/api/ohos-arkui-advanced-foldsplitcontainer)说明主区、次区、可选扩展区，主要/次要区域按高度比上下排列，扩展区可以贯穿上下或位于其一侧。宽度 ≤600vp 的默认布局还是二分栏，并非 Cindy 要的单栈。宽度 >600vp 的横屏半折可进入悬停，上屏展示、下屏操作，并避让折痕，悬停可隐藏扩展区。

- API 的比例能配置，不等于有两条独立横向 resize rail。SDK 未提供拖拽手柄、每栏最小宽/约束、双阈值越限、拖动取消或“还原原宽”行为。无 Worker 全幅/返回栈或任务开合状态交接契约。直接套用会丢单栈与并排三列，或者反过来在系统容器内重造整套现有状态机。
- 2A 保持 TaskSplitLayout 等窗口和状态计算。除非半折真机证实有明确的“读内容/在下方操作”需求，暂不引入 FoldSplitContainer。原型即便成功也只在符合系统横屏半折条件的子场景使用。任务、草稿、Worker、宽度偏好和焦点置于外层，退出姿态不重建业务状态。
- SplitLayout 是主图/三段文案/内容 Builder 的自适应模板，不提供任务主从导航或拖动。普通页可用系统 Navigation 分栏、侧边栏，不能用模板替代任务首页。
- **P1-11 分隔线交互**：用户真机试用后决定移除左右把手的单击菜单。触屏或鼠标单击不触发栏位操作，保留把手动画和原有拖动、越限放大及取消行为。键盘聚焦后用左右方向键步进，Home / End 调到正常宽度上下限。步进不触发全幅。读屏朗读把手名称，通过 API 26 的 `accessibilityCustomActions` 提供当前可用的宽度步进及原有栏位动作，不打开应用内菜单。父级仍拥有拖动、越限、可见状态与焦点回归。真机确认单击无菜单、拖动不受影响、键盘和读屏动作可用。旧 `SplitHandle` 仍只负责装饰。

### 3.3 材质与 Z 轴层级

2026-12-20 用户真机对比后选定五档系统材质。2026-12-21 用户将五档默认强度从 0.6 调整为 0.3，并将独立的「思考中」胶囊改为第 4 档。各档可单独覆盖强度。实际着色透明度和模糊半径为各档原值乘以强度，系统材质通过 `scale` 应用，同档着色使用同一个档位强度。模型选择器采用第 2 档，和其他栏内弹层共用配方。

| 档位 | ArkUI `BlurStyle` | 同档着色原值（浅色 / 深色） | 使用位置 |
| --- | --- | --- | --- |
| 1 超薄 | `COMPONENT_ULTRA_THIN` | `#19FFFFFF / #19000000` | 保留共享档位 |
| 2 薄 | `COMPONENT_THIN` | `#66FFFFFF / #33000000` | `SheetBase`，用于栏内 `UiPaneSheet` |
| 3 常规 | `COMPONENT_REGULAR` | `#99FFFFFF / #66000000` | 浮动输入框（含原地录音态）、`FloatingGlass`（推荐回复、跳到最新、新建会话的电脑和项目胶囊、文件浏览浮控）、浮动圆形图标按钮、`StatusSurface('recording')` |
| 4 厚 | `COMPONENT_THICK` | `#CCF1F3F5 / #66000000` | 会话列表抽屉、`StatusSurface('turn')` 运行状态胶囊、独立的 `StatusSurface('thinking')` 思考中胶囊 |
| 5 超厚 | `COMPONENT_ULTRA_THICK` | `#E5FFFFFF / #E52E3033` | 提问自定义答案的 `VoiceRecordingPill` |

- **材质和单位**。各档使用 `backgroundBlurStyle`，色彩模式为 `ThemeColorMode.SYSTEM`，自适应取色使用 `AdaptiveColor.DEFAULT`。半径由系统按 vp 换算，饱和度、亮度和底色由系统材质提供。若后续确需 `backgroundEffect`，链式调用按 vp 传值，`AttributeModifier` 的桥接按 px 处理，需要先用 `vp2px`。旧接口 `backdropBlur` 的半径单位为 px。[ArkUI 背景设置](https://developer.huawei.com/consumer/cn/doc/harmonyOS-references/ts-universal-attributes-background/)
- **层级**。普通页面和设置页是 L0，沿用 12vp 描边组。玻璃宿主是 L1，只采样一次背景。L2 的 `GlassCard`、`UiCard` 和 `UiListGroup` 用宿主同档着色，保留 20vp 圆角、顶端高光和阴影。有分组时才使用 L2。L3 的 `LocalControl` 默认透明，需着色时用宿主同档着色，保留顶边和局部阴影。嵌入玻璃的状态与录音胶囊、文件浏览浮控同样只使用宿主档位的着色。每个自绘玻璃宿主只应用一档材质。
- **轮廓**。弹层上角为 32vp，底角贴屏，顶边和两侧保留 1px 高光边。分组卡的顶光在 45% 位置变为透明，分组卡与独立浮控沿用各自的高光边和投影。工作目录网格保持 12vp 间距和边距。卡片内分隔线只出现在相邻两行之间。
- **状态与遮罩**。按压 10%、悬停 8%，选择为 12% 品牌色膜加勾选或等价语义。禁用前景 38%。现行自绘模态遮罩浅色 40%、深色 45%。单行编辑弹层一行排列输入框、取消和保存，清空等输入动作放在输入框内右侧。
- **动效与原生表面**。自绘 Sheet 入场 200ms EaseOut、退场 150ms EaseIn、遮罩显隐 150ms。减弱动效优先无位移缩放与短淡变。Orca 光环只用于活动状态，离开或进入后台时停动。HDS 标题栏与 Tabs 保留原生沉浸材质，HDS 标题栏上的浮控只使用第 3 档同档着色，不模糊。菜单、Popup、系统弹窗和原生 `bindSheet` 沿用各自的现行配置。[华为沉浸光感适配](https://developer.huawei.com/consumer/cn/doc/harmonyOS-guides/arkts-immersive-light-sense-component-adaptation/)
- **输入框和安全区**。会话和新建会话页由浮动输入胶囊自身承担第 3 档玻璃。全屏输入录音时保留非浮动编辑底板，只在底部操作行显示波形与录音操作。润色期间保留编辑态，提示文字沿用辅助文字样式。输入区与当前栏的键盘避让沿用现行布局。真机验收需同时查看滚动经过胶囊边缘时的过渡，以及分栏全屏输入和键盘收起时的可视高度。
- **共享入口**。档位在 `UiSurfaceTokens.ets` 和 `UiSurfaceModifiers.ets` 定义。同档着色使用 base/dark 颜色资源，页面通过共享组件或修饰器选择材质。会变化的样式直接绑定属性，避免在 `.background(@Builder)` 中捕获首帧值。
- **子组件的 Builder 与回调**。用捕获父组件 `this` 的箭头函数传递，例如 `leading: (): void => this.headerLeading()`。Builder 也可用 `@LocalBuilder`。普通方法或 `@Builder` 作为组件属性或普通函数的位置参数传递时，都要保留接收者。同组件的 `@Builder` 可以直接用于原生 `bindMenu` 的菜单内容参数。

- **会话页外壳**。会话详情、云端群、托管群和话题都在首页详情区打开，并通过 `ConversationScaffold` 装配 HDS 标题栏、消息区和输入坞。页面以槽位提供标题、消息、输入和附加内容，由骨架绑定滚动联动并布置输入坞。三页使用同一个底部玻璃坞与跳到最新按钮，消息在坞上方保留阅读空间，滚动时可从玻璃下方经过。`ConversationNavigation` 在骨架内部实例化。三页共用 `ConversationHeaderSurface`、`TaskCenteredHeader`、`ConversationHeaderButton`、`ConversationComposer` 与 `JumpToLatestButton`。附件入口共用 `ConversationContextSheet`、相册预览和附件操作行，设置、话题和提及共用栏内 `UiPaneSheet`。页面只提供标题、操作及消息内容。页面内不得自建标题栏、输入坞、添加附件弹层或设置弹层。

### 3.4 详情页

自动化计划、设备、插件等对象详情采用以下结构。普通页面按 §3.3 的 L0 层处理，使用描边的 `UiCard` 或 `UiListGroup`，分组标题靠左，内容按主题和字号变化自适应。

1. **页头**。左侧为返回与对象名称，名称限一行、末尾省略，优先保留操作触达区。右侧只留一个高频主操作，例如「立即执行」，采用主题色页头动作。窄屏容不下时移到首卡，两个位置只出现一次。
2. **概要**。首卡展示完整名称、所属电脑和状态。名称允许换行。用带文字的状态点或状态胶囊表达状态，不能只靠颜色。加载、离线和失败原因靠近相关内容展示。
3. **信息**。按用途归组，时间和执行环境各用一张描边卡。键值行的标签使用次级色、靠左，值用主文字色、靠右。模型和表达式可换行，路径单行中间省略，保留根目录和文件名。点技术值复制完整原文并反馈结果。
4. **技术值**。用本地日期与时间格式，标明计划时区。优先把 cron 转为「每天 06:30」「工作日 09:00」等描述，原表达式用次级文字保留。无法用预设准确表达时标明自定义时间，保留完整规则。
5. **长文本**。任务内容、脚本或检查指令各用独立卡片。默认显示四行，超长时提供「展开 / 收起」，允许选取复制。切换对象时恢复折叠。
6. **操作**。主操作遵循页头规则。次级操作逐行排列，启停只用一个开关或一条动作行，禁止重复展示或横排胶囊。危险操作放在内容和历史之后的最后一张卡，使用危险色，执行前说明影响并确认。离线或操作进行中禁用相应动作。
7. **跳转**。关联任务、可打开的运行记录等使用带末侧箭头的标准列表行，整行可点。行尾已有开关时省去箭头，开关只负责启停，文字区进入详情。

## 4. 窗口与折叠形态

栏数和各栏宽度只由一个布局决策入口计算（v1.6.3 起，见 [v1.6.3 说明](./version/v1.6.3/README.md#栏数判断收到一处)），页面不自行判断折叠或宽度；调整切换规则时同步改本节表格与该入口的测试。栏数按**窗口可用宽度**判定，不按设备型号判定：同一台设备在分屏、悬浮窗、横竖屏下窗口宽度不同，按宽度判定才能自动适配新机型。可用宽度指扣除系统避让、折痕和栏间保留区之后的宽度。

### 4.0 栏数规则（v1.6.5 取代原列表分栏规则）

- 主画面显示会话详情。侧边面板与详情并排时各至少 320vp，放不下时面板整页显示并可返回。按应用窗口可用尺寸判断，分屏和悬浮窗同样适用。
- 列表从左侧覆盖主画面，开合不改变详情、面板的尺寸和阅读位置。宽度固定 320vp，窗口不足 380vp 时最多占 85%。L1 玻璃左侧直角，右侧圆角 32vp，仅右边有边光。2026-12-19 用户在模拟器上看过后改定为「整体压暗 + 抽屉单独提亮」。全屏遮罩覆盖主画面和上下系统栏，透明度随拉出进度变化。2026-12-20 用户确认抽屉与浮动输入框统一使用第 3 档。2026-12-22 用户将抽屉改为第 4 档，强度为 0.3，抽屉内的 localGlass 控件使用第 4 档同档着色。抽屉叠在遮罩上，保留阴影与上下安全区全高覆盖。搜索键盘覆盖底栏，只有列表和搜索结果增加底部滚动空间。列表打开时主画面不可操作。
- 顶部保留范围、排序筛选与搜索，使用 localGlass。伙伴沿用紧凑或展开偏好。自动化、对话默认各显示三项，可独立折叠和展开更多。前三组用单行标题，随后各项目保留两行标题。选中行用 12% 品牌色膜。
- 底栏直接放在 L1 上，以淡分隔线分开上方滚动区。2026-12-20 用户改定。抽屉底栏左侧头像和昵称整行打开设置首页，右侧只保留强调色新建会话按钮。设置和新建会话打开前先收起抽屉。设置页在通知上方列出「额度用量」，点击后在详情区域展示原用量面板，用量卡片等入口直接定位到此项。保留滚动位置、展开状态和搜索词。
- 手机与宽屏启动时先显示占位，首次加载完成后恢复当前账号上次实际查看的会话。自动恢复保留完成提醒和未读状态，用户点进、滚动或互动后才按原规则清除。后续刷新不能打断 Hello 输入、打开的选择器或已发送的会话。
- 没有上次记录、会话已删除或归档、电脑已移除时显示 Hello。用新建会话页显示 Logo 和昵称问候，沿用上次电脑和项目，发送即创建。无需滑动提示。

- **折痕 / 半折悬停**：读取姿态和可用折痕几何，禁止把主要操作、文本和拖动命中区放在不可用折痕上。垂直折痕可作为不可拖的天然分隔，前提是两侧分别够宽。水平半折只有实际窗口姿态和空间合适才将内容/操作分区，否则退回可用的窗口布局。鼠标 hover 与设备悬停是两件事，键鼠不依赖拖动手势完成同等操作。
- **横竖屏、系统栏、键盘**：跟随窗口变化并更新 system、cutout、navigation indicator 与 IME，统一 px→vp，背景可延伸、交互内容须避让。键盘不参与栏数断点，单栏系统避让，双栏当前输入所在栏避让；附着面板随可用区域更新。旋转和折展不重复叠加底部 inset。
- **手势增强**：v1.6.5 取消主分隔条和列表独占。标题按钮或左右系统边缘以内右滑打开列表，横向内容和面板把手优先。点击遮罩、在遮罩左滑或选择会话收起。返回先收起手动打开的列表，列表收起时返回打开列表，再返回退出。保留 Worker 分隔条越限展开/返回和显式协同展开。常态偏好与越限预览分离，返回先恢复分栏、再收起协同。提供可见、可聚焦的非拖动入口。伙伴紧凑模式仅变密度，保持伙伴身份、顺序、状态、入口与用户偏好。

| 开合或换壳状态 | 须保留及降级 |
| --- | --- |
| 任务与阅读位置 | 保留设备/任务标识、可用消息定位和优先可见内容。不重复推页，不回任务列表重选。 |
| 草稿 | 保留当前任务/新建关联的已录入文字与已接收附件；不要将正在录音或未提交的输入法组合标记误当已保存。 |
| 协同 | 保留选中 Worker、打开/展开意图。窄屏用可返回的单栏呈现，重新宽屏恢复可用的分栏/全幅，不跨任务串状态。 |
| 拖动宽度 | 记住常态希望的宽度/比例，按新窗口夹限，恢复到原形态时恢复可用尺寸。不要持久化手势未松手的预览，不新增跨进程偏好。 |
| 焦点 | 保留当前可见控件的语义焦点与选区，目标消失时退到最近的有效入口。不因折展擅自弹起键盘，不将焦点留在隐藏栏。 |

首页在折展时保留同一详情实例。窗口高度不可读时沿用最后一次不含键盘的安全高度，尚无有效读数则保持单栏。退出双栏的安全高度为 480vp，重新进入需要 492vp。横向折痕只有处于半折且至少一侧可用高达到 280vp 时才启用单侧布局，平放和数据不足时不强制截半。

同一首页实例内，仍可见的输入和协同控件不主动重置焦点。搜索或分隔条被隐藏时，焦点可回到范围按钮或详情容器。独立详情换壳以及 Worker 原焦点、编辑选区的精确恢复由详情侧语义交接决定，未拿到目标时不恢复输入焦点，也不主动弹键盘。

### 4.1 侧边面板（2026-12-18 用户二次确认）

会话详情需要展开另一块完整内容时，不替换会话详情，而是在它右侧开一块侧边面板（代码和旧文档里叫“扩展栏”），对应电脑端的右侧栏。协同、侧边追问、文件夹、后台任务、全屏输入，以及以后的子代理详情、文件预览等都走同一套，不各自另做。本节取代同日早先“每种内容一个标题栏图标、面板顶部一行标签”的规则。

**用侧边面板还是弹层**：需要和会话对照着看、会持续操作或自己能滚动浏览的完整内容，用侧边面板；短暂的选择、表单和确认仍按[弹层标准](./overlay-standard.md)用弹层。

| 规则 | 内容 |
| --- | --- |
| 标题栏图标 | 会话标题栏右侧只有一个侧边面板图标和“…”，不再为单个功能放图标。面板打开时图标显示选中态；协同、侧边追问、后台任务、伙伴协作任务有内容在运行时显示活动光环。面板里嵌入的会话自己不再显示这个图标 |
| 打开与收起 | 点图标切换面板。会话与面板默认等宽，可拖分隔条调整，宽度偏好所有面板共用，每栏至少 320vp。开合面板不改变列表状态。 |
| 列表 | v1.6.5 取代原三栏行为。所有窗口都能覆盖拉出列表，主画面保持原比例。 |
| 单屏 | 面板整页显示，最前有返回，返回回到会话 |
| 占满 | 分隔条往左拖过头，面板占满整个详情区，最前显示返回；返回键先恢复并排，再收起面板 |
| 一次一种 | 同一时间只显示一种面板，没有功能标签行；切走时保留它的选中项，切回原处 |
| 面板顶部 | 只有一行：种类小图标（不可点）、当前内容的完整标题、“+数量”、最右侧的切换按钮。标题放不下才用省略号。不设副标题，不在内容上方浮按钮 |
| “+数量” | 协同、侧边追问、伙伴话题、伙伴协作任务有多个会话时，用“+其余数量”打开下拉切换；只有一个会话时不显示 |
| 切换按钮 | 点开下拉，第一组是可切换的面板，当前项用选中态；第二组是当前面板的操作，如添加协同成员、新建追问、关闭追问，没有操作就不显示这一组 |
| 材质 | 面板是 L0 页面。并排时用 `task_worker_surface`，比会话详情亮一级；单屏或占满时用详情色 `task_detail_surface`。下拉按弹层标准 |
| 折叠与换壳 | 保留打开的是哪种面板、选中了哪一项；双屏和三屏恢复并排，单屏改为整页，不回任务列表，不弹键盘 |

**打开时默认显示哪个面板**，从上往下取第一个符合的：

1. 这个任务上次收起时停留的面板；协同、追问、话题、协作任务的内容已经不存在时跳过。
2. 正在运行的协同；伙伴会话为正在运行的协作任务。
3. 正在运行的侧边追问。
4. 正在运行的后台任务。
5. 已有的协同；伙伴会话为已有的协作任务。
6. 已有的侧边追问；伙伴会话再看已有的话题。
7. 都没有时显示功能列表，每行一个面板，点选进入。

“上次停留的面板”按任务分别记，只在应用运行期间有效，不写入跨进程偏好。全屏输入和功能列表不算停留的面板。从消息菜单、协同卡片等处直接打开某个面板时，按指定的面板显示，不走上面的顺序。

| 面板 | 下拉中的顺序 | 说明 |
| --- | --- | --- |
| 协同 | 1 | 标题是当前成员的完整名称 |
| 侧边追问 | 2 | 标题规则同协同 |
| 文件夹 | 3 | 与首页项目菜单共用 `WorkdirBrowser` 单行标题。目录标题按实际可用宽度显示“项目文件夹 · 文件夹名”，放不下时只显示文件夹名，仍放不下时末尾省略。读屏始终读完整目录标题。预览时只显示文件名。路径菜单、搜索和更多都在标题行。返回先退圈点、预览、搜索和目录，再按面板规则返回。列表和网格底部悬浮显示文件夹和文件数量，末行留足浮条和安全区空间。没有工作目录或共享任务对端时不出现 |
| 后台任务 | 4 | 只有列表，每行标题和状态，不可点进详情，不提供停止 |
| 全屏输入 | 5 | 见下 |
| 伙伴协作任务 | 6 | 仅伙伴会话 |
| 伙伴话题 | 7 | 仅伙伴会话，切换前先校验话题 |

**全屏输入**：面板变成完整的输入区，旁边仍能看到会话。

- 和会话底部输入框是同一份草稿，文字、图片、文件、引用、语音、模型与权限设置都可用；打开期间底部输入框隐藏。
- 入口有两个：切换下拉，以及会话底部输入框上的展开按钮。
- 发送后收起面板。下次点侧边面板图标，按上面的默认顺序显示。
- 有未发送内容时，收起面板、返回或切到其他面板都先弹出确认；确认后内容（含图片和文件）留在会话底部输入框里，再收起或切换；取消则继续输入。没有内容时直接收起。
- 折叠和展开只改变版式，不弹确认，不丢草稿。单屏下整页显示。

新增面板前在上表登记。

## 5. 验收与本批风险

- 资源验证先编译一次，确认 color JSON 系统别名可解析，特别是系统默认主题与应用限定词的叠加。真机覆盖浅/深冷启动与运行中切换。核对启动背景和图标衔接、主按钮底/前景、置灰文本、选中与光标、用量图例、危险/成功/提醒和有采样材质的叠层。不要用某一套硬编码蓝模拟通过。
- 字号风险优先查外屏会话标题动作组、模型行/服务商段和强度按钮、composer 固定高度及附件条、协同标签轮、伙伴紧凑条、聊天分段与设置尾部、代码/富回答固定行高。长中英模型名、放大字体、两行标题和 IME 同开时重点看裁切、热区重叠、滚动能否看到整项。批次 0 不改这些定高和布局。
- 在同一任务覆盖外屏→内屏→外屏、三栏→双/单栏→三栏、分隔条越限与取消、协同全幅及返回、草稿/附件/键盘仍在时折展；补验直板、平板、横屏、短窗、分屏、悬停、TalkBack、键鼠拖动及焦点恢复。
- 页面迁移后以真机截图和 UI 树为验收证据，不能以静态 Token 对照替代。批次 0 的交付只是源码/资源静态检查，不包含构建或设备测试。
