import { stackPageTransition } from '../components/common/StackPageTransition';
import { UiWindowPaneSheet, uiWindowPaneSheetOptions } from '../components/common/UiWindowPaneSheet';
import { ManualKeyboardAvoidance } from '../components/common/ManualKeyboardAvoidance';
import {
  isSearchableTaskSession, isTaskListSession, OrcaQuestionProjection, OrcaQuestionRow, orcaLeadKey, projectOrcaQuestions,
} from '../core/tasks/TaskOrcaVisibility';
import { PendingInteraction } from '../core/interactions/InteractionStore';
import { AppConfig } from '../AppConfig';
import { recordOrEmpty } from '../core/tasks/TaskModels';
import { HomeGroupDirectory } from '../core/chat/HomeGroupDirectory';
import { HomeGroupRow, HomeCompanionOrder, homeGroups, homeSearchNeedle, matchesHomeGroup, mergeHomeGroups, orderHomeCompanions } from '../core/chat/HomeGroupRows';
import { DrawerCompanionRow } from '../components/companions/DrawerCompanionRow';
import { HomeOpening } from './HomeOpening';
import { HOME_OPEN_CONTENT_OPACITY } from '../components/common/UiSurfaceTokens';
import { HomeGroupBadge } from '../components/companions/HomeGroupBadge';
import { GLASS_RIM_WIDTH } from '../components/common/UiSurfaceTokens';
import { coldStartup, STARTUP_PHASE, StartupSplash } from '../components/common/StartupSplash';
import { conversationPins, PIN_REVISION } from '../core/chat/ConversationPins';
import { homeCloudRows } from '../core/chat/ChatListPresentation';
import { CloudHistory } from '../components/companions/CloudHome';
import { WallpaperLayer } from '../components/WallpaperLayer';
import { QuickActions, QuickRequest, QuickSettings, quickPriority } from '../core/shortcuts/QuickAction';
import { QuickActionOptions } from '../components/QuickActionOptions';
import { VoiceTarget } from '../core/voice-call/VoiceCallController';
import { SessionPrLinks } from '../components/SessionPrLinks';
import { SessionPrStrip } from '../components/SessionPrStrip';
import { TaskArchiveUndoNotice } from '../components/TaskArchiveUndoNotice';
import { VoiceCallPanel } from '../components/VoiceCallPanel';
import { TaskTagDots, TaskTagShortcuts } from '../components/TaskTagsPanel';
import { TaskSnoozePanel } from '../components/TaskSnoozePanel';
import { OfflineInboxStore, inboxActivityChanged } from '../core/tasks/OfflineInboxStore';
import { pendingSessionInterruptionKind, TaskTag } from '../core/tasks/homeActions';
import { acceptTags, tagCatalog, runTags } from '../core/tasks/TaskTagStore';
import { changeProjectArchive } from '../components/projects/ProjectActions';
import { operationHaptic } from '../components/common/OperationHaptics';
import { UI_GLASS_SCOPE } from '../components/common/UiGlassScope';
import { DRAWER_AVATAR, DRAWER_COMPANION_NAME_START, DRAWER_COMPANION_TASK_INSET, DRAWER_GLASS_LEVEL, DRAWER_GROUP_MIN_HEIGHT,
  DRAWER_HEADER_COUNT_MIN_WIDTH, DRAWER_RAIL_INSIDE, DRAWER_RAIL_OUTSIDE, DRAWER_ROW_MARGIN } from '../components/common/UiSurfaceTokens';
import { DrawerGesture, drawerMaxWidth, drawerMinWidth, drawerOpeningMotion, drawerRailEdge, drawerRailOverScrim, drawerRailStart,
  drawerSettlesOpen, drawerWidth } from '../components/common/TaskDrawer';
import { UiSplitHandle } from '../components/common/SplitHandle';
import { DrawerSurface, surfaceSelectionFill, UiCardSurface } from '../components/common/UiSurfaceModifiers';
import { homeConnectionNotice, HomeConnectionNotice } from '../core/device-link/HomeConnectionPresentation';
import { taskAllowsFork, forkFailureKey } from '../core/tasks/TaskFork';
import { READING_SIZE_KEY, DEFAULT_READING_SIZE, readingFont, DRAWER_RIGHT_KEY, DRAWER_WIDTH_KEY, FRIENDLY_STATUS_KEY, readingStatusColor } from '../core/settings/ReadingAppearance';
import { GlassListDivider } from '../components/common/GlassListDivider';
import { UiListGroup, UiListRow } from '../components/common/UiList';
import { generateTaskTitle, taskAllowsAiRename, taskTitleGenerationCanApply, taskTitleFailureKey } from '../core/tasks/TaskTitleGeneration';
import { DlInvokeOptions } from '../core/device-link/DlClient';
import { i18n } from '@kit.LocalizationKit';
import { builtinEngineMark } from '../components/BuiltinEngineMark';
import { CompanionThreadList } from '../components/companions/CompanionThreadList';
import { CompanionThread } from '../core/tasks/CompanionThreads';
import { CompanionTopic } from '../core/tasks/CompanionTopic';
import { CompanionTopicReader } from '../core/tasks/CompanionTopicReader';
import { invokeErrorCode } from '../core/device-link/InvokeError';
import { SessionDeepLinkIntent } from '../core/navigation/SessionDeepLink';
import { EarlierTasksFooter } from '../components/task/EarlierTasksFooter';
import { EarlierTasksState } from '../core/tasks/EarlierTaskPages';
import { CompanionStrip, readCompanionCompact, writeCompanionCompact } from '../components/companions/CompanionStrip';
import { UiActionButton, UiActionKind, UiIconButton } from '../components/common/UiActions';
import { UiPanelHeading } from '../components/common/UiNavigation';
import { UiEmptyState } from '../components/common/UiStatus';
import { requestProjectSettingsClose } from '../components/projects/ProjectSettingsPanel';
import { WorkdirBrowser } from './files/WorkdirBrowser';
import { PaneSheetScrollConnection, paneSheetScroll } from '../components/common/PaneSheetScroll';
import { UiPaneSheet } from '../components/common/UiPaneSheet';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { PluginEngineMark } from '../components/PluginEngineMark';
import { PluginEngine, findPluginEngine, isPluginEngineSession } from '../core/plugin-engines/PluginEngines';
import { ProjectSymbol } from '../components/projects/ProjectSymbol';
import { projectIconColorId, projectIconForeground } from '../core/projects/ProjectIconPalette';
import { parseProjectSymbolIcon } from '../core/projects/ProjectSymbolPaths';
import { IncomingShareSurface } from '../components/IncomingShareSurface';
import { IncomingShareDestination } from '../core/incoming-share/IncomingShareStore';
import { AccountAvatar } from '../components/auth/AccountAvatar';
import { TeammateAvatar } from '../components/TeammateAvatar';
import { CompanionCreateMenu, CompanionHostOption } from '../components/companions/CompanionCreateMenu';
import {
  uiConfirm, uiConfirmCopy, uiMenuOptions, uiOverlayBuildId, uiOverlayTrace, uiSheetOptions, uiToast,
} from '../components/common/UiOverlay';
import { mergeTeammateDisplay } from '../core/tasks/TeammateDisplayCache';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { ProjectMachine, projectMachineLabel } from '../core/tasks/ProjectMachineIdentity';
import { deviceDisplayName } from '../core/tasks/DeviceDisplayName';
/**
 * 任务聚合首页。
 *
 * 对齐 iOS：首页直接聚合所有可控制电脑的任务，标题下拉可按设备筛选并切换项目分组；
 * 页面存活期间订阅各设备的 sessions topic，列表数据始终来自被控端权威快照。
 *
 * 视觉遵循 Cindy 设计系统：页面平坦 Surface、1px Board 分隔、12vp 容器圆角、
 * 胶囊交互元素；行点击使用系统 clickEffect 弹性反馈，菜单淡入淡出。
 */

import {
  display,
  FrameCallback,
  KeyboardAvoidMode,
  router,
  SymbolGlyphModifier,
  window,
} from '@kit.ArkUI';
import { AppServices } from '../core/AppServices';
import { harmonyV12String } from '../core/HarmonyStrings';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { pasteboard } from '@kit.BasicServicesKit';
import { buildMobileSessionDeepLink } from '../core/messages/portable/sessionReferences';
import { RemoteSession, readStr, sessionProjectDirectory } from '../core/tasks/TaskModels';
import { HomeModulePanel, HomeModuleRequest } from '../components/HomeModulePanel';
import { SessionMetaPatch, unwrapInvokeResult } from '../core/tasks/TaskStore';
import {
  listTaskSearchProjects,
  retainTaskSearchResults,
  taskSearchResultInScope,
  TaskSearchAgentFilter,
  TaskSearchFilters,
  TaskSearchLastActivityFilter,
  TaskSearchOrigin,
  TaskSearchProjectOption,
  TaskSearchRequest,
  TaskSearchResult,
  TaskSearchSortBy,
  TaskSearchStatus,
  TaskSearchStatusFilter,
  TASK_SEARCH_DEBOUNCE_MS,
  taskSearchActiveFilterCount,
} from '../core/tasks/TaskSearchStore';
import {
  TaskProjectOrderMode,
  TaskProjectOrderProject,
  TaskProjectOrderSnapshot,
  reconcileTaskProjectOrder,
  reorderVisibleTaskProjectOrder,
  taskProjectOrderKey,
} from '../core/tasks/TaskProjectOrderStore';
import { formatCompactTokens } from '../core/messages/SystemCardPresentation';
import { InboxAutomationFacts } from '../core/scheduler/automationPortable';
import { AutomationReadStore } from '../core/scheduler/AutomationReadStore';
import {
  groupAssistantKeys, homeCost, homeCreatorDevice, pinKey, homeFollowers, HomeFilterFacts, homeHarness, HomeLists, homeMatches, HomeProjectionSnapshot, HomeRowSnapshot, homeProject, inboxActivity, InboxRow, inboxRows, InboxSection, inboxAutoRunWakeAt, inboxSections, InboxSignals,
  homeProjectChoices, homeTitleOnly, keepAutomation, keepList, keepRows, keepSet, movePin, orderedPins, PartnerHomeRow, partnerHomeRows, partnerHomeTasks, snoozeUntil, toggleHomeOption
} from './HomeTaskProjection';
import { TaskListPreferences, scopedHomeFilters } from '../core/tasks/TaskListPreferenceStore';
import {
  TASK_LIST_RECONCILE_INTERVAL_MS,
  TaskListReconcileBackoff,
} from '../core/tasks/TaskListReconcilePolicy';
import { OrcaTaskDetail } from './TaskPage';
import { taskSplitPresentationFor } from './TaskScrollState';
import {
  ResidentTaskPane, rememberResidentTaskPane, residentPaneSurvives, residentTaskPaneKey,
} from '../core/tasks/ResidentTaskPanes';
import { DraftComposerHost, NewSessionPageContent } from './NewSessionPage';
import {
  consumeTaskSplitRouteSelection,
  taskDetailKeyboardInset,
  nextTaskReadingVisit,
  taskPaneLayout,
  TaskPaneLayout,
  TaskSplitDetailPresentation,
  TASK_SPLIT_HANDOFF_PARAM,
} from './TaskSplitLayout';
import { statusBarForeground } from '../core/SystemBarAppearance';
import { readTaskWindowMetrics, TaskWindowMetrics } from './TaskWindowMetrics';
import { taskViewportSideInset } from './TaskWindowSideInsets';
import {
  compareTaskListLabels,
  compareTaskSessionsForList,
  projectTaskListEntries, taskEntriesForDeviceScope, homeTeammates, homeTeammateKey, homeTeammateTask, homePartnerWorkspace,
  resolveTaskRightStatus,
  taskActivityAt,
  taskDisplayTitle,
  taskListEntryPresentationState,
  taskListCategory,
  taskIsAutomation,
  stableTaskKeys,
  TaskListCategory,
  TaskListEntry,
  TaskProjectGroup,
  TaskProjectProjection,
  TaskRightStatusKind,
  TaskRowRightSlots,
  resolveTaskRowRightSlots,
  taskRightStatusLabelKey, aggregatePartnerTaskStatus, resolvePartnerTaskStatus, partnerNeedsAction,
  partnerWorkspaceContains, partnerPanelRows, PartnerPanelRow, PARTNER_PANEL_ROWS,
  TaskListSortMode,
  taskPreviewText,
  taskProjectName,
  taskRelativeTime,
  taskVisibleInTaskList,
} from './TaskListPresentation';
import {
  UI_COLOR_MODE_STORAGE_KEY,
  UI_FONT_ACTION_SMALL,
  UI_SPACE_GROUP, UI_SPACE_PAGE,
  UI_SPACE_INLINE,
  UI_SPACE_TIGHT,
  UI_FONT_CAPTION,
  UI_FONT_BODY,
  UI_ICON_SIZE_STANDARD,
  UI_FONT_LIST_TITLE,
  UI_FONT_SECONDARY,
  UI_FONT_TITLE_S,
  UI_TOUCH_TARGET_MIN,
  UI_LIST_CLICK_EFFECT,
  UI_CURVE_MOVE,
  UI_ICON_SIZE_COMPACT,
  UI_CURVE_ENTER,
  UI_MOTION_FAST,
  UI_RADIUS_CONTAINER,
  UI_RADIUS_CONTROL,
  UI_RADIUS_PILL,
  uiAnimateFastState,
  uiAnimateState,
  uiOverlayTransition,
  uiRevealTransition,
} from '../components/UiKit';

const LIST_INSET = 16;
const TASK_STATUS_SLOT = 18;
const FLOATING_BAR_BOTTOM_MARGIN = 0;
const FLOATING_BAR_HEIGHT = 52;
const FLOATING_BAR_CONTENT_INSET = 72;
/** 累计一小段明确的浏览位移再切换浮栏，避免单帧抖动造成忽隐忽现。 */
/** 两栏分割线：从标题栏下沿延伸到底部系统栏，不占栏宽。 */
/** 微信式分割提示：视觉紧凑，透明命中区仍保持可拖拽。 */
/** 左侧标题栏不向列表内容额外延伸，避免首条会话落入标题栏的磨砂蒙层。 */
const LIST_HEADER_MASK_EXTRA_HEIGHT = 0;
/** 项目组内联展示的任务数上限，超出后由「展开更多」就地展开。 */
const PROJECT_INLINE_LIMIT = 3;
const HOME_COMPANION_VIEW_KEY = 'home.companions.';

interface EarlierTasksRow {
  deviceId: string;
  state: EarlierTasksState;
}

interface DrawerTeammateBinding { row: TeammateRosterEntry; listed?: boolean }
interface DrawerGroupBinding { row: HomeGroupRow }
interface DrawerHeaderBinding { count: number; open: boolean }

interface HomeCompanionView {
  collapsed: string[];
  groupsOpen: boolean;
}

interface TaskSectionHeaderBinding {
  stateKey?: string;
  title: string;
  count: string;
  icon: Resource;
  action: () => void;
}

interface TaskSearchFilterBinding {
  label: string;
  selected: boolean;
  action: () => void;
  count: string;
}

interface TaskMenuCheckBinding {
  selected: boolean;
}

interface ScopedTaskFoldersBinding {
  category: TaskListCategory;
  projection: TaskProjectProjection;
}

interface ScopedTaskRowsBinding {
  category: TaskListCategory;
  entries: TaskListEntry[];
}

interface TaskProjectSectionBinding {
  group: TaskProjectGroup;
  category: TaskListCategory;
}

interface ProjectExpansionBinding {
  group: TaskProjectGroup;
  stateKey: string;
}

class PaneRestFrame extends FrameCallback {
  private run: () => void;

  constructor(run: () => void) {
    super();
    this.run = run;
  }

  onFrame(_time: number): void {
    this.run();
  }
}

@Entry
@Component
struct TaskListPage {
  @State private openingKey: string = '';
  private opening: HomeOpening = new HomeOpening((key: string): void => { this.openingKey = key; });
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  private coldSplashHandoff(): boolean {
    const params = router.getParams() as Record<string, Object> | undefined;
    return params?.['coldSplash'] === true;
  }

  pageTransition() {
    if (this.coldSplashHandoff()) {
      PageTransitionEnter({ type: RouteType.Push, duration: 0 }).opacity(1)
    }
    stackPageTransition(false)
  }

  @StorageProp(DRAWER_RIGHT_KEY) private drawerRight: boolean = false;
  @StorageProp(DRAWER_WIDTH_KEY) private drawerPreferredWidth: number = 0;
  @StorageProp(FRIENDLY_STATUS_KEY) private friendlyStatus: boolean = false;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private colorMode: number = -1;
  @State devices: PresenceSnapshot[] = [];
  @State entries: TaskListEntry[] = [];
  @State @Watch('usageCardScopeChanged') selectedDeviceId: string = '';
  @State private projectFolderMenuKey: string = '';
  private projectFolderBack?: () => void;
  @State private projectFolderOpen: boolean = false;
  @State private projectFolderDevice: string = '';
  @State private projectFolderRoot: string = '';
  @State private moduleRequest: HomeModuleRequest | null = null;
  private moduleBack: (() => boolean) | undefined = undefined;
  @State private chatDetailRequest: HomeModuleRequest | null = null;
  @State private selectedGroupKey: string = '';
  @State private observedChatDetailVisit: number = 0;
  private chatDetailVisit: number = 0;
  private chatDetailBack?: () => boolean;
  private readonly closeChatDetail: () => void = (): void => {
    const request = this.chatDetailRequest;
    const previous = request?.returnGroup;
    if (previous && this.residentAccountEpoch === AppServices.instance.auth.sessionEpoch &&
      !AppServices.instance.taskAccountTransition.active &&
      (!previous.deviceId || this.groupOnlineDevices.includes(previous.deviceId))) {
      this.showRestoredGroup(previous.deviceId, previous.groupId, previous.restoreDrawer);
      this.updateKeyboardAvoidance();
      return;
    }
    this.chatDetailRequest = null;
    this.selectGroupDetail('', '');
    this.updateKeyboardAvoidance();
    if (request?.restoreDrawer) this.setDrawer(true);
  };
  private groupRestorePending(request: HomeModuleRequest): boolean {
    return request.passiveGroupRestore && request.presentationId !== this.observedChatDetailVisit;
  }

  private confirmGroupRestore(visit: number): void {
    if (this.chatDetailRequest?.presentationId === visit) this.observedChatDetailVisit = visit;
  }

  private unavailableGroupRestore(visit: number): void {
    const request = this.chatDetailRequest;
    if (!request || request.presentationId !== visit || !this.groupRestorePending(request)) return;
    this.selectGroupDetail('', '');
    uiAnimateState(this.getUIContext(), () => { this.chatDetailRequest = null; });
    this.updateKeyboardAvoidance();
  }
  private readonly closeHomeModule: () => void = (): void => {
    const restoreDrawer = this.moduleRequest?.restoreDrawer === true;
    this.moduleRequest = null;
    if (restoreDrawer) this.setDrawer(true);
  };
  @State selectedSessionDeviceId: string = '';
  @State selectedSessionId: string = '';
  @State selectedMessageClientId: string = '';
  @State residentPanes: ResidentTaskPane[] = [];
  /**
   * 每次选择任务都递增，让同一常驻实例对「同一条消息再点一次」也重新定位。
   * 常驻实例由 ForEach 按任务 key 复用，不能靠替换 pane 对象传入新的定位目标。
   */
  @State selectedMessageRevision: number = 0;
  /** 新任务只在当前页面保留本地草稿；宽屏放在右栏，窄屏覆盖整页。 */
  private taskRestoreRevision: number = 0;
  private restoreTaskWhenReady?: () => Promise<void>;
  private restoreOnOnline?: () => Promise<void>;
  private restoreHostedGroupWhenOnline?: () => void;
  private helloTouched: boolean = false;
  @StorageProp(STARTUP_PHASE) private splashPhase: string = 'done';
  @State private startupPending: boolean = true;
  @State private passiveRestore: boolean = false;
  @State newSessionDraftOpen: boolean = false;
  @State private newSessionDraftVisit: number = 0;
  @State private restingPane: string = '';
  private targetVisit: number = 0;
  private openAfterRest: (() => void) | undefined = undefined;
  private giftOpening: boolean = false;
  private draftHost: DraftComposerHost = new DraftComposerHost();
  @State newSessionDraftDeviceId: string = '';
  @State scopeMenuOpen: boolean = false;
  @State sortMenuOpen: boolean = false;
  @State private pluginIconEngines: Map<string, PluginEngine[]> = new Map<string, PluginEngine[]>();
  private pluginIconTargets: string = '';
  private pluginIconOwner: string = '';
  private pluginIconGeneration: number = 0;
  @State sortMode: TaskListSortMode = 'recency';
  /** 多设备范围使用本机账本；单设备范围优先使用被控端账本。 */
  @State projectOrderMode: TaskProjectOrderMode = 'activity';
  @State projectManualOrder: string[] = [];
  @State projectOrderHostLoaded: boolean = false;
  @State projectOrderHostAvailable: boolean = true;
  @State projectOrderSyncing: boolean = false;
  @State projectOrderPendingMode: string = '';
  @State projectOrderPendingKeys: string[] = [];
  @State projectOrderDraggingKey: string = '';
  @State searchOpen: boolean = false;
  @State searchQuery: string = '';
  @State taskSearchStatus: TaskSearchStatus = 'idle';
  @State taskSearchResults: TaskSearchResult[] = [];
  @State taskSearchUsedCacheFallback: boolean = false;
  @State taskSearchFilterOpen: boolean = false;
  @State taskSearchStatusFilter: TaskSearchStatusFilter = 'all';
  @State taskSearchAgentFilter: TaskSearchAgentFilter = 'all';
  @State taskSearchLastActivityFilter: TaskSearchLastActivityFilter = 'all';
  @State taskSearchSortBy: TaskSearchSortBy = 'relevance';
  @State taskSearchProjectKeys: string[] = [];
  @State refreshing: boolean = false;
  @State sessionActionBusy: boolean = false;
  @State private taskMenuKey: string = '';
  @State private titleGeneratingKey: string = '';
  @State private titleUnsupportedHosts: Map<string, string> = new Map();
  @State private bulkMoreOpen: boolean = false;
  @State bulkMode: boolean = false;
  @State selectedEntryKeys: string[] = [];
  // 置顶和单个项目组每次打开应用默认收起；手动展开状态只在本页面存活期间保留。
  @State @Watch('updatePartnerClaims') private teammateCompact: boolean = false;
  @State private collapsedPartners: string[] = [];
  @State private fullPartners: string[] = [];
  @State private groupsOpen: boolean = false;
  private companionViewRevision: number = 0;
  @State private topicRevision: number = 0;
  private topicReader: CompanionTopicReader = new CompanionTopicReader(
    (device: string, channel: string, args: Object[], current: () => boolean): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(device, channel, args, undefined, current),
    (): void => { this.topicRevision += 1; });
  @State private earlierTasks: EarlierTasksRow[] = [];
  private teammatePreferenceOwner: string = '';
  private teammatePreferenceRevision: number = 0;
  private rosterEligible: Set<string> = new Set();
  private rosterQueue: Set<string> = new Set();
  private rosterDraining: boolean = false;
  @State private teammateDirectoryKnown: boolean = false;
  @State private groupOnlineDevices: string[] = [];
  @State private groupOfflineDevices: string[] = [];
  @State private visibleGroupMap: Map<string, HomeGroupRow> = new Map();
  private groupVisibilitySignature: string = '';
  @State private hostedGroups: HomeGroupRow[] = [];
  @State private cloudGroups: HomeGroupRow[] = [];
  private groupCacheScope: string = '';
  private groupDirectory: HomeGroupDirectory = new HomeGroupDirectory(
    (device: string, channel: string, args: Object[]): Promise<Object | undefined> => AppServices.instance.invokeOwnedModule(device, channel, args),
    (rows: HomeGroupRow[], persist: boolean): void => {
      this.hostedGroups = rows;
      this.groupTasks = groupAssistantKeys(this.entries, rows, this.partnerIdentifiedTasks);
      this.refreshGroupMap();
      if (persist) AppServices.instance.homeGroupSnapshot.save(this.groupCacheScope, rows);
    });
  @State private visibleTeammates: TeammateRosterEntry[] = [];
  @State private partnerTaskGroups: Map<string, TaskListEntry[]> = new Map();
  @State private partnerTasks: Map<string, TaskListEntry[]> = new Map();
  @StorageProp(PIN_REVISION) @Watch('pinsChanged') pinRevision: number = 0;
  @State private pinnedTeammates: string[] = [];
  @State private partnerDone: string[] = [];
  private acknowledgedDone: string[] = [];
  @State private partnerAlerts: string[] = [];
  @State private groupTasks: Set<string> = new Set();
  private partnerIdentifiedTasks: Set<string> = new Set();
  @State private partnerClaimedTasks: Set<string> = new Set();
  private orcaProjection: OrcaQuestionProjection = new OrcaQuestionProjection();
  private orcaProjectionEntries?: TaskListEntry[];
  private orcaProjectionFilters?: string[];
  private orcaProjectionPartners?: Set<string>;
  private orcaProjectionGroups?: Set<string>;
  private orcaProjectionTeammates?: TeammateRosterEntry[];
  private orcaProjectionDevice: string = '';
  private orcaProjectionTime: number = 0;
  private homeListCache: HomeLists = new HomeLists();
  private homeSnapshot?: HomeProjectionSnapshot;
  @State private prSheetOpen: boolean = false;
  @State private timeSheetOpen: boolean = false;
  @State private actionTarget: TaskListEntry = new TaskListEntry();
  @State private shortcuts: TaskTag[] = [];
  private offlineInbox: OfflineInboxStore = new OfflineInboxStore(
    (): void => { if (this.pageActive) this.refreshProjection(); },
    (reason: string, title: string): void => uiToast(this.getUIContext(), title + ' ' + this.v12String('v160_action_' + reason)),
    (): void => operationHaptic('read'));
  @State inboxMode: boolean = false;
  @State taskFilters: string[] = [];
  @State inboxFilters: string[] = [];
  @State private allFilterProjects: boolean = false;
  @State private displayChoice: string = '';
  @State homeOptionsOpen: boolean = false;
  @State pinnedView: string = 'list';
  @State projectBadgeRevision: number = 0;
  @State pinnedSort: string = 'manual';
  @State pinOrder: string[] = [];
  @State inboxClosed: string[] = ['working', 'snoozed', 'archived'];
  @State inboxLoaded: boolean = false;
  @State private completing: string[] = [];
  @State follows: Set<string> = new Set();
  @State followerRows: Map<string, TeammateRosterEntry[]> = new Map();
  @State private inboxAutomation: Map<string, InboxAutomationFacts> = new Map();
  private inboxWakeTimer: number = -1;
  private pinOwner: string = '';
  private draggedPin: string = '';
  private inboxSchedules: AutomationReadStore = new AutomationReadStore(
    (device: string, channel: string, args: Object[]): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(device, channel, args), (): void => this.updateFollowUps(), true);
  @State private visibleTeammateKeys: string[] = [];
  @State private visibleTeammateByKey: Map<string, TeammateRosterEntry> = new Map();
  private teammateDevicesKey: string = '';
  private teammateCacheRevision: number = -1;
  private teammateSessionKeys: Set<string> = new Set();
  private teammateProjectionCount: number = 0;
  private teammateRoster: TeammateRosterEntry[] = [];
  private residentBackHandlers: Map<string, () => boolean> = new Map();
  private rosterReadInFlight: Map<string, boolean> = new Map();
  private groupCreateToken: number = 0;
  /** 新建任务页发起的新建项目保存后回传给草稿：「设备\n目录\n序号」。 */
  @State private draftCreatedProject: string = '';
  private draftCreatedProjectToken: number = 0;
  private rosterTimers: Map<string, number> = new Map();
  /** 新建伙伴后待打开的那一个（见 companionCreated）。 */
  private pendingTeammateDevice: string = '';
  private pendingTeammateBot: string = '';
  private pendingTeammateScope: string = '';
  private pendingTeammateEpoch: number = -1;
  private pendingTeammateTimer: number = -1;
  @State pinnedCollapsed: boolean = true;
  @State collapsedProjectKeys: string[] = [];
  @State expandedProjectKeys: string[] = [];
  private projectCollapseInitialized: boolean = false;
  private savedOpenProjectKeys: string[] = [];
  private preferencesHydrated: boolean = false;
  private selectedDeviceNameHint: string = '';
  @State private slowDevices: string[] = [];
  @State connectionStatus: string = 'connecting';
  @State private networkUnavailable: boolean = false;
  @State now: number = Date.now();
  @State viewportWidth: number = 0;
  @Provide('diagramPageVisible') private diagramPageVisible: boolean = true;
  @Provide('diagramPageHeight') viewportHeight: number = 0;
  @State private viewportOriginX: number = 0;
  private lastSideAvoidance: string = '';
  @State private viewportOriginY: number = 0;
  @State private windowMetrics: TaskWindowMetrics = new TaskWindowMetrics();
  @State private expandedAuxByPane: Map<string, boolean> = new Map();
  private windowStatusListening: boolean = false;
  /**
   * 双栏时用户收起了任务列表（详情标题栏最左侧按钮）。只保存在本次页面生命周期内，
   * 退出双栏即恢复展开；与列表宽度一样不写入偏好（D-015）。
   */
  @State private dividerOverrun: number = 0;
  @State keyboardHeight: number = 0;
  @State private listSearchFocused: boolean = false;

  private routeParamsInitialized: boolean = false;
  private unsubs: Array<() => void> = [];
  private errorExpiryTimer: number = -1;
  private nextErrorAt: number = 0;

  private scheduleErrorExpiry(): void {
    const now = Date.now();
    const next = this.pageActive && AppServices.instance.appInForeground ? AppServices.instance.tasks.nextErrorExpiry(now) : 0;
    if (this.nextErrorAt === next) return;
    if (this.errorExpiryTimer >= 0) clearTimeout(this.errorExpiryTimer);
    this.nextErrorAt = next;
    this.errorExpiryTimer = next ? setTimeout((): void => {
      this.nextErrorAt = 0;
      this.errorExpiryTimer = -1;
      this.now = Date.now();
      this.updatePartnerTasks();
      this.scheduleErrorExpiry();
    }, next - now) : -1;
  }

  private taskListReconcileTimer: number = -1;
  private taskListLoadInFlight: Map<string, Promise<boolean>> = new Map();
  private taskListReconcileBackoff: TaskListReconcileBackoff = new TaskListReconcileBackoff();
  private taskListReconcileGeneration: number = 0;
  private taskSearchGeneration: number = 0;
  private taskSearchTimer: number = -1;
  /** 上次发起搜索时的条件；任务列表推送只在条件真的变化时才重搜（对齐 Mobile 的依赖项）。 */
  private lastTaskSearchKey: string = '';
  private projectOrderScopeGeneration: number = 0;
  private projectOrderSuppressClick: boolean = false;
  private projectDragStartY: number = 0;
  private projectDragStartIndex: number = -1;
  private projectDragStartOrder: string[] = [];
  private projectDragMoved: boolean = false;
  @State private wideLayout: boolean = false;
  private pageActive: boolean = false;
  /** 页面重进后，旧的刷新/任务操作 Promise 不能再改写新页面状态。 */
  private pageLifecycleGeneration: number = 0;
  /** Display order is a view snapshot, not task truth; reset for a new scope or deliberate refresh. */
  private displayOrderScope: string = '';
  private displayEntryKeys: string[] = [];
  private displayProjectKeys: string[] = [];
  private keyboardAvoidance: ManualKeyboardAvoidance = new ManualKeyboardAvoidance();
  private keyboardWindow: window.Window | null = null;
  private keyboardHeightListening: boolean = false;
  private avoidAreaListening: boolean = false;
  private foldStatusListening: boolean = false;
  private foldStatusListener: (status: display.FoldStatus) => void =
    (_status: display.FoldStatus): void => {
      const wasSplit = this.splitLayoutEnabled();
      this.refreshSafeWindowMetrics();
      this.handleSplitLayoutChange(wasSplit);
    };
  private avoidAreaListener: (options: window.AvoidAreaOptions) => void =
    (options: window.AvoidAreaOptions): void => {
      if (options.type === window.AvoidAreaType.TYPE_KEYBOARD) {
        this.updateKeyboardHeight(options.area.bottomRect);
        return;
      }
      const wasSplit = this.splitLayoutEnabled();
      this.refreshSafeWindowMetrics();
      this.handleSplitLayoutChange(wasSplit);
    };
  private windowStatusListener: (status: window.WindowStatusType) => void =
    (_status: window.WindowStatusType): void => {
      const wasSplit = this.splitLayoutEnabled();
      this.refreshSafeWindowMetrics();
      this.handleSplitLayoutChange(wasSplit);
    };
  private keyboardHeightListener: (height: number) => void = (height: number): void => {
    // 输入法出现时 ArkUI 可能按当前焦点重新应用页面级避让。展开分栏与窄屏新建草稿
    // 都由业务内容消费一次键盘高度，避免系统 OFFSET 只托起光标却遮住 Composer 工具栏。
    if (this.manualKeyboardAvoidance()) {
      this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.NONE);
    }
    if (!height) this.keyboardHeight = 0;
    else if (this.keyboardWindow) {
      this.updateKeyboardHeight(this.keyboardWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect, height);
    }
  };
  private projectsScroller: Scroller = new Scroller();
  private residentAccountEpoch: number = -1;
  private modeSelectionKey: string = '';
  private searchSelectionKey: string = '';
  private routeSelectionKey: string = '';
  private linkSelectionKey: string = '';
  private linkedTeammate?: SessionDeepLinkIntent;
  private linkedTeammateDevice: string = '';
  @State private routePresentation: TaskSplitDetailPresentation | undefined = undefined;
  private residentSessionStatuses: Map<string, string> = new Map();
  aboutToAppear(): void {
    this.pageLifecycleGeneration += 1;
    this.resetDisplayOrder();
    this.pageActive = true;
    this.taskListReconcileGeneration += 1;
    this.residentAccountEpoch = AppServices.instance.auth.sessionEpoch;
    if (!this.routeParamsInitialized) {
      const params = (router.getParams() ?? {}) as Record<string, Object>;
      this.selectedDeviceId = readStr(params, 'deviceId');
      this.selectedSessionDeviceId = readStr(params, 'deviceId');
      this.selectedSessionId = readStr(params, 'sessionId');
      this.routeParamsInitialized = true;
    }
    this.hydratePreferences();
    this.adoptSplitRouteSelection();
    this.connectionStatus = AppServices.instance.client.getStatus();
    this.networkUnavailable = AppServices.instance.localNetworkUnavailable;
    this.restoreTeammateView();
    this.updateTeammateProjection(true);
    const initialChat = AppServices.instance.cloudChat.store;
    this.cloudGroups = homeGroups([], initialChat?.rooms ?? [], initialChat?.summaries ?? [], '', initialChat?.summaryFailures);
    this.refreshGroupMap();
    this.unsubs.push(AppServices.instance.cloudChat.onChanged(() => {
      const store = AppServices.instance.cloudChat.store;
      const signature = JSON.stringify([store?.me?.capabilities?.['companionHome'], store?.actors]);
      this.cloudGroups = homeGroups([], store?.rooms ?? [], store?.summaries ?? [], '', store?.summaryFailures);
      this.refreshGroupMap();
      if (!store) this.cloudHistoryOpen = false;
      if (this.cloudSignature !== signature) { this.cloudSignature = signature; this.updateTeammateProjection(true); }
    }));
    this.refreshTeammates();
    // KeyboardAvoidMode 是 UIContext 级状态；从新建页等单栏页面返回时，
    // 必须按当前主从布局重新声明，不能沿用上一页的 OFFSET。
    this.updateKeyboardAvoidance();
    void this.observeKeyboardHeight();

    this.unsubs.push(AppServices.instance.onModulePush((device: string, channel: string, value: Object | undefined): void => {
      if (channel === 'link-opened') void this.restoreTaskWhenReady?.();
      if (channel === 'local-db:task-tags:changed') {
        const next = acceptTags(device, value);
        if (this.actionTarget.deviceId === device) this.shortcuts = next.tags;
      }
      if (channel === 'app-foreground' || channel === 'app-network-unavailable') this.configureInbox();
      if (channel === 'maker:schedule:event') {
        const type = readStr(recordOrEmpty(value), 'type');
        if (!['runtime-state', 'silenced', 'notified', 'deferred'].includes(type)) {
          void this.inboxSchedules.loadComputer(device, true);
        }
      }
    }));
    this.unsubs.push(AppServices.instance.tasks.onChanged((snapshotChanged: boolean) => {
      this.scheduleErrorExpiry();
      this.refreshProjection(snapshotChanged);
      void this.restoreTaskWhenReady?.();
    }));
    this.unsubs.push(AppServices.instance.teammateRoster.onChanged((device: string): void => {
      this.scheduleTeammateRead(device);
    }));
    this.unsubs.push(AppServices.instance.taskProjectAliases.onChanged(() => { this.projectBadgeRevision++; this.refreshProjection(); }));
    this.unsubs.push(AppServices.instance.auth.onChanged(() => {
      this.syncResidentAccount();
      this.syncPinOwner();
      this.configureInbox();
      this.resetPluginIconOwner();
      this.prefetchPluginIcons(this.entries, this.devices);
    }));
    this.unsubs.push(AppServices.instance.interactions.onChanged(() => {
      this.refreshProjection();
    }));
    this.unsubs.push(AppServices.instance.messages.onRunningStateChanged(() => {
      this.refreshProjection();
    }));
    this.unsubs.push(AppServices.instance.taskProjectOrder.onChanged((deviceId: string) => {
      if (deviceId !== this.selectedDeviceId) return;
      const snapshot = AppServices.instance.taskProjectOrder.snapshot(deviceId);
      this.projectOrderHostLoaded = snapshot !== undefined;
      this.projectOrderHostAvailable = this.isUsableHostProjectOrder(snapshot);
      this.projectOrderPendingKeys = [];
      this.projectOrderSyncing = false;
      this.refreshProjection();
    }));
    this.unsubs.push(AppServices.instance.onReachability((): void => this.syncSlowDevices()));
    this.unsubs.push(AppServices.instance.onStatus((status: string) => {
      this.syncSlowDevices();
      this.connectionStatus = status;
      this.configureInbox();
      if (status !== 'online') {
        this.pluginIconTargets = '';
        this.pluginIconGeneration++;
      } else {
        this.prefetchPluginIcons(this.entries, this.devices);
      }
      if (status === 'online') {
        void this.restoreOnOnline?.();
        void this.restoreTaskWhenReady?.();
        if (this.selectedDeviceId.length > 0) void this.refreshProjectOrderForScope();
        this.refreshTeammates();
        this.tryOpenPendingDeepLink();
      } else {
        // 连接代次变化时，旧主机快照不能继续作为当前正本；页面暂时使用本机投影。
        this.projectOrderScopeGeneration += 1;
        this.projectOrderHostLoaded = false;
        this.projectOrderHostAvailable = true;
        this.projectOrderPendingKeys = [];
        this.projectOrderSyncing = false;
        this.refreshProjection();
      }
    }));
    this.unsubs.push(AppServices.instance.onModulePush((_device: string, channel: string,
      payload: Object | undefined): void => {
      if (channel === 'maker:remote-resources:changed' && readStr(recordOrEmpty(payload), 'collectionId') === 'bot-groups'
        && this.groupHosts().includes(_device)) void this.groupDirectory.changedOnHost(_device, AppConfig.locale);
      if (channel === 'app-network-unavailable') this.networkUnavailable = payload === true;
      if (channel !== 'app-foreground') return;
      if (payload !== true) this.opening.clear();
      if (payload === true) this.now = Date.now();
      else this.groupDirectory.reconcile([], AppConfig.locale);
      this.configureInbox();
      this.scheduleErrorExpiry();
      this.pluginIconTargets = '';
      this.pluginIconGeneration++;
      if (payload === true) {
        this.prefetchPluginIcons(this.entries, this.devices);
        this.refreshTeammates();
      }
    }));
    this.unsubs.push(AppServices.instance.onDeepLink(() => {
      this.tryOpenPendingDeepLink();
    }));

    this.refreshProjection();
    void this.refreshProjectOrderForScope();
    AppServices.instance.syncSessionSubscriptions();
    void this.restoreLastView();
    this.unsubs.push(AppServices.instance.minuteClock.subscribe((now: number): void => {
      this.now = now;
      this.updatePartnerTasks();
    }));
    // best-effort push 可能在弱网/订阅恢复窗口丢失；前台可见时低频补拉最终收敛。
    this.taskListReconcileTimer = setInterval(() => {
      this.reconcileTaskLists();
    }, TASK_LIST_RECONCILE_INTERVAL_MS);
  }

  private routeDetails: Map<string, OrcaTaskDetail> = new Map();
  @State private routeVisit: number = 0;

  onPageHide(): void {
    this.diagramPageVisible = false;
    this.opening.cover();
    this.routeDetails.forEach((detail: OrcaTaskDetail): void => detail.coverRouteDrafts());
  }

  onPageShow(): void {
    this.diagramPageVisible = true;
    this.updateKeyboardAvoidance();
    this.routeVisit++;
    this.opening.clear();
    this.tryOpenPendingDeepLink();
    this.now = Date.now();
    this.scheduleErrorExpiry();
    this.adoptSplitRouteSelection();
    this.configureInbox();
  }

  private adoptSplitRouteSelection(): void {
    const params = (router.getParams() ?? {}) as Record<string, Object>;
    const selection = consumeTaskSplitRouteSelection(readStr(params, TASK_SPLIT_HANDOFF_PARAM));
    if (selection === null || AppServices.instance.taskAccountTransition.active) return;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const presentation = taskSplitPresentationFor(selection.presentation, epoch, selection.deviceId, selection.sessionId);
    // A stale or mismatched snapshot must reject the route selection too, not just its UI state.
    if (selection.presentation !== undefined && presentation === undefined) return;
    this.syncResidentAccount();
    const session = AppServices.instance.tasks.getSessions(selection.deviceId)
      .find((row: RemoteSession): boolean => row.id === selection.sessionId);
    if (this.selectedDeviceId.length > 0) this.selectedDeviceId = selection.deviceId;
    this.newSessionDraftOpen = false;
    // Window metrics can arrive after the returning route. Show the same resident
    // task in the foreground until the window qualifies for a split.
    if (presentation !== undefined) {
      const key = residentTaskPaneKey(epoch, selection.deviceId, selection.sessionId);
      if (presentation.panel) this.expandedAuxByPane.set(key, presentation.workerExpanded);
      else this.expandedAuxByPane.delete(key);
    }
    this.setSelectedTask(selection.deviceId, selection.sessionId, presentation ? '' : selection.messageClientId, presentation?.readingVisit);
    this.routeSelectionKey = this.selectedTaskKey();
    this.routePresentation = presentation;
    this.updateKeyboardAvoidance();
  }

  aboutToDisappear(): void {
    this.opening.clear();
    this.draftHost.clear();
    AppServices.instance.tasks.retainedDetailKey = '';
    this.offlineInbox.configure('', false, []);
    this.inboxSchedules.configure('', false, []);
    if (this.inboxWakeTimer >= 0) clearTimeout(this.inboxWakeTimer);
    this.pageLifecycleGeneration += 1;
    this.pageActive = false;
    this.restoreTaskWhenReady = undefined;
    this.restoreHostedGroupWhenOnline = undefined;
    this.scheduleErrorExpiry();
    this.taskMenuKey = '';
    this.titleGeneratingKey = '';
    this.routePresentation = undefined;
    this.pluginIconTargets = '';
    this.pluginIconGeneration++;
    this.residentPanes = [];
    this.expandedAuxByPane.clear();
    this.taskListReconcileGeneration += 1;
    this.cancelTaskSearch();
    for (const unsubscribe of this.unsubs) {
      unsubscribe();
    }
    this.unsubs = [];
    if (this.taskListReconcileTimer >= 0) {
      clearInterval(this.taskListReconcileTimer);
      this.taskListReconcileTimer = -1;
    }
    this.taskListLoadInFlight.clear();
    this.taskListReconcileBackoff.clear();
    this.refreshing = false;
    this.sessionActionBusy = false;
    this.stopKeyboardHeightObservation();
    this.keyboardHeight = 0;
    this.keyboardAvoidance.release(this.getUIContext());
    void AppServices.instance.taskListPreferences.flush();
    this.scopeMenuOpen = false;
    this.sortMenuOpen = false;
    this.taskSearchFilterOpen = false;
    this.projectOrderScopeGeneration += 1;
    this.projectOrderPendingKeys = [];
    this.projectOrderDraggingKey = '';
    this.clearRosterTimers();
  }

  onBackPress(): boolean {
    if (this.splashPhase === 'waiting' || this.splashPhase === 'fading') return true;
    if (this.projectFolderOpen) { this.projectFolderBack?.(); return true; }
    if (this.bulkMoreOpen) { this.bulkMoreOpen = false; return true; }
    if (this.moduleRequest !== null) {
      if (this.moduleBack?.()) return true;
      if (this.moduleRequest.kind === 'project' && requestProjectSettingsClose(this.closeHomeModule)) return true;
      this.closeHomeModule();
      return true;
    }
    if (this.homeOptionsOpen) {
      this.homeOptionsOpen = false;
      return true;
    }
    if (this.taskSearchFilterOpen) {
      this.closeTaskSearchFilter();
      return true;
    }
    if (this.scopeMenuOpen) {
      this.closeScopeMenu();
      return true;
    }
    if (this.sortMenuOpen) {
      this.closeSortMenu();
      return true;
    }
    if (this.newSessionDraftOpen) {
      if (this.draftHost.back?.()) return true;
      if (!this.selectedTaskKey()) this.draftHost.park?.();
      this.newSessionDraftOpen = false;
      this.updateKeyboardAvoidance();
      this.ensureWideSelection();
      return true;
    }
    if (this.listPaneShown()) {
      if (this.openedByBack) return false;
      this.setDrawer(false);
      return true;
    }
    if (this.chatDetailRequest !== null) {
      if (!this.chatDetailBack?.()) this.closeChatDetail();
      return true;
    }
    if (this.selectedTaskKey()) {
      const key = residentTaskPaneKey(this.residentAccountEpoch, this.selectedSessionDeviceId, this.selectedSessionId);
      if (this.residentBackHandlers.get(key)?.()) return true;
    } else if (this.draftHost.back?.()) return true;
    this.setDrawer(true, true);
    return true;
  }

  private selectionOwner: string = '';
  private legacyDeviceId: string = '';

  private reconcileDeviceSelection(directory?: Set<string>): void {
    const app = AppServices.instance;
    const owner = RelayRoute.instance.cacheScope(app.auth.cacheAccountId);
    const changed = this.selectionOwner !== owner;
    this.selectionOwner = owner;
    if (changed || this.selectedDeviceId) this.legacyDeviceId = '';
    if (this.legacyDeviceId && directory) {
      if (directory.has(this.legacyDeviceId) && !app.tasks.removedDevices.has(this.legacyDeviceId)) {
        this.selectedDeviceId = this.legacyDeviceId;
      }
      this.legacyDeviceId = '';
      this.persistPreferences();
    }
    if (!this.selectedDeviceId || (!changed && !app.tasks.removedDevices.has(this.selectedDeviceId)
      && (!directory || directory.has(this.selectedDeviceId)))) return;
    this.selectedDeviceId = '';
    this.selectedDeviceNameHint = '';
    this.persistPreferences();
  }

  private hydratePreferences(): void {
    if (this.preferencesHydrated) return;
    this.preferencesHydrated = true;
    const prefs = AppServices.instance.taskListPreferences.read();
    this.selectionOwner = RelayRoute.instance.cacheScope(AppServices.instance.auth.cacheAccountId);
    if (!this.selectedDeviceId && prefs.selectionOwner === this.selectionOwner) {
      this.selectedDeviceId = prefs.selectedDeviceId;
      this.selectedDeviceNameHint = prefs.selectedDeviceName;
    } else if (!this.selectedDeviceId && !prefs.selectionOwner) {
      this.legacyDeviceId = prefs.selectedDeviceId;
    }
    this.sortMode = prefs.sortMode as TaskListSortMode;
    this.searchQuery = prefs.searchQuery;
    this.searchOpen = prefs.searchQuery.length > 0;
    this.projectOrderMode = prefs.projectOrder === 'custom' ? 'custom' : 'activity';
    this.projectManualOrder = prefs.manualProjectOrder.slice();
    this.savedOpenProjectKeys = prefs.openProjectKeys.slice();
    this.expandedProjectKeys = prefs.fullyExpandedProjectKeys.slice();
    this.pinnedCollapsed = prefs.pinnedCollapsed;
    const account = AppServices.instance.auth.cacheAccountId;
    this.taskFilters = scopedHomeFilters(prefs.taskFilters, prefs.filterOwner, account);
    this.inboxFilters = scopedHomeFilters(prefs.inboxFilters, prefs.filterOwner, account);
    this.inboxMode = prefs.inboxMode;
    this.pinnedView = prefs.pinnedView;
    this.pinnedSort = prefs.pinnedSort;
    this.syncPinOwner();
  }

  private persistPreferences(): void {
    if (!this.preferencesHydrated) return;
    const prefs = new TaskListPreferences();
    prefs.selectionOwner = this.legacyDeviceId ? '' : this.selectionOwner;
    prefs.selectedDeviceId = this.legacyDeviceId || this.selectedDeviceId;
    prefs.selectedDeviceName = this.selectedDeviceLabel();
    prefs.sortMode = this.sortMode;
    prefs.searchQuery = this.searchQuery.slice(0, 256);
    prefs.projectOrder = this.projectOrderMode;
    prefs.manualProjectOrder = this.projectManualOrder.slice();
    const groups = this.projectGroups();
    for (let i = 0; i < groups.length; i++) {
      if (!this.projectCollapsed(groups[i].key)) prefs.openProjectKeys.push(groups[i].key);
    }
    for (const key of ['home:automations', 'home:dialogues']) {
      if (!this.projectCollapsed(key)) prefs.openProjectKeys.push(key);
    }
    prefs.fullyExpandedProjectKeys = this.expandedProjectKeys.slice();
    prefs.pinnedCollapsed = this.pinnedCollapsed;
    prefs.filterOwner = this.pinOwner;
    prefs.taskFilters = this.taskFilters;
    prefs.inboxFilters = this.inboxFilters;
    prefs.inboxMode = this.inboxMode;
    prefs.pinnedView = this.pinnedView;
    prefs.pinnedSort = this.pinnedSort;
    const stored = AppServices.instance.taskListPreferences.read();
    prefs.lastViewed = stored.lastViewed;
    prefs.lastGroupViewed = stored.lastGroupViewed;
    const orders = stored.pinnedOrders;
    for (const owner of Object.keys(orders)) {
      if (owner !== this.pinOwner) prefs.pinnedOrders[owner] = orders[owner].slice();
    }
    if (this.pinOwner && this.pinOrder.length) {
      prefs.pinnedOrders[this.pinOwner] = this.pinOrder.filter((key: string): boolean => {
        const entry = this.entryForKey(key.split('\u0000')[0]);
        return !entry || pinKey(entry) === key;
      });
    }
    AppServices.instance.taskListPreferences.save(prefs);
  }

  private resetDisplayOrder(scope: string = ''): void {
    this.displayOrderScope = scope;
    this.displayEntryKeys = [];
    this.displayProjectKeys = [];
  }

  private sessionSignals(deviceId: string, sessionId: string): string {
    const app = AppServices.instance;
    return JSON.stringify([app.tasks.getLiveActivity(sessionId, deviceId), app.tasks.isSessionStarting(sessionId, deviceId),
      app.tasks.wasStartingBeforeOffline(sessionId, deviceId), app.messages.isSessionRunning(sessionId, deviceId),
      app.interactions.hasKnownPending(sessionId, deviceId),
      app.interactions.getPending(sessionId, deviceId).map((item: PendingInteraction): string => item.kind)]);
  }

  private projectionSnapshot(devices: PresenceSnapshot[], entries: TaskListEntry[]): HomeProjectionSnapshot {
    const scope = JSON.stringify([this.displayOrderScope, this.now, this.connectionStatus, this.networkUnavailable, devices,
      devices.map((device: PresenceSnapshot): boolean => AppServices.instance.tasks.confirmedComputerOffline(device.deviceId)),
      this.visibleTeammates.map((row: TeammateRosterEntry): string[] =>
        [row.deviceId, row.session.id, this.sessionSignals(row.deviceId, row.session.id)]),
      this.taskSearchResults.map((row: TaskSearchResult): string[] =>
        [row.deviceId, row.session.id, this.sessionSignals(row.deviceId, row.session.id)])]);
    return new HomeProjectionSnapshot(scope, [this.taskFilters, this.inboxFilters,
      this.hostedGroups, this.acknowledgedDone], entries.map((entry: TaskListEntry): HomeRowSnapshot =>
      new HomeRowSnapshot(entry, this.sessionSignals(entry.deviceId, entry.session.id))));
  }

  private refreshProjection(onlyWhenChanged: boolean = false): void {
    this.syncResidentAccount();
    if (AppServices.instance.taskAccountTransition.active) {
      this.homeSnapshot = undefined;
      this.devices = [];
      this.entries = [];
      this.updateTeammateProjection(true);
      return;
    }
    this.reconcileDeviceSelection(AppServices.instance.tasks.confirmedDirectory);
    const devices = AppServices.instance.tasks.deviceList;
    this.reconcileTeammateDevices(devices);
    const next: TaskListEntry[] = [];
    const runningLeads = AppServices.instance.tasks.orcaRunningLeadKeys();
    for (let deviceIndex = 0; deviceIndex < devices.length; deviceIndex++) {
      const device = devices[deviceIndex];
      if (!device.remoteControlEnabled) continue;
      const sessions = AppServices.instance.tasks.getSessions(device.deviceId);
      if (sessions.length === 0) continue;
      const deviceName = this.displayDeviceName(device.deviceId, device.deviceName, devices);
      for (let sessionIndex = 0; sessionIndex < sessions.length; sessionIndex++) {
        const session = sessions[sessionIndex];
        if (session.status === 'deleted') continue;
        const entry = new TaskListEntry();
        entry.key = `${device.deviceId}:${session.id}`;
        entry.deviceId = device.deviceId;
        entry.deviceName = deviceName;
        entry.session = this.offlineInbox.project(device.deviceId, session);
        entry.running = AppServices.instance.tasks.isOrcaLeadRunning(session, device.deviceId, runningLeads);
        next.push(entry);
      }
    }
    const sortMode = this.sortMode;
    if (sortMode !== 'default') {
      next.sort((a: TaskListEntry, b: TaskListEntry) => {
        const result = compareTaskSessionsForList(a.session, b.session, sortMode);
        if (result !== 0) return result;
        return a.key.localeCompare(b.key);
      });
    }
    const scope = JSON.stringify([AppServices.instance.auth.cacheAccountId, this.selectedDeviceId,
      this.inboxMode, this.sortMode, this.searchOpen ? this.searchQuery : '']);
    if (scope !== this.displayOrderScope) this.resetDisplayOrder(scope);
    const byKey = new Map<string, TaskListEntry>();
    for (const entry of next) byKey.set(entry.key, entry);
    this.displayEntryKeys = stableTaskKeys(next.map((entry: TaskListEntry) => entry.key), this.displayEntryKeys);
    const stable: TaskListEntry[] = [];
    for (const key of this.displayEntryKeys) {
      const entry = byKey.get(key);
      if (entry !== undefined) stable.push(entry);
    }
    const snapshot = this.projectionSnapshot(devices, stable);
    const changed = !onlyWhenChanged || this.homeSnapshot === undefined || !snapshot.same(this.homeSnapshot);
    this.homeSnapshot = snapshot;
    if (changed) this.devices = devices;
    this.syncSlowDevices();
    this.syncEarlierTasks();
    if (changed) this.entries = stable;
    this.syncPinOwner();
    this.configureInbox();
    this.updateTeammateProjection(changed);
    this.prefetchPluginIcons(stable, devices);
    if (changed) this.displayProjectKeys = this.projectOrderGroups(stable).map((group: TaskProjectGroup) => group.key);
    this.pruneResidentPanes();
    this.reconcileTaskSearchProjectKeys();
    this.collapseProjectGroupsOnce();
    this.ensureWideSelection();
    // 选中的已删除任务要等 ensureWideSelection 换走选择后才能释放。
    this.pruneResidentPanes();
    this.tryOpenPendingDeepLink();
    // 运行中的任务每隔几秒就推送一次活动；只有搜索条件或范围变化才重搜，
    // 否则结果会被反复清空、重新请求，点结果后的定位也会被挤在请求队列后面。
    if (this.taskSearchActive() && this.taskSearchInputsKey() !== this.lastTaskSearchKey) {
      this.scheduleTaskSearch();
    }
  }

  /**
   * 首次拿到会话数据时让各项目组默认收起；之后的数据刷新不覆盖用户手动展开的状态。
   */
  private collapseProjectGroupsOnce(): void {
    if (this.projectCollapseInitialized) return;
    if (!this.entries.some((entry: TaskListEntry): boolean => this.entryVisibleInList(entry, true))) return;
    this.projectCollapseInitialized = true;
    const keys: string[] = [];
    for (const group of this.projectGroups()) keys.push(group.key);
    keys.push('home:automations', 'home:dialogues');
    this.collapsedProjectKeys = keys.filter((key: string) => this.savedOpenProjectKeys.indexOf(key) < 0);
  }

  /** 释放已删除或刚被归档的常驻任务，判定规则见 residentPaneSurvives。 */
  private pruneResidentPanes(): void {
    const panes = this.residentPanes.filter((pane: ResidentTaskPane): boolean => {
      const sessions = AppServices.instance.tasks.getSessions(pane.deviceId);
      const session = sessions.find((item: RemoteSession): boolean => item.id === pane.sessionId);
      const previous = this.residentSessionStatuses.get(pane.key);
      const selected = pane.deviceId === this.selectedSessionDeviceId && pane.sessionId === this.selectedSessionId;
      const survives = residentPaneSurvives(previous, session?.status, sessions.length, selected);
      if (session !== undefined) this.residentSessionStatuses.set(pane.key, session.status);
      else if (!survives) this.residentSessionStatuses.delete(pane.key);
      return survives;
    });
    if (panes.length !== this.residentPanes.length) this.residentPanes = panes;
  }

  private async restoreLastView(): Promise<void> {
    const app = AppServices.instance;
    const epoch = app.auth.sessionEpoch;
    const generation = this.pageLifecycleGeneration;
    const current = (): boolean => this.pageActive && this.pageLifecycleGeneration === generation
      && app.auth.sessionEpoch === epoch;
    const owner = app.auth.cacheAccountId;
    const prefs = app.taskListPreferences.read();
    const last = prefs.lastViewed.get(owner);
    const group = prefs.lastGroupViewed.get(owner);
    if (!this.startupPending) return;
    try {
      if (app.skipLastViewRestore) {
        app.skipLastViewRestore = false;
        if (last) app.taskListPreferences.rememberView(owner, '', '');
        if (group) app.taskListPreferences.rememberGroupView(owner, '', '');
        return;
      }
      await app.taskListSnapshotReady.catch((): void => {});
      if (!current() || !this.startupPending || this.selectedTaskKey() || this.moduleRequest || this.chatDetailRequest) return;
      if (group) {
        this.restoreOnOnline = undefined;
        const device = group[0];
        const groupId = group[1];
        const hostOnline = (): boolean => app.appInForeground && app.client.getStatus() === 'online'
          && app.tasks.confirmedComputerOnline(device);
        if (device && !hostOnline()) {
          if (app.tasks.directoryRevision > 0 && !app.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === device)) {
            app.taskListPreferences.rememberGroupView(owner, '', '');
            return;
          }
          const visit = this.selectedMessageRevision;
          this.restoreHostedGroupWhenOnline = (): void => {
            const selectedGroup = app.taskListPreferences.read().lastGroupViewed.get(owner);
            if (!current() || app.auth.cacheAccountId !== owner || this.helloTouched ||
              visit !== this.selectedMessageRevision || !this.helloVisible() ||
              selectedGroup?.[0] !== device || selectedGroup[1] !== groupId) {
              this.restoreHostedGroupWhenOnline = undefined;
              return;
            }
            if (!hostOnline()) return;
            this.restoreHostedGroupWhenOnline = undefined;
            uiAnimateState(this.getUIContext(), () => this.showRestoredGroup(device, groupId));
            this.updateKeyboardAvoidance();
          };
          return;
        }
        this.showRestoredGroup(device, groupId);
        return;
      }
      const cached = last ? app.tasks.findSessionById(last[1], last[0]) : undefined;
      const cachedPartner = last && !cached && (this.teammateSessionKeys.has(last[0] + ':' + last[1])
        || app.teammateDisplay()?.read().some((row: TeammateRosterEntry): boolean =>
          row.deviceId === last[0] && row.session.id === last[1]));
      if (last && app.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === last[0] && row.remoteControlEnabled)
        && (cached?.status === 'active' || cachedPartner)) {
        this.setSelectedTask(last[0], last[1], '', undefined, true);
      }
    } finally {
      if (current()) {
        this.startupPending = false;
        this.updateKeyboardAvoidance();
      }
    }
    const restoreOnFirstLoad = this.helloVisible();
    const restoreRevision = this.taskRestoreRevision;
    const visit = this.selectedMessageRevision;
    const reconcile = async (): Promise<void> => {
      this.restoreOnOnline = undefined;
      if (!current() || this.helloTouched || visit !== this.selectedMessageRevision || this.newSessionDraftOpen) return;
      const directoryRevision = app.tasks.directoryRevision;
      await this.refreshTaskList(false);
      if (!last || !current() || visit !== this.selectedMessageRevision || this.newSessionDraftOpen || this.moduleRequest || this.chatDetailRequest) return;
      let reading = false;
      let attempted = '';
      let revision = -1;
      let retried = false;
      const valid = (): boolean => current() && restoreRevision === this.taskRestoreRevision && owner === app.auth.cacheAccountId && !this.helloTouched
        && visit === this.selectedMessageRevision && !this.newSessionDraftOpen && !this.moduleRequest && !this.chatDetailRequest;
      const forget = (): void => {
        this.restoreTaskWhenReady = undefined;
        app.taskListPreferences.rememberView(owner, '', '');
        if (this.passiveRestore) this.setSelectedTask('', '', '');
      };
      const restore = async (): Promise<void> => {
        if (reading) return;
        if (!valid()) {
          this.restoreTaskWhenReady = undefined;
          return;
        }
        const device = app.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === last[0]);
        if (!device && app.tasks.directoryRevision > directoryRevision) {
          forget();
          return;
        }
        if (!device?.remoteControlEnabled) return;
        let session = app.tasks.findSessionById(last[1], last[0]);
        const companion = this.teammateSessionKeys.has(last[0] + ':' + last[1]);
        if (!session && !companion) {
          if (!device.online || app.client.getStatus() !== 'online' || !app.hasDeviceLink(last[0])) {
            attempted = '';
            return;
          }
          const scope = app.client.connectionIdentity(last[0]);
          if (scope === attempted && (retried || app.tasks.completedSessionLoad(last[0]) <= revision)) return;
          retried = scope === attempted;
          attempted = scope;
          revision = app.tasks.completedSessionLoad(last[0]);
          reading = true;
          let missing = false;
          try {
            session = await app.tasks.loadSession(last[0], last[1], '', (): void => { missing = true; });
          } finally {
            reading = false;
          }
          if (!valid()) return;
          if (missing) {
            forget();
            return;
          }
          if (!session) {
            if (scope !== app.client.connectionIdentity(last[0]) || app.tasks.completedSessionLoad(last[0]) > revision) await restore();
            return;
          }
        }
        this.restoreTaskWhenReady = undefined;
        if (session?.status === 'archived' || session?.status === 'deleted') forget();
        else if (restoreOnFirstLoad && this.helloVisible()) this.setSelectedTask(last[0], last[1], '', undefined, true);
      };
      this.restoreTaskWhenReady = restore;
      await restore();
    };
    if (app.client.getStatus() === 'online') await reconcile();
    else if (last) this.restoreOnOnline = reconcile;
  }

  private showRestoredGroup(device: string, groupId: string, restoreDrawer: boolean = true): void {
    const request = new HomeModuleRequest();
    request.kind = 'chat';
    request.deviceId = device;
    request.groupId = device ? groupId : '';
    request.cloudRoomId = device ? '' : groupId;
    request.restoreDrawer = restoreDrawer;
    request.passiveGroupRestore = true;
    request.presentationId = ++this.chatDetailVisit;
    this.chatDetailRequest = request;
    this.selectedGroupKey = JSON.stringify(['group', device, groupId]);
  }

  private confirmRestoredView(): void {
    if (!this.passiveRestore) return;
    this.passiveRestore = false;
    const app = AppServices.instance;
    app.taskListPreferences.rememberView(app.auth.cacheAccountId, this.selectedSessionDeviceId, this.selectedSessionId);
  }

  private ensureWideSelection(): void {
    if (!this.selectedTaskKey()) return;
    if (AppServices.instance.taskAccountTransition.active) return;
    if (this.newSessionDraftOpen || this.moduleRequest || this.chatDetailRequest) return;
    const selected = this.entryForKey(this.selectedTaskKey());
    if (selected && (selected.session.status === 'active' || selected.key === this.searchSelectionKey)) {
      this.linkSelectionKey = '';
      this.rememberSelectedTask();
      return;
    }
    if (this.linkSelectionKey === this.selectedTaskKey()) {
      this.rememberSelectedTask();
      return;
    }
    if (this.routeSelectionKey.length > 0 && this.routeSelectionKey === this.selectedTaskKey()) {
      this.rememberSelectedTask();
      return;
    }
    if (AppServices.instance.client.hasScopedPeer(this.selectedSessionDeviceId)) return;
    if (this.teammateSessionKeys.has(this.selectedTaskKey())) {
      this.rememberSelectedTask();
      return;
    }
    const topic = AppServices.instance.tasks.findSessionById(this.selectedSessionId, this.selectedSessionDeviceId);
    if (topic?.companionRole === 'thread' && topic.status === 'active') {
      this.rememberSelectedTask();
      return;
    }
    if (partnerWorkspaceContains(this.partnerTaskGroups, this.selectedSessionDeviceId, this.selectedSessionId)) {
      this.rememberSelectedTask();
      return;
    }
    if (selected && this.modeSelectionKey === selected.key) return;
    if (!selected && this.passiveRestore) {
      const app = AppServices.instance;
      const last = app.taskListPreferences.read().lastViewed.get(app.auth.cacheAccountId);
      if (last && last[0] === this.selectedSessionDeviceId && last[1] === this.selectedSessionId) return;
    }
    this.setSelectedTask('', '', '');
  }

  private handleAreaChange(_oldArea: Area, newArea: Area): void {
    const widthValue = newArea.width;
    const heightValue = newArea.height;
    const width = typeof widthValue === 'number' ? widthValue : 0;
    const height = typeof heightValue === 'number' ? heightValue : 0;
    if (!Number.isFinite(width) || width <= 0 || !Number.isFinite(height) || height <= 0) return;
    const x = typeof newArea.globalPosition.x === 'number' ? newArea.globalPosition.x : 0;
    const y = typeof newArea.globalPosition.y === 'number' ? newArea.globalPosition.y : 0;
    if (width === this.viewportWidth && height === this.viewportHeight
      && x === this.viewportOriginX && y === this.viewportOriginY) return;
    const wasSplit = this.splitLayoutEnabled();
    this.drawerResizing = false;
    this.viewportWidth = width;
    this.viewportHeight = height;
    this.viewportOriginX = x;
    this.viewportOriginY = y;
    this.refreshSafeWindowMetrics();
    this.handleSplitLayoutChange(wasSplit);
  }

  private handleSplitLayoutChange(wasSplit: boolean): void {
    this.wideLayout = this.paneLayout().windowWide;
    this.ensureWideSelection();
    this.updateKeyboardAvoidance();
  }

  private splitLayoutEnabled(): boolean {
    return this.wideLayout;
  }

  private refreshSafeWindowMetrics(): void {
    if (this.keyboardWindow === null) return;
    try {
      const metrics = readTaskWindowMetrics(this.keyboardWindow, (value: number): number =>
        this.getUIContext().px2vp(value));
      this.windowMetrics = metrics;
      this.traceSideAvoidance();
    } catch (_error) {
      return;
    }
  }

  private paneLayout(): TaskPaneLayout {
    const m = this.windowMetrics;
    const left = this.foregroundLeftInset();
    const origin = this.viewportOriginX + left;
    const width = Math.max(0, this.viewportWidth - left - this.foregroundRightInset());
    const detailOpen = this.selectedTaskKey().length > 0
      && !this.newSessionDraftOpen;
    const expanded = detailOpen && this.moduleRequest === null && this.chatDetailRequest === null ? this.expandedAuxByPane.get(residentTaskPaneKey(
      this.residentAccountEpoch, this.selectedSessionDeviceId, this.selectedSessionId)) : undefined;
    return taskPaneLayout({
      safeWidth: m.windowWidth > 0 ? Math.min(width, m.safeWidth) : width,
      safeHeight: m.safeHeight,
      wasWide: this.wideLayout,
      creaseStart: m.creaseLeft - origin,
      creaseEnd: m.creaseRight - origin,
      horizontalHover: m.horizontalHover,
      aboveCrease: m.creaseTop - m.topInset,
      belowCrease: m.windowHeight - m.bottomInset - m.creaseBottom,
      detailOpen: detailOpen || this.chatDetailRequest !== null || (this.wideLayout && this.moduleRequest !== null),
      auxOpen: expanded !== undefined,
      auxListShown: false,
      auxExpanded: expanded,
      listCollapsed: true,
      listFullscreen: false,
      requestedListWidth: 0,
    });
  }

  private foregroundLeftInset(): number {
    return taskViewportSideInset(this.windowMetrics.windowWidth, this.viewportOriginX, this.viewportWidth,
      this.windowMetrics.leftInset, false);
  }

  private foregroundRightInset(): number {
    return taskViewportSideInset(this.windowMetrics.windowWidth, this.viewportOriginX, this.viewportWidth,
      this.windowMetrics.rightInset, true);
  }

  private traceSideAvoidance(): void {
    if (this.viewportWidth <= 0) return;
    const m = this.windowMetrics;
    const shape = `${m.windowWidth}/${this.viewportOriginX}/${this.viewportWidth}/${m.leftInset}/${m.rightInset}`
      + `/${m.creaseLeft}/${m.creaseRight}/${this.foregroundLeftInset()}/${this.foregroundRightInset()}`;
    if (shape === this.lastSideAvoidance) return;
    this.lastSideAvoidance = shape;
    hilog.debug(0, 'CindyTaskWindow',
      'edge_vp window/rootX/rootWidth/left/right/foldLeft/foldRight/finalLeft/finalRight=%{public}s', shape);
  }

  private foregroundX(): number {
    return this.foregroundLeftInset() + this.paneLayout().offsetX;
  }

  private foregroundWidth(): number {
    return this.paneLayout().foregroundWidth;
  }

  private foldGapWidth(): number {
    return this.paneLayout().gapWidth;
  }

  private horizontalFoldRegionUsable(): boolean {
    return this.paneLayout().horizontalFold;
  }

  private hasForegroundCrease(): boolean {
    return this.windowMetrics.creaseRight > 0 || this.horizontalFoldRegionUsable();
  }

  private foldUsesLowerRegion(): boolean {
    return this.paneLayout().lowerRegion;
  }

  private foregroundY(): number {
    return this.horizontalFoldRegionUsable() && this.foldUsesLowerRegion()
      ? Math.max(0, this.windowMetrics.creaseBottom - this.viewportOriginY) : 0;
  }

  private foregroundHeight(): number {
    const m = this.windowMetrics;
    if (!this.horizontalFoldRegionUsable()) return this.viewportHeight;
    // Without a dedicated upper/lower interaction split, use one uninterrupted region.
    const bottom = this.foldUsesLowerRegion() ? m.windowHeight - m.bottomInset : m.creaseTop;
    return Math.max(0, Math.min(this.viewportHeight - this.foregroundY(),
      bottom - this.viewportOriginY - this.foregroundY()));
  }

  private manualKeyboardAvoidance(): boolean {
    return this.isListSearchInputActive() || this.paneLayout().manualKeyboardAvoidance || this.newSessionDraftOpen || this.helloVisible();
  }

  private updateKeyboardAvoidance(): void {
    if (this.manualKeyboardAvoidance()) {
      this.keyboardAvoidance.hold(this.getUIContext());
      void this.observeKeyboardHeight();
      return;
    }
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
    this.keyboardHeight = 0;
  }

  private async observeKeyboardHeight(): Promise<void> {
    if (this.keyboardHeightListening) return;
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) {
      return;
    }
    try {
      const hostWindow = await window.getLastWindow(hostContext);
      if (!this.pageActive || this.keyboardHeightListening) return;
      this.keyboardWindow = hostWindow;
      hostWindow.on('keyboardHeightChange', this.keyboardHeightListener);
      this.keyboardHeightListening = true;
      try {
        hostWindow.on('avoidAreaChange', this.avoidAreaListener);
        this.avoidAreaListening = true;
      } catch (_error) {
        this.avoidAreaListening = false;
      }
      try {
        hostWindow.on('windowStatusChange', this.windowStatusListener);
        this.windowStatusListening = true;
      } catch (_error) {
        this.windowStatusListening = false;
      }
      try {
        display.on('foldStatusChange', this.foldStatusListener);
        this.foldStatusListening = true;
      } catch (_error) {
        this.foldStatusListening = false;
      }
      const wasSplit = this.splitLayoutEnabled();
      this.refreshSafeWindowMetrics();
      this.handleSplitLayoutChange(wasSplit);
    } catch (_err) {
      // 监听不可用时宁可回退为全页避让，也不能让输入框被键盘遮住。
      if (this.pageActive && (this.manualKeyboardAvoidance())) {
        this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
      }
    }
  }

  private stopKeyboardHeightObservation(): void {
    if (this.keyboardWindow === null) return;
    try {
      if (this.keyboardHeightListening) this.keyboardWindow.off('keyboardHeightChange', this.keyboardHeightListener);
      if (this.avoidAreaListening) this.keyboardWindow.off('avoidAreaChange', this.avoidAreaListener);
      if (this.windowStatusListening) this.keyboardWindow.off('windowStatusChange', this.windowStatusListener);
    } catch (_err) {
      // 页面退出时监听已被系统清理，不影响后续路由恢复默认避让。
    }
    if (this.foldStatusListening) {
      try { display.off('foldStatusChange', this.foldStatusListener); } catch (_error) {}
      this.foldStatusListening = false;
    }
    this.keyboardWindow = null;
    this.keyboardHeightListening = false;
    this.avoidAreaListening = false;
    this.windowStatusListening = false;
  }

  private detailComposerBottomInset(): number {
    return FLOATING_BAR_BOTTOM_MARGIN;
  }

  private detailKeyboardInset(): number {
    return this.isListSearchInputActive() ? 0 : this.splitKeyboardInset();
  }

  private isListSearchInputActive(): boolean {
    return this.listSearchFocused && this.searchOpen && this.listPaneShown()
      && !this.newSessionDraftOpen && this.moduleRequest === null;
  }

  private drawerKeyboardInset(): number {
    return this.isListSearchInputActive() ? this.foregroundKeyboardInset() : 0;
  }

  private splitKeyboardInset(): number {
    return taskDetailKeyboardInset(this.paneLayout(), this.foregroundKeyboardInset());
  }

  private updateKeyboardHeight(windowLocalKeyboardPx: window.Rect, reportedHeightPx: number = 0): void {
    const context = this.getUIContext();
    const keyboardTopVp = context.px2vp(windowLocalKeyboardPx.top);
    const keyboardBottomVp = context.px2vp(windowLocalKeyboardPx.top + windowLocalKeyboardPx.height);
    const keyboardLeftVp = context.px2vp(windowLocalKeyboardPx.left);
    const keyboardRightVp = context.px2vp(windowLocalKeyboardPx.left + windowLocalKeyboardPx.width);
    const metrics = this.windowMetrics;
    if (keyboardBottomVp <= Math.max(0, keyboardTopVp) || keyboardTopVp >= metrics.windowHeight
      || keyboardRightVp <= Math.max(0, keyboardLeftVp) || keyboardLeftVp >= metrics.windowWidth) {
      this.keyboardHeight = 0;
      return;
    }
    const depthVp = metrics.windowHeight - Math.max(0, keyboardTopVp);
    this.keyboardHeight = reportedHeightPx > 0 ? Math.min(context.px2vp(reportedHeightPx), depthVp) : depthVp;
  }

  private foregroundKeyboardInset(): number {
    const foregroundEnd = this.viewportOriginY + this.foregroundY() + this.foregroundHeight();
    return Math.max(0, this.keyboardHeight - Math.max(0, this.windowMetrics.windowHeight - foregroundEnd));
  }

  private newSessionKeyboardInset(): number {
    return this.isListSearchInputActive() ? 0 : this.foregroundKeyboardInset();
  }

  @State private drawerProgress: number = 0;
  private openedByBack: boolean = false;
  private drawerStartX: number = 0;
  @State private drawerResizing: boolean = false;
  @State private drawerResizeWidth: number = 0;
  @State private drawerGripShown: boolean = false;
  private drawerResizeStart: number = 0;

  private listPaneWidth(): number {
    return drawerWidth(this.foregroundWidth(), this.drawerResizing ? this.drawerResizeWidth : this.drawerPreferredWidth);
  }

  private beginDrawerResize(): void {
    this.drawerResizeStart = this.listPaneWidth();
    this.drawerResizeWidth = this.drawerResizeStart;
    this.drawerResizing = true;
  }

  private dragDrawerResize(offset: number, ended: boolean): void {
    if (!this.drawerResizing) return;
    this.drawerResizeWidth = drawerWidth(this.foregroundWidth(),
      Math.round(this.drawerResizeStart + drawerOpeningMotion(offset, this.drawerRight)));
    if (!ended) return;
    if (this.drawerResizeWidth !== this.drawerResizeStart) this.saveDrawerWidth(this.drawerResizeWidth);
    this.drawerResizing = false;
  }

  private cancelDrawerResize(): void {
    this.drawerResizing = false;
    this.drawerGripShown = false;
  }

  private saveDrawerWidth(width: number): void {
    void AppServices.instance.readingAppearance.setDrawerWidth(width).catch((): void => {});
  }

  private listPaneShown(): boolean {
    return this.drawerProgress > 0;
  }

  private setDrawer(open: boolean, byBack: boolean = false): void {
    if (open) this.opening.clear();
    this.openedByBack = open && byBack;
    this.drawerResizing = false;
    this.drawerGripShown = false;
    if (!open && this.listSearchFocused) this.getUIContext().getFocusController().clearFocus();
    uiAnimateState(this.getUIContext(), () => { this.drawerProgress = open ? 1 : 0; });
  }

  private toggleListPane(): void {
    this.setDrawer(!this.listPaneShown());
  }

  private helloVisible(): boolean {
    return !this.startupPending && !this.selectedTaskKey() && !this.newSessionDraftOpen && !this.moduleRequest && !this.chatDetailRequest;
  }

  private selectedTaskKey(): string {
    if (this.selectedSessionDeviceId.length === 0 || this.selectedSessionId.length === 0) return '';
    return `${this.selectedSessionDeviceId}:${this.selectedSessionId}`;
  }

  private rememberSelectedTask(): void {
    if (AppServices.instance.taskAccountTransition.active) return;
    const key = residentTaskPaneKey(this.residentAccountEpoch, this.selectedSessionDeviceId, this.selectedSessionId);
    const last = this.residentPanes[this.residentPanes.length - 1];
    if (last !== undefined && last.key === key && last.messageClientId === this.selectedMessageClientId) return;
    this.residentPanes = rememberResidentTaskPane(this.residentPanes, this.residentAccountEpoch,
      this.selectedSessionDeviceId, this.selectedSessionId, this.selectedMessageClientId);
    const sessions = AppServices.instance.tasks.getSessions(this.selectedSessionDeviceId);
    const session = sessions.find((item: RemoteSession): boolean => item.id === this.selectedSessionId);
    if (session !== undefined) this.residentSessionStatuses.set(key, session.status);
    const kept = new Set<string>(this.residentPanes.map((pane: ResidentTaskPane): string => pane.key));
    this.residentSessionStatuses.forEach((_status: string, identity: string): void => {
      if (!kept.has(identity)) this.residentSessionStatuses.delete(identity);
    });
  }

  private syncResidentAccount(): void {
    const epoch = AppServices.instance.auth.sessionEpoch;
    if (epoch === this.residentAccountEpoch) return;
    this.residentAccountEpoch = epoch;
    this.draftHost.clear();
    this.restoreOnOnline = undefined;
    this.restoreTaskWhenReady = undefined;
    this.restoreHostedGroupWhenOnline = undefined;
    this.helloTouched = false;
    this.startupPending = true;
    this.passiveRestore = false;
    this.searchSelectionKey = '';
    this.taskMenuKey = '';
    this.titleUnsupportedHosts = new Map();
    this.modeSelectionKey = '';
    this.routeSelectionKey = '';
    this.routePresentation = undefined;
    this.moduleRequest = null;
    this.chatDetailRequest = null; this.selectedGroupKey = '';
    this.teammateRoster = [];
    this.updateTeammateProjection(true);
    this.clearRosterTimers();
    if (this.pageActive) this.restoreTeammateView();
    this.residentPanes = [];
    this.expandedAuxByPane.clear();
    this.residentSessionStatuses.clear();
    this.selectedSessionDeviceId = '';
    this.selectedSessionId = '';
    this.selectedMessageClientId = '';
    this.cancelTaskSearch();
    void this.restoreLastView();
    if (AppServices.instance.taskAccountTransition.active) {
      this.selectedDeviceId = '';
      this.taskSearchProjectKeys = [];
      this.taskListReconcileGeneration += 1;
      this.taskListLoadInFlight.clear();
      this.taskListReconcileBackoff.clear();
      this.projectOrderScopeGeneration += 1;
    }
  }

  private setSelectedTask(deviceId: string, sessionId: string, messageClientId: string, visit?: number, passive: boolean = false): void {
    if (AppServices.instance.taskAccountTransition.active) return;
    this.modeSelectionKey = '';
    this.routeSelectionKey = '';
    this.linkSelectionKey = '';
    this.routePresentation = undefined;
    this.moduleRequest = null;
    this.chatDetailRequest = null; this.selectedGroupKey = '';
    const app = AppServices.instance;
    this.startupPending = false;
    this.passiveRestore = passive;
    this.searchSelectionKey = '';
    app.tasks.retainedDetailKey = passive ? deviceId + ':' + sessionId : '';
    if (!passive && sessionId) app.taskListPreferences.rememberView(app.auth.cacheAccountId, deviceId, sessionId);
    this.selectedSessionDeviceId = deviceId;
    this.selectedSessionId = sessionId;
    this.selectedMessageClientId = messageClientId;
    this.selectedMessageRevision = visit ?? nextTaskReadingVisit();
    this.rememberSelectedTask();
  }

  private paneSelected(pane: ResidentTaskPane): boolean {
    return this.moduleRequest === null && this.chatDetailRequest === null && !this.newSessionDraftOpen && pane.deviceId === this.selectedSessionDeviceId
      && pane.sessionId === this.selectedSessionId;
  }

  private entrySelected(entry: TaskListEntry): boolean {
    return this.chatDetailRequest === null && !this.newSessionDraftOpen
      && entry.deviceId === this.selectedSessionDeviceId
      && entry.session.id === this.selectedSessionId;
  }

  private selectSession(entry: TaskListEntry): void {
    this.newSessionDraftOpen = false;
    this.setSelectedTask(entry.deviceId, entry.session.id, '');
  }

  private tryOpenUsageCard(): void {
    const target = AppServices.instance.consumeUsageCardTarget();
    if (target === null) return;
    this.beginTarget();
    this.openUsage(target.formId);
  }

  private usageCardScopeChanged(): void {
    this.updateTeammateProjection();
  }

  @State private quickOpen: boolean = false;
  @State private quickCall: boolean = false;
  @State private quickSettings: QuickSettings = new QuickSettings();
  private quickKey: string = '';

  private async openQuick(request: QuickRequest): Promise<void> {
    const app = AppServices.instance;
    const epoch = app.auth.sessionEpoch;
    this.beginTarget();
    const visit = this.targetVisit;
    const key = 'quick-card-' + JSON.stringify([app.usageCardOwner, request.formId]);
    const json = request.formId ? await app.privateClientStorage.get(key, '') : '';
    if (!this.pageActive || visit !== this.targetVisit || epoch !== app.auth.sessionEpoch || !app.auth.isLoggedIn) return;
    let options = new QuickSettings();
    if (json) {
      try {
        options = JSON.parse(json) as QuickSettings;
      } catch (_) {
        if (request.action !== 'configure') {
          uiToast(this.getUIContext(), $r('app.string.quick_invalid_settings'));
          return;
        }
      }
    }
    const action = request.action === 'open' ? options.destination : request.action;
    if (action === 'configure' || action === 'call') {
      this.cancelDeferredHostedGroupRestore();
      this.quickKey = key; this.quickSettings = options; this.quickCall = action === 'call'; this.quickOpen = true;
      return;
    }
    if (action === 'pending' && !this.entries.some((entry: TaskListEntry): boolean => this.entryVisibleInList(entry))) {
      await this.refreshTaskList(false);
    }
    if (action === 'desktop' && !this.devices.length) await app.loadDevices();
    if (!this.pageActive || visit !== this.targetVisit || epoch !== app.auth.sessionEpoch) return;
    const computer = app.tasks.deviceList.find((row: PresenceSnapshot) => this.deviceCanOpen(row) &&
      (!options.device || row.deviceId === options.device));
    if (action === 'new' || action === 'voice') {
      QuickActions.setVoiceDraft(action === 'voice');
      const device = options.device || computer?.deviceId || '';
      if (this.selectedDeviceId.length > 0 && device.length > 0) this.selectedDeviceId = device;
      if (this.newSessionDraftOpen) {
        this.draftHost.park?.();
        this.newSessionDraftVisit += 1;
      }
      this.openNewSession(device);
    } else if (action === 'desktop') {
      const device = options.device || computer?.deviceId;
      if (device) {
        this.cancelDeferredHostedGroupRestore();
        void router.pushUrl({ url: 'pages/DesktopPage', params: { deviceId: device } });
      }
    } else if (action === 'usage') this.openUsage();
    else if (action === 'automations') {
      const module = new HomeModuleRequest(); module.kind = 'automations'; module.deviceId = this.moduleDevice();
      this.openHomeModule(module);
    } else if (action === 'pending') {
      let best: TaskListEntry | undefined;
      let score = 0;
      for (const entry of this.entries) {
        const session = entry.session;
        if (!this.entryVisibleInList(entry) || session.pendingLocalCreation) continue;
        const activity = app.tasks.getLiveActivity(session.id, entry.deviceId);
        const rank = this.taskRightStatusKind(entry) === 'waiting' ? quickPriority('needs-interaction', false)
          : quickPriority(activity?.phase ?? '', activity?.attention === true);
        if (rank > score || (rank === score && best && Date.parse(session.updatedAt) > Date.parse(best.session.updatedAt))) {
          best = entry; score = rank;
        }
      }
      if (best) {
        const target = this.questionTarget(best);
        this.openTargetTask(target.deviceId, target.session.id, '');
      }
    }
  }

  @Builder
  quickSheet() {
    ForEach([this.quickKey + this.quickCall], () => {
      QuickActionOptions({ settings: this.quickSettings, storageKey: this.quickKey, calling: this.quickCall,
        devices: this.devices.filter((row: PresenceSnapshot) => row.remoteControlEnabled),
        buddies: this.visibleTeammates.filter((row: TeammateRosterEntry) => this.teammateAvatarOnline(row)),
        onDone: (row?: TeammateRosterEntry): void => {
          this.quickOpen = false;
          if (!row || !this.visibleTeammateByKey.has(this.teammateKey(row))) return;
          this.openTeammate(row);
          const target = new VoiceTarget();
          target.deviceId = row.deviceId; target.botId = row.id; target.sessionId = row.session.id; target.title = row.name;
          void AppServices.instance.voiceCall.start(target, this.getUIContext().getHostContext() as common.UIAbilityContext);
        } })
    }, (sheet: string) => sheet)
  }

  private beginTarget(): void {
    const visit = ++this.targetVisit;
    this.quickOpen = false;
    this.cloudHistoryOpen = false;
    this.prSheetOpen = false;
    this.timeSheetOpen = false;
    this.homeOptionsOpen = false;
    this.projectFolderOpen = false;
    this.taskSearchFilterOpen = false;
    this.scopeMenuOpen = false;
    this.sortMenuOpen = false;
    this.taskMenuKey = '';
    this.projectFolderMenuKey = '';
    this.cancelBulkSelection();
    this.setDrawer(false);
    this.draftHost.park?.();
    this.newSessionDraftVisit += 1;
    this.openAfterRest = undefined;
    this.restingPane = this.residentPanes.find((pane: ResidentTaskPane): boolean => this.paneSelected(pane))?.key ?? '';
    if (!this.restingPane) return;
    const context = this.getUIContext();
    context.postFrameCallback(new PaneRestFrame((): void => {
      context.postFrameCallback(new PaneRestFrame((): void => {
        if (visit !== this.targetVisit) return;
        this.restingPane = '';
        this.openAfterRest?.();
      }));
    }));
  }

  private openTargetTask(deviceId: string, sessionId: string, messageClientId: string, linked: boolean = false): void {
    if (this.restingPane === residentTaskPaneKey(this.residentAccountEpoch, deviceId, sessionId)) {
      this.openAfterRest = (): void => this.showTargetTask(deviceId, sessionId, messageClientId, linked);
    } else this.showTargetTask(deviceId, sessionId, messageClientId, linked);
  }

  private showTargetTask(deviceId: string, sessionId: string, messageClientId: string, linked: boolean): void {
    this.newSessionDraftOpen = false;
    this.setSelectedTask(deviceId, sessionId, messageClientId);
    if (linked) this.linkSelectionKey = this.selectedTaskKey();
    if (this.expandedAuxByPane.has(residentTaskPaneKey(this.residentAccountEpoch, deviceId, sessionId))) {
      const presentation = new TaskSplitDetailPresentation();
      presentation.accountEpoch = this.residentAccountEpoch;
      presentation.deviceId = deviceId;
      presentation.sessionId = sessionId;
      this.routePresentation = presentation;
    }
    this.showSelectedTask();
  }

  private tryOpenPendingDeepLink(): void {
    if (!AppServices.instance.taskAccountTransition.active && this.pageActive && AppServices.instance.usageCardOwner) {
      const quick = QuickActions.take();
      if (quick) { void this.openQuick(quick); return; }
    }
    const services = AppServices.instance;
    if (this.pageActive && services.providerShareLinks.takePresentation(services.providerShareOwner)) {
      this.cancelDeferredHostedGroupRestore();
      void router.pushUrl({ url: 'pages/ProviderShareInvitationPage' });
      return;
    }
    if (AppServices.instance.hasGiftUri()) {
      if (this.giftOpening) return;
      this.beginTarget();
      this.cancelDeferredHostedGroupRestore();
      this.giftOpening = true;
      void router.pushUrl({ url: 'pages/GiftCardPage' }).finally((): void => { this.giftOpening = false; });
      return;
    }
    const shared = AppServices.instance.consumeSharedTaskOpen();
    if (shared !== null) {
      this.beginTarget();
      this.openTargetTask(shared.peer, shared.sessionId, '');
      return;
    }
    const invitation = AppServices.instance.consumeModuleInvitation();
    if (invitation !== null) {
      this.beginTarget();
      const request = new HomeModuleRequest(); request.kind = invitation.kind; request.invitation = invitation.invitation;
      request.deviceId = invitation.group?.deviceId ?? this.moduleDevice();
      request.groupId = invitation.group?.groupId ?? '';
      if (request.kind === 'chat') {
        this.openDrawerChats(request);
        if (request.groupId) this.selectGroupDetail(request.deviceId, request.groupId);
      } else { this.newSessionDraftOpen = false; this.openHomeModule(request); }
      return;
    }
    this.tryOpenUsageCard();
    if (AppServices.instance.hasPendingRelayLink()) {
      this.cancelDeferredHostedGroupRestore();
      void router.pushUrl({ url: 'pages/SettingsPage' });
      return;
    }
    if (AppServices.instance.taskAccountTransition.active) return;
    const intent = AppServices.instance.peekPendingDeepLink();
    if (intent === null) return;
    const deviceId = this.linkedDevice(intent);
    if (!deviceId) return;
    AppServices.instance.consumePendingDeepLink();
    if (this.selectedDeviceId.length > 0) this.selectedDeviceId = deviceId;
    this.beginTarget();
    const teammate = this.visibleTeammates.find((row: TeammateRosterEntry): boolean =>
      row.deviceId === deviceId && row.id === intent.botId && row.session.id === intent.sessionId);
    if (teammate) AppServices.instance.tasks.seedTeammateSession(deviceId, teammate.session);
    if (intent.threadRootClientId) this.bindLinkedTopic(deviceId, intent);
    this.openTargetTask(deviceId, intent.sessionId, intent.messageClientId, true);
    if (intent.botId && !intent.threadRootClientId) {
      this.linkedTeammate = intent;
      this.linkedTeammateDevice = deviceId;
      this.scheduleTeammateRead(deviceId);
    }
    this.persistPreferences();
  }

  private linkedDevice(intent: SessionDeepLinkIntent): string {
    const tasks = AppServices.instance.tasks;
    const device = tasks.deviceList.find((row: PresenceSnapshot): boolean => intent.deviceId
      ? row.deviceId === intent.deviceId : tasks.findSessionById(intent.sessionId, row.deviceId) !== undefined);
    if (device || !intent.deviceId) return device?.deviceId ?? '';
    if (intent.directoryRevision < 0) {
      intent.directoryRevision = tasks.directoryRevision;
      if (this.connectionStatus === 'online') void this.refreshTaskList(false);
    } else if (tasks.directoryRevision > intent.directoryRevision) {
      AppServices.instance.consumePendingDeepLink();
      uiToast(this.getUIContext(), $r('app.string.v160_device_missing'));
    }
    return '';
  }

  private bindLinkedTopic(deviceId: string, intent: SessionDeepLinkIntent): void {
    const roster = AppServices.instance.teammateRoster;
    const topic: CompanionTopic = { botId: intent.botId, sessionId: intent.sessionId,
      rootSessionId: intent.threadRootSessionId, rootClientId: intent.threadRootClientId };
    roster.enterTopic(deviceId, topic);
    void roster.verifyTopic(deviceId, topic).catch((error: Error): void => {
      if (['PRECONDITION_FAILED', 'NOT_FOUND'].includes(invokeErrorCode(error))
        && roster.topic(deviceId, topic.sessionId) === topic) roster.leaveTopic(deviceId, topic.sessionId);
    });
  }

  private followLinkedTeammate(deviceId: string): void {
    const link = this.linkedTeammate;
    if (!link || this.linkedTeammateDevice !== deviceId) return;
    this.linkedTeammate = undefined;
    const row = this.visibleTeammates.find((item: TeammateRosterEntry): boolean =>
      item.deviceId === deviceId && item.id === link.botId);
    if (!row || this.selectedTaskKey() !== deviceId + ':' + link.sessionId
      || this.newSessionDraftOpen || this.moduleRequest || this.chatDetailRequest) return;
    if (row.session.id !== link.sessionId) {
      this.openTeammate(row);
      return;
    }
    const services = AppServices.instance;
    services.teammateRoster.expectVisible(row);
    if (services.messages.historySyncedForRead(deviceId, row.session.id)) {
      services.teammateRoster.noteVisible(deviceId, row.session.id);
    }
    this.acknowledgeDone(row);
  }

  private cancelDeferredHostedGroupRestore(): void {
    this.taskRestoreRevision += 1;
    this.restoreTaskWhenReady = undefined;
    this.restoreOnOnline = undefined;
    this.restoreHostedGroupWhenOnline = undefined;
  }

  private openHomeModule(request: HomeModuleRequest): void {
    AppServices.instance.consumePendingDeepLink();
    this.cancelDeferredHostedGroupRestore();
    request.presentationId = ++this.chatDetailVisit;
    this.moduleRequest = request;
  }

  private openUsage(formId: string = ''): void {
    this.cancelDeferredHostedGroupRestore();
    this.draftHost.back?.();
    this.setDrawer(false);
    router.pushUrl({ url: 'pages/SettingsPage', params: { usage: true, formId: formId } });
  }

  private deviceCanOpen(device: PresenceSnapshot): boolean {
    return device.online && device.remoteControlEnabled;
  }

  private openSession(entry: TaskListEntry): void {
    if (this.bulkMode) {
      this.toggleBulkEntry(entry);
      return;
    }
    this.selectSession(this.questionTarget(entry));
    this.showSelectedTask();
  }

  private questionTarget(entry: TaskListEntry): TaskListEntry {
    const target = this.orcaQuestions().workerTargets.get(entry.key);
    return (target ? this.entries.find((row: TaskListEntry): boolean => row.key === target) : undefined) ?? entry;
  }

  private showSelectedTask(): void {
    AppServices.instance.consumePendingDeepLink();
    this.setDrawer(false);
    this.updateKeyboardAvoidance();
  }

  /** 搜索结果先种入摘要，再异步用 sessions:get 对账；这样旧任务也能立即进入详情。 */
  private openTaskSearchResult(result: TaskSearchResult): void {
    let cached: RemoteSession | undefined = undefined;
    const sessions = AppServices.instance.tasks.getSessions(result.deviceId);
    for (let i = 0; i < sessions.length; i++) {
      if (sessions[i].id === result.session.id) {
        cached = sessions[i];
        break;
      }
    }
    if (!taskSearchResultInScope(result.deviceId, cached ?? result.session, this.taskSearchOrigins())) return;
    if (cached === undefined) {
      AppServices.instance.tasks.upsertSession(result.deviceId, result.session);
    }
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].deviceId === result.deviceId && this.deviceCanOpen(this.devices[i])) {
        void AppServices.instance.tasks.loadSession(result.deviceId, result.session.id);
        break;
      }
    }

    const session = cached ?? result.session;
    this.newSessionDraftOpen = false;
    this.setSelectedTask(result.deviceId, session.id, result.contentMessageClientId);
    this.searchSelectionKey = session.status === 'archived' ? this.selectedTaskKey() : '';
    AppServices.instance.tasks.retainedDetailKey = this.selectedTaskKey();
    this.persistPreferences();
    this.showSelectedTask();
  }

  private openSettings(): void {
    this.cancelDeferredHostedGroupRestore();
    this.setDrawer(false);
    router.pushUrl({ url: 'pages/SettingsPage' });
  }

  private moduleDevice(): string {
    if (this.selectedDeviceId) return this.selectedDeviceId;
    const available = this.devices.filter((device: PresenceSnapshot): boolean => this.deviceCanOpen(device));
    return available.length === 1 ? available[0].deviceId : '';
  }

  private openSharedManagement(): void {
    const request = new HomeModuleRequest();
    request.kind = 'shared';
    this.newSessionDraftOpen = false;
    this.setDrawer(false);
    this.openHomeModule(request);
  }

  @Builder
  projectFolderMenu(group: TaskProjectGroup) {
    Menu() {
      if (AppServices.instance.canReadWorkdir(group.deviceId, group.workingDir)) {
        MenuItem({ content: '浏览文件夹' }).onClick((): void => {
          this.projectFolderMenuKey = '';
          this.projectFolderDevice = group.deviceId;
          this.projectFolderRoot = group.workingDir;
          this.cancelDeferredHostedGroupRestore();
          this.projectFolderOpen = true;
        })
      }
      if (group.workingDir && !group.entries[0]?.session.remoteHostId && !group.workingDir.startsWith('remote:')) {
        MenuItem({ content: this.taskSearchStatusFilter === 'archived' ? $r('app.string.v160_action_restore') : $r('app.string.v160_action_archive') })
          .enabled(!this.sessionActionBusy).onClick((): void => {
            this.projectFolderMenuKey = ''; this.sessionActionBusy = true;
            void changeProjectArchive(this.getUIContext(), group.deviceId, group.workingDir,
              this.taskSearchStatusFilter === 'archived', (): boolean => this.pageActive)
              .finally((): void => { this.sessionActionBusy = false; });
          })
      }
      MenuItem({ content: '项目设置' }).onClick((): void => {
        this.projectFolderMenuKey = '';
        this.openProjectSettings(group);
      })
    }
  }

  @Builder
  projectFolderSheet(scroll: PaneSheetScrollConnection) {
    Column() {
      WorkdirBrowser({
        device: this.projectFolderDevice,
        workdir: this.projectFolderRoot,
        registerBack: (handler): void => { this.projectFolderBack = handler; },
        paneGlass: true, onSheet: true, sheetScroll: scroll,
        close: (): void => { this.projectFolderOpen = false; },
      })
    }
    .width('100%').height('100%')
    .customProperty(UI_GLASS_SCOPE, true)
  }

  private openProjectSettings(group: TaskProjectGroup): void {
    const request = new HomeModuleRequest();
    request.restoreProject = this.taskSearchStatusFilter === 'archived';
    request.kind = 'project'; request.deviceId = group.deviceId; request.title = group.title;
    const remoteHost = group.entries[0]?.session.remoteHostId ?? '';
    request.projectKey = remoteHost
      ? 'remote:' + encodeURIComponent(remoteHost) + ':' + group.workingDir : 'local:' + group.workingDir;
    this.newSessionDraftOpen = false; this.setDrawer(false); this.openHomeModule(request);
  }

  // 列表顶部不再放文字按钮行（对齐 Mobile 首页）：
  // - 新建项目：新建任务页项目选择器末尾（NewSessionPage → openProjectCreateFromDraft）；
  // - 群聊：「伙伴」标题行的「+」；共享任务：任务范围菜单中的独立入口。

  /** 新建任务页项目选择器的「新建项目」：在草稿上方打开现有新建项目面板，草稿文字和附件保持不变。 */
  private openProjectCreateFromDraft(deviceId: string): void {
    if (deviceId.length === 0) return;
    const request = new HomeModuleRequest();
    request.kind = 'project';
    request.deviceId = deviceId;
    request.create = true;
    this.setDrawer(false);
    this.openHomeModule(request);
  }

  /** 「+ → 新建群聊」选定电脑后，直接进入该电脑的现有新建群聊流程（ChatHomePanel create）。 */
  private openGroupCreate(deviceId: string): void {
    const request = new HomeModuleRequest();
    request.kind = 'chat';
    request.deviceId = deviceId;
    request.createToken = ++this.groupCreateToken;
    this.openDrawerChats(request);
  }

  /** 「+ → 加入群聊」：链接交给现有邀请预览（ChatInvitePanel），是否加入仍由用户在预览里确认。 */
  private openGroupInvitation(link: string): void {
    const request = new HomeModuleRequest();
    request.kind = 'chat';
    request.invitation = link;
    request.deviceId = this.moduleDevice();
    this.openDrawerChats(request);
  }

  /** 新建群聊可选的电脑：与 Mobile groupTargets 一致，只列在线且可控制的电脑，不受首页电脑筛选限制。 */
  private companionGroupHosts(): CompanionHostOption[] {
    return this.devices
      .filter((device: PresenceSnapshot): boolean => this.deviceCanOpen(device))
      .map((device: PresenceSnapshot): CompanionHostOption => {
        const option = new CompanionHostOption();
        option.deviceId = device.deviceId;
        option.name = this.displayDeviceName(device.deviceId, device.deviceName);
        return option;
      });
  }

  private openNewSession(deviceId: string = this.selectedDeviceId): void {
    AppServices.instance.consumePendingDeepLink();
    this.cancelDeferredHostedGroupRestore();
    this.setDrawer(false);
    this.moduleRequest = null;
    this.chatDetailRequest = null; this.selectedGroupKey = '';
    if (this.helloVisible()) this.draftHost.park?.();
    this.newSessionDraftDeviceId = deviceId;
    this.startupPending = false;
    this.newSessionDraftOpen = true;
    this.updateKeyboardAvoidance();
  }

  /** 菜单开合统一走轻量可见性动效，保证浮层进退场完整播放。 */
  private animateMenu(apply: () => void): void {
    uiAnimateFastState(this.getUIContext(), apply);
  }

  // 系统菜单（bindMenu）自带出入场动效：开关状态直接赋值，不再包 animateTo，避免与系统动效叠加。
  private openDeviceScopeMenu(): void {
    uiOverlayTrace('scope-menu', 'open');
    this.sortMenuOpen = false;
    this.scopeMenuOpen = true;
  }

  private closeScopeMenu(): void {
    this.scopeMenuOpen = false;
  }

  private openSortMenu(): void {
    if (!this.sortMenuOpen) operationHaptic('commit');
    uiOverlayTrace('sort-menu', 'open');
    this.scopeMenuOpen = false;
    this.sortMenuOpen = true;
  }

  private closeSortMenu(): void {
    this.sortMenuOpen = false;
  }

  private selectSortMode(mode: TaskListSortMode): void {
    this.sortMenuOpen = false;
    this.animateMenu(() => {
      this.sortMode = mode;
    });
    this.resetDisplayOrder();
    this.refreshProjection();
    this.persistPreferences();
  }

  private hostProjectOrderSnapshot(): TaskProjectOrderSnapshot | undefined {
    if (this.selectedDeviceId.length === 0 || !this.projectOrderHostLoaded) return undefined;
    return AppServices.instance.taskProjectOrder.snapshot(this.selectedDeviceId);
  }

  /** 没有 owner stamp 的旧主机只能作为本机排序的旁路数据，不能被写入。 */
  private isUsableHostProjectOrder(snapshot: TaskProjectOrderSnapshot | undefined): boolean {
    return snapshot !== undefined && snapshot.available && snapshot.ownerStamp !== undefined;
  }

  private displayedProjectOrderMode(): TaskProjectOrderMode {
    if (this.projectOrderPendingMode === 'custom') return 'custom';
    if (this.projectOrderPendingMode === 'activity') return 'activity';
    const snapshot = this.hostProjectOrderSnapshot();
    if (this.isUsableHostProjectOrder(snapshot)) {
      return snapshot?.authoritative && snapshot.projectOrder === 'custom' ? 'custom' : 'activity';
    }
    return this.projectOrderMode;
  }

  /** 顺序包含当前筛选范围之外的键，拖动可见项目时会把它们留在原有槽位。 */
  private displayedProjectOrderKeys(): string[] {
    if (this.projectOrderPendingKeys.length > 0) return this.projectOrderPendingKeys.slice();
    const snapshot = this.hostProjectOrderSnapshot();
    if (this.isUsableHostProjectOrder(snapshot)
      && snapshot?.authoritative && snapshot.projectOrder === 'custom') {
      return AppServices.instance.taskProjectOrder.controllerKeys(this.selectedDeviceId);
    }
    if (this.isUsableHostProjectOrder(snapshot)) {
      // 按最近活动时列表不消费手动序，但切换模式仍要把主机已有隐藏键原样带回。
      return AppServices.instance.taskProjectOrder.controllerKeys(this.selectedDeviceId);
    }
    return this.projectManualOrder.slice();
  }

  private projectOrderVisibleKeys(groups: TaskProjectGroup[] = this.projectGroups()): string[] {
    const keys: string[] = [];
    for (let i = 0; i < groups.length; i++) keys.push(groups[i].key);
    return keys;
  }

  private projectOrderGroups(entries: TaskListEntry[]): TaskProjectGroup[] {
    const workers = this.orcaQuestions().visibleWorkers;
    return this.projectGroupsFrom(entries.filter((entry: TaskListEntry): boolean => this.entryVisibleInList(entry, true, workers)));
  }

  private projectOrderProjects(): TaskProjectOrderProject[] {
    const groups = this.projectOrderGroups(this.deviceScopedEntries());
    const projects: TaskProjectOrderProject[] = [];
    for (let i = 0; i < groups.length; i++) {
      const project = new TaskProjectOrderProject();
      project.key = groups[i].key;
      project.deviceId = groups[i].deviceId;
      project.workingDir = groups[i].workingDir;
      projects.push(project);
    }
    return projects;
  }

  private async refreshProjectOrderForScope(): Promise<void> {
    const generation = ++this.projectOrderScopeGeneration;
    const deviceId = this.selectedDeviceId;
    this.projectOrderPendingMode = '';
    this.projectOrderPendingKeys = [];
    this.projectOrderSyncing = false;
    if (deviceId.length === 0) {
      this.projectOrderHostLoaded = true;
      this.projectOrderHostAvailable = true;
      this.refreshProjection();
      return;
    }

    const cached = AppServices.instance.taskProjectOrder.snapshot(deviceId);
    this.projectOrderHostLoaded = cached !== undefined;
    this.projectOrderHostAvailable = this.isUsableHostProjectOrder(cached);
    this.refreshProjection();
    const result = await AppServices.instance.taskProjectOrder.fetch(deviceId);
    if (!this.pageActive || generation !== this.projectOrderScopeGeneration
      || deviceId !== this.selectedDeviceId) return;
    const snapshot = result.snapshot
      ?? AppServices.instance.taskProjectOrder.snapshot(deviceId);
    this.projectOrderHostLoaded = snapshot !== undefined;
    this.projectOrderHostAvailable = this.isUsableHostProjectOrder(snapshot);
    this.projectOrderSyncing = false;
    this.refreshProjection();
  }

  private async applyProjectOrderToHost(
    mode: TaskProjectOrderMode,
    order: string[],
  ): Promise<void> {
    const deviceId = this.selectedDeviceId;
    const generation = this.projectOrderScopeGeneration;
    this.projectOrderSyncing = true;
    const result = await AppServices.instance.taskProjectOrder.apply(
      deviceId,
      order,
      this.projectOrderProjects(),
      mode,
    );
    if (!this.pageActive || generation !== this.projectOrderScopeGeneration
      || deviceId !== this.selectedDeviceId) return;
    this.projectOrderSyncing = false;
    this.projectOrderPendingMode = '';
    this.projectOrderPendingKeys = [];
    if (result.kind === 'ok') {
      const snapshot = result.snapshot
        ?? AppServices.instance.taskProjectOrder.snapshot(deviceId);
      this.projectOrderHostLoaded = snapshot !== undefined;
      this.projectOrderHostAvailable = this.isUsableHostProjectOrder(snapshot);
      if (!this.projectOrderHostAvailable) {
        this.projectOrderMode = mode;
        if (mode === 'custom') this.projectManualOrder = order.slice();
        this.persistPreferences();
      }
      this.refreshProjection();
      return;
    }
    if (result.kind === 'unavailable') {
      // 老 Desktop 没有该 channel 时静默转为查看端本机账本，保留用户刚完成的排序。
      this.projectOrderHostLoaded = true;
      this.projectOrderHostAvailable = false;
      this.projectOrderMode = mode;
      if (mode === 'custom') this.projectManualOrder = order.slice();
      this.persistPreferences();
      this.refreshProjection();
      return;
    }
    uiToast(this.getUIContext(), this.v12String('v12_project_order_sync_failed'));
    this.refreshProjection();
  }

  private selectProjectOrderMode(mode: TaskProjectOrderMode): void {
    this.closeSortMenu();
    const visibleKeys = this.projectOrderVisibleKeys();
    if (visibleKeys.length === 0) return;
    const currentOrder = reconcileTaskProjectOrder(
      this.displayedProjectOrderKeys(),
      visibleKeys,
    );
    if (this.isUsableHostProjectOrder(this.hostProjectOrderSnapshot())) {
      this.projectOrderPendingMode = mode;
      this.projectOrderPendingKeys = mode === 'custom' ? currentOrder.slice() : [];
      void this.applyProjectOrderToHost(mode, currentOrder);
      return;
    }
    this.projectOrderMode = mode;
    if (mode === 'custom') this.projectManualOrder = currentOrder;
    this.projectOrderPendingMode = '';
    this.projectOrderPendingKeys = [];
    this.refreshProjection();
    this.persistPreferences();
  }

  private handleProjectOrderTouch(group: TaskProjectGroup, event: TouchEvent): void {
    if (this.displayedProjectOrderMode() !== 'custom' || this.projectOrderSyncing) return;
    if (event.type === TouchType.Cancel) {
      this.projectOrderDraggingKey = '';
      this.projectDragStartIndex = -1;
      this.projectDragMoved = false;
      this.projectOrderPendingKeys = [];
      return;
    }
    if (event.changedTouches.length === 0) return;
    const point = event.changedTouches[0];
    if (event.type === TouchType.Down) {
      const groups = this.projectGroups();
      const index = groups.findIndex((value: TaskProjectGroup) => value.key === group.key);
      if (index < 0) return;
      operationHaptic('selection');
      this.projectDragStartY = point.displayY;
      this.projectDragStartIndex = index;
      this.projectDragStartOrder = reconcileTaskProjectOrder(
        this.displayedProjectOrderKeys(),
        this.projectOrderVisibleKeys(groups),
      );
      this.projectDragMoved = false;
      this.projectOrderDraggingKey = group.key;
      return;
    }
    if (this.projectDragStartIndex < 0) return;
    if (event.type === TouchType.Move) {
      const deltaY = point.displayY - this.projectDragStartY;
      if (!this.projectDragMoved && Math.abs(deltaY) < 8) return;
      this.projectDragMoved = true;
      const groups = this.projectGroups();
      const visibleKeys = this.projectOrderVisibleKeys(groups);
      const targetIndex = Math.max(0, Math.min(
        visibleKeys.length - 1,
        this.projectDragStartIndex + Math.round(deltaY / 52),
      ));
      const next = reorderVisibleTaskProjectOrder(
        this.projectDragStartOrder,
        visibleKeys,
        group.key,
        targetIndex,
      );
      // 触摸已经越过点击阈值，但目标索引可能又回到原位；此时保留原顺序，
      // 不能让松手路径把空数组提交给 Desktop。
      this.projectOrderPendingKeys = next ?? this.projectDragStartOrder.slice();
      return;
    }
    if (event.type === TouchType.Up) {
      const moved = this.projectDragMoved;
      const order = this.projectOrderPendingKeys.length > 0
        ? this.projectOrderPendingKeys.slice() : this.projectDragStartOrder.slice();
      this.projectOrderDraggingKey = '';
      this.projectDragStartIndex = -1;
      this.projectDragMoved = false;
      if (!moved) {
        this.projectOrderPendingKeys = [];
        return;
      }
      this.projectOrderSuppressClick = true;
      if (order.length === 0) {
        this.projectOrderPendingKeys = [];
        return;
      }
      if (this.isUsableHostProjectOrder(this.hostProjectOrderSnapshot())) {
        this.projectOrderPendingMode = 'custom';
        void this.applyProjectOrderToHost('custom', order);
      } else {
        this.projectOrderMode = 'custom';
        this.projectManualOrder = order;
        this.projectOrderPendingKeys = [];
        this.refreshProjection();
        this.persistPreferences();
      }
    }
  }

  private selectDevice(deviceId: string): void {
    this.modeSelectionKey = '';
    this.routeSelectionKey = '';
    this.animateMenu(() => {
      this.legacyDeviceId = '';
      this.selectedDeviceId = deviceId;

      this.reconcileTaskSearchProjectKeys();
    });
    this.scopeMenuOpen = false;
    void this.refreshProjectOrderForScope();
    this.ensureWideSelection();
    if (this.taskSearchActive()) this.scheduleTaskSearch();
    this.persistPreferences();
  }

  private selectedDeviceLabel(): string {
    if (this.selectedDeviceId.length === 0) return this.v12String('usage_all_devices');
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].deviceId === this.selectedDeviceId) {
        return this.displayDeviceName(this.devices[i].deviceId, this.devices[i].deviceName);
      }
    }
    const resolved = AppServices.instance.tasks.getDeviceName(this.selectedDeviceId);
    return this.displayDeviceName(this.selectedDeviceId, resolved || this.selectedDeviceNameHint);
  }

  private displayDeviceName(deviceId: string, name: string, devices: PresenceSnapshot[] = this.devices): string {
    const names = new Map<string, string>();
    for (const device of devices) names.set(device.deviceId, device.deviceName);
    return deviceDisplayName(deviceId, name, this.v12String('v134_unnamed_computer'), names);
  }

  private homeLists(): HomeLists {
    const inputs: Object[] = [this.entries, this.selectedDeviceId, this.partnerClaimedTasks, this.searchQuery, this.inboxMode,
      this.taskFilters, this.inboxFilters, this.now, this.visibleTeammates, this.partnerIdentifiedTasks, this.groupTasks,
      this.teammateSessionKeys, this.pinOrder, this.pinnedSort, this.sortMode, this.displayProjectKeys, this.projectBadgeRevision];
    if (!this.homeListCache.matches(inputs)) this.homeListCache = new HomeLists(inputs);
    return this.homeListCache;
  }

  private deviceScopedEntries(): TaskListEntry[] {
    const lists = this.homeLists();
    if (lists.device === undefined) {
      const claimed = this.partnerClaimedTasks;
      lists.device = taskEntriesForDeviceScope(this.entries, this.selectedDeviceId).filter((entry: TaskListEntry): boolean =>
        !claimed.has(entry.key));
    }
    return lists.device;
  }

  private scopedEntries(): TaskListEntry[] {
    const lists = this.homeLists();
    if (lists.scoped === undefined) lists.scoped = this.filterVisibleEntries(this.deviceScopedEntries());
    return lists.scoped;
  }

  private filterVisibleEntries(source: TaskListEntry[]): TaskListEntry[] {
    const out: TaskListEntry[] = [];
    const workers = this.orcaQuestions().visibleWorkers;
    const query = this.searchQuery.trim().toLowerCase();
    for (let i = 0; i < source.length; i++) {
      const entry = source[i];
      if (!this.entryVisibleInList(entry, false, workers) || !this.entryMatchesSearch(entry, query)) continue;
      out.push(entry);
    }
    return out;
  }

  private syncEarlierTasks(): void {
    const rows: EarlierTasksRow[] = [];
    for (const device of this.devices) {
      const state = AppServices.instance.tasks.earlierSessionsState(device.deviceId);
      if (state !== undefined && this.deviceCanOpen(device)) rows.push({ deviceId: device.deviceId, state: state });
    }
    if (JSON.stringify(rows) !== JSON.stringify(this.earlierTasks)) this.earlierTasks = rows;
  }

  private earlierTaskRows(deviceId: string): EarlierTasksRow[] {
    if (this.connectionStatus !== 'online' || this.networkUnavailable) return [];
    return this.earlierTasks.filter((row: EarlierTasksRow): boolean => !deviceId || row.deviceId === deviceId);
  }

  private loadEarlierTasks(deviceId: string, project?: TaskProjectGroup): void {
    const projectKey = project ? taskProjectOrderKey(deviceId, project.workingDir) : '';
    void AppServices.instance.tasks.loadEarlierSessions(deviceId, (session: RemoteSession): boolean =>
      taskVisibleInTaskList(session, false)
        && (!projectKey || taskProjectOrderKey(deviceId, sessionProjectDirectory(session)) === projectKey));
  }

  private entryVisibleInList(entry: TaskListEntry, includeArchived: boolean = false,
    workers: Set<string> = this.orcaQuestions().visibleWorkers): boolean {
    return taskVisibleInTaskList(entry.session, includeArchived, workers.has(entry.key));
  }

  private orcaQuestions(): OrcaQuestionProjection {
    const filters = this.currentHomeFilters();
    const entries = this.entries, groupTasks = this.groupTasks, selectedDevice = this.selectedDeviceId, now = this.now;
    if (this.orcaProjectionEntries === entries && this.orcaProjectionFilters === filters
      && this.orcaProjectionPartners === this.partnerIdentifiedTasks && this.orcaProjectionGroups === groupTasks
      && this.orcaProjectionTeammates === this.visibleTeammates
      && this.orcaProjectionDevice === selectedDevice && this.orcaProjectionTime === now) return this.orcaProjection;
    const inbox = this.showInbox(), facts = this.homeFilterFacts(false);
    const app = AppServices.instance;
    const rows: OrcaQuestionRow[] = [];
    const leads = new Map<string, TaskListEntry>();
    const offline = new Set<string>();
    for (const device of this.devices) {
      if (!device.online) offline.add(device.deviceId);
    }
    for (const entry of entries) {
      if (entry.session.status !== 'active' || (!entry.session.orcaRole && isTaskListSession(entry.session))) continue;
      const row = new OrcaQuestionRow();
      row.key = entry.key;
      row.deviceId = entry.deviceId;
      row.session = entry.session;
      const activity = app.tasks.getLiveActivity(entry.session.id, entry.deviceId);
      row.phase = activity?.phase ?? '';
      row.interactionKind = activity?.interactionKind ?? '';
      row.errorAttention = activity?.attention === true
        && (!activity.errorAttention || activity.errorAttention.expiresAt > Math.max(now, Date.now()));
      row.pendingKnown = app.interactions.hasKnownPending(entry.session.id, entry.deviceId);
      row.pendingKinds = app.interactions.getPending(entry.session.id, entry.deviceId)
        .map((item: PendingInteraction): string => item.kind);
      rows.push(row);
      if (entry.session.orcaRole === 'lead') leads.set(entry.key, entry);
    }
    this.orcaProjection = projectOrcaQuestions(rows, (key: string): boolean => {
      const entry = leads.get(key);
      return entry !== undefined && !offline.has(entry.deviceId) && !offline.has(entry.session.canonicalDeviceId)
        && (!selectedDevice || selectedDevice === entry.deviceId)
        && !this.partnerIdentifiedTasks.has(key) && !this.isTeammateConversation(entry)
        && ((!inbox && !!entry.session.pinnedAt) || this.matchesHome(entry, filters, facts));
    });
    this.orcaProjectionEntries = entries;
    this.orcaProjectionFilters = filters;
    this.orcaProjectionPartners = this.partnerIdentifiedTasks;
    this.orcaProjectionGroups = groupTasks;
    this.orcaProjectionTeammates = this.visibleTeammates;
    this.orcaProjectionDevice = selectedDevice;
    this.orcaProjectionTime = now;
    return this.orcaProjection;
  }

  private entryMatchesSearch(entry: TaskListEntry, query: string): boolean {
    if (query.length === 0) return true;
    const session = entry.session;
    const haystack = [
      taskDisplayTitle(session),
      session.workingDir,
      session.worktreePath,
      session.model,
      session.agentKind,
      session.status,
      session.source,
      session.preview,
      entry.deviceName,
    ].join('\n').toLowerCase();
    return haystack.indexOf(query) >= 0;
  }

  private taskSearchActive(): boolean {
    return this.searchQuery.trim().length > 0;
  }

  private taskSearchResultsForCategory(category: TaskListCategory): TaskSearchResult[] {
    const out: TaskSearchResult[] = [];
    const origins = this.taskSearchOrigins();
    for (let i = 0; i < this.taskSearchResults.length; i++) {
      const result = this.taskSearchResults[i];
      const latest = this.entries.find((item: TaskListEntry): boolean =>
        item.deviceId === result.deviceId && item.session.id === result.session.id);
      if (!taskSearchResultInScope(result.deviceId, latest?.session ?? result.session, origins)) continue;
      if (!isSearchableTaskSession(latest?.session ?? result.session, this.taskSearchStatusFilter)) continue;
      if (latest && this.taskSearchStatusFilter !== 'all' && latest.session.status !== this.taskSearchStatusFilter) continue;
      const entry = new TaskListEntry();
      entry.session = latest?.session ?? result.session;
      entry.deviceId = result.deviceId;
      entry.key = result.deviceId + ':' + result.session.id;
      const inbox = category === 'projects' && this.inboxMode;
      if (inbox && this.isTeammateConversation(entry)) continue;
      if (partnerWorkspaceContains(this.partnerTaskGroups, entry.deviceId, entry.session.id)
        || this.matchesHome(entry, inbox ? this.inboxFilters : this.taskFilters)) out.push(result);
    }
    return out;
  }

  private taskSearchProjects(): TaskSearchProjectOption[] {
    const out: TaskSearchProjectOption[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const device = this.devices[i];
      if (!device.remoteControlEnabled) continue;
      if (this.selectedDeviceId.length > 0 && device.deviceId !== this.selectedDeviceId) continue;
      const projects = listTaskSearchProjects(
        device.deviceId,
        this.displayDeviceName(device.deviceId, device.deviceName),
        AppServices.instance.tasks.getSessions(device.deviceId),
      );
      for (let projectIndex = 0; projectIndex < projects.length; projectIndex++) {
        const alias = this.projectAlias(device.deviceId, projects[projectIndex].workingDir);
        if (alias.length > 0) projects[projectIndex].title = alias;
        out.push(projects[projectIndex]);
      }
    }
    return out;
  }

  private reconcileTaskSearchProjectKeys(): void {
    if (this.taskSearchProjectKeys.length === 0) return;
    const projects = this.taskSearchProjects();
    const visibleKeys: string[] = [];
    for (let i = 0; i < projects.length; i++) visibleKeys.push(projects[i].key);
    const next = this.taskSearchProjectKeys.filter((key: string) => visibleKeys.indexOf(key) >= 0);
    if (next.length !== this.taskSearchProjectKeys.length) this.taskSearchProjectKeys = next;
  }

  private taskSearchOrigins(): TaskSearchOrigin[] {
    const projects = this.taskSearchProjectKeys.length > 0 ? this.taskSearchProjects() : [];
    const dirsByDevice: Map<string, string[]> = new Map();
    for (let i = 0; i < projects.length; i++) {
      const project = projects[i];
      if (this.taskSearchProjectKeys.indexOf(project.key) < 0) continue;
      const dirs = dirsByDevice.get(project.deviceId) ?? [];
      const remoteWorkingDirs = project.remoteWorkingDirs.length > 0
        ? project.remoteWorkingDirs : [project.workingDir];
      for (let dirIndex = 0; dirIndex < remoteWorkingDirs.length; dirIndex++) {
        const remoteWorkingDir = remoteWorkingDirs[dirIndex];
        if (remoteWorkingDir.length > 0 && dirs.indexOf(remoteWorkingDir) < 0) dirs.push(remoteWorkingDir);
      }
      dirsByDevice.set(project.deviceId, dirs);
    }
    const out: TaskSearchOrigin[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const device = this.devices[i];
      if (!device.remoteControlEnabled) continue;
      if (this.selectedDeviceId.length > 0 && device.deviceId !== this.selectedDeviceId) continue;
      if (this.taskSearchProjectKeys.length > 0 && !dirsByDevice.has(device.deviceId)) continue;
      const origin = new TaskSearchOrigin();
      origin.deviceId = device.deviceId;
      origin.deviceName = this.displayDeviceName(device.deviceId, device.deviceName);
      origin.reachable = this.deviceCanOpen(device);
      const dirs = dirsByDevice.get(device.deviceId);
      origin.workingDirs = dirs === undefined ? null : dirs.slice();
      out.push(origin);
    }
    return out;
  }

  private taskSearchRequest(): TaskSearchRequest {
    const request = new TaskSearchRequest();
    request.query = this.searchQuery.trim();
    request.sortBy = this.taskSearchSortBy;
    const filters = new TaskSearchFilters();
    filters.status = this.taskSearchStatusFilter;
    filters.agentKind = this.taskSearchAgentFilter;
    filters.lastActivity = this.taskSearchLastActivityFilter;
    request.filters = filters;
    return request;
  }

  /** 决定搜索结果的全部输入：关键词、排序与筛选、设备范围与项目范围。 */
  private taskSearchInputsKey(): string {
    const origins = this.taskSearchOrigins().map((origin: TaskSearchOrigin): string => JSON.stringify([
      origin.deviceId, origin.deviceName, origin.reachable,
      origin.workingDirs === null ? null : origin.workingDirs.slice().sort(),
    ])).sort();
    return JSON.stringify([this.taskSearchRequest(), origins]);
  }

  private scheduleTaskSearch(): void {
    this.lastTaskSearchKey = this.taskSearchInputsKey();
    this.taskSearchGeneration += 1;
    const generation = this.taskSearchGeneration;
    if (this.taskSearchTimer >= 0) {
      clearTimeout(this.taskSearchTimer);
      this.taskSearchTimer = -1;
    }
    const query = this.searchQuery.trim();
    this.taskSearchResults = retainTaskSearchResults(query, this.taskSearchResults);
    if (query.length === 0) {
      this.taskSearchStatus = 'idle';
      this.taskSearchUsedCacheFallback = false;
      this.ensureWideSelection();
      return;
    }
    this.taskSearchStatus = 'searching';
    this.taskSearchUsedCacheFallback = false;
    this.taskSearchTimer = setTimeout(() => {
      this.taskSearchTimer = -1;
      void this.runTaskSearch(generation, query);
    }, TASK_SEARCH_DEBOUNCE_MS);
  }

  private async runTaskSearch(generation: number, query: string): Promise<void> {
    const request = this.taskSearchRequest();
    const origins = this.taskSearchOrigins();
    try {
      const page = await AppServices.instance.taskSearch.search(origins, request);
      if (!this.pageActive || generation !== this.taskSearchGeneration
        || query !== this.searchQuery.trim()) return;
      this.taskSearchResults = page.results.slice();
      this.taskSearchUsedCacheFallback = page.usedCacheFallback;
      this.taskSearchStatus = 'ready';
      this.ensureWideSelection();
    } catch (_error) {
      if (!this.pageActive || generation !== this.taskSearchGeneration
        || query !== this.searchQuery.trim()) return;
      this.taskSearchResults = [];
      this.taskSearchUsedCacheFallback = true;
      this.taskSearchStatus = 'ready';
      this.ensureWideSelection();
    }
  }

  private cancelTaskSearch(): void {
    this.lastTaskSearchKey = '';
    this.taskSearchGeneration += 1;
    if (this.taskSearchTimer >= 0) {
      clearTimeout(this.taskSearchTimer);
      this.taskSearchTimer = -1;
    }
    this.taskSearchStatus = 'idle';
    this.taskSearchResults = [];
    this.taskSearchUsedCacheFallback = false;
    this.taskSearchFilterOpen = false;
  }

  private taskSearchCoverageLabel(): string {
    if (!this.taskSearchUsedCacheFallback) return '';
    return this.v12String('v12_cached_search_only');
  }

  private v12String(name: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private taskSearchFilterCount(): number {
    return taskSearchActiveFilterCount(this.taskSearchFilters(), this.taskSearchProjectKeys);
  }

  private taskSearchFilters(): TaskSearchFilters {
    const filters = new TaskSearchFilters();
    filters.status = this.taskSearchStatusFilter;
    filters.agentKind = this.taskSearchAgentFilter;
    filters.lastActivity = this.taskSearchLastActivityFilter;
    return filters;
  }

  private openTaskSearchFilter(): void {
    uiOverlayTrace('search-filter', 'open');
    this.scopeMenuOpen = false;
    this.sortMenuOpen = false;
    this.taskSearchFilterOpen = true;
  }

  private closeTaskSearchFilter(): void {
    this.taskSearchFilterOpen = false;
  }

  private selectTaskSearchStatus(value: TaskSearchStatusFilter): void {
    this.taskSearchStatusFilter = value;
    this.scheduleTaskSearch();
  }

  private selectTaskSearchAgent(value: TaskSearchAgentFilter): void {
    this.taskSearchAgentFilter = value;
    this.scheduleTaskSearch();
  }

  private selectTaskSearchLastActivity(value: TaskSearchLastActivityFilter): void {
    this.taskSearchLastActivityFilter = value;
    this.scheduleTaskSearch();
  }

  private selectTaskSearchSort(value: TaskSearchSortBy): void {
    this.taskSearchSortBy = value;
    this.scheduleTaskSearch();
  }

  private toggleTaskSearchProject(key: string): void {
    const index = this.taskSearchProjectKeys.indexOf(key);
    if (index >= 0) {
      this.taskSearchProjectKeys = this.taskSearchProjectKeys.filter((item: string) => item !== key);
    } else {
      this.taskSearchProjectKeys = this.taskSearchProjectKeys.concat([key]);
    }
    this.scheduleTaskSearch();
  }

  private resetTaskSearchFilters(): void {
    this.taskSearchStatusFilter = 'all';
    this.taskSearchAgentFilter = 'all';
    this.taskSearchLastActivityFilter = 'all';
    this.taskSearchSortBy = 'relevance';
    this.taskSearchProjectKeys = [];
    this.scheduleTaskSearch();
  }

  private toggleSearch(): void {
    const nextOpen = !this.searchOpen;
    uiAnimateFastState(this.getUIContext(), () => {
      this.searchOpen = nextOpen;
      if (!nextOpen) this.searchQuery = '';
    });
    if (!nextOpen) {
      this.cancelTaskSearch();
    }
    this.ensureWideSelection();
    this.persistPreferences();
  }

  private async refreshTaskList(visible: boolean): Promise<boolean> {
    if (this.refreshing) return false;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    if (visible) {
      this.refreshing = true;
      this.topicReader.refresh();
    }
    let deviceSnapshotLoaded = false;
    let eligibleCount = 0;
    let loadedCount = 0;
    try {
      if (AppServices.instance.client.getStatus() !== 'online') {
        AppServices.instance.client.connectNow('task-list-refresh', true);
        try {
          await AppServices.instance.client.waitUntilOnline(5000);
        } catch (_err) {
          if (visible && this.pageActive && lifecycleGeneration === this.pageLifecycleGeneration) {
            uiToast(this.getUIContext(), '连接电脑后才能刷新任务');
          }
          return false;
        }
      }
      // 与 Mobile 手动刷新同源：先刷新设备管理面，再按最新设备快照拉任务列表。
      deviceSnapshotLoaded = await AppServices.instance.loadDevices();
      AppServices.instance.syncSessionSubscriptions();
      const devices = AppServices.instance.tasks.deviceList;
      const loads: Array<Promise<boolean>> = [];
      for (let i = 0; i < devices.length; i++) {
        if (!devices[i].online || !devices[i].remoteControlEnabled) continue;
        eligibleCount += 1;
        // 用户主动刷新必须发起新的权威拉取；已有的订阅初拉或周期对账不能冒充本次刷新。
        // TaskStore 的 per-device revision 会让更早请求的迟到响应自动失权。
        loads.push(this.loadTaskListSingleFlight(devices[i].deviceId, visible));
      }
      const outcomes = await Promise.all(loads);
      if (!this.pageActive || lifecycleGeneration !== this.pageLifecycleGeneration) return false;
      for (let i = 0; i < outcomes.length; i++) {
        if (outcomes[i]) loadedCount += 1;
      }
      const success = deviceSnapshotLoaded && (eligibleCount === 0 || loadedCount === eligibleCount);
      if (visible && success) {
        this.resetDisplayOrder();
        this.refreshProjection();
      }
      if (visible) this.refreshTeammates();
      if (visible && !success) uiToast(this.getUIContext(), '部分任务刷新失败，请重试');
      return success;
    } catch (_error) {
      if (visible && this.pageActive && lifecycleGeneration === this.pageLifecycleGeneration) {
        uiToast(this.getUIContext(), '部分任务刷新失败，请重试');
      }
      return false;
    } finally {
      if (visible && lifecycleGeneration === this.pageLifecycleGeneration) this.refreshing = false;
    }
  }

  /** 页面内所有列表补拉按设备合并，避免手动刷新与周期对账互相判旧。 */
  private loadTaskListSingleFlight(deviceId: string, forceFresh: boolean = false): Promise<boolean> {
    const existing = this.taskListLoadInFlight.get(deviceId);
    if (!forceFresh && existing !== undefined) return existing;
    const request = AppServices.instance.tasks.loadSessions(deviceId);
    this.taskListLoadInFlight.set(deviceId, request);
    void request.finally(() => {
      if (this.taskListLoadInFlight.get(deviceId) === request) {
        this.taskListLoadInFlight.delete(deviceId);
      }
    });
    return request;
  }

  /** 10 秒 anti-entropy：每设备 single-flight，失败指数退避到最多 2 分钟。 */
  private reconcileTaskLists(): void {
    if (!this.pageActive || !AppServices.instance.appInForeground || this.connectionStatus !== 'online') return;
    const devices = AppServices.instance.tasks.deviceList;
    const eligibleDeviceIds: Set<string> = new Set();
    for (let i = 0; i < devices.length; i++) {
      const device = devices[i];
      if (!device.online || !device.remoteControlEnabled) continue;
      eligibleDeviceIds.add(device.deviceId);
      if (this.taskListLoadInFlight.has(device.deviceId)
        || !this.taskListReconcileBackoff.shouldAttempt(device.deviceId)) {
        continue;
      }
      const generation = this.taskListReconcileGeneration;
      void this.loadTaskListSingleFlight(device.deviceId)
        .then((loaded: boolean) => {
          if (generation !== this.taskListReconcileGeneration) return;
          this.taskListReconcileBackoff.report(device.deviceId, loaded);
        })
        .catch((_err: Error) => {
          if (generation !== this.taskListReconcileGeneration) return;
          this.taskListReconcileBackoff.report(device.deviceId, false);
        });
    }
    this.taskListReconcileBackoff.retainOnly(eligibleDeviceIds);
  }

  private entryForKey(key: string): TaskListEntry | null {
    for (let i = 0; i < this.entries.length; i++) {
      if (this.entries[i].key === key) return this.entries[i];
    }
    return null;
  }

  private async applySessionPatch(entry: TaskListEntry, patch: SessionMetaPatch): Promise<boolean> {
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.sessionActionBusy = true;
    const confirmed = await this.commitSessionPatch(entry, patch);
    if (this.pageActive && lifecycleGeneration === this.pageLifecycleGeneration) this.sessionActionBusy = false;
    return confirmed;
  }

  private async commitSessionPatch(entry: TaskListEntry, patch: SessionMetaPatch): Promise<boolean> {
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const outcome = await AppServices.instance.tasks.patchSessionOutcome(entry.deviceId, entry.session.id, patch);
    if (!this.pageActive || lifecycleGeneration !== this.pageLifecycleGeneration) return false;
    if (outcome.state !== 'confirmed') uiToast(this.getUIContext(), this.v12String(
      outcome.code === 'DEVICE_OFFLINE' ? 'v160_device_offline'
        : outcome.code === 'ARCHIVE_RUNNING' ? 'task_mutation_archive_running'
        : outcome.state === 'unknown' ? (patch.status === 'deleted' ? 'task_mutation_delete_unknown' : 'task_mutation_update_unknown')
          : 'task_mutation_rejected'));
    return outcome.state === 'confirmed';
  }

  @State private forkSupportedHosts: Map<string, string> = new Map();

  private canListFork(entry: TaskListEntry): boolean {
    const device = this.devices.find((row: PresenceSnapshot): boolean => row.deviceId === entry.deviceId);
    return !this.sessionActionBusy && this.connectionStatus === 'online' && device?.online === true
      && device.remoteControlEnabled && entry.session.messageCount > 0 && taskAllowsFork(entry.session, entry.deviceId)
      && this.forkSupportedHosts.get(entry.deviceId) === this.titleHostIdentity(entry.deviceId);
  }

  private async loadListForkCapability(entry: TaskListEntry): Promise<void> {
    if (!taskAllowsFork(entry.session, entry.deviceId)) return;
    const app = AppServices.instance, owner = app.moduleScope, lifecycle = this.pageLifecycleGeneration;
    try {
      await app.openLink(entry.deviceId);
      const identity = this.titleHostIdentity(entry.deviceId);
      const available = await app.taskForks.supported(async (channel: string, args: Object[]): Promise<Object | undefined> => {
        const options = new DlInvokeOptions(); options.channel = channel; options.args = args;
        options.preSend = (): void => {
          if (!this.pageActive || lifecycle !== this.pageLifecycleGeneration || owner !== app.moduleScope)
            throw new Error('[CANCELLED]');
        };
        return unwrapInvokeResult(await app.client.invoke(entry.deviceId, options));
      });
      if (!this.pageActive || lifecycle !== this.pageLifecycleGeneration || owner !== app.moduleScope
        || identity !== this.titleHostIdentity(entry.deviceId)) return;
      const supported = new Map(this.forkSupportedHosts);
      if (available) supported.set(entry.deviceId, identity);
      else supported.delete(entry.deviceId);
      this.forkSupportedHosts = supported;
    } catch (error) {
      if (owner === app.moduleScope && lifecycle === this.pageLifecycleGeneration) {
        const supported = new Map(this.forkSupportedHosts); supported.delete(entry.deviceId); this.forkSupportedHosts = supported;
      }
    }
  }

  private async forkListReply(entry: TaskListEntry): Promise<void> {
    if (!this.canListFork(entry)) return;
    const app = AppServices.instance, owner = app.moduleScope, lifecycle = this.pageLifecycleGeneration;
    const current = (): boolean => this.pageActive && lifecycle === this.pageLifecycleGeneration && owner === app.moduleScope;
    this.sessionActionBusy = true;
    this.taskMenuKey = '';
    try {
      const result = await app.taskForks.runLatest(RelayRoute.instance.cacheScope(app.auth.cacheAccountId), entry.deviceId, entry.session.id,
        async (channel: string, args: Object[]): Promise<Object | undefined> => {
          const options = new DlInvokeOptions(); options.channel = channel; options.args = args;
          options.preSend = (): void => { if (!current()) throw new Error('[CANCELLED]'); };
          return unwrapInvokeResult(await app.client.invoke(entry.deviceId, options));
        }, (): void => { if (!current()) throw new Error('[CANCELLED]'); });
      if (!current()) return;
      if (result.state === 'complete' && result.session !== undefined) {
        app.tasks.upsertSession(entry.deviceId, result.session);
        const child = new TaskListEntry(); child.deviceId = entry.deviceId; child.session = result.session;
        child.key = entry.deviceId + ':' + result.session.id;
        this.openSession(child);
      } else if (result.state !== 'busy') uiToast(this.getUIContext(), this.v12String(
        result.state === 'failed' || result.state === 'not-sent' ? 'v142_fork_failed' : 'v142_fork_pending'));
    } catch (error) {
      if (current()) uiToast(this.getUIContext(), this.v12String(forkFailureKey(error)));
    } finally {
      if (lifecycle === this.pageLifecycleGeneration) this.sessionActionBusy = false;
    }
  }

  private titleHostIdentity(device: string): string {
    const app = AppServices.instance;
    return app.moduleScope + ':' + app.client.connectionIdentity(device);
  }

  private canGenerateListTitle(entry: TaskListEntry): boolean {
    const device = this.devices.find((row: PresenceSnapshot): boolean => row.deviceId === entry.deviceId);
    return !this.sessionActionBusy && this.connectionStatus === 'online' && device?.online === true
      && device.remoteControlEnabled && taskAllowsAiRename(entry.session, entry.deviceId)
      && this.titleUnsupportedHosts.get(entry.deviceId) !== this.titleHostIdentity(entry.deviceId);
  }

  private async generateListTitle(entry: TaskListEntry): Promise<void> {
    if (!this.canGenerateListTitle(entry)) return;
    this.taskMenuKey = '';
    const app = AppServices.instance;
    const lifecycle = this.pageLifecycleGeneration, owner = app.moduleScope, account = app.auth.sessionEpoch;
    const titleBefore = entry.session.title, statusBefore = entry.session.status;
    const ownsAction = (): boolean => this.pageActive && lifecycle === this.pageLifecycleGeneration
      && owner === app.moduleScope && account === app.auth.sessionEpoch;
    const current = (): boolean => ownsAction() && this.devices.some((device: PresenceSnapshot): boolean => device.deviceId === entry.deviceId
        && device.online && device.remoteControlEnabled)
      && taskTitleGenerationCanApply(app.tasks.getSessions(entry.deviceId).find((row: RemoteSession): boolean =>
        row.id === entry.session.id), titleBefore, statusBefore);
    this.sessionActionBusy = true;
    this.titleGeneratingKey = entry.key;
    let hostIdentity = this.titleHostIdentity(entry.deviceId);
    try {
      await app.openLink(entry.deviceId);
      if (!current()) return;
      hostIdentity = this.titleHostIdentity(entry.deviceId);
      const title = await generateTaskTitle(entry.session.id,
        async (channel: string, args: Object[]): Promise<Object | undefined> => {
          const request = new DlInvokeOptions(); request.channel = channel; request.args = args;
          request.preSend = (): void => { if (!current()) throw new Error('TITLE_ACTION_CANCELLED'); };
          return unwrapInvokeResult(await app.client.invoke(entry.deviceId, request));
        });
      if (!current() || title === titleBefore) return;
      const patch = new SessionMetaPatch(); patch.title = title;
      await this.applySessionPatch(entry, patch);
    } catch (error) {
      if (!ownsAction()) return;
      const key = taskTitleFailureKey(error as Object);
      if (key === 'v142_ai_title_unsupported') {
        const unsupported = new Map(this.titleUnsupportedHosts);
        unsupported.set(entry.deviceId, hostIdentity); this.titleUnsupportedHosts = unsupported;
      }
      uiToast(this.getUIContext(), this.v12String(key));
    } finally {
      if (lifecycle === this.pageLifecycleGeneration) {
        this.sessionActionBusy = false;
        this.titleGeneratingKey = '';
      }
    }
  }

  private async togglePinned(entry: TaskListEntry): Promise<void> {
    const patch = new SessionMetaPatch();
    patch.pinnedAt = entry.session.pinnedAt.length > 0 ? null : new Date().toISOString();
    await this.applySessionPatch(entry, patch);
  }

  private async archiveOrRestore(entry: TaskListEntry): Promise<void> {
    const patch = new SessionMetaPatch();
    if (entry.session.status === 'archived') {
      patch.status = 'active';
    } else {
      patch.status = 'archived';
      patch.pinnedAt = null;
    }
    if (await this.applySessionPatch(entry, patch)) operationHaptic(patch.status === 'archived' ? 'archive' : 'success');
  }

  private beginBulkSelection(entry: TaskListEntry): void {
    operationHaptic('selection');
    this.bulkMode = true;
    if (this.selectedEntryKeys.indexOf(entry.key) < 0) {
      this.selectedEntryKeys = this.selectedEntryKeys.concat([entry.key]);
    }
  }

  private toggleBulkEntry(entry: TaskListEntry): void {
    const index = this.selectedEntryKeys.indexOf(entry.key);
    if (index >= 0) {
      this.selectedEntryKeys = this.selectedEntryKeys.filter((key: string) => key !== entry.key);
      if (this.selectedEntryKeys.length === 0) this.bulkMode = false;
    } else {
      this.selectedEntryKeys = this.selectedEntryKeys.concat([entry.key]);
    }
  }

  private cancelBulkSelection(): void {
    this.bulkMoreOpen = false;
    this.bulkMode = false;
    this.selectedEntryKeys = [];
  }

  private bulkAction(action: string): void {
    const count = this.selectedEntryKeys.length;
    if (count === 0 || this.sessionActionBusy) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const keys = this.selectedEntryKeys.slice();
    const copy = uiConfirmCopy(`处理 ${count} 个任务？`,
      action === 'delete' ? '选中的任务将被删除。' : '将对选中的适用任务执行此操作。', '继续', '取消', action === 'delete');
    void uiConfirm(this.getUIContext(), copy).then((confirmed: boolean): void => {
      if (!confirmed || !this.pageActive || lifecycleGeneration !== this.pageLifecycleGeneration) return;
      void this.applyBulkAction(action, lifecycleGeneration, keys);
    });
  }

  private async applyBulkAction(
    action: string,
    lifecycleGeneration: number,
    selectedKeys: string[],
  ): Promise<void> {
    if (this.sessionActionBusy || !this.pageActive
      || lifecycleGeneration !== this.pageLifecycleGeneration) return;
    this.sessionActionBusy = true;
    const keys = selectedKeys.slice();
    const retained: string[] = [];
    let unconfirmed = 0;
    let runningRejected = 0;
    let failed = 0;
    let skipped = 0;
    try {
      for (let i = 0; i < keys.length; i++) {
        if (!this.pageActive || lifecycleGeneration !== this.pageLifecycleGeneration) return;
        const entry = this.entryForKey(keys[i]);
        if (entry === null) continue;
        const patch = new SessionMetaPatch();
        if (action === 'pin') {
          if (entry.session.status !== 'active' || entry.session.pinnedAt.length > 0) {
            retained.push(keys[i]);
            skipped += 1;
            continue;
          }
          patch.pinnedAt = new Date().toISOString();
        } else if (action === 'unpin') {
          if (entry.session.pinnedAt.length === 0) {
            retained.push(keys[i]);
            skipped += 1;
            continue;
          }
          patch.pinnedAt = null;
        } else if (action === 'archive') {
          if (entry.session.status !== 'active') {
            retained.push(keys[i]);
            skipped += 1;
            continue;
          }
          patch.status = 'archived';
          patch.pinnedAt = null;
        } else if (action === 'restore') {
          if (entry.session.status !== 'archived') {
            retained.push(keys[i]);
            skipped += 1;
            continue;
          }
          patch.status = 'active';
        } else if (action === 'delete') {
          patch.status = 'deleted';
        }
        const outcome = await AppServices.instance.tasks.patchSessionOutcome(entry.deviceId, entry.session.id, patch);
        if (!this.pageActive || lifecycleGeneration !== this.pageLifecycleGeneration) return;
        if (outcome.state !== 'confirmed') {
          if (outcome.state === 'unknown') unconfirmed += 1;
          else if (outcome.code === 'ARCHIVE_RUNNING') runningRejected += 1;
          else failed += 1;
          retained.push(keys[i]);
        }
      }
      this.selectedEntryKeys = retained;
      this.bulkMode = retained.length > 0;
      if (failed > 0 || skipped > 0 || unconfirmed > 0 || runningRejected > 0) {
        const parts: string[] = [];
        if (unconfirmed > 0) parts.push(this.v12String(action === 'delete' ? 'task_mutation_delete_unknown' : 'task_mutation_update_unknown'));
        if (runningRejected > 0) parts.push(this.v12String('task_mutation_archive_running'));
        if (failed > 0) parts.push(`${failed} 个失败`);
        if (skipped > 0) parts.push(`${skipped} 个不适用`);
        uiToast(this.getUIContext(), `${parts.join('，')}，已保留选择`);
      }
    } finally {
      if (lifecycleGeneration === this.pageLifecycleGeneration) this.sessionActionBusy = false;
    }
  }

  private pinnedEntries(category: TaskListCategory): TaskListEntry[] {
    const lists = this.homeLists();
    const inbox = category === 'projects' && this.inboxMode;
    const known = inbox ? lists.inboxPinned : lists.pinned;
    if (known !== undefined) return known;
    const out: TaskListEntry[] = [];
    const filters = this.inboxFilters, workers = this.orcaQuestions().visibleWorkers, facts = this.homeFilterFacts();
    const scoped = inbox ? this.deviceScopedEntries().filter((row: TaskListEntry): boolean =>
      this.entryVisibleInList(row, false, workers) && !this.isTeammateConversation(row) && this.matchesHome(row, filters, facts)) : this.scopedEntries();
    for (let i = 0; i < scoped.length; i++) {
      if (scoped[i].session.pinnedAt.length > 0
        && !this.isTeammateConversation(scoped[i])) {
        out.push(scoped[i]);
      }
    }
    const pinned = orderedPins(out, this.pinOrder, this.pinnedSort);
    if (inbox) lists.inboxPinned = pinned;
    else lists.pinned = pinned;
    return pinned;
  }

  private regularEntries(): TaskListEntry[] {
    const lists = this.homeLists();
    if (lists.regular === undefined) {
      const filters = this.taskFilters, facts = this.homeFilterFacts();
      lists.regular = this.scopedEntries().filter((entry: TaskListEntry): boolean =>
        entry.session.pinnedAt.length === 0 && this.matchesHome(entry, filters, facts));
    }
    return lists.regular;
  }

  private projectGroups(): TaskProjectGroup[] {
    return this.taskFolderProjection('projects').groups;
  }

  private projectAlias(deviceId: string, workingDir: string): string {
    const key = taskProjectOrderKey(deviceId, workingDir);
    const members = AppServices.instance.tasks.getSessions(deviceId).filter((session: RemoteSession): boolean =>
      session.status !== 'deleted' && isTaskListSession(session) && taskListCategory(session) === 'projects'
        && taskProjectOrderKey(deviceId, sessionProjectDirectory(session)) === key);
    return AppServices.instance.taskProjectAliases.resolve(deviceId, members);
  }

  private projectGroupsFrom(entries: TaskListEntry[]): TaskProjectGroup[] {
    return this.sortTaskFolders(projectTaskListEntries(entries, 'projects').groups, this.displayProjectKeys);
  }

  private taskFolderProjection(category: TaskListCategory): TaskProjectProjection {
    const lists = this.homeLists();
    const order = JSON.stringify([category, this.displayedProjectOrderMode() === 'custom' ? this.displayedProjectOrderKeys() : null]);
    if (lists.folders === undefined || lists.folderOrder !== order) {
      const projection = projectTaskListEntries(this.regularEntries(), category);
      this.sortTaskFolders(projection.groups, this.displayProjectKeys);
      lists.folders = projection;
      lists.folderOrder = order;
    }
    return lists.folders;
  }

  private sortTaskFolders(out: TaskProjectGroup[], displayKeys: string[]): TaskProjectGroup[] {
    const sortMode = this.sortMode;
    if (this.displayedProjectOrderMode() === 'custom') {
      const manualOrder = reconcileTaskProjectOrder(
        this.displayedProjectOrderKeys(),
        this.projectOrderVisibleKeys(out),
      );
      const rank = new Map<string, number>();
      for (let i = 0; i < manualOrder.length; i++) rank.set(manualOrder[i], i);
      out.sort((a: TaskProjectGroup, b: TaskProjectGroup) => {
        const aRank = rank.get(a.key);
        const bRank = rank.get(b.key);
        if (aRank !== undefined && bRank !== undefined && aRank !== bRank) return aRank - bRank;
        if (aRank !== undefined) return -1;
        if (bRank !== undefined) return 1;
        return a.key.localeCompare(b.key);
      });
    } else if (sortMode !== 'default') {
      out.sort((a: TaskProjectGroup, b: TaskProjectGroup) => {
        if (sortMode === 'alphabetic') {
          const titleResult = compareTaskListLabels(a.title, b.title);
          if (titleResult !== 0) return titleResult;
        } else if (a.latestActivityAt !== b.latestActivityAt) {
          return a.latestActivityAt > b.latestActivityAt ? -1 : 1;
        }
        return a.key.localeCompare(b.key);
      });
    }
    if (displayKeys.length > 0 && this.displayedProjectOrderMode() !== 'custom') {
      const orderedKeys = stableTaskKeys(out.map((group: TaskProjectGroup) => group.key), displayKeys);
      const byKey = new Map<string, TaskProjectGroup>();
      for (const group of out) byKey.set(group.key, group);
      out.length = 0;
      for (const key of orderedKeys) {
        const group = byKey.get(key);
        if (group !== undefined) out.push(group);
      }
    }
    // Projects and automation folders share alias lookup. Index a device's
    // project sessions once rather than scanning its full history per folder.
    const membersByDevice = new Map<string, Map<string, RemoteSession[]>>();
    for (const group of out) {
      let membersByProject = membersByDevice.get(group.deviceId);
      if (membersByProject === undefined) {
        membersByProject = new Map<string, RemoteSession[]>();
        for (const session of AppServices.instance.tasks.getSessions(group.deviceId)) {
          if (session.status === 'deleted' || !isTaskListSession(session)
            || taskListCategory(session) !== 'projects') continue;
          const key = taskProjectOrderKey(group.deviceId, sessionProjectDirectory(session));
          const members = membersByProject.get(key);
          if (members === undefined) membersByProject.set(key, [session]);
          else members.push(session);
        }
        membersByDevice.set(group.deviceId, membersByProject);
      }
      const members = membersByProject.get(group.key);
      const alias = members === undefined ? '' : AppServices.instance.taskProjectAliases.resolve(group.deviceId, members);
      if (alias.length > 0) group.title = alias;
    }
    return out;
  }

  private dialogueEntries(): TaskListEntry[] {
    const out: TaskListEntry[] = [];
    const entries = this.regularEntries();
    for (let i = 0; i < entries.length; i++) {
      if (taskListCategory(entries[i].session) === 'dialogues' && !this.isTeammateConversation(entries[i])) {
        out.push(entries[i]);
      }
    }
    return out;
  }

  private taskFolderStateKey(group: TaskProjectGroup, category: TaskListCategory): string {
    return category === 'automations' ? JSON.stringify(['automations', group.key]) : group.key;
  }

  private sessionEntryRenderKey(prefix: string, entry: TaskListEntry): string {
    const state = taskListEntryPresentationState(entry.session, this.taskRightStatusKind(entry));
    const mark = this.taskMark(entry);
    return JSON.stringify([prefix, entry.key, this.projectBadgeRevision, state, entry.session.tags, this.offlineInbox.find(entry.deviceId, entry.session.id)?.createdAt, entry.session.snoozedUntil, entry.session.archivedAt,
      this.inboxMode, this.currentHomeFilters(), this.pinnedView, this.pinnedSort, mark?.name, mark?.avatarValue,
      this.followerNames(entry), entry.deviceName, entry.session.projectDir, entry.session.totalTokenUsage,
      entry.session.totalMoney, entry.session.totalCostUsd, entry.session.workingDir, entry.session.userSendAt]);
  }

  private projectGroupRenderKey(group: TaskProjectGroup): string {
    // 外层项目节点也会捕获旧 entries；成员不仅新增/移除，任一行的可见状态变化
    // 都必须进入外层 key，否则内部 ForEach 连重新计算 key 的机会都没有。
    let key = JSON.stringify(['project', group.key, group.title, this.projectMachineLabel(group), this.projectNativeKey(group)]);
    for (let i = 0; i < group.entries.length; i++) {
      key += `:${this.sessionEntryRenderKey('member', group.entries[i])}`;
    }
    return key;
  }

  private activeListEntries(): TaskListEntry[] {
    if (this.showInbox()) {
      const rows = this.pinnedEntries('projects').slice();
      for (const section of this.inboxGroups()) rows.push(...section.rows);
      return rows;
    }
    const out: TaskListEntry[] = [];
    out.push(...this.pinnedEntries('projects'), ...this.flatGroup('automations').entries, ...this.flatGroup('dialogues').entries);
    const projection = this.taskFolderProjection('projects');
    const groups = projection.groups;
    for (let groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      for (let entryIndex = 0; entryIndex < groups[groupIndex].entries.length; entryIndex++) {
        out.push(groups[groupIndex].entries[entryIndex]);
      }
    }
    for (const entry of projection.ungrouped) out.push(entry);
    return out;
  }

  private allProjectsCollapsed(): boolean {
    const groups = this.projectGroups();
    if (groups.length === 0) return false;
    for (let i = 0; i < groups.length; i++) {
      if (!this.projectCollapsed(groups[i].key)) return false;
    }
    return true;
  }

  private toggleAllProjects(): void {
    const groups = this.projectGroups();
    if (groups.length === 0) return;
    const keys = this.projectOrderVisibleKeys(groups);
    const otherKeys = this.collapsedProjectKeys.filter((key: string) => keys.indexOf(key) < 0);
    if (this.allProjectsCollapsed()) {
      uiAnimateState(this.getUIContext(), () => {
        this.collapsedProjectKeys = otherKeys;
      });
      this.persistPreferences();
      return;
    }
    uiAnimateState(this.getUIContext(), () => {
      this.collapsedProjectKeys = otherKeys.concat(keys);
    });
    this.persistPreferences();
  }

  private toggleAllProjectsFromMenu(): void {
    this.closeSortMenu();
    this.toggleAllProjects();
  }

  private projectCollapsed(key: string): boolean {
    return this.collapsedProjectKeys.indexOf(key) >= 0;
  }

  private toggleProject(key: string): void {
    const index = this.collapsedProjectKeys.indexOf(key);
    uiAnimateState(this.getUIContext(), () => {
      if (index >= 0) {
        this.collapsedProjectKeys = this.collapsedProjectKeys.filter((value: string) => value !== key);
      } else {
        this.collapsedProjectKeys = this.collapsedProjectKeys.concat([key]);
      }
    });
    this.persistPreferences();
  }

  private projectFullyExpanded(key: string): boolean {
    return this.expandedProjectKeys.indexOf(key) >= 0;
  }

  private visibleProjectEntries(group: TaskProjectGroup, stateKey: string): TaskListEntry[] {
    if (this.projectFullyExpanded(stateKey) || group.entries.length <= PROJECT_INLINE_LIMIT) {
      return group.entries;
    }
    return group.entries.slice(0, PROJECT_INLINE_LIMIT);
  }

  private toggleProjectExpanded(key: string): void {
    uiAnimateState(this.getUIContext(), () => {
      if (this.projectFullyExpanded(key)) {
        this.expandedProjectKeys = this.expandedProjectKeys.filter((value: string) => value !== key);
      } else {
        this.expandedProjectKeys = this.expandedProjectKeys.concat([key]);
      }
    });
    this.persistPreferences();
  }

  private availableDeviceCount(): number {
    let count = 0;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.deviceCanOpen(this.devices[i])) count += 1;
    }
    return count;
  }

  @Builder
  draftContent(deviceId: string) {
    NewSessionPageContent({
      onOpenList: (): void => this.setDrawer(true),
      composerHost: this.draftHost,
      paneDeviceId: deviceId,
      paneKeyboardInset: this.newSessionKeyboardInset(),
      paneComposerBottomInset: this.detailComposerBottomInset(),
      createdProject: this.draftCreatedProject,
      onCreateProject: (deviceId: string): void => this.openProjectCreateFromDraft(deviceId),
      onSessionStarted: (deviceId: string, sessionId: string): void => {
        this.newSessionDraftOpen = false;
        this.updateKeyboardAvoidance();
        this.setSelectedTask(deviceId, sessionId, '');
        this.showSelectedTask();
      },
    })
      .width('100%').height('100%')
      .onAreaChange((_old: Area, area: Area) => {
        if (this.helloVisible() && Number(area.height) > 0) coldStartup.release();
      })
      .onTouch(() => { this.helloTouched = true; })
      .onKeyEvent((): boolean => { this.helloTouched = true; return false; })
      .transition(uiRevealTransition())
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%').height('100%')
        .backgroundColor($r('app.color.task_detail_surface'))
        .expandSafeArea([SafeAreaType.SYSTEM, SafeAreaType.CUTOUT],
          [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM, SafeAreaEdge.START, SafeAreaEdge.END])
        .hitTestBehavior(HitTestMode.None)
      Stack({ alignContent: Alignment.TopStart }) {
        Stack() {
          Column() { this.detailPane() }.width('100%').height('100%')

          ForEach(this.moduleRequest ? [this.moduleRequest] : [], (request: HomeModuleRequest) => {
            HomeModulePanel({ request: request, conversationKeyboardInset: this.detailKeyboardInset(),
              conversationBottomInset: this.detailComposerBottomInset(), registerBack: (handler: (() => boolean) | undefined): void => {
                if (handler || !this.moduleRequest || this.moduleRequest.presentationId === request.presentationId) this.moduleBack = handler;
              }, localCompanions: this.scopedTeammates(),
              onClose: this.closeHomeModule,
              onLocalCompanion: (entry: TeammateRosterEntry): void => this.openTeammate(entry),
              onChooseComputer: (): void => this.openDeviceScopeMenu(),
              onOpenTask: (device: string, session: string, message?: string): void => {
                const fromAutomation = this.moduleRequest?.kind === 'automations';
                this.setSelectedTask(device, session, message ?? '');
                if (fromAutomation) this.routeSelectionKey = this.selectedTaskKey();
                this.showSelectedTask();
              },
              onProjectSaved: (device: string, key: string): void => {
                const created = this.moduleRequest?.create === true;
                const fromDraft = this.newSessionDraftOpen || !this.selectedTaskKey();
                this.moduleRequest = null;
                AppServices.instance.taskProjectAliases.refresh(device);
                if (created && key.startsWith('local:')) {
                  AppServices.instance.newSessionPreferences.save(device, 'project', key.slice(6));
                  if (fromDraft) {
                    this.draftCreatedProject = device + '\n' + key.slice(6) + '\n' + (++this.draftCreatedProjectToken);
                    return;
                  }
                  if (this.selectedDeviceId.length > 0) this.selectedDeviceId = device;
                  this.openNewSession(device);
                }
              },
            }).width('100%').height('100%')
              .position({ x: 0, y: 0 })
              .zIndex(1)
          }, (request: HomeModuleRequest) => String(request.presentationId))

          if (this.newSessionDraftOpen) {
            ForEach([this.newSessionDraftVisit], () => {
              this.draftContent(this.newSessionDraftDeviceId)
            }, (visit: number) => String(visit))
          } else if (this.helloVisible() || (!this.selectedTaskKey() && this.moduleRequest?.create)) {
            ForEach([this.newSessionDraftVisit], () => {
              this.draftContent('')
            }, (visit: number) => String(visit))
          } else if (this.startupPending && !this.selectedTaskKey() && !this.moduleRequest) {
            LoadingProgress().width(UI_TOUCH_TARGET_MIN).height(UI_TOUCH_TARGET_MIN)
          }
        }
        .width('100%').height('100%')
        .hitTestBehavior(this.listPaneShown() ? HitTestMode.None : HitTestMode.Default)
        .accessibilityLevel(this.listPaneShown() ? 'no-hide-descendants' : 'auto')
        .onTouchIntercept((event: TouchEvent) => this.listPaneShown() ? HitTestMode.None : DrawerGesture.begin(event))
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) this.drawerStartX = event.touches[0].x;
          else DrawerGesture.reserve(event);
        })
        .gesture(PanGesture({ direction: this.drawerRight ? PanDirection.Left : PanDirection.Right })
          .onActionUpdate((event: GestureEvent) => {
            this.drawerProgress = Math.min(1, Math.max(0, drawerOpeningMotion(event.offsetX, this.drawerRight) / this.listPaneWidth()));
          })
          .onActionEnd((event: GestureEvent) => this.setDrawer(drawerSettlesOpen(this.drawerProgress, event.velocityX, this.drawerRight)))
          .onActionCancel(() => this.setDrawer(false)))
        .onGestureJudgeBegin(() => this.moduleRequest !== null || !DrawerGesture.accepts(this.drawerStartX, this.foregroundWidth()) ? GestureJudgeResult.REJECT : GestureJudgeResult.CONTINUE)
        Column().height('100%').width('100%')
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .backgroundColor(this.homeOptionsOpen || this.projectFolderOpen ? Color.Transparent : $r('app.color.overlay'))
          .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER }).opacity(this.drawerProgress)
          .hitTestBehavior(this.listPaneShown() ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel('no')
          .onClick(() => this.setDrawer(false))
          .gesture(PanGesture({ direction: this.drawerRight ? PanDirection.Right : PanDirection.Left })
            .onActionUpdate((event: GestureEvent) => {
              this.drawerProgress = Math.min(1, Math.max(0, 1 + drawerOpeningMotion(event.offsetX, this.drawerRight) / this.listPaneWidth()));
            })
            .onActionEnd((event: GestureEvent) => this.setDrawer(drawerSettlesOpen(this.drawerProgress, event.velocityX, this.drawerRight)))
            .onActionCancel(() => this.setDrawer(true)))
        this.taskListPane()
        if (this.drawerProgress === 1 && drawerMaxWidth(this.foregroundWidth()) > drawerMinWidth(this.foregroundWidth())) {
          this.drawerResizeRail()
        }
        if (this.listPaneShown()) {
          Column() { TaskArchiveUndoNotice() }.width(this.listPaneWidth())
            .layoutGravity(this.drawerRight ? LocalizedAlignment.TOP_END : LocalizedAlignment.TOP_START)
            .padding({ bottom: UI_TOUCH_TARGET_MIN }).hitTestBehavior(HitTestMode.Transparent)
        }
        Column() { VoiceCallPanel() }.align(Alignment.Top).width('100%')
        Column().width(0).height(0)
          .bindSheet($$this.quickOpen, this.quickSheet(), uiSheetOptions(this.quickCall ? $r('app.string.sys_call') : $r('app.string.quick_actions'),
            (): void => { this.quickOpen = false; }))
        Column().width(0).height(0)
          .bindContentCover($$this.cloudHistoryOpen, this.cloudHistorySheetOverlay(), uiWindowPaneSheetOptions((): void => { this.cloudHistoryOpen = false; }))
        Column().width(0).height(0)
          .bindContentCover($$this.prSheetOpen, this.prSheetOverlay(), uiWindowPaneSheetOptions((): void => { this.prSheetOpen = false; }))
        Column().width(0).height(0)
          .bindContentCover($$this.timeSheetOpen, this.snoozeSheetOverlay(), uiWindowPaneSheetOptions((): void => { this.timeSheetOpen = false; }))
        IncomingShareSurface({
          activeDeviceId: this.newSessionDraftOpen ? this.newSessionDraftDeviceId
            : !!this.selectedTaskKey()
              && this.moduleRequest === null && this.chatDetailRequest === null ? this.selectedSessionDeviceId : '',
          activeSessionId: this.newSessionDraftOpen || this.chatDetailRequest !== null ? '' : this.selectedSessionId,
          onOpen: (target: IncomingShareDestination): void => {
          if (target.ownerKey !== AppServices.instance.usageCardOwner) return;
          this.moduleRequest = null;
          if (this.selectedDeviceId.length > 0) this.selectedDeviceId = target.deviceId;
          if (target.sessionId.length === 0) this.openNewSession(target.deviceId);
          else {
            this.newSessionDraftOpen = false;
            this.setSelectedTask(target.deviceId, target.sessionId, '');
            this.showSelectedTask();
          }
        } })

        if (this.bulkMode) {
          this.bulkActionBar()
        }
        if (this.homeOptionsOpen) {
          UiPaneSheet({ heading: $r('app.string.v160_home_display'),
            headerAction: (): void => { this.homeReset(); },
            onRequestClose: (): void => { this.homeOptionsOpen = false; },
            content: (): void => { this.homeOptionsSheet(); } }).zIndex(2)
        }
        if (this.projectFolderOpen) {
          Column() {
            UiPaneSheet({ ownHeader: true, scrollBody: false,
              keyboardInset: this.foregroundKeyboardInset(), onRequestClose: (): void => { this.projectFolderOpen = false; },
              nestedContent: (scroll: PaneSheetScrollConnection): void => { this.projectFolderSheet(scroll); } })
          }.width('100%').height('100%').padding({ bottom: this.foregroundKeyboardInset() }).zIndex(2)
        }
      }
      .width(this.viewportWidth > 0 ? this.foregroundWidth() : '100%')
      .height(this.horizontalFoldRegionUsable() ? this.foregroundHeight() : '100%')
      .align(Alignment.TopStart)
      .offset({ x: this.foregroundX(), y: this.foregroundY() })
      .enabled(this.splashPhase === 'done')
      .accessibilityLevel(this.splashPhase === 'done' ? 'auto' : 'no-hide-descendants')
      if (this.splashPhase === 'waiting' || this.splashPhase === 'fading') {
        StartupSplash()
      }

    }
    .width('100%')
    .height('100%')
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.handleAreaChange(oldArea, newArea);
    })
  }

  private listSystemBarStyle(): window.SystemBarStyle {
    return { statusBarContentColor: statusBarForeground(this.colorMode) };
  }

  @Builder
  taskListPane() {
    Stack() {
      Column().width('100%').height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .attributeModifier(new DrawerSurface(this.drawerRight, this.colorMode))
      this.drawerBody()
    }
    .width(this.listPaneWidth()).height('100%')
    .visibility(this.listPaneShown() ? Visibility.Visible : Visibility.Hidden)
    .customProperty(UI_GLASS_SCOPE, true)
    .layoutGravity(this.drawerRight ? LocalizedAlignment.TOP_END : LocalizedAlignment.TOP_START)
    .translate({ x: drawerOpeningMotion((this.drawerProgress - 1) * this.listPaneWidth(), this.drawerRight) })
    .focusable(this.listPaneShown())
    .hitTestBehavior(this.listPaneShown() ? HitTestMode.Default : HitTestMode.None)
    .accessibilityLevel(this.listPaneShown() ? 'auto' : 'no-hide-descendants')
  }

  @Builder
  drawerResizeRail() {
    Stack() {
      UiSplitHandle({
        label: this.v12String('home_task_split_resize'),
        narrowLabel: $r('app.string.home_task_split_narrow'),
        widenLabel: $r('app.string.home_task_split_widen'),
        leadingWidthVp: this.listPaneWidth(),
        minWidthVp: drawerMinWidth(this.foregroundWidth()),
        maxWidthVp: drawerMaxWidth(this.foregroundWidth()),
        leadingOnRight: this.drawerRight,
        indicatorShown: this.drawerGripShown,
        onWidthChange: (width: number): void => this.saveDrawerWidth(width),
      }).position({ x: drawerRailEdge(this.drawerRight), y: '50%' })
        .markAnchor({ x: UI_TOUCH_TARGET_MIN / 2, y: UI_TOUCH_TARGET_MIN / 2 })
    }
    .width(DRAWER_RAIL_INSIDE + DRAWER_RAIL_OUTSIDE).height('100%').clip(true)
    .position({ x: drawerRailStart(this.foregroundWidth(), this.listPaneWidth(), this.drawerRight), y: 0 })
    .onFocus((): void => { this.drawerGripShown = true; })
    .onBlur((): void => { this.drawerGripShown = false; })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) this.drawerGripShown = true;
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.drawerGripShown = false;
    })
    .onClick((event: ClickEvent) => { if (drawerRailOverScrim(event.x, this.drawerRight)) this.setDrawer(false); })
    .priorityGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 6 })
      .onActionStart((): void => this.beginDrawerResize())
      .onActionUpdate((event: GestureEvent): void => this.dragDrawerResize(event.offsetX, false))
      .onActionEnd((event: GestureEvent): void => this.dragDrawerResize(event.offsetX, true))
      .onActionCancel((): void => this.cancelDrawerResize()))
  }

  @Builder
  drawerBody() {
    Column() {
      this.pageHeader()
      if (this.selectedConnectionNotice().kind !== 'silent') { this.connectionBanner() }
      if (this.searchOpen) { this.taskSearchField() }
      Column() { this.drawerContent('projects') }.width('100%').layoutWeight(1).clip(true)
      Divider().color($r('app.color.border'))
      Row() {
        Row({ space: UI_SPACE_INLINE }) {
          AccountAvatar({ name: this.drawerName() }).width(DRAWER_AVATAR).height(DRAWER_AVATAR).flexShrink(0)
          Text(this.drawerName()).fontSize(readingFont(UI_FONT_BODY, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        }.layoutWeight(1).height(UI_TOUCH_TARGET_MIN).focusable(true).onClick(() => {
          this.openSettings();
        })
        UiIconButton({ glyph: $r('sys.symbol.square_and_pencil'), label: this.v12String('incoming_share_newTask'),
          iconRole: 'accent', onAction: () => this.openNewSession() })
      }.width('100%').padding({ left: LIST_INSET, right: LIST_INSET, top: UI_SPACE_INLINE, bottom: UI_SPACE_INLINE })
    }
    .width('100%').height('100%')
  }

  private drawerName(): string {
    const auth = AppServices.instance.auth;
    return auth.displayName.trim() || auth.email || this.v12String('v142_quota_account');
  }

  private clearRosterTimers(): void {
    this.rosterTimers.forEach((timer: number): void => { clearTimeout(timer); });
    this.rosterTimers.clear();
    this.rosterQueue.clear();
    this.rosterEligible.clear();
    this.groupCacheScope = '';
    this.groupDirectory.clear();
    this.cloudGroups = [];
    this.refreshGroupMap();
    this.rosterReadInFlight.forEach((_queued: boolean, device: string) => this.rosterReadInFlight.set(device, false));
    this.clearPendingTeammate();
  }

  /**
   * 新建伙伴成功后（Mobile openCreatedTeammate）：鸿蒙没有伙伴详情页，改为等新伙伴带着主对话出现在
   * 列表里时，用现有 openTeammate 打开它的对话。只记一个；切换电脑范围、切换账号或 30 秒内没出现就放弃。
   * 只依赖已有的列表刷新，不新增请求或轮询。
   */
  private companionCreated(deviceId: string, botId: string): void {
    this.clearPendingTeammate();
    this.pendingTeammateDevice = deviceId;
    this.pendingTeammateBot = botId;
    this.pendingTeammateScope = this.selectedDeviceId;
    this.pendingTeammateEpoch = AppServices.instance.auth.sessionEpoch;
    this.pendingTeammateTimer = setTimeout(() => {
      this.pendingTeammateTimer = -1;
      this.clearPendingTeammate();
    }, 30000);
    if (!this.openPendingTeammate(deviceId)) this.scheduleTeammateRead(deviceId);
  }

  private clearPendingTeammate(): void {
    if (this.pendingTeammateTimer >= 0) clearTimeout(this.pendingTeammateTimer);
    this.pendingTeammateTimer = -1;
    this.pendingTeammateDevice = '';
    this.pendingTeammateBot = '';
  }

  private openPendingTeammate(device: string): boolean {
    if (!this.pendingTeammateBot || this.pendingTeammateDevice !== device) return false;
    if (this.pendingTeammateEpoch !== AppServices.instance.auth.sessionEpoch
      || this.pendingTeammateScope !== this.selectedDeviceId) {
      this.clearPendingTeammate();
      return false;
    }
    const row = this.scopedTeammates().find((item: TeammateRosterEntry) =>
      item.deviceId === device && item.id === this.pendingTeammateBot);
    if (row === undefined) return false;
    this.clearPendingTeammate();
    this.openTeammate(row);
    return true;
  }

  private restoreTeammateView(): void {
    const owner = AppServices.instance.usageCardOwner;
    if (owner === this.teammatePreferenceOwner) return;
    this.teammatePreferenceOwner = owner;
    conversationPins.load(owner);
    this.acknowledgedDone = [];
    if (owner) void AppServices.instance.privateClientStorage.get('partner.done.' + owner, '[]').then((raw: string): void => {
      if (owner !== this.teammatePreferenceOwner) return;
      this.acknowledgedDone = Array.from(new Set(this.acknowledgedDone.concat(JSON.parse(raw) as string[]))).slice(0, 500);
      this.updatePartnerTasks();
    });
    this.restoreCompanionView(owner);
    this.teammateCompact = false;
    const context = this.getUIContext().getHostContext();
    const revision = ++this.teammatePreferenceRevision;
    if (!owner || context === undefined) return;
    void readCompanionCompact(context, owner).then((value: boolean): void => {
      if (this.pageActive && revision === this.teammatePreferenceRevision && owner === AppServices.instance.usageCardOwner) {
        this.teammateCompact = value;
      }
    }).catch((): void => {});
  }

  private restoreCompanionView(owner: string): void {
    const revision = ++this.companionViewRevision;
    this.collapsedPartners = [];
    this.fullPartners = [];
    this.groupsOpen = false;
    this.topicReader.clear();
    if (!owner) return;
    void AppServices.instance.privateClientStorage.get(HOME_COMPANION_VIEW_KEY + owner, '').then((raw: string): void => {
      if (!raw || revision !== this.companionViewRevision) return;
      const view = JSON.parse(raw) as HomeCompanionView;
      this.collapsedPartners = view.collapsed;
      this.groupsOpen = view.groupsOpen;
    });
  }

  private saveCompanionView(): void {
    this.companionViewRevision += 1;
    if (!this.teammatePreferenceOwner) return;
    const view: HomeCompanionView = { collapsed: this.collapsedPartners, groupsOpen: this.groupsOpen };
    void AppServices.instance.privateClientStorage.set(HOME_COMPANION_VIEW_KEY + this.teammatePreferenceOwner, JSON.stringify(view));
  }

  private toggleGroups(): void {
    uiAnimateState(this.getUIContext(), (): void => { this.groupsOpen = !this.groupsOpen; });
    this.saveCompanionView();
  }

  private toggleTeammateView(): void {
    ++this.teammatePreferenceRevision;
    uiAnimateState(this.getUIContext(), () => {
      this.teammateCompact = !this.teammateCompact;
    });
    const owner = this.teammatePreferenceOwner;
    const context = this.getUIContext().getHostContext();
    if (context !== undefined && owner && owner === AppServices.instance.usageCardOwner) {
      writeCompanionCompact(context, owner, this.teammateCompact);
    }
  }

  private reconcileTeammateDevices(devices: PresenceSnapshot[]): void {
    const online = new Set<string>();
    for (const device of devices) {
      if (device.online && device.remoteControlEnabled) {
        online.add(device.deviceId);
        if (!this.rosterEligible.has(device.deviceId)) this.scheduleTeammateRead(device.deviceId);
      }
    }
    this.rosterEligible = online;
    this.reconcileGroupDirectory();
  }

  @State cloudHistoryOpen: boolean = false;
  @State cloudHistoryId: string = '';
  private cloudSignature: string = '';

  @Builder
  cloudHistorySheet(scroll: PaneSheetScrollConnection) {
    CloudHistory({ sheetScroll: scroll, actorId: this.cloudHistoryId, onArrived: (row: TeammateRosterEntry) => {
      this.cloudHistoryOpen = false;
      this.companionCreated(row.deviceId, row.id);
    } })
  }

  private groupHosts(): string[] {
    return this.pageActive && AppServices.instance.appInForeground && this.connectionStatus === 'online'
      ? AppServices.instance.tasks.deviceList.filter((row: PresenceSnapshot): boolean => row.online && row.remoteControlEnabled)
        .map((row: PresenceSnapshot): string => row.deviceId) : [];
  }

  private reconcileGroupDirectory(): void {
    const app = AppServices.instance;
    const scope = app.homeGroupCacheScope;
    if (scope !== this.groupCacheScope) {
      this.groupCacheScope = scope;
      this.groupOfflineDevices = [];
      this.groupDirectory.clear();
      this.groupDirectory.restore(app.homeGroupSnapshot.restore(scope));
    }
    const owner = app.auth.cacheAccountId;
    const lastGroupHost = app.taskListPreferences.read().lastGroupViewed.get(owner)?.[0];
    if (lastGroupHost && app.tasks.directoryRevision > 0 &&
      !app.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === lastGroupHost)) {
      app.taskListPreferences.rememberGroupView(owner, '', '');
    }
    const online = this.groupHosts();
    const offline = new Set(this.groupOfflineDevices.filter((device: string): boolean => !online.includes(device)));
    for (const group of this.hostedGroups) {
      const host = app.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === group.deviceId);
      if (!host && app.tasks.directoryRevision > 0) {
        this.groupDirectory.remove(group.deviceId);
        offline.delete(group.deviceId);
      } else if (app.tasks.confirmedComputerOffline(group.deviceId) || (host?.remoteControlKnown && !host.remoteControlEnabled)) {
        offline.add(group.deviceId);
      }
    }
    this.groupOnlineDevices = keepList(this.groupOnlineDevices, online);
    this.groupOfflineDevices = keepList(this.groupOfflineDevices, Array.from(offline));
    const visibility = JSON.stringify([online, this.groupOfflineDevices]);
    if (visibility !== this.groupVisibilitySignature) {
      this.groupVisibilitySignature = visibility;
      this.refreshGroupMap();
    }
    this.groupDirectory.reconcile(online, AppConfig.locale);
    this.restoreHostedGroupWhenOnline?.();
  }

  private refreshGroupMap(): void {
    const online = new Set(this.groupOnlineDevices);
    const hosted = this.hostedGroups.filter((row: HomeGroupRow): boolean => !this.groupOfflineDevices.includes(row.deviceId)).sort((a: HomeGroupRow, b: HomeGroupRow): number =>
      Number(online.has(b.deviceId)) - Number(online.has(a.deviceId)) || a.deviceId.localeCompare(b.deviceId));
    const groups = new Map<string, HomeGroupRow>();
    for (const group of mergeHomeGroups(hosted, this.cloudGroups, '')) groups.set(group.key(), group);
    this.visibleGroupMap = groups;
  }

  private partnerKeys(query: string = ''): string[] {
    const needle = homeSearchNeedle(query, AppConfig.locale);
    return orderHomeCompanions(this.visibleTeammates.filter((row: TeammateRosterEntry): boolean =>
      homeSearchNeedle(row.name, AppConfig.locale).includes(needle)).map((row: TeammateRosterEntry): HomeCompanionOrder =>
      new HomeCompanionOrder(this.teammateKey(row), conversationPins.time(row.id, row.deviceId, row), row.timestamp)));
  }

  private groupKeys(query: string = ''): string[] {
    const needle = homeSearchNeedle(query, AppConfig.locale);
    const rows: HomeCompanionOrder[] = [];
    for (const group of this.visibleGroupMap.values()) {
      if (!matchesHomeGroup(group, needle, AppConfig.locale)) continue;
      rows.push(new HomeCompanionOrder(group.key(), this.groupPinTime(group), group.timestamp));
    }
    return orderHomeCompanions(rows);
  }

  private groupPinTime(group: HomeGroupRow): number {
    return this.pinRevision >= 0 ? conversationPins.time(group.id, group.deviceId) : 0;
  }

  private canOpenDrawerGroupHost(device: string): boolean {
    if (this.groupOnlineDevices.includes(device)) return true;
    uiToast(this.getUIContext(), this.groupOfflineDevices.includes(device) || this.networkUnavailable
      ? $r('app.string.v138_offline') : $r('app.string.sys_connecting'));
    return false;
  }

  private openDrawerGroup(group: HomeGroupRow): void {
    if (group.deviceId && !this.canOpenDrawerGroupHost(group.deviceId)) return;
    const request = new HomeModuleRequest();
    request.kind = 'chat';
    request.deviceId = group.deviceId;
    request.title = group.title;
    if (group.deviceId) request.groupId = group.id;
    else request.cloudRoomId = group.id;
    this.openDrawerChats(request);
    this.selectGroupDetail(group.deviceId, group.id);
  }

  private openDrawerChats(request: HomeModuleRequest): void {
    AppServices.instance.consumePendingDeepLink();
    this.cancelDeferredHostedGroupRestore();
    const current = this.chatDetailRequest;
    if (current && (request.createToken > 0 || (request.invitation && !request.groupId && !request.cloudRoomId))) {
      if (!this.selectedGroupKey) {
        request.returnGroup = current.returnGroup;
      } else {
        const app = AppServices.instance;
        const group = app.taskListPreferences.read().lastGroupViewed.get(app.auth.cacheAccountId);
        if (group && this.selectedGroupKey === JSON.stringify(['group', group[0], group[1]])) {
          request.returnGroup = { deviceId: group[0], groupId: group[1], restoreDrawer: current.restoreDrawer };
        }
      }
    }
    request.restoreDrawer = this.listPaneShown();
    request.presentationId = ++this.chatDetailVisit;
    this.newSessionDraftOpen = false;
    this.setDrawer(false);
    this.moduleRequest = null;
    this.chatDetailRequest = request;
    this.selectedGroupKey = '';
    this.startupPending = false;
    this.updateKeyboardAvoidance();
  }

  private selectGroupDetail(device: string, group: string): void {
    this.selectedGroupKey = group ? JSON.stringify(['group', device, group]) : '';
    const app = AppServices.instance;
    app.taskListPreferences.rememberGroupView(app.auth.cacheAccountId, device, group);
  }

  private refreshTeammates(): void {
    this.reconcileGroupDirectory();
    void AppServices.instance.cloudChat.prepare().then(store => store.loadConversations()).catch((): void => {});
    void this.drainTeammateReads();
    for (const device of AppServices.instance.tasks.deviceList) {
      if (device.online && device.remoteControlEnabled) this.scheduleTeammateRead(device.deviceId);
    }
  }

  private scheduleTeammateRead(device: string): void {
    if (!this.pageActive || !AppServices.instance.appInForeground || this.connectionStatus !== 'online'
      || !this.teammateDeviceOnline(device)) return;
    if (this.rosterReadInFlight.has(device)) {
      this.rosterReadInFlight.set(device, true);
      return;
    }
    if (this.rosterTimers.has(device) || this.rosterQueue.has(device)) return;
    // Merge bursts over 250ms and keep one follow-up if the host changes during the read.
    const timer = setTimeout(() => {
      this.rosterTimers.delete(device);
      this.rosterQueue.add(device);
      void this.drainTeammateReads();
    }, 250);
    this.rosterTimers.set(device, timer);
  }

  private async drainTeammateReads(): Promise<void> {
    if (this.rosterDraining) return;
    this.rosterDraining = true;
    try {
      while (this.rosterQueue.size > 0 && this.pageActive && AppServices.instance.appInForeground) {
        const next = this.rosterQueue.values().next();
        if (next.done) break;
        this.rosterQueue.delete(next.value);
        await this.readTeammates(next.value);
      }
    } finally {
      this.rosterDraining = false;
    }
  }

  private async readTeammates(device: string): Promise<void> {
    if (!this.pageActive || !AppServices.instance.appInForeground || this.connectionStatus !== 'online'
      || !this.teammateDeviceOnline(device)) return;
    const services = AppServices.instance;
    const epoch = services.auth.sessionEpoch;
    const lifecycle = this.pageLifecycleGeneration;
    const displayCache = services.teammateDisplay();
    const displayGeneration = displayCache?.revision;
    this.rosterReadInFlight.set(device, false);
    try {
      const rows = await services.teammateRoster.list(device);
      if (!this.pageActive || lifecycle !== this.pageLifecycleGeneration
        || epoch !== services.auth.sessionEpoch || this.connectionStatus !== 'online'
        || displayGeneration !== services.teammateDisplay()?.revision || !this.teammateDeviceOnline(device)) return;
      this.mergeTeammateRoster(device, rows);
      this.openPendingTeammate(device);
      this.followLinkedTeammate(device);
    } catch (_error) {
      // Keep verified rows when a request is interrupted. Old hosts may lack the collection.
    } finally {
      const queued = this.rosterReadInFlight.get(device) === true;
      this.rosterReadInFlight.delete(device);
      if (queued) this.scheduleTeammateRead(device);
    }
  }

  private teammateDeviceOnline(device: string): boolean {
    return AppServices.instance.tasks.deviceList.some((entry: PresenceSnapshot) =>
      entry.deviceId === device && entry.online && entry.remoteControlEnabled);
  }

  private mergeTeammateRoster(device: string, rows: TeammateRosterEntry[]): void {
    const next = AppServices.instance.teammateDisplay()?.replaceDevice(device, rows) ??
      mergeTeammateDisplay(this.teammateRoster, device, rows);
    if (next === this.teammateRoster) return;
    this.teammateRoster = next;
    this.updateTeammateProjection(true);
  }

  private updateTeammateProjection(force: boolean = false): void {
    const services = AppServices.instance;
    const cache = services.teammateDisplay();
    const cacheRevision = cache?.revision ?? -1;
    if (cacheRevision !== this.teammateCacheRevision) {
      this.teammateCacheRevision = cacheRevision;
      this.teammateRoster = cache?.read() ?? [];
      force = true;
    }
    const directoryLoaded = services.tasks.messageSourceDirectoryLoaded;
    if (this.teammateDirectoryKnown !== directoryLoaded) this.teammateDirectoryKnown = directoryLoaded;
    const allowed = new Set<string>();
    const known = new Set<string>();
    for (const device of services.tasks.deviceList) {
      known.add(device.deviceId);
      if (device.remoteControlEnabled) allowed.add(device.deviceId);
    }
    const key = JSON.stringify([directoryLoaded, Array.from(known).sort(), Array.from(allowed).sort()]);
    if (!force && key === this.teammateDevicesKey && (!cache || cache.read() === this.teammateRoster)) return;
    this.teammateDevicesKey = key;
    const start = Date.now();
    cache?.prune(allowed, known, directoryLoaded);
    if (cache) this.teammateRoster = cache.read();
    const cloud = services.cloudChat.store;
    const rows = homeCloudRows(homeTeammates(this.teammateRoster, allowed, known, directoryLoaded),
      cloud?.me?.capabilities?.['companionHome'] === true ? cloud.actors : []);
    rows.sort((a: TeammateRosterEntry, b: TeammateRosterEntry): number =>
      conversationPins.time(b.id, b.deviceId, b) - conversationPins.time(a.id, a.deviceId, a));
    this.pinnedTeammates = rows.filter((row: TeammateRosterEntry): boolean => conversationPins.time(row.id, row.deviceId, row) > 0)
      .map((row: TeammateRosterEntry): string => this.teammateKey(row));
    const byKey = new Map<string, TeammateRosterEntry>();
    this.teammateSessionKeys = new Set<string>();
    for (const row of rows) {
      byKey.set(this.teammateKey(row), row);
      this.teammateSessionKeys.add(row.deviceId + ':' + row.session.id);
    }
    const keys = Array.from(byKey.keys());
    if (keys.length !== this.visibleTeammateKeys.length ||
      keys.some((id: string, index: number): boolean => id !== this.visibleTeammateKeys[index])) this.visibleTeammateKeys = keys;
    this.visibleTeammateByKey = byKey;
    this.visibleTeammates = rows;
    void this.restoreTaskWhenReady?.();
    this.followerRows = homeFollowers(rows);
    this.updatePartnerTasks();
    hilog.debug(0, 'CindyCompanionPerf', 'projection count=%{public}d rows=%{public}d ms=%{public}d',
      ++this.teammateProjectionCount, rows.length, Date.now() - start);
  }

  private updatePartnerTasks(): void {
    const createdInMain = new Set<string>();
    const groups = homePartnerWorkspace(this.entries.filter((entry: TaskListEntry): boolean =>
      isTaskListSession(entry.session)), this.visibleTeammates, createdInMain);
    const identified = new Set<string>();
    const panel: PartnerPanelRow[] = [];
    const alerts: string[] = [];
    const done: string[] = [];
    groups.forEach((rows: TaskListEntry[], owner: string): void => {
      rows.forEach((row: TaskListEntry): void => { if (!createdInMain.has(row.key)) identified.add(row.key); });
      const tasks = partnerPanelRows(owner, rows, (entry: TaskListEntry): TaskRightStatusKind =>
        this.partnerTaskStatusKind(entry));
      if (rows.some((entry: TaskListEntry): boolean => partnerNeedsAction(this.taskRightStatusKind(entry)))) alerts.push(owner);
      if (this.doneKeys(owner, rows).length) done.push(owner);
      panel.push(...tasks);
    });
    if (JSON.stringify(AppStorage.get<PartnerPanelRow[]>(PARTNER_PANEL_ROWS)) !== JSON.stringify(panel)) {
      AppStorage.setOrCreate(PARTNER_PANEL_ROWS, panel);
    }
    this.partnerDone = keepList(this.partnerDone, done);
    this.partnerAlerts = keepList(this.partnerAlerts, alerts);
    this.partnerIdentifiedTasks = keepSet(this.partnerIdentifiedTasks, identified);
    this.groupTasks = keepSet(this.groupTasks, groupAssistantKeys(this.entries, this.hostedGroups, identified));
    this.partnerTaskGroups = keepRows(this.partnerTaskGroups, groups);
    const tasks = new Map<string, TaskListEntry[]>();
    groups.forEach((rows: TaskListEntry[], owner: string): void => {
      tasks.set(owner, partnerHomeTasks(rows, (row: TaskListEntry): InboxSignals => this.inboxSignals(row), this.now));
    });
    this.partnerTasks = keepRows(this.partnerTasks, tasks);
    this.updatePartnerClaims();
  }

  private updatePartnerClaims(): void {
    const claimed = new Set<string>(this.partnerIdentifiedTasks);
    if (!this.teammateCompact) {
      this.partnerTasks.forEach((rows: TaskListEntry[]): void => {
        rows.forEach((row: TaskListEntry): void => { claimed.add(row.key); });
      });
    }
    this.partnerClaimedTasks = keepSet(this.partnerClaimedTasks, claimed);
  }

  private scopedTeammates(): TeammateRosterEntry[] { return this.visibleTeammates; }

  private isTeammateConversation(entry: TaskListEntry): boolean {
    return this.teammateSessionKeys.has(entry.key);
  }

  private companionDeviceLabel(deviceId: string): string {
    const device = this.devices.find((item: PresenceSnapshot) => item.deviceId === deviceId);
    return this.displayDeviceName(deviceId, device?.deviceName ?? '');
  }

  private teammateAvatarOnline(row: TeammateRosterEntry): boolean {
    return this.teammateAvatarOnlineForDevice(row.deviceId);
  }

  private teammateAvatarOnlineForDevice(deviceId: string): boolean {
    return this.connectionStatus === 'online' && this.devices.some((device: PresenceSnapshot) =>
      device.deviceId === deviceId && device.online && device.remoteControlEnabled);
  }

  private teammateOfflineDeviceIds(): string[] {
    // A restored task device starts with online=false, but it is not live presence.
    if (this.connectionStatus !== 'online' || this.networkUnavailable || !this.teammateDirectoryKnown) return [];
    return this.devices.filter((device: PresenceSnapshot): boolean =>
      AppServices.instance.tasks.confirmedComputerOffline(device.deviceId)).map((device: PresenceSnapshot): string => device.deviceId);
  }

  private teammateRunning(row: TeammateRosterEntry): boolean {
    return this.teammateOwnStatus(row) === 'running';
  }

  private teammateKey(row: TeammateRosterEntry): string {
    return homeTeammateKey(row);
  }

  private doneKeys(owner: string, rows: TaskListEntry[]): string[] {
    return rows.filter((entry: TaskListEntry): boolean => this.taskRightStatusKind(entry) === 'done')
      .map((entry: TaskListEntry): string => JSON.stringify([owner, entry.deviceId, entry.session.id,
        entry.session.lastTurnEndedAt || taskActivityAt(entry.session)]))
      .filter((key: string): boolean => !this.acknowledgedDone.includes(key));
  }

  private acknowledgeDone(row: TeammateRosterEntry): void {
    const owner = this.teammateKey(row);
    const keys = this.doneKeys(owner, this.partnerTaskGroups.get(owner) ?? []);
    if (!keys.length) return;
    this.acknowledgedDone = keys.concat(this.acknowledgedDone).slice(0, 500);
    this.updatePartnerTasks();
    void AppServices.instance.privateClientStorage.set('partner.done.' + this.teammatePreferenceOwner, JSON.stringify(this.acknowledgedDone));
  }

  private pinsChanged(): void { this.updateTeammateProjection(true); }

  private toggleCompanionPin(row: TeammateRosterEntry): void {
    void conversationPins.toggle(row.id, row.deviceId, row).catch((): void => {
      uiToast(this.getUIContext(), this.v12String('link162_pinFailed'));
    });
  }

  @Builder
  companionMenu(row: TeammateRosterEntry) {
    Menu() {
      MenuItem({ content: this.pinnedTeammates.includes(this.teammateKey(row)) ? $r('app.string.link162_unpin') : $r('app.string.link162_pin') })
        .enabled(!row.hostPin || this.teammateAvatarOnline(row)).onClick(() => this.toggleCompanionPin(row))
    }
  }

  private openTeammate(row: TeammateRosterEntry): void {
    if (this.bulkMode || !this.pageActive || AppServices.instance.taskAccountTransition.active ||
      !this.visibleTeammateByKey.has(this.teammateKey(row))) return;
    const services = AppServices.instance;
    const start = Date.now();
    const epoch = services.auth.sessionEpoch;
    const lifecycle = this.pageLifecycleGeneration;
    if (row.cloudActorId) {
      this.cloudHistoryId = row.cloudActorId;
      this.cancelDeferredHostedGroupRestore();
      this.cloudHistoryOpen = true;
      this.acknowledgeDone(row);
      return;
    }
    hilog.info(0, 'CindyCompanionPerf', 'open_start');
    if (!services.tasks.seedTeammateSession(row.deviceId, row.session) ||
      epoch !== services.auth.sessionEpoch || lifecycle !== this.pageLifecycleGeneration) {
      hilog.info(0, 'CindyCompanionPerf', 'open_rejected roster_seed');
      uiToast(this.getUIContext(), this.v12String('v138_open_failed'));
      return;
    }
    const entry = homeTeammateTask(row,
      services.tasks.findSessionById(row.session.id, row.deviceId) ?? row.session);
    services.teammateRoster.expectVisible(row);
    if (this.entrySelected(entry)) services.teammateRoster.noteVisible(row.deviceId, row.session.id);
    this.openSession(entry);
    this.acknowledgeDone(row);
    hilog.info(0, 'CindyCompanionPerf', 'open_selected ms=%{public}d', Date.now() - start);
  }

  private threadsAvailable(row: TeammateRosterEntry): boolean {
    return !row.cloudActorId && !!row.session.id && this.teammateAvatarOnline(row);
  }

  private partnerExpandable(key: string): boolean {
    if (this.partnerTasks.get(key)?.length) return true;
    const row = this.visibleTeammateByKey.get(key);
    if (!row || !this.threadsAvailable(row)) return false;
    const topics = this.topicRevision >= 0 ? this.topicReader.topics(key) : undefined;
    if (!topics) return this.collapsedPartners.includes(key);
    return topics.rows().length > 0 || topics.state !== 'loaded';
  }

  private togglePartner(key: string): void {
    uiAnimateState(this.getUIContext(), (): void => {
      this.collapsedPartners = this.collapsedPartners.includes(key)
        ? this.collapsedPartners.filter((item: string): boolean => item !== key) : this.collapsedPartners.concat([key]);
    });
    this.saveCompanionView();
  }

  private togglePartnerFull(key: string): void {
    uiAnimateState(this.getUIContext(), (): void => {
      this.fullPartners = this.fullPartners.includes(key)
        ? this.fullPartners.filter((item: string): boolean => item !== key) : this.fullPartners.concat([key]);
    });
  }

  private partnerRows(): PartnerHomeRow[] {
    return partnerHomeRows(this.partnerKeys(), this.partnerTasks, this.collapsedPartners, this.fullPartners,
      this.visibleTeammates.filter((row: TeammateRosterEntry): boolean => this.threadsAvailable(row))
        .map((row: TeammateRosterEntry): string => this.teammateKey(row)));
  }

  private partnerRowKey(row: PartnerHomeRow): string {
    return row.kind === 'task' ? this.sessionEntryRenderKey('partner', row.entry) : JSON.stringify([row.kind, row.owner]);
  }

  private openCompanionThread(row: TeammateRosterEntry, session: RemoteSession, thread: CompanionThread): void {
    if (this.bulkMode || !this.pageActive || AppServices.instance.taskAccountTransition.active) return;
    const services = AppServices.instance;
    if (!services.tasks.seedTeammateSession(row.deviceId, session)) {
      uiToast(this.getUIContext(), this.v12String('v138_open_failed'));
      return;
    }
    services.teammateRoster.enterTopic(row.deviceId, { botId: row.id, sessionId: thread.sessionId,
      rootSessionId: thread.rootSessionId, rootClientId: thread.rootClientId });
    const entry = new TaskListEntry();
    entry.deviceId = row.deviceId;
    entry.session = session;
    entry.key = row.deviceId + ':' + session.id;
    this.openSession(entry);
  }

  private companionMatches(): boolean {
    return this.partnerKeys(this.searchQuery).length > 0 || this.groupKeys(this.searchQuery).length > 0;
  }

  @Builder
  drawerContent(category: TaskListCategory) {
    Column() {
    Refresh({ refreshing: this.refreshing }) {
      if (this.taskSearchActive()) {
        if (this.taskSearchStatus === 'searching' && this.taskSearchResultsForCategory(category).length === 0
          && !this.companionMatches()) {
          this.buildTaskSearchLoading()
        } else if (this.taskSearchResultsForCategory(category).length === 0 && !this.companionMatches()) {
          this.emptyTaskList()
        } else {
          this.buildTaskSearchEntries(category)
        }
      } else {
        this.buildTaskListEntries(category)
      }
    }
    .onRefreshing((): void => {
      void this.refreshTaskList(true);
    })
    .width('100%')
    .layoutWeight(1)
    .clip(false)
    .backgroundColor(Color.Transparent)
    }.width('100%').height('100%')
  }

  private initialPresentationForPane(pane: ResidentTaskPane): TaskSplitDetailPresentation | undefined {
    const services = AppServices.instance;
    const epoch = services.auth.sessionEpoch;
    if (services.taskAccountTransition.active || !this.paneSelected(pane)
      || pane.key !== residentTaskPaneKey(epoch, pane.deviceId, pane.sessionId)) return undefined;
    return taskSplitPresentationFor(this.routePresentation, epoch, pane.deviceId, pane.sessionId);
  }

  private scheduleAuxPaneChange(key: string, open: boolean, expanded: boolean): void {
    const handler = this.residentBackHandlers.get(key);
    void Promise.resolve().then((): void => {
      if (!this.pageActive || this.residentBackHandlers.get(key) !== handler) return;
      if (open) this.expandedAuxByPane.set(key, expanded);
      else this.expandedAuxByPane.delete(key);
      this.updateKeyboardAvoidance();
    });
  }

  @Builder
  detailPane() {
    Stack() {
      ForEach(this.residentPanes, (pane: ResidentTaskPane) => {
        // 定位目标与版本号从父级 @State 读取：同 key 复用实例时，替换 pane 对象不会重新执行这里。
        OrcaTaskDetail({
          routeVisit: this.routeVisit,
          registerSplitDetail: (detail: OrcaTaskDetail | undefined): void => {
            if (detail) this.routeDetails.set(pane.key, detail);
            else this.routeDetails.delete(pane.key);
          },
          registerBack: (handler: (() => boolean) | undefined): void => {
            if (handler) this.residentBackHandlers.set(pane.key, handler);
            else {
              this.residentBackHandlers.delete(pane.key);
              const presentation = this.routePresentation;
              void Promise.resolve().then((): void => {
                if (!this.pageActive || this.residentBackHandlers.has(pane.key)) return;
                this.expandedAuxByPane.delete(pane.key);
                if (presentation !== undefined && presentation === this.routePresentation && pane.key === residentTaskPaneKey(
                  presentation.accountEpoch, presentation.deviceId, presentation.sessionId,
                )) this.routePresentation = undefined;
              });
            }
          },
          // Keep the same snapshot until the matching detail is ready; the detail applies it once.
          initialPresentation: this.initialPresentationForPane(pane),
          paneDeviceId: pane.deviceId,
          onCompanionDeleted: (): void => {
            if (!this.paneSelected(pane)) return;
            this.setSelectedTask('', '', '');
            this.updateKeyboardAvoidance();
          },
          onAuxPaneChange: (open: boolean, expanded: boolean): void => {
            this.scheduleAuxPaneChange(pane.key, open, expanded);
          },
          onStartupPositioned: this.splashPhase === 'waiting' ? (): void => {
            if (this.paneSelected(pane)) coldStartup.release();
          } : undefined,
          passiveRestore: this.paneSelected(pane) && this.passiveRestore,
          onReadingInteraction: (): void => this.confirmRestoredView(),
          showListToggle: true,
          onCompactBack: (): void => this.toggleListPane(),
          allowSideBySide: this.paneLayout().allowSideBySide,
          paneSessionId: pane.sessionId,
          paneMessageClientId: this.paneSelected(pane) ? this.selectedMessageClientId : '',
          paneMessageRevision: this.paneSelected(pane) ? this.selectedMessageRevision : 0,
          archiveSelected: this.paneSelected(pane),
          archiveUndoInList: this.listPaneShown(),
          paneActive: this.paneSelected(pane) && this.restingPane !== pane.key,
          paneComposerBottomInset: this.detailComposerBottomInset(),
          paneKeyboardInset: this.detailKeyboardInset(),
          folderBottomInset: this.horizontalFoldRegionUsable() && !this.foldUsesLowerRegion() ? 0 : this.windowMetrics.bottomInset,
        })
          .width('100%')
          .height('100%')
          .transition(uiRevealTransition())
          .visibility(this.paneSelected(pane) ? Visibility.Visible : Visibility.Hidden)
          .hitTestBehavior(this.paneSelected(pane) ? HitTestMode.Default : HitTestMode.None)
          .accessibilityLevel(this.paneSelected(pane) ? 'auto' : 'no-hide-descendants')
      }, (pane: ResidentTaskPane) => pane.key)
      ForEach(this.chatDetailRequest ? [this.chatDetailRequest] : [], (request: HomeModuleRequest) => {
        HomeModulePanel({ request: request, conversationDetail: true, conversationKeyboardInset: this.detailKeyboardInset(),
          conversationBottomInset: this.detailComposerBottomInset(), localCompanions: this.scopedTeammates(),
          registerBack: (handler: (() => boolean) | undefined): void => {
            if (handler || !this.chatDetailRequest || this.chatDetailRequest.presentationId === request.presentationId) {
              this.chatDetailBack = handler;
            }
          },
          onClose: (): void => {
            if (this.chatDetailRequest?.presentationId === request.presentationId) this.closeChatDetail();
          }, passiveGroupRestore: this.groupRestorePending(request),
          onRestoredInteraction: (): void => this.confirmGroupRestore(request.presentationId),
          onUnavailableRestore: (): void => this.unavailableGroupRestore(request.presentationId),
          onToggleConversationDrawer: (): void => this.toggleListPane(),
          onGroupSelection: (device: string, group: string): void => {
            if (this.chatDetailRequest?.presentationId !== request.presentationId) return;
            request.returnGroup = undefined;
            this.selectGroupDetail(device, group);
          },
          onLocalCompanion: (entry: TeammateRosterEntry): void => this.openTeammate(entry),
          onChooseComputer: (): void => this.openDeviceScopeMenu(),
          onOpenTask: (device: string, session: string, message?: string): void => {
            this.setSelectedTask(device, session, message ?? '');
            this.showSelectedTask();
          },
        }).width('100%').height('100%')
          .transition(uiRevealTransition())
          .onAreaChange((_old: Area, area: Area) => {
            if (this.splashPhase === 'waiting' && Number(area.height) > 0) coldStartup.release();
          })
      }, (request: HomeModuleRequest): string => String(request.presentationId))
    }
    .width('100%')
    .height('100%')
    .parallelGesture(TapGesture().onAction(() => {
      if (!this.passiveRestore) return;
      const visit = this.selectedMessageRevision;
      setTimeout(() => {
        if (!this.listPaneShown() && visit === this.selectedMessageRevision) this.confirmRestoredView();
      }, 0);
    }))
    .onKeyEvent((): boolean => { this.confirmRestoredView(); return false; })
    .id('home-task-detail')
    .focusable(true)
  }

  @Builder
  pageHeader() {
    Row({ space: 2 }) {
      Button() {
        Row({ space: 6 }) {
          Text(this.selectedDeviceLabel())
            .fontSize(readingFont(UI_FONT_TITLE_S, this.readingSize))
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
            .fontColor([$r('app.color.text_secondary')])
        }
        .width('100%').justifyContent(FlexAlign.Start)
      }
      .type(ButtonType.Normal)
      .id('home-task-scope')
      .layoutWeight(1)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .padding(0)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .accessibilityText(this.selectedDeviceLabel())
      .onClick(() => {
        this.openDeviceScopeMenu();
      })
      .bindMenu(this.scopeMenuOpen, this.scopeMenuContent(),
        uiMenuOptions((): void => { this.scopeMenuOpen = false; }, Placement.BottomLeft, 'scope-menu'))

      this.sortHeaderButton()
      this.headerSymbolButton($r('sys.symbol.magnifyingglass'), () => this.toggleSearch(), this.v12String('v138_search'))
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: LIST_INSET, right: LIST_INSET, bottom: 8 })
  }

  @Builder
  headerSymbolButton(symbol: Resource, action: () => void, accessibilityLabel: string = '') {
    UiIconButton({ glyph: symbol, label: accessibilityLabel, localGlass: true, glassUnderlay: DRAWER_GLASS_LEVEL, onAction: action })
  }

  /** 排序按钮：系统操作菜单（见 docs/overlay-standard.md §3.1），无自绘遮罩。 */
  @Builder
  sortHeaderButton() {
    UiIconButton({
      glyph: $r('sys.symbol.slider_horizontal_2'),
      label: this.v12String('v138_sort'),
      localGlass: true, glassUnderlay: DRAWER_GLASS_LEVEL,
      onAction: () => this.openSortMenu(),
    })
    .bindMenu(this.sortMenuOpen, this.sortMenuContent(),
      uiMenuOptions((): void => { this.sortMenuOpen = false; }, Placement.BottomRight, 'sort-menu'))
  }

  private syncSlowDevices(): void {
    const slow = this.devices.filter((peer: PresenceSnapshot): boolean => peer.online && peer.remoteControlEnabled
      && AppServices.instance.isDeviceSlow(peer.deviceId)).map((peer: PresenceSnapshot): string => peer.deviceId);
    if (slow.join('\n') !== this.slowDevices.join('\n')) this.slowDevices = slow;
  }

  private selectedConnectionNotice(): HomeConnectionNotice {
    const id = this.selectedDeviceId;
    const device = this.devices.find((peer: PresenceSnapshot): boolean => peer.deviceId === id);
    return homeConnectionNotice(this.connectionStatus, this.networkUnavailable, id, device?.deviceName ?? '',
      AppServices.instance.tasks.confirmedComputerOffline(id), id ? this.slowDevices.includes(id)
        : this.slowDevices.length > 0 && !this.devices.some((peer: PresenceSnapshot): boolean =>
          peer.online && peer.remoteControlEnabled && !this.slowDevices.includes(peer.deviceId)));
  }

  @Builder
  connectionBanner() {
    Row({ space: 8 }) {
      Circle()
        .width(8)
        .height(8)
        .fill(this.connectionStatus === 'connecting'
          ? readingStatusColor('attention', this.friendlyStatus, $r('app.color.warn'))
          : readingStatusColor('error', this.friendlyStatus, $r('app.color.text_tertiary')))
      Text(this.selectedConnectionNotice().kind === 'slow' ? this.v12String('v171_slowTitle') : this.v12String('v143_computer_offline', this.selectedConnectionNotice().deviceName
        || this.v12String('v134_unnamed_computer')))
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(36)
    .padding({ left: LIST_INSET, right: LIST_INSET })
    .border({ width: { bottom: 1 }, color: { bottom: $r('app.color.border') } })
  }

  @Builder
  taskSearchField() {
    Row({ space: 8 }) {
      Search({ placeholder: $r('app.string.v12_search_placeholder'), value: this.searchQuery })
        .textFont({ size: UI_FONT_SECONDARY })
        .placeholderFont({ size: UI_FONT_SECONDARY })
        .fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_secondary'))
        .caretStyle({ color: $r('app.color.accent') })
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .backgroundColor(Color.Transparent)
        .layoutWeight(1)
        .height(UI_TOUCH_TARGET_MIN)
        .onFocus((): void => { this.listSearchFocused = true; this.updateKeyboardAvoidance(); })
        .onBlur((): void => { this.listSearchFocused = false; this.updateKeyboardAvoidance(); })
        .onChange((value: string) => {
          this.searchQuery = value;
          if (value.length === 0) {
            this.cancelTaskSearch();
          } else {
            this.scheduleTaskSearch();
          }
          this.ensureWideSelection();
          this.persistPreferences();
        })
      if (this.taskSearchStatus === 'searching') {
        LoadingProgress().width(UI_ICON_SIZE_COMPACT).height(UI_ICON_SIZE_COMPACT)
          .color($r('app.color.text_secondary')).accessibilityText($r('app.string.v12_searching_tasks'))
      }
      this.taskSearchFilterButton()
    }
    .width('calc(100% - 32vp)')
    .height(44)
    .margin({ left: LIST_INSET, right: LIST_INSET, bottom: 6 })
    .padding({ right: 8 })
    .backgroundColor($r('app.color.bg_chip'))
    .borderRadius(UI_RADIUS_PILL)
    .transition(uiRevealTransition())
  }

  @Builder
  taskSearchFilterButton() {
    Button() {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
          .fontSize(16)
          .fontColor([$r('app.color.text_secondary')])
        if (this.taskSearchFilterCount() > 0) {
          Circle()
            .width(6)
            .height(6)
            .fill($r('app.color.accent'))
            .position({ x: 12, y: 1 })
        }
      }
      .width(24)
      .height(24)
    }
    .type(ButtonType.Circle)
    .width(UI_TOUCH_TARGET_MIN)
    .height(UI_TOUCH_TARGET_MIN)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .accessibilityText($r('app.string.v12_search_filter'))
    .onClick(() => this.openTaskSearchFilter())
    .bindContentCover($$this.taskSearchFilterOpen, this.taskSearchFilterSheetOverlay(), uiWindowPaneSheetOptions((): void => this.closeTaskSearchFilter()))
  }

  @Builder
  communicationSectionTitle(title: string) {
    UiPanelHeading({ heading: title })
  }

  /**
   * 「伙伴」标题行：右侧「+」对齐 Mobile HomeTeammatesSection 的新建入口
   * （新建伙伴 / 新建群聊 / 加入群聊）。新建伙伴可选的电脑与新建群聊同一口径（在线且可控制）；
   * 不支持新建伙伴的旧版电脑由表单里的提示说明。
   */
  private teammateOwnStatus(row: TeammateRosterEntry): TaskRightStatusKind {
    let base: TaskRightStatusKind = 'time';
    if (this.teammateAvatarOnline(row)) {
      const starting = AppServices.instance.tasks.isSessionStarting(row.session.id, row.deviceId);
      const activity = starting ? null : AppServices.instance.tasks.getLiveActivity(row.session.id, row.deviceId);
      base = resolvePartnerTaskStatus(activity?.phase ?? '', activity?.attention === true,
        AppServices.instance.interactions.getPending(row.session.id, row.deviceId).length,
        starting || activity?.phase === 'running' || row.running || AppServices.instance.messages.isSessionRunning(row.session.id, row.deviceId));
    }
    return base;
  }

  private teammateStatus(row: TeammateRosterEntry): TaskRightStatusKind {
    return aggregatePartnerTaskStatus(this.teammateOwnStatus(row), (this.partnerTaskGroups.get(homeTeammateKey(row)) ?? [])
      .map((entry: TaskListEntry): TaskRightStatusKind => this.partnerTaskStatusKind(entry)));
  }

  private teammateStatusLabel(row: TeammateRosterEntry): string {
    if (this.teammateOfflineDeviceIds().includes(row.deviceId)) return ', ' + this.v12String('v138_offline');
    const kind = this.teammateStatus(row);
    const status = taskRightStatusLabelKey(kind === 'done' && !this.partnerDone.includes(this.teammateKey(row)) ? 'time' : kind);
    if (status) return ', ' + this.v12String(status);
    if (row.unreadCount() > 0) return ', ' + this.v12String('v138_unread');
    return '';
  }

  @Builder
  teammateSection() {
    ListItem() { this.teammateSectionHeader() }
    if (this.teammateCompact) {
      ListItem() {
        CompanionStrip({ opening: this.opening, openingKey: this.openingKey,
          onlineDeviceIds: this.connectionStatus === 'online' ? this.devices.filter((device: PresenceSnapshot): boolean =>
            device.online && device.remoteControlEnabled).map((device: PresenceSnapshot): string => device.deviceId) : [],
          offlineDeviceIds: this.teammateOfflineDeviceIds(),
          alerts: this.partnerAlerts, completedKeys: this.partnerDone, pinnedKeys: this.pinnedTeammates,
          togglePin: (row: TeammateRosterEntry): void => this.toggleCompanionPin(row),
          statusLabel: (row: TeammateRosterEntry): string => this.teammateStatusLabel(row),
          open: (row: TeammateRosterEntry): void => this.openTeammate(row),
          keys: this.partnerKeys(),
          byKey: this.visibleTeammateByKey,
        })
      }.transition(uiRevealTransition())
    } else if (!this.visibleTeammates.length) {
      ListItem() {
        Text(this.v12String('v138_no_teammates')).fontSize(13).fontColor($r('app.color.text_secondary'))
          .width('100%').padding({ left: LIST_INSET + 14, right: LIST_INSET + 14, top: 8, bottom: 12 })
      }
    } else {
      ForEach(this.partnerRows(), (row: PartnerHomeRow) => {
        if (row.kind === 'partner') {
          ListItem() { this.partnerEntry(row.owner, true) }.transition(uiRevealTransition())
        } else if (row.kind === 'task') {
          ListItem() {
            Column() { this.sessionEntry(row.entry, true) }.width('100%').padding({ left: DRAWER_COMPANION_TASK_INSET })
          }.swipeAction({ start: { builder: () => { this.swipePinAction(row.entry) } },
            end: { builder: () => { this.swipeArchiveAction(row.entry) } }, edgeEffect: SwipeEdgeEffect.Spring })
        } else if (row.kind === 'more') {
          ListItem() { this.partnerMoreButton(row.owner) }
        } else {
          ListItem() { this.partnerTopics(row.owner) }
        }
      }, (row: PartnerHomeRow): string => this.partnerRowKey(row))
    }
  }

  @Builder
  partnerMoreButton(key: string) {
    UiActionButton({ compact: true,
      label: this.fullPartners.includes(key) ? $r('app.string.g2_show_less') : $r('app.string.g2_show_more'),
      onAction: (): void => this.togglePartnerFull(key) })
      .margin({ left: DRAWER_COMPANION_NAME_START - UI_SPACE_INLINE })
  }

  @Builder
  partnerTopics(key: string) {
    if (this.visibleTeammateByKey.has(key)) {
      this.partnerTopicList({ row: this.visibleTeammateByKey.get(key) as TeammateRosterEntry })
    }
  }

  @Builder
  partnerTopicList($$: DrawerTeammateBinding) {
    CompanionThreadList({ reader: this.topicReader, topicKey: this.teammateKey($$.row), deviceId: $$.row.deviceId, botId: $$.row.id,
      rootSessionId: $$.row.session.id, now: this.now, active: this.drawerProgress === 1, readRevision: this.topicRevision,
      hasTasks: (this.partnerTasks.get(this.teammateKey($$.row)) ?? []).length > 0,
      refreshKey: [$$.row.topicUnreadCount, $$.row.replyAt, $$.row.preview].join(':'),
      onOpen: (session: RemoteSession, thread: CompanionThread): void => this.openCompanionThread($$.row, session, thread) })
  }

  @Builder
  groupSection() {
    ListItem() { this.groupSectionHeader() }
    if (this.groupsOpen) {
      ForEach(this.groupKeys(), (key: string) => {
        ListItem() { this.groupEntry(key) }.transition(uiRevealTransition())
      }, (key: string): string => key)
    }
  }

  @Builder
  drawerHeaderTail($$: DrawerHeaderBinding) {
    Row({ space: UI_SPACE_INLINE }) {
      Text(String($$.count)).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_tertiary'))
        .constraintSize({ minWidth: DRAWER_HEADER_COUNT_MIN_WIDTH }).textAlign(TextAlign.End)
      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')]).width(UI_ICON_SIZE_COMPACT)
        .rotate({ angle: $$.open ? this.projectFolderExpandedAngle() : 0 })
        .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_MOVE })
        .accessibilityLevel('no')
    }
  }

  @Builder
  groupSectionHeader() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.message_on_message')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')]).width(UI_ICON_SIZE_STANDARD)
      Text($r('app.string.v172_group_chats'))
        .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      CompanionCreateMenu({
        groupHosts: this.companionGroupHosts(),
        onCreateGroup: (deviceId: string): void => this.openGroupCreate(deviceId),
        onJoinGroup: (link: string): void => this.openGroupInvitation(link),
      })
      this.drawerHeaderTail({ count: this.visibleGroupMap.size, open: this.groupsOpen })
    }
    .width('100%')
    .constraintSize({ minHeight: DRAWER_GROUP_MIN_HEIGHT })
    .padding({ left: LIST_INSET, right: LIST_INSET })
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick((): void => this.toggleGroups())
  }

  @Builder
  groupEntry(key: string) {
    if (this.visibleGroupMap.has(key)) {
      this.drawerGroupRow({ row: this.visibleGroupMap.get(key) as HomeGroupRow })
    }
  }

  @Builder
  teammateAddMenu() {
    CompanionCreateMenu({
      companionHosts: this.companionGroupHosts(),
      onCreateCompanion: (deviceId: string, botId: string): void => this.companionCreated(deviceId, botId),
    })
  }

  @Builder
  teammateSectionHeader() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.person_2')).fontSize(UI_ICON_SIZE_COMPACT).fontColor([$r('app.color.text_secondary')]).width(UI_ICON_SIZE_STANDARD)
      Text($r('app.string.v160_home_partners'))
        .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        .accessibilityDescription(this.v12String(this.teammateCompact ? 'home_companion_expand' : 'home_companion_compact'))
        .onClick(() => this.toggleTeammateView())
      this.teammateAddMenu()
      Row() {
        this.drawerHeaderTail({ count: this.visibleTeammates.length, open: !this.teammateCompact })
      }.constraintSize({ minHeight: UI_TOUCH_TARGET_MIN }).focusable(true)
        .accessibilityText(this.v12String(this.teammateCompact ? 'home_companion_expand' : 'home_companion_compact'))
        .onClick(() => this.toggleTeammateView())
    }
    .width('100%')
    .constraintSize({ minHeight: DRAWER_GROUP_MIN_HEIGHT })
    .padding({ left: LIST_INSET, right: LIST_INSET })
  }

  @Builder
  partnerEntry(key: string, listed: boolean) {
    if (this.visibleTeammateByKey.has(key)) {
      this.teammateIdentityRow({ row: this.visibleTeammateByKey.get(key) as TeammateRosterEntry, listed: listed })
    }
  }

  @Builder
  teammateIdentityRow($$: DrawerTeammateBinding) {
    DrawerCompanionRow({ opening: this.opening, openingKey: this.openingKey, rowKey: this.teammateKey($$.row), title: $$.row.name, deviceLabel: this.companionDeviceLabel($$.row.deviceId),
      preview: this.teammateRunning($$.row) ? $r('app.string.teammate_activity_running') : $$.row.preview,
      pinned: this.pinnedTeammates.includes(this.teammateKey($$.row)),
      selected: this.chatDetailRequest === null && this.selectedSessionDeviceId === $$.row.deviceId && this.selectedSessionId === $$.row.session.id,
      teammate: $$.row, avatarOnline: this.teammateAvatarOnline($$.row),
      avatarDimmed: this.teammateOfflineDeviceIds().includes($$.row.deviceId),
      avatarStatusColor: this.partnerAlerts.includes(homeTeammateKey($$.row)) ? $r('app.color.project_icon_yellow') :
        this.partnerDone.includes(homeTeammateKey($$.row)) ? this.taskStatusTint('done') : undefined,
      avatarStatusLabel: this.teammateStatusLabel($$.row),
      onOpen: (): void => this.openTeammate($$.row),
      expandable: $$.listed === true && this.partnerExpandable(this.teammateKey($$.row)),
      expanded: !this.collapsedPartners.includes(this.teammateKey($$.row)),
      onToggle: (): void => this.togglePartner(this.teammateKey($$.row)),
    }).bindContextMenu(this.companionMenu($$.row), ResponseType.LongPress)
  }

  @Builder
  groupPinMenu(group: HomeGroupRow) {
    Menu() {
      MenuItem({ content: this.groupPinTime(group) > 0 ? $r('app.string.link162_unpin') : $r('app.string.link162_pin') })
        .onClick((): void => {
          this.taskMenuKey = '';
          void conversationPins.toggle(group.id, group.deviceId).catch((): void => {
            uiToast(this.getUIContext(), this.v12String('link162_pinFailed'));
          });
        })
    }
  }

  private groupPreview(group: HomeGroupRow): string {
    return homeTitleOnly(this.currentHomeFilters(), this.showInbox(), false, this.pinnedView) ? '' : taskPreviewText(group.preview ?? '');
  }

  @Builder
  drawerGroupRow($$: DrawerGroupBinding) {
    Row({ space: 10 }) {
      if (this.currentHomeFilters().includes('info:agent') || !this.currentHomeFilters().includes('info:noProject')) {
        SymbolGlyph($r('sys.symbol.ellipsis_message')).fontSize(20).fontColor([$r('app.color.text_secondary')]).width(24)
      }
      Column({ space: 4 }) {
        Row({ space: 10 }) {
          Text($$.row.title)
            .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
            .maxLines(1).wordBreak(WordBreak.BREAK_ALL).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
          if (!this.currentHomeFilters().includes('info:noTime')) {
            Text(taskRelativeTime($$.row.timestamp > 0 ? new Date($$.row.timestamp).toISOString() : '', this.now))
              .fontSize(11).lineHeight(16).fontColor($r('app.color.text_tertiary'))
          }
          if (!this.groupPreview($$.row)) {
            HomeGroupBadge({ group: $$.row })
          }
        }.width('100%')
        if (this.groupPreview($$.row)) {
          Row({ space: 10 }) {
            Text(this.groupPreview($$.row))
              .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
              .maxLines(1).wordBreak(WordBreak.BREAK_ALL).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            HomeGroupBadge({ group: $$.row })
          }.width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .opacity(this.openingKey === $$.row.key() ? HOME_OPEN_CONTENT_OPACITY : 1)
      if (!this.bulkMode) {
        UiIconButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: this.v12String('home_list_more'),
          onAction: (): void => { this.taskMenuKey = $$.row.key(); } })
          .bindMenu(this.taskMenuKey === $$.row.key(), this.groupPinMenu($$.row),
            uiMenuOptions((): void => { if (this.taskMenuKey === $$.row.key()) this.taskMenuKey = ''; }, Placement.BottomRight))
      }
    }
    .width('auto')
    .constraintSize({ minHeight: this.groupPreview($$.row) ? 72 : UI_TOUCH_TARGET_MIN + 2 * UI_SPACE_TIGHT })
    .padding({ left: 14, right: 14, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
    .margin({ left: DRAWER_ROW_MARGIN, right: DRAWER_ROW_MARGIN })
    .backgroundColor(this.selectedGroupKey === $$.row.key() ? surfaceSelectionFill(true) : Color.Transparent)
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .focusable(true)
    .accessibilitySelected(this.selectedGroupKey === $$.row.key())
    .bindContextMenu(this.groupPinMenu($$.row), ResponseType.LongPress)
    .onTouch((event: TouchEvent) => this.opening.touch($$.row.key(), event.type))
    .onClick(() => this.opening.open(this.getUIContext(), $$.row.key(), (): void => this.openDrawerGroup($$.row)))
  }

  private openAutomationPlans(): void {
    const request = new HomeModuleRequest();
    request.kind = 'automations';
    this.newSessionDraftOpen = false;
    this.setDrawer(false);
    this.openHomeModule(request);
  }

  @Builder
  buildTaskListEntries(category: TaskListCategory) {
    // 滑动只负责露出操作按钮；不要配置 actionAreaDistance / onAction，
    // 避免长距离滑动松手时直接置顶或归档，所有操作都必须由按钮点击触发。
    List({ scroller: this.projectsScroller }) {
      this.teammateSection()
      ListItem() { this.projectGroupDivider() }
      this.groupSection()
      ListItem() { this.projectGroupDivider() }
      if (this.pinnedEntries(category).length > 0) {
          ListItem() {
            Row() {
              Column() {
                this.sectionHeader({
                  title: this.v12String('v160_home_pin_title'),
                  count: `${this.pinnedEntries(category).length}`,
                  icon: $r('sys.symbol.pin'),
                  action: () => {
                    uiAnimateState(this.getUIContext(), () => {
                      this.pinnedCollapsed = !this.pinnedCollapsed;
                    });
                    this.persistPreferences();
                  },
                })
              }.layoutWeight(1)
              Button({ type: ButtonType.Circle }) {
                SymbolGlyph($r('sys.symbol.ellipsis_circle')).fontSize(20).fontColor([$r('app.color.text_secondary')])
              }.width(44).height(44).backgroundColor(Color.Transparent)
              .accessibilityText($r('app.string.v160_home_pins')).bindMenu(this.pinSettings(),
                uiMenuOptions((): void => {}, Placement.BottomRight, 'pin-settings'))
            }.padding({ right: LIST_INSET })
          }
          if (!this.pinnedCollapsed) {
            ForEach(this.pinnedEntries(category), (entry: TaskListEntry) => {
              ListItem() {
                this.sessionEntry(entry, false)
              }
              .swipeAction({
                start: {
                  builder: () => {
                    this.swipePinAction(entry)
                  },
                },
                end: {
                  builder: () => {
                    this.swipeArchiveAction(entry)
                  },
                },
                edgeEffect: SwipeEdgeEffect.Spring,
              })
            }, (entry: TaskListEntry) => this.sessionEntryRenderKey('pinned', entry))
            .onMove(this.pinnedSort === 'manual' && !this.bulkMode ? (from: number, to: number): void => {
              const row = this.pinnedEntries(category)[from];
              if (row && pinKey(row) === this.draggedPin) this.movePinned(category, from, to);
              this.draggedPin = '';
            } : undefined, { onDragStart: (index: number): void => {
              const row = this.pinnedEntries(category)[index];
              this.draggedPin = row ? pinKey(row) : '';
              operationHaptic('selection');
            } })
          }
        }

      if (category === 'projects' && this.inboxMode) {
        this.inboxList()
      } else {
        this.flatSection({ group: this.flatGroup('automations'), category: 'automations' })
        this.flatSection({ group: this.flatGroup('dialogues'), category: 'dialogues' })
        this.taskFolderRows({ category: category, projection: this.taskFolderProjection(category) })
        ForEach(this.earlierTaskRows(this.selectedDeviceId), (row: EarlierTasksRow) => {
          ListItem() {
            EarlierTasksFooter({ state: row.state,
              deviceName: this.selectedDeviceId ? '' : this.companionDeviceLabel(row.deviceId),
              onLoad: (): void => this.loadEarlierTasks(row.deviceId) })
          }
        }, (row: EarlierTasksRow): string => `earlier:${row.deviceId}:${row.state}`)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .contentEndOffset(UI_SPACE_INLINE + this.drawerKeyboardInset())
    .clip(false)
    .cachedCount(3, true)
    .scrollBar(BarState.Off)
    // Spring 无强度参数；Fade 保留触底反馈，但不会把整列内容明显拉离边界。
    .edgeEffect(EdgeEffect.Fade, { alwaysEnabled: false, effectEdge: EffectEdge.END })
  }

  private flatGroup(category: TaskListCategory): TaskProjectGroup {
    const lists = this.homeLists();
    const known = category === 'dialogues' ? lists.dialogues : lists.automations;
    if (known !== undefined) return known;
    const group = new TaskProjectGroup();
    group.key = 'home:' + category;
    group.entries = category === 'dialogues' ? this.dialogueEntries() :
      this.regularEntries().filter((row: TaskListEntry): boolean => taskListCategory(row.session) === 'automations');
    if (category === 'dialogues') lists.dialogues = group;
    else lists.automations = group;
    return group;
  }

  private collapsedAutomationEntries(entries: TaskListEntry[]): TaskListEntry[] | undefined {
    const asking = entries.find((entry: TaskListEntry): boolean => this.taskRightStatusKind(entry) === 'waiting');
    return asking ? [asking] : undefined;
  }

  @Builder
  flatSection($$: TaskProjectSectionBinding) {
    if ($$.group.entries.length) {
      ListItem() {
        this.sectionHeader({ title: this.v12String($$.category === 'automations' ? 'v12_automation' : 'v138_chats'),
          count: String($$.group.entries.length), stateKey: $$.group.key,
          icon: $$.category === 'automations' ? $r('sys.symbol.bolt') : $r('sys.symbol.ellipsis_message'),
          action: () => this.toggleProject($$.group.key) })
      }
      if (!this.projectCollapsed($$.group.key)) {
        this.taskCategoryRows({ category: $$.category, entries: this.visibleProjectEntries($$.group, $$.group.key) })
        if ($$.group.entries.length > PROJECT_INLINE_LIMIT) {
          ListItem() { this.projectExpansionButton({ group: $$.group, stateKey: $$.group.key }) }
        }
      } else if ($$.category === 'automations' && this.collapsedAutomationEntries($$.group.entries)) {
        this.taskCategoryRows({ category: $$.category, entries: this.collapsedAutomationEntries($$.group.entries) as TaskListEntry[] })
      }
      ListItem() { this.projectGroupDivider() }
    }
  }

  @Builder
  taskFolderRows($$: ScopedTaskFoldersBinding) {
    ForEach($$.projection.groups, (group: TaskProjectGroup) => {
      ListItemGroup() {
        ListItem() {
          this.projectGroupHeader({ group: group, category: $$.category })
        }
        if (!this.projectCollapsed(this.taskFolderStateKey(group, $$.category))) {
          ForEach(this.visibleProjectEntries(group, this.taskFolderStateKey(group, $$.category)), (entry: TaskListEntry) => {
            ListItem() {
              this.sessionEntry(entry, true)
            }
            .swipeAction({
              start: {
                builder: () => {
                  this.swipePinAction(entry)
                },
              },
              end: {
                builder: () => {
                  this.swipeArchiveAction(entry)
                },
              },
              edgeEffect: SwipeEdgeEffect.Spring,
            })
          }, (entry: TaskListEntry) => this.sessionEntryRenderKey('project', entry))
          if (group.entries.length > PROJECT_INLINE_LIMIT) {
            ListItem() {
              Column() { this.projectExpansionButton({ group: group, stateKey: this.taskFolderStateKey(group, $$.category) }) }
                .width('100%').padding({ left: 6, right: 6 })
            }
          }
          if (group.entries.length <= PROJECT_INLINE_LIMIT || this.projectFullyExpanded(this.taskFolderStateKey(group, $$.category))) {
            ForEach(this.earlierTaskRows(group.deviceId), (row: EarlierTasksRow) => {
              ListItem() {
                EarlierTasksFooter({ state: row.state, hinted: false,
                  onLoad: (): void => this.loadEarlierTasks(row.deviceId, group) })
              }
            }, (row: EarlierTasksRow): string => `earlier:${group.key}:${row.deviceId}:${row.state}`)
          }
        }
        if (this.projectCollapsed(this.taskFolderStateKey(group, $$.category)) ||
          group.entries.length <= PROJECT_INLINE_LIMIT) {
          ListItem() {
            this.projectGroupDivider()
          }
        }
      }
    }, (group: TaskProjectGroup) => this.projectGroupRenderKey(group))
    if ($$.projection.ungrouped.length > 0 || this.activeListEntries().length === 0) {
      this.taskCategoryRows({ category: $$.category, entries: $$.projection.ungrouped })
    }
  }

  @Builder
  taskCategoryRows($$: ScopedTaskRowsBinding) {
    if ($$.entries.length > 0) {
      ForEach($$.entries, (entry: TaskListEntry) => {
        ListItem() {
          this.sessionEntry(entry, $$.category === 'dialogues')
        }
        .swipeAction({
          start: {
            builder: () => {
              this.swipePinAction(entry)
            },
          },
          end: {
            builder: () => {
              this.swipeArchiveAction(entry)
            },
          },
          edgeEffect: SwipeEdgeEffect.Spring,
        })
      }, (entry: TaskListEntry) => this.sessionEntryRenderKey($$.category, entry))
    } else {
      ListItem() {
        this.emptyTaskList()
      }
    }
  }

  @Builder
  buildTaskSearchLoading() {
    Column() {
      Text($r('app.string.v12_searching_tasks'))
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({ bottom: 72 })
  }

  @Builder
  buildTaskSearchEntries(category: TaskListCategory) {
    List({ scroller: this.projectsScroller }) {
      ForEach(this.partnerKeys(this.searchQuery), (key: string) => {
        ListItem() { this.partnerEntry(key, false) }
      }, (key: string): string => key)
      ForEach(this.groupKeys(this.searchQuery), (key: string) => {
        ListItem() { this.groupEntry(key) }
      }, (key: string): string => key)
      if (this.taskSearchCoverageLabel().length > 0) {
        ListItem() {
          this.taskSearchCoverageNotice()
        }
      }
      ForEach(this.taskSearchResultsForCategory(category), (result: TaskSearchResult) => {
        ListItem() {
          this.taskSearchResultRow(result)
        }
      }, (result: TaskSearchResult) => this.taskSearchResultRenderKey(result))
    }
    .width('100%')
    .layoutWeight(1)
    .contentEndOffset(UI_SPACE_INLINE + this.drawerKeyboardInset())
    .contentStartOffset(UI_SPACE_PAGE)
    .clip(false)
    .cachedCount(3, true)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Fade, { alwaysEnabled: false, effectEdge: EffectEdge.END })
  }

  @Builder
  taskSearchCoverageNotice() {
    Row() {
      Text($r('app.string.v12_cached_search_only'))
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(30)
    .padding({ left: LIST_INSET, right: LIST_INSET })
  }

  private searchProject(result: TaskSearchResult): TaskProjectGroup {
    const group = new TaskProjectGroup(), entry = new TaskListEntry();
    entry.deviceId = result.deviceId; entry.session = result.session;
    group.deviceId = result.deviceId; group.workingDir = sessionProjectDirectory(result.session);
    group.title = group.workingDir; group.key = result.deviceId + ':' + result.session.id;
    group.entries = [entry]; return group;
  }
  private searchTags(result: TaskSearchResult): TaskTag[] {
    return this.entries.find((entry: TaskListEntry): boolean => entry.deviceId === result.deviceId &&
      entry.session.id === result.session.id)?.session.tags ?? result.session.tags;
  }
  @Builder
  taskSearchResultRow(result: TaskSearchResult) {
    Row({ space: 10 }) {
      this.agentMark(result.session, result.deviceId,
        AppServices.instance.tasks.isSessionStarting(result.session.id, result.deviceId) || AppServices.instance.messages.isSessionRunning(result.session.id, result.deviceId))
      Column({ space: 4 }) {
        Row({ space: 10 }) {
          Text(taskDisplayTitle(result.session))
            .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize))

            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.searchTags(result).length) { TaskTagDots({ tags: this.searchTags(result) }) }
          if (taskRelativeTime(taskActivityAt(result.session), this.now).length > 0) {
            Text(taskRelativeTime(taskActivityAt(result.session), this.now))
              .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
              .fontColor($r('app.color.text_tertiary'))
          }
        }
        .width('100%')
        if (taskPreviewText(result.contentPreview).length > 0) {
          Text(taskPreviewText(result.contentPreview))
            .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))

            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        Text(this.taskSearchResultSubtitle(result))
          .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .wordBreak(WordBreak.BREAK_ALL)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.taskSearchStatusFilter === 'archived' && sessionProjectDirectory(result.session) && !result.session.remoteHostId) {
        UiIconButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: this.v12String('v160_action_restore'),
          onAction: (): void => { this.projectFolderMenuKey = this.searchProject(result).key; } })
          .bindMenu(this.projectFolderMenuKey === this.searchProject(result).key, this.projectFolderMenu(this.searchProject(result)),
            uiMenuOptions((): void => { this.projectFolderMenuKey = ''; }, Placement.BottomRight))
      }
    }
    .width('auto')
    .constraintSize({ minHeight: result.contentPreview.length > 0 ? 78 : 62 })
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .margin({ left: LIST_INSET, right: LIST_INSET, bottom: 8 })
    .backgroundColor(this.selectedSessionDeviceId === result.deviceId
      && this.selectedSessionId === result.session.id
      ? surfaceSelectionFill(true) : Color.Transparent)
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(() => this.openTaskSearchResult(result))
  }

  private taskSearchResultSubtitle(result: TaskSearchResult): string {
    const current = this.devices.find((item: PresenceSnapshot): boolean => item.deviceId === result.deviceId);
    const device = this.displayDeviceName(result.deviceId, current?.deviceName ?? result.deviceName);
    const projectDir = sessionProjectDirectory(result.session);
    const project = result.session.workingDir.length > 0
      ? (this.projectAlias(result.deviceId, projectDir) || taskProjectName(projectDir))
      : taskIsAutomation(result.session)
        ? this.v12String('v12_automation') : this.v12String('v12_dialogue');
    return `${device} · ${project}`;
  }

  private taskSearchResultRenderKey(result: TaskSearchResult): string {
    return JSON.stringify([result.deviceId, result.session.id, this.searchTags(result), this.taskSearchStatusFilter, result.matchKind,
      result.contentMessageClientId, this.taskSearchResultSubtitle(result)]);
  }

  @Builder
  emptyTaskList() {
    Column() {
      UiEmptyState({ heading: this.v12String('v160_home_no_matches'), message: '' })
    }
    .width('100%')
    .constraintSize({ minHeight: 180 })
    .justifyContent(FlexAlign.Center)
    .padding({ left: 24, right: 24 })
  }

  @Builder
  sectionHeader($$: TaskSectionHeaderBinding) {
    Row({ space: 8 }) {
      SymbolGlyph($$.icon)
        .fontSize($$.stateKey ? UI_ICON_SIZE_COMPACT : 16)
        .width($$.stateKey ? UI_ICON_SIZE_STANDARD : undefined)
        .fontColor([$r('app.color.text_secondary')])
      Text($$.title)
        .fontSize(readingFont($$.stateKey ? UI_FONT_LIST_TITLE : UI_FONT_ACTION_SMALL, this.readingSize))
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text($$.count)
        .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
        .fontColor($r('app.color.text_tertiary'))
      this.projectFolderChevron($$.stateKey ?? '')
    }
    .width('100%')
    .constraintSize({ minHeight: $$.stateKey ? DRAWER_GROUP_MIN_HEIGHT : UI_TOUCH_TARGET_MIN })
    .padding({ left: LIST_INSET, right: LIST_INSET })
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick($$.action)
  }

  @Builder
  collapseChevron(collapsed: boolean) {
    SymbolGlyph($r('sys.symbol.chevron_right'))
      .fontSize(12)
      .fontColor([$r('app.color.text_tertiary')])
      .width(16)
      .rotate({ angle: collapsed ? 0 : 90 })
      .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_MOVE })
  }

  /**
   * 任务行：置顶/对话区的独立行与项目组内行共用同一份内容与选中态；
   * inGroup 行通过标题对齐和缩进表达项目层级。
   */
  @Builder
  sessionEntry(entry: TaskListEntry, inGroup: boolean) {
    this.sessionRow(entry, inGroup)
  }

  private isPinnedCard(entry: TaskListEntry): boolean {
    return !this.showInbox() && !!entry.session.pinnedAt && this.pinnedView === 'card';
  }

  @Builder
  sessionRow(entry: TaskListEntry, inGroup: boolean) {
    Row({ space: 10 }) {
      if (this.bulkMode) {
        this.bulkSelectionMark(entry.key)
      } else if (this.currentHomeFilters().includes('info:agent') || entry.session.source === 'plugin-page') {
        this.agentMark(entry.session, entry.deviceId, this.taskRightStatusKind(entry) === 'running')
      } else if (!this.currentHomeFilters().includes('info:noProject')) {
        if (!inGroup && sessionProjectDirectory(entry.session) && this.hasCustomProjectIcon(entry)) {
          this.projectBadge(entry.deviceId, this.rowProjectKey(entry), 24)
        } else if (sessionProjectDirectory(entry.session) || this.partnerClaimedTasks.has(entry.key)
          || (!inGroup && entry.session.workspaceKind === 'dialogue')) {
          SymbolGlyph($r('sys.symbol.ellipsis_message')).fontSize(20).fontColor([$r('app.color.text_secondary')]).width(24)
        }
      }
      Column({ space: 4 }) {
        Row({ space: 10 }) {
          Text(taskDisplayTitle(entry.session))
            .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize))

            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .wordBreak(WordBreak.BREAK_ALL)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.currentHomeFilters().includes('info:agent') && !this.currentHomeFilters().includes('info:noProject')
            && entry.session.workspaceKind !== 'dialogue' && sessionProjectDirectory(entry.session)) {
            this.projectBadge(entry.deviceId, this.rowProjectKey(entry), 16)
          }
          if (entry.session.tags.length) { TaskTagDots({ tags: entry.session.tags }) }
          this.taskMarkAvatar(entry, this.taskMark(entry))
          if (this.rowSlots(entry).showTitleTime && !this.currentHomeFilters().includes('info:noTime')) {
            this.taskRowTime(entry)
          }
          if (this.rowSlots(entry).statusRow === 'title') {
            this.taskRightStatus(entry)
          }
        }
        .width('100%')

        if (this.offlineInbox.find(entry.deviceId, entry.session.id)) {
          Text($r('app.string.v160_action_sync')).fontSize(12).fontColor($r('app.color.text_secondary'))
        }
        if (this.currentHomeFilters().includes('info:pr') &&
          !AppServices.instance.isSharedTaskPeer(entry.deviceId)) {
          SessionPrStrip({ deviceId: entry.deviceId, sessionId: entry.session.id, home: true, updatedAt: entry.session.updatedAt })
        }
        if (this.homeMeta(entry)) {
          Text(this.homeMeta(entry)).fontSize(12).fontColor($r('app.color.text_tertiary'))
            .maxLines(1).wordBreak(WordBreak.BREAK_ALL).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (!this.homeCompact(entry) && taskPreviewText(entry.session.preview).length > 0) {
          Row({ space: 10 }) {
            Text(taskPreviewText(entry.session.preview))
              .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
              .fontColor($r('app.color.text_secondary'))
              .maxLines(this.isPinnedCard(entry) ? 2 : 1)
              .wordBreak(WordBreak.BREAK_ALL)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            this.taskRightStatus(entry)
          }
          .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .opacity(this.openingKey === entry.key ? HOME_OPEN_CONTENT_OPACITY : 1)
      if (!this.bulkMode) {
        UiIconButton({ glyph: $r('sys.symbol.ellipsis_circle'), label: this.v12String('v142_home_task_actions'),
          loading: this.titleGeneratingKey === entry.key,
          loadingLabel: $r('app.string.v142_ai_title_generating'),
          onAction: (): void => { this.taskMenuKey = entry.key; this.loadShortcuts(entry); void this.loadListForkCapability(entry); } })
          .bindMenu(this.taskMenuKey === entry.key, this.taskActionMenu(entry),
            uiMenuOptions((): void => { if (this.taskMenuKey === entry.key) this.taskMenuKey = ''; }, Placement.BottomRight))
      }
    }
    .width('auto')
    .constraintSize({ minHeight: !this.homeCompact(entry) && taskPreviewText(entry.session.preview).length > 0
      ? 72 : UI_TOUCH_TARGET_MIN + 2 * UI_SPACE_TIGHT })
    .padding({ left: 14, right: 14, top: UI_SPACE_TIGHT, bottom: UI_SPACE_TIGHT })
    .margin(inGroup
      ? { left: DRAWER_ROW_MARGIN, right: DRAWER_ROW_MARGIN }
      : { left: LIST_INSET, right: LIST_INSET, top: this.isPinnedCard(entry) ? UI_SPACE_TIGHT : 0,
        bottom: this.isPinnedCard(entry) ? UI_SPACE_TIGHT : 0 })
    .border({ width: this.isPinnedCard(entry) ? GLASS_RIM_WIDTH : 0, color: $r('app.color.border') })
    .backgroundColor(this.entrySelected(entry) || this.selectedEntryKeys.indexOf(entry.key) >= 0
      ? surfaceSelectionFill(true)
      : (this.isPinnedCard(entry) ? $r('app.color.bg_card') : Color.Transparent))
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .gesture(
      entry.session.pinnedAt && this.pinnedSort === 'manual' && !this.bulkMode ? undefined : LongPressGesture({ repeat: false })
        .onAction(() => this.beginBulkSelection(entry)),
    )
    .onTouch((event: TouchEvent) => { if (!this.bulkMode) this.opening.touch(entry.key, event.type); })
    .onClick(() => {
      if (this.bulkMode) this.openSession(entry);
      else this.opening.open(this.getUIContext(), entry.key, (): void => this.openSession(entry));
    })
  }

  private connected(entry: TaskListEntry): boolean {
    return this.connectionStatus === 'online' && !AppServices.instance.localNetworkUnavailable &&
      this.devices.some((row: PresenceSnapshot): boolean => row.deviceId === entry.deviceId && row.online && row.remoteControlEnabled);
  }
  private loadShortcuts(entry: TaskListEntry): void {
    this.actionTarget = entry; this.shortcuts = tagCatalog(entry.deviceId).tags;
    if (!this.connected(entry)) return;
    const req: Record<string, Object> = { 'action': 'get', 'sessionIds': [entry.session.id] };
    const current = (): boolean => this.pageActive && this.actionTarget.key === entry.key;
    void runTags(entry.deviceId, req, current).then((): void => {
      if (current()) this.shortcuts = tagCatalog(entry.deviceId).tags;
    }).catch((): void => {});
  }
  @Builder
  prSheet() {
    Column() {
      SessionPrLinks({ deviceId: this.actionTarget.deviceId, sessionId: this.actionTarget.session.id,
        readOnly: this.actionTarget.session.source === 'review' })
    }.width('100%').padding(16)
  }
  @Builder
  snoozeSheet() {
    TaskSnoozePanel({ confirm: (until: string): void => {
      this.timeSheetOpen = false; void this.inboxAction(this.actionTarget, 'snooze', until);
    } })
  }
  private async inboxAction(entry: TaskListEntry, action: string, until: string | null = null): Promise<void> {
    const completes = action === 'complete';
    if (completes ? this.completing.includes(entry.key) : this.sessionActionBusy) return;
    this.taskMenuKey = '';
    if (action === 'snooze' && !until) { this.actionTarget = entry; this.timeSheetOpen = true; return; }
    const app = AppServices.instance, device = entry.deviceId, id = entry.session.id, scope = app.moduleScope;
    const current = (): boolean => this.pageActive && scope === app.moduleScope;
    const session = app.tasks.findSessionById(id, device) ?? entry.session;
    const epoch = app.tasks.incomingEpoch(device, id);
    const pending = this.inboxGroups().find((section: InboxSection): boolean => section.id === 'pending')?.rows ?? [];
    const index = pending.findIndex((row: TaskListEntry): boolean => row.key === entry.key);
    const following = index >= 0 ? pending.slice(index + 1) : [];
    const advance = this.selectedTaskKey() === entry.key;
    const stays = this.taskRightStatusKind(entry) === 'waiting' || snoozeUntil(entry.session) > this.now;
    if (!completes) this.sessionActionBusy = true;
    else if (!stays) uiAnimateState(this.getUIContext(), (): void => { this.completing = this.completing.concat([entry.key]); });
    let done = false;
    try {
      if (action === 'undo' || !this.connected(entry) || this.offlineInbox.find(device, id)) {
        await this.offlineInbox.queue(device, session, action, until);
      } else if (action !== 'complete') {
        await this.offlineInbox.snooze(device, id, until, current);
      } else if (session.pinnedAt || this.follows.has(entry.key) || this.follows.has(session.canonicalDeviceId + ':' + id)
        || (session.orcaRole === 'lead' && await this.offlineInbox.leadBound(device, id, current))) {
        await this.offlineInbox.markRead(device, id, session, current, epoch);
      } else {
        const patch = new SessionMetaPatch(); patch.status = 'archived'; patch.pinnedAt = null;
        if (!current() || !await this.commitSessionPatch(entry, patch)) return;
        operationHaptic('commit');
      }
      done = true;
      if (current() && advance && completes && !stays) {
        const pendingNow = this.inboxGroups().find((section: InboxSection): boolean => section.id === 'pending')?.rows ?? [];
        const keys = new Set(pendingNow.map((row: TaskListEntry): string => row.key));
        const next = following.find((row: TaskListEntry): boolean => keys.has(row.key) && !this.completing.includes(row.key));
        if (next) this.setSelectedTask(next.deviceId, next.session.id, '', undefined, true);
      }
    } catch (err) {
      if (current() && completes && inboxActivityChanged(err as Error)) {
        void app.tasks.loadSessions(device);
        uiToast(this.getUIContext(), this.v12String('v160_action_new_activity'));
        return;
      }
      if (current()) uiToast(this.getUIContext(), this.v12String(action === 'complete' ? 'v160_action_failed' : 'v160_action_snoozeFailed'));
    } finally {
      if (!completes) {
        if (current()) this.sessionActionBusy = false;
      } else if (!stays) {
        const release = (): void => { this.completing = this.completing.filter((key: string): boolean => key !== entry.key); };
        if (done) release();
        else uiAnimateState(this.getUIContext(), release);
      }
    }
  }
  @Builder
  inboxSwipe(entry: TaskListEntry, action: string) {
    Row() {
      UiActionButton({ label: this.v12String('v160_action_' + action), actionEnabled: action === 'complete' || !this.sessionActionBusy,
        onAction: (): void => { void this.inboxAction(entry, action); } })
    }.padding({ left: LIST_INSET, right: LIST_INSET })
  }
  private canMarkUnread(entry: TaskListEntry): boolean {
    const session = entry.session;
    const app = AppServices.instance;
    const live = app.tasks.getLiveActivity(session.id, entry.deviceId);
    return this.connected(entry) && session.status === 'active' && session.source !== 'plugin-page'
      && !app.isSharedTaskPeer(entry.deviceId) && !app.isSharedTaskPeer(session.canonicalDeviceId)
      && (session.messageCount > 0 || !!session.userSendAt || !!session.lastTurnEndedAt)
      && session.activeTurnStartedAt <= session.lastTurnEndedAt
      && !live?.attention && live?.phase !== 'error' && this.taskRightStatusKind(entry) === 'time';
  }

  private async markUnread(entry: TaskListEntry): Promise<void> {
    this.taskMenuKey = '';
    if (this.sessionActionBusy || !this.canMarkUnread(entry)) return;
    const app = AppServices.instance;
    const scope = app.moduleScope;
    const device = entry.deviceId;
    const id = entry.session.id;
    const previous = app.tasks.getLiveActivity(id, device);
    const current = (): boolean => this.pageActive && scope === app.moduleScope;
    if (this.selectedTaskKey() === entry.key) app.tasks.holdUnread(device, id, true);
    this.sessionActionBusy = true;
    try {
      const result = await app.invokeOwnedModule(device, 'notification:mark-session-unread', [id], undefined, current) as Record<string, Object>;
      if (!current()) return;
      if (!result?.['marked']) {
        app.tasks.holdUnread(device, id, false);
        return;
      }
      app.tasks.applyManualUnread(device, id, readStr(result, 'completionToken'), previous);
    } catch (error) {
      if (current()) {
        app.tasks.holdUnread(device, id, false);
        uiToast(this.getUIContext(), this.v12String(/CHANNEL_NOT_ALLOWED|CHANNEL_UNSUPPORTED|UNSUPPORTED_CHANNEL|No handler registered/i.test(String(error))
          ? 'v162_markUnreadUnsupported' : 'v160_action_failed'));
      }
    } finally {
      if (current()) this.sessionActionBusy = false;
    }
  }

  private async copyTaskLink(entry: TaskListEntry): Promise<void> {
    this.taskMenuKey = '';
    const deviceId = AppServices.instance.isSharedTaskPeer(entry.deviceId) ? entry.deviceId : entry.session.canonicalDeviceId || entry.deviceId;
    const url = buildMobileSessionDeepLink(entry.session.id, { deviceId });
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url));
      uiToast(this.getUIContext(), this.v12String('task_detail_copied'));
    } catch (error) {
      uiToast(this.getUIContext(), this.v12String('v160_action_failed'));
    }
  }

  @Builder
  taskActionMenu(entry: TaskListEntry) {
    Menu() {
      if (this.canMarkUnread(entry)) {
        MenuItem({ content: $r('app.string.v162_markAsUnread') }).onClick(() => { void this.markUnread(entry); })
      }
      MenuItem({ content: $r('app.string.task_detail_copy_link'), symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.link')) })
        .onClick(() => { void this.copyTaskLink(entry); })
      if (this.offlineInbox.find(entry.deviceId, entry.session.id)?.kind === 'complete') {
        MenuItem({ content: $r('app.string.v160_action_undo') }).onClick((): void => { void this.inboxAction(entry, 'undo'); })
      } else if (this.showInbox() && entry.session.status !== 'archived') {
        MenuItem({ content: $r('app.string.v160_action_complete') }).onClick((): void => { void this.inboxAction(entry, 'complete'); })
        MenuItem({ content: $r('app.string.v160_action_snooze') }).onClick((): void => { void this.inboxAction(entry, 'snooze'); })
        if (snoozeUntil(entry.session) > this.now) {
          MenuItem({ content: $r('app.string.v160_action_wake') }).onClick((): void => { void this.inboxAction(entry, 'wake'); })
        }
      }
      if (!AppServices.instance.isSharedTaskPeer(entry.deviceId)) {
        MenuItem({ content: $r('app.string.v160_pr_links') }).onClick((): void => {
          this.taskMenuKey = ''; this.actionTarget = entry; this.prSheetOpen = true;
        })
      }
      if (this.shortcuts.length) {
        MenuItem() {
          TaskTagShortcuts({ shortcuts: this.shortcuts, selected: entry.session.tags, online: this.connected(entry),
            deviceId: entry.deviceId, sessionId: entry.session.id, dismiss: () => { this.taskMenuKey = ''; },
            current: (): boolean => this.pageActive })
        }
      }
      if (entry.session.pinnedAt && this.pinnedSort === 'manual') {
        MenuItem({ content: $r('app.string.v160_home_up') }).enabled(this.canStepPin(entry, -1)).onClick(() => this.stepPinned(entry, -1))
        MenuItem({ content: $r('app.string.v160_home_down') }).enabled(this.canStepPin(entry, 1)).onClick(() => this.stepPinned(entry, 1))
      }
      if (this.canListFork(entry)) {
        MenuItem({ content: $r('app.string.v142_fork_latest') })
          .onClick((): void => { void this.forkListReply(entry); })
      }
      if (this.canGenerateListTitle(entry)) {
        MenuItem({ content: $r('app.string.v142_home_ai_rename') })
          .onClick((): void => { void this.generateListTitle(entry); })
      }
      MenuItem({ content: entry.session.pinnedAt ? '取消置顶' : '置顶' }).enabled(!this.sessionActionBusy)
        .onClick((): void => { this.taskMenuKey = ''; void this.togglePinned(entry); })
      MenuItem({ content: entry.session.status === 'archived' ? '取消归档' : $r('app.string.v139_home_archive') })
        .enabled(!this.sessionActionBusy)
        .onClick((): void => { this.taskMenuKey = ''; void this.archiveOrRestore(entry); })
      MenuItem({ content: $r('app.string.v142_home_select_tasks') })
        .onClick((): void => { this.taskMenuKey = ''; this.beginBulkSelection(entry); })
    }
  }

  @Builder
  bulkSelectionMark(entryKey: string) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.selectedEntryKeys.includes(entryKey)) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(13)
          .fontColor([$r('app.color.chat_cta_text')])
      }
    }
    .width(24)
    .height(24)
    .backgroundColor(this.selectedEntryKeys.includes(entryKey) ? $r('app.color.chat_cta') : Color.Transparent)
    .border({ width: 1, color: this.selectedEntryKeys.includes(entryKey) ? $r('app.color.chat_cta') : $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTROL)
  }

  @Builder
  swipePinAction(entry: TaskListEntry) {
    Column({ space: 4 }) {
      SymbolGlyph($r('sys.symbol.pin'))
        .fontSize(17)
        .fontColor([$r('app.color.chat_cta_text')])
      Text(entry.session.pinnedAt.length > 0 ? '取消置顶' : '置顶')
        .fontSize(11)
        .fontColor($r('app.color.chat_cta_text'))
    }
    .width(76)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.chat_cta'))
    .onClick(() => {
      void this.togglePinned(entry);
    })
  }

  @Builder
  swipeArchiveAction(entry: TaskListEntry) {
    Column({ space: 4 }) {
      SymbolGlyph($r('sys.symbol.archivebox'))
        .fontSize(17)
        .fontColor([$r('app.color.chat_cta_text')])
      Text(entry.session.status === 'archived' ? '取消归档' : '归档')
        .fontSize(11)
        .fontColor($r('app.color.chat_cta_text'))
    }
    .width(76)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.text_secondary'))
    .onClick(() => {
      void this.archiveOrRestore(entry);
    })
  }

  private partnerTaskStatusKind(entry: TaskListEntry): TaskRightStatusKind {
    const app = AppServices.instance;
    const starting = app.tasks.isSessionStarting(entry.session.id, entry.deviceId);
    const activity = starting ? null : app.tasks.getLiveActivity(entry.session.id, entry.deviceId);
    const online = this.teammateAvatarOnlineForDevice(entry.deviceId);
    const status = resolvePartnerTaskStatus(activity?.phase ?? '', activity?.attention === true,
      pendingSessionInterruptionKind(entry.session) === 'awaiting-answer' ? 1 : app.interactions.getPending(entry.session.id, entry.deviceId).length,
      online && (starting || activity?.phase === 'running' || entry.running || app.messages.isSessionRunning(entry.session.id, entry.deviceId)));
    return status === 'time' && activity?.phase === 'completed' ? 'done' : status;
  }

  private taskRightStatusKind(entry: TaskListEntry, now: number = this.now,
    pendingCounts: Map<string, number> = this.orcaQuestions().pendingCounts): TaskRightStatusKind {
    const starting = AppServices.instance.tasks.isSessionStarting(entry.session.id, entry.deviceId);
    const activity = starting ? null : AppServices.instance.tasks.getLiveActivity(entry.session.id, entry.deviceId);
    return resolveTaskRightStatus(
      activity?.phase ?? '',
      activity?.attention === true && (!activity.errorAttention || activity.errorAttention.expiresAt > Math.max(now, Date.now())),
      pendingSessionInterruptionKind(entry.session) === 'awaiting-answer' ? 1 : pendingCounts.get(entry.key)
        ?? AppServices.instance.interactions.getPending(entry.session.id, entry.deviceId).length,
      starting || entry.running || AppServices.instance.messages.isSessionRunning(entry.session.id, entry.deviceId),
    );
  }

  private rowSlots(entry: TaskListEntry): TaskRowRightSlots {
    return resolveTaskRowRightSlots(this.taskRightStatusKind(entry), !this.homeCompact(entry) && taskPreviewText(entry.session.preview).length > 0);
  }

  private taskStatusTint(kind: TaskRightStatusKind): ResourceColor {
    if (kind === 'waiting') return readingStatusColor('awaiting', this.friendlyStatus, $r('app.color.accent'));
    if (kind === 'error') return readingStatusColor('error', this.friendlyStatus, $r('app.color.danger'));
    return readingStatusColor('positive', this.friendlyStatus, $r('app.color.success'));
  }

  @Builder
  taskRowTime(entry: TaskListEntry) {
    Text(taskRelativeTime(this.showInbox() ? inboxActivity(entry.session) : taskActivityAt(entry.session), this.now))
      .fontSize(11)
      .lineHeight(16)
      .fontColor($r('app.color.text_tertiary'))
  }

  @Builder
  taskRightStatus(entry: TaskListEntry) {
    if (this.taskRightStatusKind(entry) !== 'time') {
      Stack({ alignContent: Alignment.Center }) {
        if (this.taskRightStatusKind(entry) === 'running') {
          LoadingProgress()
            .width(15)
            .height(15)
            .color($r('app.color.text_secondary'))
        } else {
          Circle()
            .width(8)
            .height(8)
            .fill(this.taskStatusTint(this.taskRightStatusKind(entry)))
        }
      }
      .width(TASK_STATUS_SLOT)
      .height(TASK_STATUS_SLOT)
      .flexShrink(0)
      .accessibilityGroup(true)
      .accessibilityText(this.v12String(taskRightStatusLabelKey(this.taskRightStatusKind(entry))))
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.scale({ x: 0.6, y: 0.6 }))
        .animation({ duration: UI_MOTION_FAST, curve: Curve.EaseOut }))
    }
  }

  private projectMachineLabel(group: TaskProjectGroup): string {
    const visible: ProjectMachine[] = [];
    const connectionReady = this.connectionStatus === 'online' && !this.networkUnavailable;
    const tasks = AppServices.instance.tasks;
    for (const device of this.devices) {
      const machine = new ProjectMachine();
      machine.deviceId = device.deviceId;
      machine.name = device.deviceName;
      machine.offline = connectionReady && tasks.confirmedComputerOffline(device.deviceId);
      visible.push(machine);
    }
    return projectMachineLabel(group.deviceId, this.selectedDeviceId, visible,
      harmonyV12String(this.getUIContext().getHostContext(), 'v131_offline'), this.v12String('v134_unnamed_computer'));
  }

  private projectNativeKey(group: TaskProjectGroup): string {
    const remote = group.entries[0]?.session.remoteHostId ?? '';
    return remote ? 'remote:' + encodeURIComponent(remote) + ':' + group.workingDir : 'local:' + group.workingDir;
  }
  private rowProjectKey(entry: TaskListEntry): string {
    const remote = entry.session.remoteHostId;
    return (remote ? 'remote:' + encodeURIComponent(remote) + ':' : 'local:') + sessionProjectDirectory(entry.session);
  }

  private hasCustomProjectIcon(entry: TaskListEntry): boolean {
    const key = this.rowProjectKey(entry);
    const icon = AppServices.instance.taskProjectAliases.icon(entry.deviceId, key);
    return !!AppServices.instance.taskProjectAliases.image(entry.deviceId, key)
      || icon.startsWith('symbol:') || icon.startsWith('text:');
  }

  @Builder
  projectBadge(device: string, key: string, size: number) {
    this.projectBadgeContent(AppServices.instance.taskProjectAliases.icon(device, key),
      AppServices.instance.taskProjectAliases.image(device, key), size)
  }

  @Builder
  projectBadgeContent(icon: string, image: string, size: number) {
    if (image) {
      Image(image).width(size).height(size).objectFit(ImageFit.Contain).borderRadius(6)
    } else if (icon.startsWith('symbol:')) {
      ProjectSymbol({ name: icon.split(':')[1],
        symbolColor: parseProjectSymbolIcon(icon)?.color ?? '' }).width(size).height(size)
    } else if (icon.startsWith('text:')) {
      Text(icon.split(':')[1]).width(size).fontSize(size * 0.8).textAlign(TextAlign.Center)
        .fontColor(projectIconForeground(projectIconColorId(icon)))
    } else {
      SymbolGlyph($r('sys.symbol.folder')).fontSize(size * 0.84).fontColor([$r('app.color.text_secondary')]).width(size)
    }
  }

  @Builder
  projectGroupHeader($$: TaskProjectSectionBinding) {
    Row({ space: 8 }) {
      this.projectBadge($$.group.deviceId, this.projectNativeKey($$.group), 24)
      Column({ space: 2 }) {
        Text(AppServices.instance.taskProjectAliases.alias($$.group.deviceId, this.projectNativeKey($$.group)) || $$.group.title)
          .fontSize(readingFont(UI_FONT_LIST_TITLE, this.readingSize))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.projectMachineLabel($$.group).length > 0 ? `${this.projectMachineLabel($$.group)} · ${$$.group.entries.length}`
          : `${$$.group.entries.length}`)
          .fontSize(readingFont(UI_FONT_CAPTION, this.readingSize))
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .padding({ top: 4, bottom: 4 })
      if ($$.category === 'projects') {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.gearshape')).fontSize(16).fontColor([$r('app.color.text_secondary')])
        }.width(44).height(44).backgroundColor(Color.Transparent)
          .accessibilityText(this.v12String('v139_home_project'))
          .onClick((): void => { this.projectFolderMenuKey = $$.group.key; })
          .bindMenu(this.projectFolderMenuKey === $$.group.key, this.projectFolderMenu($$.group),
            uiMenuOptions((): void => {
              if (this.projectFolderMenuKey === $$.group.key) this.projectFolderMenuKey = '';
            }))
      }
      if ($$.category === 'projects' && this.displayedProjectOrderMode() === 'custom') {
        SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
          .fontSize(16)
          .fontColor([$r('app.color.text_tertiary')])
          .opacity(this.projectOrderDraggingKey === $$.group.key ? 0.55 : 1)
      }
      this.projectFolderChevron(this.taskFolderStateKey($$.group, $$.category))
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: LIST_INSET, right: LIST_INSET })
    .backgroundColor($$.category === 'projects' && this.projectOrderDraggingKey === $$.group.key
      ? surfaceSelectionFill(true) : Color.Transparent)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(() => {
      if ($$.category === 'projects' && this.projectOrderSuppressClick) {
        this.projectOrderSuppressClick = false;
        return;
      }
      this.toggleProject(this.taskFolderStateKey($$.group, $$.category));
    })
    .onTouch((event: TouchEvent) => {
      if ($$.category === 'projects') this.handleProjectOrderTouch($$.group, event);
    })
  }

  private projectFolderExpandedAngle(): number {
    return i18n.isRTL(i18n.System.getSystemLocale()) ? -90 : 90;
  }

  @Builder
  projectFolderChevron(stateKey: string) {
    SymbolGlyph($r('sys.symbol.chevron_forward'))
      .fontSize(UI_ICON_SIZE_COMPACT)
      .fontColor([$r('app.color.text_secondary')])
      .width(UI_ICON_SIZE_COMPACT)
      .rotate({ angle: (stateKey ? this.projectCollapsed(stateKey) : this.pinnedCollapsed)
        ? 0 : this.projectFolderExpandedAngle() })
      .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_MOVE })
      .accessibilityLevel('no')
  }

  @Builder
  projectGroupDivider() {
    Divider()
      .strokeWidth(0.5)
      .color($r('app.color.border'))
      .margin({ left: LIST_INSET, right: LIST_INSET })
  }

  @Builder
  projectExpansionButton($$: ProjectExpansionBinding) {
    Button() {
      Row({ space: 6 }) {
        Text(this.projectFullyExpanded($$.stateKey)
          ? $r('app.string.v138_collapse')
          : $r('app.string.home_project_expand_more', $$.group.entries.length - PROJECT_INLINE_LIMIT))
          .fontSize(readingFont(UI_FONT_ACTION_SMALL, this.readingSize))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
        SymbolGlyph(this.projectFullyExpanded($$.stateKey)
          ? $r('sys.symbol.chevron_up')
          : $r('sys.symbol.chevron_forward'))
          .fontSize(UI_ICON_SIZE_COMPACT)
          .fontColor([$r('app.color.text_secondary')])
          .accessibilityLevel('no')
      }.width('100%')
    }
    .width('100%')
    .type(ButtonType.Normal)
    .buttonStyle(ButtonStyleMode.TEXTUAL)
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .padding({ left: 14, right: 14, top: 0, bottom: 0 })
    .onClick(() => this.toggleProjectExpanded($$.stateKey))
  }

  private resetPluginIconOwner(): void {
    const app = AppServices.instance;
    const owner = JSON.stringify([app.auth.sessionEpoch, RelayRoute.instance.generation]);
    if (owner === this.pluginIconOwner) return;
    this.pluginIconOwner = owner;
    this.pluginIconTargets = '';
    this.pluginIconGeneration++;
    this.pluginIconEngines = new Map<string, PluginEngine[]>();
  }

  private prefetchPluginIcons(entries: TaskListEntry[], devices: PresenceSnapshot[]): void {
    const app = AppServices.instance;
    this.resetPluginIconOwner();
    if (!this.pageActive || !app.appInForeground || !app.auth.isLoggedIn || app.taskAccountTransition.active
      || app.client.getStatus() !== 'online') return;
    const online = new Set<string>();
    devices.forEach((device: PresenceSnapshot): void => {
      if (device.online && device.remoteControlEnabled) online.add(device.deviceId);
    });
    const targets = new Set<string>();
    const workers = this.orcaQuestions().visibleWorkers;
    const candidates = entries.filter((entry: TaskListEntry): boolean =>
      this.entryVisibleInList(entry, false, workers) && isPluginEngineSession(entry.session.agentKind, entry.session.providerId));
    candidates.forEach((entry: TaskListEntry): void => {
      if (online.has(entry.deviceId)) targets.add(entry.deviceId);
      // Mobile looks up the task host first. A remotely installed engine may exist
      // only on the execution device, so also hydrate that peer's catalogue.
      const executionDevice = entry.session.agentDeviceId;
      if (executionDevice && executionDevice !== entry.deviceId && online.has(executionDevice)) targets.add(executionDevice);
    });
    const ids = Array.from(targets).sort();
    const signature = JSON.stringify(ids);
    if (signature === this.pluginIconTargets) return;
    this.pluginIconTargets = signature;
    const generation = ++this.pluginIconGeneration;
    void this.loadPluginIcons(ids, generation, candidates);
  }

  private async loadPluginIcons(ids: string[], generation: number, entries: TaskListEntry[]): Promise<void> {
    for (const id of ids) {
      if (generation !== this.pluginIconGeneration) return;
      const engines = await AppServices.instance.pluginEngines.load(id);
      if (generation !== this.pluginIconGeneration) return;
      if (engines.length > 0) {
        const next = new Map<string, PluginEngine[]>(this.pluginIconEngines);
        next.set(id, engines);
        this.pluginIconEngines = next;
      }
    }
    if (generation !== this.pluginIconGeneration || ids.length === 0) return;
    let hostIcons = 0;
    let executionIcons = 0;
    let missingIcon = 0;
    for (const entry of entries) {
      const host = this.pluginIconOnDevice(entry.deviceId, entry.session.providerId);
      if (host) hostIcons++;
      else if (this.pluginIconOnDevice(entry.session.agentDeviceId, entry.session.providerId)) executionIcons++;
      else missingIcon++;
    }
    hilog.debug(0, 'CindyPluginMark', 'catalog_match host=%{public}d execution=%{public}d missing=%{public}d',
      hostIcons, executionIcons, missingIcon);
  }

  private pluginIconOnDevice(deviceId: string, providerId: string): string {
    return findPluginEngine(this.pluginIconEngines.get(deviceId) ?? [], providerId)?.iconDataUrl ?? '';
  }

  private pluginIconUrl(session: RemoteSession, deviceId: string): string {
    return this.pluginIconOnDevice(deviceId, session.providerId)
      || this.pluginIconOnDevice(session.agentDeviceId, session.providerId);
  }

  @Builder
  agentMark(session: RemoteSession, deviceId: string, running: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      if (builtinEngineMark(session.agentKind) !== '') {
        Image(builtinEngineMark(session.agentKind))
          .width(24).height(24).objectFit(ImageFit.Contain)
      } else if (isPluginEngineSession(session.agentKind, session.providerId)) {
        PluginEngineMark({ iconDataUrl: this.pluginIconUrl(session, deviceId),
          markSize: 24, monochrome: true, running: running,
          remoteExecution: !!session.agentDeviceId && session.agentDeviceId !== deviceId })
      } else {
        Text('AI')
          .fontSize(9)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
      }
    }
    .width(28)
    .height(28)
    .backgroundColor(builtinEngineMark(session.agentKind) !== ''
      || isPluginEngineSession(session.agentKind, session.providerId) ? Color.Transparent : $r('app.color.bg_chip'))
    .borderRadius(UI_RADIUS_CONTROL)
  }

  @Builder
  bulkActionBar() {
    Column() {
      Blank().layoutWeight(1).hitTestBehavior(HitTestMode.None)
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Text(`已选 ${this.selectedEntryKeys.length}`)
            .fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          UiIconButton({
            glyph: $r('sys.symbol.ellipsis_circle'),
            label: this.v12String('home_list_more'),
            actionEnabled: !this.sessionActionBusy,
            onAction: (): void => { this.bulkMoreOpen = true; },
          })
          .bindMenu(this.bulkMoreOpen, this.bulkMoreMenu(),
            uiMenuOptions((): void => { this.bulkMoreOpen = false; }, Placement.TopRight))
        }.width('100%')
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
          UiActionButton({ label: $r('app.string.v139_home_cancel'), onAction: () => this.cancelBulkSelection() })
            .margin({ right: 8 })
          UiActionButton({
            label: '删除', kind: UiActionKind.Danger, actionEnabled: !this.sessionActionBusy,
            onAction: () => this.bulkAction('delete'),
          })
        }.width('100%')
      }
      .width('100%')
      .padding(12)
      .attributeModifier(new UiCardSurface(false, true))
    }
    .width('100%').height('100%')
    .padding({ left: 12, right: 12, bottom: 12 })
    .hitTestBehavior(HitTestMode.Transparent)
    .transition(uiOverlayTransition())
  }

  @Builder
  bulkMoreMenu() {
    Menu() {
      MenuItem({ content: '置顶' }).enabled(!this.sessionActionBusy).onClick(() => this.bulkAction('pin'))
      MenuItem({ content: $r('app.string.v139_home_archive') })
        .enabled(!this.sessionActionBusy).onClick(() => this.bulkAction('archive'))
      MenuItem({ content: '取消归档' }).enabled(!this.sessionActionBusy).onClick(() => this.bulkAction('restore'))
    }
  }

  /** 排序菜单：任务排序一组；项目页再加项目排序（组脚说明同步状态）与展开 / 收起全部项目。 */
  @Builder
  sortMenuContent() {
    Menu() {
      if (!this.showInbox()) {
        MenuItemGroup() {
          this.sortMenuItem(this.v12String('v160_mode_recent'), 'recency')
          this.sortMenuItem(this.v12String('v160_mode_alpha'), 'alphabetic')
          this.sortMenuItem(this.v12String('v160_mode_default'), 'default')
        }
      }
      MenuItem({ content: $r('app.string.v160_home_display') })
        .onClick((): void => { this.closeSortMenu(); this.allFilterProjects = false; this.displayChoice = ''; this.homeOptionsOpen = true; })
      MenuItem({ content: $r('app.string.v142_automation_plans') })
          .onClick((): void => { this.closeSortMenu(); this.openAutomationPlans(); })
      if (!this.inboxMode) {
        if (this.projectOrderMenuHasFooter()) {
          MenuItemGroup({ header: $r('app.string.v12_project_order'), footer: this.projectOrderMenuFooter() }) {
            this.projectOrderMenuItem(this.v12String('v12_recent_project_order'), 'activity')
            this.projectOrderMenuItem(this.v12String('v12_custom_project_order'), 'custom')
          }
        } else {
          MenuItemGroup({ header: $r('app.string.v12_project_order') }) {
            this.projectOrderMenuItem(this.v12String('v12_recent_project_order'), 'activity')
            this.projectOrderMenuItem(this.v12String('v12_custom_project_order'), 'custom')
          }
        }
        MenuItemGroup() {
          MenuItem({
            symbolStartIcon: new SymbolGlyphModifier(this.allProjectsCollapsed()
              ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_up')),
            content: this.allProjectsCollapsed()
              ? $r('app.string.v12_expand_project') : $r('app.string.v12_collapse_project'),
          })
            .enabled(this.projectGroups().length > 0)
            .onClick(() => this.toggleAllProjectsFromMenu())
        }
      }
    }
    .id(uiOverlayBuildId('sort-menu'))
  }

  private showInbox(): boolean {
    return this.inboxMode;
  }

  private syncPinOwner(): void {
    const owner = AppServices.instance.auth.cacheAccountId;
    if (this.pinOwner === owner) return;
    this.pinOwner = owner;
    const stored = AppServices.instance.taskListPreferences.read();
    this.pinOrder = stored.pinnedOrders[owner] ?? [];
    this.taskFilters = scopedHomeFilters(stored.taskFilters, stored.filterOwner, owner);
    this.inboxFilters = scopedHomeFilters(stored.inboxFilters, stored.filterOwner, owner);
    this.inboxLoaded = false;
  }

  private updateFollowUps(): void {
    const next = new Set<string>();
    const automation = new Map<string, InboxAutomationFacts>();
    const tasks = AppServices.instance.tasks;
    for (const computer of this.inboxSchedules.computers) {
      computer.inboxFacts.forEach((facts: InboxAutomationFacts, sessionId: string): void => {
        automation.set(computer.id + ':' + sessionId, facts);
      });
      for (const schedule of computer.schedules) {
        if (schedule.status !== 'active' || !schedule.targetSessionId) continue;
        next.add(computer.id + ':' + schedule.targetSessionId);
        const worker = tasks.findSessionById(schedule.targetSessionId, computer.id);
        const lead = worker ? orcaLeadKey(worker, computer.id) : '';
        if (lead) next.add(lead);
      }
    }
    this.follows = keepSet(this.follows, next);
    this.inboxAutomation = keepAutomation(this.inboxAutomation, automation);
    this.updatePartnerTasks();
    this.scheduleInboxWake();
  }

  private configureInbox(): void {
    const app = AppServices.instance;
    this.inboxLoaded = app.tasks.inboxReady(this.selectedDeviceId);
    this.offlineInbox.configure(app.auth.cacheAccountId, this.pageActive && app.appInForeground &&
      this.connectionStatus === 'online' && !app.localNetworkUnavailable, app.tasks.deviceList);
    this.inboxSchedules.configure(String(app.auth.sessionEpoch),
      this.showInbox() && this.pageActive && app.appInForeground && this.connectionStatus === 'online', this.devices);
  }

  private scheduleInboxWake(): void {
    if (this.inboxWakeTimer >= 0) clearTimeout(this.inboxWakeTimer);
    this.inboxWakeTimer = -1;
    if (!this.showInbox() || !this.pageActive || !AppServices.instance.appInForeground) return;
    const now = Date.now(), shown = this.now;
    let next = Infinity, due = false;
    const workers = this.orcaQuestions().visibleWorkers;
    for (const entry of this.entries) {
      if (!this.entryVisibleInList(entry, true, workers)) continue;
      const times: number[] = [snoozeUntil(entry.session)];
      if (this.inboxAutomation.has(entry.key) || this.inboxAutomation.has(entry.session.canonicalDeviceId + ':' + entry.session.id)) {
        times.push(inboxAutoRunWakeAt(entry.session, this.inboxSignals(entry)));
      }
      for (const time of times) {
        if (time > now) next = Math.min(next, time);
        else if (time > shown) due = true;
      }
    }
    if (due) {
      this.now = now;
      this.updatePartnerTasks();
    }
    if (Number.isFinite(next)) this.inboxWakeTimer = setTimeout((): void => this.scheduleInboxWake(),
      Math.min(2147483647, next - now));
  }

  private currentHomeFilters(): string[] {
    return this.showInbox() ? this.inboxFilters : this.taskFilters;
  }

  private changeHomeFilters(values: string[]): void {
    if (this.showInbox()) this.inboxFilters = values;
    else this.taskFilters = values;
    this.persistPreferences();
  }

  private creator(entry: TaskListEntry, teammates: TeammateRosterEntry[] = this.visibleTeammates): TeammateRosterEntry | undefined {
    const s = entry.session;
    const id = s.taskTeammateId || s.companionId || s.createdBySession?.botId;
    if (!id) return undefined;
    const device = homeCreatorDevice(entry);
    return teammates.find((row: TeammateRosterEntry) => row.id === id && row.deviceId === device);
  }

  private taskMark(entry: TaskListEntry): TeammateRosterEntry | undefined {
    if (this.partnerClaimedTasks.has(entry.key)) return undefined;
    return this.creator(entry) ?? (entry.session.status === 'active' && this.currentHomeFilters().includes('info:partner')
      ? this.followerRows.get(entry.key)?.[0] : undefined);
  }

  @Builder
  taskMarkAvatar(entry: TaskListEntry, mark: TeammateRosterEntry | undefined) {
    if (mark) {
      TeammateAvatar({ teammate: mark, online: this.teammateAvatarOnline(mark), diameter: 20 })
        .accessibilityText(this.creator(entry)?.name ?? (this.v12String('v160_home_follows') + ' ' + this.followerNames(entry)))
    }
  }

  private followerNames(entry: TaskListEntry): string {
    const separator = (this.getUIContext().getHostContext() as common.UIAbilityContext).config.language?.startsWith('en') ? ', ' : '、';
    return (this.followerRows.get(entry.key) ?? []).map((row: TeammateRosterEntry) => row.name).join(separator);
  }

  private homeFilterFacts(includeOrca: boolean = true): HomeFilterFacts {
    const facts = new HomeFilterFacts();
    facts.now = this.now;
    facts.teammates = this.visibleTeammates.slice();
    facts.groupTasks = this.groupTasks;
    if (includeOrca) facts.pendingCounts = this.orcaQuestions().pendingCounts;
    return facts;
  }

  private matchesHome(entry: TaskListEntry, filters: string[], known?: HomeFilterFacts): boolean {
    if (!filters.length) return true;
    const facts = known ?? this.homeFilterFacts();
    const partner = this.creator(entry, facts.teammates);
    const key = partner ? homeTeammateKey(partner) : this.partnerIdentifiedTasks.has(entry.key) ? 'claimed' : '';
    return homeMatches(entry, filters, facts.now, key, this.taskRightStatusKind(entry, facts.now, facts.pendingCounts),
      AppServices.instance.isSharedTaskPeer(entry.deviceId), facts.groupTasks.has(entry.key));
  }

  private inboxGroups(): InboxSection[] {
    const filters = this.inboxFilters, workers = this.orcaQuestions().visibleWorkers, facts = this.homeFilterFacts();
    const query = this.searchQuery.trim().toLowerCase();
    const rows = this.deviceScopedEntries().filter((row: TaskListEntry): boolean =>
      this.entryVisibleInList(row, true, workers) && (!row.session.pinnedAt || row.session.status === 'archived') && !this.isTeammateConversation(row) && this.entryMatchesSearch(row, query) && this.matchesHome(row, filters, facts));
    return inboxSections(rows, this.now, (row: TaskListEntry): InboxSignals => this.inboxSignals(row));
  }

  private inboxSignals(row: TaskListEntry): InboxSignals {
    const app = AppServices.instance;
    const facts = new InboxSignals();
    facts.visibleWorker = this.orcaQuestions().visibleWorkers.has(row.key);
    facts.status = this.taskRightStatusKind(row);
    if (facts.status === 'error' && !app.interactions.getPending(row.session.id, row.deviceId).length &&
      (row.running || app.messages.isSessionRunning(row.session.id, row.deviceId))) facts.status = 'running';
    if (app.tasks.wasStartingBeforeOffline(row.session.id, row.deviceId) && facts.status !== 'waiting') facts.status = 'running';
    const canonical = row.session.canonicalDeviceId + ':' + row.session.id;
    facts.following = this.follows.has(row.key) || this.follows.has(canonical);
    facts.muted = app.taskProjectAliases.notificationsMuted(row.deviceId, row.session);
    const live = app.tasks.isSessionStarting(row.session.id, row.deviceId)
      ? null : app.tasks.getLiveActivity(row.session.id, row.deviceId);
    facts.policy = live?.turnInboxPolicy || row.session.lastTurnInboxPolicy;
    facts.automation = this.inboxAutomation.get(row.key) ?? this.inboxAutomation.get(canonical);
    return facts;
  }

  private movePinned(category: TaskListCategory, from: number, to: number): void {
    if (this.pinnedSort !== 'manual') return;
    this.pinOrder = movePin(this.pinnedEntries(category), this.pinOrder, from, to);
    this.persistPreferences();
  }

  private canStepPin(entry: TaskListEntry, step: number): boolean {
    const visible = this.pinnedEntries(this.showInbox() ? 'projects' : taskListCategory(entry.session));
    const index = visible.findIndex((row: TaskListEntry): boolean => row.key === entry.key);
    return index >= 0 && index + step >= 0 && index + step < visible.length;
  }

  private stepPinned(entry: TaskListEntry, step: number): void {
    this.taskMenuKey = '';
    const category = this.showInbox() ? 'projects' : taskListCategory(entry.session);
    const from = this.pinnedEntries(category).findIndex((row: TaskListEntry) => row.key === entry.key);
    this.movePinned(category, from, from + step);
  }

  private homeCompact(entry: TaskListEntry): boolean {
    return homeTitleOnly(this.currentHomeFilters(), this.showInbox(), !!entry.session.pinnedAt, this.pinnedView);
  }

  private homeMeta(entry: TaskListEntry): string {
    const s = entry.session;
    const parts: string[] = [];
    const filters = this.currentHomeFilters();
    if (this.showInbox() && snoozeUntil(s) > this.now && s.status !== 'archived') {
      parts.push(snoozeUntil(s) === Infinity ? this.v12String('v160_home_indefinite') : new Date(s.snoozedUntil).toLocaleString());
    }
    if (filters.includes('info:projectName') && (this.showInbox() || !!s.pinnedAt) && sessionProjectDirectory(s)) {
      parts.push(taskProjectName(sessionProjectDirectory(s)));
    }
    if (filters.includes('info:device')) parts.push(entry.deviceName);
    if (filters.includes('info:automation') && taskIsAutomation(s)) parts.push(this.v12String('v160_home_automation'));
    if (filters.includes('info:tokens') && s.totalTokenUsage > 0) parts.push(formatCompactTokens(s.totalTokenUsage));
    if (filters.includes('info:cost') && homeCost(s)) parts.push(homeCost(s));
    return parts.join(' · ');
  }

  private homeChoices(group: string): string[] {
    const choices = new Map<string, string>();
    const details = new Map<string, string>();
    const inbox = this.showInbox(), workers = this.orcaQuestions().visibleWorkers;
    for (const row of this.deviceScopedEntries()) {
      const session = row.session;
      if (this.isTeammateConversation(row) || !this.entryVisibleInList(row, inbox, workers)) continue;
      if (group === 'project') {
        const key = homeProject(row);
        choices.set(key, key === 'dialogue' ? this.v12String('v160_home_dialogue')
          : (AppServices.instance.taskProjectAliases.resolve(row.deviceId, [session]) || taskProjectName(sessionProjectDirectory(session))));
        if (key !== 'dialogue') details.set(key, row.deviceName);
      } else if (group === 'plugin' && session.pluginInstanceId) {
        choices.set('id:' + session.pluginInstanceId, session.pluginSessionName || session.pluginInstanceId);
      } else if (group === 'agent') {
        const agent = homeHarness(session);
        if (agent) choices.set(agent, agent === 'cc' ? 'Claude Code' : agent === 'codex' ? 'Codex' : agent === 'pi' ? 'Pi' : agent);
      }
    }
    if (group === 'partner') {
      for (const row of this.visibleTeammates) choices.set(homeTeammateKey(row), row.name);
    }
    const rows: string[] = [];
    choices.forEach((label: string, key: string) => { rows.push(JSON.stringify([group + ':' + key, label, details.get(key) ?? ''])); });
    return rows;
  }

  @Builder
  homeReset() {
    Button($r('app.string.v12_reset')).buttonStyle(ButtonStyleMode.TEXTUAL)
      .enabled(this.currentHomeFilters().some((key: string): boolean => !key.startsWith('info:')))
      .onClick(() => this.changeHomeFilters(this.currentHomeFilters().filter((key: string): boolean => key.startsWith('info:'))))
  }

  @Builder
  homeOption(key: string, label: string, detail: string = '') {
    UiListRow({ label: label, detail: detail || undefined, checkedRow: this.currentHomeFilters().includes(key),
      onRowClick: (): void => this.changeHomeFilters(toggleHomeOption(this.currentHomeFilters(), key)) })
  }

  @Builder
  homeSwitch(key: string, label: string, inverse: boolean = false) {
    UiListRow({ label: label, switchValue: this.currentHomeFilters().includes(key) !== inverse,
      onRowClick: (): void => this.changeHomeFilters(toggleHomeOption(this.currentHomeFilters(), key)) })
  }

  @Builder
  homeChoiceRows(group: string) {
    ForEach(group === 'project' ? homeProjectChoices(this.homeChoices(group), this.allFilterProjects) : this.homeChoices(group),
      (row: string, index: number) => {
        if (index > 0 || group === 'plugin' || group === 'partner') GlassListDivider()
        this.homeOption((JSON.parse(row) as string[])[0], (JSON.parse(row) as string[])[1], (JSON.parse(row) as string[])[2])
      }, (row: string, index: number): string => row + String(index) + JSON.stringify(this.currentHomeFilters()))
  }

  @Builder
  displayOption(compact: boolean) {
    UiListRow({ label: compact ? $r('app.string.v160_mode_title') : $r('app.string.v160_mode_preview'),
      checkedRow: this.currentHomeFilters().includes('info:text') === compact,
      onRowClick: (): void => {
        if (this.currentHomeFilters().includes('info:text') !== compact) {
          this.changeHomeFilters(toggleHomeOption(this.currentHomeFilters(), 'info:text'));
        }
        this.displayChoice = '';
      } })
  }

  @Builder
  displaySort(mode: TaskListSortMode, label: Resource) {
    UiListRow({ label: label, checkedRow: this.sortMode === mode, onRowClick: (): void => {
      this.displayChoice = '';
      if (this.sortMode !== mode) this.selectSortMode(mode);
    } })
  }

  @Builder
  homeOptionsSheet() {
    Column({ space: UI_SPACE_INLINE }) {
      UiListGroup({ heading: $r('app.string.v160_mode_display') }) {
        UiListRow({ label: $r('app.string.v160_mode_view'), showChevron: true,
          value: this.currentHomeFilters().includes('info:text') ? $r('app.string.v160_mode_title') : $r('app.string.v160_mode_preview'),
          onRowClick: () => { this.displayChoice = this.displayChoice === 'view' ? '' : 'view'; } })
        if (this.displayChoice === 'view') {
          GlassListDivider()
          this.displayOption(true)
          GlassListDivider()
          this.displayOption(false)
        }
        if (!this.showInbox()) {
          GlassListDivider()
          UiListRow({ label: $r('app.string.v138_sort'), showChevron: true,
            value: this.sortMode === 'recency' ? $r('app.string.v160_mode_recent') :
              this.sortMode === 'alphabetic' ? $r('app.string.v160_mode_alpha') : $r('app.string.v160_mode_default'),
            onRowClick: () => { this.displayChoice = this.displayChoice === 'sort' ? '' : 'sort'; } })
          if (this.displayChoice === 'sort') {
            GlassListDivider()
            this.displaySort('recency', $r('app.string.v160_mode_recent'))
            GlassListDivider()
            this.displaySort('alphabetic', $r('app.string.v160_mode_alpha'))
            GlassListDivider()
            this.displaySort('default', $r('app.string.v160_mode_default'))
          }
        }
      }
      UiListGroup({ heading: $r('app.string.v160_mode_hide') }) {
        this.homeSwitch('hide:automation', this.v12String('v160_home_hide_auto'))
        GlassListDivider()
        this.homeSwitch('hide:im', this.v12String('v160_home_hide_im'))
        GlassListDivider()
        this.homeSwitch('hide:group', this.v12String('v171_groupChat'))
        GlassListDivider()
        this.homeSwitch('hide:created', this.v12String('v160_home_hide_created'))
      }
      UiListGroup({ heading: $r('app.string.v160_home_time') }) {
        ForEach(['1', '3', '7', '30'], (days: string) => {
          if (days !== '1') GlassListDivider()
          this.homeOption('days:' + days, this.v12String('v160_home_day' + days))
        }, (days: string) => days + JSON.stringify(this.currentHomeFilters()))
      }
      if (this.homeChoices('project').length > 0) {
        UiListGroup({ heading: $r('app.string.v160_home_project') }) {
          this.homeChoiceRows('project')
          if (!this.allFilterProjects && this.homeChoices('project').length > 6) {
            GlassListDivider()
            UiListRow({ label: $r('app.string.v160_mode_all'), showChevron: true,
              onRowClick: () => { this.allFilterProjects = true; } })
          }
        }
      }
      UiListGroup({ heading: $r('app.string.v160_home_partners') }) {
        this.homeOption('partner:none', this.v12String('v152_hide_partner_tasks'))
        this.homeChoiceRows('partner')
      }
      if (this.homeChoices('agent').length > 0) {
        UiListGroup({ heading: $r('app.string.v160_home_agent') }) {
          this.homeChoiceRows('agent')
        }
      }
      UiListGroup({ heading: $r('app.string.v160_home_source') }) {
        this.homeOption('plugin:ordinary', this.v12String('v160_home_ordinary'))
        GlassListDivider()
        this.homeOption('plugin:plugins', this.v12String('v160_home_plugins'))
        this.homeChoiceRows('plugin')
      }
      UiListGroup({ heading: $r('app.string.v160_home_info') }) {
        this.homeSwitch('info:noTime', this.v12String('v160_home_time'), true)
        GlassListDivider()
        this.homeSwitch('info:noProject', this.v12String('v160_home_project'), true)
        GlassListDivider()
        this.homeSwitch('info:projectName', this.v12String('v160_home_project_name'))
        GlassListDivider()
        this.homeSwitch('info:pr', 'PR')
        GlassListDivider()
        this.homeSwitch('info:automation', this.v12String('v160_home_automation'))
        GlassListDivider()
        this.homeSwitch('info:cost', this.v12String('v160_home_cost'))
        GlassListDivider()
        this.homeSwitch('info:partner', this.v12String('v160_home_partners'))
        GlassListDivider()
        this.homeSwitch('info:agent', this.v12String('v160_home_agent'))
        GlassListDivider()
        this.homeSwitch('info:device', this.v12String('v160_home_device'))
        GlassListDivider()
        this.homeSwitch('info:tokens', 'Tokens')
      }
    }.width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
      .id(uiOverlayBuildId('home-options'))
  }

  @Builder
  pinSettings() {
    Menu() {
      MenuItemGroup() {
        ForEach(['text', 'list', 'card'], (mode: string) => {
          MenuItem({ content: this.v12String('v160_home_' + mode) }).selectIcon(true).selected(this.pinnedView === mode)
            .onClick((): void => { this.pinnedView = mode; this.persistPreferences(); })
        }, (mode: string) => mode + this.pinnedView)
      }
      MenuItemGroup() {
        ForEach(['manual', 'activity'], (mode: string) => {
          MenuItem({ content: this.v12String('v160_home_' + mode) }).selectIcon(true).selected(this.pinnedSort === mode)
            .onClick((): void => { this.pinnedSort = mode; this.persistPreferences(); })
        }, (mode: string) => mode + this.pinnedSort)
      }
    }.id(uiOverlayBuildId('pin-settings'))
  }

  @Builder
  inboxChevron(section: string) {
    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.text_secondary')])
      .rotate({ angle: this.inboxClosed.includes(section) ? 0 : 90 })
  }

  private workingProjects(section: InboxSection): string {
    const names = new Set<string>();
    for (const entry of section.rows) {
      const session = entry.session;
      if (session.workspaceKind === 'dialogue' || !session.workingDir) continue;
      const name = AppServices.instance.taskProjectAliases.resolve(entry.deviceId, [session])
        || taskProjectName(sessionProjectDirectory(session));
      if (names.has(name)) continue;
      if (names.size === 3) return Array.from(names).join(' · ') + '…';
      names.add(name);
    }
    return Array.from(names).join(' · ');
  }

  @Builder
  inboxHeader(section: InboxSection) {
    Row({ space: 8 }) {
      Text(this.v12String('v160_home_' + section.id)).fontSize(readingFont(UI_FONT_ACTION_SMALL, this.readingSize))
        .fontColor($r('app.color.text_primary')).layoutWeight(1)
      if (section.id === 'working' && this.inboxClosed.includes(section.id)) {
        Text(this.workingProjects(section)).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_secondary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '55%' })
      }
      Text(String(section.rows.length)).fontSize(readingFont(UI_FONT_SECONDARY, this.readingSize)).fontColor($r('app.color.text_tertiary'))
      this.inboxChevron(section.id)
    }.width('100%').height(44).padding({ left: LIST_INSET, right: LIST_INSET }).clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick((): void => {
      this.inboxClosed = this.inboxClosed.includes(section.id)
        ? this.inboxClosed.filter((id: string) => id !== section.id) : this.inboxClosed.concat([section.id]);
    })
  }

  private inboxRowKey(row: InboxRow): string {
    if (row.kind === 'task') return this.sessionEntryRenderKey(row.section.id, row.entry);
    if (row.kind === 'empty') return 'empty' + String(this.inboxFilters.some((v: string) => !v.startsWith('info:')));
    const closed = this.inboxClosed.includes(row.section.id);
    return JSON.stringify(['header', row.section.id, closed, row.section.rows.length,
      closed && row.section.id === 'working' ? this.workingProjects(row.section) : '']);
  }

  @Builder
  inboxList() {
    ForEach(inboxRows(this.inboxGroups(), this.inboxClosed, this.completing, this.inboxLoaded), (row: InboxRow) => {
      if (row.kind === 'header') {
        ListItem() { this.inboxHeader(row.section) }
      } else if (row.kind === 'empty') {
        ListItem() {
          Text(this.inboxFilters.some((v: string) => !v.startsWith('info:'))
            ? $r('app.string.v160_home_no_matches') : $r('app.string.v160_home_cleared'))
            .fontColor($r('app.color.text_secondary')).width('100%').textAlign(TextAlign.Center).padding(20)
        }
      } else if (row.section.id === 'pending' || row.section.id === 'snoozed') {
        ListItem() { this.sessionEntry(row.entry, false) }
          .swipeAction({ start: { builder: () => { this.inboxSwipe(row.entry, 'complete') } },
            end: { builder: () => { this.inboxSwipe(row.entry, row.section.id === 'pending' ? 'snooze' : 'wake') } } })
      } else {
        ListItem() { this.sessionEntry(row.entry, false) }
      }
    }, (row: InboxRow): string => this.inboxRowKey(row))
  }

  @Builder
  sortMenuItem(label: string, mode: TaskListSortMode) {
    MenuItem({ content: label })
      .selected(this.sortMode === mode)
      .selectIcon(true)
      .onClick(() => this.selectSortMode(mode))
  }

  @Builder
  projectOrderMenuItem(label: string, mode: TaskProjectOrderMode) {
    MenuItem({ content: label })
      .selected(this.displayedProjectOrderMode() === mode)
      .selectIcon(true)
      .enabled(!this.projectOrderSyncing)
      .onClick(() => this.selectProjectOrderMode(mode))
  }

  private projectOrderMenuHasFooter(): boolean {
    return this.projectOrderSyncing || (this.selectedDeviceId.length > 0 && !this.projectOrderHostAvailable)
      || this.displayedProjectOrderMode() === 'custom';
  }

  /** 原面板里的项目排序说明行改为组脚：同步中 / 仅本机生效 / 拖动排序提示，三者互斥。 */
  private projectOrderMenuFooter(): ResourceStr {
    if (this.projectOrderSyncing) return $r('app.string.v12_syncing_project_order');
    if (this.selectedDeviceId.length > 0 && !this.projectOrderHostAvailable) return $r('app.string.v12_local_project_order');
    if (this.displayedProjectOrderMode() === 'custom') return $r('app.string.v12_drag_project_order');
    return '';
  }

  @Builder
  private cloudHistorySheetOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.vh_history'), scrollBody: false, onRequestClose: (): void => { this.cloudHistoryOpen = false; },
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.cloudHistorySheet(scroll); } })
  }

  @Builder
  private prSheetOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.v160_pr_links'), onRequestClose: (): void => { this.prSheetOpen = false; },
      content: (): void => { this.prSheet(); } })
  }

  @Builder
  private snoozeSheetOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.v160_action_snooze'), onRequestClose: (): void => { this.timeSheetOpen = false; },
      content: (): void => { this.snoozeSheet(); } })
  }

  @Builder
  private taskSearchFilterSheetOverlay() {
    UiWindowPaneSheet({ heading: $r('app.string.v12_search_filter'), scrollBody: false,
      onRequestClose: (): void => this.closeTaskSearchFilter(),
      nestedContent: (scroll: PaneSheetScrollConnection): void => { this.taskSearchFilterSheet(scroll); } })
  }

  private readonly taskFilterScroller: Scroller = new Scroller();

  @Builder
  taskSearchFilterSheet(scroll: PaneSheetScrollConnection) {
    Column() {
      if (this.taskSearchFilterCount() > 0) {
        Row() {
          Blank()
          Button($r('app.string.v12_reset'), { type: ButtonType.Capsule })
            .height(36)
            .padding({ left: 12, right: 12 })
            .fontSize(13)
            .fontColor($r('app.color.text_secondary'))
            .backgroundColor($r('app.color.bg_chip'))
            .onClick(() => this.resetTaskSearchFilters())
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 4 })
      }
      Scroll(this.taskFilterScroller) {
        Column({ space: UI_SPACE_GROUP }) {
          UiListGroup({ heading: this.v12String('v12_search_sort') }) {
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_relevance'),
              selected: this.taskSearchSortBy === 'relevance',
              action: () => this.selectTaskSearchSort('relevance'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_recent_activity'),
              selected: this.taskSearchSortBy === 'activityDesc',
              action: () => this.selectTaskSearchSort('activityDesc'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_earliest_activity'),
              selected: this.taskSearchSortBy === 'activityAsc',
              action: () => this.selectTaskSearchSort('activityAsc'),
              count: '',
            })
          }
          UiListGroup({ heading: this.v12String('v12_search_status') }) {
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_all_status'),
              selected: this.taskSearchStatusFilter === 'all',
              action: () => this.selectTaskSearchStatus('all'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_active'),
              selected: this.taskSearchStatusFilter === 'active',
              action: () => this.selectTaskSearchStatus('active'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_archived'),
              selected: this.taskSearchStatusFilter === 'archived',
              action: () => this.selectTaskSearchStatus('archived'),
              count: '',
            })
          }
          UiListGroup({ heading: this.v12String('v12_search_agent') }) {
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_all_agents'),
              selected: this.taskSearchAgentFilter === 'all',
              action: () => this.selectTaskSearchAgent('all'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_agent_claude_code'),
              selected: this.taskSearchAgentFilter === 'cc',
              action: () => this.selectTaskSearchAgent('cc'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_agent_codex'),
              selected: this.taskSearchAgentFilter === 'codex',
              action: () => this.selectTaskSearchAgent('codex'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_agent_pi'),
              selected: this.taskSearchAgentFilter === 'pi',
              action: () => this.selectTaskSearchAgent('pi'),
              count: '',
            })
          }
          UiListGroup({ heading: this.v12String('v12_search_time') }) {
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_any_time'),
              selected: this.taskSearchLastActivityFilter === 'all',
              action: () => this.selectTaskSearchLastActivity('all'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_past_one_day'),
              selected: this.taskSearchLastActivityFilter === '1d',
              action: () => this.selectTaskSearchLastActivity('1d'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_past_three_days'),
              selected: this.taskSearchLastActivityFilter === '3d',
              action: () => this.selectTaskSearchLastActivity('3d'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_past_seven_days'),
              selected: this.taskSearchLastActivityFilter === '7d',
              action: () => this.selectTaskSearchLastActivity('7d'),
              count: '',
            })
            GlassListDivider({ start: UI_SPACE_PAGE })
            this.taskSearchFilterOption({
              label: this.v12String('v12_search_past_thirty_days'),
              selected: this.taskSearchLastActivityFilter === '30d',
              action: () => this.selectTaskSearchLastActivity('30d'),
              count: '',
            })
          }
          UiListGroup({ heading: this.v12String('v12_search_project') }) {
            ForEach(this.taskSearchProjects(), (project: TaskSearchProjectOption, index: number) => {
              if (index > 0) GlassListDivider({ start: UI_SPACE_PAGE })
              this.taskSearchFilterOption({
                label: `${project.title} · ${project.deviceName}`,
                selected: this.taskSearchProjectKeys.indexOf(project.key) >= 0,
                action: () => this.toggleTaskSearchProject(project.key),
                count: `${project.count}`,
              })
            }, (project: TaskSearchProjectOption) => JSON.stringify(['search-project', project.key,
              project.title, project.deviceName, project.count]))
            if (this.taskSearchProjects().length === 0) {
              Text($r('app.string.v12_no_synced_projects'))
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .padding({ left: 10, top: 8, bottom: 8 })
            }
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 24 })
        .onSizeChange(() => scroll.measure())
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
        .attributeModifier(paneSheetScroll(scroll, this.taskFilterScroller))
    }
    .width('100%').height('100%')
  }

  @Builder
  taskSearchFilterOption($$: TaskSearchFilterBinding) {
    UiListRow({ label: $$.label, value: $$.count || undefined, checkedRow: $$.selected, onRowClick: $$.action })
  }

  /**
   * 「全部电脑 ⌄」电脑范围菜单：系统 Menu（bindMenu）承载，阴影、背景、点外部关闭由系统处理，
   * 不再自画只盖住应用窗口的遮罩。分组：模式、共享任务、电脑范围（全部电脑在最前）。
   */
  private switchHomeMode(inbox: boolean): void {
    this.closeScopeMenu();
    if (this.inboxMode === inbox) return;
    this.inboxMode = inbox;
    this.configureInbox();
    this.now = Date.now();
    if (this.splitLayoutEnabled()) this.modeSelectionKey = this.selectedTaskKey();
    this.persistPreferences();
  }

  @Builder
  scopeMenuContent() {
    Menu() {
      MenuItemGroup({ header: $r('app.string.v160_mode_switch') }) {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.list_bullet')),
          content: $r('app.string.v160_home_tasks') })
          .selectIcon(true).selected(!this.inboxMode).onClick(() => this.switchHomeMode(false))
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.envelope')),
          content: $r('app.string.v160_home_inbox') })
          .selectIcon(true).selected(this.inboxMode).onClick(() => this.switchHomeMode(true))
      }
      MenuItemGroup() {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.person_2')),
          content: this.v12String('v139_home_shared'),
        }).selectIcon(true).selected(false)
          .onClick(() => {
            this.scopeMenuOpen = false;
            this.openSharedManagement();
          })
      }
      MenuItemGroup() {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.rectangle_stack')),
          content: $r('app.string.usage_all_devices'),
        })
          .selected(this.selectedDeviceId.length === 0)
          .selectIcon(true)
          .onClick(() => this.selectDevice(''))
        if (this.devices.length > 0) {
          ForEach(this.devices, (device: PresenceSnapshot) => {
            MenuItem({
              symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.display')),
              content: this.displayDeviceName(device.deviceId, device.deviceName),
              labelInfo: homeConnectionNotice(this.connectionStatus, this.networkUnavailable, device.deviceId,
                device.deviceName, AppServices.instance.tasks.confirmedComputerOffline(device.deviceId)).kind
                === 'computer-offline' ? this.v12String('v131_offline') : this.connectionStatus === 'online'
                  && !this.networkUnavailable && this.slowDevices.includes(device.deviceId) ? this.v12String('v171_slowTitle') : undefined,
            })
              .selected(this.selectedDeviceId === device.deviceId)
              .selectIcon(true)
              .onClick(() => this.selectDevice(device.deviceId))
          }, (device: PresenceSnapshot) => JSON.stringify(['scope', device.deviceId,
            this.displayDeviceName(device.deviceId, device.deviceName), device.online, device.remoteControlEnabled,
            this.slowDevices.includes(device.deviceId), this.selectedDeviceId === device.deviceId]))
        }
      }
    }
    .id(uiOverlayBuildId('scope-menu'))
  }

  @Builder
  menuCheck($$: TaskMenuCheckBinding) {
    Stack({ alignContent: Alignment.Center }) {
      if ($$.selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(14)
          .fontColor([$r('app.color.text_primary')])
      }
    }
    .width(18)
    .height(18)
  }
}
