# 鸿蒙端弹层标准（菜单 / 底部表单 / 确认对话框 / 轻提示）

> 状态：已决定（2026-11-28）
>
> 本文是四类弹层的 API、材质、例外和验收正本；新增、修改或排查弹层前阅读。
>
> 适用：`apps/eno-harmony` 内所有浮在内容之上的界面。新增或修改弹层前先读本文；视觉以鸿蒙官方
> 弹层为准，信息组织（分组、当前值、二级箭头）借鉴 iOS。共享封装在
> `entry/src/main/ets/components/common/UiOverlay.ets`。

## 1. 为什么

- 自造的「Stack + 半透明遮罩」只盖住应用窗口，盖不到系统状态栏和底部导航条，遮罩边缘发亮，
  与系统弹层割裂（真机反馈：首页电脑切换菜单）。
- 各处弹层手写背景、圆角、阴影，行距和图标密度不一，没有系统材质，深浅色下观感不一致。
- 系统弹层自带蒙层范围、阴影、材质、点外部 / 返回键关闭、无障碍焦点和动效，Light / Dark 由系统适配。

## 2. 前提：系统材质

依据 API 26 官方指南「组件适配沉浸光感 › 弹窗类组件」「沉浸光感简介 › 沉浸式空间动效」和 `@ohos.arkui.uiMaterial`：

- 应用 `module.json5` 没有配置 `ohos.arkui.UIMaterial.state`，处于 DEFAULT 模式。此模式下只有
  Dialog、Toast 在**未自定义背景色、模糊、阴影**时默认带沉浸材质；Menu、Popup、Sheet 默认没有。
- **不打开应用级开关**：它会同时改变 Navigation、Tabs、Toggle、Select 等组件，影响面过大。
- **菜单和 Popup 不设组件级 `systemMaterial`**（2026-11-28 决定）：组件级沉浸材质会同时开启系统的
  沉浸式空间动效（菜单「形变弹出 + 边缘流光」）和实时背景采样。真机反馈打开菜单时「黑白交替闪烁」，
  与引入组件级 THICK 材质的时间一致，且所有加了材质的菜单都有、未加材质的底部表单没有。因此菜单和 Popup
  回到系统默认样式（不透明系统背景 + 系统阴影 / 圆角），换取稳定的打开过程；视觉上不再是毛玻璃。
  `uiMenuMaterial()` / `uiPopupMaterial()` 仅为兼容保留，新场景要用材质须真机验证无闪烁并在本文登记。
- Dialog、Toast 保持系统默认（系统自带材质与空间动效，不在业务侧改动）；若真机确认对话框也闪烁，
  再统一评估是否传 `uiMaterial.Material.empty` 关闭。
- 给弹层主动设置背景色、模糊、阴影会让系统材质失效，所以菜单和对话框**不写**这些属性。
- 低算力设备系统会自动退回不透明背景，不需要业务判断。

## 3. 四类弹层

### 3.1 操作菜单（对应 iOS 下拉菜单）

- API：`bindMenu(isShow, builder, uiMenuOptions(onDisappear, placement))`，内容用
  `Menu` / `MenuItemGroup` / `MenuItem`。无蒙层（系统非模态菜单），点外部、返回键关闭由系统处理；
  `onDisappear` 只负责把受控的 `isShow` 复位。
- 样式：`uiMenuOptions` 不设 `systemMaterial`（见第 2 节），也不设背景色、圆角、阴影，全部用系统默认。
- 打开 / 关闭：受控 `isShow` 直接赋值，**不要包在 `animateTo` 里**（系统菜单自带出入场动效）；打开时
  菜单内容不要发生高度变化（异步加载的数据先占位同高，或在打开前准备好）。
- 分组：用 `MenuItemGroup` 分组，系统自带组间分隔；需要组标题时用 `MenuItemGroup({ header })`。
  分组顺序参考 iOS：主操作 / 组织方式 / 筛选 / 显示 / 危险操作。
- 行：每项 `symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.xxx'))` + `content`。
  iOS 的「当前值」副标题放右侧 `labelInfo`。图标资源名先在 SDK `ets-loader/sysResource.js` 中确认存在。
- 当前选中：`.selected(bool).selectIcon(true)`，不画底色。
- 二级：`MenuItem({ ..., builder })`，菜单根节点设
  `.subMenuExpandingMode(SubMenuExpandingMode.STACK_EXPAND)`，系统给出二级箭头与叠层展开。
- 危险项（删除、归档、退出）：`.contentFontColor($r('app.color.danger'))`，放在最后一组。
- 说明性文字（同步中、仅本机生效等）放到对应项的 `labelInfo` 或组标题，不额外画文字行。
- 例外：菜单里必须放滑杆、输入框等控件时才用 `bindPopup`，`mask: false`，不设 `systemMaterial`，
  不自画背景色和阴影。

### 3.2 底部表单

#### 高度和滑动

- 打开时使用所在栏或窗口可用高度的 50%。短内容顶对齐，剩余空间留在下方。
- 内容超过半屏时，上滑先拉高表单。到最高位置后，剩余的滑动距离交给内容区。松手时尚未拉到最高，内容区不接收这一手势的惯性。半屏已经显示完整时，上滑不改变高度，也不拉伸。
- 下拉先让内容回到顶部，再让表单随手指下移。下移 72vp 后松手会直接请求关闭，最高位置同样如此。开始拖动时内容已在顶部的下甩也可触发关闭。拉得太短、手势取消或关闭被拦截时，回到手势开始前的高度。
- 拖动条、标题和内容区采用相同的纵向顺序。横向滚动、文本选取、光标、滑块和排序保留各自的手势。遮罩、关闭按钮、返回键及关闭前的业务确认仍走原入口。
- 键盘弹出时保留宿主或系统的避让。半屏容不下正在编辑的字段和操作按钮时可以临时升高，键盘收起后恢复先前高度。
- 有固定底栏的滚动表单把当前聚焦输入框的 ID 传给 `focusedInputId`。键盘弹出或焦点切换后，只滚动到该字段完整可见。新建伙伴的底栏只保留提交，标题栏关闭、下拉、遮罩和返回键一律走弃改确认。

#### 窗口底部表单

- 收件面板打开即用最高档，为内容预览下方的目标列表留出空间。
- 任务页和新建任务页的图片标注窗口打开即用最高档，保留下拉关闭和画笔手势。

- 覆盖整个窗口的表单使用 `UiWindowPaneSheet`，在现有触发节点用透明的 `bindContentCover` 承载。面板仍由 `UiPaneSheet` 负责，弹层从组件树较深的位置打开也不会被父节点裁切。窗口级遮罩覆盖分栏和状态栏，设置里的气泡颜色也走此入口。设备重命名、图标选择和其他栏内表单默认只向上扩展本栏的遮罩，保留原有宽度。
- 把透明承载层的返回回调和表单的 `onRequestClose` 接到同一个业务入口。确认、提交拦截和取消均在调用方执行。有退出转场时，承载层 `onDisappear` 可能在退场开始时触发。附件、媒体或网页预览数据保留到退场动画结束，结束回调再清理。
- 内容自带纵向列表时，用 `nestedContent` 接到共享滚动连接；输入表单需要时把底部操作放在 `footer`。插件自己的设置网页、媒体播放器和圈点画布保留内容手势，表单标题和拖动条可升高或关闭。
- 壁纸弹层和设备的更换图标弹层传 `bodyUnderSystemBar: true`，滚动区延伸到弹层底部，导航条的安全距离留在内容末尾。默认仍在导航条上方截止，带固定底栏或自带滚动容器的弹层不传。
- 并列图片或色块的选择在下方显示 `SelectionMark` 圆形勾选，不用品牌色描边和色膜。
- 整行操作使用 `UiSheetActionRow` 或 `UiListRow`。有分组的选项使用 `UiListGroup`，标题靠左，当前选项在行尾打勾。

#### 保留的系统表单（bindSheet）

- 任务详情和新建任务的附件上下文内嵌系统 `PhotoPickerComponent`。原有自绘尝试曾出现点选失效，两处保留系统双档弹窗。纵向滚动已接系统推荐的 `PARENT_FIRST`／`SELF_FIRST`，系统选图区域的手势仍由该组件处理。
- 这两处从半屏打开。系统多档可能在下拉时先回半屏，短内容也可能升高。可用拖动条切档，系统选图区域内上滑可能先滚动。新建任务的居中模型分支保留原居中样式。
- 云群和主机群的附件快捷操作、快捷动作／通话设置、通过链接加入群保留单档系统表单。系统单档从半屏打开，系统决定关闭手势且不显示多档拖动条。
- 系统底板、蒙层和标题沿用现有配色。确认框、跟手菜单、侧边和全屏页面按各自规则处理。

#### 会话详情的栏内底部弹层（UiPaneSheet）

- 会话详情表单统一使用所在栏的 `UiPaneSheet`，取消重命名、会话信息、伙伴设置原有的宽屏居中 480vp 弹窗。Lead、Worker 和单栏各自持有面板状态，宽屏不覆盖相邻栏。标题栏「…」仍使用原生锚定菜单。
- 将 `UiPaneSheet` 挂在所在栏的 `Stack`，传入 `heading`、`content` 和 `onRequestClose`。需要接续流程时用 `onDismissed`。返回和各触控关闭方式共用业务入口。
- 会话分享预览的取消按钮、下拉、点遮罩、关闭按钮和返回键共用同一个取消入口，当即释放截图和临时文件并结束本轮分享。
- 任务页提问面板和气泡颜色弹层按内容高度打开（`fitContent: true`），最高到所在栏的最高档，超出后只滚动选项区。滚动区占剩余空间，标题和按钮按自然高度排，不用测得的面板高度反算其中任何一段。提问面板自行汇总内容高度，通过 `setContentExtent` 上报，这是它唯一的高度来源，汇总时计入弹层和卡片的边线。
- 面板按所在栏实时计算高度，半屏为 50%，最高为 92%。内容区与标题、拖动条、底部操作和系统底边一起计入高度判断。半屏时按内容判断是否可升高。用户拉高后，本次打开期间切换内容、进入子页或内容变短都保持最高档。键盘收起后恢复弹出前的档位。
- 自带标题和纵向滚动的内容可设 `ownHeader: true` 和 `scrollBody: false`，由 `nestedContent` 将滚动组件接到表单。列表、网格与正文预览交出纵向剩余距离。文件夹的图片、PDF、媒体、网页、模型、图表与圈点画布保留原有内容手势。切换到这些预览会保留弹窗高度，标题和拖动条仍可拉到最高或下拉关闭。
- 遮罩只压暗当前栏背后的画面和该栏上方的状态栏，不横向扩展到相邻栏。表单使用 `SheetBase`，卡片和局部控件使用第 2 档同档着色。升高时底板始终贴底，缩放和拖动避免在系统底边露出亮边。宿主避让键盘时传入 `keyboardInset`，系统底边不在当前栏时可传 `extendSystemBottom: false`。会话列表抽屉内打开的表单同样向上延伸，避免抽屉顶部留下亮边。
- 权限、模型、引擎及新建任务的电脑、项目和来源分支都使用栏内弹层。
- 打开选择时清除输入框焦点，键盘仅由栏级宿主避让；关闭已进入面板的模型设置可先返回列表，选择器退场后由宿主恢复输入框焦点。完全访问仍使用独立确认对话框，模型/引擎的选择与生效时机不变。
- 栏内弹层底板的入场、拖动和退出须在真机检查闪白。五档配置见[材质与 Z 轴层级](harmony-ui-design.md#33-材质与-z-轴层级)。

### 3.3 确认对话框

- API：`uiConfirm(this.getUIContext(), uiConfirmCopy(title, message, confirm, cancel, destructive?))`，
  返回 `Promise<boolean>`；底层系统 AlertDialog，不设背景色，保留系统默认的 ULTRA_THICK 材质。
- 只需要用户读完、没有取消分支的说明（如推送权限说明）用通知变体
  `uiNotice(this.getUIContext(), title, message, acknowledge)`，单个「知道了」类按钮，返回 `Promise<void>`；
  同样点蒙层不关闭，返回键等同确认。
- 取消在左、确认在右（DESIGN.md「Dialog & Modal」按钮顺序）；点蒙层不关闭（防误触），返回键等同取消。
- 危险操作 `copy.destructive = true`，确认按钮使用系统普通样式和 danger 色文字。普通确认按钮沿用系统高亮样式。文案的标题写动作，正文一句说明后果。
- 三个及以上平级选项不要用 ActionSheet / 对话框，改用操作菜单。

#### 居中对话框版式（用户确认，2026-11-30）

- 按本机 SDK 的 AlertDialog（`ts-methods-alert-dialog-box`，API 20+）统一系统和自定义对话框：标题、副标题、正文和状态文字都居中。
- 沿用 `DialogButtonDirection.AUTO` 的排布：单按钮占满一行，双按钮左右等宽且次要在左、主要在右，三个及以上竖排。
- 宽屏宽度上限约 400–440vp，窄屏自适应，保留系统材质和圆角。页面、底部面板与选择面板的标题仍左对齐。

### 3.4 轻提示

- UI 层用 `uiToast(this.getUIContext(), message)`（`UIContext.getPromptAction().showToast`），2 秒，
  不设背景色以保留系统 THICK 材质。只报告已完成或失败的短结果，不承载操作。
- 存量的全局 `promptAction.showToast` 视觉一致，迁移时顺手替换即可；`core/` 等无 UIContext 的层可保留。
- 需要「撤销 / 重试」等操作时，另行评估 HDS 的 `HdsSnackBar`，不要在 Toast 上叠按钮。

## 4. 不在本标准内

- 图片 / 文件全屏查看器（媒体查看器，点外部即关闭）。
- 新建任务草稿、模块详情等整页覆盖面板（属于页面，不是弹层）。
- HDS 目前没有菜单、对话框、表单组件（SDK `hms/ets/api` 只有 HdsNavigation、HdsTabs、HdsSideMenu、
  HdsSideBar、HdsActionBar、HdsListItem、HdsSnackBar、HdsColorPicker）；有新组件时再更新本文。

## 5. 调试日志

`UiOverlay.ets` 提供 `uiOverlayTrace(tag, event)` / `uiOverlayBuildId(tag)`，hilog tag 为 `CindyOverlay`：

- 打开入口先调 `uiOverlayTrace(tag, 'open')`（重置计时和构建计数）。
- `uiMenuOptions(onDisappear, placement, tag)`、`UiSheetExtras.traceTag` 自动记录
  willAppear / didAppear / willDisappear / disappear。
- 弹层 builder 根节点加 `.id(uiOverlayBuildId(tag))`，每次内容被重新创建记一条 `build`。
- 每条日志带距 open 的毫秒数、构建次数、当前深浅色（`colorMode`）。真机排查：
  `hdc -t "$HARMONY_TARGET_ID" hilog | rg CindyOverlay`。正常一次打开应为 open → build(1) → willAppear → didAppear；
  多次 build 说明打开过程中被重建，colorMode 变化说明深浅色在切换。

## 6. 迁移检查单

1. 弹层属于哪一类，按第 3 节选 API；不再新增 `xxxLayer()` + 遮罩的自造浮层。
2. 删除自画的背景色、边框、圆角、阴影、遮罩色；颜色只用 `$r('app.color.*')`。
3. 打开 / 关闭状态仍由原 `@State` 驱动，`onDisappear` 复位；`onBackPress` 里原有的关闭分支可保留。
4. 原有业务回调、文案、可用性判断不变；新增文案只往 string.json 末尾追加并补齐简体、英文、繁体三语。
5. 真机验收：Light / Dark、折叠 / 展开、点外部关闭、返回键、系统栏区域无亮边。
