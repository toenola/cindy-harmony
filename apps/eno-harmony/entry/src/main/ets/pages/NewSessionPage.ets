import { startingPermission, readNewPermission } from '../core/settings/NewTaskPermission';
import { stackPageTransition } from '../components/common/StackPageTransition';
import { effortDescription, convergeFastMode } from '../core/messages/portable/taskPresentation';
import { PluginSpeedPicker } from '../components/PluginSpeedPicker';
import { UI_SHEET_NESTED_SCROLL } from '../components/common/UiOverlay';
import { ManualKeyboardAvoidance } from '../components/common/ManualKeyboardAvoidance';
import { conversationContextSheetOptions } from '../components/ConversationContextSheet';
import { PaneSheetScrollConnection, paneSheetScroll } from '../components/common/PaneSheetScroll';
import { isTaskListSession } from '../core/tasks/TaskOrcaVisibility';
import { ComposerAttachmentActions } from '../components/ComposerAttachmentActions';
import { DrawerGesture } from '../components/common/TaskDrawer';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ComposerInputSession } from '../core/messages/ComposerInputSession';
import { BackgroundUpload } from '../core/attachments/BackgroundUpload';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { searchedPluginModels } from '../core/plugin-engines/PluginEngines';
import { QuickActions } from '../core/shortcuts/QuickAction';
import { OrcaWorkerEntry, OrcaWorkerDraft, workerCreateArgs } from '../core/tasks/OrcaWorkerCreation';
import { WorkerCreateSheet } from '../components/task/WorkerCreateSheet';
import { orcaWorkerHostModelOptions } from '../core/tasks/OrcaWorkerFormPresentation';
import { readTaskDetail } from '../core/tasks/TaskDetails';
import { removeRecentDirectory } from '../components/projects/ProjectActions';
import { operationHaptic } from '../components/common/OperationHaptics';
import { BranchPreference, pushedWorktreeToggle, CheckoutState, CheckoutStash, runCheckout } from '../core/tasks/WorktreeActions';
import { ComposerRecentPhotos } from '../components/ComposerRecentPhotos';
import { composerImageSource, discardComposerImage } from '../core/attachments/ComposerImageFiles';
import { searchedRoutes, hasPickerRoutes } from '../core/model-routing/ModelPickerSearch';
import { orderEffortsForDisplay } from '../core/ComposerCatalog';
import { DraftAttachment, DraftComposerPorts, DraftSyncBinding, DRAFT_NEW } from '../core/messages/ComposerDraftSync';
import { draftAttachments, fileDraftId, imageDraftId, markedImageIndex, mergeDraftTray } from '../core/attachments/ComposerDraftTray';
import { UI_GLASS_SCOPE } from '../components/common/UiGlassScope';
import { glassTint, GlassCardStyle } from '../components/common/UiSurfaceModifiers';
import { GlassListDivider } from '../components/common/GlassListDivider';
import { FloatingGlass, LocalControl, surfaceContentOpacity, surfaceSelectionFill } from '../components/common/UiSurfaceModifiers';
import { CreationAttachmentFiles } from '../core/attachments/CreationAttachmentFiles';
import { NewSessionCreationIntent } from '../core/tasks/NewSessionCreationIntent';
import { bindDurableCreation } from '../core/tasks/NewSessionCreationBindings';
import { NewSessionRuntimePreparation } from '../core/tasks/NewSessionRuntimePreparation';
import { NewSessionAttachments } from '../core/attachments/NewSessionAttachments';
import { modelRouteQuotaHints, readModelRouteQuotas } from '../core/model-routing/ModelRouteQuota';
import { routeDefaultEffort, routeEffortOverride } from '../core/model-routing/ModelRoutingModels';
import { CatalogDisplayLease, CatalogReadTime, CatalogRefreshGate, catalogAccessDenied } from '../core/tasks/CatalogDisplayLease';
import {
  VOICE_END_CUE_KEY, VOICE_INPUT_ENABLED_KEY, VOICE_SETTING_DEFAULT, voiceInputVisible,
} from '../core/voice/VoiceInputPreferences';
import { i18n } from '@kit.LocalizationKit';
import { VoiceFailure, VoicePhase, VoiceSnapshot } from '../core/voice/VoiceContract';
import { getVoiceInputService } from '../core/voice/VoiceInputService';
import { VoiceMicrophonePermission } from '../core/voice/VoiceCapture';
import { VoiceDraftPreview, VoiceDraftRange, VoiceLiveDraft, VoicePageRun, VoiceRecoveryCallbacks } from '../core/voice/VoicePageRun';
import { createVoiceLearningTracker, loadVoiceContext, recordVoiceHistory, replaceVoiceHistory } from '../core/voice/VoiceDictionaryContext';
import { VoiceDictionaryLearningTracker, VoiceLearningInsertion } from '../core/voice/VoiceDictionaryLearning';
import { UiActionButton, UiIconButton } from '../components/common/UiActions';
import { UiPaneSheet } from '../components/common/UiPaneSheet';
import { UiCard, UiListGroup, UiListRow } from '../components/common/UiList';
import { appIconResource, CURRENT_APP_ICON, readAppIcons } from '../components/auth/AppIconChoice';
import { SHEET_GLASS_LEVEL, HELLO_LOGO, HELLO_LOGO_COMPACT, UI_RADIUS_LARGE, UI_MOTION_FAST, UI_CURVE_ENTER, UI_CURVE_EXIT } from '../components/common/UiSurfaceTokens';
import { UI_COLOR_MODE_STORAGE_KEY, UI_FONT_BODY, UI_SPACE_GROUP, UI_SPACE_SECTION, UI_SPACE_INLINE, UI_SPACE_TIGHT, UI_TOUCH_TARGET_MIN, UI_SPACE_PAGE, UI_FONT_TITLE_L, CHAT_COMPOSER_MAX_WIDTH, UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_RADIUS_CARD } from '../components/UiKit';
import { ModelPickerListRow } from '../components/ModelPickerListRow';
import { PluginPickerPeer } from '../core/plugin-engines/PluginEngineStore';
import { pickerEngines } from '../core/plugin-engines/HostPluginPicker';
import { PluginEngine, PluginEngineModel, acceptsPluginModel, pluginEngineKey, pluginChoiceKey, pluginCreateOptions, pluginPickerModels } from '../core/plugin-engines/PluginEngines';
import { ComposerModelOption, pickerVisibleGroups, pickerFavorites, modelFavoriteMutation, recommendedPickerEffort, pickerRecommendedOption, pickerConfiguredOption } from '../core/ComposerCatalog';
import { SparseProfile, sparseProfiles, NewSessionWorktreeInvoke, NewSessionWorktreeTarget, WorktreePreparation, WorktreeRecoveryLedger, cancelWorktreeReservation, parseWorktreeTarget,
  NewSessionWorktreeBranches, displayWorktreeBranch, readNewSessionWorktreeBranches, worktreeReservation, verifyWorktreeReservation, } from '../core/tasks/NewSessionWorktree';
import { restoreIncomingNewSessionDraft } from '../core/incoming-share/IncomingNewSessionDrafts';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ModelSourceRail } from '../components/model-picker/ModelSourceRail';
import { GlassCard } from '../components/common/GlassCard';
import { ModelProviderGroupHeading } from '../components/model-picker/ModelProviderGroupHeading';
import { pickerComputerSources, pickerPillPresentation, pickerSourceKey } from '../core/model-routing/ModelPickerPresentation';
import { ComposerPillChoice, RememberedRowSpeed, composerPillChoices, modelRowEffortConfigurable, modelRowMemoryAgent,
  modelRowOffersSpeed, pillSpeedFromRow, rememberedRowEffort, rememberedRowSpeed,
  rowSpeedFromPill } from '../core/model-routing/ComposerPillChoices';
import {
  MODEL_SOURCE_ALL, MODEL_SOURCE_FAVORITES, pluginFavorites, ModelSourceRailLabels, ModelSourceTile, filterGroupsBySource, filterPluginsBySource,
  addReceivedShareTiles, modelSourceTiles, pluginSourceKey, sourceShowsRoutes,
} from '../core/model-routing/ModelSourceRail';
import { ModelQuotaPresentation } from '../core/messages/ModelQuotaPool';
import { ModelQuotaBar } from '../components/model-picker/ModelQuotaBar';
import { formatCompactTokens } from '../core/messages/SystemCardPresentation';
import { MODEL_SPEED_ULTRAFAST, fastModeWireValue, ultrafastRestorable } from '../core/tasks/ModelSpeed';
import { providerCatalogUnavailable } from '../core/ComposerCatalog';
/**
 * 新建任务页：选择 Agent、对话类型和项目目录，然后用同款 Composer 发送首条消息。
 *
 * 创建与目录浏览都复用 Device Link 已有远程 channel；Harmony 只负责原生呈现，
 * 任务和消息真相仍由被控端桌面维护。
 */

import {
  KeyboardAvoidMode,
  router,
  SymbolGlyphModifier,
  window,
} from '@kit.ArkUI';
import {
  HdsNavigation,
  HdsNavigationTitleMode,
} from '@kit.UIDesignKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { PickerController, DataType } from '@kit.MediaLibraryKit';
import { IncomingComposerPagePort } from '../core/IncomingComposerPagePort';
import { IncomingShareDestination } from '../core/incoming-share/IncomingShareStore';
import { IncomingComposerDelivery, IncomingComposerFile, incomingComposerReceipts } from '../core/incoming-share/IncomingComposerDraftBridge';
import { ModelRoute, ModelRouteRow, buildModelRoutingNote, modelRoutingReason } from '../core/model-routing/ModelRoutingModels';
import { routedAcpPermission } from '../core/model-routing/ModelRoutingCreation';
import { AppServices } from '../core/AppServices';
import { ModelRoutingContext, ModelRoutingSnapshot, ModelRoutingTicket } from '../core/model-routing/ModelRoutingStore';
import { ModelRoutingPanel } from '../components/model-routing/ModelRoutingPanel';
import { modelRoutingLabels } from '../components/ModelRoutingCopy';
import { remoteModelPreferenceKey } from '../core/tasks/RemoteModelPreferenceStore';
import {
  ComposerChoiceOption as RuntimeChoiceOption,
  ComposerModelGroup,
  ComposerModelOption as RuntimeModelOption,
  ModelSelectionHint,
  ProviderListOptions,
  composerModelKey,
  effortLevelLabel,
  groupComposerModelOptions,
  hasProviderCatalog,
  modelProviderKind,
  modelNeedsReselection,
  parseModelOptions,
  parseModelVisibilityOverrides,
  parseProviderModelOptions as parseComposerProviderModelOptions,
  permissionModeDescription,
  permissionModeLabel,
  reconcileModelEffort,
  selectedPermissionModeLabel,
} from '../core/ComposerCatalog';
import {
  RemoteAgentCatalog,
  RemoteAgentDevice,
  RemoteAgentLocations,
  remoteAgentLocationSupported,
  remoteAgentModelOptions,
  remoteCatalogNamePending,
  selectRemoteAgentDevices,
} from '../core/tasks/RemoteAgentCatalogs';
import { isTransientRemoteError } from '../core/tasks/homeActions';
import { ComposerMediaSelection } from '../core/attachments/ComposerFileCandidate';
import { pickComposerMedia, takePhotoUri, buildImageCandidate } from '../core/attachments/ImagePicker';
import {
  uploadImage, deleteUpload, presignGet, isUploadRevisionCurrent,
} from '../core/attachments/AttachmentUpload';
import { RemoteImageRef, RemoteSerializedAttachment } from '../core/attachments/AttachmentModels';
import { ComposerFile, ComposerFileQueue } from '../core/attachments/ComposerFileQueue';
import { parseAttachmentOssRef } from '../core/attachments/AttachmentOssRef';
import { DlInvokeOptions } from '../core/device-link/DlClient';
import {
  modelQuotaCopy, ModelPickerQuota, modelQuotaKey, modelQuotaLine, presentModelQuota, projectModelQuota, readModelPickerQuotas,
} from '../core/messages/ModelPickerQuota';
import { DlChannels, PresenceSnapshot } from '../core/device-link/DlProtocol';
import { unwrapInvokeResult } from '../core/tasks/TaskStore';
import { RemoteSession, readBool, readObj, readStr, recordOrEmpty, sessionProjectDirectory } from '../core/tasks/TaskModels';
import { normalizeTaskProjectPath } from '../core/tasks/TaskProjectOrderStore';
import {
  CatalogProject, PROJECT_CATALOG_CHANNEL, ProjectCatalogStore, ProjectCatalogView, mergeProjectCatalog,
} from '../core/tasks/ProjectCatalog';
import {
  NewSessionDirectoryDrive,
  NewSessionDraftPrefWriter,
  NewSessionRuntime,
  NewSessionRuntimeChoices,
  newSessionDraftPref,
  newSessionRuntimeCanCreate,
  normalizeRemoteDirectoryDrives,
  hostDraftRuntimeFromDefaults, pickNewSessionRuntime,
  readNewSessionRuntimeDefaults,
  runtimeDefaultsScope,
  shouldRetryRemoteBrowseDrives,
} from '../core/tasks/NewSessionRuntimeDefaults';
import {
  NewSessionCreationParams, NewSessionModelUnavailable,
  NewSessionEditDraft,
} from '../core/tasks/NewSessionCreationStore';
import { deriveOptimisticSessionTitle } from './TaskListPresentation';
import { ComposerImage, ConversationComposer, composerPermissionSymbol, composerPermissionTint } from '../components/ConversationComposer';
import {
  ComposerModelOptionRow,
} from '../components/ComposerModelOptionRow';
import {
  ComposerDocument,
  serializeComposerDocument,
  composerDocumentProjectedText,
  composerDocumentToStorage,
  applyRemoteSyncedDraftText,
  reconcileComposerProjectedText,
  emptyComposerDocument,
} from '../core/messages/ComposerDocument';
import {
  UI_CLICK_EFFECT,
  UI_ICON_CLICK_EFFECT,
  UI_LIST_CLICK_EFFECT,
  UI_RADIUS_CONTROL,
  uiAnimateFastState,
  uiFontSize,
  uiLineHeight,
  uiOverlayTransition,
} from '../components/UiKit';
import {
  uiConfirm, uiConfirmCopy, uiToast,
} from '../components/common/UiOverlay';

type NewAgentKind = 'claude-code' | 'codex' | 'pi';
type WorkspaceKind = 'dialogue' | 'project';

class RecentProject {
  removable: boolean = false;
  exists: boolean = true;
  path: string = '';
  title: string = '';
  lastActivityAt: string = '';
}

class RemoteDirectory {
  name: string = '';
  kind: string = 'dir';
  path: string = '';
}

const NEW_AGENT_OPTIONS: NewAgentKind[] = ['claude-code', 'codex', 'pi'];
const MAX_COMPOSER_IMAGES = 20;
/** 新建任务尚无 sessionId，使用保留键复用会话 Composer 的防抖持久化。 */
const NEW_SESSION_COMPOSER_DRAFT_ID = '__new-session__';
const NEW_SESSION_DRAFT_CHECKPOINT_MS = 1500;
function agentLabel(kind: NewAgentKind): string {
  if (kind === 'codex') return 'Codex';
  if (kind === 'pi') return 'Pi';
  return 'Claude';
}

function agentMark(kind: NewAgentKind): string {
  if (kind === 'codex') return 'CX';
  if (kind === 'pi') return 'π';
  return 'CC';
}

function directoryTitle(path: string): string {
  const normalized = path.trim().replace(/\\/g, '/').replace(/\/+$/, '');
  if (normalized.length === 0) return '项目目录';
  const parts = normalized.split('/');
  return parts[parts.length - 1] || normalized;
}

function newAgentKindFromSession(session: RemoteSession): NewAgentKind {
  if (session.agentKind === 'codex') return 'codex';
  if (session.agentKind === 'pi') return 'pi';
  return 'claude-code';
}

export class DraftComposerHost {
  back?: () => boolean;
  park?: () => void;
  trays: Map<string, NewSessionAttachments> = new Map();

  register(back: () => boolean, park: () => void): () => void {
    this.back = back;
    this.park = park;
    return (): void => {
      if (this.back !== back) return;
      this.back = undefined;
      this.park = undefined;
    };
  }

  clear(): void {
    this.trays.forEach((tray: NewSessionAttachments) => tray.cancel());
    this.trays.clear();
  }
}

@Component
export struct NewSessionPageContent {
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private glassColorMode: number = -1;
  onOpenList?: () => void;
  @StorageProp(CURRENT_APP_ICON) private helloIcon: string = '';
  @StorageProp('cindySystemFontSizeScale') @Watch('refreshGreeting') greetingFontScale: number = 1;
  private greetingArea?: Area;
  private greetingTimer: number = -1;
  @State private helloLogoSize: number = 0;
  @State private helloName: string = '';
  @Prop paneDeviceId: string | undefined = undefined;
  @Prop @Watch('onVoicePageVisibilityChanged') voicePageVisible: boolean = true;

  private onVoicePageVisibilityChanged(): void {
    this.consumeShortcutVoice();
    if (!this.voicePageVisible) {
      this.invalidatePageVoice();
    }
  }
  /** 键盘高度由实际页面承载者消费，宽屏时只缩小右侧详情栏。 */
  @Prop @Watch('onGreetingCoverChanged') paneKeyboardInset: number = 0;
  @Prop paneComposerBottomInset: number = 16;
  onSessionStarted: (deviceId: string, sessionId: string) => void =
    (deviceId: string, sessionId: string): void => {
      router.replaceUrl({
        url: 'pages/TaskPage',
        params: { deviceId: deviceId, sessionId: sessionId, replacing: true },
      });
    };
  /** 首页承载时由 TaskListPage 在草稿上方打开现有「新建项目」面板；为空（独立页面）时退回目录浏览。 */
  onCreateProject: ((deviceId: string) => void) | null = null;
  /** 首页新建项目成功后回传「设备\n目录\n序号」，草稿保持不变并选中该项目。 */
  @Prop @Watch('applyCreatedProject') createdProject: string = '';
  @State devices: PresenceSnapshot[] = [];
  @State projectAliasRevision: number = 0;
  @State @Watch('scheduleWorktreeTarget') selectedDeviceId: string = '';
  @State private worktreeOnDemand: boolean = false;
  @State private worktreeEnabled: boolean = false;
  @State private worktreeTarget: NewSessionWorktreeTarget = new NewSessionWorktreeTarget();
  @State private worktreeLoading: boolean = false;
  @State private worktreeBranches: NewSessionWorktreeBranches = new NewSessionWorktreeBranches();
  @State private worktreeBranchesLoading: boolean = false;
  @State private worktreeBranchesFailed: boolean = false;
  @State @Watch('onGreetingCoverChanged') private worktreeBranchOpen: boolean = false;
  @State @Watch('onGreetingCoverChanged') private deviceMenuOpen: boolean = false;
  @State private worktreeBranchQuery: string = '';
  @State private worktreeBranch: string = 'HEAD';
  @State private sparseRows: SparseProfile[] = [];
  @State private sparseSelection: string = '';
  private sparseRepo: string = '';
  private worktreeGeneration: number = 0;
  private worktreeRequest: number = 0;
  private worktreeBranchesRequest: number = 0;
  private worktreeKey: string = '';
  private worktreeOwner: string = '';
  private worktreeBranchCache: Map<string, NewSessionWorktreeBranches> = new Map();
  private branchPreference: BranchPreference = new BranchPreference();
  private toggleRevision: number = 0;
  @State private checkout: CheckoutState = new CheckoutState();
  @State private checkoutBusy: boolean = false;
  @State private preferenceBusy: boolean = false;
  @State private checkoutBranch: string = '';
  @State private selectedRouteId: string = '';
  @State private routeTaskEffort: string = '';
  @State private selectedRouteDevice: string = '';
  @State private routingSnapshot: ModelRoutingSnapshot = new ModelRoutingSnapshot();
  @State selectedAgentKind: NewAgentKind = 'claude-code';
  @State @Watch('scheduleWorktreeTarget') workspaceKind: WorkspaceKind = 'dialogue';
  @State @Watch('scheduleWorktreeTarget') workingDir: string = '';
  private inputSession: ComposerInputSession = new ComposerInputSession();
  @State private inputGeneration: number = 0;
  @State input: string = '';
  private newSessionDocument: ComposerDocument = new ComposerDocument();
  private newSessionDraftDevice: string = '';
  private newSessionDraftOwner: string = '';
  @State private incomingBusy: boolean = false;
  @State private incomingBlocked: boolean = false;
  @State private incomingRestored: boolean = false;
  private incomingGeneration: number = 0;
  @State private incomingDelivery: IncomingComposerDelivery | null = null;
  private incomingConsumedKey: string = '';
  @State composerFocused: boolean = false;
  /** 模型选择等临时清焦期间仍保留与任务详情一致的完整输入卡片。 */
  @State composerSurfaceVisible: boolean = false;
  private composerBlurGeneration: number = 0;
  @State composerImages: ComposerImage[] = [];
  @State composerFiles: ComposerFile[] = [];
  @State pickingImages: boolean = false;
  @State pickingFiles: boolean = false;
  /** 新建页与详情页共用同一套文件附件上传、重试和回收语义。 */
  private fileQueue: ComposerFileQueue = new ComposerFileQueue();
  /** 新建页待发送图片的全屏预览 URL（空 = 无预览）。 */
  @State previewImageUrl: string = '';
  @State private composerPickerViewport: number = 0;
  @State private composerHeaderExtent: number = 0;
  @State private composerWorktreeExtent: number = 0;
  @State private composerStatusExtent: number = 0;
  composerHost: DraftComposerHost = new DraftComposerHost();
  private unregisterComposer?: () => void;
  @State contextSheetOpen: boolean = false;
  @State @Watch('onWorkspacePopupChanged') workspacePopupOpen: boolean = false;
  @State projectCatalogView: ProjectCatalogView = new ProjectCatalogView();
  private projectCatalogScope: string = '';
  private projectCatalog: ProjectCatalogStore = new ProjectCatalogStore(
    (deviceId: string): Promise<Object | undefined> =>
      AppServices.instance.invokeOwnedModule(deviceId, PROJECT_CATALOG_CHANNEL, []),
    (): number => Date.now(),
    (): void => { this.projectCatalogView = this.projectCatalog.view(); });
  @State @Watch('onGreetingCoverChanged') composerPermissionPopupOpen: boolean = false;
  @State @Watch('onGreetingCoverChanged') composerAgentPopupOpen: boolean = false;
  @State @Watch('onGreetingCoverChanged') composerModelPopupOpen: boolean = false;
  @State private modelQuotaValues: ModelPickerQuota[] = [];
  private modelQuotaGeneration: number = 0;
  private modelQuotaRequested: Set<string> = new Set();
  private modelPickerScroller: Scroller = new Scroller();
  private modelPickerTop: number = 0;
  private modelPickerHeight: number = 0;
  private modelPickerPositionPending: boolean = false;
  private modelPickerUserMoved: boolean = false;
  private selectedModelArea: Area | null = null;
  /** 仅恢复打开模型 Popup 前已经存在的输入焦点。 */
  /** 模型 Popup 关闭时暂存目标选项，由统一收口路径提交模型并销毁锚点。 */
  private pendingPopupModelSelection: RuntimeModelOption | null = null;
  @State contextSheetPage: string = 'main';
  private restoreComposerFocusOnSheetDisappear: boolean = false;
  /** 每个模型行自己的思考强度和 Fast 选择；非当前行在选中模型时一并应用。 */
  @State modelEffortMemory: Map<string, string> = new Map();
  @State modelFastMemory: Map<string, boolean> = new Map();
  @State modelFastTierMemory: Map<string, string> = new Map();
  @State modelEffortPickerKey: string = '';
  @State contextSelectedUris: string[] = [];
  @State browseOpen: boolean = false;
  @State browsePath: string = '';
  @State browseParent: string = '';
  @State browseEntries: RemoteDirectory[] = [];
  @State browseDrives: NewSessionDirectoryDrive[] = [];
  @State browseLoading: boolean = false;
  @State browseError: string = '';
  @State showHiddenDirectories: boolean = false;
  @State model: string = '';
  @State providerId: string = '';
  /** 远程 Agent：选中的模型来自哪台电脑的目录；空 = 被控电脑（v1.3.5 D2）。 */
  @State agentDeviceId: string = '';
  @State effort: string = '';
  @State permissionMode: string = '';
  @State permissionModeBeforePlan: string = 'auto';
  @State planModeSupported: boolean = false;
  @State planModeNative: boolean = false;
  @State planModeEnabled: boolean = false;
  @State fastMode: boolean = false;
  /** '' 或 'ultrafast'；仅在 fastMode 为 true 时有意义。 */
  @State fastModeTier: string = '';
  @State modelOptions: RuntimeModelOption[] = [];
  @State providerModelOptions: RuntimeModelOption[] = [];
  @State providerModelAgent: string = '';
  /** 被控电脑认得新建时的 agentDeviceId 才提供远程模型（目录带「允许被远程调用」标记）。 */
  @State remoteAgentLocationSupported: boolean = false;
  @State remoteAgentRevision: number = 0;
  @State private remoteDiscovery: string = 'idle';
  @State private pickerPluginsLoading: boolean = false;
  private remoteDiscoveryGeneration: number = 0;
  private remoteAgentDevices: RemoteAgentDevice[] = [];
  private remoteAgentCatalogList: RemoteAgentCatalog[] = [];
  private remoteOptionsKey: string = '';
  private remoteOptionsCache: RuntimeModelOption[] = [];
  @State modelVisibilityOverrides: Map<string, boolean> = new Map();
  @State effortOptions: RuntimeChoiceOption[] = [];
  @State permissionOptions: RuntimeChoiceOption[] = [];
  @State fastModeCapability: boolean = false;
  @State composerToolbarReady: boolean = false;
  @State runtimeDefaultsSettled: boolean = false;
  @State creating: boolean = false;
  @State error: string = '';
  @State taskRevision: number = 0;
  @State recentPickerController: PickerController = new PickerController();

  private unsubs: Array<() => void> = [];
  private routeDeviceId: string = '';
  private runtimeLoadGeneration: number = 0;
  /** 防止设备列表推送在同一轮能力加载期间重复发起相同请求。 */
  private runtimeToolbarLoadActive: boolean = false;
  /** 异步能力目录返回后，不得覆盖用户在加载窗口内已经选定的运行参数。 */
  private runtimeModelTouchedGeneration: number = -1;
  private runtimeEffortTouchedGeneration: number = -1;
  private pickedPermission: string = '';
  private permissionSetting: string = '';
  private runtimePermissionTouchedGeneration: number = -1;
  private runtimePlanTouchedGeneration: number = -1;
  private runtimeFastTouchedGeneration: number = -1;
  private agentTouched: boolean = false;
  /** create-failed 返回编辑后，等待 capabilities 回包再恢复一次运行参数。 */
  private pendingEditDraft: NewSessionEditDraft | null = null;
  private syncedDraft: DraftSyncBinding | null = null;
  private draftComposing: boolean = false;
  private draftSyncExcluded: boolean = false;
  /** 首条消息附件一旦交给 creation store，页面销毁时不得再回收。 */
  private trayEpoch: number = -1;
  private attachmentsHandedOff: boolean = false;
  private attachmentsDisposed: boolean = false;
  private pageActive: boolean = false;
  private workspaceEditRevision: number = 0;
  private runtimeCatalogReady: boolean = false;
  private runtimeCatalogScope: string = '';
  private runtimeChoices: NewSessionRuntimeChoices = new NewSessionRuntimeChoices();
  private runtimePrefWriter: NewSessionDraftPrefWriter = new NewSessionDraftPrefWriter();
  private workspaceRestoreGeneration: number = 0;
  private preserveWorkspaceDraft: boolean = false;
  /** 使系统图片选择器的迟到回包不能写入已离开的新建任务页。 */
  private imagePickerGeneration: number = 0;
  /** 目录浏览切换路径、设备或页面后，旧目录回包不能覆盖当前浏览位置。 */
  private browseGeneration: number = 0;
  private newSessionDraftGeneration: number = 0;
  private newSessionInputRevision: number = 0;
  private newSessionDraftCheckpointTimer: number = -1;
  @StorageProp(VOICE_INPUT_ENABLED_KEY) @Watch('onVoiceInputPreferenceChanged')
  private voiceInputEnabled: boolean = VOICE_SETTING_DEFAULT;
  @StorageProp(VOICE_END_CUE_KEY) private voiceEndCueAllowed: boolean = VOICE_SETTING_DEFAULT;

  private onVoiceInputPreferenceChanged(): void {
    if (!this.voiceInputEnabled) this.cancelPageVoice();
  }

  @State private voicePhase: VoicePhase = VoicePhase.Idle;
  @State private voiceElapsedMs: number = 0;
  @State private voicePreview: VoiceDraftPreview | undefined = undefined;
  @State private voicePermissionDenied: boolean = false;
  @State private canRetryVoice: boolean = false;
  @State private canUndoVoice: boolean = false;
  private voiceDictation: boolean = false;
  private readonly voiceRun: VoicePageRun = new VoicePageRun();
  private voiceLearning?: VoiceDictionaryLearningTracker;
  private voiceLearningCurrent?: () => boolean;
  private voiceScopeGeneration: number = 0;

  private invalidatePageVoice(): void {
    this.cancelPageVoice();
    this.voiceScopeGeneration += 1;
    this.disposeVoiceLearning();
  }

  private disposeVoiceLearning(): void {
    this.voiceLearning?.dispose();
    this.voiceLearning = undefined;
    this.voiceLearningCurrent = undefined;
  }
  private voiceBackgroundRelease?: () => void;
  private voiceEpoch: number = -1;
  private voiceDevice: string = '';
  private voiceStartText: string = '';
  private voiceSelectionStart: number = -1;
  private voiceSelectionEnd: number = -1;

  private cancelPageVoice(preserve: boolean = true): void {
    this.voiceRun.cancel(preserve);
    this.voicePermissionDenied = false;
    this.voicePhase = VoicePhase.Idle;
    this.voiceElapsedMs = 0;
  }

  private taskCopy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync(key);
  }

  private consumeShortcutVoice(): void {
    if (this.pageActive && this.voicePageVisible && this.incomingRestored && this.selectedDeviceId && QuickActions.consumeVoiceDraft()) {
      this.startComposerVoice();
    }
  }

  private startComposerVoice(): void {
    if (this.voiceRun.active()) return;
    const app = AppServices.instance;
    const epoch = app.auth.sessionEpoch;
    const device = this.selectedDeviceId;
    const voiceScope = this.voiceScopeGeneration;
    const current = (): boolean => voiceScope === this.voiceScopeGeneration && this.pageActive && this.voicePageVisible && app.appInForeground
      && app.voiceInputPreferences.canUseVoice(app.auth.isLoggedIn)
      && app.auth.sessionEpoch === epoch && this.selectedDeviceId === device;
    this.voiceDevice = device;
    this.voiceEpoch = epoch;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (!context || !current()) return;
    this.composerSurfaceVisible = true;
    const original = this.input;
    const owns = (): boolean => this.selectedDeviceId === device && app.auth.sessionEpoch === epoch;
    const known = this.voiceStartText === original && this.voiceSelectionStart >= 0;
    const range = new VoiceDraftRange(original, known ? this.voiceSelectionStart : original.length,
      known ? this.voiceSelectionEnd : original.length);
    const host = device;
    const language = i18n.System.getSystemLanguage();
    const insertion = new VoiceLearningInsertion();
    const recovery = new VoiceRecoveryCallbacks();
    recovery.changed = (retry: boolean, undo: boolean): void => {
      this.canRetryVoice = retry;
      this.canUndoVoice = undo;
    };
    recovery.draft = (): string => this.input;
    recovery.restore = (text: string): void => this.applyNewSessionInput(text);
    recovery.replaceHistory = (from: string, to: string): void => {
      void replaceVoiceHistory(host, from, to, current).catch((): void => {});
    };
    const live = new VoiceLiveDraft(range, original, (): string => this.input, owns,
      (preview: VoiceDraftPreview | undefined): void => { this.voicePreview = preview; },
      (text: string): void => this.applyNewSessionInput(text));
    this.voiceRun.start(getVoiceInputService(), language, range.context(),
      new VoiceMicrophonePermission(context), current, (state: VoiceSnapshot, send: boolean): void => {
        this.projectVoiceState(state);
        if (state.phase === VoicePhase.Done && insertion.refinedText && current()) {
          insertion.rawTranscriptText = state.transcript;
          if (!this.voiceLearningCurrent?.()) {
            this.disposeVoiceLearning();
            this.voiceLearning = createVoiceLearningTracker(host, current);
            this.voiceLearningCurrent = current;
          }
          this.voiceLearning?.capture(insertion);
          this.voiceLearning?.inspectDraft(this.input);
          if (state.refined && insertion.draft === this.input) {
            this.voiceRun.offerUndo(insertion.draft, insertion.start, state.transcript, insertion.refinedText, current);
          }
        }
        if (send && insertion.draft === this.input && insertion.refinedText && current()) this.submitComposer();
      }, (text: string): void => {
        const beforeVoiceInsert = this.input;
        const result = range.insert(text);
        this.applyNewSessionInput(result);
        this.composerSurfaceVisible = true;
        if (this.input !== result) return;
        if (text.trim() && result !== beforeVoiceInsert) this.voiceDictation = true;
        insertion.draft = result;
        insertion.refinedText = text;
        insertion.start = range.insertionStart(text);
        insertion.end = insertion.start + text.length;
        insertion.uiLanguage = language;
        void recordVoiceHistory(host, text, current).catch((): void => {});
      }, (active: () => boolean) => loadVoiceContext(host, range.beforeCursor, range.afterCursor, active), recovery, live);
  }

  private projectVoiceState(state: VoiceSnapshot): void {
    this.voicePhase = state.phase;
    this.voiceElapsedMs = state.elapsedMs;
    if (state.phase === VoicePhase.Error && state.failure !== VoiceFailure.Permission) {
      this.getUIContext().getPromptAction().showToast({ message: state.failure === VoiceFailure.Empty ?
        $r('app.string.voice_empty_transcript') : $r('app.string.voice_recognition_failed') });
    }
    this.voicePermissionDenied = state.phase === VoicePhase.Error && state.failure === VoiceFailure.Permission;
  }

  aboutToAppear(): void {
    void readAppIcons().catch((): void => {});
    this.voiceBackgroundRelease = AppServices.instance.registerBackgroundRelease(() => this.invalidatePageVoice());
    this.catalogOwner = AppServices.instance.catalogOwnerScope;
    this.unsubs.push(AppServices.instance.onCatalogRevoked((device: string): void => {
      if (device === this.selectedDeviceId) this.retireCatalogs();
      if (device === this.pickerPluginExecution) {
        this.pluginPeerReady = false;
        this.invalidatePluginVerification();
      }
    }));
    this.unsubs.push(AppServices.instance.onStatus((status: string): void => {
      this.updateDraftSync();
      this.syncCatalogOwner();
      this.syncProjectCatalog();
      if (status !== 'online') this.markCatalogOffline();
      else if (this.catalogWasOffline) {
        this.requestCatalogRefresh();
      }
    }));
    this.pickerFavoriteUnsubscribe = AppServices.instance.onModulePush((device: string, channel: string, payload: Object | undefined): void => {
      if (channel === 'app-foreground' && payload === true) this.retryExpiredCatalog();
      if (device === this.selectedDeviceId && this.pageActive && this.worktreeOwner === AppServices.instance.moduleScope) {
        if (channel === 'maker:new-maker-draft:changed') {
          const enabled = pushedWorktreeToggle(payload);
          if (enabled !== undefined) {
            this.toggleRevision++;
            if (this.worktreeEnabled !== enabled) this.worktreeBranchOpen = false;
            if (enabled) this.checkout = new CheckoutState();
            this.worktreeEnabled = enabled && (this.worktreeTarget.supported || this.worktreeLoading);
          }
        } else if (channel === 'maker:new-maker-worktree-branch:changed'
          && this.branchPreference.accept(this.worktreeTarget.baseRepo, payload)) {
          this.worktreeBranch = this.branchPreference.branch;
        } else if (channel === 'link-opened' && this.catalogWasOffline) {
          this.worktreeKey = '';
          void this.loadWorktreeTarget();
        }
      }
      if (device === this.selectedDeviceId && (channel === 'maker:model-catalog:changed' || channel === 'maker:provider:changed')) {
        AppServices.instance.remoteAgentCatalogs.invalidateLocations(device);
        this.requestCatalogRefresh();
      }
      if (device === this.selectedDeviceId && channel === 'link-closed') this.markCatalogOffline();
      if (device === this.selectedDeviceId && channel === 'link-opened' && this.catalogWasOffline) this.requestCatalogRefresh();
      if (channel === 'maker:model-favorites:changed' && this.composerModelPopupOpen && !this.pickerFavoritesBusy
        && device === this.selectedDeviceId) void this.refreshPickerFavorites();
    });
    this.unregisterComposer = this.composerHost.register((): boolean => this.dismissActiveComposerPicker(),
      (): void => this.parkDraftAttachments());
    this.unsubs.push(AppServices.instance.modelRouting.onChanged((): void => {
      this.routingSnapshot = AppServices.instance.modelRouting.snapshot(this.selectedDeviceId);
    }));
    this.pageActive = true;
    this.incomingRestored = false;
    this.newSessionDocument = emptyComposerDocument(); this.input = ''; this.voiceDictation = false;
    this.newSessionDraftDevice = '';
    this.newSessionDraftOwner = AppServices.instance.usageCardOwner;
    this.incomingGeneration++;
    this.incomingConsumedKey = '';
    this.incomingDelivery = null;
    this.incomingBlocked = false;
    const incoming = AppServices.instance.incomingComposer;
    if (incoming !== null) this.unsubs.push(incoming.onChanged((): void => { void this.consumeIncomingDraft(); }));
    // 页面实例可能被展开屏导航复用；上一轮已交接的附件不属于新草稿。
    this.trayEpoch = AppServices.instance.auth.sessionEpoch;
    this.attachmentsHandedOff = false;
    this.attachmentsDisposed = false;
    this.cancelImagePicking();
    this.pickingFiles = false;
    this.fileQueue.onChanged = (files: ComposerFile[]): void => {
      this.composerFiles = files;
      this.syncDraftTray();
    };
    this.fileQueue.onPickingChanged = (picking: boolean): void => {
      this.pickingFiles = picking;
    };
    this.fileQueue.allowDirect = true;
    this.fileQueue.targetDevice = () => this.selectedDeviceId;
    this.fileQueue.deferLargeUploads = (): boolean => this.syncedDraft?.established === true;
    this.fileQueue.isBusy = (): boolean => this.creating || !this.pageActive || this.attachmentsDisposed;
    this.fileQueue.occupiedByOtherAttachments = (): number => this.composerImages.length;
    this.fileQueue.cancelPicking();
    const params = (router.getParams() ?? {}) as Record<string, Object>;
    this.selectedDeviceId = '';
    this.deviceMenuOpen = false;
    this.helloName = AppServices.instance.auth.displayName.trim();
    this.routeDeviceId = this.paneDeviceId ?? readStr(params, 'deviceId');
    const editDraft = AppServices.instance.newSessionCreations.consumeEditDraft();
    this.preserveWorkspaceDraft = editDraft !== null;
    this.draftSyncExcluded = editDraft !== null;
    if (editDraft !== null) {
      this.pendingEditDraft = editDraft;
      this.routeDeviceId = editDraft.deviceId;
      this.agentTouched = true;
      this.restoreEditTarget(editDraft);
      this.workspaceKind = editDraft.workspaceKind === 'project' ? 'project' : 'dialogue';
      this.workingDir = editDraft.workingDir;
      this.recoveredCollab = editDraft.collabDraft ? editDraft : null;
      this.applyNewSessionInput(editDraft.text);
      this.voiceDictation = editDraft.voiceDictation;
      this.composerImages = this.editDraftImages(editDraft.images, editDraft.attachments !== null);
      this.fileQueue.files = [];
      this.composerFiles = [];
      const restoredFiles = this.fileQueue.restoreReady(editDraft.files, editDraft.attachments !== null);
      const missingAttachments = editDraft.images.length - this.composerImages.length
        + editDraft.files.length - restoredFiles;
      if (missingAttachments > 0) {
        this.error = `有 ${missingAttachments} 个附件因数量上限未恢复`;
      }
      if (editDraft.attachments !== null) {
        editDraft.attachments.release();
        this.composerImages = editDraft.attachments.images.concat(this.composerImages);
        this.fileQueue.swapTray(editDraft.attachments.files.concat(this.fileQueue.files));
        if (this.composerImages.length + this.fileQueue.files.length > MAX_COMPOSER_IMAGES) {
          this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v142_creation_attachment_limit');
        }
      }
      this.resolveEditDraftImagePreviews();
      this.incomingRestored = true;
    }
    this.unsubs.push(AppServices.instance.tasks.onChanged(() => {
      this.refreshDevices();
    this.scheduleWorktreeTarget();
    }));
    this.unsubs.push(AppServices.instance.remoteAgentCatalogs.onChanged(() => this.syncRemoteAgentCatalogs()));
    this.unsubs.push(AppServices.instance.modelDisplayNames.onRestored((): void => { this.modelNamesRevision += 1; }));
    this.unsubs.push(AppServices.instance.taskProjectAliases.onChanged(() => {
      this.projectAliasRevision += 1;
    }));
    this.unsubs.push(AppServices.instance.auth.onChanged(() => {
      this.helloName = AppServices.instance.auth.displayName.trim();
      this.syncCatalogOwner();
      this.syncProjectCatalog();
      if (this.voiceEpoch !== AppServices.instance.auth.sessionEpoch) {
        this.invalidatePageVoice();
      }
      if (this.newSessionDraftOwner !== AppServices.instance.usageCardOwner) this.closeDraftSync();
      this.incomingGeneration++; this.incomingConsumedKey = ''; this.incomingDelivery = null;
      void this.consumeIncomingDraft();
      if (this.runtimeCatalogScope !== this.currentRuntimeScope()) {
        void this.loadRuntimeDefaults(this.selectedDeviceId, this.selectedAgentKind);
      }
    }));
    this.refreshDevices();
    if (editDraft === null) {
      void this.restoreNewSessionDraft().catch((): void => { this.error = harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_failed'); });
    }
    void this.restoreWorkspacePreference();
    this.applyPendingEditRuntime(this.routeDeviceId, this.selectedAgentKind, false);
    if (this.incomingRestored) void this.consumeIncomingDraft();
    this.consumeShortcutVoice();
  }

  aboutToDisappear(): void {
    clearTimeout(this.greetingTimer);
    const materializingAttachmentId = this.syncedDraft?.materializingAttachmentId ?? '';
    this.invalidatePageVoice();
    this.closeDraftSync();
    this.voiceBackgroundRelease?.();
    this.voiceBackgroundRelease = undefined;
    this.pickerFavoriteUnsubscribe?.();
    this.pickerFavoriteUnsubscribe = undefined;
    this.pickerRefreshRevision += 1;
    this.unregisterComposer?.();
    this.worktreeKey = '';
    this.pageActive = false;
    this.incomingGeneration++;
    this.cancelImagePicking();
    this.fileQueue.cancelPicking();
    this.getUIContext().getFocusController().clearFocus();
    this.composerBlurGeneration += 1;
    this.composerFocused = false;
    this.composerSurfaceVisible = false;
    this.contextSheetOpen = false;
    this.restoreComposerFocusOnSheetDisappear = false;
    this.newSessionDraftGeneration += 1;
    this.cancelNewSessionDraftCheckpoint();
    void AppServices.instance.composerDrafts.flush(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice).catch(() => {});
    this.retireCatalogs();
    this.projectCatalog.dispose();
    this.runtimeLoadGeneration += 1;
    this.browseGeneration += 1;
    this.browseLoading = false;
    this.runtimeToolbarLoadActive = false;
    this.composerToolbarReady = false;
    if (!this.attachmentsHandedOff) this.disposeUnsentAttachments(materializingAttachmentId);
    for (const unsubscribe of this.unsubs) {
      unsubscribe();
    }
    this.unsubs = [];
  }

  /** 让尚未返回的系统图片选择器结果失效，并收口新建页选择状态。 */
  private cancelImagePicking(): void {
    this.imagePickerGeneration += 1;
    this.pickingImages = false;
  }

  private async restoreNewSessionDraft(): Promise<void> {
    const candidate = this.routeDeviceId || this.selectedDeviceId;
    const owner = AppServices.instance.usageCardOwner;
    this.newSessionDraftOwner = owner;
    const incoming = AppServices.instance.incomingComposer;
    const hasPending = incoming !== null && incoming.pendingTargets().some((pending: IncomingShareDestination): boolean =>
      pending.ownerKey === owner && pending.deviceId === candidate && pending.sessionId === '');
    const target = new IncomingShareDestination();
    target.ownerKey = owner; target.deviceId = candidate;
    const generation = ++this.newSessionDraftGeneration, inputRevision = this.newSessionInputRevision;
    const isCurrent = (): boolean => this.pageActive && generation === this.newSessionDraftGeneration
      && inputRevision === this.newSessionInputRevision && owner === AppServices.instance.usageCardOwner;
    try {
      const restored = await restoreIncomingNewSessionDraft(AppServices.instance.composerDrafts,
        NEW_SESSION_COMPOSER_DRAFT_ID, candidate, hasPending, isCurrent,
        (document: ComposerDocument): ComposerDocument => incoming?.clearDiscardedReceipts(target, document) ?? document);
      if (!isCurrent()) return;
      this.newSessionDraftDevice = restored.deviceId;
      if (restored.document !== null) { this.newSessionDocument = restored.document; this.input = composerDocumentProjectedText(restored.document); }
      this.incomingRestored = true; this.updateDraftSync(); void this.consumeIncomingDraft();
      this.consumeShortcutVoice();
    } catch {
      if (isCurrent()) {
        this.incomingRestored = false; this.incomingBlocked = true;
        this.error = harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_failed');
      }
    }
  }

  private closeDraftSync(): void {
    this.syncedDraft?.close();
    this.syncedDraft = null;
    this.draftComposing = false;
  }

  private syncDraftTray(): void {
    this.syncedDraft?.changedAttachments(draftAttachments(this.composerImages, this.composerFiles));
  }

  private updateDraftSync(): void {
    const app = AppServices.instance;
    const owner = app.composerDraftOwner;
    const device = this.selectedDeviceId;
    if (!this.pageActive || !this.incomingRestored || !owner || !device || this.draftSyncExcluded
      || this.newSessionDraftOwner !== app.usageCardOwner || app.isSharedTaskPeer(device)) return;
    if (this.syncedDraft !== null && this.syncedDraft.owner !== owner) this.closeDraftSync();
    if (this.syncedDraft === null) {
      const epoch = app.auth.sessionEpoch;
      const ports = new DraftComposerPorts();
      ports.text = (): string => this.input;
      ports.paused = (): boolean => this.draftSyncExcluded || this.incomingBusy || this.incomingDelivery !== null
        || incomingComposerReceipts(this.newSessionDocument).length > 0;
      ports.composing = (): boolean => this.draftComposing;
      ports.applyText = (text: string): void => {
        this.setNewSessionDocument(applyRemoteSyncedDraftText(this.newSessionDocument, text), false);
      };
      ports.applyAttachments = (attachments: DraftAttachment[], previous: string[]): void => {
        const tray = mergeDraftTray(this.composerImages, this.fileQueue.files, attachments, previous);
        this.composerImages = tray.images;
        this.fileQueue.swapTray(tray.files);
        for (const image of tray.images) {
          if (image.uri || !image.draftId || image.ref === null || image.draftPreviewPending) continue;
          image.draftPreviewPending = true;
          const current = (): boolean => this.pageActive && this.selectedDeviceId === device
            && app.composerDraftOwner === owner && this.composerImages.includes(image);
          void app.readComposerDraftImage(device, image.ref.url, current).then((source: string): void => {
            if (!source || !current()) return;
            image.uri = source;
            image.uploadRevision++;
            this.syncComposerImages();
          }).catch((): void => {}).finally((): void => { image.draftPreviewPending = false; });
        }
      };
      ports.cleared = (): void => {
        this.applyNewSessionInput('', false);
        app.composerDrafts.clear(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice);
        this.composerImages = [];
        this.fileQueue.swapTray([]);
      };
      this.syncedDraft = app.composerDraftSync.bind(owner, device, DRAFT_NEW,
        (): boolean => app.auth.sessionEpoch === epoch && app.composerDraftOwner === owner, ports);
    }
    this.syncedDraft.updateConnection(app.composerDraftConnection(device));
  }

  private applyNewSessionInput(value: string, persist: boolean = true): void {
    const previous = this.newSessionDocument;
    const document = reconcileComposerProjectedText(previous, value);
    const bridge = AppServices.instance.incomingComposer, delivery = this.incomingDelivery;
    if (persist && delivery !== null && bridge !== null && !bridge.isBusy()) {
      bridge.removeDraftText(delivery.target, previous, document);
      this.incomingDelivery = bridge.retainDraftDelivery(delivery);
      this.setNewSessionDocument(bridge.clearDiscardedReceipts(delivery.target, document), persist);
    } else {
      this.setNewSessionDocument(document, persist);
    }
  }

  private setNewSessionDocument(document: ComposerDocument, persist: boolean): void {
    this.newSessionDocument = document;
    this.input = composerDocumentProjectedText(this.newSessionDocument);
    if (!this.input.trim()) this.voiceDictation = false;
    this.voiceLearning?.inspectDraft(this.input);
    this.voiceRun.inspectDraft(this.input);
    this.newSessionInputRevision++;
    if (!persist) return;
    AppServices.instance.composerDrafts.save(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDocument, this.newSessionDraftDevice);
    this.syncedDraft?.committedText(this.input);
    this.scheduleNewSessionDraftCheckpoint();
  }

  private incomingTarget(): IncomingShareDestination {
    const target = new IncomingShareDestination(); target.ownerKey = AppServices.instance.usageCardOwner;
    target.deviceId = this.selectedDeviceId; target.sessionId = ''; return target;
  }
  private incomingUriSet(): string[] {
    return this.composerImages.map((image: ComposerImage): string => image.uri)
      .concat(this.fileQueue.files.map((file: ComposerFile): string => file.uri));
  }
  private incomingDraftMatchesTarget(): boolean {
    return incomingComposerReceipts(this.newSessionDocument).length === 0
      || (this.newSessionDraftDevice === this.selectedDeviceId && this.newSessionDraftOwner === AppServices.instance.usageCardOwner);
  }
  private async consumeIncomingDraft(): Promise<void> {
    const bridge = AppServices.instance.incomingComposer;
    if (bridge === null || !this.pageActive || !this.incomingRestored || this.incomingBusy || this.creating
      || !this.selectedDeviceId || !AppServices.instance.usageCardOwner) return;
    const target = this.incomingTarget();
    const committed = bridge.committedInputs(target, incomingComposerReceipts(this.newSessionDocument));
    if (!bridge.pendingTargets().some((pending: IncomingShareDestination): boolean => pending.ownerKey === target.ownerKey
      && pending.deviceId === target.deviceId && pending.sessionId === '') && committed.length === 0) return;
    const generation = this.incomingGeneration, ownerEpoch = AppServices.instance.auth.sessionEpoch;
    const isCurrent = (): boolean => this.pageActive && generation === this.incomingGeneration
      && target.ownerKey === AppServices.instance.usageCardOwner && target.deviceId === this.selectedDeviceId
      && ownerEpoch === AppServices.instance.auth.sessionEpoch;
    this.incomingBusy = true;
    try {
      if (committed.length > 0) {
        // Ownership was already durable before the crash. An absent/pruned outbox is not
        // permission to send again; the existing session/input recovery remains authoritative.
        const recovered = committed[0];
        if (!recovered.sessionId) throw new Error('INCOMING_COMPOSER_INPUT_UNRESOLVED');
        if (!recovered.documentStorage || recovered.documentStorage !== composerDocumentToStorage(this.newSessionDocument)) {
          this.incomingBlocked = true;
          this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_delivery_unknown'); return;
        }
        AppServices.instance.composerDrafts.clear(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice);
        this.newSessionDocument = emptyComposerDocument(); this.input = ''; this.voiceDictation = false;
        this.onSessionStarted(target.deviceId, recovered.sessionId); return;
      }
      for (const pending of bridge.pendingInputs(target)) {
        if (!pending.sessionId) { this.incomingBlocked = true; this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_delivery_unknown'); return; }
        if (AppServices.instance.inputQueue.hasPersistedDocument(target.deviceId, pending.sessionId, pending.clientId)) {
          await bridge.reconcileInput(target, pending.clientId, 'owned');
          if (!isCurrent()) return;
          if (incomingComposerReceipts(this.newSessionDocument).some((id: string): boolean => pending.batchIds.includes(id))) {
            const owned = bridge.committedInputs(target, incomingComposerReceipts(this.newSessionDocument))
              .find((input): boolean => input.clientId === pending.clientId);
            if (!owned || !owned.documentStorage || owned.documentStorage !== composerDocumentToStorage(this.newSessionDocument)) {
              this.incomingBlocked = true;
              this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_delivery_unknown'); return;
            }
            AppServices.instance.composerDrafts.clear(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice);
            this.newSessionDocument = emptyComposerDocument(); this.input = ''; this.voiceDictation = false;
          }
          this.onSessionStarted(target.deviceId, pending.sessionId); return;
        }
        // This new-task pipeline never dispatches before the owned ledger transition.
        // A still-queued bridge entry plus no exact reserved record is proven pre-dispatch absence.
        await bridge.reconcileInput(target, pending.clientId, 'absent');
        if (!isCurrent()) return;
      }
      this.incomingBlocked = false;
      if (this.newSessionDraftDevice !== target.deviceId) {
        if (!this.incomingDraftMatchesTarget()) throw new Error('INCOMING_COMPOSER_TARGET_MISMATCH');
        this.newSessionDraftDevice = target.deviceId;
        this.newSessionDraftOwner = target.ownerKey;
        AppServices.instance.composerDrafts.save(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDocument, this.newSessionDraftDevice);
        await AppServices.instance.composerDrafts.flush(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice);
        if (!isCurrent()) return;
      }
      const port = new IncomingComposerPagePort(
        async (_target: IncomingShareDestination): Promise<ComposerDocument> => {
          if (!isCurrent()) throw new Error('INCOMING_COMPOSER_STALE'); return this.newSessionDocument;
        },
        async (_target: IncomingShareDestination, expected: string, document: ComposerDocument): Promise<boolean> => {
          if (!isCurrent() || composerDocumentToStorage(this.newSessionDocument) !== expected) return false;
          this.newSessionDocument = document; this.input = composerDocumentProjectedText(document); this.newSessionInputRevision++;
          AppServices.instance.composerDrafts.save(NEW_SESSION_COMPOSER_DRAFT_ID, document, this.newSessionDraftDevice);
          await AppServices.instance.composerDrafts.flush(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice);
          if (!isCurrent()) throw new Error('INCOMING_COMPOSER_STALE'); return true;
        });
      const delivery = await bridge.consume(target, port);
      if (!isCurrent()) return;
      const key = JSON.stringify([target.ownerKey, target.deviceId, delivery.batchIds]);
      if (key === this.incomingConsumedKey) { this.incomingBlocked = false; return; }
      this.incomingDelivery = delivery;
      const existing = this.incomingUriSet(), missing = delivery.files.filter((file: IncomingComposerFile): boolean => !existing.includes(file.uri));
      if (missing.length > this.remainingImageSlots()) throw new Error('INCOMING_COMPOSER_QUEUE_FULL');
      for (const file of missing) {
        if (file.mime.startsWith('image/')) {
          const image = new ComposerImage(); image.uri = file.uri; image.name = file.name;
          this.composerImages = this.composerImages.concat([image]); this.startComposerImageUpload(image, this.composerImages.length - 1, true);
        } else this.fileQueue.enqueueFiles([{ uri: file.uri, name: file.name, mimeType: file.mime }]);
      }
      bridge.ack(delivery, this.incomingUriSet()); this.incomingConsumedKey = key; this.incomingBlocked = false;
      this.composerSurfaceVisible = true;
    } catch (_error) {
      if (isCurrent()) { this.incomingBlocked = true; this.error = harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_failed'); }
    } finally {
      this.incomingBusy = false;
      if (this.pageActive && generation !== this.incomingGeneration) void this.consumeIncomingDraft();
    }
  }

  private forgetIncomingFile(uri: string): boolean {
    const bridge = AppServices.instance.incomingComposer, delivery = this.incomingDelivery;
    const file = delivery?.files.find((file: IncomingComposerFile): boolean => file.uri === uri);
    if (bridge === null || delivery === null || !file) return true;
    try {
      void bridge.removeFile(delivery.target, file.id);
      this.incomingDelivery = bridge.retainDraftDelivery(delivery);
      const document = bridge.clearDiscardedReceipts(delivery.target, this.newSessionDocument);
      if (document !== this.newSessionDocument) this.setNewSessionDocument(document, true);
      return true;
    } catch {
      if (this.pageActive) this.error = harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_failed');
      return false;
    }
  }

  /** trailing debounce 之外再做固定间隔检查点，持续输入时也不会一直没有落盘版本。 */
  private scheduleNewSessionDraftCheckpoint(): void {
    if (this.newSessionDraftCheckpointTimer >= 0) return;
    this.newSessionDraftCheckpointTimer = setTimeout(() => {
      this.newSessionDraftCheckpointTimer = -1;
      if (!this.pageActive) return;
      void AppServices.instance.composerDrafts.flush(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice).catch(() => {});
    }, NEW_SESSION_DRAFT_CHECKPOINT_MS);
  }

  private cancelNewSessionDraftCheckpoint(): void {
    if (this.newSessionDraftCheckpointTimer < 0) return;
    clearTimeout(this.newSessionDraftCheckpointTimer);
    this.newSessionDraftCheckpointTimer = -1;
  }

  private parkDraftAttachments(): void {
    if (this.draftSyncExcluded || this.attachmentsHandedOff || (!this.composerImages.length && !this.fileQueue.files.length)) return;
    const tray = new NewSessionAttachments(this.selectedDeviceId, this.composerImages, this.fileQueue.files);
    this.composerHost.trays.get(this.selectedDeviceId)?.cancel();
    this.composerHost.trays.set(this.selectedDeviceId, tray);
    this.attachmentsHandedOff = true;
  }

  private takeDraftAttachments(device: string): void {
    const tray = this.composerHost.trays.get(device);
    if (!tray || this.pendingEditDraft) return;
    this.composerHost.trays.delete(device);
    this.composerImages = tray.images;
    this.fileQueue.swapTray(tray.files);
    for (const image of tray.images) {
      if (image.status !== 'uploading') continue;
      const refresh = (): void => {
        if (this.pageActive && this.composerImages.includes(image)) this.syncComposerImages();
      };
      image.onTransferredProgress = refresh;
      const finish = (): void => {
        if (image.onTransferredProgress !== refresh) return;
        image.onTransferredProgress = undefined;
        refresh();
      };
      void image.uploadTask.then(finish, finish);
    }
    for (const file of tray.files) {
      if (file.status !== 'uploading') continue;
      const refresh = (): void => {
        if (this.pageActive && this.fileQueue.files.includes(file)) this.fileQueue.swapTray(this.fileQueue.files);
      };
      file.onTransferredProgress = refresh;
      const finish = (): void => {
        if (file.onTransferredProgress !== refresh) return;
        file.onTransferredProgress = undefined;
        refresh();
      };
      void file.uploadTask.then(finish, finish);
    }
  }

  private disposeUnsentAttachments(materializingAttachmentId: string = ''): void {
    if (this.attachmentsDisposed) return;
    this.attachmentsDisposed = true;
    this.releaseUnsentTray(materializingAttachmentId);
  }

  private releaseUnsentTray(materializingAttachmentId: string, switching: boolean = false): void {
    this.cancelImagePicking();
    const images = this.composerImages.slice();
    const files = this.fileQueue.files.slice();
    this.composerImages = [];
    this.composerFiles = [];
    this.fileQueue.files = [];
    this.fileQueue.cancelPicking();
    for (let i = 0; i < images.length; i++) {
      if (images[i].creationOwned) continue;
      BackgroundUpload.cancel(images[i].localId);
      images[i].uploadRevision += 1;
      images[i].removed = true;
      if (imageDraftId(images[i]) === materializingAttachmentId || this.trayEpoch !== AppServices.instance.auth.sessionEpoch) continue;
      if (!switching || (!images[i].draftId && (images[i].uploadedHere || images[i].ref === null))) this.recycleComposerImage(images[i]);
    }
    for (let i = 0; i < files.length; i++) {
      if (files[i].creationOwned) continue;
      BackgroundUpload.cancel(files[i].localId);
      files[i].uploadRevision += 1;
      files[i].removed = true;
      if (this.trayEpoch !== AppServices.instance.auth.sessionEpoch || (switching && (files[i].draftId || !files[i].uploadedHere))) continue;
      const ref = files[i].ref;
      if (ref !== null && fileDraftId(files[i]) !== materializingAttachmentId) this.recycleComposerFileRef(ref);
    }
  }

  private restoreEditTarget(draft: NewSessionEditDraft): void {
    if (draft.agentKind !== 'acp') {
      this.selectedAgentKind = this.editDraftAgentKind(draft.agentKind);
      return;
    }
    this.pickerPluginDevice = draft.deviceId;
    this.pickerPluginProvider = draft.providerId;
    this.pickerPluginModel = draft.model || 'default';
    this.pickerPluginModelLabel = this.pickerPluginModel;
    this.pickerPluginExecution = draft.agentDeviceId === draft.deviceId ? '' : draft.agentDeviceId;
    this.permissionMode = draft.permissionMode;
    this.planModeEnabled = false;
    this.effort = draft.effort;
    this.fastMode = draft.fastMode;
    this.fastModeTier = draft.fastModeTier;
    this.recoveredPluginDraft = draft;
    this.recoveredPluginVerified = false;
  }

  private pluginPeerReady: boolean | undefined = undefined;
  private verifyingPlugin: boolean = false;
  private pluginVerificationGeneration: number = 0;

  private invalidatePluginVerification(): void {
    ++this.pluginVerificationGeneration;
    this.verifyingPlugin = false;
    this.recoveredPluginVerified = false;
  }

  private async verifyRecoveredPlugin(): Promise<void> {
    const draft = this.recoveredPluginDraft;
    const app = AppServices.instance;
    if (!draft || this.recoveredPluginVerified || this.verifyingPlugin || draft.deviceId !== this.selectedDeviceId ||
      app.client.getStatus() !== 'online' || !this.canCreateOnDevice(draft.deviceId)) return;
    const device = this.pickerPluginExecution || draft.deviceId;
    if (!this.canCreateOnDevice(device) || !draft.pluginEngineKey || pluginEngineKey(draft.providerId) !== draft.pluginEngineKey) return;
    const scope = app.moduleScope;
    const generation = ++this.pluginVerificationGeneration;
    this.verifyingPlugin = true;
    try {
      const verified = await app.pluginEngines.verifyRecovered(device, draft.providerId, this.pickerPluginModel, !!this.pickerPluginExecution);
      if (!verified || generation !== this.pluginVerificationGeneration || !this.pageActive || this.recoveredPluginDraft !== draft ||
        this.selectedDeviceId !== draft.deviceId || app.moduleScope !== scope || !this.canCreateOnDevice(device)) return;
      const engine = app.pluginEngines.find(device, draft.providerId);
      if (!engine) return;
      const model = pluginPickerModels(engine, this.pickerPluginModel).find((row: PluginEngineModel): boolean => row.id === this.pickerPluginModel);
      if (!model) return;
      this.permissionMode = routedAcpPermission(engine, draft.permissionMode, draft.permissionMode === 'plan');
      this.permissionModeBeforePlan = this.permissionMode;
      this.effort = model.efforts.includes(draft.effort) ? draft.effort : '';
      this.pickerPluginModelLabel = model.label;
      this.recoveredPluginVerified = true;
    } catch (_) {
      // Missing permission support keeps the recovered target visible for explicit reselection.
    } finally {
      if (generation === this.pluginVerificationGeneration) this.verifyingPlugin = false;
    }
  }

  private hasPluginTarget(): boolean {
    return this.pickerPluginDevice === this.selectedDeviceId && (!!this.pickerPluginProvider || !!this.recoveredPluginDraft);
  }

  private editDraftAgentKind(value: string): NewAgentKind {
    if (value === 'codex') return 'codex';
    if (value === 'pi') return 'pi';
    return 'claude-code';
  }

  private editDraftImages(refs: RemoteImageRef[], preserveAll: boolean = false): ComposerImage[] {
    const images: ComposerImage[] = [];
    for (let i = 0; i < refs.length && (preserveAll || images.length < MAX_COMPOSER_IMAGES); i++) {
      const image = new ComposerImage();
      image.uri = refs[i].base64.length > 0
        ? `data:${refs[i].mimeType.length > 0 ? refs[i].mimeType : 'image/png'};base64,${refs[i].base64}`
        : refs[i].url;
      image.name = refs[i].originalName.length > 0 ? refs[i].originalName : `image-${i + 1}`;
      image.status = 'ready';
      image.ref = refs[i];
      images.push(image);
    }
    return images;
  }

  private resolveEditDraftImagePreviews(): void {
    for (let i = 0; i < this.composerImages.length; i++) {
      const image = this.composerImages[i];
      if (image.ref === null || image.ref.base64.length > 0) continue;
      const parsed = parseAttachmentOssRef(image.ref.url);
      if (parsed === null || parsed.ossKey.length === 0) continue;
      void AppServices.instance.auth.getAccessToken().then((token: string | null) => {
        if (token === null || token.length === 0) return Promise.reject(new Error('未登录'));
        return presignGet(parsed.ossKey, token);
      }).then((url: string) => {
        if (image.removed || this.composerImages.indexOf(image) < 0) return;
        image.uri = url;
        this.syncComposerImages();
      }).catch(() => {
        // 预览失败不影响引用再次发送。
      });
    }
  }

  private applyPendingEditRuntime(deviceId: string, agent: NewAgentKind, consume: boolean): void {
    const draft = this.pendingEditDraft;
    if (!draft || draft.deviceId !== deviceId) return;
    if (draft.agentKind === 'acp') {
      if (consume) this.pendingEditDraft = null;
      return;
    }
    if (this.editDraftAgentKind(draft.agentKind) !== agent) return;
    this.model = draft.model;
    this.providerId = draft.providerId;
    this.agentDeviceId = draft.agentDeviceId;
    this.effort = draft.effort;
    this.permissionMode = draft.permissionMode;
    this.permissionModeBeforePlan = draft.permissionMode;
    this.planModeEnabled = draft.planModeEnabled;
    this.fastMode = draft.fastMode;
    this.fastModeTier = draft.fastMode ? draft.fastModeTier : '';
    if (consume) this.pendingEditDraft = null;
  }

  private async restoreWorkspacePreference(): Promise<void> {
    const generation = ++this.workspaceRestoreGeneration;
    const revision = this.workspaceEditRevision;
    const owner = AppServices.instance.auth.cacheAccountId;
    await AppServices.instance.newSessionPreferences.setAccountScope(owner);
    if (!this.pageActive || generation !== this.workspaceRestoreGeneration || revision !== this.workspaceEditRevision
      || this.preserveWorkspaceDraft || this.pendingEditDraft !== null
      || AppServices.instance.auth.cacheAccountId !== owner) return;
    const preferences = AppServices.instance.newSessionPreferences.read();
    const kind = preferences.workspaceKindByDevice[this.selectedDeviceId] ?? preferences.workspaceKind;
    if (kind.length === 0) return;
    this.workspaceKind = kind === 'project' ? 'project' : 'dialogue';
    this.workingDir = preferences.workingDirByDevice[this.selectedDeviceId] ?? '';
  }

  private refreshDevices(requested: string = this.selectedDeviceId): void {
    this.syncCatalogOwner();
    this.devices = AppServices.instance.tasks.deviceList;
    this.taskRevision += 1;
    const incomingPinned = this.routeDeviceId.length > 0
      && AppServices.instance.incomingComposer?.pendingTargets().some((target: IncomingShareDestination): boolean =>
        target.ownerKey === AppServices.instance.usageCardOwner && target.deviceId === this.routeDeviceId && target.sessionId === '') === true;
    let nextDeviceId = incomingPinned ? this.routeDeviceId : requested || this.routeDeviceId;
    if (!nextDeviceId && !this.deviceMenuOpen) {
      const last = AppServices.instance.newSessionPreferences.read().lastDeviceId;
      nextDeviceId = this.devices.find((row: PresenceSnapshot): boolean =>
        row.deviceId === last && this.canCreateOnDevice(row.deviceId))?.deviceId
        ?? this.devices.find((row: PresenceSnapshot): boolean => this.canCreateOnDevice(row.deviceId))?.deviceId ?? '';
    }
    if (nextDeviceId !== this.selectedDeviceId) {
      this.invalidatePageVoice();
      const materializing = this.syncedDraft?.materializingAttachmentId ?? '';
      if (this.syncedDraft !== null) {
        this.closeDraftSync();
        this.newSessionDocument = emptyComposerDocument();
        this.input = '';
        this.voiceDictation = false;
        this.newSessionInputRevision++;
      }
      if (this.selectedDeviceId && !this.attachmentsHandedOff) this.releaseUnsentTray(materializing, true);
      this.selectedDeviceId = nextDeviceId;
      this.takeDraftAttachments(nextDeviceId);
      this.consumeShortcutVoice();
      this.invalidatePluginVerification();
      this.catalogPeerOnline = undefined;
      this.incomingGeneration++; this.incomingConsumedKey = ''; this.incomingDelivery = null;
      if (this.pendingEditDraft === null && !this.preserveWorkspaceDraft) {
        const preferences = AppServices.instance.newSessionPreferences.read();
        const kind = preferences.workspaceKindByDevice[nextDeviceId] ?? preferences.workspaceKind;
        if (kind.length > 0) {
          this.workspaceKind = kind === 'project' ? 'project' : 'dialogue';
          this.workingDir = preferences.workingDirByDevice[nextDeviceId] ?? '';
        }
      }
      if (!this.agentTouched) {
        const sessions = AppServices.instance.tasks.getSessions(nextDeviceId);
        if (sessions.length > 0) {
          this.selectedAgentKind = newAgentKindFromSession(sessions[0]);
        }
      }
      void this.loadRuntimeDefaults(nextDeviceId, this.selectedAgentKind);
      void this.loadRouting();
      void this.consumeIncomingDraft();
    } else if (AppServices.instance.client.getStatus() === 'online' && this.canCreateOnDevice(nextDeviceId)
      && this.catalogPeerOnline !== false && (!this.runtimeDefaultsSettled || !this.composerToolbarReady) && !this.runtimeToolbarLoadActive) {
      // 返回栈可能复用页面实例；离页时已失效旧请求，再进入后需要为同一设备重新加载。
      void this.loadRuntimeDefaults(nextDeviceId, this.selectedAgentKind);
    }
    this.syncCatalogPresence();
    this.updateDraftSync();
    this.syncProjectCatalog();
  }

  private syncProjectCatalog(): void {
    const scope = AppServices.instance.moduleScope;
    if (scope !== this.projectCatalogScope) {
      this.projectCatalogScope = scope;
      this.projectCatalog.reset();
    }
    this.projectCatalog.sync(this.selectedDeviceId,
      AppServices.instance.client.getStatus() === 'online' && this.canCreateOnDevice(this.selectedDeviceId));
  }

  onWorkspacePopupChanged(): void {
    this.onGreetingCoverChanged();
    if (this.workspacePopupOpen) this.projectCatalog.refreshOnOpen();
  }

  private canCreateOnDevice(deviceId: string): boolean {
    if (deviceId.length === 0) return false;
    for (let i = 0; i < this.devices.length; i++) {
      const device = this.devices[i];
      if (device.deviceId === deviceId) return device.online && device.remoteControlEnabled;
    }
    return false;
  }

  private removeProject(project: RecentProject): void {
    const device = this.selectedDeviceId;
    void removeRecentDirectory(this.getUIContext(), device, project.path,
      (): boolean => this.pageActive && this.selectedDeviceId === device, () => this.projectCatalog.removed(device, project.path));
  }

  @Builder
  removeProjectButton(project: RecentProject) {
    UiActionButton({ label: this.taskCopy('v160_task_remove'), onAction: () => this.removeProject(project) })
  }

  @Builder
  removeProjectMenu(project: RecentProject) {
    Menu() { MenuItem({ content: this.taskCopy('v160_task_remove') }).onClick(() => this.removeProject(project)) }
  }

  private recentProjects(): RecentProject[] {
    // 与 Mobile 新建页一致：项目目录来自当前被控电脑最近使用过的任务。
    const sessions = AppServices.instance.tasks.getSessions(this.selectedDeviceId);
    const out: CatalogProject[] = [];
    for (let i = 0; i < sessions.length; i++) {
      const session = sessions[i];
      const path = sessionProjectDirectory(session);
      if (!isTaskListSession(session) || session.status === 'deleted' || session.workspaceKind === 'dialogue' || path.length === 0) continue;
      let found = false;
      for (let j = 0; j < out.length; j++) {
        if (out[j].path === path) {
          found = true;
          if (session.updatedAt > out[j].lastActivityAt) out[j].lastActivityAt = session.updatedAt;
          break;
        }
      }
      if (!found) {
        const project = new CatalogProject();
        project.path = path;
        project.lastActivityAt = session.updatedAt;
        out.push(project);
      }
    }
    return mergeProjectCatalog(out, this.projectCatalogView).map((item: CatalogProject): RecentProject => {
      const project = new RecentProject();
      project.path = item.path;
      project.removable = item.removable;
      project.exists = item.exists;
      project.title = this.projectDisplayTitle(item.path, this.projectAliasRevision);
      project.lastActivityAt = item.lastActivityAt;
      return project;
    });
  }

  private projectDisplayTitle(path: string, _revision: number): string {
    const normalized = normalizeTaskProjectPath(path);
    const sessions = AppServices.instance.tasks.getSessions(this.selectedDeviceId)
      .filter((session: RemoteSession): boolean => session.status !== 'deleted'
        && session.workspaceKind !== 'dialogue' && normalizeTaskProjectPath(sessionProjectDirectory(session)) === normalized);
    return AppServices.instance.taskProjectAliases.resolve(this.selectedDeviceId, sessions) || directoryTitle(path);
  }

  private selectAgent(kind: NewAgentKind): void {
    if (this.creating) return;
    this.recoveredPluginDraft = null;
    this.pickerPluginProvider = '';
    this.agentTouched = true;
    this.selectedAgentKind = kind;
    void this.probeCollab();
    this.error = '';
    void this.loadRuntimeDefaults(this.selectedDeviceId, kind);
  }

  private selectModel(option: RuntimeModelOption): void {
    if (option.agentDeviceId.startsWith('share:') && !this.receivedModelAvailable(option.agentDeviceId, option.providerId, option.id)) return;
    // 被控电脑的模型隐藏设置不适用于其他电脑的目录（那份目录已按它自己的设置过滤）。
    if (option.suspended || (option.agentDeviceId.length === 0 && modelNeedsReselection(
      this.modelVisibilityOverrides, this.selectedAgentKind, option.id, option.providerId))) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_model_reselection_required');
      return;
    }
    if (this.creating || option.availability === 'requires_payment') {
      if (option.availability === 'requires_payment') {
        uiToast(this.getUIContext(), '该模型需要付费后才能使用');
      }
      return;
    }
    this.recoveredPluginDraft = null;
    this.pickerPluginProvider = '';
    this.runtimeModelTouchedGeneration = this.runtimeLoadGeneration;
    // 选模型时会一起 reconcile effort / Fast，后续异步目录回包也不能把它们改回默认值。
    this.runtimeEffortTouchedGeneration = this.runtimeLoadGeneration;
    this.runtimeFastTouchedGeneration = this.runtimeLoadGeneration;
    const nextEffort = reconcileModelEffort(option, this.modelEffortForRow(option));
    const nextFastMode = this.modelFastForRow(option);
    const nextFastTier = this.modelFastTierForRow(option);
    this.selectedRouteId = '';
    this.routeTaskEffort = '';
    this.selectedRouteDevice = '';
    this.model = option.id;
    this.providerId = option.providerId;
    this.agentDeviceId = option.agentDeviceId;
    this.effort = nextEffort;
    this.fastMode = nextFastMode;
    this.fastModeTier = nextFastTier;
    this.error = '';
    this.writeRuntimeChoice(true);
  }

  private togglePlanMode(): void {
    if (this.creating || !this.planModeSupported) return;
    this.runtimePlanTouchedGeneration = this.runtimeLoadGeneration;
    if (!this.planModeEnabled) {
      this.permissionModeBeforePlan = this.permissionMode;
    }
    this.planModeEnabled = !this.planModeEnabled;
  }

  private toggleFastMode(): void {
    const model = this.findModelOption(this.model, this.providerId);
    if (!this.fastModeCapability || model === undefined || !model.supportsFastMode || this.creating) return;
    this.runtimeFastTouchedGeneration = this.runtimeLoadGeneration;
    this.fastMode = !this.fastMode;
    this.fastModeTier = '';
    this.writeRuntimeChoice(false);
  }

  private scheduleWorktreeTarget(): void {
    if (this.voiceDevice !== this.selectedDeviceId) {
      this.invalidatePageVoice();
    }
    const generation = ++this.worktreeGeneration;
    Promise.resolve().then((): void => {
      if (generation === this.worktreeGeneration && this.pageActive) void this.loadWorktreeTarget();
    });
  }

  private async loadWorktreeTarget(): Promise<void> {
    void this.probeCollab();
    const app = AppServices.instance;
    const device = this.selectedDeviceId;
    const cwd = this.workspaceKind === 'project' ? this.workingDir.trim() : '';
    const key = JSON.stringify([app.moduleScope, device, cwd]);
    if (key === this.worktreeKey) return;
    this.worktreeKey = key;
    const request = ++this.worktreeRequest;
    if (this.worktreeOwner !== app.moduleScope) {
      this.worktreeOwner = app.moduleScope;
      this.worktreeBranchCache.clear();
    }
    this.worktreeOnDemand = false;
    this.worktreeTarget = new NewSessionWorktreeTarget();
    this.worktreeBranch = 'HEAD';
    this.worktreeBranchOpen = false;
    const initialToggle = this.toggleRevision;
    this.worktreeEnabled = false;
    this.checkout = new CheckoutState();
    this.checkoutBranch = '';
    this.checkoutBusy = false;
    this.preferenceBusy = false;
    this.branchPreference = new BranchPreference();
    this.worktreeLoading = cwd.length > 0 && device.length > 0;
    if (!this.worktreeLoading) return;
    const current = (): boolean => this.pageActive && this.worktreeKey === key && request === this.worktreeRequest
      && device === this.selectedDeviceId && this.workspaceKind === 'project'
      && cwd === this.workingDir.trim();
    const invoke = app.newSessionWorktree(device, current);
    try {
      const detectArgs: Record<string, Object> = {};
      detectArgs['cwd'] = cwd;
      const target = parseWorktreeTarget(await invoke('worktree:detect-cwd', [detectArgs]));
      if (!current()) return;
      this.worktreeTarget = target;
      this.worktreeBranch = target.sourceBranch;
      this.checkoutBranch = target.sourceBranch;
      if (!target.supported) {
        this.worktreeEnabled = false;
        return;
      }
      const repo = JSON.stringify([app.catalogOwnerScope, device, target.baseRepo]);
      const retained = this.sparseRepo === repo;
      if (!retained) {
        this.sparseRepo = '';
        this.sparseSelection = '';
        this.sparseRows = [];
      }
      const profiles = await sparseProfiles(invoke, target.baseRepo).catch((error: Error): SparseProfile[] | undefined =>
        error.message.includes('CHANNEL_NOT_ALLOWED') ? [] : undefined);
      if (!current()) return;
      if (profiles !== undefined) {
        this.sparseRepo = repo;
        this.sparseRows = profiles;
        if (!retained) this.sparseSelection = profiles.find((row: SparseProfile): boolean => row.recommended)?.id ?? '';
      }
      try {
        const defaults = recordOrEmpty(await invoke('maker:get-new-maker-defaults', [this.selectedAgentKind]));
        if (current() && initialToggle === this.toggleRevision) {
          this.worktreeEnabled = defaults['worktreeEnabled'] === true;
          this.worktreeOnDemand = defaults['worktreeMode'] === 'on-demand';
        }
      } catch (_) {}
      try {
        const prefArgs: Record<string, Object> = {};
        prefArgs['baseRepo'] = target.baseRepo;
        const pref = recordOrEmpty(await invoke('maker:get-new-maker-worktree-branch-pref', [prefArgs]));
        if (current() && this.branchPreference.accept(target.baseRepo, pref)) this.worktreeBranch = this.branchPreference.branch;
      } catch (_) {}
    } catch (_) {
      // 不支持通道或无法验证目标时不允许预创建。
      if (current()) this.worktreeEnabled = false;
    } finally {
      if (current()) {
        this.worktreeLoading = false;
        if (this.actualBranchMode()) void this.checkoutAction('status', '');
      }
    }
  }

  private async openWorktreeBranches(): Promise<void> {
    if (!this.worktreeTarget.supported || this.creating || this.worktreeLoading) return;
    this.worktreeBranchQuery = '';
    this.openLocalPicker('branch');
    await this.loadWorktreeBranches();
  }

  private async loadWorktreeBranches(force: boolean = false): Promise<void> {
    const key = this.worktreeKey;
    const request = ++this.worktreeBranchesRequest;
    const baseRepo = this.worktreeTarget.baseRepo;
    const cacheKey = JSON.stringify([key, baseRepo]);
    const current = (): boolean => this.pageActive && this.worktreeKey === key && request === this.worktreeBranchesRequest;
    if (force) this.worktreeBranchCache.delete(cacheKey);
    const cached = this.worktreeBranchCache.get(cacheKey);
    this.worktreeBranches = cached ?? new NewSessionWorktreeBranches();
    this.worktreeBranchesFailed = false;
    this.worktreeBranchesLoading = cached === undefined;
    if (cached !== undefined) return;
    try {
      const invoke = AppServices.instance.newSessionWorktree(this.selectedDeviceId, current);
      const branches = await readNewSessionWorktreeBranches(invoke, baseRepo);
      if (!current()) return;
      this.worktreeBranches = branches;
      this.worktreeBranchCache.set(cacheKey, this.worktreeBranches);
      this.worktreeBranchesLoading = false;
    } catch (_) {
      if (!current()) return;
      this.worktreeBranchesLoading = false;
      this.worktreeBranchesFailed = true;
    }
  }

  private async saveWorktreePreference(branch: string = '', onDemand?: boolean): Promise<void> {
    if (!this.worktreeTarget.supported || this.worktreeLoading || this.creating || this.preferenceBusy || this.checkoutBusy) return;
    const request = this.worktreeRequest;
    const current = (): boolean => this.pageActive && request === this.worktreeRequest;
    const invoke = AppServices.instance.newSessionWorktree(this.selectedDeviceId, current);
    this.preferenceBusy = true;
    try {
      if (branch) {
        const repo = this.worktreeTarget.baseRepo;
        const args: Record<string, Object> = { 'baseRepo': repo, 'sourceBranch': branch };
        const result = await invoke('maker:apply-new-maker-worktree-branch-pref', [args]);
        if (current() && this.branchPreference.accept(repo, result)) this.worktreeBranch = this.branchPreference.branch;
      } else {
        const revision = this.toggleRevision;
        const enabled = onDemand !== undefined || !this.worktreeEnabled;
        const deferred = enabled && (onDemand ?? this.allowOnDemand());
        const args: Record<string, Object> = { 'worktreeEnabled': enabled };
        if (deferred) args['worktreeMode'] = 'on-demand';
        await invoke('maker:apply-new-maker-worktree-pref', [args]);
        if (current()) {
          if (revision === this.toggleRevision) this.worktreeEnabled = enabled;
          this.worktreeOnDemand = deferred;
        }
      }
    } catch (error) {
      if (current()) {
        uiToast(this.getUIContext(), this.taskCopy('v160_task_recheck'));
        this.worktreeKey = '';
        void this.loadWorktreeTarget();
      }
    } finally {
      if (current()) {
        this.preferenceBusy = false;
        if (!branch && this.actualBranchMode()) void this.checkoutAction('status', '');
      }
    }
  }

  private canDeferWorktree(): boolean {
    return this.worktreeEnabled && this.allowOnDemand();
  }

  private allowOnDemand(): boolean {
    return this.worktreeTarget.supportsOnDemand && !this.hasPluginTarget() && !this.agentDeviceId;
  }

  private actualBranchMode(): boolean {
    return !this.worktreeEnabled && this.worktreeTarget.supportsCheckout;
  }

  private selectWorktreeBranch(branch: string): void {
    this.getUIContext().getFocusController().clearFocus();
    this.worktreeBranchOpen = false;
    if (this.actualBranchMode()) {
      if (branch !== this.checkoutBranch) void this.checkoutAction('status', branch);
    } else if (this.worktreeBranch !== branch) void this.saveWorktreePreference(branch);
  }

  private async checkoutAction(action: string, target: string): Promise<void> {
    if (this.checkoutBusy || this.creating || this.preferenceBusy) return;
    const request = this.worktreeRequest;
    const current = (): boolean => this.pageActive && request === this.worktreeRequest;
    const invoke = AppServices.instance.newSessionWorktree(this.selectedDeviceId, current);
    const repo = this.worktreeTarget.baseRepo;
    this.checkoutBusy = true;
    try {
      let next = await runCheckout(invoke, repo, action, this.checkout, target, current);
      if (!current()) return;
      if (action === 'status' && target && !next.blocked && !next.files.length && this.actualBranchMode()) {
        next.branch = target;
        next = await runCheckout(invoke, repo, 'switch', next, 'carry', current);
        if (!current()) return;
      }
      if (action === 'status' && !target && next.current === this.checkoutBranch) {
        next.receipt = this.checkout.receipt;
        next.notice = this.checkout.notice;
        next.suffix = this.checkout.suffix;
      }
      if (!this.actualBranchMode()) next.branch = '';
      this.checkout = next;
      if (next.current) this.checkoutBranch = next.current === next.head ? 'HEAD' : next.current;
      this.worktreeBranchCache.clear();
    } catch (error) {
      if (current()) uiToast(this.getUIContext(), (error as Error).message);
    } finally {
      if (current()) this.checkoutBusy = false;
    }
  }

  @Builder
  checkoutActions() {
    if (this.checkoutBusy) {
      Text(this.taskCopy('v160_task_switching')).fontColor($r('app.color.text_secondary')).fontSize(UI_FONT_SECONDARY)
    } else if (this.checkout.branch) {
      Text(this.taskCopy('v160_task_switch_to') + displayWorktreeBranch(this.checkout.branch) + this.taskCopy('v160_task_before_switch'))
        .fontColor($r('app.color.text_primary')).fontSize(UI_FONT_SECONDARY)
      Scroll() {
        Text(this.checkout.files.join('\n')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
      }.constraintSize({ maxHeight: 140 })
      Flex({ wrap: FlexWrap.Wrap }) {
        UiActionButton({ label: this.taskCopy('v160_task_carry'), actionEnabled: this.checkout.carryAllowed,
          onAction: () => { void this.checkoutAction('switch', 'carry'); } })
        UiActionButton({ label: this.taskCopy('v160_task_stash'), onAction: () => { void this.checkoutAction('switch', 'stash'); } })
        UiActionButton({ label: this.taskCopy('v160_task_use_tree'), onAction: () => {
          const branch = this.checkout.branch;
          const request = this.worktreeRequest;
          this.checkout = new CheckoutState();
          void this.saveWorktreePreference().then(() => {
            if (this.pageActive && request === this.worktreeRequest && this.worktreeEnabled) void this.saveWorktreePreference(branch);
          });
        } })
        UiActionButton({ label: this.taskCopy('v160_task_cancel'), onAction: () => { this.checkout = new CheckoutState(); } })
      }
    } else {
      if (this.checkout.blocked || this.checkout.notice) {
        Text(this.checkout.blocked ? this.taskCopy(this.checkout.blocked) : this.taskCopy('v160_task_switched')
          + this.checkout.notice + (this.checkout.suffix ? this.taskCopy(this.checkout.suffix) : '')).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_primary'))
      }
      if (this.checkout.receipt) {
        UiActionButton({ label: this.taskCopy('v160_task_undo_switch'), onAction: () => { void this.checkoutAction('undo', ''); } })
      }
      ForEach(this.checkout.stashes, (stash: CheckoutStash) => {
        UiActionButton({ label: this.taskCopy('v160_task_restore_stash') + stash.branch, onAction: () => { void this.checkoutAction('restore', stash.id); } })
      }, (stash: CheckoutStash): string => stash.id)
    }
  }

  private selectDialogue(): void {
    this.workspaceEditRevision += 1;
    this.browseGeneration += 1;
    this.browseLoading = false;
    this.workspaceKind = 'dialogue';
    this.workingDir = '';
    AppServices.instance.newSessionPreferences.save(this.selectedDeviceId, 'dialogue', '');
    this.workspacePopupOpen = false;
    this.browseOpen = false;
    this.showHiddenDirectories = false;
  }

  private selectProject(path: string): void {
    this.workspaceEditRevision += 1;
    const value = path;
    if (value.trim().length === 0) return;
    this.browseGeneration += 1;
    this.browseLoading = false;
    this.workspaceKind = 'project';
    this.workingDir = value;
    AppServices.instance.newSessionPreferences.save(this.selectedDeviceId, 'project', value);
    this.workspacePopupOpen = false;
    this.browseOpen = false;
    this.browseError = '';
    this.showHiddenDirectories = false;
  }

  private async loadRouting(force: boolean = false): Promise<void> {
    const device = this.selectedDeviceId;
    const store = AppServices.instance.modelRouting;
    this.routingSnapshot = store.snapshot(device);
    try {
      const snapshot = await store.load(device, force);
      if (this.pageActive && this.selectedDeviceId === device) this.routingSnapshot = snapshot;
    } catch (_error) {
      if (this.pageActive && this.selectedDeviceId === device) this.routingSnapshot = store.snapshot(device);
    }
  }

  /** Composer 的上下文 Sheet 与详情页同层级：图片、计划和运行时设置都从这里进入。 */
  private openContextSheet(page: string = 'main'): void {
    if (this.creating || this.incomingBusy || this.incomingBlocked || this.pickingImages || this.pickingFiles) return;
    this.contextSheetPage = page;
    this.contextSelectedUris = [];
    try {
      this.recentPickerController.setData(DataType.SET_SELECTED_URIS, []);
    } catch (e) {
      // Picker 尚未挂载时无需清理；下一次打开仍从空选择开始。
    }
    if (page === 'model') {
      this.composerSurfaceVisible = true;
      void this.loadRouting();
    }
    if (page === 'model') {
      this.modelPickerPositionPending = true;
      this.modelPickerUserMoved = false;
      this.modelPickerHeight = 0;
      this.modelQuotaGeneration += 1;
      this.modelQuotaRequested.clear();
      this.modelQuotaValues = [];
    }
    this.getUIContext().getFocusController().clearFocus();
    this.contextSheetOpen = true;
    if (page === 'model') {
      void this.refreshRemoteAgentCatalogs();
      void this.refreshModelQuotas();
    }
  }

  private openComposerControlPopup(page: string): void {
    if (this.creating || this.pickingImages || this.pickingFiles) return;
    this.retryExpiredCatalog();
    this.contextSheetPage = page;
    this.restoreComposerFocusOnSheetDisappear = true;
    if (page === 'model') void this.loadRouting();
    this.composerBlurGeneration += 1;
    this.modelEffortPickerKey = '';
    if (page === 'model') this.pendingPopupModelSelection = null;
    if (page === 'model') {
      this.pickerAllProviders = true;
      this.pickerSourceFilter = this.currentPickerSourceKey();
      this.pickerModelSearch = '';
      this.modelPickerPositionPending = true;
      this.modelPickerUserMoved = false;
      this.modelPickerHeight = 0;
      this.selectedModelArea = null;
      this.modelQuotaGeneration += 1;
      this.modelQuotaRequested.clear();
      this.modelQuotaValues = [];
    }
    this.composerFocused = false;
    this.composerSurfaceVisible = false;
    this.getUIContext().getFocusController().clearFocus();
    this.composerPermissionPopupOpen = page === 'permission';
    this.composerAgentPopupOpen = page === 'agent';
    this.composerModelPopupOpen = page === 'model';
    if (page === 'model') this.openPickerExtras();
    if (page === 'model') void this.refreshRemoteAgentCatalogs();
    if (page === 'model') void this.refreshModelQuotas();
  }

  private async refreshModelQuotas(): Promise<void> {
    const generation = this.modelQuotaGeneration;
    const deviceId = this.selectedDeviceId;
    const accountId = AppServices.instance.auth.cacheAccountId;
    try {
      await AppServices.instance.modelRouting.load(deviceId);
    } catch (_error) {
      // The optional route section exposes its own unsupported/stale state.
    }
    if (generation !== this.modelQuotaGeneration || accountId !== AppServices.instance.auth.cacheAccountId) return;
    this.routingSnapshot = AppServices.instance.modelRouting.snapshot(deviceId);
    const options = this.visibleModelOptions().filter((option: RuntimeModelOption): boolean => {
      if (option.agentDeviceId.startsWith('share:') || (!option.subscription && !option.openAiSubscription)) return false;
      const key = modelQuotaKey(deviceId, option);
      if (this.modelQuotaRequested.has(key)) return false;
      this.modelQuotaRequested.add(key);
      return true;
    });
    const invoke = async (target: string, channel: string, args: Object[]): Promise<Object | undefined> => {
      if (!this.pageActive || generation !== this.modelQuotaGeneration
        || accountId !== AppServices.instance.auth.cacheAccountId
        || deviceId !== this.selectedDeviceId) return undefined;
      if (!this.composerModelPopupOpen && !(this.contextSheetOpen && this.contextSheetPage === 'model')) return undefined;
      await AppServices.instance.openLink(target);
      if (!this.pageActive || generation !== this.modelQuotaGeneration
        || accountId !== AppServices.instance.auth.cacheAccountId
        || deviceId !== this.selectedDeviceId) return undefined;
      const rpc = new DlInvokeOptions();
      rpc.channel = channel;
      rpc.args = args;
      return unwrapInvokeResult(await AppServices.instance.client.invoke(target, rpc));
    };
    const values = await readModelPickerQuotas(deviceId, options, invoke);
    const samples = await readModelRouteQuotas(deviceId, this.routingSnapshot.catalog,
      this.modelQuotaValues.concat(values), this.modelQuotaRequested, invoke);
    if (generation !== this.modelQuotaGeneration || !this.pageActive
      || deviceId !== this.selectedDeviceId || accountId !== AppServices.instance.auth.cacheAccountId) return;
    this.modelQuotaValues = this.modelQuotaValues.concat(values, samples);
  }

  private positionSelectedModel(area: Area): void {
    this.selectedModelArea = area;
    if (!this.modelPickerPositionPending || this.modelPickerUserMoved || this.modelPickerHeight <= 0) return;
    const top = Number(area.globalPosition.y);
    if (!Number.isFinite(top)) return;
    const delta = top - this.modelPickerTop - (this.modelPickerHeight - Number(area.height)) / 2;
    if (!Number.isFinite(delta)) return;
    this.modelPickerPositionPending = false;
    this.modelPickerScroller.scrollTo({
      xOffset: 0,
      yOffset: Math.max(0, this.modelPickerScroller.currentOffset().yOffset + delta),
      animation: false,
    });
  }

  private composerPickerOpen(): boolean {
    return this.composerPermissionPopupOpen || this.composerAgentPopupOpen || this.composerModelPopupOpen
      || this.localPickerTitle().length > 0;
  }

  private dismissActiveComposerPicker(): boolean {
    if ((this.composerModelPopupOpen || this.contextSheetOpen) && this.pickerDetails !== null) {
      this.pickerDetails = null;
      return true;
    }
    if (this.localPickerTitle()) {
      this.getUIContext().getFocusController().clearFocus();
      const needsDefaultDevice = this.deviceMenuOpen && !this.selectedDeviceId;
      this.deviceMenuOpen = false;
      if (needsDefaultDevice) this.refreshDevices();
      this.workspacePopupOpen = false;
      this.worktreeBranchOpen = false;
      return true;
    }
    if (!this.composerPickerOpen()) return false;
    this.dismissComposerControlPopup(this.composerPermissionPopupOpen ? 'permission'
      : this.composerModelPopupOpen ? 'model' : 'agent');
    return true;
  }

  private dismissComposerControlPopup(page: string): void {
    let pendingModelSelection: RuntimeModelOption | null = null;
    if (page === 'permission') this.composerPermissionPopupOpen = false;
    if (page === 'agent') this.composerAgentPopupOpen = false;
    if (page === 'model') {
      if (this.composerModelPopupOpen) this.getUIContext().getFocusController().clearFocus();
      this.composerModelPopupOpen = false;
      this.stopRemoteDiscovery();
      this.modelEffortPickerKey = '';
      pendingModelSelection = this.pendingPopupModelSelection;
      this.pendingPopupModelSelection = null;
    }
    // Popup 自动退场与模型行主动关闭共用同一条模型提交、焦点恢复路径。
    if (pendingModelSelection !== null) this.selectModel(pendingModelSelection);
  }

  private handleComposerFocusChange(focused: boolean): void {
    this.composerFocused = focused;
    if (focused) {
      this.composerBlurGeneration += 1;
      this.composerSurfaceVisible = true;
      return;
    }
    const generation = ++this.composerBlurGeneration;
    setTimeout(() => {
      if (generation !== this.composerBlurGeneration || this.composerFocused
        || this.contextSheetOpen || this.composerPermissionPopupOpen
        || this.composerAgentPopupOpen || this.composerModelPopupOpen) return;
      if (this.composerImages.length > 0 || this.composerFiles.length > 0) return;
      this.composerSurfaceVisible = false;
    }, 0);
  }

  private expandComposerForEditing(): void {
    if (this.creating) return;
    this.composerBlurGeneration += 1;
    this.composerSurfaceVisible = true;
    this.composerFocused = true;
    setTimeout(() => {
      if (!this.pageActive) return;
      try {
        this.getUIContext().getFocusController().requestFocus('new-session-composer-input');
      } catch (_err) {
        // 页面正在切换时保持展开态，下一次点击仍可直接进入输入。
      }
    }, 0);
  }

  private returnToComposerAfterModelSheet(): void {
    this.restoreComposerFocusOnSheetDisappear = true;
    this.contextSheetOpen = false;
    this.composerPermissionPopupOpen = false;
    this.composerAgentPopupOpen = false;
    if (this.composerModelPopupOpen) this.getUIContext().getFocusController().clearFocus();
    this.composerModelPopupOpen = false;
    this.stopRemoteDiscovery();
    this.modelEffortPickerKey = '';
    this.composerBlurGeneration += 1;
    this.composerSurfaceVisible = true;
    this.composerFocused = false;
  }

  private restoreComposerFocusAfterSheetDisappear(): void {
    if (!this.restoreComposerFocusOnSheetDisappear || !this.pageActive) return;
    this.restoreComposerFocusOnSheetDisappear = false;
    this.composerBlurGeneration += 1;
    this.composerSurfaceVisible = true;
    this.composerFocused = true;
    try {
      this.getUIContext().getFocusController().requestFocus('new-session-composer-input');
    } catch (e) {
      // 页面退场或输入节点尚未恢复时保持展开态，用户仍可直接点击继续输入。
    }
  }

  private remainingImageSlots(): number {
    // 图片与普通文件共享每条消息的 20 个附件上限，和详情页 Composer 保持一致。
    return Math.max(0, MAX_COMPOSER_IMAGES
      - this.composerImages.length - this.fileQueue.files.length);
  }

  private selectRecentImage(uri: string): void {
    if (uri.length === 0 || this.contextSelectedUris.includes(uri)) return;
    if (this.contextSelectedUris.length >= this.remainingImageSlots()) {
      uiToast(this.getUIContext(), `最多添加 ${MAX_COMPOSER_IMAGES} 张图片`);
      return;
    }
    this.contextSelectedUris = this.contextSelectedUris.concat([uri]);
  }

  private deselectRecentImage(uri: string): void {
    this.contextSelectedUris = this.contextSelectedUris.filter((value: string) => value !== uri);
  }

  private addRecentSelection(): void {
    const uris = this.contextSelectedUris.slice();
    this.contextSheetOpen = false;
    this.contextSelectedUris = [];
    this.enqueueImageUris(uris);
  }

  private pickImages(): void {
    if (this.pickingImages || this.creating) return;
    const remaining = this.remainingImageSlots();
    if (remaining <= 0) {
      uiToast(this.getUIContext(), `最多添加 ${MAX_COMPOSER_IMAGES} 张图片`);
      return;
    }
    this.contextSheetOpen = false;
    this.pickingImages = true;
    const context = getContext(this) as common.UIAbilityContext;
    const generation = ++this.imagePickerGeneration;
    setTimeout(() => {
      if (generation !== this.imagePickerGeneration) return;
      if (!this.pageActive || this.creating || this.attachmentsDisposed) {
        this.pickingImages = false;
        return;
      }
      pickComposerMedia(context, remaining).then((selection: ComposerMediaSelection) => {
        if (generation !== this.imagePickerGeneration) return;
        this.pickingImages = false;
        if (this.pageActive && !this.creating && !this.attachmentsDisposed) {
          this.enqueueImageUris(selection.images);
          this.fileQueue.enqueueFiles(selection.files);
        }
      }).catch(() => {
        if (generation !== this.imagePickerGeneration) return;
        this.pickingImages = false;
      });
    }, 160);
  }

  private takePhoto(): void {
    if (this.pickingImages || this.creating || this.remainingImageSlots() <= 0) {
      if (this.remainingImageSlots() <= 0) {
        uiToast(this.getUIContext(), `最多添加 ${MAX_COMPOSER_IMAGES} 张图片`);
      }
      return;
    }
    this.contextSheetOpen = false;
    this.pickingImages = true;
    const context = getContext(this) as common.UIAbilityContext;
    const generation = ++this.imagePickerGeneration;
    setTimeout(() => {
      if (generation !== this.imagePickerGeneration) return;
      if (!this.pageActive || this.creating || this.attachmentsDisposed) {
        this.pickingImages = false;
        return;
      }
      takePhotoUri(context).then((uri: string) => {
        if (generation !== this.imagePickerGeneration) return;
        this.pickingImages = false;
        if (this.pageActive && !this.creating && !this.attachmentsDisposed && uri.length > 0) {
          this.enqueueImageUris([uri]);
        }
      }).catch(() => {
        if (generation !== this.imagePickerGeneration) return;
        this.pickingImages = false;
        if (this.pageActive && !this.creating && !this.attachmentsDisposed) {
          uiToast(this.getUIContext(), '无法打开相机');
        }
      });
    }, 160);
  }

  private pickFiles(): void {
    if (this.pickingFiles || this.creating) return;
    if (this.fileQueue.remainingSlots() <= 0) {
      uiToast(this.getUIContext(), '每条消息最多添加 20 个附件');
      return;
    }
    this.contextSheetOpen = false;
    this.fileQueue.pick(getContext(this) as common.UIAbilityContext,
        (uris: string[]): void => this.enqueueImageUris(uris));
  }

  private enqueueImageUris(uris: string[]): void {
    let remaining = this.remainingImageSlots();
    let accepted = 0;
    for (let i = 0; i < uris.length && remaining > 0; i++) {
      const uri = uris[i];
      let duplicate = false;
      for (let j = 0; j < this.composerImages.length; j++) {
        if (this.composerImages[j].uri === uri) {
          duplicate = true;
          break;
        }
      }
      if (duplicate) continue;
      this.uploadComposerImage(uri, this.composerImages.length + accepted);
      accepted += 1;
      remaining -= 1;
    }
    if (uris.length > accepted && remaining <= 0) {
      uiToast(this.getUIContext(), `最多添加 ${MAX_COMPOSER_IMAGES} 张图片`);
    }
  }

  private replaceMarkedImage(draftId: string, path: string): boolean {
    const index = markedImageIndex(this.composerImages, draftId);
    if (index < 0) return false;
    const localId = this.composerImages[index].localId;
    this.removeComposerImage(localId);
    if (this.composerImages.some((row: ComposerImage): boolean => row.localId === localId)) return false;
    this.uploadComposerImage(path, index);
    return true;
  }

  private uploadComposerImage(uri: string, index: number): void {
    const image = new ComposerImage();
    image.uri = uri;
    image.name = `image-${index + 1}`;
    this.composerImages = this.composerImages.slice(0, index).concat([image], this.composerImages.slice(index));
    this.startComposerImageUpload(image, index);
  }

  private isCurrentComposerImageUpload(image: ComposerImage, revision: number): boolean {
    return isUploadRevisionCurrent(
      image.uploadRevision, revision, image.removed, image.creationOwned || this.composerImages.indexOf(image) >= 0);
  }

  private startComposerImageUpload(
    image: ComposerImage,
    index: number,
    preserveName: boolean = false,
  ): void {
    const previousName = preserveName ? image.name : '';
    image.removed = false;
    image.status = 'uploading';
    image.ref = null;
    image.uploadRevision += 1;
    const revision = image.uploadRevision;
    this.syncComposerImages();
    const uploadDevice = this.selectedDeviceId;
    image.uploadPercent = 0;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    const current = (): boolean => epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation
      && this.isCurrentComposerImageUpload(image, revision) && (image.creationOwned || uploadDevice === this.selectedDeviceId);
    const progress = (percent: number): void => {
      if (current()) { image.uploadPercent = percent; image.onTransferredProgress?.(); this.syncComposerImages(); }
    };
    image.uploadTask = buildImageCandidate(image.uri, index).then((candidate) => {
      if (!current()) {
        throw new Error('stale image upload');
      }
      if (previousName.length > 0) candidate.name = previousName;
      image.name = candidate.name;
      return AppServices.instance.auth.getAccessToken().then((token: string | null) => {
        if (!current()) {
          throw new Error('stale image upload');
        }
        if (token === null || token.length === 0) throw new Error('未登录');
        return uploadImage(candidate, token, uploadDevice, image.localId, current, progress, true);
      });
    }).then((ref: RemoteImageRef) => {
      if (!current()) {
        if (epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation) this.recycleComposerImageRef(ref);
        throw new Error('ACCESS_REVOKED');
      }
      image.uploadedHere = true;
      image.ref = ref;
      if (ref.originalName.length > 0) image.name = ref.originalName;
      image.status = 'ready';
      this.syncComposerImages();
    }).catch(() => {
      if (epoch === AppServices.instance.auth.sessionEpoch && this.isCurrentComposerImageUpload(image, revision)) {
        image.status = 'failed';
        this.syncComposerImages();
      }
    });
  }

  private syncComposerImages(): void {
    this.composerImages = this.composerImages.slice();
    this.syncDraftTray();
  }

  private removeComposerImage(localId: string): void {
    if (this.creating || this.incomingBusy) return;
    const image = this.composerImages.find((item: ComposerImage) => item.localId === localId);
    if (image === undefined) return;
    if (!this.forgetIncomingFile(image.uri)) return;
    this.syncedDraft?.removeAttachment(imageDraftId(image));
    image.uploadRevision += 1;
    image.removed = true;
    this.composerImages = this.composerImages.filter(
      (item: ComposerImage) => item.localId !== localId);
    this.recycleComposerImage(image);
    this.syncDraftTray();
  }

  private recycleComposerImage(image: ComposerImage): void {
    if (image.uri.startsWith(getContext(this).cacheDir + '/cindy-composer-')) discardComposerImage(image.uri);
    if (image.ref !== null) this.recycleComposerImageRef(image.ref);
  }

  private recycleComposerImageRef(ref: RemoteImageRef): void {
    const parsed = parseAttachmentOssRef(ref.url);
    if (parsed === null || parsed.ossKey.length === 0) return;
    const epoch = AppServices.instance.auth.sessionEpoch, route = RelayRoute.instance.generation;
    void AppServices.instance.auth.getAccessToken().then((token: string | null) => {
      if (epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation && token) return deleteUpload(parsed.ossKey, token);
      return Promise.resolve();
    }).catch(() => {
      // 删除中转对象是 best-effort，不阻断 Composer 操作。
    });
  }

  private retryComposerImage(localId: string): void {
    if (this.creating) return;
    const index = this.composerImages.findIndex(
      (item: ComposerImage) => item.localId === localId);
    if (index < 0) return;
    const image = this.composerImages[index];
    if (image.removed || image.status !== 'failed') return;
    this.startComposerImageUpload(image, index, true);
  }

  private hasComposerContent(): boolean {
    return this.input.trim().length > 0
      || this.composerImages.length > 0 || this.composerFiles.length > 0;
  }

  private submitComposer(): void {
    if (this.canSend()) void this.send();
  }

  private canQueueOfflineCreation(): boolean {
    if (this.planModeEnabled && !this.planModeNative) return false;
    if (this.runtimeCatalogScope !== this.currentRuntimeScope() || !this.runtimeDefaultsSettled) return false;
    const device = this.devices.find((row: PresenceSnapshot): boolean => row.deviceId === this.selectedDeviceId);
    if (device === undefined || !device.remoteControlEnabled) return false;
    if (this.workspaceKind === 'project' && (this.worktreeLoading || this.preferenceBusy || this.checkoutBusy || !!this.checkout.branch
      || (this.worktreeEnabled && (!this.worktreeTarget.supported || this.sparseMissing())))) return false;
    if (this.selectedDraftRouteId().length > 0) return true;
    if (this.hasPluginTarget()) return this.selectedPickerPlugin()?.availability === 'available';
    const model = this.findModelOption(this.model, this.providerId);
    return this.model.length > 0 && model !== undefined && !model.suspended && model.availability !== 'requires_payment'
      && !this.hostModelNeedsReselection(this.selectedAgentKind);
  }

  private receivedModelAvailable(device: string, provider: string, model: string): boolean {
    return this.remoteModelOptions().some((row: RuntimeModelOption): boolean =>
      row.agentDeviceId === device && row.providerId === provider && row.id === model
      && !row.suspended && row.availability !== 'requires_payment');
  }

  private canSend(voiceContent: boolean = false): boolean {
    if (this.creating || !this.incomingRestored || this.incomingBusy || this.incomingBlocked || !this.incomingDraftMatchesTarget() || this.pickingImages || this.pickingFiles) return false;
    if (!this.canCreateOnDevice(this.selectedDeviceId) || AppServices.instance.client.getStatus() !== 'online') {
      return this.composerImages.length + this.composerFiles.length <= MAX_COMPOSER_IMAGES && (voiceContent || this.hasComposerContent());
    }
    if (this.agentDeviceId.startsWith('share:') && !this.receivedModelAvailable(this.agentDeviceId, this.providerId, this.model)) return false;
    const routeChosen = this.selectedDraftRouteId().length > 0;
    const plugin = this.selectedPickerPlugin();
    if (this.hasPluginTarget() && plugin?.availability !== 'available') return false;
    if (this.runtimeCatalogScope !== this.currentRuntimeScope()
      || !this.runtimeDefaultsSettled || (!routeChosen && plugin?.availability !== 'available' && !newSessionRuntimeCanCreate(this.runtimeDefaultsSettled, this.runtimeCatalogReady,
        this.selectedAgentKind, this.currentRuntimeChoice(), this.modelVisibilityOverrides, this.agentDeviceId))) return false;
    return this.composerImages.length + this.composerFiles.length <= MAX_COMPOSER_IMAGES && (voiceContent || this.hasComposerContent());
  }

  private removeComposerFile(localId: string): void {
    if (this.creating || this.incomingBusy) return;
    const file = this.fileQueue.files.find((item: ComposerFile): boolean => item.localId === localId);
    if (file && !this.forgetIncomingFile(file.uri)) return;
    if (file) this.syncedDraft?.removeAttachment(fileDraftId(file));
    this.fileQueue.remove(localId);
  }

  private retryComposerFile(localId: string): void {
    this.fileQueue.retry(localId);
  }

  private recycleComposerFileRef(ref: RemoteSerializedAttachment): void {
    const parsed = parseAttachmentOssRef(ref.path);
    if (parsed === null || parsed.ossKey.length === 0) return;
    const epoch = AppServices.instance.auth.sessionEpoch, route = RelayRoute.instance.generation;
    void AppServices.instance.auth.getAccessToken().then((token: string | null) => {
      if (epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation && token) return deleteUpload(parsed.ossKey, token);
      return Promise.resolve();
    }).catch(() => {});
  }

  private resetRuntimeDefaults(): void {
    if (this.error && ['v132_model_required', 'v132_model_reselection_required', 'v131_catalog_retry', 'v132_defaults_loading']
      .some((key: string): boolean => this.error === harmonyV12String(this.getUIContext().getHostContext(), key))) this.error = '';
    this.resetRemoteDiscovery();
    this.model = '';
    this.providerId = '';
    this.agentDeviceId = '';
    if (!this.hasPluginTarget()) this.effort = 'medium';
    if (!this.hasPluginTarget()) {
      this.permissionMode = 'auto';
      this.permissionModeBeforePlan = 'auto';
    }
    this.planModeSupported = false;
    this.planModeNative = false;
    this.planModeEnabled = false;
    this.fastMode = false;
    this.fastModeTier = '';
    this.modelOptions = [];
    this.providerModelOptions = [];
    this.providerModelAgent = '';
    this.modelVisibilityOverrides = new Map();
    this.effortOptions = [];
    this.permissionOptions = [];
    this.fastModeCapability = false;
  }

  private parseRuntimeChoices(value: Object | undefined, permission: boolean): RuntimeChoiceOption[] {
    const out: RuntimeChoiceOption[] = [];
    if (!Array.isArray(value)) return out;
    const rows = value as Object[];
    for (let i = 0; i < rows.length; i++) {
      const raw = rows[i];
      let id = '';
      let label = '';
      let description = '';
      if (typeof raw === 'string') {
        id = raw as string;
      } else if (raw !== null && typeof raw === 'object' && !Array.isArray(raw)) {
        const record = raw as Record<string, Object>;
        id = readStr(record, 'id');
        label = readStr(record, 'displayName') || readStr(record, 'name');
        description = readStr(record, 'description');
      }
      if (id.length === 0 || (permission && id === 'plan')) continue;
      const option = new RuntimeChoiceOption();
      option.id = id;
      option.label = permission ? permissionModeLabel(id, label) : effortLevelLabel(id, label);
      option.description = permission ? permissionModeDescription(id, description) : description;
      out.push(option);
    }
    return out;
  }

  /**
   * 新会话也使用正常会话的 provider:list 模型目录；availableModels 仅作为旧桌面回退。
   * 同名模型必须保留 providerId，否则新任务可能被路由到错误的凭证来源。
   */
  private parseProviderModelOptions(value: Object | undefined, agent: NewAgentKind): RuntimeModelOption[] {
    return parseComposerProviderModelOptions(value, agent, this.modelVisibilityOverrides,
      this.model.length === 0 || this.agentDeviceId.length > 0
        ? undefined : { model: this.model, providerId: this.providerId });
  }

  private currentRuntimeScope(): string {
    return runtimeDefaultsScope(AppServices.instance.auth.cacheAccountId, this.selectedDeviceId, this.selectedAgentKind);
  }

  private runtimeRequestIsCurrent(deviceId: string, agent: NewAgentKind, generation: number): boolean {
    return this.pageActive && generation === this.runtimeLoadGeneration
      && deviceId === this.selectedDeviceId && agent === this.selectedAgentKind
      && this.runtimeCatalogScope === this.currentRuntimeScope();
  }

  private currentRuntimeChoice(): NewSessionRuntime {
    const runtime = new NewSessionRuntime();
    runtime.model = this.model;
    runtime.providerId = this.providerId;
    runtime.effort = this.effort;
    runtime.fastMode = this.fastMode;
    runtime.fastModeTier = this.fastMode ? this.fastModeTier : '';
    return runtime;
  }

  private writeRuntimeChoice(markModelChoice: boolean, option: RuntimeModelOption | undefined = undefined): void {
    if (this.selectedDeviceId.length === 0) return;
    // 其他电脑的模型不在被控电脑目录里，不能写成被控电脑的新建默认。
    if (option !== undefined ? option.agentDeviceId.length > 0 : this.agentDeviceId.length > 0) return;
    const active = option === undefined || this.modelOptionIsCurrent(option);
    const runtime = this.currentRuntimeChoice();
    if (option !== undefined) {
      runtime.model = option.id;
      runtime.providerId = option.providerId;
      runtime.effort = this.modelEffortForRow(option);
      runtime.fastMode = this.modelFastForRow(option);
      runtime.fastModeTier = this.modelFastTierForRow(option);
    }
    if (runtime.model.length === 0 || (!active && runtime.providerId.length === 0)) return;
    const deviceId = this.selectedDeviceId;
    const agent = this.selectedAgentKind;
    const accountId = AppServices.instance.auth.cacheAccountId;
    const authEpoch = AppServices.instance.auth.sessionEpoch;
    const scope = runtimeDefaultsScope(accountId, deviceId, agent);
    if (active) this.runtimeChoices.remember(scope, runtime);
    const pref = newSessionDraftPref(agent, runtime, active, markModelChoice);
    void this.runtimePrefWriter.enqueue(scope, async (): Promise<void> => {
      if (AppServices.instance.auth.cacheAccountId !== accountId || AppServices.instance.auth.sessionEpoch !== authEpoch) return;
      await AppServices.instance.openLink(deviceId);
      if (AppServices.instance.auth.cacheAccountId !== accountId || AppServices.instance.auth.sessionEpoch !== authEpoch) return;
      const options = new DlInvokeOptions();
      options.channel = 'maker:apply-new-maker-draft-pref';
      options.args = [pref];
      await AppServices.instance.client.invoke(deviceId, options);
    });
  }

  private latestSessionForAgent(agent: NewAgentKind): RemoteSession | undefined {
    const sessions = AppServices.instance.tasks.getSessions(this.selectedDeviceId);
    let latest: RemoteSession | undefined = undefined;
    for (let i = 0; i < sessions.length; i++) {
      const session = sessions[i];
      if (session.status === 'deleted' || newAgentKindFromSession(session) !== agent) continue;
      if (latest === undefined || session.updatedAt > latest.updatedAt) latest = session;
    }
    return latest;
  }

  private catalogRefresh: CatalogRefreshGate = new CatalogRefreshGate();
  private catalogOwner: string = '';

  private syncCatalogOwner(): void {
    const owner = AppServices.instance.catalogOwnerScope;
    if (owner === this.catalogOwner) return;
    this.catalogOwner = owner;
    this.runtimeCatalogScope = '';
    this.pickedPermission = '';
    this.permissionSetting = '';
    this.pendingEditDraft = null;
    this.recoveredPluginDraft = null;
    this.pickerPluginProvider = '';
    this.pickerPluginExecution = '';
    this.retireCatalogs();
  }

  private catalogWasOffline: boolean = false;

  private markCatalogOffline(): void {
    this.remoteDiscoveryGeneration++;
    this.remoteDiscovery = 'idle';
    this.pickerPluginsLoading = false;
    this.catalogWasOffline = true;
    this.pluginPickerGeneration++;
    this.catalogRefresh.reset();
    this.capabilityLease.retain();
    this.providerLease.retain();
    this.runtimeLoadGeneration++;
    this.invalidatePluginVerification();
    this.runtimeToolbarLoadActive = false;
    this.runtimeCatalogReady = false;
  }

  private catalogPeerOnline: boolean | undefined = undefined;

  private syncCatalogPresence(): void {
    const ready = this.canCreateOnDevice(this.selectedDeviceId);
    const previous = this.catalogPeerOnline;
    this.catalogPeerOnline = ready;
    if (!ready && previous !== false) this.markCatalogOffline();
    if (ready && previous === false) {
      this.catalogWasOffline = true;
      this.requestCatalogRefresh();
    }
    if (this.recoveredPluginDraft && this.pickerPluginExecution) {
      const sourceReady = this.canCreateOnDevice(this.pickerPluginExecution);
      const previousSource = this.pluginPeerReady;
      this.pluginPeerReady = sourceReady;
      if (!sourceReady && previousSource !== false) this.invalidatePluginVerification();
      if (sourceReady && previousSource === false && ready) void this.verifyRecoveredPlugin();
    }
  }

  private requestCatalogRefresh(): void {
    this.catalogRefresh.request(async (): Promise<void> => {
      if (this.pageActive && this.canCreateOnDevice(this.selectedDeviceId) && AppServices.instance.client.getStatus() === 'online') {
        const reconnect = this.catalogWasOffline;
        this.catalogWasOffline = false;
        if (reconnect && this.composerModelPopupOpen) this.openPickerExtras();
        await this.loadRuntimeDefaults(this.selectedDeviceId, this.selectedAgentKind);
      }
    });
  }

  @State private catalogExpired: boolean = false;

  private catalogTimedOut(): void {
    if (this.catalogExpired) return;
    this.catalogExpired = true;
    if (AppServices.instance.appInForeground) this.requestCatalogRefresh();
  }

  private retryExpiredCatalog(): void {
    if (this.catalogExpired && !this.catalogRefresh.busy()) this.requestCatalogRefresh();
  }

  private capabilityLease: CatalogDisplayLease = new CatalogDisplayLease();
  private providerReadGeneration: number = 0;
  private providerLease: CatalogDisplayLease = new CatalogDisplayLease();

  private clearCapabilityDisplay(): void {
    this.permissionOptions = [];
    this.modelOptions = [];
    this.effortOptions = [];
    this.fastModeCapability = false;
    this.planModeSupported = false;
    this.runtimeCatalogReady = false;
  }

  private clearProviderDisplay(): void {
    AppServices.instance.pluginEngines.updateBound(this.selectedDeviceId, undefined);
    this.providerModelOptions = [];
    this.providerModelAgent = '';
    this.pickerCatalogPayload = undefined;
    this.modelVisibilityOverrides = new Map();
    this.remoteAgentLocationSupported = false;
    this.resetRemoteDiscovery();
    this.runtimeCatalogReady = false;
  }

  private retireCatalogs(): void {
    this.markCatalogOffline();
    this.catalogWasOffline = false;
    this.capabilityLease.clear();
    this.providerLease.clear();
    this.catalogExpired = false;
    this.resetRemoteDiscovery();
  }

  private async loadProviderModelOptions(
    agent: NewAgentKind,
    deviceId: string,
    generation: number,
  ): Promise<void> {
    const read = ++this.providerReadGeneration;
    this.providerLease.begin(JSON.stringify([AppServices.instance.catalogOwnerScope, this.currentRuntimeScope()]));
    const owner = AppServices.instance.moduleScope;
    this.modelNameCatalogFailed = false;
    try {
      await AppServices.instance.openLink(deviceId);
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation) || owner !== AppServices.instance.moduleScope || read !== this.providerReadGeneration) return;
      const options = new DlInvokeOptions();
      options.channel = 'maker:provider:list';
      const request = new ProviderListOptions();
      request.capabilities = ['provider-logo-kinds-v2'];
      if (!AppServices.instance.client.hasScopedPeer(this.selectedDeviceId)) request.capabilities.push('mobile-bound-byok-picker-v1');
      options.args = [request];
      const started = new CatalogReadTime();
      const envelope = await AppServices.instance.client.invoke(deviceId, options);
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation) || owner !== AppServices.instance.moduleScope || read !== this.providerReadGeneration) return;
      const result = unwrapInvokeResult(envelope);
      if (!hasProviderCatalog(result)) throw new Error('Invalid provider catalog');
      if (!this.providerLease.accept(result, started, (timedOut: boolean): void => {
        this.clearProviderDisplay();
        if (timedOut) this.catalogTimedOut();
      })) return;
      this.runtimeCatalogReady = true;
      this.pickerCatalogPayload = result;
      if (!AppServices.instance.client.hasScopedPeer(this.selectedDeviceId)) AppServices.instance.pluginEngines.updateBound(this.selectedDeviceId, result);
      const providerOptions = this.parseProviderModelOptions(result, agent);
      this.providerModelOptions = providerOptions;
      if (!this.modelPickerUserMoved && this.composerModelPopupOpen) this.modelPickerPositionPending = true;
      if (this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model')) {
        void this.refreshModelQuotas();
      }
      this.remoteAgentLocationSupported = remoteAgentLocationSupported(result);
      this.providerModelAgent = hasProviderCatalog(result) ? agent : '';
      if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)) {
        this.modelVisibilityOverrides = parseModelVisibilityOverrides(result);
        // Visibility overrides are part of the provider response. Reparse once so a
        // hidden model cannot remain in the list produced before the map was loaded.
        this.providerModelOptions = this.parseProviderModelOptions(result, agent);
        this.providerModelAgent = hasProviderCatalog(result) ? agent : '';
      }
    } catch (failure) {
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation) || owner !== AppServices.instance.moduleScope || read !== this.providerReadGeneration) return;
      this.modelNameCatalogFailed = !isTransientRemoteError(failure as Error);
      const unsupported = providerCatalogUnavailable(failure instanceof Error ? failure.message : String(failure));
      if (catalogAccessDenied(failure as Object)) { this.retireCatalogs(); return; }
      if (unsupported) this.providerLease.clear();
      if (!unsupported && this.providerLease.retain()) { this.runtimeCatalogReady = false; return; }
      if (unsupported || this.providerModelAgent !== agent) this.providerModelOptions = [];
      this.providerModelAgent = unsupported ? '' : agent;
      this.runtimeCatalogReady = unsupported;
      this.modelVisibilityOverrides = new Map();
      if (unsupported) this.remoteAgentLocationSupported = false;
    }
  }

  private capabilityHasNativePlan(capabilities: Record<string, Object>): boolean {
    return readBool(readObj(capabilities, 'planMode'), 'supported', false);
  }

  private capabilityHasLegacyPlan(capabilities: Record<string, Object>): boolean {
    const modes = capabilities['permissionModes'];
    if (!Array.isArray(modes)) return false;
    const rows = modes as Object[];
    for (let i = 0; i < rows.length; i++) {
      if (rows[i] === 'plan') return true;
      if (rows[i] !== null && typeof rows[i] === 'object' && !Array.isArray(rows[i])
        && readStr(rows[i] as Record<string, Object>, 'id') === 'plan') return true;
    }
    return false;
  }

  private findModelOption(modelId: string, preferredProviderId: string = ''): RuntimeModelOption | undefined {
    const source = this.visibleModelOptions()
      .filter((option: RuntimeModelOption): boolean => option.agentDeviceId === this.agentDeviceId);
    if (preferredProviderId.length > 0) {
      for (let i = 0; i < source.length; i++) {
        if (source[i].id === modelId && source[i].providerId === preferredProviderId) return source[i];
      }
      if (this.providerModelAgent === this.selectedAgentKind) return undefined;
    }
    for (let i = 0; i < source.length; i++) {
      if (source[i].id === modelId) return source[i];
    }
    return undefined;
  }

  private visibleModelOptions(): RuntimeModelOption[] {
    const local = this.providerModelAgent === this.selectedAgentKind ? this.providerModelOptions : this.modelOptions;
    const remote = this.remoteModelOptions();
    return remote.length ? local.concat(remote) : local;
  }

  private hostModelNeedsReselection(agent: NewAgentKind): boolean {
    return this.agentDeviceId.length === 0
      && modelNeedsReselection(this.modelVisibilityOverrides, agent, this.model, this.providerId);
  }

  private stopRemoteDiscovery(read: number = this.remoteDiscoveryGeneration): void {
    if (read === this.remoteDiscoveryGeneration && this.remoteDiscovery === 'loading') {
      this.remoteDiscoveryGeneration++;
      this.remoteDiscovery = 'idle';
    }
  }

  private resetRemoteDiscovery(): void {
    this.remoteDiscoveryGeneration++;
    this.remoteDiscovery = 'idle';
    this.remoteAgentDevices = [];
    this.remoteAgentCatalogList = [];
    this.remoteAgentRevision++;
  }

  private remotePickerOpen(): boolean {
    return this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model');
  }

  private async refreshRemoteAgentCatalogs(retryStale: boolean = true): Promise<void> {
    if (!this.runtimeDefaultsSettled || !this.runtimeCatalogReady) return;
    const app = AppServices.instance;
    const device = this.selectedDeviceId;
    if (!this.canCreateOnDevice(device) || app.client.getStatus() !== 'online') return;
    if (app.isSharedTaskPeer(device)) {
      if (this.remotePickerOpen()) this.remoteDiscovery = 'ready';
      return;
    }
    if (!this.remotePickerOpen()) {
      if (this.agentDeviceId.startsWith('share:')) {
        void app.remoteAgentCatalogs.refreshReceived(device);
        this.syncRemoteAgentCatalogs();
      }
      return;
    }
    const scope = app.moduleScope;
    const read = ++this.remoteDiscoveryGeneration;
    const current = (): boolean => this.pageActive && this.remotePickerOpen() && read === this.remoteDiscoveryGeneration
      && device === this.selectedDeviceId && scope === app.moduleScope;
    const store = app.remoteAgentCatalogs;
    let locations: RemoteAgentLocations | null | undefined = undefined;
    this.remoteDiscovery = 'loading';
    const received = store.refreshReceived(device);
    try {
      if (!this.remoteAgentLocationSupported) locations = await store.readLocations(device);
      if (!current()) return;
      const selectedFallback = locations === null && this.remoteAgentDevices.length === 0 && this.agentDeviceId.length > 0;
      if (selectedFallback || (locations !== null && (!locations?.retained || this.remoteAgentDevices.length === 0))) {
        const allowed = selectedFallback ? new Set<string>([this.agentDeviceId]) : locations?.devices;
        const keep = store.cachedDeviceIds();
        if (this.agentDeviceId) keep.push(this.agentDeviceId);
        this.remoteAgentDevices = selectRemoteAgentDevices(app.tasks.deviceList, device, keep,
          harmonyV12String(this.getUIContext().getHostContext(), 'v134_unnamed_computer'))
          .filter((row: RemoteAgentDevice): boolean => !app.isSharedTaskPeer(row.deviceId) &&
            !row.deviceId.startsWith('share:') && (allowed === undefined || allowed.has(row.deviceId)));
        store.refresh(this.remoteAgentDevices);
      }
      this.syncRemoteAgentCatalogs();
      const sharesReady = await received;
      if (!current()) return;
      if (sharesReady === null) throw new Error('MODEL_CATALOG_STALE');
      this.remoteDiscovery = !sharesReady ? 'error' : locations === undefined || locations?.complete ? 'ready' : 'partial';
    } catch (error) {
      if (!current()) return;
      if (['MODEL_LOCATIONS_STALE', 'MODEL_CATALOG_STALE'].includes((error as Error).message)) {
        if (retryStale) await this.refreshRemoteAgentCatalogs(false);
        else this.stopRemoteDiscovery(read);
        return;
      }
      this.remoteDiscovery = 'error';
      if (catalogAccessDenied(error as Object)) this.retireCatalogs();
    } finally {
      if (!current()) this.stopRemoteDiscovery(read);
    }
  }

  private canOpenModelPicker(): boolean {
    return (this.canCreateOnDevice(this.selectedDeviceId) && AppServices.instance.client.getStatus() === 'online')
      || this.visibleModelOptions().length > 0 || hasPickerRoutes(this.routingSnapshot, '');
  }

  private modelChoicesLoading(): boolean {
    return !this.runtimeDefaultsSettled || this.remoteDiscovery === 'loading' || this.pickerPluginsLoading
      || this.routingSnapshot.status === 'loading'
      || this.remoteAgentCatalogList.some((catalog: RemoteAgentCatalog) => catalog.status === 'loading');
  }

  private modelChoicesEmpty(): boolean {
    if (!this.runtimeCatalogReady || this.remoteDiscovery !== 'ready'
      || (this.routingSnapshot.status !== 'ready' && this.routingSnapshot.status !== 'unsupported')) return false;
    const options = this.pickerAllOptions();
    return !this.modelChoicesLoading()
      && !this.remoteAgentCatalogList.some((catalog: RemoteAgentCatalog) => !catalog.offline && catalog.status === 'error')
      && !options.some((row: ComposerModelOption) => !row.suspended && row.availability !== 'requires_payment')
      && !this.pickerPluginEngines().some((row: PluginEngine) => row.availability === 'available'
        && !(this.worktreeEnabled && this.workspaceKind === 'project'))
      && !hasPickerRoutes(this.routingSnapshot, '');
  }

  private syncRemoteAgentCatalogs(): void {
    this.remoteAgentCatalogList = AppServices.instance.remoteAgentCatalogs.catalogs(this.remoteAgentDevices);
    const context = this.getUIContext().getHostContext();
    if (!AppServices.instance.isSharedTaskPeer(this.selectedDeviceId)) {
      this.remoteAgentCatalogList = this.remoteAgentCatalogList.concat(AppServices.instance.remoteAgentCatalogs.receivedCatalogs(
        this.selectedDeviceId, true, this.agentDeviceId ? [this.agentDeviceId] : [],
        (owner: string): string => harmonyV12String(context, 'v142_share_picker_name', owner),
        (label: string, index: number): string => harmonyV12String(context, 'v142_share_picker_numbered', label, index),
        (label: string): string => harmonyV12String(context, 'v142_share_picker_offline', label),
        harmonyV12String(context, 'v142_share_picker_unavailable')));
    }
    this.remoteAgentRevision += 1;
    if (this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model')) {
      void this.refreshModelQuotas();
    }
  }

  private remoteModelOptions(): RuntimeModelOption[] {
    const agent = this.selectedAgentKind;
    const selected = this.agentDeviceId.length > 0 ? this.agentDeviceId : null;
    const key = JSON.stringify([this.remoteAgentRevision, agent, this.model, this.providerId, selected ?? '']);
    if (key !== this.remoteOptionsKey) {
      this.remoteOptionsKey = key;
      let hint: ModelSelectionHint | undefined = undefined;
      if (selected !== null && this.model.length > 0) hint = { model: this.model, providerId: this.providerId };
      this.remoteOptionsCache = remoteAgentModelOptions(this.remoteAgentCatalogList, agent, hint, selected);
    }
    return this.remoteOptionsCache;
  }

  @State private pickerAllProviders: boolean = true;
  @State private pickerSourceFilter: string = MODEL_SOURCE_ALL;
  @State private pickerModelSearch: string = '';
  @State private pickerDetails: ComposerModelOption | null = null;
  @State private pickerCatalogPayload: Object | undefined = undefined;
  @State private pickerFavoriteItems: Object[] = [];
  @State private pickerFavoritesReady: boolean = false;
  @State private pickerFavoritesBusy: boolean = false;
  private recoveredPluginDraft: NewSessionEditDraft | null = null;
  @State private recoveredPluginVerified: boolean = false;
  @State private pickerPluginProvider: string = '';
  @State private pickerPluginModel: string = 'default';
  @State private pickerPluginModelLabel: string = '';
  private pickerPluginDevice: string = '';
  @State private pickerPluginExecution: string = '';

  private selectedPickerPlugin(): PluginEngine | undefined {
    if (this.recoveredPluginDraft && !this.recoveredPluginVerified) return undefined;
    if (this.pickerPluginDevice !== this.selectedDeviceId || !this.pickerPluginProvider) return undefined;
    const app = AppServices.instance;
    if (this.pickerPluginExecution && !app.tasks.deviceList.some((peer: PresenceSnapshot): boolean =>
      peer.deviceId === this.pickerPluginExecution && peer.online && peer.remoteControlEnabled)) return undefined;
    const engine = app.pluginEngines.find(this.pickerPluginExecution || this.selectedDeviceId, this.pickerPluginProvider);
    if (engine?.boundByok && (!acceptsPluginModel(engine, this.pickerPluginModel)
      || (!!this.effort && !engine.models.some((model: PluginEngineModel) => model.id === this.pickerPluginModel && model.efforts.includes(this.effort))))) return undefined;
    if (this.recoveredPluginDraft && engine && ((this.pickerPluginExecution && !engine.remoteEnabled) ||
      !acceptsPluginModel(engine, this.pickerPluginModel))) return undefined;
    return engine;
  }

  private pickDraftPlugin(engine: PluginEngine, model: PluginEngineModel, speed: boolean | string): void {
    if (engine.availability !== 'available' || this.creating) return;
    this.recoveredPluginDraft = null;
    this.permissionMode = startingPermission(this.pickedPermission, this.permissionSetting, this.permissionMode,
      engine.permissionModes, engine.defaultPermissionMode);
    this.permissionModeBeforePlan = this.permissionMode;
    if (engine.boundByok) this.effort = '';
    const fast = convergeFastMode(model.speeds, speed);
    this.fastMode = fast !== false;
    this.fastModeTier = fast === 'ultrafast' ? 'ultrafast' : '';
    this.pickerPluginProvider = engine.providerId;
    this.pickerPluginModel = model.id;
    this.pickerPluginModelLabel = model.label;
    this.pickerPluginDevice = this.selectedDeviceId;
    this.pickerPluginExecution = engine.deviceId;
    this.selectedRouteId = '';
    this.routeTaskEffort = '';
    this.selectedRouteDevice = '';
    this.dismissComposerControlPopup('model');
  }

  private pluginPickerGeneration: number = 0;
  @State private pickerPluginRows: PluginEngine[] = [];
  private pickerRefreshRevision: number = 0;
  private pickerFavoriteUnsubscribe: (() => void) | undefined = undefined;

  private pickerCurrentProvider(): ComposerModelGroup | undefined {
    const groups = this.groupedModelOptions();
    return groups.find((group: ComposerModelGroup): boolean =>
      group.options.some((option: ComposerModelOption): boolean => this.modelOptionIsCurrent(option))) ?? groups[0];
  }

  private async refreshPickerFavorites(): Promise<void> {
    const app = AppServices.instance;
    const device = this.selectedDeviceId;
    const revision = ++this.pickerRefreshRevision;
    const current = (): boolean => this.composerModelPopupOpen && device === this.selectedDeviceId && revision === this.pickerRefreshRevision;
    try {
      const result = await app.modelPickerFavorites(device, 'maker:model-favorites:get', [], current);
      if (current() && Array.isArray(result) && result.length <= 4096) {
        this.pickerFavoriteItems = result as Object[];
        this.pickerFavoritesReady = true;
      }
    } catch (_) {}
  }

  private openPickerExtras(): void {
    if (this.canCreateOnDevice(this.selectedDeviceId)) void this.verifyRecoveredPlugin();
    this.pickerDetails = null;
    this.pickerFavoriteItems = [];
    this.pickerFavoritesReady = false;
    this.pickerFavoritesBusy = false;
    const device = this.selectedDeviceId;
    const app = AppServices.instance;
    const scope = app.moduleScope;
    this.pickerPluginRows = app.pluginEngines.listCached(device);
    const generation = ++this.pluginPickerGeneration;
    const peers: PluginPickerPeer[] = [];
    if (!app.isSharedTaskPeer(device)) {
      for (const deviceRow of app.tasks.deviceList) {
        if (app.isSharedTaskPeer(deviceRow.deviceId) || deviceRow.deviceId.startsWith('share:')) continue;
        const peer = new PluginPickerPeer();
        peer.id = deviceRow.deviceId;
        peer.name = deviceRow.deviceName || deviceRow.deviceId;
        peer.online = deviceRow.online && deviceRow.remoteControlEnabled;
        peers.push(peer);
      }
    }
    this.pickerPluginsLoading = true;
    void app.pluginEngines.loadPicker(device, peers, (): boolean => this.composerModelPopupOpen
      && generation === this.pluginPickerGeneration && device === this.selectedDeviceId && scope === app.moduleScope,
      (rows: PluginEngine[]): void => { this.pickerPluginRows = rows; }).finally(() => {
        if (generation === this.pluginPickerGeneration) this.pickerPluginsLoading = false;
      });
    void this.refreshPickerFavorites();
  }

  private pickerGroups(): ComposerModelGroup[] {
    if (!this.pickerAllProviders) return pickerVisibleGroups(this.groupedModelOptions(),
      this.pickerCurrentProvider()?.key ?? '', false, this.pickerModelSearch);
    return filterGroupsBySource(pickerFavorites(pickerVisibleGroups(groupComposerModelOptions(this.pickerAllOptions()), '', true,
      this.pickerModelSearch), this.pickerFavoriteItems), this.pickerEffectiveSource(), this.selectedDeviceId);
  }

  private pickerProviderTitle(group: ComposerModelGroup): string {
    if (group.key === 'picker:favorites') return group.name;
    const option = group.options[0];
    return option?.pickerProviderTitle || option?.providerName || group.name;
  }

  private pickerProviderComputer(group: ComposerModelGroup): string {
    const option = group.options[0];
    if (option === undefined || group.key === 'picker:favorites') return '';
    const id = option.agentDeviceId || this.selectedDeviceId;
    return option.agentDeviceName || this.devices.find((device: PresenceSnapshot): boolean =>
      device.deviceId === id)?.deviceName || '';
  }

  private pickerHostName(): string {
    return this.devices.find((device: PresenceSnapshot): boolean => device.deviceId === this.selectedDeviceId)?.deviceName ?? '';
  }

  private currentPickerSourceKey(): string {
    if (this.hasPluginTarget() && this.pickerPluginProvider) {
      const engine = new PluginEngine();
      engine.providerId = this.pickerPluginProvider;
      engine.deviceId = this.pickerPluginExecution;
      return pluginSourceKey(engine, this.selectedDeviceId);
    }
    const current = this.pickerCurrentProvider()?.options.find((option: ComposerModelOption): boolean =>
      this.modelOptionIsCurrent(option));
    if (current === undefined) return MODEL_SOURCE_ALL;
    return current.providerId || current.pickerHarness ? pickerSourceKey(current, this.selectedDeviceId)
      : JSON.stringify([current.agentDeviceId || this.selectedDeviceId, this.selectedAgentKind, current.pickerProviderAccount]);
  }

  private pickerSourceTiles(): ModelSourceTile[] {
    const labels = new ModelSourceRailLabels();
    const context = this.getUIContext().getHostContext();
    labels.all = harmonyV12String(context, 'v143_ui_source_all');
    labels.favorites = harmonyV12String(context, 'v143_ui_source_favorites');
    labels.smart = harmonyV12String(context, 'v143_ui_source_smart');
    const tiles = modelSourceTiles(pickerComputerSources(this.pickerAllOptions(), this.selectedDeviceId, this.pickerHostName()),
      this.pickerPluginEngines().filter((engine: PluginEngine): boolean =>
        !engine.providerId.includes('@')), this.selectedDeviceId, this.pickerHostName(),
      this.pickerFavoritesReady && this.pickerFavoriteItems.length > 0,
      (this.routingSnapshot.catalog?.routes.length ?? 0) + (this.routingSnapshot.catalog?.expandedRoutes.length ?? 0) > 0,
      labels);
    return addReceivedShareTiles(tiles, this.remoteAgentCatalogList, harmonyV12String(context, 'v142_share_picker_unavailable'),
      harmonyV12String(context, 'v142_share_share_paused'));
  }

  private pickerSourceQuota(tile: ModelSourceTile): ModelQuotaPresentation {
    if (tile.kind !== 'provider') return new ModelQuotaPresentation();
    const option = this.pickerAllOptions().find((row: ComposerModelOption): boolean =>
      pickerSourceKey(row, this.selectedDeviceId) === tile.key && (row.subscription || row.openAiSubscription));
    return option === undefined ? new ModelQuotaPresentation()
      : presentModelQuota(projectModelQuota(option, this.selectedDeviceId, this.modelQuotaValues, Date.now(), [],
        modelQuotaCopy(this.getUIContext().getHostContext())));
  }

  private pickerEffectiveSource(): string {
    return this.pickerModelSearch.trim() ? MODEL_SOURCE_ALL : this.pickerSourceFilter;
  }

  private selectPickerSource(key: string): void {
    this.pickerAllProviders = true;
    this.pickerModelSearch = '';
    this.pickerSourceFilter = key;
    this.modelPickerScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
  }

  private pickerAllOptions(): ComposerModelOption[] {
    const options: ComposerModelOption[] = [];
    for (const harness of NEW_AGENT_OPTIONS) {
      if (harness !== this.selectedAgentKind && false) continue;
      const rows = harness === this.selectedAgentKind ? this.visibleModelOptions()
        : parseComposerProviderModelOptions(this.pickerCatalogPayload, harness, this.modelVisibilityOverrides, undefined, false).concat(
          remoteAgentModelOptions(this.remoteAgentCatalogList, harness, undefined, null));
      for (const row of rows) {
        row.pickerHarness = harness;
        options.push(row);
      }
    }
    return options;
  }

  private async togglePickerFavorite(option: ComposerModelOption): Promise<void> {
    if (!this.pickerFavoritesReady || this.pickerFavoritesBusy || !option.providerId) return;
    const device = this.selectedDeviceId;
    const app = AppServices.instance;
    const scope = app.moduleScope;
    const current = (): boolean => this.composerModelPopupOpen && device === this.selectedDeviceId && scope === app.moduleScope;
    this.pickerFavoritesBusy = true;
    try {
      const mutation = this.pickerFavoriteMutation(option);
      await app.modelPickerFavorites(device, 'maker:model-favorites:apply', [mutation], current);
      if (current()) await this.refreshPickerFavorites();
    } catch (_) {
      if (current()) uiToast(this.getUIContext(), '收藏未保存，请重试');
    } finally {
      if (current()) this.pickerFavoritesBusy = false;
    }
  }

  private pickerString(key: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), key);
  }

  private pickerFavoriteMutation(option: ComposerModelOption): Record<string, Object> {
    return option.pickerConfigurationId
      ? modelFavoriteMutation(option, option.pickerHarness, option.pickerEffort, option.pickerFast, this.pickerFavoriteItems)
      : modelFavoriteMutation(option, this.selectedAgentKind, this.modelEffortForRow(option), this.modelFastForRow(option),
        this.pickerFavoriteItems);
  }

  private pickerRowFavorite(option: ComposerModelOption): boolean {
    return this.pickerFavoriteMutation(option)['kind'] === 'remove';
  }

  private pickerRowConfigurable(option: ComposerModelOption): boolean {
    return !this.creating && !option.suspended && option.availability !== 'requires_payment'
      && (!option.pickerHarness || option.pickerHarness === this.selectedAgentKind);
  }

  private pickerRowEffortConfigurable(option: ComposerModelOption): boolean {
    return !this.creating && !option.suspended && option.availability !== 'requires_payment'
      && modelRowEffortConfigurable(option.pickerHarness, this.selectedAgentKind, true);
  }

  private pickerRowFavoriteEnabled(option: ComposerModelOption): boolean {
    return this.pickerFavoritesReady && !this.pickerFavoritesBusy && !!option.providerId
      && (!!option.pickerConfigurationId || this.pickerRowConfigurable(option));
  }

  @Builder
  pickerSourceHeader() {
    Column() {
      Search({ value: this.pickerModelSearch, placeholder: this.taskCopy('v160_task_search') })
        .width('calc(100% - 32vp)').height(40).margin({ bottom: 8 })
        .onChange((text: string): void => {
          this.pickerModelSearch = text;
          this.modelPickerScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
        })
      ModelSourceRail({
        tiles: this.pickerSourceTiles(),
        selectedKey: this.pickerEffectiveSource(),
        quotaFor: (tile: ModelSourceTile): ModelQuotaPresentation => this.pickerSourceQuota(tile),
        railLabel: harmonyV12String(this.getUIContext().getHostContext(), 'v143_ui_source_rail'),
        railEnabled: !this.creating,
        onSelect: (key: string): void => this.selectPickerSource(key),
      })
    }.width('100%').padding({ bottom: 4 })
  }

  private groupedModelOptions(): ComposerModelGroup[] {
    return groupComposerModelOptions(this.visibleModelOptions());
  }

  private modelOptionKey(option: RuntimeModelOption): string {
    return composerModelKey(option);
  }

  private modelRuntimeKey(option: RuntimeModelOption): string {
    return runtimeDefaultsScope(AppServices.instance.auth.cacheAccountId, this.selectedDeviceId,
      modelRowMemoryAgent(option.pickerHarness, this.selectedAgentKind)) + ':' + this.modelOptionKey(option);
  }

  private remoteModelMemoryKey(option: RuntimeModelOption): string {
    return remoteModelPreferenceKey(modelRowMemoryAgent(option.pickerHarness, this.selectedAgentKind), option.agentDeviceId,
      option.providerId, option.id);
  }

  private rowOnSelectedAgent(option: RuntimeModelOption): boolean {
    return modelRowOffersSpeed(option.pickerHarness, this.selectedAgentKind);
  }

  private rememberedModelSpeed(option: RuntimeModelOption): RememberedRowSpeed {
    const key = this.modelRuntimeKey(option);
    return rememberedRowSpeed(this.modelFastMemory.get(key), this.modelFastTierMemory.get(key),
      option.agentDeviceId.length > 0
        ? AppServices.instance.remoteModelPreferences.read(this.remoteModelMemoryKey(option), 'speed') : '');
  }

  private modelOptionIsCurrent(option: RuntimeModelOption): boolean {
    return option.id === this.model && option.providerId === this.providerId
      && option.agentDeviceId === this.agentDeviceId;
  }

  private modelEffortForRow(option: RuntimeModelOption): string {
    if (this.modelOptionIsCurrent(option) && this.rowOnSelectedAgent(option) && this.effort.length > 0) return this.effort;
    const remembered = rememberedRowEffort(this.modelEffortMemory.get(this.modelRuntimeKey(option)),
      option.agentDeviceId.length > 0
        ? AppServices.instance.remoteModelPreferences.read(this.remoteModelMemoryKey(option), 'effort') : '');
    if (remembered.length > 0 && this.modelSupportsEffort(option, remembered)) return remembered;
    if (option.defaultEffort.length > 0) return option.defaultEffort;
    return option.efforts.length > 0 ? option.efforts[0] : '';
  }

  private modelFastForRow(option: RuntimeModelOption): boolean {
    if (!this.fastModeCapability || !option.supportsFastMode) return false;
    if (this.modelOptionIsCurrent(option) && this.rowOnSelectedAgent(option)) return this.fastMode;
    const remembered = this.rememberedModelSpeed(option);
    return remembered.enabled
      && ultrafastRestorable(remembered.tier, this.selectedAgentKind, option.supportsUltrafastMode);
  }

  private modelFastTierForRow(option: RuntimeModelOption): string {
    if (!this.modelFastForRow(option)) return '';
    if (this.modelOptionIsCurrent(option) && this.rowOnSelectedAgent(option)) return this.fastModeTier;
    return this.rememberedModelSpeed(option).tier;
  }

  private modelRowSupportsUltrafast(option: RuntimeModelOption): boolean {
    return this.fastModeCapability && option.supportsFastMode && option.supportsUltrafastMode
      && this.selectedAgentKind === 'codex';
  }

  private modelSpeedForRow(option: RuntimeModelOption): string {
    if (!this.modelFastForRow(option)) return 'standard';
    return this.modelFastTierForRow(option) === MODEL_SPEED_ULTRAFAST ? 'ultrafast' : 'fast';
  }

  private modelEffortMenuItems(option: RuntimeModelOption): MenuElement[] {
    const items: MenuElement[] = [];
    for (const effort of orderEffortsForDisplay(option.efforts)) {
      items.push({
        value: this.modelEffortLabel(option, effort),
        action: (): void => this.selectModelRowEffort(option, effort),
      });
    }
    return items;
  }

  private selectModelRowEffort(option: RuntimeModelOption, effort: string): void {
    if (this.creating) return;
    const next = new Map(this.modelEffortMemory);
    next.set(this.modelRuntimeKey(option), effort);
    this.modelEffortMemory = next;
    if (option.agentDeviceId.length > 0) {
      AppServices.instance.remoteModelPreferences.save(this.remoteModelMemoryKey(option), 'effort', effort);
    }
    if (!this.rowOnSelectedAgent(option)) return;
    if (this.modelOptionIsCurrent(option)) {
      this.runtimeEffortTouchedGeneration = this.runtimeLoadGeneration;
      this.effort = effort;
    }
    this.error = '';
    this.writeRuntimeChoice(false, option);
  }

  private setModelRowFast(option: RuntimeModelOption, enabled: boolean): void {
    this.setModelRowSpeed(option, enabled ? 'fast' : 'standard');
  }

  private setModelRowSpeed(option: RuntimeModelOption, speed: string): void {
    if (this.creating || !this.fastModeCapability || !option.supportsFastMode) return;
    if (speed === 'ultrafast' && !this.modelRowSupportsUltrafast(option)) return;
    const enabled = speed !== 'standard';
    const tier = speed === 'ultrafast' ? MODEL_SPEED_ULTRAFAST : '';
    const key = this.modelRuntimeKey(option);
    const next = new Map(this.modelFastMemory);
    next.set(key, enabled);
    this.modelFastMemory = next;
    const tiers = new Map(this.modelFastTierMemory);
    tiers.set(key, tier);
    this.modelFastTierMemory = tiers;
    if (option.agentDeviceId.length > 0) {
      AppServices.instance.remoteModelPreferences.save(this.remoteModelMemoryKey(option), 'speed', speed);
    }
    if (!this.rowOnSelectedAgent(option)) return;
    if (this.modelOptionIsCurrent(option)) {
      this.runtimeFastTouchedGeneration = this.runtimeLoadGeneration;
      this.fastMode = enabled;
      this.fastModeTier = tier;
    }
    this.error = '';
    this.writeRuntimeChoice(false, option);
  }

  private choiceExists(options: RuntimeChoiceOption[], id: string): boolean {
    for (let i = 0; i < options.length; i++) {
      if (options[i].id === id) return true;
    }
    return false;
  }

  private modelSupportsEffort(option: RuntimeModelOption, effort: string): boolean {
    if (option.efforts.length === 0) return true;
    for (let i = 0; i < option.efforts.length; i++) {
      if (option.efforts[i] === effort) return true;
    }
    return false;
  }

  private modelEffortLabel(option: RuntimeModelOption, effort: string): string {
    if (effort === 'persistent') return harmonyV12String(this.getUIContext().getHostContext(), 'v171_persistent');
    const custom = option.effortDisplayNames[effort];
    return custom !== undefined && custom.length > 0 ? custom : effortLevelLabel(effort, effort);
  }

  private currentEffortOptions(): RuntimeChoiceOption[] {
    const model = this.findModelOption(this.model, this.providerId);
    if (model === undefined || model.efforts.length === 0) return this.effortOptions;
    const out: RuntimeChoiceOption[] = [];
    for (const id of orderEffortsForDisplay(model.efforts)) {
      let matched: RuntimeChoiceOption | undefined;
      for (let j = 0; j < this.effortOptions.length; j++) {
        if (this.effortOptions[j].id === id) {
          matched = this.effortOptions[j];
          break;
        }
      }
      const option = new RuntimeChoiceOption();
      option.id = id;
      option.label = matched === undefined ? this.modelEffortLabel(model, id) : this.modelEffortLabel(model, matched.id);
      option.description = effortDescription((key: string): string => harmonyV12String(this.getUIContext().getHostContext(), key),
        model.pickerHarness || this.selectedAgentKind, model.efforts, id) || matched?.description || '';
      out.push(option);
    }
    return out;
  }

  private modelNameCatalogFailed: boolean = false;
  @State private modelNamesRevision: number = 0;

  private currentModelLabel(): string {
    if (this.modelNamesRevision < 0) return '';
    if (this.hostModelNeedsReselection(this.selectedAgentKind)) {
      return harmonyV12String(this.getUIContext().getHostContext(), 'v132_model_reselect');
    }
    const route = this.selectedDraftRoute();
    if (route !== undefined) return route.name;
    const model = this.findModelOption(this.model, this.providerId);
    const remote = this.remoteAgentCatalogList.find((catalog: RemoteAgentCatalog): boolean => catalog.deviceId === this.agentDeviceId);
    const pending = this.agentDeviceId ? remoteCatalogNamePending(remote)
      : !this.runtimeCatalogReady && !this.modelNameCatalogFailed;
    const name = model !== undefined && (model.label !== model.id || !pending) ? model.label : '';
    return AppServices.instance.modelDisplayNames.display(this.agentDeviceId || this.selectedDeviceId,
      this.providerId, this.selectedAgentKind, this.model, name, pending) || '选择模型';
  }

  private modelRowChoices(option: RuntimeModelOption): ComposerPillChoice[] {
    const pill = pickerPillPresentation(option, this.modelEffortForRow(option), pillSpeedFromRow(this.modelSpeedForRow(option)));
    const speeds: string[] = [];
    if (this.fastModeCapability && option.supportsFastMode && this.rowOnSelectedAgent(option)) {
      speeds.push('normal', 'fast');
      if (this.modelRowSupportsUltrafast(option)) speeds.push('ultrafast');
    }
    const context = this.getUIContext().getHostContext();
    return composerPillChoices(pill, speeds, (id: string): string => this.modelEffortLabel(option, id),
      (id: string): string => harmonyV12String(context, id === 'ultrafast' ? 'v133_speed_ultrafast'
        : id === 'fast' ? 'v133_speed_fast' : 'v133_speed_standard'),
      (id: string): string => effortDescription((key: string): string => harmonyV12String(this.getUIContext().getHostContext(), key), option.pickerHarness || this.selectedAgentKind, option.efforts, id));
  }

  private applyModelRowChoice(option: RuntimeModelOption, choice: ComposerPillChoice): void {
    if (choice.group === 'effort') this.selectModelRowEffort(option, choice.id);
    else this.setModelRowSpeed(option, rowSpeedFromPill(choice.id));
  }

  private selectedDraftRouteId(): string {
    if (this.selectedRouteDevice !== this.selectedDeviceId) return '';
    if (!this.routingSnapshot.catalog) return this.selectedRouteId;
    return this.selectedDraftRoute()?.id ?? '';
  }

  private selectedDraftRoute(): ModelRouteRow | undefined {
    if (this.selectedRouteDevice !== this.selectedDeviceId || !this.selectedRouteId) return undefined;
    return this.routingSnapshot.catalog?.routes.concat(this.routingSnapshot.catalog.expandedRoutes)
      .find((row: ModelRouteRow): boolean => row.id === this.selectedRouteId && (!row.parentId ||
        row.candidates.some((candidate: ModelRoute): boolean =>
          candidate.agentKind === (this.selectedAgentKind === 'claude-code' ? 'cc' : this.selectedAgentKind)
          && candidate.providerId === this.providerId && candidate.model === this.model
          && candidate.agentDeviceId === this.agentDeviceId)));
  }

  private currentEffortLabel(): string {
    const route = this.selectedDraftRoute();
    if (route !== undefined) return effortLevelLabel(this.routeTaskEffort || routeDefaultEffort(route), '');
    const model = this.findModelOption(this.model, this.providerId);
    if (model !== undefined) return this.modelEffortLabel(model, this.effort);
    return this.effort.length > 0 ? effortLevelLabel(this.effort, this.effort) : '选择推理强度';
  }

  private currentPermissionModeLabel(): string {
    return selectedPermissionModeLabel(this.permissionOptions, this.permissionMode);
  }

  private currentModelSupportsFastMode(): boolean {
    const model = this.findModelOption(this.model, this.providerId);
    return this.fastModeCapability && model !== undefined && model.supportsFastMode;
  }

  private async loadRuntimeDefaults(deviceId: string, agent: NewAgentKind): Promise<void> {
    if (this.canCreateOnDevice(deviceId)) void this.verifyRecoveredPlugin();
    const owner = AppServices.instance.moduleScope;
    const previousGeneration = this.runtimeLoadGeneration;
    const scope = runtimeDefaultsScope(AppServices.instance.auth.cacheAccountId, deviceId, agent);
    const sameScope = this.runtimeCatalogScope === scope;
    this.runtimeCatalogScope = scope;
    const generation = ++this.runtimeLoadGeneration;
    this.runtimeCatalogReady = false;
    this.runtimeDefaultsSettled = false;
    this.runtimeToolbarLoadActive = true;
    this.capabilityLease.begin(JSON.stringify([AppServices.instance.catalogOwnerScope, scope]));
    if (!sameScope) { this.providerLease.clear(); this.catalogExpired = false; }
    this.composerToolbarReady = sameScope && (this.capabilityLease.retain() || this.catalogExpired);
    const storage = AppServices.instance.privateClientStorage;
    const cacheKey = 'new.runtime.' + runtimeDefaultsScope(RelayRoute.instance.cacheScope(
      AppServices.instance.auth.cacheAccountId), deviceId, agent);
    let cached: NewSessionRuntime | null = null;
    if (!sameScope) {
      this.resetRuntimeDefaults();
      const setting = await readNewPermission();
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation) || owner !== AppServices.instance.moduleScope) return;
      this.permissionSetting = setting;
      if (!this.hasPluginTarget() && !this.pendingEditDraft) {
        this.permissionMode = startingPermission(this.pickedPermission, setting, this.permissionMode, []);
        this.permissionModeBeforePlan = this.permissionMode;
      }
      if (deviceId && !this.pendingEditDraft && !this.runtimeChoices.read(scope)) {
        const raw = await storage.get(cacheKey, '').catch((): string => '');
        if (!this.runtimeRequestIsCurrent(deviceId, agent, generation) || owner !== AppServices.instance.moduleScope) return;
        if (raw && this.runtimeModelTouchedGeneration !== generation) {
          try { cached = hostDraftRuntimeFromDefaults(JSON.parse(raw) as Object); }
          catch {}
          if (cached) {
            this.model = cached.model;
            this.providerId = cached.providerId;
            this.effort = cached.effort;
            this.fastMode = cached.fastMode;
            this.fastModeTier = cached.fastModeTier;
          }
        }
      }
    }
    if (!this.canCreateOnDevice(deviceId) || AppServices.instance.client.getStatus() !== 'online') {
      this.catalogWasOffline = true;
      this.runtimeToolbarLoadActive = false;
      this.composerToolbarReady = true;
      return;
    }
    const localChoice = this.runtimeChoices.read(scope);
    if (localChoice !== null && (!sameScope || !this.agentDeviceId)) {
      this.model = localChoice.model;
      this.providerId = localChoice.providerId;
      this.agentDeviceId = '';
      if (!this.hasPluginTarget()) this.effort = localChoice.effort;
      this.fastMode = localChoice.fastMode;
      this.fastModeTier = localChoice.fastMode ? localChoice.fastModeTier : '';
      this.runtimeModelTouchedGeneration = generation;
      this.runtimeEffortTouchedGeneration = generation;
      this.runtimeFastTouchedGeneration = generation;
    }
    if (sameScope && previousGeneration > 0) {
      if (this.runtimeModelTouchedGeneration === previousGeneration) this.runtimeModelTouchedGeneration = generation;
      if (this.runtimeEffortTouchedGeneration === previousGeneration) this.runtimeEffortTouchedGeneration = generation;
      if (this.runtimePermissionTouchedGeneration === previousGeneration) this.runtimePermissionTouchedGeneration = generation;
      if (this.runtimePlanTouchedGeneration === previousGeneration) this.runtimePlanTouchedGeneration = generation;
      if (this.runtimeFastTouchedGeneration === previousGeneration) this.runtimeFastTouchedGeneration = generation;
    }
    // 编辑失败返回的新建草稿在能力目录加载期间也应保持可见，避免用户看到并操作到临时默认值。
    this.applyPendingEditRuntime(deviceId, agent, false);
    try {
      await AppServices.instance.openLink(deviceId);
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation)) return;
      const options = new DlInvokeOptions();
      options.channel = 'maker:get-capabilities';
      options.args = [agent];
      const started = new CatalogReadTime();
      const envelope = await AppServices.instance.client.invoke(deviceId, options);
      const result = unwrapInvokeResult(envelope);
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation)
        || result === undefined || result === null || typeof result !== 'object' || Array.isArray(result)) return;
      if (owner !== AppServices.instance.moduleScope || !this.capabilityLease.accept(result, started, (timedOut: boolean): void => {
        this.clearCapabilityDisplay();
        if (timedOut) this.catalogTimedOut();
      })) return;
      const capabilities = result as Record<string, Object>;
      this.modelOptions = parseModelOptions(capabilities['availableModels']);
      this.effortOptions = this.parseRuntimeChoices(capabilities['effortLevels'], false);
      this.permissionOptions = this.parseRuntimeChoices(capabilities['permissionModes'], true);
      this.fastModeCapability = readBool(capabilities, 'hasFastMode', false);

      this.planModeNative = this.capabilityHasNativePlan(capabilities);
      this.planModeSupported = this.planModeNative || this.capabilityHasLegacyPlan(capabilities);
      let defaultsReceived = false;
      const hostRuntime = await readNewSessionRuntimeDefaults(
        async (): Promise<Object | undefined> => {
          const defaultsOptions = new DlInvokeOptions();
          defaultsOptions.channel = 'maker:get-new-maker-defaults';
          defaultsOptions.args = [agent];
          defaultsReceived = false;
          const result = unwrapInvokeResult(await AppServices.instance.client.invoke(deviceId, defaultsOptions));
          defaultsReceived = true;
          return result;
        },
        (): boolean => this.runtimeRequestIsCurrent(deviceId, agent, generation),
        (): Promise<void> => new Promise<void>((resolve) => setTimeout(resolve, 1500)),
      );
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation)) return;
      if (owner !== AppServices.instance.moduleScope) return;
      if (defaultsReceived && (sameScope || !hostRuntime || JSON.stringify(cached) !== JSON.stringify(hostRuntime))) {
        const write = hostRuntime ? storage.set(cacheKey, JSON.stringify(hostRuntime)) : storage.remove(cacheKey);
        void write.catch((): void => { hilog.warn(0x0000, 'CindyPreferences', 'runtime preference write failed'); });
      }
      const preferredRuntime = this.runtimeChoices.read(scope) ?? (defaultsReceived ? hostRuntime : cached);
      if (this.runtimeModelTouchedGeneration !== generation && preferredRuntime !== null) {
        this.model = preferredRuntime.model;
        this.providerId = preferredRuntime.providerId;
        this.agentDeviceId = '';
      }
      await this.loadProviderModelOptions(agent, deviceId, generation);
      if (!this.runtimeRequestIsCurrent(deviceId, agent, generation) || !this.runtimeCatalogReady) return;
      this.catalogExpired = false;

      const recent = this.latestSessionForAgent(agent);
      const modelTouched = this.runtimeModelTouchedGeneration === generation;
      const effortTouched = this.hasPluginTarget() || this.runtimeEffortTouchedGeneration === generation;
      const permissionTouched = this.hasPluginTarget() || this.runtimePermissionTouchedGeneration === generation;
      const planTouched = this.hasPluginTarget() || this.runtimePlanTouchedGeneration === generation;
      const fastTouched = this.runtimeFastTouchedGeneration === generation;
      if (!planTouched) {
        this.planModeEnabled = recent?.planModeEnabled === true || recent?.permissionMode === 'plan';
      }
      if (!permissionTouched) {
        const previous = recent?.permissionMode === 'plan' ? '' : recent?.permissionMode ?? '';
        this.permissionMode = startingPermission(this.pickedPermission, this.permissionSetting, previous,
          this.permissionOptions.map((option: RuntimeChoiceOption): string => option.id));
        this.permissionModeBeforePlan = this.permissionMode;
      }
      const source = this.providerModelAgent === agent ? this.providerModelOptions : this.modelOptions;
      let selectedModel: RuntimeModelOption | undefined = undefined;
      if (!modelTouched) {
        const runtime = pickNewSessionRuntime(agent, preferredRuntime, source, this.modelVisibilityOverrides);
        this.model = runtime.model;
        this.providerId = runtime.providerId;
        this.agentDeviceId = '';
        if (!effortTouched) this.effort = runtime.effort;
        if (!fastTouched) {
          this.fastMode = this.fastModeCapability && runtime.fastMode;
          this.fastModeTier = this.fastMode ? runtime.fastModeTier : '';
        }
        selectedModel = this.findModelOption(this.model, this.providerId);
      }
      if (!effortTouched) {
        if (selectedModel !== undefined) {
          this.effort = reconcileModelEffort(selectedModel, this.effort);
        }
        const currentModel = this.findModelOption(this.model, this.providerId);
        const effortValid = currentModel === undefined
          ? this.choiceExists(this.effortOptions, this.effort)
          : this.modelSupportsEffort(currentModel, this.effort)
            && (this.effortOptions.length === 0 || this.choiceExists(this.effortOptions, this.effort));
        if (this.effortOptions.length > 0 && !effortValid) {
          this.effort = this.effortOptions[0].id;
        }
      }

    } catch (failure) {
      if (this.runtimeRequestIsCurrent(deviceId, agent, generation)) {
        if (catalogAccessDenied(failure as Object)) this.retireCatalogs();
        else this.capabilityLease.retain();
        this.runtimeCatalogReady = false;
      }
    } finally {
      if (this.runtimeRequestIsCurrent(deviceId, agent, generation)) {
        const runtimeTouched = this.runtimeModelTouchedGeneration === generation
          || this.runtimeEffortTouchedGeneration === generation
          || this.runtimePermissionTouchedGeneration === generation
          || this.runtimePlanTouchedGeneration === generation
          || this.runtimeFastTouchedGeneration === generation;
        if (runtimeTouched) {
          // 用户已在加载窗口内编辑草稿，旧的失败编辑草稿不能在下一次加载时回写覆盖它。
          this.pendingEditDraft = null;
        } else {
          this.applyPendingEditRuntime(deviceId, agent, true);
        }
        this.runtimeToolbarLoadActive = false;
        this.composerToolbarReady = true;
        this.runtimeDefaultsSettled = true;
        if (!this.runtimeCatalogReady) {
          this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v131_catalog_retry');
        } else if (this.hostModelNeedsReselection(agent)) {
          this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_model_reselection_required');
        } else {
          void this.refreshRemoteAgentCatalogs();
        }
      }
    }
  }

  private async loadBrowsePath(targetPath: string): Promise<void> {
    if (this.selectedDeviceId.length === 0 || this.creating) return;
    const generation = ++this.browseGeneration;
    const deviceId = this.selectedDeviceId;
    const accountId = AppServices.instance.auth.cacheAccountId;
    const isCurrent = (): boolean => this.pageActive && generation === this.browseGeneration
      && deviceId === this.selectedDeviceId && accountId === AppServices.instance.auth.cacheAccountId;
    this.browseLoading = true;
    this.browseError = '';
    this.browseDrives = [];
    try {
      await AppServices.instance.openLink(deviceId);
      if (!isCurrent()) return;
      const options = new DlInvokeOptions();
      options.channel = DlChannels.FS_LIST_DIR;
      const request: Record<string, Object> = {};
      request['path'] = targetPath.trim().length > 0 ? targetPath.trim() : '~';
      options.args = [request];
      const envelope = await AppServices.instance.client.invoke(deviceId, options);
      if (!isCurrent()) return;
      const result = unwrapInvokeResult(envelope);
      if (result === undefined || result === null || typeof result !== 'object' || Array.isArray(result)) {
        throw new Error('目录返回格式无效');
      }
      const record = result as Record<string, Object>;
      this.browsePath = readStr(record, 'resolvedPath');
      this.browseParent = readStr(record, 'parent');
      this.browseEntries = this.parseDirectories(record['entries']);
      this.browseDrives = normalizeRemoteDirectoryDrives(record['drives']);
      this.browseLoading = false;
      let drivesPending = record['drivesPending'];
      for (let attempt = 0; shouldRetryRemoteBrowseDrives(drivesPending, attempt); attempt += 1) {
        if (!isCurrent()) return;
        try {
          const retryOptions = new DlInvokeOptions();
          retryOptions.channel = DlChannels.FS_LIST_DIR;
          const retryRequest: Record<string, Object> = {};
          retryRequest['path'] = this.browsePath;
          retryOptions.args = [retryRequest];
          const retryEnvelope = await AppServices.instance.client.invoke(deviceId, retryOptions);
          if (!isCurrent()) return;
          const retryResult = unwrapInvokeResult(retryEnvelope);
          if (retryResult === undefined || retryResult === null || typeof retryResult !== 'object' || Array.isArray(retryResult)) return;
          const retryRecord = retryResult as Record<string, Object>;
          this.browseDrives = normalizeRemoteDirectoryDrives(retryRecord['drives']);
          drivesPending = retryRecord['drivesPending'];
        } catch {
          return;
        }
      }
    } catch (failure) {
      if (!isCurrent()) return;
      this.browseEntries = [];
      this.browseError = failure instanceof Error ? failure.message : '无法读取远端目录';
    } finally {
      if (generation === this.browseGeneration) this.browseLoading = false;
    }
  }

  private parseDirectories(value: Object | undefined): RemoteDirectory[] {
    const out: RemoteDirectory[] = [];
    if (!Array.isArray(value)) return out;
    const rows = value as Object[];
    for (let i = 0; i < rows.length; i++) {
      const raw = rows[i];
      if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) continue;
      const record = raw as Record<string, Object>;
      const path = readStr(record, 'path');
      const name = readStr(record, 'name');
      if (path.length === 0 || name.length === 0) continue;
      const entry = new RemoteDirectory();
      entry.path = path;
      entry.name = name;
      entry.kind = readStr(record, 'kind') || 'dir';
      out.push(entry);
    }
    return out;
  }

  private visibleBrowseEntries(): RemoteDirectory[] {
    if (this.showHiddenDirectories) return this.browseEntries;
    return this.browseEntries.filter((entry: RemoteDirectory) => !entry.name.startsWith('.'));
  }

  private browseDriveMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    for (const drive of this.browseDrives) {
      items.push({
        value: drive.name,
        action: (): void => { void this.loadBrowsePath(drive.path); },
      });
    }
    return items;
  }

  private browseDriveLabel(): string {
    const current = this.browseDrives.find((drive: NewSessionDirectoryDrive): boolean => drive.current);
    return current?.name ?? harmonyV12String(this.getUIContext().getHostContext(), 'v132_choose_drive');
  }

  /**
   * 对齐 Mobile `app/sessions/new.tsx` 项目选择器末尾的「新建项目」：电脑项目设置版本 ≥ 6 时
   * 打开新建项目表单；版本更旧、尚未读到或没有承载者时退回目录浏览。
   */
  private openProjectCreate(): void {
    if (this.selectedDeviceId.length === 0) {
      uiToast(this.getUIContext(), '请先选择一台在线电脑');
      return;
    }
    const create = this.onCreateProject;
    if (create === null || AppServices.instance.taskProjectAliases.settingsVersion(this.selectedDeviceId) < 6) {
      this.openProjectBrowse();
      return;
    }
    this.workspacePopupOpen = false;
    create(this.selectedDeviceId);
  }

  /** 新建项目保存后由首页回传；只接受当前草稿所选电脑上的项目。 */
  private applyCreatedProject(): void {
    const parts = this.createdProject.split('\n');
    if (parts.length < 3) return;
    const device = parts[0];
    const path = parts.slice(1, parts.length - 1).join('\n');
    if (device.length === 0 || device !== this.selectedDeviceId || path.trim().length === 0) return;
    this.projectCatalog.refresh();
    this.selectProject(path);
  }

  private openProjectBrowse(): void {
    this.workspaceEditRevision += 1;
    if (this.selectedDeviceId.length === 0) {
      uiToast(this.getUIContext(), '请先选择一台在线电脑');
      return;
    }
    this.workspaceKind = 'project';
    this.workspacePopupOpen = false;
    this.browseOpen = true;
    this.contextSheetPage = 'workspace';
    this.contextSheetOpen = true;
    this.showHiddenDirectories = false;
    void this.loadBrowsePath((this.workingDir.trim().length > 0 ? this.workingDir : '~'));
  }

  private selectCurrentBrowsePath(): void {
    if (this.browsePath.length === 0) return;
    this.selectProject(this.browsePath);
    this.contextSheetOpen = false;
  }

  private openCollabAfterDismiss: boolean = false;
  @State private collabForm: boolean = false;
  @State private collabDraft: OrcaWorkerDraft | undefined = undefined;
  @State private collabAllowed: boolean = false;
  private collabKey: string = '';
  private recoveredCollab: NewSessionEditDraft | null = null;

  private async probeCollab(): Promise<void> {
    const device = this.selectedDeviceId;
    const agent = this.selectedAgentKind;
    const cwd = this.workspaceKind === 'project' ? this.workingDir.trim() : '';
    const key = JSON.stringify([AppServices.instance.moduleScope, device, agent, cwd, this.workspaceKind]);
    if (this.collabKey === key && !this.recoveredCollab) return;
    this.collabKey = key;
    const recovered = this.recoveredCollab;
    this.collabDraft = recovered && recovered.deviceId === device && recovered.workspaceKind === this.workspaceKind
      && (this.workspaceKind === 'dialogue' || recovered.workingDir.trim() === cwd) ? recovered.collabDraft : undefined;
    if (device) this.recoveredCollab = null;
    this.collabForm = false;
    this.collabAllowed = false;
    const current = (): boolean => this.pageActive && key === this.collabKey;
    if (!device || (this.workspaceKind === 'project' && !cwd) || AppServices.instance.isSharedTaskPeer(device)) return;
    try {
      const policy = recordOrEmpty(await readTaskDetail(device, 'maker:plugins:get-state',
        ['collab', cwd, this.workspaceKind], current));
      if (!current() || policy['effectiveEnabled'] !== true ||
        (this.workspaceKind === 'dialogue' && policy['collabWorkspaceKind'] !== 'dialogue')) return;
      const cap = recordOrEmpty(await readTaskDetail(device, 'maker:get-capabilities', [agent], current));
      if (current()) this.collabAllowed = cap['supportsOrcaWorkerPermissionMode'] === true;
    } catch (_) {}
  }

  private collabModels(): ComposerModelOption[] {
    const options: ComposerModelOption[] = [];
    for (const agent of NEW_AGENT_OPTIONS) {
      options.push(...orcaWorkerHostModelOptions(this.pickerCatalogPayload, agent, this.modelVisibilityOverrides, null));
    }
    return options;
  }

  private async saveCollab(draft: OrcaWorkerDraft): Promise<string> {
    const key = this.collabKey;
    const current = (): boolean => this.pageActive && key === this.collabKey && this.collabForm;
    const cap = recordOrEmpty(await readTaskDetail(this.selectedDeviceId, 'maker:get-capabilities', [this.selectedAgentKind], current));
    if (!current() || cap['supportsOrcaWorkerPermissionMode'] !== true ||
      (draft.model.modelGroup && !cap['supportsOrcaWorkerModelGroup']) ||
      (draft.model.agentDeviceId !== undefined && !cap['supportsOrcaWorkerAgentDevice'])) throw new Error('ORCA_CREATE_UNSUPPORTED');
    this.collabDraft = draft;
    return '';
  }

  private createOptions(sessionId: string = ''): Record<string, Object> {
    const options: Record<string, Object> = {};
    options['agentKind'] = this.selectedAgentKind;
    options['workspaceKind'] = this.workspaceKind;
    options['model'] = this.model.trim();
    options['permissionMode'] = !this.planModeNative && this.planModeEnabled
      ? 'plan' : this.permissionMode;
    options['planMode'] = this.planModeNative && this.planModeEnabled;
    options['fastMode'] = fastModeWireValue(this.fastMode, this.fastModeTier);
    if (this.providerId.trim().length > 0) options['providerId'] = this.providerId.trim();
    // 远程 Agent：Agent 在选中模型所在的电脑运行（对齐 Mobile newSession 的 agentDeviceId）。
    if (this.agentDeviceId.length > 0) options['agentDeviceId'] = this.agentDeviceId;
    if (this.effort.trim().length > 0) options['effort'] = this.effort.trim();
    if (this.workspaceKind === 'project') options['workingDir'] = this.workingDir;
    if (sessionId.length > 0) options['id'] = sessionId;
    return options;
  }

  private buildOptimisticSession(
    sessionId: string,
    text: string,
    images: RemoteImageRef[] = [],
    files: RemoteSerializedAttachment[] = [],
  ): RemoteSession {
    const session = new RemoteSession();
    session.id = sessionId;
    session.workspaceKind = this.workspaceKind;
    session.workingDir = this.workspaceKind === 'project' ? this.workingDir : '';
    session.model = this.model.trim();
    session.providerId = this.providerId.trim();
    session.agentDeviceId = this.agentDeviceId;
    session.effort = this.effort.trim();
    session.permissionMode = !this.planModeNative && this.planModeEnabled ? 'plan' : this.permissionMode;
    session.planModeEnabled = this.planModeEnabled;
    session.fastMode = this.fastMode;
    session.fastModeTier = this.fastMode ? this.fastModeTier : '';
    session.agentKind = this.selectedAgentKind === 'claude-code' ? 'cc' : this.selectedAgentKind;
    session.status = 'active';
    session.pendingLocalCreation = true;
    // 纯图片 / 纯文件首条消息也要立即有可读标题：文字优先，其次第一个附件的
    // 展示名（去路径），再退到类别词。远端权威标题到达后覆盖本地预览。
    const attachmentNames: string[] = [];
    for (let i = 0; i < images.length; i++) {
      const name = images[i].originalName || images[i].name;
      if (name.length > 0) attachmentNames.push(name);
    }
    for (let i = 0; i < files.length; i++) {
      const name = files[i].originalName || files[i].name;
      if (name.length > 0) attachmentNames.push(name);
    }
    const optimisticTitle = deriveOptimisticSessionTitle(
      text, attachmentNames, images.length > 0);
    if (optimisticTitle.length > 0) session.title = optimisticTitle;
    if (text.length > 0) {
      session.preview = text;
    }
    const now = new Date().toISOString();
    session.createdAt = now;
    session.updatedAt = now;
    session.userSendAt = now;
    return session;
  }

  private async send(): Promise<void> {
    const text = this.input.trim();
    if (this.creating || !this.incomingRestored || this.incomingBusy || this.incomingBlocked || this.pickingImages || this.pickingFiles) return;
    if (!this.incomingDraftMatchesTarget()) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_failed'); return;
    }
    if (this.composerImages.length + this.fileQueue.files.length > MAX_COMPOSER_IMAGES) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v142_creation_attachment_limit'); return;
    }
    const attachments = new NewSessionAttachments(this.selectedDeviceId, this.composerImages, this.fileQueue.files);
    attachments.failureText = harmonyV12String(this.getUIContext().getHostContext(), 'v142_creation_attachments_failed');
    const readyImages = attachments.previewImages();
    const readyFiles = attachments.previewFiles();
    if (text.length === 0 && readyImages.length === 0 && readyFiles.length === 0) return;
    const offline = !this.canCreateOnDevice(this.selectedDeviceId) || AppServices.instance.client.getStatus() !== 'online';
    if (offline && !this.canQueueOfflineCreation()) {
      this.error = '请选择一台在线且允许远程控制的电脑';
      return;
    }
    if (!this.runtimeDefaultsSettled || this.runtimeCatalogScope !== this.currentRuntimeScope()) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_defaults_loading');
      return;
    }
    const plugin = this.selectedPickerPlugin();
    const pluginChosen = plugin?.availability === 'available';
    if (this.hasPluginTarget() && !pluginChosen) {
      this.error = '当前插件引擎不可用';
      return;
    }
    if (pluginChosen && this.workspaceKind === 'project' && this.worktreeEnabled) {
      this.error = '当前插件引擎暂不能与 worktree 一同创建';
      return;
    }
    const routeChosen = this.selectedDraftRouteId().length > 0;
    if (!offline && !pluginChosen && !routeChosen && !this.runtimeCatalogReady) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v131_catalog_retry');
      if (!this.runtimeToolbarLoadActive) void this.loadRuntimeDefaults(this.selectedDeviceId, this.selectedAgentKind);
      return;
    }
    const generation = this.runtimeLoadGeneration;
    const deviceId = this.selectedDeviceId;
    const agent = this.selectedAgentKind;
    const ownerEpoch = AppServices.instance.auth.sessionEpoch;
    const isCurrent = (): boolean => this.runtimeRequestIsCurrent(deviceId, agent, generation)
      && ownerEpoch === AppServices.instance.auth.sessionEpoch && AppServices.instance.auth.isLoggedIn;
    this.voiceRun.clearRecovery();
    this.voiceLearning?.flush();
    this.creating = true;
    if (!isCurrent()) {
      this.creating = false;
      return;
    }
    this.creating = false;
    if (!offline && !pluginChosen && !routeChosen && !this.runtimeCatalogReady) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v131_catalog_retry');
      return;
    }
    if (!pluginChosen && !routeChosen && this.hostModelNeedsReselection(agent)) {
      this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_model_reselection_required');
      return;
    }
    const selectedModel = this.findModelOption(this.model, this.providerId);
    const ordinaryModelReady = this.model.trim().length > 0 && selectedModel !== undefined
      && !selectedModel.suspended && selectedModel.availability !== 'requires_payment'
      && !this.hostModelNeedsReselection(agent);
    if (!pluginChosen && !routeChosen && !ordinaryModelReady) {
      if (offline) this.error = harmonyV12String(this.getUIContext().getHostContext(), 'v132_model_required');
      else this.openComposerControlPopup('model');
      return;
    }
    if (this.workspaceKind === 'project' && this.workingDir.trim().length === 0) {
      this.error = '请选择项目目录';
      this.workspacePopupOpen = true;
      return;
    }
    this.creating = true;
    this.error = '';
    const worktreeRequested = this.workspaceKind === 'project' && this.worktreeEnabled;
    const worktreeContext = this.getUIContext().getHostContext();
    if (this.workspaceKind === 'project' && (this.worktreeLoading || this.preferenceBusy || this.checkoutBusy || !!this.checkout.branch)) {
      this.error = '正在检查项目的 worktree 设置，请稍候';
      this.creating = false;
      return;
    }
    if (worktreeRequested && (!this.worktreeTarget.supported || this.sparseMissing() || this.worktreeLoading || worktreeContext === undefined)) {
      this.error = '当前项目暂不能创建 worktree';
      this.creating = false;
      return;
    }
    const sessionId = util.generateRandomUUID();
    const firstMessageClientId = AppServices.instance.inputQueue.createDocumentClientId();
    const params = new NewSessionCreationParams();
    params.deviceId = this.selectedDeviceId;
    params.attachments = attachments;
    params.session = this.buildOptimisticSession(sessionId, text, readyImages, readyFiles);
    params.createOptions = this.createOptions(sessionId);
    if (this.collabDraft) {
      params.orcaEnable = workerCreateArgs(new OrcaWorkerEntry(), this.collabDraft, [])[1] as Record<string, Object>;
    }
    if (pluginChosen && plugin !== undefined) {
      params.createOptions = pluginCreateOptions(params.createOptions, plugin, this.pickerPluginModel,
        this.pickerPluginExecution, fastModeWireValue(this.fastMode, this.fastModeTier));
      params.session.agentDeviceId = this.pickerPluginExecution;
      params.session.agentKind = 'acp';
      params.session.providerId = plugin.providerId;
      params.session.model = this.pickerPluginModel;
      params.session.planModeEnabled = false;
      params.createOptions['planMode'] = false;
      params.session.effort = this.recoveredPluginDraft || plugin.boundByok ? this.effort : '';
      params.createOptions['effort'] = params.session.effort;
      params.session.permissionMode = this.recoveredPluginDraft ? this.permissionMode :
        startingPermission(this.pickedPermission, this.permissionSetting, this.permissionMode,
          plugin.permissionModes, plugin.defaultPermissionMode);
      params.createOptions['permissionMode'] = params.session.permissionMode;
      params.session.fastMode = params.createOptions['fastMode'] !== false;
      params.session.fastModeTier = params.createOptions['fastMode'] === 'ultrafast' ? 'ultrafast' : '';
    }
    if (worktreeRequested && worktreeContext !== undefined && !this.planModeNative && this.planModeEnabled) {
      const app = AppServices.instance;
      const ownerEpoch = app.auth.sessionEpoch;
      const reservation = worktreeReservation(sessionId, this.worktreeTarget.baseRepo, this.worktreeBranch, this.sparseSelection,
          this.canDeferWorktree() && this.worktreeOnDemand ? agent : '');
      const workingDir = this.workingDir.trim();
      const ledgerKey = app.newSessionWorktreeLedgerKey(params.deviceId);
      const currentOwner = (): boolean => ownerEpoch === app.auth.sessionEpoch
        && ledgerKey === app.newSessionWorktreeLedgerKey(params.deviceId);
      const invoke: NewSessionWorktreeInvoke = (channel, args): Promise<Object | undefined> =>
        app.newSessionWorktree(params.deviceId, currentOwner)(channel, args);
      let preparation: WorktreePreparation | undefined = undefined;
      params.prepareWorktree = async (current: () => boolean): Promise<string> => {
        await verifyWorktreeReservation(invoke, workingDir, reservation.baseRepo);
        if (!current()) throw new Error('新任务创建已取消');
        preparation = new WorktreePreparation(worktreeContext, ledgerKey, invoke, reservation);
        return preparation.prepare(current);
      };
      params.finishWorktree = async (claimed: boolean): Promise<void> => {
        if (preparation !== undefined) await preparation.finish(claimed);
        preparation = undefined;
      };
      params.discardWorktree = async (): Promise<void> => {
        const ledger = new WorktreeRecoveryLedger(worktreeContext, ledgerKey);
        const latest = await ledger.read();
        if (latest?.sessionId !== reservation.sessionId || latest.recoveryKey !== reservation.recoveryKey) return;
        await cancelWorktreeReservation(invoke, latest, false);
        await ledger.clear(latest);
      };
    }
    params.firstMessageClientId = firstMessageClientId;
    params.firstMessageText = text;
    params.firstMessageImages = readyImages.slice();
    params.firstMessageFiles = readyFiles.slice();
    params.planModeArm = !pluginChosen && this.planModeNative && this.planModeEnabled;
    params.legacyPlanRestore = !pluginChosen && !this.planModeNative && this.planModeEnabled
      ? (this.permissionModeBeforePlan || this.permissionMode) : '';
    const preparation = new NewSessionRuntimePreparation(AppServices.instance.client, AppServices.instance.pluginEngines);
    preparation.remoteCatalogs = this.remoteAgentCatalogList.slice();
    preparation.unavailableText = harmonyV12String(this.getUIContext().getHostContext(), 'v131_catalog_retry');
    params.prepareRecoveryModel = (selection: ModelRoute, current: () => boolean): Promise<void> =>
      preparation.applyRoutingCreation(params, selection, current);
    const selectedRoute = this.selectedDraftRouteId();
    const routeContext = new ModelRoutingContext(); routeContext.hasImages = readyImages.length > 0;
    routeContext.effort = this.routeTaskEffort;
    if (selectedRoute && (!this.routingSnapshot.catalog ||
      this.routingSnapshot.catalog.expandedRoutes.some((row: ModelRouteRow): boolean => row.id === selectedRoute))) {
      routeContext.fastMode = fastModeWireValue(this.fastMode, this.fastModeTier);
    }
    const blockedSourceText = harmonyV12String(this.getUIContext().getHostContext(), 'v171_selectedRouteUnavailable');
    const routeUnavailableText = harmonyV12String(this.getUIContext().getHostContext(), 'v139_route_unavailable');
    const routeEngineText = harmonyV12String(this.getUIContext().getHostContext(), 'v139_route_engine');
    const keptModelName = this.currentModelLabel();
    let runtimeTicket: ModelRoutingTicket | null = null;
    params.cancelRuntime = (): void => {
      if (runtimeTicket !== null) AppServices.instance.modelRouting.cancel(runtimeTicket);
      runtimeTicket = null;
      params.beforeFirstInput = undefined;
      params.onFirstInputAccepted = undefined;
    };
    params.prepareRuntime = async (current: () => boolean): Promise<void> => {
      if (!selectedRoute) {
        if (!pluginChosen) await preparation.validateOrdinary(params, current);
        return;
      }
      const routing = AppServices.instance.modelRouting;
      let ticket: ModelRoutingTicket | null = null;
      try {
        params.cancelRuntime?.();
        ticket = await routing.prepare(deviceId, selectedRoute, routeContext);
        runtimeTicket = ticket;
        if (!current()) { routing.cancel(ticket); return; }
        const route = routing.routeFor(ticket);
        if (route !== null) await preparation.applyRoutingCreation(params, route, current);
        else if (ticket.result.blocksFallback(params.session.agentKind, params.session.providerId, params.session.agentDeviceId)) {
          throw new NewSessionModelUnavailable(blockedSourceText);
        } else await preparation.validateOrdinary(params, current, ticket.result, blockedSourceText);
        if (!current()) { routing.cancel(ticket); return; }
        const ready = ticket;
        const hostContext = this.getUIContext().getHostContext();
        const note = buildModelRoutingNote(ready.result, keptModelName, modelRoutingReason(ready.result,
          (key: string, args: string[]): string => harmonyV12String(hostContext, key, ...args)), (id: string): string =>
          AppServices.instance.modelRouteDeviceName(deviceId, id,
            (key: string, args: string[]): string => harmonyV12String(hostContext, key, ...args)));
        params.beforeFirstInput = (): Promise<void> => routing.bindBeforeFirstInput(ready, sessionId);
        params.onFirstInputAccepted = (): Promise<void> => routing.accepted(ready, sessionId, note)
          .finally((): void => routing.release(ready));
      } catch (failure) {
        if (ticket !== null) routing.cancel(ticket);
        if (failure instanceof NewSessionModelUnavailable) throw failure;
        const unsupported = failure instanceof Error
          && /MODEL_ROUTING_(?:ENGINE_UNSUPPORTED|ACP_CAPABILITIES_UNAVAILABLE)/.test(failure.message);
        throw new Error(unsupported ? routeEngineText : routeUnavailableText);
      }
    };
    const bridge = AppServices.instance.incomingComposer, delivery = this.incomingDelivery;
    let incomingPrepared = false;
    let reservationAttempted = false;
    let creationFiles: CreationAttachmentFiles | undefined;
    try {
      if (!isCurrent()) throw new Error('NEW_SESSION_STALE');
      if (!params.legacyPlanRestore) {
        if (worktreeContext === undefined) throw new Error('NEW_SESSION_STORAGE_UNAVAILABLE');
        const intent = new NewSessionCreationIntent();
        intent.orcaEnable = params.orcaEnable;
        if (params.orcaEnable) intent.collabDraft = this.collabDraft;
        intent.session = params.session; intent.createOptions = params.createOptions; intent.planModeArm = params.planModeArm;
        intent.routeId = selectedRoute; intent.routeEffort = routeContext.effort;
        intent.routeFastMode = routeContext.fastMode; intent.keptModelName = keptModelName;
        if (worktreeRequested) {
          intent.worktree = worktreeReservation(sessionId, this.worktreeTarget.baseRepo, this.worktreeBranch, this.sparseSelection,
          this.canDeferWorktree() && this.worktreeOnDemand ? agent : '');
        }
        params.intent = intent;
        creationFiles = new CreationAttachmentFiles(worktreeContext);
        const scope = AppServices.instance.newSessionWorktreeLedgerKey(deviceId);
        const staged = await attachments.copyForCreation(creationFiles, sessionId);
        if (!this.pageActive || ownerEpoch !== AppServices.instance.auth.sessionEpoch
          || deviceId !== this.selectedDeviceId || agent !== this.selectedAgentKind
          || scope !== AppServices.instance.newSessionWorktreeLedgerKey(deviceId)) throw new Error('NEW_SESSION_STALE');
        params.attachments = staged;
        params.firstMessageImages = staged.previewImages();
        params.firstMessageFiles = staged.previewFiles();
        bindDurableCreation(params, worktreeContext, AppServices.instance);
      }
      if (bridge !== null && delivery !== null && delivery.batchIds.length > 0) {
        if (delivery.target.ownerKey !== AppServices.instance.usageCardOwner || delivery.target.deviceId !== params.deviceId) throw new Error('INCOMING_COMPOSER_STALE');
        delivery.document = this.newSessionDocument;
        bridge.prepareInput(delivery, firstMessageClientId, sessionId); incomingPrepared = true;
      }
      const firstDocument = serializeComposerDocument(this.newSessionDocument);
      firstDocument.voiceDictation = this.voiceDictation;
      params.firstMessageText = firstDocument.text;
      reservationAttempted = true;
      AppServices.instance.inputQueue.reserveDocument(params.deviceId, params.session, firstDocument,
        params.firstMessageImages, params.firstMessageFiles, firstMessageClientId,
        params.intent === null ? '' : JSON.stringify(params.intent));
      if ((params.intent !== null || incomingPrepared)
        && !AppServices.instance.inputQueue.hasPersistedDocument(params.deviceId, sessionId, firstMessageClientId)) {
        throw new Error('NEW_SESSION_RESERVATION_MISSING');
      }
      if (incomingPrepared && bridge !== null && delivery !== null) {
        // Commit owned synchronously before start() can dispatch. Garbage cleanup is independent.
        void bridge.reconcileInput(delivery.target, firstMessageClientId, 'owned');
      }
    } catch (error) {
      // No remote creation/dispatch has started. Remove only this exact reservation before
      // restoring absence; another tap must never leave the earlier copy queued as well.
      let reservationRemoved = !reservationAttempted;
      if (reservationAttempted) {
        try {
          AppServices.instance.inputQueue.discardReserved(params.deviceId, sessionId, firstMessageClientId);
          reservationRemoved = true;
        } catch { this.incomingBlocked = true; }
      }
      if (incomingPrepared && reservationRemoved && bridge !== null && delivery !== null) {
        try { void bridge.reconcileInput(delivery.target, firstMessageClientId, 'absent'); }
        catch { this.incomingBlocked = true; }
      }
      if (reservationRemoved) { try { creationFiles?.remove(sessionId); } catch (_) {} }
      this.creating = false;
      this.error = incomingPrepared ? harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_failed')
        : `消息未保存：${error instanceof Error ? error.message : String(error)}`; return;
    }
    AppServices.instance.newSessionCreations.start(params);
    AppServices.instance.newSessionPreferences.rememberDevice(deviceId);
    this.cancelNewSessionDraftCheckpoint();
    AppServices.instance.composerDrafts.clear(NEW_SESSION_COMPOSER_DRAFT_ID, this.newSessionDraftDevice);
    this.inputGeneration = this.inputSession.advance();
    this.syncedDraft?.clear('sent');
    this.newSessionDocument = emptyComposerDocument(); this.input = ''; this.voiceDictation = false;
    this.incomingDelivery = null; this.incomingConsumedKey = ''; this.incomingBlocked = false;
    this.attachmentsHandedOff = true;
    // creation store 已持有首条附件的独立引用；从页面镜像移除但不调用回收，
    // 这样页面复用或创建失败回详情时不会显示/回收同一批已交接资源。
    this.composerImages = [];
    this.fileQueue.swapTray([]);
    this.composerFiles = [];
    this.onSessionStarted(params.deviceId, sessionId);
  }

  private closeImagePreview(): void {
    uiAnimateFastState(this.getUIContext(), () => {
      this.previewImageUrl = '';
    });
  }

  private previewImageOptions(): string[] {
    const options: string[] = [];
    for (const image of this.composerImages) {
      if (image.uri.length > 0 && !options.includes(image.uri)) options.push(image.uri);
    }
    return options;
  }

  private stepImagePreview(direction: number): void {
    const options = this.previewImageOptions();
    const index = options.indexOf(this.previewImageUrl);
    if (index < 0 || options.length < 2) return;
    this.previewImageUrl = options[(index + direction + options.length) % options.length];
  }

  private onGreetingCoverChanged(): void {
    clearTimeout(this.greetingTimer);
    if (this.paneKeyboardInset || this.composerPickerOpen()) {
      this.helloLogoSize = 0;
      return;
    }
    this.greetingTimer = setTimeout(() => {
      this.greetingTimer = -1;
      this.refreshGreeting();
    }, UI_MOTION_FAST);
  }

  private refreshGreeting(): void {
    if (!this.greetingArea || this.paneKeyboardInset || this.composerPickerOpen()) return;
    if (this.greetingTimer !== -1) this.onGreetingCoverChanged();
    else this.measureGreeting(this.greetingArea);
  }

  private measureGreeting(area: Area): void {
    const context = this.getUIContext();
    const measure = context.getMeasureUtils();
    const width = Math.min(Number(area.width), CHAT_COMPOSER_MAX_WIDTH) - 2 * UI_SPACE_PAGE;
    const title = measure.measureTextSize({ textContent: this.helloName || this.taskCopy('v165_hello'),
      fontSize: UI_FONT_TITLE_L, fontWeight: FontWeight.Bold, constraintWidth: width, maxLines: 1 });
    const prompt = measure.measureTextSize({ textContent: this.taskCopy('v165_hello_prompt'),
      fontSize: UI_FONT_BODY, constraintWidth: width, maxLines: 2 });
    const height = Number(area.height);
    const titleHeight = context.px2vp(Number(title.height));
    const full = HELLO_LOGO + UI_SPACE_PAGE + titleHeight + UI_SPACE_INLINE + context.px2vp(Number(prompt.height));
    const compact = HELLO_LOGO_COMPACT + UI_SPACE_GROUP + titleHeight;
    this.helloLogoSize = height >= full + 2 * UI_SPACE_SECTION ? HELLO_LOGO
      : height >= compact ? HELLO_LOGO_COMPACT : 0;
  }

  @Builder
  greeting() {
    Column() {
      Blank().layoutWeight(2)
      if (this.helloLogoSize) {
        Column() {
          Image(appIconResource(this.helloIcon)).width(this.helloLogoSize).height(this.helloLogoSize)
            .borderRadius(UI_RADIUS_LARGE).margin({ bottom: this.helloLogoSize === HELLO_LOGO ? UI_SPACE_PAGE : UI_SPACE_GROUP })
          Text(this.helloName ? $r('app.string.v165_hello_name', this.helloName) : $r('app.string.v165_hello'))
            .fontSize(UI_FONT_TITLE_L).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).maxLines(1)
            .textAlign(TextAlign.Center).textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.helloLogoSize === HELLO_LOGO) {
            Text($r('app.string.v165_hello_prompt')).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_secondary'))
              .textAlign(TextAlign.Center).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).margin({ top: UI_SPACE_INLINE })
          }
        }.width('100%').constraintSize({ maxWidth: CHAT_COMPOSER_MAX_WIDTH }).alignItems(HorizontalAlign.Center)
          .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
          .transition(TransitionEffect.asymmetric(
            TransitionEffect.OPACITY.animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_ENTER }),
            TransitionEffect.OPACITY.animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_EXIT })))
      }
      Blank().layoutWeight(3)
    }.width('100%').layoutWeight(1).alignItems(HorizontalAlign.Center)
      .onAreaChange((_old: Area, area: Area) => {
        this.greetingArea = area;
        this.refreshGreeting();
      })
  }

  build() {
    Stack() {
      HdsNavigation() {
        Column() {
          Column() {
            if (this.creating) {
              LoadingProgress().width(20).height(20).color($r('app.color.text_secondary'))
                .alignSelf(ItemAlign.End).margin({ top: 8, right: 16 })
            }
            Column({ space: UI_SPACE_PAGE }) {
              UiIconButton({ glyph: this.onOpenList ? $r('sys.symbol.open_sidebar') : $r('sys.symbol.chevron_left'),
                label: this.taskCopy(this.onOpenList ? 'v134_pane_list_expand' : 'v139_home_back'),
                floating: true, onAction: this.onOpenList ?? ((): void => {
                  if (!this.dismissActiveComposerPicker()) router.back();
                }) })
            }.alignItems(HorizontalAlign.Start).width('100%').padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE })
          }
          .width('100%')
          .onAreaChange((_old: Area, area: Area) => { this.composerHeaderExtent = Number(area.height); })
          this.greeting()
          Column() {
            Column() {
              if (!this.composerPickerOpen()) { this.worktreeOptions() }
            }.width('100%')
              .onAreaChange((_old: Area, area: Area) => { this.composerWorktreeExtent = Number(area.height); })
            this.composer()
          }
          .width('100%').clip(false).zIndex(3)
        }
        .width('100%')
        .height('100%')
        .onAreaChange((_old: Area, next: Area) => { this.composerPickerViewport = Number(next.height); })
        .backgroundColor($r('app.color.task_detail_surface'))
      }
      .hideTitleBar(true)
      .hideToolBar(true)
      .mode(NavigationMode.Stack)
      .titleMode(HdsNavigationTitleMode.MINI)
      .accessibilityLevel(this.composerPickerOpen() ? 'no-hide-descendants' : 'auto')
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.task_detail_surface'))

      // 与任务详情 Composer 共用同一交互：ready 图片点击后进入全屏预览。
      if (this.composerPickerOpen()) {
        this.composerControlsSheet()
      }
      if (this.previewImageUrl.length > 0) {
        Stack() {
          Image(this.previewImageUrl)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
          if (this.previewImageOptions().length > 1) {
            Column() {
              Blank().layoutWeight(1)
              Row({ space: 16 }) {
                Button('上一张')
                  .fontColor($r('app.color.chat_overlay_text'))
                  .backgroundColor($r('app.color.overlay'))
                  .onClick(() => this.stepImagePreview(-1))
                Text(`${this.previewImageOptions().indexOf(this.previewImageUrl) + 1} / ${this.previewImageOptions().length}`)
                  .fontColor($r('app.color.chat_overlay_text'))
                Button('下一张')
                  .fontColor($r('app.color.chat_overlay_text'))
                  .backgroundColor($r('app.color.overlay'))
                  .onClick(() => this.stepImagePreview(1))
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ bottom: 42 })
            }
            .width('100%')
            .height('100%')
          }
          Button() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(uiFontSize(16))
              .fontColor([$r('app.color.chat_overlay_text')])
          }
          .type(ButtonType.Circle)
          .width(40)
          .height(40)
          .padding(0)
          .backgroundColor($r('app.color.overlay'))
          .clickEffect(UI_ICON_CLICK_EFFECT)
          .position({ x: 16, y: 48 })
          .onClick(() => this.closeImagePreview())
        }
        .width('100%')
        .height('100%')
        .position({ x: 0, y: 0 })
        .zIndex(99)
        .backgroundColor($r('app.color.chat_overlay_surface'))
        .transition(uiOverlayTransition())
      }
      if (this.collabForm) {
        WorkerCreateSheet({ draftOnly: true, initialDraft: this.collabDraft,
          onRemoveDraft: () => {
            this.collabDraft = undefined;
            this.collabForm = false;
          },
          ownerDevice: this.selectedDeviceId, leadAgent: this.selectedAgentKind,
          options: this.collabModels(), catalogReady: this.pickerCatalogPayload !== undefined, keyboardInset: this.paneKeyboardInset,
          loadRemembered: () => AppServices.instance.orca.readRememberedWorker(this.selectedDeviceId, () => this.collabForm),
          loadPermission: () => AppServices.instance.orca.readWorkerPermission(this.selectedDeviceId, () => this.collabForm),
          submit: (draft: OrcaWorkerDraft) => this.saveCollab(draft), onCreated: () => { this.collabForm = false; },
          onClose: () => { this.collabForm = false; } }).zIndex(101)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.paneKeyboardInset })
    .backgroundColor($r('app.color.task_detail_surface'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    .onTouch((event: TouchEvent) => {
      if (this.onOpenList && (this.composerPickerOpen() || this.collabForm || this.previewImageUrl)) {
        DrawerGesture.reserve(event);
      }
    })
    .bindSheet($$this.contextSheetOpen, this.contextSheet(), this.contextSheetOptions())
  }

  private contextSheetOptions(): SheetOptions {
    const closed = (): void => {
      if (this.openCollabAfterDismiss) {
        this.openCollabAfterDismiss = false;
        this.collabForm = this.collabAllowed || !!this.collabDraft;
      } else {
        this.restoreComposerFocusAfterSheetDisappear();
      }
    };
    if (this.contextSheetPage !== 'model') return conversationContextSheetOptions(closed, true);
    return {
      height: 420,
      dragBar: false,
      showClose: false,
      preferType: SheetType.CENTER,
      backgroundColor: $r('app.color.bg_card'),
      maskColor: $r('app.color.overlay'),
      onDisappear: closed,
    };
  }

  @Builder
  composerControlsSheet() {
    if (this.composerPermissionPopupOpen) {
      UiPaneSheet({ heading: $r('app.string.composer_picker_permission'),
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => this.dismissComposerControlPopup('permission'),
        onDismissed: () => this.restoreComposerControlsFocus(),
        content: (): void => { this.permissionContextView(true); } })
    } else if (this.composerModelPopupOpen && this.pickerDetails !== null) {
      UiPaneSheet({ heading: this.pickerDetails.label,
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => { this.pickerDetails = null; },
        content: (): void => { this.modelDetailsSheetContent(); } })
    } else if (this.composerModelPopupOpen) {
      UiPaneSheet({ ownHeader: true, scrollBody: false,
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => this.dismissComposerControlPopup('model'),
        onDismissed: () => this.restoreComposerControlsFocus(),
        nestedContent: (scroll: PaneSheetScrollConnection): void => { this.modelContextView(false, scroll); } })
    } else if (this.composerAgentPopupOpen) {
      UiPaneSheet({ heading: $r('app.string.v12_search_agent'),
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => this.dismissComposerControlPopup('agent'),
        onDismissed: () => this.restoreComposerControlsFocus(),
        content: (): void => { this.composerAgentSheetBody(); } })
    } else {
      UiPaneSheet({ heading: this.localPickerTitle(),
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => { this.dismissActiveComposerPicker(); },
        content: (): void => { this.localPickerContent(this.localPickerTitle()); } })
    }
  }

  private restoreComposerControlsFocus(): void {
    if (this.composerPickerOpen() || this.contextSheetOpen) return;
    this.restoreComposerFocusAfterSheetDisappear();
  }

  @Builder
  composerAgentSheetBody() {
    Column() {
      ModelProviderGroupHeading({ title: harmonyV12String(this.getUIContext().getHostContext(), 'v12_search_agent') })
      GlassCard() { this.agentPanel() }
    }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  selectorIcon(mark: string) {
    Stack({ alignContent: Alignment.Center }) {
      Text(mark)
        .fontSize(mark === 'π' ? 18 : 9)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
    }
    .width(24)
    .height(24)
  }

  private newSessionDeviceOptions(): PresenceSnapshot[] {
    return this.devices.filter((row: PresenceSnapshot): boolean => row.deviceId === this.selectedDeviceId
      || (row.online && row.remoteControlEnabled));
  }

  private selectedDeviceMissing(): boolean {
    return this.selectedDeviceId.length > 0
      && !this.devices.some((row: PresenceSnapshot): boolean => row.deviceId === this.selectedDeviceId);
  }

  private localPickerTitle(): string {
    if (this.deviceMenuOpen) return '电脑';
    if (this.workspacePopupOpen) return '项目';
    return this.worktreeBranchOpen ? (this.actualBranchMode() ? this.taskCopy('v160_task_switch_repo') : this.taskCopy('v160_task_branch')) : '';
  }

  private openLocalPicker(kind: string): void {
    this.composerBlurGeneration += 1;
    this.composerFocused = false;
    this.composerSurfaceVisible = false;
    this.getUIContext().getFocusController().clearFocus();
    this.deviceMenuOpen = kind === 'device';
    this.workspacePopupOpen = kind === 'workspace';
    this.worktreeBranchOpen = kind === 'branch';
  }

  @Builder
  optionLabel(icon: Resource, label: string, enabled: boolean = true) {
    Row({ space: 8 }) {
      SymbolGlyph(icon).width(20).fontSize(17).fontColor([$r('app.color.text_secondary')])
      Text(label).fontSize(uiFontSize(15)).fontColor($r('app.color.text_primary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: 180 })
      SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(11).fontColor([$r('app.color.text_secondary')])
    }.opacity(surfaceContentOpacity(enabled))
  }

  private sparseMissing(): boolean {
    return !!this.sparseSelection && !this.sparseRows.some((row: SparseProfile): boolean => row.id === this.sparseSelection);
  }

  @Builder
  worktreeOptions() {
    Column() {
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        Button() {
          this.optionLabel($r('sys.symbol.computer'), this.devices.find((row: PresenceSnapshot): boolean =>
            row.deviceId === this.selectedDeviceId)?.deviceName || this.selectedDeviceId.slice(0, 8) || this.taskCopy('v143_ui_usage_scope'), !this.creating && !this.incomingBusy && this.incomingDelivery === null)
        }.type(ButtonType.Capsule).buttonStyle(ButtonStyleMode.TEXTUAL).height(UI_TOUCH_TARGET_MIN)
          .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP }).margin({ right: UI_SPACE_INLINE })
          .attributeModifier(new FloatingGlass()).clip(true)
          .enabled(!this.creating && !this.incomingBusy && this.incomingDelivery === null).opacity(1)
          .clickEffect(UI_CLICK_EFFECT).onClick(() => this.openLocalPicker('device'))
        Button() {
          this.optionLabel($r('sys.symbol.folder'), this.workspaceKind === 'dialogue'
            ? this.taskCopy('v138_chats') : this.projectDisplayTitle(this.workingDir, this.projectAliasRevision), !this.creating)
        }.type(ButtonType.Capsule).buttonStyle(ButtonStyleMode.TEXTUAL).height(UI_TOUCH_TARGET_MIN)
          .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP }).margin({ right: UI_SPACE_INLINE })
          .attributeModifier(new FloatingGlass()).clip(true)
          .enabled(!this.creating).opacity(1)
          .clickEffect(UI_CLICK_EFFECT).onClick(() => this.openLocalPicker('workspace'))
      }.width('100%')
      if (this.workspaceKind === 'project' && this.worktreeTarget.supported) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          Button() {
            this.optionLabel($r('sys.symbol.split'), displayWorktreeBranch(this.actualBranchMode() ? this.checkoutBranch : this.worktreeBranch))
          }.type(ButtonType.Normal).height(44).padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP }).backgroundColor(Color.Transparent)
            .enabled(!this.creating && !this.worktreeLoading && !this.preferenceBusy && !this.checkoutBusy && !this.checkout.branch).clickEffect(UI_CLICK_EFFECT)
            .onClick(() => { void this.openWorktreeBranches(); })
          Toggle({ type: ToggleType.Button, isOn: this.worktreeEnabled }) {
            Row({ space: 8 }) {
              SymbolGlyph(this.worktreeEnabled ? $r('sys.symbol.checkmark_circle') : $r('sys.symbol.circle'))
                .width(20).fontSize(17)
                .fontColor([this.worktreeEnabled ? $r('app.color.accent') : $r('app.color.text_secondary')])
              Text('worktree').fontSize(uiFontSize(15)).fontColor($r('app.color.text_primary'))
            }
          }
          .height(44)
          .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
          .backgroundColor(Color.Transparent)
          .selectedColor(Color.Transparent)
          .accessibilityText('worktree')
          .enabled(!this.creating && !this.worktreeLoading && !this.preferenceBusy && !this.checkoutBusy && !this.checkout.branch)
          .onChange((enabled: boolean): void => {
            if (enabled !== this.worktreeEnabled) void this.saveWorktreePreference();
          })
        }
        .width('100%')
        if (this.actualBranchMode()) { this.checkoutActions() }
        if (this.worktreeEnabled && !this.worktreeLoading && (this.sparseRows.length || this.sparseSelection)) {
          if (this.sparseMissing()) {
            Text('稀疏检出配置已失效，请重新选择').fontColor($r('app.color.warn')).fontSize(UI_FONT_SECONDARY)
          }
          Select([{ value: '完整检出' } as SelectOption].concat(this.sparseRows.map((row: SparseProfile): SelectOption =>
            ({ value: row.label + (row.recommended ? '（默认）' : '') + ' · ' + row.pathCount + ' 条路径' }))))
            .selected(this.sparseRows.findIndex((row: SparseProfile): boolean => row.id === this.sparseSelection) + 1)
            .value(this.sparseMissing() ? this.sparseSelection : this.sparseRows.find((row: SparseProfile): boolean =>
              row.id === this.sparseSelection)?.label ?? '完整检出')
            .enabled(!this.creating)
            .onSelect((index: number): void => { this.sparseSelection = this.sparseRows[index - 1]?.id ?? ''; })
          Text(this.sparseRows.find((row: SparseProfile): boolean => row.id === this.sparseSelection)?.summary ?? '')
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        }
      }
    }.width('100%').constraintSize({ maxWidth: CHAT_COMPOSER_MAX_WIDTH })
      .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP, bottom: UI_SPACE_INLINE })
      .alignItems(HorizontalAlign.Start)
  }

  @Builder
  localPickerRow(label: ResourceStr, icon: Resource, selected: boolean, action: () => void, lines: number = 1) {
    Button() {
      Row({ space: 8 }) {
        SymbolGlyph(icon).width(24).fontSize(17).fontColor([$r('app.color.text_secondary')])
        Text(label).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary')).layoutWeight(1)
          .maxLines(lines).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Start)
        if (selected) {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(16).fontColor([$r('app.color.accent')])
        }
      }.width('100%')
    }.type(ButtonType.Normal).constraintSize({ minHeight: 44 }).width('100%').padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(surfaceSelectionFill(selected))
      .borderRadius(UI_RADIUS_CONTROL).accessibilitySelected(selected)
      .clickEffect(UI_CLICK_EFFECT).onClick(action)
  }

  @Builder
  localPickerContent(title: string) {
    Column() {
      ModelProviderGroupHeading({ title: title })
      GlassCard() { this.localPickerRows(title) }
    }.width('100%').padding({ left: 8, right: 8, bottom: 8 })
  }

  @Builder
  localPickerRows(title: string) {
    Column({ space: 2 }) {
      if (title === '电脑') {
        if (this.selectedDeviceMissing()) {
          this.localPickerRow(this.selectedDeviceId.slice(0, 8), $r('sys.symbol.computer'), true, (): void => {
            this.deviceMenuOpen = false;
          })
        }
        ForEach(this.newSessionDeviceOptions(),
          (row: PresenceSnapshot, index: number) => {
            if (index > 0) GlassListDivider()
            this.localPickerRow(row.deviceName || row.deviceId, $r('sys.symbol.computer'),
              row.deviceId === this.selectedDeviceId, (): void => {
                this.deviceMenuOpen = false;
                if (row.deviceId !== this.selectedDeviceId) this.error = '';
                AppServices.instance.newSessionPreferences.rememberDevice(row.deviceId);
                this.refreshDevices(row.deviceId);
              })
        }, (row: PresenceSnapshot) => row.deviceId)
      } else if (title === '项目') {
        this.localPickerRow('对话', $r('sys.symbol.ellipsis_message'), this.workspaceKind === 'dialogue',
          (): void => this.selectDialogue())
        ForEach(this.recentProjects(), (project: RecentProject) => {
          GlassListDivider()
          if (!project.exists) {
            Row() {
              Text(project.title + this.taskCopy('v160_task_missing_dir')).layoutWeight(1).fontColor($r('app.color.text_secondary'))
              if (project.removable) { this.removeProjectButton(project) }
            }.width('100%').padding(12)
          } else if (project.removable) {
            List() {
              ListItem() {
                Row() {
                  this.localPickerRow(project.title, $r('sys.symbol.folder'),
                    this.workspaceKind === 'project' && this.workingDir === project.path,
                    (): void => this.selectProject(project.path))
                }.bindContextMenu(this.removeProjectMenu(project), ResponseType.LongPress)
              }.swipeAction({ end: this.removeProjectButton(project) })
            }.width('100%').height(48)
          } else {
            this.localPickerRow(project.title, $r('sys.symbol.folder'),
              this.workspaceKind === 'project' && this.workingDir === project.path,
              (): void => this.selectProject(project.path))
          }
        }, (project: RecentProject) => JSON.stringify([this.selectedDeviceId, project]))
        if (this.recentProjects().length === 0) {
          Text('还没有最近项目').fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).padding(12)
        }
        if (this.projectCatalogView.incomplete) {
          Row({ space: 8 }) {
            Text($r('app.string.v152_project_list_incomplete')).fontSize(uiFontSize(13))
              .fontColor($r('app.color.text_secondary')).layoutWeight(1)
            UiActionButton({ label: $r('app.string.v152_project_list_retry'),
              actionEnabled: !this.projectCatalogView.refreshing,
              onAction: (): void => this.projectCatalog.retry() })
          }.width('100%').padding({ left: 12, right: 4 })
        }
        GlassListDivider()
        this.localPickerRow('选择其他项目文件夹', $r('sys.symbol.folder'), false,
          (): void => this.openProjectBrowse())
        GlassListDivider()
        this.localPickerRow($r('app.string.v140_project_create'), $r('sys.symbol.folder_badge_plus'), false,
          (): void => this.openProjectCreate())
      } else {
        if (this.canDeferWorktree()) {
          this.localPickerRow($r('app.string.v162_isolateOnDemand'), $r('sys.symbol.clock'), this.worktreeOnDemand,
            () => { void this.saveWorktreePreference('', true); })
          GlassListDivider()
          this.localPickerRow($r('app.string.v162_isolateNow'), $r('sys.symbol.split'), !this.worktreeOnDemand,
            () => { void this.saveWorktreePreference('', false); })
          Text($r('app.string.v162_onDemandHint')).fontSize(uiFontSize(12)).fontColor($r('app.color.text_secondary')).padding(8)
        }
        if (this.worktreeBranchesLoading) {
          Row({ space: 8 }) {
            LoadingProgress().width(16).height(16).color($r('app.color.text_secondary'))
            Text($r('app.string.v170_worktree_branches_loading')).fontSize(uiFontSize(13))
              .fontColor($r('app.color.text_secondary')).layoutWeight(1)
          }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: 12, right: 12 })
        } else if (this.worktreeBranchesFailed) {
          Row({ space: 8 }) {
            Text($r('app.string.v170_worktree_branches_failed')).fontSize(uiFontSize(13))
              .fontColor($r('app.color.text_secondary')).layoutWeight(1)
            UiActionButton({ label: $r('app.string.v152_project_list_retry'),
              onAction: (): void => { void this.loadWorktreeBranches(true); } })
          }.width('100%').padding({ left: 12, right: 4 })
        } else if (this.worktreeBranches.remote.length + this.worktreeBranches.local.length === 0) {
          this.localPickerRow($r('app.string.v170_worktree_branches_empty'), $r('sys.symbol.arrow_clockwise'), false,
            (): void => { void this.loadWorktreeBranches(true); }, 2)
        } else {
          TextInput({ placeholder: '搜索分支', text: this.worktreeBranchQuery }).height(44).width('100%')
            .fontColor($r('app.color.text_primary')).attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.glassColorMode)))
            .onChange((query: string) => { this.worktreeBranchQuery = query; })
        }
        if (this.worktreeBranches.remote.length > 0) {
          Text($r('app.string.v151_worktree_remote_branches')).fontSize(uiFontSize(13))
            .fontColor($r('app.color.text_secondary')).padding(8)
          this.worktreeBranchRows(this.worktreeBranches.remote)
        }
        if (this.worktreeBranches.local.length > 0) {
          Text($r('app.string.v151_worktree_local_branches')).fontSize(uiFontSize(13))
            .fontColor($r('app.color.text_secondary')).padding(8)
          this.worktreeBranchRows(this.worktreeBranches.local)
        }
      }
    }.width('100%').padding({ left: 8, right: 8, bottom: 8 })
  }

  @Builder
  worktreeBranchRows(branches: string[]) {
    ForEach(branches.filter((ref: string): boolean =>
      displayWorktreeBranch(ref).toLowerCase().includes(this.worktreeBranchQuery.trim().toLowerCase())),
    (ref: string, index: number) => {
      if (index > 0) GlassListDivider()
      this.localPickerRow(displayWorktreeBranch(ref), $r('sys.symbol.split'), ref === (this.actualBranchMode() ? this.checkoutBranch : this.worktreeBranch),
        (): void => this.selectWorktreeBranch(ref))
    }, (ref: string) => ref + this.checkoutBranch + this.worktreeBranch)
  }

  @Builder
  agentPanel() {
    Column({ space: 2 }) {
      ForEach(NEW_AGENT_OPTIONS, (kind: NewAgentKind, index: number) => {
        if (index > 0) GlassListDivider()
        Row({ space: 10 }) {
          this.selectorIcon(agentMark(kind))
          Text(agentLabel(kind))
            .fontSize(uiFontSize(15))
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          if (kind === this.selectedAgentKind) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(uiFontSize(18))
              .fontColor([$r('app.color.chat_cta')])
          }
        }
        .width('100%')
        .height(44)
        .padding({ left: 10, right: 10 })
        .backgroundColor(surfaceSelectionFill(kind === this.selectedAgentKind))
        .borderRadius(UI_RADIUS_CONTROL)
        .clickEffect(UI_LIST_CLICK_EFFECT)
        .onClick(() => {
          this.selectAgent(kind);
          this.composerAgentPopupOpen = false;
        })
      }, (kind: NewAgentKind) => `new-agent:${kind}`)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 4, bottom: 10 })
  }

  /**
   * 分组：对话 / 最近项目 / 选择其他项目文件夹与新建项目（对齐 Mobile 项目选择器，新建项目在末尾）。
   */
  @Builder
  browsePanel() {
    Column() {
      Row({ space: 8 }) {
        Button() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(15)
            .fontColor([$r('app.color.text_secondary')])
        }
        .type(ButtonType.Normal)
        .width(32)
        .height(32)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .enabled(this.browseParent.length > 0 && !this.browseLoading)
        .onClick(() => void this.loadBrowsePath(this.browseParent))
        Text(this.browseLoading ? '读取目录…' : (this.browsePath || '远端项目目录'))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.browseDrives.length > 1) {
          Button(this.browseDriveLabel())
            .type(ButtonType.Normal)
            .constraintSize({ minWidth: 44, minHeight: 44, maxWidth: 96 })
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_primary'))
            .backgroundColor(Color.Transparent)
            .borderRadius(UI_RADIUS_CONTROL)
            .enabled(!this.creating && !this.browseLoading)
            .bindMenu(this.browseDriveMenuItems())
            .accessibilityText(harmonyV12String(this.getUIContext().getHostContext(), 'v132_choose_drive'))
        }
        if (this.browseLoading) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color($r('app.color.text_secondary'))
        }
      }
      .width('100%')
      .height(this.browseDrives.length > 1 ? 44 : 36)
      Scroll() {
        Column() {
          ForEach(this.visibleBrowseEntries(), (entry: RemoteDirectory) => {
            this.browseEntry(entry)
          }, (entry: RemoteDirectory) => `browse:${entry.path}`)
          if (!this.browseLoading && this.browseError.length === 0 && this.visibleBrowseEntries().length === 0) {
            Text('这个目录下没有可显示的文件夹')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .padding({ left: 10, right: 10, top: 12, bottom: 12 })
          }
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: 220 })
      .nestedScroll(UI_SHEET_NESTED_SCROLL)
      .scrollBar(BarState.Off)
      if (this.browseError.length > 0) {
        Text(this.browseError)
          .fontSize(12)
          .fontColor($r('app.color.danger'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      }
      Row({ space: 8 }) {
        Row({ space: 8 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.showHiddenDirectories) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(12)
                .fontColor([$r('app.color.text_primary')])
            }
          }
          .width(18)
          .height(18)
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(5)
          Text('显示隐藏文件夹')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
        }
        .layoutWeight(1)
        .onClick(() => {
          this.showHiddenDirectories = !this.showHiddenDirectories;
        })
        Button('使用当前目录')
          .type(ButtonType.Normal)
          .height(30)
          .padding({ left: 10, right: 10 })
          .fontSize(12)
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_chip'))
          .borderRadius(17)
          .enabled(this.browsePath.length > 0 && !this.browseLoading)
          .onClick(() => this.selectCurrentBrowsePath())
      }
      .width('100%')
      .height(38)
    }
    .width('100%')
    .padding(6)
    .attributeModifier(new GlassCardStyle(this.glassColorMode))
  }

  @Builder
  browseEntry(entry: RemoteDirectory) {
    Row({ space: 10 }) {
      SymbolGlyph($r('sys.symbol.folder'))
        .fontSize(18)
        .fontColor([$r('app.color.text_secondary')])
        .width(24)
      Column({ space: 2 }) {
        Text(entry.name)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(entry.path)
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      Button() {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(15)
          .fontColor([$r('app.color.text_secondary')])
      }
      .type(ButtonType.Normal)
      .width(30)
      .height(30)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .onClick(() => void this.loadBrowsePath(entry.path))
    }
    .width('100%')
    .height(46)
    .padding({ left: 10, right: 4 })
    .onClick(() => {
      this.selectProject(entry.path);
      this.contextSheetOpen = false;
    })
  }

  @Builder
  contextRowIcon(symbol: Resource) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(symbol)
        .fontSize(uiFontSize(22))
        .fontColor([$r('app.color.text_primary')])
    }
    .width(36)
    .height(36)
    .borderRadius(8)
    .backgroundColor($r('app.color.bg_chip'))
  }

  @Builder
  contextActionRow(symbol: Resource, title: string, action: () => void, status: string = '') {
    Row({ space: 12 }) {
      this.contextRowIcon(symbol)
      Text(title)
        .fontSize(uiFontSize(16))
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      if (status) {
        Text(status)
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_secondary'))
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(uiFontSize(14))
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .onClick(action)
  }

  private selectContextPermission(option: RuntimeChoiceOption): void {
    if (this.creating) return;
    if (option.id === 'bypassPermissions') {
      const runtimeGeneration = this.runtimeLoadGeneration;
      const copy = uiConfirmCopy('确认完全访问', 'Cindy 将不再逐项询问工具操作。请仅在信任当前任务和项目时使用。',
        '继续', '取消');
      void uiConfirm(this.getUIContext(), copy).then((confirmed: boolean): void => {
        if (!confirmed || !this.pageActive || runtimeGeneration !== this.runtimeLoadGeneration) return;
        this.runtimePermissionTouchedGeneration = this.runtimeLoadGeneration;
        this.pickedPermission = option.id;
        this.permissionMode = option.id;
        this.permissionModeBeforePlan = option.id;
        this.contextSheetOpen = false;
        this.composerPermissionPopupOpen = false;
      });
      return;
    }
    this.runtimePermissionTouchedGeneration = this.runtimeLoadGeneration;
    this.pickedPermission = option.id;
    this.permissionMode = option.id;
    this.permissionModeBeforePlan = option.id;
    this.contextSheetOpen = false;
    this.composerPermissionPopupOpen = false;
    this.error = '';
  }

  private selectContextModel(option: RuntimeModelOption): void {
    operationHaptic('selection');
    if (this.composerModelPopupOpen) {
      // 就地面板退场与模型提交共用同一条路径。
      this.pendingPopupModelSelection = option;
      this.dismissComposerControlPopup('model');
      return;
    }
    // Sheet 不依赖工具栏按钮作为锚点，可以在发起退场后直接更新本地草稿。
    this.returnToComposerAfterModelSheet();
    this.selectModel(option);
  }

  @Builder
  contextMainView() {
    Scroll() {
      Column() {
        ComposerRecentPhotos({
          controller: $recentPickerController,
          takePhoto: () => this.takePhoto(),
          selectImage: (uri: string) => this.selectRecentImage(uri),
          deselectImage: (uri: string) => this.deselectRecentImage(uri),
        })

        if (this.contextSelectedUris.length > 0) {
          Button(`加入对话 (${this.contextSelectedUris.length})`)
            .width('calc(100% - 32vp)')
            .height(42)
            .fontSize(uiFontSize(15))
            .fontColor($r('app.color.chat_cta_text'))
            .backgroundColor($r('app.color.chat_cta'))
            .borderRadius(UI_RADIUS_CONTROL)
            .margin({ left: 16, right: 16, bottom: 10 })
            .onClick(() => this.addRecentSelection())
        }

        ComposerAttachmentActions({ onPhotos: (): void => this.pickImages(), onCamera: (): void => this.takePhoto(),
          onFiles: (): void => this.pickFiles() })

        if (this.planModeSupported) {
          Divider().strokeWidth(0.5).color($r('app.color.border')).margin({ left: 64 })
          Row({ space: 12 }) {
            this.contextRowIcon($r('sys.symbol.list_bullet'))
            Column({ space: 2 }) {
              Text('计划模式')
                .fontSize(uiFontSize(16))
                .fontColor($r('app.color.text_primary'))
              Text('先生成计划，确认后再执行')
                .fontSize(uiFontSize(12))
                .fontColor($r('app.color.text_tertiary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.planModeEnabled })
              .enabled(!this.creating)
              .onChange(() => this.togglePlanMode())
          }
          .width('100%')
          .constraintSize({ minHeight: 64 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        }

        if (this.collabAllowed || this.collabDraft) {
          Divider().strokeWidth(0.5).color($r('app.color.border')).margin({ left: 64 })
          this.contextActionRow($r('sys.symbol.person_line_turn_down_right_person'), this.taskCopy('v138_collaboration'), () => {
            if (this.creating) return;
            this.openCollabAfterDismiss = true;
            this.contextSheetOpen = false;
          }, this.collabDraft ? this.taskCopy('v142_automation_active') : '')
        }
      }
      .width('100%')
      .padding({ bottom: 24 })
    }
      .nestedScroll(UI_SHEET_NESTED_SCROLL)
    .width('100%')
    .align(Alignment.Top)
    .layoutWeight(1)
  }

  @Builder
  permissionContextView(glass: boolean = false) {
    Column() {
      if (glass) {
        ModelProviderGroupHeading({ title: harmonyV12String(this.getUIContext().getHostContext(), 'composer_picker_permission') })
        GlassCard() { this.permissionRows(true) }
      } else {
        UiCard({ inset: 0 }) { this.permissionRows(false) }
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 2, bottom: 8 })
  }

  @Builder
  permissionRows(glass: boolean) {
      ForEach(this.permissionOptions, (option: RuntimeChoiceOption, index: number) => {
        if (glass && index > 0) GlassListDivider()
        Row({ space: 8 }) {
          SymbolGlyph(composerPermissionSymbol(option.id))
            .fontSize(uiFontSize(16))
            .fontColor([composerPermissionTint(option.id)])
            .width(24)
          Column({ space: 1 }) {
            Text(option.label)
              .fontSize(UI_FONT_LIST_TITLE)
              .fontWeight(option.id === this.permissionMode
                ? FontWeight.Medium : FontWeight.Normal)
              .fontColor($r('app.color.text_primary'))
            if (option.description.length > 0) {
              Text(option.description)
                .fontSize(UI_FONT_SECONDARY)
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          if (option.id === this.permissionMode) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(uiFontSize(18))
              .fontColor([$r('app.color.accent')])
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })
        .backgroundColor(glass ? surfaceSelectionFill(option.id === this.permissionMode)
          : option.id === this.permissionMode ? $r('app.color.bg_chip') : Color.Transparent)
        .borderRadius(UI_RADIUS_CONTROL)
        .opacity(this.creating ? 0.55 : 1)
        .clickEffect(UI_LIST_CLICK_EFFECT)
        .focusable(true)
        .accessibilityGroup(true)
        .accessibilitySelected(option.id === this.permissionMode)
        .onClick(() => this.selectContextPermission(option))
      }, (option: RuntimeChoiceOption) => option.id)
  }

  @Builder
  contextModelRow(option: RuntimeModelOption) {
    ComposerModelOptionRow({
      label: option.label,
      providerKind: modelProviderKind(option),
      providerInitial: option.providerName.length > 0
        ? option.providerName.charAt(0).toUpperCase() : 'S',
      selected: this.modelOptionIsCurrent(option),
      subscription: option.subscription,
      paymentRequired: option.availability === 'requires_payment',
      disabled: this.creating || (option.suspended && !this.modelOptionIsCurrent(option)),
      quotaLine: modelQuotaLine(option, this.selectedDeviceId, this.modelQuotaValues, Date.now(), modelQuotaCopy(this.getUIContext().getHostContext())),
      effortIds: option.efforts,
      selectedEffort: this.modelEffortForRow(option),
      effortPickerOpen: this.modelEffortPickerKey === this.modelOptionKey(option),
      fastModeVisible: this.fastModeCapability && option.supportsFastMode,
      fastModeOn: this.modelFastForRow(option),
      ultrafastAvailable: this.modelRowSupportsUltrafast(option),
      fastSpeed: this.modelSpeedForRow(option),
      effortLabel: (effort: string): string => this.modelEffortLabel(option, effort),
      onSelect: (): void => this.selectContextModel(option),
      onToggleEffortPicker: (): void => {
        const key = this.modelOptionKey(option);
        this.modelEffortPickerKey = this.modelEffortPickerKey === key ? '' : key;
      },
      onSelectEffort: (effort: string): void => {
        this.selectModelRowEffort(option, effort);
        this.modelEffortPickerKey = '';
      },
      onFastModeChange: (enabled: boolean): void => this.setModelRowFast(option, enabled),
      onSpeedChange: (speed: string): void => this.setModelRowSpeed(option, speed),
      onSelectedArea: (area: Area): void => this.positionSelectedModel(area),
    })
  }

  @Builder
  modelProviderGroup(group: ComposerModelGroup) {
    Column() {
    ModelProviderGroupHeading({ title: this.pickerProviderTitle(group),
      account: group.key !== 'picker:favorites' ? group.options[0]?.pickerProviderAccount ?? '' : '',
      computer: this.pickerProviderComputer(group) })
    GlassCard() {
      ForEach(group.options, (option: RuntimeModelOption, index: number) => {
        if (index > 0) {
          GlassListDivider()
        }
        ModelPickerListRow({
          modelName: option.label, contextUnverified: option.piContextUnverified, providerName: option.providerName, providerKind: modelProviderKind(option),
          remote: !!option.agentDeviceId && option.agentDeviceId !== this.selectedDeviceId,
          harness: option.pickerHarness || this.selectedAgentKind,
          effort: this.modelEffortLabel(option, option.pickerEffort || this.modelEffortForRow(option)),
          effortChoices: option.pickerConfigurationId ? [] : this.modelRowChoices(option),
          effortEnabled: !option.pickerConfigurationId && this.pickerRowEffortConfigurable(option),
          showFavorite: true,
          favorite: this.pickerRowFavorite(option),
          favoriteEnabled: this.pickerRowFavoriteEnabled(option),
          selected: this.modelOptionIsCurrent(option) && (!option.pickerHarness || option.pickerHarness === this.selectedAgentKind)
            && (!option.pickerConfigurationId || (option.pickerEffort === this.modelEffortForRow(option)
              && option.pickerFast === this.modelFastForRow(option))),
          available: !(this.creating) && (!option.suspended || this.modelOptionIsCurrent(option))
            && (option.availability !== 'requires_payment' || this.modelOptionIsCurrent(option)),
          onPick: (): void => { void this.pickOtherHarnessModel(option); },
          onChooseEffort: (choice: ComposerPillChoice): void => this.applyModelRowChoice(option, choice),
          onToggleFavorite: (): void => { void this.togglePickerFavorite(option); },
          onConfigure: (): void => {
            this.getUIContext().getFocusController().clearFocus();
            this.pickerDetails = option;
            if (!this.composerModelPopupOpen) {
              this.modelPickerScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
            }
          },
        }).onAreaChange((_old: Area, area: Area) => {
          if (this.modelOptionIsCurrent(option) && !option.pickerConfigurationId) this.positionSelectedModel(area);
        })
      }, (option: RuntimeModelOption) => this.modelOptionKey(option) + ':' + option.pickerHarness + ':' + option.pickerConfigurationId)

    }
    }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
  }

  private async pickOtherHarnessModel(option: ComposerModelOption): Promise<void> {
    if (this.creating) return;
    this.agentTouched = true;
    const kind = option.pickerHarness ? option.pickerHarness as NewAgentKind : this.selectedAgentKind;
    const device = this.selectedDeviceId;
    if (this.selectedAgentKind !== kind) {
      this.selectedAgentKind = kind;
    void this.probeCollab();
      await this.loadRuntimeDefaults(device, kind);
    }
    if (!this.composerModelPopupOpen || device !== this.selectedDeviceId || kind !== this.selectedAgentKind) return;
    if (option.pickerConfigurationId) {
      this.selectModelRowEffort(option, option.pickerEffort);
      this.setModelRowFast(option, option.pickerFast);
    }
    this.selectContextModel(option);
  }

  private pickerPluginEngines(): PluginEngine[] {
    const app = AppServices.instance;
    const rows = pickerEngines(this.pickerPluginRows, this.pickerAllOptions());
    return app.client.hasScopedPeer(this.selectedDeviceId) ? rows : rows.concat(app.pluginEngines.boundEngines(this.selectedDeviceId));
  }

  private filteredPickerPluginRows(): PluginEngine[] {
    const query = this.pickerModelSearch.trim().toLowerCase();
    return filterPluginsBySource(this.pickerPluginEngines(), this.pickerEffectiveSource(), this.selectedDeviceId, this.pickerFavoriteItems).filter((engine: PluginEngine): boolean =>
      engine.name.toLowerCase().includes(query) || engine.providerId.toLowerCase().includes(query)
      || engine.deviceName.toLowerCase().includes(query) || engine.models.some((model: PluginEngineModel): boolean =>
        model.label.toLowerCase().includes(query) || model.id.toLowerCase().includes(query)));
  }

  @Builder
  pickerPluginSections() {
    if (this.filteredPickerPluginRows().length > 0 && this.workspaceKind === 'project' && this.worktreeEnabled) {
      Text($r('app.string.plugin_remote_worktree_unavailable')).fontSize(UI_FONT_SECONDARY)
        .fontColor($r('app.color.text_secondary')).padding({ left: 16, right: 16, bottom: 6 })
    }
    ForEach(this.filteredPickerPluginRows(), (engine: PluginEngine) => {
      Column() {
      UiListGroup({ heading: engine.deviceName ? engine.name + ' · ' + engine.deviceName : engine.name }) {
        if (engine.availability !== 'available') {
          Text(engine.availabilityMessage || '此电脑上的引擎不可用')
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Start)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('calc(100% - 36vp)').margin({ left: 18, right: 18, bottom: 4 })
        }
          ForEach(searchedPluginModels(engine, this.pickerPluginProvider === engine.providerId && this.pickerPluginExecution === engine.deviceId ? this.pickerPluginModel : '', this.pickerModelSearch)
            .filter((row: PluginEngineModel): boolean => this.pickerEffectiveSource() !== MODEL_SOURCE_FAVORITES ||
              pluginFavorites(engine, this.pickerFavoriteItems, row.id).length > 0), (model: PluginEngineModel, index: number) => {
            if (index > 0) {
              Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            }
            Row() {
              ModelPickerListRow({
                modelName: model.label, providerName: engine.name, providerIconUrl: engine.iconDataUrl,
                showFavorite: pluginFavorites(engine, this.pickerFavoriteItems, model.id).length > 0, favorite: true,
                showConfigure: false, available: engine.availability === 'available' && !this.creating && !(this.worktreeEnabled && this.workspaceKind === 'project'),
                selected: model.id === (this.pickerPluginProvider === engine.providerId && this.pickerPluginExecution === engine.deviceId ? this.pickerPluginModel : ''),
                onPick: (): void => { this.pickDraftPlugin(engine, model, model.id === (this.pickerPluginProvider === engine.providerId && this.pickerPluginExecution === engine.deviceId ? this.pickerPluginModel : '') ? fastModeWireValue(this.fastMode, this.fastModeTier) : false); },
              }).layoutWeight(1)
              if (model.speeds.length) {
                PluginSpeedPicker({ speeds: model.speeds, value: model.id === (this.pickerPluginProvider === engine.providerId && this.pickerPluginExecution === engine.deviceId ? this.pickerPluginModel : '') ? fastModeWireValue(this.fastMode, this.fastModeTier) : false,
                  actionEnabled: engine.availability === 'available' && !this.creating && !(this.worktreeEnabled && this.workspaceKind === 'project'),
                  onPick: (speed: boolean | string): void => { void this.pickDraftPlugin(engine, model, speed); } })
              }
            }.width('100%')
          }, (model: PluginEngineModel) => model.id)
      }
      }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
        .opacity(engine.availability === 'available' ? 1 : 0.6)
    }, (engine: PluginEngine) => pluginChoiceKey(engine) + JSON.stringify(engine.models) + engine.availability + this.pickerEffectiveSource() + JSON.stringify(this.pickerFavoriteItems))
  }

  private pickerCompatibleHarnesses(option: ComposerModelOption): ComposerModelOption[] {
    const choices: ComposerModelOption[] = [];
    for (const harness of NEW_AGENT_OPTIONS) {
      if (harness === this.selectedAgentKind) continue;
      const rows = option.agentDeviceId
        ? remoteAgentModelOptions(this.remoteAgentCatalogList, harness, undefined, null)
        : parseComposerProviderModelOptions(this.pickerCatalogPayload, harness, this.modelVisibilityOverrides, undefined, false);
      const matched = rows.find((row: ComposerModelOption): boolean => row.id === option.id
        && row.providerId === option.providerId && row.agentDeviceId === option.agentDeviceId
        && !row.suspended && row.availability !== 'requires_payment');
      if (matched !== undefined) {
        matched.pickerHarness = harness;
        choices.push(matched);
      }
    }
    return choices;
  }

  private pickerDetailsAccount(option: ComposerModelOption): string {
    return [option.pickerProviderTitle || option.providerName, option.pickerProviderAccount, option.agentDeviceName]
      .filter((part: string): boolean => part.length > 0).join(' · ');
  }

  private pickerDetailsQuotaLine(option: ComposerModelOption): string {
    return modelQuotaLine(option, this.selectedDeviceId, this.modelQuotaValues, Date.now(), modelQuotaCopy(this.getUIContext().getHostContext()));
  }

  private pickerDetailsQuota(option: ComposerModelOption): ModelQuotaPresentation {
    return presentModelQuota(projectModelQuota(option, this.selectedDeviceId, this.modelQuotaValues, Date.now(), [],
      modelQuotaCopy(this.getUIContext().getHostContext())));
  }

  @Builder
  pickerDetailsView(option: ComposerModelOption) {
    Column({ space: 12 }) {
      Column() {
        UiCard({ inset: 0 }) {
          UiListRow({ label: this.pickerString('v143_ui_model_account'), detail: this.pickerDetailsAccount(option) })
          if (this.pickerDetailsQuotaLine(option) || this.pickerDetailsQuota(option).state === 'ready') {
            Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(this.pickerString('v143_ui_model_quota')).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary'))
                if (this.pickerDetailsQuotaLine(option)) {
                  Text(this.pickerDetailsQuotaLine(option)).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
                    .fontFeature('"tnum" 1').maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
                }
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              ModelQuotaBar({ quota: this.pickerDetailsQuota(option), barWidth: 64 })
            }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .accessibilityGroup(true)
          }
          if (option.piContextUnverified || option.contextWindow > 0) {
            Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            UiListRow({ label: this.pickerString('v143_ui_model_context'), value: option.piContextUnverified ? $r('app.string.v151_pi_context_unverified') : formatCompactTokens(option.contextWindow) })
          }
        }
      }.width('100%').borderRadius(UI_RADIUS_CARD).border({ width: 1, color: $r('app.color.border') })
      if (this.pickerRowConfigurable(option)) {
        Column() {
          UiCard({ inset: 0 }) {
            UiListRow({ label: 'Harness', detail: agentLabel(this.selectedAgentKind) })
            ForEach(this.pickerCompatibleHarnesses(option), (compatible: ComposerModelOption) => {
              Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
              UiListRow({ label: '切换到 ' + agentLabel(compatible.pickerHarness as NewAgentKind), showChevron: true,
                onRowClick: () => { void this.pickOtherHarnessModel(compatible); } })
            }, (compatible: ComposerModelOption) => compatible.pickerHarness)
            Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            UiListRow({ label: '推理强度', value: this.modelEffortLabel(option, this.modelEffortForRow(option)), showChevron: option.efforts.length > 0,
              rowEnabled: option.efforts.length > 0,
              onRowClick: () => { this.modelEffortPickerKey = this.modelEffortPickerKey ? '' : this.modelOptionKey(option); } })
            if (this.modelEffortPickerKey === this.modelOptionKey(option)) {
              ForEach(orderEffortsForDisplay(option.efforts), (level: string) => {
                UiListRow({ label: this.modelEffortLabel(option, level),
                  onRowClick: () => { this.selectModelRowEffort(option, level); this.modelEffortPickerKey = ''; } })
                  .accessibilitySelected(level === this.modelEffortForRow(option))
              }, (level: string) => level)
            }
            if (option.supportsFastMode) {
              Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.bolt')).fontSize(20).fontColor([$r('app.color.text_secondary')])
                Text('快速模式').layoutWeight(1).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary'))
                Toggle({ type: ToggleType.Switch, isOn: this.modelFastForRow(option) })
                  .accessibilityText('快速模式').onChange((enabled: boolean) => this.setModelRowFast(option, enabled))
              }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: 16, right: 16, top: 4, bottom: 4 })
            }
          }
        }.width('100%').borderRadius(UI_RADIUS_CARD).border({ width: 1, color: $r('app.color.border') })
        Column() {
          UiCard({ inset: 0 }) {
            UiListRow({ label: '使用推荐设定',
              detail: '恢复推荐会重设 Harness、推理强度和 Fast，已有收藏保持不变。',
              onRowClick: () => { void this.pickOtherHarnessModel(pickerRecommendedOption(option, this.pickerCompatibleHarnesses(option))); } })
          }
        }.width('100%').borderRadius(UI_RADIUS_CARD).border({ width: 1, color: $r('app.color.border') })
        UiListGroup({ heading: '目前设定' }) {
          Row() {
            SymbolGlyph($r('sys.symbol.star')).fontSize(20).fontColor([$r('app.color.text_secondary')])
            UiListRow({
              label: this.pickerRowFavorite(option) ? '取消收藏此设定' : '收藏此设定',
              detail: option.pickerConfigurationId
                ? agentLabel(option.pickerHarness as NewAgentKind) + ' · ' + this.modelEffortLabel(option, option.pickerEffort) + (option.pickerFast ? ' · Fast' : '')
                : agentLabel(this.selectedAgentKind) + ' · ' + this.modelEffortLabel(option, this.modelEffortForRow(option)) + (this.modelFastForRow(option) ? ' · Fast' : ''),
              rowEnabled: this.pickerFavoritesReady && !this.pickerFavoritesBusy && !!option.providerId,
              onRowClick: () => { void this.togglePickerFavorite(option); }
            }).layoutWeight(1)
          }.width('100%').padding({ left: 16 })
          Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
          Text('储存这组参数，方便下次从收藏清单直接使用。')
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).padding(16)
        }
      }
    }.width('100%').padding(12).alignItems(HorizontalAlign.Start)
  }

  @Builder
  modelDetailsSheetContent() {
    if (this.pickerDetails !== null) this.pickerDetailsView(this.pickerDetails)
  }

  @Builder
  modelContextView(inlineDetails: boolean = true, scroll?: PaneSheetScrollConnection) {
    Column() {
      Column() {
        if (!inlineDetails || this.pickerDetails === null) {
          this.pickerSourceHeader()
        } else {
          UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: harmonyV12String(this.getUIContext().getHostContext(), 'v138_models'),
            onAction: () => { this.pickerDetails = null; } })
            .alignSelf(ItemAlign.Start)
        }
      }.width('100%')
      Scroll(this.modelPickerScroller) {
        Column() {
          if (inlineDetails && this.pickerDetails !== null) {
            this.pickerDetailsView(this.pickerDetails)
          } else {
          if (this.pickerAllProviders) { this.pickerPluginSections() }
          if (this.pickerAllProviders && sourceShowsRoutes(this.pickerEffectiveSource())
            && hasPickerRoutes(this.routingSnapshot, this.pickerModelSearch)) {
          Column() {
          ModelRoutingPanel({
            snapshot: searchedRoutes(this.routingSnapshot, this.pickerModelSearch),
            quotaHints: modelRouteQuotaHints(this.routingSnapshot.catalog, this.selectedDeviceId, this.modelQuotaValues, modelQuotaCopy(this.getUIContext().getHostContext())),
            labels: modelRoutingLabels(this.getUIContext().getHostContext()),
            activeId: this.selectedDraftRouteId(),
            busy: this.creating,
            editDraftEffort: true,
            draftEffort: this.routeTaskEffort,
            followRouteLabel: harmonyV12String(this.getUIContext().getHostContext(), 'v142_follow_route'),
            effortLabel: (effort: string): string => effortLevelLabel(effort, effort),
            onDraftEffort: (effort: string): void => {
              const row = this.selectedDraftRoute();
              if (row !== undefined) this.routeTaskEffort = effort ? routeEffortOverride(row, effort) : '';
            },
            onSelect: (id: string): void => {
              this.recoveredPluginDraft = null;
              this.pickerPluginProvider = '';
              if (this.selectedRouteId !== id) this.routeTaskEffort = '';
              this.selectedRouteId = id;
              this.selectedRouteDevice = this.selectedDeviceId;
              const expanded = this.routingSnapshot.catalog?.expandedRoutes.find((row: ModelRouteRow): boolean => row.id === id);
              if (expanded && !this.selectedDraftRoute()) {
                const candidate = expanded.candidates[0];
                this.selectedAgentKind = candidate.agentKind === 'cc' ? 'claude-code' : candidate.agentKind as NewAgentKind;
                this.model = candidate.model;
                this.providerId = candidate.providerId;
                this.agentDeviceId = candidate.agentDeviceId;
                this.runtimeModelTouchedGeneration = this.runtimeLoadGeneration;
              }
              if (this.composerModelPopupOpen) this.dismissComposerControlPopup('model');
              else this.returnToComposerAfterModelSheet();
            },
            onOrdinary: (): void => { this.selectedRouteId = ''; this.selectedRouteDevice = ''; },
            onRefresh: (): void => { void this.loadRouting(true); },
          })
          }.width('calc(100% - 24vp)').attributeModifier(new GlassCardStyle(this.glassColorMode))
          }
          if (this.pickerGroups().length === 0 && !this.filteredPickerPluginRows().length
              && !(this.pickerAllProviders && sourceShowsRoutes(this.pickerEffectiveSource())
                && hasPickerRoutes(this.routingSnapshot, this.pickerModelSearch))) {
            Text(this.modelChoicesLoading() ? this.taskCopy('v160_task_models_loading')
              : this.pickerModelSearch.trim() ? this.taskCopy('v160_task_no_match') : this.taskCopy('v160_task_no_list'))
              .fontSize(uiFontSize(14))
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 28, bottom: 28 })
          } else {
            ForEach(this.pickerGroups(), (group: ComposerModelGroup) => {
              this.modelProviderGroup(group)
            }, (group: ComposerModelGroup) => group.key + ':' + this.pickerModelSearch)
          }
          }
        }
        .width('100%')
        .padding({ top: 2, bottom: 24 })
        .onAreaChange(() => scroll?.measure())
      }
      .width('100%')
      .attributeModifier(paneSheetScroll(scroll, this.modelPickerScroller))
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.None)
      .scrollBar(BarState.Auto)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) this.modelPickerUserMoved = true;
      })
      .align(Alignment.Top)
      .onAreaChange((_old: Area, next: Area) => {
        this.modelPickerTop = Number(next.globalPosition.y);
        this.modelPickerHeight = Number(next.height);
        if (this.selectedModelArea !== null) this.positionSelectedModel(this.selectedModelArea);
      })
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  contextSheet() {
    Column() {
      Row() {
        if (this.contextSheetPage !== 'main') {
          Button() {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(uiFontSize(20))
              .fontColor([$r('app.color.text_primary')])
          }
          .width(36)
          .height(36)
          .padding(0)
          .borderRadius(18)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            if (this.contextSheetPage === 'model') {
              this.returnToComposerAfterModelSheet();
            } else {
              this.contextSheetOpen = false;
            }
          })
        } else {
          Row().width(36).height(36)
        }
        Text(this.contextSheetPage === 'workspace'
          ? '选择工作目录'
          : this.contextSheetPage === 'permission'
          ? '权限模式'
          : this.contextSheetPage === 'model'
            ? '模型'
            : '上下文')
          .fontSize(uiFontSize(17))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
        Row().width(36).height(36)
      }
      .width('100%')
      .height(44)
      .padding({ left: 12, right: 12 })

      Divider()
        .strokeWidth(0.5)
        .color($r('app.color.border'))

      if (this.contextSheetPage === 'workspace') {
        this.browsePanel()
      } else if (this.contextSheetPage === 'permission') {
        this.permissionContextView()
      } else if (this.contextSheetPage === 'model') {
        this.modelContextView()
      } else {
        this.contextMainView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_card'))
    .customProperty(UI_GLASS_SCOPE, true)
  }

  @Builder
  composer() {
    Column({ space: 6 }) {
      Column({ space: 6 }) {
        if (this.error.length > 0 || this.modelChoicesEmpty()) {
          Text(this.error || harmonyV12String(this.getUIContext().getHostContext(), 'v132_model_required'))
            .fontSize(12)
            .fontColor($r('app.color.danger'))
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: CHAT_COMPOSER_MAX_WIDTH })
            .padding({ left: UI_SPACE_GROUP, right: UI_SPACE_GROUP })
        }
        if (this.incomingBlocked && !this.incomingBusy && !this.creating) {
          Button(harmonyV12String(this.getUIContext().getHostContext(), 'incoming_share_resume'))
            .height(44).fontSize(uiFontSize(12)).fontColor($r('app.color.text_primary'))
            .backgroundColor(Color.Transparent).borderRadius(UI_RADIUS_CONTROL)
            .onClick((): void => { if (!this.incomingRestored) void this.restoreNewSessionDraft(); else void this.consumeIncomingDraft(); })
        }
        if (this.runtimeDefaultsSettled && !this.runtimeCatalogReady && !this.runtimeToolbarLoadActive
          && !this.creating && this.canCreateOnDevice(this.selectedDeviceId)) {
          Button(harmonyV12String(this.getUIContext().getHostContext(), 'v132_defaults_retry'))
            .type(ButtonType.Normal)
            .constraintSize({ minHeight: 44 })
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_primary'))
            .backgroundColor(Color.Transparent)
            .borderRadius(UI_RADIUS_CONTROL)
            .clickEffect(UI_LIST_CLICK_EFFECT)
            .onClick(() => {
              this.error = '';
              void this.loadRuntimeDefaults(this.selectedDeviceId, this.selectedAgentKind);
            })
        }
      }.width('100%')
        .onAreaChange((_old: Area, area: Area) => { this.composerStatusExtent = Number(area.height); })
      ConversationComposer({
        inputGeneration: this.inputGeneration,
        acceptsInput: (generation: number): boolean => this.inputSession.accepts(generation),
        voiceAvailable: voiceInputVisible(AppServices.instance.auth.isLoggedIn, this.voiceInputEnabled),
        voiceEndCueAllowed: this.voiceEndCueAllowed,
        voicePhase: this.voicePhase,
        voiceElapsedMs: this.voiceElapsedMs,
        voicePermissionDenied: this.voicePermissionDenied,
        canRetryVoice: this.canRetryVoice,
        canUndoVoice: this.canUndoVoice,
        onRetryVoice: (): void => { this.voiceRun.retryFailed(); },
        onUndoVoice: (): void => { this.voiceRun.undoRefinement(); },
        onVoiceStart: () => this.startComposerVoice(),
        onVoiceStop: (send?: boolean) => this.voiceRun.stop(send),
        onInterruptVoice: (preserve?: boolean) => this.cancelPageVoice(preserve),
        voicePreview: this.voicePreview,
        pickerWindowHeight: this.composerPickerViewport + this.paneKeyboardInset,
        editorViewportHeight: Math.max(0, this.composerPickerViewport - this.composerHeaderExtent
          - this.composerWorktreeExtent - this.composerStatusExtent - 6 - UI_SPACE_TIGHT - UI_SPACE_INLINE),
        maxContentWidth: CHAT_COMPOSER_MAX_WIDTH,
        input: this.input,
        focused: this.composerFocused,
        surfaceExpanded: this.composerSurfaceVisible,
        images: this.composerImages,
        files: this.composerFiles,
        pickingImages: this.pickingImages,
        pickingFiles: this.pickingFiles,
        sending: this.creating,
        streaming: false,
        hasContent: this.hasComposerContent(),
        canSend: this.canSend(this.voicePreview !== undefined),
        composerEnabled: !this.creating && !this.incomingBusy,
        contextBusy: this.creating || this.incomingBusy,
        toolbarReady: this.composerToolbarReady,
        hasPermissionOptions: this.permissionOptions.length > 0 || this.catalogExpired,
        hasAgentOptions: NEW_AGENT_OPTIONS.length > 1,
        hasModelOptions: this.canOpenModelPicker(),
        permissionMode: this.permissionMode,
        permissionLabel: this.currentPermissionModeLabel(),
        planModeEnabled: this.planModeEnabled,
        agentLabel: this.hasPluginTarget() ? (this.selectedPickerPlugin()?.name ?? this.pickerPluginProvider) : agentLabel(this.selectedAgentKind),
        modelLabel: this.hasPluginTarget() ? this.pickerPluginModelLabel : this.currentModelLabel(),
        effortLabel: this.currentEffortLabel(),
        showAddButton: true,
        showStreamingStatus: false,
        floatingGlass: true,
        floatingBottomInset: this.paneComposerBottomInset,
        inputId: 'new-session-composer-input',
        onSelectionChange: (start: number, end: number): void => {
          this.voiceStartText = this.input;
          this.voiceSelectionStart = start;
          this.voiceSelectionEnd = end;
        },
        onComposingChange: (composing: boolean): void => { this.draftComposing = composing; },
        onInputChange: (value: string): void => {
          this.applyNewSessionInput(value);
          this.syncedDraft?.resume();
          this.error = '';
        },
        onFocusChange: (focused: boolean): void => {
          this.handleComposerFocusChange(focused);
          if (!focused) this.syncedDraft?.resume();
        },
        onAdd: (): void => this.openContextSheet(),
        onPermission: (): void => this.openComposerControlPopup('permission'),
        onAgent: (): void => this.openComposerControlPopup('agent'),
        onModel: (): void => this.openComposerControlPopup('model'),
        onPlanToggle: (): void => this.togglePlanMode(),
        onExpand: (): void => this.expandComposerForEditing(),
        onSend: (): void => this.submitComposer(),
        onAnnotateImage: (draftId: string, path: string): boolean => this.replaceMarkedImage(draftId, path),
        onPreviewImage: (image: ComposerImage): void => {
          if (image.status === 'ready' && image.uri.length > 0) {
            this.previewImageUrl = composerImageSource(image.uri);
          }
        },
        onRemoveImage: (localId: string): void => this.removeComposerImage(localId),
        onRetryImage: (localId: string): void => this.retryComposerImage(localId),
        onRemoveFile: (localId: string): void => this.removeComposerFile(localId),
        onRetryFile: (localId: string): void => this.retryComposerFile(localId),
      })
    }
    .width('100%')
    .padding({ top: UI_SPACE_TIGHT, bottom: 0 })
  }
}

/** 独立新建路由入口；宽屏双栏直接使用上面的可嵌入草稿组件。 */
@Entry
@Component
struct NewSessionPage {
  pageTransition() {
    stackPageTransition((router.getParams() as Record<string, Object>)?.['replacing'] !== true)
  }

  @State keyboardHeight: number = 0;
  @State private voicePageVisible: boolean = true;

  onPageShow(): void { this.voicePageVisible = true; }
  onPageHide(): void { this.voicePageVisible = false; }
  private pageActive: boolean = false;
  private workspaceEditRevision: number = 0;
  private runtimeCatalogReady: boolean = false;
  private runtimeCatalogScope: string = '';
  private workspaceRestoreGeneration: number = 0;
  private keyboardAvoidance: ManualKeyboardAvoidance = new ManualKeyboardAvoidance();
  private keyboardWindow: window.Window | null = null;
  private keyboardHeightListening: boolean = false;
  private keyboardHeightListener: (height: number) => void = (height: number): void => {
    this.keyboardHeight = Math.max(0, this.getUIContext().px2vp(height));
  };

  aboutToAppear(): void {
    this.pageActive = true;
    this.keyboardHeight = 0;
    this.keyboardAvoidance.hold(this.getUIContext());
    void this.observeKeyboardHeight();
  }

  aboutToDisappear(): void {
    this.pageActive = false;
    this.stopKeyboardHeightObservation();
    this.keyboardHeight = 0;
    this.keyboardAvoidance.release(this.getUIContext());
  }

  private async observeKeyboardHeight(): Promise<void> {
    if (this.keyboardHeightListening) return;
    const hostContext = this.getUIContext().getHostContext();
    if (hostContext === undefined) return;
    try {
      const hostWindow = await window.getLastWindow(hostContext);
      if (!this.pageActive || this.keyboardHeightListening) return;
      this.keyboardWindow = hostWindow;
      hostWindow.on('keyboardHeightChange', this.keyboardHeightListener);
      this.keyboardHeightListening = true;
    } catch (_err) {
      if (this.pageActive) this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
    }
  }

  private stopKeyboardHeightObservation(): void {
    if (!this.keyboardHeightListening || this.keyboardWindow === null) return;
    try {
      this.keyboardWindow.off('keyboardHeightChange', this.keyboardHeightListener);
    } catch (_err) {
      // 页面退出时窗口可能已经回收。
    }
    this.keyboardWindow = null;
    this.keyboardHeightListening = false;
  }

  private composerHost: DraftComposerHost = new DraftComposerHost();

  onBackPress(): boolean {
    return this.composerHost.back?.() ?? false;
  }

  build() {
    Column() {
      NewSessionPageContent({
        voicePageVisible: this.voicePageVisible,
        paneKeyboardInset: this.keyboardHeight,
        composerHost: this.composerHost,
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
  }
}
