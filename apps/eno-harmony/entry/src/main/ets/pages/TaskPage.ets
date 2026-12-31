import { QuestionReadingSection } from '../core/messages/HistoryViewAdapter';
import { ModelRouteNotice } from '../components/task/ModelRouteNotice';
import { loadTextAttachmentPreview, readTextAttachmentPreview, TextAttachmentPreview } from '../core/files/TextAttachmentPreview';
import { TEXT_PREVIEW_BINARY } from '../core/files/TextPreviewFile';
import { TextPreviewPages } from '../core/files/TextPreviewPages';
import { PagedTextDocument } from '../components/common/PagedTextDocument';
import { ManualKeyboardAvoidance } from '../components/common/ManualKeyboardAvoidance';
import { DraftFileSource } from '../components/common/ComposerDraftFilePreview';
import { FileMediaPlayer } from '../components/common/FileMediaPlayer';
import { attachmentPreviewKind } from '../core/chat/groupCards';
import { ConversationScaffold } from '../components/ConversationScaffold';
import { ConversationContextSheet, conversationContextSheetOptions } from '../components/ConversationContextSheet';
import { ConversationHeaderSurface, ConversationHeaderButton } from '../components/ConversationNavigation';
import { ComposerAttachmentActions } from '../components/ComposerAttachmentActions';
import { TaskCenteredHeader } from './TaskCenteredHeader';
import { DrawerGesture } from '../components/common/TaskDrawer';
import { ComposerInputSession } from '../core/messages/ComposerInputSession';
import { TaskTag } from '../core/tasks/homeActions';
import { tagCatalog, runTags } from '../core/tasks/TaskTagStore';
import { UI_ICON_SIZE_COMPACT, UI_SPACE_TIGHT, UI_SPACE_INLINE, UI_SPACE_GROUP, UI_SPACE_PAGE } from '../components/UiKit';
import { PARTNER_PANEL_ROWS, PartnerPanelRow, homeTeammateKey } from './TaskListPresentation';
import { WallpaperLayer } from '../components/WallpaperLayer';
import { WallpaperStore, wallpaperKey } from '../core/settings/WallpaperStore';
import { CloudHomeControl, HomeTargets } from '../components/companions/CloudHome';
import { ChatActor } from '../core/chat/ChatModels';
import { SessionPrLinks } from '../components/SessionPrLinks';
import { TaskArchiveUndoNotice } from '../components/TaskArchiveUndoNotice';
import { enterArchiveTask, taskArchiveMachine, taskArchiveKey } from '../core/tasks/TaskAutoArchive';
import { lastUserAuthoredClientId } from '../core/tasks/prTasks';
import { searchedPluginModels } from '../core/plugin-engines/PluginEngines';
import { readTaskDetail } from '../core/tasks/TaskDetails';
import { ownBubble, bubbleColors } from '../core/settings/UserBubble';
import { BubbleColors } from '../core/settings/display';
import { OrcaTeamSheet } from '../components/task/OrcaTeamSheet';
import { orcaListedMember, orcaMemberNames, orcaTeamMembers, orcaWorkerStatusKey } from '../core/tasks/OrcaTeam';
import { VoiceCallEntry, VoiceCallHistoryCard } from '../components/VoiceCallPanel';
import { VoiceTarget, VoiceState, VoiceRecord } from '../core/voice-call/VoiceCallController';
import { TaskTagDots, TaskTagShortcuts } from '../components/TaskTagsPanel';
import { operationHaptic } from '../components/common/OperationHaptics';
import { CodexResetPanel } from '../components/CodexResetPanel';
import { canControlCodexReset } from '../core/usage/CodexResetStore';
import { SessionExtraDirs } from '../components/task/SessionExtraDirs';
import { WorktreeRestoreBanner } from '../components/task/WorktreeRestoreBanner';
import { ComposerRecentPhotos } from '../components/ComposerRecentPhotos';
import { composerImageSource, discardComposerImage } from '../core/attachments/ComposerImageFiles';
import { buildMobileSessionDeepLink, buildMobileSessionMessageDeepLink } from '../core/messages/portable/sessionReferences';
import { resultCards, ResultCard, turnPrice } from '../core/tasks/portable/details';
import { TaskUsageDetails } from '../components/task/TaskUsageDetails';
import { CompanionTaskResultCard } from '../components/task/CompanionTaskResultCard';
import { searchedRoutes, hasPickerRoutes } from '../core/model-routing/ModelPickerSearch';
import { PluginResultCard } from '../components/PluginResultCard';
import { PluginViewCard } from '../components/PluginViewCard';
import { SafetyRetry, isProviderSafetyRefusalError } from '../core/messages/portable/safety';
import { attachCompanionReplyQuotes } from '../core/messages/CompanionReplyQuote';
import { invokeErrorCode } from '../core/device-link/InvokeError';
import { selectSessionAntigravityQuota } from '../core/plugin-engines/PluginQuotaSelection';
import { orderEffortsForDisplay } from '../core/ComposerCatalog';
import { MakerMemoryEntrySheet } from '../components/task/MakerMemoryEntrySheet';
import { MemoryReceiptsFooter } from '../components/task/MemoryReceiptsFooter';
import { MemoryEntryTarget, MemoryReceipt, canOpenMemoryReceipt, visibleMemoryReceipts } from '../core/messages/MakerMemoryEntry';
import { OrcaDispatchTarget, ORCA_DISPATCH_NAME_LIMIT, resolveOrcaDispatchTargets,
  truncateOrcaDispatchName } from '../core/messages/OrcaDispatchPresentation';
import { DraftAttachment, DraftComposerPorts, DraftSyncBinding, validDraftKey } from '../core/messages/ComposerDraftSync';
import { draftAttachments, fileDraftId, imageDraftId, markedImageIndex, mergeDraftTray } from '../core/attachments/ComposerDraftTray';
import { GlassListDivider, glassListDividerColor } from '../components/common/GlassListDivider';
import { CHAT_SINGLE_PANE_MAX_WIDTH, CHAT_SPLIT_STREAM_MAX_WIDTH, CONVERSATION_LIST_TOP_INSET, CONVERSATION_NAVIGATION_BLUR_END, CONVERSATION_NAVIGATION_PANEL_BLUR_END,
  FLOATING_GLASS_LEVEL, SHEET_GLASS_LEVEL, SURFACE_LIST_DIVIDER_END, SURFACE_LIST_DIVIDER_START, SURFACE_LIST_DIVIDER_WIDTH } from '../components/common/UiSurfaceTokens';
import { UiSingleLineInput } from '../components/common/UiSingleLineInput';
import { RenderItemDataSource, findPresentationMessage, resolvePresentationMessage } from './TaskMessageList';
import { UI_GLASS_SCOPE } from '../components/common/UiGlassScope';
import { glassTint, GlassCardStyle, LocalControl, surfaceSelectionFill } from '../components/common/UiSurfaceModifiers';
import { orcaCatalogModelName, orcaWorkerHostModelOptions } from '../core/tasks/OrcaWorkerFormPresentation';
import { canUseSideChats, sideChatErrorKey, sideChatVisibleMessages, mergeVisibleSideChats, truncateSideChatQuote } from '../core/tasks/SideChatStore';
import { closeSideChat, SideChatCloseOptions } from '../core/tasks/SideChatClose';
import { taskAllowsFork, forkFailureKey } from '../core/tasks/TaskFork';
import { DEFAULT_READING_SIZE, FRIENDLY_STATUS_KEY, QUESTION_FILTER_MINE_KEY, READING_SIZE_KEY, readingFont, readingMultiplier,
  readingStatusColor } from '../core/settings/ReadingAppearance';
import { SubagentConversationPanel } from '../components/SubagentConversationPanel';
import { modelRouteQuotaHints, readModelRouteQuotas } from '../core/model-routing/ModelRouteQuota';
import {
  recentTaskReadingPositions, TaskReadingPosition, TaskReadingTail, taskReadingTail, taskReadingTailAdvanced,
} from './TaskReadingPosition';
import { CatalogDisplayLease, CatalogReadTime, CatalogRefreshGate, catalogAccessDenied } from '../core/tasks/CatalogDisplayLease';
import { routedAcpEngine, routedAcpExecutionDevice } from '../core/model-routing/ModelRoutingCreation';
import { statusBarForeground } from '../core/SystemBarAppearance';
import { UI_COLOR_MODE_STORAGE_KEY } from '../components/UiKit';
import { NativeVoiceFeedback } from '../components/NativeVoiceFeedback';
import {
  VOICE_END_CUE_KEY, VOICE_INPUT_ENABLED_KEY, VOICE_SETTING_DEFAULT, voiceInputVisible,
} from '../core/voice/VoiceInputPreferences';
import { VoiceFailure, VoicePhase, VoiceSnapshot } from '../core/voice/VoiceContract';
import { getVoiceInputService } from '../core/voice/VoiceInputService';
import { VoiceMicrophonePermission } from '../core/voice/VoiceCapture';
import { DictationMicrophone, followVoiceCaret } from '../components/DictationMicrophone';
import { VoiceFeedbackTiming } from '../components/VoiceFeedbackTiming';
import { VoiceDraftPreview, VoiceDraftRange, VoiceLiveDraft, VoicePageRun, VoiceRecoveryCallbacks, toggleVoiceRecording, voiceIsRecording, voiceIsProcessing } from '../core/voice/VoicePageRun';
import { createVoiceLearningTracker, loadVoiceContext, recordVoiceHistory, replaceVoiceHistory } from '../core/voice/VoiceDictionaryContext';
import { VoiceDictionaryLearningTracker, VoiceLearningInsertion } from '../core/voice/VoiceDictionaryLearning';
import { i18n } from '@kit.LocalizationKit';
import { UI_FONT_CHAT_BODY, UI_CHAT_BODY_LINE_FP, UI_CHAT_BODY_LINE_HEIGHT, UI_CHAT_PARAGRAPH_GAP } from '../components/UiKit';
import { PermissionEvidence, permissionEvidence, modelGroupText, versionNotice, windowNotice, toolLoopText, outboxFailureText } from '../core/messages/portable/taskPresentation';
import { PermissionRequestCard } from '../components/PermissionRequestCard';
import { PaneSheetScrollConnection, paneSheetList, paneSheetScroll } from '../components/common/PaneSheetScroll';
import { paneSheetNodeId, UiPaneSheet } from '../components/common/UiPaneSheet';
import { ComposerAttachmentDraft } from '../core/attachments/ComposerAttachmentDraftStore';
import { builtinEngineMark } from '../components/BuiltinEngineMark';
import { UiInlineError } from '../components/common/UiStatus';
import { UI_FONT_ACTION_SMALL, UI_FONT_BODY, UI_MOTION_BASE, getSystemFontSizeScale, CHAT_COMPOSER_MAX_WIDTH } from '../components/UiKit';
import { PluginPublishCard } from '../components/task/PluginPublishCard';
import { UiCard, UiListGroup, UiListRow } from '../components/common/UiList';
import { UI_FONT_LIST_TITLE, UI_FONT_SECONDARY, UI_RADIUS_CARD } from '../components/UiKit';
import { UiActionButton, UiActionKind, UiIconButton } from '../components/common/UiActions';
import { uiAccessibleString } from '../components/common/UiAccessibility';
import { UI_FONT_TITLE_S, UI_FONT_CAPTION, UI_FONT_CAPTION_SMALL, UI_TOUCH_TARGET_MIN } from '../components/UiKit';
import { ModelPickerListRow } from '../components/ModelPickerListRow';
import { PluginPickerPeer } from '../core/plugin-engines/PluginEngineStore';
import { pickerEngines } from '../core/plugin-engines/HostPluginPicker';
import { PluginEngine, PluginEngineModel, pluginChoiceKey, pluginPickerModels } from '../core/plugin-engines/PluginEngines';
import { pickerVisibleGroups, pickerFavorites, modelFavoriteMutation, recommendedPickerEffort, pickerRecommendedOption } from '../core/ComposerCatalog';
import { SPLIT_HANDLE_THRESHOLD_VP } from '../components/common/SplitHandleInteraction';
import { SPLIT_HANDLE_HIT_WIDTH, UiSplitHandle } from '../components/common/SplitHandle';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { fileIo } from '@kit.CoreFileKit';
import { WorkdirEntry, WorkdirRequest, workdirEntries, workdirName, workdirParent, workdirRelative } from '../core/files/WorkdirFiles';
import { WorkdirBrowser } from './files/WorkdirBrowser';
import { IncomingComposerIdleGate } from '../core/incoming-share/IncomingComposerIdleGate';
import { HomeModulePanel, HomeModuleRequest } from '../components/HomeModulePanel';
import { IncomingComposerDelivery, IncomingComposerFile, incomingComposerReceipts } from '../core/incoming-share/IncomingComposerDraftBridge';
import { IncomingShareDestination } from '../core/incoming-share/IncomingShareStore';
import { IncomingComposerPagePort } from '../core/IncomingComposerPagePort';
import { composerDocumentToStorage } from '../core/messages/ComposerDocument';
import { PromptRecommendationPanel } from '../components/PromptRecommendationPanel';
import { PromptRecommendationInput } from '../core/messages/PromptRecommendation';
import { RelayRoute } from '../core/device-link/RelayRoute';
import { TeammateAvatar } from '../components/TeammateAvatar';
import { knownDeviceName } from '../core/tasks/DeviceDisplayName';
import { CompanionTopic } from '../core/tasks/CompanionTopic';
import { TeammateRosterEntry } from '../core/tasks/TeammateRoster';
import { TeammateSettingsPanel } from '../components/TeammateSettingsPanel';
import { OrcaWorker } from '../core/tasks/OrcaCollaboration';
import { OrcaWorkerDraft, OrcaWorkerEntry, OrcaWorkerModelChoice, orcaWorkerEntry } from '../core/tasks/OrcaWorkerCreation';
import { workerSheetTarget } from '../core/tasks/WorkerSheetLayout';
import { WorkerCreateSheet } from '../components/task/WorkerCreateSheet';
import { QuestionNavigatorSheet } from '../components/task/QuestionNavigatorSheet';
import { QuestionEntry, currentQuestionClientId, deriveQuestionEntries, filterQuestionEntries,
  mergeQuestionIndex, QUESTION_NEWER_AUTO_LIMIT, QUESTION_SCROLL_STILL_MS, QuestionIndexPage, questionReadingNearEnd,
  readQuestionIndexPage, questionSourcesMixed } from '../core/messages/QuestionNavigation';
import { PlanStepLight } from '../components/task/PlanStepLight';
import { USER_IMAGE_TILE_GAP, UserImageNaturalSize, UserImageTileGeometry, resolveUserImageTileGeometry,
  userImageTileHeight } from '../core/messages/UserImageStrip';
import { BackgroundTasksPanel } from '../components/task/BackgroundTasksPanel';
import { BackgroundTaskLists, backgroundTaskSnapshots, hasRunningBackgroundTasks, listSessionBackgroundTasks } from '../core/messages/SessionBackgroundTasks';
import { TaskAuxPaneState, defaultTaskPanel, panelExtraLabel, lastTaskPanels, rememberTaskPanel, confirmComposerExit } from './TaskAuxPaneState';
import { ORCA_DETAIL_MIN_WIDTH, isWideSingleTaskPane, orcaLeadPaneWidth } from './TaskSplitLayout';
import { providerCatalogUnavailable } from '../core/ComposerCatalog';
/**
 * 任务详情页：按渲染模型展示消息流 + Composer。
 *
 * 消息流由 MessageRender.buildRenderItems 构建（tool 配对 / thinking /
 * todo 卡 / 系统消息），正文走 MarkdownParser 渲染为 ArkUI 原生组件。
 * - thinking 默认折叠，点击展开；
 * - tool_group 默认展开，点击折叠；
 * - 消息动作（复制/Fork/Rewind）在切片 2.3 接入。
 *
 * 视觉与运行时选项解析复用 components/UiKit 与 core/ComposerCatalog，
 * 图片附件流转复用 core/attachments/ComposerImageQueue。
 */

import { KeyboardAvoidMode, LengthMetrics, router, window } from '@kit.ArkUI';
import { LevelMode } from '@kit.ArkUI';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { TaskMoveDivider } from '../components/task/TaskMoveDivider';
import { ModelSourceRail } from '../components/model-picker/ModelSourceRail';
import { GlassCard } from '../components/common/GlassCard';
import { ModelProviderGroupHeading } from '../components/model-picker/ModelProviderGroupHeading';
import { pickerComputerSources, pickerPillPresentation, pickerSourceKey } from '../core/model-routing/ModelPickerPresentation';
import { ComposerPillChoice, RememberedRowSpeed, composerPillChoices, modelRowEffortConfigurable, modelRowMemoryAgent,
  modelRowOffersSpeed, pillSpeedFromRow, rememberedRowEffort, rememberedRowSpeed,
  rowSpeedFromPill } from '../core/model-routing/ComposerPillChoices';
import {
  MODEL_SOURCE_ALL, ModelSourceRailLabels, ModelSourceTile, filterGroupsBySource, filterPluginsBySource,
  addReceivedShareTiles, modelSourceTiles, pluginSourceKey, sourceShowsRoutes,
} from '../core/model-routing/ModelSourceRail';
import { ModelQuotaPresentation } from '../core/messages/ModelQuotaPool';
import { ModelQuotaBar } from '../components/model-picker/ModelQuotaBar';
import { WorkRhythmBar, WorkRhythmOverview } from '../components/task/WorkRhythmBar';
import { WorkRhythmPresentation, projectWorkRhythm } from '../core/messages/WorkRhythmPresentation';
import { WorkRhythmCountView, encodeWorkRhythm, workRhythmCountViews } from '../core/messages/WorkRhythmEncoding';
import { UI_SHEET_NESTED_SCROLL, UI_SHEET_SELF_SCROLL, uiMenuOptions, uiOverlayTrace, uiOverlayBuildId, uiConfirm, uiConfirmCopy, uiToast, UiSheetActionRow } from '../components/common/UiOverlay';
import {
  BlurStrategy,
  HdsNavigation,
  HdsNavigationTitleMode,
  ScrollEffectType,
  hdsMaterial,
} from '@kit.UIDesignKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { accessibility } from '@kit.AccessibilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { PickerController, DataType } from '@kit.MediaLibraryKit';
import { AppServices } from '../core/AppServices';
import { AppConfig } from '../AppConfig';
import { remoteModelPreferenceKey } from '../core/tasks/RemoteModelPreferenceStore';
import {
  initialTaskPaneMessage, residentPaneAllowsPositioning, taskComposerInputId,
} from '../core/tasks/ResidentTaskPanes';
import { PluginEngineMark } from '../components/PluginEngineMark';
import { isTransientRemoteError } from '../core/tasks/homeActions';
import { isPluginEngineSession, pluginEngineKey } from '../core/plugin-engines/PluginEngines';
import { AccountUsageSummary, AccountUsageWindow, projectAccountUsage } from '../core/messages/AccountUsage';
import {
  modelQuotaCopy, ModelPickerQuota, modelQuotaKey, modelQuotaLine, presentModelQuota, projectModelQuota, readModelPickerQuotas,
} from '../core/messages/ModelPickerQuota';
import { historyWorkSummary, projectHistoryWorkPresentation, HistoryWorkPresentation } from '../core/messages/HistoryWorkPresentation';
import { formatHistoryWorkLine } from '../core/messages/HistoryLinePresentation';
import { harmonyV12String } from '../core/HarmonyStrings';
import { ModelRoutingContext, ModelRoutingSnapshot, ModelRoutingSession, ModelRoutingTicket } from '../core/model-routing/ModelRoutingStore';
import { ModelRoutingOffer, ModelRoute, buildModelRoutingNote, modelRoutingReason } from '../core/model-routing/ModelRoutingModels';
import { ModelRoutingPanel } from '../components/model-routing/ModelRoutingPanel';
import { modelRoutingLabels } from '../components/ModelRoutingCopy';
import { HarmonyHttp } from '../network/HarmonyHttp';
import { isTextFileReference, splitFileReferenceLocation } from '../core/files/FileReference';
import { exceedsAgentNetFileLimit } from '../core/files/InlineFile';
import { RemoteFileService, generatedFileTarget, shareDeliveredFiles, shareFailureKind } from '../core/files/RemoteFileService';
import { DeliveredFilesCard } from '../components/task/DeliveredFilesCard';
import { DeliveredFile } from '../core/messages/DeliveredFiles';
import { attachmentCategoryForName, composerFileMimeType } from '../core/attachments/AttachmentFileTypes';
import { presignGet } from '../core/attachments/AttachmentUpload';
import {
  RemoteImageRef,
  RemoteMediaFetchResult,
  RemoteSerializedAttachment,
} from '../core/attachments/AttachmentModels';
import { parseAttachmentOssRef } from '../core/attachments/AttachmentOssRef';
import { CreationAttachmentFiles } from '../core/attachments/CreationAttachmentFiles';
import { NewSessionAttachments } from '../core/attachments/NewSessionAttachments';
import { ComposerImageQueue, MAX_COMPOSER_IMAGES } from '../core/attachments/ComposerImageQueue';
import { ComposerFileCandidate, attachmentSizeLabel } from '../core/attachments/ComposerFileCandidate';
import { ComposerFile, ComposerFileQueue } from '../core/attachments/ComposerFileQueue';
import {
  AskUserDraft,
  IssueConfirmDraft,
  PendingInteraction,
  PlanReviewDraft,
} from '../core/interactions/InteractionStore';
import {
  AskOptionPresentation,
  PlanOutlinePresentation,
  PlanReviewEvidencePresentation,
  askAnswerConstraints,
  askAnswerError,
  askAnswerKey,
  askHasRestrictedChoices,
  askOptionPresentations,
  buildPlanReviewEvidence,
  buildPermissionDecision,
  interactionKindLabel,
  pendingInteractionsBlockRemoteComposer,
  permissionCanAlwaysAllow,
  providerShareTrustLabel,
  permissionRequestFingerprint,
  permissionRiskSummary,
  permissionAutoReviewUnavailableNotice,
  permissionSourceDescription,
  permissionDescription,
  sortPendingInteractions,
} from '../core/interactions/InteractionPresentation';
import {
  AskQuestionHistoryItem, AskUserFollowUpEntry, AskUserHistoryCard, RecommendedOptionLabel, parseRecommendedOptionLabel,
  canSupplementSingleAsk, encodeSingleAskAnswer, parseAskAnswerItems, restoreSingleAskSelection, askUserFollowUpClientId,
  buildAskUserFollowUpIndex, formatAsyncQuestionSupplement, presentAskAnswerItem,
} from '../core/interactions/AskUserQuestions';
import { DlError, DlInvokeOptions } from '../core/device-link/DlClient';
import { PresenceSnapshot } from '../core/device-link/DlProtocol';
import { MessageDiagramViewer } from '../components/MessageDiagramViewer';
import { UsageLimitWaitState } from '../core/messages/UsageLimitWait';
import { isRemoteBusyError, isRemoteBusyMessage } from '../core/device-link/RemoteInvokePresentation';
import { GoalModeState } from '../core/goals/GoalModels';
import { GoalStartOptions } from '../core/goals/GoalStore';
import { ComposerImage, ConversationComposer, composerPermissionSymbol, composerPermissionTint } from '../components/ConversationComposer';
import {
  ComposerModelOptionRow,
} from '../components/ComposerModelOptionRow';
import {
  UI_CLICK_EFFECT,
  UI_ICON_CLICK_EFFECT,
  UI_LIST_CLICK_EFFECT,
  UI_CURVE_MOVE,
  UI_MOTION_FAST,
  UI_RADIUS_CONTAINER,
  UI_RADIUS_CONTROL,
  UI_RADIUS_PILL,
  uiAnimateFastState,
  uiAnimateState,
  uiFontSize,
  uiLineHeight,
  uiOverlayTransition,
  uiRevealTransition,
} from '../components/UiKit';
import {
  ComposerChoiceOption,
  ComposerModelGroup,
  ComposerModelOption,
  ModelSelectionHint,
  ProviderListOptions,
  composerModelKey,
  effortLevelLabel,
  groupComposerModelOptions,
  hasProviderCatalog,
  modelWindowSwitchDecision,
  modelProviderKind,
  parseChoiceOptions,
  parseModelOptions,
  parseModelVisibilityOverrides,
  parseProviderModelOptions,
  permissionModeDescription,
  reconcileModelEffort,
  selectedPermissionModeLabel,
} from '../core/ComposerCatalog';
import { TaskReadDwell } from '../core/tasks/TaskReadState';
import { SessionMetaPatch, unwrapInvokeResult } from '../core/tasks/TaskStore';
import { RemoteMessage, RemoteSession, parseSession, readBool, readNum, readObj, readStr, recordOrEmpty, sortMessagesAsc } from '../core/tasks/TaskModels';
import {
  NewSessionCreationTask,
  NewSessionRecoveryPresentation,
  shouldBlockNewSessionRemoteOperation,
} from '../core/tasks/NewSessionCreationStore';
import { PendingInputDeleteIntent, QueueEditLease, SuspendedQueueEdit } from '../core/messages/InputQueueStore';
import {
  handoffTaskSplitRouteSelection,
  cancelTaskSplitRouteSelection,
  TASK_SPLIT_HANDOFF_PARAM,
  TASK_SPLIT_HANDOFF_TTL_MS,
  effectiveTaskSafeWindow,
  isWideTaskLayout,
  TaskSafeWindowSize,
  TaskSplitDetailPresentation,
  nextTaskReadingVisit,
  taskPaneLayout,
} from './TaskSplitLayout';
import { readTaskWindowMetrics } from './TaskWindowMetrics';
import {
  PiSessionTreeNode,
  PiSessionTreeSnapshot,
  parsePiNavigateResult,
  parsePiSessionTree,
} from '../core/tasks/PiSessionTree';
import {
  SessionAgentSwitchIntent, SessionModelPickAction, sessionModelPickAction, cancelPendingSessionModel, pendingRuntimeModelName,
  agentLocationLabel,
  effectiveAgentDeviceId,
  runtimeRouteNeedsRemoteCatalog,
  sessionAgentSwitchIntentApplied,
  sessionSendNeedsModelReselection,
  isRuntimeRouteMutation,
  parseSessionAgentSwitchIntent,
  supportsSessionAgentSwitch,
  supportsAgentRelocation,
  isOrcaAgentSession,
  sendSessionAgentIntent, setPluginSessionModel, usesPluginSetModel, assertAcpSwitchCapabilities,
  usesSessionModelIntent,
  pendingSessionModelLabel,
} from '../core/tasks/SessionAgentSwitch';
import {
  MessageEditRewindOptions,
  MessageEditRollbackHint,
  commitMessageEditRewind,
  isQueuedBatchFollower,
  lastUserMessageClientId,
  mergeMessageEditDraft,
  messageEditErrorKey,
  messageEditRollbackHint,
  queuedBatchHeadClientId,
  rewindBatchCommitOptions,
} from '../core/messages/MessageEdit';
import {
  RemoteAgentCatalog,
  RemoteAgentDevice,
  remoteAgentLocationSupported,
  remoteCatalogNamePending,
  remoteAgentModelOptions,
  resolveAgentLocationPick,
  selectRemoteAgentDevices,
} from '../core/tasks/RemoteAgentCatalogs';
import {
  RenderItem, RenderMessageItem, RenderThinkingItem,
  RenderToolGroupItem, RenderToolItem, RenderToolMediaItem, RenderTodoCardItem, RenderTodoItem,
  RenderWorkGroupItem, RenderTextSegment, RenderAgentTaskItem, RenderSubagentGroupItem, RenderRichPart,
  buildRenderItems, withoutActiveErrorRow, summarizeText, collapsedUserMessageLineLimit, shouldAutoCollapseUserMessage,
  orcaCollabCanExpand, orcaCollabExpansionKey,
  latestTaskPlanWindowResolved,
  todoCardContentSignature, todoCardIndexAtRankFromTail, todoCardRankFromTail,
} from '../core/messages/MessageRender';
import {
  MessageSourceBadge, TaskSourceTarget, formatWorkDuration, messageSourceBadges, messageTaskSource,
  resolveWorkerTaskSource, taskCreationSource,
} from '../core/messages/MessageSourcePresentation';
import { sentSessionMessageChipLabel } from '../core/messages/SentQuotePresentation';
import { parseSessionDeepLink } from '../core/navigation/SessionDeepLink';
import {
  RenderDiffPayload,
  RenderDiffSegment,
  RenderMediaPayload,
} from '../core/messages/MessagePayload';
import {
  MdBlock, InlineToken,
  parseMarkdown, tokenizeInline,
} from '../core/messages/MarkdownParser';
import { RichValue, richAnswerText } from '../core/messages/RichAnswer';
import { ProcessMediaRef } from '../core/messages/ToolProcessMedia';
import {
  MODEL_SPEED_ULTRAFAST, fastModeWireValue, sameFastSpeed, ultrafastRestorable,
} from '../core/tasks/ModelSpeed';
import { MessageContent } from '../components/MessageContent';
import { ThinkingTextToken, tokenizeThinkingText } from '../core/messages/ThinkingTextParser';
import {
  MessageSearchHit,
  MessageSearchPagingPresentation,
  findMessageSearchHits,
  messageSearchPagingPresentation,
  nextMessageSearchIndex,
  reconcileMessageSearchIndex,
} from '../core/messages/MessageSearch';
import {
  PendingQueueBubble,
  QueuedInputItem,
  pendingQueueBubbleRenderKey,
  isExecutionPaused, isQueueEffectivelyPaused, hasBlockingQueueInteractionLock, shouldShowQueuePauseBanner, allHeldCount,
} from '../core/messages/InputQueueStore';
import { shouldApplyComposerDraftRead } from '../core/messages/ComposerDraftStore';
import { HISTORY_PAGE_LIMIT, oldestMessageCursor, QuestionSectionExtension, RewindPreview } from '../core/messages/MessageStore';
import { deriveAgentTaskStatus } from '../core/messages/AgentTaskStore';
import {
  AutoResumePresentation,
  appendAutoResumePendingMessage,
  deriveAutoResumePresentation,
  hasPendingModelRecovery,
} from '../core/messages/AutoResumePresentation';
import {
  SystemCardPresentation,
  SystemCardRow,
  compactBoundaryTitle,
  deriveSystemCardPresentation,
  taskMoveReadOnlyReason,
  formatCompactTokens,
} from '../core/messages/SystemCardPresentation';
import {
  LearnCommandMatch,
  buildLearnStartRequest,
  parseLearnCommand,
} from '../core/messages/LearnCommand';
import {
  CONTINUE_AFTER_APP_EXIT_PROMPT,
  CONTINUE_AFTER_ERROR_PROMPT,
  SessionTailPresentation,
  deriveSessionTailPresentation,
  agentErrorGuidance,
  groupCoolingGuidance,
  errorContent,
  externalErrorProviderName,
  isAgentContextOverflow,
  isContinuationText,
  pluginPoolRetryAtMs,
} from '../core/messages/SessionTailPresentation';
import { TurnStatusBar } from '../components/TurnStatusBar';
import { ImageViewer } from '../components/ImageViewer';
import {
  generationOutputLabel, generationRateLabel,
  generationStatusLabel,
  SessionGenerationStatus,
} from '../core/messages/GenerationStatus';
import {
  canFollowLatest, SendTailFollow,
  firstVisibleMessageRenderIndex,
  taskSplitPresentationFor,
  WorkerPaneIntentChange,
  workerPaneIntentAfterChange,
  flushStableSplitDrafts,
  FOLLOW_LATEST_RETRY_DELAYS,
  INITIAL_HISTORY_AUTOFILL_PAGES,
  isNearHistoryStart,
  messageListBottomIndex,
  latestTurnReplyIndex, replyQuestionIndex, estimatedQuestionLead, longReplyTarget,
  messageListItemPresentationState,
  messageListRenderNodeKey,
  shouldAutoLoadEarlier,
} from './TaskScrollState';
import {
  freezeShareProjection,
  shareSegmentStartIndicesByHeight,
  SHARE_MAX_SEGMENTS,
  ShareProjectionItem,
} from '../core/sharing/ConversationShareProjection';
import {
  ConversationShareService,
  ShareImageFile,
  SharePreparation,
  ShareSegmentRequest,
} from '../core/sharing/ConversationShareService';
import {
  SHARE_STAGE_FAILED,
  SHARE_STAGE_IDLE,
  SHARE_STAGE_PREVIEW,
  SHARE_STAGE_RENDERING,
  shareFlowBusy,
} from '../core/sharing/ShareResourceLifecycle';
import { ShareSelectionStore } from '../core/sharing/ShareSelectionStore';
import {
  ComposerDocument,
  ComposerAtomPresentation,
  ComposerNode,
  SerializedComposerDocument,
  composerDocumentHasContent,
  composerDocumentFromPersistedContent,
  composerDocumentProjectedText,
  composerAtomPresentations,
  emptyComposerDocument,
  mentionNode,
  quoteNode,
  applyRemoteSyncedDraftText,
  reconcileComposerProjectedText,
  removeComposerNode,
  replaceComposerTextRange,
  serializeComposerDocument,
  slashCommandNode,
  textComposerDocument,
  textNode,
} from '../core/messages/ComposerDocument';
import {
  RemoteMediaResolveIntent,
  RemoteMediaViewState,
  beginManualMediaRetry,
  beginNativeMediaRecovery,
  beginRemoteMediaResolve,
  failNativeMediaLoad,
  remoteMediaResolveFailed,
  remoteMediaResolveReady,
} from '../core/messages/RemoteMediaState';
import { AgentTaskUpdate, WorkflowProgressEntry } from '../core/messages/AgentTaskStore';
import {
  agentTaskDetail, findSubagentGroupByKey,
} from '../core/messages/SubagentDetailPresentation';
import {
  ToolActionPresentation,
  projectToolUseActions,
} from '../core/messages/ToolUsePresentation';
import {
  WorkPreviewRow,
  currentWorkStep,
  historyWorkPreviewLines,
  isRunningHistoryWorkLine,
  isRunningWorkPreviewRow,
  runningHistoryWorkLines,
  runningWorkPreviewRows,
  workExplorationSummary,
  workGroupHasHiddenRows,
  workPreviewRows,
} from '../core/messages/WorkGroupPresentation';

const TODO_STATUS_ICON_SIZE = 16;
const TODO_STATUS_STROKE_WIDTH = 1.5;
const TODO_STATUS_CHECKMARK_SIZE = 10;
const TODO_STATUS_ACTIVE_DOT_SIZE = 6;
// Temporary opt-in diagnostics for simulator verification only.
const TRACE_SESSION_VALUE = false;
const SESSION_VALUE_TIMEOUT_MS = 30_000;
const MESSAGE_LIST_HORIZONTAL_PADDING = 22;


const CHAT_SHARE_CANVAS_MAX_WIDTH = 940;
const CHAT_SPLIT_INSET_MAX_WIDTH = 916;
const USER_MESSAGE_BUBBLE_MAX_RATIO = 0.86;
const USER_MESSAGE_BUBBLE_FALLBACK_AREA_WIDTH = 360;
/** 历史提问卡的补答草稿：单选、多选与自填分开保存，提交时按原题编码。 */
class AskFollowUpDraft {
  choices: Map<string, string> = new Map();
  selections: Map<string, string[]> = new Map();
  customs: Map<string, string> = new Map();
}

function copyAskFollowUpDraft(draft: AskFollowUpDraft): AskFollowUpDraft {
  const copy = new AskFollowUpDraft();
  draft.choices.forEach((value: string, key: string) => copy.choices.set(key, value));
  draft.selections.forEach((value: string[], key: string) => copy.selections.set(key, value.slice()));
  draft.customs.forEach((value: string, key: string) => copy.customs.set(key, value));
  return copy;
}

class RichMarkdownCacheEntry {
  text: string = '';
  blocks: MdBlock[] = [];
}

class ComposerPaletteItem {
  kind: string = '';
  name: string = '';
  description: string = '';
  relPath: string = '';
}

class PiTreeRow {
  node: PiSessionTreeNode = new PiSessionTreeNode();
  depth: number = 0;
}

const MODEL_AGENT_KINDS: string[] = ['claude-code', 'codex', 'pi'];

/**
 * 队列操作的触控区下限（无障碍要求）与视觉高度分离。
 *
 * 视觉保持紧凑胶囊；触控区用 responseRegion 上下对称外扩到 44vp，
 * 既满足最小点按尺寸，又不改变气泡布局与信息密度。
 */
const QUEUE_INLINE_ACTION_MIN_TOUCH_HEIGHT: number = 44;
const QUEUE_INLINE_ACTION_VISUAL_HEIGHT: number = 36;
const QUEUE_INLINE_ACTION_TOUCH_INSET: number =
  (QUEUE_INLINE_ACTION_MIN_TOUCH_HEIGHT - QUEUE_INLINE_ACTION_VISUAL_HEIGHT) / 2;
const QUEUE_BANNER_ACTION_VISUAL_HEIGHT: number = 30;
const QUEUE_BANNER_ACTION_TOUCH_INSET: number =
  (QUEUE_INLINE_ACTION_MIN_TOUCH_HEIGHT - QUEUE_BANNER_ACTION_VISUAL_HEIGHT) / 2;

class TeamAddTarget {
  deviceId: string = '';
  name: string = '';
}

class WorkerSheetBinding {
  team?: TeamAddTarget;
  addedNotice: string = '';
  ownerDevice: string = '';
  isLead: boolean = false;
  options: ComposerModelOption[] = [];
  catalogReady: boolean = false;
  leadChoice: OrcaWorkerModelChoice | null = null;
  leadAgent: string = '';
  loadRemembered: () => Promise<OrcaWorkerModelChoice | null> = () => Promise.resolve<OrcaWorkerModelChoice | null>(null);
  loadPermission: () => Promise<Object | undefined> = () => Promise.resolve<Object | undefined>(undefined);
  submit: (draft: OrcaWorkerDraft) => Promise<string> = () => Promise.resolve('');
  remember: (draft: OrcaWorkerDraft) => Promise<void> = () => Promise.resolve();
  close: () => void = (): void => {};
}

@Component
struct BoundWorkerSheet {
  @Prop binding: WorkerSheetBinding = new WorkerSheetBinding();
  @Prop keyboardInset: number = 0;

  build() {
    WorkerCreateSheet({
      ownerDevice: this.binding.ownerDevice, isLead: this.binding.isLead, options: this.binding.options, catalogReady: this.binding.catalogReady,
      leadChoice: this.binding.leadChoice, leadAgent: this.binding.leadAgent, keyboardInset: this.keyboardInset,
      loadRemembered: this.binding.loadRemembered, loadPermission: this.binding.loadPermission,
      submit: this.binding.submit, remember: this.binding.remember, onClose: this.binding.close,
      onCreated: (_sessionId: string): void => { this.binding.close(); },
      teamMode: this.binding.team !== undefined, teamDevice: this.binding.team?.deviceId ?? '',
      teamDeviceName: this.binding.team?.name ?? '', addedNotice: this.binding.addedNotice,
    })
  }
}

@Component
struct TaskQueueInlineAction {
  @Prop label: string = '';
  @Prop symbol: Resource = $r('sys.symbol.xmark');
  @Prop cta: boolean = false;
  @Prop danger: boolean = false;
  @Prop actionEnabled: boolean = false;
  action: () => void = (): void => {};

  build() {
    Button() {
      Row({ space: 6 }) {
        SymbolGlyph(this.symbol)
          .fontSize(uiFontSize(14))
          .fontColor([this.cta
            ? $r('app.color.chat_cta_text')
            : this.danger ? $r('app.color.danger') : $r('app.color.text_secondary')])
        Text(this.label)
          .fontSize(uiFontSize(12))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.cta
            ? $r('app.color.chat_cta_text')
            : this.danger ? $r('app.color.danger') : $r('app.color.text_primary'))
      }
      .alignItems(VerticalAlign.Center)
    }
      .type(ButtonType.Normal)
      .height(QUEUE_INLINE_ACTION_VISUAL_HEIGHT)
      .padding({ left: 12, right: 12 })
      .backgroundColor(this.cta
        ? $r('app.color.chat_cta')
        : $r('app.color.bg_chip'))
      .border({
        width: 1,
        color: this.cta ? $r('app.color.chat_cta') : $r('app.color.border'),
      })
      .borderRadius(UI_RADIUS_PILL)
      .enabled(this.actionEnabled)
      .opacity(this.actionEnabled ? 1 : 0.42)
      .clickEffect(UI_CLICK_EFFECT)
      // 视觉保持 36vp 紧凑胶囊，触控区上下各外扩到 44vp 无障碍下限。
      // responseRegion 只改命中范围、不参与布局，因此不会把气泡撑高。
      .responseRegion({
        x: 0,
        y: -QUEUE_INLINE_ACTION_TOUCH_INSET,
        width: '100%',
        height: QUEUE_INLINE_ACTION_MIN_TOUCH_HEIGHT,
      })
      .onClick(this.action)
      .margin({ right: 6, bottom: 6 })
  }
}

@Component
struct TaskQueueBannerAction {
  @Prop label: string = '';
  @Prop actionEnabled: boolean = false;
  action: () => void = (): void => {};

  build() {
    Button(this.label)
      .type(ButtonType.Normal)
      .height(QUEUE_BANNER_ACTION_VISUAL_HEIGHT)
      .padding({ left: 12, right: 12 })
      .fontSize(uiFontSize(12))
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_primary'))
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_PILL)
      .enabled(this.actionEnabled)
      .opacity(this.actionEnabled ? 1 : 0.42)
      .clickEffect(UI_CLICK_EFFECT)
      // 同样保持安静的视觉高度，触控区外扩到 44vp。
      .responseRegion({
        x: 0,
        y: -QUEUE_BANNER_ACTION_TOUCH_INSET,
        width: '100%',
        height: QUEUE_INLINE_ACTION_MIN_TOUCH_HEIGHT,
      })
      .onClick(this.action)
  }
}

/** 消息区宽度尚未测量时的分享图兜底宽度（vp）。 */
const SHARE_CONTENT_DEFAULT_WIDTH_VP: number = 360;
/** 分享画布根节点与内容卡片的几何；测量与 builder 必须共用。 */
const SHARE_CANVAS_PADDING_VP: number = 16;
const SHARE_ITEM_GAP_VP: number = 12;
const SHARE_CARD_PADDING_VP: number = 12;
const SHARE_CARD_TEXT_GAP_VP: number = 4;
/** 与 Desktop 会话 Git 上下文的周期重解析节奏一致。 */
const GIT_BRANCH_REFRESH_INTERVAL_MS: number = 60_000;
function modelAgentLabel(kind: string): string {
  if (kind === 'claude-code' || kind === 'cc') return 'Claude';
  if (kind === 'codex') return 'Codex';
  return 'Pi';
}

function modelAgentId(kind: string): string {
  return kind === 'cc' ? 'claude-code' : kind;
}
function queryValue(query: string, key: string): string {
  const pairs = query.split('&');
  for (let i = 0; i < pairs.length; i++) {
    const eq = pairs[i].indexOf('=');
    if (eq <= 0 || pairs[i].slice(0, eq) !== key) continue;
    try {
      return decodeURIComponent(pairs[i].slice(eq + 1));
    } catch (e) {
      return '';
    }
  }
  return '';
}

function isAbsoluteMediaPath(value: string): boolean {
  return value.startsWith('/') || /^[A-Za-z]:[\\/]/.test(value) || value.startsWith('\\\\');
}

function normalizeImageUrlScheme(value: string): string {
  return value.replace(
    /^(https?|data|xdt-image|cindy-media|xdt-file|file|cindy-oss-attach|xdt-oss-attach):/i,
    (scheme: string) => scheme.toLowerCase(),
  );
}

function isImageMimeType(value: string): boolean {
  return value.toLowerCase().startsWith('image/');
}

function fileTitleOf(value: string): string {
  const normalized = splitFileReferenceLocation(value).path.replace(/\\/g, '/');
  const slash = normalized.lastIndexOf('/');
  const title = slash >= 0 ? normalized.slice(slash + 1) : normalized;
  return title.length > 0 ? title : '文件';
}

class TaskPresentationScope {
  lifecycleGeneration: number = 0;
  accountEpoch: number = 0;
  accountId: string = '';
  deviceId: string = '';
  sessionId: string = '';
}

const ORCA_PRESENTATION_RESOURCES: Record<string, string> = {
  'interaction.collab.batchTitle': 'v132_orca_batch_title',
  'interaction.collab.batchTitleGeneric': 'v132_orca_batch_title_generic',
  'interaction.collab.batchBodyFallback': 'v132_orca_batch_body_fallback',
  'interaction.collab.dispatchTitle': 'v132_orca_dispatch_title',
  'interaction.collab.dispatchRole': 'v132_orca_dispatch_role',
  'interaction.collab.dispatchBodyFallback': 'v132_orca_dispatch_body_fallback',
  'interaction.collab.sendTitle': 'v132_orca_send_title',
  'interaction.collab.sendBodyFallback': 'v132_orca_send_body_fallback',
  'interaction.collab.fromLead': 'v132_orca_from_lead',
  'interaction.collab.fromWorkerNamed': 'v132_orca_from_worker_named',
  'interaction.collab.fromWorker': 'v132_orca_from_worker',
  'interaction.collab.emptyMessageBody': 'v132_orca_empty_message_body',
};

@Builder
function emptyCollabHeader() {
}

interface TaskDisclosureChevronBinding {
  expanded: boolean;
  tint: Resource;
}

interface TaskPermissionBinding {
  item: PendingInteraction;
}

interface TaskSecondaryButtonBinding {
  label: string;
  danger: boolean;
  action: () => void;
  enabled: boolean;
  askFooter: boolean;
}

interface TaskPrimaryButtonBinding {
  label: string;
  action: () => void;
  enabled: boolean;
}

@Component
export struct TaskPageContent {
  @StorageProp(READING_SIZE_KEY) private readingSize: number = DEFAULT_READING_SIZE;
  @StorageProp(FRIENDLY_STATUS_KEY) private friendlyStatus: boolean = false;
  @StorageProp(QUESTION_FILTER_MINE_KEY) private questionMineOnly: boolean = false;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private systemBarColorMode: number = -1;
  /** 宽屏双栏中由父页面传入；为空时沿用独立详情页的路由参数。 */
  @Prop @Watch('onVoicePaneIdentityChanged') paneDeviceId: string = '';
  @Prop @Watch('onVoicePaneIdentityChanged') paneSessionId: string = '';
  @Prop sideChatIds: string[] = [];
  @Prop panelOpen: boolean = false;
  @Prop @Watch('fullScreenInputChanged') fullScreenInput: boolean = false;
  onOpenFullScreen?: () => void;
  onFullScreenSent?: () => void;
  onBackgroundTasks?: (lists: BackgroundTaskLists) => void;
  private backgroundSnapshots: AgentTaskUpdate[] = [];
  private backgroundRequest: number = 0;
  private backgroundDirty: boolean = true;
  private afterVoiceInsert?: () => void;
  private focusFullScreenInput: boolean = false;
  @Prop panelRunning: boolean = false;
  onStartupPositioned?: () => void;
  @Prop @Watch('syncTaskRead') passiveRestore: boolean = false;
  onReadingInteraction?: () => void;
  @Prop showListToggle: boolean = false;
  onPanel?: () => void;
  onFolder?: (device: string, root: string, path: string, file: string) => void;
  @Prop sideParentId: string = '';
  @Prop sideParentSupportsChildId: boolean = false;
  onSideList?: (rows: RemoteSession[], supportsId: boolean) => void;
  onShowSide?: (id: string, supportsId?: boolean) => void;
  onCloseSide?: (id: string) => void;
  @Prop standaloneDetail: boolean = false;
  @Prop splitConversationPane: boolean = false;
  @Prop paneSurface: Resource = $r('app.color.task_detail_surface');
  /**
   * 嵌在协同面板里的 Worker 会话：标题栏不再显示本会话的返回、标题、分支、文件夹和更多菜单，
   * 改为承载协同面板传入的标签栏（与 Desktop OrcaWorkerPanel 内嵌会话不带会话头一致），
   * 并沿用标题栏原有的沉浸渐变模糊。独立打开 Worker 会话时为 false，标题栏照常显示。
   */
  @Prop collabEmbedded: boolean = false;
  @BuilderParam collabHeader: () => void = emptyCollabHeader;
  @Prop dispatchWorkers: OrcaWorker[] = [];
  onOpenDispatchWorker: (id: string) => void = (_id: string): void => {};
  @Prop workerLoadState: string = '';
  onReloadWorkers: () => void = (): void => {};
  onOpenTeamWorker: (worker: OrcaWorker, model: boolean) => boolean = (_worker: OrcaWorker, _model: boolean): boolean => false;
  @State private teamOpen: boolean = false;
  @State private teamInEditor: boolean = false;
  @State private teamCloseSignal: number = 0;
  @State private teamAddTarget: TeamAddTarget | undefined = undefined;
  private modelPickerRequested: boolean = false;
  @State private expandedDispatchReplies: string[] = [];
  @State private memoryEntry: MemoryEntryTarget | undefined = undefined;
  @State private teammateSettingsBackSignal: number = 0;
  @State private teammateSettingsCloseSignal: number = 0;
  @State private memoryEntryCloseSignal: number = 0;
  @State private memoryEntryOnline: boolean = false;
  private memoryEntryScope?: TaskPresentationScope;
  private memoryEntryRoute: number = 0;
  resolveSourceTask: (target: TaskSourceTarget) => TaskSourceTarget = (target: TaskSourceTarget): TaskSourceTarget => target;
  @Prop compactDetail: boolean = false;
  onDetailBack: (() => void) | undefined = undefined;
  onCompanionDeleted?: () => void;
  @Prop @Watch('tryRestoreSplitFocus') splitFocus?: TaskSplitDetailPresentation;
  registerSplitContent: ((content: TaskPageContent | undefined) => void) | undefined = undefined;
  private splitSelectionStart: number = 0;
  private splitSelectionEnd: number = 0;
  private restoredSplitFocus?: TaskSplitDetailPresentation;
  @State private splitInputKeyboardOnFocus: boolean = true;
  @State private splitInputReady: boolean = false;
  private splitInputController: TextAreaController = new TextAreaController();
  registerComposerBack: ((handler: (() => boolean) | undefined) => void) | undefined = undefined;
  @Prop paneMessageClientId: string = '';
  takeSplitMessage?: () => string;
  /** 父页面每次选择任务递增；同一条消息再次选择时也要重新定位。 */
  @Prop @Watch('onReadingVisitChanged') paneMessageRevision: number = 0;
  @Prop readingPane: string = 'lead';
  @Prop @Watch('syncArchiveSelection') archiveSelected: boolean = true;
  @Prop archiveUndoInList: boolean = false;
  private archiveLeave?: () => void;
  private archiveIdentity: string = '';

  private endArchiveSelection(): void {
    const leave = this.archiveLeave;
    this.archiveLeave = undefined;
    this.archiveIdentity = '';
    leave?.();
  }

  private syncArchiveSelection(): void {
    if (!this.archiveSelected && !this.collabEmbedded) AppServices.instance.teammateRoster.leaveTopic(this.deviceId, this.sessionId);
    if (!this.archiveSelected || !this.detailMounted || this.leavingDetailPage) {
      this.endArchiveSelection();
      return;
    }
    const session = this.session();
    if (!session || this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch) return;
    const key = taskArchiveKey(this.deviceId, this.sessionId);
    if (key !== this.archiveIdentity && this.paneActive && session.status === 'active') {
      this.endArchiveSelection();
      this.archiveIdentity = key;
      this.archiveLeave = enterArchiveTask(this.deviceId, session, session.source === 'bot'
        || AppServices.instance.isSharedTaskPeer(this.deviceId));
    }
    if (this.archiveIdentity === key && this.sessionOpenResolved && !this.loadFailed) {
      taskArchiveMachine.noteUserMessage(key, lastUserAuthoredClientId(
        AppServices.instance.messages.getMessages(this.sessionId, this.deviceId)));
    }
  }

  private cancelArchiveForSend(): void {
    taskArchiveMachine.cancelPending(taskArchiveKey(this.deviceId, this.sessionId));
  }

  @Prop @Watch('onPaneActiveChanged') paneActive: boolean = true;
  /** 双栏父页面：任务列表是否已收起，决定标题栏最左侧按钮的图标与读屏文字。 */
  /** 双栏父页面提供；存在时标题栏最左侧显示收起 / 展开任务列表按钮（D-015）。 */
  @State private narrowTaskHeader: boolean = false;
  @State paneActivationRevision: number = 0;
  /** 分栏父页面传入，供展开后的 Composer 对齐可用底边。 */
  @Prop paneComposerBottomInset: number = 16;
  /**
   * 当前详情页由谁承载键盘，谁就把键盘高度传进来。
   * 详情自身消费这段可用高度，避免 HdsNavigation 的内容树绕过页面级 OFFSET。
   */
  @Prop paneKeyboardInset: number = 0;
  @State items: RenderItem[] = [];
  onPartnerScope?: (owner: string, bot: string) => void;
  @State private teammate: TeammateRosterEntry | undefined = undefined;
  @State private wallForeground: boolean = AppServices.instance.appInForeground;
  @StorageProp('wallRevision') @Watch('refreshWallMotion') wallRevision: number = 0;
  @State private taskWallKey: string = '';
  @State private wallMotion: boolean = false;
  @State private cloudHomeBot: string = '';
  @State private isCloudHome: boolean = false;
  @State private cloudHomeStalled: boolean = false;
  @State private homeDeviceOpen: boolean = false;
  @State private teammateOnline: boolean = false;
  @State private teammateDeviceName: string = '';
  private messageDataSource: RenderItemDataSource = new RenderItemDataSource();
  private inputSession: ComposerInputSession = new ComposerInputSession();
  @State private inputGeneration: number = 0;
  @State input: string = '';
  /** TextArea 只是这一语义文档的投影。 */
  private composerDocument: ComposerDocument = new ComposerDocument();
  private incomingDelivery: IncomingComposerDelivery | null = null;
  private incomingHandoff: boolean = false;
  @State private incomingBlocked: boolean = false;
  @State private incomingDraftRestored: boolean = false;
  @State private incomingImportBusy: boolean = false;
  private composerDraftGeneration: number = 0;
  private syncedDraft: DraftSyncBinding | null = null;
  private draftComposing: boolean = false;
  private composerPreview?: string;
  /** 返回动作跨一帧提交 Composer 收起态时，防止连续点击重复 pop 路由。 */
  private leavingDetailPage: boolean = false;
  private detailMounted: boolean = false;
  private paneAccountEpoch: number = -1;
  private residentCacheLease: number = 0;
  private paneResumePending: boolean = false;
  /** 本实例 Composer 输入框的唯一组件 ID，在 aboutToAppear 确定任务后生成。 */
  private composerInputId: string = 'task-composer-input';
  @State @Watch('onIncomingBusyChanged') sending: boolean = false;
  /** Desktop 输入投影产生的排队/派发/失败气泡。 */
  @State queueBubbles: PendingQueueBubble[] = [];
  @State queuePaused: boolean = false;
  @State queueExecutionPaused: boolean = false;
  @State heldQueueCount: number = 0;
  @State queuePauseBanner: boolean = false;
  @State waitDetailsExpanded: boolean = false;
  @State private queueChangeModel: boolean = false;
  @State queueProjectionError: string = '';
  @State queueNetworkRecoveryWaiting: string = '';
  @State queueErrorRetryText: string = '';
  @State queueTailRecoveryId: string = '';
  @State queueRecoveryClientId: string = '';
  @State queueTailRecoveryAction: string = '';
  @State queueCanContinueError: boolean = false;
  @State queueCredentialWaiting: boolean = false;
  @State queueCredentialBlockedCount: number = 0;
  @State queueAbortPending: boolean = false;
  @State queueInteractionLocked: boolean = false;
  @State @Watch('onIncomingBusyChanged') queueBusy: boolean = false;
  private interactionSessionActivated: boolean = false;
  /** 新任务后台创建态；running/create-failed 期间详情页不得发普通 session RPC。 */
  @State newSessionCreationStatus: string = '';
  @State newSessionCreationError: string = '';
  @State newSessionCreationClientId: string = '';
  @State newSessionRecovery: NewSessionRecoveryPresentation = new NewSessionRecoveryPresentation();
  @State creationModelRecovery: boolean = false;
  @State maintenanceEditId: string = '';
  @State maintenanceText: string = '';
  private maintenanceItem: QueuedInputItem | null = null;
  @State selectedQueueClientId: string = '';
  @State editingQueueClientId: string = '';
  /** 全屏查看中的 Mermaid 图表源码；空 = 未打开（v1.3.5 D1）。 */
  @State mermaidViewerSource: string = '';
  /** 正在编辑的最后一条用户消息（v1.3.5 C3，对齐 Mobile 消息编辑）；与排队编辑共用输入框，互斥。 */
  @State editingMessageClientId: string = '';
  @State messageEditHint: MessageEditRollbackHint = new MessageEditRollbackHint();
  @State messageEditSubmitting: boolean = false;
  /** 进入编辑前用户自己的草稿；编辑期间不写草稿库，结束后合并回来。 */
  private messageEditStash: ComposerDocument = new ComposerDocument();
  /** 原消息附件按被控端引用原样重发，不当作手机中转上传。 */
  private messageEditImages: RemoteImageRef[] = [];
  private messageEditFiles: RemoteSerializedAttachment[] = [];
  private messageEditSeq: number = 0;
  private stashedComposerDocument: ComposerDocument = new ComposerDocument();
  private stashedQueueEditImages: ComposerImage[] = [];
  private stashedQueueEditFiles: ComposerFile[] = [];
  private borrowedQueueEditIds: Set<string> = new Set();
  private queueEditLockReady: Promise<void> = Promise.resolve();
  private queueEditWrite: Promise<void> = Promise.resolve();
  private queueEditUnlock: Promise<void> = Promise.resolve();
  private queueLease: QueueEditLease = new QueueEditLease('');
  private queueEditRevision: number = 0;
  private queueEditWriteAttempted: boolean = false;
  @State error: string = '';
  @State loadFailed: boolean = false;
  /** 首次历史请求已经结束；空任务据此从“正在同步”切到真实空态。 */
  @State initialLoadResolved: boolean = false;
  /** 空列表请求超过 200ms 后才显形，避免快速本地读取闪一下 loading。 */
  @State showInitialSync: boolean = false;
  /** 会话仍在流式生成；驱动 Header、Composer 和消息尾部状态。 */
  @State sessionStreaming: boolean = false;
  @State recommendationRevision: number = 0;
  @State recommendationAgentKind: string = "";
  /** 真实消息区宽度；折叠双栏下不能拿整块屏幕宽度估算 Markdown 表格。 */
  @State messageAreaWidth: number = 0;
  /** 真实消息区高度；历史预加载阈值按可视区域计算，避免依赖顶层 item 数量。 */
  @State messageAreaHeight: number = 0;
  @State private interactionViewportHeight: number = 600;
  @State private composerEditorViewport: number = 0;
  @State private askBodyHeights: Map<string, number> = new Map();
  @State private askFooterHeights: Map<string, number> = new Map();
  private richMarkdownCache: Map<string, RichMarkdownCacheEntry> = new Map();
  private processImageRefs: Map<string, RemoteImageRef> = new Map();
  /** 生图交付重试：'' 空闲 / pending / failed。 */
  @State imageDeliveryRetryState: Map<string, string> = new Map();
  /** 用户是否仍明确跟随消息尾部。 */
  private sendTail: SendTailFollow = new SendTailFollow();
  @State followingLatest: boolean = true;
  @State private anchoredReplyKey: string = '';
  private explicitReplyBottomKey: string = '';
  /** 离底期间收到尾部更新时，在回到底部浮标上显示提示点。 */
  @State hasNewMessages: boolean = false;
  /** Composer 焦点态切换为多行卡片几何。 */
  @State composerFocused: boolean = false;
  /** 焦点离开后延后一帧收起，保证工具栏点击不会先卸载真实 Composer。 */
  @State composerSurfaceVisible: boolean = false;
  /** 仅描述用户浏览消息时临时隐藏底部 Composer，不参与草稿和焦点生命周期。 */
  private composerBlurGeneration: number = 0;
  /** 会话内本地搜索；Header 搜索按钮展开紧凑搜索栏。 */
  private companionSearchAfterSettings: number = -1;
  private companionOpenAfterSettings?: () => void;
  @State searchOpen: boolean = false;
  @State searchQuery: string = '';
  @State searchActiveIndex: number = 0;
  @State searchActiveSourceKey: string = '';
  @State focusedSearchItemKey: string = '';
  @State private shownTaskCreationSource: TaskSourceTarget | undefined = undefined;
  @State focusedMessageClientId: string = '';
  @State tailHiddenErrorClientIds: string[] = [];
  @State tailInterruptAcked: boolean = false;
  @State tailBannerBusy: boolean = false;
  /** thinking 展开的 key（默认折叠）。 */
  @State expandedThinking: string[] = [];
  @State expandedOrcaCards: string[] = [];
  @State sourceDeviceNames: Map<string, string> = new Map();
  @State sourceDeviceDirectoryLoaded: boolean = false;
  @State sourceViewerDeviceId: string = '';
  @State presentationAccountKey: string = '';
  private sentInlineTokenCache: Map<InlineToken[], InlineToken[]> = new Map();
  private sentMessageChipCache: Map<RemoteMessage, string> = new Map();
  private sentInlineTokenSeq: number = -1;
  /**
   * 会话分享：服务持有 PixelMap / 临时文件 / 面板订阅的账本，页面只驱动流程。
   * 生成中、预览、失败重试都读 shareStage，退页与退后台统一走 release()。
   */
  private shareService: ConversationShareService = new ConversationShareService();
  @State shareStage: string = SHARE_STAGE_IDLE;
  @State shareError: string = '';
  @State sharePreviewOpen: boolean = false;
  @State shareOmittedCollapsed: boolean = false;
  @State shareRequiresNarrowing: boolean = false;
  /**
   * 已冻结的分享投影。离屏 builder 只读这份快照，因此预览与最终文件必然一致，
   * 期间会话继续流式更新也不会让导出内容半新半旧。
   */
  @State shareFrozenItems: ShareProjectionItem[] = [];
  /** 每段导出包含的投影项区间（[start, end)），预览与截图共用同一份切分。 */
  @State shareSegmentStarts: number[] = [];
  /** 已生成的图片文件，供预览与系统分享复用。 */
  private shareRenderedFiles: ShareImageFile[] = [];
  private shareGeneration: number = -1;
  /** 退后台释放回调的反注册函数。 */
  private shareBackgroundRelease: (() => void) | undefined = undefined;
  /** 消息范围选择与截图分享分开管理；只保存稳定消息 ID，不保存渲染对象引用。 */
  private shareSelection: ShareSelectionStore = new ShareSelectionStore();
  private shareSelectionUnsubscribe: (() => void) | undefined = undefined;
  @State shareSelectionActive: boolean = false;
  @State shareSelectionCount: number = 0;
  @State shareSelectionRevision: number = 0;
  @State shareSelectionBusy: boolean = false;
  /** tool_group 折叠的 key（默认展开）。 */
  /** work_group 展开的 key（默认折叠）。 */
  @State expandedWorkGroups: string[] = [];
  /** 当前打开的 Subagent 详情只保存稳定 key，消息刷新时从最新渲染树重新解析。 */
  @State subagentFullTranscript: boolean = false;
  @State subagentDetailKey: string = '';
  /** todo 默认展开；这里只记录用户主动收起的 key。 */
  @State collapsedTodoCards: string[] = [];
  /** 单条工具结果展开 key（默认折叠）。 */
  @State expandedTools: string[] = [];
  /** user 长文本块展开的 key（默认折叠）。 */
  @State expandedTextBlocks: string[] = [];
  private deviceId: string = '';
  private sessionId: string = '';
  /** 页面重进后，旧任务的异步回包不能改写新任务的 Composer 或操作锁。 */
  private pageLifecycleGeneration: number = 0;
  /** 标题栏只展示可信的 branch HEAD；非 Git / detached HEAD 均保持为空。 */
  private unsubs: Array<() => void> = [];
  private listScroller: Scroller = new Scroller();
  private readingPosition: TaskReadingPosition = new TaskReadingPosition();
  private restoreReadingPending: boolean = false;
  private cachedReadingAnchor: string = '';
  private readingTail: TaskReadingTail | undefined;
  private initialScrolled: boolean = false;
  /** 初始列表仍在布局/补齐历史时，禁止 onReachStart 抢走底部锚点。 */
  private openingAtBottom: boolean = false;
  private listUntouched: boolean = false;
  private initialScrollSettling: boolean = true;
  private initialScrollGeneration: number = 0;
  /** 流式贴底补滚代次；会话切换/主动跳转时作废上一轮布局重试。 */
  private followScrollGeneration: number = 0;
  private followScrollScheduled: boolean = false;
  private followScrollTrailingRequested: boolean = false;
  private initialLoadGeneration: number = 0;
  private readonly taskReadDwell: TaskReadDwell = new TaskReadDwell();
  private widthAnchorPending: boolean = false;
  private pendingReadingRestore?: () => void;
  private readMessageListMounted: boolean = false;

  private syncTaskRead(): void {
    const app = AppServices.instance;
    const ready = this.questionReadingSection === null && !this.passiveRestore && !app.tasks.unreadHeld(this.deviceId, this.sessionId)
      && this.isCurrentPageLifecycle(this.pageLifecycleGeneration) && this.detailMounted && app.appInForeground
      && this.paneAccountEpoch === app.auth.sessionEpoch && this.sessionOpenResolved && !this.loadFailed
      && !this.deviceDisabled && this.readMessageListMounted && this.items.length > 0
      && app.messages.historySyncedForRead(this.deviceId, this.sessionId);
    const activity = app.tasks.getLiveActivity(this.sessionId, this.deviceId);
    this.taskReadDwell.update(ready, app.client.connectionIdentity(this.deviceId), activity?.attention && (activity.phase === 'completed' || activity.phase === 'error')
      ? activity : null, (): void => {
      if (app.client.hasScopedPeer(this.deviceId)) {
        void this.invokeContextRpc('notification:clear-session-attention', [this.sessionId, 'explicit']).catch(() => {});
      } else {
        app.markTaskRead(this.deviceId, this.sessionId);
      }
    });
  }
  private sessionOpenResolved: boolean = false;
  private sessionSyncStarted: boolean = false;
  private messageFocusGeneration: number = 0;
  @State private questionReadingSection: QuestionReadingSection | null = null;
  @State private questionReadingItems: RenderItem[] = [];
  @State private questionReadingHasOlder: boolean = false;
  @State private questionReadingLoading: boolean = false;
  private questionReadingBoundary: number | null = null;
  private questionReadingNewerRemaining: number = QUESTION_NEWER_AUTO_LIMIT;
  private questionReadingNewerPending: QuestionReadingSection | null = null;
  private questionReadingDragCounted: boolean = false;
  private questionReadingTouched: boolean = false;
  private questionReadingScrolledAt: number = 0;
  private questionReadingAlignTarget: string = '';
  private questionReadingStartIndex: number = 0;
  private questionReadingVisibleStart: number = 0;
  private questionReadingVisibleEnd: number = -1;
  private questionLocatePending: boolean = false;
  private questionReadingScroller: Scroller = new Scroller();
  private questionReadingData: RenderItemDataSource = new RenderItemDataSource();
  private questionReadingWorkStates: Map<string, string> = new Map();
  private questionReadingWorkBodies: Map<string, RemoteMessage[]> = new Map();
  private questionFocusAtTop: boolean = false;
  private messageFocusLoadStarted: boolean = false;
  private inputQueueActivated: boolean = false;
  private creationDraftHandoffDone: boolean = false;
  private leavingForCreationEdit: boolean = false;
  /** 加载更早消息进行中（防重复触发，并驱动列表头入口）。 */
  @State loadingOlder: boolean = false;
  /** Store 的分页结论镜像为响应式状态，确保短页落地后顶部入口立即消失。 */
  @State hasOlderMessages: boolean = false;
  /** List 当前可见的首尾渲染项，用于贴底意图和历史分页。 */
  private visibleStartIndex: number = 0;
  private visibleEndIndex: number = -1;
  /** 单条/短首屏无法产生 List 滚动索引时，用真实手势触发一次历史分页。 */
  private listTouchStartY: number = 0;
  private listTouchActive: boolean = false;
  /** 当前手势是否明确表达了“向下回看更早消息”的意图。 */
  private listTouchPulledDown: boolean = false;
  /** 当前手势是否明确向消息尾部移动。 */
  private listTouchPushedUp: boolean = false;
  private historyReviewIntent: boolean = false;
  /** 冷开短窗口的剩余自动补页次数；真实上翻后不再受此预算限制。 */
  private initialHistoryAutofillRemaining: number = INITIAL_HISTORY_AUTOFILL_PAGES;
  /** 最近一次请求使用的真实最早消息游标；不能使用折叠 work_group 的渲染 key。 */
  private historyLastAttemptCursor: string = '';
  /** 用户历史分页按可见业务锚点最终校准；mVCP 只负责减少投影落地时的瞬时位移。 */
  private historyAnchorRestoreGeneration: number = 0;
  private pendingHistoryAnchorRestore: (() => void) | undefined = undefined;
  /** 最新 Task 计划缺历史上下文时只定向补页，不占用普通冷开补窗预算。 */
  private taskPlanBackfillPending: boolean = false;
  /** 待发送图片（上传状态，由共享队列同步镜像）。 */
  @State composerImages: ComposerImage[] = [];
  @State @Watch('onIncomingBusyChanged') pickingImages: boolean = false;
  private imageQueue: ComposerImageQueue = new ComposerImageQueue();
  @State composerFiles: ComposerFile[] = [];
  @State @Watch('onIncomingBusyChanged') pickingFiles: boolean = false;
  private fileQueue: ComposerFileQueue = new ComposerFileQueue();
  /** 发送开始后的输入变更不会被旧请求的成功回调清空。 */
  @State private composerInputRevision: number = 0;
  /** 正式消息回流对账会同步触发 queue notify；避免同一栈内递归刷新受控输入框。 */
  private reconcilingDeliveredClientIds: boolean = false;
  /** 同一事件栈内消息/队列可能连续 notify；页面只在下一轮任务重建一次消息投影。 */
  private itemsRefreshScheduled: boolean = false;
  private itemsRefreshGeneration: number = 0;
  /** Composer 加号的原生上下文 Sheet。 */
  @State private workdirChipMenu: number = -1;
  private workdirLinkRead: number = 0;
  @State private taskDetailSection: string = '';
  @StorageProp('cindyUserBubble') private bubblePreference: string = 'default';
  @StorageProp('cindyColorMode') private bubbleMode: number = -1;
  @State private usageDetailsOpen: boolean = false;

  private userColors(item: RenderMessageItem): BubbleColors | null {
    if (item.kind !== 'user' || item.message?.systemCardType) return null;
    const author = readObj(item.message?.agentMeta ?? {}, 'sharedTaskAuthor');
    return ownBubble(readStr(author, 'accountId').trim(), readStr(author, 'displayName').trim(),
      AppServices.instance.auth.cacheAccountId, AppServices.instance.isSharedTaskPeer(this.deviceId))
      ? bubbleColors(this.bubblePreference, this.bubbleMode) : null;
  }

  private teamAvailable(): boolean {
    const session = this.session();
    return session !== undefined && !AppServices.instance.isSharedTaskPeer(this.deviceId)
      && (session.orcaRole === 'lead' || (!!session.orcaLeadSessionId && !session.orcaRemoteLead));
  }

  private teamPillCount(): number {
    const session = this.session();
    return !this.collabEmbedded && this.teamAvailable() && session?.orcaRole === 'lead' && session.status === 'active'
      ? orcaTeamMembers(this.dispatchWorkers).length : -1;
  }

  private syncTeam(): void {
    const session = this.session();
    if (session === undefined) return;
    if (session.orcaRole !== 'lead') AppServices.instance.orca.teamEnded(this.deviceId, this.sessionId);
    if (this.workerCreateOpen && this.teamAddTarget !== undefined && session.orcaRole !== 'lead') {
      this.closeTeam();
      uiToast(this.getUIContext(), this.v12String('v167_team_ended'));
    } else if (this.teamOpen && !this.teamAvailable()) this.closeTeam();
  }

  settleShownCreations(): void {
    const added = AppServices.instance.orca.settleCreations(this.deviceId, this.sessionId, AppServices.instance.auth.sessionEpoch,
      this.dispatchWorkers);
    this.workerAddedNotice = added.length === 0 ? '' : this.v12String('v167_team_add_before', orcaMemberNames(added,
      orcaTeamMembers(this.dispatchWorkers), (key: string, ...args: Array<string | number>): string => this.v12String(key, ...args)));
  }

  private openTeam(inEditor: boolean = false): void {
    this.teamAddTarget = undefined;
    this.teamInEditor = inEditor;
    this.teamOpen = true;
  }

  private closeTeam(): void {
    this.teamOpen = false;
    this.teamInEditor = false;
    if (this.teamAddTarget !== undefined) this.workerCreateOpen = false;
    this.teamAddTarget = undefined;
  }

  private fullScreenInputChanged(): void {
    if (!this.fullScreenInput && this.teamInEditor) this.closeTeam();
  }

  private memberModelNames(): string[] {
    if (this.memberModelSource !== this.pickerCatalogPayload) {
      this.memberModelSource = this.pickerCatalogPayload;
      this.memberModelCache.clear();
    }
    return this.dispatchWorkers.map((worker: OrcaWorker): string => {
      const key = JSON.stringify([worker.agentKind, worker.providerId, worker.modelId]);
      const known = this.memberModelCache.get(key);
      if (known !== undefined) return known;
      const name = orcaCatalogModelName(this.pickerCatalogPayload, worker.agentKind, worker.providerId, worker.modelId);
      this.memberModelCache.set(key, name);
      AppServices.instance.modelDisplayNames.record(this.deviceId, worker.providerId, modelAgentId(worker.agentKind), worker.modelId, name);
      return name;
    });
  }

  private addTeamMember(deviceId: string, name: string): void {
    const target = new TeamAddTarget();
    target.deviceId = deviceId;
    target.name = name;
    this.settleShownCreations();
    this.teamAddTarget = target;
    this.workerCreateOpen = true;
  }

  private openTeamMember(worker: OrcaWorker, model: boolean): void {
    if (this.session()?.orcaRole === 'lead') {
      if (this.onOpenTeamWorker(worker, model)) this.closeTeam();
      return;
    }
    this.closeTeam();
    if (model) this.requestModelPicker();
  }

  requestModelPicker(): void {
    this.modelPickerRequested = true;
    this.onComposerToolbarReady();
  }

  private onComposerToolbarReady(): void {
    if (!this.modelPickerRequested || !this.composerToolbarReady) return;
    this.modelPickerRequested = false;
    this.openComposerControlPopup('model');
  }

  private closeUsageDetails(): void {
    this.usageDetailsOpen = false;
    this.costMessage = undefined;
    this.taskDetailSection = '';
  }
  @State private costMessage: RemoteMessage | undefined = undefined;
  private usageScope: TaskPresentationScope = new TaskPresentationScope();
  @State contextSheetOpen: boolean = false;
  /** 分栏详情栏内的 Composer 选择层；不能使用窗口级 bindSheet 覆盖左侧任务列表。 */
  @State detailComposerSheetOpen: boolean = false;
  @State composerPermissionPopupOpen: boolean = false;
  @State composerAgentPopupOpen: boolean = false;
  @State composerModelPopupOpen: boolean = false;
  @State private modelQuotaValues: ModelPickerQuota[] = [];
  private modelQuotaGeneration: number = 0;
  private modelQuotaRequested: Set<string> = new Set();
  private modelPickerScroller: Scroller = new Scroller();
  private modelPickerTop: number = 0;
  private modelPickerHeight: number = 0;
  private modelPickerPositionPending: boolean = false;
  private modelPickerUserMoved: boolean = false;
  private selectedModelArea: Area | null = null;
  /** 仅当打开选择器前键盘可见时，关闭 Popup 后才恢复输入焦点。 */
  private restoreComposerFocusOnSheetDisappear: boolean = false;
  @State contextSheetPage: string = 'main';
  /** 每个模型行自己的思考强度和 Fast 选择；非当前行在选中模型时一并写入。 */
  @State modelEffortMemory: Map<string, string> = new Map();
  @State modelFastMemory: Map<string, boolean> = new Map();
  /** 各模型行记忆的速度档位（'' 或 'ultrafast'），与 modelFastMemory 配对使用。 */
  @State modelFastTierMemory: Map<string, string> = new Map();
  @State modelEffortPickerKey: string = '';
  /** RPC 进行中先把勾选移动到用户刚点击的模型，失败时再回退。 */
  @State pendingModelSelectionKey: string = '';
  @State contextSelectedUris: string[] = [];
  /** 详情页任务菜单沿用列表页同一套受控操作，不依赖系统 ActionSheet 的不透明状态。 */
  @State @Watch('onAccountUsageMenuChanged') sessionActionOpen: boolean = false;
  @State sourceBadgeSheetOpen: boolean = false;
  @State workerCreateOpen: boolean = false;
  @State private workerAddedNotice: string = '';
  onWorkerSheetCatalogChanged: () => void = (): void => {};
  @State questionNavigatorOpen: boolean = false;
  @State private questionIndexPage: QuestionIndexPage | null = null;
  @State private questionIndexLoading: boolean = false;
  private questionIndexGeneration: number = 0;
  private questionIndexRestarted: boolean = false;
  private questionIndexClearBoundary: number | null = null;
  private questionIndexCachePage: QuestionIndexPage | null = null;
  private questionIndexCacheLoaded: QuestionEntry[] | null = null;
  private questionIndexCache: QuestionEntry[] = [];
  private questionCacheItems: RenderItem[] | null = null;
  private questionCache: QuestionEntry[] = [];
  @State sourceBadgeSheetTitle: string = '';
  @State sourceBadgeSheetMessage: string = '';
  @State sourceBadgeSheetSettings: boolean = false;
  private sourceBadgeSheetCopy: () => void = (): void => {};
  private sourceBadgeSheetOpenSettings: () => void = (): void => {};
  @State accountUsage: AccountUsageSummary = new AccountUsageSummary();
  @State private accountUsageIcon: string = '';
  @State accountUsageLoading: boolean = false;
  private accountUsageGeneration: number = 0;
  private accountUsageRoute: string = '';
  @State private menuTaskEstimate: string = '';
  private observedClaudeRouteKey: string = '';
  private observedClaudeRoute: string = '';
  private accountUsageRefreshTimer: number = -1;
  private localSendRevealTimer: number = -1;
  @State private localSendHiddenIds: string[] = [];
  /** 主操作与低频会话信息分层展示，避免展开屏菜单被元信息撑成近全屏面板。 */
  @State private sharedManagementOpen: boolean = false;
  @State sessionActionProjectMode: boolean = false;
  @State sessionActionProjects: string[] = [];
  @State sessionActionProjectPath: string = '';
  @State sessionActionProjectLoading: boolean = false;
  @State sessionActionProjectSupported: boolean = false;
  @State sessionActionProjectError: string = '';
  private projectMoveGeneration: number = 0;
  @State protectedAskBusyId: string = '';
  @State sessionRenameMode: boolean = false;
  @State sessionRenameDraft: string = '';
  @State private sessionTitleGenerating: boolean = false;
  @State private projectedSessionTitle: string = '';
  @State sessionActionBusy: boolean = false;
  @State sessionTreeOpen: boolean = false;
  @State sessionTreeLoading: boolean = false;
  @State sessionTreeSwitchingId: string = '';
  @State sessionTreeError: string = '';
  @State sessionTree: PiSessionTreeSnapshot | null = null;
  private sessionTreeGeneration: number = 0;
  /** iOS 风格消息操作层：空 key 表示关闭。 */
  @State messageActionItemKey: string = '';
  @State messageActionBusyId: string = '';
  @State composerPaletteMode: string = '';
  @State composerPaletteItems: ComposerPaletteItem[] = [];
  @State composerPaletteLoading: boolean = false;
  private composerPaletteFrom: number = 0;
  private composerPaletteQuery: string = '';
  private composerPaletteGeneration: number = 0;
  /** 同名 Agent Skill 被明确选择时，下一次 `/learn` 让行给 Agent。 */
  private selectedLearnRoute: string = '';
  @State planModeSupported: boolean = false;
  @State planModeEnabled: boolean = false;
  @State @Watch('onComposerToolbarReady') composerToolbarReady: boolean = false;
  @State permissionOptions: ComposerChoiceOption[] = [];
  @State modelOptions: ComposerModelOption[] = [];
  @State private routingSnapshot: ModelRoutingSnapshot = new ModelRoutingSnapshot();
  @State private routingSession: ModelRoutingSession = new ModelRoutingSession();
  @State private routingBusy: boolean = false;
  private routingTicket: ModelRoutingTicket | null = null;
  /** 被控端 provider:list 的真实目录；为空时才回退 capabilities.availableModels。 */
  /** 提问卡按服务端约束校验失败的提示（requestId → 文案）。 */
  @State askValidationErrors: Map<string, string> = new Map();
  @State providerModelOptions: ComposerModelOption[] = [];
  @State providerModelAgent: string = '';
  /** 被控电脑的目录带远程调用标记：它认得远程 Agent 的位置参数（v1.3.5 D2）。 */
  @State remoteAgentLocationSupported: boolean = false;
  /** 远程目录每次变化递增，驱动模型列表与当前模型重算。 */
  @State remoteAgentRevision: number = 0;
  private initialReceivedCatalogKey: string = '';
  private receivedCatalogPushKey: string = '';
  private remoteAgentDevices: RemoteAgentDevice[] = [];
  private remoteAgentCatalogList: RemoteAgentCatalog[] = [];
  private remoteOptionsKey: string = '';
  private remoteOptionsCache: ComposerModelOption[] = [];
  @State modelVisibilityOverrides: Map<string, boolean> = new Map();
  @State effortOptions: ComposerChoiceOption[] = [];
  @State fastModeCapability: boolean = false;
  /** 模型浮窗可以浏览其它 Agent 的能力目录；选中后走真实 agent-switch RPC。 */
  @State modelAgentTab: string = '';
  @State alternateModelOptions: ComposerModelOption[] = [];
  @State alternateEffortOptions: ComposerChoiceOption[] = [];
  @State alternateFastModeCapability: boolean = false;
  @State private orcaRelocationSupported: boolean = false;
  @State private remoteWorkerRelocationSupported: boolean = false;
  private modelCapabilityReads: Map<string, Promise<Object | undefined>> = new Map<string, Promise<Object | undefined>>();
  @State private remoteModelWindowRebuildSupported: boolean = false;
  @State sessionAgentSwitchSupported: boolean = false;
  /** 被控端公开的 pending intent；仅用于提示，不提前改任务行的 agent/model。 */
  @State pendingAgentSwitchIntent: SessionAgentSwitchIntent | null = null;
  @State usageLimitWaitState: UsageLimitWaitState = new UsageLimitWaitState();
  @State contextRpcBusy: boolean = false;
  @State goalState: GoalModeState | null = null;
  @State goalObjective: string = '';
  @State goalMaxTurns: string = '';
  @State goalBudgetTokens: string = '';
  @State goalNoProgressLimit: string = '3';
  @State goalActionBusy: boolean = false;
  @State recentPickerController: PickerController = new PickerController();
  private permissionModeBeforePlan: string = 'default';
  private composerCapabilitiesGeneration: number = 0;
  private providerCatalogGeneration: number = 0;
  private agentSwitchReadGeneration: number = 0;
  private agentSwitchWriteGeneration: number = 0;
  private agentSwitchConfirmed: boolean = false;
  /** 历史图片：ref.url → 可加载的 OSS URL（懒解析 + 缓存）。 */
  @State @Watch('syncPreview') imageSources: Map<string, string> = new Map();
  @State @Watch('syncPreview') localImagePreviews: Map<string, string> = new Map();
  @State userImageSizes: Map<string, UserImageNaturalSize> = new Map();
  @State @Watch('syncPreview') imageStates: Map<string, RemoteMediaViewState> = new Map();
  private interruptedImages: Map<string, () => void> = new Map();
  private messageGalleries: WeakMap<Object, string[]> = new WeakMap<Object, string[]>();
  private markdownGalleries: Map<number, string[]> = new Map();
  private imageResolutions: Map<string, Promise<string>> = new Map();
  private ossUrlCache: Map<string, string> = new Map();
  /** 全屏预览中的图片 URL（空 = 无预览）。 */
  @State previewResolved: string[] = [];
  @State previewFailures: boolean[] = [];
  @State previewImages: string[] = [];
  private previewRefs: RemoteImageRef[] = [];
  private previewStart: number = 0;
  @State filePreviewOpen: boolean = false;
  @State filePreviewTitle: string = '';
  @State filePreviewPath: string = '';
  @State filePreviewDownloadRaw: string = '';
  @State filePreviewMimeType: string = '';
  @State filePreviewText: string = '';
  @State private filePreviewTruncated: boolean = false;
  @State private filePreviewPages: TextPreviewPages | null = null;
  @State filePreviewImageUrl: string = '';
  @State filePreviewMediaUrl: string = '';
  @State filePreviewStatus: string = 'idle';
  @State filePreviewError: string = '';
  @State fileShareError: ResourceStr = '';
  @State fileShareBusy: boolean = false;
  private filePreviewGeneration: number = 0;
  private remoteFileService: RemoteFileService = new RemoteFileService();
  /** 挂起的交互请求（Permission / Ask User / Plan Review）。 */
  @State pendingInteractions: PendingInteraction[] = [];
  /** Ask User 草稿的页面级响应式快照；Store 的普通 Map 本身不会触发 ArkUI 局部重绘。 */
  @State private minimizedAskId: string = '';
  @State private askSheetHeight: number = 0;
  @State private askHeadingHeight: number = 0;
  @State private askSwitcherHeight: number = 0;
  @State askDraftSnapshots: Map<string, AskUserDraft> = new Map();
  @State issueDraftSnapshots: Map<string, IssueConfirmDraft> = new Map();
  @State issueEditingRequestId: string = '';
  /** 多卡时只展示一个 active request；新快照优先保留用户正在处理的卡。 */
  @State activeInteractionRequestId: string = '';
  /** 历史提问卡里展开的补答草稿，按消息 key 区分。 */
  @State askFollowUpDrafts: Map<string, AskFollowUpDraft> = new Map();
  @State askFollowUpBusyKey: string = '';
  /** requestId → 补答状态，读回已加载消息与待发队列里的确定性 clientId。 */
  @State askFollowUpIndex: Map<string, AskUserFollowUpEntry> = new Map();
  private askFollowUpSignature: string = '';
  /** 高风险 Permission 首击只进入确认态；同一 request 的第二击才真正提交。 */
  @State armedPermissionRequestId: string = '';
  @State armedPermissionAction: string = '';
  @State armedPermissionFingerprint: string = '';
  /** 当前设备是否关闭远程控制（只读提示）。 */
  @State deviceDisabled: boolean = false;
  @State private ownerSlow: boolean = false;
  @State private confirmedOwnerOffline: boolean = false;
  @State private remoteControlsUnavailable: boolean = false;
  @State private moveReadOnlyNotice: string = '';
  /** 活动工作组的实时计时基准；与 Mobile 每 500ms 刷新一次。 */
  @State messageClockNowMs: number = Date.now();
  @State workClockNowMs: number = Date.now();
  private workClockTimer: number = -1;
  /** 服务端生成指标；只有明确可靠且仍在生成时才显示 tok/s。 */
  @State turnStartedAtMs: number = 0;
  @State turnSideTaskRunning: boolean = false;
  @State turnRetryPhase: string = '';
  @State turnRetryProgress: string = '';
  @State generationOutputTokens: number = 0;
  @State generationDurationMs: number = 0;
  @State generationActive: boolean = false;
  @State generationReliable: boolean = true;

  private isCurrentPageLifecycle(generation: number): boolean {
    return generation === this.pageLifecycleGeneration && !this.leavingDetailPage && this.paneActive;
  }

  private openReadingPosition(target: string): void {
    const app = AppServices.instance;
    this.readingPosition = recentTaskReadingPositions.open(app.catalogOwnerScope, this.deviceId,
      this.sessionId, this.paneMessageRevision, this.readingPane);
    this.restoreReadingPending = !!this.readingPosition.anchor;
    this.readingPosition.begin(target);
    this.openingAtBottom = this.readingPosition.fresh;
    this.listUntouched = this.readingPosition.fresh;
    if (this.readingPosition.fresh) {
      app.messages.prepareLatestWindow(this.deviceId, this.sessionId, this.residentCacheLease);
    }
  }

  private onReadingVisitChanged(): void {
    if (!this.detailMounted || !this.paneMessageRevision) return;
    this.closeQuestionReading();
    this.messageFocusGeneration++;
    this.messageFocusLoadStarted = false;
    this.focusedMessageClientId = '';
    this.cachedReadingAnchor = '';
    this.openReadingPosition(this.takeSplitMessage?.() || this.paneMessageClientId);
    this.loadingOlder = false;
    this.historyAnchorRestoreGeneration++;
    this.pendingHistoryAnchorRestore = undefined;
    if (this.readingPosition.fresh) this.paneResumePending = false;
    this.initialScrolled = false;
    this.initialScrollGeneration++;
    this.followScrollGeneration++;
    this.followScrollScheduled = false;
    this.followScrollTrailingRequested = false;
    this.anchoredReplyKey = '';
    this.explicitReplyBottomKey = '';
    this.historyLastAttemptCursor = '';
    this.historyReviewIntent = false;
    this.followingLatest = !this.restoreReadingPending;
    if (this.paneActive) {
      this.readingPosition.fresh = false;
      this.refreshItems();
    }
  }

  @State private callAvailable: boolean = false;
  @State private replyReadable: boolean = false;
  @State private readingReply: string = '';
  private callKey: string = '';
  private questionBridge: string = '';

  private callTarget(): VoiceTarget {
    const target = new VoiceTarget();
    target.deviceId = this.deviceId;
    target.sessionId = this.sessionId;
    target.botId = this.teammate?.id ?? this.session()?.companionId ?? '';
    target.title = this.sessionTitle();
    return target;
  }

  private refreshCall(): void {
    const target = this.callTarget();
    const key = this.detailMounted && this.paneActive && !this.deviceDisabled && this.teammateOnline
      && !AppServices.instance.isSharedTaskPeer(this.deviceId) && !this.session()?.groupSourced
      ? JSON.stringify([target.deviceId, target.sessionId, target.botId]) : '';
    if (key === this.callKey) return;
    this.callKey = key;
    this.callAvailable = false;
    this.replyReadable = false;
    if (!key) return;
    void AppServices.instance.voiceCall.probe(target).then((data: Record<string, Object>) => {
      if (this.callKey !== key) return;
      this.callAvailable = data['available'] === true;
      this.replyReadable = data['readAloud'] === true;
    }).catch(() => {});
  }

  private matchesCall(state: VoiceState): boolean {
    return state.target.deviceId === this.deviceId && state.target.sessionId === this.sessionId;
  }

  private leaveCallTarget(): void {
    const call = AppServices.instance.voiceCall;
    this.callKey = '';
    if (this.matchesCall(call.state)) {
      if (this.questionBridge) call.setQuestion();
      if (call.state.messageId) void call.end();
    }
    this.questionBridge = '';
  }

  private syncCallQuestion(): void {
    const call = AppServices.instance.voiceCall;
    const item = this.pendingInteractions[this.activeInteractionIndex()];
    if (!this.matchesCall(call.state) || call.state.messageId || !this.paneActive || !this.detailMounted) {
      this.questionBridge = '';
      return;
    }
    const key = item?.kind === 'ask_user_question' ? item.requestId : '';
    if (this.questionBridge === key) return;
    this.questionBridge = key;
    if (!key) { call.setQuestion(); return; }
    call.setQuestion((text: string): void => {
      const question = this.pendingInteractions[this.activeInteractionIndex()];
      if (question?.requestId !== key || this.interactionBusy(question) || this.protectedAskBusyId === key || !text.trim()) return;
      const options = this.askOptions(question);
      if (!options.length) this.updateAskCustomInput(question, text.trim());
      else {
        const normalize = (value: string): string => value.normalize('NFKC').toLowerCase().replace(/\s+/g, '');
        const value = normalize(text);
        const exact = options.filter((option: string): boolean => normalize(option) === value);
        const matches = exact.length ? exact : options.filter((option: string): boolean =>
          normalize(parseRecommendedOptionLabel(option).displayLabel) === value);
        if (matches.length > 1) return;
        const ordinal = /^(?:选|選|选择|選擇)?第?([一二三四五六七八九十]|\d+)(?:个|個|项|項)?$/.exec(value);
        const index = ordinal ? Number(ordinal[1]) || '一二三四五六七八九十'.indexOf(ordinal[1]) + 1 : 0;
        const answer = matches[0] || options[index - 1];
        if (!answer) return;
        const draft = this.mutableAskDraft(question);
        if (!this.askMultiSelect(question)) {
          draft.selectedLabels = [answer];
          if (!this.canSupplementAsk(question)) draft.customInput = '';
        } else if (!draft.selectedLabels.includes(answer)) draft.selectedLabels.push(answer);
        this.saveAskDraft(question, draft);
        this.onAskAnswerEdited(question);
      }
      this.submitAskQuestion(question);
    });
  }

  private readableId(): string {
    const m = this.messageActionItem()?.message;
    return m?.role === 'assistant' && m.turnCompleted && !m.isStreaming && (this.replyReadable || this.readingReply === m.clientId)
      ? m.clientId : '';
  }

  private taskCopy(key: string): string {
    return this.getUIContext().getHostContext()!.resourceManager.getStringByNameSync(key);
  }

  private onPaneActiveChanged(): void {
    const wasReadingQuestion = this.questionReadingSection !== null;
    if (!this.paneActive) {
      this.focusFullScreenInput = false;
      this.closeUsageDetails();
      this.closeTeam();
      this.modelPickerRequested = false;
      this.leaveCallTarget();
      this.closeQuestionNavigator();
      this.closeQuestionReading();
      if (this.questionFocusAtTop) {
        this.readingPosition.target = '';
        this.questionFocusAtTop = false;
      }
    }
    else { this.refreshCall(); this.syncCallQuestion(); this.backgroundDirty = true; void this.loadBackgroundTasks(); }
    if (!this.paneActive) {
      AppServices.instance.tasks.holdUnread(this.deviceId, this.sessionId, false);
      this.taskReadDwell.stop();
      this.memoryEntry = undefined;
      this.sideChatBusy = false; this.sideChatLoadGeneration++;
      this.invalidatePageVoice();
    }
    if (!this.detailMounted || this.leavingDetailPage) return;
    this.syncArchiveSelection();
    this.paneActivationRevision += 1;
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) AppServices.instance.sharedTasks?.setTaskVisible(this.paneActive);
    if (this.paneActive) {
      this.paneResumePending = this.initialLoadResolved && !this.readingPosition.fresh;
      this.readingPosition.fresh = false;
      this.restoreReadingPending = !!this.readingPosition.anchor;
      this.initialScrolled = false;
      if (this.initialLoadResolved) this.refreshItems();
      this.refreshNewSessionCreation();
      this.incomingHandoff = false; this.incomingImportBusy = false;
      if (!this.incomingDraftRestored) this.restoreComposerDraft(); else {
        this.resumeQueueEdit();
        this.updateDraftSync();
        void this.consumeIncomingShare();
      }
      return;
    }
    this.closeDraftSync();
    if (!wasReadingQuestion) this.saveReadingPosition();
    this.pageLifecycleGeneration += 1;
    this.itemsRefreshGeneration += 1;
    this.itemsRefreshScheduled = false;
    this.initialScrollGeneration += 1;
    this.followScrollGeneration += 1;
    this.followScrollScheduled = false;
    this.followScrollTrailingRequested = false;
    this.initialLoadGeneration += 1;
    this.messageFocusGeneration += 1;
    this.messageFocusLoadStarted = false;
    this.historyAnchorRestoreGeneration += 1;
    this.pendingHistoryAnchorRestore = undefined;
    this.initialScrollSettling = false;
    this.loadingOlder = false;
    this.listTouchActive = false;
    this.taskPlanBackfillPending = false;
    this.sending = false;
    this.queueBusy = false;
    this.contextRpcBusy = false;
    this.sessionActionBusy = false;
    this.sessionTitleGenerating = false;
    this.goalActionBusy = false;
    this.messageActionBusyId = '';
    this.fileShareBusy = false;
    this.closeContextSheet();
    this.restoreComposerFocusOnSheetDisappear = false;
    this.composerPaletteGeneration += 1;
    this.composerPaletteMode = '';
    this.sessionActionOpen = false;
    this.sessionTreeOpen = false;
    this.sessionTreeGeneration += 1;
    // 下面这些标记由请求的 finally 按页面 / 面板代次清理；隐藏已递增代次，旧请求不会再清，
    // 必须在这里复位，否则切回后分支面板、指令候选与队列横幅会一直处于忙碌态。
    this.sessionTreeSwitchingId = '';
    this.sessionTreeLoading = false;
    this.composerPaletteLoading = false;
    this.tailBannerBusy = false;
    if (this.accountUsageRefreshTimer >= 0) clearTimeout(this.accountUsageRefreshTimer);
    this.accountUsageRefreshTimer = -1;
    this.messageActionItemKey = '';
    this.subagentDetailKey = '';
    this.previewImages = [];
    this.previewResolved = [];
    this.previewFailures = [];
    this.previewRefs = [];
    this.closeFilePreview();
    this.cancelConversationShare();
    this.imageQueue.cancelPicking();
    this.fileQueue.cancelPicking();
    this.editMaintenance('');
    this.suspendQueueEdit();
    this.collapseComposerSurface();
    // 恢复时 refreshItems 会按流式状态重新启动计时。
    this.stopWorkClock();
    this.syncLocalSendReveal();
    if (this.inputQueueActivated) {
      AppServices.instance.inputQueue.deactivateSession(this.deviceId, this.sessionId);
      this.inputQueueActivated = false;
    }
    if (this.interactionSessionActivated) {
      AppServices.instance.interactions.deactivateSession(this.deviceId, this.sessionId);
      this.interactionSessionActivated = false;
    }
    this.sessionSyncStarted = false;
    this.sessionOpenResolved = false;
    void AppServices.instance.messages.closeSession(this.sessionId, this.deviceId);
  }

  private presentationScope(): TaskPresentationScope {
    const scope = new TaskPresentationScope();
    scope.lifecycleGeneration = this.pageLifecycleGeneration;
    scope.accountEpoch = AppServices.instance.auth.sessionEpoch;
    scope.accountId = AppServices.instance.auth.cacheAccountId;
    scope.deviceId = this.deviceId;
    scope.sessionId = this.sessionId;
    return scope;
  }

  private isCurrentPresentationScope(scope: TaskPresentationScope): boolean {
    return this.isCurrentPageLifecycle(scope.lifecycleGeneration)
      && scope.accountEpoch === AppServices.instance.auth.sessionEpoch
      && scope.accountId === AppServices.instance.auth.cacheAccountId
      && scope.deviceId === this.deviceId && scope.sessionId === this.sessionId;
  }

  private syncMessagePresentationSources(): void {
    this.sourceDeviceNames = AppServices.instance.tasks.messageSourceDeviceNames;
    this.sourceDeviceDirectoryLoaded = AppServices.instance.tasks.messageSourceDirectoryLoaded;
    this.sourceViewerDeviceId = AppServices.instance.client.getDeviceId();
    const accountKey = JSON.stringify([AppServices.instance.auth.cacheAccountId, AppServices.instance.auth.sessionEpoch]);
    if (this.presentationAccountKey !== accountKey) {
      this.closeUsageDetails();
      this.closeTeam();
      this.presentationAccountKey = accountKey;
      this.expandedOrcaCards = [];
      this.messageActionItemKey = '';
      this.sentMessageChipCache.clear();
    }
  }

  @StorageProp(VOICE_INPUT_ENABLED_KEY) @Watch('onVoiceInputPreferenceChanged')
  private voiceInputEnabled: boolean = VOICE_SETTING_DEFAULT;
  @StorageProp(VOICE_END_CUE_KEY) @Watch('onVoiceEndCuePreferenceChanged')
  private voiceEndCueAllowed: boolean = VOICE_SETTING_DEFAULT;
  private askVoiceFeedback?: NativeVoiceFeedback;
  private askVoiceFeedbackTiming = new VoiceFeedbackTiming();
  private askVoiceController = new TextInputController();

  private onVoiceEndCuePreferenceChanged(): void {
    if (!this.voiceEndCueAllowed) this.askVoiceFeedback?.invalidate();
  }

  private onVoiceInputPreferenceChanged(): void {
    if (!this.voiceInputEnabled) this.cancelPageVoice();
  }

  @State private voicePhase: VoicePhase = VoicePhase.Idle;
  @State private voiceElapsedMs: number = 0;
  @State private voicePreview: VoiceDraftPreview | undefined = undefined;
  @State private voicePermissionDenied: boolean = false;
  @State private voiceAskId: string = '';
  private askVoiceSelectionKey: string = '';
  private askVoiceSelectionText: string = '';
  private askVoiceSelectionStart: number = -1;
  private askVoiceSelectionEnd: number = -1;
  @State private canRetryVoice: boolean = false;
  @State private canUndoVoice: boolean = false;
  private voiceDictation: boolean = false;
  private voiceEditDictation: boolean = false;

  private editingComposerMessage(): boolean {
    return !!(this.editingQueueClientId || this.editingMessageClientId);
  }

  private noteComposerDictation(value: boolean): void {
    if (this.editingComposerMessage()) this.voiceEditDictation = value;
    else this.voiceDictation = value;
  }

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
  private voiceStartText: string = '';
  private voiceSelectionStart: number = -1;
  private voiceSelectionEnd: number = -1;

  private onVoicePaneIdentityChanged(): void {
    if ((this.paneDeviceId && this.paneDeviceId !== this.deviceId)
      || (this.paneSessionId && this.paneSessionId !== this.sessionId)) {
      this.invalidatePageVoice();
    }
  }

  private cancelPageVoice(preserve: boolean = true): void {
    this.afterVoiceInsert = undefined;
    this.voiceRun.cancel(preserve);
    this.askVoiceFeedback?.invalidate();
    this.askVoiceFeedbackTiming = new VoiceFeedbackTiming();
    this.voiceAskId = '';
    this.voicePermissionDenied = false;
    this.voicePhase = VoicePhase.Idle;
    this.voiceElapsedMs = 0;
  }

  private startComposerVoice(): void {
    if (this.voiceRun.active()) return;
    const app = AppServices.instance;
    const scope = this.presentationScope();
    const voiceScope = this.voiceScopeGeneration;
    const current = (): boolean => voiceScope === this.voiceScopeGeneration
      && this.paneActive && this.isCurrentPresentationScope(scope)
      && app.appInForeground && app.voiceInputPreferences.canUseVoice(app.auth.isLoggedIn);
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (!context || !current()) return;
    this.composerSurfaceVisible = true;
    const original = this.input;
    const queueEdit = this.editingQueueClientId;
    const messageEdit = this.editingMessageClientId;
    const owns = (): boolean => this.deviceId === scope.deviceId && this.sessionId === scope.sessionId
      && app.auth.sessionEpoch === scope.accountEpoch && this.editingQueueClientId === queueEdit
      && this.editingMessageClientId === messageEdit;
    const known = this.voiceStartText === original && this.voiceSelectionStart >= 0;
    const range = new VoiceDraftRange(original, known ? this.voiceSelectionStart : original.length,
      known ? this.voiceSelectionEnd : original.length);
    this.voiceAskId = '';
    const host = scope.deviceId;
    const language = i18n.System.getSystemLanguage();
    const insertion = new VoiceLearningInsertion();
    const recovery = new VoiceRecoveryCallbacks();
    recovery.changed = (retry: boolean, undo: boolean): void => {
      this.canRetryVoice = retry;
      this.canUndoVoice = undo;
    };
    recovery.draft = (): string => this.input;
    recovery.restore = (text: string): void => this.applyComposerTextChange(text);
    recovery.replaceHistory = (from: string, to: string): void => {
      void replaceVoiceHistory(host, from, to, current).catch((): void => {});
    };
    const live = new VoiceLiveDraft(range, original, (): string => this.input, owns,
      (preview: VoiceDraftPreview | undefined): void => { this.voicePreview = preview; },
      (text: string): void => this.applyComposerTextChange(text));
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
        if (state.phase === VoicePhase.Done || state.phase === VoicePhase.Cancelled || state.phase === VoicePhase.Error) {
          const resume = this.afterVoiceInsert;
          this.afterVoiceInsert = undefined;
          if (!send && current()) resume?.();
        }
      }, (text: string): void => {
        const beforeVoiceInsert = this.input;
        const result = range.insert(text);
        this.applyComposerTextChange(result);
        this.composerSurfaceVisible = true;
        if (this.input !== result) return;
        if (text.trim() && result !== beforeVoiceInsert) this.noteComposerDictation(true);
        insertion.draft = result;
        insertion.refinedText = text;
        insertion.start = range.insertionStart(text);
        insertion.end = insertion.start + text.length;
        insertion.uiLanguage = language;
        void recordVoiceHistory(host, text, current).catch((): void => {});
      }, (active: () => boolean) => loadVoiceContext(host, range.beforeCursor, range.afterCursor, active), recovery, live);
  }

  private projectVoiceState(state: VoiceSnapshot): void {
    if (this.voiceAskId) {
      const context = this.getUIContext().getHostContext();
      if (context !== undefined) {
        this.askVoiceFeedback ??= new NativeVoiceFeedback(context);
        this.askVoiceFeedbackTiming.update(state.phase, state.elapsedMs, this.voiceEndCueAllowed, this.askVoiceFeedback);
      }
    }
    this.voicePhase = state.phase;
    this.voiceElapsedMs = state.elapsedMs;
    if (state.phase === VoicePhase.Error && state.failure !== VoiceFailure.Permission) {
      this.getUIContext().getPromptAction().showToast({ message: state.failure === VoiceFailure.Empty ?
        $r('app.string.voice_empty_transcript') : $r('app.string.voice_recognition_failed') });
    }
    this.voicePermissionDenied = state.phase === VoicePhase.Error && state.failure === VoiceFailure.Permission;
  }

  aboutToAppear(): void {
    this.voiceBackgroundRelease = AppServices.instance.registerBackgroundRelease(() => {
      this.taskReadDwell.stop();
      this.invalidatePageVoice();
    });
    this.unsubs.push(AppServices.instance.onCatalogRevoked((device: string): void => {
      if (device === this.deviceId) this.retireCatalogs();
    }));
    this.unsubs.push(AppServices.instance.minuteClock.subscribe((now: number): void => { this.messageClockNowMs = now; }));
    let catalogOwner = AppServices.instance.catalogOwnerScope;
    this.unsubs.push(AppServices.instance.onStatus((status: string): void => {
      if (catalogOwner !== AppServices.instance.catalogOwnerScope) {
        catalogOwner = AppServices.instance.catalogOwnerScope;
        this.retireCatalogs();
      }
      if (status !== 'online') this.markCatalogOffline();
      else if (this.catalogWasOffline) {
        this.requestCatalogRefresh();
      }
    }));
    this.pickerFavoriteUnsubscribe = AppServices.instance.onModulePush((device: string, channel: string,
      payload: Object | undefined): void => {
      if (channel === 'app-foreground') {
        this.wallForeground = payload === true;
        if (this.wallForeground) {
          this.syncTaskRead();
          this.retryExpiredCatalog();
        }
      }
      if (channel === 'app-network-unavailable') this.syncDeviceAccess();
      if (channel === 'app-network-unavailable' || (device === this.deviceId &&
        (channel === 'link-opened' || channel === 'link-closed'))) this.syncCloudStall();
      if (device === this.deviceId && (channel === 'maker:model-catalog:changed' || channel === 'maker:provider:changed')) {
        this.requestCatalogRefresh(channel === 'maker:model-catalog:changed');
      }
      if (device !== this.deviceId) return;
      if (channel === 'link-closed') this.markCatalogOffline();
      if (channel === 'link-opened') {
        this.interruptedImages.forEach((resume: () => void): void => resume());
        if (this.catalogWasOffline) this.requestCatalogRefresh();
      }
      if (channel === 'maker:model-favorites:changed' && this.composerModelPopupOpen && !this.pickerFavoritesBusy) {
        void this.refreshPickerFavorites();
      }
      if (channel === 'maker:session-credential-switch-failed' && this.isCurrentPageLifecycle(this.pageLifecycleGeneration)) {
        const outcome = recordOrEmpty(payload);
        const reason = outcome['reason'];
        if (outcome['sessionId'] === this.sessionId && (reason === 'apply-failed' || reason === 'rollback-failed')) {
          const retained = reason === 'apply-failed' && outcome['previousSettingsRetained'] === true;
          uiToast(this.getUIContext(), this.v12String(retained
            ? 'task_credential_switch_settings_retained' : 'task_credential_switch_failed'));
        }
      }
    });
    this.registerComposerBack?.((): boolean => {
      if (this.previewImages.length > 0) {
        this.closeImagePreview();
        return true;
      }
      if (this.mermaidViewerSource.length > 0) {
        this.mermaidViewerSource = '';
        return true;
      }
      if (this.activePaneSheet().length > 0) {
        if (this.activePaneSheet() === 'teammate') this.teammateSettingsBackSignal += 1;
        else this.closePaneSheet();
        return true;
      }
      if (this.dismissActiveComposerPicker()) return true;
      if (this.filePreviewOpen) {
        this.closeFilePreview();
        return true;
      }
      if (!this.searchOpen || this.fullScreenInput) return false;
      this.closeSearch();
      return true;
    });
    this.pageLifecycleGeneration += 1;
    this.unsubs.push(AppServices.instance.modelRouting.onChanged((): void => {
      this.routingSnapshot = AppServices.instance.modelRouting.snapshot(this.deviceId);
      this.routingSession = AppServices.instance.modelRouting.sessionSnapshot(this.deviceId, this.sessionId);
    }));
    this.leavingDetailPage = false;
    this.sending = false;
    this.queueBusy = false;
    this.contextRpcBusy = false;
    this.sessionActionBusy = false;
    this.goalActionBusy = false;
    this.messageActionBusyId = '';
    this.fileShareBusy = false;
    this.filePreviewGeneration += 1;
    this.filePreviewOpen = false;
    this.filePreviewStatus = 'idle';
    this.filePreviewText = '';
    this.filePreviewTruncated = false;
    this.releaseFilePreviewPages();
    this.filePreviewImageUrl = '';
    this.filePreviewMediaUrl = '';
    this.filePreviewError = '';
    this.sessionTreeLoading = false;
    this.sessionTreeSwitchingId = '';
    this.composerPaletteLoading = false;
    this.pendingModelSelectionKey = '';
    this.stopWorkClock();
    this.turnStartedAtMs = 0;
    this.turnSideTaskRunning = false;
    this.turnRetryPhase = '';
    this.turnRetryProgress = '';
    this.generationOutputTokens = 0;
    this.generationDurationMs = 0;
    this.generationActive = false;
    this.generationReliable = true;
    // 截图需要页面自己的 UIContext；离页时清空，避免服务持有已销毁的 UI 树。
    this.shareService.attachUiContext(this.getUIContext());
    if (this.shareSelectionUnsubscribe !== undefined) {
      this.shareSelectionUnsubscribe();
      this.shareSelectionUnsubscribe = undefined;
    }
    this.shareSelection.exit();
    this.shareSelectionActive = false;
    this.shareSelectionCount = 0;
    this.shareSelectionRevision = this.shareSelection.revision();
    this.shareSelectionBusy = false;
    this.shareSelectionUnsubscribe = this.shareSelection.onChanged(() => {
      this.shareSelectionActive = this.shareSelection.isActive();
      this.shareSelectionCount = this.shareSelection.count();
      this.shareSelectionRevision = this.shareSelection.revision();
    });
    // 退后台同样收口分享，避免位图与临时文件在后台继续占用。
    this.shareBackgroundRelease = AppServices.instance.registerBackgroundRelease(
      (): void => this.cancelConversationShare());
    this.imageQueue.onChanged = (images: ComposerImage[]): void => {
      this.composerImages = images;
      this.syncDraftTray();
      this.persistComposerAttachments();
    };
    this.imageQueue.onPickingChanged = (picking: boolean): void => {
      this.pickingImages = picking;
    };
    this.imageQueue.allowDirect = true;
    this.fileQueue.allowDirect = true;
    this.imageQueue.targetDevice = () => this.deviceId;
    this.fileQueue.targetDevice = () => this.deviceId;
    this.fileQueue.deferLargeUploads = (): boolean => this.syncedDraft?.established === true;
    this.imageQueue.isBusy = (): boolean => this.sending;
    this.imageQueue.occupiedByOtherAttachments = (): number => this.fileQueue.files.length;
    this.fileQueue.onChanged = (files: ComposerFile[]): void => {
      this.composerFiles = files;
      this.syncDraftTray();
      this.persistComposerAttachments();
    };
    this.fileQueue.onPickingChanged = (picking: boolean): void => {
      this.pickingFiles = picking;
    };
    this.fileQueue.isBusy = (): boolean => this.sending;
    this.fileQueue.occupiedByOtherAttachments = (): number => this.imageQueue.images.length;
    this.imageQueue.cancelPicking();
    this.fileQueue.cancelPicking();
    const params = recordOrEmpty(router.getParams());
    this.deviceId = this.paneDeviceId.length > 0
      ? this.paneDeviceId
      : readStr(params, 'deviceId');
    this.sessionId = this.paneSessionId.length > 0
      ? this.paneSessionId
      : readStr(params, 'sessionId');
    this.paneAccountEpoch = AppServices.instance.auth.sessionEpoch;
    this.attachmentDraftOwner = this.currentAttachmentDraftOwner();
    this.registerSplitContent?.(this);
    this.composerInputId = taskComposerInputId(this.paneAccountEpoch, this.deviceId, this.sessionId);
    this.detailMounted = true;
    this.unsubs.push(AppServices.instance.voiceCall.subscribe((state: VoiceState): void => {
      this.readingReply = this.matchesCall(state) ? state.messageId : '';
      this.syncCallQuestion();
    }));
    this.refreshCall();
    this.residentCacheLease = AppServices.instance.messages.retainResidentSession(this.deviceId, this.sessionId);
    this.cachedReadingAnchor = '';
    this.openReadingPosition(this.takeSplitMessage?.() || initialTaskPaneMessage(
      this.isEmbeddedDetailPane() || this.collabEmbedded, this.paneMessageClientId, readStr(params, 'message')));
    this.readingPosition.fresh = false;
    this.subagentDetailKey = '';
    this.focusedMessageClientId = '';
    this.shownTaskCreationSource = undefined;
    this.tailHiddenErrorClientIds = [];
    this.tailInterruptAcked = false;
    this.tailBannerBusy = false;
    this.messageFocusGeneration += 1;
    this.messageFocusLoadStarted = false;
    this.sessionSyncStarted = false;
    this.inputQueueActivated = false;
    this.leavingDetailPage = false;
    this.creationDraftHandoffDone = false;
    this.leavingForCreationEdit = false;
    this.sideChatClosed = false; this.sideChatPending = false;
    this.workerCreateOpen = false;
    this.closeTeam();
    this.closeQuestionNavigator();
    this.closeQuestionReading();
    this.questionFocusAtTop = false;
    this.sideChatBusy = false;
    this.sideChatSupportsChildId = false; this.sideChatLoadGeneration++;
    this.newSessionCreationStatus = '';
    this.newSessionCreationError = '';
    this.newSessionCreationClientId = '';
    this.newSessionRecovery = new NewSessionRecoveryPresentation();
    this.creationModelRecovery = false;
    this.sendTail.review();
    this.initialScrolled = false;
    this.initialScrollSettling = true;
    this.initialScrollGeneration += 1;
    this.followScrollGeneration += 1;
    this.followScrollScheduled = false;
    this.followScrollTrailingRequested = false;
    this.taskReadDwell.reset();
    this.initialLoadGeneration += 1;
    this.sessionOpenResolved = false;
    this.initialLoadResolved = false;
    this.showInitialSync = false;
    this.followingLatest = true;
    this.anchoredReplyKey = '';
    this.explicitReplyBottomKey = '';
    this.expandedDispatchReplies = [];
    this.memoryEntry = undefined;
    this.hasNewMessages = false;
    this.visibleStartIndex = 0;
    this.visibleEndIndex = -1;
    this.listTouchStartY = 0;
    this.listTouchActive = false;
    this.listTouchPulledDown = false;
    this.listTouchPushedUp = false;
    this.hasOlderMessages = false;
    this.historyReviewIntent = false;
    this.initialHistoryAutofillRemaining = INITIAL_HISTORY_AUTOFILL_PAGES;
    this.historyLastAttemptCursor = '';
    this.historyAnchorRestoreGeneration += 1;
    this.pendingHistoryAnchorRestore = undefined;
    this.agentSwitchConfirmed = false;
    this.pendingAgentSwitchIntent = null;
    this.retireCatalogs();
    this.composerCapabilitiesGeneration += 1;
    this.composerToolbarReady = false;
    this.composerDocument = emptyComposerDocument();
    this.input = '';
    this.voiceDictation = false;
    this.composerFocused = false;
    this.composerSurfaceVisible = false;
    this.composerBlurGeneration += 1;
    this.imageSources = new Map();
    this.markdownGalleries.clear();
    this.localImagePreviews = new Map();
    this.imageStates = new Map();
    this.imageResolutions.clear();
    this.interruptedImages.clear();
    this.sentInlineTokenCache.clear();
    this.sentMessageChipCache.clear();
    this.sentInlineTokenSeq = -1;
    this.syncMessagePresentationSources();
    this.syncTeammate();
    this.refreshWallMotion();
    this.unsubs.push(AppServices.instance.cloudChat.onChanged(() => this.syncCloudHome()));
    this.unsubs.push(AppServices.instance.onReachability((): void => this.syncDeviceAccess()));
    this.unsubs.push(AppServices.instance.onStatus(() => {
      this.syncDeviceAccess();
      if (this.memoryEntry !== undefined && !this.memoryEntryScopeActive()) this.memoryEntry = undefined;
      if (this.memoryEntry !== undefined) this.syncMemoryEntryOnline();
      this.updateDraftSync();
      this.syncMessagePresentationSources();
      this.syncTeammate();
      this.syncTaskRead();
    }));
    this.unsubs.push(AppServices.instance.auth.onChanged(() => {
      if (this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch) {
        this.memoryEntry = undefined;
        this.retireCatalogs();
        this.invalidatePageVoice();
        this.closeDraftSync();
      }
      this.syncMessagePresentationSources();
      this.syncTeammate();
    }));
    this.unsubs.push(AppServices.instance.companionReplyTargetPreference.onChanged((): void => {
      if (this.isTeammateConversation() || this.session()?.source === 'bot') this.scheduleItemsRefresh();
    }));
    this.unsubs.push(AppServices.instance.teammateRoster.onSnapshotChanged((device: string) => {
      if (device === this.deviceId) this.syncTeammate();
    }));

    this.unsubs.push(AppServices.instance.messages.onChanged((textSessions?: ReadonlySet<string>) => {
      if (textSessions === undefined) this.backgroundDirty = true;
      if (textSessions === undefined || textSessions.has(this.sessionId)) this.scheduleItemsRefresh();
    }));
    void this.loadBackgroundTasks();
    this.refreshItems();

    // 输入队列由应用级 Store 持有；页面仅镜像展示并触发操作。
    this.unsubs.push(AppServices.instance.inputQueue.onChanged(() => {
      const previous = this.queueBubbles;
      this.refreshQueueState();
      this.cancelMissingQueueEdit();
      if (this.reconcilingDeliveredClientIds) return;
      if (previous.length > this.queueBubbles.length) this.refreshItems();
      else this.scheduleItemsRefresh();
    }));
    this.refreshQueueState();

    // 交互确认：先镜像已有本地状态；远端快照由 session sync guard 统一放行。
    this.unsubs.push(AppServices.instance.interactions.onChanged(() => {
      this.syncPendingInteractions();
      if (this.armedPermissionRequestId.length > 0
        && !this.pendingInteractions.some((item: PendingInteraction) =>
          item.requestId === this.armedPermissionRequestId)) {
        this.clearArmedPermission();
      }
    }));
    this.syncPendingInteractions();

    // 撤权检查：设备关闭远程控制时只读。
    this.unsubs.push(AppServices.instance.tasks.onChanged(() => {
      this.syncSafetyRetry();
      this.syncSessionTitle();
      this.syncTeammate();
      this.syncTeam();
      this.syncMessagePresentationSources();
      this.syncDeviceAccess();
      if (this.memoryEntry !== undefined) this.syncMemoryEntryOnline();
      this.updateDraftSync();
      this.syncTaskMoveNotice();
      this.syncCatalogPresence();
      this.syncMessageCount();
      this.syncComposerContextState();
      this.refreshNewSessionCreation();
      this.syncTaskRead();
    }));
    this.syncSessionTitle();
    this.syncDeviceAccess();
    this.syncTaskMoveNotice();
    this.syncMessageCount();
    this.syncComposerContextState();

    // 目标模式走 session topic 推送；普通任务放行后再补拉一次快照。
    this.unsubs.push(AppServices.instance.goals.onChanged(() => {
      this.goalState = AppServices.instance.goals.getState(this.sessionId, this.deviceId);
    }));
    this.unsubs.push(AppServices.instance.remoteAgentCatalogs.onChanged(() => this.syncRemoteAgentCatalogs()));
    this.unsubs.push(AppServices.instance.modelDisplayNames.onRestored((): void => { this.modelNamesRevision += 1; }));
    this.goalState = AppServices.instance.goals.getState(this.sessionId, this.deviceId);
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) AppServices.instance.sharedTasks?.setTaskVisible(this.paneActive);
    this.restoreComposerDraft();
    if (AppServices.instance.incomingComposer) this.unsubs.push(AppServices.instance.incomingComposer.onChanged((): void => {
      if (!this.incomingImportBusy) void this.consumeIncomingShare();
    }));

    this.unsubs.push(AppServices.instance.newSessionCreations.onChanged(() => {
      this.refreshNewSessionCreation();
    }));
    this.refreshNewSessionCreation();
    if (this.onStartupPositioned && this.itemsRefreshScheduled) this.refreshItems();
  }

  aboutToDisappear(): void {
    if (!this.collabEmbedded) AppServices.instance.teammateRoster.leaveTopic(this.deviceId, this.sessionId);
    this.closeUsageDetails();
    AppServices.instance.tasks.holdUnread(this.deviceId, this.sessionId, false);
    this.taskReadDwell.stop();
    this.readMessageListMounted = false;
    this.invalidatePageVoice();
    this.closeDraftSync();
    if (this.paneActive) this.saveReadingPosition();
    this.closeQuestionReading();
    this.voiceBackgroundRelease?.();
    this.voiceBackgroundRelease = undefined;
    this.pickerFavoriteUnsubscribe?.();
    this.pickerFavoriteUnsubscribe = undefined;
    this.pickerRefreshRevision += 1;
    this.registerSplitContent?.(undefined);
    this.registerComposerBack?.(undefined);
    this.detailMounted = false;
    this.leaveCallTarget();
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) AppServices.instance.sharedTasks?.setTaskVisible(false);
    if (this.routingTicket !== null) AppServices.instance.modelRouting.cancel(this.routingTicket);
    this.routingTicket = null;
    if (this.accountUsageRefreshTimer >= 0) clearTimeout(this.accountUsageRefreshTimer);
    this.accountUsageRefreshTimer = -1;
    this.pageLifecycleGeneration += 1;
    this.leavingDetailPage = true;
    this.endArchiveSelection();
    this.sending = false;
    this.queueBusy = false;
    this.contextRpcBusy = false;
    this.sessionActionBusy = false;
    this.goalActionBusy = false;
    this.messageActionBusyId = '';
    this.fileShareBusy = false;
    this.filePreviewGeneration += 1;
    this.filePreviewOpen = false;
    this.filePreviewStatus = 'idle';
    this.filePreviewText = '';
    this.filePreviewTruncated = false;
    this.releaseFilePreviewPages();
    this.filePreviewImageUrl = '';
    this.filePreviewMediaUrl = '';
    this.filePreviewError = '';
    // 页面销毁必须收口分享：释放 PixelMap、临时文件与面板订阅，并解绑 UIContext。
    this.shareService.release();
    this.shareService.attachUiContext(undefined);
    this.sharePreviewOpen = false;
    if (this.shareSelectionUnsubscribe !== undefined) {
      this.shareSelectionUnsubscribe();
      this.shareSelectionUnsubscribe = undefined;
    }
    this.shareSelection.exit();
    this.shareSelectionActive = false;
    this.shareSelectionCount = 0;
    this.shareSelectionBusy = false;
    this.subagentDetailKey = '';
    this.memoryEntry = undefined;
    this.imageQueue.cancelPicking();
    this.fileQueue.cancelPicking();
    this.remoteFileService.release();
    if (this.shareBackgroundRelease !== undefined) {
      this.shareBackgroundRelease();
      this.shareBackgroundRelease = undefined;
    }
    // ArkUI 返回栈可能在下一次进入同一路由前短暂复用上一帧；离页时先同步收口
    // TextArea 的焦点与展开态，避免已发送文本随旧 Composer 节点闪现。
    this.collapseComposerSurface();
    this.itemsRefreshGeneration += 1;
    this.itemsRefreshScheduled = false;
    this.initialScrollGeneration += 1;
    this.followScrollGeneration += 1;
    this.followScrollScheduled = false;
    this.followScrollTrailingRequested = false;
    this.initialLoadGeneration += 1;
    this.messageFocusGeneration += 1;
    this.historyAnchorRestoreGeneration += 1;
    this.pendingHistoryAnchorRestore = undefined;
    this.loadingOlder = false;
    this.listTouchActive = false;
    this.agentSwitchReadGeneration += 1;
    this.agentSwitchWriteGeneration += 1;
    this.retireCatalogs();
    this.composerCapabilitiesGeneration += 1;
    this.composerToolbarReady = false;
    this.initialScrollSettling = false;
    this.restoreComposerFocusOnSheetDisappear = false;
    this.closeContextSheet();
    this.sessionActionOpen = false;
    this.sessionTreeOpen = false;
    this.sessionTreeGeneration += 1;
    this.composerPaletteGeneration += 1;
    this.composerPaletteMode = '';
    this.composerDraftGeneration += 1;
    if (this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch) {
      void AppServices.instance.composerDrafts.flush(this.sessionId, this.deviceId);
    }
    this.editMaintenance('');
    this.suspendQueueEdit();
    if (this.inputQueueActivated && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch) {
      AppServices.instance.inputQueue.deactivateSession(this.deviceId, this.sessionId);
      this.inputQueueActivated = false;
    }
    if (this.interactionSessionActivated && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch) {
      AppServices.instance.interactions.deactivateSession(this.deviceId, this.sessionId);
      this.interactionSessionActivated = false;
    }
    this.stopWorkClock();
    this.stopLocalSendReveal();
    for (const u of this.unsubs) {
      u();
    }
    this.unsubs = [];
    if (this.residentCacheLease > 0) {
      AppServices.instance.messages.releaseResidentSession(this.residentCacheLease);
      this.residentCacheLease = 0;
    }
    if (this.sessionSyncStarted && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch) {
      void AppServices.instance.messages.closeSession(this.sessionId, this.deviceId);
    }
  }

  private refreshNewSessionCreation(): void {
    if (this.sideChatClosed) return;
    const failure = AppServices.instance.newSessionCreations.takeOrcaFailure(this.deviceId, this.sessionId);
    if (failure) uiToast(this.getUIContext(), this.taskCopy('v160_task_team_failure') + failure);
    const task = AppServices.instance.newSessionCreations.getTask(this.sessionId);
    const side = this.session();
    this.sideChatPending = side?.source === 'side-chat' && side.pendingLocalCreation;
    if (this.sideChatPending && side !== undefined) {
      this.newSessionCreationStatus = side.sideChatCreationError ? 'create-failed' : 'running';
      this.newSessionCreationError = side.sideChatCreationError ? this.v12String(side.sideChatCreationError) : '';
      return;
    }
    this.newSessionCreationStatus = task?.status ?? '';
    this.newSessionCreationError = task?.error ?? '';
    this.newSessionCreationClientId = task?.firstMessageClientId ?? '';
    this.newSessionRecovery = AppServices.instance.newSessionCreations.getRecoveryPresentation(this.sessionId);
    if (task?.status === 'enqueue-failed' && !this.creationDraftHandoffDone) {
      this.handoffFailedFirstMessage(task);
    }
    if (!this.leavingForCreationEdit
      && !AppServices.instance.newSessionCreations.shouldBlockSessionSync(this.sessionId)) {
      this.startSessionSyncOnce();
    }
  }

  private syncPendingInteractions(): void {
    const sorted = sortPendingInteractions(
      AppServices.instance.interactions.getPending(this.sessionId, this.deviceId));
    this.pendingInteractions = sorted;
    if (this.voiceAskId.length > 0 && !sorted.some((item: PendingInteraction): boolean => item.requestId === this.voiceAskId)) {
      this.cancelPageVoice();
    }
    const askDraftSnapshots: Map<string, AskUserDraft> = new Map();
    const issueDraftSnapshots: Map<string, IssueConfirmDraft> = new Map();
    for (let i = 0; i < sorted.length; i++) {
      if (sorted[i].kind === 'ask_user_question') {
        const draft = AppServices.instance.interactions.readAskDraft(sorted[i].requestId, this.deviceId, this.sessionId);
        if (draft !== null) askDraftSnapshots.set(sorted[i].requestId, draft);
      } else if (sorted[i].kind === 'issue_confirm') {
        const draft = AppServices.instance.interactions.readIssueDraft(sorted[i].requestId, this.deviceId, this.sessionId);
        if (draft !== null) issueDraftSnapshots.set(sorted[i].requestId, draft);
      }
    }
    this.askDraftSnapshots = askDraftSnapshots;
    this.issueDraftSnapshots = issueDraftSnapshots;
    let activeExists = false;
    for (let i = 0; i < sorted.length; i++) {
      if (sorted[i].requestId === this.activeInteractionRequestId) {
        activeExists = true;
        break;
      }
    }
    if (!activeExists) {
      this.activeInteractionRequestId = sorted.length > 0 ? sorted[0].requestId : '';
    }
    this.syncCallQuestion();
  }

  private activeInteractionIndex(): number {
    for (let i = 0; i < this.pendingInteractions.length; i++) {
      if (this.pendingInteractions[i].requestId === this.activeInteractionRequestId) return i;
    }
    return this.pendingInteractions.length > 0 ? 0 : -1;
  }

  private selectPendingInteraction(requestId: string): void {
    if (requestId === this.activeInteractionRequestId) return;
    if (this.voiceAskId) this.cancelPageVoice();
    this.activeInteractionRequestId = requestId;
    this.syncCallQuestion();
    this.clearArmedPermission();
  }

  private isCreationBlockingRemoteOps(): boolean {
    return shouldBlockNewSessionRemoteOperation(
      this.session()?.pendingLocalCreation === true,
      this.newSessionCreationStatus,
    );
  }

  private handoffFailedFirstMessage(task: NewSessionCreationTask): void {
    this.creationDraftHandoffDone = true;
    const current = composerDocumentProjectedText(this.composerDocument);
    let restored = task.firstMessageText;
    if (current.trim().length > 0) {
      restored = restored.length > 0 ? `${restored}\n\n${current}` : current;
    }
    this.setComposerDocument(reconcileComposerProjectedText(this.composerDocument, restored));
    const recoveredImages = this.imageQueue.restoreReady(task.firstMessageImages);
    const recoveredFiles = this.fileQueue.restoreReady(task.firstMessageFiles);
    const missingAttachments = task.firstMessageImages.length - recoveredImages
      + task.firstMessageFiles.length - recoveredFiles;
    this.error = missingAttachments > 0
      ? `${task.error}；有 ${missingAttachments} 个附件因数量上限未恢复`
      : task.error;
    AppServices.instance.newSessionCreations.finishDraftHandoff(this.sessionId);
  }

  /** 创建完成后只启动一次详情页的完整远端同步。 */
  private startSessionSyncOnce(): void {
    if (!this.paneActive || this.sessionSyncStarted || this.deviceId.length === 0 || this.sessionId.length === 0
      || this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch) return;
    this.sessionSyncStarted = true;
    const inputQueue = AppServices.instance.inputQueue;
    inputQueue.activateSession(this.deviceId, this.sessionId);
    this.inputQueueActivated = true;
    const row = this.session();
    if (row !== undefined && (row.source === 'side-chat' || row.sideChatPromoted)
      && !row.pendingLocalCreation) {
      inputQueue.restoreCreationFollowers(this.deviceId, this.sessionId);
      if (inputQueue.shouldDeferNewInput(this.sessionId)) inputQueue.enableDeferredDispatch(this.deviceId, row);
    }
    AppServices.instance.interactions.activateSession(this.deviceId, this.sessionId);
    this.interactionSessionActivated = true;
    void inputQueue.refreshThenPumpConnection(this.deviceId, this.sessionId);
    void AppServices.instance.interactions.refreshPending(this.deviceId, this.sessionId);
    void AppServices.instance.goals.refresh(this.deviceId, this.sessionId);
    void this.loadComposerCapabilities();
    if (this.paneResumePending) this.resumeResidentSession();
    else this.beginInitialLoad();
  }

  private resumeResidentSession(): void {
    const generation = this.initialLoadGeneration;
    AppServices.instance.messages.openSession(this.deviceId, this.sessionId).then(() => {
      if (generation !== this.initialLoadGeneration || !this.paneActive) return;
      this.refreshItems();
      if (this.sendTail.active) this.followLatestSoon();
    });
  }

  private pluginActionText(messages: Record<string, Object>, fallback: string): string {
    const lang = AppConfig.locale;
    const engine = AppServices.instance.pluginEngines.find(this.currentAgentDeviceId() || this.deviceId, this.composerEngineProvider());
    const text = readStr(messages, lang) || readStr(messages, lang.split('-')[0]) || fallback;
    return engine ? engine.name + (/^(zh|ja)/.test(lang) ? '：' : ': ') + text : text;
  }

  private stopLocalSendReveal(): void {
    if (this.localSendRevealTimer >= 0) clearTimeout(this.localSendRevealTimer);
    this.localSendRevealTimer = -1;
  }

  private syncLocalSendReveal(): void {
    this.stopLocalSendReveal();
    const now = Date.now();
    const hidden: string[] = [];
    let delay = 0;
    if (this.paneActive) {
      for (const item of this.queueBubbles) {
        const remaining = AppServices.instance.inputQueue.localSendStatusDelay(item.clientId, now);
        if (remaining === 0) continue;
        hidden.push(item.clientId);
        delay = delay === 0 ? remaining : Math.min(delay, remaining);
      }
    }
    if (hidden.join() !== this.localSendHiddenIds.join()) this.localSendHiddenIds = hidden;
    if (delay > 0) {
      this.localSendRevealTimer = setTimeout((): void => {
        this.localSendRevealTimer = -1;
        this.syncLocalSendReveal();
      }, delay);
    }
  }

  private localSendStatusHidden(item: PendingQueueBubble): boolean {
    return item.phase !== 'failed' && item.phase !== 'unsent' && item.phase !== 'editing'
      && !this.isCreateFailureBubble(item) && this.localSendHiddenIds.includes(item.clientId);
  }

  private refreshQueueState(): void {
    const projection = AppServices.instance.inputQueue.getProjection(this.sessionId, this.deviceId);
    const bubbles = AppServices.instance.inputQueue.getBubbles(this.sessionId, this.deviceId);
    const previousCount = this.queueBubbles.length;
    this.queueBubbles = bubbles.filter((item: PendingQueueBubble): boolean => item.phase !== 'settling');
    this.syncLocalSendReveal();
    if (previousCount !== this.queueBubbles.length && this.sendTail.active) this.followLatestSoon();
    this.syncCloudStall();
    if (this.selectedQueueClientId && !this.queueBubbles.some((row: PendingQueueBubble): boolean =>
      row.clientId === this.selectedQueueClientId && (row.phase === 'queued' || row.phase === 'paused'))) {
      this.selectedQueueClientId = '';
    }
    this.reconcileMessageEdit();
    this.queueExecutionPaused = isExecutionPaused(projection);
    this.queuePaused = isQueueEffectivelyPaused(projection);
    this.heldQueueCount = allHeldCount(projection);
    this.queuePauseBanner = shouldShowQueuePauseBanner(projection);
    this.queueNetworkRecoveryWaiting = projection.networkRecoveryWaiting;
    const recovery = !this.queueNetworkRecoveryWaiting && hasPendingModelRecovery(projection.autoResumePending);
    const contextOverflow = isAgentContextOverflow(projection.error, projection.errorReason);
    const session = this.session();
    const provider = !projection.error || session === undefined ? '' : this.effectiveProviderId(session);
    const guidance = agentErrorGuidance(projection.error, projection.errorReason, provider, projection.networkRecoveryWaiting,
      projection.queuedModelUnavailable);
    const policyRefusal = projection.errorReason === 'acp-policy-refusal';
    this.queueChangeModel = !policyRefusal && (projection.queuedModelUnavailable || guidance === 'v171_targetModelWindowUnverified'
      || guidance === 'v171_remoteModelCatalogStale' || guidance === 'v171_remoteModelCatalogUnchecked');
    const previousError = this.queueProjectionError;
    this.queueProjectionError = recovery ? '' : contextOverflow ? this.v12String(guidance)
      : projection.errorReason === 'acp-auth-required' && AppServices.instance.pluginEngines.find(this.deviceId, this.composerEngineProvider())?.pluginOwnLogin
        ? this.v12String('v162_boundByokPluginSignIn').replace('{{plugin}}', AppServices.instance.pluginEngines.find(this.deviceId, this.composerEngineProvider())?.name ?? '')
      : projection.errorReason === 'acp-action-required' ? this.pluginActionText(projection.actionMessages, projection.error)
      : projection.piRestoreTimeoutQueued ? this.v12String('v151_pi_restore_timeout_queued')
      : this.piContextReselectionError(projection.error, projection.errorReason)
        ? this.v12String('v151_pi_context_reselect')
      : guidance ? this.agentErrorGuidanceText(guidance, provider, projection.error, projection.toolLoop)
      : isRemoteBusyMessage(projection.error) ? this.v12String('v132_remote_busy') : projection.error;
    if (previousError !== this.queueProjectionError || this.queueTailRecoveryId !== projection.tailRecoveryId) this.waitDetailsExpanded = false;
    this.queueErrorRetryText = recovery || policyRefusal || contextOverflow || guidance === 'v151_companion_model_required'
      ? '' : projection.errorRetryText;
    this.queueTailRecoveryId = projection.tailRecoveryId;
    this.queueRecoveryClientId = projection.recoveryClientId;
    this.queueTailRecoveryAction = projection.tailRecoveryAction;
    this.queueCanContinueError = !recovery && !policyRefusal && !contextOverflow && guidance !== 'v151_companion_model_required'
      && projection.canContinueAfterError
      && projection.pendingQueue.length === 0 && !projection.queueAbortPending
      && !projection.credentialSwitchWaiting
      && !bubbles.some((item: PendingQueueBubble): boolean => item.phase === 'settling');
    this.queueCredentialWaiting = projection.credentialSwitchWaiting;
    this.queueCredentialBlockedCount = projection.credentialSwitchBlockedBy.length;
    this.queueAbortPending = projection.queueAbortPending;
    this.usageLimitWaitState = AppServices.instance.inputQueue.getUsageLimitWaitState(this.sessionId, this.deviceId);
    this.queueInteractionLocked = hasBlockingQueueInteractionLock(projection);
    this.syncSafetyRetry();
  }

  private safetyRetry: SafetyRetry = new SafetyRetry();
  @State private safetyStatus: string = '';

  private syncSafetyRetry(): void {
    const projection = AppServices.instance.inputQueue.getProjection(this.sessionId, this.deviceId);
    const live = !!projection.error && isProviderSafetyRefusalError(projection.error, projection.errorReason);
    const tail = projection.error ? null : this.tailPresentation();
    const session = this.session();
    const binding = this.routingSession.binding;
    const surface = this.sessionStreaming || this.tailContinuationInFlight() ? ''
      : live ? 'live' : tail?.safetyRefusal ? 'tail' : '';
    this.safetyStatus = this.safetyRetry.sync(JSON.stringify([this.deviceId, this.sessionId, this.pageLifecycleGeneration,
      session?.activeTurnStartedAt]), session?.model ?? '', surface, live ? projection.errorInstanceId : '',
      live ? projection.errorPersistId : tail?.clientId ?? '', projection.recoveryClientId, projection.tailRecoveryId,
      binding?.pendingSwitch ? binding.routeId : '', this.contextRpcBusy || this.routingBusy);
  }

  private chooseSafetyModel(): void {
    this.syncSafetyRetry();
    if (this.safetyStatus !== 'refused' || this.queueActionBlocked()) return;
    this.openComposerControlPopup('model');
    if (this.composerModelPopupOpen) this.safetyRetry.arm();
  }

  private finishSafetySwitch(captured: Object | null, model: string, ticket: ModelRoutingTicket | null): void {
    if (!captured) return;
    this.syncSafetyRetry();
    const surface = this.safetyRetry.accept(captured, model, ticket?.routeId ?? '');
    this.syncSafetyRetry();
    if (!surface || this.queueActionBlocked() || this.sessionStreaming) return;
    if (surface === 'tail') this.continueSessionTail();
    else if (this.queueErrorRetryText) this.retryQueueError(this.queueTailRecoveryId, true, this.queueRecoveryClientId);
    else this.continueQueueError();
  }

  private queueContextOverflow(): boolean {
    const projection = AppServices.instance.inputQueue.getProjection(this.sessionId, this.deviceId);
    return isAgentContextOverflow(projection.error, projection.errorReason);
  }

  private queueActionBlocked(): boolean {
    return this.queueBusy || this.isCreationBlockingRemoteOps() || this.deviceDisabled
      || this.queueAbortPending || this.queueInteractionLocked;
  }

  private async cancelUsageLimitWait(): Promise<void> {
    if (!this.usageLimitWaitState.canCancel || this.queueActionBlocked()) return;
    const lifecycle = this.pageLifecycleGeneration;
    try {
      await AppServices.instance.inputQueue.cancelUsageLimitWait(this.deviceId, this.sessionId);
    } catch (_error) {
      if (this.isCurrentPageLifecycle(lifecycle)) {
        uiToast(this.getUIContext(), this.v12String('v132_usage_limit_cancel_failed'));
      }
    }
  }

  /**
   * 首次取数延迟 200ms 再显形。Mobile 的本地历史通常瞬时返回，不应闪一下
   * loading；慢链路才显示“正在同步”，空结果则稳定落到“暂无消息”。
   */
  private beginInitialLoad(): void {
    const generation = this.initialLoadGeneration;
    setTimeout(() => {
      if (generation === this.initialLoadGeneration
        && !this.initialLoadResolved
        && this.items.length === 0) {
        this.showInitialSync = true;
      }
    }, 200);
    AppServices.instance.messages.openSession(this.deviceId, this.sessionId).then(() => {
      if (generation !== this.initialLoadGeneration) return;
      this.refreshItems();
    });
  }

  private syncDeviceAccess(): void {
    const app = AppServices.instance;
    const shared = app.isSharedTaskPeer(this.deviceId);
    this.deviceDisabled = shared ? !app.client.hasScopedPeer(this.deviceId)
      : app.tasks.remoteControlDecisionFor(this.deviceId) === false;
    const connectionReady = !app.localNetworkUnavailable && app.client.getStatus(this.deviceId) === 'online';
    this.confirmedOwnerOffline = connectionReady && !shared && app.tasks.confirmedComputerOffline(this.deviceId);
    this.ownerSlow = connectionReady && !shared && !this.confirmedOwnerOffline && app.isDeviceSlow(this.deviceId);
    this.remoteControlsUnavailable = !connectionReady || this.confirmedOwnerOffline;
  }

  private isEmbedded(): boolean {
    return !this.standaloneDetail && this.paneDeviceId.length > 0 && this.paneSessionId.length > 0;
  }

  private mountReadingList(): void {
    this.readMessageListMounted = true;
    const restore = this.pendingReadingRestore;
    this.pendingReadingRestore = undefined;
    restore?.();
  }

  private readingRect(row: number): RectResult | undefined {
    try {
      return this.listScroller.getItemRect(row);
    } catch (error) {
      if (error.code !== 100004) throw error as Error;
      return undefined;
    }
  }

  private updateReadingHeight(): void {
    const position = this.readingPosition;
    if (!position.anchor || position.width !== this.messageAreaWidth || !this.readMessageListMounted) return;
    const index = this.renderItemIndexContainingAnchor(position.anchor);
    if (index < 0) return;
    const rect = this.readingRect(this.renderListIndex(index));
    if (rect && rect.height > 0) position.rowHeight = rect.height;
  }

  private handleReadingScroll(state: ScrollState, source: ScrollSource): void {
    if (state !== ScrollState.Idle && source !== ScrollSource.SCROLLER && source !== ScrollSource.SCROLLER_ANIMATION) {
      if (this.passiveRestore) this.onReadingInteraction?.();
      this.readingPosition.anchor = '';
      this.openingAtBottom = false;
      this.widthAnchorPending = false;
      this.pendingReadingRestore = undefined;
      if (this.restoreReadingPending) {
        this.restoreReadingPending = false;
        this.initialScrolled = true;
        this.initialScrollSettling = false;
      }
    }
  }

  private restoreWidthAnchor(width: number, reveal: boolean = true): void {
    const position = this.readingPosition;
    const target = this.renderItemIndexContainingAnchor(position.anchor);
    if (target < 0) return;
    const row = this.renderListIndex(target);
    const rect = this.readingRect(row);
    if (!rect) return;
    if (rect.height === 0) {
      if (!reveal) return;
      this.widthAnchorPending = true;
      this.listScroller.scrollToIndex(row, false, ScrollAlign.START);
      return;
    }
    const offset = position.offsetAt(width, rect.height);
    this.listScroller.scrollBy(0, rect.y - offset);
    position.offset = offset;
    position.width = width;
    position.rowHeight = rect.height;
  }

  private handleMessageAreaChange(_oldArea: Area, newArea: Area): boolean {
    const value = newArea.width;
    const width = typeof value === 'number' ? value : 0;
    const hadWidth = this.messageAreaWidth > 0;
    const widthChanged = Number.isFinite(width) && width > 0 && width !== this.messageAreaWidth;
    if (widthChanged) {
      if (this.questionReadingSection === null && hadWidth && this.paneActive && !this.restoreReadingPending && !this.followingLatest &&
        this.readingPosition.anchor && !this.listTouchActive && this.readMessageListMounted) {
        this.restoreWidthAnchor(width);
      }
      this.messageAreaWidth = width;
    }
    const heightValue = newArea.height;
    const height = typeof heightValue === 'number' ? heightValue : 0;
    const heightChanged = Number.isFinite(height) && height > 0 && height !== this.messageAreaHeight;
    const shrinking = height < this.messageAreaHeight;
    if (heightChanged) this.messageAreaHeight = height;
    if (this.questionReadingSection !== null) return false;
    if (!widthChanged && (!heightChanged || (this.anchoredReplyKey && shrinking))) return false;
    if (this.initialScrolled && this.followingLatest && !this.listTouchActive && !this.loadingOlder && !this.restoreReadingPending) {
      if (widthChanged && hadWidth && !this.followScrollScheduled && !this.sessionStreaming && !this.anchoredReplyKey && !this.initialScrollSettling) {
        const reply = this.latestAnchorableReply();
        if (reply >= 0) this.explicitReplyBottomKey = this.items[reply].key;
      }
      this.anchoredReplyKey = '';
      return true;
    }
    return false;
  }

  private session(): RemoteSession | undefined {
    if (this.deviceId.length === 0) return undefined;
    return AppServices.instance.tasks.findSessionById(this.sessionId, this.deviceId);
  }

  /** 把任务列表的服务端消息总数交给分页 Store，供首窗落地前乐观推断。 */
  private syncMessageCount(): void {
    this.syncArchiveSelection();
    const session = this.session();
    if (session !== undefined && session.messageCount > 0) {
      AppServices.instance.messages.setMessageCount(this.sessionId, session.messageCount, this.deviceId);
    }
    this.hasOlderMessages = AppServices.instance.messages.hasMore(this.sessionId, this.deviceId);
    if (session !== undefined && (session.source === 'side-chat' || session.sideChatPromoted)) {
      const rows = AppServices.instance.messages.getMessages(this.sessionId, this.deviceId);
      if (rows.some((row: RemoteMessage): boolean => Date.parse(row.createdAt) < Date.parse(session.createdAt))) this.hasOlderMessages = false;
    }
  }

  /** sessions:patched 回流计划模式后，保持 Sheet 与桌面端真相一致。 */
  private syncComposerContextState(): void {
    const session = this.session();
    this.recommendationRevision = session?.lastTurnEndedAt ?? 0;
    this.recommendationAgentKind = session !== undefined ? this.agentKindForCapability(session) : "";
    if (session === undefined) {
      return;
    }
    this.planModeEnabled = session.planModeEnabled || session.permissionMode === 'plan';
    if (session.permissionMode.length > 0 && session.permissionMode !== 'plan') {
      this.permissionModeBeforePlan = session.permissionMode;
    }
    if (this.pendingAgentSwitchIntent !== null
      && sessionAgentSwitchIntentApplied(session, this.pendingAgentSwitchIntent)) {
      this.pendingAgentSwitchIntent = null;
    }
  }

  /** Runtime fallback/temporary route is host-owned; Harmony only projects it. */
  private effectiveModelId(session: RemoteSession): string {
    return session.runtimeEffective !== undefined && session.runtimeEffective.model.length > 0
      ? session.runtimeEffective.model : session.model;
  }

  private effectiveProviderId(session: RemoteSession): string {
    return session.runtimeEffective !== undefined
      ? session.runtimeEffective.providerId : session.providerId;
  }

  private effectiveEffort(session: RemoteSession): string {
    return session.runtimeEffective !== undefined
      ? session.runtimeEffective.effort : session.effort;
  }

  private effectiveFastMode(session: RemoteSession): boolean {
    return session.runtimeEffective !== undefined
      ? session.runtimeEffective.fastMode : session.fastMode;
  }

  private effectiveFastTier(session: RemoteSession): string {
    return session.runtimeEffective !== undefined
      ? session.runtimeEffective.fastModeTier : session.fastModeTier;
  }

  private async hostCapabilities(kind: string, generation: number): Promise<Object | undefined> {
    const agents = [kind, 'claude-code', 'pi'];
    for (const agent of agents) {
      if (generation !== this.composerCapabilitiesGeneration) return undefined;
      try {
        const result = await this.invokeContextRpc('maker:get-capabilities', [agent]);
        if (result && typeof result === 'object' && !Array.isArray(result)) return result;
      } catch (error) {
        if (agent === agents[agents.length - 1] || isTransientRemoteError(error as Error)) throw error as Error;
      }
    }
    return undefined;
  }

  private agentKindForCapability(session: RemoteSession): string {
    return session.agentKind === 'cc' ? 'claude-code' : session.agentKind;
  }

  /** 当前会话的模型选中线索：被隐藏的当前模型也必须保留在目录中。 */
  private currentModelSelectionHint(): ModelSelectionHint | undefined {
    const session = this.session();
    if (session === undefined || this.effectiveModelId(session).length === 0) return undefined;
    const hint: ModelSelectionHint = {
      model: this.effectiveModelId(session),
      providerId: this.effectiveProviderId(session),
    };
    return hint;
  }

  private catalogRefresh: CatalogRefreshGate = new CatalogRefreshGate();
  private catalogWasOffline: boolean = false;

  private markCatalogOffline(): void {
    this.catalogWasOffline = true;
    this.pluginPickerGeneration++;
    this.catalogRefresh.reset();
    this.capabilityLease.retain();
    this.providerLease.retain();
    this.composerCapabilitiesGeneration++;
    this.providerCatalogGeneration++;
  }

  @State private catalogPeerOnline: boolean | undefined = undefined;

  private syncCatalogPresence(): void {
    const device = AppServices.instance.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === this.deviceId);
    if (!device) return;
    const previous = this.catalogPeerOnline;
    this.catalogPeerOnline = device.online;
    if (previous === device.online) return;
    if (!device.online) this.markCatalogOffline();
    else if (previous === false && device.remoteControlEnabled) {
      this.catalogWasOffline = true;
      this.requestCatalogRefresh();
    }
  }

  private requestCatalogRefresh(receivedChanged: boolean = false): void {
    const app = AppServices.instance;
    if (receivedChanged && this.paneActive && app.appInForeground && this.currentAgentDeviceId()?.startsWith('share:')) {
      this.receivedCatalogPushKey = this.receivedCatalogEntryKey();
    }
    this.catalogRefresh.request(async (): Promise<void> => {
      const receivedKey = this.receivedCatalogPushKey;
      this.receivedCatalogPushKey = '';
      if (this.detailMounted && this.paneActive && this.catalogPeerOnline !== false && !this.deviceDisabled && app.client.getStatus() === 'online') {
        if (receivedKey && receivedKey === this.receivedCatalogEntryKey() && app.appInForeground
          && this.currentAgentDeviceId()?.startsWith('share:') && !app.isSharedTaskPeer(this.deviceId)
          && !app.remoteAgentCatalogs.hasReceivedCatalogs(this.deviceId)) {
          this.initialReceivedCatalogKey = receivedKey;
          void app.remoteAgentCatalogs.refreshReceived(this.deviceId);
        }
        const reconnect = this.catalogWasOffline;
        this.catalogWasOffline = false;
        if (reconnect && this.composerModelPopupOpen) this.openPickerExtras();
        await this.loadComposerCapabilities();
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

  private modelEntryLocked(): boolean {
    if (this.catalogExpired && !AppServices.instance.isSharedTaskPeer(this.deviceId) && this.session()?.source !== 'bot') return false;
    return this.runtimeRouteLocked();
  }

  private capabilityLease: CatalogDisplayLease = new CatalogDisplayLease();
  private providerLease: CatalogDisplayLease = new CatalogDisplayLease();

  private clearCapabilityDisplay(): void {
    this.remoteModelWindowRebuildSupported = false;
    this.orcaRelocationSupported = false;
    this.remoteWorkerRelocationSupported = false;
    this.permissionOptions = [];
    this.modelOptions = [];
    this.effortOptions = [];
    this.fastModeCapability = false;
    this.planModeSupported = false;
    this.sessionAgentSwitchSupported = false;
    this.modelCapabilityReads.clear();
  }

  private clearProviderDisplay(): void {
    AppServices.instance.pluginEngines.updateBound(this.deviceId, undefined);
    this.modelNameCatalogReady = false;
    this.providerModelOptions = [];
    this.providerModelAgent = '';
    this.pickerCatalogPayload = undefined;
    this.modelVisibilityOverrides = new Map();
    this.remoteAgentLocationSupported = false;
    this.onWorkerSheetCatalogChanged();
  }

  private retireCatalogs(): void {
    this.markCatalogOffline();
    this.catalogPeerOnline = undefined;
    this.catalogWasOffline = false;
    this.capabilityLease.clear();
    this.providerLease.clear();
    this.catalogExpired = false;
  }

  private async loadProviderModelOptions(
    agent: string,
    capabilityGeneration: number = -1,
  ): Promise<void> {
    const requestGeneration = ++this.providerCatalogGeneration;
    const owner = AppServices.instance.moduleScope;
    this.providerLease.begin(JSON.stringify([AppServices.instance.catalogOwnerScope, this.deviceId, agent]));
    const lifecycle = this.pageLifecycleGeneration;
    const sessionId = this.sessionId;
    const current = (): boolean => requestGeneration === this.providerCatalogGeneration
      && owner === AppServices.instance.moduleScope && this.isCurrentPageLifecycle(lifecycle) && this.sessionId === sessionId;
    this.modelNameCatalogFailed = false;
    try {
      const request = new ProviderListOptions();
      request.capabilities = ['provider-logo-kinds-v2'];
      if (!AppServices.instance.client.hasScopedPeer(this.deviceId)) request.capabilities.push('mobile-bound-byok-picker-v1');
      const started = new CatalogReadTime();
      const result = await this.invokeContextRpc('maker:provider:list', [request]);
      if (!current()) return;
      if (capabilityGeneration >= 0
        && capabilityGeneration !== this.composerCapabilitiesGeneration) return;
      if (!this.providerLease.accept(result, started, (timedOut: boolean): void => {
        this.clearProviderDisplay();
        if (timedOut) this.catalogTimedOut();
      })) return;
      this.modelVisibilityOverrides = parseModelVisibilityOverrides(result);
      // Agent 在其他电脑时，当前模型属于那台的目录，不能拿来匹配被控电脑的同名模型。
      const hint = this.currentAgentDeviceId() === null ? this.currentModelSelectionHint() : undefined;
      this.pickerCatalogPayload = result;
      if (!AppServices.instance.client.hasScopedPeer(this.deviceId)) AppServices.instance.pluginEngines.updateBound(this.deviceId, result);
      this.providerModelOptions = parseProviderModelOptions(
        result, agent, this.modelVisibilityOverrides, hint, hint !== undefined);
      if (!this.modelPickerUserMoved && this.composerModelPopupOpen) this.modelPickerPositionPending = true;
      if (this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model')) {
        void this.refreshModelQuotas();
      }
      this.providerModelAgent = hasProviderCatalog(result) ? agent : '';
      this.remoteAgentLocationSupported = remoteAgentLocationSupported(result);
      this.modelNameCatalogReady = true;
      this.onWorkerSheetCatalogChanged();
    } catch (e) {
      if (!current()) return;
      if (capabilityGeneration >= 0
        && capabilityGeneration !== this.composerCapabilitiesGeneration) return;
      this.modelNameCatalogFailed = !isTransientRemoteError(e as Error);
      // 旧被控端没有 provider:list 时保持 capabilities 扁平回退，不影响模型页其它能力。
      const unsupported = providerCatalogUnavailable(e instanceof Error ? e.message : String(e));
      if (catalogAccessDenied(e as Object)) { this.retireCatalogs(); return; }
      if (unsupported) this.providerLease.clear();
      if (!unsupported && this.providerLease.retain()) return;
      if (unsupported || this.providerModelAgent !== agent) this.providerModelOptions = [];
      this.providerModelAgent = unsupported ? '' : agent;
      if (unsupported) this.remoteAgentLocationSupported = false;
    }
  }

  /** 新主机用 planMode.supported；旧主机以 permissionModes 含 plan 兼容。 */
  private async loadComposerCapabilities(): Promise<void> {
    void this.loadForkCapability();
    void this.loadSideChats(true);
    const generation = ++this.composerCapabilitiesGeneration;
    this.modelCapabilityReads.clear();
    const owner = AppServices.instance.moduleScope;
    const session = this.session();
    if (session === undefined) {
      if (generation === this.composerCapabilitiesGeneration) this.composerToolbarReady = true;
      return;
    }
    const kind = isPluginEngineSession(session.agentKind, session.providerId) ? 'codex' : this.agentKindForCapability(session);
    this.capabilityLease.begin(JSON.stringify([AppServices.instance.catalogOwnerScope, this.deviceId, kind]));
    this.composerToolbarReady = this.capabilityLease.retain() || this.catalogExpired;
    try {
      const pluginSession = isPluginEngineSession(session.agentKind, session.providerId);
      // GET_CAPABILITIES describes built-in harnesses. Host-level switch flags
      // are independent of the active ACP engine's own model capabilities.
      const started = new CatalogReadTime();
      const result = pluginSession ? await this.hostCapabilities(kind, generation)
        : await this.invokeContextRpc('maker:get-capabilities', [kind]);
      if (generation !== this.composerCapabilitiesGeneration || owner !== AppServices.instance.moduleScope) return;
      if (result === undefined || result === null || typeof result !== 'object' || Array.isArray(result)) {
        return;
      }
      if (!this.capabilityLease.accept(result, started, (timedOut: boolean): void => {
        this.clearCapabilityDisplay();
        if (timedOut) this.catalogTimedOut();
      })) return;
      const capabilities = result as Record<string, Object>;
      if (!pluginSession) {
        this.permissionOptions = parseChoiceOptions(capabilities['permissionModes'], true);
        this.effortOptions = parseChoiceOptions(capabilities['effortLevels'], false);
        this.modelOptions = parseModelOptions(capabilities['availableModels']);
        this.fastModeCapability = readBool(capabilities, 'hasFastMode', false);
      }
      if (pluginSession) {
        const host = this.currentAgentDeviceId() || this.deviceId;
        await AppServices.instance.pluginEngines.load(host);
        if (generation !== this.composerCapabilitiesGeneration || owner !== AppServices.instance.moduleScope) return;
      }
      await this.loadProviderModelOptions(pluginSession ? 'codex' : this.currentAgentTab(), generation);
      if (generation !== this.composerCapabilitiesGeneration || owner !== AppServices.instance.moduleScope) return;
      if (this.providerLease.active()) this.catalogExpired = false;
      if (pluginSession) {
        const engine = AppServices.instance.pluginEngines.find(this.currentAgentDeviceId() || this.deviceId, session.providerId);
        const model = engine?.models.find((entry: PluginEngineModel) => entry.id === session.model);
        this.permissionOptions = parseChoiceOptions(engine?.permissionModes ?? [], true);
        this.effortOptions = parseChoiceOptions(model?.efforts ?? [], false);
      }
      this.sessionAgentSwitchSupported = readBool(capabilities, 'supportsSessionAgentSwitch', false);
      this.remoteModelWindowRebuildSupported = readBool(capabilities, 'supportsRemoteModelWindowRebuild', false);
      this.sideChatSupportsChildId = readBool(capabilities, 'supportsSideChatChildId', false);
      void this.loadSideChats();
      this.orcaRelocationSupported = readBool(capabilities, 'supportsOrcaAgentRelocation', false);
      this.remoteWorkerRelocationSupported = readBool(capabilities, 'supportsOrcaRemoteWorkerAgentRelocation', false);
      this.modelAgentTab = this.currentAgentTab();
      await this.loadPendingAgentSwitchIntent();
      if (generation !== this.composerCapabilitiesGeneration || owner !== AppServices.instance.moduleScope) return;
      // Agent 已在其他电脑（或挂着换过去的意图）时，按那台的目录显示当前模型。
      this.refreshRemoteAgentCatalogs(this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model'));
      if (this.session()?.permissionMode === 'plan') {
        let rememberedSupported = false;
        for (let i = 0; i < this.permissionOptions.length; i++) {
          if (this.permissionOptions[i].id === this.permissionModeBeforePlan) {
            rememberedSupported = true;
            break;
          }
        }
        if (!rememberedSupported) {
          let fallback = this.permissionOptions.length > 0 ? this.permissionOptions[0].id : 'ask';
          for (let i = 0; i < this.permissionOptions.length; i++) {
            if (this.permissionOptions[i].id === 'ask') {
              fallback = 'ask';
              break;
            }
          }
          this.permissionModeBeforePlan = fallback;
        }
      }
      this.planModeSupported = this.capabilityHasNativePlan(capabilities)
        || this.capabilityHasLegacyPlan(capabilities);
      this.syncComposerContextState();
    } catch (e) {
      if (generation !== this.composerCapabilitiesGeneration || owner !== AppServices.instance.moduleScope) return;
      if (catalogAccessDenied(e as Object)) this.retireCatalogs();
      else if (providerCatalogUnavailable(String(e)) || !this.capabilityLease.retain()) this.capabilityLease.clear();
    } finally {
      if (generation === this.composerCapabilitiesGeneration) {
        this.composerToolbarReady = true;
      }
    }
  }

  private canSwitchSessionAgent(): boolean {
    return !this.runtimeRouteLocked()
      && supportsSessionAgentSwitch(this.session(), this.sessionAgentSwitchSupported);
  }

  /**
   * Agent 在其他电脑时：被控电脑认得远程 Agent 位置才放开模型 / Agent / 档位切换（对齐 Mobile），
   * 否则保持 v1.3.2 的只读防护，不能静默改回本机。SSH 与 Orca 不支持换位置，仍只读。
   */
  private runtimeRouteLocked(): boolean {
    const session = this.session();
    if (AppServices.instance.isSharedTaskPeer(this.deviceId) || session?.source === 'bot') return true;
    if (isOrcaAgentSession(session)) {
      return !supportsSessionAgentSwitch(session, this.sessionAgentSwitchSupported);
    }
    return runtimeRouteNeedsRemoteCatalog(session, this.pendingAgentSwitchIntent) && !this.agentLocationMovable();
  }

  /** Agent 现在所在的电脑；null = 被控电脑。 */
  private currentAgentDeviceId(): string | null {
    const session = this.session();
    if (session === undefined || session.remoteHostId.length > 0 || session.agentDeviceId.length === 0) return null;
    return session.agentDeviceId;
  }

  /** 下一条消息时 Agent 所在的电脑（挂着换位置的意图就按意图）。 */
  private nextAgentDeviceId(): string | null {
    return effectiveAgentDeviceId(this.session(), this.pendingAgentSwitchIntent);
  }

  private optionAgentDeviceId(option: ComposerModelOption): string | null {
    return option.agentDeviceId.length > 0 ? option.agentDeviceId : null;
  }

  /** 能把 Agent 换到其他电脑：被控电脑认得位置参数，且任务支持切换 Agent（对齐 Mobile agentLocationMovable）。 */
  private agentLocationMovable(): boolean {
    return !AppServices.instance.isSharedTaskPeer(this.deviceId)
      && supportsAgentRelocation(this.session(), this.sessionAgentSwitchSupported, this.remoteAgentLocationSupported
        || AppServices.instance.remoteAgentCatalogs.receivedSupported(this.deviceId)
        || (this.currentAgentDeviceId() !== null && isPluginEngineSession(this.composerEngineKind(), this.composerEngineProvider())),
        this.orcaRelocationSupported, this.remoteWorkerRelocationSupported);
  }

  private receivedCatalogEntryKey(): string {
    return JSON.stringify([this.pageLifecycleGeneration, this.deviceId, this.sessionId, AppServices.instance.moduleScope]);
  }

  /**
   * 读其他电脑的远程目录。选择器打开时列出所有可用电脑；否则只读 Agent 当前 / 挂着的那台，
   * 用来显示当前模型。读不到只影响那一台。
   */
  private refreshRemoteAgentCatalogs(pickerOpen: boolean): void {
    const keep: string[] = [];
    const current = this.currentAgentDeviceId();
    const next = this.nextAgentDeviceId();
    if (current !== null) keep.push(current);
    if (next !== null && keep.indexOf(next) < 0) keep.push(next);
    const listAll = pickerOpen && this.agentLocationMovable();
    if (listAll) keep.push(...AppServices.instance.remoteAgentCatalogs.cachedDeviceIds());
    const devices = listAll || keep.length > 0
      ? selectRemoteAgentDevices(AppServices.instance.tasks.deviceList, this.deviceId, keep,
        this.v12String('v134_unnamed_computer'))
        .filter((device: RemoteAgentDevice): boolean => listAll || keep.indexOf(device.deviceId) >= 0)
      : [];
    this.remoteAgentDevices = devices;
    const app = AppServices.instance;
    app.remoteAgentCatalogs.refresh(devices);
    if (!app.isSharedTaskPeer(this.deviceId) && !this.deviceDisabled && this.catalogPeerOnline !== false
      && app.client.getStatus() === 'online') {
      const entryKey = this.receivedCatalogEntryKey();
      const enteringShare = current?.startsWith('share:') === true && this.initialReceivedCatalogKey !== entryKey;
      if (enteringShare) this.initialReceivedCatalogKey = entryKey;
      if ((enteringShare && !app.remoteAgentCatalogs.hasReceivedCatalogs(this.deviceId))
        || (next !== current && next?.startsWith('share:'))
        || (pickerOpen && (this.canSwitchSessionAgent() || keep.some((id: string) => id.startsWith('share:'))))) {
        void app.remoteAgentCatalogs.refreshReceived(this.deviceId);
      }
    }
    this.syncRemoteAgentCatalogs();
  }

  /** 换电脑运行的确认（文案与 Mobile confirmMobileAgentRelocation 一致）；取消 = 什么都不变。 */
  private confirmAgentRelocation(target: string | null, targetName: string, sameAgent: boolean): Promise<boolean> {
    let title = '';
    if (target !== null) {
      title = this.v12String('v135_relocate_title_other', targetName.length > 0 ? targetName : target);
    } else {
      const host = AppServices.instance.tasks.deviceList
        .find((device: PresenceSnapshot): boolean => device.deviceId === this.deviceId)?.deviceName.trim() ?? '';
      title = host.length > 0 ? this.v12String('v135_relocate_title_host', host)
        : this.v12String('v135_relocate_title_host_unnamed');
    }
    // 同引擎优先复制原生记录，跨引擎只能走交接摘要。
    return uiConfirm(this.getUIContext(), uiConfirmCopy(title,
      this.v12String(sameAgent ? 'v135_relocate_message_native' : 'v135_relocate_message'),
      this.v12String('v135_relocate_confirm'), this.v12String('v135_relocate_cancel'), false));
  }

  private syncRemoteAgentCatalogs(): void {
    this.remoteAgentCatalogList = AppServices.instance.remoteAgentCatalogs.catalogs(this.remoteAgentDevices);
    if (!AppServices.instance.isSharedTaskPeer(this.deviceId)) {
      const keep: string[] = [this.currentAgentDeviceId() ?? '', this.nextAgentDeviceId() ?? ''];
      this.remoteAgentCatalogList = this.remoteAgentCatalogList.concat(AppServices.instance.remoteAgentCatalogs.receivedCatalogs(
        this.deviceId, (this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model'))
          && this.agentLocationMovable(), keep,
        (owner: string): string => this.v12String('v142_share_picker_name', owner),
        (label: string, index: number): string => this.v12String('v142_share_picker_numbered', label, index),
        (label: string): string => this.v12String('v142_share_picker_offline', label),
        this.v12String('v142_share_picker_unavailable')));
    }
    this.recordMemberModelNames();
    this.remoteAgentRevision += 1;
    this.onWorkerSheetCatalogChanged();
    if (this.composerModelPopupOpen || (this.contextSheetOpen && this.contextSheetPage === 'model')) {
      void this.refreshModelQuotas();
      this.retryShownShare();
    }
  }

  private recordMemberModelNames(): void {
    for (const worker of this.dispatchWorkers) {
      const remote = this.remoteAgentCatalogList.find((catalog: RemoteAgentCatalog): boolean => catalog.deviceId === worker.deviceId);
      AppServices.instance.modelDisplayNames.record(worker.deviceId, worker.providerId, modelAgentId(worker.agentKind), worker.modelId,
        orcaCatalogModelName(remote?.payload, worker.agentKind, worker.providerId, worker.modelId));
    }
  }

  private shownShareCatalog(): RemoteAgentCatalog | undefined {
    if (this.remoteAgentRevision < 0 || this.pickerModelSearch.trim()) return undefined;
    return this.remoteAgentCatalogList.find((catalog: RemoteAgentCatalog): boolean => catalog.deviceId.startsWith('share:')
      && this.pickerSourceFilter.startsWith('[' + JSON.stringify(catalog.deviceId) + ','));
  }

  private retryShownShare(): void {
    const share = this.shownShareCatalog();
    if (share === undefined || share.deviceId !== this.pickerRetriedShare) this.pickerRetriedShare = '';
    if (share === undefined || share.status !== 'error' || !share.recoverable || share.shareHostOffline
      || pluginEngineKey(share.shareProvider) || this.pickerRetriedShare) return;
    this.pickerRetriedShare = share.deviceId;
    void AppServices.instance.remoteAgentCatalogs.retryReceivedShare(this.deviceId, share.deviceId);
  }

  private remoteModelOptions(): ComposerModelOption[] {
    const agent = this.composerAgentKind();
    const hint = this.browsingCurrentAgent() ? this.currentModelSelectionHint() : undefined;
    const current = this.currentAgentDeviceId();
    const key = JSON.stringify([this.remoteAgentRevision, agent, hint?.model ?? '', hint?.providerId ?? '',
      current ?? '']);
    if (key !== this.remoteOptionsKey) {
      this.remoteOptionsKey = key;
      this.remoteOptionsCache = remoteAgentModelOptions(this.remoteAgentCatalogList, agent, hint, current, this.deviceId);
    }
    return this.remoteOptionsCache;
  }

  private agentLocationText(): string {
    const names = new Map<string, string>();
    for (const device of AppServices.instance.tasks.deviceList) names.set(device.deviceId, device.deviceName);
    const location = agentLocationLabel(this.session(), this.pendingAgentSwitchIntent, names);
    return location.length > 0 ? this.v12String('v132_agent_location', location) : '';
  }

  private async loadPendingAgentSwitchIntent(): Promise<void> {
    const session = this.session();
    const generation = ++this.agentSwitchReadGeneration;
    if (session === undefined || session.remoteHostId.length > 0) {
      this.pendingAgentSwitchIntent = null;
      return;
    }
    try {
      const result = await this.invokeContextRpc('maker:get-session-agent-switch-intent', [session.id]);
      if (generation !== this.agentSwitchReadGeneration || this.sessionId !== session.id) return;
      const next = parseSessionAgentSwitchIntent(result);
      this.pendingAgentSwitchIntent = next !== null && sessionAgentSwitchIntentApplied(this.session() ?? session, next)
        ? null : next;
    } catch (e) {
      if (generation !== this.agentSwitchReadGeneration || this.sessionId !== session.id) return;
      // 旧被控端可能没有只读 intent RPC；入口能力仍由 capabilities 决定。
      this.pendingAgentSwitchIntent = null;
    }
  }

  private capabilityHasNativePlan(capabilities: Record<string, Object>): boolean {
    return readBool(readObj(capabilities, 'planMode'), 'supported', false);
  }

  private capabilityHasLegacyPlan(capabilities: Record<string, Object>): boolean {
    const modes = capabilities['permissionModes'];
    if (!Array.isArray(modes)) {
      return false;
    }
    const permissionModes = modes as Object[];
    for (let i = 0; i < permissionModes.length; i++) {
      const mode = permissionModes[i];
      if (mode === 'plan') {
        return true;
      }
      if (mode !== null && typeof mode === 'object' && !Array.isArray(mode)
        && readStr(mode as Record<string, Object>, 'id') === 'plan') {
        return true;
      }
    }
    return false;
  }

  private async invokeContextRpc(channel: string, args: Object[], capabilityDevice: string | undefined = undefined,
    stillActive?: () => boolean): Promise<Object | undefined> {
    if (this.isCreationBlockingRemoteOps()) {
      throw new Error('任务创建完成后才能修改任务设置');
    }
    const hostDevice = this.deviceId;
    const deviceId = capabilityDevice ?? hostDevice;
    const options = new DlInvokeOptions();
    options.channel = channel;
    options.args = args;
    const sessionId = this.sessionId;
    const lifecycle = this.pageLifecycleGeneration;
    const accountId = AppServices.instance.auth.cacheAccountId;
    const route = RelayRoute.instance.generation;
    options.preSend = (): void => {
      if (!this.isCurrentPageLifecycle(lifecycle) || this.deviceId !== hostDevice
        || this.sessionId !== sessionId || RelayRoute.instance.generation !== route || AppServices.instance.auth.cacheAccountId !== accountId) {
        throw new DlError('CANCELLED', 'Task scope changed');
      }
      if (stillActive !== undefined && !stillActive()) throw new DlError('CANCELLED', 'Panel closed');
      if (deviceId === hostDevice && this.remoteControlsUnavailable &&
        (isRuntimeRouteMutation(channel) || channel === 'maker:set-permission-mode' || channel === 'maker:set-plan-mode')) {
        throw new DlError('DEVICE_OFFLINE', this.v12String('v160_device_offline'));
      }
      if (isRuntimeRouteMutation(channel) && this.runtimeRouteLocked()) {
        throw new DlError('CANCELLED', this.v12String('v132_remote_runtime_read_only'));
      }
    };
    await AppServices.instance.openLink(deviceId);
    options.preSend();
    const envelope = await AppServices.instance.client.invoke(deviceId, options);
    if (!this.isCurrentPageLifecycle(lifecycle) || this.deviceId !== hostDevice
      || this.sessionId !== sessionId || RelayRoute.instance.generation !== route || AppServices.instance.auth.cacheAccountId !== accountId) {
      throw new DlError('CANCELLED', 'Task scope changed');
    }
    return unwrapInvokeResult(envelope);
  }

  private invokeFailureText(error: Object | undefined, fallback: string): string {
    if (error instanceof Error && invokeErrorCode(error) === 'MODEL_WINDOW_TARGET_CONTEXT_UNKNOWN') {
      return this.v12String('v151_pi_context_reselect');
    }
    return isRemoteBusyError(error) ? this.v12String('v132_remote_busy') : fallback;
  }

  private async togglePlanMode(): Promise<void> {
    if (this.contextRpcBusy || !this.planModeSupported || this.isCreationBlockingRemoteOps()) {
      return;
    }
    const session = this.session();
    if (session === undefined) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const next = !this.planModeEnabled;
    this.contextRpcBusy = true;
    try {
      const capabilities = await this.capabilitiesRecord();
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (this.capabilityHasNativePlan(capabilities)) {
        await this.invokeContextRpc('maker:set-plan-mode', [session.id, next]);
      } else {
        const mode = next ? 'plan' : this.permissionModeBeforePlan;
        await this.invokeContextRpc('maker:set-permission-mode', [session.id, mode]);
      }
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.planModeEnabled = next;
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), this.invokeFailureText(e, '计划模式更新失败，请重试'));
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
    }
  }

  /** 切换时复查一次能力，避免仅靠页面首次加载的兼容推断走错 RPC。 */
  private async capabilitiesRecord(): Promise<Record<string, Object>> {
    const session = this.session();
    if (session === undefined) {
      return {};
    }
    const result = await this.invokeContextRpc('maker:get-capabilities', [
      this.agentKindForCapability(session),
    ]);
    if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)) {
      return result as Record<string, Object>;
    }
    return {};
  }

  private effectivePermissionMode(): string {
    const session = this.session();
    if (session === undefined) {
      return '';
    }
    return session.permissionMode === 'plan' ? this.permissionModeBeforePlan : session.permissionMode;
  }

  private currentPermissionModeLabel(): string {
    return selectedPermissionModeLabel(this.permissionOptions, this.effectivePermissionMode());
  }

  private currentAgentTab(): string {
    return modelAgentId(this.agentKindForCapability(this.session() ?? new RemoteSession()));
  }

  private composerEngineKind(): string {
    return this.pendingAgentSwitchIntent?.targetAgentKind || this.session()?.agentKind || this.composerAgentKind();
  }

  private composerEngineProvider(): string {
    return this.pendingAgentSwitchIntent?.providerId || this.session()?.providerId || '';
  }

  private composerPluginIcon(): string {
    const provider = this.composerEngineProvider();
    if (!isPluginEngineSession(this.composerEngineKind(), provider)) return '';
    const store = AppServices.instance.pluginEngines;
    return store.find(this.currentAgentDeviceId() || this.deviceId, provider)?.iconDataUrl
      || store.find(this.deviceId, provider)?.iconDataUrl
      || this.pickerPluginRows.find((row: PluginEngine): boolean => row.providerId === provider)?.iconDataUrl || '';
  }

  private composerAgentKind(): string {
    return this.modelAgentTab.length > 0 ? this.modelAgentTab : this.currentAgentTab();
  }

  private browsingCurrentAgent(): boolean {
    return this.modelAgentTab.length === 0 || this.modelAgentTab === this.currentAgentTab();
  }

  private modelCapabilitiesOn(agent: string, location: string | null): Promise<Object | undefined> {
    const app = AppServices.instance;
    const device = location?.startsWith('share:') ? null : location;
    const key = JSON.stringify([app.auth.sessionEpoch, RelayRoute.instance.generation, device || this.deviceId, agent]);
    const cached = this.modelCapabilityReads.get(key);
    if (cached !== undefined) return cached;
    const run = this.invokeContextRpc('maker:get-capabilities', [agent], device ?? undefined).finally((): void => {
      if (this.modelCapabilityReads.get(key) === run) this.modelCapabilityReads.delete(key);
    });
    this.modelCapabilityReads.set(key, run);
    return run;
  }

  private visibleModelOptions(): ComposerModelOption[] {
    const current = this.currentAgentDeviceId();
    if (current !== null && isOrcaAgentSession(this.session()) && !this.agentLocationMovable()) {
      return this.remoteModelOptions().filter((row: ComposerModelOption): boolean => row.agentDeviceId === current);
    }
    if (this.providerModelAgent.length > 0 && this.providerModelAgent === this.composerAgentKind()) {
      const remote = this.remoteModelOptions();
      return remote.length > 0 ? this.providerModelOptions.concat(remote) : this.providerModelOptions;
    }
    return (this.browsingCurrentAgent() ? this.modelOptions : this.alternateModelOptions).concat(this.remoteModelOptions()
      .filter((row: ComposerModelOption): boolean => row.agentDeviceId.startsWith('share:')));
  }

  private visibleEffortOptions(): ComposerChoiceOption[] {
    return this.browsingCurrentAgent() ? this.effortOptions : this.alternateEffortOptions;
  }

  private visibleFastModeCapability(): boolean {
    return this.browsingCurrentAgent() ? this.fastModeCapability : this.alternateFastModeCapability;
  }

  @State private pickerAllProviders: boolean = true;
  @State private pickerSourceFilter: string = MODEL_SOURCE_ALL;
  private pickerRetriedShare: string = '';
  @State private pickerModelSearch: string = '';
  @State private pickerDetails: ComposerModelOption | null = null;
  @State private pickerCatalogPayload: Object | undefined = undefined;
  private memberModelSource: Object | undefined = undefined;
  private readonly memberModelCache: Map<string, string> = new Map();
  @State private pickerFavoriteItems: Object[] = [];
  @State private pickerFavoritesReady: boolean = false;
  @State private pickerFavoritesBusy: boolean = false;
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
    const device = this.deviceId;
    const revision = ++this.pickerRefreshRevision;
    const current = (): boolean => this.composerModelPopupOpen && device === this.deviceId && revision === this.pickerRefreshRevision;
    try {
      const result = await app.modelPickerFavorites(device, 'maker:model-favorites:get', [], current);
      if (current() && Array.isArray(result) && result.length <= 4096) {
        this.pickerFavoriteItems = result as Object[];
        this.pickerFavoritesReady = true;
      }
    } catch (_) {}
  }

  private openPickerExtras(): void {
    this.pickerDetails = null;
    this.pickerFavoriteItems = [];
    this.pickerFavoritesReady = false;
    this.pickerFavoritesBusy = false;
    const device = this.deviceId;
    const app = AppServices.instance;
    const scope = app.moduleScope;
    this.pickerPluginRows = app.pluginEngines.listCached(device);
    const generation = ++this.pluginPickerGeneration;
    const peers: PluginPickerPeer[] = [];
    if (this.agentLocationMovable() && !this.session()?.remoteHostId && !this.session()?.orcaRole && !app.isSharedTaskPeer(device)) {
      for (const deviceRow of app.tasks.deviceList) {
        if (app.isSharedTaskPeer(deviceRow.deviceId) || deviceRow.deviceId.startsWith('share:')) continue;
        const peer = new PluginPickerPeer();
        peer.id = deviceRow.deviceId;
        peer.name = deviceRow.deviceName || deviceRow.deviceId;
        peer.online = deviceRow.online && deviceRow.remoteControlEnabled;
        peers.push(peer);
      }
    }
    void app.pluginEngines.loadPicker(device, peers, (): boolean => this.composerModelPopupOpen
      && generation === this.pluginPickerGeneration && device === this.deviceId && scope === app.moduleScope,
      (rows: PluginEngine[]): void => { this.pickerPluginRows = rows; });
    void this.refreshPickerFavorites();
  }

  private pickerGroups(): ComposerModelGroup[] {
    if (!this.pickerAllProviders) return pickerVisibleGroups(this.groupedModelOptions(),
      this.pickerCurrentProvider()?.key ?? '', false, this.pickerModelSearch);
    return filterGroupsBySource(pickerFavorites(pickerVisibleGroups(groupComposerModelOptions(this.pickerAllOptions()), '', true,
      this.pickerModelSearch), this.pickerFavoriteItems), this.pickerEffectiveSource(), this.deviceId);
  }

  private pickerHostName(): string {
    return AppServices.instance.tasks.deviceList.find((device: PresenceSnapshot): boolean =>
      device.deviceId === this.deviceId)?.deviceName ?? '';
  }

  private currentPickerSourceKey(): string {
    if (isPluginEngineSession(this.composerEngineKind(), this.composerEngineProvider())) {
      const engine = new PluginEngine();
      engine.providerId = this.composerEngineProvider();
      engine.deviceId = this.currentAgentDeviceId() ?? '';
      if (engine.providerId.includes('@')) {
        engine.hostAccount = this.pickerPluginEngines()
          .find((row: PluginEngine): boolean => row.providerId === engine.providerId)?.hostAccount ?? '';
      }
      return pluginSourceKey(engine, this.deviceId);
    }
    const current = this.pickerCurrentProvider()?.options.find((option: ComposerModelOption): boolean =>
      this.modelOptionIsCurrent(option));
    if (current === undefined) return MODEL_SOURCE_ALL;
    return current.providerId || current.pickerHarness ? pickerSourceKey(current, this.deviceId)
      : JSON.stringify([current.agentDeviceId || this.deviceId, this.composerAgentKind(), current.pickerProviderAccount]);
  }

  private pickerSourceTiles(): ModelSourceTile[] {
    const labels = new ModelSourceRailLabels();
    labels.all = this.v12String('v143_ui_source_all');
    labels.favorites = this.v12String('v143_ui_source_favorites');
    labels.smart = this.v12String('v143_ui_source_smart');
    const tiles = modelSourceTiles(pickerComputerSources(this.pickerAllOptions(), this.deviceId, this.pickerHostName()),
      this.pickerPluginEngines().filter((engine: PluginEngine): boolean =>
        !engine.providerId.includes('@')), this.deviceId, this.pickerHostName(),
      this.pickerFavoritesReady && this.pickerFavoriteItems.length > 0,
      (this.routingSnapshot.catalog?.routes.length ?? 0) + (this.routingSnapshot.catalog?.expandedRoutes.length ?? 0) > 0,
      labels);
    return addReceivedShareTiles(tiles, this.remoteAgentCatalogList, this.v12String('v142_share_picker_unavailable'),
      this.v12String('v142_share_share_paused'));
  }

  private pickerEffectiveSource(): string {
    return this.pickerModelSearch.trim() ? MODEL_SOURCE_ALL : this.pickerSourceFilter;
  }

  private pickerSourceQuota(tile: ModelSourceTile): ModelQuotaPresentation {
    if (tile.kind !== 'provider') return new ModelQuotaPresentation();
    const option = this.pickerAllOptions().find((row: ComposerModelOption): boolean =>
      pickerSourceKey(row, this.deviceId) === tile.key && (row.subscription || row.openAiSubscription));
    return option === undefined ? new ModelQuotaPresentation()
      : presentModelQuota(projectModelQuota(option, this.deviceId, this.modelQuotaValues, Date.now(), [],
        modelQuotaCopy(this.getUIContext().getHostContext())));
  }

  private selectPickerSource(key: string): void {
    this.pickerAllProviders = true;
    this.pickerModelSearch = '';
    this.pickerSourceFilter = key;
    this.pickerRetriedShare = '';
    this.retryShownShare();
    this.modelPickerScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
  }

  private pickerAllOptions(): ComposerModelOption[] {
    const options: ComposerModelOption[] = [];
    for (const harness of MODEL_AGENT_KINDS) {
      if (harness !== this.composerAgentKind() && !this.canSwitchSessionAgent()) continue;
      const rows = harness === this.composerAgentKind() ? this.visibleModelOptions()
        : parseProviderModelOptions(this.pickerCatalogPayload, harness, this.modelVisibilityOverrides, undefined, false).concat(
          remoteAgentModelOptions(this.remoteAgentCatalogList, harness, undefined, null, this.deviceId));
      for (const row of rows) {
        row.pickerHarness = harness;
        options.push(row);
      }
    }
    return options;
  }

  private async togglePickerFavorite(option: ComposerModelOption): Promise<void> {
    if (!this.pickerFavoritesReady || this.pickerFavoritesBusy || !option.providerId) return;
    const device = this.deviceId;
    const app = AppServices.instance;
    const scope = app.moduleScope;
    const current = (): boolean => this.composerModelPopupOpen && device === this.deviceId && scope === app.moduleScope;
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

  private pickerFavoriteMutation(option: ComposerModelOption): Record<string, Object> {
    return option.pickerConfigurationId
      ? modelFavoriteMutation(option, option.pickerHarness, option.pickerEffort, option.pickerFast, this.pickerFavoriteItems)
      : modelFavoriteMutation(option, this.composerAgentKind(), this.modelEffortForRow(option), this.modelFastForRow(option),
        this.pickerFavoriteItems);
  }

  private pickerRowFavorite(option: ComposerModelOption): boolean {
    return this.pickerFavoriteMutation(option)['kind'] === 'remove';
  }

  private pickerRowConfigurable(option: ComposerModelOption): boolean {
    return !(this.contextRpcBusy || this.runtimeRouteLocked()) && !option.suspended && option.availability !== 'requires_payment'
      && (!option.pickerHarness || option.pickerHarness === this.composerAgentKind());
  }

  private pickerRowEffortConfigurable(option: ComposerModelOption): boolean {
    return !(this.contextRpcBusy || this.runtimeRouteLocked()) && !option.suspended && option.availability !== 'requires_payment'
      && modelRowEffortConfigurable(option.pickerHarness, this.composerAgentKind(), this.canSwitchSessionAgent());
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
        railLabel: this.v12String('v143_ui_source_rail'),
        railEnabled: !this.contextRpcBusy,
        onSelect: (key: string): void => this.selectPickerSource(key),
      })
    }.width('100%').padding({ bottom: 4 })
  }

  private groupedModelOptions(): ComposerModelGroup[] {
    return groupComposerModelOptions(this.visibleModelOptions());
  }


  private modelOptionIsCurrent(option: ComposerModelOption): boolean {
    if (this.pendingModelSelectionKey.length > 0) {
      return this.pendingModelSelectionKey === this.modelRuntimeKey(option);
    }
    const session = this.session();
    if (session === undefined) return false;
    const intent = this.pendingAgentSwitchIntent;
    const runtimePending = pendingRuntimeModelName(session) ? session.runtimePending?.profile : undefined;
    const agent = intent?.targetAgentKind || runtimePending?.agentKind || this.currentAgentTab();
    if (this.composerAgentKind() !== modelAgentId(agent)
      || option.id !== (intent?.model ?? runtimePending?.model ?? this.effectiveModelId(session))
      || this.optionAgentDeviceId(option) !== this.nextAgentDeviceId()) return false;
    const providerId = intent?.providerId ?? runtimePending?.providerId ?? this.effectiveProviderId(session);
    if (providerId.length > 0) return option.providerId === providerId;
    if (option.providerId.length === 0) return true;
    return option.selectedRoute;
  }

  private effortOptionLabel(id: string, fallback: string): string {
    const options = this.visibleEffortOptions();
    for (let i = 0; i < options.length; i++) {
      if (options[i].id === id && options[i].label.length > 0) return options[i].label;
    }
    return effortLevelLabel(id, fallback);
  }

  private modelRuntimeKey(option: ComposerModelOption): string {
    return `${this.modelAgentTab}:${composerModelKey(option)}`;
  }

  private modelMemoryKey(option: ComposerModelOption): string {
    return `${modelRowMemoryAgent(option.pickerHarness, this.modelAgentTab)}:${composerModelKey(option)}`;
  }

  private remoteModelMemoryKey(option: ComposerModelOption): string {
    return remoteModelPreferenceKey(modelRowMemoryAgent(option.pickerHarness, this.modelAgentTab), option.agentDeviceId,
      option.providerId, option.id);
  }

  private modelRowIsLive(option: ComposerModelOption): boolean {
    return this.modelOptionIsCurrent(option) && modelRowOffersSpeed(option.pickerHarness, this.composerAgentKind());
  }

  private rememberedModelSpeed(option: ComposerModelOption): RememberedRowSpeed {
    const key = this.modelMemoryKey(option);
    return rememberedRowSpeed(this.modelFastMemory.get(key), this.modelFastTierMemory.get(key),
      option.agentDeviceId.length > 0
        ? AppServices.instance.remoteModelPreferences.read(this.remoteModelMemoryKey(option), 'speed') : '');
  }

  private modelEffortForRow(option: ComposerModelOption): string {
    const session = this.session();
    if (this.modelRowIsLive(option) && session !== undefined
      && this.effectiveEffort(session).length > 0) {
      return this.effectiveEffort(session);
    }
    const remembered = rememberedRowEffort(this.modelEffortMemory.get(this.modelMemoryKey(option)),
      option.agentDeviceId.length > 0
        ? AppServices.instance.remoteModelPreferences.read(this.remoteModelMemoryKey(option), 'effort') : '');
    if (option.efforts.indexOf(remembered) >= 0) return remembered;
    if (option.defaultEffort.length > 0) return option.defaultEffort;
    return option.efforts.length > 0 ? option.efforts[0] : '';
  }

  private modelFastForRow(option: ComposerModelOption): boolean {
    if (!this.visibleFastModeCapability() || !option.supportsFastMode) return false;
    if (this.modelRowIsLive(option)) {
      const session = this.session();
      return session === undefined ? false : this.effectiveFastMode(session);
    }
    const remembered = this.rememberedModelSpeed(option);
    return remembered.enabled
      && ultrafastRestorable(remembered.tier, this.composerAgentKind(), option.supportsUltrafastMode);
  }

  private modelFastTierForRow(option: ComposerModelOption): string {
    if (!this.modelFastForRow(option)) return '';
    if (this.modelRowIsLive(option)) {
      const session = this.session();
      return session === undefined ? '' : this.effectiveFastTier(session);
    }
    return this.rememberedModelSpeed(option).tier;
  }

  private modelRowSupportsUltrafast(option: ComposerModelOption): boolean {
    return this.visibleFastModeCapability() && option.supportsFastMode && option.supportsUltrafastMode
      && this.composerAgentKind() === 'codex';
  }

  private modelSpeedForRow(option: ComposerModelOption): string {
    if (!this.modelFastForRow(option)) return 'standard';
    return this.modelFastTierForRow(option) === MODEL_SPEED_ULTRAFAST ? 'ultrafast' : 'fast';
  }

  private modelEffortOptions(option: ComposerModelOption): ComposerChoiceOption[] {
    const effortSource = this.browsingCurrentAgent() ? this.effortOptions : this.alternateEffortOptions;
    const out: ComposerChoiceOption[] = [];
    for (const id of orderEffortsForDisplay(option.efforts)) {
      let label = option.effortDisplayNames[id] ?? '';
      let description = '';
      for (let j = 0; j < effortSource.length; j++) {
        if (effortSource[j].id === id) {
          if (label.length === 0) label = effortSource[j].label;
          description = effortSource[j].description;
          break;
        }
      }
      const choice = new ComposerChoiceOption();
      choice.id = id;
      choice.label = label.length > 0 ? label : effortLevelLabel(id, id);
      choice.description = description;
      out.push(choice);
    }
    return out;
  }

  private modelEffortMenuItems(option: ComposerModelOption): MenuElement[] {
    const choices = this.modelEffortOptions(option);
    const items: MenuElement[] = [];
    for (let i = 0; i < choices.length; i++) {
      const choice = choices[i];
      items.push({
        value: choice.label,
        enabled: !this.contextRpcBusy,
        action: (): void => this.setModelRowEffort(option, choice),
      });
    }
    return items;
  }

  private setModelRowEffort(option: ComposerModelOption, effort: ComposerChoiceOption): void {
    if (this.contextRpcBusy || this.runtimeRouteLocked()) return;
    if (this.modelRowIsLive(option)) {
      void this.selectComposerEffort(effort);
      return;
    }
    const next = new Map(this.modelEffortMemory);
    next.set(this.modelMemoryKey(option), effort.id);
    this.modelEffortMemory = next;
    if (option.agentDeviceId.length > 0) {
      AppServices.instance.remoteModelPreferences.save(this.remoteModelMemoryKey(option), 'effort', effort.id);
    }
  }

  private setModelRowEffortById(option: ComposerModelOption, effortId: string): void {
    const choices = this.modelEffortOptions(option);
    for (let i = 0; i < choices.length; i++) {
      if (choices[i].id !== effortId) continue;
      this.setModelRowEffort(option, choices[i]);
      this.modelEffortPickerKey = '';
      return;
    }
  }

  private setModelRowFast(option: ComposerModelOption, enabled: boolean): void {
    this.setModelRowSpeed(option, enabled ? 'fast' : 'standard');
  }

  private setModelRowSpeed(option: ComposerModelOption, speed: string): void {
    if (this.contextRpcBusy || this.runtimeRouteLocked()
      || !this.visibleFastModeCapability() || !option.supportsFastMode) return;
    if (speed === 'ultrafast' && !this.modelRowSupportsUltrafast(option)) return;
    const enabled = speed !== 'standard';
    const tier = speed === 'ultrafast' ? MODEL_SPEED_ULTRAFAST : '';
    if (this.modelRowIsLive(option)) {
      void this.setFastMode(enabled, tier);
      return;
    }
    this.rememberModelSpeed(option, enabled, tier);
  }

  private rememberModelSpeed(option: ComposerModelOption, enabled: boolean, tier: string): void {
    const key = this.modelMemoryKey(option);
    const next = new Map(this.modelFastMemory);
    next.set(key, enabled);
    this.modelFastMemory = next;
    const tiers = new Map(this.modelFastTierMemory);
    tiers.set(key, enabled ? tier : '');
    this.modelFastTierMemory = tiers;
    if (option.agentDeviceId.length > 0) {
      AppServices.instance.remoteModelPreferences.save(this.remoteModelMemoryKey(option), 'speed',
        enabled ? (tier === MODEL_SPEED_ULTRAFAST ? 'ultrafast' : 'fast') : 'standard');
    }
  }

  private modelRowChoices(option: ComposerModelOption): ComposerPillChoice[] {
    const pill = pickerPillPresentation(option, this.modelEffortForRow(option), pillSpeedFromRow(this.modelSpeedForRow(option)));
    const speeds: string[] = [];
    if (this.visibleFastModeCapability() && option.supportsFastMode
      && modelRowOffersSpeed(option.pickerHarness, this.composerAgentKind())) {
      speeds.push('normal', 'fast');
      if (this.modelRowSupportsUltrafast(option)) speeds.push('ultrafast');
    }
    return composerPillChoices(pill, speeds,
      (id: string): string => option.effortDisplayNames[id] ?? this.effortOptionLabel(id, id),
      (id: string): string => this.v12String(id === 'ultrafast' ? 'v133_speed_ultrafast'
        : id === 'fast' ? 'v133_speed_fast' : 'v133_speed_standard'));
  }

  private applyModelRowChoice(option: ComposerModelOption, choice: ComposerPillChoice): void {
    if (choice.group === 'effort') this.setModelRowEffortById(option, choice.id);
    else this.setModelRowSpeed(option, rowSpeedFromPill(choice.id));
  }

  private modelRowEffortLabel(option: ComposerModelOption): string {
    const effort = option.pickerEffort || this.modelEffortForRow(option);
    return effort ? option.effortDisplayNames[effort] ?? this.effortOptionLabel(effort, effort) : '';
  }

  private currentModelOption(): ComposerModelOption | null {
    const source = this.visibleModelOptions();
    for (let i = 0; i < source.length; i++) {
      if (this.modelOptionIsCurrent(source[i])) return source[i];
    }
    const session = this.session();
    const modelId = session === undefined ? '' : this.effectiveModelId(session);
    const agentDeviceId = this.currentAgentDeviceId();
    for (let i = 0; i < source.length; i++) {
      if (source[i].id === modelId && this.optionAgentDeviceId(source[i]) === agentDeviceId
        && (!session?.providerId || source[i].providerId === session.providerId)) return source[i];
    }
    return null;
  }

  private modelNameCatalogFailed: boolean = false;
  private modelNameCatalogReady: boolean = false;
  @State private modelNamesRevision: number = 0;

  private currentModelLabel(): string {
    const option = this.currentModelOption();
    const session = this.session();
    if (session === undefined || this.modelNamesRevision < 0) return '';
    const device = this.currentAgentDeviceId();
    const remote = this.remoteAgentCatalogList.find((catalog: RemoteAgentCatalog): boolean => catalog.deviceId === device);
    const pending = device ? remoteCatalogNamePending(remote)
      : !this.modelNameCatalogReady && !this.modelNameCatalogFailed;
    const name = option !== null && (option.label !== option.id || !pending) ? option.label : '';
    return AppServices.instance.modelDisplayNames.display(device || this.deviceId, session.providerId || '',
      this.currentAgentTab(), this.effectiveModelId(session), name, pending);
  }

  private pendingModelLabel(): string {
    const session = this.session();
    const intent = this.pendingAgentSwitchIntent;
    const profile = session?.runtimePending?.profile;
    const model = intent?.model ?? pendingRuntimeModelName(session);
    if (model.length === 0 || this.modelNamesRevision < 0) return '';
    const agent = modelAgentId(intent?.targetAgentKind || profile?.agentKind || this.currentAgentTab());
    const providerId = (intent === null ? profile?.providerId : intent.providerId) ?? '';
    const device = this.nextAgentDeviceId();
    const hint: ModelSelectionHint = { model, providerId };
    const remote = this.remoteAgentRevision >= 0
      ? this.remoteAgentCatalogList.find((catalog: RemoteAgentCatalog): boolean => catalog.deviceId === device) : undefined;
    const pending = device ? remoteCatalogNamePending(remote)
      : !this.modelNameCatalogReady && !this.modelNameCatalogFailed;
    const options = device ? remoteAgentModelOptions(remote === undefined ? [] : [remote], agent, hint, device, this.deviceId)
      : parseProviderModelOptions(this.pickerCatalogPayload, agent, this.modelVisibilityOverrides, hint, true);
    const option = options.find((row: ComposerModelOption): boolean => row.id === model
      && (providerId.length > 0 ? row.providerId === providerId : row.selectedRoute || row.providerId.length === 0));
    const name = option !== undefined && (option.label !== option.id || !pending) ? option.label : '';
    return AppServices.instance.modelDisplayNames.display(device || this.deviceId, providerId, agent, model, name, pending);
  }

  private currentModelEffortLabel(): string {
    const option = this.currentModelOption();
    if (option !== null) {
      const session = this.session();
      const selectedEffort = session === undefined ? '' : this.effectiveEffort(session);
      const effort = selectedEffort.length > 0 ? selectedEffort : option.defaultEffort;
      if (effort.length === 0) return '';
      return option.effortDisplayNames[effort] ?? this.effortOptionLabel(effort, effort);
    }
    const session = this.session();
    const effort = session === undefined ? '' : this.effectiveEffort(session);
    return effort.length > 0 ? this.effortOptionLabel(effort, effort) : '';
  }

  private currentModelEffortOptions(): ComposerChoiceOption[] {
    const model = this.currentModelOption();
    if (model === null || model.efforts.length === 0) return [];
    const effortSource = this.browsingCurrentAgent() ? this.effortOptions : this.alternateEffortOptions;
    const out: ComposerChoiceOption[] = [];
    for (const id of orderEffortsForDisplay(model.efforts)) {
      let matched: ComposerChoiceOption | null = null;
      for (let j = 0; j < effortSource.length; j++) {
        if (effortSource[j].id === id) {
          matched = effortSource[j];
          break;
        }
      }
      if (matched !== null) {
        const customLabel = model.effortDisplayNames[id];
        if (customLabel !== undefined && customLabel.length > 0) {
          const customized = new ComposerChoiceOption();
          customized.id = matched.id;
          customized.label = customLabel;
          customized.description = matched.description;
          out.push(customized);
        } else {
          out.push(matched);
        }
      } else {
        const fallback = new ComposerChoiceOption();
        fallback.id = id;
        fallback.label = model.effortDisplayNames[id] ?? effortLevelLabel(id, id);
        out.push(fallback);
      }
    }
    return out;
  }

  private modelAgentIsActive(kind: string): boolean {
    return this.modelAgentTab === kind;
  }

  private modelOptionEffortSelected(option: ComposerChoiceOption): boolean {
    return option.id === (this.session()?.effort ?? '');
  }

  private currentModelSupportsFastMode(): boolean {
    const model = this.currentModelOption();
    return this.visibleFastModeCapability() && model !== null && model.supportsFastMode;
  }

  private isEmbeddedDetailPane(): boolean {
    return this.isEmbedded();
  }

  private closeContextSheet(): void {
    this.contextSheetOpen = false;
    this.detailComposerSheetOpen = false;
    this.composerPermissionPopupOpen = false;
    this.composerAgentPopupOpen = false;
    if (this.composerModelPopupOpen) this.getUIContext().getFocusController().clearFocus();
    this.composerModelPopupOpen = false;
    this.modelEffortPickerKey = '';
  }

  private openComposerControlPopup(page: string): void {
    if (page === 'model') { this.safetyRetry.cancel(); void this.loadRouting(); }
    if ((page === 'model' || page === 'agent') && this.modelEntryLocked()) {
      uiToast(this.getUIContext(), this.v12String('v132_remote_runtime_read_only'));
      return;
    }
    if (this.sending || this.contextRpcBusy || this.deviceDisabled
      || (this.isCreationBlockingRemoteOps() && !(page === 'model' && this.creationModelRecovery))) {
      this.creationModelRecovery = false;
      return;
    }
    if (this.modelAgentTab.length === 0) this.modelAgentTab = this.currentAgentTab();
    this.retryExpiredCatalog();
    if (page === 'model') {
      this.pickerAllProviders = true;
      this.pickerSourceFilter = this.currentPickerSourceKey();
      this.pickerRetriedShare = '';
      this.pickerModelSearch = '';
      this.modelPickerPositionPending = true;
      this.modelPickerUserMoved = false;
      this.modelPickerHeight = 0;
      this.selectedModelArea = null;
      this.modelQuotaGeneration += 1;
      this.modelQuotaRequested.clear();
      this.modelQuotaValues = [];
      const targetAgent = this.composerAgentKind();
      if (!this.catalogExpired && this.providerModelAgent !== targetAgent) {
        // 模型弹窗可能在页面复用期间才收到 provider:list；用当前能力代次
        // 使离页后的旧目录不能覆盖新任务的模型投影。
        void this.loadProviderModelOptions(targetAgent, this.composerCapabilitiesGeneration);
      }
    }
    this.contextSheetPage = page;
    if (!this.composerPickerOpen() && !this.contextSheetOpen) {
      this.restoreComposerFocusOnSheetDisappear = this.composerFocused;
    }
    this.composerBlurGeneration += 1;
    this.modelEffortPickerKey = '';
    this.composerFocused = false;
    this.composerSurfaceVisible = false;
    // Popup 需要使用键盘占用的垂直空间；已展开的 Composer 由 surfaceVisible 保持。
    this.getUIContext().getFocusController().clearFocus();
    this.composerPermissionPopupOpen = page === 'permission';
    this.composerAgentPopupOpen = page === 'agent';
    this.composerModelPopupOpen = page === 'model';
    if (page === 'model') {
      this.refreshRemoteAgentCatalogs(true);
      this.openPickerExtras();
    }
  }

  private async refreshModelQuotas(): Promise<void> {
    const generation = this.modelQuotaGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const accountId = AppServices.instance.auth.cacheAccountId;
    try {
      await AppServices.instance.modelRouting.load(deviceId);
    } catch (_error) {
      // The optional route section exposes its own unsupported/stale state.
    }
    if (generation !== this.modelQuotaGeneration || accountId !== AppServices.instance.auth.cacheAccountId) return;
    this.routingSnapshot = AppServices.instance.modelRouting.snapshot(deviceId);
    const options: ComposerModelOption[] = [];
    for (const group of this.groupedModelOptions()) {
      for (const option of group.options) {
        if (option.agentDeviceId.startsWith('share:') || (!option.subscription && !option.openAiSubscription)) continue;
        const key = modelQuotaKey(deviceId, option);
        if (this.modelQuotaRequested.has(key)) continue;
        this.modelQuotaRequested.add(key);
        options.push(option);
      }
    }
    const invoke = async (target: string, channel: string, args: Object[]): Promise<Object | undefined> => {
      if (generation !== this.modelQuotaGeneration || !this.paneActive
        || accountId !== AppServices.instance.auth.cacheAccountId
        || deviceId !== this.deviceId || sessionId !== this.sessionId) return undefined;
      if (!this.composerModelPopupOpen && !(this.contextSheetOpen && this.contextSheetPage === 'model')) return undefined;
      await AppServices.instance.openLink(target);
      if (generation !== this.modelQuotaGeneration || !this.paneActive
        || accountId !== AppServices.instance.auth.cacheAccountId
        || deviceId !== this.deviceId || sessionId !== this.sessionId) return undefined;
      const rpc = new DlInvokeOptions();
      rpc.channel = channel;
      rpc.args = args;
      return unwrapInvokeResult(await AppServices.instance.client.invoke(target, rpc));
    };
    const values = await readModelPickerQuotas(deviceId, options, invoke);
    const samples = await readModelRouteQuotas(deviceId, this.routingSnapshot.catalog,
      this.modelQuotaValues.concat(values), this.modelQuotaRequested, invoke);
    if (generation !== this.modelQuotaGeneration || deviceId !== this.deviceId
      || sessionId !== this.sessionId || accountId !== AppServices.instance.auth.cacheAccountId) return;
    this.modelQuotaValues = this.modelQuotaValues.concat(values, samples);
  }

  private positionSelectedModel(area: Area): void {
    this.selectedModelArea = area;
    if (!this.modelPickerPositionPending || this.modelPickerUserMoved || this.modelPickerHeight <= 0) return;
    const top = Number(area.globalPosition.y);
    if (!Number.isFinite(top)) return;
    const rowHeight = Number(area.height);
    const offset = top - this.modelPickerTop;
    if (rowHeight <= 0) return;
    // Preserve the group header when the selected row is already fully visible.
    if (offset >= 0 && offset + rowHeight <= this.modelPickerHeight) {
      this.modelPickerPositionPending = false;
      return;
    }
    const delta = offset - (this.modelPickerHeight - rowHeight) / 2;
    if (!Number.isFinite(delta)) return;
    this.modelPickerPositionPending = false;
    this.modelPickerScroller.scrollTo({
      xOffset: 0,
      yOffset: Math.max(0, this.modelPickerScroller.currentOffset().yOffset + delta),
      animation: false,
    });
  }

  private composerPickerOpen(): boolean {
    return this.composerPermissionPopupOpen || this.composerAgentPopupOpen || this.composerModelPopupOpen;
  }

  private dismissActiveComposerPicker(): boolean {
    if ((this.composerModelPopupOpen || this.contextSheetOpen) && this.pickerDetails !== null) {
      this.pickerDetails = null;
      return true;
    }
    if (!this.composerPickerOpen()) return false;
    this.dismissComposerControlPopup(this.composerPermissionPopupOpen ? 'permission'
      : this.composerModelPopupOpen ? 'model' : 'agent');
    return true;
  }

  private dismissComposerControlPopup(page: string): void {
    if (page === 'permission') this.composerPermissionPopupOpen = false;
    if (page === 'agent') this.composerAgentPopupOpen = false;
    if (page === 'model') {
      this.safetyRetry.cancel();
      if (this.composerModelPopupOpen) this.getUIContext().getFocusController().clearFocus();
    this.composerModelPopupOpen = false;
      this.modelEffortPickerKey = '';
      this.creationModelRecovery = false;
    }
  }

  private returnToComposerAfterModelSheet(): void {
    this.closeContextSheet();
  }

  private restoreComposerFocusAfterSheetDisappear(): void {
    const restore = this.restoreComposerFocusOnSheetDisappear;
    this.restoreComposerFocusOnSheetDisappear = false;
    if (!restore || this.leavingDetailPage || !this.paneActive || this.activePaneSheet().length > 0) return;
    this.expandComposerForEditing(true);
  }

  private async browseModelAgent(kind: string): Promise<boolean> {
    if (kind === this.modelAgentTab) return true;
    if (this.contextRpcBusy) return false;
    if (!this.canSwitchSessionAgent()) {
      uiToast(this.getUIContext(), '当前任务不支持切换 Agent');
      return false;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const capabilityGeneration = this.composerCapabilitiesGeneration;
    this.modelAgentTab = kind;
    this.contextRpcBusy = true;
    try {
      const result = isOrcaAgentSession(this.session())
        ? await this.modelCapabilitiesOn(kind, this.currentAgentDeviceId())
        : await this.invokeContextRpc('maker:get-capabilities', [kind]);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return false;
      if (result === undefined || result === null || typeof result !== 'object' || Array.isArray(result)) {
        throw new Error('capabilities unavailable');
      }
      const capabilities = result as Record<string, Object>;
      this.alternateModelOptions = parseModelOptions(capabilities['availableModels']);
      this.alternateEffortOptions = parseChoiceOptions(capabilities['effortLevels'], false);
      this.alternateFastModeCapability = readBool(capabilities, 'hasFastMode', false);
      await this.loadProviderModelOptions(kind, capabilityGeneration);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return false;
      return true;
    } catch (e) {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return false;
      this.modelAgentTab = this.currentAgentTab();
      this.alternateModelOptions = [];
      this.alternateEffortOptions = [];
      this.alternateFastModeCapability = false;
      uiToast(this.getUIContext(), '无法加载该 Agent 的模型');
      return false;
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
    }
  }

  private async selectComposerAgent(kind: string): Promise<void> {
    if (this.runtimeRouteLocked()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const loaded = await this.browseModelAgent(kind);
    if (loaded && this.isCurrentPageLifecycle(lifecycleGeneration)) this.closeContextSheet();
  }

  private requestPermissionMode(option: ComposerChoiceOption): void {
    if (option.id === this.effectivePermissionMode() || this.contextRpcBusy) {
      return;
    }
    if (option.id === 'bypassPermissions') {
      const lifecycleGeneration = this.pageLifecycleGeneration;
      void uiConfirm(this.getUIContext(), uiConfirmCopy('确认完全访问',
        'Cindy 将不再逐项询问工具操作。请仅在信任当前任务和项目时使用。', '继续', '取消', false))
        .then((confirmed: boolean): void => {
          if (!confirmed || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
          void this.applyPermissionMode(option);
        });
      return;
    }
    void this.applyPermissionMode(option);
  }

  private async applyPermissionMode(option: ComposerChoiceOption): Promise<void> {
    const session = this.session();
    if (session === undefined || this.contextRpcBusy) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.contextRpcBusy = true;
    try {
      await this.invokeContextRpc('maker:set-permission-mode', [session.id, option.id]);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.permissionModeBeforePlan = option.id;
      this.closeContextSheet();
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), this.invokeFailureText(e, '权限模式更新失败，请重试'));
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
    }
  }

  private async loadRouting(force: boolean = false): Promise<void> {
    const device = this.deviceId;
    const session = this.sessionId;
    const lifecycle = this.pageLifecycleGeneration;
    const store = AppServices.instance.modelRouting;
    this.routingSnapshot = store.snapshot(device);
    this.routingSession = store.sessionSnapshot(device, session);
    try {
      await store.load(device, force);
      if (!this.isCurrentPageLifecycle(lifecycle) || this.sessionId !== session) return;
      await store.refreshSession(device, session, this.queueErrorRetryText.length > 0 && !this.queueActionBlocked());
    } catch (_error) {
      // The module exposes unsupported/error separately; keep the ordinary picker usable.
    }
    if (!this.isCurrentPageLifecycle(lifecycle) || this.sessionId !== session) return;
    this.routingSnapshot = store.snapshot(device);
    this.routingSession = store.sessionSnapshot(device, session);
  }

  private async stopRouting(): Promise<void> {
    if (this.routingBusy || this.routingSession.binding === null) return;
    this.routingBusy = true;
    try { await AppServices.instance.modelRouting.unbind(this.deviceId, this.sessionId); }
    catch (_error) { uiToast(this.getUIContext(), this.v12String('v139_route_unavailable')); }
    finally { this.routingBusy = false; }
  }

  private async completeRoutingSelection(ticket: ModelRoutingTicket): Promise<void> {
    const store = AppServices.instance.modelRouting;
    try {
      const text = (key: string, args: string[]): string => this.v12String(key, ...args);
      const note = buildModelRoutingNote(ticket.result, this.session()?.model ?? '', modelRoutingReason(ticket.result, text),
        (id: string): string => AppServices.instance.modelRouteDeviceName(this.deviceId, id, text));
      await store.accepted(ticket, this.sessionId, note);
    } catch (_error) { uiToast(this.getUIContext(), this.v12String('v139_route_unavailable')); }
    finally {
      store.release(ticket);
      if (this.routingTicket === ticket) this.routingTicket = null;
    }
    await this.loadRouting();
  }

  private cancelRoutingSelection(ticket: ModelRoutingTicket | null): void {
    if (ticket === null) return;
    AppServices.instance.modelRouting.cancel(ticket);
    if (this.routingTicket === ticket) this.routingTicket = null;
  }

  private routingFailureCopy(failure: Object): string {
    const unsupported = failure instanceof Error
      && /MODEL_ROUTING_(?:ENGINE_UNSUPPORTED|ACP_CAPABILITIES_UNAVAILABLE)/.test(failure.message);
    return this.v12String(unsupported ? 'v139_route_engine' : 'v139_route_unavailable');
  }

  private async routedPluginOption(route: ModelRoute): Promise<ComposerModelOption> {
    const executionDevice = routedAcpExecutionDevice(route.agentDeviceId, this.deviceId);
    const host = executionDevice || this.deviceId;
    const engines = await AppServices.instance.pluginEngines.load(host);
    const engine = routedAcpEngine(route, engines, executionDevice.length > 0);
    assertAcpSwitchCapabilities(route.providerId, engine);
    const option = new ComposerModelOption();
    option.id = route.model;
    const model = engine.models.find((candidate: PluginEngineModel): boolean => candidate.id === route.model);
    option.label = model?.label || route.model;
    option.efforts = model?.efforts ?? [];
    option.agentDeviceName = executionDevice.length > 0 ? AppServices.instance.tasks.deviceList
      .find((device: PresenceSnapshot): boolean => device.deviceId === executionDevice)?.deviceName.trim() || executionDevice : '';
    option.providerId = route.providerId;
    option.agentDeviceId = executionDevice;
    option.pickerHarness = 'acp';
    return option;
  }

  private async acceptRoutingOffer(): Promise<void> {
    const offer = this.routingSession.offer;
    if (offer === null || this.queueActionBlocked() || !this.queueErrorRetryText || this.contextRpcBusy || this.routingBusy || this.runtimeRouteLocked()) return;
    const lifecycle = this.pageLifecycleGeneration, session = this.sessionId;
    const expectedTailRecoveryId = this.queueTailRecoveryId;
    const confirmedRecoveryClientId = this.queueRecoveryClientId;
    if (offer.route.agentKind !== 'acp' && (offer.route.agentDeviceId || null) !== this.nextAgentDeviceId()) {
      uiToast(this.getUIContext(), this.v12String('v139_route_engine')); return;
    }
    this.modelAgentTab = offer.route.agentKind === 'cc' ? 'claude-code' : offer.route.agentKind;
    this.routingBusy = true;
    try {
      if (offer.route.agentKind === 'acp') {
        const option = await this.routedPluginOption(offer.route);
        if (!this.isCurrentPageLifecycle(lifecycle) || session !== this.sessionId) return;
        await this.selectComposerModel(option, false, false, null, offer, expectedTailRecoveryId, confirmedRecoveryClientId);
        return;
      }
      await this.loadProviderModelOptions(this.modelAgentTab, this.composerCapabilitiesGeneration);
      if (!this.isCurrentPageLifecycle(lifecycle) || session !== this.sessionId) return;
      const option = this.visibleModelOptions().find((row: ComposerModelOption): boolean => row.id === offer.route.model
        && row.providerId === offer.route.providerId && row.agentDeviceId === offer.route.agentDeviceId);
      if (!option) throw new Error('MODEL_ROUTING_UNAVAILABLE');
      await this.selectComposerModel(option, false, false, null, offer, expectedTailRecoveryId, confirmedRecoveryClientId);
    } catch (failure) {
      if (this.isCurrentPageLifecycle(lifecycle)) uiToast(this.getUIContext(), this.routingFailureCopy(failure as Object));
    } finally { if (this.isCurrentPageLifecycle(lifecycle)) this.routingBusy = false; }
  }

  private async selectRouting(id: string): Promise<void> {
    const session = this.session();
    if (session === undefined || this.routingBusy || this.contextRpcBusy || this.runtimeRouteLocked()) return;
    const lifecycle = this.pageLifecycleGeneration;
    const store = AppServices.instance.modelRouting;
    this.cancelRoutingSelection(this.routingTicket);
    this.routingBusy = true;
    let preparedTicket: ModelRoutingTicket | null = null;
    const context = new ModelRoutingContext();
    context.hasImages = this.composerImages.length > 0;
    context.sshHostId = session.remoteHostId;
    context.agentDeviceId = session.remoteHostId ? null : this.nextAgentDeviceId();
    try {
      const ticket = await store.prepare(this.deviceId, id, context);
      preparedTicket = ticket;
      if (!this.isCurrentPageLifecycle(lifecycle) || this.sessionId !== session.id) {
        this.cancelRoutingSelection(ticket); return;
      }
      this.routingTicket = ticket;
      const route = store.routeFor(ticket);
      if (route === null) throw new Error('MODEL_ROUTING_UNAVAILABLE');
      if (route.agentKind === 'acp') {
        const option = await this.routedPluginOption(route);
        if (!this.isCurrentPageLifecycle(lifecycle) || this.sessionId !== session.id) {
          this.cancelRoutingSelection(ticket); return;
        }
        this.routingBusy = false;
        await this.selectComposerModel(option, false, false, ticket);
        return;
      }
      const kind = route.agentKind === 'cc' ? 'claude-code' : route.agentKind;
      this.modelAgentTab = kind;
      await this.loadProviderModelOptions(kind, this.composerCapabilitiesGeneration);
      if (!this.isCurrentPageLifecycle(lifecycle) || this.sessionId !== session.id) {
        this.cancelRoutingSelection(ticket); return;
      }
      const option = this.visibleModelOptions().find((row: ComposerModelOption): boolean =>
        row.id === route.model && row.providerId === route.providerId
          && row.agentDeviceId === route.agentDeviceId);
      if (option === undefined) throw new Error('MODEL_ROUTING_UNAVAILABLE');
      this.routingBusy = false;
      await this.selectComposerModel(option, false, false, ticket);
    } catch (failure) {
      this.cancelRoutingSelection(preparedTicket);
      if (this.isCurrentPageLifecycle(lifecycle)) uiToast(this.getUIContext(), this.routingFailureCopy(failure as Object));
    } finally { if (this.isCurrentPageLifecycle(lifecycle)) this.routingBusy = false; }
  }

  private async cancelComposerModelSwitch(): Promise<void> {
    const session = this.session();
    if (session === undefined || this.contextRpcBusy || this.runtimeRouteLocked() || this.deviceDisabled
      || this.isCreationBlockingRemoteOps() || pendingInteractionsBlockRemoteComposer(this.pendingInteractions)
      || (this.pendingAgentSwitchIntent === null && !pendingRuntimeModelName(session))) return;
    const scope = this.presentationScope();
    const intent = this.pendingAgentSwitchIntent;
    this.contextRpcBusy = true;
    try {
      await cancelPendingSessionModel((_host: string, channel: string, args: Object[]): Promise<Object | undefined> =>
        this.invokeContextRpc(channel, args), scope.deviceId, session, this.currentAgentTab(), intent);
      if (!this.isCurrentPresentationScope(scope)) return;
      this.pendingModelSelectionKey = '';
      await AppServices.instance.tasks.loadSession(scope.deviceId, session.id);
      if (this.isCurrentPresentationScope(scope) && intent !== null) await this.loadPendingAgentSwitchIntent();
    } catch (e) {
      if (this.isCurrentPresentationScope(scope)) {
        uiToast(this.getUIContext(), this.invokeFailureText(e, '无法取消模型切换，请重试'));
      }
    } finally {
      if (this.isCurrentPresentationScope(scope)) this.contextRpcBusy = false;
    }
  }

  private async selectComposerModel(option: ComposerModelOption, windowConfirmed: boolean = false,
    locationConfirmed: boolean = false, ticket: ModelRoutingTicket | null = null, offer: ModelRoutingOffer | null = null,
    expectedTailRecoveryId: string = this.queueTailRecoveryId,
    confirmedRecoveryClientId: string = this.queueRecoveryClientId): Promise<void> {
    if (option.agentDeviceId.startsWith('share:') && !this.remoteAgentCatalogList.some((catalog: RemoteAgentCatalog): boolean =>
      catalog.deviceId === option.agentDeviceId && catalog.payload !== undefined && !catalog.offline)) {
      this.cancelRoutingSelection(ticket);
      return;
    }
    if (this.creationModelRecovery) {
      this.cancelRoutingSelection(ticket);
      await this.applyCreationRecoveryModel(option);
      return;
    }
    if (this.runtimeRouteLocked() || this.deviceDisabled || this.isCreationBlockingRemoteOps()
      || pendingInteractionsBlockRemoteComposer(this.pendingInteractions)) {
      this.cancelRoutingSelection(ticket);
      return;
    }
    const session = this.session();
    if (session === undefined || this.contextRpcBusy) {
      this.cancelRoutingSelection(ticket);
      return;
    }
    if (option.availability === 'requires_payment' && !this.modelOptionIsCurrent(option)) {
      this.cancelRoutingSelection(ticket);
      uiToast(this.getUIContext(), '该模型需要付费后才能使用');
      return;
    }
    let resolvedRoute: ModelRoute | null = offer?.route ?? null;
    if (ticket !== null) {
      try {
        resolvedRoute = AppServices.instance.modelRouting.routeFor(ticket);
        if (resolvedRoute === null) throw new Error('MODEL_ROUTING_UNAVAILABLE');
      } catch (failure) {
        this.cancelRoutingSelection(ticket);
        uiToast(this.getUIContext(), this.routingFailureCopy(failure as Object));
        return;
      }
    }
    if (resolvedRoute !== null && resolvedRoute.agentKind !== 'acp' && (resolvedRoute.agentDeviceId || null) !== (session.remoteHostId ? null : this.nextAgentDeviceId())) {
      this.cancelRoutingSelection(ticket);
      uiToast(this.getUIContext(), this.v12String('v139_route_unavailable')); return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.syncSafetyRetry();
    const refusal = this.safetyRetry.capture();
    const targetAgent = option.pickerHarness === 'acp' ? 'acp'
      : this.modelAgentTab.length > 0 ? this.modelAgentTab : this.currentAgentTab();
    const currentAgent = this.currentAgentTab();
    const activeProvider = this.effectiveProviderId(session);
    const selectsActive = targetAgent === currentAgent && option.id === this.effectiveModelId(session)
      && this.optionAgentDeviceId(option) === this.currentAgentDeviceId()
      && (activeProvider ? option.providerId === activeProvider : !option.providerId || option.selectedRoute);
    const action = sessionModelPickAction(selectsActive, this.pendingAgentSwitchIntent !== null || !!pendingRuntimeModelName(session),
      !option.pickerConfigurationId && ticket === null && offer === null);
    if (action === SessionModelPickAction.CancelPending) {
      this.returnToComposerAfterModelSheet();
      await this.cancelComposerModelSwitch();
      return;
    }
    // 远程 Agent：选另一台电脑（或被控电脑）目录里的模型 = 把 Agent 挪过去，先确认，下一条消息生效；
    // 同一台电脑内换模型直接切（对齐 Mobile confirmAgentLocationForPick）。
    const pick = resolveAgentLocationPick(this.currentAgentDeviceId(), this.nextAgentDeviceId(),
      this.optionAgentDeviceId(option));
    const pluginCapabilities: PluginEngine | null = targetAgent === 'acp'
      ? AppServices.instance.pluginEngines.find(option.agentDeviceId || this.deviceId, option.providerId) ?? null
      : null;
    if (targetAgent === 'acp') {
      try { assertAcpSwitchCapabilities(option.providerId, pluginCapabilities); } catch (_error) {
        this.cancelRoutingSelection(ticket);
        uiToast(this.getUIContext(), this.v12String('v139_route_engine'));
        return;
      }
    }
    if (!pick.relocates && usesPluginSetModel(session, targetAgent, option.providerId, this.optionAgentDeviceId(option))) {
      if (ticket === null && offer === null && session.model === option.id && this.pendingAgentSwitchIntent === null) {
        this.returnToComposerAfterModelSheet();
        return;
      }
      this.returnToComposerAfterModelSheet();
      this.contextRpcBusy = true;
      const host = this.deviceId;
      try {
        await setPluginSessionModel((_host: string, channel: string, args: Object[]): Promise<Object | undefined> =>
          this.invokeContextRpc(channel, args), host, session.id, option.id, option.providerId,
          async (effectiveEffort: string | undefined): Promise<void> => {
            if (!this.isCurrentPageLifecycle(lifecycleGeneration) || this.sessionId !== session.id || this.deviceId !== host) return;
            await AppServices.instance.tasks.loadSession(host, session.id);
            if (effectiveEffort !== undefined && this.isCurrentPageLifecycle(lifecycleGeneration)
              && this.session()?.effort === session.effort) {
              AppServices.instance.tasks.applyHomePatch(host, session.id, { 'effort': effectiveEffort });
            }
            if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
            await this.loadPendingAgentSwitchIntent();
            if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
            if (ticket !== null) await this.completeRoutingSelection(ticket);
            else if (offer !== null) {
              await AppServices.instance.modelRouting.bindOfferAfterSwitch(host, session.id, offer);
              this.retryQueueError(expectedTailRecoveryId, true, confirmedRecoveryClientId);
            }
            if (!offer) this.finishSafetySwitch(refusal, option.id, ticket);
          });
      } catch (e) {
        if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
          this.safetyRetry.cancel();
          this.cancelRoutingSelection(ticket);
          uiToast(this.getUIContext(), this.invokeFailureText(e, '模型切换失败，请重试'));
        }
      } finally {
        this.cancelRoutingSelection(ticket);
        if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
      }
      return;
    }
    if (pick.relocates && !this.agentLocationMovable()) {
      this.cancelRoutingSelection(ticket);
      uiToast(this.getUIContext(), this.v12String('v132_remote_runtime_read_only'));
      return;
    }
    if (pick.needsConfirm && !locationConfirmed) {
      void this.confirmAgentRelocation(pick.relocateTo, option.agentDeviceName, currentAgent === targetAgent)
        .then((confirmed: boolean): Promise<void> => {
          if (!confirmed || !this.isCurrentPageLifecycle(lifecycleGeneration) || this.sessionId !== session.id) {
            this.cancelRoutingSelection(ticket);
            return Promise.resolve();
          }
          return this.selectComposerModel(option, windowConfirmed, true, ticket, offer, expectedTailRecoveryId, confirmedRecoveryClientId);
        }).catch((): void => this.cancelRoutingSelection(ticket));
      return;
    }
    if (targetAgent !== currentAgent && !this.canSwitchSessionAgent()) {
      this.cancelRoutingSelection(ticket);
      uiToast(this.getUIContext(), '当前任务不支持切换 Agent');
      return;
    }
    // 换电脑与换引擎是同一份交接风险：换电脑那一步已经确认过，不再叠一层换引擎确认。
    if (targetAgent !== currentAgent && !this.agentSwitchConfirmed && !pick.relocates) {
      void uiConfirm(this.getUIContext(), uiConfirmCopy(`切换到 ${modelAgentLabel(targetAgent)}`,
        '当前任务的上下文会保留，Agent 将在安全边界切换；正在运行时会等本轮结束后生效。', '继续', '取消', false))
        .then((confirmed: boolean): Promise<void> => {
          if (!confirmed || !this.isCurrentPageLifecycle(lifecycleGeneration) || this.sessionId !== session.id) {
            this.cancelRoutingSelection(ticket);
            return Promise.resolve();
          }
          this.agentSwitchConfirmed = true;
          return this.selectComposerModel(option, windowConfirmed, locationConfirmed, ticket, offer, expectedTailRecoveryId, confirmedRecoveryClientId);
        }).catch((): void => this.cancelRoutingSelection(ticket));
      return;
    }
    if (action === SessionModelPickAction.Keep) {
      if (this.routingSession.binding !== null) await this.stopRouting();
      this.returnToComposerAfterModelSheet();
      return;
    }
    if (option.suspended) {
      this.cancelRoutingSelection(ticket);
      return;
    }
    const windowDecision = modelWindowSwitchDecision(session.contextTokens, option.contextWindow, session.remoteHostId);
    if (windowDecision === 'blocked' || (windowDecision === 'confirm' && !windowConfirmed)) {
      void uiConfirm(this.getUIContext(), uiConfirmCopy(
        windowDecision === 'blocked' ? this.v12String('v131_window_blocked_title') : this.v12String('v131_window_confirm_title'),
        windowDecision === 'blocked'
          ? this.v12String('v131_window_blocked_message')
          : this.v12String('v131_window_confirm_message'),
        windowDecision === 'blocked' ? this.v12String('v131_close') : this.v12String('v131_continue'),
        this.v12String('v131_cancel'), false))
        .then((confirmed: boolean): Promise<void> => {
          if (!confirmed || windowDecision === 'blocked' || !this.isCurrentPageLifecycle(lifecycleGeneration)
            || this.sessionId !== session.id) {
            this.cancelRoutingSelection(ticket);
            return Promise.resolve();
          }
          return this.selectComposerModel(option, true, locationConfirmed, ticket, offer, expectedTailRecoveryId, confirmedRecoveryClientId);
        }).catch((): void => this.cancelRoutingSelection(ticket));
      return;
    }
    const route = resolvedRoute;
    const nextEffort = route !== null ? (option.efforts.includes(route.effort) ? route.effort : '') : reconcileModelEffort(option, option.pickerConfigurationId ? option.pickerEffort : this.modelEffortForRow(option));
    const nextFastWire = route !== null ? (this.visibleFastModeCapability() && option.supportsFastMode
      && (route.fastMode !== 'ultrafast' || (targetAgent === 'codex' && option.supportsUltrafastMode)) ? route.fastMode : false)
      : option.pickerConfigurationId ? option.pickerFast && this.visibleFastModeCapability()
        : fastModeWireValue(this.modelFastForRow(option), this.modelFastTierForRow(option));
    const nextFastMode = nextFastWire === true || nextFastWire === 'ultrafast';
    const nextFastTier = nextFastWire === 'ultrafast' ? 'ultrafast' : '';
    const selectionKey = this.modelRuntimeKey(option);
    this.pendingModelSelectionKey = selectionKey;
    this.returnToComposerAfterModelSheet();
    this.contextRpcBusy = true;
    try {
      let result: Object | undefined;
      const staged = usesSessionModelIntent(session, this.sessionAgentSwitchSupported,
        this.remoteModelWindowRebuildSupported, AppServices.instance.isSharedTaskPeer(this.deviceId) || this.deviceId.length > 128);
      if (staged || targetAgent === 'acp' || targetAgent !== currentAgent || pick.relocates) {
        const writeGeneration = ++this.agentSwitchWriteGeneration;
        const taskHost = this.deviceId;
        if (staged && targetAgent !== 'acp') {
          const initialLocation = this.currentAgentDeviceId();
          const target = await this.modelCapabilitiesOn(targetAgent, this.optionAgentDeviceId(option));
          if (!this.isCurrentPageLifecycle(lifecycleGeneration) || this.deviceId !== taskHost || this.sessionId !== session.id
            || this.runtimeRouteLocked() || this.deviceDisabled || pendingInteractionsBlockRemoteComposer(this.pendingInteractions)
            || initialLocation !== this.currentAgentDeviceId() || (pick.relocates && !this.agentLocationMovable())) {
            if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.pendingModelSelectionKey = '';
            return;
          }
          if (Object.keys(recordOrEmpty(target)).length === 0 || (nextFastMode && !readBool(recordOrEmpty(target), 'hasFastMode', false))) {
            throw new Error('Target capabilities unavailable');
          }
        }
        result = await sendSessionAgentIntent((host: string, channel: string, args: Object[]): Promise<Object | undefined> => {
          if (host !== this.deviceId) return Promise.reject(new Error('Task host changed'));
          return this.invokeContextRpc(channel, args);
        }, taskHost, session.id, targetAgent, option.id, option.providerId, nextEffort, nextFastWire,
          pick.relocates ? pick.relocateTo : undefined, pluginCapabilities);
        if (!this.isCurrentPageLifecycle(lifecycleGeneration)
          || writeGeneration !== this.agentSwitchWriteGeneration || this.sessionId !== session.id) {
          if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.pendingModelSelectionKey = '';
          return;
        }
        const response = recordOrEmpty(result);
        if ((targetAgent === 'acp' || ticket !== null || offer !== null) && (response['previousSettingsRetained'] === true
          || response['superseded'] === true || response['accepted'] === false)) throw new Error('MODEL_ROUTING_SWITCH_REJECTED');
        await this.loadPendingAgentSwitchIntent();
        if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      } else {
        const args: Object[] = option.providerId.length > 0
          ? [session.id, option.id, option.providerId]
          : [session.id, option.id];
        result = await this.invokeContextRpc('maker:set-model', args);
        let runtimeSettingsFailed = false;
        if (nextEffort !== session.effort && (route !== null || nextEffort.length > 0)) {
          try {
            await this.invokeContextRpc('maker:set-effort', [session.id, nextEffort]);
          } catch (e) {
            runtimeSettingsFailed = true;
          }
        }
        // 模型切换必须写穿 false；目标模型不支持 Fast 时，不能把旧 true 留在服务端。
        if (!sameFastSpeed(nextFastMode, nextFastTier, session.fastMode, session.fastModeTier)) {
          try {
            await this.invokeContextRpc('maker:set-fast-mode', [session.id, nextFastWire]);
        } catch (e) {
            runtimeSettingsFailed = true;
          }
        }
        if (runtimeSettingsFailed && this.isCurrentPageLifecycle(lifecycleGeneration)) {
          uiToast(this.getUIContext(), '模型已切换，部分运行设置更新失败');
          if (ticket !== null || offer !== null) throw new Error('MODEL_ROUTING_RUNTIME_INCOMPLETE');
        }
        await this.loadPendingAgentSwitchIntent();
      }
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (ticket !== null) await this.completeRoutingSelection(ticket);
      else if (offer !== null) {
        await AppServices.instance.modelRouting.bindOfferAfterSwitch(this.deviceId, this.sessionId, offer);
        this.retryQueueError(expectedTailRecoveryId, true, confirmedRecoveryClientId);
      } else if (this.routingSession.binding !== null) await this.stopRouting();
      const receipt = recordOrEmpty(result);
      if (!offer && receipt['accepted'] !== false && receipt['superseded'] !== true && receipt['previousSettingsRetained'] !== true) {
        this.finishSafetySwitch(refusal, option.id, ticket);
      }
      if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)
        && readBool(result as Record<string, Object>, 'deferred', false)) {
        if (!staged && !readBool(result as Record<string, Object>, 'pendingUntilSend', false)) {
          uiToast(this.getUIContext(), '将在当前运行结束后切换模型');
        }
      }
      setTimeout(() => {
        if (this.isCurrentPageLifecycle(lifecycleGeneration)
          && this.pendingModelSelectionKey === selectionKey) {
          this.pendingModelSelectionKey = '';
        }
      }, 800);
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        this.pendingModelSelectionKey = '';
        this.safetyRetry.cancel();
        this.cancelRoutingSelection(ticket);
        uiToast(this.getUIContext(), this.invokeFailureText(e, '模型切换失败，请重试'));
      }
    } finally {
      this.cancelRoutingSelection(ticket);
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
    }
  }

  private async selectComposerEffort(option: ComposerChoiceOption): Promise<void> {
    if (this.runtimeRouteLocked()) return;
    const session = this.session();
    if (session === undefined || this.contextRpcBusy || session.effort === option.id) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.contextRpcBusy = true;
    try {
      await this.invokeContextRpc('maker:set-effort', [session.id, option.id]);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      const model = this.currentModelOption();
      if (model !== null) {
        const next = new Map(this.modelEffortMemory);
        next.set(this.modelMemoryKey(model), option.id);
        this.modelEffortMemory = next;
      }
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), this.invokeFailureText(e, '推理强度更新失败，请重试'));
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
    }
  }

  private async setFastMode(enabled: boolean, tier: string = ''): Promise<void> {
    if (this.runtimeRouteLocked()) return;
    const session = this.session();
    if (session === undefined || this.contextRpcBusy || !this.currentModelSupportsFastMode()
      || sameFastSpeed(session.fastMode, session.fastModeTier, enabled, tier)) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.contextRpcBusy = true;
    try {
      // 超快原样发 'ultrafast'（与 Mobile setFastMode 同口径）。
      await this.invokeContextRpc('maker:set-fast-mode', [session.id, fastModeWireValue(enabled, tier)]);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      const model = this.currentModelOption();
      if (model !== null) this.rememberModelSpeed(model, enabled, tier);
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), this.invokeFailureText(e, 'Fast 模式更新失败，请重试'));
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.contextRpcBusy = false;
    }
  }

  private positiveIntegerOrDefault(value: string, fallback: number): number {
    const trimmed = value.trim();
    if (trimmed.length === 0) {
      return fallback;
    }
    const parsed = Number(trimmed);
    return Number.isInteger(parsed) && parsed > 0 ? parsed : fallback;
  }

  private async startGoal(): Promise<void> {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    const objective = this.goalObjective.trim();
    if (objective.length === 0 || this.goalActionBusy || this.isCreationBlockingRemoteOps()) {
      if (objective.length === 0) {
        uiToast(this.getUIContext(), '请先填写目标');
      }
      return;
    }
    const limits = new GoalStartOptions();
    limits.maxTurns = this.positiveIntegerOrDefault(this.goalMaxTurns, -1);
    limits.budgetTokens = this.positiveIntegerOrDefault(this.goalBudgetTokens, -1);
    limits.noProgressLimit = this.positiveIntegerOrDefault(this.goalNoProgressLimit, 3);
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.goalActionBusy = true;
    try {
      // unknown 状态下先权威回读，避免快照尚未返回时覆盖已存在的目标。
      const statusSynced = await AppServices.instance.goals.refresh(this.deviceId, this.sessionId);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (!statusSynced) {
        uiToast(this.getUIContext(), '无法确认当前目标状态，请重试');
        return;
      }
      const existing = AppServices.instance.goals.getState(this.sessionId, this.deviceId);
      if (existing !== null) {
        this.goalState = existing;
        uiToast(this.getUIContext(), '当前任务已有目标');
        return;
      }
      await AppServices.instance.goals.start(this.deviceId, this.sessionId, objective, limits);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.goalState = AppServices.instance.goals.getState(this.sessionId, this.deviceId);
      this.inputGeneration = this.inputSession.advance();
      this.setComposerDocument(emptyComposerDocument());
      this.closeContextSheet();
      this.contextSheetPage = 'main';
      this.takeOverTailAfterSend();
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '目标启动失败，请重试');
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.goalActionBusy = false;
    }
  }

  private async pauseOrResumeGoal(): Promise<void> {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    if (this.goalState === null || this.goalActionBusy || this.isCreationBlockingRemoteOps()) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.goalActionBusy = true;
    try {
      if (this.goalState.status === 'active') {
        await AppServices.instance.goals.pause(this.deviceId, this.sessionId);
      } else {
        await AppServices.instance.goals.resume(this.deviceId, this.sessionId);
      }
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.goalState = AppServices.instance.goals.getState(this.sessionId, this.deviceId);
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '目标状态更新失败，请重试');
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.goalActionBusy = false;
    }
  }

  private confirmClearGoal(): void {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    if (this.goalActionBusy || this.isCreationBlockingRemoteOps()) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    void uiConfirm(this.getUIContext(), uiConfirmCopy('终止目标',
      '目标会停止自动推进，但已经产生的消息会保留。', '终止目标', '取消', true))
      .then((confirmed: boolean): void => {
        if (!confirmed || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
        void this.clearGoal();
      });
  }

  private async clearGoal(): Promise<void> {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    if (this.isCreationBlockingRemoteOps()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.goalActionBusy = true;
    try {
      await AppServices.instance.goals.clear(this.deviceId, this.sessionId);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.goalState = null;
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '目标终止失败，请重试');
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.goalActionBusy = false;
    }
  }

  private goalStatusText(status: string): string {
    if (status === 'active') return '自动推进中';
    if (status === 'paused') return '已暂停';
    if (status === 'blocked') return '等待处理';
    if (status === 'complete') return '已完成';
    if (status === 'budgetLimited') return '已达到 token 上限';
    if (status === 'usageLimited') return '等待用量恢复';
    return status.length > 0 ? status : '状态未知';
  }

  private shouldDeferComposerSend(): boolean {
    return this.sideChatPending || this.isCreationBlockingRemoteOps()
      || AppServices.instance.inputQueue.shouldDeferNewInput(this.sessionId);
  }

  private async send(): Promise<void> {
    if (this.session()?.taskMove !== undefined) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const serialized: SerializedComposerDocument = serializeComposerDocument(this.composerDocument);
    serialized.voiceDictation = this.voiceDictation;
    const text = serialized.text;
    if (this.sending || this.incomingImportBusy || this.pickingImages || this.pickingFiles) return;
    if (pendingInteractionsBlockRemoteComposer(this.pendingInteractions)) {
      uiToast(this.getUIContext(), '请先处理待确认请求');
      return;
    }
    if (this.editingQueueClientId.length > 0) {
      this.saveQueueEdit();
      return;
    }
    if (this.editingMessageClientId.length > 0) {
      void this.submitMessageEdit();
      return;
    }
    if (!this.incomingDraftRestored || this.incomingBlocked || !this.incomingDocumentReady()) { void this.consumeIncomingShare(); return; }
    const learn = parseLearnCommand(text, this.selectedLearnRoute === 'agent-skill');
    if (learn.matched && !this.sideChatPending && !AppServices.instance.isSharedTaskPeer(this.deviceId)) {
      if (this.questionReadingSection !== null) this.jumpToLatest(false);
      else this.closeQuestionReading();
      this.sendLearnCommand(learn);
      return;
    }
    if (this.deviceDisabled) {
      uiToast(this.getUIContext(), '设备已关闭远程控制，仅可查看');
      return;
    }
    const adopting = this.imageQueue.hasUploading() || this.fileQueue.hasUploading() || this.fileQueue.hasDeferredFiles();
    if (this.imageQueue.hasFailed()) {
      uiToast(this.getUIContext(), '请重试或移除上传失败的图片');
      return;
    }
    if (this.fileQueue.hasFailed()) {
      uiToast(this.getUIContext(), '请重试或移除上传失败的文件');
      return;
    }
    const readyImages = this.imageQueue.readyImages();
    const readyFiles = this.fileQueue.readyFiles();
    if (!adopting && text.length === 0 && readyImages.length === 0 && readyFiles.length === 0) return;
    const s = this.session();
    if (s === undefined) {
      this.error = '任务信息缺失，请返回列表重新进入';
      return;
    }
    if (!this.composerModelReselectionExempt(text, false)
      && sessionSendNeedsModelReselection(this.modelVisibilityOverrides, s, this.pendingAgentSwitchIntent)) {
      this.error = this.v12String('v132_model_reselection_required');
      this.openComposerControlPopup('model');
      return;
    }
    if (this.questionReadingSection !== null) this.jumpToLatest(false);
    else this.closeQuestionReading();
    this.voiceRun.clearRecovery();
    this.voiceLearning?.flush();
    this.selectedLearnRoute = '';
    // 只把稳定 localId 交给附件队列；@State/@Prop 镜像可能不是同一对象引用。
    const sentImageIds = this.imageQueue.images.map((image: ComposerImage) => image.localId);
    const sentSources = new Map(this.imageSources);
    for (const image of this.imageQueue.images) {
      if (image.status === 'ready' && image.ref !== null && image.ref.url.length > 0 && image.uri.length > 0) {
        sentSources.set(image.ref.url, image.uri);
        AppServices.instance.localAttachmentPreviews.remember(this.deviceId, image.ref.url, image.uri);
      }
    }
    this.imageSources = sentSources;
    const sentFileIds = this.fileQueue.files.map((file: ComposerFile) => file.localId);
    const deferForCreation = this.shouldDeferComposerSend();
    let reservedClientId = '';
    let incomingClientId = '';
    const incoming = this.incomingDelivery;
    const bridge = AppServices.instance.incomingComposer;
    this.incomingHandoff = true;
    let storage: CreationAttachmentFiles | undefined;
    try {
      let batch: NewSessionAttachments | undefined;
      if (adopting) {
        this.sending = true;
        const attachments = new NewSessionAttachments(this.deviceId, this.imageQueue.images, this.fileQueue.files);
        const revision = this.composerInputRevision;
        storage = new CreationAttachmentFiles(this.getUIContext().getHostContext() as common.UIAbilityContext);
        reservedClientId = AppServices.instance.inputQueue.createDocumentClientId();
        batch = await attachments.copyForCreation(storage, reservedClientId);
        if (!this.isCurrentPageLifecycle(lifecycleGeneration) || revision !== this.composerInputRevision
          || this.imageQueue.images.length !== sentImageIds.length || this.fileQueue.files.length !== sentFileIds.length
          || this.imageQueue.images.some((image: ComposerImage, index: number): boolean => image.localId !== sentImageIds[index])
          || this.fileQueue.files.some((file: ComposerFile, index: number): boolean => file.localId !== sentFileIds[index])
          || this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch
          || this.session()?.id !== s.id) {
          storage.remove(reservedClientId);
          return;
        }
      }
      if (incoming !== null && bridge !== null) {
        if (!reservedClientId) reservedClientId = AppServices.instance.inputQueue.createDocumentClientId();
        incomingClientId = reservedClientId;
        if (!this.incomingDocumentReady()) throw new Error('INCOMING_COMPOSER_STALE');
        incoming.document = this.composerDocument;
        bridge.prepareInput(incoming, reservedClientId);
      }
      this.cancelArchiveForSend();
      if (batch) {
        AppServices.instance.inputQueue.adoptUploads(this.deviceId, s, serialized, reservedClientId, batch, this.shouldDeferComposerSend());
      } else if (deferForCreation) {
        reservedClientId = AppServices.instance.inputQueue.deferDocument(
          this.deviceId, s, serialized, readyImages, readyFiles, reservedClientId);
      } else {
        reservedClientId = AppServices.instance.inputQueue.reserveDocument(
          this.deviceId, s, serialized, readyImages, readyFiles, reservedClientId);
      }
      if (!reservedClientId) throw new Error('任务输入队列未就绪');
      if (incoming !== null && bridge !== null) {
        if (!AppServices.instance.inputQueue.hasPersistedDocument(this.deviceId, this.sessionId, reservedClientId)) throw new Error('INCOMING_COMPOSER_RESERVATION_MISSING');
        void bridge.reconcileInput(incoming.target, reservedClientId, 'owned');
        this.incomingDelivery = null;
      }
    } catch (e) {
      if (incoming !== null && bridge !== null && incomingClientId) {
        try {
          AppServices.instance.inputQueue.discardReserved(this.deviceId, this.sessionId, incomingClientId);
          void bridge.reconcileInput(incoming.target, incomingClientId, 'absent');
        } catch { this.incomingBlocked = true; }
      }
      if (storage && reservedClientId) storage.remove(reservedClientId);
      this.error = `消息未保存：${e instanceof Error ? e.message : String(e)}`;
      return;
    } finally {
      this.incomingHandoff = false;
      if (adopting && this.isCurrentPageLifecycle(lifecycleGeneration)) this.sending = false;
    }
    // 点发送后当帧清空 composer；同一个 clientId 的 pending 气泡立即进入消息流。
    this.inputGeneration = this.inputSession.advance();
    this.composerDocument = emptyComposerDocument();
    this.input = '';
    this.voiceDictation = false;
    this.composerInputRevision += 1;
    AppServices.instance.composerDrafts.clear(this.sessionId, this.deviceId);
    this.syncedDraft?.clear('sent');
    if (adopting) {
      this.imageQueue.handOffUploads();
      this.fileQueue.swapTray([]);
    } else {
      this.imageQueue.removeSent(sentImageIds);
      this.fileQueue.removeSent(sentFileIds);
    }
    this.error = '';
    this.collapseComposerAfterSend();
    if (deferForCreation || adopting) {
      this.refreshQueueState();
      this.takeOverTailAfterSend(reservedClientId);
      return;
    }
    this.sending = true;
    this.cancelArchiveForSend();
    const dispatch = AppServices.instance.inputQueue.enqueueDocument(
      this.deviceId, s, serialized, readyImages, readyFiles, reservedClientId);
    // The store publishes its optimistic bubble before awaiting the remote enqueue.
    dispatch.then((clientId: string) => {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.sending = false;
      if (!clientId) this.error = '任务输入队列未就绪';
    }).catch((e: Error) => {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.sending = false;
      this.refreshQueueState();
      if (!this.queueBubbles.some((bubble: PendingQueueBubble): boolean =>
        bubble.clientId === reservedClientId && bubble.phase === 'failed')) {
        this.error = `消息未确认发送：${e.message}`;
      }
    });
    this.takeOverTailAfterSend(reservedClientId);
  }

  private canSendRichMessage(): boolean {
    return this.paneActive && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch
      && !this.sending && !this.deviceDisabled && !this.leavingDetailPage
      && !this.isCreationBlockingRemoteOps() && this.session() !== undefined && this.session()?.taskMove === undefined
      && !pendingInteractionsBlockRemoteComposer(this.pendingInteractions);
  }

  private async sendRichMessage(text: string, clientId: string): Promise<boolean> {
    if (!this.canSendRichMessage() || AppServices.instance.client.getStatus(this.deviceId) !== 'online') return false;
    const session = this.session();
    if (session === undefined) return false;
    if (!this.composerModelReselectionExempt(text, false)
      && sessionSendNeedsModelReselection(this.modelVisibilityOverrides, session, this.pendingAgentSwitchIntent)) {
      this.error = this.v12String('v132_model_reselection_required');
      this.openComposerControlPopup('model');
      return false;
    }
    const scope = this.presentationScope();
    const queue = AppServices.instance.inputQueue;
    const delivery = queue.getInputDeliveryState(scope.sessionId, clientId, scope.deviceId);
    if (delivery === 'accepted' || delivery === 'pending') return true;
    if (delivery === 'removed') return false;
    const tracked = queue.getInputDeliveryClientIds(scope.sessionId, scope.deviceId).includes(clientId)
      || queue.isLocallyFailed(clientId);
    if (tracked && !queue.canRetryInputDelivery(scope.sessionId, clientId, scope.deviceId)) return false;
    this.cancelArchiveForSend();
    this.sending = true;
    try {
      if (queue.shouldDeferNewInput(scope.sessionId)) {
        const document = new SerializedComposerDocument();
        document.text = text;
        return queue.deferDocument(scope.deviceId, session, document, [], [], clientId).length > 0;
      }
      return (await queue.enqueueText(scope.deviceId, session, text, [], clientId)).length > 0;
    } catch (_error) {
      return false;
    } finally {
      if (this.isCurrentPresentationScope(scope)) this.sending = false;
    }
  }

  private sendLearnCommand(command: LearnCommandMatch): void {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    if (this.sending || this.incomingImportBusy || this.incomingBlocked || !this.incomingDraftRestored
      || this.deviceDisabled || this.isCreationBlockingRemoteOps()) return;
    if (this.composerImages.length > 0 || this.composerFiles.length > 0) {
      uiToast(this.getUIContext(), '技能学习命令不能同时发送附件'); return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration, epoch = AppServices.instance.auth.sessionEpoch;
    const deviceId = this.deviceId, sessionId = this.sessionId;
    const incoming = this.incomingDelivery, bridge = AppServices.instance.incomingComposer;
    let actionId = '';
    try {
      if (incoming !== null && bridge !== null) {
        actionId = AppServices.instance.inputQueue.createDocumentClientId(); incoming.document = this.composerDocument; bridge.prepareCommand(incoming, actionId);
        this.incomingBlocked = true;
      }
    } catch { this.error = this.v12String('incoming_share_failed'); return; }
    this.cancelArchiveForSend();
    this.sending = true; this.incomingHandoff = incoming !== null;
    const request = buildLearnStartRequest(command, sessionId);
    this.invokeContextRpc('learn:start', [request]).then((result: Object | undefined) => {
      if (epoch !== AppServices.instance.auth.sessionEpoch) return;
      const data: Record<string, Object> = {};
      if (result !== undefined && result !== null && typeof result === 'object' && !Array.isArray(result)) {
        const record = result as Record<string, Object>;
        data['runId'] = readStr(record, 'runId'); data['detail'] = readStr(record, 'detail');
      }
      if (incoming !== null && bridge !== null) {
        // Only the actual learn run receipt may commit this action. No input outbox is forged.
        void bridge.completeCommand(incoming.target, actionId, readStr(data, 'runId'));
      }
      data['input'] = command.input;
      AppServices.instance.messages.appendLocalSystemCard(sessionId, 'learn', data, deviceId);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.incomingDelivery = null; this.incomingBlocked = false;
      this.inputGeneration = this.inputSession.advance();
      this.setComposerDocument(emptyComposerDocument(), false);
      AppServices.instance.composerDrafts.clear(sessionId, deviceId);
      this.syncedDraft?.clear('sent');
      this.collapseComposerAfterSend();
      this.selectedLearnRoute = ''; this.takeOverTailAfterSend();
    }).catch((e: Error) => {
      if (epoch !== AppServices.instance.auth.sessionEpoch) return;
      const data: Record<string, Object> = {};
      data['error'] = e.message.indexOf('learn-busy') >= 0 ? 'learn-busy' : 'learn-failed';
      data['detail'] = e.message; data['input'] = command.input;
      AppServices.instance.messages.appendLocalSystemCard(sessionId, 'learn', data, deviceId);
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        if (incoming !== null) { this.incomingBlocked = true; this.error = this.v12String('v132_delivery_unknown'); }
        else uiToast(this.getUIContext(), '技能学习未启动，草稿已保留');
      }
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        this.sending = false; this.incomingHandoff = false; void this.consumeIncomingShare();
      }
    });
  }

  /** 最后一条用户消息可以编辑重发（首条同样可编辑；被控端会权威核对是否仍是最新）。 */
  private canEditMessage(item: RenderMessageItem): boolean {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return false;
    if (item.kind !== 'user' || item.message === undefined || this.deviceDisabled
      || this.isCreationBlockingRemoteOps() || this.session() === undefined) return false;
    const clientId = item.message.clientId.length > 0 ? item.message.clientId : item.message.id;
    return clientId.length > 0 && clientId === lastUserMessageClientId(this.items) && !isQueuedBatchFollower(item.message);
  }

  /**
   * 进入消息编辑：原文载入底部输入框，暂存用户原本的草稿。不在这里中断运行中的任务——
   * 放弃编辑时任务应照常继续，发送时才中断（对齐 Mobile beginMessageEdit）。
   */
  private beginMessageEdit(captured: RenderMessageItem): void {
    const item = this.currentPresentationItem(captured);
    if (item === null) return;
    const message = item.message;
    if (message === undefined || !this.canEditMessage(item) || this.messageEditSubmitting
      || this.sending || this.incomingImportBusy || !this.incomingDraftRestored) return;
    const clientId = message.clientId.length > 0 ? message.clientId : message.id;
    if (clientId.length === 0 || this.editingMessageClientId === clientId) return;
    // 排队消息是针对回退前的旧上下文写的，重发会排到它们后面，先让用户处理队列。
    if (this.editingQueueClientId.length > 0 || AppServices.instance.inputQueue.getProjection(
      this.sessionId, this.deviceId).pendingQueue.length > 0) {
      uiToast(this.getUIContext(), this.v12String('v135_edit_queue_not_empty'));
      return;
    }
    if (!this.imageQueue.allSettled() || !this.fileQueue.allSettled()) {
      uiToast(this.getUIContext(), this.v12String('v135_edit_uploads_pending'));
      return;
    }
    // 输入框里的附件属于用户自己的草稿，不能混进这条消息重发。
    if (this.imageQueue.images.length > 0 || this.fileQueue.files.length > 0) {
      uiToast(this.getUIContext(), this.v12String('v135_edit_tray_not_empty'));
      return;
    }
    if (this.editingMessageClientId.length === 0) this.messageEditStash = this.composerDocument;
    this.messageEditSeq += 1;
    this.editingMessageClientId = clientId;
    this.voiceEditDictation = false;
    this.messageEditHint = new MessageEditRollbackHint();
    this.messageEditImages = item.images.slice();
    this.messageEditFiles = item.files.slice();
    this.error = '';
    this.setComposerDocument(textComposerDocument(item.originalBody ?? item.body), false);
    this.expandComposerForEditing(true);
    this.loadMessageEditHint(clientId, this.messageEditSeq);
  }

  /** 静默预览文件回滚影响（运行中会被拒绝，只是不提示）；失败不阻塞发送。 */
  private loadMessageEditHint(clientId: string, seq: number): void {
    const lifecycle = this.pageLifecycleGeneration;
    void AppServices.instance.messages.rewindPreview(this.deviceId, this.sessionId, clientId)
      .then((preview: RewindPreview) => {
        if (!this.isCurrentPageLifecycle(lifecycle) || seq !== this.messageEditSeq) return;
        this.messageEditHint = messageEditRollbackHint(preview);
      }).catch(() => {});
  }

  private messageEditHintText(): string {
    if (this.messageEditHint.kind === 'files') {
      return this.v12String('v135_edit_rollback_hint', this.messageEditHint.count);
    }
    return this.messageEditHint.kind === 'conversation-only' ? this.v12String('v135_edit_conversation_only') : '';
  }

  private finishMessageEdit(): void {
    this.messageEditSeq += 1;
    this.editingMessageClientId = '';
    this.messageEditHint = new MessageEditRollbackHint();
    this.messageEditImages = [];
    this.messageEditFiles = [];
  }

  /** 放弃编辑：原样恢复进入编辑前的草稿。提交途中不能放弃。 */
  private cancelMessageEdit(): void {
    if (this.editingMessageClientId.length === 0 || this.messageEditSubmitting) return;
    const stash = this.messageEditStash;
    this.finishMessageEdit();
    this.messageEditStash = new ComposerDocument();
    this.setComposerDocument(stash); this.syncedDraft?.resume(); void this.consumeIncomingShare();
  }

  /** 编辑期间出现了更新的用户消息或排队内容：本条不再能编辑，退出编辑（对齐 Mobile）。 */
  private reconcileMessageEdit(): void {
    if (this.editingMessageClientId.length === 0 || this.messageEditSubmitting) return;
    const latest = lastUserMessageClientId(this.items);
    const queued = AppServices.instance.inputQueue.getProjection(this.sessionId, this.deviceId).pendingQueue.length;
    if ((latest.length > 0 && latest !== this.editingMessageClientId) || queued > 0) this.cancelMessageEdit();
  }

  /**
   * 发送编辑：回退到这条消息（requireLatestUser，运行中先停止并有限重试），再用编辑后的内容重发。
   * 提交锁覆盖「回退 → 重发 → 恢复草稿」全程；回退失败时保持编辑态、内容不丢。
   * 回退提交后用户离开了任务：替代内容与暂存草稿都写进该任务自己的草稿。
   */
  private async submitMessageEdit(): Promise<void> {
    const clientId = this.editingMessageClientId;
    const session = this.session();
    if (clientId.length === 0 || session === undefined || this.messageEditSubmitting || this.sending) return;
    if (!this.imageQueue.allSettled() || !this.fileQueue.allSettled()) {
      uiToast(this.getUIContext(), this.v12String('v135_edit_uploads_pending'));
      return;
    }
    const document = this.composerDocument;
    const serialized = serializeComposerDocument(document);
    serialized.voiceDictation = this.voiceEditDictation;
    const trayImages = this.imageQueue.readyImages();
    const trayFiles = this.fileQueue.readyFiles();
    const images = this.messageEditImages.concat(trayImages);
    const files = this.messageEditFiles.concat(trayFiles);
    // 空文本又没有附件的重发会变成「只回退不重发」，那是「回到此处」不是编辑。
    if (serialized.text.trim().length === 0 && images.length === 0 && files.length === 0) return;
    if (AppServices.instance.inputQueue.getProjection(this.sessionId, this.deviceId).pendingQueue.length > 0) {
      uiToast(this.getUIContext(), this.v12String('v135_edit_queue_not_empty'));
      return;
    }
    if (sessionSendNeedsModelReselection(this.modelVisibilityOverrides, session, this.pendingAgentSwitchIntent)) {
      this.error = this.v12String('v132_model_reselection_required');
      this.openComposerControlPopup('model');
      return;
    }
    const lifecycle = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const seq = this.messageEditSeq;
    const stash = this.messageEditStash;
    const onPage = (): boolean => this.isCurrentPageLifecycle(lifecycle)
      && this.sessionId === sessionId && this.deviceId === deviceId;
    const stillCurrent = (): boolean => seq === this.messageEditSeq && onPage();
    const persistToTaskDraft = async (replacement: ComposerDocument | null): Promise<void> => {
      const stored = await AppServices.instance.composerDrafts.read(sessionId, deviceId);
      AppServices.instance.composerDrafts.save(sessionId, mergeMessageEditDraft(stored, stash, replacement), deviceId);
    };
    const stopOptions = AppServices.instance.inputQueue.stopOptions(deviceId, sessionId, session);
    this.messageEditSubmitting = true;
    this.sending = true;
    this.error = '';
    try {
      let updated: RemoteSession | null = null;
      try {
        updated = await commitMessageEditRewind<RemoteSession | null>(
          (options: MessageEditRewindOptions): Promise<RemoteSession | null> =>
            AppServices.instance.messages.rewindCommit(deviceId, sessionId, clientId, options),
          this.messageEditHint.kind === 'conversation-only',
          (): void => { void AppServices.instance.inputQueue.stop(deviceId, sessionId, stopOptions).catch((error: Error) => {
            if (stillCurrent()) this.error = this.invokeFailureText(error, this.v12String('v135_edit_failed'));
          }); },
          stillCurrent);
      } catch (e) {
        if (stillCurrent()) {
          const key = messageEditErrorKey(e as Object);
          this.error = key.length > 0 ? this.v12String(key)
            : this.invokeFailureText(e as Object, this.v12String('v135_edit_failed'));
        }
        return;
      }
      if (updated !== null && updated.id.length > 0) AppServices.instance.tasks.upsertSession(deviceId, updated);
      if (!stillCurrent()) {
        // 旧回合已在被控端软删，用户途中离开了任务：内容落到该任务草稿，回来时可见。
        await persistToTaskDraft(document);
        void AppServices.instance.messages.reloadSession(deviceId, sessionId).catch(() => {});
        return;
      }
      // 先退出编辑态，再按正常投递通道重发（不解释本地 / 桌面命令，重发的是已捕获的原文）。
      this.inputGeneration = this.inputSession.advance();
      this.finishMessageEdit();
      this.collapseComposerAfterSend();
      this.composerDocument = emptyComposerDocument();
      this.input = '';
      this.composerInputRevision += 1;
      this.imageQueue.removeSent(trayImages.length > 0
        ? this.imageQueue.images.map((image: ComposerImage) => image.localId) : []);
      this.fileQueue.removeSent(trayFiles.length > 0
        ? this.fileQueue.files.map((file: ComposerFile) => file.localId) : []);
      try {
        await AppServices.instance.messages.reloadSession(deviceId, sessionId);
      } catch (_error) {
        // 消息窗口同步只是尽力而为，不能打断重发与草稿恢复。
      }
      const target = this.session() ?? session;
      try {
        this.cancelArchiveForSend();
        const acceptedId = await AppServices.instance.inputQueue.enqueueDocument(deviceId, target, serialized, images, files);
        if (acceptedId && onPage()) this.takeOverTailAfterSend(acceptedId);
      } catch (e) {
        // 未确认的消息留在队列里可重试，内容不丢。
        if (onPage()) this.error = `消息未确认发送：${e instanceof Error ? e.message : String(e)}`;
      }
      if (!onPage()) {
        await persistToTaskDraft(null);
        return;
      }
      // 一律合并：等待期间用户新输入的内容不能被暂存草稿覆盖。
      this.setComposerDocument(mergeMessageEditDraft(this.composerDocument, stash, null));
      this.messageEditStash = new ComposerDocument();
    } finally {
      if (this.isCurrentPageLifecycle(lifecycle)) {
        this.messageEditSubmitting = false;
        this.sending = false; void this.consumeIncomingShare();
      }
    }
  }

  private queueItem(clientId: string): QueuedInputItem | null {
    const store = AppServices.instance.inputQueue;
    const waiting = store.editableConnectionInput(this.deviceId, this.sessionId, clientId);
    if (waiting !== undefined) return waiting;
    const queue = store.getProjection(this.sessionId, this.deviceId).pendingQueue;
    for (let i = 0; i < queue.length; i++) {
      if (queue[i].clientId === clientId) return queue[i];
    }
    return null;
  }

  private ownsSharedInput(clientId: string): boolean {
    return !AppServices.instance.isSharedTaskPeer(this.deviceId)
      || AppServices.instance.inputQueue.isLocallyOwnedInput(this.deviceId, this.sessionId, clientId);
  }
  private editMaintenance(clientId: string): void {
    const item = AppServices.instance.inputQueue.maintenanceDraft(this.deviceId, this.sessionId, clientId);
    this.maintenanceItem = item;
    this.maintenanceEditId = item?.clientId ?? '';
    this.maintenanceText = item ? composerDocumentProjectedText(
      composerDocumentFromPersistedContent(item.persistedContent) ?? textComposerDocument(item.text)) : '';
  }

  private saveMaintenance(): void {
    const item = this.maintenanceItem;
    if (!item) return;
    const before = composerDocumentFromPersistedContent(item.persistedContent) ?? textComposerDocument(item.text);
    const edited = serializeComposerDocument(reconcileComposerProjectedText(before, this.maintenanceText, true));
    try {
      AppServices.instance.inputQueue.saveMaintenanceDraft(this.deviceId, this.sessionId, item, edited);
      this.editMaintenance('');
    } catch (_) {
      uiToast(this.getUIContext(), '消息未保存，请核对内容和发送状态');
    }
  }

  private beginQueueEdit(clientId: string): void {
    if (!this.ownsSharedInput(clientId)) return;
    if (this.queueActionBlocked() || this.sending || this.pickingImages || this.pickingFiles
      || this.editingQueueClientId === clientId || this.incomingImportBusy
      || this.incomingHandoff || !this.incomingDraftRestored || this.editingMessageClientId.length > 0) return;
    if (this.imageQueue.hasUploading() || this.fileQueue.hasUploading()) {
      uiToast(this.getUIContext(), this.v12String('v135_edit_uploads_pending'));
      return;
    }
    const item = this.queueItem(clientId);
    if (item === null) return;
    this.cancelQueueEdit();
    const lifecycle = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const revision = ++this.queueEditRevision;
    const lease = new QueueEditLease(util.generateRandomUUID());
    this.queueLease = lease;
    this.stashedComposerDocument = this.composerDocument;
    this.editingQueueClientId = clientId;
    this.voiceEditDictation = false;
    this.stashedQueueEditImages = this.imageQueue.swapTray([]);
    this.stashedQueueEditFiles = this.fileQueue.swapTray([]);
    this.imageQueue.restoreReady(item.images, true);
    this.fileQueue.restoreReady(item.files, true);
    this.imageQueue.images.forEach((image: ComposerImage): void => { this.borrowedQueueEditIds.add(image.localId); });
    this.fileQueue.files.forEach((file: ComposerFile): void => { this.borrowedQueueEditIds.add(file.localId); });
    this.setComposerDocument(
      composerDocumentFromPersistedContent(item.persistedContent) ?? textComposerDocument(item.text), false);
    this.expandComposerForEditing(true);
    this.selectedQueueClientId = '';
    const accountEpoch = this.paneAccountEpoch;
    const lock = this.queueEditUnlock.then((): Promise<void> => {
      if (accountEpoch !== AppServices.instance.auth.sessionEpoch) return Promise.resolve();
      return AppServices.instance.inputQueue.setEditLock(deviceId, sessionId, clientId, true, lease);
    });
    this.queueEditLockReady = lock;
    void lock.catch((): void => {
      if (!this.isCurrentPageLifecycle(lifecycle) || revision !== this.queueEditRevision) return;
      this.cancelQueueEdit();
      uiToast(this.getUIContext(), '无法锁定这条队列消息');
    });
  }

  private saveQueueEdit(): void {
    const clientId = this.editingQueueClientId;
    if (clientId.length === 0 || this.queueActionBlocked()
      || !this.imageQueue.allSettled() || !this.fileQueue.allSettled()) return;
    const serialized = serializeComposerDocument(this.composerDocument);
    serialized.voiceDictation = this.voiceEditDictation;
    const images = this.imageQueue.readyImages();
    const files = this.fileQueue.readyFiles();
    if (serialized.text.length === 0 && images.length === 0 && files.length === 0) return;
    const lifecycle = this.pageLifecycleGeneration;
    const revision = this.queueEditRevision;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const current = (): boolean => this.isCurrentPageLifecycle(lifecycle) && revision === this.queueEditRevision;
    this.queueBusy = true;
    this.sending = true;
    const write = this.queueEditLockReady.then((): Promise<void> => {
      if (!current()) return Promise.resolve();
      this.queueEditWriteAttempted = true;
      return AppServices.instance.inputQueue.updateDocument(deviceId, sessionId, clientId, serialized, images, files);
    });
    this.queueEditWrite = write;
    void write.then((): void => {
      if (current()) {
        this.cancelQueueEdit();
        this.collapseComposerAfterSend();
      }
    }).catch((): void => {
      if (current()) uiToast(this.getUIContext(), '队列消息未保存，请重试');
    }).finally((): void => {
      if (this.isCurrentPageLifecycle(lifecycle)) {
        this.queueBusy = false;
        this.sending = false;
        void this.consumeIncomingShare();
      }
    });
  }

  private suspendQueueEdit(): void {
    if (!this.editingQueueClientId || this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch) return;
    if (this.sending) {
      this.cancelQueueEdit();
      return;
    }
    const edit = new SuspendedQueueEdit();
    edit.client = this.editingQueueClientId;
    edit.document = this.composerDocument;
    edit.images = this.imageQueue.swapTray(this.stashedQueueEditImages);
    edit.files = this.fileQueue.swapTray(this.stashedQueueEditFiles);
    edit.borrowed = this.borrowedQueueEditIds;
    edit.lease = this.queueLease;
    edit.ready = this.queueEditLockReady;
    edit.attempted = this.queueEditWriteAttempted;
    edit.voice = this.voiceEditDictation;
    AppServices.instance.inputQueue.suspendedEdits.set(JSON.stringify([this.deviceId, this.sessionId]), edit);
    this.queueEditRevision++;
    this.borrowedQueueEditIds = new Set();
    this.stashedQueueEditImages = [];
    this.stashedQueueEditFiles = [];
    this.queueEditWriteAttempted = false;
    this.editingQueueClientId = '';
    this.setComposerDocument(this.stashedComposerDocument, false);
    this.stashedComposerDocument = emptyComposerDocument();
  }

  private resumeQueueEdit(): void {
    if (this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch) return;
    const key = JSON.stringify([this.deviceId, this.sessionId]);
    const edits = AppServices.instance.inputQueue.suspendedEdits;
    const edit = edits.get(key);
    if (!edit) return;
    edits.delete(key);
    this.editingQueueClientId = edit.client;
    this.queueLease = edit.lease;
    this.queueEditLockReady = edit.ready;
    this.stashedComposerDocument = this.composerDocument;
    this.stashedQueueEditImages = this.imageQueue.swapTray(edit.images);
    this.stashedQueueEditFiles = this.fileQueue.swapTray(edit.files);
    this.borrowedQueueEditIds = edit.borrowed;
    this.queueEditWriteAttempted = edit.attempted;
    this.voiceEditDictation = edit.voice;
    this.setComposerDocument(edit.document, false);
    this.expandComposerForEditing(true);
    const revision = ++this.queueEditRevision;
    void edit.ready.catch((): void => {
      if (revision === this.queueEditRevision) this.cancelQueueEdit();
    });
    this.cancelMissingQueueEdit();
  }

  private cancelMissingQueueEdit(): void {
    if (this.editingQueueClientId && !this.sending
      && AppServices.instance.inputQueue.hasHostQueue(this.sessionId, this.deviceId)
      && this.queueItem(this.editingQueueClientId) === null) this.cancelQueueEdit();
  }

  private cancelQueueEdit(): void {
    const clientId = this.editingQueueClientId;
    if (clientId.length === 0) return;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const accountEpoch = this.paneAccountEpoch;
    this.queueEditRevision += 1;
    // 已提交或 ACK 不明的附件都可能属于远端，不回收；在途 picker/上传不能进入原草稿。
    this.imageQueue.cancelPicking();
    this.fileQueue.cancelPicking();
    if (!this.queueEditWriteAttempted && accountEpoch === AppServices.instance.auth.sessionEpoch) {
      for (const image of this.imageQueue.images) {
        if (!this.borrowedQueueEditIds.has(image.localId)) this.imageQueue.remove(image.localId);
      }
      for (const file of this.fileQueue.files) {
        if (!this.borrowedQueueEditIds.has(file.localId)) this.fileQueue.remove(file.localId);
      }
    }
    this.imageQueue.removeSent(this.imageQueue.images.map((item: ComposerImage): string => item.localId));
    this.fileQueue.removeSent(this.fileQueue.files.map((item: ComposerFile): string => item.localId));
    this.imageQueue.swapTray(this.stashedQueueEditImages);
    this.fileQueue.swapTray(this.stashedQueueEditFiles);
    this.stashedQueueEditImages = [];
    this.stashedQueueEditFiles = [];
    this.borrowedQueueEditIds.clear();
    this.queueEditWriteAttempted = false;
    this.editingQueueClientId = '';
    this.setComposerDocument(this.stashedComposerDocument, false);
    this.stashedComposerDocument = emptyComposerDocument();
    this.syncedDraft?.resume();
    this.composerInputRevision += 1;
    const lease = this.queueLease;
    const lock = this.queueEditLockReady;
    const write = this.queueEditWrite;
    this.queueEditWrite = Promise.resolve();
    this.queueEditUnlock = Promise.all([lock.catch((): void => {}), write.catch((): void => {})])
      .then((): Promise<void> => {
        if (accountEpoch !== AppServices.instance.auth.sessionEpoch) return Promise.resolve();
        return AppServices.instance.inputQueue.setEditLock(deviceId, sessionId, clientId, false, lease);
      }).catch((): void => {});
    void this.consumeIncomingShare();
  }

  private canDeletePendingInput(item: PendingQueueBubble): boolean {
    return !this.queueActionBlocked() && (!this.remoteControlsUnavailable ||
      AppServices.instance.inputQueue.describePendingDeletion(this.deviceId, this.sessionId, item.clientId)?.effect === 'local');
  }

  private async confirmPendingDelete(item: PendingQueueBubble): Promise<void> {
    if (!this.canDeletePendingInput(item)) return;
    if (item.phase !== 'unsent' && !this.ownsSharedInput(item.clientId)) return;
    const queue = AppServices.instance.inputQueue;
    const lifecycle = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const clientId = item.clientId;
    const current = (): boolean => this.isCurrentPageLifecycle(lifecycle)
      && deviceId === this.deviceId && sessionId === this.sessionId;
    let intent: PendingInputDeleteIntent | null = queue.describePendingDeletion(deviceId, sessionId, clientId);
    while (intent !== null) {
      const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy(
        this.v12String('v143_pending_delete_title'),
        this.v12String(intent.effect === 'local' ? 'v143_pending_delete_local' : 'v143_pending_delete_host'),
        this.v12String('v143_pending_delete_confirm'), this.v12String('v143_pending_delete_cancel'), true));
      if (!confirmed || !current() || !this.canDeletePendingInput(item)) return;
      this.queueBusy = true;
      this.selectedQueueClientId = '';
      if (this.editingQueueClientId === clientId) this.cancelQueueEdit();
      let changed = false;
      try {
        changed = await queue.confirmPendingDeletion(intent, current) === 'changed';
      } catch (error) {
        if (current()) {
          uiToast(this.getUIContext(), this.invokeFailureText(error, this.v12String('v143_ui_pending_delete_failed')));
        }
      } finally {
        if (current()) this.queueBusy = false;
      }
      if (!changed || !current()) return;
      intent = queue.describePendingDeletion(deviceId, sessionId, clientId);
    }
  }

  private piContextReselectionError(message: string, reason: string = ''): boolean {
    return reason === 'MODEL_WINDOW_TARGET_CONTEXT_UNKNOWN'
      || message === 'MODEL_WINDOW_TARGET_CONTEXT_UNKNOWN' || message.includes('[MODEL_WINDOW_TARGET_CONTEXT_UNKNOWN]');
  }

  private recoveryFailureText(): string {
    const recovery = this.newSessionRecovery;
    if (this.piContextReselectionError(recovery.error)) return this.v12String('v151_pi_context_reselect');
    if (recovery.failureKind === 'unknown') return this.v12String('v143_ui_creation_unknown');
    if (recovery.failureKind === 'worktree') {
      const reason = recovery.worktreeUnavailableReason;
      const detail = reason === undefined ? recovery.error
        : this.v12String('v143_ui_worktree_' + reason.replace('-', '_'));
      return this.v12String('v143_ui_worktree_failed', detail || recovery.error);
    }
    return recovery.error;
  }

  private beginCreationModelChange(): void {
    if (!this.newSessionRecovery.canChangeModel) return;
    this.creationModelRecovery = true;
    this.openComposerControlPopup('model');
  }

  private async applyCreationRecoveryModel(option: ComposerModelOption): Promise<void> {
    const lifecycle = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const route = new ModelRoute();
    route.agentKind = option.pickerHarness || this.composerAgentKind();
    route.providerId = option.providerId;
    route.model = option.id;
    route.agentDeviceId = option.agentDeviceId;
    if (route.agentKind !== 'acp') {
      route.effort = this.modelEffortForRow(option);
      route.fastMode = this.modelSpeedForRow(option) === 'ultrafast' ? MODEL_SPEED_ULTRAFAST : this.modelFastForRow(option);
    }
    this.creationModelRecovery = false;
    this.dismissComposerControlPopup('model');
    const changed = await AppServices.instance.newSessionCreations.changeFailedCreationModel(deviceId, sessionId, route);
    if (!changed && this.isCurrentPageLifecycle(lifecycle) && sessionId === this.sessionId) {
      uiToast(this.getUIContext(), this.v12String('v143_ui_model_change_failed'));
    }
  }

  private useCreationProjectFolder(): void {
    void AppServices.instance.newSessionCreations.useProjectDirectory(this.deviceId, this.sessionId);
  }

  private async confirmDeleteFailedCreation(): Promise<void> {
    if (!this.newSessionRecovery.canDelete) return;
    const lifecycle = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy(
      this.v12String('v143_ui_creation_delete_title'), this.v12String('v143_ui_creation_delete_body'),
      this.v12String('v143_pending_delete_confirm'), this.v12String('v143_pending_delete_cancel'), true));
    if (!confirmed || !this.isCurrentPageLifecycle(lifecycle) || sessionId !== this.sessionId) return;
    const result = await AppServices.instance.newSessionCreations.deleteFailedCreation(deviceId, sessionId);
    if (!this.isCurrentPageLifecycle(lifecycle) || sessionId !== this.sessionId) return;
    if (result === 'confirmed') {
      if (!this.isEmbedded()) this.leaveDetailPage();
    } else if (result === 'rejected' || result === 'unknown') {
      uiToast(this.getUIContext(), this.v12String('v143_ui_creation_delete_failed'));
    }
  }

  private moveQueueItem(clientId: string, direction: number): void {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    if (this.queueActionBlocked()) return;
    const queue = AppServices.instance.inputQueue.getProjection(
      this.sessionId, this.deviceId).pendingQueue;
    const index = queue.findIndex((item: QueuedInputItem) => item.clientId === clientId);
    if (index < 0) return;
    const targetIndex = direction < 0 ? index - 1 : index + 2;
    if (targetIndex < 0 || targetIndex > queue.length) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.queueBusy = true;
    const anchor: Record<string, Object> = {};
    if (direction < 0) anchor['beforeClientId'] = queue[index - 1].clientId;
    else anchor['afterClientId'] = queue[index + 1].clientId;
    AppServices.instance.inputQueue.move(
      deviceId, sessionId, clientId, targetIndex, anchor,
    ).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '队列顺序未更新，请重试');
      }
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.queueBusy = false;
    });
  }

  private steerQueueItem(clientId: string): void {
    if (this.queueActionBlocked() || this.queueExecutionPaused || !this.sessionStreaming) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.queueBusy = true;
    this.selectedQueueClientId = '';
    AppServices.instance.inputQueue.steer(deviceId, sessionId, clientId).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '插话未发送，请重试');
      }
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.queueBusy = false;
    });
  }

  private retryQueueItem(clientId: string): void {
    if (this.queueActionBlocked()) return;
    if (!AppServices.instance.inputQueue.canRetryInputDelivery(this.sessionId, clientId, this.deviceId)) {
      void this.recheckQueueDelivery(clientId, AppServices.instance.inputQueue.showDeliveryCheckAndRetry(
        this.deviceId, this.sessionId, clientId));
      return;
    }
    const scope = this.presentationScope();
    this.queueBusy = true;
    this.cancelArchiveForSend();
    AppServices.instance.inputQueue.retry(scope.deviceId, scope.sessionId, clientId).catch((error: Error) => {
      if (this.isCurrentPresentationScope(scope)) this.showQueueRetryFailure(scope, clientId, error);
    }).finally(() => {
      if (this.isCurrentPresentationScope(scope)) this.queueBusy = false;
    });
  }

  private showQueueRetryFailure(scope: TaskPresentationScope, clientId: string, error: Object): void {
    const queue = AppServices.instance.inputQueue;
    const safe = queue.canRetryInputDelivery(scope.sessionId, clientId, scope.deviceId);
    const deliveryHint = queue.showDeliveryCheckAndRetry(scope.deviceId, scope.sessionId, clientId)
      ? 'v166_delivery_unknown' : 'v132_delivery_unknown';
    uiToast(this.getUIContext(), this.v12String(isRemoteBusyError(error)
      ? 'v132_remote_busy' : safe ? 'v132_delivery_send_failed' : deliveryHint));
  }

  private async recheckQueueDelivery(clientId: string, retryAfterCheck: boolean = false): Promise<void> {
    if (this.queueActionBlocked()) return;
    const scope = this.presentationScope();
    this.queueBusy = true;
    try {
      if (retryAfterCheck) this.cancelArchiveForSend();
      const queue = AppServices.instance.inputQueue;
      const refreshed = retryAfterCheck
        ? await queue.retryDeliveryWithCheck(scope.deviceId, scope.sessionId, clientId)
        : await queue.refresh(scope.deviceId, scope.sessionId);
      if (!this.isCurrentPresentationScope(scope)) return;
      if (retryAfterCheck && refreshed) return;
      if (!retryAfterCheck && !refreshed) throw new Error('Input delivery status unavailable');
      const state = AppServices.instance.inputQueue.getInputDeliveryState(scope.sessionId, clientId, scope.deviceId);
      const safe = AppServices.instance.inputQueue.canRetryInputDelivery(scope.sessionId, clientId, scope.deviceId);
      const deliveryHint = retryAfterCheck ? 'v166_delivery_unknown' : 'v132_delivery_unknown';
      const key = state === 'accepted' ? 'v132_delivery_accepted' : state === 'pending'
        ? 'v132_delivery_pending' : state === 'removed' ? 'v132_delivery_removed'
          : safe ? (state === 'unknown' ? 'v132_delivery_absent' : 'v132_delivery_check_done') : deliveryHint;
      uiToast(this.getUIContext(), this.v12String(key));
    } catch (error) {
      if (this.isCurrentPresentationScope(scope)) {
        if (retryAfterCheck) this.showQueueRetryFailure(scope, clientId, error);
        else uiToast(this.getUIContext(), this.v12String(isRemoteBusyError(error)
          ? 'v132_remote_busy' : 'v132_delivery_check_failed'));
      }
    } finally {
      if (this.isCurrentPresentationScope(scope)) this.queueBusy = false;
    }
  }

  private async changeQueueHold(item: PendingQueueBubble): Promise<void> {
    if (this.queueActionBlocked()) return;
    const lifecycle = this.pageLifecycleGeneration;
    this.selectedQueueClientId = '';
    this.queueBusy = true;
    try {
      await AppServices.instance.inputQueue.setHold(this.deviceId, this.sessionId, item.clientId, item.hold === 'available');
    } catch {
      if (this.isCurrentPageLifecycle(lifecycle)) uiToast(this.getUIContext(), this.v12String('v165_queue_update_failed'));
    } finally {
      if (this.isCurrentPageLifecycle(lifecycle)) this.queueBusy = false;
    }
  }

  private resumeQueue(): void {
    if (this.queueActionBlocked()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.queueBusy = true;
    AppServices.instance.inputQueue.resume(deviceId, sessionId).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '队列未恢复，请重试');
      }
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.queueBusy = false;
    });
  }

  private async mutateUnsentBubble(item: PendingQueueBubble, action: string): Promise<void> {
    if (this.queueActionBlocked()) return;
    const lifecycle = this.pageLifecycleGeneration;
    this.queueBusy = true;
    try {
      await AppServices.instance.inputQueue.mutateUnsent(this.deviceId, this.sessionId,
        item.clientId, item.unsentGeneration, action);
    } catch (error) {
      if (this.isCurrentPageLifecycle(lifecycle)) {
        uiToast(this.getUIContext(), this.invokeFailureText(error, this.v12String('v140_unsent_action_failed')));
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycle)) this.queueBusy = false;
    }
  }

  private queueRetryAvailable(): boolean {
    return this.queueErrorRetryText.length > 0
      && (this.queueTailRecoveryAction.length === 0 || this.queueTailRecoveryAction === 'retry');
  }

  private continueQueueError(): void {
    const session = this.session();
    if (session === undefined || !this.sessionOpenResolved || !this.queueCanContinueError
      || this.sessionStreaming || this.queueActionBlocked()) return;
    const lifecycle = this.pageLifecycleGeneration;
    const document = new SerializedComposerDocument();
    document.text = CONTINUE_AFTER_ERROR_PROMPT;
    this.queueBusy = true;
    this.cancelArchiveForSend();
    AppServices.instance.inputQueue.enqueueDocument(this.deviceId, session, document, [], [], '', false).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycle)) uiToast(this.getUIContext(), '任务未能继续，请检查连接后重试');
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycle)) this.queueBusy = false;
    });
  }

  private retryQueueError(expectedTailRecoveryId: string = this.queueTailRecoveryId,
    afterModelSwitch: boolean = false, confirmedRecoveryClientId: string = this.queueRecoveryClientId): void {
    if (this.queueActionBlocked() || (afterModelSwitch ? !this.queueErrorRetryText : !this.queueRetryAvailable())) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.queueBusy = true;
    this.cancelArchiveForSend();
    AppServices.instance.inputQueue.retryLastError(deviceId, sessionId, expectedTailRecoveryId, confirmedRecoveryClientId).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '重试失败，请检查电脑端状态');
      }
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.queueBusy = false;
    });
  }

  private clearQueueError(): void {
    if (this.queueActionBlocked()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.queueBusy = true;
    AppServices.instance.inputQueue.clearError(deviceId, sessionId, this.queueTailRecoveryId).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '暂时无法忽略该错误');
      }
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.queueBusy = false;
    });
  }

  // ─── Composer 上下文与图片附件 ──────────────────────────────────────────────

  private openContextSheet(): void {
    if (this.sending || this.pickingImages || this.pickingFiles || this.deviceDisabled) {
      return;
    }
    this.contextSheetPage = 'main';
    this.contextSelectedUris = [];
    try {
      this.recentPickerController.setData(DataType.SET_SELECTED_URIS, []);
    } catch (e) {
      // Picker 尚未挂载时无需清理；新组件会从空选择开始。
    }
    if (!this.contextSheetOpen && !this.composerPickerOpen()) {
      this.restoreComposerFocusOnSheetDisappear = this.composerFocused;
    }
    this.getUIContext().getFocusController().clearFocus();
    this.detailComposerSheetOpen = false;
    this.contextSheetOpen = true;
  }

  private selectRecentImage(uri: string): void {
    if (uri.length === 0 || this.contextSelectedUris.includes(uri)) {
      return;
    }
    if (this.contextSelectedUris.length >= this.imageQueue.remainingSlots()) {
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
    this.closeContextSheet();
    this.contextSelectedUris = [];
    this.imageQueue.enqueue(uris);
  }

  /** Sheet 行点击入口：先校验容量并收起 Sheet，再交给共享队列选图。 */
  private pickImages(): void {
    if (this.pickingImages || this.sending) {
      return;
    }
    if (this.imageQueue.remainingSlots() <= 0) {
      uiToast(this.getUIContext(), `最多添加 ${MAX_COMPOSER_IMAGES} 张图片`);
      return;
    }
    this.closeContextSheet();
    this.imageQueue.pickImages(getContext(this) as common.UIAbilityContext,
        (files: ComposerFileCandidate[]): void => this.fileQueue.enqueueFiles(files));
  }

  private takePhoto(): void {
    if (this.pickingImages || this.sending) {
      return;
    }
    if (this.imageQueue.remainingSlots() <= 0) {
      uiToast(this.getUIContext(), `最多添加 ${MAX_COMPOSER_IMAGES} 张图片`);
      return;
    }
    this.closeContextSheet();
    this.imageQueue.takePhoto(getContext(this) as common.UIAbilityContext);
  }

  private pickFiles(): void {
    if (this.pickingFiles || this.sending) return;
    if (this.fileQueue.remainingSlots() <= 0) {
      uiToast(this.getUIContext(), '每条消息最多添加 20 个附件');
      return;
    }
    this.closeContextSheet();
    this.fileQueue.pick(getContext(this) as common.UIAbilityContext,
        (uris: string[]): void => this.imageQueue.enqueue(uris));
  }

  private abort(): void {
    if (this.queueActionBlocked() || this.queuePaused) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.queueBusy = true;
    const queue = AppServices.instance.inputQueue;
    queue.stop(deviceId, sessionId, queue.stopOptions(deviceId, sessionId, this.session())).catch((error: Error) => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.error = this.invokeFailureText(error, error.message);
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.queueBusy = false;
    });
  }

  private retryLoad(): void {
    this.loadFailed = false;
    this.sendTail.review();
    this.initialScrolled = false;
    this.initialScrollSettling = true;
    this.initialScrollGeneration += 1;
    this.taskReadDwell.reset();
    this.initialLoadGeneration += 1;
    this.sessionOpenResolved = false;
    this.initialLoadResolved = false;
    this.showInitialSync = false;
    this.followingLatest = true;
    this.anchoredReplyKey = '';
    this.explicitReplyBottomKey = '';
    this.expandedDispatchReplies = [];
    this.hasNewMessages = false;
    this.visibleStartIndex = 0;
    this.visibleEndIndex = -1;
    this.listTouchStartY = 0;
    this.listTouchActive = false;
    this.listTouchPulledDown = false;
    this.listTouchPushedUp = false;
    this.hasOlderMessages = false;
    this.historyReviewIntent = false;
    this.initialHistoryAutofillRemaining = INITIAL_HISTORY_AUTOFILL_PAGES;
    this.historyLastAttemptCursor = '';
    this.syncMessageCount();
    this.beginInitialLoad();
  }

  private scheduleItemsRefresh(): void {
    if (!this.paneActive) return;
    if (this.itemsRefreshScheduled) return;
    this.itemsRefreshScheduled = true;
    const generation = this.itemsRefreshGeneration;
    setTimeout(() => {
      if (generation !== this.itemsRefreshGeneration) return;
      this.itemsRefreshScheduled = false;
      this.refreshItems();
    }, 0);
  }

  private syncInitialHistoryState(): void {
    const app = AppServices.instance;
    this.loadFailed = app.messages.loadFailed(this.sessionId, this.deviceId);
    if (!this.sessionSyncStarted || this.paneAccountEpoch !== app.auth.sessionEpoch) return;
    const confirmed = app.messages.historySyncedForRead(this.deviceId, this.sessionId);
    if (confirmed || this.loadFailed) {
      const firstRead = confirmed && !this.sessionOpenResolved;
      this.sessionOpenResolved = confirmed;
      this.initialLoadResolved = true;
      this.showInitialSync = false;
      this.paneResumePending = false;
      if (firstRead) app.teammateRoster.noteVisible(this.deviceId, this.sessionId);
    } else if (app.messages.isSessionSyncing(this.deviceId, this.sessionId) && this.items.length === 0) {
      if (this.initialLoadResolved) this.showInitialSync = true;
      this.initialLoadResolved = false;
      this.sessionOpenResolved = false;
    }
  }

  /** 历史 + 流式统一进入同一个渲染模型，并把会话是否正在流式传入聚合层。 */
  private refreshItems(): void {
    if (this.itemsRefreshScheduled) {
      this.itemsRefreshGeneration++;
      this.itemsRefreshScheduled = false;
    }
    if (!this.paneActive) return;
    if (this.questionReadingSection !== null && !this.questionReadingIsCurrent(this.questionReadingSection)) {
      this.closeQuestionReading();
    }
    this.syncMessageCount();
    const previousItems = this.items;
    const previousTailToken = this.renderTailToken(this.items);
    const projection = AppServices.instance.inputQueue.getProjection(
      this.sessionId, this.deviceId);
    const source = sideChatVisibleMessages(this.session(),
      AppServices.instance.messages.getMessagesWithStreaming(this.sessionId, this.deviceId));
    this.readingTail = taskReadingTail(source);
    if (this.readingPosition.target) this.readingPosition.unrestricted = true;
    this.syncInitialHistoryState();
    const visible = this.readingPosition.visible(source, HISTORY_PAGE_LIMIT, this.sessionOpenResolved && !this.loadFailed);
    if (this.readingPosition.hidden > 0) this.hasOlderMessages = true;
    let messages = appendAutoResumePendingMessage(visible, projection.autoResumePending);
    const deliveredClientIds = new Set<string>();
    for (let i = 0; i < source.length; i++) {
      if (source[i].clientId.length > 0) deliveredClientIds.add(source[i].clientId);
    }
    this.reconcilingDeliveredClientIds = true;
    try {
      AppServices.instance.inputQueue.setDeliveredClientIds(
        this.sessionId, deliveredClientIds, this.deviceId);
    } finally {
      this.reconcilingDeliveredClientIds = false;
    }
    messages = AppServices.instance.inputQueue.mergeSettlingMessages(this.deviceId, this.sessionId, messages);
    this.syncAskFollowUpIndex(messages, projection.pendingQueue.map((queued: QueuedInputItem) => queued.clientId));
    const streaming = AppServices.instance.messages.isSessionStreaming(this.sessionId, this.deviceId);
    const updates = AppServices.instance.messages.getTaskUpdates(this.sessionId, this.deviceId);
    if (this.backgroundDirty && this.onBackgroundTasks) {
      this.backgroundDirty = false;
      this.onBackgroundTasks(listSessionBackgroundTasks(source, updates, streaming, this.backgroundSnapshots));
    }
    const builtItems = buildRenderItems(
      messages,
      streaming,
      updates,
      AppServices.instance.messages.isMakerTurnRunning(this.sessionId, this.deviceId),
      projection.continuationTurnClientId,
      projection.continuationInFlightProjectionCapability,
      AppServices.instance.messages.isMakerTurnRunning(this.sessionId, this.deviceId),
      this.hasOlderMessages,
      this.isTeammateConversation() || this.session()?.source === 'bot',
      !!projection.error,
    );
    // 错误条已展示这条终止错误：历史里不再重复显示（错误后跟隐藏续跑行时它不在末尾，末尾规则管不到）。
    let activeId = projection.error ? projection.errorPersistId ||
      AppServices.instance.messages.activeErrorClientId(this.sessionId, this.deviceId, projection.error) : '';
    const tail = source[source.length - 1];
    if (!activeId && projection.error && tail?.role === 'error') {
      const content = errorContent(tail.content);
      const target = projection.tailRecoveryTarget || projection.recoveryClientId;
      const reply = readStr(tail.agentMeta, 'replyToClientId');
      if ((content.rawMessage || content.text) === projection.error && (!target || !reply || target === reply)
        && (!projection.errorReason || !content.reason || projection.errorReason === content.reason)) activeId = tail.clientId;
    }
    const nextItems = withoutActiveErrorRow(builtItems, activeId);
    if (AppServices.instance.companionReplyTargetPreference.enabled
      && (this.isTeammateConversation() || this.session()?.source === 'bot')) attachCompanionReplyQuotes(nextItems);
    const nextTailToken = this.renderTailToken(nextItems);
    const tailChanged = previousTailToken.length > 0 && previousTailToken !== nextTailToken;
    this.sessionStreaming = streaming;
    this.syncSafetyRetry();
    this.syncGenerationStatus();
    if (streaming) this.tailInterruptAcked = true;
    this.syncWorkClock(streaming);
    // 仅宽度变化才会让表格列宽缓存失效；消息增量不能把整窗表格重算一遍。
    this.reconcileCollapsedTodoCards(this.items, nextItems);
    const prependCount = this.loadingOlder
      ? this.historyRenderPrependCount(previousItems, nextItems) : 0;
    this.updateReadingHeight();
    this.items = nextItems;
    this.reconcileMessageEdit();
    if (this.subagentDetailKey.length > 0 && this.currentSubagentDetail() === null) {
      this.subagentDetailKey = '';
    }
    this.reconcileShareSelection();
    this.messageDataSource.replace(nextItems, prependCount,
      (item: RenderItem): string => this.renderItemNodeKey(item));
    this.backfillIncompleteTaskPlan(messages);
    this.reconcileSearchSelection();
    this.ensureVisibleImages();
    this.positionMessagesAfterRefresh(tailChanged, previousItems);
    this.syncTaskRead();
  }

  private restoreReadingFollow(confirmed: boolean): void {
    this.hasNewMessages = confirmed && taskReadingTailAdvanced(this.readingPosition.tail, this.readingTail);
    this.anchoredReplyKey = this.hasNewMessages ? '' : this.readingPosition.replyKey;
    this.followingLatest = !!this.anchoredReplyKey;
    this.historyReviewIntent = !this.followingLatest;
  }

  private positionMessagesAfterRefresh(tailChanged: boolean, previous: RenderItem[]): void {
    if (this.questionReadingSection !== null) {
      if (tailChanged) this.hasNewMessages = true;
      return;
    }
    if (this.paneResumePending) {
      if (tailChanged) this.hasNewMessages = true;
      return;
    }
    if (this.sessionOpenResolved && !this.loadFailed && this.cachedReadingAnchor) {
      const anchor = this.cachedReadingAnchor;
      this.cachedReadingAnchor = '';
      if (!this.readingPosition.target && this.renderItemIndexContainingAnchor(anchor) < 0) {
        this.readingPosition.anchor = '';
        this.initialScrolled = false;
        this.historyReviewIntent = false;
      } else if (!this.readingPosition.target) {
        this.restoreReadingFollow(true);
      }
    }
    if (this.items.length > 0 && (!this.initialScrolled || this.restoreReadingPending)) {
      this.positionOpeningMessages();
      return;
    }
    if (this.loadingOlder || this.readingPosition.target) return;
    if (this.openingAtBottom && this.sessionOpenResolved && this.followingLatest) {
      this.followLatestSoon();
      return;
    }
    if (this.anchoredReplyKey && !this.listTouchActive) {
      const index = this.latestAnchorableReply();
      if (index < 0 || this.items[index].key !== this.anchoredReplyKey || previous[index]?.key !== this.anchoredReplyKey) {
        this.anchoredReplyKey = '';
        this.followLatestSoon();
        return;
      }
    }
    if (!tailChanged) return;
    if (this.followingLatest) {
      this.followLatestSoon();
    } else {
      this.hasNewMessages = true;
    }
  }

  private historyRenderPrependCount(previous: RenderItem[], next: RenderItem[]): number {
    if (previous.length === 0 || next.length <= previous.length) return 0;
    const anchor = this.renderAnchorKey(previous[0], previous);
    if (anchor.length === 0) return 0;
    for (let i = 0; i < next.length; i++) {
      if (this.renderItemContainsAnchor(next[i], anchor)) return i;
    }
    return 0;
  }

  private backfillIncompleteTaskPlan(messages: RemoteMessage[]): void {
    const needsBackfill = this.hasOlderMessages
      && !latestTaskPlanWindowResolved(messages, true);
    if (!needsBackfill) {
      this.taskPlanBackfillPending = false;
      return;
    }
    if (this.taskPlanBackfillPending || this.loadingOlder) return;
    this.taskPlanBackfillPending = true;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    setTimeout(() => {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.taskPlanBackfillPending = false;
      if (!this.hasOlderMessages || this.loadingOlder) return;
      this.loadOlder(false, true);
    }, 0);
  }

  /** 尾部内容 token 同时覆盖同 key 的流式正文增长和工作组内部步骤变化。 */
  private renderTailToken(items: RenderItem[]): string {
    if (items.length === 0) return '';
    const item = items[items.length - 1];
    if (item.type === 'message') {
      const message = item as RenderMessageItem;
      const streaming = message.message !== undefined && message.message.isStreaming ? '1' : '0';
      return `${item.key}:message:${message.body.length}:${message.images.length}:${message.orcaDispatch.length}:${streaming}`;
    }
    if (item.type === 'work_group') {
      const work = item as RenderWorkGroupItem;
      return `${item.key}:work:${work.children.length}:${work.isStreaming ? '1' : '0'}:${this.renderTailToken(work.children)}`;
    }
    if (item.type === 'tool_group') {
      const tools = (item as RenderToolGroupItem).tools;
      if (tools.length === 0) return `${item.key}:tools:0`;
      const tool = tools[tools.length - 1];
      return `${item.key}:tools:${tools.length}:${tool.hasResult ? '1' : '0'}:${tool.resultText.length}:${tool.media.length}`;
    }
    if (item.type === 'tool_media') {
      const media = item as RenderToolMediaItem;
      return `${item.key}:media:${media.images.length}:${media.files.length}:${JSON.stringify(media.cardIds)}`;
    }
    if (item.type === 'agent_task') {
      const task = item as RenderAgentTaskItem;
      const status = this.agentTaskStatus(task);
      const progress = task.update !== null ? task.update.workflowProgress.length : 0;
      const card = `${item.key}:agent:${status}:${progress}`;
      return task.tool === null ? `${card}:${this.renderTailToken(items.slice(0, -1))}` : card;
    }
    if (item.type === 'subagent_group') {
      const group = item as RenderSubagentGroupItem;
      return `${item.key}:subagent:${group.status}:${group.children.length}:${this.renderTailToken(group.children)}`;
    }
    if (item.type === 'thinking') {
      return `${item.key}:thinking:${(item as RenderThinkingItem).body.length}`;
    }
    return item.key;
  }

  /** List 顶部的“加载更早消息”也是一个 ListItem，所有渲染项索引都要补这个偏移。 */
  private renderListIndex(renderIndex: number): number {
    return renderIndex + (this.hasOlderMessages ? 1 : 0);
  }

  private renderItemContainsClientId(item: RenderItem, clientId: string): boolean {
    if (clientId.length === 0) return false;
    if (item.type === 'message') {
      const message = (item as RenderMessageItem).message;
      return message !== undefined && (message.clientId === clientId || message.id === clientId);
    }
    if (item.type === 'work_group') {
      const children = (item as RenderWorkGroupItem).children;
      return children.some((child: RenderItem) => this.renderItemContainsClientId(child, clientId));
    }
    if (item.type === 'subagent_group') {
      const children = (item as RenderSubagentGroupItem).children;
      return children.some((child: RenderItem) => this.renderItemContainsClientId(child, clientId));
    }
    return false;
  }

  private messageRenderIndex(clientId: string): number {
    for (let i = 0; i < this.items.length; i++) {
      if (this.renderItemContainsClientId(this.items[i], clientId)) return i;
    }
    return -1;
  }

  private sourceFocusNodeId(clientId: string): string {
    return 'task-focus:' + JSON.stringify([this.deviceId, this.sessionId, clientId]);
  }

  private revealFocusedMessage(item: RenderItem, clientId: string): void {
    if (item.type !== 'work_group' && item.type !== 'subagent_group') return;
    const children = item.type === 'work_group'
      ? (item as RenderWorkGroupItem).children : (item as RenderSubagentGroupItem).children;
    const child = children.find((row: RenderItem): boolean => this.renderItemContainsClientId(row, clientId));
    if (child === undefined) return;
    if (!this.isIn(this.expandedWorkGroups, item.key)) {
      this.expandedWorkGroups = this.expandedWorkGroups.concat([item.key]);
      this.ensureImageUrls(children);
    }
    this.revealFocusedMessage(child, clientId);
  }

  private focusMessageTarget(): void {
    if (!this.paneActive) return;
    const target = this.readingPosition.target;
    if (target.length === 0) return;
    if (this.readingPosition.hidden) {
      this.readingPosition.unrestricted = true;
      this.refreshItems();
      if (this.readingPosition.target !== target) return;
    }
    const index = this.messageRenderIndex(target);
    if (index >= 0) {
      const nested = this.items[index].type !== 'message';
      this.initialScrolled = true;
      this.initialScrollSettling = false;
      this.cachedReadingAnchor = '';
      this.followingLatest = false;
      if (nested) this.revealFocusedMessage(this.items[index], target);
      this.readingPosition.anchor = '';
      this.focusedMessageClientId = target;
      // 深链定位只在首次找目标期间屏蔽自动分页；定位成功后必须解除，
      // 否则用户随后滚到顶部永远不会触发近顶预取。
      this.readingPosition.target = '';
      const generation = this.messageFocusGeneration;
      const atTop = this.questionFocusAtTop;
      if (atTop) this.closeSearch();
      this.questionFocusAtTop = false;
      setTimeout(() => {
        if (generation !== this.messageFocusGeneration) return;
        const currentIndex = this.messageRenderIndex(target);
        if (currentIndex < 0) return;
        this.listScroller.scrollToIndex(this.renderListIndex(currentIndex), !nested,
          nested || atTop ? ScrollAlign.START : ScrollAlign.CENTER);
        if (nested) this.centerFocusedWorkChild(target, generation, atTop);
      }, 80);
      setTimeout(() => {
        if (generation === this.messageFocusGeneration
          && this.focusedMessageClientId === target) this.focusedMessageClientId = '';
      }, 1800);
      return;
    }
    if (!this.sessionOpenResolved || this.messageFocusLoadStarted) return;
    this.messageFocusLoadStarted = true;
    const generation = ++this.messageFocusGeneration;
    AppServices.instance.messages.loadAroundClientId(this.deviceId, this.sessionId, target, 60).then((found: boolean) => {
      if (generation !== this.messageFocusGeneration) return;
      this.refreshItems();
      this.messageFocusLoadStarted = false;
      if (found && this.messageRenderIndex(target) >= 0) {
        this.focusMessageTarget();
      } else {
        const questionJump = this.questionFocusAtTop;
        this.readingPosition.target = '';
        this.questionFocusAtTop = false;
        if (!questionJump) {
          this.initialScrolled = false;
          this.scrollToBottomOnce();
        }
        uiToast(this.getUIContext(), '找不到这条消息，可能已被删除');
      }
    }).catch(() => {
      if (generation !== this.messageFocusGeneration) return;
      this.messageFocusLoadStarted = false;
      if (this.questionFocusAtTop) {
        this.readingPosition.target = '';
        this.questionFocusAtTop = false;
      }
      uiToast(this.getUIContext(), '消息定位失败，请检查连接后重试');
    });
  }

  private centerFocusedWorkChild(target: string, generation: number, atTop: boolean = false): void {
    setTimeout((): void => {
      if (generation !== this.messageFocusGeneration || this.listTouchActive) return;
      const context = this.getUIContext();
      const geometry = context.getComponentUtils();
      const row = geometry.getRectangleById(this.sourceFocusNodeId(target));
      const list = geometry.getRectangleById(this.sourceFocusNodeId(''));
      if (row.size.height <= 0 || list.size.height <= 0) return;
      const delta = row.windowOffset.y - list.windowOffset.y
        + (atTop ? 0 : (row.size.height - list.size.height) / 2);
      const scroller = this.questionReadingSection !== null ? this.questionReadingScroller : this.listScroller;
      scroller.scrollBy(0, context.px2vp(delta));
    }, 0);
  }

  private hasQueueStateBanner(): boolean {
    return this.heldQueueCount > 0 || this.queuePauseBanner || this.queueProjectionError.length > 0 || this.queueErrorRetryText.length > 0
      || this.queueCredentialWaiting || this.queueAbortPending || this.queueNetworkRecoveryWaiting.length > 0;
  }

  /** 固定的尾部 sentinel 索引；必须覆盖消息后的状态卡、尾部卡和排队气泡。 */
  private bottomSentinelListIndex(): number {
    return messageListBottomIndex(
      this.hasOlderMessages,
      this.items.length,
      this.hasQueueStateBanner(),
      this.tailPresentation() !== null,
      this.queueBubbles.length,
    );
  }

  private latestAnchorableReply(): number {
    if (this.queueBubbles.length > 0 || this.queueInteractionLocked || this.queueProjectionError
      || this.focusedSearchItemKey || this.readingPosition.target || this.editingMessageClientId) return -1;
    return latestTurnReplyIndex(this.items);
  }

  private holdOrAnchorLatestReply(): boolean {
    if (!this.readMessageListMounted) return false;
    const replyIndex = this.latestAnchorableReply();
    if (replyIndex < 0) {
      this.anchoredReplyKey = '';
      return false;
    }
    const key = this.items[replyIndex].key;
    if (this.anchoredReplyKey === key) return true;
    this.anchoredReplyKey = '';
    if (this.explicitReplyBottomKey === key || this.messageAreaHeight <= 0) return false;
    this.explicitReplyBottomKey = '';
    const listIndex = this.renderListIndex(replyIndex);
    let height = 0;
    try {
      height = this.listScroller.getItemRect(listIndex).height;
      for (let i = replyIndex + 1; i < this.items.length; i++) {
        const item = this.items[i];
        if (item.type !== 'message' || (item as RenderMessageItem).kind !== 'assistant'
          || (item as RenderMessageItem).message?.systemCardType) break;
        height += this.listScroller.getItemRect(this.renderListIndex(i)).height;
      }
    } catch (_) { return false; }
    const question = replyQuestionIndex(this.items, replyIndex);
    let lead = estimatedQuestionLead(this.items, question, replyIndex, this.expandedWorkGroups);
    if (question >= 0 && !lead) {
      try {
        const rect = this.listScroller.getItemRect(this.renderListIndex(question));
        if (rect.height > 0) lead = this.listScroller.getItemRect(listIndex).y - rect.y;
      } catch (_) { lead = 0; }
    }
    const target = longReplyTarget(replyIndex, question, lead, height, this.messageAreaHeight);
    if (target < 0) return false;
    this.anchoredReplyKey = key;
    this.initialScrollSettling = false;
    this.listScroller.scrollToIndex(this.renderListIndex(target), false, ScrollAlign.START, { extraOffset: LengthMetrics.vp(-16) });
    return true;
  }

  /** 贴底态的流式补滚；不在用户回看历史或 prepend 期间抢阅读位置。 */
  private followLatestSoon(): void {
    if (this.questionReadingSection !== null) return;
    if (!residentPaneAllowsPositioning(this.paneActive, this.paneResumePending)) return;
    // 手势期间不排队自动滚动；尾部仍会更新，松手后由用户位置决定是否继续跟随。
    if (this.listTouchActive) return;
    if (this.followScrollScheduled) {
      this.followScrollTrailingRequested = true;
      return;
    }
    this.followScrollScheduled = true;
    this.followScrollTrailingRequested = false;
    const lifecycle = this.pageLifecycleGeneration;
    const sessionGeneration = this.initialScrollGeneration;
    const followGeneration = this.followScrollGeneration;
    const scroll = (isLast: boolean): void => {
      if (!this.isCurrentPageLifecycle(lifecycle) || followGeneration !== this.followScrollGeneration) return;
      if (isLast) {
        this.followScrollScheduled = false;
        if (this.followScrollTrailingRequested) {
          this.followScrollTrailingRequested = false;
          this.followLatestSoon();
        }
      }
      if (sessionGeneration !== this.initialScrollGeneration
        || !residentPaneAllowsPositioning(this.paneActive, this.paneResumePending)
        || !canFollowLatest(this.followingLatest, this.listTouchActive, this.loadingOlder,
          this.items.length > 0 || this.queueBubbles.length > 0)) return;
      if (this.sendTail.active) {
        const reply = this.latestAnchorableReply();
        if (reply >= 0) {
          const question = replyQuestionIndex(this.items, reply);
          this.sendTail.observeReply(this.items[reply].key, question < 0 ? '' :
            (this.items[question] as RenderMessageItem).message?.clientId ?? '');
        }
      }
      if (this.openingAtBottom) {
        const reply = this.latestAnchorableReply();
        this.explicitReplyBottomKey = reply >= 0 ? this.items[reply].key : '';
        if (this.sessionOpenResolved && this.readMessageListMounted) this.openingAtBottom = false;
      }
      if (this.sendTail.active || !this.holdOrAnchorLatestReply()) {
        this.listScroller.scrollToIndex(this.bottomSentinelListIndex(), false, ScrollAlign.END);
      }
    };
    for (let i = 0; i < FOLLOW_LATEST_RETRY_DELAYS.length; i++) {
      const isLast = i === FOLLOW_LATEST_RETRY_DELAYS.length - 1;
      setTimeout(() => scroll(isLast), FOLLOW_LATEST_RETRY_DELAYS[i]);
    }
  }

  /**
   * 用户主动发送被本地接受后强制接管尾部。
   *
   * `followLatestSoon` 在 `followingLatest === false` 时直接返回，所以历史阅读态下
   * 只请求滚动是无效的：用户自己发了消息，必须回到底部并持续跟随流式回复
   * （对齐 Mobile scrollToBottom 的显式重锚：follow=true + 清 reading-older + 跳底）。
   *
   * 只在发送被接受后调用；未被接受的失败发送不改变阅读位置。用户之后主动上翻
   * 仍是关闭跟随的来源，这里不做任何长期锁定。
   */
  private takeOverTailAfterSend(clientId: string = ''): void {
    const previous = latestTurnReplyIndex(this.items);
    const question = previous < 0 ? -1 : replyQuestionIndex(this.items, previous);
    const currentReply = !!clientId && question >= 0
      && (this.items[question] as RenderMessageItem).message?.clientId === clientId;
    if (currentReply) this.sendTail.review();
    else this.sendTail.accepted(clientId, previous < 0 ? '' : this.items[previous].key);
    this.messageFocusGeneration++;
    this.readingPosition.target = '';
    this.initialScrolled = true;
    this.initialScrollSettling = false;
    this.listTouchActive = false;
    this.listTouchPulledDown = false;
    this.listTouchPushedUp = false;
    this.jumpToLatest(false, currentReply);
    this.followLatestSoon();
  }

  /** 返回消息范围选择使用的稳定身份：clientId 优先，兼容旧历史 id / render key。 */
  private shareMessageId(item: RenderMessageItem): string {
    const message = item.message;
    if (message !== undefined) {
      if (message.clientId.length > 0) return message.clientId;
      if (message.id.length > 0) return message.id;
    }
    return item.key;
  }

  /** 与 Mobile isShareableMessage 对齐：只允许普通 user / assistant 正文。 */
  private isShareableMessageItem(item: RenderItem): boolean {
    if (item.type !== 'message') return false;
    const message = item as RenderMessageItem;
    if (message.hidden || message.orcaCard !== null
      || (message.kind !== 'user' && message.kind !== 'assistant')) return false;
    if (message.message === undefined) return message.key.length > 0;
    const source = message.message;
    if (source.systemCardType.length > 0 || source.isSyntheticTrigger || source.presentedAsAgent) {
      return false;
    }
    return Object.keys(readObj(source.agentMeta, 'hookSource')).length === 0
      && this.shareMessageId(message).length > 0;
  }

  /** 收集当前真正可见的 user / assistant 消息；折叠工作组不递归进入。 */
  private collectVisibleShareableMessages(
    items: RenderItem[],
    output: RenderMessageItem[],
    insideExpandedWorkGroup: boolean = false,
  ): void {
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (this.isShareableMessageItem(item)) {
        output.push(item as RenderMessageItem);
        continue;
      }
      if (item.type === 'work_group') {
        const group = item as RenderWorkGroupItem;
        // 每层工作过程独立展开；分享不能越过尚未展开的子组。
        if (this.isIn(this.expandedWorkGroups, group.key)) {
          this.collectVisibleShareableMessages(group.children, output, true);
        }
        continue;
      }
      if (item.type === 'subagent_group') {
        const group = item as RenderSubagentGroupItem;
        // Subagent 自己仍有独立展开入口，不能因为外层 work_group 展开而越过它。
        if (this.isIn(this.expandedWorkGroups, group.key)) {
          this.collectVisibleShareableMessages(group.children, output, false);
        }
      }
    }
  }

  private visibleShareableMessages(): RenderMessageItem[] {
    const output: RenderMessageItem[] = [];
    this.collectVisibleShareableMessages(this.currentReadingItems(), output);
    return output;
  }

  private visibleShareableMessageIds(): string[] {
    const messages = this.visibleShareableMessages();
    const ids: string[] = [];
    for (let i = 0; i < messages.length; i++) {
      const id = this.shareMessageId(messages[i]);
      if (id.length > 0 && ids.indexOf(id) < 0) ids.push(id);
    }
    return ids;
  }

  private selectedShareableMessages(): RenderMessageItem[] {
    const messages = this.visibleShareableMessages();
    const orderedIds: string[] = [];
    const byId = new Map<string, RenderMessageItem>();
    for (let i = 0; i < messages.length; i++) {
      const id = this.shareMessageId(messages[i]);
      if (id.length === 0 || byId.has(id)) continue;
      orderedIds.push(id);
      byId.set(id, messages[i]);
    }
    const selectedIds = this.shareSelection.selectedIdsInOrder(orderedIds);
    const output: RenderMessageItem[] = [];
    for (let i = 0; i < selectedIds.length; i++) {
      const message = byId.get(selectedIds[i]);
      if (message !== undefined) output.push(message);
    }
    return output;
  }

  private reconcileShareSelection(): void {
    if (!this.shareSelection.isActive()) return;
    this.shareSelection.reconcile(this.visibleShareableMessageIds());
  }

  private readingItemsStreaming(): boolean {
    return this.questionReadingSection === null && this.sessionStreaming;
  }

  private enterShareSelection(item: RenderMessageItem | null = null): void {
    if (this.readingItemsStreaming()) {
      uiToast(this.getUIContext(), this.v12String('v12_share_still_generating'));
      return;
    }
    if (item !== null && !this.isShareableMessageItem(item)) return;
    this.closeMessageActions();
    this.collapseComposerSurface();
    this.composerPaletteMode = '';
    this.composerPaletteItems = [];
    const preselectedId = item === null ? '' : this.shareMessageId(item);
    this.shareSelection.enter(this.sessionId, preselectedId);
    this.reconcileShareSelection();
  }

  private exitShareSelection(): void {
    this.shareSelectionBusy = false;
    this.shareSelection.exit();
  }

  private toggleShareSelection(item: RenderMessageItem): void {
    if (this.shareSelectionBusy || !this.isShareableMessageItem(item)) return;
    this.shareSelection.toggle(this.shareMessageId(item));
  }

  private selectAllShareMessages(): void {
    if (this.shareSelectionBusy) return;
    this.shareSelection.setSelection(this.visibleShareableMessageIds());
  }

  private clearShareMessages(): void {
    if (this.shareSelectionBusy) return;
    this.shareSelection.setSelection([]);
  }

  private shareSelectionCanShare(): boolean {
    // 流式尾部尚未稳定时不生成快照，避免选择范围对应的前后内容不一致。
    return this.shareSelectionCount > 0
      && !this.readingItemsStreaming()
      && !this.shareSelectionBusy
      && !shareFlowBusy(this.shareStage);
  }

  /**
   * 分享当前可见会话为图片。
   *
   * 只导出用户此刻能看到的内容：折叠未展开的工作过程与思考不进图，长用户消息
  * 按收起行数截断。开始前先冻结一次投影，避免流式更新导致预览与最终文件不一致。
   */
  private async shareConversationAsImage(): Promise<void> {
    if (shareFlowBusy(this.shareStage)) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const selectionMode = this.shareSelection.isActive();
    if (selectionMode && this.readingItemsStreaming()) {
      uiToast(this.getUIContext(), this.v12String('v12_share_still_generating'));
      return;
    }
    const sourceItems: RenderItem[] = selectionMode
      ? this.selectedShareableMessages() : this.currentReadingItems();
    if (selectionMode && sourceItems.length === 0) {
      uiToast(this.getUIContext(), this.v12String('v12_select_messages_first'));
      return;
    }
    if (selectionMode) this.shareSelectionBusy = true;
    const expanded = new Set<string>();
    if (!selectionMode) {
      for (let i = 0; i < this.expandedWorkGroups.length; i++) {
        expanded.add(this.expandedWorkGroups[i]);
      }
      for (let i = 0; i < this.expandedThinking.length; i++) {
        expanded.add(this.expandedThinking[i]);
      }
    }
    // 收起行数按普通手打消息口径；自动化注入消息的更严阈值由 collapsedMessageLines
    // 在渲染时逐条判定，这里只需要一个保守的可见上限。
    const collapsedLimit = collapsedUserMessageLineLimit(false);
    const projection = freezeShareProjection(
      sourceItems, expanded, collapsedLimit, this.shareVisibleUserTextOverrides(),
      (message: RenderMessageItem, partKey: number): Map<string, RichValue> => {
        return AppServices.instance.richAnswerMemory.get(this.richAnswerStateKey(message, partKey));
      });
    if (projection.items.length === 0) {
      this.shareSelectionBusy = false;
      uiToast(this.getUIContext(), this.v12String('v12_no_shareable_content'));
      return;
    }

    const generation = this.shareService.begin();
    this.shareGeneration = generation;
    this.shareStage = this.shareService.currentStage();
    this.shareError = '';
    this.shareOmittedCollapsed = projection.omittedCollapsedContent;
    this.shareRequiresNarrowing = false;
    this.shareRenderedFiles = [];
    this.shareFrozenItems = projection.items;

    // 按真实文本测量高度规划分段；设备上限来自 API 26 getSizeLimitation，
    // 不再用“项数 × 固定高度”猜测长正文尺寸。
    const context = this.getUIContext();
    const widthVp = this.shareContentWidthVp();
    const widthPx = context.vp2px(widthVp);
    const itemHeightsPx = this.measureShareItemHeightsPx(projection.items, widthVp);
    const footerReservePx = this.measureShareFooterReservePx(widthVp);
    const heightPx = this.shareContentHeightPx(itemHeightsPx) + footerReservePx;
    const plan = this.shareService.plan(heightPx, widthPx);
    if (plan.requiresNarrowing || plan.segments === 0) {
      this.shareRequiresNarrowing = true;
      this.shareService.fail(generation, this.v12String('v12_share_content_too_long'));
      this.shareStage = this.shareService.currentStage();
      this.shareError = this.shareService.lastError();
      this.shareFrozenItems = [];
      this.shareSelectionBusy = false;
      uiToast(this.getUIContext(), this.shareError);
      return;
    }

    // 按逐项测量高度顺序装箱。单个卡片若已超过设备上限就明确失败，绝不靠
    // 根节点 clip 静默丢正文；clip 只承担测量误差下的最后一道纹理边界防御。
    const starts = shareSegmentStartIndicesByHeight(
      itemHeightsPx,
      plan.segmentHeightPx,
      context.vp2px(SHARE_CANVAS_PADDING_VP),
      context.vp2px(SHARE_ITEM_GAP_VP),
      footerReservePx,
    );
    if (starts.length === 0 || starts.length > SHARE_MAX_SEGMENTS) {
      this.shareRequiresNarrowing = true;
      this.shareService.fail(generation, this.v12String('v12_share_item_too_long'));
      this.syncShareStateFromService();
      uiToast(this.getUIContext(), this.shareError);
      return;
    }
    this.shareSegmentStarts = starts;

    const requests: ShareSegmentRequest[] = [];
    for (let i = 0; i < starts.length; i++) {
      const request = new ShareSegmentRequest();
      request.widthPx = widthPx;
      // 装箱使用扣除余量后的 segmentHeightPx；根画布允许吃到设备物理上限，
      // 给字体回退/舍入误差保留安全区，同时仍保证 PixelMap 不越界。
      request.heightPx = plan.snapshotHeightLimitPx;
      request.builder = (): void => {
        // createFromBuilder 没有独立的尺寸参数，只会截取 builder 根组件自身区域。
        // 把计划像素尺寸换回 ArkUI 布局单位并约束根画布，保证实际 PixelMap 不会
        // 越过分段计划的纹理安全上限。
        this.shareSegmentCanvas(
          i,
          context.px2vp(request.widthPx),
          context.px2vp(request.heightPx),
        );
      };
      requests.push(request);
    }

    let prepared: SharePreparation;
    try {
      prepared = await this.shareService.renderSegments(
        this.getUIContext().getHostContext() as common.UIAbilityContext,
        generation, requests, Date.now());
    } catch (e) {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      const message = e instanceof Error
        ? (e as Error).message : this.v12String('v12_share_generation_failed_detail');
      this.shareService.fail(generation, message);
      this.syncShareStateFromService();
      return;
    }
    // 代次校验：await 期间用户可能已取消或重新发起，过期结果一律丢弃。
    if (!this.shareService.isCurrent(generation)
      || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
    if (!prepared.ok) {
      if (prepared.error === 'cancelled') return;
      this.shareService.fail(generation, prepared.error.length > 0
        ? prepared.error : this.v12String('v12_share_generation_failed_detail'));
      this.syncShareStateFromService();
        uiToast(this.getUIContext(), this.shareError);
      return;
    }

    this.shareRenderedFiles = prepared.files;
    if (!this.shareService.settlePreview(generation)) return;
    this.shareStage = this.shareService.currentStage();
    this.sharePreviewOpen = true;
  }

  /** 把服务端状态同步到 @State，供生成中 / 失败重试 UI 读取。 */
  private syncShareStateFromService(): void {
    this.shareStage = this.shareService.currentStage();
    this.shareError = this.shareService.lastError();
    this.sharePreviewOpen = false;
    this.shareFrozenItems = [];
    this.shareRenderedFiles = [];
    if (this.shareSelection.isActive()) this.shareSelectionBusy = false;
  }

  /** 用户在预览中确认分享：拉起系统面板，结束后统一释放。 */
  private async confirmConversationShare(): Promise<void> {
    const generation = this.shareGeneration;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    if (this.shareRenderedFiles.length === 0) return;
    this.sharePreviewOpen = false;
    await this.shareService.share(
      this.getUIContext().getHostContext() as common.UIAbilityContext,
      generation, this.shareRenderedFiles, (): void => {
        if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
        this.shareStage = this.shareService.currentStage();
        this.shareError = this.shareService.lastError();
        this.shareFrozenItems = [];
        this.shareRenderedFiles = [];
        this.exitShareSelection();
      });
    if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
      this.shareStage = this.shareService.currentStage();
    }
  }

  /** 分享图宽度：用实际测量的消息区宽度，导出排版与屏幕一致。 */
  private shareContentWidthVp(): number {
    return this.messageAreaWidth > 0
      ? Math.min(this.messageAreaWidth, CHAT_SHARE_CANVAS_MAX_WIDTH) : SHARE_CONTENT_DEFAULT_WIDTH_VP;
  }

  /** 冻结用户此刻真正可见的正文：视觉行折叠与粘贴 chip 展开态都必须一致。 */
  private shareVisibleUserTextOverrides(): Map<string, string> {
    const overrides = new Map<string, string>();
    // 选择分享时，嵌套在已展开 work/subagent group 内的消息也是真正可见内容；
    // 只扫顶层 items 会让这些消息绕过屏幕上的折叠与粘贴文本 chip 语义。
    const visibleMessages = this.visibleShareableMessages();
    for (let i = 0; i < visibleMessages.length; i++) {
      const item = visibleMessages[i];
      if (item.kind !== 'user') continue;
      if (this.shouldCollapsePlainUserMessage(item) &&
        !this.isIn(this.expandedTextBlocks, this.plainMessageExpandKey(item))) {
        overrides.set(item.key, this.shareCollapsedUserText(item));
        continue;
      }
      if (item.segments.length === 0) continue;
      const visibleParts: string[] = [];
      for (let segmentIndex = 0; segmentIndex < item.segments.length; segmentIndex++) {
        const segment = item.segments[segmentIndex];
        if (!segment.isPasted ||
          this.isIn(this.expandedTextBlocks, `${item.key}-${segment.seq}`)) {
          visibleParts.push(segment.text);
        } else {
          visibleParts.push(segment.display.length > 0
            ? segment.display : `已粘贴文本（${segment.text.length} 字）`);
        }
      }
      overrides.set(item.key, visibleParts.join('\n'));
    }
    return overrides;
  }

  /** 按屏幕气泡的真实宽度、字号和 maxLines 求出带省略号的可见前缀。 */
  private shareCollapsedUserText(item: RenderMessageItem): string {
    const context = this.getUIContext();
    const measure = context.getMeasureUtils();
    const constraintWidth = Math.max(1, this.userMessageBubbleMaxWidth() - 24);
    const fontSize = uiFontSize(17);
    const lineHeight = uiLineHeight(26);
    const targetHeight = Number(measure.measureTextSize({
      textContent: item.body,
      constraintWidth,
      fontSize,
      lineHeight,
      maxLines: this.collapsedMessageLines(item),
    }).height);
    const boundaries: number[] = [0];
    let cursor = 0;
    while (cursor < item.body.length) {
      const first = item.body.charCodeAt(cursor);
      cursor += this.isHighSurrogate(first) && cursor < item.body.length - 1 &&
        this.isLowSurrogate(item.body.charCodeAt(cursor + 1)) ? 2 : 1;
      boundaries.push(cursor);
    }
    let low = 0;
    let high = boundaries.length - 1;
    while (low < high) {
      const middle = Math.ceil((low + high) / 2);
      const candidate = `${item.body.slice(0, boundaries[middle])}…`;
      const size = measure.measureTextSize({
        textContent: candidate,
        constraintWidth,
        fontSize,
        lineHeight,
      });
      if (Number(size.height) <= targetHeight) low = middle;
      else high = middle - 1;
    }
    const end = boundaries[low];
    return end < item.body.length ? `${item.body.slice(0, end)}…` : item.body;
  }

  private isHighSurrogate(value: number): boolean {
    return value >= 0xD800 && value <= 0xDBFF;
  }

  private isLowSurrogate(value: number): boolean {
    return value >= 0xDC00 && value <= 0xDFFF;
  }

  /** 用与分享 builder 相同的字体、行高和水平内边距测量每张卡片。 */
  private measureShareItemHeightsPx(items: ShareProjectionItem[], widthVp: number): number[] {
    const context = this.getUIContext();
    const measure = context.getMeasureUtils();
    const textWidthVp = Math.max(1, widthVp -
      (SHARE_CANVAS_PADDING_VP + SHARE_CARD_PADDING_VP) * 2);
    const fixedHeightPx = context.vp2px(SHARE_CARD_PADDING_VP * 2 + SHARE_CARD_TEXT_GAP_VP);
    const heights: number[] = [];
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      const roleSize = measure.measureTextSize({
        textContent: this.shareItemRoleLabel(item.kind),
        constraintWidth: textWidthVp,
        fontSize: uiFontSize(11),
      });
      const bodySize = measure.measureTextSize({
        textContent: item.text,
        constraintWidth: textWidthVp,
        fontSize: uiFontSize(13),
        lineHeight: uiLineHeight(19),
      });
      heights.push(fixedHeightPx + Number(roleSize.height) + Number(bodySize.height));
    }
    return heights;
  }

  private shareContentHeightPx(itemHeightsPx: number[]): number {
    const context = this.getUIContext();
    let heightPx = context.vp2px(SHARE_CANVAS_PADDING_VP * 2);
    for (let i = 0; i < itemHeightsPx.length; i++) {
      heightPx += itemHeightsPx[i];
      if (i > 0) heightPx += context.vp2px(SHARE_ITEM_GAP_VP);
    }
    return heightPx;
  }

  private measureShareFooterReservePx(widthVp: number): number {
    if (!this.shareOmittedCollapsed) return 0;
    const context = this.getUIContext();
    const size = context.getMeasureUtils().measureTextSize({
      textContent: this.v12String('v12_share_omitted_content_label'),
      constraintWidth: Math.max(1, widthVp - SHARE_CANVAS_PADDING_VP * 2),
      fontSize: uiFontSize(11),
    });
    return context.vp2px(SHARE_ITEM_GAP_VP) + Number(size.height);
  }

  /**
   * 分享覆盖层：生成中 / 预览 / 失败重试。
   *
   * 只覆盖会话详情栏（与其它弹层一致），不遮住任务列表。取消、返回和退页都走
   * cancelConversationShare，保证 PixelMap 与临时文件不泄漏。
   */
  @Builder
  shareOverlayLayer() {
    Column({ space: 14 }) {
        if (this.shareStage === SHARE_STAGE_RENDERING) {
          Row({ space: 10 }) {
            LoadingProgress().width(20).height(20)
      Text($r('app.string.v12_share_image_generating'))
              .fontSize(uiFontSize(14))
              .fontColor($r('app.color.text_primary'))
          }
          .alignItems(VerticalAlign.Center)
        } else if (this.shareStage === SHARE_STAGE_FAILED) {
          Text($r('app.string.v12_share_generation_failed'))
            .fontSize(uiFontSize(15))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text(this.shareError.length > 0 ? this.shareError : '请稍后重试')
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(18))
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        } else {
          Text(this.shareRenderedFiles.length > 1
            ? $r('app.string.v12_share_generated_images', this.shareRenderedFiles.length)
            : $r('app.string.v12_share_preview'))
            .fontSize(uiFontSize(15))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          if (this.shareOmittedCollapsed) {
            Text($r('app.string.v12_share_collapsed_notice'))
              .fontSize(uiFontSize(12))
              .lineHeight(uiLineHeight(18))
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }
          Column({ space: 8 }) {
            ForEach(this.shareRenderedFiles, (file: ShareImageFile) => {
              Image(file.uri)
                .width('100%')
                .objectFit(ImageFit.Contain)
                .borderRadius(UI_RADIUS_CONTROL)
                .border({ width: 1, color: $r('app.color.border') })
            }, (file: ShareImageFile) => file.path)
          }.width('100%')
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
      .alignItems(HorizontalAlign.Start)
  }

  @Builder
  shareOverlayFooter() {
    Row({ space: 8 }) {
      this.interactionSecondaryButton({
        label: this.v12String('v12_share_cancel'),
        danger: true,
        action: () => this.cancelConversationShare(),
        enabled: true,
        askFooter: false,
      })
      Row().layoutWeight(1)
      if (this.shareStage === SHARE_STAGE_FAILED) {
        this.interactionPrimaryButton({
          label: this.v12String('v12_share_retry'),
          action: () => void this.shareConversationAsImage(),
          enabled: true,
        })
      } else if (this.shareStage === SHARE_STAGE_PREVIEW) {
        this.interactionPrimaryButton({
          label: this.v12String('v12_share'),
          action: () => void this.confirmConversationShare(),
          enabled: true,
        })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 16 })
  }

  private cancelConversationShare(): void {
    this.shareService.release();
    this.shareStage = this.shareService.currentStage();
    this.shareError = '';
    this.sharePreviewOpen = false;
    this.shareOmittedCollapsed = false;
    this.shareRequiresNarrowing = false;
    this.shareFrozenItems = [];
    this.shareRenderedFiles = [];
    this.shareSegmentStarts = [];
    this.exitShareSelection();
  }

  @Builder
  shareSelectionHeader() {
    Row({ space: 8 }) {
      UiIconButton({ glyph: $r('sys.symbol.xmark'),
        label: this.v12String('v12_cancel_selection'), floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, onAction: () => this.exitShareSelection() })
      Text($r('app.string.v12_selected_messages', this.shareSelectionCount))
        .fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      Button(this.allVisibleShareMessagesSelected(this.shareSelectionCount) ? $r('app.string.v12_clear') : $r('app.string.v12_select_all'))
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontSize(UI_FONT_ACTION_SMALL)
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        .enabled(!this.shareSelectionBusy && this.visibleShareableMessageIds().length > 0)
        .onClick(() => {
          if (this.allVisibleShareMessagesSelected(this.shareSelectionCount)) this.clearShareMessages();
          else this.selectAllShareMessages();
        })
    }
    .width('100%').padding({ left: 8, right: 12 })
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
  }

  private allVisibleShareMessagesSelected(count: number): boolean {
    return count > 0 && count === this.visibleShareableMessageIds().length;
  }

  /** 常驻底部工具栏随消息区布局，不覆盖内容或恢复输入框。 */
  @Builder
  shareSelectionBar() {
    Column() {
      Divider().color($r('app.color.border'))
      Row({ space: 12 }) {
        Text(this.readingItemsStreaming()
          ? $r('app.string.v12_wait_generation') : $r('app.string.v12_visible_messages_only'))
          .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary')).layoutWeight(1)
        UiActionButton({ label: $r('app.string.v12_share'), kind: UiActionKind.Primary,
          actionEnabled: this.shareSelectionCanShare(),
          onAction: () => void this.shareConversationAsImage() })
      }
      .width('100%')
      .constraintSize({ maxWidth: this.usesWideSinglePaneInsets() ? this.messageFrameMaxWidth() : CHAT_SPLIT_INSET_MAX_WIDTH })
      .padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, top: 8, bottom: 8 })
    }
    .width('100%').backgroundColor($r('app.color.bg_card'))
  }

  /** 第 index 段导出内容的项区间。 */
  private shareSegmentRange(index: number): number[] {
    const start = index < this.shareSegmentStarts.length ? this.shareSegmentStarts[index] : 0;
    const end = index + 1 < this.shareSegmentStarts.length
      ? this.shareSegmentStarts[index + 1] : this.shareFrozenItems.length;
    return [start, end];
  }

  /**
   * 离屏导出画布：只绘制冻结投影中属于本段的内容。
   *
   * 用 ArkUI 原生节点绘制（不走 SVG / WebView）；纯文本 + 语义 token，
   * 因此 Light / Dark 自动成对，无需在此写主题判断。
   */
  @Builder
  shareSegmentCanvas(index: number, widthVp: number, maxHeightVp: number) {
    Column({ space: SHARE_ITEM_GAP_VP }) {
      ForEach(this.shareSegmentItems(index), (item: ShareProjectionItem) => {
        Column({ space: SHARE_CARD_TEXT_GAP_VP }) {
          Text(this.shareItemRoleLabel(item.kind))
            .fontSize(uiFontSize(11))
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
          Text(item.text)
            .fontSize(uiFontSize(13))
            .lineHeight(uiLineHeight(19))
            .fontColor($r('app.color.text_primary'))
            .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(SHARE_CARD_PADDING_VP)
        .borderRadius(UI_RADIUS_CONTAINER)
        .backgroundColor(item.kind === 'user'
          ? $r('app.color.bg_chip') : $r('app.color.bg_card'))
      }, (item: ShareProjectionItem) => item.key)
      // 折叠内容未导出时明确标注，避免用户误以为分享了全部对话。
      if (this.shareOmittedCollapsed && index === this.shareSegmentStarts.length - 1) {
        Text(this.v12String('v12_share_omitted_content_label'))
          .fontSize(uiFontSize(11))
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
      }
    }
    .width(widthVp)
    .constraintSize({ maxHeight: maxHeightVp })
    .clip(true)
    .alignItems(HorizontalAlign.Start)
    .padding(SHARE_CANVAS_PADDING_VP)
    .backgroundColor($r('app.color.bg_page'))
  }

  private shareSegmentItems(index: number): ShareProjectionItem[] {
    const range = this.shareSegmentRange(index);
    return this.shareFrozenItems.slice(range[0], range[1]);
  }

  private shareItemRoleLabel(kind: string): string {
    if (kind === 'user') return '我';
    if (kind === 'assistant') return 'Cindy';
    if (kind === 'work') return '工作过程';
    if (kind === 'thinking') return '思考';
    return '系统';
  }

  private jumpToLatest(animated: boolean = true, anchorReply: boolean = false): void {
    if (!this.paneActive) return;
    const fromQuestionSection = this.questionReadingSection !== null;
    this.closeQuestionReading();
    if (fromQuestionSection) {
      this.openingAtBottom = true;
      this.initialScrolled = true;
    }
    const reply = this.latestAnchorableReply();
    this.explicitReplyBottomKey = !anchorReply && reply >= 0 ? this.items[reply].key : '';
    this.anchoredReplyKey = '';
    this.cachedReadingAnchor = '';
    this.restoreReadingPending = false;
    this.readingPosition.anchor = '';
    this.followingLatest = true;
    this.hasNewMessages = false;
    // “回到最新”结束历史浏览意图；这不是首屏补窗入口，避免短列表回到底部时
    // 因 yOffset 仍为 0 又立即请求更早历史。
    this.historyReviewIntent = false;
    this.initialHistoryAutofillRemaining = 0;
    this.historyLastAttemptCursor = '';
    this.historyAnchorRestoreGeneration += 1;
    this.pendingHistoryAnchorRestore = undefined;
    this.loadingOlder = false;
    this.followScrollGeneration += 1;
    this.followScrollScheduled = false;
    this.followScrollTrailingRequested = false;
    if (this.readMessageListMounted && !this.paneResumePending && (this.items.length > 0 || this.queueBubbles.length > 0)) {
      if (anchorReply && this.holdOrAnchorLatestReply()) return;
      this.listScroller.scrollToIndex(this.bottomSentinelListIndex(), animated, ScrollAlign.END);
    }
  }

  private tailContinuationInFlight(): boolean {
    const projection = AppServices.instance.inputQueue.getProjection(
      this.sessionId, this.deviceId);
    if (projection.pendingQueue.some((item: QueuedInputItem) => isContinuationText(item.text))) return true;
    return this.queueBubbles.some((item: PendingQueueBubble) => isContinuationText(item.text));
  }

  private agentErrorGuidanceText(guidance: string, providerId: string, message: string, loop?: Object): string {
    if (guidance === 'v171_toolUseLoopDetected') return toolLoopText(loop, (key: string): string => this.v12String(key));
    if (guidance === 'v171_targetModelWindowUnverified' || guidance === 'v171_remoteModelCatalogStale'
      || guidance === 'v171_remoteModelCatalogUnchecked') {
      return windowNotice(message, this.session()?.model ?? '', this.pendingAgentSwitchIntent?.model ?? '',
        AppServices.instance.tasks.deviceList, this.deviceId, this.nextAgentDeviceId() ?? '', this.v12String(guidance),
        this.v12String('v171_remoteModelVersions'));
    }
    if (guidance === 'v171_modelGroup') return modelGroupText(message, (key: string): string => this.v12String(key));
    if (guidance === 'v171_acpPolicyRefusal' && message.trim()) return message.trim();
    if (guidance === 'v151_upstream_server_error' || guidance === 'v171_providerQuotaExhausted'
      || guidance === 'v171_modelAccessDenied' || guidance === 'v171_overloadBusy') {
      const providerName = providerId ? this.providerModelOptions.find((option: ComposerModelOption): boolean =>
        option.providerId === providerId)?.providerName ?? '' : '';
      const provider = externalErrorProviderName(providerId, providerName);
      if (provider && guidance === 'v151_upstream_server_error') return this.v12String('v151_upstream_server_error_provider', provider);
      if (provider) return this.v12String(guidance + 'WithProvider').replace('{{provider}}', provider);
    }
    if (guidance === 'v166_group_cooling') {
      return groupCoolingGuidance(message, Date.now(), (ms: number): string => new Date(ms).toLocaleString(),
        (key: string, args: string[]): string => this.v12String(key, ...args));
    }
    const retryAt = pluginPoolRetryAtMs(guidance, message, Date.now());
    if (retryAt > 0) {
      return this.v12String(guidance) + ' ' + this.v12String('v152_pool_retry_until', new Date(retryAt).toLocaleString());
    }
    return this.v12String(guidance);
  }

  private tailPresentation(): SessionTailPresentation | null {
    const projection = AppServices.instance.inputQueue.getProjection(
      this.sessionId, this.deviceId);
    if (projection.networkRecoveryWaiting.length > 0 || hasPendingModelRecovery(projection.autoResumePending)) return null;
    return deriveSessionTailPresentation(
      AppServices.instance.messages.getMessages(this.sessionId, this.deviceId),
      this.sessionOpenResolved ? this.session() : undefined,
      projection.error,
      projection.credentialSwitchWaiting,
      this.sessionStreaming,
      this.tailContinuationInFlight(),
      this.tailInterruptAcked,
      this.tailHiddenErrorClientIds,
    );
  }

  private continueSessionTail(): void {
    const presentation = this.tailPresentation();
    const session = this.session();
    if (presentation === null || session === undefined || this.tailBannerBusy
      || (!presentation.retryable && !presentation.interrupted && !(presentation.safetyRefusal && this.safetyStatus === 'switched'))) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const prompt = presentation.interrupted
      ? CONTINUE_AFTER_APP_EXIT_PROMPT : CONTINUE_AFTER_ERROR_PROMPT;
    const serialized = new SerializedComposerDocument();
    serialized.text = prompt;
    this.tailBannerBusy = true;
    if (presentation.kind === 'error-tail') {
      this.tailHiddenErrorClientIds = this.tailHiddenErrorClientIds.concat([presentation.clientId]);
    } else {
      this.tailInterruptAcked = true;
    }
    this.cancelArchiveForSend();
    AppServices.instance.inputQueue.enqueueDocument(
      deviceId, session, serialized, [], [], '', false,
    ).catch(() => {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (presentation.kind === 'error-tail') {
        this.tailHiddenErrorClientIds = this.tailHiddenErrorClientIds.filter(
          (clientId: string) => clientId !== presentation.clientId);
      } else {
        this.tailInterruptAcked = false;
      }
      uiToast(this.getUIContext(), '任务未能继续，请检查连接后重试');
    }).finally(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.tailBannerBusy = false;
    });
  }

  private dismissSessionTail(): void {
    if (!this.isCurrentPageLifecycle(this.pageLifecycleGeneration)) return;
    const presentation = this.tailPresentation();
    if (presentation === null || this.tailBannerBusy) return;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    if (presentation.kind === 'error-tail') {
      this.tailHiddenErrorClientIds = this.tailHiddenErrorClientIds.concat([presentation.clientId]);
      void AppServices.instance.messages.dismissErrorMessage(
        deviceId, sessionId, presentation.clientId).catch(() => {
        // 老被控端可在本视图内降级为隐藏；下次重进仍会再次提示。
      });
    } else {
      this.tailInterruptAcked = true;
      void AppServices.instance.messages.ackInterruptedTurn(
        deviceId, sessionId).catch(() => {
      });
    }
    this.refreshItems();
  }

  /** 活动工作组使用实时 elapsed，而不是每次事件生成的 duration 快照。 */
  private syncWorkClock(active: boolean): void {
    if (!active) {
      this.stopWorkClock();
      return;
    }
    this.workClockNowMs = Date.now();
    if (this.workClockTimer >= 0) return;
    this.workClockTimer = setInterval(() => {
      this.workClockNowMs = Date.now();
    }, 500);
  }

  private stopWorkClock(): void {
    if (this.workClockTimer >= 0) {
      clearInterval(this.workClockTimer);
      this.workClockTimer = -1;
    }
  }

  private workElapsedMs(item: RenderWorkGroupItem): number {
    if (item.isStreaming && item.startedAtMs > 0) {
      return Math.max(0, this.workClockNowMs - item.startedAtMs);
    }
    return item.durationMs;
  }

  private syncGenerationStatus(): void {
    const status = AppServices.instance.messages.getGenerationStatus(this.sessionId, this.deviceId);
    this.turnStartedAtMs = AppServices.instance.messages.getSessionRunStartedAt(this.sessionId, this.deviceId);
    this.turnSideTaskRunning = status.sideTaskRunning;
    this.turnRetryPhase = status.retryPhase;
    this.turnRetryProgress = status.retryProgress;
    this.generationOutputTokens = status.outputTokens;
    this.generationDurationMs = status.generationDurationMs;
    this.generationActive = status.generationActive;
    this.generationReliable = status.generationReliable;
  }

  private v12String(name: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private generationStatusSnapshot(): SessionGenerationStatus {
    const status = new SessionGenerationStatus();
    status.isRunning = this.sessionStreaming;
    status.outputTokens = this.generationOutputTokens;
    status.generationDurationMs = this.generationDurationMs;
    status.generationActive = this.generationActive;
    status.generationReliable = this.generationReliable;
    return status;
  }

  private generationStatusText(): string {
    return generationStatusLabel(this.generationStatusSnapshot());
  }

  private nearReadingEnd(): boolean {
    const tailIndex = this.bottomSentinelListIndex();
    if (this.visibleEndIndex >= tailIndex) return true;
    // A cached sentinel can be measured just outside the viewport. ArkUI returns an empty rect for unbuilt rows.
    try {
      const tail = this.listScroller.getItemRect(tailIndex);
      return this.messageAreaHeight > 0 && tail.height > 0 && tail.y > 0 && tail.y + tail.height <= this.messageAreaHeight + 96;
    } catch (_) { return false; }
  }

  private saveReadingPosition(): void {
    if (this.questionReadingSection !== null) return;
    if (!this.items.length || !this.initialScrolled || this.restoreReadingPending || this.cachedReadingAnchor) return;
    this.readingPosition.replyKey = this.followingLatest ? this.anchoredReplyKey : '';
    this.readingPosition.tail = this.readingTail;
    this.readingPosition.atBottom = this.nearReadingEnd() || (this.followingLatest && !this.anchoredReplyKey);
    if (this.readingPosition.atBottom) {
      this.readingPosition.anchor = '';
      return;
    }
    const index = firstVisibleMessageRenderIndex(this.hasOlderMessages, this.visibleStartIndex, this.items.length);
    const anchor = this.renderAnchorKey(this.items[index], this.items);
    if (!anchor) return;
    this.readingPosition.anchor = anchor;
    try {
      const rect = this.listScroller.getItemRect(this.renderListIndex(index));
      this.readingPosition.offset = rect.y;
      this.readingPosition.width = this.messageAreaWidth;
      this.readingPosition.rowHeight = rect.height;
    } catch (_) { this.readingPosition.offset = 0; }
  }

  private positionOpeningMessages(): void {
    if (!residentPaneAllowsPositioning(this.paneActive, this.paneResumePending) || !this.items.length) return;
    if (this.readingPosition.target) {
      this.restoreReadingPending = false;
      this.focusMessageTarget();
      return;
    }
    if (this.restoreReadingPending) {
      const confirmed = this.sessionOpenResolved && !this.loadFailed;
      const index = this.renderItemIndexContainingAnchor(this.readingPosition.anchor);
      if (index >= 0) {
        this.restoreReadingPending = false;
        this.initialScrolled = true;
        this.initialScrollSettling = false;
        this.restoreReadingFollow(confirmed);
        this.cachedReadingAnchor = confirmed ? '' : this.readingPosition.anchor;
        const generation = this.initialScrollGeneration;
        const gesture = this.followScrollGeneration;
        const anchor = this.readingPosition.anchor;
        const position = this.readingPosition;
        const restore = (): void => {
          if (generation !== this.initialScrollGeneration || gesture !== this.followScrollGeneration || this.listTouchActive) return;
          if (!this.readMessageListMounted) {
            this.pendingReadingRestore = restore;
            return;
          }
          const target = this.renderItemIndexContainingAnchor(anchor);
          if (target < 0) return;
          const row = this.renderListIndex(target);
          const rect = this.readingRect(row);
          if (!rect) {
            this.pendingReadingRestore = restore;
            return;
          }
          const offset = position.offsetAt(this.messageAreaWidth, rect.height);
          if (rect.height > 0) {
            if (rect.y !== offset) this.listScroller.scrollBy(0, rect.y - offset);
          } else {
            this.listScroller.scrollToIndex(row, false, ScrollAlign.START,
              { extraOffset: LengthMetrics.vp(CONVERSATION_LIST_TOP_INSET + this.messageListTopGap(this.items[target]) - offset) });
          }
        };
        setTimeout(restore, 0);
        return;
      }
      if (confirmed) {
        this.readingPosition.anchor = '';
        this.restoreReadingPending = false;
      }
    }
    if (this.readingPosition.atBottom && !this.initialScrolled && !taskReadingTailAdvanced(this.readingPosition.tail, this.readingTail)) {
      this.initialScrolled = true;
      this.jumpToLatest(false);
      return;
    }
    this.scrollToBottomOnce();
  }

  /** 进入会话/重试后定位到最新消息；等待列表完成布局，并阻止首屏翻页抢占锚点。 */
  private scrollToBottomOnce(): void {
    if (!residentPaneAllowsPositioning(this.paneActive, this.paneResumePending)) return;
    if (this.initialScrolled) {
      return;
    }
    if (this.items.length === 0) {
      return;
    }
    this.initialScrolled = true;
    this.followingLatest = true;
    this.hasNewMessages = false;
    this.initialScrollSettling = true;
    this.followLatestSoon();
  }

  /** 短首屏没有可用滚动索引时，对齐 Mobile：用户手指下滑才请求更早历史。 */
  private handleListTouch(event: TouchEvent): void {
    if (event.changedTouches.length === 0) return;
    const point = event.changedTouches[0];
    if (event.type === TouchType.Down) {
      this.listUntouched = false;
      this.listTouchStartY = point.displayY;
      this.listTouchActive = true;
      // 使 24/80/180ms 的旧贴底任务立即失效，避免拖动时继续争抢列表几何。
      this.followScrollGeneration += 1;
      this.followScrollScheduled = false;
      this.followScrollTrailingRequested = false;
      this.historyAnchorRestoreGeneration += 1;
      this.listTouchPulledDown = false;
      this.listTouchPushedUp = false;
      return;
    }
    if (!this.listTouchActive) return;
    if (event.type === TouchType.Move) {
      const deltaY = point.displayY - this.listTouchStartY;
      if (Math.abs(deltaY) > 8) {
        this.cachedReadingAnchor = '';
        if (this.anchoredReplyKey) {
          this.explicitReplyBottomKey = this.anchoredReplyKey;
          this.anchoredReplyKey = '';
          this.followingLatest = this.visibleEndIndex >= this.bottomSentinelListIndex();
        }
      }
      // 手指向下超过 8vp 代表明确回看历史。长列表立即解除贴底，后续流式
      // content change 不再把用户拽回末尾；短列表不解除，避免 bounce 误判。
      if (deltaY > 8) {
        const beginsHistoryGesture = !this.listTouchPulledDown;
        this.listTouchPulledDown = true;
        // 空页、重复页或网络失败会保留同一首项去重；新的明确下拉手势
        // 解除这次止损，允许用户恢复网络后重试一次。
        if (beginsHistoryGesture && !this.loadingOlder) {
          this.historyLastAttemptCursor = '';
        }
        if (!this.historyReviewIntent) {
          this.historyReviewIntent = true;
        }
        if (this.visibleStartIndex > 0 || this.visibleEndIndex < this.bottomSentinelListIndex()) {
          this.restoreReadingPending = false;
          this.initialScrolled = true;
          this.initialScrollSettling = false;
          this.openingAtBottom = false;
          this.sendTail.review();
          this.followingLatest = false;
        }
        this.attemptAutoLoadEarlier();
      }
      // 手指向上是回到最新消息的方向；尾项重新可见后恢复贴底跟随。
      if (deltaY < -8) {
        this.listTouchPushedUp = true;
        if (this.visibleEndIndex >= this.bottomSentinelListIndex()) {
          this.followingLatest = true;
          this.hasNewMessages = false;
        }
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.listTouchActive = false;
      if (this.sendTail.ready(this.paneActive, this.paneResumePending, this.listTouchActive)) this.followLatestSoon();
      const pendingAnchorRestore = this.pendingHistoryAnchorRestore;
      this.pendingHistoryAnchorRestore = undefined;
      if (pendingAnchorRestore !== undefined) pendingAnchorRestore();
      if (this.listTouchPushedUp && this.visibleEndIndex >= this.bottomSentinelListIndex()) {
        this.followingLatest = true;
        this.hasNewMessages = false;
      }
      this.listTouchStartY = 0;
      this.listTouchPulledDown = false;
      this.listTouchPushedUp = false;
    }
  }

  /**
   * 加载一页更早历史。真实上翻由 LazyForEach + maintainVisibleContentPosition
   * 原生保持可见内容；冷开自动补窗则继续贴住尾部。
   */
  private loadOlder(
    continueSearch: boolean = false,
    initialAutofill: boolean = false,
  ): void {
    if (!residentPaneAllowsPositioning(this.paneActive, this.paneResumePending)) return;
    if (this.loadingOlder) {
      return;
    }
    const hadOlderMessages = this.hasOlderMessages;
    if (!hadOlderMessages) {
      return;
    }
    const msgs = AppServices.instance.messages.getMessages(this.sessionId, this.deviceId);
    if (msgs.length === 0) {
      return;
    }
    const keepFollowingLatest = initialAutofill
      && !this.historyReviewIntent && this.followingLatest;
    if (!keepFollowingLatest) {
      this.sendTail.review();
      // 一旦由用户进入历史分页就视为正在阅读旧内容；分页锚定完成前后的流式
      // 更新都不能再把阅读位置抢回尾部。
      this.followingLatest = false;
      this.followScrollGeneration += 1;
      this.followScrollScheduled = false;
      this.followScrollTrailingRequested = false;
      this.historyReviewIntent = true;
    }
    const requestCursor = this.readingPosition.hidden ? this.readingPosition.firstId : oldestMessageCursor(msgs);
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.historyLastAttemptCursor = requestCursor;
    this.loadingOlder = true;
    const sendRevision = this.sendTail.revision;
    const position = this.readingPosition;
    const current = (): boolean => this.readingPosition === position && this.isCurrentPageLifecycle(lifecycleGeneration);
    const cached = this.readingPosition.revealEarlier(HISTORY_PAGE_LIMIT);
    const page = cached ? Promise.resolve(cached) : AppServices.instance.messages.loadOlder(deviceId, sessionId);
    page.then((added: number) => {
      if (!current() || sendRevision !== this.sendTail.revision) return;
      // 网络等待期间用户仍可能滚动；必须在响应落地、刷新投影前采集此刻的阅读点，
      // 不能用发请求时的旧位置把用户拉回去。
      const previousVisibleRenderIndex = firstVisibleMessageRenderIndex(
        hadOlderMessages,
        this.visibleStartIndex,
        this.items.length,
      );
      const previousVisibleRenderAnchor = previousVisibleRenderIndex >= 0
        ? this.renderAnchorKey(this.items[previousVisibleRenderIndex], this.items) : '';
      let previousVisibleOffsetY = 0;
      if (previousVisibleRenderIndex >= 0) {
        try {
          const rect = this.listScroller.getItemRect(
            this.renderListIndex(previousVisibleRenderIndex));
          if (Number.isFinite(rect.y)) previousVisibleOffsetY = rect.y;
        } catch (_) {
        }
      }
      const anchorRestoreGeneration = ++this.historyAnchorRestoreGeneration;
      // MessageStore 的通知按帧合并；分页 Promise 可能先于页面订阅回调返回。
      // 这里先同步生成新投影，锚点查找与新增可见项数量都必须基于 prepend 后的数据。
      this.itemsRefreshGeneration += 1;
      this.itemsRefreshScheduled = false;
      this.refreshItems();
      const historyHeaderChanged = hadOlderMessages !== this.hasOlderMessages;
      if (added > 0 || historyHeaderChanged) {
        const stillFollowingLatest = keepFollowingLatest
          && !this.historyReviewIntent && this.followingLatest && !this.listTouchActive;
        if (stillFollowingLatest) {
          this.loadingOlder = false;
          // 冷开补窗只向上扩充数据，不改变“正在看最新消息”的意图。
          this.followLatestSoon();
        } else {
          // List 内同时有历史入口、尾部状态和队列节点，且页边界可能重聚合。
          // 即使 mVCP 接收到了 onDataAdd，也不能据此认定可见位置已保持；真实用户
          // 分页始终按业务锚点校准一次，目标仍是采集时的同一屏幕 Y。
          const needsAnchorFallback = added > 0 && previousVisibleRenderAnchor.length > 0;
          if (needsAnchorFallback) {
            const restoreAnchor = (): void => {
              if (!current()) return;
              this.loadingOlder = false;
              if (anchorRestoreGeneration !== this.historyAnchorRestoreGeneration) return;
              const anchorIndex = this.renderItemIndexContainingAnchor(previousVisibleRenderAnchor);
              if (anchorIndex >= 0) {
                this.listScroller.scrollToIndex(
                  this.renderListIndex(anchorIndex),
                  false,
                  ScrollAlign.START,
                  { extraOffset: LengthMetrics.vp(-previousVisibleOffsetY) },
                );
              }
              if (continueSearch && this.searchOpen && this.searchQuery.trim().length > 0) {
                this.reconcileSearchSelection();
                const hits = this.searchHits();
                if (hits.length > 0) this.focusSearchHit(hits[this.searchActiveIndex]);
              }
              setTimeout(() => {
                if (current()) this.attemptAutoLoadEarlier();
              }, 60);
            };
            setTimeout(() => {
              if (!current()) return;
              if (this.listTouchActive) this.pendingHistoryAnchorRestore = restoreAnchor;
              else restoreAnchor();
            }, 16);
            return;
          }
          this.loadingOlder = false;
          if (continueSearch && this.searchOpen && this.searchQuery.trim().length > 0) {
            this.reconcileSearchSelection();
            const hits = this.searchHits();
            if (hits.length > 0) this.focusSearchHit(hits[this.searchActiveIndex]);
          }
          setTimeout(() => {
            if (current()) this.attemptAutoLoadEarlier();
          }, 60);
          return;
        }
      } else {
        this.loadingOlder = false;
      }
      setTimeout(() => {
        if (current()) this.attemptAutoLoadEarlier();
      }, 240);
    }).catch(() => {
      if (current()) this.loadingOlder = false;
    });
  }

  private nearHistoryStart(): boolean {
    try {
      const offset = this.listScroller.currentOffset();
      return isNearHistoryStart(
        offset.yOffset,
        this.messageAreaHeight,
        this.visibleStartIndex <= 0,
      );
    } catch (_) {
      // Scroller 尚未绑定时只保留精确的首项兜底；正常运行路径使用物理 yOffset。
      return this.visibleStartIndex <= 1;
    }
  }

  private attemptAutoLoadEarlier(): void {
    if (!residentPaneAllowsPositioning(this.paneActive, this.paneResumePending)) return;
    // 历史浏览采用电平触发：滚动回调、惯性滚动结束后的回调和 prepend 布局回调
    // 都可以重新评估。loadingOlder 与真实游标去重负责防止重复请求，不再要求请求
    // 必须发生在手指仍按住屏幕的那一帧。
    const firstCursor = this.readingPosition.hidden ? this.readingPosition.firstId : oldestMessageCursor(
      AppServices.instance.messages.getMessages(this.sessionId, this.deviceId));
    if (this.readingPosition.target.length > 0 || !shouldAutoLoadEarlier(
      this.historyReviewIntent,
      this.initialHistoryAutofillRemaining,
      this.followingLatest,
      this.sessionOpenResolved,
      this.initialScrollSettling,
      this.loadingOlder,
      this.nearHistoryStart(),
      this.hasOlderMessages,
      this.items.length,
      firstCursor,
      this.historyLastAttemptCursor,
    )) return;
    const initialAutofill = !this.historyReviewIntent;
    if (initialAutofill) this.initialHistoryAutofillRemaining -= 1;
    this.loadOlder(false, initialAutofill);
  }

  /** todo 卡标题（对齐 iOS：{completed}/{total} · 进行中内容）。 */
  private todoTitle(item: RenderTodoCardItem): string {
    let doneCount = 0;
    let activeContent = '';
    for (let i = 0; i < item.todos.length; i++) {
      const t = item.todos[i];
      if (t.status === 'completed') {
        doneCount += 1;
      } else if (t.status === 'in_progress' && activeContent.length === 0) {
        activeContent = t.content;
      }
    }
    const base = `${doneCount}/${item.todos.length}`;
    if (activeContent.length === 0 && item.todos.length > 0) {
      activeContent = item.todos[item.todos.length - 1].content;
    }
    return activeContent.length > 0 ? `${base} · ${activeContent}` : base;
  }

  /** 工作过程的思考行以真实首行摘要为入口，避免只展示无信息量的时长。 */
  private thinkingTitle(item: RenderThinkingItem): string {
    if (item.redacted) return '思考内容已隐藏';
    const first = item.body.trim().split(/\r?\n/)[0] ?? '';
    return first.trim() || '思考过程';
  }

  private thinkingDetailBody(item: RenderThinkingItem): string {
    const lines = item.body.trim().split(/\r?\n/);
    return lines.length > 1 ? lines.slice(1).join('\n').trim() : item.body;
  }

  /** 工作过程标题（对齐 iOS：已工作 Xs / 工作过程）。 */
  private workGroupTitle(item: RenderWorkGroupItem): string {
    if (item.isStreaming) {
      return '正在工作…';
    }
    let base = '工作过程';
    if (item.durationMs >= 0) {
      base = `已工作 ${this.formatDuration(item.durationMs)}`;
    }
    const summary = workExplorationSummary(item);
    return summary.length > 0 ? `${base} · ${summary}` : base;
  }

  private compactBoundaryLabel(item: RenderMessageItem): string {
    const empty: Record<string, Object> = {};
    return compactBoundaryTitle(item.message !== undefined ? item.message.systemCardData : empty);
  }

  /** 时长格式化（对齐 shared formatDuration：Xs / Xm Ys / Xh Ym）。 */
  private formatDuration(ms: number): string {
    return formatWorkDuration(ms);
  }

  private toggleExpanded(list: string[], key: string): string[] {
    const idx = list.indexOf(key);
    if (idx >= 0) {
      const out = list.slice(0, idx).concat(list.slice(idx + 1));
      return out;
    }
    return list.concat([key]);
  }

  private toggleTextBlock(key: string): void {
    uiAnimateState(this.getUIContext(), () => {
      this.expandedTextBlocks = this.toggleExpanded(this.expandedTextBlocks, key);
    });
  }

  private toggleThinkingBlock(key: string): void {
    uiAnimateState(this.getUIContext(), () => {
      this.expandedThinking = this.toggleExpanded(this.expandedThinking, key);
    });
  }

  private toggleWorkGroup(key: string): void {
    uiAnimateState(this.getUIContext(), () => {
      this.expandedWorkGroups = this.toggleExpanded(this.expandedWorkGroups, key);
    });
    this.loadDeferredWork(this.questionReadingSection !== null ? this.questionReadingItems : this.items,
      key, this.expandedWorkGroups.indexOf(key) >= 0);
    this.ensureVisibleImages();
  }

  private loadDeferredWork(items: RenderItem[], target: string, expanded: boolean): void {
    for (const item of items) {
      if (item.type !== 'work_group') continue;
      const group = item as RenderWorkGroupItem;
      if (group.key === target) this.loadDeferredWorkChildren(group.children, expanded);
      else this.loadDeferredWork(group.children, target, expanded);
    }
  }

  private loadDeferredWorkChildren(items: RenderItem[], expanded: boolean): void {
    for (const item of items) {
      for (const work of this.historyPresentations(item)) {
        if (this.questionReadingSection !== null) {
          if (expanded) void this.loadQuestionReadingWork(work);
        } else if (expanded) void AppServices.instance.messages.loadHistoryDetails(this.deviceId, this.sessionId, work.messageId);
        else AppServices.instance.messages.hideHistoryDetails(this.deviceId, this.sessionId, work.messageId);
      }
    }
  }

  private currentSubagentDetail(): RenderSubagentGroupItem | null {
    return findSubagentGroupByKey(this.questionReadingSection !== null ? this.questionReadingItems : this.items, this.subagentDetailKey);
  }

  private ensureVisibleImages(): void {
    this.ensureImageUrls(this.items);
    if (this.questionReadingSection !== null) this.ensureImageUrls(this.questionReadingItems);
    const detail = this.currentSubagentDetail();
    if (detail !== null) this.ensureImageUrls(detail.children);
  }

  private openSubagentDetail(item: RenderSubagentGroupItem): void {
    if (item.key.length > 0) {
      this.subagentFullTranscript = false;
      this.subagentDetailKey = item.key;
      this.loadDeferredWorkChildren([item], true);
      this.ensureImageUrls(item.children);
    }
  }

  private closeSubagentDetail(): void {
    const current = this.currentSubagentDetail();
    if (current !== null) this.loadDeferredWorkChildren([current], false);
    this.subagentDetailKey = '';
  }

  private toggleTodoCard(key: string): void {
    uiAnimateState(this.getUIContext(), () => {
      this.collapsedTodoCards = this.toggleExpanded(this.collapsedTodoCards, key);
    });
  }

  private todoCardExpanded(key: string): boolean {
    return !this.isIn(this.collapsedTodoCards, key);
  }

  /** 计划补齐更早历史后 key 可能从 orphan tool id 切到 turn id；按内容迁移折叠态。 */
  private reconcileCollapsedTodoCards(previous: RenderItem[], next: RenderItem[]): void {
    if (this.collapsedTodoCards.length === 0) return;
    const previousCards: RenderTodoCardItem[] = [];
    const nextCards: RenderTodoCardItem[] = [];
    this.collectTodoCards(previous, previousCards);
    this.collectTodoCards(next, nextCards);
    const readingCards: RenderTodoCardItem[] = [];
    if (this.questionReadingSection !== null) this.collectTodoCards(this.questionReadingItems, readingCards);
    const migrated: string[] = [];
    const used = new Set<string>();
    for (let i = 0; i < this.collapsedTodoCards.length; i++) {
      const oldKey = this.collapsedTodoCards[i];
      const exact = nextCards.find((card: RenderTodoCardItem) => card.key === oldKey);
      if (exact !== undefined) {
        migrated.push(exact.key);
        used.add(exact.key);
        continue;
      }
      const oldCard = previousCards.find((card: RenderTodoCardItem) => card.key === oldKey);
      if (oldCard === undefined) {
        if (readingCards.some((card: RenderTodoCardItem): boolean => card.key === oldKey)) migrated.push(oldKey);
        continue;
      }
      const signature = todoCardContentSignature(oldCard);
      const rank = todoCardRankFromTail(previousCards, oldCard.key);
      const replacementIndex = todoCardIndexAtRankFromTail(nextCards, signature, rank);
      const replacement = replacementIndex >= 0 ? nextCards[replacementIndex] : undefined;
      if (replacement !== undefined && !used.has(replacement.key)) {
        migrated.push(replacement.key);
        used.add(replacement.key);
      }
    }
    let changed = migrated.length !== this.collapsedTodoCards.length;
    for (let i = 0; !changed && i < migrated.length; i++) {
      if (migrated[i] !== this.collapsedTodoCards[i]) changed = true;
    }
    if (changed) this.collapsedTodoCards = migrated;
  }

  private collectTodoCards(items: RenderItem[], out: RenderTodoCardItem[]): void {
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (item.type === 'todo') {
        out.push(item as RenderTodoCardItem);
      } else if (item.type === 'work_group') {
        this.collectTodoCards((item as RenderWorkGroupItem).children, out);
      } else if (item.type === 'subagent_group') {
        this.collectTodoCards((item as RenderSubagentGroupItem).children, out);
      }
    }
  }

  private toggleToolDetails(key: string): void {
    uiAnimateState(this.getUIContext(), () => {
      this.expandedTools = this.toggleExpanded(this.expandedTools, key);
    });
  }

  private isIn(list: string[], key: string): boolean {
    return list.indexOf(key) >= 0;
  }

  /** 保存稳定叶子，而不是可能因 prepend 改名的外层 work_group key。 */
  private renderAnchorKey(item: RenderItem, allItems: RenderItem[]): string {
    if (item.type === 'todo') {
      const todo = item as RenderTodoCardItem;
      const cards: RenderTodoCardItem[] = [];
      this.collectTodoCards(allItems, cards);
      const rank = todoCardRankFromTail(cards, todo.key);
      return `todo:${todo.key}\u001e${rank}\u001e${todoCardContentSignature(todo)}`;
    } else if (item.type === 'work_group') {
      const children = (item as RenderWorkGroupItem).children;
      for (let i = 0; i < children.length; i++) {
        const nested = this.renderAnchorKey(children[i], allItems);
        if (nested.length > 0) return nested;
      }
    } else if (item.type === 'subagent_group') {
      const children = (item as RenderSubagentGroupItem).children;
      for (let i = 0; i < children.length; i++) {
        const nested = this.renderAnchorKey(children[i], allItems);
        if (nested.length > 0) return nested;
      }
    } else if (item.type === 'tool_group') {
      const tools = (item as RenderToolGroupItem).tools;
      if (tools.length > 0 && tools[0].toolUseId.length > 0) {
        return `tool:${tools[0].toolUseId}`;
      }
    }
    return item.key.length > 0 ? `item:${item.key}` : '';
  }

  private renderItemContainsAnchor(item: RenderItem, anchor: string): boolean {
    if (anchor.length === 0) return false;
    if (anchor.startsWith('item:') && item.key === anchor.slice(5)) return true;
    if (anchor.startsWith('todo:') && item.type === 'todo') {
      const payload = anchor.slice(5);
      const separator = payload.indexOf('\u001e');
      const oldKey = separator >= 0 ? payload.slice(0, separator) : payload;
      return item.key === oldKey;
    }
    if (item.type === 'tool_group' && anchor.startsWith('tool:')) {
      const toolUseId = anchor.slice(5);
      return (item as RenderToolGroupItem).tools.some(
        (tool: RenderToolItem) => tool.toolUseId === toolUseId);
    }
    if (item.type === 'work_group') {
      const children = (item as RenderWorkGroupItem).children;
      return children.some((child: RenderItem) => this.renderItemContainsAnchor(child, anchor));
    }
    if (item.type === 'subagent_group') {
      const children = (item as RenderSubagentGroupItem).children;
      return children.some((child: RenderItem) => this.renderItemContainsAnchor(child, anchor));
    }
    return false;
  }

  /** 业务 key 保持稳定；展示签名只负责让捕获旧普通对象的节点按需重建。 */
  private renderItemNodeKey(item: RenderItem, prefix: string = ''): string {
    const streaming = item.type === 'work_group'
      && (item as RenderWorkGroupItem).isStreaming;
    return messageListRenderNodeKey(
      `${prefix}${item.key}`,
      item.type,
      streaming,
      messageListItemPresentationState(item) + this.historyPresentationState(item),
    );
  }

  private historyPresentations(item: RenderItem): HistoryWorkPresentation[] {
    const direct = this.historyWorkPresentationForReading(item.key);
    if (direct !== undefined) return [direct];
    if (item.type === 'tool_group') {
      const works: HistoryWorkPresentation[] = [];
      for (const tool of (item as RenderToolGroupItem).tools) {
        const work = this.historyWorkPresentationForReading(tool.toolUseId);
        if (work !== undefined && !works.some((candidate: HistoryWorkPresentation) => candidate.messageId === work.messageId)) {
          works.push(work);
        }
      }
      return works;
    }
    const children = item.type === 'work_group' ? (item as RenderWorkGroupItem).children
      : item.type === 'subagent_group' ? (item as RenderSubagentGroupItem).children : [];
    const presentations: HistoryWorkPresentation[] = [];
    for (const child of children) presentations.push(...this.historyPresentations(child));
    return presentations;
  }

  private historyPresentationState(item: RenderItem): string {
    return JSON.stringify(this.historyPresentations(item).map((work: HistoryWorkPresentation): Object[] =>
      [work.key, work.revision, work.lines, work.artifacts, work.model, work.loading, work.failed,
        work.complete, work.awaitingDetails]));
  }

  private historyPreviewLines(item: RenderItem): Record<string, Object>[] {
    const lines: Record<string, Object>[] = [];
    for (const work of this.historyPresentations(item)) {
      for (const line of work.lines) lines.push(line);
    }
    return historyWorkPreviewLines(lines);
  }

  private workRhythm(item: RenderWorkGroupItem): WorkRhythmPresentation {
    return projectWorkRhythm(item, (phase: RenderWorkGroupItem): Record<string, Object>[] => {
      const lines: Record<string, Object>[] = [];
      for (const work of this.historyPresentations(phase)) {
        for (const line of work.lines) lines.push(line);
      }
      return lines;
    });
  }

  private workDetailsPending(item: RenderWorkGroupItem): boolean {
    return this.historyPresentations(item).some((work: HistoryWorkPresentation): boolean => work.awaitingDetails);
  }

  private workRhythmCounts(item: RenderWorkGroupItem): WorkRhythmCountView[] {
    const rhythm = this.workRhythm(item);
    return workRhythmCountViews(rhythm.counts, rhythm.failedCount, [this.v12String('v143_rhythm_thinking'),
      this.v12String('v143_rhythm_looking'), this.v12String('v143_rhythm_acting'),
      this.v12String('v143_rhythm_editing'), this.v12String('v143_rhythm_failed')]);
  }

  private workRhythmAccessibility(item: RenderWorkGroupItem): string {
    const rhythm = this.workRhythm(item);
    const title = this.workGroupTitle(item);
    if (!rhythm.showRhythm) return title;
    return title + ' ' + this.v12String('v143_rhythm_steps', String(rhythm.totalSteps));
  }

  private canExpandWorkGroup(item: RenderWorkGroupItem): boolean {
    return workGroupHasHiddenRows(item)
      || this.historyPresentations(item).some((work: HistoryWorkPresentation): boolean => work.awaitingDetails);
  }

  private historyLineText(line: Record<string, Object>): string {
    return formatHistoryWorkLine(line, (key: string, args: string[]): string => this.v12String(key, ...args));
  }

  private historyArtifacts(item: RenderItem): Record<string, Object>[] {
    const artifacts: Record<string, Object>[] = [];
    const seen = new Set<string>();
    for (const work of this.historyPresentations(item)) {
      for (const artifact of work.artifacts) {
        const path = readStr(artifact, 'path');
        if (!path || seen.has(path) || artifact['ready'] === false || artifact['exclude'] === 'all'
          || (artifact['exclude'] === 'command' && artifact['source'] === 'command')) continue;
        seen.add(path);
        artifacts.push(artifact);
      }
    }
    return artifacts;
  }

  private renderItemIndexContainingAnchor(anchor: string): number {
    for (let i = 0; i < this.items.length; i++) {
      if (this.renderItemContainsAnchor(this.items[i], anchor)) return i;
    }
    if (anchor.startsWith('todo:')) {
      const payload = anchor.slice(5);
      const firstSeparator = payload.indexOf('\u001e');
      const secondSeparator = firstSeparator >= 0
        ? payload.indexOf('\u001e', firstSeparator + 1) : -1;
      if (secondSeparator > firstSeparator) {
        const rank = Number(payload.slice(firstSeparator + 1, secondSeparator));
        const signature = payload.slice(secondSeparator + 1);
        if (Number.isSafeInteger(rank) && rank >= 0 && signature.length > 0) {
          const cards: RenderTodoCardItem[] = [];
          const topLevelIndices: number[] = [];
          for (let i = 0; i < this.items.length; i++) {
            const nested: RenderTodoCardItem[] = [];
            this.collectTodoCards([this.items[i]], nested);
            for (let j = 0; j < nested.length; j++) {
              cards.push(nested[j]);
              topLevelIndices.push(i);
            }
          }
          const cardIndex = todoCardIndexAtRankFromTail(cards, signature, rank);
          if (cardIndex >= 0) return topLevelIndices[cardIndex];
        }
      }
    }
    return -1;
  }

  private syncTaskMoveNotice(): void {
    this.moveReadOnlyNotice = taskMoveReadOnlyReason(this.session()?.taskMove,
      (key: string, args: string[]): string => this.v12String(key, ...args));
  }

  private headerNotice(): string {
    if (this.deviceDisabled) return '设备已关闭远程控制，仅可查看';
    if (this.confirmedOwnerOffline) return this.v12String('v160_device_offline');
    if (this.ownerSlow) return this.v12String('v171_slowTitle');
    if (this.moveReadOnlyNotice) return this.moveReadOnlyNotice;
    if (!this.initialLoadResolved && this.showInitialSync) return '正在同步';
    if (this.loadFailed) return '同步失败';
    if (this.pendingInteractions.length > 0) return `待处理 ${this.pendingInteractions.length}`;
    const location = this.teammateLocationText();
    if (this.sessionStreaming) return location.length > 0 ? '运行中 · ' + location : '运行中';
    return location;
  }

  private currentReadingItems(): RenderItem[] {
    return this.questionReadingSection !== null ? this.questionReadingItems : this.items;
  }

  private currentReadingScroller(): Scroller {
    return this.questionReadingSection !== null ? this.questionReadingScroller : this.listScroller;
  }

  private currentReadingListIndex(index: number): number {
    return this.questionReadingSection !== null ? index + (this.questionReadingHasOlder ? 1 : 0) : this.renderListIndex(index);
  }

  private searchHits(): MessageSearchHit[] {
    return findMessageSearchHits(this.currentReadingItems(), this.searchQuery);
  }

  private reconcileSearchSelection(): void {
    if (!this.searchOpen || this.searchQuery.trim().length === 0) return;
    const hits = this.searchHits();
    const next = reconcileMessageSearchIndex(
      hits, this.searchActiveIndex, this.searchActiveSourceKey);
    if (next < 0) {
      this.searchActiveIndex = 0;
      this.searchActiveSourceKey = '';
      return;
    }
    this.searchActiveIndex = next;
    this.searchActiveSourceKey = hits[next].sourceKey;
  }

  private updateSearchQuery(value: string): void {
    this.searchQuery = value;
    this.searchActiveIndex = 0;
    const hits = this.searchHits();
    this.searchActiveSourceKey = hits.length > 0 ? hits[0].sourceKey : '';
    this.focusedSearchItemKey = '';
    if (hits.length > 0) this.focusSearchHit(hits[0]);
  }

  private focusSearchHit(hit: MessageSearchHit): void {
    const index = this.currentReadingItems().findIndex((item: RenderItem): boolean => item.key === hit.itemKey);
    if (index < 0) return;
    const section = this.questionReadingSection;
    if (section === null) {
      this.sendTail.review();
      this.followingLatest = false;
    }
    this.questionReadingAlignTarget = '';
    this.focusedSearchItemKey = hit.itemKey;
    this.currentReadingScroller().scrollToIndex(this.currentReadingListIndex(index), true, ScrollAlign.CENTER);
    const sourceKey = hit.sourceKey;
    setTimeout(() => {
      if (this.questionReadingSection === section && this.searchActiveSourceKey === sourceKey) this.focusedSearchItemKey = '';
    }, 1600);
  }

  private moveSearch(delta: number): void {
    const hits = this.searchHits();
    if (hits.length === 0) return;
    const next = nextMessageSearchIndex(hits.length, this.searchActiveIndex, delta);
    if (next < 0) return;
    this.searchActiveIndex = next;
    this.searchActiveSourceKey = hits[next].sourceKey;
    this.focusSearchHit(hits[next]);
  }

  private searchPaging(): MessageSearchPagingPresentation {
    return messageSearchPagingPresentation(
      this.searchQuery,
      this.questionReadingSection !== null ? this.questionReadingHasOlder : this.hasOlderMessages,
      this.questionReadingSection !== null ? this.questionReadingLoading : this.loadingOlder,
      this.searchHits().length,
    );
  }

  private closeSearch(): void {
    uiAnimateState(this.getUIContext(), () => {
      this.searchOpen = false;
      this.searchQuery = '';
      this.searchActiveIndex = 0;
      this.searchActiveSourceKey = '';
      this.focusedSearchItemKey = '';
    });
  }

  openCompanionMessageSearch(): void {
    if (!this.sessionActionOpen || this.sessionActionBusy) return;
    this.companionSearchAfterSettings = this.pageLifecycleGeneration;
    this.closeSessionActions();
  }

  private finishCompanionSettingsClose(): void {
    const lifecycle = this.companionSearchAfterSettings;
    this.companionSearchAfterSettings = -1;
    if (lifecycle >= 0 && this.isCurrentPageLifecycle(lifecycle)) this.openSearch();
    const next = this.companionOpenAfterSettings;
    this.companionOpenAfterSettings = undefined;
    next?.();
  }

  private leaveDeletedCompanionAfterSettings(): void {
    const scope = this.presentationScope();
    this.companionOpenAfterSettings = (): void => {
      if (!this.isCurrentPresentationScope(scope)) return;
      if (!this.isEmbedded()) this.leaveDetailPage();
      else this.onCompanionDeleted?.();
    };
    this.closeSessionActions();
  }

  private openCompanionResourceAfterSettings(device: string, session: string, path: string = ''): void {
    const scope = this.presentationScope();
    this.companionOpenAfterSettings = (): void => {
      if (!this.isCurrentPresentationScope(scope)) return;
      if (path) void this.previewSettingsArtifact(scope, device, session, path);
      else void this.getUIContext().getRouter().pushUrl({ url: 'pages/TaskPage', params: { deviceId: device, sessionId: session } });
    };
    this.closeSessionActions();
  }

  private async previewSettingsArtifact(scope: TaskPresentationScope, device: string, session: string, path: string): Promise<void> {
    const app = AppServices.instance;
    try {
      const target = app.tasks.findSessionById(session, device) ?? await app.tasks.loadSession(device, session);
      if (!this.isCurrentPresentationScope(scope)) return;
      const directory = target?.workingDir ?? '';
      if (!app.canReadWorkdir(device, directory)) throw new Error('Artifact unavailable');
      this.onFolder?.(device, directory, workdirParent(path), path);
    } catch (_) {
      if (this.isCurrentPresentationScope(scope)) uiToast(this.getUIContext(), this.v12String('v142_task_source_unavailable'));
    }
  }

  private resultGuard(): () => boolean {
    const scope = this.presentationScope();
    return (): boolean => this.isCurrentPresentationScope(scope);
  }

  private resultBody(card: ResultCard): MdBlock[] {
    const blocks = parseMarkdown(card.body);
    const mark = (tokens: InlineToken[]): void => {
      for (const token of tokens) {
        if (token.kind === 'link' && this.isLocalReference(token.url)) {
          token.resultSession = card.child;
          token.resultRoot = card.root;
        }
      }
    };
    for (const block of blocks) {
      mark(block.inlineTokens);
      block.itemTokens.forEach(mark);
      block.headerTokens.forEach(mark);
      block.rowTokens.forEach((row: InlineToken[][]): void => row.forEach(mark));
    }
    return blocks;
  }

  private async openResultLink(token: InlineToken): Promise<void> {
    if (token.resultSession === undefined) {
      await this.openChatWorkdirLink(token.url, token.value);
      return;
    }
    if (!token.resultSession || !token.resultRoot) return;
    const scope = this.presentationScope();
    const device = this.deviceId;
    const root = token.resultRoot;
    const raw = this.absoluteRemoteFilePath(token.url) || token.url;
    const path = /^(?:\/|[a-z]:[\\/]|\\\\)/i.test(raw) ? raw : root.replace(/[\\/]+$/, '') + '/' + raw;
    const args: Record<string, Object> = { 'path': path };
    try {
      const result = recordOrEmpty(await readTaskDetail(device, 'fs:stat-path', [args], () => this.isCurrentPresentationScope(scope)));
      if (result['kind'] === 'file' || result['kind'] === 'directory') {
        this.previewCompanionArtifact(scope, device, token.resultSession, path, root, result['kind'] === 'directory');
      }
    } catch (_) {
      if (this.isCurrentPresentationScope(scope)) uiToast(this.getUIContext(), this.v12String('v142_task_source_unavailable'));
    }
  }

  private previewCompanionArtifact(scope: TaskPresentationScope, device: string, session: string,
    path: string, root: string, directory: boolean = false): void {
    if (!session || !this.isCurrentPresentationScope(scope)) return;
    const relative = workdirRelative(root, path);
    const parent = path.substring(0, Math.max(path.lastIndexOf('/'), path.lastIndexOf('\\')) + 1);
    const base = relative === null ? parent : root;
    const file = relative ?? workdirName(path);
    if (!AppServices.instance.canReadWorkdir(device, base)) return;
    this.onFolder?.(device, base, directory ? file : workdirParent(file), directory ? '' : file);
  }

  private searchInputId(): string {
    return this.composerInputId + '-search';
  }

  private openSearch(): void {
    uiAnimateState(this.getUIContext(), () => {
      this.searchOpen = true;
    });
  }

  private closeImagePreview(): void {
    uiAnimateFastState(this.getUIContext(), () => {
      this.previewImages = [];
      this.previewResolved = [];
      this.previewFailures = [];
      this.previewRefs = [];
    });
  }

  async loadBackgroundTasks(): Promise<void> {
    if (!this.onBackgroundTasks || !this.paneActive) return;
    const scope = this.presentationScope();
    const request = ++this.backgroundRequest;
    const current = (): boolean => request === this.backgroundRequest && this.isCurrentPresentationScope(scope);
    const response = await AppServices.instance.invokeOwnedModule(this.deviceId,
      'maker:session-background-tasks:list', [this.sessionId], undefined, current)
      .catch((): undefined => undefined);
    if (!current() || !response) return;
    this.backgroundSnapshots = backgroundTaskSnapshots(response);
    this.backgroundDirty = true;
    this.scheduleItemsRefresh();
  }

  prepareComposerMove(current: string, next: string, apply: () => void): void {
    const scope = this.presentationScope();
    const move = async (): Promise<void> => {
      const preview = this.composerPreview;
      if (preview) {
        const revision = this.composerInputRevision;
        this.splitInputController.stopEditing();
        await new Promise<void>((resolve: () => void) => { setTimeout(resolve, 0); });
        if (!this.isCurrentPresentationScope(scope)) return;
        if (revision === this.composerInputRevision) {
          this.composerPreview = undefined;
          this.draftComposing = false;
          this.applyComposerTextChange(preview);
        }
      }
      if (confirmComposerExit(current, next, this.hasComposerContent())) {
        const accepted = await uiConfirm(this.getUIContext(), uiConfirmCopy(
          $r('app.string.v163_composer_fullscreen'), $r('app.string.v163_composer_keep'),
          $r('app.string.v163_composer_close'), $r('app.string.v163_composer_continue')));
        if (!accepted || !this.isCurrentPresentationScope(scope)) return;
      }
      this.focusFullScreenInput = next === 'composer';
      if (this.focusFullScreenInput) this.splitInputKeyboardOnFocus = true;
      apply();
    };
    if (!this.voiceAskId && this.voiceRun.active()) {
      this.afterVoiceInsert = (): void => { void move(); };
      if (this.voicePhase === VoicePhase.Preparing || this.voicePhase === VoicePhase.Listening) this.voiceRun.stop();
      return;
    }
    void move();
  }

  private hasComposerContent(): boolean {
    return composerDocumentHasContent(this.composerDocument)
      || this.composerImages.length > 0 || this.composerFiles.length > 0;
  }

  /** 完整输入卡与默认单行工具栏共用同一个 Composer，仅由内部形态区分。 */
  private composerUsesExpandedSurface(): boolean {
    return this.composerSurfaceVisible
      || this.composerImages.length > 0
      || this.composerFiles.length > 0
      || composerAtomPresentations(this.composerDocument).length > 0
      || this.composerPaletteMode.length > 0;
  }

  /** 由消息操作、队列编辑等入口带入草稿时，也必须落到真实可编辑的 Composer。 */
  private expandComposerForEditing(requestFocus: boolean): void {
    this.composerBlurGeneration += 1;
    this.composerSurfaceVisible = true;
    this.composerFocused = requestFocus;
    if (requestFocus) {
      // Composer 在同一帧才会挂载；下一轮向真实 TextArea 请求焦点，避免丢失首次点击。
      const generation = this.pageLifecycleGeneration;
      setTimeout(() => {
        if (this.isCurrentPageLifecycle(generation)) focusControl.requestFocus(this.composerInputId);
      }, 0);
    }
  }

  /** 释放 TextArea 焦点并回到单行工具栏；离页前同步执行，避免返回栈复用旧输入首帧。 */
  private collapseComposerSurface(): void {
    if (!this.sideChatClosed && this.editingQueueClientId.length === 0 && this.editingMessageClientId.length === 0
      && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch) {
      AppServices.instance.composerDrafts.save(this.sessionId, this.composerDocument, this.deviceId);
      void AppServices.instance.composerDrafts.flush(this.sessionId, this.deviceId);
    }
    this.getUIContext().getFocusController().clearFocus();
    this.composerBlurGeneration += 1;
    this.composerFocused = false;
    this.composerSurfaceVisible = false;
  }

  /** 正常发送后立即释放 TextArea 焦点并回到单行工具栏。 */
  @State private composerSendCollapseRevision: number = 0;

  private collapseComposerAfterSend(): void {
    this.composerSendCollapseRevision += 1;
    if (this.fullScreenInput) this.onFullScreenSent?.();
    this.collapseComposerSurface();
  }

  /** 先提交收起态再返回，让系统转场快照不再携带已展开的旧 Composer。 */
  private leaveDetailPage(): void {
    if (this.leavingDetailPage) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.leavingDetailPage = true;
    this.endArchiveSelection();
    this.collapseComposerSurface();
    setTimeout(() => {
      if (lifecycleGeneration !== this.pageLifecycleGeneration || !this.leavingDetailPage) return;
      if (this.onDetailBack !== undefined) this.onDetailBack();
      else router.back();
    }, 0);
  }

  private handleComposerFocusChange(focused: boolean): void {
    this.composerFocused = focused;
    if (!focused) {
      this.splitInputReady = false;
      this.splitInputKeyboardOnFocus = true;
    }
    if (focused) {
      this.composerBlurGeneration += 1;
      this.composerSurfaceVisible = true;
      return;
    }
    const generation = ++this.composerBlurGeneration;
    setTimeout(() => {
      if (generation !== this.composerBlurGeneration || this.composerFocused
        || this.contextSheetOpen || this.detailComposerSheetOpen
        || this.composerPermissionPopupOpen
        || this.composerAgentPopupOpen || this.composerModelPopupOpen) return;
      if (this.composerImages.length > 0 || this.composerFiles.length > 0
        || composerAtomPresentations(this.composerDocument).length > 0
        || this.composerPaletteMode.length > 0) return;
      this.composerSurfaceVisible = false;
    }, 0);
  }

  private composerEnabledForInput(): boolean {
    return this.incomingDraftRestored && !this.incomingImportBusy && !this.incomingHandoff && !this.deviceDisabled && !this.leavingForCreationEdit
      && !this.moveReadOnlyNotice
      && !pendingInteractionsBlockRemoteComposer(this.pendingInteractions);
  }

  private submitComposer(): void {
    if (this.composerEnabledForInput() && this.canSend()) void this.send();
  }

  private canSend(voiceContent: boolean = false): boolean {
    if (this.sending || this.incomingImportBusy || this.deviceDisabled || this.pickingImages || this.pickingFiles
      || this.session()?.taskMove !== undefined) return false;
    if (!this.incomingDraftRestored || ((this.incomingBlocked || !this.incomingDocumentReady()) && !this.editingQueueClientId && !this.editingMessageClientId)) return false;
    if (pendingInteractionsBlockRemoteComposer(this.pendingInteractions)) return false;
    if ((this.editingQueueClientId || this.editingMessageClientId)
      && (!this.imageQueue.allSettled() || !this.fileQueue.canPrepareToSend())) return false;
    if (this.imageQueue.hasFailed() || this.fileQueue.hasFailed()) return false;
    if (this.composerNeedsModelReselection()) return false;
    return voiceContent || composerDocumentHasContent(this.composerDocument)
      || this.imageQueue.images.length > 0 || this.fileQueue.files.length > 0;
  }

  private composerModelReselectionExempt(text: string, allowLearn: boolean): boolean {
    if (this.imageQueue.images.length > 0 || this.fileQueue.files.length > 0) return false;
    return allowLearn && parseLearnCommand(text, this.selectedLearnRoute === 'agent-skill').matched;
  }

  private composerNeedsModelReselection(): boolean {
    const session = this.session();
    return session !== undefined && this.editingQueueClientId.length === 0
      && !this.composerModelReselectionExempt(serializeComposerDocument(this.composerDocument).text, true)
      && sessionSendNeedsModelReselection(this.modelVisibilityOverrides, session, this.pendingAgentSwitchIntent);
  }

  private incomingIdleGate: IncomingComposerIdleGate = new IncomingComposerIdleGate();
  private onIncomingBusyChanged(): void {
    if (this.sending || this.queueBusy || this.pickingImages || this.pickingFiles) return;
    const lifecycle = this.pageLifecycleGeneration;
    this.incomingIdleGate.request(lifecycle,
      (): boolean => this.isCurrentPageLifecycle(lifecycle)
        && !this.sending && !this.queueBusy && !this.pickingImages && !this.pickingFiles,
      (): void => { void this.consumeIncomingShare().catch((): void => {
        if (this.isCurrentPageLifecycle(lifecycle)) { this.incomingBlocked = true; this.error = this.v12String('incoming_share_failed'); }
      }); });
  }

  private incomingDocumentReady(): boolean {
    const receipts = incomingComposerReceipts(this.composerDocument);
    if (receipts.length === 0) return this.incomingDelivery === null;
    const delivery = this.incomingDelivery;
    return AppServices.instance.incomingComposer !== null && delivery !== null && delivery.target.ownerKey === AppServices.instance.usageCardOwner
      && delivery.target.deviceId === this.deviceId && delivery.target.sessionId === this.sessionId
      && receipts.every((id: string): boolean => delivery.batchIds.includes(id));
  }

  private removeIncomingAttachment(localId: string, image: boolean): void {
    if (this.incomingImportBusy || this.incomingHandoff || this.sending) return;
    if (this.editingQueueClientId.length > 0) {
      // 原条目的引用只借给托盘展示，移除不能删除队列仍引用的附件。
      if (this.borrowedQueueEditIds.has(localId) || this.queueEditWriteAttempted) {
        if (image) this.imageQueue.removeSent([localId]); else this.fileQueue.removeSent([localId]);
      } else {
        if (image) this.imageQueue.remove(localId); else this.fileQueue.remove(localId);
      }
      return;
    }
    const uri = image ? this.imageQueue.images.find((row: ComposerImage): boolean => row.localId === localId)?.uri
      : this.fileQueue.files.find((row: ComposerFile): boolean => row.localId === localId)?.uri;
    const delivery = this.incomingDelivery;
    const file = delivery?.files.find((row: IncomingComposerFile): boolean => row.uri === uri);
    try {
      const bridge = AppServices.instance.incomingComposer;
      if (file && delivery && bridge !== null) {
        void bridge.removeFile(delivery.target, file.id);
        this.incomingDelivery = bridge.retainDraftDelivery(delivery);
        const document = bridge.clearDiscardedReceipts(delivery.target, this.composerDocument);
        if (document !== this.composerDocument) this.setComposerDocument(document);
      }
      const imageItem = image ? this.imageQueue.images.find((row: ComposerImage): boolean => row.localId === localId) : undefined;
      const fileItem = !image ? this.fileQueue.files.find((row: ComposerFile): boolean => row.localId === localId) : undefined;
      if (imageItem !== undefined) this.syncedDraft?.removeAttachment(imageDraftId(imageItem));
      if (fileItem !== undefined) this.syncedDraft?.removeAttachment(fileDraftId(fileItem));
      if (image) this.imageQueue.remove(localId); else this.fileQueue.remove(localId);
    } catch { this.error = this.v12String('incoming_share_failed'); return; }
    void this.consumeIncomingShare();
  }

  private incomingTarget(): IncomingShareDestination {
    const target = new IncomingShareDestination(); target.ownerKey = AppServices.instance.usageCardOwner;
    target.deviceId = this.deviceId; target.sessionId = this.sessionId; return target;
  }

  private async consumeIncomingShare(): Promise<void> {
    const services = AppServices.instance, bridge = services.incomingComposer;
    if (bridge === null || this.incomingImportBusy || this.incomingHandoff || !this.incomingDraftRestored
      || this.sending || this.messageEditSubmitting || this.pickingImages || this.pickingFiles || this.queueBusy
      || !this.paneActive || this.leavingDetailPage || this.paneAccountEpoch !== services.auth.sessionEpoch
      || this.editingQueueClientId || this.editingMessageClientId || this.deviceDisabled) return;
    const target = this.incomingTarget(), generation = this.pageLifecycleGeneration;
    if (!target.ownerKey) return;
    const current = (): boolean => this.isCurrentPageLifecycle(generation) && target.ownerKey === services.usageCardOwner
      && this.paneAccountEpoch === services.auth.sessionEpoch && target.deviceId === this.deviceId && target.sessionId === this.sessionId
      && !this.editingQueueClientId && !this.editingMessageClientId && !this.messageEditSubmitting && !this.sending;
    this.incomingImportBusy = true;
    try {
      const cleaned = bridge.clearDiscardedReceipts(target, this.composerDocument);
      if (cleaned !== this.composerDocument) this.setComposerDocument(cleaned);
      const committed = bridge.committedInputs(target, incomingComposerReceipts(this.composerDocument));
      if (committed.length > 0) {
        if (!committed[0].documentStorage || committed[0].documentStorage !== composerDocumentToStorage(this.composerDocument)) {
          this.incomingBlocked = true; this.error = this.v12String('v132_delivery_unknown'); return;
        }
        this.setComposerDocument(emptyComposerDocument()); this.incomingDelivery = null;
        await services.composerDrafts.flush(target.sessionId, target.deviceId);
        if (!current()) return;
      }
      if (!bridge.pendingTargets().some((row: IncomingShareDestination): boolean => row.ownerKey === target.ownerKey
        && row.deviceId === target.deviceId && row.sessionId === target.sessionId)) { this.incomingBlocked = false; return; }
      if (bridge.pendingCommands(target).length > 0) {
        this.incomingBlocked = true; this.error = this.v12String('v132_delivery_unknown'); return;
      }
      for (const id of bridge.pendingInputIds(target)) {
        const owned = services.inputQueue.hasPersistedDocument(target.deviceId, target.sessionId, id);
        if (!owned) services.inputQueue.discardReserved(target.deviceId, target.sessionId, id);
        await bridge.reconcileInput(target, id, owned ? 'owned' : 'absent');
        if (!current()) return;
        if (owned && bridge.committedInputs(target, incomingComposerReceipts(this.composerDocument)).length > 0) {
          const ownedInputs = bridge.committedInputs(target, incomingComposerReceipts(this.composerDocument));
          if (!ownedInputs[0].documentStorage || ownedInputs[0].documentStorage !== composerDocumentToStorage(this.composerDocument)) {
            this.incomingBlocked = true; this.error = this.v12String('v132_delivery_unknown'); return;
          }
          this.setComposerDocument(emptyComposerDocument()); this.incomingDelivery = null;
          await services.composerDrafts.flush(target.sessionId, target.deviceId);
          if (!current()) return;
        }
      }
      const queued = this.imageQueue.images.map((row: ComposerImage): string => row.uri)
        .concat(this.fileQueue.files.map((row: ComposerFile): string => row.uri));
      if (queued.length + bridge.previewFiles(target).filter((file: IncomingComposerFile): boolean => !queued.includes(file.uri)).length > 20)
        throw new Error('INCOMING_COMPOSER_LIMIT');
      const documents = new IncomingComposerPagePort(
        async (_target: IncomingShareDestination): Promise<ComposerDocument> => {
          if (!current()) throw new Error('INCOMING_COMPOSER_STALE'); return this.composerDocument;
        },
        async (_target: IncomingShareDestination, expected: string, value: ComposerDocument): Promise<boolean> => {
          if (!current() || composerDocumentToStorage(this.composerDocument) !== expected) return false;
          this.setComposerDocument(value); const revision = this.composerInputRevision;
          await services.composerDrafts.flush(target.sessionId, target.deviceId);
          if (!current() || revision !== this.composerInputRevision) throw new Error('INCOMING_COMPOSER_STALE'); return true;
        });
      const delivery = await bridge.consume(target, documents);
      if (!current()) return;
      const files = delivery.files.filter((file: IncomingComposerFile): boolean => !queued.includes(file.uri));
      this.imageQueue.enqueue(files.filter((file: IncomingComposerFile): boolean => file.mime.startsWith('image/')).map((file: IncomingComposerFile): string => file.uri));
      this.fileQueue.enqueueFiles(files.filter((file: IncomingComposerFile): boolean => !file.mime.startsWith('image/'))
        .map((file: IncomingComposerFile): ComposerFileCandidate => ({ uri: file.uri, name: file.name, mimeType: file.mime })));
      bridge.ack(delivery, this.imageQueue.images.map((row: ComposerImage): string => row.uri)
        .concat(this.fileQueue.files.map((row: ComposerFile): string => row.uri)));
      this.incomingDelivery = delivery.batchIds.length > 0 ? delivery : null;
      this.incomingBlocked = false; this.expandComposerForEditing(false);
    } catch (_error) {
      if (current()) { this.incomingBlocked = true; this.error = this.v12String('incoming_share_failed'); }
    } finally { if (generation === this.pageLifecycleGeneration) this.incomingImportBusy = false; }
  }

  splitReadingMessage(): string {
    if (this.paneActive) this.saveReadingPosition();
    return this.readingPosition.target;
  }

  captureSplitFocus(snapshot: TaskSplitDetailPresentation, target: string): void {
    if (this.paneAccountEpoch !== snapshot.accountEpoch || !this.paneActive || !this.composerFocused ||
      this.editingQueueClientId || this.editingMessageClientId) return;
    snapshot.focus = target;
    snapshot.selectionStart = this.splitSelectionStart;
    snapshot.selectionEnd = this.splitSelectionEnd;
  }

  splitDraftRevision(): string {
    return JSON.stringify([this.deviceId, this.sessionId, this.pageLifecycleGeneration, this.composerInputRevision,
      this.incomingDraftRestored, this.editingQueueClientId, this.editingMessageClientId]);
  }

  async flushDraftForSplit(epoch: number): Promise<void> {
    if (epoch !== this.paneAccountEpoch || epoch !== AppServices.instance.auth.sessionEpoch) return;
    const drafts = AppServices.instance.composerDrafts;
    if (!this.editingQueueClientId && !this.editingMessageClientId && this.incomingDraftRestored) {
      drafts.save(this.sessionId, this.composerDocument, this.deviceId);
    }
    await drafts.flush(this.sessionId, this.deviceId);
  }

  private tryRestoreSplitFocus(): void {
    const snapshot = this.splitFocus;
    if (snapshot === undefined || snapshot === this.restoredSplitFocus || !this.paneActive || !this.incomingDraftRestored ||
      snapshot.accountEpoch !== this.paneAccountEpoch || snapshot.accountEpoch !== AppServices.instance.auth.sessionEpoch ||
      this.deviceDisabled || this.isCreationBlockingRemoteOps()) return;
    this.splitInputKeyboardOnFocus = false;
    this.expandComposerForEditing(false);
    if (!this.splitInputReady) return;
    this.restoredSplitFocus = snapshot;
    const generation = this.pageLifecycleGeneration;
    setTimeout(() => {
      if (!this.isCurrentPageLifecycle(generation) || this.splitFocus !== snapshot || !this.paneActive ||
        !focusControl.requestFocus(this.composerInputId)) {
        this.splitInputKeyboardOnFocus = true;
        return;
      }
      this.splitInputController.setTextSelection(Math.min(snapshot.selectionStart, this.input.length),
        Math.min(snapshot.selectionEnd, this.input.length), { menuPolicy: MenuPolicy.HIDE });
    }, 0);
  }

  private attachmentDraftHydrated: boolean = false;
  private attachmentDraftOwner: string = '';

  private currentAttachmentDraftOwner(): string {
    const app = AppServices.instance;
    return app.usageCardOwner ? JSON.stringify([app.usageCardOwner,
      RelayRoute.instance.cacheScope(app.auth.cacheAccountId)]) : '';
  }

  private persistComposerAttachments(): void {
    const app = AppServices.instance;
    if (this.sideChatClosed || !this.attachmentDraftHydrated || this.paneAccountEpoch !== app.auth.sessionEpoch
      || this.attachmentDraftOwner !== this.currentAttachmentDraftOwner()
      || this.editingQueueClientId.length > 0 || this.editingMessageClientId.length > 0
      || this.incomingImportBusy || this.incomingHandoff || this.incomingDelivery !== null) return;
    const draft = new ComposerAttachmentDraft();
    draft.images = this.imageQueue.readyImages();
    draft.files = this.fileQueue.readyFiles();
    draft.interrupted = this.imageQueue.images.length + this.fileQueue.files.length - draft.images.length - draft.files.length;
    void app.composerAttachmentDrafts.save(this.attachmentDraftOwner, this.deviceId, this.sessionId, draft).catch((): void => {
      if (this.detailMounted && this.paneActive && this.paneAccountEpoch === app.auth.sessionEpoch) {
        this.error = this.v12String('composer_attachment_draft_write_failed');
      }
    });
  }

  private async restoreComposerAttachments(lifecycle: number, generation: number): Promise<void> {
    if (this.attachmentDraftHydrated) return;
    const app = AppServices.instance;
    const owner = this.attachmentDraftOwner;
    const draft = await app.composerAttachmentDrafts.read(owner, this.deviceId, this.sessionId);
    if (!this.isCurrentPageLifecycle(lifecycle) || generation !== this.composerDraftGeneration
      || owner !== this.currentAttachmentDraftOwner() || this.paneAccountEpoch !== app.auth.sessionEpoch) return;
    // Creation recovery already owns its tray. Never clear or replace it with the ordinary draft.
    this.imageQueue.restoreReady(draft.images);
    this.fileQueue.restoreReady(draft.files);
    this.attachmentDraftHydrated = true;
    if (draft.interrupted > 0) {
      uiToast(this.getUIContext(), this.v12String('composer_attachment_draft_interrupted'));
      this.persistComposerAttachments();
    }
  }

  private restoreComposerDraft(): void {
    this.incomingDraftRestored = false; this.incomingDelivery = null; this.incomingBlocked = false;
    this.incomingHandoff = false; this.incomingImportBusy = false;
    const lifecycle = this.pageLifecycleGeneration;
    const sessionId = this.sessionId;
    const deviceId = this.deviceId;
    const generation = ++this.composerDraftGeneration;
    const inputRevision = this.composerInputRevision;
    void AppServices.instance.composerDrafts.read(sessionId, deviceId).then((document: ComposerDocument | null) => {
      if (!this.isCurrentPageLifecycle(lifecycle) || document === null || !shouldApplyComposerDraftRead(
        sessionId,
        this.sessionId,
        generation,
        this.composerDraftGeneration,
        inputRevision,
        this.composerInputRevision,
        this.creationDraftHandoffDone,
      )) return;
      this.setComposerDocument(document, false);
    }).then((): Promise<void> => {
      if (!this.isCurrentPageLifecycle(lifecycle)) return Promise.resolve();
      return this.restoreComposerAttachments(lifecycle, generation).then((): Promise<void> => {
        if (!this.isCurrentPageLifecycle(lifecycle) || generation !== this.composerDraftGeneration) return Promise.resolve();
        this.incomingDraftRestored = true; this.resumeQueueEdit(); this.updateDraftSync(); this.tryRestoreSplitFocus(); return this.consumeIncomingShare();
      });
    }).catch((): void => {
      if (this.isCurrentPageLifecycle(lifecycle)) { this.incomingBlocked = true; this.error = this.v12String('incoming_share_failed'); }
    });
  }

  private closeDraftSync(): void {
    this.syncedDraft?.close();
    this.syncedDraft = null;
    this.draftComposing = false;
    this.composerPreview = undefined;
  }

  private syncDraftTray(): void {
    this.syncedDraft?.changedAttachments(draftAttachments(this.composerImages, this.composerFiles));
  }

  private updateDraftSync(): void {
    const app = AppServices.instance;
    const owner = app.composerDraftOwner;
    const device = this.deviceId;
    const session = this.sessionId;
    if (!owner || this.paneAccountEpoch !== app.auth.sessionEpoch || app.isSharedTaskPeer(device)
      || !this.detailMounted || !this.paneActive || !this.incomingDraftRestored || !validDraftKey(session)) return;
    if (this.syncedDraft !== null && this.syncedDraft.owner !== owner) this.closeDraftSync();
    if (this.syncedDraft === null) {
      const epoch = app.auth.sessionEpoch;
      const ports = new DraftComposerPorts();
      ports.text = (): string => this.input;
      ports.paused = (): boolean => !!this.editingQueueClientId || !!this.editingMessageClientId
        || this.sideChatClosed || this.isCreationBlockingRemoteOps() || this.incomingImportBusy || this.incomingHandoff
        || this.incomingDelivery !== null || incomingComposerReceipts(this.composerDocument).length > 0;
      ports.composing = (): boolean => this.draftComposing;
      ports.applyText = (text: string): void => {
        this.setComposerDocument(applyRemoteSyncedDraftText(this.composerDocument, text), false);
      };
      ports.applyAttachments = (attachments: DraftAttachment[], previous: string[]): void => {
        const tray = mergeDraftTray(this.imageQueue.images, this.fileQueue.files, attachments, previous);
        this.imageQueue.swapTray(tray.images);
        this.fileQueue.swapTray(tray.files);
        for (const image of tray.images) {
          if (image.uri || !image.draftId || image.ref === null || image.draftPreviewPending) continue;
          image.draftPreviewPending = true;
          const current = (): boolean => this.detailMounted && this.paneActive && this.deviceId === device
            && this.sessionId === session && app.composerDraftOwner === owner && this.imageQueue.images.includes(image);
          void app.readComposerDraftImage(device, image.ref.url, current).then((source: string): void => {
            if (!source || !current()) return;
            image.uri = source;
            image.uploadRevision++;
            this.imageQueue.swapTray(this.imageQueue.images);
          }).catch((): void => {}).finally((): void => { image.draftPreviewPending = false; });
        }
      };
      ports.cleared = (): void => {
        this.setComposerDocument(emptyComposerDocument(), false);
        app.composerDrafts.clear(session, device);
        this.imageQueue.swapTray([]);
        this.fileQueue.swapTray([]);
      };
      this.syncedDraft = app.composerDraftSync.bind(owner, device, session,
        (): boolean => app.auth.sessionEpoch === epoch && app.composerDraftOwner === owner, ports);
    }
    this.syncedDraft.updateConnection(app.composerDraftConnection(device));
  }

  private setComposerDocument(document: ComposerDocument, persist: boolean = true): void {
    this.composerDocument = document;
    this.input = composerDocumentProjectedText(document);
    if (!this.input.trim()) this.noteComposerDictation(false);
    this.voiceLearning?.inspectDraft(this.input);
    this.voiceRun.inspectDraft(this.input);
    this.composerInputRevision += 1;
    if (persist && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch && !this.sideChatClosed && this.editingQueueClientId.length === 0 && this.editingMessageClientId.length === 0) {
      AppServices.instance.composerDrafts.save(this.sessionId, document, this.deviceId);
      this.syncedDraft?.committedText(this.input);
    }
  }

  private applyComposerTextChange(value: string): void {
    this.selectedLearnRoute = '';
    const previous = this.composerDocument;
    const document = reconcileComposerProjectedText(previous, value, true);
    const delivery = this.incomingDelivery;
    const bridge = delivery ? AppServices.instance.incomingComposer : null;
    if (delivery && bridge && !bridge.isBusy() && !this.editingQueueClientId && !this.editingMessageClientId) {
      bridge.removeDraftText(delivery.target, previous, document);
      this.incomingDelivery = bridge.retainDraftDelivery(delivery);
      this.setComposerDocument(bridge.clearDiscardedReceipts(delivery.target, document));
    } else {
      this.setComposerDocument(document);
    }
    this.updateComposerPalette(value);
  }

  private updateComposerPalette(value: string): void {
    let mode = '';
    let query = '';
    let from = 0;
    if (value.startsWith('/') && !/\s/.test(value.slice(1))) {
      mode = 'slash';
      query = value.slice(1);
    } else {
      const at = value.lastIndexOf('@');
      if (at >= 0 && (at === 0 || /\s/.test(value[at - 1]))) {
        const run = value.slice(at + 1);
        if (!/\s/.test(run)) {
          mode = 'at';
          query = run;
          from = at;
        }
      }
    }
    if (mode.length === 0) {
      this.composerPaletteGeneration += 1;
      this.composerPaletteMode = '';
      this.composerPaletteItems = [];
      this.composerPaletteLoading = false;
      return;
    }
    this.composerPaletteMode = mode;
    this.composerPaletteQuery = query;
    this.composerPaletteFrom = from;
    void this.loadComposerPalette(mode, query);
  }

  private parsePaletteRows(value: Object | undefined, field: string, kindFallback: string): ComposerPaletteItem[] {
    if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) return [];
    const record = value as Record<string, Object>;
    if (record['success'] === false || !Array.isArray(record[field])) return [];
    const rows = record[field] as Object[];
    const out: ComposerPaletteItem[] = [];
    for (let i = 0; i < rows.length; i++) {
      const raw = rows[i];
      if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) continue;
      const row = raw as Record<string, Object>;
      const item = new ComposerPaletteItem();
      item.kind = readStr(row, 'kind') || readStr(row, 'type') || kindFallback;
      item.name = readStr(row, 'name');
      item.description = readStr(row, 'description');
      item.relPath = readStr(row, 'relPath');
      if (item.name.length > 0 || item.relPath.length > 0) out.push(item);
    }
    return out;
  }

  private async loadComposerPalette(mode: string, query: string): Promise<void> {
    const generation = ++this.composerPaletteGeneration;
    this.composerPaletteLoading = true;
    try {
      let items: ComposerPaletteItem[] = [];
      const session = this.session();
      if (mode === 'slash') {
        const agent = this.agentKindForCapability(session ?? new RemoteSession());
        // roster 必须绑定当前任务：Pi 的 Skill 清单按 session 解析（项目级 Skill、
        // 已加载运行时目录都随任务不同）。不传 sessionId 会把上一个任务的清单串到这里。
        // 契约见 apps/mobile/src/__tests__/mobileMakerTransport.test.ts：
        // ['maker:list-agent-commands', ['pi', { sessionId }]]
        // ['maker:list-agent-skills', ['pi', { workingDir, sessionId }]]
        const sessionId = session?.id ?? '';
        const commandOptions: Record<string, Object> = {};
        if (sessionId.length > 0) commandOptions['sessionId'] = sessionId;
        const options: Record<string, Object> = {};
        if ((session?.workingDir ?? '').length > 0) options['workingDir'] = session?.workingDir ?? '';
        if (sessionId.length > 0) options['sessionId'] = sessionId;
        const results = await Promise.all([
          this.invokeContextRpc('maker:list-agent-commands',
            Object.keys(commandOptions).length > 0 ? [agent, commandOptions] : [agent])
            .catch(() => undefined),
          this.invokeContextRpc('maker:list-agent-skills', [agent, options]).catch(() => undefined),
          this.invokeContextRpc('maker:list-desktop-commands', []).catch(() => undefined),
        ]);
        const skills = this.parsePaletteRows(results[1], 'skills', 'agent-skill');
        const desktop = this.parsePaletteRows(results[2], 'commands', 'desktop')
          .filter((item: ComposerPaletteItem) => item.name === 'learn');
        const builtins = this.parsePaletteRows(results[0], 'commands', 'agent-builtin');
        const seen = new Set<string>();
        const merged = skills.concat(desktop).concat(builtins);
        for (let i = 0; i < merged.length; i++) {
          const nameKey = merged[i].name.toLowerCase();
          const key = nameKey === 'learn' ? `${merged[i].kind}:${nameKey}` : nameKey;
          if (seen.has(key)) continue;
          seen.add(key);
          if (query.length === 0 || nameKey.startsWith(query.toLowerCase())) items.push(merged[i]);
        }
      } else {
        const options: Record<string, Object> = {};
        options['workingDir'] = session?.workingDir ?? '';
        options['cap'] = 2000;
        options['query'] = query;
        const result = await this.invokeContextRpc('maker:scan-at-resources', [
          this.agentKindForCapability(session ?? new RemoteSession()), options,
        ]);
        items = this.parsePaletteRows(result, 'items', 'file').slice(0, 8);
      }
      if (generation !== this.composerPaletteGeneration || mode !== this.composerPaletteMode
        || query !== this.composerPaletteQuery) return;
      this.composerPaletteItems = items;
    } catch (e) {
      if (generation === this.composerPaletteGeneration) this.composerPaletteItems = [];
    } finally {
      if (generation === this.composerPaletteGeneration) this.composerPaletteLoading = false;
    }
  }

  private paletteMentionRaw(item: ComposerPaletteItem): string {
    const path = item.relPath.length > 0 ? item.relPath : item.name;
    const normalized = item.kind === 'dir' && !path.endsWith('/') ? `${path}/` : path;
    return /\s/.test(normalized) || normalized.indexOf('"') >= 0
      ? `@"${normalized.replace(/"/g, '\\"')}"` : `@${normalized}`;
  }

  private selectComposerPaletteItem(item: ComposerPaletteItem): void {
    const to = composerDocumentProjectedText(this.composerDocument).length;
    let replacement: ComposerNode[] = [];
    if (this.composerPaletteMode === 'slash') {
      replacement = [slashCommandNode(item.name), textNode(' ')];
      this.selectedLearnRoute = item.name === 'learn' ? item.kind : '';
    } else {
      this.selectedLearnRoute = '';
      const raw = this.paletteMentionRaw(item);
      replacement = [mentionNode(item.kind, item.name, raw), textNode(' ')];
    }
    this.setComposerDocument(replaceComposerTextRange(
      this.composerDocument, this.composerPaletteFrom, to, replacement));
    this.composerPaletteGeneration += 1;
    this.composerPaletteMode = '';
    this.composerPaletteItems = [];
    const generation = this.pageLifecycleGeneration;
    setTimeout(() => {
      if (this.isCurrentPageLifecycle(generation)) focusControl.requestFocus(this.composerInputId);
    }, 0);
  }

  private promptRecommendationInput(): PromptRecommendationInput {
    const state = new PromptRecommendationInput();
    state.owner = JSON.stringify([AppServices.instance.auth.cacheAccountId, this.paneAccountEpoch]);
    state.deviceId = this.deviceId; state.sessionId = this.sessionId;
    state.agentKind = this.recommendationAgentKind;
    state.revision = this.recommendationRevision; state.running = this.sessionStreaming;
    const session = this.session();
    if (session !== undefined && this.sessionOpenResolved && !this.loadFailed && session.lastTurnEndedAt > 0) {
      const messages = AppServices.instance.messages.getMessages(this.sessionId, this.deviceId);
      for (let i = messages.length - 1; i >= 0; i--) {
        const row = messages[i];
        if (row.localOnly || (row.role !== 'assistant' && row.role !== 'user' && row.role !== 'error')) continue;
        state.completedReply = row.role === 'assistant' && session.activeTurnStartedAt < session.lastTurnEndedAt;
        break;
      }
    }
    state.available = this.paneActive && this.initialLoadResolved && this.incomingDraftRestored && !this.deviceDisabled
      && !this.leavingForCreationEdit && !this.isCreationBlockingRemoteOps();
    state.hasDraft = this.composerInputRevision >= 0 && composerDocumentHasContent(this.composerDocument);
    state.terminalError = this.tailPresentation() !== null || this.queueProjectionError.length > 0;
    const voiceBusy = this.voicePhase === VoicePhase.Preparing || this.voicePhase === VoicePhase.Listening
      || this.voicePhase === VoicePhase.Stopping || this.voicePhase === VoicePhase.Transcribing
      || this.voicePhase === VoicePhase.Refining;
    state.displayBlocked = voiceBusy || this.composerImages.length > 0 || this.composerFiles.length > 0
      || this.composerDocument.nodes.some((node: ComposerNode): boolean => node.type === 'quote')
      || this.pickingImages || this.pickingFiles || this.editingQueueClientId.length > 0
      || this.editingMessageClientId.length > 0;
    return state;
  }

  @Builder
  taskPageBody() {
    ConversationScaffold({
      embedded: this.isEmbedded(), surface: this.paneSurface,
      blurEnd: this.collabEmbedded || this.panelOpen ? CONVERSATION_NAVIGATION_PANEL_BLUR_END : CONVERSATION_NAVIGATION_BLUR_END,
      scroller: this.listScroller, questionReadingScroller: this.questionReadingScroller,
      showBottom: !this.collabEmbedded && this.taskCreationSourceShown(),
      bottomContent: (): void => this.taskCreationSourceLink(),
      header: (): void => this.titleBarContent(),
      backdrop: (): void => this.taskBackdrop(),
      beforeMessages: (): void => this.taskBeforeMessages(),
      messages: (): void => this.messageArea(),
      afterMessages: (): void => this.taskAfterMessages(),
      messageFrameMaxWidth: this.messageFrameMaxWidth(),
      onMessageAreaChange: (oldArea: Area, area: Area): boolean => {
        const follow = this.handleMessageAreaChange(oldArea, area);
        if (this.questionReadingSection !== null) return false;
        this.reportStartupPosition();
        return follow;
      },
      onFollowLatest: (): void => this.followLatestSoon(),
      showJump: this.questionReadingSection !== null || ((this.items.length > 0 || this.queueBubbles.length > 0) &&
        (!this.followingLatest || this.anchoredReplyKey.length > 0)),
      hasNewMessages: this.hasNewMessages, jumpEnabled: this.paneActive,
      split: this.splitConversationPane,
      onJump: (): void => this.jumpToLatest(),
      dockVisible: !this.shareSelectionActive && !this.deviceDisabled && !pendingInteractionsBlockRemoteComposer(this.pendingInteractions),
      accessories: (): void => this.taskDockAccessories(),
      composer: (): void => this.taskDockComposer(),
      cover: (): void => this.taskFilePreview(),
      onViewportHeight: (height: number): void => { if (height > 0) this.interactionViewportHeight = height; },
      onEditorViewportHeight: (height: number): void => { this.composerEditorViewport = height; },
    })
    .bindSheet($$this.contextSheetOpen, this.contextSheet(),
      conversationContextSheetOptions((): void => this.restoreComposerFocusAfterSheetDisappear(), true))
    .width('100%')
    .height('100%')
    .backgroundColor(this.isEmbedded() ? Color.Transparent : this.paneSurface)
  }

  @Builder
  taskBackdrop() {
    WallpaperLayer({ buddyKey: this.taskWallKey, active: this.paneActive && this.wallForeground && this.wallMotion })
  }

  @Builder
  taskBeforeMessages() {
    if (this.searchOpen) {
      this.sessionSearchBar()
    }
    if (this.session()?.worktreePath && this.catalogPeerOnline && !this.deviceDisabled
      && !AppServices.instance.isSharedTaskPeer(this.deviceId)) {
      ForEach([this.sessionId], (id: string) => {
        WorktreeRestoreBanner({ device: this.deviceId, task: id })
      }, (id: string): string => JSON.stringify([this.deviceId, id, this.session()?.worktreePath]))
    }
    if (this.sideChatPending) {
      this.sideChatStatus()
    }
  }

  @Builder
  taskAfterMessages() {
    if (this.cloudHomeBot && this.paneActive) {
      CloudHomeControl({ botId: this.cloudHomeBot, deviceId: this.deviceId, available: this.isCloudHome, guide: true, stalled: this.cloudHomeStalled,
        onOpen: (): void => { this.homeDeviceOpen = true; } })
    }

    if (this.pendingInteractions.length > 0) {
      // 与 Mobile 一致只展开一张 active 卡；其它请求按桌面优先级排队切换。
      Column({ space: 6 }) {
        if (this.pendingInteractions.length > 1) {
          this.pendingInteractionSwitcher()
        }
        if (this.activeInteractionIndex() >= 0
          && this.pendingInteractions[this.activeInteractionIndex()].kind === 'ask_user_question') {
          UiActionButton({ label: this.v12String('ask_waiting_label'), actionEnabled: true,
            onAction: () => { this.minimizedAskId = ''; } })
        } else if (this.activeInteractionIndex() >= 0
          && this.pendingInteractions[this.activeInteractionIndex()].kind === 'permission') {
          this.permissionCard({ item: this.pendingInteractions[this.activeInteractionIndex()] })
        } else {
          Scroll() {
            if (this.activeInteractionIndex() >= 0) {
              this.pendingInteractionCard(this.pendingInteractions[this.activeInteractionIndex()])
            }
          }
          .width('100%')
          .constraintSize({ maxHeight: 240 })
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: this.messageFrameMaxWidth() })
      .alignSelf(ItemAlign.Center)
      .padding({ left: 16, right: 16, top: 4, bottom: 4 })
      .backgroundColor(this.pendingInteractions[this.activeInteractionIndex()]?.kind === 'permission'
        ? this.paneSurface : Color.Transparent)
    }

    if (!this.fullScreenInput) { this.composerError() }

    if (this.shareSelectionActive) {
      this.shareSelectionBar()
    } else if (this.deviceDisabled) {
      Text('设备已关闭远程控制，仅可查看')
        .fontSize(uiFontSize(12))
        .fontColor($r('app.color.chat_text_secondary'))
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 16 })
        .border({ width: { top: 1 }, color: { top: $r('app.color.chat_header_divider') } })
    }
  }

  @Builder
  taskDockAccessories() {
    if (this.questionReadingSection === null && this.paneActive && this.teammate === undefined) {
      TurnStatusBar({
        running: (this.sessionStreaming || this.sending || this.newSessionCreationStatus === 'running')
          && (this.initialLoadResolved || this.items.length > 0 || this.sending),
        startedAtMs: this.turnStartedAtMs,
        outputLabel: generationOutputLabel(this.generationStatusSnapshot()),
        rateLabel: generationRateLabel(this.generationStatusSnapshot()),
        sideTaskRunning: this.turnSideTaskRunning,
        retryPhase: this.turnRetryPhase,
        retryProgress: this.turnRetryProgress,
      })
      .constraintSize({ maxWidth: this.messageFrameMaxWidth() })
      .alignSelf(ItemAlign.Center)
    }
    // 只有 Mobile 本端可终结的 pending 接管 Composer；桌面专属/未知卡仅作提示。
    if (!this.fullScreenInput && this.composerPaletteMode.length > 0) {
      this.composerPalettePanel()
    }
    PromptRecommendationPanel({
      maxWidth: this.composerFrameMaxWidth(), horizontalPadding: this.composerHorizontalPadding(false),
      state: this.promptRecommendationInput(), draft: this.input,
      composerActive: this.composerFocused || this.composerSurfaceVisible
        || this.composerModelPopupOpen || this.composerPermissionPopupOpen || this.composerAgentPopupOpen,
      show: this.questionReadingSection === null && this.paneActive && !this.shareSelectionActive && !this.deviceDisabled
        && !this.sending && !this.queueBusy && !this.sessionStreaming
        && !pendingInteractionsBlockRemoteComposer(this.pendingInteractions)
        && this.composerPaletteMode.length === 0,
      onAccept: (prompt: string): void => {
        this.applyComposerTextChange(this.input ? `${this.input}\n${prompt}` : prompt);
        this.expandComposerForEditing(true);
      },
    })
    if (this.paneActive && !this.archiveUndoInList) { TaskArchiveUndoNotice() }
  }

  @Builder
  taskDockComposer() {
    Column() {
      this.composerBar()
    }.width('100%').transition(uiRevealTransition())
  }

  @Builder
  taskFilePreview() {
    if (this.filePreviewOpen) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.overlay'))
          .onClick(() => this.closeFilePreview())
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.doc_text'))
              .fontSize(uiFontSize(18))
              .fontColor([$r('app.color.text_secondary')])
            Column({ space: 1 }) {
              Text(this.filePreviewTitle)
                .fontSize(uiFontSize(16))
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(this.filePreviewPath)
                .fontSize(uiFontSize(11))
                .fontColor($r('app.color.text_tertiary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Button() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(uiFontSize(14))
                .fontColor([$r('app.color.text_secondary')])
            }
            .type(ButtonType.Circle)
            .width(36)
            .height(36)
            .padding(0)
            .backgroundColor($r('app.color.bg_chip'))
            .onClick(() => this.closeFilePreview())
          }
          .width('100%')

          if (this.filePreviewStatus === 'loading') {
            Row({ space: 8 }) {
              LoadingProgress().width(16).height(16).color($r('app.color.text_tertiary'))
              Text('正在读取文件')
                .fontSize(uiFontSize(13))
                .fontColor($r('app.color.text_secondary'))
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.filePreviewStatus === 'ready') {
            if (this.filePreviewMediaUrl.length > 0) {
              Column() { FileMediaPlayer({ source: this.filePreviewMediaUrl }) }.width('100%').layoutWeight(1)
            } else if (this.filePreviewImageUrl.length > 0) {
              Image(this.filePreviewImageUrl)
                .width('100%')
                .layoutWeight(1)
                .objectFit(ImageFit.Contain)
                .onError(() => { this.filePreviewImageUrl = ''; })
            } else if (this.filePreviewPages !== null) {
              Column() {
                PagedTextDocument({ pages: this.filePreviewPages, onFailure: (): void => {
                  this.releaseFilePreviewPages();
                  this.filePreviewError = '文件暂时无法读取';
                  this.filePreviewStatus = 'error';
                } })
              }.width('100%').layoutWeight(1)
            } else {
              if (this.filePreviewTruncated) {
                Text($r('app.string.attachment_preview_truncated'))
                  .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
              }
              Scroll() {
              Text(this.filePreviewText)
                .fontSize(uiFontSize(13))
                .fontFamily('monospace')
                .lineHeight(uiLineHeight(20))
                .fontColor($r('app.color.code_text'))
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
                .padding(12)
            }
            .width('100%')
            .layoutWeight(1)
            .backgroundColor($r('app.color.bg_code'))
            .border({ width: 1, color: $r('app.color.border') })
            .borderRadius(UI_RADIUS_CONTROL)
            }
          } else {
            Column({ space: 6 }) {
              Text(this.filePreviewStatus === 'error'
                ? this.filePreviewError : '此文件可通过系统分享交给其他应用打开')
                .fontSize(uiFontSize(13))
                .lineHeight(uiLineHeight(20))
                .fontColor(this.filePreviewStatus === 'error'
                  ? $r('app.color.danger') : $r('app.color.text_secondary'))
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          }

          if (this.fileBrowserRelative(this.filePreviewPath) !== null) {
            UiSheetActionRow({ label: '在文件夹中显示', symbol: $r('sys.symbol.folder'), onAction: (): void => {
              const relative = this.fileBrowserRelative(this.filePreviewPath);
              if (relative === null) return;
              this.closeFilePreview();
              this.showProjectActions(workdirParent(relative));
            } })
          }
          if (this.fileShareError) {
            Text(this.fileShareError).fontSize(uiFontSize(13)).fontColor($r('app.color.danger')).width('100%')
          }
          Button(this.fileShareBusy ? '正在准备…' : this.filePreviewIsPdf() ? '用系统阅读器打开' : '分享给其他应用')
            .fontSize(uiFontSize(14))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.chat_cta_text'))
            .width('100%')
            .height(44)
            .enabled(!this.fileShareBusy)
            .backgroundColor($r('app.color.chat_cta'))
            .borderRadius(UI_RADIUS_CONTROL)
            .onClick(() => void this.sharePreviewFile())
        }
        .width('calc(100% - 24vp)')
        .height('82%')
        .constraintSize({ maxWidth: 760 })
        .padding(14)
        .backgroundColor($r('app.color.bg_card'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(UI_RADIUS_CONTAINER)
      }
      .width('100%')
      .height('100%')
      .position({ x: 0, y: 0 })
      .zIndex(100)
      .onTouch((event: TouchEvent): void => DrawerGesture.reserve(event))
      .transition(uiOverlayTransition())
    }

  }

  build() {
    Stack() {
      Stack() {
        this.taskPageBody()
      }
      .width('100%').height('100%')
      .accessibilityLevel(this.activePaneSheet().length > 0 ? 'no-hide-descendants' : 'auto')
      this.sessionPaneSheets()
      if (this.sharedManagementOpen) {
        HomeModulePanel({ request: this.sharedManagementRequest(),
          onClose: (): void => { this.sharedManagementOpen = false; },
          onOpenTask: (device: string, session: string): void => {
            this.sharedManagementOpen = false;
            if (device !== this.deviceId || session !== this.sessionId) this.leaveDetailPage();
          } })
      }
      if (!this.fullScreenInput) { this.composerImageViewer() }
      if (this.mermaidViewerSource.length > 0) {
        MessageDiagramViewer({ source: this.mermaidViewerSource, onClose: (): void => { this.mermaidViewerSource = ''; } })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.paneKeyboardInset })
  }

  private currentUsageRoute(): string {
    const session = this.session();
    return session === undefined ? '' : JSON.stringify([this.deviceId, session.id,
      this.effectiveModelId(session), this.effectiveProviderId(session),
      session.agentDeviceId, this.pendingAgentSwitchIntent?.agentDeviceId]);
  }

  private onAccountUsageMenuChanged(): void {
    if (!this.sessionActionOpen) {
      this.accountUsageGeneration++;
      if (this.accountUsageRefreshTimer >= 0) clearTimeout(this.accountUsageRefreshTimer);
      this.accountUsageRefreshTimer = -1;
      this.accountUsageLoading = false;
      if (!this.questionNavigatorOpen) this.resetQuestionIndex();
      return;
    }
    this.prepareQuestionIndex();
    if (!this.isTeammateConversation()) void this.loadAccountUsage();
  }

  private async loadAccountUsage(refreshIcon: boolean = true): Promise<void> {
    if (this.accountUsageRefreshTimer >= 0) clearTimeout(this.accountUsageRefreshTimer);
    this.accountUsageRefreshTimer = -1;
    const generation = ++this.accountUsageGeneration;
    this.accountUsageRoute = this.currentUsageRoute();
    const lifecycle = this.pageLifecycleGeneration;
    const session = this.session();
    this.accountUsage = new AccountUsageSummary();
    if (refreshIcon) this.menuTaskEstimate = '';
    this.accountUsageLoading = false;
    this.accountUsageIcon = '';
    const app = AppServices.instance;
    if (session === undefined || session.remoteHostId.trim()
      || app.isSharedTaskPeer(this.deviceId) || !app.appInForeground || this.runtimeRouteLocked()) {
      this.traceMenuTaskValue('skip_scope', this.deviceId, this.sessionId);
      hilog.debug(0, 'CindyAccountUsage', 'skip scope_unreadable');
      return;
    }
    const provider = this.effectiveProviderId(session).trim();
    const model = this.effectiveModelId(session);
    const plugin = isPluginEngineSession(session.agentKind, provider);
    const hostDevice = this.deviceId;
    const executionDevice = session.agentDeviceId || hostDevice;
    const remote = executionDevice !== hostDevice;
    const accountEpoch = app.auth.sessionEpoch;
    const relayGeneration = RelayRoute.instance.generation;
    const route = this.accountUsageRoute;
    const current = (): boolean => this.sessionActionOpen && app.appInForeground
      && generation === this.accountUsageGeneration && this.isCurrentPageLifecycle(lifecycle)
      && accountEpoch === app.auth.sessionEpoch && relayGeneration === RelayRoute.instance.generation
      && this.currentUsageRoute() === route && !this.runtimeRouteLocked();
    const invokeUsage = async (channel: string, args: Object[], target: string = executionDevice): Promise<Object | undefined> => {
      const options = new DlInvokeOptions();
      options.channel = channel;
      options.args = args;
      options.preSend = (): void => {
        if (!current()) throw new DlError('CANCELLED', 'Usage scope changed');
      };
      options.preSend();
      await app.openLink(target);
      options.preSend();
      return unwrapInvokeResult(await app.client.invoke(target, options));
    };
    // The conversation host supplies task value. A missing execution-account identity
    // can suppress quota reads but must not suppress an otherwise valid host estimate.
    this.traceMenuTaskValue('request', hostDevice, session.id);
    const estimateRead = this.readMenuTaskEstimate(hostDevice, session.id, current)
      .then((raw: Object | undefined): void => {
        if (TRACE_SESSION_VALUE) {
          const payload = recordOrEmpty(raw);
          const money = readObj(payload, 'totalValueMoney');
          hilog.info(0, 'CindySessionValue',
            'result device=%{public}s session=%{public}s current=%{public}d keys=%{public}s money=%{public}s/%{public}s/%{public}s/%{public}s usd=%{public}s',
            hostDevice, session.id, Number(current()), Object.keys(payload).join(','),
            String(money['amount']), readStr(money, 'currency'), readStr(money, 'kind'),
            String(money['approximate']), String(payload['totalValueUsd']));
        }
        if (!current()) {
          this.traceMenuTaskValue('stale_result', hostDevice, session.id);
          return;
        }
        this.menuTaskEstimate = this.formatMenuTaskEstimate(raw);
        this.traceMenuTaskValue(this.menuTaskEstimate ? 'applied' : 'empty_result', hostDevice, session.id);
      }).catch((error: Error): void => {
        if (TRACE_SESSION_VALUE) {
          const code = error instanceof DlError ? error.code : /^\[([A-Z0-9_]+)\]/.exec(error.message)?.[1] ?? 'UNKNOWN';
          hilog.info(0, 'CindySessionValue', 'error device=%{public}s session=%{public}s code=%{public}s current=%{public}d',
            hostDevice, session.id, code, Number(current()));
        }
        if (current()) this.menuTaskEstimate = '';
        this.traceMenuTaskValue('fallback', hostDevice, session.id);
      });
    hilog.debug(0, 'CindyAccountUsage', 'load_start remote=%{public}d plugin=%{public}d', Number(remote), Number(plugin));
    this.accountUsageLoading = true;
    try {
      if (remote && (!provider || executionDevice.startsWith('share:'))) {
        hilog.debug(0, 'CindyAccountUsage', 'skip remote_identity_unreadable');
        return;
      }
      if (plugin) {
        if (!pluginEngineKey(provider) || !current()) return;
        // Start with the account read. An unknown catalogue does not prove the engine
        // cannot report usage, and its icon is optional.
        const usage = await app.pluginEngines.readUsage(executionDevice, provider);
        if (!current()) return;
        if (usage === null) {
          hilog.debug(0, 'CindyAccountUsage', 'empty plugin');
          return;
        }
        const summary = new AccountUsageSummary();
        summary.source = 'plugin';
        summary.updatedAt = usage.updatedAt;
        for (const window of selectSessionAntigravityQuota(usage.windows, provider, model, this.currentModelLabel())) {
          const row = new AccountUsageWindow();
          row.label = window.label;
          row.remaining = window.remainingPercent;
          summary.windows.push(row);
          const percent = window.remainingPercent.toLocaleString() + '%';
          const reset = window.resetsAt > 0
            ? ' · ' + this.v12String('v131_usage_reset', this.sessionMenuResetTime(window.resetsAt)) : '';
          summary.lines.push(this.v12String('v131_usage_remaining', window.label, percent) + reset);
        }
        for (const balance of usage.balances) {
          summary.lines.push(balance.amount + ' ' + balance.currency);
        }
        let engine = app.pluginEngines.find(executionDevice, provider);
        if (engine === undefined && refreshIcon) {
          await app.pluginEngines.load(executionDevice);
          if (!current()) return;
          engine = app.pluginEngines.find(executionDevice, provider);
        }
        summary.providerLabel = engine?.name ?? '';
        this.accountUsageIcon = engine?.iconDataUrl ?? '';
        this.accountUsage = summary;
        hilog.debug(0, 'CindyAccountUsage', 'loaded plugin rows=%{public}d', summary.lines.length);
        return;
      }
      if (!remote && provider !== 'openai') await this.loadProviderModelOptions(this.currentAgentTab());
      if (!current()) return;
      const options = remote ? this.remoteModelOptions() : this.providerModelOptions;
      const option = options.find((row: ComposerModelOption) =>
        row.id === model && (provider ? row.providerId === provider : row.selectedRoute));
      const actualProvider = provider || option?.providerId || '';
      const openAi = actualProvider === 'openai' || option?.openAiSubscription === true;
      const claude = session.agentKind === 'claude-code' || session.agentKind === 'cc';
      let claudeRoute = '';
      if (claude && !provider && !model.startsWith('chatgpt/') && !model.startsWith('xai/')) {
        const routeKey = JSON.stringify([accountEpoch, relayGeneration, route]);
        if (this.observedClaudeRouteKey !== routeKey) {
          try {
            const observed = await invokeUsage('maker:claude-session-route:get', [session.id]);
            if (!current()) return;
            this.observedClaudeRoute = observed === 'subscription' ? 'subscription' : observed === 'gateway' ? 'gateway' : '';
          } catch (error) {
            if (!String(error).includes('CHANNEL_NOT_ALLOWED')) throw (error instanceof Error ? error : new Error(String(error)));
            if (!current()) return;
            this.observedClaudeRoute = '';
          }
          if (this.observedClaudeRoute.length > 0 || refreshIcon) this.observedClaudeRouteKey = routeKey;
        }
        claudeRoute = this.observedClaudeRouteKey === routeKey ? this.observedClaudeRoute : '';
      }
      if (provider === 'anthropic' || claudeRoute === 'subscription') {
        const rawClaude = await invokeUsage('maker:usage:claude-subscription', []);
        if (!current()) return;
        this.accountUsage = this.projectClaudeMenuUsage(rawClaude);
        return;
      }
      const gateway = actualProvider === 'xd' || claudeRoute === 'gateway'
        || (!actualProvider && session.agentKind === 'codex' && model.startsWith('codex/'));
      const nativeCodex = session.agentKind === 'codex' && (!actualProvider || openAi)
        && !model.startsWith('codex/') && !model.startsWith('chatgpt/') && !model.startsWith('xai/');
      let raw: Object | undefined;
      if (gateway) {
        raw = await invokeUsage('maker:usage:account', ['claude-code']);
      } else if (nativeCodex) {
        try {
          raw = await invokeUsage('maker:usage:codex-rate-limits', actualProvider && actualProvider !== 'openai' ? [actualProvider] : []);
        } catch (e) {
          if ((actualProvider && actualProvider !== 'openai') || /PRECONDITION_FAILED|CANCELLED/.test(String(e))) {
            throw (e instanceof Error ? e : new Error(String(e)));
          }
          hilog.debug(0, 'CindyAccountUsage', 'legacy_codex_read');
          raw = await invokeUsage('maker:usage:account', ['codex']);
        }
      } else if (openAi && session.agentKind !== 'codex' && model.startsWith('chatgpt/')) {
        raw = await invokeUsage('maker:usage:account', actualProvider && actualProvider !== 'openai' ? ['codex', actualProvider] : ['codex']);
      } else {
        hilog.debug(0, 'CindyAccountUsage', 'skip unsupported_route');
        return;
      }
      if (!current()) return;
      const payload = recordOrEmpty(raw);
      if (!gateway && actualProvider && actualProvider !== 'openai' && readStr(payload, 'providerId') !== actualProvider) {
        hilog.debug(0, 'CindyAccountUsage', 'skip response_identity_mismatch');
        return;
      }
      if (!gateway && !nativeCodex) raw = payload['webSnapshot'] ?? (payload['source'] === 'openai-web' ? raw : undefined);
      this.accountUsage = projectAccountUsage(raw, gateway ? 'gateway' : 'chatgpt', model, Date.now(),
        (key: string, args: string[]): string => key === 'v131_usage_minutes'
          ? this.sessionMenuQuotaDuration(Number(args[0])) : this.v12String(key, ...args),
        (resetAt: number): string => this.sessionMenuResetTime(resetAt));
      this.accountUsage.providerLabel = option?.providerName || actualProvider;
      hilog.debug(0, 'CindyAccountUsage', 'loaded account rows=%{public}d', this.accountUsage.lines.length);
    } catch (e) {
      if (current()) {
        this.accountUsage = new AccountUsageSummary();
        hilog.debug(0, 'CindyAccountUsage', 'read_failed identity=%{public}d', Number(/PRECONDITION_FAILED/.test(String(e))));
      }
    } finally {
      await estimateRead;
      if (generation === this.accountUsageGeneration) this.accountUsageLoading = false;
      if (current()) {
        this.accountUsageRefreshTimer = setTimeout(() => {
          this.accountUsageRefreshTimer = -1;
          if (current()) void this.loadAccountUsage(false);
        }, 60000);
      }
    }
  }

  private async readMenuTaskEstimate(target: string, sessionId: string, current: () => boolean): Promise<Object | undefined> {
    const app = AppServices.instance;
    const startedAt = Date.now();
    let stage = 'link';
    let timer = -1;
    let expired = false;
    const log = (event: string): void => {
      if (!TRACE_SESSION_VALUE) return;
      hilog.info(0, 'CindySessionValue',
        '%{public}s device=%{public}s session=%{public}s phase=%{public}s elapsed_ms=%{public}d',
        event, target, sessionId, stage, Date.now() - startedAt);
    };
    const checkCurrent = (): void => {
      if (expired || Date.now() - startedAt >= SESSION_VALUE_TIMEOUT_MS) {
        throw new DlError('SESSION_VALUE_TIMEOUT', 'Session value deadline elapsed');
      }
      if (!current()) {
        log('stale');
        throw new DlError('CANCELLED', 'Session value scope changed');
      }
    };
    const work = async (): Promise<Object | undefined> => {
      checkCurrent();
      log('link_start');
      await app.openLink(target);
      log('link_done');
      checkCurrent();
      stage = 'invoke';
      const opts = new DlInvokeOptions();
      opts.channel = 'local-db:messages:estimatedSessionValue';
      opts.args = [sessionId];
      opts.timeoutMs = Math.max(1, SESSION_VALUE_TIMEOUT_MS - (Date.now() - startedAt));
      opts.preSend = (): void => {
        stage = 'pre_send';
        checkCurrent();
        log('pre_send_ok');
        stage = 'awaiting_reply';
      };
      if (TRACE_SESSION_VALUE) {
        opts.traceRequest = (phase: string, requestId: string): void => {
          stage = phase;
          hilog.info(0, 'CindySessionValue',
            'transport phase=%{public}s request_id=%{public}s elapsed_ms=%{public}d',
            phase, requestId, Date.now() - startedAt);
        };
      }
      log('invoke_start');
      const envelope = await app.client.invoke(target, opts);
      log(expired ? 'late_envelope' : 'envelope');
      checkCurrent();
      return unwrapInvokeResult(envelope);
    };
    const deadline = new Promise<Object | undefined>((_resolve, reject) => {
      timer = setTimeout(() => {
        expired = true;
        log('timeout');
        reject(new DlError('SESSION_VALUE_TIMEOUT', 'Session value deadline elapsed'));
      }, SESSION_VALUE_TIMEOUT_MS);
    });
    try {
      return await Promise.race([work(), deadline]);
    } catch (e) {
      log('settled_error');
      throw (e instanceof Error ? e : new Error(String(e)));
    } finally {
      if (timer >= 0) clearTimeout(timer);
    }
  }

  private formatMenuTaskEstimate(raw: Object | undefined): string {
    const payload = recordOrEmpty(raw);
    const money = readObj(payload, 'totalValueMoney');
    const currency = readStr(money, 'currency');
    const kind = readStr(money, 'kind');
    const amount = readNum(money, 'amount', NaN);
    if ((currency === 'USD' || currency === 'CNY') && (kind === 'actual-cost' || kind === 'value-estimate')
      && typeof money['approximate'] === 'boolean' && Number.isFinite(amount) && amount >= 0) {
      return (money['approximate'] === true ? '≈ ' : '') + (currency === 'CNY' ? '¥' : '$') + amount.toFixed(2);
    }
    const usd = readNum(payload, 'totalValueUsd', NaN);
    return Number.isFinite(usd) && usd >= 0 ? '≈ $' + usd.toFixed(2) : '';
  }

  private sessionMenuQuotaDuration(minutes: number): string {
    if (minutes >= 1440 && minutes % 1440 === 0) return this.v12String('task_detail_quota_days', String(minutes / 1440));
    if (minutes >= 60 && minutes % 60 === 0) return this.v12String('task_detail_quota_hours', String(minutes / 60));
    return this.v12String('v131_usage_minutes', String(minutes));
  }

  private sessionMenuResetTime(time: number): string {
    const locale = i18n.System.getSystemLocale();
    const date = new Date(time);
    const calendar = new Intl.DateTimeFormat(locale, { month: 'numeric', day: 'numeric' }).format(date);
    const clock = new Intl.DateTimeFormat(locale, {
      hour: 'numeric', minute: '2-digit', hour12: !i18n.System.is24HourClock(),
    }).format(date);
    return calendar + ' ' + clock;
  }

  private projectClaudeMenuUsage(raw: Object | undefined): AccountUsageSummary {
    const snapshot = recordOrEmpty(raw);
    const summary = new AccountUsageSummary();
    summary.source = 'claude';
    summary.providerLabel = 'Anthropic';
    summary.plan = readStr(snapshot, 'planDisplayName').trim();
    summary.updatedAt = readNum(snapshot, 'updatedAt', 0);
    let firstReset = 0;
    for (const key of ['fiveHour', 'sevenDay']) {
      const window = readObj(snapshot, key);
      const used = readNum(window, 'utilization', NaN);
      const reset = readNum(window, 'resetsAt', 0);
      if (!Number.isFinite(used) || (reset > 0 && reset * 1000 <= Date.now())) continue;
      const percent = Math.round(Math.max(0, Math.min(100, 100 - used))) + '%';
      const duration = this.sessionMenuQuotaDuration(key === 'fiveHour' ? 300 : 10080);
      const row = new AccountUsageWindow();
      row.label = duration;
      row.remaining = Math.max(0, Math.min(100, 100 - used));
      summary.windows.push(row);
      summary.lines.push(this.v12String('v131_usage_remaining', duration, percent));
      if (reset > 0 && (firstReset === 0 || reset < firstReset)) firstReset = reset;
    }
    if (firstReset > 0) {
      summary.lines.push(this.v12String('v131_usage_reset', this.sessionMenuResetTime(firstReset * 1000)));
    }
    return summary;
  }

  @Builder
  accountUsageSection() {
    Column({ space: 6 }) {
      Text(this.v12String('v131_account_usage')).fontSize(uiFontSize(12))
        .fontColor($r('app.color.text_tertiary'))
      if (this.accountUsageLoading) {
        Text(this.v12String('v131_usage_loading')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
      } else if (this.accountUsageRoute === this.currentUsageRoute() && this.accountUsage.lines.length > 0) {
        if (this.accountUsage.source === 'plugin') {
          Row({ space: 6 }) {
            PluginEngineMark({ iconDataUrl: this.accountUsageIcon, markSize: 16 })
            if (this.accountUsage.providerLabel.length > 0) {
              Text(this.accountUsage.providerLabel).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
            }
          }
        } else if (this.accountUsage.providerLabel.length > 0) {
          Text(this.accountUsage.providerLabel).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
        }
        ForEach(this.accountUsage.lines, (line: string, index: number) => {
          Text(line).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
            .width('100%')
        }, (line: string, index: number) => `${index}:${line}`)
        if (this.accountUsage.updatedAt > 0) {
          Text(this.v12String('v131_usage_updated') + ' · ' + new Date(this.accountUsage.updatedAt).toLocaleString())
            .fontSize(uiFontSize(11)).fontColor($r('app.color.text_tertiary'))
        }
      } else {
        Text(this.v12String('v131_usage_unavailable')).fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
      }
    }
    .alignItems(HorizontalAlign.Start).width('100%').padding(10)
    .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTROL)
  }

  @Builder
  teammateSettingsBody(scroll: PaneSheetScrollConnection) {
    TeammateSettingsPanel({ sheetScroll: scroll, deviceId: this.deviceId, sessionId: this.sessionId, deviceDisabled: this.deviceDisabled,
        homeBot: this.isCloudHome ? this.cloudHomeBot : '',
        onHomeArrived: (row: TeammateRosterEntry) => this.openCompanionResourceAfterSettings(row.deviceId, row.session.id),
        wallKey: this.taskWallKey,
        closeSignal: this.teammateSettingsCloseSignal, backSignal: this.teammateSettingsBackSignal,
        onDeleted: () => this.leaveDeletedCompanionAfterSettings(), onClose: () => { this.closeSessionActions(); },
        onOpenSearch: () => this.openCompanionMessageSearch(),
        onOpenTask: (device: string, session: string) => this.openCompanionResourceAfterSettings(device, session),
        onOpenFile: (device: string, session: string, path: string) => this.openCompanionResourceAfterSettings(device, session, path) })
  }

  private resetProvider(): string {
    const session = this.session();
    if (!session || AppServices.instance.isSharedTaskPeer(this.deviceId)) return '';
    const provider = this.effectiveProviderId(session).trim();
    const model = this.effectiveModelId(session);
    const option = this.providerModelOptions.find((row: ComposerModelOption): boolean =>
      row.id === model && (provider ? row.providerId === provider : row.selectedRoute));
    const id = provider || option?.providerId || 'openai';
    if (option?.subscriptionPool) return '';
    return canControlCodexReset(session.agentKind, model, id, session.remoteHostId,
      !!session.agentDeviceId && session.agentDeviceId !== this.deviceId, option?.openAiSubscription === true) ? id : '';
  }

  private canManageTaskDirs(): boolean {
    const session = this.session();
    return !!session && ['cc', 'claude-code', 'acp'].includes(session.agentKind) && session.workspaceKind === 'project'
      && !!session.workingDir && session.orcaRole !== 'worker' && !AppServices.instance.isSharedTaskPeer(this.deviceId);
  }

  private readonly usageSheetScroller: Scroller = new Scroller();

  private showUsageDetails(message?: RemoteMessage, section: string = ''): void {
    this.taskDetailSection = section;
    this.usageScope = this.presentationScope();
    this.costMessage = message;
    this.usageDetailsOpen = true;
  }

  @Builder
  usageDetailsView(scroll: PaneSheetScrollConnection) {
    if (this.taskDetailSection === 'v160_pr_links') {
      Scroll(this.usageSheetScroller) {
        SessionPrLinks({ deviceId: this.deviceId, sessionId: this.sessionId, readOnly: this.session()?.source === 'review' })
          .onSizeChange(() => scroll.measure())
      }.width('100%').height('100%').align(Alignment.Top)
          .attributeModifier(paneSheetScroll(scroll, this.usageSheetScroller))
    } else if (this.taskDetailSection === 'v160_task_dirs') {
      SessionExtraDirs({ sheetScroll: scroll, device: this.deviceId, session: this.session() ?? new RemoteSession() })
    } else if (this.taskDetailSection === 'v160_task_codex_reset') {
      if (this.resetProvider()) {
        Scroll(this.usageSheetScroller) {
          CodexResetPanel({ deviceId: this.deviceId, sessionId: this.sessionId, providerId: this.resetProvider(),
            onLimits: (raw: Record<string, Object>): void => {
              const session = this.session();
              if (session && this.isCurrentPresentationScope(this.usageScope)) {
                this.accountUsage = projectAccountUsage(raw, 'chatgpt', this.effectiveModelId(session),
                  Date.now(), (key: string, args: string[]): string => key === 'v131_usage_minutes'
                    ? this.sessionMenuQuotaDuration(Number(args[0])) : this.v12String(key, ...args),
                  (resetAt: number): string => this.sessionMenuResetTime(resetAt));
              }
            } }).onSizeChange(() => scroll.measure())
        }.width('100%').height('100%').align(Alignment.Top)
          .attributeModifier(paneSheetScroll(scroll, this.usageSheetScroller)).padding(16)
      }
    } else {
      TaskUsageDetails({
        sheetScroll: scroll,
        device: this.deviceId,
        session: this.session() ?? new RemoteSession(),
        cost: this.costMessage !== undefined,
        clientId: this.costMessage?.clientId ?? '',
        current: (): boolean => this.usageDetailsOpen && this.isCurrentPresentationScope(this.usageScope),
        onRefresh: (): void => { void this.loadAccountUsage(); },
      })
    }
  }

  @Builder
  ordinarySessionActionMenu() {
    Menu() {
      MenuItemGroup({ header: this.sessionMenuHeader() }) {
        if (!AppServices.instance.isSharedTaskPeer(this.deviceId)) {
          if (this.teamAvailable()) {
            this.sessionMenuItem(this.taskCopy('v160_task_members'), $r('sys.symbol.person_badge_plus'), false, () => {
              this.closeSessionActions();
              this.openTeam();
            })
          }
          this.sessionMenuItem($r('app.string.v160_pr_links'), $r('sys.symbol.link'), false, () => {
            this.closeSessionActions();
            this.showUsageDetails(undefined, 'v160_pr_links');
          })
          if (this.tagShortcuts.length) {
            MenuItem() {
              TaskTagShortcuts({ shortcuts: this.tagShortcuts, selected: this.detailTaskTags, online: this.tagsOnline(),
                deviceId: this.deviceId, sessionId: this.sessionId, dismiss: () => this.closeSessionActions(),
                current: (): boolean => this.detailMounted && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch })
                .margin({ left: 39 })
            }
          }
        }
        if (this.resetProvider()) {
          this.sessionMenuItem(this.taskCopy('v160_task_codex_reset'), $r('sys.symbol.info_circle'), false, () => {
            this.closeSessionActions();
            this.showUsageDetails(undefined, 'v160_task_codex_reset');
          })
        }
        if (this.canManageTaskDirs()) {
          this.sessionMenuItem(this.taskCopy('v160_task_dirs'), $r('sys.symbol.folder'), false, () => {
            this.closeSessionActions();
            this.showUsageDetails(undefined, 'v160_task_dirs');
          })
        }
        if (this.session()?.source !== 'bot') {
          this.sessionMenuItem(this.taskCopy('v160_task_context'), $r('sys.symbol.info_circle'), false, () => {
          this.closeSessionActions();
            this.showUsageDetails();
          })
        }
        if (this.questionNavigatorAvailable()) {
          this.sessionMenuItem(this.v12String(this.hasMoreIndexedQuestions() ? 'v166_question_menu_more' : 'v143_ui_question_menu',
            this.indexedQuestionEntries().length), $r('sys.symbol.list_bullet'),
            false, () => this.openQuestionNavigator())
        }
        if (this.session()?.orcaRole !== 'worker') {
          this.sessionMenuItem($r('app.string.v138_search'), $r('sys.symbol.magnifyingglass'), false, () => {
            this.closeSessionActions();
            this.openSearch();
          })
        }
        this.sessionMenuItem($r('app.string.v12_interaction_rename_label'), $r('sys.symbol.square_and_pencil'), false,
          () => { this.sessionActionOpen = false; this.sessionRenameMode = true; })
        if (!this.collabEmbedded && (this.workerEntry()?.eligible ?? false)) {
          this.sessionMenuItem(this.v12String(this.workerEntry()?.isLead ? 'v143_ui_worker_create_title' : 'v143_ui_worker_enable_title'),
            $r('sys.symbol.person_badge_plus'), false, () => this.openWorkerCreate())
        }
        MenuItem({ content: $r('app.string.v12_share'),
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share')),
          builder: (): void => this.sessionShareSubmenu() })
        MenuItem({ content: $r('app.string.v138_task_actions'),
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.ellipsis_circle')),
          builder: (): void => this.sessionManageSubmenu() })
      }
    }
    .constraintSize({ minWidth: 200, maxWidth: 280 })
    .subMenuExpandingMode(SubMenuExpandingMode.EMBEDDED_EXPAND)
    .id(uiOverlayBuildId('session-menu'))
  }

  @Builder
  sessionShareSubmenu() {
    Menu() {
      this.sessionMenuItem(this.v12String('v139_home_shared'), $r('sys.symbol.person_2'), false,
        () => { this.closeSessionActions(); this.sharedManagementOpen = true; })
      this.sessionMenuItem($r('app.string.task_detail_copy_link'), $r('sys.symbol.link'), false, () => {
        this.copyPlainText(buildMobileSessionDeepLink(this.sessionId, { deviceId: this.linkSourceDevice() }), this.v12String('task_detail_copied'));
      })
      if (this.currentReadingItems().length > 0) {
        this.sessionMenuItem(this.v12String('v12_select_messages_share'), $r('sys.symbol.checkmark_circle'), false, () => {
          this.closeSessionActions();
          this.enterShareSelection();
        })
        this.sessionMenuItem(this.v12String('v12_share_as_image'), $r('sys.symbol.share'), false, () => {
          this.closeSessionActions();
          void this.shareConversationAsImage();
        })
      }
    }
    .constraintSize({ minWidth: 200, maxWidth: 280 })
  }

  @Builder
  sessionManageSubmenu() {
    Menu() {
      MenuItemGroup() {
        this.sessionMenuItem((this.session()?.pinnedAt ?? '').length > 0 ? $r('app.string.task_detail_unpin') : $r('app.string.task_detail_pin'),
          $r('sys.symbol.pin'), false, () => this.toggleSessionPinned())
        if (this.sessionAllowsProjectMove()) {
          this.sessionMenuItem($r('app.string.task_detail_move'), $r('sys.symbol.folder'), false, () => {
            this.sessionActionOpen = false;
            void this.openSessionProjectMove();
          })
        }
        if ((this.session()?.agentKind ?? '') === 'pi') {
          this.sessionMenuItem($r('app.string.task_detail_tree'), $r('sys.symbol.split'), false, () => this.openSessionTree())
        }
      }
      if (this.session()?.source !== 'side-chat' || this.session()?.sideChatPromoted) {
      MenuItemGroup() {
        this.sessionMenuItem(this.session()?.status === 'archived' ? $r('app.string.task_detail_restore') : $r('app.string.task_detail_archive'),
          $r('sys.symbol.archivebox'), this.session()?.status !== 'archived', () => this.archiveOrRestoreSession())
        this.sessionMenuItem($r('app.string.task_detail_delete'), $r('sys.symbol.trash'), true, () => this.confirmDeleteSession())
      }
      }
    }
    .constraintSize({ minWidth: 200, maxWidth: 280 })
  }

  @Builder
  sessionMenuHeader() {
    Column({ space: 5 }) {
      Row({ space: 5 }) {
        if (this.accountUsageIcon.length > 0) {
          PluginEngineMark({ iconDataUrl: this.accountUsageIcon, markSize: 16 })
        } else if (builtinEngineMark(this.session()?.agentKind ?? '') !== '') {
          Image(builtinEngineMark(this.session()?.agentKind ?? '')).width(16).height(16)
        }
        Text(this.sessionMenuModelName()).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      }
      .width('100%')
      if (this.sessionMenuProviderText().length > 0) {
        Text(this.sessionMenuProviderText()).width('100%').fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.accountUsageRoute === this.currentUsageRoute()) {
        ForEach(this.accountUsage.windows.slice(0, 2), (entry: AccountUsageWindow) => {
          Row({ space: 6 }) {
            Text(entry.label).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.v12String('task_detail_quota_remaining', Math.round(entry.remaining) + '%'))
              .fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
              .fontColor(entry.remaining < 35 ? $r('app.color.warn') : $r('app.color.text_primary'))
          }.width('100%')
        }, (entry: AccountUsageWindow, index: number) => JSON.stringify([index, entry.label, entry.remaining]))
      }
      if (this.sessionMenuTaskValue().length > 0 || this.sessionMenuContextPercent().length > 0) {
        Divider().strokeWidth(0.5).color($r('sys.color.comp_divider'))
        Row({ space: 8 }) {
          if (this.sessionMenuTaskValue().length > 0) {
            Column({ space: 2 }) {
              Text(this.menuTaskEstimate.length > 0 ? $r('app.string.task_detail_task_value') : $r('app.string.task_detail_task_usage'))
                .fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
              Text(this.sessionMenuTaskValue()).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }
          if (this.sessionMenuContextPercent().length > 0) {
            Column({ space: 2 }) {
              Text($r('app.string.task_detail_context')).width('100%').fontSize(UI_FONT_CAPTION)
                .fontColor($r('app.color.text_secondary'))
              Text(this.sessionMenuContextPercent()).fontSize(UI_FONT_SECONDARY).fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }
        }.width('100%').alignItems(VerticalAlign.Top)
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 248 })
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(this.paneSurface)
    .borderRadius(UI_RADIUS_CONTROL)
    // Match the horizontal inset ArkUI adds to the MenuItemGroup header.
    .margin({ top: $r('sys.float.menu_item_hor_interval') })
  }

  private sessionMenuModelName(): string {
    const model = this.currentModelLabel() || modelAgentLabel(this.session()?.agentKind ?? '');
    const id = model.replace(/\[1m\]$/i, '').replace(/-\d{8}$/, '').replace(/^(?:us\.)?anthropic\./i, '');
    const match = /^claude-([a-z]+)-(\d+)(?:-(\d+))?$/i.exec(id);
    if (match === null) return model;
    const family = match[1];
    return family[0].toUpperCase() + family.slice(1).toLowerCase() + ' ' + match[2]
      + (match[3] ? '.' + match[3] : '');
  }

  private sessionMenuProviderText(): string {
    if (this.accountUsageRoute !== this.currentUsageRoute()) return '';
    return [this.accountUsage.providerLabel, this.accountUsage.plan].filter((part: string): boolean => part.length > 0).join(' · ');
  }

  private sessionMenuLoadedTokens(): number {
    const messages = AppServices.instance.messages.getMessages(this.sessionId, this.deviceId);
    const totals = new Map<string, number>();
    for (const message of messages) {
      if (message.role !== 'assistant' || message.failedSamplingAttempt || message.isStreaming) continue;
      const count = readNum(readObj(message.agentMeta, 'turnUsageDetails'), 'totalTokens', 0);
      const key = message.clientId || message.id;
      if (key && count > 0 && Number.isFinite(count)) totals.set(key, Math.max(totals.get(key) ?? 0, count));
    }
    let total = 0;
    totals.forEach((count: number): void => { total += count; });
    return total;
  }

  private traceMenuTaskValue(event: string, target: string, sessionId: string): void {
    if (!TRACE_SESSION_VALUE) return;
    const currentTask = this.deviceId === target && this.sessionId === sessionId;
    const sessionTokens = currentTask ? this.session()?.totalTokenUsage ?? 0 : 0;
    const historyTokens = currentTask && sessionTokens <= 0 ? this.sessionMenuLoadedTokens() : 0;
    const source = sessionTokens > 0 ? 'session.totalTokenUsage'
      : historyTokens > 0 ? 'cached assistant.turnUsageDetails.totalTokens' : 'none';
    hilog.info(0, 'CindySessionValue',
      '%{public}s device=%{public}s session=%{public}s token_source=%{public}s tokens=%{public}d',
      event, target, sessionId, source, sessionTokens > 0 ? sessionTokens : historyTokens);
  }

  private sessionMenuTaskValue(): string {
    if (this.menuTaskEstimate.length > 0 && this.accountUsageRoute === this.currentUsageRoute()) return this.menuTaskEstimate;
    const count = this.session()?.totalTokenUsage ?? 0;
    if (count > 0) return this.compactMetric(count).toUpperCase() + ' tok';
    const loaded = this.sessionMenuLoadedTokens();
    return loaded > 0 ? '≥ ' + this.compactMetric(loaded).toUpperCase() + ' tok' : '';
  }

  private sessionMenuContextPercent(): string {
    const session = this.session();
    if (session === undefined || session.contextWindow <= 0 || session.contextTokens <= 0) return '';
    return Math.min(100, Math.round(session.contextTokens * 100 / session.contextWindow)) + '%';
  }

  @Builder
  sessionMenuItem(label: ResourceStr, symbol: Resource, danger: boolean, action: () => void) {
    MenuItem({ content: label, symbolStartIcon: this.sessionMenuSymbol(symbol, danger) })
      .contentFontColor(danger ? $r('app.color.danger') : $r('app.color.text_primary'))
      .enabled(!this.sessionActionBusy && !this.isCreationBlockingRemoteOps())
      .onClick(action)
  }

  private sessionMenuSymbol(symbol: Resource, danger: boolean): SymbolGlyphModifier {
    const modifier = new SymbolGlyphModifier(symbol);
    modifier.fontColor([danger ? $r('app.color.danger') : $r('app.color.text_secondary')]);
    return modifier;
  }

  private canSaveSessionRename(): boolean {
    const title = this.sessionRenameDraft.trim();
    return !this.sessionActionBusy && title.length > 0 && title !== this.sessionTitle().trim();
  }

  @Builder
  sessionRenameSheet() {
    UiSingleLineInput({ label: $r('app.string.task_detail_name'), value: this.sessionRenameDraft,
      fieldEnabled: !this.sessionActionBusy, canSave: this.canSaveSessionRename(),
      generating: this.sessionTitleGenerating, onChange: (value: string): void => { this.sessionRenameDraft = value; },
      onCancel: (): void => { this.sessionRenameMode = false; }, onSave: (): void => { void this.saveSessionRename(); },
      onGenerate: (): void => { void this.generateSessionRename(); } })
  }

  @State private projectPathFocused: boolean = false;
  private readonly projectPathInputId: string = paneSheetNodeId();

  @Builder
  sessionProjectSheet() {
    Column({ space: 8 }) {
      Text('选择电脑上的项目，或输入目标目录。运行中的任务不能迁移。')
        .fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%')
      if (this.sessionActionProjectLoading) {
        Text('正在读取项目…').fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
      }
      if (this.sessionActionProjectError.length > 0) {
        Text(this.sessionActionProjectError).fontSize(uiFontSize(13)).fontColor($r('app.color.danger'))
      }
      if (this.sessionActionProjectSupported) {
        ModelProviderGroupHeading({ title: this.v12String('task_detail_move') })
        GlassCard() {
          this.sessionActionOption('移出项目，作为普通任务', $r('sys.symbol.folder'), false,
            () => void this.moveSessionProject(null))
          ForEach(this.sessionActionProjects, (path: string) => {
            GlassListDivider()
            this.sessionActionOption(path, $r('sys.symbol.folder'), false,
              () => void this.moveSessionProject(path))
          }, (path: string) => path)
        }
      }
      TextInput({ text: this.sessionActionProjectPath, placeholder: '其他项目目录' })
        .width('100%').id(this.projectPathInputId).onFocus(() => { this.projectPathFocused = true; })
        .onBlur(() => { this.projectPathFocused = false; })
        .onChange((value: string) => this.sessionActionProjectPath = value)
        .fontSize(uiFontSize(14)).fontColor($r('app.color.text_primary'))
        .attributeModifier(new LocalControl(glassTint(SHEET_GLASS_LEVEL, this.systemBarColorMode))).padding(10)

    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 16 })
  }

  @Builder
  private sessionProjectFooter() {
    Column() {
      UiActionButton({ label: this.sessionActionBusy ? '迁移中…' : '移到此目录', kind: UiActionKind.Primary,
        actionEnabled: this.sessionActionProjectSupported && !this.sessionActionBusy && !this.sessionActionProjectLoading
          && this.sessionActionProjectPath.trim().length > 0,
        onAction: (): void => { void this.moveSessionProject(this.sessionActionProjectPath.trim()); } })
    }.width('100%').padding({ left: 16, right: 16, bottom: 16 })
  }

  @State private sideChatBusy: boolean = false;
  @State private sideChatPending: boolean = false;
  private sideChatSupportsChildId: boolean = false;
  private sideChatLoadGeneration: number = 0;
  private sideChatClosed: boolean = false;

  private async loadSideChats(cacheOnly: boolean = false): Promise<void> {
    const parent = this.session();
    if (!this.onSideList || !parent || !canUseSideChats(parent, this.deviceId)
      || (parent.source === 'side-chat' && !parent.sideChatPromoted)) return;
    const cached = (): RemoteSession[] => AppServices.instance.tasks.getSessions(this.deviceId).filter((row: RemoteSession): boolean =>
      row.source === 'side-chat' && row.parentSessionId === parent.id && row.status === 'active');
    const initial = cached();
    if (initial.length > 0 && !this.sideChatIds.length) this.onSideList(initial, this.sideChatSupportsChildId);
    if (cacheOnly) return;
    const previous = new Set<string>(this.sideChatIds);
    const scope = this.presentationScope(), generation = ++this.sideChatLoadGeneration;
    const current = (): boolean => this.isCurrentPresentationScope(scope) && generation === this.sideChatLoadGeneration;
    const service = AppServices.instance.sideChats;
    try {
      const rows = await service.list(parent, scope.deviceId);
      if (!current()) return;
      const added = this.sideChatIds.filter((id: string): boolean => !previous.has(id)
        && !initial.some((row: RemoteSession): boolean => row.id === id));
      for (const id of added) {
        const child = AppServices.instance.tasks.findSessionById(id, scope.deviceId);
        if (child) rows.push(child);
      }
      this.onSideList(rows.filter((row: RemoteSession): boolean => !previous.has(row.id) || this.sideChatIds.includes(row.id)),
        this.sideChatSupportsChildId);
    } catch (error) {
      if (!current()) return;
      try {
        await service.pending(parent, scope.deviceId);
        if (current()) this.onSideList(cached(), this.sideChatSupportsChildId);
      } catch (pendingError) {
        if (current()) uiToast(this.getUIContext(), this.v12String('v142_side_load_failed'));
      }
    }
  }

  async createSideChat(quoteText: string = ''): Promise<void> {
    const app = AppServices.instance;
    const parent = this.sideParentId ? app.tasks.findSessionById(this.sideParentId, this.deviceId) : this.session();
    if (this.sideChatBusy || !parent || parent.status !== 'active' || !canUseSideChats(parent, this.deviceId)) return;
    const scope = this.presentationScope();
    this.sideChatBusy = true;
    try {
      const child = await app.sideChats.create(parent, scope.deviceId,
        this.sideParentId ? this.sideParentSupportsChildId : this.sideChatSupportsChildId);
      if (!this.isCurrentPresentationScope(scope)) return;
      if (quoteText) {
        const draft = emptyComposerDocument();
        draft.nodes.push(quoteNode(truncateSideChatQuote(quoteText)));
        app.composerDrafts.save(child.id, draft, scope.deviceId);
      }
      this.collapseComposerSurface();
      this.onShowSide?.(child.id, this.sideParentId ? this.sideParentSupportsChildId : this.sideChatSupportsChildId);
    } catch (error) {
      if (this.isCurrentPresentationScope(scope)) uiToast(this.getUIContext(), this.v12String(sideChatErrorKey(error)));
    } finally { if (this.isCurrentPresentationScope(scope)) this.sideChatBusy = false; }
  }

  private async retrySideChat(): Promise<void> {
    const row = this.session();
    if (!row || this.sideChatBusy) return;
    await AppServices.instance.sideChats.retry(row, this.deviceId);
  }

  private async closeSideChatRow(row: RemoteSession): Promise<void> {
    if (this.sideChatBusy) return;
    const app = AppServices.instance, scope = this.presentationScope();
    this.sideChatBusy = true;
    const options = new SideChatCloseOptions(); options.row = row; options.parentId = row.parentSessionId;
    options.current = (): boolean => this.isCurrentPresentationScope(scope);
    options.readLocal = (id: string): RemoteSession | undefined => app.tasks.findSessionById(id, scope.deviceId);
    options.invoke = (channel: string, args: Object[]) => this.invokeForkRpc(scope, channel, args);
    options.getSession = async (id: string): Promise<RemoteSession> => parseSession(recordOrEmpty(
      await options.invoke('local-db:sessions:get', [id])));
    options.confirm = (kind: string): Promise<boolean> => uiConfirm(this.getUIContext(), uiConfirmCopy(
      this.v12String(kind.startsWith('promoted') ? 'v142_side_archive_title' : 'v142_side_close'),
      this.v12String(kind === 'promoted-running' ? 'v142_side_archive_workers' : kind === 'promoted'
        ? 'v142_side_archive_body' : kind === 'pending' ? 'v142_side_discard_body' : 'v142_side_close_body'),
      this.v12String(kind.startsWith('promoted') ? 'task_detail_archive' : 'v142_side_close'), '取消', true));
    options.discard = async (child: RemoteSession): Promise<void> => {
      if (child.id === this.sessionId) this.sideChatClosed = true;
      await app.sideChats.discard(child, scope.deviceId);
    };
    options.finish = async (status: string): Promise<void> => {
      await app.sideChats.forget(scope.deviceId, row.parentSessionId, row.id);
      if (!options.current()) return;
      if (row.id === this.sessionId) this.sideChatClosed = true;
      await app.sideChats.clearEditor(scope.deviceId, row.id);
      if (!options.current()) return;
      if (status === 'deleted') app.tasks.removeLocalSession(scope.deviceId, row.id);
      else {
        const closed = app.tasks.findSessionById(row.id, scope.deviceId) ?? row;
        closed.status = status; closed.sideChatPromoted = true; app.tasks.upsertSession(scope.deviceId, closed);
      }
    };
    try {
      const closed = await closeSideChat(options);
      if (closed && options.current()) this.onCloseSide?.(row.id);
    } catch (error) {
      if (options.current()) {
        this.sideChatClosed = false;
        uiToast(this.getUIContext(), this.v12String('v142_side_close_failed'));
      }
    } finally { if (options.current()) this.sideChatBusy = false; }
  }

  @Builder
  sideChatStatus() {
    Row({ space: 8 }) {
      Text(this.newSessionCreationError || this.v12String('v142_side_preparing'))
        .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).layoutWeight(1)
      if (this.newSessionCreationStatus === 'create-failed') {
        UiActionButton({ label: $r('app.string.v142_side_retry'), compact: true, actionEnabled: !this.sideChatBusy,
          onAction: (): void => { void this.retrySideChat(); } })
      }
    }.width('100%').padding({ left: 12, right: 12 })
  }

  closePanelSide(): void {
    const row = this.session();
    if (row) void this.closeSideChatRow(row);
  }

  private activePaneSheet(): string {
    if (this.pendingInteractions[this.activeInteractionIndex()]?.kind === 'ask_user_question'
      && this.activeInteractionRequestId !== this.minimizedAskId) return 'ask';
    if (this.usageDetailsOpen) return 'usage';
    if (this.memoryEntry !== undefined) return 'memory-entry';
    if (this.workerCreateOpen) return 'worker-create';
    if (this.teamOpen && this.teamAvailable()) return 'team';
    if (this.questionNavigatorOpen) return 'questions';
    if (this.homeDeviceOpen) return 'home-device';
    if (this.sessionRenameMode) return 'rename';
    if (this.sessionActionProjectMode) return 'project';
    if (this.sessionActionOpen && this.isTeammateConversation()) return 'teammate';
    if (this.subagentDetailKey.length > 0 && this.currentSubagentDetail() !== null) return 'subagent';
    if (this.sessionTreeOpen) return 'tree';
    if (shareFlowBusy(this.shareStage) || this.shareStage === SHARE_STAGE_FAILED) return 'share';
    if (this.messageActionItemKey.length > 0) return 'message';
    if (this.sourceBadgeSheetOpen) return 'source';
    // 上下文面板内嵌系统 PhotoPickerComponent（安全 UIExtension），在自绘 UiPaneSheet 中无法响应点选（真机验证），
    // 因此保留系统 bindSheet 承载，固定从底部弹出并覆盖底边。
    if (this.composerPickerOpen()) return 'composer';
    return '';
  }

  private closePaneSheet(): void {
    if (this.activePaneSheet() === 'ask') { this.minimizedAskId = this.activeInteractionRequestId; return; }
    if (this.activePaneSheet() === 'composer') {
      this.dismissActiveComposerPicker();
      return;
    }
    switch (this.activePaneSheet()) {
      case 'memory-entry': this.memoryEntryCloseSignal += 1; break;
      case 'home-device': this.homeDeviceOpen = false; break;
      case 'worker-create': this.workerCreateOpen = false; break;
      case 'team': this.teamCloseSignal += 1; break;
      case 'usage': this.closeUsageDetails(); break;
      case 'questions': this.closeQuestionNavigator(); break;
      case 'rename': this.sessionRenameMode = false; break;
      case 'project': this.sessionActionProjectMode = false; break;
      case 'teammate': this.teammateSettingsCloseSignal += 1; break;
      case 'subagent': this.closeSubagentDetail(); break;
      case 'tree': this.sessionTreeOpen = false; break;
      case 'share': this.cancelConversationShare(); break;
      case 'message': this.messageActionItemKey = ''; break;
      case 'source': this.sourceBadgeSheetOpen = false; break;
      case 'context': this.closeContextSheet(); break;
      default: break;
    }
  }

  private paneSheetTitle(): ResourceStr {
    switch (this.activePaneSheet()) {
      case 'home-device': return $r('app.string.vh_home');
      case 'worker-create': return this.v12String(this.workerEntry()?.isLead ? 'v143_ui_worker_create_title' : 'v143_ui_worker_enable_title');
      case 'questions': return this.v12String('v143_ui_question_title');
      case 'rename': return $r('app.string.v12_interaction_rename_label');
      case 'project': return $r('app.string.task_detail_move');
      case 'teammate': return $r('app.string.v138_settings');
      case 'subagent': return $r('app.string.v12_subagent_detail');
      case 'tree': return $r('app.string.task_detail_tree');
      case 'share': return $r('app.string.v12_share_as_image');
      case 'message': return '消息操作';
      case 'source': return this.sourceBadgeSheetTitle;
      default: return '';
    }
  }

  private questionEntries(): QuestionEntry[] {
    const items = this.currentReadingItems();
    if (this.questionCacheItems !== items) {
      this.questionCacheItems = items;
      this.questionCache = deriveQuestionEntries(items);
    }
    return this.questionCache;
  }

  private questionNavigatorAvailable(): boolean {
    return this.session()?.orcaRole !== 'worker'
      && this.indexedQuestionEntries().some((question: QuestionEntry): boolean => question.isOwn);
  }

  private indexedQuestionEntries(): QuestionEntry[] {
    const loaded = this.questionEntries();
    const page = this.questionIndexClearBoundary === this.questionClearBoundary() ? this.questionIndexPage : null;
    if (this.questionIndexCachePage !== page || this.questionIndexCacheLoaded !== loaded) {
      this.questionIndexCachePage = page;
      this.questionIndexCacheLoaded = loaded;
      this.questionIndexCache = mergeQuestionIndex(page?.entries ?? null, loaded);
    }
    return this.questionIndexCache;
  }

  private visibleQuestionEntries(): QuestionEntry[] {
    return filterQuestionEntries(this.indexedQuestionEntries(), this.questionMineOnly);
  }

  private currentQuestionId(): string {
    if (this.questionReadingSection !== null) {
      return currentQuestionClientId(this.visibleQuestionEntries(), this.questionReadingItems,
        firstVisibleMessageRenderIndex(this.questionReadingHasOlder, this.questionReadingVisibleStart, this.questionReadingItems.length), false);
    }
    return currentQuestionClientId(this.visibleQuestionEntries(), this.items,
      firstVisibleMessageRenderIndex(this.hasOlderMessages, this.visibleStartIndex, this.items.length),
      this.followingLatest);
  }

  private questionClearBoundary(): number | null {
    const boundary = Date.parse(this.session()?.clearedAt ?? '');
    return Number.isFinite(boundary) ? boundary : null;
  }

  private openQuestionNavigator(): void {
    this.questionNavigatorOpen = true;
    this.closeSessionActions();
  }

  private prepareQuestionIndex(): void {
    this.resetQuestionIndex();
    if ((this.hasOlderMessages || this.questionReadingSection !== null) && this.session()?.orcaRole !== 'worker'
      && !this.isTeammateConversation() && this.session()?.source !== 'bot'
      && this.sessionOpenResolved && !this.sideChatPending && !this.isCreationBlockingRemoteOps()
      && AppServices.instance.client.getStatus(this.deviceId) === 'online') {
      void this.loadQuestionIndex();
    }
  }

  private closeQuestionNavigator(): void {
    this.questionNavigatorOpen = false;
    this.resetQuestionIndex();
  }

  private resetQuestionIndex(): void {
    this.questionIndexGeneration++;
    this.questionIndexPage = null;
    this.questionIndexLoading = false;
    this.questionIndexRestarted = false;
    this.questionIndexClearBoundary = this.questionClearBoundary();
  }

  private async loadQuestionIndex(): Promise<void> {
    if (this.questionIndexLoading) return;
    const scope = this.presentationScope();
    const generation = this.questionIndexGeneration;
    const ready = (): boolean => (this.sessionActionOpen || this.questionNavigatorOpen) && generation === this.questionIndexGeneration
      && this.isCurrentPresentationScope(scope) && this.questionIndexClearBoundary === this.questionClearBoundary();
    const previous = this.questionIndexPage;
    const session = this.session();
    const boundary = session !== undefined && (session.source === 'side-chat' || session.sideChatPromoted)
      ? Date.parse(session.createdAt) : Number.NEGATIVE_INFINITY;
    const clearedAtMs = previous ? previous.clearedAtMs : this.questionIndexClearBoundary;
    const invoke = (args: Object[]): Promise<Object | undefined> =>
      this.invokeContextRpc('local-db:messages:nav-index', args, undefined, ready);
    this.questionIndexLoading = true;
    try {
      let page = await readQuestionIndexPage(invoke, scope.sessionId, previous?.before ?? null, clearedAtMs, boundary, previous);
      if (!ready() || (previous !== null && page === previous)) return;
      if (page !== null && previous !== null && page.clearedAtMs !== previous.clearedAtMs) {
        this.questionIndexPage = null;
        if (this.questionIndexRestarted) return;
        this.questionIndexRestarted = true;
        page = await readQuestionIndexPage(invoke, scope.sessionId, null, page.clearedAtMs, boundary);
        if (!ready()) return;
      } else if (page !== null && previous !== null) {
        page.entries = mergeQuestionIndex(page.entries.concat(previous.entries), []);
      }
      this.questionIndexPage = page;
    } finally {
      if (generation === this.questionIndexGeneration && this.isCurrentPresentationScope(scope)) {
        this.questionIndexLoading = false;
      }
    }
  }

  private hasMoreIndexedQuestions(): boolean {
    return this.questionIndexPage?.before != null && this.questionIndexClearBoundary === this.questionClearBoundary();
  }

  private hasEarlierQuestions(): boolean {
    return this.questionIndexLoading || (this.questionIndexPage !== null
      && this.questionIndexClearBoundary === this.questionClearBoundary()
      ? this.questionIndexPage.before !== null : this.questionReadingSection !== null ? this.questionReadingHasOlder : this.hasOlderMessages);
  }

  private loadEarlierQuestions(): void {
    if (this.questionIndexPage?.before && this.questionIndexClearBoundary === this.questionClearBoundary()) {
      void this.loadQuestionIndex();
    } else if (this.questionReadingSection !== null) {
      void this.loadOlderQuestionReading();
    } else {
      this.loadOlder();
    }
  }

  private jumpToQuestion(clientId: string): void {
    this.closeQuestionNavigator();
    if (this.questionReadingItems.some((row: RenderItem): boolean => this.renderItemContainsClientId(row, clientId))) {
      this.focusQuestionInSection(clientId);
      return;
    }
    if (this.messageRenderIndex(clientId) >= 0) {
      this.jumpToMessageClientId(clientId, true);
      return;
    }
    void this.locateQuestionTarget(clientId);
  }

  private async locateQuestionTarget(clientId: string): Promise<void> {
    this.questionLocatePending = true;
    const generation = ++this.messageFocusGeneration;
    const scope = this.presentationScope();
    const boundary = this.questionClearBoundary();
    const session = this.session();
    const visibleAfter = session !== undefined && (session.source === 'side-chat' || session.sideChatPromoted)
      ? Date.parse(session.createdAt) : Number.NEGATIVE_INFINITY;
    const current = (): boolean => generation === this.messageFocusGeneration
      && this.isCurrentPresentationScope(scope) && boundary === this.questionClearBoundary();
    const visible = (row: RemoteMessage): boolean => {
      const time = Date.parse(row.createdAt);
      return row.sessionId === scope.sessionId && time >= visibleAfter && (boundary === null || time > boundary);
    };
    try {
      const result = await AppServices.instance.messages.locateQuestion(scope.deviceId, scope.sessionId, clientId, current, visible);
      if (!current()) return;
      if (!result.found) {
        uiToast(this.getUIContext(), '找不到这条消息，可能已被删除');
        return;
      }
      if (result.section === null) {
        this.closeQuestionReading();
        this.refreshItems();
        this.jumpToMessageClientId(clientId, true);
        return;
      }
      this.saveReadingPosition();
      this.closeQuestionReading();
      this.questionReadingBoundary = boundary;
      this.questionReadingSection = result.section;
      this.taskReadDwell.stop();
      this.followScrollGeneration++;
      this.followScrollScheduled = false;
      this.refreshQuestionReading();
      this.focusQuestionInSection(clientId);
    } catch (_error) {
      if (current()) uiToast(this.getUIContext(), '消息定位失败，请检查连接后重试');
    } finally {
      if (generation === this.messageFocusGeneration) this.questionLocatePending = false;
    }
  }

  private questionReadingIsCurrent(section: QuestionReadingSection): boolean {
    return this.paneActive && this.paneAccountEpoch === AppServices.instance.auth.sessionEpoch
      && section.deviceId === this.deviceId && section.sessionId === this.sessionId
      && this.questionReadingBoundary === this.questionClearBoundary()
      && AppServices.instance.messages.isQuestionSectionCurrent(section);
  }

  private closeQuestionReading(): void {
    if (this.questionLocatePending || this.questionReadingSection !== null) this.messageFocusGeneration++;
    this.questionLocatePending = false;
    if (this.questionReadingSection === null) return;
    this.questionReadingSection = null;
    this.questionReadingItems = [];
    this.questionReadingHasOlder = false;
    this.questionReadingLoading = false;
    this.questionReadingNewerRemaining = QUESTION_NEWER_AUTO_LIMIT;
    this.questionReadingNewerPending = null;
    this.questionReadingDragCounted = false;
    this.questionReadingTouched = false;
    this.questionReadingScrolledAt = 0;
    this.questionReadingAlignTarget = '';
    this.questionReadingWorkStates.clear();
    this.questionReadingWorkBodies.clear();
    this.questionReadingData.replace([], 0, (row: RenderItem): string => row.key);
    this.questionReadingStartIndex = 0;
    this.questionReadingVisibleStart = 0;
    this.questionReadingVisibleEnd = -1;
    this.focusedSearchItemKey = '';
    this.reconcileSearchSelection();
    this.reconcileShareSelection();
    this.focusedMessageClientId = '';
    this.subagentDetailKey = '';
  }

  private refreshQuestionReading(): void {
    const section = this.questionReadingSection;
    if (section === null) return;
    const rows = section.messages.slice();
    const ids = new Set(rows.map((row: RemoteMessage): string => row.id));
    for (const body of this.questionReadingWorkBodies.values()) {
      for (const row of body) {
        if (ids.has(row.id)) continue;
        ids.add(row.id);
        rows.push(row);
      }
    }
    rows.sort(sortMessagesAsc);
    const visible = sideChatVisibleMessages(this.session(), rows);
    const previous = this.questionReadingItems;
    const next = buildRenderItems(visible, false, undefined, false, '', 'unknown', false, section.hasMore);
    this.questionReadingHasOlder = section.hasMore && visible.length === rows.length;
    this.questionReadingItems = next;
    this.ensureVisibleImages();
    this.reconcileSearchSelection();
    this.reconcileShareSelection();
    this.questionReadingData.replace(next, this.historyRenderPrependCount(previous, next),
      (item: RenderItem): string => this.renderItemNodeKey(item));
  }

  private focusQuestionInSection(clientId: string): void {
    const section = this.questionReadingSection;
    const index = this.questionReadingItems.findIndex((row: RenderItem): boolean => this.renderItemContainsClientId(row, clientId));
    if (index < 0 || section === null) return;
    this.closeSearch();
    const item = this.questionReadingItems[index];
    this.revealFocusedMessage(item, clientId);
    this.focusedMessageClientId = clientId;
    this.questionReadingStartIndex = index + (this.questionReadingHasOlder ? 1 : 0);
    const generation = ++this.messageFocusGeneration;
    this.questionLocatePending = false;
    this.questionReadingAlignTarget = clientId;
    setTimeout((): void => {
      if (this.questionReadingSection !== section || generation !== this.messageFocusGeneration) return;
      this.alignQuestionTarget(generation);
      this.attemptLoadNewerQuestionReading();
    }, 80);
    setTimeout((): void => {
      if (this.questionReadingSection === section && generation === this.messageFocusGeneration) this.focusedMessageClientId = '';
    }, 1800);
  }

  private alignQuestionTarget(generation: number): void {
    const target = this.questionReadingAlignTarget;
    if (!target) return;
    const index = this.questionReadingItems.findIndex((row: RenderItem): boolean => this.renderItemContainsClientId(row, target));
    if (index < 0) return;
    this.questionReadingScroller.scrollToIndex(this.currentReadingListIndex(index), false, ScrollAlign.START);
    if (this.questionReadingItems[index].type !== 'message') this.centerFocusedWorkChild(target, generation, true);
  }

  private questionReadingRect(row: number): RectResult | undefined {
    try {
      return this.questionReadingScroller.getItemRect(row);
    } catch (error) {
      if (error.code !== 100004) throw error as Error;
      return undefined;
    }
  }

  private nearQuestionReadingEnd(): boolean {
    const last = this.currentReadingListIndex(this.questionReadingItems.length - 1);
    const rect = this.questionReadingRect(last);
    return rect !== undefined && questionReadingNearEnd(rect.y, rect.height, this.messageAreaHeight);
  }

  private attemptLoadNewerQuestionReading(): void {
    const section = this.questionReadingSection;
    if (section === null || this.questionReadingNewerPending === section || this.questionReadingNewerRemaining <= 0
      || this.questionReadingItems.length === 0 || !this.nearQuestionReadingEnd()) return;
    this.questionReadingNewerRemaining -= 1;
    this.questionReadingNewerPending = section;
    void this.loadNewerQuestionReading(section);
  }

  private async loadNewerQuestionReading(section: QuestionReadingSection): Promise<void> {
    const current = (): boolean => this.questionReadingSection === section && this.questionReadingIsCurrent(section);
    let result: QuestionSectionExtension = 'stopped';
    try {
      result = await AppServices.instance.messages.extendQuestionSection(section, current);
    } catch (_error) {
      result = 'stopped';
    }
    if (!current()) return;
    if (result === 'connected') {
      this.connectQuestionReading(section);
      return;
    }
    this.questionReadingNewerPending = null;
    if (result === 'stopped') {
      this.questionReadingNewerRemaining = 0;
      return;
    }
    this.refreshQuestionReading();
    setTimeout((): void => {
      if (this.questionReadingSection !== section) return;
      this.alignQuestionTarget(this.messageFocusGeneration);
      this.attemptLoadNewerQuestionReading();
    }, 60);
  }

  private connectQuestionReading(section: QuestionReadingSection): void {
    if (this.questionReadingSection !== section || !this.questionReadingIsCurrent(section)) return;
    if (this.questionReadingTouched || Date.now() - this.questionReadingScrolledAt < QUESTION_SCROLL_STILL_MS) {
      setTimeout((): void => this.connectQuestionReading(section), 80);
      return;
    }
    this.readingPosition.unrestricted = true;
    this.refreshItems();
    if (this.questionReadingSection !== section) return;
    const header = this.questionReadingHasOlder ? 1 : 0;
    for (let row = Math.max(header, this.questionReadingVisibleStart); row <= this.questionReadingVisibleEnd; row++) {
      const item = this.questionReadingItems[row - header];
      const rect = this.questionReadingRect(row);
      if (item === undefined || rect === undefined || rect.height <= 0 || rect.y + rect.height <= 0) continue;
      const anchor = this.renderAnchorKey(item, this.questionReadingItems);
      let target = this.renderItemIndexContainingAnchor(anchor);
      if (target < 0) target = this.items.findIndex((live: RenderItem): boolean => live.key === item.key);
      if (target < 0) continue;
      this.showConnectedMessages(this.renderAnchorKey(this.items[target], this.items), rect);
      return;
    }
    this.questionReadingNewerPending = null;
    this.questionReadingNewerRemaining = 0;
  }

  private showConnectedMessages(anchor: string, rect: RectResult): void {
    const subagent = this.subagentDetailKey;
    this.closeQuestionReading();
    if (findSubagentGroupByKey(this.items, subagent) !== null) this.subagentDetailKey = subagent;
    this.restoreReadingPending = false;
    this.cachedReadingAnchor = '';
    this.initialScrolled = true;
    this.initialScrollSettling = false;
    this.openingAtBottom = false;
    this.anchoredReplyKey = '';
    this.followingLatest = false;
    this.historyReviewIntent = true;
    this.historyLastAttemptCursor = '';
    this.followScrollGeneration++;
    this.followScrollScheduled = false;
    this.readingPosition.atBottom = false;
    this.readingPosition.anchor = anchor;
    this.readingPosition.offset = rect.y;
    this.readingPosition.width = this.messageAreaWidth;
    this.readingPosition.rowHeight = rect.height;
    const gesture = this.followScrollGeneration;
    const offset = rect.y;
    this.pendingReadingRestore = (): void => {
      const index = this.renderItemIndexContainingAnchor(anchor);
      if (index < 0) return;
      const row = this.renderListIndex(index);
      this.listScroller.scrollToIndex(row, false, ScrollAlign.START,
        { extraOffset: LengthMetrics.vp(CONVERSATION_LIST_TOP_INSET + this.messageListTopGap(this.items[index]) - offset) });
      setTimeout((): void => {
        if (gesture !== this.followScrollGeneration || this.listTouchActive || !this.readMessageListMounted) return;
        const placed = this.readingRect(row);
        if (placed && placed.height > 0 && placed.y !== offset) this.listScroller.scrollBy(0, placed.y - offset);
      }, 0);
      setTimeout((): void => {
        if (gesture !== this.followScrollGeneration || this.listTouchActive || !this.readMessageListMounted
          || this.visibleEndIndex < this.bottomSentinelListIndex()) return;
        this.followingLatest = true;
        this.hasNewMessages = false;
      }, 120);
    };
    for (const key of this.expandedWorkGroups) this.loadDeferredWork(this.items, key, true);
    this.ensureVisibleImages();
  }

  private handleQuestionReadingScroll(source: ScrollSource): void {
    if (source !== ScrollSource.DRAG && source !== ScrollSource.OTHER_USER_INPUT && source !== ScrollSource.SCROLL_BAR) return;
    this.questionReadingAlignTarget = '';
    if (this.questionReadingDragCounted) return;
    this.questionReadingDragCounted = true;
    this.questionReadingNewerRemaining = QUESTION_NEWER_AUTO_LIMIT;
  }

  private handleQuestionReadingTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.questionReadingTouched = true;
      this.questionReadingDragCounted = false;
      this.questionReadingAlignTarget = '';
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.questionReadingTouched = false;
    }
  }

  private async loadOlderQuestionReading(continueSearch: boolean = false): Promise<void> {
    const section = this.questionReadingSection;
    if (section === null || !this.questionReadingHasOlder || this.questionReadingLoading) return;
    this.questionReadingLoading = true;
    const current = (): boolean => this.questionReadingSection === section && this.questionReadingIsCurrent(section);
    try {
      if (await AppServices.instance.messages.loadOlderQuestionSection(section, current) && current()) {
        this.refreshQuestionReading();
        if (continueSearch && this.searchOpen && this.searchQuery.trim()) {
          const hits = this.searchHits();
          if (hits.length > 0) this.focusSearchHit(hits[this.searchActiveIndex]);
        }
      }
    } catch (_error) {
      if (current()) uiToast(this.getUIContext(), this.v12String('v166_question_reading_load_failed'));
    } finally {
      if (this.questionReadingSection === section) this.questionReadingLoading = false;
    }
  }

  private historyWorkPresentationForReading(id: string): HistoryWorkPresentation | undefined {
    const section = this.questionReadingSection;
    if (section === null) return AppServices.instance.messages.historyWorkPresentation(this.deviceId, this.sessionId, id);
    const row = section.messages.find((message: RemoteMessage): boolean => {
      if (message.id === id) return true;
      if (!readBool(message.agentMeta, 'historyWorkDeferred', false)) return false;
      const summary = historyWorkSummary(message);
      const parent = readStr(summary, 'parentToolUseId');
      return id === (readStr(summary, 'anchorClientId') || message.clientId) || id === 'subagent-' + message.id
        || (!!parent && (id === parent || id === 'subagent-' + parent));
    });
    if (row === undefined || !readStr(historyWorkSummary(row), 'key')) return undefined;
    const body = this.questionReadingWorkBodies.get(row.id) ?? [];
    return projectHistoryWorkPresentation(row, this.questionReadingWorkStates.get(row.id) ?? 'idle', false, body);
  }

  private async loadQuestionReadingWork(work: HistoryWorkPresentation): Promise<void> {
    const section = this.questionReadingSection;
    if (section === null || work.loading || work.complete) return;
    const current = (): boolean => this.questionReadingSection === section && this.questionReadingIsCurrent(section);
    this.questionReadingWorkStates.set(work.messageId, 'loading');
    this.refreshQuestionReading();
    const rows: RemoteMessage[] = [];
    try {
      await AppServices.instance.messages.readQuestionSectionDetails(section, work.summary, current,
        (page: RemoteMessage[]): void => { rows.push(...page); });
      if (!current()) return;
      this.questionReadingWorkBodies.set(work.messageId, rows);
      this.questionReadingWorkStates.set(work.messageId, 'complete');
    } catch (_error) {
      if (!current()) return;
      this.questionReadingWorkStates.set(work.messageId, 'failed');
    }
    this.refreshQuestionReading();
  }

  @Builder
  questionNavigatorBody(scroll: PaneSheetScrollConnection) {
    QuestionNavigatorSheet({
      sheetScroll: scroll,
      questions: this.visibleQuestionEntries(),
      currentClientId: this.currentQuestionId(),
      mixedSources: questionSourcesMixed(this.indexedQuestionEntries()),
      mineOnly: this.questionMineOnly,
      hasOlder: this.hasEarlierQuestions(),
      hasMoreCount: this.hasMoreIndexedQuestions(),
      loadingOlder: this.questionIndexLoading || this.loadingOlder || this.questionReadingLoading,
      onJump: (clientId: string): void => this.jumpToQuestion(clientId),
      onLoadEarlier: (): void => this.loadEarlierQuestions(),
      onMineOnlyChange: (mineOnly: boolean): void => {
        void AppServices.instance.readingAppearance.setQuestionFilterMine(mineOnly).catch((): void => {});
      },
    })
  }

  private workerEntry(teamOnly: boolean = false): OrcaWorkerEntry | undefined {
    const session = this.session();
    return session === undefined ? undefined : orcaWorkerEntry(session, session.agentKind, teamOnly);
  }

  canOpenWorkerSheet(): boolean {
    return this.workerEntry()?.eligible ?? false;
  }

  openWorkerCreate(): void {
    if (workerSheetTarget(false, this.canOpenWorkerSheet()) !== 'lead') return;
    this.sessionActionOpen = false;
    this.settleShownCreations();
    this.teamAddTarget = undefined;
    this.teamInEditor = false;
    this.workerCreateOpen = true;
  }

  private workerCreateOptions(lead: OrcaWorkerModelChoice | null): ComposerModelOption[] {
    const options: ComposerModelOption[] = [];
    for (const harness of MODEL_AGENT_KINDS) {
      const rows = orcaWorkerHostModelOptions(this.pickerCatalogPayload, harness, this.modelVisibilityOverrides, lead)
        .concat(remoteAgentModelOptions(this.remoteAgentCatalogList, harness, undefined, null, this.deviceId));
      for (const row of rows) {
        row.pickerHarness = harness;
        options.push(row);
      }
    }
    return options;
  }

  private workerLeadChoice(): OrcaWorkerModelChoice | null {
    const session = this.session();
    if (session === undefined || !session.model || session.agentKind === 'acp') return null;
    const choice = new OrcaWorkerModelChoice();
    choice.agent = session.agentKind;
    choice.model = session.model;
    choice.providerId = session.providerId;
    choice.effort = session.effort;
    choice.fast = session.fastMode;
    const agentDevice = this.currentAgentDeviceId();
    choice.agentDeviceId = agentDevice === null ? undefined : agentDevice;
    return choice;
  }

  private async submitWorker(draft: OrcaWorkerDraft, teamOnly: boolean, current: () => boolean): Promise<string> {
    const entry = this.workerEntry(teamOnly);
    if (entry === undefined) throw new Error('ORCA_CREATE_UNAVAILABLE');
    const services = AppServices.instance;
    if (!current()) throw new Error('ORCA_CREATE_SCOPE_CHANGED');
    return services.orca.createWorker(this.deviceId, entry, draft, services.auth.sessionEpoch, current);
  }

  workerSheetBinding(close: () => void, active?: () => boolean, team?: TeamAddTarget): WorkerSheetBinding {
    const result = new WorkerSheetBinding();
    result.team = team;
    result.addedNotice = this.workerAddedNotice;
    const device = this.deviceId;
    const sessionId = this.sessionId;
    const generation = this.pageLifecycleGeneration;
    const epoch = AppServices.instance.auth.sessionEpoch;
    const route = RelayRoute.instance.generation;
    const current = (): boolean => generation === this.pageLifecycleGeneration && !this.leavingDetailPage
      && this.deviceId === device && this.sessionId === sessionId &&
      epoch === AppServices.instance.auth.sessionEpoch && route === RelayRoute.instance.generation
      && (active === undefined ? this.paneActive : active())
      && (team === undefined || this.session()?.orcaRole === 'lead');
    result.ownerDevice = this.session()?.remoteHostId || AppServices.instance.isSharedTaskPeer(device) ? '' : device;
    result.isLead = this.workerEntry()?.isLead ?? false;
    result.leadChoice = this.workerLeadChoice();
    result.options = this.workerCreateOptions(result.leadChoice);
    result.catalogReady = this.modelNameCatalogReady && this.pickerCatalogPayload !== undefined;
    result.leadAgent = this.session()?.agentKind ?? '';
    result.loadRemembered = (): Promise<OrcaWorkerModelChoice | null> => AppServices.instance.orca.readRememberedWorker(device, current);
    result.loadPermission = (): Promise<Object | undefined> => AppServices.instance.orca.readWorkerPermission(device, current);
    result.submit = (draft: OrcaWorkerDraft): Promise<string> => this.submitWorker(draft, team !== undefined, current);
    result.remember = (draft: OrcaWorkerDraft): Promise<void> =>
      AppServices.instance.orca.rememberCreatedWorker(device, draft, result.leadAgent, current);
    result.close = close;
    return result;
  }

  prepareWorkerSheetCatalog(): void {
    if (!this.modelNameCatalogReady) void this.loadProviderModelOptions(this.currentAgentTab());
  }

  private clearFocusForPaneSheet(): void {
    this.getUIContext().getFocusController().clearFocus();
  }

  @Builder
  sessionPaneSheets() {
    if (this.pendingInteractions[this.activeInteractionIndex()]?.kind === 'ask_user_question'
      && this.activeInteractionRequestId !== this.minimizedAskId) {
      UiPaneSheet({ ownHeader: true, scrollBody: false,
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => { this.minimizedAskId = this.activeInteractionRequestId; },
        nestedContent: (scroll: PaneSheetScrollConnection): void => { this.askDrawerContent(scroll); } })
    } else if (this.usageDetailsOpen) {
      UiPaneSheet({ heading: this.taskDetailSection ? this.taskCopy(this.taskDetailSection) : (this.costMessage ? this.taskCopy('v160_task_cost') : this.taskCopy('v160_task_context')),
        scrollBody: false, keyboardInset: this.paneKeyboardInset,
        onRequestClose: () => this.closeUsageDetails(), nestedContent: (scroll: PaneSheetScrollConnection): void => { this.usageDetailsView(scroll); } })
        .onAppear(() => this.clearFocusForPaneSheet())
    } else if (this.memoryEntry !== undefined) {
      MakerMemoryEntrySheet({ target: this.memoryEntry, closeSignal: this.memoryEntryCloseSignal,
        online: this.memoryEntryOnline,
        keyboardInset: this.paneKeyboardInset,
        invoke: (channel: string, args: Object[], active: () => boolean): Promise<Object | undefined> =>
          this.invokeContextRpc(channel, args, undefined, active),
        scopeActive: (): boolean => this.memoryEntryScopeActive(),
        onClose: (): void => { this.memoryEntry = undefined; } })
        .onAppear(() => this.clearFocusForPaneSheet())
    } else if (this.activePaneSheet() === 'composer') {
      if (!this.fullScreenInput) { this.composerControlsSheet() }
    } else if (this.activePaneSheet() === 'worker-create' || this.activePaneSheet() === 'team') {
      if (!this.teamInEditor) { this.teamPaneSheet() }
    } else if (this.activePaneSheet() === 'teammate') {
      UiPaneSheet({ ownHeader: true, scrollBody: false,
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => this.closePaneSheet(),
        onDismissed: () => this.finishCompanionSettingsClose(),
        nestedContent: (scroll: PaneSheetScrollConnection): void => { this.teammateSettingsBody(scroll); } })
      .onAppear(() => this.clearFocusForPaneSheet())
    } else if (this.activePaneSheet() === 'share') {
      UiPaneSheet({ heading: this.paneSheetTitle(), hasFooter: true, keyboardInset: this.paneKeyboardInset,
        onRequestClose: () => this.closePaneSheet(),
        content: (): void => { this.shareOverlayLayer(); },
        footer: (): void => { this.shareOverlayFooter(); } })
        .onAppear(() => this.clearFocusForPaneSheet())
    } else if (this.activePaneSheet().length > 0) {
      UiPaneSheet({ heading: this.paneSheetTitle(), showHeaderClose: this.activePaneSheet() !== 'rename',
        alignToKeyboardTop: this.activePaneSheet() === 'rename',
        scrollBody: this.activePaneSheet() !== 'questions' && this.activePaneSheet() !== 'tree',
        hasFooter: this.activePaneSheet() === 'project',
        focusedInputId: this.activePaneSheet() === 'project' && this.projectPathFocused ? this.projectPathInputId : '',
        footer: (): void => { this.sessionProjectFooter(); },
        keyboardInset: this.paneKeyboardInset, onRequestClose: () => this.closePaneSheet(),
        onDismissed: (): void => this.finishCompanionSettingsClose(),
        content: (): void => { this.paneSheetContent(); },
        nestedContent: (scroll: PaneSheetScrollConnection): void => { this.nestedPaneSheetContent(scroll); } })
      .onAppear(() => {
        if (this.activePaneSheet() !== 'rename') this.clearFocusForPaneSheet();
      })
    }
  }

  @Builder
  teamPaneSheet() {
    if (this.activePaneSheet() === 'worker-create') {
      BoundWorkerSheet({ binding: this.workerSheetBinding((): void => { this.workerCreateOpen = false; }, undefined,
        this.teamAddTarget), keyboardInset: this.paneKeyboardInset })
    } else if (this.activePaneSheet() === 'team') {
      OrcaTeamSheet({ device: this.deviceId, session: this.session() ?? new RemoteSession(), workers: this.dispatchWorkers,
        modelNames: this.memberModelNames(), loadState: this.workerLoadState, onReload: (): void => this.onReloadWorkers(),
        leadModel: this.currentModelLabel(), leadEffort: this.currentModelEffortLabel(),
        ownerDevice: this.session()?.remoteHostId ? '' : this.deviceId, canAdd: this.canOpenWorkerSheet(),
        keyboardInset: this.paneKeyboardInset, closeSignal: this.teamCloseSignal,
        onClose: (): void => this.closeTeam(),
        onOpenMember: (worker: OrcaWorker, model: boolean): void => this.openTeamMember(worker, model),
        onAddMember: (deviceId: string, name: string): void => this.addTeamMember(deviceId, name) })
        .onAppear(() => this.clearFocusForPaneSheet())
    }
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
    }
  }

  private restoreComposerControlsFocus(): void {
    if (this.composerPickerOpen() || this.contextSheetOpen) return;
    this.restoreComposerFocusAfterSheetDisappear();
  }

  @Builder
  composerAgentSheetBody() {
    Column() {
      ModelProviderGroupHeading({ title: this.v12String('v12_search_agent') })
      GlassCard() { this.agentContextView(true) }
    }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  nestedPaneSheetContent(scroll: PaneSheetScrollConnection) {
    if (this.activePaneSheet() === 'tree') {
      this.sessionTreeLayer(scroll)
    } else {
      this.questionNavigatorBody(scroll)
    }
  }

  @Builder
  paneSheetContent() {
    if (this.activePaneSheet() === 'home-device') {
      HomeTargets({ botId: this.cloudHomeBot, deviceId: this.deviceId, onArrived: (row: TeammateRosterEntry): void => {
        this.openCompanionResourceAfterSettings(row.deviceId, row.session.id);
        this.homeDeviceOpen = false;
      } }).padding({ left: UI_SPACE_PAGE, right: UI_SPACE_PAGE, bottom: UI_SPACE_PAGE })
    } else if (this.activePaneSheet() === 'rename') {
      this.sessionRenameSheet()
    } else if (this.activePaneSheet() === 'project') {
      this.sessionProjectSheet()
    } else if (this.activePaneSheet() === 'subagent') {
      this.subagentDetailLayer()
    } else if (this.activePaneSheet() === 'message') {
      this.messageActionSheet()
    } else if (this.activePaneSheet() === 'source') {
      this.sourceBadgeSheet()
    }
  }

  @Builder
  sessionActionOption(label: string, symbol: Resource, danger: boolean, action: () => void) {
    Button() {
      Row({ space: 10 }) {
        SymbolGlyph(symbol)
          .fontSize(uiFontSize(17))
          .fontColor([danger ? $r('app.color.danger') : $r('app.color.text_secondary')])
          .width(24)
        Text(label)
          .fontSize(uiFontSize(15))
          .fontColor(danger ? $r('app.color.danger') : $r('app.color.text_primary'))
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).ellipsisMode(EllipsisMode.CENTER)
          .textAlign(TextAlign.Start)
      }
      .width('100%')
    }
    .type(ButtonType.Normal)
    .width('100%')
    .height(44)
    .padding({ left: 10, right: 10 })
    .backgroundColor(Color.Transparent)
    .borderRadius(UI_RADIUS_CONTROL)
    .enabled(!this.sessionActionBusy && !this.isCreationBlockingRemoteOps())
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(action)
  }

  private piTreeRows(): PiTreeRow[] {
    const out: PiTreeRow[] = [];
    const tree = this.sessionTree;
    if (tree === null) return out;
    const append = (nodes: PiSessionTreeNode[], depth: number): void => {
      for (let i = 0; i < nodes.length; i++) {
        const row = new PiTreeRow();
        row.node = nodes[i];
        row.depth = depth;
        out.push(row);
        append(nodes[i].children, depth + 1);
      }
    };
    append(tree.roots, 0);
    return out;
  }

  private piRoleLabel(role: string): string {
    if (role === 'user') return '用户';
    if (role === 'assistant') return '助手';
    if (role === 'tool') return '工具';
    if (role === 'summary') return '摘要';
    return role.length > 0 ? role : '分支';
  }

  private readonly sessionTreeScroller: Scroller = new Scroller();

  @Builder
  sessionTreeLayer(scroll: PaneSheetScrollConnection) {
      Column({ space: 10 }) {
        if (this.sessionStreaming) {
          Text('任务运行中，结束后才能切换分支')
            .fontSize(uiFontSize(12)).fontColor($r('app.color.text_tertiary')).width('100%')
        }
        if (this.sessionTreeLoading) {
          Row({ space: 8 }) {
            LoadingProgress().width(16).height(16)
            Text('正在读取分支').fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
          }.height(120).justifyContent(FlexAlign.Center)
            .onSizeChange((_old: SizeOptions, size: SizeOptions) => scroll.measureStaticContent(Number(size.height) + 24))
        } else if (this.sessionTreeError.length > 0) {
          Column({ space: UI_SPACE_INLINE }) {
            Text(this.sessionTreeError).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.danger'))
            UiActionButton({ label: '重试', onAction: (): void => { void this.loadSessionTree(); } })
          }.height(120).onSizeChange((_old: SizeOptions, size: SizeOptions) => scroll.measureStaticContent(Number(size.height) + 24)).justifyContent(FlexAlign.Center)
        } else if (this.piTreeRows().length === 0) {
          Text('当前任务还没有可切换的分支')
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_tertiary'))
            .height(120).onSizeChange((_old: SizeOptions, size: SizeOptions) => scroll.measureStaticContent(Number(size.height) + 24))
        } else {
          ModelProviderGroupHeading({ title: this.v12String('task_detail_tree') })
          Column() {
            GlassCard({ fillHeight: true }) {
              List({ space: 0, scroller: this.sessionTreeScroller }) {
                ForEach(this.piTreeRows(), (row: PiTreeRow) => {
                  ListItem() {
                    Row({ space: 8 }) {
                      Text(this.piRoleLabel(row.node.role))
                        .fontSize(uiFontSize(11)).fontColor($r('app.color.text_tertiary')).width(42)
                      Column({ space: 2 }) {
                        Text(row.node.label.length > 0 ? row.node.label : row.node.preview)
                          .fontSize(uiFontSize(13)).fontColor($r('app.color.text_primary'))
                          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                        if (this.sessionTree?.leafId === row.node.id) {
                          Row({ space: 4 }) {
                            SymbolGlyph($r('sys.symbol.checkmark')).fontColor([$r('app.color.accent')])
                            Text('当前分支').fontSize(uiFontSize(11)).fontColor($r('app.color.accent'))
                          }
                        }
                      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                      if (this.sessionTreeSwitchingId === row.node.id) {
                        LoadingProgress().width(15).height(15)
                      } else {
                        this.disclosureChevron({ expanded: false, tint: $r('app.color.text_tertiary') })
                      }
                    }
                    .width('100%').constraintSize({ minHeight: 52 })
                    .padding({ left: 8 + Math.min(row.depth, 8) * 14, right: 8, top: 6, bottom: 6 })
                    .backgroundColor(surfaceSelectionFill(this.sessionTree?.leafId === row.node.id))
                    .accessibilitySelected(this.sessionTree?.leafId === row.node.id)
                    .enabled(!this.sessionStreaming && !this.isCreationBlockingRemoteOps()
                      && this.sessionTreeSwitchingId.length === 0
                      && this.sessionTree?.leafId !== row.node.id)
                    .clickEffect(UI_LIST_CLICK_EFFECT)
                    .onClick(() => void this.navigateSessionTree(row.node.id))
                  }
                    .onSizeChange(() => scroll.measure())
                }, (row: PiTreeRow) => row.node.id)
              }
              .divider({ strokeWidth: SURFACE_LIST_DIVIDER_WIDTH, color: glassListDividerColor(),
                startMargin: SURFACE_LIST_DIVIDER_START, endMargin: SURFACE_LIST_DIVIDER_END })
              .width('100%').layoutWeight(1)
              .attributeModifier(paneSheetList<ListAttribute>(scroll, this.sessionTreeScroller))
              .onScrollIndex(() => scroll.measure())
            }
          }.width('100%').layoutWeight(1)
        }
      }
      .width('100%').height('100%').padding({ left: 16, right: 16, top: 8, bottom: 16 })
  }

  @Builder
  taskIconButton(symbol: Resource, label: string, enabled: boolean, action: () => void, floating: boolean = false) {
    UiIconButton({ glyph: symbol, label, actionEnabled: enabled, onAction: action, floating: floating,
      glassUnderlay: floating ? FLOATING_GLASS_LEVEL : undefined })
  }

  private headerFolderInMenu(): boolean {
    return this.narrowTaskHeader || getSystemFontSizeScale() >= 1.3;
  }

  @Builder
  sessionActionButton() {
    UiIconButton({
      glyph: $r('sys.symbol.ellipsis_circle'),
      floating: true, glassUnderlay: FLOATING_GLASS_LEVEL,
      label: this.isTeammateConversation() ? this.v12String('v138_settings') : this.v12String('v138_task_actions'),
      actionEnabled: !this.isCreationBlockingRemoteOps(),
      onAction: () => this.showSessionActions()
    })
    .bindMenu(this.sessionActionOpen && !this.isTeammateConversation(), this.ordinarySessionActionMenu, this.sessionMenuOptions())
  }

  private sessionMenuOptions(): MenuOptions {
    const options = uiMenuOptions((): void => {
      this.sessionActionOpen = false;
      if (this.accountUsageRefreshTimer >= 0) clearTimeout(this.accountUsageRefreshTimer);
      this.accountUsageRefreshTimer = -1;
    }, Placement.BottomRight, 'session-menu');
    return options;
  }

  /** Only tint behind title controls. The HDS backdrop still samples the scrolling content. */
  @Builder
  titleBarContent() {
    ConversationHeaderSurface({ surface: this.paneSurface, tintControls: this.collabEmbedded || this.panelOpen,
      content: (): void => this.titleBarControls() })
  }

  @Builder
  titleBarControls() {
      if (this.shareSelectionActive) {
        this.shareSelectionHeader()
      } else if (this.collabEmbedded) {
        if (this.paneActive) { this.collabHeader() }
      } else {
        this.taskHeader()
      }
  }

  @Builder
  taskHeaderLeading() {
    if (this.showListToggle) {
      UiIconButton({ glyph: $r('sys.symbol.open_sidebar'), label: this.v12String('v134_pane_list_expand'),
        floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, onAction: (): void => this.onDetailBack?.() })
    } else if (this.compactDetail || (this.standaloneDetail && this.onDetailBack !== undefined)) {
      this.taskIconButton($r('sys.symbol.chevron_left'), '返回任务列表', true, () => {
        if (this.dismissActiveComposerPicker()) return;
        this.collapseComposerSurface();
        this.onDetailBack?.();
      }, true)
    } else if (!this.isEmbedded()) {
      this.taskIconButton($r('sys.symbol.chevron_left'), '返回任务列表', true,
        () => { if (!this.dismissActiveComposerPicker()) this.leaveDetailPage(); }, true)
    }
  }

  @Builder
  taskHeaderTitle() {
    Row({ space: UI_SPACE_TIGHT }) {
      if (this.teammate !== undefined) {
        TeammateAvatar({ teammate: this.teammate, online: this.teammateOnline, diameter: this.headerFolderInMenu() ? 24 : 32 })
      }
      TaskTagDots({ tags: this.detailTaskTags })
      Text(this.sessionTitle()).flexShrink(1)
        .fontSize(UI_FONT_TITLE_S)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }

  @Builder
  taskHeaderTrailing() {
    ConversationHeaderButton({ glyph: $r('sys.symbol.split'), label: this.v12String('v163_panel'),
      running: this.paneActive && this.panelRunning, selected: this.panelOpen,
      onAction: (): void => this.onPanel?.() })
    this.sessionActionButton()
  }

  @Builder
  taskHeader() {
    TaskCenteredHeader({
      leading: (): void => this.taskHeaderLeading(),
      title: (): void => this.taskHeaderTitle(),
      titleText: this.sessionTitle(),
      statusText: this.headerNotice(),
      statusColor: this.sessionStreaming ? $r('app.color.chat_status_accent') : $r('app.color.chat_text_secondary'),
      trailing: (): void => this.taskHeaderTrailing(),
    })
    .width('100%')
    .clip(false)
    .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
    .onAreaChange((_old: Area, area: Area) => {
      const width = Number(area.width);
      const narrow = width < 360;
      if (narrow !== this.narrowTaskHeader) this.narrowTaskHeader = narrow;
    })
  }

  @Builder
  sessionSearchBar() {
    Column() {
      Row({ space: 4 }) {
        Search({ value: this.searchQuery, placeholder: '搜索消息' })
          .height(36)
          .textFont({ size: uiFontSize(15) })
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg_card'))
          .borderRadius(UI_RADIUS_PILL)
          .id(this.searchInputId())
          .onAppear((): void => {
            setTimeout((): void => { focusControl.requestFocus(this.searchInputId()); }, 0);
          })
          .onChange((value: string) => this.updateSearchQuery(value))
        if (this.searchQuery.trim().length > 0) {
          Text(this.searchHits().length === 0
            ? '0/0'
            : `${this.searchActiveIndex + 1}/${this.searchHits().length}`)
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.chat_text_secondary'))
            .constraintSize({ minWidth: 32 })
            .textAlign(TextAlign.Center)
        }
        UiIconButton({ glyph: $r('sys.symbol.chevron_up'), label: '上一条搜索结果',
          actionEnabled: this.searchHits().length > 0, onAction: () => this.moveSearch(-1) })
        UiIconButton({ glyph: $r('sys.symbol.chevron_down'), label: '下一条搜索结果',
          actionEnabled: this.searchHits().length > 0, onAction: () => this.moveSearch(1) })
        this.taskIconButton($r('sys.symbol.xmark'), '关闭搜索', true, () => this.closeSearch())
      }
      .width('100%')
      .padding({ left: 12, right: 8, top: 6, bottom: 6 })
      if (this.searchPaging().visible) {
        Button(this.searchPaging().label)
          .fontSize(UI_FONT_ACTION_SMALL)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
          .padding({ left: 12, right: 12 })
          .borderRadius(UI_RADIUS_PILL)
          .backgroundColor(Color.Transparent)
          .enabled(this.searchPaging().enabled)
          .clickEffect(UI_CLICK_EFFECT)
          .onClick((): void => {
            if (this.questionReadingSection !== null) void this.loadOlderQuestionReading(true);
            else this.loadOlder(true);
          })
      }
    }
    .width('100%')
    .backgroundColor(this.paneSurface)
    .border({ width: { bottom: 1 }, color: { bottom: $r('app.color.chat_header_divider') } })
    .transition(uiRevealTransition())
  }

  private pendingQueueStatusText(item: PendingQueueBubble): string {
    if (item.phase === 'unsent') return this.v12String('v140_unsent_input');
    if (item.clientId === this.newSessionCreationClientId) {
      if (this.newSessionCreationStatus === 'waiting-connection') return '等待连接恢复后创建任务…';
      if (this.newSessionCreationStatus === 'running') return '正在创建任务…';
      if (this.newSessionCreationStatus === 'create-failed') return '任务创建失败';
    }
    if (item.phase === 'sending') return '正在发送…';
    if (item.phase === 'waiting') return '等待任务创建后发送…';
    if (item.phase === 'connection-waiting') return '等待连接恢复后发送…';
    if (item.phase === 'previous-waiting') return '等待上一条消息发送…';
    if (item.phase === 'settling') return '已发送，正在同步…';
    if (item.phase === 'editing') return '正在编辑';
    if (item.phase === 'queued' || item.phase === 'paused') {
      if (item.workdirMissing) return this.v12String('v171_workdirMissingStatus');
      if (item.hold === 'held' || item.hold === 'stop') return this.v12String('v142_automation_paused');
      if (item.hold === 'behind') return this.v12String('v142_queue_behind_stop', item.queueIndex);
    }
    if (item.phase === 'paused') return `队列 ${item.queueIndex} · 已暂停`;
    if (item.deliveryUnconfirmed) return this.v12String('v171_deliveryUnconfirmed');
    if (item.phase === 'failed') return '发送失败';
    return this.v12String('vh_queued');
  }

  private isCreateFailureBubble(item: PendingQueueBubble): boolean {
    return this.newSessionCreationStatus === 'create-failed'
      && this.newSessionCreationClientId.length > 0
      && item.clientId === this.newSessionCreationClientId;
  }

  private retryNewSessionCreation(): void {
    AppServices.instance.newSessionCreations.retry(this.sessionId);
  }

  private async returnNewSessionToEdit(): Promise<void> {
    if (!this.imageQueue.allSettled() || !this.fileQueue.allSettled()) {
      uiToast(this.getUIContext(), '请等待附件上传完成，或移除上传失败的附件');
      return;
    }
    const store = AppServices.instance.newSessionCreations;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const text = composerDocumentProjectedText(this.composerDocument);
    const images = this.imageQueue.readyImages();
    const files = this.fileQueue.readyFiles();
    this.leavingForCreationEdit = true;
    this.sending = true;
    this.getUIContext().getFocusController().clearFocus();
    const action = await store.returnToEdit(
      sessionId, text, images, files,
    );
    if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
    if (action === 'edit') {
      AppServices.instance.composerDrafts.clear(sessionId, deviceId);
      router.replaceUrl({
        url: 'pages/NewSessionPage',
        params: { deviceId: deviceId },
      });
      return;
    }
    this.leavingForCreationEdit = false;
    this.sending = false;
    if (action === 'resume') {
      uiToast(this.getUIContext(), '已找到电脑上的任务，正在继续发送首条消息');
    } else if (action === 'unknown') {
      uiToast(this.getUIContext(), '暂时无法确认任务状态，请稍后重试');
    }
  }




  private pendingLinkTokens(text: string): InlineToken[] {
    const source = new InlineToken();
    source.kind = 'text';
    source.value = text;
    const output: InlineToken[] = [];
    this.appendSentInlineTokens(source, output);
    return output;
  }

  @Builder
  pendingQueueBubble(item: PendingQueueBubble) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        if (item.phase === 'sending' || item.phase === 'settling' || item.phase === 'waiting') {
          LoadingProgress()
            .width(13)
            .height(13)
            .color($r('app.color.text_tertiary'))
        }
        if (item.hold === 'held' || item.hold === 'stop') {
          SymbolGlyph($r('sys.symbol.pause')).fontSize(uiFontSize(11)).fontColor([$r('app.color.text_tertiary')])
        }
        Text(this.pendingQueueStatusText(item))
          .fontSize(uiFontSize(11))
          .fontColor(item.phase === 'failed'
            ? $r('app.color.danger') : $r('app.color.text_tertiary'))
        Row().layoutWeight(1)
      }
      .width('100%')
      .visibility(this.localSendStatusHidden(item) ? Visibility.Hidden : Visibility.Visible)

      if (item.images.length > 0 || item.files.length > 0) {
        this.userBubbleAttachments(item.images, item.files, true)
      }

      if (item.text.length > 0) {
        Text() {
          ForEach(this.pendingLinkTokens(item.text), (token: InlineToken) => {
            if (token.kind === 'link' && parseSessionDeepLink(this.normalizedSessionLink(token.url)) !== null) {
              Span(this.sentInlineLinkLabel(token)).fontColor($r('app.color.accent'))
                .onClick(() => this.openUrl(this.normalizedSessionLink(token.url)))
            } else {
              Span(token.value)
            }
          })
        }
          .fontSize(readingFont(UI_FONT_CHAT_BODY, this.readingSize))
          .lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .maxLines(8)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      if (item.errorText.length > 0) {
        Text(outboxFailureText(item.errorText, (key: string): string => this.v12String(key)))
          .fontSize(uiFontSize(11))
          .fontColor($r('app.color.danger'))
          .maxLines(2)
          .width('100%')
      }

      if (this.isCreateFailureBubble(item) && this.recoveryFailureText().length > 0
        && this.recoveryFailureText() !== item.errorText) {
        Text(this.recoveryFailureText())
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(18))
          .fontColor(this.newSessionRecovery.failureKind === 'unknown'
            ? $r('app.color.text_secondary') : $r('app.color.danger'))
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      if (item.phase === 'failed' && !this.isCreateFailureBubble(item) && !item.deliveryRetryAllowed && !item.deliveryUnconfirmed) {
        Text(this.v12String(item.deliveryCheckAndRetry ? 'v166_delivery_unknown' : 'v132_delivery_unknown'))
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(18))
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
      }

      if (item.phase === 'unsent') {
        Row({ space: 8 }) {
          Blank().layoutWeight(1)
          TaskQueueInlineAction({ label: this.v12String('v132_delivery_retry'), symbol: $r('sys.symbol.arrow_clockwise'),
            cta: true, actionEnabled: !this.queueActionBlocked(),
            action: () => void this.mutateUnsentBubble(item, 'retry') })
          TaskQueueInlineAction({ label: this.v12String('v140_unsent_discard'), symbol: $r('sys.symbol.trash'),
            cta: false, actionEnabled: !this.queueActionBlocked(),
            action: () => void this.confirmPendingDelete(item) })
        }.width('100%')
      }
      if (item.phase === 'failed' && this.maintenanceEditId === item.clientId) {
        TextArea({ text: this.maintenanceText })
          .onChange((text: string) => { this.maintenanceText = text; })
        Row({ space: 12 }) {
          TaskQueueInlineAction({ label: '取消', symbol: $r('sys.symbol.xmark'), cta: false,
            actionEnabled: true, action: () => this.editMaintenance('') })
          TaskQueueInlineAction({ label: '保存', symbol: $r('sys.symbol.checkmark'), cta: true,
            actionEnabled: !!this.maintenanceText.trim() || item.images.length > 0 || item.files.length > 0,
            action: () => this.saveMaintenance() })
        }
      } else if (this.isCreateFailureBubble(item)
        || (!this.isCreationBlockingRemoteOps()
          && item.phase !== 'unsent' && (this.selectedQueueClientId === item.clientId || item.phase === 'failed'))) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End }) {
          if (this.isCreateFailureBubble(item)) {
            if (this.newSessionRecovery.canUseProjectDirectory) {
              TaskQueueInlineAction({ label: this.v12String('v143_ui_use_project_folder'), symbol: $r('sys.symbol.folder'),
                cta: true, actionEnabled: !this.queueBusy, action: () => this.useCreationProjectFolder() })
            }
            if (this.newSessionRecovery.canChangeModel) {
              TaskQueueInlineAction({ label: this.v12String('v143_ui_change_model'), symbol: $r('sys.symbol.square_stack_3d'),
                cta: !this.newSessionRecovery.canUseProjectDirectory, actionEnabled: !this.queueBusy,
                action: () => this.beginCreationModelChange() })
            }
            if (this.newSessionRecovery.canRetry) {
              TaskQueueInlineAction({ label: this.v12String('v143_ui_retry'), symbol: $r('sys.symbol.arrow_clockwise'),
                cta: !this.newSessionRecovery.canUseProjectDirectory && !this.newSessionRecovery.canChangeModel,
                actionEnabled: !this.queueBusy, action: () => this.retryNewSessionCreation() })
            }
            if (this.newSessionRecovery.canReturnToEdit) {
              TaskQueueInlineAction({ label: this.v12String('v143_ui_back_to_edit'), symbol: $r('sys.symbol.square_and_pencil'),
                cta: false, actionEnabled: !this.queueBusy, action: () => void this.returnNewSessionToEdit() })
            }
            if (this.newSessionRecovery.canDelete) {
              TaskQueueInlineAction({ label: this.v12String('v143_ui_delete'), symbol: $r('sys.symbol.trash'),
                cta: false, danger: true, actionEnabled: !this.queueBusy,
                action: () => void this.confirmDeleteFailedCreation() })
            }
          } else if (item.phase === 'failed') {
            if (AppServices.instance.inputQueue.maintenanceDraft(this.deviceId, this.sessionId, item.clientId) !== null) {
              TaskQueueInlineAction({ label: '编辑', symbol: $r('sys.symbol.square_and_pencil'), cta: false,
                actionEnabled: !this.queueBusy, action: () => this.editMaintenance(item.clientId) })
            }
            if (item.deliveryRetryAllowed || item.deliveryCheckAndRetry) {
              TaskQueueInlineAction({ label: this.v12String(item.deliveryUnconfirmed ? 'v171_deliveryRetry' : 'v132_delivery_retry'), symbol: $r('sys.symbol.arrow_clockwise'), cta: true,
                actionEnabled: !this.queueBusy, action: () => this.retryQueueItem(item.clientId) })
            } else {
              TaskQueueInlineAction({ label: this.v12String('v132_delivery_check'), symbol: $r('sys.symbol.arrow_clockwise'), cta: false,
                actionEnabled: !this.queueBusy, action: () => void this.recheckQueueDelivery(item.clientId) })
            }
          } else if ((item.phase === 'connection-waiting' || item.phase === 'previous-waiting') &&
            AppServices.instance.inputQueue.editableConnectionInput(this.deviceId, this.sessionId, item.clientId) !== undefined) {
            TaskQueueInlineAction({ label: '编辑', symbol: $r('sys.symbol.square_and_pencil'), cta: false,
              actionEnabled: !this.queueActionBlocked(), action: () => this.beginQueueEdit(item.clientId) })
          } else if (item.phase === 'queued' || item.phase === 'paused') {
            TaskQueueInlineAction({ label: '上移', symbol: $r('sys.symbol.chevron_up'), cta: false,
              actionEnabled: item.queueIndex > 1 && !this.remoteControlsUnavailable && !this.queueActionBlocked(), action: () => this.moveQueueItem(item.clientId, -1) })
            TaskQueueInlineAction({ label: '下移', symbol: $r('sys.symbol.chevron_down'), cta: false,
              actionEnabled: item.queueIndex < AppServices.instance.inputQueue
                .getProjection(this.sessionId, this.deviceId).pendingQueue.length
                && !this.remoteControlsUnavailable && !this.queueActionBlocked(), action: () => this.moveQueueItem(item.clientId, 1) })
            TaskQueueInlineAction({ label: '编辑', symbol: $r('sys.symbol.square_and_pencil'), cta: false,
              actionEnabled: !this.remoteControlsUnavailable && !this.queueActionBlocked(), action: () => this.beginQueueEdit(item.clientId) })
            if (item.hold === 'available' || item.hold === 'held') {
              TaskQueueInlineAction({ label: this.v12String(item.hold === 'held' ? 'v131_continue' : 'v142_automation_pause'),
                symbol: item.hold === 'held' ? $r('sys.symbol.play') : $r('sys.symbol.pause'), cta: false,
                actionEnabled: !this.remoteControlsUnavailable && !this.queueActionBlocked(), action: () => void this.changeQueueHold(item) })
            }
            TaskQueueInlineAction({ label: '插话', symbol: $r('sys.symbol.arrow_up'), cta: true,
              actionEnabled: item.hold !== 'held' && item.hold !== 'stop' && this.sessionStreaming && !this.queueExecutionPaused && !this.remoteControlsUnavailable && !this.queueActionBlocked(), action: () => this.steerQueueItem(item.clientId) })
          }
          if (!this.isCreateFailureBubble(item)) {
            TaskQueueInlineAction({ label: this.v12String(item.deliveryUnconfirmed ? 'v171_deliveryDelete' : 'v143_ui_delete_message'), symbol: $r('sys.symbol.trash'), cta: false, danger: true,
              actionEnabled: this.canDeletePendingInput(item),
              action: () => void this.confirmPendingDelete(item) })
          }
        }
        .width('100%')
        .transition(uiRevealTransition())
      }
    }
    .width(item.images.length > 0 || item.files.length > 0 ? this.userMessageBubbleMaxWidth() : '88%')
    .alignSelf(ItemAlign.End)
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: item.phase === 'failed'
      ? $r('app.color.danger') : $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(() => {
      if (!this.isCreationBlockingRemoteOps()
        && (item.phase === 'queued' || item.phase === 'paused')) {
        this.selectedQueueClientId = this.selectedQueueClientId === item.clientId ? '' : item.clientId;
      }
    })
  }

  @Builder
  queueStateBanner() {
    Column({ space: 8 }) {
      if (this.queueNetworkRecoveryWaiting.length > 0) {
        Row({ space: 8 }) {
          Text(this.queueNetworkRecoveryWaiting === 'remote-device'
          ? $r('app.string.v142_recovery_wait_device') : $r('app.string.v142_recovery_wait_network'))
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
          if (this.queueProjectionError.length > 0) {
            TaskQueueBannerAction({ label: this.v12String('v160_plugin_details'),
              actionEnabled: true, action: () => { this.waitDetailsExpanded = !this.waitDetailsExpanded; } })
          }
        }.width('100%')
      }
      if (this.queueProjectionError.length > 0) {
        if (this.usageLimitWaitState.visible) {
          Row({ space: 8 }) {
            Text(this.v12String('v132_usage_limit_resume',
              new Date(this.usageLimitWaitState.resumeAt).toLocaleString()))
              .fontSize(uiFontSize(12))
              .fontColor($r('app.color.text_secondary'))
              .layoutWeight(1)
            TaskQueueBannerAction({ label: this.v12String('v143_ui_change_model'),
              actionEnabled: !this.queueActionBlocked() && !this.routingBusy && !this.runtimeRouteLocked(),
              action: () => this.openComposerControlPopup('model') })
            TaskQueueBannerAction({ label: this.v12String('v160_plugin_details'),
              actionEnabled: true, action: () => { this.waitDetailsExpanded = !this.waitDetailsExpanded; } })
            if (this.usageLimitWaitState.cancelSupported) {
              TaskQueueBannerAction({ label: this.v12String('v132_usage_limit_cancel'),
                actionEnabled: this.usageLimitWaitState.canCancel && !this.queueActionBlocked(), action: () => { void this.cancelUsageLimitWait(); } })
            }
          }
          .width('100%')
        }
        if ((!this.usageLimitWaitState.visible && !this.queueNetworkRecoveryWaiting) || this.waitDetailsExpanded) {
          Text(this.queueProjectionError)
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(18))
            .fontColor($r('app.color.danger'))
            .width('100%')
          Row({ space: 8 }) {
            if (this.safetyStatus === 'refused') {
              TaskQueueBannerAction({ label: '换模型并重试', actionEnabled: !this.queueActionBlocked() && !this.contextRpcBusy
                && !this.routingBusy && !this.runtimeRouteLocked(), action: () => this.chooseSafetyModel() })
            } else if (this.queueChangeModel) {
              TaskQueueBannerAction({ label: this.v12String('v171_changeModel'),
                actionEnabled: !this.queueActionBlocked() && !this.contextRpcBusy && !this.routingBusy && !this.runtimeRouteLocked(),
                action: () => this.openComposerControlPopup('model') })
            } else if (this.queueCanContinueError && !this.sessionStreaming) {
              TaskQueueBannerAction({ label: this.v12String('v131_continue'),
                actionEnabled: !this.queueActionBlocked(), action: () => this.continueQueueError() })
            } else if (!this.queueContextOverflow() && (this.queueTailRecoveryAction.length === 0 || this.queueRetryAvailable())) {
              TaskQueueBannerAction({ label: this.v12String('v132_delivery_retry'),
                actionEnabled: this.queueRetryAvailable() && !this.queueActionBlocked(), action: () => this.retryQueueError() })
            }
            TaskQueueBannerAction({ label: '忽略错误',
              actionEnabled: !this.queueActionBlocked(), action: () => this.clearQueueError() })
          }
          .width('100%')
        }
      } else if (this.queueRetryAvailable() && !this.queueAbortPending && !this.queueCredentialWaiting && !this.queuePaused) {
        Row({ space: 8 }) {
          TaskQueueBannerAction({ label: this.v12String('v132_delivery_retry'),
            actionEnabled: !this.queueActionBlocked(), action: () => this.retryQueueError() })
        }.width('100%')
      } else if (this.queueCredentialWaiting) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(13)
            .height(13)
            .color($r('app.color.text_tertiary'))
          Text(this.queueCredentialBlockedCount > 0
            ? `正在等待 ${this.queueCredentialBlockedCount} 个任务完成凭证切换`
            : '正在等待电脑完成凭证切换')
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
        }
        .width('100%')
      } else if (this.queueAbortPending) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(13)
            .height(13)
            .color($r('app.color.text_tertiary'))
          Text('正在停止当前工作…')
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
        }
        .width('100%')
      } else if (this.heldQueueCount > 0) {
        Text(this.v12String('v165_queue_held_count', this.heldQueueCount))
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_secondary'))
      } else if (this.queuePauseBanner) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(uiFontSize(14))
            .fontColor([$r('app.color.text_secondary')])
          Text('待发送队列已暂停')
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
          if (this.queueRetryAvailable()) {
            TaskQueueBannerAction({ label: this.v12String('v132_delivery_retry'),
              actionEnabled: !this.queueActionBlocked(), action: () => this.retryQueueError() })
          }
          TaskQueueBannerAction({ label: '继续发送',
            actionEnabled: !this.queueActionBlocked(), action: () => this.resumeQueue() })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 12, right: 8, top: 8, bottom: 8 })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
  }

  @Builder
  sessionTailBanner() {
    if (this.tailPresentation() !== null) {
      Column({ space: 9 }) {
        Text(this.tailPresentation()?.guidance
            ? this.agentErrorGuidanceText(this.tailPresentation()?.guidance ?? '', this.tailPresentation()?.providerId ?? '',
              this.tailPresentation()?.text ?? '', this.tailPresentation()?.toolLoop) : this.tailPresentation()?.text ?? '')
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(18))
          .fontColor(this.tailPresentation()?.interrupted === true
            ? $r('app.color.text_secondary') : $r('app.color.danger'))
          .width('100%')
        Row({ space: 8 }) {
          if (this.tailPresentation()?.safetyRefusal && this.safetyStatus === 'refused') {
            TaskQueueBannerAction({ label: '换模型并重试', actionEnabled: !this.tailBannerBusy && !this.deviceDisabled
              && !this.contextRpcBusy && !this.routingBusy && !this.runtimeRouteLocked(), action: () => this.chooseSafetyModel() })
          } else if (this.tailPresentation()?.retryable === true || this.safetyStatus === 'switched'
            || this.tailPresentation()?.interrupted === true) {
            TaskQueueBannerAction({ label: this.tailPresentation()?.interrupted === true ? '继续任务' : '重试',
              actionEnabled: !this.tailBannerBusy && !this.deviceDisabled, action: () => this.continueSessionTail() })
          }
          TaskQueueBannerAction({ label: '忽略',
            actionEnabled: !this.tailBannerBusy && !this.deviceDisabled, action: () => this.dismissSessionTail() })
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .backgroundColor($r('app.color.bg_card'))
      .border({ width: 1, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_CONTAINER)
    }
  }

  private messageListTopGap(item: RenderItem): number {
    const index = this.items.findIndex((row: RenderItem): boolean => row.key === item.key);
    if (index <= 0) return this.hasOlderMessages ? 16 : 0;
    const previous = this.items[index - 1];
    return item.type === 'message' && (item as RenderMessageItem).kind === 'assistant'
      && previous.type === 'work_group' && !(previous as RenderWorkGroupItem).isStreaming
      && !this.isIn(this.expandedWorkGroups, previous.key) ? 6 : 16;
  }

  private followResizedTail(): void {
    if (this.listUntouched && this.followingLatest && !this.readingPosition.target && !this.restoreReadingPending) this.followLatestSoon();
  }

  private openingListIndex(): number {
    if (this.readingPosition.target) return 0;
    if (this.focusedMessageClientId) {
      const focused = this.messageRenderIndex(this.focusedMessageClientId);
      if (focused >= 0) return this.renderListIndex(focused);
    }
    if (this.readingPosition.anchor) {
      const anchor = this.renderItemIndexContainingAnchor(this.readingPosition.anchor);
      if (anchor >= 0) return this.renderListIndex(anchor);
    }
    return this.bottomSentinelListIndex();
  }

  private usesWideSinglePaneInsets(): boolean {
    return isWideSingleTaskPane(this.messageAreaWidth, this.splitConversationPane);
  }

  private splitFullScreenInputKeyboardVisible(): boolean {
    return this.splitConversationPane && this.fullScreenInput && this.paneKeyboardInset > 0;
  }

  private messageHorizontalPadding(): number {
    return this.usesWideSinglePaneInsets() ? UI_SPACE_PAGE : MESSAGE_LIST_HORIZONTAL_PADDING;
  }

  private messageFrameMaxWidth(): number {
    return this.splitConversationPane ? CHAT_SPLIT_STREAM_MAX_WIDTH : CHAT_SINGLE_PANE_MAX_WIDTH;
  }

  private composerFrameMaxWidth(): number {
    return this.splitConversationPane ? CHAT_COMPOSER_MAX_WIDTH : this.messageFrameMaxWidth();
  }

  private composerHorizontalPadding(full: boolean): number {
    return !full && this.usesWideSinglePaneInsets() ? this.messageHorizontalPadding() : UI_SPACE_GROUP;
  }

  private composerAccessoryWidth(): string {
    return `calc(100% - ${2 * this.composerHorizontalPadding(false)}vp)`;
  }

  private composerAccessoryMaxWidth(): number {
    return this.usesWideSinglePaneInsets()
      ? this.composerFrameMaxWidth() - 2 * UI_SPACE_PAGE : CHAT_SPLIT_INSET_MAX_WIDTH;
  }

  private reportStartupPosition(): void {
    if (!this.onStartupPositioned || !this.paneActive || this.messageAreaHeight <= 0) return;
    if (this.items.length || this.queueBubbles.length) {
      if (this.visibleEndIndex < this.bottomSentinelListIndex()) return;
    }
    this.onStartupPositioned();
    this.onStartupPositioned = undefined;
  }

  @Builder
  questionReadingList() {
    List({ scroller: this.questionReadingScroller, initialIndex: this.questionReadingStartIndex }) {
      if (this.questionReadingHasOlder) {
        ListItem() {
          UiActionButton({
            label: this.v12String(this.questionReadingLoading ? 'v143_ui_question_loading' : 'v166_question_reading_load_earlier'),
            actionEnabled: !this.questionReadingLoading,
            onAction: (): void => { void this.loadOlderQuestionReading(); },
          })
        }
      }
      LazyForEach(this.questionReadingData, (item: RenderItem) => {
        ListItem() {
          this.renderItem(item)
        }
        .backgroundColor((item.key === this.focusedSearchItemKey
          || (item.type === 'message' && this.renderItemContainsClientId(item, this.focusedMessageClientId)))
          ? $r('app.color.bg_chip') : Color.Transparent)
        .borderRadius(UI_RADIUS_CONTAINER)
        .margin({ top: UI_SPACE_PAGE })
      }, (item: RenderItem): string => this.renderItemNodeKey(item))
    }
    .width('100%')
    .height('100%')
    .padding({ left: this.messageHorizontalPadding(), right: this.messageHorizontalPadding(),
      top: CONVERSATION_LIST_TOP_INSET, bottom: UI_SPACE_PAGE })
    .clip(false)
    .id(this.sourceFocusNodeId(''))
    .cachedCount(3, true)
    .maintainVisibleContentPosition(true)
    .onScrollIndex((start: number, end: number, _center: number): void => {
      this.questionReadingVisibleStart = start;
      this.questionReadingVisibleEnd = end;
      this.attemptLoadNewerQuestionReading();
    })
    .onWillScroll((_offset: number, _state: ScrollState, source: ScrollSource): void => this.handleQuestionReadingScroll(source))
    .onDidScroll((offset: number, _state: ScrollState): void => {
      if (offset !== 0) this.questionReadingScrolledAt = Date.now();
      this.attemptLoadNewerQuestionReading();
    })
    .onScrollStop((): void => { this.questionReadingDragCounted = false; })
    .onTouch((event: TouchEvent): void => this.handleQuestionReadingTouch(event))
  }

  @Builder
  messageArea() {
    if (this.questionReadingSection !== null) {
      this.questionReadingList()
    } else if (this.items.length === 0 && this.queueBubbles.length === 0) {
      Column({ space: 8 }) {
        if (this.sideChatPending) {
          Blank()
        } else if (this.loadFailed) {
          Text('加载失败，请检查连接后重试')
            .fontSize(uiFontSize(12))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.danger'))
          Button('重试')
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_primary'))
            .height(32)
            .padding({ left: 12, right: 12 })
            .borderRadius(UI_RADIUS_PILL)
            .backgroundColor($r('app.color.bg_chip'))
            .clickEffect(UI_CLICK_EFFECT)
            .onClick(() => this.retryLoad())
        } else if (this.newSessionCreationStatus === 'running') {
          LoadingProgress()
            .width(14)
            .height(14)
            .color($r('app.color.text_tertiary'))
          Text('正在创建任务')
            .fontSize(uiFontSize(12))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_tertiary'))
        } else if (this.newSessionCreationStatus === 'create-failed') {
          Text(this.newSessionCreationError.length > 0
            ? this.newSessionCreationError : '任务创建失败，请返回编辑后重试')
            .fontSize(uiFontSize(12))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.danger'))
            .textAlign(TextAlign.Center)
        } else if (!this.initialLoadResolved && this.showInitialSync) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color($r('app.color.text_tertiary'))
          Text('正在同步')
            .fontSize(uiFontSize(12))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_tertiary'))
        } else if (this.initialLoadResolved) {
          Text('暂无消息')
            .fontSize(uiFontSize(12))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width('100%')
      .height('100%')
      .constraintSize({ minHeight: 168 })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    } else {
      List({ scroller: this.listScroller, initialIndex: this.openingListIndex() }) {
        if (this.hasOlderMessages) {
          ListItem() {
            Row({ space: 6 }) {
              if (this.loadingOlder) {
                LoadingProgress()
                  .width(14)
                  .height(14)
                  .color($r('app.color.text_tertiary'))
                Text('正在加载')
                  .fontSize(uiFontSize(12))
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_tertiary'))
              } else {
                Button('加载更早消息')
                  .fontSize(uiFontSize(12))
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_tertiary'))
                  .height(32)
                  .padding({ left: 12, right: 12 })
                  .borderRadius(UI_RADIUS_PILL)
                  .backgroundColor(Color.Transparent)
                  .clickEffect(UI_CLICK_EFFECT)
                  .onClick(() => this.loadOlder())
              }
            }
            .width('100%')
            .height(32)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
        }
        LazyForEach(this.messageDataSource, (item: RenderItem) => {
          ListItem() {
            this.renderItem(item)
          }
          .backgroundColor((item.key === this.focusedSearchItemKey
            || (item.type === 'message' && this.renderItemContainsClientId(item, this.focusedMessageClientId)))
            ? $r('app.color.bg_chip') : Color.Transparent)
          .borderRadius(UI_RADIUS_CONTAINER)
          .onSizeChange((oldSize: SizeOptions, size: SizeOptions) => {
            if (oldSize.height !== size.height) this.followResizedTail();
            if (oldSize.width === size.width && oldSize.height !== size.height && this.readingPosition.anchor &&
              this.renderAnchorKey(item, this.items) === this.readingPosition.anchor) this.updateReadingHeight();
          })
          .margin({ top: this.messageListTopGap(item) })
          .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_MOVE })
        }, (item: RenderItem) => this.renderItemNodeKey(item))
        if (this.hasQueueStateBanner()) {
          ListItem() {
            this.queueStateBanner()
          }
          .margin({ top: this.hasOlderMessages || this.items.length > 0 ? 16 : 0 })
        }
        if (this.tailPresentation() !== null) {
          ListItem() {
            this.sessionTailBanner()
          }
          .margin({ top: this.hasOlderMessages || this.items.length > 0 || this.hasQueueStateBanner() ? 16 : 0 })
        }
        ForEach(this.queueBubbles, (item: PendingQueueBubble, index: number) => {
          ListItem() {
            // ListItem 不是 Flex 容器，气泡自身的 alignSelf(End) 在这里不会稳定生效。
            // 待发送队列本质上仍是用户消息，显式用全宽行把它推到消息区右侧。
            Row() {
              this.pendingQueueBubble(item)
            }
            .width('100%')
            .justifyContent(FlexAlign.End)
          }
          .width('100%')
          .margin({ top: index > 0 || this.hasOlderMessages || this.items.length > 0
            || this.hasQueueStateBanner() || this.tailPresentation() !== null ? 16 : 0 })
        }, (item: PendingQueueBubble) => pendingQueueBubbleRenderKey(item)
          + JSON.stringify(item.images.map((ref: RemoteImageRef): string => ref.url))
          + JSON.stringify(item.files.map((file: RemoteSerializedAttachment): string =>
            JSON.stringify([file.id, file.path, file.url, file.name]))))
        // 稳定尾锚不能复用正在流式增高的消息节点，否则 ArkUI 重测同一项时会
        // 把 scrollToIndex 的旧几何解释成历史位置，造成每次新内容都反向跳动。
        ListItem() {
          Row()
            .width('100%')
            .height(1)
        }
        .margin({ top: this.splitFullScreenInputKeyboardVisible() ? 0 : UI_SPACE_PAGE })
      }
      .width('100%')
      .height('100%')
      .padding({
        left: this.messageHorizontalPadding(),
        right: this.messageHorizontalPadding(),
        top: CONVERSATION_LIST_TOP_INSET,
        bottom: 16,
      })
      .clip(false)
      .id(this.sourceFocusNodeId(''))
      .cachedCount(3, true)
      .maintainVisibleContentPosition(true)
      .onAppear((): void => {
        this.mountReadingList();
        if (this.openingAtBottom) this.followLatestSoon();
        this.syncTaskRead();
        if (this.sendTail.active) this.followLatestSoon();
      })
      .onDisAppear((): void => { this.readMessageListMounted = false; this.taskReadDwell.stop(); })
      .onScrollIndex((start: number, end: number, _center: number) => {
        if (!this.paneActive) return;
        this.visibleStartIndex = start;
        if (this.widthAnchorPending) {
          this.widthAnchorPending = false;
          this.restoreWidthAnchor(this.messageAreaWidth, false);
        }
        this.visibleEndIndex = end;
        this.reportStartupPosition();
        if (this.initialScrollSettling && this.initialScrolled && this.followingLatest && !this.listTouchActive &&
          !this.readingPosition.target && !this.restoreReadingPending && end < this.bottomSentinelListIndex()) this.followLatestSoon();
        if (this.initialScrolled && this.followingLatest && end >= this.bottomSentinelListIndex()) this.initialScrollSettling = false;
        if (this.listTouchPushedUp && end >= this.bottomSentinelListIndex()) {
          this.followingLatest = true;
          this.hasNewMessages = false;
        }
        this.attemptAutoLoadEarlier();
      })
      .onScrollStop((): void => {
        if (this.paneActive && !this.paneResumePending && !this.widthAnchorPending) this.saveReadingPosition();
      })
      .onWillScroll((_offset: number, state: ScrollState, source: ScrollSource) => {
        if (this.paneActive) this.handleReadingScroll(state, source);
      })
      .onDidScroll((_scrollOffset: number, _scrollState: ScrollState) => {
        if (!this.paneActive) return;
        this.attemptAutoLoadEarlier();
      })
      .onTouch((event: TouchEvent) => {
        this.handleListTouch(event);
      })
      .onReachStart(() => {
        if (!this.paneActive) return;
        this.attemptAutoLoadEarlier();
      })
    }
  }

  /** Mobile 同款 Composer：活动状态独立于 50vp 输入胶囊，焦点态再展开为卡片。 */
  @Builder
  composerPalettePanel() {
    Column({ space: 2 }) {
      Row({ space: 8 }) {
        SymbolGlyph(this.composerPaletteMode === 'slash'
          ? $r('sys.symbol.list_bullet') : $r('sys.symbol.at'))
          .fontSize(uiFontSize(14))
          .fontColor([$r('app.color.text_secondary')])
        Text(this.composerPaletteMode === 'slash' ? '命令与技能' : '文件、目录与 Agent')
          .fontSize(uiFontSize(12))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .layoutWeight(1)
        if (this.composerPaletteLoading) {
          LoadingProgress().width(14).height(14).color($r('app.color.accent'))
        }
      }
      .width('100%')
      .height(30)
      .padding({ left: 12, right: 12 })

      if (!this.composerPaletteLoading && this.composerPaletteItems.length === 0) {
        Text(this.composerPaletteMode === 'slash' ? '没有匹配的命令' : '没有匹配的资源')
          .fontSize(uiFontSize(13))
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .padding({ left: 12, right: 12, top: 10, bottom: 12 })
      } else {
        List({ space: 0 }) {
          ForEach(this.composerPaletteItems, (item: ComposerPaletteItem) => {
            ListItem() {
              Row({ space: 10 }) {
                Text(this.composerPaletteMode === 'slash' ? `/${item.name}` : item.name)
                  .fontSize(uiFontSize(14))
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .constraintSize({ minWidth: 92 })
                Text(item.description.length > 0 ? item.description : item.relPath)
                  .fontSize(uiFontSize(12))
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
              .width('100%')
              .height(42)
              .padding({ left: 12, right: 12 })
              .clickEffect(UI_LIST_CLICK_EFFECT)
              .onClick(() => this.selectComposerPaletteItem(item))
            }
          }, (item: ComposerPaletteItem) => `${item.kind}:${item.name}:${item.relPath}`)
        }
        .width('100%')
        .constraintSize({ maxHeight: this.fullScreenInput && this.paneKeyboardInset > 0 ? 96 : 220 })
      }
    }
    .width(this.composerAccessoryWidth())
    .constraintSize({ maxWidth: this.composerAccessoryMaxWidth() })
    .alignSelf(ItemAlign.Center)
    .margin({ left: this.usesWideSinglePaneInsets() ? 0 : UI_SPACE_GROUP,
      right: this.usesWideSinglePaneInsets() ? 0 : UI_SPACE_GROUP, top: 4 })
    .backgroundColor($r('app.color.task_list_menu_surface'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .transition(uiRevealTransition())
  }

  @Builder
  messageEditBanner() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.square_and_pencil'))
        .fontSize(uiFontSize(14))
        .fontColor([$r('app.color.text_secondary')])
      Column({ space: 2 }) {
        Text(this.v12String('v135_edit_editing'))
          .fontSize(uiFontSize(13))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        if (this.messageEditHintText().length > 0) {
          Text(this.messageEditHintText())
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(17))
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Button() {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(uiFontSize(14))
          .fontColor([$r('app.color.text_secondary')])
      }
      .type(ButtonType.Circle)
      .width(44)
      .height(44)
      .backgroundColor(Color.Transparent)
      .enabled(!this.messageEditSubmitting)
      .accessibilityText(this.v12String('v135_edit_discard'))
      .onClick(() => this.cancelMessageEdit())
    }
    .width(this.composerAccessoryWidth())
    .constraintSize({ maxWidth: this.composerAccessoryMaxWidth() })
    .alignSelf(ItemAlign.Center)
    .padding({ left: 12 })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
  }

  @Builder
  composerBar() {
    Column({ space: 4 }) {
      if (this.callAvailable) {
        VoiceCallEntry({ target: this.callTarget(), available: this.paneActive && !this.deviceDisabled
          && !this.sending && !this.editingMessageClientId && !this.editingQueueClientId && !this.messageEditSubmitting
          && !this.moveReadOnlyNotice && !this.sideChatClosed })
      }
      if (this.editingMessageClientId.length > 0) {
        this.messageEditBanner()
      } else if (this.editingQueueClientId.length > 0) {
        UiIconButton({ glyph: $r('sys.symbol.xmark'), label: this.v12String('v135_edit_discard'),
          actionEnabled: !this.sending, onAction: () => this.cancelQueueEdit() })
          .alignSelf(ItemAlign.End)
      }
      if (!this.fullScreenInput) { this.composerModelHint() }
      if (this.teammate !== undefined && this.sessionStreaming && this.pendingInteractions.length === 0
        && !this.items.some((item: RenderItem) =>
          item.type === 'work_group' && (item as RenderWorkGroupItem).isStreaming)) {
        Row({ space: 8 }) {
          TeammateAvatar({ teammate: this.teammate, online: this.teammateOnline, diameter: 28 })
          LoadingProgress().width(12).height(12).color($r('app.color.text_tertiary'))
          Text($r('app.string.v138_teammate_thinking'))
            .fontSize(uiFontSize(12)).fontColor($r('app.color.chat_text_secondary'))
        }
        .width('100%').padding({ left: 12, right: 12, top: 4, bottom: 4 })
      }
      if (this.incomingBlocked && !this.incomingImportBusy && !this.sending) {
        UiActionButton({ label: this.v12String('incoming_share_resume'),
          onAction: (): void => { if (!this.incomingDraftRestored) this.restoreComposerDraft(); else void this.consumeIncomingShare(); } })
      }
      if (!this.fullScreenInput) { this.sessionEditor(false) }
    }
    .width('100%')
  }

  @Builder
  composerImageViewer() {
    if (this.previewImages.length > 0) {
      ImageViewer({
        sources: $previewResolved,
        failures: $previewFailures,
        onPage: (index: number) => this.loadPreview(index),
        onRetry: (index: number) => this.retryImage(this.previewImages[index], this.previewRefs[index]),
        imageIndex: this.previewStart,
        onClose: (): void => this.closeImagePreview(),
      })
      .zIndex(99)
      .transition(uiOverlayTransition())
    }
  }

  @Builder
  composerError() {
    if (this.error.length > 0) {
      Text(this.error)
        .fontSize(uiFontSize(12))
        .fontColor($r('app.color.danger'))
        .width('100%')
        .constraintSize({ maxWidth: this.messageFrameMaxWidth() })
        .alignSelf(ItemAlign.Center)
        .padding({ left: 16, right: 16, top: 4 })
    }
  }

  @Builder
  composerModelHint() {
    if (this.composerNeedsModelReselection()
      && (this.composerSurfaceVisible || this.composerFocused || composerDocumentHasContent(this.composerDocument)
        || this.composerImages.length > 0 || this.composerFiles.length > 0)) {
      Text(this.v12String('v132_model_reselection_required'))
        .fontSize(uiFontSize(12))
        .lineHeight(uiLineHeight(18))
        .fontColor($r('app.color.danger'))
        .width(this.composerAccessoryWidth())
        .constraintSize({ maxWidth: this.usesWideSinglePaneInsets() ? this.composerAccessoryMaxWidth() : '100%' })
        .alignSelf(ItemAlign.Center)
    }
  }

  @LocalBuilder
  fullScreenEditor() {
    Stack() {
      Column() {
        this.composerError()
        this.composerModelHint()
        if (pendingInteractionsBlockRemoteComposer(this.pendingInteractions)) {
          Text($r('app.string.v163_composer_pending')).fontSize(UI_FONT_SECONDARY)
            .fontColor($r('app.color.text_secondary')).padding(UI_SPACE_INLINE)
        } else if (this.composerPaletteMode.length > 0) {
          this.composerPalettePanel()
        }
        Column() { this.sessionEditor(true) }.width('100%').layoutWeight(1)
      }.width('100%').height('100%')
      this.composerControlsSheet()
      if (this.teamInEditor) { this.teamPaneSheet() }
      this.composerImageViewer()
    }.width('100%').height('100%')
  }

  @Builder
  sessionEditor(full: boolean) {
      ConversationComposer({
        fullScreen: full,
        keyboardInset: full ? this.paneKeyboardInset : 0,
        onOpenFullScreen: full ? undefined : this.onOpenFullScreen,
        inputGeneration: this.inputGeneration,
        acceptsInput: (generation: number): boolean => this.inputSession.accepts(generation),
        voiceAvailable: voiceInputVisible(AppServices.instance.auth.isLoggedIn, this.voiceInputEnabled),
        voiceEndCueAllowed: this.voiceEndCueAllowed,
        voicePhase: this.voiceAskId ? VoicePhase.Idle : this.voicePhase,
        voiceElapsedMs: this.voiceElapsedMs,
        voicePermissionDenied: !this.voiceAskId && this.voicePermissionDenied,
        canRetryVoice: this.canRetryVoice,
        canUndoVoice: this.canUndoVoice,
        onRetryVoice: (): void => { this.voiceRun.retryFailed(); },
        onUndoVoice: (): void => { this.voiceRun.undoRefinement(); },
        onVoiceStart: () => this.startComposerVoice(),
        onVoiceStop: (send?: boolean) => { if (!this.voiceAskId) this.voiceRun.stop(send); },
        onInterruptVoice: (preserve?: boolean) => { if (!this.voiceAskId) this.cancelPageVoice(preserve); },
        voicePreview: this.voiceAskId ? undefined : this.voicePreview,
        pickerWindowHeight: this.interactionViewportHeight + this.paneKeyboardInset,
        editorViewportHeight: this.composerEditorViewport,
        sendCollapseRevision: this.composerSendCollapseRevision,
        input: this.input,
        focused: this.composerFocused,
        surfaceExpanded: this.composerSurfaceVisible,
        images: this.composerImages,
        files: this.composerFiles,
        atoms: composerAtomPresentations(this.composerDocument),
        sending: this.sending,
        streaming: this.sessionStreaming && !this.queuePaused,
        hasContent: this.hasComposerContent(),
        canSend: this.canSend(!this.voiceAskId && this.voicePreview !== undefined),
        composerEnabled: this.composerEnabledForInput(),
        remoteControlsEnabled: !this.remoteControlsUnavailable,
        pickingImages: this.pickingImages,
        pickingFiles: this.pickingFiles,
        contextBusy: this.contextRpcBusy,
        toolbarReady: this.composerToolbarReady,
        runtimeRouteLocked: this.modelEntryLocked(),
        hasPermissionOptions: this.permissionOptions.length > 0 || this.catalogExpired,
        hasAgentOptions: supportsSessionAgentSwitch(this.session(), this.sessionAgentSwitchSupported),
        hasModelOptions: (this.runtimeRouteLocked() || this.visibleModelOptions().length > 0
          || this.canSwitchSessionAgent() || this.catalogExpired)
          && this.currentModelLabel().length > 0,
        permissionMode: this.effectivePermissionMode(),
        permissionLabel: this.currentPermissionModeLabel(),
        planModeEnabled: this.planModeEnabled,
        agentLabel: modelAgentLabel(this.composerEngineKind()),
        agentKind: this.composerEngineKind(),
        pluginEngine: isPluginEngineSession(this.composerEngineKind(), this.composerEngineProvider()),
        pluginEngineIcon: this.composerPluginIcon(),
        stopEnabled: !this.remoteControlsUnavailable && !this.queueActionBlocked(),
        modelLabel: pendingSessionModelLabel(this.currentModelLabel(), this.pendingAgentSwitchIntent,
          this.v12String('v139_model_pending_send'), this.pendingModelLabel()),
        effortLabel: this.pendingAgentSwitchIntent === null ? this.currentModelEffortLabel() : '',
        teamCount: this.teamPillCount(),
        onTeam: (): void => this.openTeam(full),
        showAddButton: true,
        showStreamingStatus: false,
        floatingGlass: !full,
        maxContentWidth: this.composerFrameMaxWidth(),
        horizontalPadding: this.composerHorizontalPadding(full),
        floatingBottomInset: this.paneComposerBottomInset,
        inputId: this.composerInputId,
        inputController: this.splitInputController,
        keyboardOnFocus: this.splitInputKeyboardOnFocus,
        onSelectionChange: (start: number, end: number): void => {
          this.voiceStartText = this.input;
          this.voiceSelectionStart = start;
          this.voiceSelectionEnd = end;
          this.splitSelectionStart = Math.max(0, start);
          this.splitSelectionEnd = Math.max(this.splitSelectionStart, end);
        },
        onInputReady: (): void => {
          if (full && this.focusFullScreenInput && this.paneActive) {
            this.focusFullScreenInput = false;
            const start = this.splitSelectionStart;
            const end = this.splitSelectionEnd;
            if (focusControl.requestFocus(this.composerInputId)) {
              this.splitInputController.setTextSelection(start, end);
            }
          }
          if (this.splitFocus !== undefined && this.splitFocus !== this.restoredSplitFocus) {
            this.splitInputReady = true;
            this.tryRestoreSplitFocus();
          }
        },
        onInputTouch: (): void => { this.splitInputKeyboardOnFocus = true; },
        onComposingChange: (composing: boolean, preview?: string): void => {
          this.draftComposing = composing;
          this.composerPreview = preview;
        },
        onInputChange: (value: string): void => {
          if (this.leavingForCreationEdit) return;
          this.applyComposerTextChange(value);
          this.syncedDraft?.resume();
        },
        onFocusChange: (focused: boolean): void => {
          this.handleComposerFocusChange(focused);
          if (!focused) this.syncedDraft?.resume();
        },
        onAdd: (): void => this.openContextSheet(),
        onPermission: (): void => this.openComposerControlPopup('permission'),
        onAgent: (): void => this.openComposerControlPopup('agent'),
        onModel: (): void => this.openComposerControlPopup('model'),
        onPlanToggle: (): void => {
          void this.togglePlanMode();
        },
        onExpand: (): void => this.expandComposerForEditing(true),
        onSend: (): void => this.submitComposer(),
        onAbort: (): void => this.abort(),
        onAnnotateImage: (draftId: string, path: string): boolean => this.replaceMarkedImage(draftId, path),
        onPreviewImage: (image: ComposerImage): void => {
          if (image.status !== 'ready' || image.uri.length === 0) return;
          const ready = this.composerImages.filter((item: ComposerImage) => item.status === 'ready' && item.uri.length > 0);
          this.showGallery(ready.map((item: ComposerImage) => composerImageSource(item.uri)),
            ready.findIndex((item: ComposerImage) => item.localId === image.localId));
        },
        onRemoveImage: (localId: string): void => this.removeIncomingAttachment(localId, true),
        onRetryImage: (localId: string): void => this.imageQueue.retry(localId),
        onRemoveFile: (localId: string): void => this.removeIncomingAttachment(localId, false),
        onRetryFile: (localId: string): void => this.fileQueue.retry(localId),
        resolveDraftFile: async (file: ComposerFile): Promise<DraftFileSource> => {
          const ref = file.ref;
          if (!ref) throw new Error('ATTACHMENT_UNAVAILABLE');
          const url = await this.resolveDownloadableUrl(ref.url || ref.path, ref.mimeType, false);
          if (!url) throw new Error('ATTACHMENT_UNAVAILABLE');
          return { url, mimeType: ref.mimeType, size: ref.size };
        },
        onRemoveAtom: (atom: ComposerAtomPresentation): void => {
          this.setComposerDocument(removeComposerNode(this.composerDocument, atom.index));
        },
      })
  }

  @Builder
  contextSheet() {
    ConversationContextSheet({
      title: this.contextSheetPage === 'goal' ? '目标模式' : this.contextSheetPage === 'permission' ? '权限模式'
        : this.contextSheetPage === 'agent' ? '引擎' : this.contextSheetPage === 'model' ? '模型' : $r('app.string.conversation_context_title'),
      nested: this.contextSheetPage !== 'main',
      onBack: (): void => {
        if (this.contextSheetPage === 'goal') uiAnimateState(this.getUIContext(), () => { this.contextSheetPage = 'main'; });
        else if (this.contextSheetPage === 'model') this.returnToComposerAfterModelSheet();
        else this.closeContextSheet();
      },
      onClose: (): void => this.closeContextSheet(),
      content: (): void => this.contextSheetContent(),
    })
  }

  @Builder
  contextSheetContent() {
    if (this.contextSheetPage === 'goal') {
      this.goalContextView()
    } else if (this.contextSheetPage === 'permission') {
      this.permissionContextView()
    } else if (this.contextSheetPage === 'agent') {
      this.agentContextView()
    } else if (this.contextSheetPage === 'model') {
      this.modelContextView()
    } else {
      this.contextMainView()
    }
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
            .clickEffect(UI_CLICK_EFFECT)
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
                .lineHeight(uiLineHeight(22))
                .fontColor($r('app.color.text_primary'))
              Text('先生成计划，确认后再执行')
                .fontSize(uiFontSize(12))
                .lineHeight(uiLineHeight(18))
                .fontColor($r('app.color.text_tertiary'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Toggle({ type: ToggleType.Switch, isOn: this.planModeEnabled })
              .enabled(!this.contextRpcBusy && !this.remoteControlsUnavailable)
              .onChange(() => {
                void this.togglePlanMode();
              })
          }
          .width('100%')
          .constraintSize({ minHeight: 64 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        }
        Divider().strokeWidth(0.5).color($r('app.color.border')).margin({ left: 64 })
        this.contextActionRow(
          $r('sys.symbol.flag'),
          '目标模式',
          this.goalState === null ? '让 Cindy 持续推进一个目标' : this.goalStatusText(this.goalState.status),
          () => {
            if (this.goalState === null && this.goalObjective.trim().length === 0) {
              this.goalObjective = this.input;
            }
            if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
            this.contextSheetPage = 'goal';
            void AppServices.instance.goals.refresh(this.deviceId, this.sessionId);
          },
        )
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
        ModelProviderGroupHeading({ title: this.v12String('composer_picker_permission') })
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
      ForEach(this.permissionOptions, (option: ComposerChoiceOption, index: number) => {
        if (glass && index > 0) GlassListDivider()
        Row({ space: 8 }) {
          SymbolGlyph(composerPermissionSymbol(option.id))
            .fontSize(uiFontSize(16))
            .fontColor([composerPermissionTint(option.id)])
            .width(24)
          Column({ space: 1 }) {
            Text(option.label)
              .fontSize(UI_FONT_LIST_TITLE)
              .fontWeight(option.id === this.effectivePermissionMode()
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
          if (option.id === this.effectivePermissionMode()) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(uiFontSize(18))
              .fontColor([$r('app.color.accent')])
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .padding({ left: 12, right: 12, top: 4, bottom: 4 })
        .backgroundColor(glass ? surfaceSelectionFill(option.id === this.effectivePermissionMode())
          : option.id === this.effectivePermissionMode() ? $r('app.color.bg_chip') : Color.Transparent)
        .borderRadius(UI_RADIUS_CONTROL)
        .opacity(this.contextRpcBusy || this.remoteControlsUnavailable ? 0.55 : 1)
        .enabled(!this.contextRpcBusy && !this.remoteControlsUnavailable)
        .clickEffect(UI_LIST_CLICK_EFFECT)
        .focusable(true)
        .accessibilityGroup(true)
        .accessibilitySelected(option.id === this.effectivePermissionMode())
        .onClick(() => this.requestPermissionMode(option))
      }, (option: ComposerChoiceOption) => option.id)
  }

  @Builder
  modelAgentMark(kind: string, active: boolean) {
    Text(kind === 'claude-code' ? '♟' : kind === 'codex' ? '✣' : 'π')
      .fontSize(uiFontSize(kind === 'pi' ? 20 : 18))
      .fontWeight(FontWeight.Medium)
      .fontColor(active ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary'))
      .width(24)
      .height(24)
      .textAlign(TextAlign.Center)
  }

  @Builder
  modelProviderMark(option: ComposerModelOption) {
    if (modelProviderKind(option) === 'claude') {
      Text('♟')
        .fontSize(uiFontSize(22))
        .fontColor($r('app.color.text_secondary'))
        .width(30)
        .height(30)
        .textAlign(TextAlign.Center)
    } else if (modelProviderKind(option) === 'deepseek') {
      Text('◉')
        .fontSize(uiFontSize(22))
        .fontColor($r('app.color.text_secondary'))
        .width(30)
        .height(30)
        .textAlign(TextAlign.Center)
    } else if (modelProviderKind(option) === 'openai') {
      Text('✣')
        .fontSize(uiFontSize(21))
        .fontColor($r('app.color.text_secondary'))
        .width(30)
        .height(30)
        .textAlign(TextAlign.Center)
    } else {
      Stack({ alignContent: Alignment.Center }) {
          Text(option.providerName.length > 0
          ? option.providerName.charAt(0).toUpperCase()
          : 'S')
          .fontSize(uiFontSize(16))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
      }
      .width(30)
      .height(30)
      .border({ width: 2, color: $r('app.color.text_secondary') })
      .borderRadius(15)
    }
  }

  @Builder
  agentContextView(glass: boolean = false) {
    Column({ space: 2 }) {
      ForEach(MODEL_AGENT_KINDS, (kind: string, index: number) => {
        if (glass && index > 0) GlassListDivider()
        Row({ space: 10 }) {
          this.modelAgentMark(kind, false)
          Text(modelAgentLabel(kind))
            .fontSize(uiFontSize(16))
            .fontWeight(this.modelAgentIsActive(kind) ? FontWeight.Medium : FontWeight.Normal)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
          if (this.modelAgentIsActive(kind)) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(uiFontSize(18))
              .fontColor([$r('app.color.chat_cta')])
          }
        }
        .width('100%')
        .height(48)
        .padding({ left: 14, right: 14 })
        .backgroundColor(glass ? surfaceSelectionFill(this.modelAgentIsActive(kind))
          : this.modelAgentIsActive(kind) ? $r('app.color.bg_chip') : Color.Transparent)
        .borderRadius(UI_RADIUS_CONTROL)
        .enabled(!this.contextRpcBusy && !this.remoteControlsUnavailable
          && (this.modelAgentIsActive(kind) || this.canSwitchSessionAgent()))
        .clickEffect(UI_LIST_CLICK_EFFECT)
        .onClick(() => {
          void this.selectComposerAgent(kind);
        })
      }, (kind: string) => kind)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 18 })
  }

  private pickerProviderTitle(group: ComposerModelGroup | undefined): string {
    if (group === undefined) return '';
    if (group.key === 'picker:favorites') return group.name;
    const option = group.options[0];
    return option?.pickerProviderTitle || option?.providerName || group.name;
  }

  private pickerProviderComputer(group: ComposerModelGroup): string {
    const option = group.options[0];
    if (option === undefined || group.key === 'picker:favorites') return '';
    const id = option.agentDeviceId || this.deviceId;
    return option.agentDeviceName || AppServices.instance.tasks.deviceList.find(
      (device: PresenceSnapshot): boolean => device.deviceId === id)?.deviceName || '';
  }

  @Builder
  modelProviderGroup(group: ComposerModelGroup) {
    Column() {
    ModelProviderGroupHeading({ title: this.pickerProviderTitle(group),
      account: group.key !== 'picker:favorites' ? group.options[0]?.pickerProviderAccount ?? '' : '',
      computer: this.pickerProviderComputer(group) })
    GlassCard() {
      ForEach(group.options, (option: ComposerModelOption, index: number) => {
        if (index > 0) {
          GlassListDivider()
        }
        ModelPickerListRow({
          versionWarning: (option.pickerHarness || this.composerAgentKind()) === 'claude-code' && option.agentDeviceId !== this.deviceId
            ? versionNotice(AppServices.instance.tasks.deviceList, this.deviceId, option.agentDeviceId,
              this.v12String('v171_remoteModelVersions')) : '',
          modelName: option.label, contextUnverified: option.piContextUnverified, providerName: option.providerName, providerKind: modelProviderKind(option),
          remote: !!option.agentDeviceId && option.agentDeviceId !== this.deviceId,
          harness: option.pickerHarness || this.composerAgentKind(),
          effort: this.modelRowEffortLabel(option),
          effortChoices: option.pickerConfigurationId ? [] : this.modelRowChoices(option),
          effortEnabled: !this.remoteControlsUnavailable && !option.pickerConfigurationId && this.pickerRowEffortConfigurable(option),
          showFavorite: true,
          favorite: this.pickerRowFavorite(option),
          favoriteEnabled: this.pickerRowFavoriteEnabled(option),
          selected: this.modelOptionIsCurrent(option) && (!option.pickerHarness || option.pickerHarness === this.composerAgentKind())
            && (!option.pickerConfigurationId || (option.pickerEffort === this.modelEffortForRow(option)
              && option.pickerFast === this.modelFastForRow(option))),
          available: !(this.contextRpcBusy || this.remoteControlsUnavailable || this.runtimeRouteLocked()) && (!option.suspended || this.modelOptionIsCurrent(option))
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
      }, (option: ComposerModelOption) => composerModelKey(option) + ':' + option.pickerHarness + ':' + option.pickerConfigurationId)

    }
    }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
  }

  @Builder
  modelOptionRow(option: ComposerModelOption) {
    ComposerModelOptionRow({
      label: option.label,
      providerKind: modelProviderKind(option),
      providerInitial: option.providerName.length > 0
        ? option.providerName.charAt(0).toUpperCase() : 'S',
      selected: this.modelOptionIsCurrent(option),
      subscription: option.subscription,
      paymentRequired: option.availability === 'requires_payment',
      disabled: this.contextRpcBusy || this.remoteControlsUnavailable || this.runtimeRouteLocked()
        || (option.suspended && !this.modelOptionIsCurrent(option)),
      quotaLine: modelQuotaLine(option, this.deviceId, this.modelQuotaValues, Date.now(), modelQuotaCopy(this.getUIContext().getHostContext())),
      effortIds: option.efforts,
      selectedEffort: this.modelEffortForRow(option),
      effortPickerOpen: this.modelEffortPickerKey === composerModelKey(option),
      fastModeVisible: this.visibleFastModeCapability() && option.supportsFastMode,
      fastModeOn: this.modelFastForRow(option),
      ultrafastAvailable: this.modelRowSupportsUltrafast(option),
      fastSpeed: this.modelSpeedForRow(option),
      effortLabel: (effort: string): string => {
        return option.effortDisplayNames[effort] ?? this.effortOptionLabel(effort, effort);
      },
      onSelect: (): void => {
        operationHaptic('selection');
        void this.selectComposerModel(option);
      },
      onToggleEffortPicker: (): void => {
        const key = composerModelKey(option);
        this.modelEffortPickerKey = this.modelEffortPickerKey === key ? '' : key;
      },
      onSelectEffort: (effort: string): void => this.setModelRowEffortById(option, effort),
      onFastModeChange: (enabled: boolean): void => this.setModelRowFast(option, enabled),
      onSpeedChange: (speed: string): void => this.setModelRowSpeed(option, speed),
      onSelectedArea: (area: Area): void => this.positionSelectedModel(area),
    })
  }

  private async pickOtherHarnessModel(option: ComposerModelOption): Promise<void> {
    if (option.pickerHarness && option.pickerHarness !== this.composerAgentKind()
      && (!this.canSwitchSessionAgent() || !await this.browseModelAgent(option.pickerHarness))) return;
    await this.selectComposerModel(option);
  }


  private async pickTaskPlugin(engine: PluginEngine, model: PluginEngineModel): Promise<void> {
    if (engine.availability !== 'available' || !this.canSwitchSessionAgent()) return;
    const option = new ComposerModelOption();
    option.id = model.id;
    option.label = model.label;
    option.efforts = model.efforts;
    option.providerId = engine.providerId;
    option.pickerHarness = 'acp';
    option.agentDeviceId = engine.deviceId;
    option.agentDeviceName = engine.deviceName;
    await this.selectComposerModel(option);
  }

  private pickerPluginEngines(): PluginEngine[] {
    const app = AppServices.instance;
    const rows = pickerEngines(this.pickerPluginRows, this.pickerAllOptions());
    const target = this.nextAgentDeviceId();
    if (app.client.hasScopedPeer(this.deviceId) || this.session()?.agentDeviceId || (target && target !== this.deviceId)) return rows;
    return rows.concat(app.pluginEngines.boundEngines(this.deviceId));
  }

  private filteredPickerPluginRows(): PluginEngine[] {
    const query = this.pickerModelSearch.trim().toLowerCase();
    return filterPluginsBySource(this.pickerPluginEngines(), this.pickerEffectiveSource(), this.deviceId).filter((engine: PluginEngine): boolean =>
      engine.name.toLowerCase().includes(query) || engine.providerId.toLowerCase().includes(query)
      || engine.deviceName.toLowerCase().includes(query) || engine.models.some((model: PluginEngineModel): boolean =>
        model.label.toLowerCase().includes(query) || model.id.toLowerCase().includes(query)));
  }

  @Builder
  pickerPluginSections() {
    ForEach(this.filteredPickerPluginRows(), (engine: PluginEngine) => {
      Column() {
      UiListGroup({ heading: engine.deviceName ? engine.name + ' · ' + engine.deviceName : engine.name }) {
        if (engine.availability !== 'available') {
          Text(engine.availabilityMessage || '此电脑上的引擎不可用')
            .fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Start)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('calc(100% - 36vp)').margin({ left: 18, right: 18, bottom: 4 })
        }
          ForEach(searchedPluginModels(engine, this.session()?.providerId === engine.providerId && (this.currentAgentDeviceId() ?? '') === engine.deviceId ? this.session()?.model ?? '' : '', this.pickerModelSearch), (model: PluginEngineModel, index: number) => {
            if (index > 0) {
              Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            }
            ModelPickerListRow({
              modelName: model.label, providerName: engine.name, providerIconUrl: engine.iconDataUrl,
              showConfigure: false, available: engine.availability === 'available' && this.canSwitchSessionAgent() && (!engine.deviceId || this.agentLocationMovable()),
              selected: model.id === (this.session()?.providerId === engine.providerId && (this.currentAgentDeviceId() ?? '') === engine.deviceId ? this.session()?.model ?? '' : ''),
              onPick: (): void => { void this.pickTaskPlugin(engine, model); },
            })
          }, (model: PluginEngineModel) => model.id)
      }
      }.width('100%').padding({ left: 12, right: 12, bottom: 8 })
        .opacity(engine.availability === 'available' ? 1 : 0.6)
    }, (engine: PluginEngine) => pluginChoiceKey(engine) + JSON.stringify(engine.models) + engine.availability)
  }

  private pickerCompatibleHarnesses(option: ComposerModelOption): ComposerModelOption[] {
    const choices: ComposerModelOption[] = [];
    for (const harness of MODEL_AGENT_KINDS) {
      if (harness === this.composerAgentKind()) continue;
      if (!this.canSwitchSessionAgent()) continue;
      const rows = option.agentDeviceId
        ? remoteAgentModelOptions(this.remoteAgentCatalogList, harness, undefined, null, this.deviceId)
        : parseProviderModelOptions(this.pickerCatalogPayload, harness, this.modelVisibilityOverrides, undefined, false);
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
    return modelQuotaLine(option, this.deviceId, this.modelQuotaValues, Date.now(), modelQuotaCopy(this.getUIContext().getHostContext()));
  }

  private pickerDetailsQuota(option: ComposerModelOption): ModelQuotaPresentation {
    return presentModelQuota(projectModelQuota(option, this.deviceId, this.modelQuotaValues, Date.now(), [],
      modelQuotaCopy(this.getUIContext().getHostContext())));
  }

  @Builder
  pickerDetailsView(option: ComposerModelOption) {
    Column({ space: 12 }) {
      Column() {
        UiCard({ inset: 0 }) {
          UiListRow({ label: this.v12String('v143_ui_model_account'), detail: this.pickerDetailsAccount(option) })
          if (this.pickerDetailsQuotaLine(option) || this.pickerDetailsQuota(option).state === 'ready') {
            Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            Row({ space: 12 }) {
              Column({ space: 2 }) {
                Text(this.v12String('v143_ui_model_quota')).fontSize(UI_FONT_LIST_TITLE).fontColor($r('app.color.text_primary'))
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
            UiListRow({ label: this.v12String('v143_ui_model_context'), value: option.piContextUnverified ? $r('app.string.v151_pi_context_unverified') : formatCompactTokens(option.contextWindow) })
          }
        }
      }.width('100%').borderRadius(UI_RADIUS_CARD).border({ width: 1, color: $r('app.color.border') })
      if (this.pickerRowConfigurable(option)) {
        Column() {
          UiCard({ inset: 0 }) {
            UiListRow({ label: 'Harness', detail: modelAgentLabel(this.composerAgentKind()) })
            ForEach(this.pickerCompatibleHarnesses(option), (compatible: ComposerModelOption) => {
              Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
              UiListRow({ label: '切换到 ' + modelAgentLabel(compatible.pickerHarness), showChevron: true,
                onRowClick: () => { void this.pickOtherHarnessModel(compatible); } })
            }, (compatible: ComposerModelOption) => compatible.pickerHarness)
            Divider().color($r('app.color.border')).margin({ left: 16, right: 16 })
            UiListRow({ label: '推理强度', value: this.effortOptionLabel(this.modelEffortForRow(option), this.modelEffortForRow(option)), showChevron: option.efforts.length > 0,
              rowEnabled: option.efforts.length > 0,
              onRowClick: () => { this.modelEffortPickerKey = this.modelEffortPickerKey ? '' : composerModelKey(option); } })
            if (this.modelEffortPickerKey === composerModelKey(option)) {
              ForEach(orderEffortsForDisplay(option.efforts), (level: string) => {
                UiListRow({ label: this.effortOptionLabel(level, level),
                  onRowClick: () => { this.setModelRowEffortById(option, level); this.modelEffortPickerKey = ''; } })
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
              onRowClick: () => { void this.pickOtherHarnessModel(pickerRecommendedOption(option, this.pickerCompatibleHarnesses(option), this.currentAgentTab())); } })
          }
        }.width('100%').borderRadius(UI_RADIUS_CARD).border({ width: 1, color: $r('app.color.border') })
        UiListGroup({ heading: '目前设定' }) {
          Row() {
            SymbolGlyph($r('sys.symbol.star')).fontSize(20).fontColor([$r('app.color.text_secondary')])
            UiListRow({
              label: this.pickerRowFavorite(option) ? '取消收藏此设定' : '收藏此设定',
              detail: option.pickerConfigurationId
                ? modelAgentLabel(option.pickerHarness) + ' · ' + this.modelRowEffortLabel(option) + (option.pickerFast ? ' · Fast' : '')
                : modelAgentLabel(this.composerAgentKind()) + ' · ' + this.effortOptionLabel(this.modelEffortForRow(option), this.modelEffortForRow(option)) + (this.modelFastForRow(option) ? ' · Fast' : ''),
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
          UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.v12String('v138_models'),
            onAction: () => { this.pickerDetails = null; } })
            .alignSelf(ItemAlign.Start)
        }
      }.width('100%')
      Scroll(this.modelPickerScroller) {
        Column({ space: 12 }) {
          if (inlineDetails && this.pickerDetails !== null) {
            this.pickerDetailsView(this.pickerDetails)
          } else {
          if (this.pickerAllProviders) { this.pickerPluginSections() }
          if (this.pickerAllProviders && sourceShowsRoutes(this.pickerEffectiveSource())
            && hasPickerRoutes(this.routingSnapshot, this.pickerModelSearch)) {
          Column() {
          ModelRoutingPanel({
            snapshot: searchedRoutes(this.routingSnapshot, this.pickerModelSearch),
            quotaHints: modelRouteQuotaHints(this.routingSnapshot.catalog, this.deviceId, this.modelQuotaValues, modelQuotaCopy(this.getUIContext().getHostContext())),
            binding: this.routingSession.binding,
            sessionError: this.routingSession.error ? this.v12String('v139_route_unavailable') : '',
            offer: !this.safetyStatus && this.queueErrorRetryText && !this.queueActionBlocked() ? this.routingSession.offer : null,
            onFallback: (): void => { void this.acceptRoutingOffer(); },
            labels: modelRoutingLabels(this.getUIContext().getHostContext()),
            busy: this.routingBusy || this.contextRpcBusy || this.runtimeRouteLocked(),
            onSelect: (id: string): void => { operationHaptic('selection'); void this.selectRouting(id); },
            onRefresh: (): void => { void this.loadRouting(true); },
            onUnbind: (): void => { void this.stopRouting(); },
            onOrdinary: (): void => { void this.stopRouting(); },
          })
          }.width('calc(100% - 24vp)').attributeModifier(new GlassCardStyle(this.systemBarColorMode))
          }
          if (this.pendingAgentSwitchIntent !== null || pendingRuntimeModelName(this.session())) {
            Row({ space: 9 }) {
              SymbolGlyph($r('sys.symbol.clock'))
                .fontSize(uiFontSize(15)).fontColor([$r('app.color.text_secondary')])
              Text(this.pendingModelLabel())
                .fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              UiActionButton({ label: $r('app.string.v150_cancel_model_switch'),
                actionEnabled: !this.contextRpcBusy && !this.runtimeRouteLocked(),
                onAction: (): void => { void this.cancelComposerModelSwitch(); } })
            }
            .width('calc(100% - 32vp)')
            .padding({ left: 12, right: 12, top: 9, bottom: 9 })
            .margin({ left: 16, right: 16 })
            .backgroundColor($r('app.color.bg_chip'))
            .borderRadius(UI_RADIUS_CONTROL)
          }

          Column() {
            if (this.pickerGroups().length === 0 && !this.filteredPickerPluginRows().length
              && !(this.pickerAllProviders && sourceShowsRoutes(this.pickerEffectiveSource())
                && hasPickerRoutes(this.routingSnapshot, this.pickerModelSearch))) {
              Text(this.contextRpcBusy || this.shownShareCatalog()?.status === 'loading' ? this.taskCopy('v160_task_models_loading') : this.pickerModelSearch.trim() ? this.taskCopy('v160_task_no_match') : this.taskCopy('v160_task_no_models'))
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
          .width('100%')
          .padding({ top: 2, bottom: 12 })
          }
        }
        .width('100%')
        .padding({ bottom: this.composerModelPopupOpen ? 24 : 0 })
        .onAreaChange(() => scroll?.measure())
      }
      .width('100%')
      .layoutWeight(1)
      .nestedScroll(scroll === undefined ? UI_SHEET_NESTED_SCROLL : UI_SHEET_SELF_SCROLL)
      .attributeModifier(paneSheetScroll(scroll, this.modelPickerScroller))
      .clip(true)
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
  contextRowIcon(symbol: Resource) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(symbol)
        .fontSize(uiFontSize(22))
        .fontColor([$r('app.color.text_primary')])
    }
    .width(36)
    .height(36)
    .borderRadius(UI_RADIUS_CONTROL)
    .backgroundColor($r('app.color.bg_chip'))
  }

  @Builder
  contextActionRow(symbol: Resource, title: string, subtitle: string, action: () => void) {
    Row({ space: 12 }) {
      this.contextRowIcon(symbol)
      Column({ space: 2 }) {
        Text(title)
          .fontSize(uiFontSize(16))
          .lineHeight(uiLineHeight(22))
          .fontColor($r('app.color.text_primary'))
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(18))
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(uiFontSize(14))
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(action)
  }

  @Builder
  goalContextView() {
    Scroll() {
      if (this.goalState === null) {
        Column({ space: 14 }) {
          Column({ space: 6 }) {
            Text('目标')
              .fontSize(UI_FONT_SECONDARY)
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
            TextArea({ placeholder: '描述要持续推进的结果', text: this.goalObjective })
              .fontSize(UI_FONT_BODY)
              .placeholderFont({ size: UI_FONT_BODY })
              .fontColor($r('app.color.text_primary'))
              .placeholderColor($r('app.color.text_tertiary'))
              .caretColor($r('app.color.chat_input_caret'))
              .constraintSize({ minHeight: 108 })
              .width('100%')
              .padding(10)
              .backgroundColor($r('app.color.composer_surface'))
              .border({ width: 1, color: $r('app.color.composer_border') })
              .borderRadius(UI_RADIUS_CONTROL)
              .onChange((value: string) => {
                this.goalObjective = value;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Text('可选限制')
            .fontSize(UI_FONT_SECONDARY)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          Row({ space: 8 }) {
            Column({ space: 5 }) {
              Text('最大轮数').fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
              TextInput({ placeholder: '不限', text: this.goalMaxTurns })
                .type(InputType.Number)
                .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
                .fontSize(UI_FONT_BODY)
                .backgroundColor($r('app.color.composer_surface'))
                .border({ width: 1, color: $r('app.color.composer_border') })
                .borderRadius(UI_RADIUS_CONTROL)
                .onChange((value: string) => {
                  this.goalMaxTurns = value;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 5 }) {
              Text('token 预算').fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
              TextInput({ placeholder: '不限', text: this.goalBudgetTokens })
                .type(InputType.Number)
                .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
                .fontSize(UI_FONT_BODY)
                .backgroundColor($r('app.color.composer_surface'))
                .border({ width: 1, color: $r('app.color.composer_border') })
                .borderRadius(UI_RADIUS_CONTROL)
                .onChange((value: string) => {
                  this.goalBudgetTokens = value;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 5 }) {
              Text('无进展轮数').fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_tertiary'))
              TextInput({ placeholder: '3', text: this.goalNoProgressLimit })
                .type(InputType.Number)
                .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
                .fontSize(UI_FONT_BODY)
                .backgroundColor($r('app.color.composer_surface'))
                .border({ width: 1, color: $r('app.color.composer_border') })
                .borderRadius(UI_RADIUS_CONTROL)
                .onChange((value: string) => {
                  this.goalNoProgressLimit = value;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')

          Button(this.goalActionBusy ? '正在启动…' : '开始目标')
            .width('100%')
            .height(44)
            .fontSize(UI_FONT_BODY)
            .fontColor($r('app.color.chat_cta_text'))
            .backgroundColor($r('app.color.chat_cta'))
            .borderRadius(UI_RADIUS_CONTROL)
            .enabled(!this.goalActionBusy && !this.isCreationBlockingRemoteOps()
              && this.goalObjective.trim().length > 0)
            .clickEffect(UI_CLICK_EFFECT)
            .onClick(() => {
              void this.startGoal();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 28 })
      } else {
        Column({ space: 14 }) {
          Row({ space: 8 }) {
            Circle()
              .width(8)
              .height(8)
              .fill(this.goalState.status === 'active'
                ? $r('app.color.chat_status_accent')
                : $r('app.color.text_tertiary'))
            Text(this.goalStatusText(this.goalState.status))
              .fontSize(UI_FONT_BODY)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
          }
          .width('100%')

          Text(this.goalState.objective)
            .fontSize(uiFontSize(17))
            .lineHeight(uiLineHeight(25))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')

          Text(`${this.goalState.currentTurns} 轮 · ${this.goalState.cumulativeTokens} tokens`)
            .fontSize(UI_FONT_SECONDARY)
            .lineHeight(uiLineHeight(20))
            .fontColor($r('app.color.text_secondary'))
            .width('100%')

          if (this.goalState.lastReason.length > 0) {
            Text(this.goalState.lastReason)
              .fontSize(UI_FONT_SECONDARY)
              .lineHeight(uiLineHeight(20))
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
          }

          Row({ space: 10 }) {
            if (this.goalState.status === 'active'
              || this.goalState.status === 'paused'
              || this.goalState.status === 'blocked'
              || this.goalState.status === 'usageLimited') {
              Button(this.goalState.status === 'active' ? '暂停' : '继续')
                .height(42)
                .layoutWeight(1)
                .fontColor($r('app.color.text_primary'))
                .backgroundColor($r('app.color.bg_chip'))
                .borderRadius(UI_RADIUS_CONTROL)
                .enabled(!this.goalActionBusy && !this.isCreationBlockingRemoteOps())
                .clickEffect(UI_CLICK_EFFECT)
                .onClick(() => {
                  void this.pauseOrResumeGoal();
                })
            }
            Button('终止')
              .height(42)
              .layoutWeight(1)
              .fontColor($r('app.color.danger'))
              .backgroundColor($r('app.color.bg_chip'))
              .borderRadius(UI_RADIUS_CONTROL)
              .enabled(!this.goalActionBusy && !this.isCreationBlockingRemoteOps())
              .clickEffect(UI_CLICK_EFFECT)
              .onClick(() => this.confirmClearGoal())
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 20, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
    }
      .nestedScroll(UI_SHEET_NESTED_SCROLL)
    .width('100%')
    .layoutWeight(1)
  }

  // ─── 渲染项分派 ─────────────────────────────────────────────────────────────

  @Builder
  renderItem(item: RenderItem) {
    if (item.type === 'message') {
      if (!(item as RenderMessageItem).hidden) {
        if ((item as RenderMessageItem).message?.voiceCall) {
          VoiceCallHistoryCard({ record: (item as RenderMessageItem).message?.voiceCall as VoiceRecord })
        } else if ((item as RenderMessageItem).message?.systemCardType === 'history-gap') {
          Text(this.v12String((item as RenderMessageItem).message?.content === 'loading' ? 'v171_historyGapLoading' : 'v171_historyGapLoad'))
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .height(44)
            .enabled((item as RenderMessageItem).message?.content !== 'loading')
            .onClick((): void => this.loadOlder())
        } else if ((item as RenderMessageItem).message?.systemCardType === 'task-move') {
          TaskMoveDivider({ title: this.systemCardPresentation(item as RenderMessageItem).title,
            detail: this.systemCardPresentation(item as RenderMessageItem).handoffNotice })
        } else if ((item as RenderMessageItem).kind === 'ask_user') {
          this.askHistoryBlock(item as RenderMessageItem)
        } else if ((item as RenderMessageItem).orcaCard !== null) {
          this.orcaCollabBlock(item as RenderMessageItem)
        } else if ((item as RenderMessageItem).kind === 'system'
          && (item as RenderMessageItem).message !== undefined
          && (item as RenderMessageItem).message?.systemCardType === 'compact') {
          this.compactBoundaryBlock(item as RenderMessageItem)
        } else if ((item as RenderMessageItem).message !== undefined
          && (item as RenderMessageItem).message?.systemCardType === 'auto-resume') {
          this.autoResumeBlock(item as RenderMessageItem)
        } else if ((item as RenderMessageItem).message?.systemCardType === 'mcp-app') {
          PluginViewCard({
            device: this.deviceId, session: this.sessionId, active: this.paneActive,
            client: (item as RenderMessageItem).message?.clientId ?? '',
            title: readStr((item as RenderMessageItem).message?.systemCardData, 'title'),
            fallback: readStr((item as RenderMessageItem).message?.systemCardData, 'fallbackText'),
            initialHeight: readNum((item as RenderMessageItem).message?.systemCardData, 'initialHeight', 0),
            navigate: (target: TaskSourceTarget): void => this.openTaskSource(target)
          })
        } else if ((item as RenderMessageItem).message?.systemCardType === 'plugin-model-route') {
          this.modelRouteNotice(this.systemCardPresentation(item as RenderMessageItem))
        } else if ((item as RenderMessageItem).message?.systemCardType.length) {
          this.systemCardBlock(item as RenderMessageItem)
        } else {
          this.messageBlock(item as RenderMessageItem)
        }

      }
    } else if (item.type === 'thinking') {
      this.thinkingBlock(item as RenderThinkingItem)
    } else if (item.type === 'tool_group') {
      this.toolGroupBlock(item as RenderToolGroupItem)
    } else if (item.type === 'tool_media') {
      this.toolMediaBlock(item as RenderToolMediaItem)
    } else if (item.type === 'agent_task') {
      this.agentTaskBlock(item as RenderAgentTaskItem)
    } else if (item.type === 'subagent_group') {
      this.subagentGroupBlock(item as RenderSubagentGroupItem)
    } else if (item.type === 'todo') {
      this.todoBlock(item as RenderTodoCardItem)
    } else if (item.type === 'work_group') {
      this.workGroupBlock(item as RenderWorkGroupItem)
    }
  }

  private orcaPresentationText(key: string, args: Record<string, Object>): string {
    const name = ORCA_PRESENTATION_RESOURCES[key];
    if (name === undefined) return '';
    switch (key) {
      case 'interaction.collab.batchTitle': return this.v12String(name, String(readNum(args, 'count', 0)));
      case 'interaction.collab.dispatchTitle': return this.v12String(name, readStr(args, 'who'));
      case 'interaction.collab.dispatchRole': return this.v12String(name, readStr(args, 'meta'));
      case 'interaction.collab.fromWorkerNamed': return this.v12String(name, readStr(args, 'role'));
      default: return this.v12String(name);
    }
  }

  private orcaTitle(item: RenderMessageItem): string {
    const card = item.orcaCard;
    return card === null ? '' : this.orcaPresentationText(card.titleKey, card.titleArgs);
  }

  private orcaBody(item: RenderMessageItem): string {
    const card = item.orcaCard;
    return card === null ? '' : card.bodyKey.length > 0
      ? this.orcaPresentationText(card.bodyKey, card.bodyArgs) : card.body;
  }

  private orcaCanExpand(item: RenderMessageItem): boolean {
    return item.orcaCard !== null && orcaCollabCanExpand(item.orcaCard);
  }

  private orcaExpansionKey(item: RenderMessageItem): string {
    return orcaCollabExpansionKey(this.presentationAccountKey, this.deviceId, item);
  }

  private toggleOrcaCard(item: RenderMessageItem): void {
    if (!this.orcaCanExpand(item) || this.shareSelectionActive) return;
    const key = this.orcaExpansionKey(item);
    uiAnimateFastState(this.getUIContext(), () => {
      this.expandedOrcaCards = this.toggleExpanded(this.expandedOrcaCards, key).slice(-256);
    });
  }

  @Builder
  orcaCollabBlock(item: RenderMessageItem) {
    Column({ space: 6 }) {
      Button() {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.ellipsis_message'))
            .fontSize(uiFontSize(16))
            .fontColor([$r('app.color.text_secondary')])
          Text(this.orcaTitle(item))
            .fontSize(uiFontSize(14))
            .lineHeight(uiLineHeight(20))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .textAlign(TextAlign.Start)
          if (this.orcaCanExpand(item)) {
            this.disclosureChevron({
              expanded: this.isIn(this.expandedOrcaCards, this.orcaExpansionKey(item)),
              tint: $r('app.color.text_tertiary'),
            })
          }
        }
        .width('100%')
      }
      .type(ButtonType.Normal)
      .width('100%')
      .constraintSize({ minHeight: 44 })
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(UI_RADIUS_CONTROL)
      .clickEffect(this.orcaCanExpand(item) ? UI_LIST_CLICK_EFFECT : undefined)
      .accessibilityText(this.orcaTitle(item) + ' ' + this.v12String(
        this.isIn(this.expandedOrcaCards, this.orcaExpansionKey(item))
          ? 'v12_collapse_subagent_content' : 'v12_expand_subagent_content'))
      .onClick(() => this.toggleOrcaCard(item))
      if (this.sourceTaskForMessage(item) !== undefined && !this.shareSelectionActive) {
        Button(this.v12String('v142_open_task_source'))
          .type(ButtonType.Normal).constraintSize({ minHeight: 44 })
          .fontSize(uiFontSize(13)).fontColor($r('app.color.accent'))
          .backgroundColor(Color.Transparent).borderRadius(UI_RADIUS_CONTROL)
          .onClick(() => this.openMessageTaskSource(item))
      }
      if (this.orcaCanExpand(item) && this.isIn(this.expandedOrcaCards, this.orcaExpansionKey(item))) {
        Text(this.orcaBody(item))
          .fontSize(uiFontSize(13))
          .lineHeight(uiLineHeight(20))
          .fontColor($r('app.color.text_secondary'))
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 0.5, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .alignItems(HorizontalAlign.Start)
  }

  private agentTaskStatus(item: RenderAgentTaskItem): string {
    return deriveAgentTaskStatus(
      item.update?.status ?? '',
      item.tool?.toolName ?? '',
      item.tool?.inputRaw ?? '',
      item.tool?.resultText ?? '',
      item.tool?.agentTaskStatus ?? '',
    );
  }

  private agentTaskProvider(item: RenderAgentTaskItem): string {
    if (item.update !== null) return item.update.provider;
    if (item.tool !== null && item.tool.toolName.startsWith('collab:')) return 'codex';
    if (item.tool !== null && item.tool.toolName === 'subagent') return 'pi';
    return 'claude-code';
  }

  private agentTaskInputValue(item: RenderAgentTaskItem, keys: string[]): string {
    if (item.tool === null || item.tool.inputRaw.length === 0) return '';
    try {
      const parsed = JSON.parse(item.tool.inputRaw) as Object;
      if (parsed === undefined || parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) return '';
      const record = parsed as Record<string, Object>;
      for (let i = 0; i < keys.length; i++) {
        const value = readStr(record, keys[i]);
        if (value.length > 0) return summarizeText(value, 120);
      }
    } catch (e) {
      return '';
    }
    return '';
  }

  private agentTaskTitle(item: RenderAgentTaskItem): string {
    if (item.update !== null && item.update.title.length > 0) return item.update.title;
    const input = this.agentTaskInputValue(item, ['description', 'name', 'task', 'prompt']);
    return input.length > 0 ? input : this.v12String('v12_agent_task_fallback');
  }

  private agentTaskDescription(item: RenderAgentTaskItem): string {
    if (item.update !== null && item.update.description.length > 0) return item.update.description;
    return this.agentTaskInputValue(item, ['prompt', 'description', 'task']);
  }

  private agentTaskSummary(item: RenderAgentTaskItem): string {
    if (item.tool !== null && item.tool.resultText.length > 0) return item.tool.resultText;
    return item.update !== null ? item.update.summary : '';
  }

  private agentTaskStatusLabel(status: string): string {
    if (status === 'completed') return this.v12String('v12_subagent_completed');
    if (status === 'failed') return this.v12String('v12_subagent_failed');
    if (status === 'stopped') return this.v12String('v12_subagent_stopped');
    return this.v12String('v12_subagent_running');
  }

  private compactMetric(value: number): string {
    if (value >= 1000000) return `${Math.round(value / 100000) / 10}m`;
    if (value >= 1000) return `${Math.round(value / 100) / 10}k`;
    return `${Math.max(0, Math.round(value))}`;
  }

  private agentTaskSubtitle(item: RenderAgentTaskItem): string {
    const parts: string[] = [
      modelAgentLabel(this.agentTaskProvider(item)),
      this.agentTaskStatusLabel(this.agentTaskStatus(item)),
    ];
    const usage = item.update?.usage;
    if (usage !== null && usage !== undefined) {
      if (usage.totalTokens > 0) {
        parts.push(this.v12String('v12_agent_tokens', this.compactMetric(usage.totalTokens)));
      }
      if (usage.toolUses > 0) {
        parts.push(this.v12String('v12_agent_tool_uses', Math.round(usage.toolUses)));
      }
      if (usage.durationMs > 0) parts.push(this.formatDuration(usage.durationMs));
    }
    return parts.join(' · ');
  }

  private agentTaskHasDetails(item: RenderAgentTaskItem): boolean {
    return this.agentTaskDescription(item).length > 0
      || this.agentTaskSummary(item).length > 0
      || (item.update !== null && (item.update.workflowProgress.length > 0
        || item.update.outputFile.length > 0 || item.update.lastToolName.length > 0));
  }

  @Builder
  agentTaskBlock(item: RenderAgentTaskItem) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        if (this.agentTaskStatus(item) === 'running') {
          LoadingProgress().width(16).height(16)
            .color(readingStatusColor('attention', this.friendlyStatus, $r('app.color.text_tertiary')))
        } else if (this.agentTaskStatus(item) === 'failed') {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(uiFontSize(16))
            .fontColor([readingStatusColor('error', this.friendlyStatus, $r('app.color.danger'))])
        } else {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(uiFontSize(15))
            .fontColor([readingStatusColor('positive', this.friendlyStatus, $r('app.color.text_tertiary'))])
        }
        Column({ space: 1 }) {
          Text(this.agentTaskTitle(item))
            .fontSize(uiFontSize(14))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.agentTaskSubtitle(item))
            .fontSize(uiFontSize(12))
            .fontColor(this.agentTaskStatus(item) === 'failed'
              ? $r('app.color.danger') : $r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.agentTaskHasDetails(item)) {
          this.disclosureChevron({ expanded: this.isIn(this.expandedTools, item.key), tint: $r('app.color.text_tertiary') })
        }
      }
      .width('100%')
      .clickEffect(this.agentTaskHasDetails(item) ? UI_LIST_CLICK_EFFECT : undefined)
      .onClick(() => {
        if (this.agentTaskHasDetails(item)) this.toggleToolDetails(item.key);
      })

      if (this.agentTaskHasDetails(item) && this.isIn(this.expandedTools, item.key)) {
        Column({ space: 6 }) {
          if (this.agentTaskDescription(item).length > 0) {
            Text(this.agentTaskDescription(item))
              .fontSize(uiFontSize(12))
              .lineHeight(uiLineHeight(18))
              .fontColor($r('app.color.text_secondary'))
              .width('100%')
          }
          if (item.update !== null && item.update.workflowProgress.length > 0) {
            ForEach(item.update.workflowProgress, (step: WorkflowProgressEntry) => {
              Row({ space: 6 }) {
                Text(step.state === 'done' ? '✓' : (step.state === 'error' ? '!' : '•'))
                  .fontSize(uiFontSize(12))
                  .fontColor(step.state === 'error'
                    ? $r('app.color.danger') : $r('app.color.text_tertiary'))
                Text(step.label.length > 0 ? step.label
                  : (step.title.length > 0 ? step.title : $r('app.string.v12_work_step')))
                  .fontSize(uiFontSize(12))
                  .fontColor($r('app.color.text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
              .width('100%')
            }, (step: WorkflowProgressEntry) => `${item.key}-${step.type}-${step.index}`)
          }
          if (this.agentTaskSummary(item).length > 0) {
            Text(this.agentTaskSummary(item))
              .fontSize(uiFontSize(12))
              .fontFamily('monospace')
              .lineHeight(uiLineHeight(18))
              .fontColor($r('app.color.chat_text_secondary'))
              .maxLines(12)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          if (item.update !== null && item.update.lastToolName.length > 0) {
            Text(this.v12String('v12_recent_tool', item.update.lastToolName))
              .fontSize(uiFontSize(11))
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
          }
          if (item.update !== null && item.update.outputFile.length > 0) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(uiFontSize(14))
                .fontColor([$r('app.color.text_secondary')])
              Text(fileTitleOf(item.update.outputFile))
                .fontSize(uiFontSize(12))
                .fontFamily('monospace')
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              this.disclosureChevron({ expanded: false, tint: $r('app.color.text_tertiary') })
            }
            .width('100%')
            .constraintSize({ minHeight: 40 })
            .padding({ left: 10, right: 8 })
            .backgroundColor($r('app.color.bg_chip'))
            .borderRadius(UI_RADIUS_CONTROL)
            .clickEffect(UI_LIST_CLICK_EFFECT)
            .onClick(() => void this.openChatWorkdirLink(item.update?.outputFile ?? '', fileTitleOf(item.update?.outputFile ?? '')))
          }
        }
        .width('100%')
        .padding({ left: 24, top: 2 })
        .transition(uiRevealTransition())
      }
      if (agentTaskDetail(item).runAlias.length > 0) {
        UiActionButton({ label: $r('app.string.v12_subagent_detail'), kind: UiActionKind.Primary, compact: true,
          onAction: () => this.openSubagentDetail(agentTaskDetail(item)) })
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .margin({ top: 3, bottom: 3 })
  }

  private subagentTitle(item: RenderSubagentGroupItem): string {
    if (item.update !== null && item.update.title.length > 0) return item.update.title;
    if (item.description.length > 0) return item.description;
    if (item.subagentType.length > 0) return item.subagentType;
    return this.v12String('v12_subagent');
  }

  private subagentStatusResourceName(status: string): string {
    if (status === 'failed') return 'v12_subagent_failed';
    if (status === 'stopped') return 'v12_subagent_stopped';
    if (status === 'running') return 'v12_subagent_running';
    return 'v12_subagent_completed';
  }

  private subagentStatusText(item: RenderSubagentGroupItem): string {
    const label = this.v12String(this.subagentStatusResourceName(item.status));
    return item.status !== 'running' && item.durationMs >= 0
      ? this.v12String('v12_status_duration', label, this.formatDuration(item.durationMs)) : label;
  }

  private subagentStatusTint(status: string, indicator: boolean = false): Resource {
    const friendly = indicator && this.friendlyStatus;
    if (status === 'failed') return readingStatusColor('error', friendly, $r('app.color.danger'));
    if (status === 'running') return readingStatusColor('attention', friendly, $r('app.color.chat_status_accent'));
    if (status === 'completed') return readingStatusColor('positive', friendly, $r('app.color.text_tertiary'));
    return $r('app.color.text_tertiary');
  }

  @LocalBuilder
  subagentConversationMarkdown(text: string, key: string) {
    this.richAnswerMarkdown(text, key)
  }

  @Builder
  subagentDetailLayer() {
    if (this.subagentDetailKey.length > 0 && this.currentSubagentDetail() !== null) {
      this.subagentDetailPanel(this.currentSubagentDetail() as RenderSubagentGroupItem)
    }
  }

  @Builder
  subagentDetailPanel(item: RenderSubagentGroupItem) {
      Column({ space: 12 }) {
        // 标题与关闭按钮由栏内面板提供；这里只保留状态。
        Text(this.subagentStatusText(item))
          .fontSize(uiFontSize(12))
          .fontColor(this.subagentStatusTint(item.status))
          .width('100%')

        Text(this.subagentTitle(item))
          .fontSize(uiFontSize(18))
          .lineHeight(uiLineHeight(24))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (item.description.length > 0) {
          Text(item.description)
            .fontSize(uiFontSize(13))
            .lineHeight(uiLineHeight(20))
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
        }

        ModelProviderGroupHeading({ title: this.v12String('v12_subagent_content') })

        ForEach(this.historyPresentations(item), (work: HistoryWorkPresentation) => {
          this.historyWorkContent(item, work)
        }, (work: HistoryWorkPresentation) => work.messageId + work.revision)
        this.historyArtifactButtons(item)

        GlassCard() {
          Column({ space: 6 }) {
            ForEach([this.subagentDetailKey], (key: string) => {
              SubagentConversationPanel({ renderMessage: this.subagentConversationMarkdown, deviceId: this.deviceId, sessionId: this.sessionId,
                provider: (this.currentSubagentDetail() as RenderSubagentGroupItem).provider,
                alias: (this.currentSubagentDetail() as RenderSubagentGroupItem).runAlias,
                onCapability: (full: boolean): void => { this.subagentFullTranscript = full; } })
            }, (key: string) => key)
            if (!this.subagentFullTranscript) {
              if (item.children.length === 0 && item.summary.length === 0) {
                Text($r('app.string.v12_no_displayable_content'))
                  .fontSize(uiFontSize(13))
                  .fontColor($r('app.color.text_tertiary'))
                  .width('100%')
                  .padding({ top: 12, bottom: 12 })
              }
              ForEach(item.children, (child: RenderItem) => {
                this.workGroupChild(child)
              }, (child: RenderItem) => this.renderItemNodeKey(child, `${item.key}-detail-`))
              if (item.summary.length > 0) {
                Column({ space: 4 }) {
                  Text($r('app.string.v12_final_result'))
                    .fontSize(uiFontSize(12))
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_secondary'))
                  Text(item.summary)
                    .fontSize(uiFontSize(13))
                    .lineHeight(uiLineHeight(20))
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')
                    .copyOption(CopyOptions.LocalDevice)
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .border({ width: { top: 1 }, color: { top: $r('app.color.border') } })
              }
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 16 })
      .alignItems(HorizontalAlign.Start)
  }

  @Builder
  subagentGroupBlock(item: RenderSubagentGroupItem) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        if (item.status === 'running') {
          LoadingProgress().width(15).height(15).color($r('app.color.text_tertiary'))
        } else if (item.status === 'failed') {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(uiFontSize(14))
            .fontColor([$r('app.color.danger')])
        } else if (item.status === 'stopped') {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(uiFontSize(13))
            .fontColor([$r('app.color.text_tertiary')])
        } else {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(uiFontSize(14))
            .fontColor([this.subagentStatusTint(item.status, true)])
        }
        Column({ space: 1 }) {
          Text(this.subagentTitle(item))
            .fontSize(uiFontSize(14))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.subagentStatusText(item))
            .fontSize(uiFontSize(12))
            .fontColor(this.subagentStatusTint(item.status))
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .clickEffect(UI_LIST_CLICK_EFFECT)
        .onClick(() => this.openSubagentDetail(item))
        Button() {
          this.disclosureChevron({ expanded: this.isIn(this.expandedWorkGroups, item.key), tint: $r('app.color.text_tertiary') })
        }
        .type(ButtonType.Circle)
        .width(32)
        .height(32)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .clickEffect(UI_ICON_CLICK_EFFECT)
        .accessibilityText(this.v12String(this.isIn(this.expandedWorkGroups, item.key)
          ? 'v12_collapse_subagent_content' : 'v12_expand_subagent_content'))
        .onClick(() => this.toggleWorkGroup(item.key))
      }
      .width('100%')
      .constraintSize({ minHeight: 38 })

      if (this.isIn(this.expandedWorkGroups, item.key)) {
        Column({ space: 5 }) {
          ForEach(item.children, (child: RenderItem) => {
            this.focusableWorkChild(child)
          }, (child: RenderItem) => this.renderItemNodeKey(child, `${item.key}-`))
          if (item.summary.length > 0) {
            Text(item.summary)
              .fontSize(uiFontSize(12))
              .lineHeight(uiLineHeight(18))
              .fontColor($r('app.color.chat_text_secondary'))
              .maxLines(12)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .padding({ top: 4 })
          }
        }
        .width('100%')
        .padding({ left: 12, top: 2, bottom: 2 })
        .border({ width: { left: 2 }, color: { left: $r('app.color.border') } })
        .transition(uiRevealTransition())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 5, bottom: 5 })
  }

  /** 工具产出的媒体：独立于工作过程折叠块，保留完整可见结果。 */
  @Builder
  toolMediaBlock(item: RenderToolMediaItem) {
    Column({ space: 6 }) {
      if (item.files.length > 0) {
        DeliveredFilesCard({ files: item.files,
          thumbnailStates: this.deliveredFileThumbnailStates(item.files),
          onOpen: (file: DeliveredFile): void => this.openDeliveredFile(file),
          onShare: (files: DeliveredFile[], current: () => boolean, progress: (index: number) => void): Promise<void> =>
            this.shareDeliveredFileSelection(files, current, progress),
          onExpand: (files: DeliveredFile[]): void => this.ensureDeliveredFileThumbnails(files),
          onThumbnailError: (file: DeliveredFile): void => this.handleDeliveredFileThumbnailError(file) })
      }
      ForEach(item.cardIds, (id: string) => {
        PluginResultCard({ device: this.deviceId, session: this.sessionId, callId: id, active: this.paneActive,
          navigate: (target: TaskSourceTarget): void => this.openTaskSource(target),
          external: (url: string): void => this.openUrl(url) })
      }, (id: string): string => JSON.stringify([this.deviceId, this.sessionId, id]))
      if (item.images.length || item.media.length) {
        Text('媒体结果')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_tertiary'))
      }
      if (item.images.length > 0) {
        List({ space: 8 }) {
          ForEach(item.images, (ref: RemoteImageRef) => {
            ListItem() {
              this.toolMediaImage(ref, item.images)
            }
          }, (ref: RemoteImageRef) => `${item.key}-${ref.url}`)
        }
        .onGestureRecognizerJudgeBegin(DrawerGesture.imageStripGesture)
        .listDirection(Axis.Horizontal)
        .height(176)
        .width('100%')
      }
      if (item.media.length > 0) {
        ForEach(item.media, (payload: RenderMediaPayload) => {
          if (payload.kind !== 'image') {
            this.toolMediaFile(payload)
          }
        }, (payload: RenderMediaPayload) => `${item.key}-${payload.kind}-${payload.url}`)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  toolMediaFile(payload: RenderMediaPayload) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(payload.kind === 'video'
          ? $r('sys.symbol.play') : $r('sys.symbol.waveform'))
          .fontSize(uiFontSize(18))
          .fontColor([$r('app.color.text_primary')])
      }
      .width(36)
      .height(36)
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
      Column({ space: 2 }) {
        Text(payload.title.length > 0 ? payload.title : (payload.kind === 'video' ? '视频' : '音频'))
          .fontSize(uiFontSize(14))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(payload.kind === 'video' ? '点击播放视频' : '点击播放音频')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_tertiary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      this.disclosureChevron({ expanded: false, tint: $r('app.color.text_tertiary') })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(() => void this.openToolMedia(payload))
  }

  @Builder
  toolMediaImage(ref: RemoteImageRef, group: RemoteImageRef[]) {
    if ((this.imageSources.get(ref.url) ?? '').length > 0) {
      Image(this.imageSources.get(ref.url) ?? '')
        .width(220)
        .height(165)
        .borderRadius(UI_RADIUS_CONTROL)
        .objectFit(ImageFit.Contain)
        .clickEffect(UI_CLICK_EFFECT)
        .onClick(() => this.openImagePreview(ref, group))
        .onError(() => this.handleNativeImageError(ref.url, ref))
    } else if (this.imageStatus(ref.url) === 'error') {
      this.mediaErrorFrame(220, 165, () => this.retryImage(ref.url, ref))
    } else {
      Row({ space: 6 }) {
        LoadingProgress()
          .width(16)
          .height(16)
        Text(ref.originalName.length > 0 ? ref.originalName : '图片')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width(220)
      .height(165)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
    }
  }

  /** 折叠入口统一使用旋转的右箭头，避免切换两个 glyph 时产生跳帧。 */
  @Builder
  disclosureChevron($$: TaskDisclosureChevronBinding) {
    SymbolGlyph($r('sys.symbol.chevron_right'))
      .fontSize(uiFontSize(13))
      .fontColor([$$.tint])
      .width(16)
      .rotate({ angle: $$.expanded ? 90 : 0 })
      .animation({ duration: UI_MOTION_FAST, curve: UI_CURVE_MOVE })
  }

  /**
   * 工作过程折叠面板：历史默认折叠，活动中的 work_group 保留 Mobile 同款
   * 收起态实时步骤预览；点击后展示完整 thinking / tool 行。
   */
  @Builder
  workGroupBlock(item: RenderWorkGroupItem) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        if (this.teammate !== undefined) {
          TeammateAvatar({ teammate: this.teammate, online: this.teammateOnline, diameter: 28 })
        }

        if (item.isStreaming) {
          LoadingProgress()
            .width(14)
            .height(14)
            .color($r('app.color.text_tertiary'))
        } else {
          SymbolGlyph($r('sys.symbol.layer'))
            .fontSize(uiFontSize(14))
            .fontColor([$r('app.color.text_tertiary')])
            .width(16)
        }
        Text(this.workGroupTitle(item))
          .fontSize(uiFontSize(14))
          .lineHeight(uiLineHeight(20))
          .fontColor($r('app.color.chat_text_secondary'))
          .flexShrink(1)
          .accessibilityText(this.workRhythmAccessibility(item))
        if (this.workRhythm(item).showRhythm) {
          WorkRhythmBar({ rhythm: encodeWorkRhythm(this.workRhythm(item).clusters) })
        }
        Blank().layoutWeight(1)
        if (item.isStreaming) {
          Text(this.formatDuration(this.workElapsedMs(item)))
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_tertiary'))
        }
        if (this.canExpandWorkGroup(item)) {
          this.disclosureChevron({ expanded: this.isIn(this.expandedWorkGroups, item.key), tint: $r('app.color.text_tertiary') })
        }
      }
      .constraintSize({ minHeight: 22 })
      .padding({ top: 2, bottom: 2 })
      .onClick(() => {
        if (this.canExpandWorkGroup(item)) this.toggleWorkGroup(item.key);
      })
      .width('100%')

      if (item.isStreaming
        && !this.isIn(this.expandedWorkGroups, item.key)
        && this.historyPreviewLines(item).length > 0) {
        this.hostedWorkPreview(this.historyPreviewLines(item), item.key)
      } else if (item.isStreaming && !this.isIn(this.expandedWorkGroups, item.key)) {
        this.localWorkPreview(workPreviewRows(item, undefined, this.v12String('v143_tool_wait')), item.key)
      } else if (item.hasRunningTools && !this.isIn(this.expandedWorkGroups, item.key)) {
        if (runningWorkPreviewRows(item).length > 0) {
          this.localWorkPreview(runningWorkPreviewRows(item, this.v12String('v143_tool_wait')), item.key)
        } else if (runningHistoryWorkLines(this.historyPresentations(item)).length > 0) {
          this.hostedWorkPreview(runningHistoryWorkLines(this.historyPresentations(item)), item.key)
        }
      }

      if (this.isIn(this.expandedWorkGroups, item.key)) {
        Column({ space: 4 }) {
          if (this.workRhythm(item).showOverview(true, this.workDetailsPending(item))) {
            WorkRhythmOverview({ total: this.v12String('v143_rhythm_steps', String(this.workRhythm(item).totalSteps)),
              counts: this.workRhythmCounts(item) })
          }
          ForEach(item.children, (child: RenderItem) => {
            // 与 Mobile 一致保留内层工作组自己的展开入口。
            this.focusableWorkChild(child)
          }, (child: RenderItem) => `${item.key}-${child.key}`)
        }
        .width('100%')
        .padding({ left: 10, top: 2, bottom: 2 })
        .border({ width: { left: 2 }, color: { left: $r('app.color.border') } })
        .transition(uiRevealTransition())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  hostedWorkPreview(lines: Record<string, Object>[], groupKey: string) {
    Column({ space: 2 }) {
      ForEach(lines, (line: Record<string, Object>, index: number) => {
        this.historyActivityLine(line, groupKey, index === currentWorkStep(lines, isRunningHistoryWorkLine))
      }, (line: Record<string, Object>, index: number) =>
        JSON.stringify(line) + (index === currentWorkStep(lines, isRunningHistoryWorkLine) ? '-current' : ''))
    }
    .width('100%')
    .padding({ left: 10, top: 2, bottom: 2 })
    .border({ width: { left: 2 }, color: { left: $r('app.color.border') } })
  }

  @Builder
  localWorkPreview(rows: WorkPreviewRow[], groupKey: string) {
    if (rows.length > 0) {
      Column() {
        ForEach(rows, (row: WorkPreviewRow, index: number) => {
          this.workPreviewRow(row, index === currentWorkStep(rows, isRunningWorkPreviewRow))
        }, (row: WorkPreviewRow, index: number) =>
          groupKey + '-' + row.key + (index === currentWorkStep(rows, isRunningWorkPreviewRow) ? '-current' : ''))
      }
      .width('100%')
      .padding({ left: 10, top: 2, bottom: 2 })
      .border({ width: { left: 2 }, color: { left: $r('app.color.border') } })
      .transition(uiRevealTransition())
    }
  }

  @Builder
  workPreviewRow(row: WorkPreviewRow, current: boolean) {
    if (row.kind === 'tool' && row.tool !== null && row.action !== null) {
      // Mobile 的 collapsedBody 仍使用完整 ToolActionRow：收起态最近步骤也可
      // 直接展开命令、输出和 diff，并与工作组完整展开态共享同一个稳定 key。
      this.toolRow(row.tool as RenderToolItem, row.action as ToolActionPresentation, current)
    } else {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.wand_and_stars'))
          .fontSize(uiFontSize(14))
          .fontColor([current ? $r('app.color.chat_status_accent') : $r('app.color.text_tertiary')])
          .width(16)
        Text() {
          this.thinkingTextSpans(tokenizeThinkingText(row.text))
        }
          .fontSize(uiFontSize(14))
          .lineHeight(uiLineHeight(20))
          .fontStyle(FontStyle.Italic)
          .fontWeight(current ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(current ? $r('app.color.text_primary') : $r('app.color.chat_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .constraintSize({ minHeight: 28 })
      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
    }
  }

  @Builder
  focusableWorkChild(child: RenderItem) {
    Column() { this.workGroupChild(child) }
      .width('100%')
      .id(child.type === 'message' && this.renderItemContainsClientId(child, this.focusedMessageClientId)
        ? this.sourceFocusNodeId(this.focusedMessageClientId) : '')
      .backgroundColor(child.type === 'message' && this.renderItemContainsClientId(child, this.focusedMessageClientId)
        ? $r('app.color.bg_chip') : Color.Transparent)
      .borderRadius(UI_RADIUS_CONTAINER)
  }

  @Builder
  workGroupChild(child: RenderItem) {
    if (child.type !== 'work_group' && this.historyPresentations(child).length > 0) {
      ForEach(this.historyPresentations(child), (work: HistoryWorkPresentation) => {
        this.historyWorkContent(child, work)
      }, (work: HistoryWorkPresentation) => work.messageId + work.revision)
      if (!child.key.startsWith('history-work:')) this.renderItem(child)
    } else if (child.type === 'work_group') {
      this.workGroupBlock(child as RenderWorkGroupItem)
    } else {
      this.renderItem(child)
    }
  }

  @Builder
  historyActivityLine(line: Record<string, Object>, groupKey: string = '', current: boolean = false) {
    Row({ space: 6 }) {
      if (isRunningHistoryWorkLine(line)) {
        LoadingProgress().width(14).height(14).margin({ left: 1, right: 1 })
          .color(readingStatusColor('attention', this.friendlyStatus,
            current ? $r('app.color.chat_status_accent') : $r('app.color.text_tertiary')))
      } else {
        SymbolGlyph(readStr(line, 'kind') === 'tool'
          ? (line['hasError'] === true ? $r('sys.symbol.exclamationmark_circle') : $r('sys.symbol.checkmark'))
          : $r('sys.symbol.wand_and_stars'))
          .fontSize(uiFontSize(14))
          .fontColor([line['hasError'] === true ? readingStatusColor('error', this.friendlyStatus, $r('app.color.danger'))
            : (readStr(line, 'kind') === 'tool' ? readingStatusColor('positive', this.friendlyStatus,
              current ? $r('app.color.chat_status_accent') : $r('app.color.text_tertiary')) : $r('app.color.text_tertiary'))])
          .width(16)
      }
      Text() {
        this.thinkingTextSpans(tokenizeThinkingText(this.historyLineText(line)))
      }
        .fontSize(uiFontSize(14))
        .lineHeight(uiLineHeight(20))
        .fontWeight(current ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(current ? $r('app.color.text_primary') : $r('app.color.chat_text_secondary'))
        .fontStyle(readStr(line, 'kind') === 'tool' ? FontStyle.Normal : FontStyle.Italic)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
      if (groupKey.length > 0) {
        this.disclosureChevron({ expanded: false, tint: $r('app.color.text_tertiary') })
      }
    }.width('100%').constraintSize({ minHeight: 28 })
      .onClick(() => { if (groupKey.length > 0) this.toggleWorkGroup(groupKey); })
  }

  @Builder
  historyWorkContent(child: RenderItem, work: HistoryWorkPresentation) {
    Column({ space: 4 }) {
      if (work.model.length > 0) {
        Text(work.model)
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_tertiary'))
          .copyOption(CopyOptions.LocalDevice)
      }
      if (work.awaitingDetails) {
        ForEach(work.lines, (line: Record<string, Object>) => {
          this.historyActivityLine(line)
        }, (line: Record<string, Object>) => JSON.stringify(line))
      }
      if (!work.complete) {
        Button(work.loading
          ? this.v12String('v131_work_loading') : this.v12String('v131_work_load'))
          .fontSize(uiFontSize(13))
          .fontColor($r('app.color.text_secondary'))
          .backgroundColor($r('app.color.bg_chip'))
          .borderRadius(UI_RADIUS_PILL)
          .constraintSize({ minHeight: 44 })
          .enabled(!work.loading)
          .onClick(() => {
            if (this.questionReadingSection !== null) void this.loadQuestionReadingWork(work);
            else void AppServices.instance.messages.loadHistoryDetails(this.deviceId, this.sessionId, work.messageId);
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  historyArtifactButtons(item: RenderItem) {
    Column({ space: 4 }) {
      ForEach(this.historyArtifacts(item), (artifact: Record<string, Object>) => {
        Button(fileTitleOf(readStr(artifact, 'path')))
          .fontSize(uiFontSize(13))
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_chip'))
          .borderRadius(UI_RADIUS_PILL)
          .constraintSize({ minHeight: 44, maxWidth: '100%' })
          .onClick(() => {
            const path = readStr(artifact, 'path');
            void this.openChatWorkdirLink(path, fileTitleOf(path));
          })
      }, (artifact: Record<string, Object>) => readStr(artifact, 'path'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private autoResumePresentation(item: RenderMessageItem): AutoResumePresentation {
    const data: Record<string, Object> = {};
    if (item.message !== undefined) return deriveAutoResumePresentation(
      item.message.systemCardData, item.autoResumeInFlight);
    return deriveAutoResumePresentation(data, item.autoResumeInFlight);
  }

  private autoResumeExpandKey(item: RenderMessageItem): string {
    return `auto-resume:${item.key}`;
  }

  private autoResumeLabel(item: RenderMessageItem): string {
    const info = this.autoResumePresentation(item);
    const state = info.state;
    if (info.recoveryAction.length > 0) {
      if (state === 'succeeded') return this.v12String('v142_recovery_succeeded');
      if (state === 'failed') return this.v12String('v142_recovery_failed');
      if (state !== 'live') return this.v12String('v142_recovery_record');
      if (info.recoveryAction === 'switch-source') return this.v12String('v142_recovery_switch_source');
      const label = this.v12String(info.recoveryAction === 'retry-source'
        ? 'v142_recovery_retry_source' : 'turn_status_retrying');
      return info.attempt > 0 && info.maxAttempts >= info.attempt ? label + ' · ' + info.attempt + '/' + info.maxAttempts : label;
    }
    if (state === 'live') {
      if (info.networkRecovery) return this.v12String('v142_recovery_wait_network');
      return info.attempt > 0 && info.maxAttempts > 0
        ? `正在自动续跑（${info.attempt}/${info.maxAttempts}）…`
        : '正在自动续跑…';
    }
    if (state === 'succeeded') return '自动续跑已恢复';
    if (state === 'failed') return '自动续跑失败';
    return '自动续跑';
  }

  @Builder
  autoResumeBlock(item: RenderMessageItem) {
    if (this.autoResumePresentation(item).state === 'separator') {
      Row({ space: 8 }) {
        Divider().color($r('app.color.border')).layoutWeight(1)
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(uiFontSize(11))
            .fontColor([$r('app.color.text_tertiary')])
          Text('自动续跑')
            .fontSize(uiFontSize(11))
            .fontColor($r('app.color.text_tertiary'))
        }
        .padding({ left: 9, right: 9, top: 5, bottom: 5 })
        .backgroundColor($r('app.color.bg_chip'))
        .border({ width: 1, color: $r('app.color.border') })
        .borderRadius(UI_RADIUS_PILL)
        Divider().color($r('app.color.border')).layoutWeight(1)
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
    } else {
      Column({ space: 7 }) {
        Row({ space: 8 }) {
          if (this.autoResumePresentation(item).state === 'live') {
            LoadingProgress()
              .width(16)
              .height(16)
              .color($r('app.color.warn'))
          } else if (this.autoResumePresentation(item).state === 'succeeded') {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(uiFontSize(15))
              .fontColor([$r('app.color.success')])
          } else if (this.autoResumePresentation(item).state === 'failed') {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(uiFontSize(14))
              .fontColor([$r('app.color.danger')])
          } else {
            SymbolGlyph($r('sys.symbol.arrow_clockwise'))
              .fontSize(uiFontSize(15))
              .fontColor([$r('app.color.text_tertiary')])
          }
          Text(this.autoResumeLabel(item))
            .fontSize(uiFontSize(13))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.autoResumePresentation(item).state === 'failed'
              ? $r('app.color.danger') : $r('app.color.text_primary'))
            .maxLines(1)
          if (this.autoResumePresentation(item).summary.length > 0) {
            Text(this.autoResumePresentation(item).summary)
              .fontSize(uiFontSize(12))
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          } else {
            Blank().layoutWeight(1)
          }
          if (this.autoResumePresentation(item).canExpand) {
            this.disclosureChevron({
              expanded: this.isIn(this.expandedTextBlocks, this.autoResumeExpandKey(item)),
              tint: $r('app.color.text_tertiary'),
            })
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 30 })
        .clickEffect(this.autoResumePresentation(item).canExpand ? UI_LIST_CLICK_EFFECT : undefined)
        .onClick(() => {
          if (this.autoResumePresentation(item).canExpand) {
            this.toggleTextBlock(this.autoResumeExpandKey(item));
          }
        })

        if (this.autoResumePresentation(item).canExpand
          && this.isIn(this.expandedTextBlocks, this.autoResumeExpandKey(item))) {
          Column({ space: 6 }) {
            if (this.autoResumePresentation(item).error.length > 0) {
              Text('中断原因')
                .fontSize(uiFontSize(11))
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
              Text(this.autoResumePresentation(item).error)
                .fontSize(uiFontSize(12))
                .lineHeight(uiLineHeight(18))
                .fontColor($r('app.color.text_secondary'))
                .width('100%')
            }
            if (this.autoResumePresentation(item).attempt > 0
              && this.autoResumePresentation(item).maxAttempts > 0) {
              Text(`第 ${this.autoResumePresentation(item).attempt}/${this.autoResumePresentation(item).maxAttempts} 次尝试`)
                .fontSize(uiFontSize(11))
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
            }
            if (this.autoResumePresentation(item).sessionTotal > 0) {
              Text(`本任务累计自动续跑 ${this.autoResumePresentation(item).sessionTotal} 次`)
                .fontSize(uiFontSize(11))
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 24, right: 4, top: 2 })
          .transition(uiRevealTransition())
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 12, right: 12, top: 9, bottom: 9 })
      .backgroundColor($r('app.color.bg_chip'))
      .border({ width: 1, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_CONTROL)
    }
  }

  /** 自动压缩边界：与 Desktop CompactBoundaryCard 同款“分隔线 + 居中 chip”。 */
  @Builder
  compactBoundaryBlock(item: RenderMessageItem) {
    Row({ space: 8 }) {
      Divider()
        .color($r('app.color.border'))
        .layoutWeight(1)
      Row({ space: 4 }) {
        SymbolGlyph($r('sys.symbol.layer'))
          .fontSize(uiFontSize(11))
          .fontColor([$r('app.color.text_tertiary')])
        Text(this.compactBoundaryLabel(item))
          .fontSize(uiFontSize(11))
          .fontColor($r('app.color.text_tertiary'))
      }
      .padding({ left: 9, right: 9, top: 5, bottom: 5 })
      .backgroundColor($r('app.color.bg_chip'))
      .border({ width: 1, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_PILL)
      Divider()
        .color($r('app.color.border'))
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  private systemCardPresentation(item: RenderMessageItem): SystemCardPresentation {
    if (item.message === undefined) return deriveSystemCardPresentation('', {});
    return deriveSystemCardPresentation(
      item.message.systemCardType,
      item.message.systemCardData,
      (key: string, args: string[]): string => this.v12String(key, ...args),
      (effort: string): string => this.effortOptionLabel(effort, effort),
    );
  }

  @Builder
  modelRouteNotice(card: SystemCardPresentation) {
    if (card.summary) {
      ModelRouteNotice({ card: card })
    }
  }

  @Builder
  systemCardBlock(item: RenderMessageItem) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        SymbolGlyph(this.systemCardPresentation(item).danger
          ? $r('sys.symbol.exclamationmark_circle') : $r('sys.symbol.flag'))
          .fontSize(uiFontSize(15))
          .fontColor([this.systemCardPresentation(item).danger
            ? $r('app.color.danger') : $r('app.color.text_secondary')])
        Text(this.systemCardPresentation(item).title)
          .fontSize(uiFontSize(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.systemCardPresentation(item).danger
            ? $r('app.color.danger') : $r('app.color.text_primary'))
          .layoutWeight(1)
      }
      .width('100%')
      if (this.systemCardPresentation(item).subtitle.length > 0) {
        Text(this.systemCardPresentation(item).subtitle)
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
      }
      if (this.systemCardPresentation(item).body.length > 0) {
        Text(this.systemCardPresentation(item).body)
          .fontSize(uiFontSize(13))
          .lineHeight(uiLineHeight(20))
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .maxLines(12)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      ForEach(this.systemCardPresentation(item).rows, (row: SystemCardRow) => {
        Row({ space: 12 }) {
          Text(row.label)
            .fontSize(uiFontSize(11))
            .fontColor($r('app.color.text_tertiary'))
            .width(72)
          Text(row.value)
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
        }
        .width('100%')
      }, (row: SystemCardRow) => `${row.label}-${row.value}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
  }

  @Builder
  resolvedImageThumb(ref: RemoteImageRef, thumbnailSide: number = 88, tile: UserImageTileGeometry | null = null) {
    // A replaced URL gets its own image node and completion callback. A late
    // callback from the old source must not release the new local preview.
    ForEach([this.imageSources.get(ref.url) ?? ''], (source: string) => {
      Image(source)
        .width(tile === null ? thumbnailSide : tile.contentWidth)
        .height(tile === null ? thumbnailSide : tile.contentHeight)
        .objectFit(tile !== null && tile.fit === 'cover' && tile.anchor === 'center' ? ImageFit.Cover : ImageFit.Contain)
        .onComplete((event) => {
          if (tile !== null && event !== undefined) this.recordUserImageSize(ref.url, event.width, event.height);
          if (source !== this.imageSources.get(ref.url) || source === this.localImagePreviews.get(ref.url)) return;
          const previews = new Map(this.localImagePreviews); previews.delete(ref.url); this.localImagePreviews = previews;
          AppServices.instance.localAttachmentPreviews.release(this.deviceId, ref.url);
        })
        .onError(() => {
          if (source === this.imageSources.get(ref.url)) this.handleNativeImageError(ref.url, ref);
        })
    }, (source: string): string => source)
  }

  /** 历史消息图片缩略图（点击全屏预览）。 */
  @Builder
  imageThumb(ref: RemoteImageRef, group: RemoteImageRef[]) {
    if ((this.imageSources.get(ref.url) ?? '').length > 0) {
      Stack() {
        if (this.localImagePreviews.has(ref.url)) {
          Image(this.localImagePreviews.get(ref.url) ?? '').width(88).height(88).objectFit(ImageFit.Contain)
        }
        this.resolvedImageThumb(ref)
      }
      .width(88).height(88).borderRadius(UI_RADIUS_CONTROL).clip(true)
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => {
        if (!this.shareSelectionActive) this.openImagePreview(ref, group);
      })
    } else if (this.imageStatus(ref.url) === 'error') {
      this.mediaErrorFrame(88, 88, () => {
        if (!this.shareSelectionActive) this.retryImage(ref.url, ref);
      })
    } else {
      Row() {
        LoadingProgress().width(16).height(16)
      }
      .width(88)
      .height(88)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
    }
  }

  @Builder
  mediaErrorFrame(width: number, height: number, retry: () => void) {
    Column({ space: 5 }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(uiFontSize(17))
        .fontColor([$r('app.color.text_tertiary')])
      Text('加载失败 · 重试')
        .fontSize(uiFontSize(11))
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
    }
    .width(width)
    .height(height)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.bg_chip'))
    .borderRadius(UI_RADIUS_CONTROL)
    .clickEffect(UI_CLICK_EFFECT)
    .onClick(retry)
  }

  /** 交互卡分派（按 kind）。 */
  @Builder
  pendingInteractionSwitcher() {
    Row({ space: 8 }) {
      Text($r('app.string.v12_pending_interactions', this.pendingInteractions.length))
        .fontSize(uiFontSize(12))
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.pendingInteractions, (item: PendingInteraction, index?: number) => {
            Button(this.pendingInteractionButtonLabel(item, (index ?? 0) + 1))
              .type(ButtonType.Normal)
              .height(30)
              .padding({ left: 12, right: 12 })
              .fontSize(uiFontSize(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(item.requestId === this.activeInteractionRequestId
                ? $r('app.color.chat_cta_text') : $r('app.color.text_secondary'))
              .backgroundColor(item.requestId === this.activeInteractionRequestId
                ? $r('app.color.chat_cta') : $r('app.color.bg_chip'))
              .borderRadius(UI_RADIUS_PILL)
              .clickEffect(UI_CLICK_EFFECT)
              .onClick(() => this.selectPendingInteraction(item.requestId))
          }, (item: PendingInteraction) => item.requestId)
        }
      }
      .layoutWeight(1)
      .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
  }

  private pendingInteractionButtonLabel(item: PendingInteraction, index: number): string {
    let label = interactionKindLabel(item.kind);
    if (item.kind === 'rename_sessions_confirm') {
      label = this.v12String('v12_interaction_rename_label');
    } else if (item.kind === 'ghost_grant_confirm') {
      label = this.v12String('v12_interaction_ghost_label');
    } else if (item.kind === 'issue_confirm') {
      label = this.v12String('v12_interaction_issue_label');
    }
    return this.v12String('v12_pending_interaction_button', index, label);
  }

  /** 交互卡分派（按 kind）。 */
  @Builder
  pendingInteractionCard(item: PendingInteraction) {
    if (item.kind === 'plugin_publish_confirm' && !AppServices.instance.client.hasScopedPeer(this.deviceId)) {
      PluginPublishCard({ item, busy: this.interactionBusy(item), failure: this.interactionResolveError(item),
        decide: (decision: Record<string, Object>) => this.resolveInteraction(item, decision) })
    } else if (item.kind === 'plan_review') {
      this.planReviewCard(item)
    } else if (item.kind === 'issue_confirm') {
      if (this.issueCanConfirm(item)) {
        this.issueConfirmCard(item)
      } else {
        this.desktopOnlyInteractionCard(item,
          this.v12String('v12_interaction_issue_title'),
          this.v12String('v12_interaction_issue_message'))
      }
    } else if (item.kind === 'rename_sessions_confirm') {
      this.desktopOnlyInteractionCard(item,
        this.v12String('v12_interaction_rename_title'),
        this.v12String('v12_interaction_rename_message'))
    } else if (item.kind === 'ghost_grant_confirm') {
      this.desktopOnlyInteractionCard(item,
        this.v12String('v12_interaction_ghost_title'),
        this.v12String('v12_interaction_ghost_message'))
    } else if (item.kind === 'plugin_setup') {
      this.pluginSetupCard(item)
    } else {
      this.desktopOnlyInteractionCard(item,
        this.v12String('v12_interaction_desktop_title'),
        this.v12String('v12_interaction_desktop_message'))
    }
  }

  @Builder
  desktopOnlyInteractionCard(item: PendingInteraction, title: string, message: string) {
    Column({ space: 10 }) {
      this.interactionCardHeader($r('sys.symbol.doc_text'), title)
      Text(message)
        .fontSize(uiFontSize(13))
        .lineHeight(uiLineHeight(19))
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      if (this.requestStr(item, 'title').length > 0) {
        Text(this.requestStr(item, 'title'))
          .fontSize(uiFontSize(13))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding(10)
          .backgroundColor($r('app.color.bg_chip'))
          .borderRadius(UI_RADIUS_CONTROL)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .transition(uiOverlayTransition())
  }

  /** Preview the exact public Issue payload before the user explicitly submits it. */
  @Builder
  issueConfirmCard(item: PendingInteraction) {
    Column({ space: 10 }) {
      this.interactionCardHeader($r('sys.symbol.doc_text'), '公开反馈预览')
      if (this.issueEditingRequestId === item.requestId) {
        Row({ space: 8 }) {
          this.interactionSecondaryButton({
            label: '问题',
            danger: false,
            action: () => this.updateIssueDraft(item, 'type', 'bug'),
            enabled: true,
            askFooter: false,
          })
          this.interactionSecondaryButton({
            label: '建议',
            danger: false,
            action: () => this.updateIssueDraft(item, 'type', 'feature'),
            enabled: true,
            askFooter: false,
          })
        }
        TextInput({ text: this.issueDraft(item).title, placeholder: '标题' })
          .onChange((value: string) => this.updateIssueDraft(item, 'title', value.slice(0, 200)))
          .fontSize(uiFontSize(15))
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_page'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTROL)
          .padding(10)
        TextArea({ text: this.issueDraft(item).body, placeholder: '反馈内容' })
          .onChange((value: string) => this.updateIssueDraft(item, 'body', value.slice(0, 4500)))
          .fontSize(uiFontSize(15))
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_page'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTROL)
          .height(160)
          .padding(10)
        this.interactionSecondaryButton({
          label: '完成编辑',
          danger: false,
          action: () => this.issueEditingRequestId = '',
          enabled: true,
          askFooter: false,
        })
      } else {
        Text(this.issueDraft(item).title)
          .fontSize(uiFontSize(16))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
        Text(this.issueDraft(item).body)
          .fontSize(uiFontSize(14))
          .lineHeight(uiLineHeight(20))
          .fontColor($r('app.color.text_secondary'))
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
        this.interactionSecondaryButton({
          label: '编辑',
          danger: false,
          action: () => this.issueEditingRequestId = item.requestId,
          enabled: true,
          askFooter: false,
        })
      }
      Text('确认后会公开提交以上内容。')
        .fontSize(uiFontSize(13))
        .lineHeight(uiLineHeight(19))
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      if (readStr(this.requestObj(item, 'submissionIdentity'), 'kind') === 'platform'
        && readStr(this.requestObj(item, 'githubUserIdentity'), 'kind') === 'github-user') {
        Row({ space: 8 }) {
          this.interactionSecondaryButton({
            label: 'Cindy 署名',
            danger: false,
            action: () => this.updateIssueDraft(item, 'identityKind', 'platform'),
            enabled: true,
            askFooter: false,
          })
          this.interactionSecondaryButton({
            label: 'GitHub 账号',
            danger: false,
            action: () => this.updateIssueDraft(item, 'identityKind', 'github-user'),
            enabled: true,
            askFooter: false,
          })
        }
      }
      if (!this.issuePlatformIdentity(item)) {
        Text(`@${readStr(this.issueIdentityOption(item, 'github-user'), 'login')}`)
          .fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary'))
      }
      if (this.issuePlatformIdentity(item)) {
        TextInput({ text: this.issueDraft(item).publicName, placeholder: '公开署名' })
          .onChange((value: string) => this.updateIssueDraft(item, 'publicName', value.slice(0, 100)))
          .fontSize(uiFontSize(14))
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_page'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTROL)
          .padding(10)
      }
      if (this.interactionResolveError(item).length > 0) {
        Text(this.interactionResolveError(item))
          .fontSize(uiFontSize(13))
          .fontColor($r('app.color.danger'))
      }
      Row({ space: 8 }) {
        this.interactionSecondaryButton({
          label: '取消提交',
          danger: false,
          action: () => this.resolveInteraction(item, this.issueDecision(item, false)),
          enabled: !this.interactionBusy(item),
          askFooter: false,
        })
        Row().layoutWeight(1)
        this.interactionPrimaryButton({
          label: '公开提交',
          action: () => this.resolveInteraction(item, this.issueDecision(item, true)),
          enabled: !this.interactionBusy(item) && this.issueEditingRequestId !== item.requestId && this.issueDraftIsValid(item),
        })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
  }

  @Builder
  pluginSetupCard(item: PendingInteraction) {
    Column({ space: 10 }) {
      this.interactionCardHeader($r('sys.symbol.gearshape'), '插件配置')
      Text(this.pluginSetupTitle(item))
        .fontSize(uiFontSize(14))
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text(this.requestBool(item, 'terminal')
        ? '电脑端已完成这次配置。'
        : '敏感配置和授权需要在电脑端完成，这里仅显示进度。')
        .fontSize(uiFontSize(13))
        .lineHeight(uiLineHeight(19))
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      if (this.pluginSetupCanCancel(item)) {
        Row() {
          Row().layoutWeight(1)
          this.interactionSecondaryButton({
            label: '取消请求',
            danger: true,
            action: () => this.resolveInteraction(item, this.pluginSetupCancelDecision(item)),
            enabled: !AppServices.instance.interactions.isResolving(item.requestId, this.deviceId, item.sessionId),
            askFooter: false,
          })
        }
        .width('100%')
      }
      if (this.interactionResolveError(item).length > 0) {
        Text(this.interactionResolveError(item))
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.danger'))
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .transition(uiOverlayTransition())
  }

  /** 交互卡统一头部：图标 + 标题。 */
  @Builder
  interactionCardHeader(symbol: Resource, title: string) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph(symbol)
          .fontSize(uiFontSize(16))
          .fontColor([$r('app.color.text_primary')])
      }
      .width(28)
      .height(28)
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
      Text(title)
        .fontSize(uiFontSize(14))
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
    }
    .width('100%')
  }

  /** 交互卡次要按钮（拒绝 / 跳过）：描边胶囊。 */
  @Builder
  interactionSecondaryButton($$: TaskSecondaryButtonBinding) {
    Button($$.label)
      .type(ButtonType.Normal)
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN, minWidth: $$.askFooter ? 88 : UI_TOUCH_TARGET_MIN })
      .margin($$.askFooter ? 4 : 0)
      .fontSize(UI_FONT_ACTION_SMALL)
      .fontWeight(FontWeight.Medium)
      .fontColor($$.danger ? $r('app.color.danger') : $r('app.color.text_primary'))
      .backgroundColor($r('app.color.bg_card'))
      .border({ width: 1, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_PILL)
      .padding({ left: 16, right: 16 })
      .enabled($$.enabled)
      .opacity($$.enabled ? 1 : 0.55)
      .clickEffect(UI_CLICK_EFFECT)
      .onClick($$.action)
  }

  /** 交互卡主按钮（允许 / 提交 / 批准）：实心反色胶囊。 */
  @Builder
  interactionPrimaryButton($$: TaskPrimaryButtonBinding) {
    UiActionButton({ label: $$.label, kind: UiActionKind.Primary, actionEnabled: $$.enabled, onAction: $$.action })
  }

  /** Ask User 主按钮需在 Builder 内直接读取草稿，确保选项点击后 enabled 当帧刷新。 */
  @Builder
  askUserPrimaryButton(item: PendingInteraction) {
    Button(this.askIsLast(item) ? (item.retainedDraft ? this.v12String('ask_send_label')
      : this.v12String('ask_submit_label')) : this.v12String('ask_next_label'))
      .type(ButtonType.Normal)
      .height(44)
      .constraintSize({ minWidth: 88 })
      .margin(4)
      .fontSize(uiFontSize(13))
      .fontWeight(FontWeight.Medium)
      .fontColor(!this.interactionBusy(item) && this.protectedAskBusyId !== item.requestId
        && this.askCurrentAnswer(item).trim().length > 0 ? $r('app.color.chat_cta_text') : $r('app.color.text_tertiary'))
      .backgroundColor(!this.interactionBusy(item) && this.protectedAskBusyId !== item.requestId
        && this.askCurrentAnswer(item).trim().length > 0 ? $r('app.color.chat_cta') : $r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_PILL)
      .padding({ left: 16, right: 16 })
      .enabled(!this.interactionBusy(item) && this.protectedAskBusyId !== item.requestId
        && this.askCurrentAnswer(item).trim().length > 0)
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => this.submitAskQuestion(item))
  }

  @Builder
  permissionCard($$: TaskPermissionBinding) {
    PermissionRequestCard({
      requestId: $$.item.requestId, viewportHeight: this.interactionViewportHeight, paneSurface: this.paneSurface,
      toolName: this.permissionToolName($$.item), description: permissionDescription($$.item.raw),
      source: permissionSourceDescription($$.item.raw), reviewNotice: this.permissionAutoReviewNoticeText($$.item),
      evidence: this.permissionInputSummary($$.item), warning: this.permissionIsArmed($$.item)
        ? this.v12String('permission_card_armed') : this.permissionRiskText($$.item),
      error: this.interactionResolveError($$.item), busy: this.interactionBusy($$.item), armed: this.permissionIsArmed($$.item),
      alwaysAvailable: this.permissionCanAlwaysAllow($$.item),
      trustLabel: AppServices.instance.isSharedTaskPeer(this.deviceId) || AppServices.instance.client.hasScopedPeer(this.deviceId) ? '' : providerShareTrustLabel($$.item.raw),
      trustArmed: this.armedPermissionAction === 'trust-share'
        && this.armedPermissionFingerprint === permissionRequestFingerprint($$.item.raw, 'trust-share'),
      onTrust: () => this.handlePermissionDecision($$.item, 'trust-share'),
      onDeny: () => this.handlePermissionDecision($$.item, 'deny'),
      onAlways: () => this.handlePermissionDecision($$.item, 'always-allow'),
      onAllow: () => this.handlePermissionDecision($$.item, 'allow-once'),
    })
  }

  private readonly askSheetInset: number = 12;
  private readonly askCardInset: number = 16;
  private readonly askCardGap: number = 12;

  private askUserPanelHeight(): number {
    const height = this.askSheetHeight || this.interactionViewportHeight * 0.5;
    return Math.max(0, height - 2 * this.askSheetInset - this.askSwitcherExtent());
  }

  private askSwitcherExtent(): number {
    return this.pendingInteractions.length > 1 ? this.askSwitcherHeight : 0;
  }

  private askCardChrome(item: PendingInteraction): number {
    return 2 * (this.askCardInset + this.askCardGap) + this.askHeadingHeight
      + (this.askFooterHeights.get(item.requestId) ?? 0);
  }

  private syncAskSheetChrome(item: PendingInteraction, scroll: PaneSheetScrollConnection): void {
    scroll.setContentChrome(2 * this.askSheetInset + this.askSwitcherExtent() + this.askCardChrome(item));
  }

  private readonly askSheetScroller: Scroller = new Scroller();

  private askUserBodyHeight(item: PendingInteraction): number {
    const maximum = Math.max(0, this.askUserPanelHeight() - this.askCardChrome(item));
    return Math.min(this.askBodyHeights.get(item.requestId) ?? maximum, maximum);
  }

  private rememberAskHeight(requestId: string, height: number, footer: boolean): void {
    if (!Number.isFinite(height) || height <= 0) return;
    const previous = footer ? this.askFooterHeights : this.askBodyHeights;
    const measured = Math.ceil(height);
    if (previous.get(requestId) === measured) return;
    const next = new Map(previous);
    if (next.size >= 32 && !next.has(requestId)) next.clear();
    next.set(requestId, measured);
    if (footer) this.askFooterHeights = next;
    else this.askBodyHeights = next;
  }

  private askUserSummary(item: PendingInteraction): string {
    const parts: string[] = [];
    const count = this.askOptionRows(item).length;
    if (count > 0) {
      parts.push(this.v12String('ask_option_count', count));
      parts.push(this.v12String(this.askMultiSelect(item) ? 'ask_multi_choice' : 'ask_single_choice'));
    }
    if (!this.askRestrictedChoices(item)) parts.push(this.v12String('ask_other_supported'));
    return parts.join(' · ');
  }

  @Builder
  askUserOptionRow(item: PendingInteraction, opt: AskOptionPresentation) {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.isAskSelected(item, opt.label)) {
          SymbolGlyph($r('sys.symbol.checkmark')).fontSize(uiFontSize(14))
            .fontColor([$r('app.color.chat_cta_text')])
        }
      }.width(20).height(20).flexShrink(0)
        .backgroundColor(this.isAskSelected(item, opt.label) ? $r('app.color.chat_cta') : Color.Transparent)
        .border({ width: 1.5, color: this.isAskSelected(item, opt.label)
          ? $r('app.color.chat_cta') : $r('app.color.text_tertiary') })
        .borderRadius(this.askMultiSelect(item) ? UI_RADIUS_CONTROL : UI_RADIUS_PILL)
      Column({ space: 4 }) {
        // 推荐只打标记，不预选；选择与提交仍用原始 label。
        Row({ space: 4 }) {
          Text(opt.displayLabel).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(20))
            .fontWeight(this.isAskSelected(item, opt.label) ? FontWeight.Medium : FontWeight.Regular)
            .fontColor($r('app.color.text_primary')).layoutWeight(1)
          if (opt.recommended) {
            this.askRecommendedBadge()
          }
        }.width('100%').alignItems(VerticalAlign.Top)
        if (opt.description.length > 0) {
          Text(opt.description).fontSize(uiFontSize(12)).lineHeight(uiLineHeight(18))
            .fontColor($r('app.color.text_secondary')).width('100%')
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').constraintSize({ minHeight: 46 })
      .padding({ left: 14, right: 14, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
      .backgroundColor(this.isAskSelected(item, opt.label) ? $r('app.color.bg_chip') : Color.Transparent)
      .enabled(!this.interactionBusy(item)).clickEffect(UI_CLICK_EFFECT)
      .accessibilityText(opt.recommended
        ? [this.v12String('ask_recommended_option', opt.displayLabel), opt.description]
          .filter((part: string) => part.length > 0).join(' ') : '')
      .onClick(() => this.toggleAskSelection(item, opt.label))
  }

  /** 推荐徽标：只跟标题同行，说明文字保持整宽（对齐 Mobile AskOptionTitle）。 */
  @Builder
  askRecommendedBadge() {
    Row({ space: 3 }) {
      SymbolGlyph($r('sys.symbol.wand_and_stars')).fontSize(UI_FONT_CAPTION_SMALL)
        .fontColor([$r('app.color.text_secondary')])
      Text($r('app.string.ask_recommended')).fontSize(UI_FONT_CAPTION_SMALL).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
    }.flexShrink(0).padding({ left: 8, right: 8, top: 2, bottom: 2 })
      .backgroundColor($r('app.color.bg_chip')).border({ width: 0.5, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_PILL).accessibilityLevel('no-hide-descendants')
  }

  private startAskVoice(item: PendingInteraction): boolean {
    if (this.voiceRun.active() || this.interactionBusy(item) || this.askRestrictedChoices(item)) return false;
    const app = AppServices.instance;
    const scope = this.presentationScope();
    const request = item.requestId;
    const question = this.askCurrentIndex(item);
    const voiceScope = this.voiceScopeGeneration;
    const owns = (): boolean => scope.deviceId === this.deviceId && scope.sessionId === this.sessionId
      && scope.accountEpoch === app.auth.sessionEpoch && this.askCurrentIndex(item) === question
      && this.pendingInteractions.some((entry: PendingInteraction): boolean => entry.requestId === request);
    const current = (): boolean => voiceScope === this.voiceScopeGeneration && this.paneActive && app.appInForeground
      && app.voiceInputPreferences.canUseVoice(app.auth.isLoggedIn) && this.isCurrentPresentationScope(scope) && owns();
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (!context || !current()) return false;
    const original = this.askCustomInput(item);
    const known = this.askVoiceSelectionKey === `${request}:${question}` && this.askVoiceSelectionText === original;
    const range = new VoiceDraftRange(original, known ? this.askVoiceSelectionStart : original.length,
      known ? this.askVoiceSelectionEnd : original.length);
    this.voiceRun.clearRecovery();
    this.voiceAskId = request;
    const live = new VoiceLiveDraft(range, original, (): string => this.askCustomInput(item), owns,
      (preview: VoiceDraftPreview | undefined): void => {
        this.voicePreview = preview;
        if (preview) {
          followVoiceCaret(this.getUIContext(), this.askVoiceController, (): number =>
            this.voiceAskId === request && this.voicePreview?.text === preview.text ? preview.caret : -1);
        }
      }, (value: string): void => this.updateAskCustomInput(item, value, false));
    const started = this.voiceRun.start(getVoiceInputService(), i18n.System.getSystemLanguage(), range.context(),
      new VoiceMicrophonePermission(context), current, (state: VoiceSnapshot, send: boolean): void => {
        this.projectVoiceState(state);
        if (send) this.submitAskQuestion(item);
      },
      (text: string): void => {
        this.updateAskCustomInput(item, range.insert(text));
        void recordVoiceHistory(scope.deviceId, text, current).catch((): void => {});
      }, (active: () => boolean) => loadVoiceContext(scope.deviceId, range.beforeCursor, range.afterCursor, active),
      undefined, live);
    if (!started) this.voiceAskId = '';
    return started;
  }

  private askEditorText(item: PendingInteraction): string {
    return (this.voiceAskId === item.requestId ? this.voicePreview?.text : undefined) ?? this.askCustomInput(item);
  }

  private editAskText(item: PendingInteraction, value: string): void {
    if (value === this.askEditorText(item)) return;
    if (this.voiceAskId === item.requestId && this.voiceRun.active()) this.cancelPageVoice(false);
    this.updateAskCustomInput(item, value);
  }

  @Builder
  askVoiceButton(item: PendingInteraction) {
    DictationMicrophone({ phase: this.voiceAskId === item.requestId ? this.voicePhase : VoicePhase.Idle,
      actionEnabled: !this.interactionBusy(item), onToggle: (): void => {
        if (this.voiceAskId === item.requestId) {
          toggleVoiceRecording(this.voicePhase, (): void => { this.startAskVoice(item); }, (): void => this.voiceRun.stop());
        } else {
          this.startAskVoice(item);
        }
      } })
  }

  @LocalBuilder
  askDrawerContent(scroll: PaneSheetScrollConnection) {
    Column() {
      if (this.pendingInteractions.length > 1) {
        Column() { this.pendingInteractionSwitcher() }.width('100%')
          .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
            this.askSwitcherHeight = Number(size.height);
            const item = this.pendingInteractions[this.activeInteractionIndex()];
            if (item !== undefined) this.syncAskSheetChrome(item, scroll);
          })
      }
      if (this.activeInteractionIndex() >= 0) {
        GlassCard() { this.askUserCard(this.pendingInteractions[this.activeInteractionIndex()], scroll) }
      }
    }.width('100%').height('100%').padding(this.askSheetInset)
      .onAreaChange((_old: Area, area: Area) => {
        this.askSheetHeight = Number(area.height);
        const item = this.pendingInteractions[this.activeInteractionIndex()];
        if (item !== undefined) this.syncAskSheetChrome(item, scroll);
      })
  }

  @Builder
  askUserCard(item: PendingInteraction, scroll: PaneSheetScrollConnection) {
    Column({ space: this.askCardGap }) {
      Row() {
        Text(this.askWithdrawn(item) ? $r('app.string.ask_withdrawn_label') : $r('app.string.ask_waiting_label'))
          .fontSize(uiFontSize(12)).lineHeight(uiLineHeight(18)).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary')).layoutWeight(1)
        if (this.askQuestionCount(item) > 1) {
          Text(this.v12String('ask_question_page', this.askCurrentIndex(item) + 1, this.askQuestionCount(item)))
            .fontSize(uiFontSize(12)).fontColor($r('app.color.text_tertiary'))
        }
      }.width('100%').flexShrink(0)
        .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
          this.askHeadingHeight = Number(size.height);
          this.syncAskSheetChrome(item, scroll);
        })
      Scroll(this.askSheetScroller) {
        Column({ space: 12 }) {
          if (this.askWithdrawn(item)) {
            Text('原问题已被撤回。发送前会确认原回答状态；只有确认取消后才会作为补充消息发送。')
              .fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%')
          }
          if (this.askQuestionCount(item) === 0) {
            Text('问题内容暂不可用，可继续让电脑端处理。').fontSize(uiFontSize(13))
              .lineHeight(uiLineHeight(19)).fontColor($r('app.color.text_secondary')).width('100%')
          } else {
            Column({ space: 6 }) {
              Text(this.askQuestion(item)).fontSize(uiFontSize(15)).lineHeight(uiLineHeight(22))
                .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
              if (this.askUserSummary(item).length > 0) {
                Text(this.askUserSummary(item)).fontSize(uiFontSize(12)).lineHeight(uiLineHeight(18))
                  .fontColor($r('app.color.text_secondary')).width('100%')
              }
            }.width('100%').alignItems(HorizontalAlign.Start)
            if (this.askOptionRows(item).length > 0 || !this.askRestrictedChoices(item)) {
              Column() {
                ForEach(this.askOptionRows(item), (opt: AskOptionPresentation, index: number) => {
                  this.askUserOptionRow(item, opt)
                  if (index < this.askOptionRows(item).length - 1 || !this.askRestrictedChoices(item)) {
                    Divider().strokeWidth(0.5).color($r('app.color.border'))
                  }
                }, (opt: AskOptionPresentation) => `${item.requestId}-${this.askCurrentIndex(item)}-${opt.label}`)
                if (!this.askRestrictedChoices(item)) {
                  Row() {
                    TextInput({ placeholder: this.v12String('ask_other_placeholder'), text: this.askEditorText(item),
                    controller: this.askVoiceController })
                    .onChange((value: string) => this.editAskText(item, value))
                    .onTextSelectionChange((start: number, end: number): void => {
                      this.askVoiceSelectionKey = `${item.requestId}:${this.askCurrentIndex(item)}`;
                      this.askVoiceSelectionText = this.askCustomInput(item);
                      this.askVoiceSelectionStart = start;
                      this.askVoiceSelectionEnd = end;
                    })
                    .fontSize(uiFontSize(14)).fontColor($r('app.color.text_primary'))
                    .placeholderColor($r('app.color.text_placeholder')).caretColor($r('app.color.chat_input_caret'))
                    .layoutWeight(1).height(46).padding({ left: 14, right: 14 }).borderRadius(0)
                    .backgroundColor(Color.Transparent).enabled(!this.interactionBusy(item))
                    if (voiceInputVisible(AppServices.instance.auth.isLoggedIn, this.voiceInputEnabled)) {
                      this.askVoiceButton(item)
                    }
                  }.width('100%')
                  if (this.voiceAskId === item.requestId && this.voicePermissionDenied) {
                    Text($r('app.string.voice_ui_permission_help')).fontSize(UI_FONT_CAPTION)
                      .fontColor($r('app.color.text_secondary')).padding(8)
                  }
                }
              }.width('100%').border({ width: 0.5, color: $r('app.color.border') })
                .borderRadius(UI_RADIUS_CONTAINER).clip(true)
            }
            if ((this.askValidationErrors.get(item.requestId) ?? '').length > 0) {
              Text(this.askValidationErrors.get(item.requestId) ?? '').fontSize(uiFontSize(12))
                .fontColor($r('app.color.danger')).width('100%')
            }
            if (this.interactionResolveError(item).length > 0) {
              Text(this.interactionResolveError(item)).fontSize(uiFontSize(12))
                .fontColor($r('app.color.danger')).width('100%')
            }
          }
        }.width('100%').alignItems(HorizontalAlign.Start).justifyContent(FlexAlign.Start)
          .onAreaChange((_old: Area, area: Area) => {
            this.rememberAskHeight(item.requestId, Number(area.height), false);
            this.syncAskSheetChrome(item, scroll);
            scroll.measure();
          })
      }.width('100%').height(this.askUserBodyHeight(item)).flexShrink(0)
        .align(Alignment.TopStart).scrollBar(BarState.Auto)
        .attributeModifier(paneSheetScroll(scroll, this.askSheetScroller))
      if (this.askQuestionCount(item) === 0) {
        Row() {
          Blank().layoutWeight(1)
          this.interactionPrimaryButton({
            label: '继续',
            action: () => this.resolveInteraction(item, this.askEmptyDecision()),
            enabled: !this.interactionBusy(item),
          })
        }.width('100%').flexShrink(0)
          .onAreaChange((_old: Area, area: Area) => {
            this.rememberAskHeight(item.requestId, Number(area.height), true);
            this.syncAskSheetChrome(item, scroll);
          })
      } else {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.End, alignItems: ItemAlign.Center }) {
          if (this.askHasConstraints(item) && !item.retainedDraft) {
            // 服务端表单（如 MCP）可整体取消，对齐 Mobile interaction.permission.mcpCancel。
            this.interactionSecondaryButton({
              label: this.v12String('ask_cancel_label'),
              danger: false,
              action: () => this.resolveInteraction(item, this.askEmptyDecision()),
              enabled: !this.interactionBusy(item),
              askFooter: true,
            })
          }
          if (this.askCurrentIndex(item) > 0) {
            this.interactionSecondaryButton({
              label: this.v12String('ask_previous_label'),
              danger: false,
              action: () => this.moveAskQuestion(item, -1),
              enabled: !this.interactionBusy(item),
              askFooter: true,
            })
          }
          if (!item.retainedDraft) {
            this.interactionSecondaryButton({
              label: this.v12String('ask_skip_label'),
              danger: false,
              action: () => this.skipAskQuestion(item),
              enabled: !this.interactionBusy(item),
              askFooter: true,
            })
          }
          this.askUserPrimaryButton(item)
        }
        .width('100%').flexShrink(0)
          .onAreaChange((_old: Area, area: Area) => {
            this.rememberAskHeight(item.requestId, Number(area.height), true);
            this.syncAskSheetChrome(item, scroll);
          })
      }
    }
    .width('100%').constraintSize({ maxHeight: this.askUserPanelHeight() })
    .alignItems(HorizontalAlign.Start).padding(this.askCardInset)
  }

  /** Plan Review 卡：计划查看 + 批准 / 反馈拒绝。 */
  @Builder
  planReviewCard(item: PendingInteraction) {
    Column({ space: 10 }) {
      this.interactionCardHeader($r('sys.symbol.doc_text'), '计划审批')
      if (this.planEvidence(item).filePath.length > 0) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.doc'))
            .fontSize(uiFontSize(15))
            .fontColor([$r('app.color.text_secondary')])
          Column({ space: 1 }) {
            Text(this.planEvidence(item).fileName)
              .fontSize(uiFontSize(12))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            Text(this.planEvidence(item).compactPath)
              .fontSize(uiFontSize(11))
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 7, bottom: 7 })
        .backgroundColor($r('app.color.bg_chip'))
        .borderRadius(UI_RADIUS_CONTROL)
        .clickEffect(UI_CLICK_EFFECT)
        .onClick(() => this.copyPlainText(this.planEvidence(item).filePath, '已复制计划文件路径'))
      }
      if (this.planEvidence(item).outlineItems.length > 0) {
        Scroll() {
          Row({ space: 6 }) {
            Text('目录')
              .fontSize(uiFontSize(11))
              .fontColor($r('app.color.text_tertiary'))
            ForEach(this.planEvidence(item).outlineItems, (outline: PlanOutlinePresentation) => {
              Text(outline.title)
                .fontSize(uiFontSize(11))
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_secondary'))
                .maxLines(1)
                .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                .backgroundColor($r('app.color.bg_chip'))
                .borderRadius(UI_RADIUS_PILL)
            }, (outline: PlanOutlinePresentation) => outline.id)
            if (this.planEvidence(item).outlineOverflowCount > 0) {
              Text(`+${this.planEvidence(item).outlineOverflowCount}`)
                .fontSize(uiFontSize(11))
                .fontColor($r('app.color.text_tertiary'))
            }
          }
        }
        .width('100%')
        .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
      }
      Row({ space: 8 }) {
        Text(this.planDraftEdited(item) ? '已编辑' : '请检查完整计划后再批准')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_tertiary'))
          .layoutWeight(1)
        Button(this.planDraft(item).editMode ? '完成编辑' : '编辑')
          .type(ButtonType.Normal)
          .height(30)
          .padding({ left: 12, right: 12 })
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.text_primary'))
          .backgroundColor($r('app.color.bg_chip'))
          .borderRadius(UI_RADIUS_PILL)
          .enabled(!this.interactionBusy(item))
          .onClick(() => this.togglePlanEdit(item))
        if (!this.planDraft(item).editMode) {
          Button(this.planDraft(item).expanded ? '收起' : '查看全文')
            .type(ButtonType.Normal)
            .height(30)
            .padding({ left: 12, right: 12 })
            .fontSize(uiFontSize(12))
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.bg_chip'))
            .borderRadius(UI_RADIUS_PILL)
            .onClick(() => this.togglePlanExpanded(item))
        }
      }
      .width('100%')

      if (this.planDraft(item).editMode) {
        TextArea({ text: this.planText(item), placeholder: '输入计划内容' })
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(18))
          .fontColor($r('app.color.code_text'))
          .caretColor($r('app.color.chat_input_caret'))
          .height(220)
          .padding(10)
          .backgroundColor($r('app.color.bg_code'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTROL)
          .enabled(!this.interactionBusy(item))
          .onChange((value: string) => this.updatePlanText(item, value))
      } else {
        Text(this.planText(item).length > 0 ? this.planText(item) : '计划内容为空')
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(18))
          .fontColor($r('app.color.code_text'))
          .maxLines(this.planDraft(item).expanded ? 1000 : 8)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding(10)
          .backgroundColor($r('app.color.bg_code'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTROL)
      }

      if (this.planDraft(item).feedbackOpen) {
        TextArea({ text: this.planDraft(item).feedback, placeholder: '说明需要修改的内容…' })
          .fontSize(uiFontSize(13))
          .lineHeight(uiLineHeight(19))
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_placeholder'))
          .caretColor($r('app.color.chat_input_caret'))
          .constraintSize({ minHeight: 76, maxHeight: 140 })
          .padding(10)
          .backgroundColor($r('app.color.bg_page'))
          .border({ width: 1, color: $r('app.color.border') })
          .borderRadius(UI_RADIUS_CONTROL)
          .enabled(!this.interactionBusy(item))
          .onChange((value: string) => this.updatePlanFeedback(item, value))
      }

      if (this.interactionResolveError(item).length > 0) {
        Text(this.interactionResolveError(item))
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.danger'))
          .width('100%')
      }

      Row({ space: 8 }) {
        this.interactionSecondaryButton({
          label: this.planDraft(item).feedbackOpen ? '提交反馈' : '反馈修改',
          danger: true,
          action: () => this.requestPlanFeedback(item),
          enabled: !this.interactionBusy(item)
            && (!this.planDraft(item).feedbackOpen || this.planDraft(item).feedback.trim().length > 0),
          askFooter: false,
        })
        Row().layoutWeight(1)
        this.interactionPrimaryButton({
          label: '批准计划',
          action: () => this.resolveInteraction(item, this.planDecision(item, true)),
          enabled: !this.interactionBusy(item) && this.planText(item).trim().length > 0,
        })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .transition(uiOverlayTransition())
  }

  private hasVisibleMessageBody(item: RenderMessageItem): boolean {
    return item.body.trim().length > 0 || item.mdBlocks.length > 0 || item.segments.length > 0
      || item.richParts.length > 0;
  }

  private attachmentTitle(file: RemoteSerializedAttachment): string {
    if (file.name.length > 0) return file.name;
    if (file.originalName.length > 0) return file.originalName;
    return '附件';
  }

  private attachmentMeta(file: RemoteSerializedAttachment): string {
    const parts: string[] = [];
    if (file.ext.length > 0) parts.push(file.ext.toUpperCase());
    else if (file.category.length > 0) parts.push(file.category.toUpperCase());
    if (file.size > 0) parts.push(attachmentSizeLabel(file.size));
    return parts.length > 0 ? parts.join(' · ') : '文件';
  }

  private openDeliveredFile(file: DeliveredFile): void {
    const mimeType = composerFileMimeType(file.name, '');
    if (isImageMimeType(mimeType)) {
      const ref = this.deliveredFileImageRef(file);
      this.openImagePreview(ref, [ref]);
      return;
    }
    void this.openGeneratedFile(file.path, file.title, mimeType, file.url);
  }

  private async shareDeliveredFileSelection(
    files: DeliveredFile[], visible: () => boolean, progress: (index: number) => void,
  ): Promise<void> {
    const lifecycle = this.pageLifecycleGeneration;
    const account = AppServices.instance.auth.cacheAccountId;
    const device = this.deviceId;
    const session = this.sessionId;
    const current = (): boolean => visible() && this.isCurrentPageLifecycle(lifecycle)
      && this.deviceId === device && this.sessionId === session && AppServices.instance.auth.cacheAccountId === account;
    await shareDeliveredFiles(getContext(this) as common.UIAbilityContext, files,
      (file: DeliveredFile): Promise<string> => this.resolveDownloadableUrl(
        AppServices.instance.isSharedTaskPeer(device) ? file.url : this.normalizeMarkdownImageUrl(file.path), '', true, true),
      current, progress);
  }

  private async openMessageFile(file: RemoteSerializedAttachment): Promise<void> {
    const raw = file.path.length > 0 ? file.path : file.url;
    await this.openGeneratedFile(raw, this.attachmentTitle(file), file.mimeType, file.url);
  }

  private absoluteRemoteFilePath(raw: string): string {
    const target = generatedFileTarget(raw);
    if (!target) return '';
    const normalized = this.normalizeMarkdownImageUrl(target);
    if (!normalized.startsWith('xdt-file://')) return '';
    const query = normalized.indexOf('?');
    return query >= 0 ? queryValue(normalized.slice(query + 1), 'path') : '';
  }

  private async openChatWorkdirLink(raw: string, title: string): Promise<void> {
    const sequence = ++this.workdirLinkRead;
    const device = this.deviceId;
    const session = this.sessionId;
    const root = this.session()?.workingDir ?? '';
    const lifecycle = this.pageLifecycleGeneration;
    const relative = this.fileBrowserRelative(raw);
    const current = (): boolean => sequence === this.workdirLinkRead && this.deviceId === device &&
      this.sessionId === session && root === (this.session()?.workingDir ?? '') &&
      this.isCurrentPageLifecycle(lifecycle);
    if (relative !== null) {
      if (!relative || /[\\/]$/.test(this.absoluteRemoteFilePath(raw))) {
        this.showProjectActions(relative);
        return;
      }
      // Mobile uses a remote type verdict. Resolve only on click, with the
      // existing workdir-scoped read rather than a new general stat capability.
      try {
        const rows = workdirEntries(await AppServices.instance.invokeOwnedWorkdir(device,
          new WorkdirRequest('listDir', root, workdirParent(relative)), current));
        if (!current()) return;
        const entry = rows.find((item: WorkdirEntry): boolean => item.path === relative);
        if (entry?.folder === true) { this.showProjectActions(relative); return; }
        if (entry !== undefined) { this.showProjectActions(workdirParent(relative), relative); return; }
      } catch (_error) {
        if (!current()) return;
      }
    }
    if (current()) await this.openGeneratedFile(raw, title);
  }

  private beginFilePreview(title: string, path: string, mimeType: string, downloadableRaw: string): number {
    const generation = ++this.filePreviewGeneration;
    this.fileShareError = '';
    this.filePreviewOpen = true;
    this.filePreviewTitle = title;
    this.filePreviewPath = path;
    this.filePreviewDownloadRaw = downloadableRaw;
    this.filePreviewMimeType = mimeType;
    this.filePreviewText = '';
    this.filePreviewTruncated = false;
    this.releaseFilePreviewPages();
    this.filePreviewImageUrl = '';
    this.filePreviewMediaUrl = '';
    this.filePreviewError = '';
    return generation;
  }

  private async openGeneratedFile(
    raw: string,
    title: string = '',
    mimeType: string = '',
    downloadableRaw: string = '',
  ): Promise<void> {
    const directory = this.absoluteRemoteFilePath(raw);
    if (/[\\/]$/.test(directory)) {
      const relative = this.fileBrowserRelative(raw);
      if (relative !== null) { this.showProjectActions(relative); return; }
    }
    const generation = this.beginFilePreview(title.length > 0 ? title : fileTitleOf(raw), raw, mimeType, downloadableRaw);
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const remotePath = this.absoluteRemoteFilePath(raw);
    const textPreviewable = isTextFileReference(remotePath)
      || isTextFileReference(raw) || isTextFileReference(this.filePreviewTitle);
    const nameKind = attachmentPreviewKind(this.filePreviewTitle, mimeType);
    const mediaKind = nameKind === 'file' ? attachmentPreviewKind(remotePath, mimeType) : nameKind;
    const playable = mediaKind === 'video' || mediaKind === 'audio';
    this.filePreviewStatus = textPreviewable || playable ? 'loading' : 'unsupported';
    if (!textPreviewable && !playable) return;

    const current = (): boolean => generation === this.filePreviewGeneration && this.isCurrentPageLifecycle(lifecycleGeneration);
    const session = this.session();
    const canUseDirectTextRead = !AppServices.instance.isSharedTaskPeer(deviceId) && remotePath.length > 0
      && (session?.remoteHostId ?? '').length === 0;
    try {
      if (canUseDirectTextRead) {
        const result = await AppServices.instance.messages.readTextFilePreview(deviceId, remotePath);
        if (generation !== this.filePreviewGeneration
          || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
        if (readBool(result, 'success', false) && typeof result['data'] === 'string') {
          this.showTextPreview(await readTextAttachmentPreview(getContext(this) as common.UIAbilityContext,
            result['data'] as string, current), current);
          return;
        }
        if (readStr(result, 'reason') !== 'oversize' && !readBool(result, 'transferRequired', false)) {
          this.filePreviewError = readStr(result, 'error') || '文件暂时无法读取';
          this.filePreviewStatus = 'error';
          return;
        }
      }
      // SSH 文件必须保留 sessionId / remoteHostId / workdir，让 Desktop 在远端主机
      // 上读取；绝不能把相同路径降级为 Desktop 本机文件。
      const source = remotePath.length > 0
        ? this.normalizeMarkdownImageUrl(generatedFileTarget(raw))
        : (downloadableRaw.length > 0 ? downloadableRaw : raw);
      const url = await this.resolveDownloadableUrl(source, mimeType, false);
      if (generation !== this.filePreviewGeneration
        || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (url.length === 0) throw new Error('文件暂时无法读取');
      if (playable) {
        this.filePreviewMediaUrl = url;
        this.filePreviewStatus = 'ready';
        return;
      }
      this.showTextPreview(await loadTextAttachmentPreview(getContext(this) as common.UIAbilityContext, url, current), current);
    } catch (e) {
      if (generation !== this.filePreviewGeneration
        || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.filePreviewError = e instanceof Error && exceedsAgentNetFileLimit(e.message)
        ? this.v12String('v170_agent_net_file_limit')
        : e instanceof Error && e.message !== TEXT_PREVIEW_BINARY ? e.message : '文件暂时无法读取';
      this.filePreviewStatus = 'error';
    }
  }

  private releaseFilePreviewPages(): void {
    this.filePreviewPages?.release();
    this.filePreviewPages = null;
  }

  private showTextPreview(preview: TextAttachmentPreview, current: () => boolean): void {
    if (!current()) {
      preview.pages?.release();
      return;
    }
    this.filePreviewText = preview.text;
    this.filePreviewTruncated = preview.truncated;
    this.filePreviewPages = preview.pages ?? null;
    if (!preview.truncated && preview.pages === undefined) this.prepareSvgPreview();
    this.filePreviewStatus = 'ready';
  }

  private closeFilePreview(): void {
    this.filePreviewGeneration += 1;
    this.filePreviewOpen = false;
    this.filePreviewStatus = 'idle';
    this.filePreviewText = '';
    this.filePreviewTruncated = false;
    this.releaseFilePreviewPages();
    this.filePreviewImageUrl = '';
    this.filePreviewMediaUrl = '';
    this.filePreviewError = '';
  }

  private filePreviewIsPdf(): boolean {
    return this.filePreviewMimeType.toLowerCase() === 'application/pdf'
      || /\.pdf(?:$|[?#])/i.test(this.filePreviewTitle)
      || /\.pdf(?:$|[?#])/i.test(this.filePreviewPath);
  }

  private prepareSvgPreview(): void {
    if (this.filePreviewMimeType.toLowerCase() !== 'image/svg+xml'
      && !/\.svg(?:$|[?#])/i.test(this.filePreviewTitle)
      && !/\.svg(?:$|[?#])/i.test(this.filePreviewPath)) return;
    if (!/^\s*<svg[\s>]/i.test(this.filePreviewText) && !/^\s*<\?xml[\s\S]*?<svg[\s>]/i.test(this.filePreviewText)) return;
    const bytes = util.TextEncoder.create('utf-8').encodeInto(this.filePreviewText);
    this.filePreviewImageUrl = 'data:image/svg+xml;base64,' + new util.Base64Helper().encodeToStringSync(bytes);
  }

  private async sharePreviewFile(): Promise<void> {
    if (this.fileShareBusy) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const previewGeneration = this.filePreviewGeneration;
    const path = this.absoluteRemoteFilePath(this.filePreviewPath);
    const title = path ? fileTitleOf(path) : this.filePreviewTitle;
    const mimeType = this.filePreviewMimeType;
    const source = this.filePreviewDownloadRaw.length > 0
      ? this.filePreviewDownloadRaw : this.filePreviewPath;
    const current = (): boolean => previewGeneration === this.filePreviewGeneration && this.isCurrentPageLifecycle(lifecycleGeneration);
    this.fileShareBusy = true;
    this.fileShareError = '';
    try {
      const normalized = this.absoluteRemoteFilePath(source).length > 0
        ? this.normalizeMarkdownImageUrl(generatedFileTarget(source)) : source;
      const url = await this.resolveDownloadableUrl(normalized, mimeType, true, true);
      if (previewGeneration !== this.filePreviewGeneration
        || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (url.length === 0) throw new Error('文件暂时无法下载');
      const context = getContext(this) as common.UIAbilityContext;
      if (this.filePreviewIsPdf()) await this.remoteFileService.openPdfUrl(context, url, title);
      else await this.remoteFileService.shareUrl(context, url, title, current);
    } catch (e) {
      if (current()) {
        const kind = shareFailureKind(e instanceof Error ? e.message : '');
        this.fileShareError = kind === 'denied' ? $r('app.string.generated_file_denied') :
          kind === 'missing' ? $r('app.string.generated_file_missing') :
            kind === 'limit' ? $r('app.string.v170_agent_net_file_limit') : $r('app.string.generated_file_failed');
      }
    } finally {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.fileShareBusy = false;
    }
  }

  private async openToolMedia(payload: RenderMediaPayload): Promise<void> {
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const previewGeneration = this.filePreviewGeneration;
    let url = '';
    let overLimit = false;
    try {
      url = await this.resolveDownloadableUrl(payload.url, payload.mimeType, true);
    } catch (error) {
      overLimit = error instanceof Error && exceedsAgentNetFileLimit(error.message);
    }
    if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
    if (url.length === 0) {
      uiToast(this.getUIContext(), overLimit ? this.v12String('v170_agent_net_file_limit') : '媒体暂时不可用，请稍后重试');
      return;
    }
    if (previewGeneration !== this.filePreviewGeneration) return;
    this.beginFilePreview(payload.title.length > 0 ? payload.title : fileTitleOf(payload.url),
      '', payload.mimeType, payload.url);
    this.filePreviewMediaUrl = url;
    this.filePreviewStatus = 'ready';
  }

  private async resolveDownloadableUrl(raw: string, mimeType: string, skipCache: boolean, sharing: boolean = false): Promise<string> {
    const deviceId = this.deviceId;
    const url = normalizeImageUrlScheme(raw.trim());
    if (AppServices.instance.isSharedTaskPeer(deviceId)) {
      const guest = AppServices.instance.sharedGuest(deviceId);
      if (!guest) throw new Error('ACCESS_REVOKED');
      const result = recordOrEmpty(await guest.fetch(url)); return readStr(result, 'getUrl');
    }
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    const parsed = parseAttachmentOssRef(url);
    if (parsed !== null) {
      try {
        return await this.resolveOssUrl(parsed.ossKey);
      } catch (e) {
        if (e instanceof Error && (sharing || exceedsAgentNetFileLimit(e.message))) throw e;
        return '';
      }
    }
    if (!/^(?:xdt-image|xdt-video|xdt-audio|cindy-media|xdt-file):\/\//i.test(url)) return '';
    try {
      const fetched = await AppServices.instance.messages.fetchRemoteMedia(
        deviceId, url, false, skipCache);
      if (fetched.ossKey.length > 0) return await this.resolveOssUrl(fetched.ossKey);
      if (fetched.inlineBase64.length > 0 && (sharing || mimeType.toLowerCase().startsWith('image/'))) {
        const resolvedMime = mimeType.length > 0 ? mimeType : (fetched.mimeType || 'application/octet-stream');
        return `data:${resolvedMime};base64,${fetched.inlineBase64}`;
      }
      return '';
    } catch (e) {
      if (e instanceof Error && (sharing || exceedsAgentNetFileLimit(e.message))) throw e;
      return '';
    }
  }

  private messageVerticalPadding(item: RenderMessageItem): number {
    if (item.kind !== 'user') return 4;
    return item.body.length > 140 || item.body.includes('\n') ? 12 : 8;
  }

  /**
   * 使用明确数值打断“气泡百分比 maxWidth + 内部文字 100%”的循环测量。
   * ArkUI 动态插入消息时可能先按外层宽度排文字、再收窄气泡，导致文字越界；
   * 重新进入会话后的完整测量才会恢复。短消息仍由内容决定实际宽度。
   */
  private userMessageBubbleMaxWidth(): number {
    const areaWidth = this.messageAreaWidth > 0
      ? this.messageAreaWidth : USER_MESSAGE_BUBBLE_FALLBACK_AREA_WIDTH;
    const contentWidth = Math.max(1, areaWidth - this.messageHorizontalPadding() * 2);
    return Math.max(1, Math.floor(contentWidth * USER_MESSAGE_BUBBLE_MAX_RATIO));
  }

  /**
   * ArkUI 的全宽 Markdown 子树需要在测量前拿到确定的父宽度：列表必须固定；
   * 普通正文预计超过一行时也必须固定，否则 Text 会按单行自然宽度排版后被裁切。
   */
  private userMessageNeedsFixedBubbleWidth(item: RenderMessageItem): boolean {
    if (item.kind !== 'user') return false;
    if (item.images.length > 0 || item.files.length > 0) return true;
    for (let i = 0; i < item.mdBlocks.length; i++) {
      if (item.mdBlocks[i].type === 'list') return true;
    }
    for (let segmentIndex = 0; segmentIndex < item.segments.length; segmentIndex++) {
      const blocks = item.segments[segmentIndex].mdBlocks;
      for (let blockIndex = 0; blockIndex < blocks.length; blockIndex++) {
        if (blocks[blockIndex].type === 'list') return true;
      }
    }
    return this.estimatedUserMessageLines(item.body) > 1;
  }

  /** 长消息及非 user 正文需要把 Markdown 子树锁在当前消息内容区。 */
  private messageContentUsesFixedWidth(item: RenderMessageItem): boolean {
    return item.kind !== 'user' || this.userMessageNeedsFixedBubbleWidth(item);
  }

  private hasMessageActions(item: RenderMessageItem): boolean {
    return !item.hidden && (item.kind === 'user'
      || (item.kind === 'assistant' && item.isTurnFinalAssistant));
  }

  private collapsedMessageLines(item: RenderMessageItem): number {
    return collapsedUserMessageLineLimit(
      item.message !== undefined && item.message.automationOrigin,
    );
  }

  private plainMessageExpandKey(item: RenderMessageItem): string {
    return `plain-${item.key}`;
  }

  /**
   * ArkUI 当前没有把 Markdown 子树的真实行数回传给父层；按字符显示宽度做与
   * Mobile 首轮粗筛同用途的保守估算。CJK 计一格，ASCII 计半格，约 21 格/行。
   */
  private estimatedUserMessageLines(text: string): number {
    const rows = text.replace(/\r\n/g, '\n').split('\n');
    let total = 0;
    for (let rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      const row = rows[rowIndex];
      let units = 0;
      for (let i = 0; i < row.length; i++) {
        units += row.charCodeAt(i) > 255 ? 1 : 0.5;
      }
      total += Math.max(1, Math.ceil(units / 21));
    }
    return total;
  }

  /** 结构化粘贴段继续走 chip；这里补普通 user 长消息的整条收起。 */
  private shouldCollapsePlainUserMessage(item: RenderMessageItem): boolean {
    if (item.kind !== 'user' || item.body.trim().length === 0) return false;
    for (let i = 0; i < item.segments.length; i++) {
      if (item.segments[i].isPasted) return false;
    }
    const automation = item.message !== undefined && item.message.automationOrigin;
    return shouldAutoCollapseUserMessage(item.body, automation);
  }

  private isUserBodyFolded(item: RenderMessageItem): boolean {
    return !this.isIn(this.expandedTextBlocks, this.plainMessageExpandKey(item));
  }

  private toggleUserBodyFold(item: RenderMessageItem): void {
    if (this.shareSelectionActive) return;
    const wasExpanded = !this.isUserBodyFolded(item);
    this.toggleTextBlock(this.plainMessageExpandKey(item));
    if (!wasExpanded) return;
    const generation = this.pageLifecycleGeneration;
    const section = this.questionReadingSection;
    setTimeout((): void => {
      if (!this.isCurrentPageLifecycle(generation) || section !== this.questionReadingSection
        || !this.isUserBodyFolded(item) || this.listTouchActive) return;
      const index = this.currentReadingItems().findIndex((row: RenderItem): boolean => row.key === item.key);
      if (index < 0) return;
      const listIndex = this.currentReadingListIndex(index);
      const scroller = this.currentReadingScroller();
      const start = section !== null ? this.questionReadingVisibleStart : this.visibleStartIndex;
      const end = section !== null ? this.questionReadingVisibleEnd : this.visibleEndIndex;
      try {
        const rect = scroller.getItemRect(listIndex);
        if (rect.height > 0) {
          const bottom = rect.y + rect.height;
          if (rect.y >= 0 || (bottom > UI_TOUCH_TARGET_MIN && bottom <= this.messageAreaHeight)) return;
        } else if (listIndex >= start && listIndex <= end) {
          return;
        }
        scroller.scrollToIndex(listIndex, true, ScrollAlign.START);
      } catch (_) {
        // The virtualized row can unmount between this check and the scroll call.
      }
    }, UI_MOTION_BASE);
  }

  @Builder
  foldableUserMessageBody(item: RenderMessageItem) {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.messageBodyContent(item)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (this.isUserBodyFolded(item)) {
        Row()
          .width('100%')
          .height(28)
          .position({ left: 0, bottom: 0 })
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [[Color.Transparent, 0], [$r('app.color.bg_card'), 1]],
          })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
      }
    }
    .width('100%')
    .constraintSize({
      maxHeight: this.isUserBodyFolded(item)
        ? Math.ceil(this.collapsedMessageLines(item) * UI_CHAT_BODY_LINE_FP * readingMultiplier(this.readingSize) * getSystemFontSizeScale()) : undefined,
    })
    .clip(true)

    Button(this.isUserBodyFolded(item) ? $r('app.string.user_message_expand') : $r('app.string.v138_collapse'))
      .type(ButtonType.Normal)
      .buttonStyle(ButtonStyleMode.TEXTUAL)
      .fontSize(UI_FONT_ACTION_SMALL)
      .fontColor($r('app.color.accent'))
      .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
      .padding(0)
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => this.toggleUserBodyFold(item))
  }

  @Builder
  messageBodyContent(item: RenderMessageItem) {
    if (item.kind === 'error' && errorContent(item.message?.content).reason === 'acp-action-required') {
      Text(errorContent(item.message?.content).text).fontSize(UI_FONT_BODY).fontColor($r('app.color.text_primary'))
    } else if (item.errorGuidance) {
      Text(this.agentErrorGuidanceText(item.errorGuidance, item.errorProviderId, errorContent(item.message?.content).text,
        errorContent(item.message?.content).toolLoop))
        .fontSize(UI_FONT_BODY)
        .fontColor($r('app.color.text_primary'))
    } else if (item.kind === 'user' && item.segments.length > 1) {
      ForEach(item.segments, (seg: RenderTextSegment) => {
        if (seg.isPasted) {
          this.pastedChip(item, seg)
        } else if (seg.mdBlocks.length > 0) {
          this.mdBlocks(seg.mdBlocks, true, this.messageContentUsesFixedWidth(item))
        }
      }, (seg: RenderTextSegment) => `${item.key}-${seg.seq}`)
    } else if (item.kind === 'user' && item.segments.length > 0 && item.segments[0].isPasted) {
      this.pastedBlock(item, item.segments[0])
    } else if (item.richParts.length > 0) {
      this.richAnswerBody(item)
    } else if (item.mdBlocks.length > 0) {
      this.mdBlocks(item.mdBlocks,
        item.message === undefined || item.message.isStreaming !== true,
        this.messageContentUsesFixedWidth(item))
    }
  }

  @Builder
  messageActionButton(symbol: Resource, label: string, action: () => void) {
    UiIconButton({ glyph: symbol, label, onAction: action })
  }

  private currentPresentationItem(item: RenderMessageItem): RenderMessageItem | null {
    return resolvePresentationMessage(this.currentReadingItems(), item, this.sessionId);
  }

  private sourceTaskForMessage(item: RenderMessageItem): TaskSourceTarget | undefined {
    if (item.message?.role !== 'user' || item.message.isSyntheticTrigger) return undefined;
    return messageTaskSource(item.message.agentMeta, this.deviceId,
      AppServices.instance.isSharedTaskPeer(this.deviceId));
  }

  private openMessageTaskSource(item: RenderMessageItem): void {
    const current = this.currentPresentationItem(item);
    if (current === null) return;
    const source = this.sourceTaskForMessage(current);
    if (source !== undefined) this.openTaskSource(source);
  }

  private openTaskSource(source: TaskSourceTarget): void {
    if (!this.paneActive || this.shareSelectionActive || AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    const target = this.resolveSourceTask(source);
    if (target.deviceId === this.deviceId && target.sessionId === this.sessionId) {
      if (!target.messageClientId) return;
      this.jumpToMessageClientId(target.messageClientId);
      return;
    }
    const scope = this.presentationScope();
    void this.getUIContext().getRouter().pushUrl({ url: 'pages/TaskPage', params: {
      deviceId: target.deviceId, sessionId: target.sessionId, message: target.messageClientId,
    } }).catch(() => {
      if (this.isCurrentPresentationScope(scope)) uiToast(this.getUIContext(), this.v12String('v142_task_source_unavailable'));
    });
  }

  private taskCreationSourceShown(): boolean {
    return this.shownTaskCreationSource !== undefined && !this.isTeammateConversation() && !this.shareSelectionActive;
  }

  private taskCreationSourceLabel(): string {
    const title = this.shownTaskCreationSource?.title ?? '';
    return title ? this.v12String('v142_task_created_by_named', title) : this.v12String('v142_task_created_by');
  }

  @Builder
  taskCreationSourceLink() {
    if (this.shownTaskCreationSource !== undefined) {
      Row() {
        Button() {
          Row({ space: 6 }) {
            Image($r('app.media.task_source_corner_down_right'))
              .width(uiFontSize(14)).height(uiFontSize(14)).objectFit(ImageFit.Contain)
              .fillColor($r('app.color.text_secondary'))
              .flexShrink(0)
            Text(this.taskCreationSourceLabel())
              .fontSize(uiFontSize(13)).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_secondary'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .flexShrink(1)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(uiFontSize(14))
              .fontColor([$r('app.color.text_tertiary')])
              .flexShrink(0)
          }
        }
        .type(ButtonType.Normal)
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN, maxWidth: '100%' })
        .padding({ left: 8, right: 8 })
        .backgroundColor(Color.Transparent)
        .borderRadius(UI_RADIUS_CONTROL)
        .onClick(() => {
          if (this.shownTaskCreationSource !== undefined) this.openTaskSource(this.shownTaskCreationSource);
        })
      }
      .width('100%')
      .height(UI_TOUCH_TARGET_MIN)
      .padding({ left: 8, right: 16 })
      .justifyContent(FlexAlign.Start)
    }
  }

  private presentationSourceBadges(item: RenderMessageItem): MessageSourceBadge[] {
    return item.message?.role === 'user' && !item.message.isSyntheticTrigger
      && !AppServices.instance.isSharedTaskPeer(this.deviceId)
      ? messageSourceBadges(item.message.agentMeta, this.sourceViewerDeviceId, this.sourceDeviceNames,
        this.v12String('v134_unnamed_computer')) : [];
  }

  private sourceBadgeLabel(badge: MessageSourceBadge): string {
    if (badge.kind === 'mobile' || badge.kind === 'desktop') {
      const name = badge.kind === 'mobile' ? 'v132_source_device_mobile' : 'v132_source_device_desktop';
      return badge.name.length > 0 ? this.v12String(name + '_named', badge.name) : this.v12String(name);
    }
    if (badge.kind === 'mcpApp') return this.v12String('v133_source_mcp_app_named', badge.name);
    const name = badge.kind === 'plugin' ? 'v132_source_plugin' : 'v132_session_origin';
    return badge.name.length > 0 ? this.v12String(name + '_named', badge.name) : this.v12String(name);
  }

  private sourceBadgeIdLabel(badge: MessageSourceBadge): string {
    const name = badge.kind === 'plugin' ? 'v132_source_plugin_id'
      : badge.kind === 'mcpApp' ? 'v133_source_mcp_server_id'
      : badge.kind === 'session' ? 'v132_source_session_id' : 'v132_source_device_id';
    return badge.id.length > 0 ? this.v12String(name, badge.id) : '';
  }

  private showSourceBadgeActions(item: RenderMessageItem, badge: MessageSourceBadge): void {
    if (this.shareSelectionActive || this.currentPresentationItem(item) === null || badge.id.length === 0) return;
    const scope = this.presentationScope();
    const copyAction = (): void => {
      if (!this.isCurrentPresentationScope(scope)) return;
      this.copyPlainText(badge.id, this.v12String('v132_source_id_copied'), scope);
    };
    this.sourceBadgeSheetTitle = this.sourceBadgeLabel(badge);
    this.sourceBadgeSheetMessage = this.sourceBadgeIdLabel(badge);
    this.sourceBadgeSheetSettings = badge.kind === 'mobile' || badge.kind === 'desktop';
    this.sourceBadgeSheetCopy = (): void => { this.sourceBadgeSheetOpen = false; copyAction(); };
    this.sourceBadgeSheetOpenSettings = (): void => {
      this.sourceBadgeSheetOpen = false;
      if (!this.isCurrentPresentationScope(scope)) return;
      if (this.sourceDeviceDirectoryLoaded && !this.sourceDeviceNames.has(badge.id)) {
        uiToast(this.getUIContext(), this.v12String('v132_source_device_removed'));
        return;
      }
      void this.getUIContext().getRouter().pushUrl({ url: 'pages/SettingsPage' });
    };
    this.sourceBadgeSheetOpen = true;
  }

  /** 消息来源标识的操作：底部表单（复制 ID / 打开设置）。 */
  @Builder
  sourceBadgeSheet() {
    Column({ space: 8 }) {
      Text(this.sourceBadgeSheetMessage)
        .fontSize(uiFontSize(13)).fontColor($r('app.color.text_secondary')).width('100%')
        .copyOption(CopyOptions.LocalDevice)
      UiSheetActionRow({ label: this.v12String('v132_source_copy_id'), symbol: $r('sys.symbol.doc_text'),
        onAction: (): void => this.sourceBadgeSheetCopy() })
      if (this.sourceBadgeSheetSettings) {
        UiSheetActionRow({ label: this.v12String('v132_source_open_settings'), symbol: $r('sys.symbol.gearshape'),
          onAction: (): void => this.sourceBadgeSheetOpenSettings() })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 16 })
  }

  @Builder
  messageSourceLabels(item: RenderMessageItem) {
    Column() {
      ForEach(this.presentationSourceBadges(item), (badge: MessageSourceBadge) => {
        Button() {
          Text(this.sourceBadgeLabel(badge))
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(16))
            .fontColor(badge.kind === 'session' && this.sourceTaskForMessage(item) !== undefined
              ? $r('app.color.accent') : $r('app.color.text_tertiary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(item.kind === 'user' ? TextAlign.End : TextAlign.Start)
            .width('100%')
        }
        .type(ButtonType.Normal)
        .constraintSize({ minHeight: 44 })
        .width('100%')
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(UI_RADIUS_CONTROL)
        .clickEffect(badge.id.length > 0 ? UI_LIST_CLICK_EFFECT : undefined)
        .accessibilityText(this.sourceBadgeLabel(badge) + ' ' + this.sourceBadgeIdLabel(badge))
        .onClick(() => {
          if (badge.kind === 'session' && this.sourceTaskForMessage(item) !== undefined) this.openMessageTaskSource(item);
          else this.showSourceBadgeActions(item, badge);
        })
        .gesture(LongPressGesture({ repeat: false }).onAction(() => this.showSourceBadgeActions(item, badge)))
      }, (badge: MessageSourceBadge) => JSON.stringify([
        this.presentationAccountKey, this.deviceId, this.sessionId, item.key, badge.kind, badge.id, badge.name]))
    }
    .width(item.kind === 'user' ? '86%' : '100%')
    .alignSelf(item.kind === 'user' ? ItemAlign.End : ItemAlign.Start)
  }

  @Builder
  askHistoryBlock(item: RenderMessageItem) {
    Column({ space: 6 }) {
      Column({ space: 12 }) {
        if (this.askHistoryHeaderVisible(item)) {
          Row({ space: 8 }) {
            Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              if (this.askCard(item).kind === 'partial') {
                this.askHistoryPill(this.v12String('ask_history_partial',
                  this.askCard(item).answeredCount, this.askCard(item).items.length))
              }
              if (this.askAnsweredByLabel(item).length > 0) {
                Text(this.askAnsweredByLabel(item)).fontSize(UI_FONT_CAPTION)
                  .fontColor($r('app.color.text_secondary')).margin({ right: 6, top: 2, bottom: 2 })
              }
              if (this.askFollowUpEntry(item) !== undefined) {
                this.askFollowUpStatusPill(item)
              }
            }.layoutWeight(1)
            if (this.askFollowUpAllowed(item)) {
              this.askFollowUpToggle(item)
            }
          }.width('100%').alignItems(VerticalAlign.Center)
        }
        ForEach(this.askCard(item).items, (entry: AskQuestionHistoryItem, index: number) => {
          Column({ space: 8 }) {
            if (entry.title.length > 0) {
              Row({ space: 8 }) {
                Text('Q').fontSize(uiFontSize(13)).fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_tertiary')).width(14)
                Text(entry.title).fontSize(uiFontSize(15)).lineHeight(uiLineHeight(22))
                  .fontColor($r('app.color.text_primary')).layoutWeight(1).copyOption(CopyOptions.LocalDevice)
                if (index === 0 && this.askFollowUpInline(item)) {
                  this.askFollowUpToggle(item)
                }
              }.width('100%').alignItems(VerticalAlign.Top)
            }
            Row({ space: 8 }) {
              Text(entry.status === 'answered' ? '✓' : '–').fontSize(uiFontSize(13))
                .fontColor(entry.status === 'answered' ? $r('app.color.text_primary') : $r('app.color.text_tertiary'))
                .width(14)
              Column({ space: 4 }) {
                if (entry.status === 'answered') {
                  ForEach(entry.answerItems, (answer: string) => {
                    Row({ space: 4 }) {
                      Text(this.askAnswerPresentation(entry, answer).displayLabel)
                        .fontSize(uiFontSize(15)).lineHeight(uiLineHeight(22))
                        .fontColor($r('app.color.text_primary')).layoutWeight(1).copyOption(CopyOptions.LocalDevice)
                      if (this.askAnswerPresentation(entry, answer).recommended) {
                        this.askRecommendedBadge()
                      }
                    }.width('100%').alignItems(VerticalAlign.Top)
                    .accessibilityText(this.askAnswerPresentation(entry, answer).recommended
                      ? this.v12String('ask_recommended_option', this.askAnswerPresentation(entry, answer).displayLabel) : '')
                  }, (answer: string, answerIndex: number) => `${item.key}:answer:${index}:${answerIndex}`)
                } else {
                  Text(this.askHistoryStatusText(item, entry)).fontSize(uiFontSize(15)).lineHeight(uiLineHeight(22))
                    .fontColor($r('app.color.text_secondary')).width('100%')
                }
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              if (index === 0 && entry.title.length === 0 && this.askFollowUpInline(item)) {
                this.askFollowUpToggle(item)
              }
            }.width('100%').alignItems(VerticalAlign.Top)
            if (entry.status === 'unanswered' && this.askFollowUpDrafts.has(item.key)) {
              this.askFollowUpEditor(item, entry)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: index > 0 ? 12 : 0 })
          .border({ width: { top: index > 0 ? 0.5 : 0 }, color: { top: $r('app.color.border') } })
        }, (entry: AskQuestionHistoryItem, index: number) => `${item.key}:ask:${index}:${entry.status}`)
        if (this.askFollowUpDrafts.has(item.key) && this.askFollowUpAllowed(item)) {
          Column({ space: 8 }) {
            Text($r('app.string.ask_followup_disclaimer')).fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.text_secondary')).width('100%')
            Row() {
              Blank().layoutWeight(1)
              this.interactionSecondaryButton({
                label: this.v12String('ask_followup_cancel'), danger: false, askFooter: true,
                enabled: this.askFollowUpBusyKey !== item.key, action: () => this.closeAskFollowUp(item.key),
              })
              this.askFollowUpSendButton(item)
            }.width('100%')
          }.width('100%')
        }
      }
      .width(this.userMessageBubbleMaxWidth())
      .padding(12)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.bg_card'))
      .border({ width: 1, color: $r('app.color.chat_bubble_border') })
      .borderRadius(UI_RADIUS_CONTAINER)

      Row({ space: 4 }) {
        Text(this.timeLabel(item.message !== undefined ? item.message.createdAt : ''))
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.chat_text_secondary'))
        this.messageActionButton($r('sys.symbol.rectangle_on_rectangle'), '复制消息', () => this.copyMessage(item))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
  }

  @Builder
  askHistoryPill(label: string) {
    Text(label).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
      .padding({ left: 8, right: 8, top: 2, bottom: 2 }).backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_PILL).margin({ right: 6, top: 2, bottom: 2 })
  }

  @Builder
  askFollowUpStatusPill(item: RenderMessageItem) {
    if (this.askFollowUpEntry(item)?.status === 'sent') {
      Row({ space: 2 }) {
        Text($r('app.string.ask_followup_sent')).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
        SymbolGlyph($r('sys.symbol.arrow_up_right')).fontSize(UI_FONT_CAPTION)
          .fontColor([$r('app.color.text_secondary')])
      }.padding({ left: 8, right: 8, top: 2, bottom: 2 }).backgroundColor($r('app.color.bg_chip'))
        .borderRadius(UI_RADIUS_PILL).margin({ right: 6, top: 2, bottom: 2 }).clickEffect(UI_CLICK_EFFECT)
        .onClick(() => this.jumpToMessageClientId(this.askFollowUpEntry(item)?.clientId ?? ''))
    } else {
      this.askHistoryPill(this.v12String('ask_followup_sending'))
    }
  }

  @Builder
  askFollowUpToggle(item: RenderMessageItem) {
    Text(this.askFollowUpDrafts.has(item.key) ? this.v12String('ask_followup_cancel')
      : this.askFollowUpEntry(item) !== undefined ? this.v12String('ask_followup_add') : this.v12String('ask_followup_answer'))
      .fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
      .fontColor(this.askFollowUpEntry(item) !== undefined ? $r('app.color.text_secondary') : $r('app.color.text_primary'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor(this.askFollowUpEntry(item) !== undefined ? Color.Transparent : $r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_PILL).flexShrink(0)
      .responseRegion({ x: -6, y: -8, width: '100%+12', height: '100%+16' })
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => this.toggleAskFollowUp(item.key))
  }

  @Builder
  askFollowUpEditor(item: RenderMessageItem, entry: AskQuestionHistoryItem) {
    Column() {
      ForEach(this.askFollowUpOptions(entry), (opt: AskOptionPresentation, optIndex: number) => {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.askFollowUpSelected(item.key, entry, opt.label)) {
              SymbolGlyph($r('sys.symbol.checkmark')).fontSize(uiFontSize(14))
                .fontColor([$r('app.color.chat_cta_text')])
            }
          }.width(20).height(20).flexShrink(0)
            .backgroundColor(this.askFollowUpSelected(item.key, entry, opt.label) ? $r('app.color.chat_cta') : Color.Transparent)
            .border({ width: 1.5, color: this.askFollowUpSelected(item.key, entry, opt.label)
              ? $r('app.color.chat_cta') : $r('app.color.text_tertiary') })
            .borderRadius(entry.question['multiSelect'] === true ? UI_RADIUS_CONTROL : UI_RADIUS_PILL)
          Column({ space: 4 }) {
            Row({ space: 4 }) {
              Text(opt.displayLabel).fontSize(uiFontSize(14)).lineHeight(uiLineHeight(20))
                .fontColor($r('app.color.text_primary')).layoutWeight(1)
              if (opt.recommended) {
                this.askRecommendedBadge()
              }
            }.width('100%').alignItems(VerticalAlign.Top)
            if (opt.description.length > 0) {
              Text(opt.description).fontSize(uiFontSize(12)).lineHeight(uiLineHeight(18))
                .fontColor($r('app.color.text_secondary')).width('100%')
            }
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').constraintSize({ minHeight: 46 })
          .padding({ left: 14, right: 14, top: 10, bottom: 10 }).alignItems(VerticalAlign.Center)
          .enabled(this.askFollowUpBusyKey !== item.key).clickEffect(UI_CLICK_EFFECT)
          .accessibilityText(opt.recommended
            ? [this.v12String('ask_recommended_option', opt.displayLabel), opt.description]
              .filter((part: string) => part.length > 0).join(' ') : '')
          .onClick(() => this.selectAskFollowUpOption(item.key, entry, opt.label))
        Divider().strokeWidth(0.5).color($r('app.color.border'))
      }, (opt: AskOptionPresentation, optIndex: number) => `${item.key}:followup:${entry.key}:${optIndex}:${opt.label}`)
      TextInput({ placeholder: this.v12String('ask_followup_input'), text: this.askFollowUpCustom(item.key, entry.key) })
        .onChange((value: string) => this.updateAskFollowUpCustom(item.key, entry, value))
        .fontSize(uiFontSize(14)).fontColor($r('app.color.text_primary'))
        .placeholderColor($r('app.color.text_placeholder')).caretColor($r('app.color.chat_input_caret'))
        .width('100%').height(46).padding({ left: 14, right: 14 }).borderRadius(0)
        .backgroundColor(Color.Transparent).enabled(this.askFollowUpBusyKey !== item.key)
    }.width('100%').border({ width: 0.5, color: $r('app.color.border') })
      .borderRadius(UI_RADIUS_CONTAINER).clip(true)
  }

  /** 发送按钮直接读草稿，选项点击后可用状态当帧刷新。 */
  @Builder
  askFollowUpSendButton(item: RenderMessageItem) {
    Button(this.v12String('ask_followup_send'))
      .type(ButtonType.Normal)
      .height(44)
      .constraintSize({ minWidth: 88 })
      .margin(4)
      .fontSize(uiFontSize(13))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.askFollowUpSendable(item) ? $r('app.color.chat_cta_text') : $r('app.color.text_tertiary'))
      .backgroundColor(this.askFollowUpSendable(item) ? $r('app.color.chat_cta') : $r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_PILL)
      .padding({ left: 16, right: 16 })
      .enabled(this.askFollowUpSendable(item))
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => { void this.submitAskFollowUp(item); })
  }

  private askCard(item: RenderMessageItem): AskUserHistoryCard {
    return item.askHistoryCard ?? new AskUserHistoryCard();
  }

  private askFollowUpEntry(item: RenderMessageItem): AskUserFollowUpEntry | undefined {
    const requestId = this.askCard(item).requestId;
    return requestId.length > 0 ? this.askFollowUpIndex.get(requestId) : undefined;
  }

  /** 只有历史 ask_user 有未答项且未撤回时才能补答；权限和计划审批没有这个入口。 */
  private askFollowUpAllowed(item: RenderMessageItem): boolean {
    return this.askCard(item).canFollowUp && !this.deviceDisabled;
  }

  private askAnsweredByLabel(item: RenderMessageItem): string {
    const card = this.askCard(item);
    if (card.answeredCount === 0) return '';
    if (card.answeredByKind === 'shared_member') {
      return card.answeredByName.length > 0
        ? this.v12String('ask_answered_by_member_named', card.answeredByName) : this.v12String('ask_answered_by_member');
    }
    return card.answeredByKind === 'owner' ? this.v12String('ask_answered_by_owner') : '';
  }

  private askHistoryHeaderVisible(item: RenderMessageItem): boolean {
    return this.askHistoryHasBadges(item) || (this.askFollowUpAllowed(item) && !this.askFollowUpInline(item));
  }

  private askHistoryHasBadges(item: RenderMessageItem): boolean {
    return this.askCard(item).kind === 'partial' || this.askAnsweredByLabel(item).length > 0
      || this.askFollowUpEntry(item) !== undefined;
  }

  /** 没有徽标时，补答按钮并入首题那一行，不单独占一行顶栏（对齐 #14442）。 */
  private askFollowUpInline(item: RenderMessageItem): boolean {
    return !this.askHistoryHasBadges(item) && this.askFollowUpAllowed(item) && this.askCard(item).items.length > 0;
  }

  private askHistoryStatusText(item: RenderMessageItem, entry: AskQuestionHistoryItem): string {
    if (entry.status === 'skipped') return this.v12String('ask_history_skipped');
    if (entry.status === 'withdrawn') {
      const reason = this.askCard(item).withdrawalReason;
      const label = this.v12String('ask_history_withdrawn');
      return reason.length > 0 ? `${label} · ${reason}` : label;
    }
    return this.v12String('ask_history_unanswered');
  }

  private askAnswerPresentation(entry: AskQuestionHistoryItem, answer: string): RecommendedOptionLabel {
    return presentAskAnswerItem(answer, entry.question);
  }

  private askFollowUpOptions(entry: AskQuestionHistoryItem): AskOptionPresentation[] {
    return askOptionPresentations(entry.question);
  }

  private askFollowUpSelected(key: string, entry: AskQuestionHistoryItem, label: string): boolean {
    const draft = this.askFollowUpDrafts.get(key);
    if (draft === undefined) return false;
    if (entry.question['multiSelect'] === true) return (draft.selections.get(entry.key) ?? []).indexOf(label) >= 0;
    return draft.choices.get(entry.key) === label && (draft.customs.get(entry.key) ?? '').trim().length === 0;
  }

  private askFollowUpCustom(key: string, entryKey: string): string {
    return this.askFollowUpDrafts.get(key)?.customs.get(entryKey) ?? '';
  }

  private toggleAskFollowUp(key: string): void {
    if (this.askFollowUpDrafts.has(key)) {
      this.closeAskFollowUp(key);
      return;
    }
    const next = new Map(this.askFollowUpDrafts);
    next.set(key, new AskFollowUpDraft());
    this.askFollowUpDrafts = next;
  }

  private closeAskFollowUp(key: string): void {
    const next = new Map(this.askFollowUpDrafts);
    next.delete(key);
    this.askFollowUpDrafts = next;
  }

  private updateAskFollowUpDraft(key: string, update: (draft: AskFollowUpDraft) => void): void {
    const current = this.askFollowUpDrafts.get(key);
    if (current === undefined) return;
    const draft = copyAskFollowUpDraft(current);
    update(draft);
    const next = new Map(this.askFollowUpDrafts);
    next.set(key, draft);
    this.askFollowUpDrafts = next;
  }

  private selectAskFollowUpOption(key: string, entry: AskQuestionHistoryItem, label: string): void {
    this.updateAskFollowUpDraft(key, (draft: AskFollowUpDraft) => {
      if (entry.question['multiSelect'] === true) {
        const selected = draft.selections.get(entry.key) ?? [];
        draft.selections.set(entry.key, selected.indexOf(label) >= 0
          ? selected.filter((value: string) => value !== label) : selected.concat([label]));
      } else {
        draft.choices.set(entry.key, label);
        draft.customs.set(entry.key, '');
      }
    });
  }

  private updateAskFollowUpCustom(key: string, entry: AskQuestionHistoryItem, value: string): void {
    this.updateAskFollowUpDraft(key, (draft: AskFollowUpDraft) => {
      draft.customs.set(entry.key, value);
      if (entry.question['multiSelect'] !== true && value.trim().length > 0) draft.choices.delete(entry.key);
    });
  }

  /** 按原题编码补答：多选走 JSON 数组，单选自填优先（对齐 Mobile buildAnswers）。 */
  private askFollowUpAnswers(item: RenderMessageItem): Map<string, string> {
    const answers = new Map<string, string>();
    const draft = this.askFollowUpDrafts.get(item.key);
    if (draft === undefined) return answers;
    for (const entry of this.askCard(item).items) {
      if (entry.status !== 'unanswered') continue;
      const custom = (draft.customs.get(entry.key) ?? '').trim();
      if (entry.question['multiSelect'] === true) {
        const selected = draft.selections.get(entry.key) ?? [];
        const parts = this.askFollowUpOptions(entry).map((opt: AskOptionPresentation) => opt.label)
          .filter((label: string) => selected.indexOf(label) >= 0);
        if (custom.length > 0) parts.push(custom);
        if (parts.length > 0) answers.set(entry.key, JSON.stringify(parts));
      } else {
        const value = custom.length > 0 ? custom : (draft.choices.get(entry.key) ?? '');
        if (value.length > 0) answers.set(entry.key, value);
      }
    }
    return answers;
  }

  private askFollowUpSendable(item: RenderMessageItem): boolean {
    return this.askFollowUpBusyKey !== item.key && this.askFollowUpAnswers(item).size > 0;
  }

  private syncAskFollowUpIndex(messages: RemoteMessage[], pendingClientIds: string[]): void {
    const userClientIds: string[] = [];
    for (const message of messages) {
      if (message.role === 'user') userClientIds.push(message.clientId);
    }
    const index = buildAskUserFollowUpIndex(userClientIds, pendingClientIds);
    const parts: string[] = [];
    index.forEach((entry: AskUserFollowUpEntry, requestId: string) => parts.push(`${requestId}:${entry.status}:${entry.clientId}`));
    const signature = parts.join('|');
    if (signature === this.askFollowUpSignature) return;
    this.askFollowUpSignature = signature;
    this.askFollowUpIndex = index;
  }

  private jumpToMessageClientId(clientId: string, atTop: boolean = false): void {
    if (clientId.length === 0) return;
    this.closeQuestionReading();
    this.messageFocusGeneration++;
    this.questionFocusAtTop = atTop;
    this.messageFocusLoadStarted = false;
    this.readingPosition.target = clientId;
    this.focusMessageTarget();
  }

  /**
   * 历史补答只发一条普通消息，带原题与过期说明；clientId 由 requestId 与答案确定，读回即防重。
   * 同一题仍在等待回答时直接切到实时卡，不另发消息。
   */
  private async submitAskFollowUp(item: RenderMessageItem): Promise<void> {
    if (!this.askFollowUpSendable(item)) return;
    const card = this.askCard(item);
    if (card.requestId.length > 0
      && this.pendingInteractions.some((pending: PendingInteraction) => pending.requestId === card.requestId)) {
      this.selectPendingInteraction(card.requestId);
      this.closeAskFollowUp(item.key);
      return;
    }
    const answers = this.askFollowUpAnswers(item);
    const questions = card.items
      .filter((entry: AskQuestionHistoryItem) => entry.status === 'unanswered' && answers.has(entry.key))
      .map((entry: AskQuestionHistoryItem) => entry.question);
    const text = formatAsyncQuestionSupplement(questions, answers, true);
    const session = this.session();
    if (text.length === 0 || session === undefined) return;
    const lifecycle = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    this.askFollowUpBusyKey = item.key;
    let sent = '';
    try {
      this.cancelArchiveForSend();
      sent = await AppServices.instance.inputQueue.enqueueText(deviceId, session, text, [],
        askUserFollowUpClientId(card.requestId, questions, answers));
    } finally {
      if (this.askFollowUpBusyKey === item.key) this.askFollowUpBusyKey = '';
    }
    if (!this.isCurrentPageLifecycle(lifecycle)) return;
    if (sent.length > 0) this.closeAskFollowUp(item.key);
    else uiToast(this.getUIContext(), this.v12String('ask_followup_failed'));
  }

  @Builder
  messageBlock(item: RenderMessageItem) {
    if (this.shareSelectionActive && this.isShareableMessageItem(item)) {
      Row({ space: 6 }) {
        if (item.kind !== 'user') {
          this.shareSelectionControl(item)
        }
        this.messageBlockContent(item, true)
        if (item.kind === 'user') {
          this.shareSelectionControl(item)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    } else {
      this.messageBlockContent(item, false)
    }
  }

  private shareMessageSelected(item: RenderMessageItem, revision: number): boolean {
    return revision >= 0 && this.shareSelection.isSelected(this.shareMessageId(item));
  }

  @Builder
  shareSelectionControl(item: RenderMessageItem) {
    Checkbox({ name: this.shareMessageId(item) })
      .shape(CheckBoxShape.CIRCLE)
      .select(this.shareMessageSelected(item, this.shareSelectionRevision))
      .selectedColor($r('app.color.accent'))
      .width(22).height(22).margin({ left: 8, right: 8, top: 8 })
      .responseRegion({ x: -11, y: -8, width: 44, height: 44 })
      .accessibilityText(this.v12String('v12_select_message'))
      .enabled(!this.shareSelectionBusy)
      .onChange((selected: boolean) => {
        if (selected !== this.shareSelection.isSelected(this.shareMessageId(item))) this.toggleShareSelection(item);
      })
  }

  private replyQuoteSummary(item: RenderMessageItem): ResourceStr {
    const quote = item.companionReplyQuote;
    if (quote === null) return '';
    if (quote.excerpt) return quote.excerpt;
    return quote.attachmentCount > 1
      ? $r('app.string.companion_reply_quote_attachments', quote.attachmentName, quote.attachmentCount)
      : quote.attachmentName;
  }

  @Builder
  companionReplyQuoteBar(item: RenderMessageItem) {
    Button() {
      Column({ space: 2 }) {
        Text($r('app.string.companion_reply_quote_you')).fontSize(UI_FONT_CAPTION).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary')).maxLines(1)
        Text(this.replyQuoteSummary(item)).fontSize(UI_FONT_CAPTION).fontColor($r('app.color.text_secondary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .border({ width: { left: 2 }, color: $r('app.color.border') })
    }
    .type(ButtonType.Normal).buttonStyle(ButtonStyleMode.TEXTUAL).backgroundColor(Color.Transparent)
    .constraintSize({ maxWidth: '100%', minHeight: 44 }).padding(0)
    .onClick((): void => this.jumpToMessageClientId(item.companionReplyQuote?.clientId ?? ''))
  }

  private showsAutomationOriginLabel(item: RenderMessageItem): boolean {
    return item.kind === 'user' && item.message !== undefined && item.message.automationOrigin
      && !this.presentationSourceBadges(item).some((badge: MessageSourceBadge) =>
        badge.kind === 'plugin' || badge.kind === 'mcpApp' || badge.kind === 'session');
  }

  private isCollapsedAutomationRequest(item: RenderMessageItem): boolean {
    const message = item.message;
    return message !== undefined && this.showsAutomationOriginLabel(item)
      && !message.presentedAsAgent && item.orcaCard === null && message.systemCardType.length === 0
      && (this.editingMessageClientId.length === 0 || this.editingMessageClientId !== message.clientId);
  }

  private messageUsesUserAlignment(item: RenderMessageItem): boolean {
    return item.kind === 'user' && !this.isCollapsedAutomationRequest(item);
  }

  private automationRequestExpandKey(item: RenderMessageItem): string {
    return `automation-${this.deviceId}-${item.key}`;
  }

  private automationRequestIdKey(item: RenderMessageItem): string {
    return `automation-id-${this.deviceId}-${item.key}`;
  }

  private automationRequestExpanded(item: RenderMessageItem): boolean {
    return this.isIn(this.expandedTextBlocks, this.automationRequestExpandKey(item));
  }

  private automationRequestLabel(item: RenderMessageItem): string {
    const name = item.message?.automationScheduleName ?? '';
    return name.length > 0 ? this.v12String('v152_automation_request_named', name)
      : this.v12String('v152_automation_request');
  }

  private automationRequestIdText(item: RenderMessageItem): string {
    const id = item.message?.automationScheduleId ?? '';
    return id.length > 0 ? this.v12String('v152_automation_request_id', id) : '';
  }

  private toggleAutomationRequest(item: RenderMessageItem): void {
    if (this.shareSelectionActive) return;
    this.toggleTextBlock(this.automationRequestExpandKey(item));
  }

  private toggleAutomationRequestId(item: RenderMessageItem): void {
    if (this.shareSelectionActive || this.automationRequestIdText(item).length === 0) return;
    this.toggleTextBlock(this.automationRequestIdKey(item));
  }

  @Builder
  automationRequestCaption(item: RenderMessageItem) {
    Column({ space: 4 }) {
      Row({ space: 4 }) {
        SymbolGlyph($r('sys.symbol.timer'))
          .fontSize(uiFontSize(12))
          .fontColor([$r('app.color.text_tertiary')])
        Text(this.automationRequestLabel(item))
          .fontSize(uiFontSize(12))
          .lineHeight(uiLineHeight(16))
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
        this.disclosureChevron({
          expanded: this.automationRequestExpanded(item),
          tint: $r('app.color.text_tertiary'),
        })
      }
      .constraintSize({ maxWidth: '100%', minHeight: 32 })
      .responseRegion({ x: 0, y: -6, width: '100%', height: 44 })
      .clickEffect(UI_LIST_CLICK_EFFECT)
      .accessibilityGroup(true)
      .accessibilityText(this.automationRequestLabel(item))
      .accessibilityDescription(this.automationRequestIdText(item))
      .gesture(LongPressGesture().onAction((): void => this.toggleAutomationRequestId(item)))
      .onClick((): void => this.toggleAutomationRequest(item))

      if (this.automationRequestExpanded(item)) {
        Column({ space: 4 }) {
          this.messageBodyContent(item)
          if (this.automationRequestIdText(item).length > 0) {
            Text(this.automationRequestIdText(item))
              .fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.text_tertiary'))
              .copyOption(CopyOptions.LocalDevice)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 12 })
        .border({ width: { left: 2 }, color: $r('app.color.border') })
      } else if (this.automationRequestIdText(item).length > 0
        && this.isIn(this.expandedTextBlocks, this.automationRequestIdKey(item))) {
        Text(this.automationRequestIdText(item))
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
          .copyOption(CopyOptions.LocalDevice)
      }
      if (item.images.length > 0 || item.files.length > 0) {
        this.userBubbleAttachments(item.images, item.files, false)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  messageBlockContent(item: RenderMessageItem, reserveSelectionSpace: boolean) {
    Column({ space: 2 }) {
      if (!reserveSelectionSpace && this.presentationSourceBadges(item).length > 0) {
        this.messageSourceLabels(item)
      }
      if (this.isCollapsedAutomationRequest(item)) {
        this.automationRequestCaption(item)
      } else if (this.showsAutomationOriginLabel(item)) {
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.timer'))
            .fontSize(uiFontSize(12))
            .fontColor([$r('app.color.text_tertiary')])
          Text('由自动化发送')
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(16))
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('86%')
        .justifyContent(FlexAlign.End)
        .alignSelf(ItemAlign.End)
      }

      if (!reserveSelectionSpace && item.companionReplyQuote !== null) {
        this.companionReplyQuoteBar(item)
      }
      if (item.kind === 'assistant' && item.message !== undefined && item.message.failedSamplingAttempt) {
        Text($r('app.string.v133_failed_sampling_attempt'))
          .fontSize(uiFontSize(13))
          .lineHeight(uiLineHeight(18))
          .fontColor($r('app.color.text_secondary'))
      }

      if (item.kind !== 'user' && item.images.length > 0) {
        Column({ space: 6 }) {
          ForEach(item.images, (ref: RemoteImageRef) => {
            this.imageThumb(ref, item.images)
          }, (ref: RemoteImageRef) => ref.url)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .alignSelf(ItemAlign.Start)
      }

      if (item.kind !== 'user' && item.files.length > 0) {
        Column({ space: 6 }) {
          ForEach(item.files, (file: RemoteSerializedAttachment) => {
            this.messageFileChip(file)
          }, (file: RemoteSerializedAttachment) => `${item.key}-${file.path}-${file.name}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .alignSelf(ItemAlign.Start)
      }

      if (!this.isCollapsedAutomationRequest(item) && (this.hasVisibleMessageBody(item)
        || (item.kind === 'user' && (item.images.length > 0 || item.files.length > 0)))) {
        Column({ space: 4 }) {
          if (item.kind === 'user' && (item.images.length > 0 || item.files.length > 0)) {
            this.userBubbleAttachments(item.images, item.files, false)
          }
          // 普通 user/assistant 没有身份前缀；系统卡保留必要元信息。
          if (item.kind !== 'user' && item.kind !== 'assistant') {
            Row({ space: 8 }) {
              Text(item.label)
                .fontSize(uiFontSize(11))
                .fontColor(this.labelColor(item.kind))
              Text(this.timeLabel(item.message !== undefined ? item.message.createdAt : ''))
                .fontSize(uiFontSize(11))
                .fontColor($r('app.color.text_tertiary'))
            }
            .width('100%')
          }

          if (this.shouldCollapsePlainUserMessage(item)) {
            this.foldableUserMessageBody(item)
          } else {
            this.messageBodyContent(item)
          }

          if (item.kind === 'assistant'
            && item.message !== undefined
            && item.message.isStreaming) {
            Text($r('app.string.v12_generation_in_progress'))
              .fontSize(uiFontSize(12))
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.chat_text_secondary'))
              .opacity(0.72)
            if (this.generationStatusText().length > 0) {
              Text(this.generationStatusText())
                .fontSize(uiFontSize(12))
                .lineHeight(uiLineHeight(18))
                .fontColor($r('app.color.text_tertiary'))
                .accessibilityText($r('app.string.v12_generation_accessibility',
                  this.generationStatusText()))
            }
          }
        }
        .constraintSize({
          minWidth: this.userMessageNeedsFixedBubbleWidth(item)
            ? this.userMessageBubbleMaxWidth() : 0,
          maxWidth: item.kind === 'user' ? this.userMessageBubbleMaxWidth() : '100%',
        })
        // ArkUI 的 constraintSize 只限制外层测量上限；对需要换行的 user 消息还要
        // 给气泡一个确定宽度，否则 Markdown Text 可能先按自身单行宽度测量。
        .width(item.kind === 'user' && this.userMessageNeedsFixedBubbleWidth(item)
          ? this.userMessageBubbleMaxWidth() : 'auto')
        .alignItems(HorizontalAlign.Start)
        .alignSelf(item.kind === 'user' ? ItemAlign.End : ItemAlign.Start)
        .backgroundColor(item.kind === 'user' ? this.userColors(item)?.background ?? $r('app.color.bg_card') : Color.Transparent)
        .borderRadius(item.kind === 'user' ? UI_RADIUS_CONTAINER : 0)
        .border({
          width: item.kind === 'user' ? 1 : 0,
          color: this.userColors(item)?.border ?? $r('app.color.chat_bubble_border'),
        })
        // 最后一层视觉兜底：即使某个 Markdown 子节点仍返回过大的测量值，也不能越过气泡。
        .clip(item.kind === 'user')
        .padding({
          left: item.kind === 'user' ? 12 : 0,
          right: item.kind === 'user' ? 12 : 0,
          top: this.messageVerticalPadding(item),
          bottom: this.messageVerticalPadding(item),
        })
      }

      if (!reserveSelectionSpace && item.orcaDispatch.length > 0
        && !AppServices.instance.isSharedTaskPeer(this.deviceId)) {
        this.orcaDispatchLine(item.key, this.dispatchTargets(item))
      }

      if (!reserveSelectionSpace && item.kind === 'assistant' && item.body.trim()
        && item.message?.turnCompleted && this.companionMemoryReceipts()) {
        ForEach(resultCards(item.message.agentMeta['botTaskResults']), (card: ResultCard) => {
          CompanionTaskResultCard({
            card: card, device: this.deviceId, parentSession: this.sessionId,
            current: this.resultGuard(),
            renderBody: (): void => this.mdBlocks(this.resultBody(card), true, true),
            openFile: (child: string, path: string): void => {
              this.previewCompanionArtifact(this.presentationScope(), this.deviceId, child, path, card.root);
            },
          })
        }, (card: ResultCard): string => JSON.stringify(card))
      }
      if (!reserveSelectionSpace && item.kind === 'assistant' && item.body.trim()
        && (item.memoryReads.length > 0 || item.memoryWrites.length > 0)) {
        this.messageMemoryReceipts(item)
      }

      // iOS 操作栏顺序：user 为时间→复制→分叉→更多，assistant 为复制→分叉→更多→时间→用量。
      if (!reserveSelectionSpace && this.hasMessageActions(item)
        && (!this.isCollapsedAutomationRequest(item) || this.automationRequestExpanded(item))) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center,
          justifyContent: this.messageUsesUserAlignment(item) ? FlexAlign.End : FlexAlign.Start,
          space: { main: LengthMetrics.vp(2), cross: LengthMetrics.vp(2) } }) {
          if (item.kind === 'user') {
            Text(this.timeLabel(item.message !== undefined ? item.message.createdAt : ''))
              .fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.chat_text_secondary'))
              .margin({ right: 2 })
          }
          this.messageActionButton($r('sys.symbol.rectangle_on_rectangle'), '复制消息', () => this.copyMessage(item))
          if (this.canFork(item)) {
            this.messageActionButton($r('sys.symbol.split'), '从此消息分支', () => this.confirmFork(item))
          }
          // 运行中编辑入口收进「…」菜单（点编辑不中断，发送时才中断）。
          if (!this.sessionStreaming && this.canEditMessage(item)) {
            this.messageActionButton($r('sys.symbol.square_and_pencil'), '编辑消息', () => this.beginMessageEdit(item))
          }
          this.messageActionButton($r('sys.symbol.ellipsis_circle'), '更多消息操作', () => this.showMessageActions(item))
          if (item.kind === 'assistant') {
            Text(this.timeLabel(item.message !== undefined ? item.message.createdAt : ''))
              .fontSize(UI_FONT_CAPTION)
              .fontColor($r('app.color.chat_text_secondary'))
              .margin({ left: 2 })
            if (item.message && turnPrice(item.message.agentMeta, (key: string) => this.taskCopy(key))) {
              Text(turnPrice(item.message.agentMeta, (key: string) => this.taskCopy(key)))
                .fontSize(UI_FONT_CAPTION).fontColor($r('sys.color.font_emphasize'))
                .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN, minWidth: UI_TOUCH_TARGET_MIN })
                .padding({ left: 6, right: 6 }).clickEffect(UI_CLICK_EFFECT)
                .onClick(() => this.showUsageDetails(item.message))
            } else if (this.turnTokensLabel(item).length > 0) {
              Text(this.turnTokensLabel(item))
                .fontSize(UI_FONT_CAPTION)
                .fontColor($r('app.color.chat_text_secondary'))
            }
          }
        }
        .width('100%')
        .constraintSize({ minHeight: UI_TOUCH_TARGET_MIN })
        .alignSelf(this.messageUsesUserAlignment(item) ? ItemAlign.End : ItemAlign.Start)
      }
    }
    .width(reserveSelectionSpace ? 'calc(100% - 38vp)' : '100%')
    .alignItems(this.messageUsesUserAlignment(item) ? HorizontalAlign.End : HorizontalAlign.Start)
    .clickEffect(reserveSelectionSpace ? UI_LIST_CLICK_EFFECT : undefined)
    .onClick(() => {
      if (reserveSelectionSpace) this.toggleShareSelection(item);
    })
  }

  private companionMemoryReceipts(): boolean {
    return this.isTeammateConversation() || this.session()?.source === 'bot';
  }

  private memoryEntryScopeActive(): boolean {
    return this.memoryEntry !== undefined && this.memoryEntryScope !== undefined
      && this.isCurrentPresentationScope(this.memoryEntryScope)
      && RelayRoute.instance.generation === this.memoryEntryRoute
      && !AppServices.instance.isSharedTaskPeer(this.deviceId);
  }

  private syncMemoryEntryOnline(): void {
    const app = AppServices.instance;
    const device = app.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === this.deviceId);
    this.memoryEntryOnline = !this.deviceDisabled && device?.online !== false && app.client.getStatus(this.deviceId) === 'online';
  }

  private openMemoryEntry(receipt: MemoryReceipt): void {
    if (!this.paneActive || this.shareSelectionActive || this.activePaneSheet()
      || this.paneAccountEpoch !== AppServices.instance.auth.sessionEpoch
      || !canOpenMemoryReceipt(receipt, AppServices.instance.isSharedTaskPeer(this.deviceId),
        this.companionMemoryReceipts())) return;
    const session = this.session();
    const entry = new MemoryEntryTarget();
    entry.filename = receipt.filename;
    entry.title = receipt.title;
    entry.scope = receipt.scope;
    entry.workingDir = session?.workingDir ?? '';
    entry.remoteHostId = session?.remoteHostId ?? '';
    this.memoryEntryScope = this.presentationScope();
    this.memoryEntryRoute = RelayRoute.instance.generation;
    this.syncMemoryEntryOnline();
    this.memoryEntry = entry;
  }

  @Builder
  messageMemoryReceipts(item: RenderMessageItem) {
    MemoryReceiptsFooter({
      reads: visibleMemoryReceipts(item.memoryReads, AppServices.instance.isSharedTaskPeer(this.deviceId)),
      writes: visibleMemoryReceipts(item.memoryWrites, AppServices.instance.isSharedTaskPeer(this.deviceId)),
      guest: AppServices.instance.isSharedTaskPeer(this.deviceId), companion: this.companionMemoryReceipts(),
      onOpen: (receipt: MemoryReceipt): void => this.openMemoryEntry(receipt),
    })
  }

  private dispatchTargets(item: RenderMessageItem): OrcaDispatchTarget[] {
    return resolveOrcaDispatchTargets(item.orcaDispatch, this.dispatchWorkers);
  }

  private namedDispatchTargets(key: string, targets: OrcaDispatchTarget[]): OrcaDispatchTarget[] {
    const named = targets.filter((target: OrcaDispatchTarget): boolean => target.title.length > 0);
    return this.expandedDispatchReplies.includes(key) ? named : named.slice(0, ORCA_DISPATCH_NAME_LIMIT);
  }

  private unnamedDispatchText(key: string, targets: OrcaDispatchTarget[]): string {
    const unnamed = targets.filter((target: OrcaDispatchTarget): boolean => !target.title).length;
    const named = targets.length - unnamed;
    if (unnamed === 0 || (named > ORCA_DISPATCH_NAME_LIMIT && !this.expandedDispatchReplies.includes(key))) return '';
    return (named > 0 ? this.v12String('v151_dispatch_and') : '')
      + this.v12String(unnamed === 1 ? 'v151_dispatch_unnamed' : 'v151_dispatch_unnamed_plural', unnamed);
  }

  private toggleDispatchReply(key: string): void {
    this.expandedDispatchReplies = this.expandedDispatchReplies.includes(key)
      ? this.expandedDispatchReplies.filter((value: string): boolean => value !== key)
      : [...this.expandedDispatchReplies, key];
  }

  private openDispatchTarget(target: OrcaDispatchTarget): void {
    if (!this.paneActive || this.shareSelectionActive || AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    if (target.workerId) {
      this.onOpenDispatchWorker(target.workerId);
    } else if (target.sessionId) {
      const link = this.normalizedSessionLink(target.sessionId);
      if (parseSessionDeepLink(link) !== null) {
        this.openUrl(link);
        return;
      }
      const source = new TaskSourceTarget();
      source.deviceId = this.deviceId;
      source.sessionId = target.sessionId;
      this.openTaskSource(source);
    }
  }

  @Builder
  orcaDispatchLine(key: string, targets: OrcaDispatchTarget[]) {
    Text() {
      Span('↳ ' + this.v12String('v151_dispatch_handed_to') + ' ')
      ForEach(this.namedDispatchTargets(key, targets), (target: OrcaDispatchTarget, index: number) => {
        if (index > 0) {
          Span(this.v12String('v151_dispatch_separator'))
        }
        if (target.sessionId) {
          Span(truncateOrcaDispatchName(target.title))
            .fontColor($r('app.color.text_primary'))
            .fontWeight(FontWeight.Medium)
            .accessibilityText(this.v12String('v151_dispatch_open', target.title))
            .onClick(() => this.openDispatchTarget(target))
        } else {
          Span(truncateOrcaDispatchName(target.title))
            .fontColor($r('app.color.text_primary'))
            .fontWeight(FontWeight.Medium)
        }
      }, (target: OrcaDispatchTarget): string => JSON.stringify(target))
      Span(this.unnamedDispatchText(key, targets))
      if (targets.filter((target: OrcaDispatchTarget): boolean => !!target.title).length > ORCA_DISPATCH_NAME_LIMIT) {
        Span(' ' + (this.expandedDispatchReplies.includes(key) ? this.v12String('v151_dispatch_collapse')
          : this.v12String('v151_dispatch_more', targets.length) + ' ›'))
          .fontColor($r('app.color.accent'))
          .onClick(() => this.toggleDispatchReply(key))
      }
    }
    .width('100%')
    .fontSize(UI_FONT_CAPTION)
    .fontColor($r('app.color.text_secondary'))
  }

  private recordUserImageSize(url: string, width: number, height: number): void {
    if (!(width > 0 && height > 0) || this.userImageSizes.has(url)) return;
    const size = new UserImageNaturalSize();
    size.width = width;
    size.height = height;
    const sizes = new Map(this.userImageSizes);
    sizes.set(url, size);
    this.userImageSizes = sizes;
  }

  private userImageTile(ref: RemoteImageRef, count: number): UserImageTileGeometry {
    return resolveUserImageTileGeometry(this.userImageSizes.get(ref.url), userImageTileHeight(count));
  }

  @Builder
  userBubbleAttachments(images: RemoteImageRef[], files: RemoteSerializedAttachment[], pending: boolean) {
    Column({ space: 6 }) {
      if (images.length > 0) {
        Scroll() {
          Row({ space: USER_IMAGE_TILE_GAP }) {
            ForEach(images, (ref: RemoteImageRef) => {
              this.userBubbleImageThumb(ref, images, pending
                ? AppServices.instance.localAttachmentPreviews.read(this.deviceId, ref.url) : '',
                this.userImageTile(ref, images.length))
            }, (ref: RemoteImageRef, index: number) => `${index}:${ref.url}`)
          }
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
        .height(userImageTileHeight(images.length))
        .align(Alignment.Start)
        .onGestureRecognizerJudgeBegin(DrawerGesture.imageStripGesture)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
      }
      if (files.length > 0) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
          ForEach(files, (file: RemoteSerializedAttachment) => {
            this.messageFileChip(file, true)
          }, (file: RemoteSerializedAttachment, index: number) => `${index}:${file.path}:${file.name}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  userBubbleImageThumb(ref: RemoteImageRef, group: RemoteImageRef[], localPreview: string, tile: UserImageTileGeometry) {
    Stack({ alignContent: tile.anchor === 'top' ? Alignment.Top : Alignment.Center }) {
      if ((this.imageSources.get(ref.url) ?? '').length > 0) {
        this.resolvedImageThumb(ref, tile.height, tile)
      } else if (localPreview.length > 0) {
        Image(localPreview)
          .width(tile.contentWidth)
          .height(tile.contentHeight)
          .objectFit(tile.fit === 'cover' && tile.anchor === 'center' ? ImageFit.Cover : ImageFit.Contain)
          .onComplete((event) => {
            if (event !== undefined) this.recordUserImageSize(ref.url, event.width, event.height);
          })
      } else if (this.imageStatus(ref.url) === 'loading') {
        LoadingProgress().width(20).height(20)
      } else {
        SymbolGlyph(this.imageStatus(ref.url) === 'error'
          ? $r('sys.symbol.exclamationmark_circle') : $r('sys.symbol.picture'))
          .fontSize(24).fontColor([$r('app.color.text_tertiary')])
      }
    }
    .width(tile.width).height(tile.height).flexShrink(0)
    .backgroundColor($r('app.color.bg_chip'))
    .borderRadius(UI_RADIUS_CONTAINER)
    .clip(true)
    .animation({ duration: UI_MOTION_FAST, curve: Curve.EaseOut })
    .accessibilityLevel('yes')
    .accessibilityText(this.imageStatus(ref.url) === 'error' ? this.v12String('relay_retry')
      : (localPreview.length > 0 || (this.imageSources.get(ref.url) ?? '').length > 0)
        ? ref.originalName || this.v12String('v133_process_image') : this.v12String('v133_process_image_fetch'))
    .clickEffect(UI_CLICK_EFFECT)
    .onClick(() => {
      if (this.shareSelectionActive) return;
      if ((this.imageSources.get(ref.url) ?? '').length > 0 || localPreview.length > 0) {
        this.openImagePreview(ref, group);
      } else if (this.imageStatus(ref.url) === 'error') {
        this.retryImage(ref.url, ref);
      } else {
        void this.fetchToolProcessImage(ref, group);
      }
    })
  }

  @Builder
  messageFileChip(file: RemoteSerializedAttachment, inUserBubble: boolean = false) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.doc_text'))
          .fontSize(uiFontSize(16))
          .fontColor([$r('app.color.text_secondary')])
      }
      .width(32)
      .height(32)
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
      Column({ space: 1 }) {
        Text(this.attachmentTitle(file))
          .fontSize(uiFontSize(13))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.attachmentMeta(file))
          .fontSize(uiFontSize(11))
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      this.disclosureChevron({ expanded: false, tint: $r('app.color.text_tertiary') })
    }
    .width(230)
    .height(inUserBubble ? 'auto' : 56)
    .constraintSize({ minHeight: inUserBubble ? 56 : 0, maxWidth: inUserBubble ? '100%' : 230 })
    .padding({ left: 8, right: 8 })
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .onClick(() => {
      if (this.shareSelectionActive) return;
      void this.openMessageFile(file);
    })
  }

  /** 粘贴段 chip：文件图标 + display 摘要，点击展开全文（对齐 iOS InlineReferenceChip）。 */
  @Builder
  pastedChip(item: RenderMessageItem, seg: RenderTextSegment) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text('▤')
          .fontSize(uiFontSize(14))
          .fontColor($r('app.color.text_tertiary'))
        Text(seg.display.length > 0 ? seg.display : `已粘贴文本（${seg.text.length} 字）`)
          .fontSize(uiFontSize(13))
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        this.disclosureChevron({
          expanded: this.isIn(this.expandedTextBlocks, `${item.key}-${seg.seq}`),
          tint: $r('app.color.text_tertiary'),
        })
      }
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
      .width('100%')
      .clickEffect(UI_LIST_CLICK_EFFECT)
      .onClick(() => {
        if (this.shareSelectionActive) return;
        this.toggleTextBlock(`${item.key}-${seg.seq}`);
      })

      if (this.isIn(this.expandedTextBlocks, `${item.key}-${seg.seq}`)) {
        this.mdBlocks(seg.mdBlocks, true, this.messageContentUsesFixedWidth(item))
        Text('收起')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.accent'))
          .padding({ top: 4, bottom: 4 })
          .clickEffect(UI_CLICK_EFFECT)
          .onClick(() => {
            if (this.shareSelectionActive) return;
            this.toggleTextBlock(`${item.key}-${seg.seq}`);
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  pastedBlock(item: RenderMessageItem, seg: RenderTextSegment) {
    Column({ space: 4 }) {
      if (this.isIn(this.expandedTextBlocks, `${item.key}-${seg.seq}`)) {
        this.mdBlocks(seg.mdBlocks, true, this.messageContentUsesFixedWidth(item))
        Text('收起')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.accent'))
          .padding({ top: 4, bottom: 4 })
          .clickEffect(UI_CLICK_EFFECT)
          .onClick(() => {
            if (this.shareSelectionActive) return;
            this.toggleTextBlock(`${item.key}-${seg.seq}`);
          })
      } else {
        // 自动化消息使用更紧的 4/3 行策略；手打消息保持 14/10。
        Text(seg.text)
          .fontSize(readingFont(UI_FONT_CHAT_BODY, this.readingSize))
          .lineHeight(readingFont(UI_CHAT_BODY_LINE_HEIGHT, this.readingSize))
          .copyOption(CopyOptions.LocalDevice)
          .maxLines(this.collapsedMessageLines(item))
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .clickEffect(UI_LIST_CLICK_EFFECT)
          .onClick(() => {
            if (this.shareSelectionActive) return;
            this.toggleTextBlock(`${item.key}-${seg.seq}`);
          })
        Text('展开全文')
          .fontSize(uiFontSize(12))
          .fontColor($r('app.color.accent'))
          .padding({ top: 4, bottom: 4 })
          .clickEffect(UI_CLICK_EFFECT)
          .onClick(() => {
            if (this.shareSelectionActive) return;
            this.toggleTextBlock(`${item.key}-${seg.seq}`);
          })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  thinkingBlock(item: RenderThinkingItem) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.wand_and_stars'))
          .fontSize(uiFontSize(14)).fontColor([$r('app.color.text_tertiary')]).width(16)
        Text() {
          this.thinkingTextSpans(tokenizeThinkingText(this.thinkingTitle(item)))
        }
          .fontSize(uiFontSize(14))
          .lineHeight(uiLineHeight(20))
          .fontColor($r('app.color.chat_text_secondary'))
          .fontStyle(FontStyle.Italic).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        this.disclosureChevron({ expanded: this.isIn(this.expandedThinking, item.key), tint: $r('app.color.text_tertiary') })
      }
      .width('100%')
      .constraintSize({ minHeight: 32 })
      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
      .clickEffect(UI_LIST_CLICK_EFFECT)
      .onClick(() => {
        this.toggleThinkingBlock(item.key);
      })

      if (this.isIn(this.expandedThinking, item.key)) {
        if (item.redacted) {
          Text('思考内容已隐藏')
            .fontSize(uiFontSize(12))
            .fontStyle(FontStyle.Italic)
            .fontColor($r('app.color.text_secondary'))
        } else if (item.body.trim().length > 0) {
          // Thinking 正文使用 12/18 斜体小字和 2vp rail，不继承普通消息 17/26 档。
          Text() {
            this.thinkingTextSpans(tokenizeThinkingText(this.thinkingDetailBody(item)))
          }
            .fontSize(uiFontSize(12))
            .lineHeight(uiLineHeight(18))
            .copyOption(CopyOptions.LocalDevice)
            .fontStyle(FontStyle.Italic)
            .fontColor($r('app.color.chat_text_secondary'))
            .width('100%')
            .padding({ left: 12, top: 2, bottom: 2 })
            .border({ width: { left: 2 }, color: { left: $r('app.color.composer_border') } })
            .transition(uiRevealTransition())
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 2, bottom: 2 })
  }

  @Builder
  toolGroupBlock(item: RenderToolGroupItem) {
    Column({ space: 2 }) {
      // work_group 展开后只显示每个真实调用行；tool_group 自己再加“调用 bash”
      // 标题会与行标题叠加，历史数据里尤其容易形成重复的 Bash 行。
      ForEach(item.tools, (t: RenderToolItem) => {
        this.projectedToolRows(t)
      }, (t: RenderToolItem) => `${item.key}-${t.seq}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 4, bottom: 4 })
  }

  private toolKey(t: RenderToolItem): string {
    return t.toolUseId.length > 0 ? t.toolUseId : `${t.toolName}-${t.seq}`;
  }

  private toolActionKey(t: RenderToolItem, action: ToolActionPresentation): string {
    return `${this.toolKey(t)}:action:${action.actionIndex}`;
  }

  private toolHasDetails(t: RenderToolItem, action: ToolActionPresentation): boolean {
    return action.detail.length > 0 || (t.hasResult && t.resultText.length > 0) || t.diff !== null;
  }

  private diffLines(value: string, prefix: string): string {
    const lines = value.replace(/\r\n/g, '\n').split('\n');
    const out: string[] = [];
    const limit = Math.min(lines.length, 80);
    for (let i = 0; i < limit; i++) out.push(`${prefix}${lines[i]}`);
    if (lines.length > limit) out.push(`${prefix}…`);
    return out.join('\n');
  }

  @Builder
  projectedToolRows(t: RenderToolItem) {
    ForEach(projectToolUseActions(t.toolName, t.inputRaw, t.inputText, t.hints, this.v12String('v143_tool_wait')),
      (action: ToolActionPresentation) => {
        this.toolRow(t, action)
      },
      (action: ToolActionPresentation) => this.toolActionKey(t, action))
  }

  /** 对齐 Mobile ToolActionRow：原生过程媒体留在所属工具步骤里（明确交付媒体仍走媒体结果块）。 */
  @Builder
  toolProcessMedia(t: RenderToolItem) {
    Column({ space: 6 }) {
      if (this.processMediaImages(t).length > 0) {
        List({ space: 8 }) {
          ForEach(this.processMediaImages(t), (ref: RemoteImageRef) => {
            ListItem() {
              this.toolProcessImage(ref, this.processMediaImages(t))
            }
          }, (ref: RemoteImageRef) => `${t.toolUseId}-process-${ref.url}`)
        }
        .onGestureRecognizerJudgeBegin(DrawerGesture.imageStripGesture)
        .listDirection(Axis.Horizontal)
        .height(176)
        .width('100%')
      }
      ForEach(this.processMediaVideos(t), (payload: RenderMediaPayload) => {
        this.toolMediaFile(payload)
      }, (payload: RenderMediaPayload) => `${t.toolUseId}-process-${payload.url}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 30, right: 8, top: 2, bottom: 4 })
  }

  @Builder
  toolProcessImage(ref: RemoteImageRef, group: RemoteImageRef[]) {
    if ((this.imageSources.get(ref.url) ?? '').length > 0 || this.imageStatus(ref.url) === 'error') {
      this.toolMediaImage(ref, group)
    } else {
      Column({ space: 8 }) {
        if (this.imageStatus(ref.url) === 'loading') {
          LoadingProgress().width(20).height(20)
        } else {
          SymbolGlyph($r('sys.symbol.picture')).fontSize(24)
            .fontColor([$r('app.color.text_tertiary')])
        }
        Text($r('app.string.v133_process_image'))
          .fontSize(uiFontSize(14)).fontColor($r('app.color.text_secondary'))
        Text($r('app.string.v133_process_image_fetch'))
          .fontSize(uiFontSize(12)).fontColor($r('app.color.text_tertiary'))
          .textAlign(TextAlign.Center)
      }
      .width(220).height(165).padding(12)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.bg_chip')).borderRadius(UI_RADIUS_CONTROL)
      .accessibilityLevel('yes')
      .accessibilityText($r('app.string.v133_process_image_fetch'))
      .clickEffect(UI_CLICK_EFFECT)
      .onClick(() => void this.fetchToolProcessImage(ref, group))
    }
  }

  private async fetchToolProcessImage(ref: RemoteImageRef, group: RemoteImageRef[]): Promise<void> {
    const generation = this.pageLifecycleGeneration;
    this.ensureImageSource(ref.url, ref);
    const pending = this.imageResolutions.get(ref.url);
    if (pending === undefined) return;
    try {
      const source = await pending;
      if (!this.isCurrentPageLifecycle(generation) || source.length === 0) return;
      this.openImagePreview(ref, group);
    } catch (_error) {
      // Existing media state owns the failure and exposes a manual retry on the card.
    }
  }

  private processMediaImages(t: RenderToolItem): RemoteImageRef[] {
    const out: RemoteImageRef[] = [];
    t.processMedia.forEach((media: ProcessMediaRef) => {
      if (media.kind !== 'image') return;
      let ref = this.processImageRefs.get(media.url);
      if (ref === undefined) {
        ref = new RemoteImageRef();
        ref.url = media.url;
        if (this.processImageRefs.size >= 256) this.processImageRefs.clear();
        this.processImageRefs.set(media.url, ref);
      }
      out.push(ref);
    });
    return out;
  }

  private processMediaVideos(t: RenderToolItem): RenderMediaPayload[] {
    const out: RenderMediaPayload[] = [];
    t.processMedia.forEach((media: ProcessMediaRef) => {
      if (media.kind !== 'video') return;
      const payload = new RenderMediaPayload();
      payload.kind = 'video';
      payload.url = media.url;
      payload.previewable = false;
      out.push(payload);
    });
    return out;
  }

  @Builder
  imageDeliveryRetry(t: RenderToolItem) {
    Column({ space: 6 }) {
      Text(this.imageDeliveryRetryState.get(t.failedImageDeliveryId) === 'failed'
        ? $r('app.string.v133_image_delivery_retry_failed') : $r('app.string.v133_image_delivery_failed'))
        .fontSize(uiFontSize(12))
        .lineHeight(uiLineHeight(18))
        .fontColor($r('app.color.chat_text_secondary'))
      Button(this.imageDeliveryRetryState.get(t.failedImageDeliveryId) === 'pending'
        ? $r('app.string.v133_image_delivery_retrying') : $r('app.string.v133_image_delivery_retry'))
        .height(32)
        .fontSize(uiFontSize(13))
        .fontColor($r('app.color.text_primary'))
        .backgroundColor($r('app.color.bg_chip'))
        .borderRadius(UI_RADIUS_PILL)
        .enabled(this.imageDeliveryRetryState.get(t.failedImageDeliveryId) !== 'pending')
        .onClick(() => void this.retryImageDelivery(t.failedImageDeliveryId))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 只重传 Host 已存的图片，不重新提问；成功后 Host 原地替换该结果行。 */
  private async retryImageDelivery(imageId: string): Promise<void> {
    if (imageId.length === 0 || this.imageDeliveryRetryState.get(imageId) === 'pending') return;
    const sessionId = this.sessionId;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    this.setImageDeliveryRetryState(imageId, 'pending');
    try {
      await this.invokeContextRpc('maker:images:retry', [sessionId, imageId]);
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.setImageDeliveryRetryState(imageId, '');
    } catch (_error) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) this.setImageDeliveryRetryState(imageId, 'failed');
    }
  }

  private setImageDeliveryRetryState(imageId: string, state: string): void {
    const next = new Map(this.imageDeliveryRetryState);
    if (state.length > 0) next.set(imageId, state);
    else next.delete(imageId);
    this.imageDeliveryRetryState = next;
  }

  @Builder
  toolRow(t: RenderToolItem, action: ToolActionPresentation, current: boolean = false) {
    Column({ space: 2 }) {
      Row({ space: 6 }) {
        if (t.hasError) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(uiFontSize(15))
            .fontColor([readingStatusColor('error', this.friendlyStatus, $r('app.color.danger'))])
            .width(16)
        } else if (t.hasResult) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(uiFontSize(14))
            .fontColor([readingStatusColor('positive', this.friendlyStatus,
              current ? $r('app.color.chat_status_accent') : $r('app.color.text_tertiary'))])
            .width(16)
        } else {
          LoadingProgress()
            .width(14)
            .height(14)
            .color(readingStatusColor('attention', this.friendlyStatus,
              current ? $r('app.color.chat_status_accent') : $r('app.color.text_tertiary')))
            .margin({ left: 1, right: 1 })
        }
        Text(action.label)
          .fontSize(uiFontSize(14))
          .lineHeight(uiLineHeight(20))
          .fontWeight(current ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(current ? $r('app.color.text_primary') : $r('app.color.chat_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.toolHasDetails(t, action)) {
          this.disclosureChevron({
            expanded: this.isIn(this.expandedTools, this.toolActionKey(t, action)),
            tint: $r('app.color.text_tertiary'),
          })
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 28 })
      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
      .clickEffect(this.toolHasDetails(t, action) ? UI_LIST_CLICK_EFFECT : undefined)
      .onClick(() => {
        if (this.toolHasDetails(t, action)) {
          this.toggleToolDetails(this.toolActionKey(t, action));
        }
      })

      if (action.actionIndex === 0 && t.processMedia.length > 0) {
        this.toolProcessMedia(t)
      }

      if (this.toolHasDetails(t, action)
        && this.isIn(this.expandedTools, this.toolActionKey(t, action))) {
        Column({ space: 4 }) {
          if (action.detail.length > 0) {
            Text(action.detail)
              .fontSize(uiFontSize(12))
              .fontFamily('monospace')
              .copyOption(CopyOptions.LocalDevice)
              .fontColor($r('app.color.chat_text_secondary'))
              .lineHeight(uiLineHeight(18))
              .width('100%')
          }
          if (t.failedImageDeliveryId.length > 0) {
            this.imageDeliveryRetry(t)
          } else if (t.hasResult && t.resultText.length > 0) {
            Text(t.resultText)
              .fontSize(uiFontSize(12))
              .fontFamily('monospace')
              .copyOption(CopyOptions.LocalDevice)
              .fontColor($r('app.color.chat_text_secondary'))
              .lineHeight(uiLineHeight(18))
              .width('100%')
          }
          if (t.diff !== null) {
            this.diffCard(t.diff as RenderDiffPayload)
          }
        }
        .width('100%')
        .padding(8)
        .margin({ left: 8, right: 8, bottom: 4 })
        .backgroundColor($r('app.color.bg_code'))
        .border({ width: 1, color: $r('app.color.composer_border') })
        .borderRadius(UI_RADIUS_CONTAINER)
        .transition(uiRevealTransition())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  diffCard(diff: RenderDiffPayload) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.doc_text'))
          .fontSize(uiFontSize(14))
          .fontColor([$r('app.color.text_secondary')])
        Text(diff.filePath)
          .fontSize(uiFontSize(12))
          .fontFamily('monospace')
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(`+${diff.insertions}`)
          .fontSize(uiFontSize(11))
          .fontColor($r('app.color.success'))
        Text(`−${diff.deletions}`)
          .fontSize(uiFontSize(11))
          .fontColor($r('app.color.danger'))
      }
      .width('100%')
      ForEach(diff.segments, (segment: RenderDiffSegment) => {
        if (segment.label.length > 0) {
          Text(segment.label)
            .fontSize(uiFontSize(11))
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
        }
        if (segment.oldString.length > 0) {
          Text(this.diffLines(segment.oldString, '− '))
            .fontSize(uiFontSize(11))
            .fontFamily('monospace')
            .copyOption(CopyOptions.LocalDevice)
            .fontColor($r('app.color.danger'))
            .lineHeight(uiLineHeight(17))
            .maxLines(12)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding(6)
            .backgroundColor($r('app.color.bg_chip'))
            .borderRadius(UI_RADIUS_CONTROL)
        }
        if (segment.newString.length > 0) {
          Text(this.diffLines(segment.newString, '+ '))
            .fontSize(uiFontSize(11))
            .fontFamily('monospace')
            .copyOption(CopyOptions.LocalDevice)
            .fontColor($r('app.color.success'))
            .lineHeight(uiLineHeight(17))
            .maxLines(12)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding(6)
            .backgroundColor($r('app.color.bg_chip'))
            .borderRadius(UI_RADIUS_CONTROL)
        }
      }, (segment: RenderDiffSegment) => segment.key)
    }
    .width('100%')
    .padding(8)
    .backgroundColor($r('app.color.bg_page'))
    .border({ width: 1, color: $r('app.color.border') })
    .borderRadius(UI_RADIUS_CONTAINER)
  }

  @Builder
  todoBlock(item: RenderTodoCardItem) {
    Column() {
      Row({ space: 8 }) {
        this.disclosureChevron({ expanded: this.todoCardExpanded(item.key), tint: $r('app.color.text_tertiary') })
        SymbolGlyph($r('sys.symbol.list_bullet'))
          .fontSize(uiFontSize(16))
          .fontColor([$r('app.color.text_secondary')])
          .width(18)
        Text(this.todoTitle(item))
          .fontSize(uiFontSize(14))
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .width('100%')
      .constraintSize({ minHeight: this.todoCardCompact(item) ? 42 : 46 })
      .padding({ left: 10, right: 10 })
      .clickEffect(UI_LIST_CLICK_EFFECT)
      .onClick(() => this.toggleTodoCard(item.key))

      if (this.todoCardExpanded(item.key)) {
        Column() {
          ForEach(item.todos, (t: RenderTodoItem) => {
            Row({ space: 10 }) {
              this.todoStatusIcon(t.status, item.isStreaming)
              Text(t.content)
                .fontSize(uiFontSize(14))
                .lineHeight(uiLineHeight(20))
                .fontColor(t.status === 'pending'
                  ? $r('app.color.text_tertiary') : $r('app.color.text_primary'))
                .opacity(t.status === 'completed' ? 0.72 : 1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .constraintSize({ minHeight: this.todoCardCompact(item) ? 38 : 42 })
            .padding({ left: 12, right: 12, top: 4, bottom: 4 })
            .alignItems(VerticalAlign.Center)
          }, (t: RenderTodoItem) => `${item.key}-${t.seq}`)
        }
        .width('100%')
        .padding({ bottom: 6 })
        .border({ width: { top: 1 }, color: { top: $r('app.color.border') } })
        .transition(uiRevealTransition())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(UI_RADIUS_CONTAINER)
    .border({ width: 1, color: $r('app.color.border') })
    .margin({ top: 4, bottom: 4 })
  }

  private todoCardCompact(item: RenderTodoCardItem): boolean {
    return (this.messageAreaWidth > 0 && this.messageAreaWidth <= 360)
      || item.todos.length > 3;
  }

  @Builder
  todoStatusIcon(status: string, streaming: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      if (status === 'completed') {
        Circle()
          .width(TODO_STATUS_ICON_SIZE)
          .height(TODO_STATUS_ICON_SIZE)
          .fill($r('app.color.text_primary'))
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(uiFontSize(TODO_STATUS_CHECKMARK_SIZE))
          .fontColor([$r('app.color.bg_card')])
      } else if (status === 'in_progress' && streaming) {
        PlanStepLight()
      } else if (status === 'in_progress') {
        Circle()
          .width(TODO_STATUS_ICON_SIZE)
          .height(TODO_STATUS_ICON_SIZE)
          .fill(Color.Transparent)
          .stroke($r('app.color.text_secondary'))
          .strokeWidth(TODO_STATUS_STROKE_WIDTH)
        Circle()
          .width(TODO_STATUS_ACTIVE_DOT_SIZE)
          .height(TODO_STATUS_ACTIVE_DOT_SIZE)
          .fill($r('app.color.text_secondary'))
      } else {
        Circle()
          .width(TODO_STATUS_ICON_SIZE)
          .height(TODO_STATUS_ICON_SIZE)
          .fill(Color.Transparent)
          .stroke($r('app.color.text_tertiary'))
          .strokeWidth(TODO_STATUS_STROKE_WIDTH)
      }
    }
    .width(20)
    .height(20)
  }

  // ─── Markdown 渲染 ──────────────────────────────────────────────────────────

  private markdownImageWidth(token: InlineToken): number {
    return Math.min(token.width > 0 ? token.width : 220, 260);
  }

  private markdownImageHeight(token: InlineToken): number {
    const width = this.markdownImageWidth(token);
    if (token.width > 0 && token.height > 0) {
      return Math.min(260, Math.max(1, Math.round(width * token.height / token.width)));
    }
    return token.height > 0 ? Math.min(token.height, 260) : Math.round(width * 0.75);
  }

  private openMarkdownGallery(token: InlineToken, richImages: string[] = []): void {
    this.openGalleryUrls(token.url, richImages.includes(token.url) ? richImages : this.markdownGalleries.get(token.seq) ?? [token.url]);
  }

  @Builder
  mdInlineImage(token: InlineToken, gallery: () => string[]) {
    if ((this.imageSources.get(token.url) ?? '').length > 0) {
      Image(this.imageSources.get(token.url) ?? '')
        .width(this.markdownImageWidth(token))
        .height(this.markdownImageHeight(token))
        .objectFit(ImageFit.Contain)
        .borderRadius(UI_RADIUS_CONTROL)
        .clickEffect(UI_CLICK_EFFECT)
        .onClick(() => {
          if (this.shareSelectionActive) return;
          this.openMarkdownGallery(token, gallery());
        })
        .onError(() => this.handleNativeImageError(token.url, this.markdownImageRef(token)))
    } else if (this.imageStatus(token.url) === 'error') {
      this.mediaErrorFrame(this.markdownImageWidth(token), this.markdownImageHeight(token),
        () => this.retryImage(token.url, this.markdownImageRef(token)))
    } else {
      Row({ space: 6 }) {
        LoadingProgress()
          .width(14)
          .height(14)
        Text(token.value.length > 0 ? token.value : '图片')
          .fontSize(UI_FONT_CAPTION)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width(this.markdownImageWidth(token))
      .height(32)
      .padding({ left: 8, right: 8 })
      .backgroundColor($r('app.color.bg_chip'))
      .borderRadius(UI_RADIUS_CONTROL)
    }
  }

  @Builder
  renderMessageContent(blocks: MdBlock[], selectable: boolean, constrainToParent: boolean, parts: RenderRichPart[],
    messageKey: string, stateKey: string, sendEnabled: boolean) {
    MessageContent({
      blocks: blocks, parts: parts, selectable: selectable, constrainToParent: constrainToParent,
      messageKey: messageKey, stateKey: stateKey, sendEnabled: sendEnabled, sendRevision: this.paneActivationRevision,
      parseRichMarkdown: (text: string, key: string): MdBlock[] => this.richAnswerMarkdownBlocks(text, key),
      onSend: (text: string, clientId: string): Promise<boolean> => this.sendRichMessage(text, clientId),
      readingSize: this.readingSize, menuId: this.workdirChipMenu,
      initialTableWidth: this.messageAreaWidth > 0 ?
        Math.max(280, this.messageAreaWidth - (this.messageAreaWidth <= 360 ? 48 : 64)) : 0,
      inlineImage: (token: InlineToken, gallery: () => string[]): void => this.mdInlineImage(token, gallery),
      onDiagram: (source: string): void => { this.mermaidViewerSource = source; },
      onCopy: (text: string, notice: string): void => this.copyPlainText(text, notice),
      prepareTokens: (tokens: InlineToken[]): InlineToken[] => this.sentInlineTokens(tokens),
      isSessionLink: (url: string): boolean => parseSessionDeepLink(url) !== null,
      sessionLabel: (token: InlineToken): string => this.sentInlineLinkLabel(token),
      isLocalLink: (url: string): boolean => this.isLocalReference(url),
      isBrowseableLink: (url: string): boolean => this.fileBrowserRelative(url) !== null,
      fileActions: (url: string): void => this.workdirChipActions(url),
      openFile: (token: InlineToken): void => { void this.openResultLink(token); },
      openLink: (url: string): void => this.openUrl(url),
      onMenu: (id: number): void => { this.workdirChipMenu = id; },
    })
  }

  @Builder
  richAnswerBody(item: RenderMessageItem) {
    this.renderMessageContent([], true, true, item.richParts, item.key, this.richAnswerStateKey(item),
      this.canSendRichMessage() && item.message?.isStreaming !== true)
  }

  @Builder
  mdBlocks(blocks: MdBlock[], selectable: boolean = true, constrainToParent: boolean = false) {
    this.renderMessageContent(blocks, selectable, constrainToParent, [], '', '', false)
  }

  /** 组件内的 Markdown / 代码 / 公式 / 图片节点复用正文 Markdown 渲染与图片链路。 */
  @Builder
  richAnswerMarkdown(text: string, key: string) {
    Column() {
      this.mdBlocks(this.richAnswerMarkdownBlocks(text, key), true, true)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 对齐 Mobile：视图值按账号 / 设备 / 任务 / 消息 / 片段隔离，仅保存在本机。 */
  private richAnswerStateKey(item: RenderMessageItem, partKey?: number): string {
    const message = item.message;
    const messageKey = message !== undefined && message.clientId.length > 0 ? message.clientId : item.key;
    return `${AppServices.instance.auth.cacheAccountId}:${this.deviceId}:${this.sessionId}:${messageKey}` + (partKey === undefined ? '' : ':' + partKey);
  }

  private richAnswerMarkdownBlocks(text: string, key: string): MdBlock[] {
    const cached = this.richMarkdownCache.get(key);
    if (cached !== undefined && cached.text === text) return cached.blocks;
    const entry = new RichMarkdownCacheEntry();
    entry.text = text;
    entry.blocks = parseMarkdown(text);
    if (this.richMarkdownCache.size >= 512) this.richMarkdownCache.clear();
    this.richMarkdownCache.set(key, entry);
    const blocks = entry.blocks;
    // 构建期间不改状态：图片预取放到下一轮事件循环。
    setTimeout(() => {
      for (let i = 0; i < blocks.length; i++) {
        this.ensureInlineImageSources(blocks[i].inlineTokens);
        for (let k = 0; k < blocks[i].itemTokens.length; k++) this.ensureInlineImageSources(blocks[i].itemTokens[k]);
      }
    }, 0);
    return blocks;
  }

  @Builder
  thinkingTextSpans(tokens: ThinkingTextToken[]) {
    ForEach(tokens, (token: ThinkingTextToken) => {
      if (token.kind === 'strong') {
        Span(token.value)
          .fontWeight(FontWeight.Medium)
      } else if (token.kind === 'code') {
        Span(token.value)
          .fontFamily('monospace')
          .fontStyle(FontStyle.Normal)
      } else {
        Span(token.value)
      }
    }, (token: ThinkingTextToken) => `${token.seq}`)
  }

  // ─── 样式/工具 ──────────────────────────────────────────────────────────────

  private linkSourceDevice(): string {
    return AppServices.instance.isSharedTaskPeer(this.deviceId) ? this.deviceId : this.session()?.canonicalDeviceId || this.deviceId;
  }

  private normalizedSessionLink(url: string): string {
    return url.replace(/^xdt-maker:\/\//i, 'cindy://');
  }

  private sentInlineViewToken(source: InlineToken, kind: string, value: string, url: string = ''): InlineToken {
    const token = new InlineToken();
    token.seq = this.sentInlineTokenSeq--;
    token.kind = kind;
    token.value = value;
    token.url = url;
    token.width = source.width;
    token.height = source.height;
    return token;
  }

  private appendSentInlineTokens(source: InlineToken, output: InlineToken[], depth: number = 0): void {
    if (source.kind !== 'text' && source.kind !== 'strong'
      && source.kind !== 'emphasis' && source.kind !== 'strikethrough') {
      output.push(source);
      return;
    }
    if (!/(?:cindy|xdt-maker):\/\/session\//i.test(source.value)) {
      output.push(source);
      return;
    }
    if (source.kind !== 'text' && depth < 4) {
      const nested = tokenizeInline(source.value);
      if (nested.some((token: InlineToken) => token.kind === 'link'
        && parseSessionDeepLink(this.normalizedSessionLink(token.url)) !== null)) {
        for (const token of nested) {
          const view = token.kind === 'text'
            ? this.sentInlineViewToken(token, source.kind, token.value) : token;
          this.appendSentInlineTokens(view, output, depth + 1);
        }
        return;
      }
    }
    const pattern = /(?:cindy|xdt-maker):\/\/session\/[A-Za-z0-9%~_-]+(?:\?[A-Za-z0-9%&=~._-]*)?/gi;
    let cursor = 0;
    let match: RegExpExecArray | null = pattern.exec(source.value);
    while (match !== null) {
      const url = match[0].replace(/[.,;:!?]+$/, '');
      if (parseSessionDeepLink(this.normalizedSessionLink(url)) !== null) {
        if (match.index > cursor) output.push(this.sentInlineViewToken(source, source.kind, source.value.slice(cursor, match.index)));
        output.push(this.sentInlineViewToken(source, 'link', url, url));
        cursor = match.index + url.length;
        pattern.lastIndex = cursor;
      }
      match = pattern.exec(source.value);
    }
    if (cursor === 0) output.push(source);
    else if (cursor < source.value.length) output.push(this.sentInlineViewToken(source, source.kind, source.value.slice(cursor)));
  }

  private sentInlineTokens(tokens: InlineToken[]): InlineToken[] {
    const cached = this.sentInlineTokenCache.get(tokens);
    if (cached !== undefined) return cached;
    const output: InlineToken[] = [];
    for (const token of tokens) this.appendSentInlineTokens(token, output);
    if (this.sentInlineTokenCache.size >= 256) this.sentInlineTokenCache.clear();
    this.sentInlineTokenCache.set(tokens, output);
    return output;
  }

  private sentInlineLinkLabel(token: InlineToken): string {
    const target = parseSessionDeepLink(this.normalizedSessionLink(token.url));
    if (target === null) return token.value;
    if (target.messageClientId.length === 0) {
      if (token.value.trim().length > 0 && token.value.trim() !== token.url) return token.value;
      return AppServices.instance.tasks.findSessionById(target.sessionId, this.deviceId)?.title
        || this.v12String('v132_session_chip_fallback');
    }
    const message = AppServices.instance.messages.getMessages(target.sessionId, this.deviceId)
      .find((row: RemoteMessage) => row.clientId === target.messageClientId || row.id === target.messageClientId);
    if (message === undefined || (message.role !== 'user' && message.role !== 'assistant')
      || message.isSyntheticTrigger || message.systemCardType.length > 0) return this.v12String('v132_message_chip_fallback');
    const cached = this.sentMessageChipCache.get(message);
    if (cached !== undefined && !message.isStreaming) return cached;
    const projected = buildRenderItems([message]).find((item: RenderItem) => item.type === 'message'
      && ((item as RenderMessageItem).kind === 'user' || (item as RenderMessageItem).kind === 'assistant'));
    let text = projected === undefined ? '' : (projected as RenderMessageItem).body;
    if (readBool(recordOrEmpty(message.content), 'quotesEncoded', false)) {
      text = text.split(/\r?\n/).filter((line: string) => line.trimStart() !== '> <!-- cindy-composer-quote -->').join('\n');
    }
    const label = sentSessionMessageChipLabel(text) || this.v12String('v132_message_chip_fallback');
    if (!message.isStreaming) {
      if (this.sentMessageChipCache.size >= 256) this.sentMessageChipCache.clear();
      this.sentMessageChipCache.set(message, label);
    }
    return label;
  }

  private isLocalReference(url: string): boolean {
    const lower = url.toLowerCase();
    return !lower.startsWith('http://')
      && !lower.startsWith('cindy://') && !lower.startsWith('xdt-maker://')
      && !lower.startsWith('https://')
      && !lower.startsWith('mailto:')
      && !lower.startsWith('#');
  }

  private labelColor(kind: string): Resource {
    switch (kind) {
      case 'error':
        return $r('app.color.danger');
      case 'agent_switch':
        return $r('app.color.accent');
      case 'user':
        return $r('app.color.text_secondary');
      default:
        return $r('app.color.text_secondary');
    }
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  /** 与 Mobile messageActions 同口径：一分钟内、分钟、小时，再回退日期时间。 */
  private timeLabel(iso: string): string {
    const timestamp = new Date(iso).getTime();
    if (!Number.isFinite(timestamp)) return '';
    const now = this.messageClockNowMs;
    const diff = Math.max(0, now - timestamp);
    if (diff < 60000) return '刚刚';
    if (diff < 3600000) return `${Math.floor(diff / 60000)} 分钟前`;
    if (diff < 86400000) return `${Math.floor(diff / 3600000)} 小时前`;
    const date = new Date(timestamp);
    const current = new Date(now);
    const prefix = date.getFullYear() === current.getFullYear()
      ? `${this.pad2(date.getMonth() + 1)}-${this.pad2(date.getDate())}`
      : `${date.getFullYear()}-${this.pad2(date.getMonth() + 1)}-${this.pad2(date.getDate())}`;
    return `${prefix} ${this.pad2(date.getHours())}:${this.pad2(date.getMinutes())}`;
  }

  private turnTokensLabel(item: RenderMessageItem): string {
    if (item.kind !== 'assistant' || item.message === undefined) return '';
    const usage = readObj(item.message.agentMeta, 'turnUsageDetails');
    const total = readNum(usage, 'totalTokens', 0);
    if (total <= 0) return '';
    if (total >= 1000000) {
      const value = total >= 10000000 ? (total / 1000000).toFixed(1) : (total / 1000000).toFixed(2);
      return `${value.endsWith('.0') ? value.slice(0, -2) : value}M tokens`;
    }
    if (total >= 1000) {
      const value = total >= 10000 ? (total / 1000).toFixed(1) : (total / 1000).toFixed(2);
      return `${value.endsWith('.0') ? value.slice(0, -2) : value}K tokens`;
    }
    return `${Math.floor(total)} tokens`;
  }

  private sessionTitle(): string {
    return this.projectedSessionTitle || '任务';
  }

  @State private detailTaskTags: TaskTag[] = [];

  private syncSessionTitle(): void {
    if (this.questionReadingSection !== null && !this.questionReadingIsCurrent(this.questionReadingSection)) {
      this.closeQuestionReading();
    }
    const session = this.session();
    const title = session?.title ?? '';
    const tags = session?.tags ?? [];
    if (JSON.stringify(this.detailTaskTags) !== JSON.stringify(tags)) this.detailTaskTags = tags.slice();
    if (this.projectedSessionTitle !== title) this.projectedSessionTitle = title;
    const source = taskCreationSource(session, this.deviceId, AppServices.instance.isSharedTaskPeer(this.deviceId));
    if (JSON.stringify(this.shownTaskCreationSource) !== JSON.stringify(source)) this.shownTaskCreationSource = source;
  }

  // ─── 消息动作（复制 / Fork / Rewind）───────────────────────────────────────

  @State private forkCapabilityIdentity: string = '';
  @State private forkSupported: boolean = false;
  @State private forkBusyGeneration: number = -1;

  private forkHostIdentity(): string {
    return AppServices.instance.moduleScope + ':' + AppServices.instance.client.connectionIdentity(this.deviceId);
  }

  private async loadForkCapability(): Promise<void> {
    const scope = this.presentationScope();
    this.forkSupported = false;
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) return;
    try {
      await AppServices.instance.openLink(this.deviceId);
      if (!this.isCurrentPresentationScope(scope)) return;
      const identity = this.forkHostIdentity();
      const supported = await AppServices.instance.taskForks.supported((channel: string, args: Object[]) =>
        this.invokeContextRpc(channel, args));
      if (!this.isCurrentPresentationScope(scope)) return;
      if (identity !== this.forkHostIdentity()) return;
      this.forkCapabilityIdentity = identity;
      this.forkSupported = supported;
    } catch (error) {
      // Capability reads do not expose an action until the owning computer confirms support.
    }
  }

  private canFork(item: RenderMessageItem): boolean {
    return this.forkSupported && this.forkCapabilityIdentity === this.forkHostIdentity()
      && this.forkBusyGeneration !== this.pageLifecycleGeneration && taskAllowsFork(this.session(), this.deviceId) && this.hasMessageActions(item)
      && !!item.message?.clientId && !item.message?.isStreaming && (item.kind === 'assistant'
        || (item.kind === 'user' && !this.isFirstUserMessage(item)));
  }

  /** Mobile allows rewinding the entire batch even from its first visible member. */
  private canRewind(item: RenderMessageItem): boolean {
    return item.kind === 'user' && (!this.isFirstUserMessage(item) || queuedBatchHeadClientId(item.message).length > 0);
  }

  /** 判断是否为消息流中的首条 user 消息。 */
  private isFirstUserMessage(item: RenderMessageItem): boolean {
    if (this.questionReadingSection !== null && this.questionReadingHasOlder) return false;
    for (const it of this.currentReadingItems()) {
      if (it.type === 'message') {
        const m = it as RenderMessageItem;
        if (m.kind === 'user') {
          return m.key === item.key;
        }
      }
    }
    return false;
  }

  private copyPlainText(value: string, successMessage: string,
    scope: TaskPresentationScope = this.presentationScope()): void {
    if (value.length === 0 || !this.isCurrentPresentationScope(scope)) return;
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      if (this.isCurrentPresentationScope(scope)) {
        uiToast(this.getUIContext(), successMessage);
      }
    }).catch(() => {
      if (this.isCurrentPresentationScope(scope)) {
        uiToast(this.getUIContext(), '复制失败');
      }
    });
  }

  showProjectActions(initialPath: string = '', initialFile: string = ''): void {
    if (this.isCreationBlockingRemoteOps()) return;
    const workingDir = this.session()?.workingDir ?? '';
    if (!AppServices.instance.canReadWorkdir(this.deviceId, workingDir)) return;
    this.onFolder?.(this.deviceId, workingDir, initialPath, initialFile);
  }

  private replaceMarkedImage(draftId: string, path: string): boolean {
    const index = markedImageIndex(this.imageQueue.images, draftId);
    if (index < 0 || this.imageQueue.isBusy()) return false;
    const localId = this.imageQueue.images[index].localId;
    this.removeIncomingAttachment(localId, true);
    if (this.imageQueue.images.some((row: ComposerImage): boolean => row.localId === localId)) return false;
    return this.imageQueue.enqueueManaged(path, () => discardComposerImage(path), index);
  }

  attachWorkdirAnnotation(bytes: ArrayBuffer, root: string): boolean {
    if (root !== this.session()?.workingDir ||
      !AppServices.instance.canReadWorkdir(this.deviceId, root) ||
      this.imageQueue.remainingSlots() <= 0 || this.imageQueue.isBusy()) return false;
    const context = getContext(this) as common.UIAbilityContext;
    const path = context.cacheDir + '/cindy-annotation-' + util.generateRandomUUID() + '.jpg';
    const release = (): void => { try { fileIo.unlinkSync(path); } catch (_error) {} };
    try {
      const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
      try { fileIo.writeSync(file.fd, bytes); } finally { fileIo.closeSync(file); }
      if (!this.imageQueue.enqueueManaged(path, release)) { release(); return false; }
      this.expandComposerForEditing(true);
      return true;
    } catch (_error) {
      release();
      return false;
    }
  }

  referenceWorkdirItem(path: string, folder: boolean, root: string): void {
    if (root !== this.session()?.workingDir ||
      !AppServices.instance.canReadWorkdir(this.deviceId, root)) return;
    const item = new ComposerPaletteItem();
    item.kind = folder ? 'dir' : 'file';
    item.name = path ? workdirName(path) : './';
    item.relPath = path || './';
    const token = this.paletteMentionRaw(item);
    const draft = composerDocumentProjectedText(this.composerDocument);
    if (!draft.includes(token)) {
      const nodes: ComposerNode[] = [];
      if (draft && !/\s$/.test(draft)) nodes.push(textNode(' '));
      nodes.push(mentionNode(item.kind, item.name, token), textNode(' '));
      this.setComposerDocument(replaceComposerTextRange(this.composerDocument, draft.length, draft.length, nodes));
    }
    this.expandComposerForEditing(true);
  }

  @Builder
  workdirChipActions(raw: string) {
    Menu() {
      MenuItem({ content: '在文件夹中显示' }).onClick((): void => {
        this.workdirChipMenu = -1;
        const relative = this.fileBrowserRelative(raw);
        if (relative !== null) this.showProjectActions(workdirParent(relative));
      })
    }
  }

  private fileBrowserRelative(raw: string): string | null {
    const workdir = this.session()?.workingDir ?? '';
    if (!AppServices.instance.canReadWorkdir(this.deviceId, workdir)) return null;
    return workdirRelative(workdir, this.absoluteRemoteFilePath(raw));
  }

  private refreshWallMotion(): void {
    this.wallMotion = new WallpaperStore(getContext(this)).effective(this.taskWallKey).motion;
  }

  private syncCloudHome(): void {
    const cloud = AppServices.instance.cloudChat.store;
    const bot = this.teammate?.id ?? '';
    const actor = bot && cloud?.me?.capabilities?.['companionHome'] === true
      ? cloud.actors.find((item: ChatActor) => item.kind === 'bot' && item.externalId === bot) : undefined;
    const key = wallpaperKey(bot, this.deviceId, !!actor);
    if (key !== this.taskWallKey) {
      this.taskWallKey = key;
      this.refreshWallMotion();
    }
    this.cloudHomeBot = actor ? bot : '';
    this.isCloudHome = !!actor && actor.homeDeviceId === this.deviceId;
    this.syncCloudStall();
  }

  private syncCloudStall(): void {
    const app = AppServices.instance;
    this.cloudHomeStalled = this.isCloudHome && !app.localNetworkUnavailable && app.client.getStatus() === 'online'
      && (!this.teammateOnline || !app.hasDeviceLink(this.deviceId))
      && app.inputQueue.waitingForCloudHome(this.deviceId, this.sessionId);
  }

  private syncTeammate(): void {
    const services = AppServices.instance;
    const current = this.paneAccountEpoch === services.auth.sessionEpoch;
    this.teammate = current ? services.teammateRoster.findConversation(this.deviceId, this.sessionId) : undefined;
    this.teammateOnline = current && services.client.getStatus(this.deviceId) === 'online'
      && services.tasks.deviceList.some((device: PresenceSnapshot) =>
        device.deviceId === this.deviceId && device.online && device.remoteControlEnabled);
    this.onPartnerScope?.(this.teammate ? homeTeammateKey(this.teammate) : '',
      this.teammateOnline && this.teammate ? this.teammate.id : '');
    this.syncCloudHome();
    this.refreshCall();
    const presenceNames = new Map<string, string>();
    for (const device of services.tasks.deviceList) presenceNames.set(device.deviceId, device.deviceName);
    this.teammateDeviceName = this.teammate === undefined ? ''
      : knownDeviceName(this.deviceId, '', [services.tasks.messageSourceDeviceNames, presenceNames]);
  }

  private teammateLocationText(): string {
    if (this.teammate === undefined) return '';
    const connection = this.teammateOnline ? '' : this.v12String('companion_host_offline');
    const device = this.teammateDeviceName || this.v12String('v134_unnamed_computer');
    return connection.length > 0 ? connection + ' · ' + device : device;
  }

  private isTeammateConversation(): boolean {
    return this.teammate !== undefined;
  }

  private sharedManagementRequest(): HomeModuleRequest {
    const request = new HomeModuleRequest(); request.kind = 'shared';
    if (!AppServices.instance.isSharedTaskPeer(this.deviceId)) { request.deviceId = this.deviceId; request.sessionId = this.sessionId; }
    return request;
  }
  @State private tagShortcuts: TaskTag[] = [];

  private tagsOnline(): boolean {
    const app = AppServices.instance;
    return app.client.getStatus() === 'online' && !app.localNetworkUnavailable && app.tasks.deviceList.some(
      (row: PresenceSnapshot): boolean => row.deviceId === this.deviceId && row.online && row.remoteControlEnabled);
  }

  private loadTagShortcuts(): void {
    const scope = this.presentationScope();
    this.tagShortcuts = tagCatalog(scope.deviceId).tags;
    if (!this.tagsOnline()) return;
    const req: Record<string, Object> = { 'action': 'get', 'sessionIds': [scope.sessionId] };
    const current = (): boolean => this.sessionActionOpen && this.isCurrentPresentationScope(scope);
    void runTags(scope.deviceId, req, current).then(() => {
      if (current()) this.tagShortcuts = tagCatalog(scope.deviceId).tags;
    }).catch(() => {});
  }

  private showSessionActions(): void {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) { this.sharedManagementOpen = true; return; }
    if (this.isCreationBlockingRemoteOps()) return;
    this.sessionRenameDraft = this.sessionTitle();
    this.sessionActionProjectMode = false;
    this.sessionRenameMode = false;
    uiOverlayTrace('session-menu', 'open');
    // isShow 不能包在 animateTo 里（overlay-standard §3.1）：直接赋值。
    this.sessionActionOpen = true;
    if (!this.isTeammateConversation()) this.loadTagShortcuts();
  }

  private sessionAllowsProjectMove(): boolean {
    const session = this.session();
    return session !== null && session !== undefined && session.status === 'active'
      && session.remoteHostId.length === 0 && session.source !== 'review' && session.source !== 'bot'
      && session.orcaRole !== 'worker' && this.deviceId.length > 0 && this.deviceId.length <= 128
      && !this.isCreationBlockingRemoteOps();
  }

  private async openSessionProjectMove(): Promise<void> {
    if (!this.sessionAllowsProjectMove()) return;
    const generation = ++this.projectMoveGeneration;
    this.sessionActionProjectMode = true;
    this.sessionActionProjectLoading = true;
    this.sessionActionProjectSupported = false;
    this.sessionActionProjectError = '';
    this.sessionActionProjects = [];
    this.sessionActionProjectPath = '';
    try {
      const request: Record<string, Object> = {};
      request['action'] = 'caps';
      const raw = await this.invokeContextRpc('maker:task-copy', [request]);
      if (!this.sessionActionProjectMode || generation !== this.projectMoveGeneration) return;
      const emptyCaps: Record<string, Object> = {};
      const caps = raw !== undefined && raw !== null && typeof raw === 'object' && !Array.isArray(raw)
        ? raw as Record<string, Object> : emptyCaps;
      if (caps['supported'] !== true) throw new Error('MIGRATION_UNSUPPORTED');
      this.sessionActionProjectSupported = true;
      const projects = caps['projects'];
      const unique: string[] = [];
      if (Array.isArray(projects)) {
        for (const value of projects as Object[]) {
          if (typeof value === 'string' && value.length > 0 && unique.indexOf(value) < 0) unique.push(value);
        }
      }
      this.sessionActionProjects = unique;
    } catch (_error) {
      if (this.sessionActionProjectMode && generation === this.projectMoveGeneration)
        this.sessionActionProjectError = '这台电脑暂不支持迁移，或项目列表读取失败。';
    } finally {
      if (this.sessionActionProjectMode && generation === this.projectMoveGeneration)
        this.sessionActionProjectLoading = false;
    }
  }

  private async moveSessionProject(workingDir: string | null): Promise<void> {
    if (this.sessionActionBusy || this.sessionActionProjectLoading || !this.sessionActionProjectSupported
      || !this.sessionAllowsProjectMove()) return;
    if (this.sessionStreaming) {
      this.sessionActionProjectError = '任务正在运行，结束后再迁移。';
      return;
    }
    const session = this.session();
    if (!session || (workingDir !== null && session.workspaceKind === 'project'
      && (session.projectDir || session.workingDir) === workingDir)) return;
    this.sessionActionBusy = true;
    this.sessionActionProjectError = '';
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const generation = this.projectMoveGeneration;
    try {
      const request: Record<string, Object> = {};
      request['action'] = 'move-project';
      request['sessionId'] = sessionId;
      (request as Record<string, Object | null>)['workingDir'] = workingDir;
      const raw = await this.invokeContextRpc('maker:task-copy', [request]);
      const emptyResult: Record<string, Object> = {};
      const result = raw !== undefined && raw !== null && typeof raw === 'object' && !Array.isArray(raw)
        ? raw as Record<string, Object> : emptyResult;
      const moved = result['projectMove'];
      const view = moved !== undefined && moved !== null && typeof moved === 'object' && !Array.isArray(moved)
        ? moved as Record<string, Object> : emptyResult;
      if (view['sessionId'] !== sessionId
        || (view['workspaceKind'] !== 'project' && view['workspaceKind'] !== 'dialogue')) {
        throw new Error('MIGRATION_UNSUPPORTED');
      }
      if (generation !== this.projectMoveGeneration) return;
      if (!await AppServices.instance.tasks.loadSessions(deviceId)) throw new Error('session refresh failed');
      this.sessionActionBusy = false;
      this.sessionActionProjectMode = false;
      this.closeSessionActions();
    } catch (_error) {
      // A lost reply may follow a committed host move. Refresh the authoritative list; never replay the write.
      if (generation === this.projectMoveGeneration) {
        await AppServices.instance.tasks.loadSessions(deviceId).catch(() => false);
        if (this.sessionActionProjectMode)
          this.sessionActionProjectError = '迁移结果未确认。已刷新任务列表，请核对后再操作。';
      }
    } finally {
      this.sessionActionBusy = false;
    }
  }

  private closeSessionActions(): void {
    if (this.sessionActionBusy) return;
    this.projectMoveGeneration += 1;
    if (this.accountUsageRefreshTimer >= 0) clearTimeout(this.accountUsageRefreshTimer);
    this.accountUsageRefreshTimer = -1;
    this.sessionActionOpen = false;
    this.sessionActionProjectMode = false;
    this.sessionRenameMode = false;
  }

  private openSessionTree(): void {
    if (this.isCreationBlockingRemoteOps()) return;
    this.sessionActionOpen = false;
    this.sessionTreeOpen = true;
    this.sessionTreeError = '';
    void this.loadSessionTree();
  }

  private closeSessionTree(): void {
    if (this.sessionTreeSwitchingId.length > 0) return;
    this.sessionTreeGeneration += 1;
    this.sessionTreeOpen = false;
  }

  private async loadSessionTree(): Promise<void> {
    if (this.isCreationBlockingRemoteOps() || this.leavingDetailPage) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const sessionId = this.sessionId;
    const generation = ++this.sessionTreeGeneration;
    this.sessionTreeLoading = true;
    this.sessionTreeError = '';
    try {
      const result = await this.invokeContextRpc('maker:get-session-tree', [sessionId]);
      if (generation !== this.sessionTreeGeneration
        || !this.sessionTreeOpen || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      const tree = parsePiSessionTree(result);
      if (tree === null) throw new Error('invalid tree');
      this.sessionTree = tree;
    } catch (e) {
      if (generation === this.sessionTreeGeneration
        && this.isCurrentPageLifecycle(lifecycleGeneration)) {
        this.sessionTreeError = '暂时无法读取任务分支';
      }
    } finally {
      if (generation === this.sessionTreeGeneration
        && this.isCurrentPageLifecycle(lifecycleGeneration)) this.sessionTreeLoading = false;
    }
  }

  private async navigateSessionTree(entryId: string): Promise<void> {
    if (this.sessionStreaming || this.sessionTreeSwitchingId.length > 0
      || this.sessionTree?.leafId === entryId || this.isCreationBlockingRemoteOps()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const generation = ++this.sessionTreeGeneration;
    this.sessionTreeSwitchingId = entryId;
    this.sessionTreeError = '';
    const options: Record<string, Object> = {};
    try {
      const raw = await this.invokeContextRpc(
        'maker:navigate-session-tree', [sessionId, entryId, options]);
      if (generation !== this.sessionTreeGeneration
        || !this.sessionTreeOpen || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      const result = parsePiNavigateResult(raw);
      if (result === null) throw new Error('invalid result');
      if (result.cancelled) return;
      if (result.tree !== null) this.sessionTree = result.tree;
      if (result.draftText.length > 0) this.setComposerDocument(textComposerDocument(result.draftText));
      const replaced = await AppServices.instance.messages.replaceSessionWindow(deviceId, sessionId);
      if (generation !== this.sessionTreeGeneration
        || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (!replaced) throw new Error('history replace failed');
      await Promise.all([
        AppServices.instance.tasks.loadSessions(deviceId),
        AppServices.instance.interactions.refreshPending(deviceId, sessionId),
        AppServices.instance.inputQueue.refresh(deviceId, sessionId),
      ]);
      if (generation !== this.sessionTreeGeneration
        || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.sessionTreeOpen = false;
    } catch (e) {
      if (generation === this.sessionTreeGeneration
        && this.isCurrentPageLifecycle(lifecycleGeneration)) {
        this.sessionTreeError = '切换分支失败，请重试';
      }
    } finally {
      if (generation === this.sessionTreeGeneration
        && this.isCurrentPageLifecycle(lifecycleGeneration)) this.sessionTreeSwitchingId = '';
    }
  }

  private async patchCurrentSession(patch: SessionMetaPatch, leaveDetail: boolean = false): Promise<boolean> {
    if (this.sessionActionBusy || this.isCreationBlockingRemoteOps()) return false;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.sessionActionBusy = true;
    const outcome = await AppServices.instance.tasks.patchSessionOutcome(deviceId, sessionId, patch);
    if (!this.isCurrentPageLifecycle(lifecycleGeneration) || this.deviceId !== deviceId || this.sessionId !== sessionId) return false;
    this.sessionActionBusy = false;
    if (outcome.state !== 'confirmed') {
      const key = outcome.code === 'DEVICE_OFFLINE' ? 'v160_device_offline'
        : outcome.code === 'ARCHIVE_RUNNING' ? 'task_mutation_archive_running'
        : outcome.state === 'unknown' ? (patch.status === 'deleted' ? 'task_mutation_delete_unknown' : 'task_mutation_update_unknown')
          : 'task_mutation_rejected';
      uiToast(this.getUIContext(), this.v12String(key));
      return false;
    }
    this.closeSessionActions();
    if (leaveDetail && !this.isEmbedded()) this.leaveDetailPage();
    return true;
  }

  private saveSessionRename(): void {
    const title = this.sessionRenameDraft.trim();
    if (!this.canSaveSessionRename()) return;
    const patch = new SessionMetaPatch();
    patch.title = title;
    void this.patchCurrentSession(patch);
  }

  private async generateSessionRename(): Promise<void> {
    if (this.sessionActionBusy || this.isCreationBlockingRemoteOps()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    this.sessionActionBusy = true;
    this.sessionTitleGenerating = true;
    const title = await AppServices.instance.tasks.regenerateTitle(deviceId, sessionId);
    if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
    this.sessionActionBusy = false;
    this.sessionTitleGenerating = false;
    if (!this.sessionRenameMode) return;
    if (title.length === 0) {
      uiToast(this.getUIContext(), this.v12String('task_detail_ai_title_failed'));
      return;
    }
    this.sessionRenameDraft = title;
  }

  private toggleSessionPinned(): void {
    const session = this.session();
    if (session === undefined) return;
    const patch = new SessionMetaPatch();
    patch.pinnedAt = session.pinnedAt.length > 0 ? null : new Date().toISOString();
    void this.patchCurrentSession(patch);
  }

  private archiveOrRestoreSession(): void {
    const session = this.session();
    if (session === undefined) return;
    const patch = new SessionMetaPatch();
    patch.status = session.status === 'archived' ? 'active' : 'archived';
    if (patch.status === 'archived') patch.pinnedAt = null;
    void this.patchCurrentSession(patch, patch.status === 'archived');
  }

  private confirmDeleteSession(): void {
    if (this.isCreationBlockingRemoteOps()) return;
    const lifecycleGeneration = this.pageLifecycleGeneration;
    void uiConfirm(this.getUIContext(), uiConfirmCopy('删除任务？',
      '删除后将从任务列表移除。此操作无法在鸿蒙端撤销。', '删除', '取消', true))
      .then((confirmed: boolean): void => {
        if (!confirmed || !this.isCurrentPageLifecycle(lifecycleGeneration)) return;
        const patch = new SessionMetaPatch();
        patch.status = 'deleted';
        void this.patchCurrentSession(patch, true);
      });
  }

  private addMessageToComposer(item: RenderMessageItem): void {
    const body = (item.originalBody ?? item.body).trim();
    if (body.length === 0) return;
    const next = this.input.trim().length === 0 ? body : `${this.input}\n\n${body}`;
    this.setComposerDocument(reconcileComposerProjectedText(this.composerDocument, next));
    this.expandComposerForEditing(true);
    uiToast(this.getUIContext(), '已添加到输入框');
  }

  private sideChatQuote(): string {
    const item = this.messageActionItem();
    const parent = this.session();
    if (!this.onSideList || !parent || parent.status !== 'active' || parent.source === 'side-chat'
      || !canUseSideChats(parent, this.deviceId) || !item || item.kind !== 'assistant' || !item.isTurnFinalAssistant
      || item.message?.isStreaming) return '';
    const text = richAnswerText(item.body);
    return text.trim() ? text : '';
  }

  private messageActionItem(): RenderMessageItem | null {
    return findPresentationMessage(this.currentReadingItems(), this.messageActionItemKey);
  }

  private closeMessageActions(): void {
    uiAnimateFastState(this.getUIContext(), () => {
      this.messageActionItemKey = '';
    });
  }

  private selectMessageAction(action: () => void): void {
    const scope = this.presentationScope();
    this.closeMessageActions();
    // 与 iOS 一致先完成 Sheet 退场，再执行 toast / 二次确认，避免两层弹窗叠在一起。
    setTimeout(() => {
      if (!this.isCurrentPresentationScope(scope)) return;
      action();
    }, UI_MOTION_FAST);
  }

  private copyMessageLink(item: RenderMessageItem): void {
    const clientId = item.message?.clientId ?? '';
    if (clientId.length === 0) {
      uiToast(this.getUIContext(), '无法定位消息');
      return;
    }
    const link = buildMobileSessionMessageDeepLink(this.sessionId, clientId, { deviceId: this.linkSourceDevice() });
    this.copyPlainText(link, '已复制消息链接');
  }

  private canDeleteMessage(item: RenderMessageItem): boolean {
    return (item.kind === 'user' || item.kind === 'assistant') && item.orcaCard === null
      && (item.message?.clientId.length ?? 0) > 0 && this.currentPresentationItem(item) !== null
      && !this.deviceDisabled && !this.isCreationBlockingRemoteOps();
  }

  private confirmDeleteMessage(captured: RenderMessageItem): void {
    const item = this.currentPresentationItem(captured);
    if (item === null) return;
    const clientId = item.message?.clientId ?? '';
    if (!this.canDeleteMessage(item) || this.messageActionBusyId.length > 0) return;
    const scope = this.presentationScope();
    void uiConfirm(this.getUIContext(), uiConfirmCopy(this.v12String('v132_message_delete_title'),
      this.v12String('v132_message_delete_body'), this.v12String('v132_message_delete_one'),
      this.v12String('v131_cancel'), true))
      .then((confirmed: boolean): void => { if (confirmed) void this.deleteMessage(clientId, item.key, scope); });
  }

  private async deleteMessage(
    clientId: string,
    messageKey: string,
    scope: TaskPresentationScope,
  ): Promise<void> {
    if (!this.isCurrentPresentationScope(scope) || this.messageActionBusyId.length > 0) return;
    const target = findPresentationMessage(this.currentReadingItems(), messageKey);
    if (target === null || target.message?.clientId !== clientId || !this.canDeleteMessage(target)) return;
    this.messageActionBusyId = clientId;
    try {
      const deleted = await AppServices.instance.messages.deleteMessage(
        scope.deviceId, scope.sessionId, clientId);
      if (!this.isCurrentPresentationScope(scope)) return;
      if (deleted.length === 0) throw new Error('empty delete result');
      await AppServices.instance.messages.reloadSession(scope.deviceId, scope.sessionId);
      if (!this.isCurrentPresentationScope(scope)) return;
      uiToast(this.getUIContext(), deleted.length > 1
        ? this.v12String('v132_message_delete_success_many', String(deleted.length))
        : this.v12String('v132_message_delete_success'));
    } catch (error) {
      if (this.isCurrentPresentationScope(scope)) {
        const detail = error instanceof Error ? error.message : '';
        const running = (error instanceof DlError && error.code === 'SESSION_RUNNING')
          || detail.startsWith('[SESSION_RUNNING]');
        uiToast(this.getUIContext(), this.v12String(running
          ? 'v132_message_delete_busy' : isRemoteBusyError(error)
            ? 'v132_remote_busy' : 'v132_message_delete_failed'));
      }
    } finally {
      if (this.isCurrentPresentationScope(scope)) this.messageActionBusyId = '';
    }
  }

  private showMessageActions(captured: RenderMessageItem): void {
    const item = this.currentPresentationItem(captured);
    if (item === null) return;
    uiAnimateState(this.getUIContext(), () => {
      this.messageActionItemKey = item.key;
    });
  }

  /** 消息操作：底部表单（系统标题 / 关闭按钮 / 拖动条），不再自绘遮罩和面板。 */
  @Builder
  messageActionSheet() {
    Column() {
          if (this.readableId()) {
            this.messageActionOption(this.readingReply === this.readableId() ? this.taskCopy('v160_task_stop_read') : this.taskCopy('v160_task_read'), $r('sys.symbol.play'), false, () => {
              const id = this.readableId();
              const target = this.callTarget();
              this.selectMessageAction(() => {
                const call = AppServices.instance.voiceCall;
                if (!id || !this.detailMounted || !this.paneActive) return;
                if (this.matchesCall(call.state) && call.state.messageId === id) void call.end();
                else void call.readReply(target, id);
              });
            })
          }
          this.messageActionOption('添加到对话', $r('sys.symbol.ellipsis_message'), false, () => {
            const item = this.messageActionItem();
            if (item !== null) this.selectMessageAction(() => this.addMessageToComposer(item));
          })
          if (this.sideChatQuote()) {
            this.messageActionOption(this.v12String('v163_side_ask'), $r('sys.symbol.ellipsis_message'), false, () => {
              const text = this.sideChatQuote();
              if (text) this.selectMessageAction(() => { void this.createSideChat(text); });
            })
          }
          if (this.messageActionItem() !== null
            && this.isShareableMessageItem(this.messageActionItem() as RenderMessageItem)) {
            this.messageActionOption(this.v12String('v12_select_messages_share'), $r('sys.symbol.checkmark_circle'), false, () => {
              const item = this.messageActionItem();
              if (item !== null) this.selectMessageAction(() => this.enterShareSelection(item));
            })
          }
          this.messageActionOption('复制当前消息链接', $r('sys.symbol.link'), false, () => {
            const item = this.messageActionItem();
            if (item !== null) this.selectMessageAction(() => this.copyMessageLink(item));
          })
          if (this.sessionStreaming && this.messageActionItem() !== null
            && this.canEditMessage(this.messageActionItem() as RenderMessageItem)) {
            this.messageActionOption(this.v12String('v135_edit_action'), $r('sys.symbol.square_and_pencil'), false, () => {
              const item = this.messageActionItem();
              if (item !== null) this.selectMessageAction(() => this.beginMessageEdit(item));
            })
          }
          if (this.messageActionItem() !== null && this.canRewind(this.messageActionItem() as RenderMessageItem)) {
            this.messageActionOption('回到此处', $r('sys.symbol.arrow_clockwise'), false, () => {
              const item = this.messageActionItem();
              if (item !== null) this.selectMessageAction(() => this.confirmRewind(item));
            })
          }
          if (this.messageActionItem() !== null && this.canDeleteMessage(this.messageActionItem() as RenderMessageItem)) {
            Divider()
              .strokeWidth(0.5)
              .color($r('app.color.border'))
              .margin({ left: 16, right: 16 })
            this.messageActionOption(this.v12String('v132_message_delete_one'), $r('sys.symbol.trash'), true, () => {
              const item = this.messageActionItem();
              if (item !== null) this.selectMessageAction(() => this.confirmDeleteMessage(item));
            })
          }
    }
    .width('100%')
    .padding({ bottom: 16 })
  }

  @Builder
  messageActionOption(label: string, symbol: Resource, danger: boolean, action: () => void) {
    Button() {
      Row({ space: 12 }) {
        SymbolGlyph(symbol)
          .fontSize(uiFontSize(20))
          .fontColor([danger ? $r('app.color.danger') : $r('app.color.text_secondary')])
          .width(24)
        Text(label)
          .fontSize(uiFontSize(16))
          .fontColor(danger ? $r('app.color.danger') : $r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
      }
      .width('100%')
    }
    .type(ButtonType.Normal)
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .backgroundColor(Color.Transparent)
    .clickEffect(UI_LIST_CLICK_EFFECT)
    .enabled(this.messageActionBusyId.length === 0)
    .opacity(this.messageActionBusyId.length === 0 ? 1 : 0.42)
    .onClick(action)
  }

  private copyMessage(captured: RenderMessageItem): void {
    const item = this.currentPresentationItem(captured);
    if (item === null) return;
    // 对齐 Mobile：assistant 整条复制走 richAnswerText，复制可读文本而不是组件源码。
    this.copyPlainText(item.kind === 'assistant' ? richAnswerText(item.body) : (item.originalBody ?? item.body), '已复制');
  }

  private async confirmFork(captured: RenderMessageItem): Promise<void> {
    const item = this.currentPresentationItem(captured);
    if (item === null || !this.canFork(item)) return;
    const scope = this.presentationScope();
    this.forkBusyGeneration = scope.lifecycleGeneration;
    try {
      const clientId = await this.resolveClientId(item);
      if (!this.isCurrentPresentationScope(scope) || !clientId) return;
      const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy(this.v12String('v142_fork_title'),
        this.v12String('v142_fork_description'), this.v12String('v142_fork_create'), '取消', false));
      if (confirmed && this.isCurrentPresentationScope(scope)) await this.doFork(clientId, scope);
    } finally {
      if (this.forkBusyGeneration === scope.lifecycleGeneration) this.forkBusyGeneration = -1;
    }
  }

  private confirmRewind(item: RenderMessageItem): void {
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    const sessionId = this.sessionId;
    const draftText = item.originalBody ?? item.body;
    this.resolveClientId(item).then((clientId: string) => {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (clientId.length === 0) {
        uiToast(this.getUIContext(), '无法定位消息');
        return;
      }
      void this.previewRewind(clientId, draftText, lifecycleGeneration, deviceId, sessionId,
        queuedBatchHeadClientId(item.message).length > 0);
    });
  }

  private rewindPreviewMessage(preview: RewindPreview): string {
    const lines: string[] = preview.queuedBatchMessages.length > 0
      ? [this.v12String('v142_rewind_batch_preview')] : ['将回退到这条消息，之后的消息会被移除。'];
    for (let i = 0; i < preview.queuedBatchMessages.length; i++) {
      const row = preview.queuedBatchMessages[i];
      lines.push((i + 1) + '. ' + (row.content || this.v12String('v142_rewind_batch_no_text')));
    }
    if (preview.filesChanged.length > 0) {
      lines.push(`文件影响：${preview.filesChanged.length} 个文件，+${preview.insertions} / -${preview.deletions}`);
      const limit = Math.min(4, preview.filesChanged.length);
      for (let i = 0; i < limit; i++) lines.push(`• ${preview.filesChanged[i]}`);
      if (preview.filesChanged.length > limit) lines.push(`另有 ${preview.filesChanged.length - limit} 个文件`);
    }
    if (!preview.canRewind) {
      lines.push(preview.error.length > 0
        ? `文件无法恢复：${preview.error}。仍可只回退对话。`
        : '文件无法恢复，仍可只回退对话。');
    }
    return lines.join('\n');
  }

  private async previewRewind(
    clientId: string,
    draftText: string,
    lifecycleGeneration: number,
    deviceId: string,
    sessionId: string,
    knownBatch: boolean,
  ): Promise<void> {
    if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
    try {
      const preview = await AppServices.instance.messages.rewindPreview(
        deviceId, sessionId, clientId);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy('回退任务',
        this.rewindPreviewMessage(preview), preview.canRewind ? '回退' : '只回退对话', '取消', true));
      if (confirmed) {
        void this.doRewind(clientId, draftText, lifecycleGeneration, deviceId, sessionId, rewindBatchCommitOptions(preview));
      }
    } catch (e) {
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      if (knownBatch) {
        uiToast(this.getUIContext(), this.v12String('v142_rewind_batch_preview_unavailable'));
        return;
      }
      const confirmed = await uiConfirm(this.getUIContext(), uiConfirmCopy('回退任务',
        '暂时无法读取文件影响。你仍可回退对话，之后的消息会被移除。', '继续回退', '取消', true));
      if (confirmed) void this.doRewind(clientId, draftText, lifecycleGeneration, deviceId, sessionId);
    }
  }

  /** 取消息的 clientId（messages:list 返回完整行，含 clientId）。 */
  private resolveClientId(item: RenderMessageItem): Promise<string> {
    const msg = item.message;
    return Promise.resolve(msg !== undefined ? msg.clientId : '');
  }

  // ─── 历史图片（懒解析 OSS URL / 缩略图 / 全屏预览）─────────────────────────

  /** 遍历当前消息流的图片引用，补齐附件和 Markdown 图片的可加载 URL。 */
  private ensureImageUrls(items: RenderItem[]): void {
    for (const item of items) {
      if (item.type === 'tool_media') {
        const media = item as RenderToolMediaItem;
        for (let j = 0; j < media.images.length; j++) {
          const ref = media.images[j];
          this.ensureImageSource(ref.url, ref);
        }
        this.ensureDeliveredFileThumbnails(media.files.slice(0, 5));
        continue;
      }
      if (item.type === 'work_group' || item.type === 'subagent_group') {
        if (this.isIn(this.expandedWorkGroups, item.key)) {
          this.ensureImageUrls(item.type === 'work_group'
            ? (item as RenderWorkGroupItem).children : (item as RenderSubagentGroupItem).children);
        }
        continue;
      }
      if (item.type !== 'message') continue;
      const message = item as RenderMessageItem;
      const gallery = message.images.map((image: RemoteImageRef) => image.url);
      for (let j = 0; j < message.images.length; j++) {
        const ref = message.images[j];
        this.messageGalleries.set(ref, gallery);
        this.ensureImageSource(ref.url, ref);
      }
      const blocks: MdBlock[] = [];
      if (message.segments.length > 0) {
        for (let j = 0; j < message.segments.length; j++) {
          const segment = message.segments[j];
          for (let k = 0; k < segment.mdBlocks.length; k++) blocks.push(segment.mdBlocks[k]);
        }
      } else {
        for (let j = 0; j < message.mdBlocks.length; j++) blocks.push(message.mdBlocks[j]);
      }
      for (let j = 0; j < blocks.length; j++) {
        const block = blocks[j];
        this.ensureInlineImageSources(block.inlineTokens, gallery);
        for (let k = 0; k < block.itemTokens.length; k++) {
          this.ensureInlineImageSources(block.itemTokens[k], gallery);
        }
        for (let k = 0; k < block.headerTokens.length; k++) {
          this.ensureInlineImageSources(block.headerTokens[k], gallery);
        }
        for (let k = 0; k < block.rowTokens.length; k++) {
          const rowTokens = block.rowTokens[k];
          for (let c = 0; c < rowTokens.length; c++) {
            this.ensureInlineImageSources(rowTokens[c], gallery);
          }
        }
      }
    }
  }

  private ensureInlineImageSources(tokens: InlineToken[], gallery?: string[]): void {
    for (let i = 0; i < tokens.length; i++) {
      const token = tokens[i];
      if (token.kind !== 'image' || token.url.length === 0) continue;
      if (gallery) {
        if (!gallery.includes(token.url)) gallery.push(token.url);
        this.markdownGalleries.set(token.seq, gallery);
      }
      const ref = this.markdownImageRef(token);
      this.ensureImageSource(token.url, ref);
    }
  }

  private ensureDeliveredFileThumbnails(files: DeliveredFile[]): void {
    for (let i = 0; i < files.length; i++) {
      const file = files[i];
      if (attachmentCategoryForName(file.name || file.title) !== 'image') continue;
      const ref = this.deliveredFileImageRef(file);
      this.ensureImageSource(ref.url, ref);
    }
  }

  private deliveredFileImageRef(file: DeliveredFile): RemoteImageRef {
    const ref = new RemoteImageRef();
    ref.url = AppServices.instance.isSharedTaskPeer(this.deviceId)
      ? file.url : this.normalizeMarkdownImageUrl(file.path);
    return ref;
  }

  private deliveredFileThumbnailStates(files: DeliveredFile[]): Map<string, RemoteMediaViewState> {
    const result: Map<string, RemoteMediaViewState> = new Map();
    for (let i = 0; i < files.length; i++) {
      const file = files[i];
      if (attachmentCategoryForName(file.name || file.title) !== 'image') continue;
      const ref = this.deliveredFileImageRef(file);
      const state = new RemoteMediaViewState();
      state.status = this.imageStatus(ref.url);
      state.resolvedUrl = this.imageSources.get(ref.url) ?? '';
      result.set(file.url, state);
    }
    return result;
  }

  private handleDeliveredFileThumbnailError(file: DeliveredFile): void {
    const ref = this.deliveredFileImageRef(file);
    this.handleNativeImageError(ref.url, ref);
  }

  private ensureImageSource(key: string, ref: RemoteImageRef): void {
    if (key.length === 0) return;
    const preview = AppServices.instance.localAttachmentPreviews.read(this.deviceId, ref.url);
    if (preview && !this.localImagePreviews.has(key)) {
      const previews = new Map(this.localImagePreviews); previews.set(key, preview); this.localImagePreviews = previews;
      if (!this.imageSources.has(key)) {
        const sources = new Map(this.imageSources); sources.set(key, preview); this.imageSources = sources;
      }
    }
    const current = this.imageStates.get(key);
    if (current !== undefined && current.sourceKey === ref.url
      && (current.status === 'loading' || current.status === 'ready' || current.status === 'error')) return;
    const intent = beginRemoteMediaResolve(current, ref.url);
    this.setImageState(key, intent.state);
    this.startImageResolve(key, ref, intent);
  }

  private startImageResolve(key: string, ref: RemoteImageRef, intent: RemoteMediaResolveIntent,
    recovering: boolean = false): void {
    this.interruptedImages.delete(key);
    const app = AppServices.instance;
    const connection = app.client.connectionIdentity(this.deviceId);
    const pending = this.resolveImageUrl(ref, intent.forceRefresh, intent.skipCache);
    this.imageResolutions.set(key, pending);
    pending.then((url: string) => {
      // 页面重进、同图手动重试或 sourceKey 变更后，Map 中可能已经挂上了
      // 另一条 Promise；旧回包不能清掉新请求或写入新一代状态。
      if (this.imageResolutions.get(key) !== pending) return;
      const current = this.imageStates.get(key);
      if (current === undefined) {
        this.imageResolutions.delete(key);
        return;
      }
      const nextState = remoteMediaResolveReady(current, intent.generation, url);
      this.setImageState(key, nextState);
      if (nextState.status === 'ready') {
        if (recovering) hilog.info(0, 'CindyMedia', 'link retry ready generation=%{public}d', intent.generation);
        const next = new Map(this.imageSources);
        next.set(key, nextState.resolvedUrl);
        this.imageSources = next;
      }
      this.imageResolutions.delete(key);
    }).catch((error: Error) => {
      if (this.imageResolutions.get(key) !== pending) return;
      this.imageResolutions.delete(key);
      const current = this.imageStates.get(key);
      if (current === undefined) return;
      const failed = remoteMediaResolveFailed(current, intent.generation, error.message);
      this.setImageState(key, failed);
      if (failed === current || app.isSharedTaskPeer(this.deviceId) || !(error instanceof DlError)
        || !['LINK_NOT_OPEN', 'NOT_CONNECTED', 'DEVICE_OFFLINE', 'NETWORK_UNAVAILABLE'].includes(error.code)) return;
      const resume = (): void => {
        if (connection === app.client.connectionIdentity(this.deviceId)) return;
        const retry = beginRemoteMediaResolve(failed, ref.url);
        this.setImageState(key, retry.state);
        hilog.info(0, 'CindyMedia', 'link retry start generation=%{public}d', retry.generation);
        this.startImageResolve(key, ref, retry, true);
      };
      this.interruptedImages.set(key, resume);
      if (app.hasDeviceLink(this.deviceId)) resume();
    });
  }

  private setImageState(key: string, state: RemoteMediaViewState): void {
    const next = new Map(this.imageStates);
    next.set(key, state);
    this.imageStates = next;
  }

  private imageStatus(key: string): string {
    return this.imageStates.get(key)?.status ?? 'idle';
  }

  private handleNativeImageError(key: string, ref: RemoteImageRef): void {
    const current = this.imageStates.get(key);
    if (current === undefined) return;
    const recovery = beginNativeMediaRecovery(current);
    const sources = new Map(this.imageSources);
    const preview = this.localImagePreviews.get(key) ?? '';
    if (preview) sources.set(key, preview); else sources.delete(key);
    this.imageSources = sources;
    if (recovery !== null) {
      this.setImageState(key, recovery.state);
      this.startImageResolve(key, ref, recovery);
      return;
    }
    this.setImageState(key, failNativeMediaLoad(current));
  }

  private retryImage(key: string, ref: RemoteImageRef): void {
    const current = this.imageStates.get(key);
    if (current === undefined) {
      this.ensureImageSource(key, ref);
      return;
    }
    const intent = beginManualMediaRetry(current);
    this.setImageState(key, intent.state);
    this.startImageResolve(key, ref, intent);
  }

  private markdownImageRef(token: InlineToken): RemoteImageRef {
    const ref = new RemoteImageRef();
    ref.url = this.normalizeMarkdownImageUrl(token.url);
    ref.originalName = token.value;
    return ref;
  }

  /**
   * Markdown 图片地址只在被控端媒体链路消费点解析：相对路径绑定当前 session
   * workingDir，SSH 上下文绑定当前 session 的 remoteHostId，绝不把远端绝对路径
   * 当成 Harmony 本机路径。
   */
  private normalizeMarkdownImageUrl(raw: string): string {
    const url = normalizeImageUrlScheme(raw.trim());
    if (url.startsWith('http://') || url.startsWith('https://')
      || /^data:image\//i.test(url) || parseAttachmentOssRef(url) !== null
      || url.startsWith('xdt-image://') || url.startsWith('cindy-media://')) {
      return url;
    }
    // 绝对 Windows / UNC 路径不是 URI scheme；其它显式 scheme（尤其
    // javascript:/vbscript:）不能降级成 workingDir 下的相对文件名。
    if (!isAbsoluteMediaPath(url) && /^[A-Za-z][A-Za-z0-9+.-]*:/.test(url)
      && !url.startsWith('file://') && !url.startsWith('xdt-file://')) {
      return '';
    }
    const session = this.session();
    const workingDir = session !== undefined ? session.workingDir : '';
    const remoteHostId = session !== undefined ? session.remoteHostId : '';
    let path = url;
    if (url.startsWith('xdt-file://')) {
      const query = url.indexOf('?');
      const encodedPath = query >= 0 ? queryValue(url.slice(query + 1), 'path') : '';
      if (encodedPath.length === 0) return '';
      path = encodedPath;
    } else if (url.startsWith('file://')) {
      path = url.slice('file://'.length);
      if (path.startsWith('localhost/')) path = path.slice('localhost'.length);
      try {
        path = decodeURIComponent(path);
      } catch (e) {
        return '';
      }
    }
    // `foo.md:39` / `foo.ts:12:3` 的尾段是编辑器定位，不是文件名。
    path = splitFileReferenceLocation(path).path;
    if (!isAbsoluteMediaPath(path)) {
      if (workingDir.length === 0) return '';
      const relative = path.startsWith('./') ? path.slice(2) : path;
      path = workingDir.endsWith('/') || workingDir.endsWith('\\')
        ? `${workingDir}${relative}`
        : `${workingDir}/${relative}`;
    }
    let normalized = `xdt-file://open?path=${encodeURIComponent(path)}`;
    if (remoteHostId.length > 0) {
      if (workingDir.length === 0) return '';
      normalized += `&sessionId=${encodeURIComponent(this.sessionId)}`
        + `&remoteHostId=${encodeURIComponent(remoteHostId)}`
        + `&workdir=${encodeURIComponent(workingDir)}`;
    }
    return normalized;
  }

  /**
   * 解析图片引用为可加载 URL：
   * - http(s) 直链直接使用；
   * - cindy/xdt OSS 引用走 presign-get；
   * - Desktop 本地媒体引用走 device-link:media:fetch，再兼容 inline 缩略图和 OSS。
   */
  private resolveImageUrl(
    ref: RemoteImageRef,
    forceRefresh: boolean = false,
    skipCache: boolean = false,
  ): Promise<string> {
    const deviceId = this.deviceId;
    const url = normalizeImageUrlScheme(ref.url.trim());
    if (AppServices.instance.isSharedTaskPeer(deviceId)) {
      const guest = AppServices.instance.sharedGuest(deviceId);
      if (!guest) return Promise.reject(new Error('ACCESS_REVOKED'));
      return guest.fetch(url).then((value: Object | undefined): string => readStr(recordOrEmpty(value), 'getUrl'));
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Promise.resolve(url);
    }
    if (/^data:image\//i.test(url)) {
      return Promise.resolve(url);
    }
    const parsed = parseAttachmentOssRef(url);
    if (parsed !== null) {
      if (forceRefresh) this.ossUrlCache.delete(parsed.ossKey);
      return this.resolveOssUrl(parsed.ossKey).catch(() => {
        return '';
      });
    }
    if (!this.isDesktopLocalImageUrl(url)) {
      return Promise.resolve('');
    }

    return AppServices.instance.messages.fetchRemoteMedia(deviceId, url, true, skipCache).then(
      (fetched: RemoteMediaFetchResult) => {
        if (fetched.inlineBase64.length > 0) {
          const mimeType = fetched.mimeType.length > 0
            ? fetched.mimeType
            : (ref.mimeType.length > 0 ? ref.mimeType : 'image/webp');
          if (!isImageMimeType(mimeType)) return '';
          return `data:${mimeType};base64,${fetched.inlineBase64}`;
        }
        if (fetched.ossKey.length === 0) {
          return '';
        }
        if (forceRefresh) this.ossUrlCache.delete(fetched.ossKey);
        return this.resolveOssUrl(fetched.ossKey).catch(() => '');
      },
    );
  }

  /** 解析被控端历史媒体 URL 的最小图片 scheme 集合。 */
  private isDesktopLocalImageUrl(url: string): boolean {
    return /^(?:xdt-image|cindy-media|xdt-file):\/\//i.test(url);
  }

  /** OSS key → 临时可加载地址，并在页面生命周期内复用。 */
  private ossUrlRouteGeneration: number = -1;
  private resolveOssUrl(ossKey: string): Promise<string> {
    const route = RelayRoute.instance;
    const generation = route.generation;
    if (generation !== this.ossUrlRouteGeneration) {
      this.ossUrlCache.clear();
      this.ossUrlRouteGeneration = generation;
    }
    const cached = this.ossUrlCache.get(ossKey);
    if (cached !== undefined) {
      return Promise.resolve(cached);
    }
    return AppServices.instance.auth.getAccessToken().then((token: string | null) => {
      if (token === null || token.length === 0) {
        throw new Error('未登录');
      }
      route.assertGeneration(generation);
      return presignGet(ossKey, token);
    }).then((getUrl: string) => {
      route.assertGeneration(generation);
      // Agent-Net URLs contain decrypted image bytes, so the former cheap URL cache needs a byte budget.
      let size = getUrl.length;
      this.ossUrlCache.forEach((value: string) => { size += value.length; });
      if (size > 16 * 1024 * 1024 || this.ossUrlCache.size >= 24) this.ossUrlCache.clear();
      this.ossUrlCache.set(ossKey, getUrl);
      return getUrl;
    });
  }

  /** 用系统浏览器打开链接（Markdown 链接点击）。 */
  private openUrl(url: string): void {
    if (url.length === 0) {
      return;
    }
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const context = getContext(this) as common.UIAbilityContext;
    context.startAbility({
      action: 'ohos.want.action.viewData',
      uri: url,
    }).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '无法打开链接');
      }
    });
  }

  private openImagePreview(ref: RemoteImageRef, group: RemoteImageRef[]): void {
    this.openGalleryUrls(ref.url, this.messageGalleries.get(ref) ?? group.map((item: RemoteImageRef) => item.url), group);
  }

  private openGalleryUrls(url: string, urls: string[], group: RemoteImageRef[] = []): void {
    const byUrl = new Map<string, RemoteImageRef>();
    for (const item of group) byUrl.set(item.url, item);
    const refs = urls.map((key: string): RemoteImageRef => {
      const original = byUrl.get(key);
      if (original) return original;
      const ref = new RemoteImageRef();
      ref.url = this.imageStates.get(key)?.sourceKey ?? this.normalizeMarkdownImageUrl(key);
      return ref;
    });
    this.showGallery(urls, urls.indexOf(url), refs);
  }

  private previewSources(): string[] {
    if (!this.previewRefs.length) return this.previewImages;
    return this.previewImages.map((key: string, index: number): string => this.imageSources.get(key) ||
      this.localImagePreviews.get(key) || AppServices.instance.localAttachmentPreviews.read(this.deviceId, this.previewRefs[index].url));
  }

  private syncPreview(): void {
    if (!this.previewRefs.length) return;
    const sources = this.previewSources();
    const failures = this.previewImages.map((key: string) => this.imageStatus(key) === 'error');
    if (sources.some((source: string, index: number) => source !== this.previewResolved[index])) this.previewResolved = sources;
    if (failures.some((failed: boolean, index: number) => failed !== this.previewFailures[index])) this.previewFailures = failures;
  }

  private loadPreview(index: number): void {
    if (this.previewRefs.length) this.ensureImageSource(this.previewImages[index], this.previewRefs[index]);
  }

  private showGallery(sources: string[], start: number, refs: RemoteImageRef[] = []): void {
    if (start < 0) return;
    this.previewStart = start;
    this.previewRefs = refs;
    uiAnimateFastState(this.getUIContext(), () => {
      this.previewImages = sources;
      this.previewResolved = this.previewSources();
      this.previewFailures = sources.map((key: string) => this.imageStatus(key) === 'error');
    });
  }

  // ─── 交互确认（Permission / Ask User / Plan Review）──────────────────────────

  private resolveInteraction(item: PendingInteraction, decision: Record<string, Object>): void {
    const lifecycleGeneration = this.pageLifecycleGeneration;
    const deviceId = this.deviceId;
    if (!this.isCurrentPageLifecycle(lifecycleGeneration) || item.sessionId !== this.sessionId) return;
    if (AppServices.instance.isSharedTaskPeer(deviceId)) {
      const generic = ['permission', 'ask_user_question', 'plan_review'].indexOf(item.kind) >= 0;
      const tool = readStr(item.raw, 'toolName');
      if (!generic || readBool(item.raw, 'hostOwnedConfirmation', false)
        || ['cindy.app.update', 'cindy.app.auto_update', 'ghost_contribution_submit', 'ghost_cancel_plugin_review'].indexOf(tool) >= 0
        || decision['updatedInput'] !== undefined) return;
    }
    this.clearArmedPermission();
    operationHaptic('commit');
    AppServices.instance.interactions.resolve(
      deviceId, item.sessionId, item.requestId, decision).then((accepted: boolean) => {
      // 回执到落库之间先把作答留在时间线上，不让卡片消失后再在别处出现。
      if (accepted && item.kind === 'ask_user_question') {
        AppServices.instance.messages.applyAskUserResolution(
          deviceId, item.sessionId, item.requestId, item.persistId, item.raw, decision);
      }
    }).catch(() => {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '提交失败，请重试');
      }
    });
  }

  private interactionBusy(item: PendingInteraction): boolean {
    if (AppServices.instance.isSharedTaskPeer(this.deviceId)) {
      const tool = readStr(item.raw, 'toolName');
      if (!['permission', 'ask_user_question', 'plan_review'].includes(item.kind)
        || readBool(item.raw, 'hostOwnedConfirmation', false)
        || ['cindy.app.update', 'cindy.app.auto_update', 'ghost_contribution_submit', 'ghost_cancel_plugin_review'].includes(tool)) return true;
    }
    return AppServices.instance.interactions.isResolving(item.requestId, this.deviceId, item.sessionId);
  }

  private interactionResolveError(item: PendingInteraction): string {
    const message = AppServices.instance.interactions.resolveError(item.requestId, this.deviceId, item.sessionId);
    return message === 'v132_interaction_not_accepted' ? this.v12String(message) : message;
  }

  private requestStr(item: PendingInteraction, key: string): string {
    const v = item.raw[key];
    return typeof v === 'string' ? v : '';
  }

  private requestObj(item: PendingInteraction, key: string): Record<string, Object> {
    const v = item.raw[key];
    if (v !== undefined && typeof v === 'object' && !Array.isArray(v)) {
      return v as Record<string, Object>;
    }
    return {};
  }

  private requestBool(item: PendingInteraction, key: string): boolean {
    const v = item.raw[key];
    return v === true;
  }

  private issueCanConfirm(item: PendingInteraction): boolean {
    return this.requestBool(item, 'remoteConfirmSupported') && this.deviceId.length > 0
      && this.deviceId.length <= 128;
  }

  private issueDraft(item: PendingInteraction): IssueConfirmDraft {
    const saved = this.issueDraftSnapshots.get(item.requestId);
    if (saved !== undefined) return saved;
    const source = this.requestObj(item, 'draft');
    const draft = new IssueConfirmDraft();
    draft.title = readStr(source, 'title');
    draft.body = readStr(source, 'body');
    draft.type = readStr(source, 'type') === 'feature' ? 'feature' : 'bug';
    draft.publicName = this.requestStr(item, 'suggestedPublicName') || '匿名';
    draft.identityKind = readStr(this.requestObj(item, 'submissionIdentity'), 'kind') || 'platform';
    return draft;
  }

  private updateIssueDraft(item: PendingInteraction, field: string, value: string): void {
    const draft = this.issueDraft(item);
    const next = new IssueConfirmDraft();
    next.title = field === 'title' ? value : draft.title;
    next.body = field === 'body' ? value : draft.body;
    next.type = field === 'type' ? value : draft.type;
    next.publicName = field === 'publicName' ? value : draft.publicName;
    next.identityKind = field === 'identityKind' ? value : draft.identityKind;
    AppServices.instance.interactions.saveIssueDraft(item.requestId, next, this.deviceId, item.sessionId);
    const snapshots = new Map(this.issueDraftSnapshots);
    snapshots.set(item.requestId, next);
    this.issueDraftSnapshots = snapshots;
  }

  private issuePlatformIdentity(item: PendingInteraction): boolean {
    return this.issueDraft(item).identityKind === 'platform';
  }

  private issueIdentityOption(item: PendingInteraction, kind: string): Record<string, Object> {
    const initial = this.requestObj(item, 'submissionIdentity');
    if (kind === readStr(initial, 'kind')) return initial;
    const github = this.requestObj(item, 'githubUserIdentity');
    if (kind === 'github-user' && readStr(github, 'kind') === kind) return github;
    return initial;
  }

  private issueDraftIsValid(item: PendingInteraction): boolean {
    const draft = this.issueDraft(item);
    const name = draft.publicName.trim();
    return draft.title.trim().length > 0 && draft.body.trim().length > 0
      && (!this.issuePlatformIdentity(item) || (name.length > 0 && name.length <= 100
        && !/[\u0000-\u001f\u007f-\u009f\u2028\u2029]/.test(name)));
  }

  private issueDecision(item: PendingInteraction, confirmed: boolean): Record<string, Object> {
    const decision: Record<string, Object> = {};
    decision['kind'] = 'issue_confirm';
    decision['confirmed'] = confirmed;
    if (!confirmed) return decision;
    const draft = this.issueDraft(item);
    decision['title'] = draft.title.trim();
    decision['body'] = draft.body.trim();
    decision['type'] = draft.type;
    const identity = this.issueIdentityOption(item, draft.identityKind);
    decision['submissionIdentity'] = identity;
    if (this.issuePlatformIdentity(item)) decision['publicName'] = draft.publicName.trim();
    decision['uiLanguage'] = AppConfig.locale;
    return decision;
  }

  private pluginSetupTitle(item: PendingInteraction): string {
    const ghostName = this.requestStr(item, 'ghostName');
    if (ghostName.length > 0) return ghostName;
    const pluginName = this.requestStr(item, 'pluginName');
    return pluginName.length > 0 ? pluginName : '等待电脑端配置';
  }

  private pluginSetupCanCancel(item: PendingInteraction): boolean {
    if (this.requestBool(item, 'terminal')) return false;
    const revision = item.raw['revision'];
    return typeof revision === 'number' && Number.isInteger(revision) && revision >= 0;
  }

  private pluginSetupCancelDecision(item: PendingInteraction): Record<string, Object> {
    const decision: Record<string, Object> = {};
    decision['kind'] = 'plugin_setup';
    decision['action'] = 'cancel';
    decision['expectedRevision'] = typeof item.raw['revision'] === 'number' ? item.raw['revision'] : 0;
    return decision;
  }

  // ── Permission ──
  private permissionToolName(item: PendingInteraction): string {
    const toolName = this.requestStr(item, 'toolName');
    return toolName.length > 0 ? toolName : '工具调用';
  }

  private permissionInputSummary(item: PendingInteraction): PermissionEvidence {
    return permissionEvidence(item.raw, this.permissionCanAlwaysAllow(item), (key: string): string => this.v12String(key));
  }

  private permissionCanAlwaysAllow(item: PendingInteraction): boolean {
    return permissionCanAlwaysAllow(item.raw);
  }

  private permissionDecision(item: PendingInteraction, behavior: string): Record<string, Object> {
    return buildPermissionDecision(item.raw, behavior);
  }

  private permissionRiskText(item: PendingInteraction): string {
    return permissionRiskSummary(item.raw);
  }

  /** Auto-review 故障降级说明：让用户知道这张卡不是普通 Ask，也不是自己拒绝过。 */
  private permissionAutoReviewNoticeText(item: PendingInteraction): string {
    return permissionAutoReviewUnavailableNotice(item.raw);
  }

  private permissionIsArmed(item: PendingInteraction): boolean {
    return this.armedPermissionRequestId === item.requestId
      && this.armedPermissionAction === 'allow-once'
      && this.armedPermissionFingerprint === permissionRequestFingerprint(item.raw, 'allow-once');
  }

  private clearArmedPermission(): void {
    this.armedPermissionRequestId = '';
    this.armedPermissionAction = '';
    this.armedPermissionFingerprint = '';
  }

  private handlePermissionDecision(item: PendingInteraction, action: string): void {
    if (this.interactionBusy(item)) return;
    if (action === 'deny') {
      this.clearArmedPermission();
      this.resolveInteraction(item, this.permissionDecision(item, action));
      return;
    }
    if (action === 'trust-share' && (AppServices.instance.isSharedTaskPeer(this.deviceId)
      || AppServices.instance.client.hasScopedPeer(this.deviceId)
      || !providerShareTrustLabel(item.raw))) return;
    if ((action === 'trust-share' || this.permissionRiskText(item).length > 0)
      && this.armedPermissionFingerprint !== permissionRequestFingerprint(item.raw, action)) {
      this.armedPermissionRequestId = item.requestId;
      this.armedPermissionAction = action;
      this.armedPermissionFingerprint = permissionRequestFingerprint(item.raw, action);
      return;
    }
    this.resolveInteraction(item, this.permissionDecision(item, action));
  }

  // ── Ask User ──
  private askQuestions(item: PendingInteraction): Record<string, Object>[] {
    const raw = item.raw['questions'];
    const out: Record<string, Object>[] = [];
    if (Array.isArray(raw)) {
      const list: Object[] = raw as Object[];
      for (let i = 0; i < list.length; i++) {
        const value = list[i];
        if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) continue;
        const question = value as Record<string, Object>;
        if (typeof question['question'] === 'string' && (question['question'] as string).length > 0) {
          out.push(question);
        }
      }
    }
    return out;
  }

  private askQuestionCount(item: PendingInteraction): number {
    return this.askQuestions(item).length;
  }

  private askDraft(item: PendingInteraction): AskUserDraft {
    return this.askDraftSnapshots.get(item.requestId) ?? new AskUserDraft();
  }

  /** 点击处理使用 Store 返回的副本，避免原地修改 @State Map 中的快照对象。 */
  private mutableAskDraft(item: PendingInteraction): AskUserDraft {
    return AppServices.instance.interactions.readAskDraft(item.requestId, this.deviceId, item.sessionId) ?? new AskUserDraft();
  }

  private saveAskDraft(item: PendingInteraction, draft: AskUserDraft): void {
    AppServices.instance.interactions.saveAskDraft(item.requestId, draft, this.deviceId, item.sessionId);
    // Store notify 会同步所有 TaskPage；这里再显式换 Map 引用，保证本次点击当帧可见。
    const snapshot = AppServices.instance.interactions.readAskDraft(item.requestId, this.deviceId, item.sessionId);
    const next = new Map(this.askDraftSnapshots);
    if (snapshot === null) next.delete(item.requestId);
    else next.set(item.requestId, snapshot);
    this.askDraftSnapshots = next;
  }

  private askCurrentIndex(item: PendingInteraction): number {
    const count = this.askQuestionCount(item);
    if (count === 0) return 0;
    return Math.min(Math.max(this.askDraft(item).currentIndex, 0), count - 1);
  }

  private currentAskQuestion(item: PendingInteraction): Record<string, Object> {
    const questions = this.askQuestions(item);
    return questions.length === 0 ? {} : questions[this.askCurrentIndex(item)];
  }

  private askQuestion(item: PendingInteraction): string {
    const q = this.currentAskQuestion(item);
    const v = q['question'];
    return typeof v === 'string' ? v : '';
  }

  private askWithdrawn(item: PendingInteraction): boolean {
    return typeof item.raw['withdrawalReason'] === 'string';
  }

  private askMultiSelect(item: PendingInteraction): boolean {
    if (this.askWithdrawn(item)) return false;
    const q = this.currentAskQuestion(item);
    return q['multiSelect'] === true;
  }

  private askOptionRows(item: PendingInteraction): AskOptionPresentation[] {
    return this.askWithdrawn(item) ? [] : askOptionPresentations(this.currentAskQuestion(item));
  }

  private askOptions(item: PendingInteraction): string[] {
    const out: string[] = [];
    const rows = this.askOptionRows(item);
    for (let i = 0; i < rows.length; i++) out.push(rows[i].label);
    return out;
  }

  private askCustomInput(item: PendingInteraction): string {
    return this.askDraft(item).customInput;
  }

  private isAskSelected(item: PendingInteraction, label: string): boolean {
    return this.askDraft(item).selectedLabels.indexOf(label) >= 0;
  }

  private canSupplementAsk(item: PendingInteraction): boolean {
    return canSupplementSingleAsk(this.currentAskQuestion(item), item.raw['withdrawalReason']);
  }

  private toggleAskSelection(item: PendingInteraction, label: string): void {
    const draft = this.mutableAskDraft(item);
    if (!this.askMultiSelect(item)) {
      this.getUIContext().getFocusController().clearFocus();
      if (this.canSupplementAsk(item)) draft.selectedLabels = draft.selectedLabels.includes(label) ? [] : [label];
      else {
        draft.selectedLabels = [label];
        draft.customInput = '';
        draft.showCustomInput = false;
      }
    } else {
      const idx = draft.selectedLabels.indexOf(label);
      if (idx >= 0) {
        draft.selectedLabels = draft.selectedLabels.slice(0, idx).concat(draft.selectedLabels.slice(idx + 1));
      } else {
        draft.selectedLabels = draft.selectedLabels.concat([label]);
      }
    }
    this.recordCurrentAskAnswer(item, draft);
    this.saveAskDraft(item, draft);
    this.onAskAnswerEdited(item);
  }

  /** 用户开始作答：清掉上次的校验提示；非阻塞的原生提问通知电脑端暂停自动关闭。 */
  private onAskAnswerEdited(item: PendingInteraction): void {
    this.setAskValidationError(item, '');
    if (item.raw['isBlocking'] === false) {
      AppServices.instance.interactions.markQuestionInProgress(this.deviceId, item.sessionId, item.requestId);
    }
  }

  private setAskValidationError(item: PendingInteraction, text: string): void {
    if ((this.askValidationErrors.get(item.requestId) ?? '') === text) return;
    const next = new Map(this.askValidationErrors);
    if (text.length > 0) next.set(item.requestId, text);
    else next.delete(item.requestId);
    this.askValidationErrors = next;
  }

  /** 按服务端约束校验当前题的答案；不通过时显示提示并返回 false。 */
  private validateAskAnswer(item: PendingInteraction, answer: string): boolean {
    const error = askAnswerError(this.currentAskQuestion(item), answer);
    if (error === null) return true;
    const name = error.key === 'required' ? 'v135_ask_required' : error.key === 'choice' ? 'v135_ask_choice'
      : error.key === 'tooShort' ? 'v135_ask_too_short' : 'v135_ask_too_long';
    this.setAskValidationError(item, this.v12String(name, error.count));
    return false;
  }

  private askRestrictedChoices(item: PendingInteraction): boolean {
    return !this.askWithdrawn(item) && askHasRestrictedChoices(this.currentAskQuestion(item));
  }

  private askHasConstraints(item: PendingInteraction): boolean {
    return askAnswerConstraints(this.currentAskQuestion(item)) !== null;
  }

  private updateAskCustomInput(item: PendingInteraction, value: string, notifyEditing: boolean = true): void {
    const draft = this.mutableAskDraft(item);
    draft.customInput = value;
    draft.showCustomInput = value.length > 0;
    if (!this.askMultiSelect(item) && !this.canSupplementAsk(item) && value.length > 0) draft.selectedLabels = [];
    this.recordCurrentAskAnswer(item, draft);
    this.saveAskDraft(item, draft);
    if (notifyEditing) this.onAskAnswerEdited(item);
  }

  private askCurrentAnswer(item: PendingInteraction): string {
    if (this.voiceAskId === item.requestId && this.voicePreview) return this.voicePreview.text;
    return this.answerFromAskDraft(item, this.askDraft(item));
  }

  private answerFromAskDraft(item: PendingInteraction, draft: AskUserDraft): string {
    const custom = draft.customInput.trim();
    if (!this.askMultiSelect(item)) {
      return encodeSingleAskAnswer(draft.selectedLabels[0] ?? '', custom, this.canSupplementAsk(item));
    }
    const selected: string[] = [];
    const options = this.askOptions(item);
    for (let i = 0; i < options.length; i++) {
      if (draft.selectedLabels.indexOf(options[i]) >= 0) selected.push(options[i]);
    }
    if (custom.length > 0) selected.push(custom);
    return selected.length > 0 ? JSON.stringify(selected) : '';
  }

  private recordCurrentAskAnswer(item: PendingInteraction, draft: AskUserDraft): void {
    const key = this.askKeyAt(item, this.askCurrentIndex(item));
    if (key.length === 0) return;
    draft.answers.set(key, this.answerFromAskDraft(item, draft));
    draft.skippedKeys = draft.skippedKeys.filter((skipped: string) => skipped !== key);
  }

  /** 答案键：原生提问用稳定 id，旧问题用问题文本（对齐 maker-shared answerKey）。 */
  private askKeyAt(item: PendingInteraction, index: number): string {
    const questions = this.askQuestions(item);
    return index < 0 || index >= questions.length ? '' : askAnswerKey(questions[index]);
  }

  private restoreAskControls(item: PendingInteraction, draft: AskUserDraft): void {
    draft.selectedLabels = [];
    draft.customInput = '';
    draft.showCustomInput = false;
    const answer = draft.answers.get(this.askKeyAt(item, draft.currentIndex)) ?? '';
    if (answer.length === 0) return;
    if (this.askWithdrawn(item)) {
      draft.customInput = parseAskAnswerItems(answer, this.askQuestions(item)[draft.currentIndex]).join('\n');
      draft.showCustomInput = draft.customInput.length > 0;
      return;
    }
    const options = this.askOptionsAt(item, draft.currentIndex);
    if (this.askMultiSelectAt(item, draft.currentIndex)) {
      try {
        const parsed = JSON.parse(answer) as Object;
        if (!Array.isArray(parsed)) return;
        const values = parsed as Object[];
        for (let i = 0; i < values.length; i++) {
          if (typeof values[i] !== 'string') continue;
          const value = values[i] as string;
          if (options.indexOf(value) >= 0) draft.selectedLabels.push(value);
          else if (draft.customInput.length === 0) draft.customInput = value;
        }
        draft.showCustomInput = draft.customInput.length > 0;
      } catch (e) {
      }
      return;
    }
    const restored = restoreSingleAskSelection(
      answer, this.askQuestions(item)[draft.currentIndex], options, item.raw['withdrawalReason']);
    draft.selectedLabels = restored.selectedLabels;
    draft.customInput = restored.customInput;
    draft.showCustomInput = restored.customInput.length > 0;
  }

  private askQuestionAt(item: PendingInteraction, index: number): string {
    const questions = this.askQuestions(item);
    if (index < 0 || index >= questions.length) return '';
    const value = questions[index]['question'];
    return typeof value === 'string' ? value : '';
  }

  private askMultiSelectAt(item: PendingInteraction, index: number): boolean {
    const questions = this.askQuestions(item);
    return index >= 0 && index < questions.length && questions[index]['multiSelect'] === true;
  }

  private askOptionsAt(item: PendingInteraction, index: number): string[] {
    const questions = this.askQuestions(item);
    if (index < 0 || index >= questions.length) return [];
    return askOptionPresentations(questions[index]).map((option: AskOptionPresentation) => option.label);
  }

  private moveAskQuestion(item: PendingInteraction, delta: number): void {
    if (this.voiceAskId === item.requestId) this.cancelPageVoice();
    this.setAskValidationError(item, '');
    const draft = this.mutableAskDraft(item);
    this.recordCurrentAskAnswer(item, draft);
    const max = Math.max(0, this.askQuestionCount(item) - 1);
    draft.currentIndex = Math.min(Math.max(draft.currentIndex + delta, 0), max);
    this.restoreAskControls(item, draft);
    this.saveAskDraft(item, draft);
  }

  private askIsLast(item: PendingInteraction): boolean {
    return this.askCurrentIndex(item) >= this.askQuestionCount(item) - 1;
  }

  private submitAskQuestion(item: PendingInteraction): void {
    if (this.voiceAskId === item.requestId && (voiceIsRecording(this.voicePhase) || voiceIsProcessing(this.voicePhase))) {
      this.voiceRun.stop(true);
      return;
    }
    const draft = this.mutableAskDraft(item);
    const answer = this.answerFromAskDraft(item, draft);
    if (answer.trim().length === 0) return;
    if (!this.validateAskAnswer(item, answer)) return;
    this.recordCurrentAskAnswer(item, draft);
    if (!this.askIsLast(item)) {
      draft.currentIndex += 1;
      this.restoreAskControls(item, draft);
      this.saveAskDraft(item, draft);
      return;
    }
    if (item.retainedDraft) void this.submitProtectedAskQuestion(item, draft);
    else this.resolveInteraction(item, this.askDecisionFromDraft(draft));
  }

  private async submitProtectedAskQuestion(item: PendingInteraction, draft: AskUserDraft): Promise<void> {
    if (this.interactionBusy(item) || this.protectedAskBusyId === item.requestId) return;
    this.protectedAskBusyId = item.requestId;
    try {
      await this.sendProtectedAskQuestion(item, draft);
    } finally {
      if (this.protectedAskBusyId === item.requestId) this.protectedAskBusyId = '';
    }
  }

  private async sendProtectedAskQuestion(item: PendingInteraction, draft: AskUserDraft): Promise<void> {
    const lifecycle = this.pageLifecycleGeneration;
    const account = AppServices.instance.auth.cacheAccountId;
    const current = (): boolean => this.isCurrentPageLifecycle(lifecycle)
      && AppServices.instance.auth.cacheAccountId === account
      && AppServices.instance.interactions.getPending(item.sessionId, item.deviceId)
        .some((entry: PendingInteraction) => entry.requestId === item.requestId && entry.retainedDraft);
    this.setAskValidationError(item, '');
    let accepted = false;
    try {
      const raw = await this.invokeContextRpc('maker:resolve-interaction',
        [item.requestId, this.askDecisionFromDraft(draft)]);
      const emptyReceipt: Record<string, Object> = {};
      const receipt = raw !== undefined && raw !== null && typeof raw === 'object' && !Array.isArray(raw)
        ? raw as Record<string, Object> : emptyReceipt;
      accepted = receipt['accepted'] === true;
    } catch (_error) { /* Resolve may have reached Host; read the persisted row before any other delivery. */ }
    if (!current()) return;
    if (accepted) {
      AppServices.instance.interactions.finishProtectedQuestion(item.deviceId, item.sessionId, item.requestId);
      AppServices.instance.messages.applyAskUserResolution(
        item.deviceId, item.sessionId, item.requestId, item.persistId, item.raw, this.askDecisionFromDraft(draft));
      return;
    }
    try {
      if (!item.persistId) throw new Error('missing persistId');
      const around: Record<string, Object> = {};
      around['radius'] = 0;
      const raw = await this.invokeContextRpc('local-db:messages:around-client-id',
        [item.sessionId, item.persistId, around]);
      if (!current()) return;
      if (!Array.isArray(raw)) throw new Error('missing original row');
      const rows = raw as Object[];
      let status = '';
      for (const row of rows) {
        if (!row || typeof row !== 'object' || Array.isArray(row)) continue;
        const record = row as Record<string, Object>;
        if (record['clientId'] !== item.persistId || record['role'] !== 'ask_user') continue;
        const content = record['content'];
        const parsed = typeof content === 'string' ? JSON.parse(content as string) as Object : content;
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
          const body = parsed as Record<string, Object>;
          if (body['requestId'] === item.requestId && typeof body['status'] === 'string') {
            status = body['status'] as string;
          }
        }
      }
      if (status === 'answered') {
        AppServices.instance.interactions.finishProtectedQuestion(item.deviceId, item.sessionId, item.requestId);
        return;
      }
      if (status !== 'cancelled') throw new Error('ambiguous decision');
      const session = this.session();
      if (!session) throw new Error('missing session');
      const replies: Record<string, Object>[] = [];
      const readable: string[] = [];
      const questions = this.askQuestions(item);
      for (const question of questions) {
        const name = readStr(question, 'question');
        const answer = draft.answers.get(askAnswerKey(question)) ?? '';
        if (!answer.trim()) continue;
        const reply: Record<string, Object> = {};
        reply['question'] = name;
        reply['answer'] = answer.trim();
        const id = readStr(question, 'id');
        if (id) reply['questionItemId'] = id;
        replies.push(reply);
        readable.push(`${name.split('\n').map((line: string) => `> ${line}`).join('\n')}\n\n${answer.trim()}`);
      }
      if (replies.length === 0) throw new Error('empty answer');
      const native = questions.every((question: Record<string, Object>) =>
        readStr(question, 'id').startsWith('["request_user_input_async",'));
      let text = native
        ? `<send_user_message_question_reply>\n${JSON.stringify(replies)}\n</send_user_message_question_reply>`
        : readable.join('\n\n');
      if (!this.sessionStreaming) text += '\n\n<cindy_question_context>\nThis is a delayed answer to an earlier question. Check the current task state and whether the question still applies before acting; do not repeat work already completed. This context is added by Cindy, not part of the user\'s answer or new authorization.\n</cindy_question_context>';
      const clientId = `question-reply:${item.requestId}`;
      this.cancelArchiveForSend();
      const sent = await AppServices.instance.inputQueue.enqueueText(item.deviceId, session, text, [], clientId);
      if (!current()) return;
      if (!sent) throw new Error('queue unavailable');
      AppServices.instance.interactions.finishProtectedQuestion(item.deviceId, item.sessionId, item.requestId);
    } catch (_error) {
      if (current()) this.setAskValidationError(item, '无法确认原问题状态或发送回答。草稿已保留，请重试。');
    }
  }

  private skipAskQuestion(item: PendingInteraction): void {
    if (!this.validateAskAnswer(item, '')) return;
    const draft = this.mutableAskDraft(item);
    const key = this.askKeyAt(item, this.askCurrentIndex(item));
    draft.answers.set(key, '');
    if (key.length > 0 && draft.skippedKeys.indexOf(key) < 0) draft.skippedKeys.push(key);
    if (!this.askIsLast(item)) {
      draft.currentIndex += 1;
      this.restoreAskControls(item, draft);
      this.saveAskDraft(item, draft);
      return;
    }
    this.resolveInteraction(item, this.askDecisionFromDraft(draft));
  }

  private askDecisionFromDraft(draft: AskUserDraft): Record<string, Object> {
    const answers: Record<string, Object> = {};
    draft.answers.forEach((value: string, key: string) => {
      answers[key] = value;
    });
    const d: Record<string, Object> = {};
    d['kind'] = 'ask_user_question';
    d['answers'] = answers;
    if (draft.skippedKeys.length > 0) d['skippedKeys'] = draft.skippedKeys.slice();
    return d;
  }

  private askEmptyDecision(): Record<string, Object> {
    const d: Record<string, Object> = {};
    const answers: Record<string, Object> = {};
    d['kind'] = 'ask_user_question';
    d['answers'] = answers;
    return d;
  }

  // ── Plan Review ──
  private planDraft(item: PendingInteraction): PlanReviewDraft {
    const existing = AppServices.instance.interactions.readPlanDraft(item.requestId, this.deviceId, item.sessionId);
    if (existing !== null) return existing;
    const draft = new PlanReviewDraft();
    draft.planText = this.requestStr(item, 'plan');
    return draft;
  }

  private planText(item: PendingInteraction): string {
    return this.planDraft(item).planText;
  }

  private planEvidence(item: PendingInteraction): PlanReviewEvidencePresentation {
    return buildPlanReviewEvidence(
      this.planText(item), this.requestStr(item, 'planFilePath'), 3);
  }

  private planDraftEdited(item: PendingInteraction): boolean {
    return this.planText(item) !== this.requestStr(item, 'plan');
  }

  private togglePlanEdit(item: PendingInteraction): void {
    const draft = this.planDraft(item);
    draft.editMode = !draft.editMode;
    if (draft.editMode) draft.expanded = true;
    AppServices.instance.interactions.savePlanDraft(item.requestId, draft, this.deviceId, item.sessionId);
  }

  private togglePlanExpanded(item: PendingInteraction): void {
    const draft = this.planDraft(item);
    draft.expanded = !draft.expanded;
    AppServices.instance.interactions.savePlanDraft(item.requestId, draft, this.deviceId, item.sessionId);
  }

  private updatePlanText(item: PendingInteraction, value: string): void {
    const draft = this.planDraft(item);
    draft.planText = value;
    AppServices.instance.interactions.savePlanDraft(item.requestId, draft, this.deviceId, item.sessionId);
  }

  private updatePlanFeedback(item: PendingInteraction, value: string): void {
    const draft = this.planDraft(item);
    draft.feedback = value;
    AppServices.instance.interactions.savePlanDraft(item.requestId, draft, this.deviceId, item.sessionId);
  }

  private requestPlanFeedback(item: PendingInteraction): void {
    const draft = this.planDraft(item);
    if (!draft.feedbackOpen) {
      draft.feedbackOpen = true;
      AppServices.instance.interactions.savePlanDraft(item.requestId, draft, this.deviceId, item.sessionId);
      return;
    }
    if (draft.feedback.trim().length === 0) return;
    this.resolveInteraction(item, this.planDecision(item, false));
  }

  private planDecision(item: PendingInteraction, approved: boolean): Record<string, Object> {
    const draft = this.planDraft(item);
    const d: Record<string, Object> = {};
    d['kind'] = 'plan_review';
    d['behavior'] = approved ? 'allow' : 'deny';
    if (approved) {
      d['editedPlan'] = draft.planText;
    } else {
      d['reason'] = draft.feedback.trim();
    }
    return d;
  }

  private async invokeForkRpc(scope: TaskPresentationScope, channel: string, args: Object[]): Promise<Object | undefined> {
    const options = new DlInvokeOptions(); options.channel = channel; options.args = args;
    options.preSend = (): void => {
      if (!this.isCurrentPresentationScope(scope)) throw new Error('[CANCELLED]');
    };
    await AppServices.instance.openLink(scope.deviceId);
    options.preSend();
    return unwrapInvokeResult(await AppServices.instance.client.invoke(scope.deviceId, options));
  }

  private async doFork(clientId: string, scope: TaskPresentationScope): Promise<void> {
    const app = AppServices.instance;
    try {
      const result = await app.taskForks.run(RelayRoute.instance.cacheScope(scope.accountId), scope.deviceId, scope.sessionId, clientId,
        (channel: string, args: Object[]) => this.invokeForkRpc(scope, channel, args), (): void => {
          if (!this.isCurrentPresentationScope(scope)) throw new Error('[CANCELLED]');
        });
      if (!this.isCurrentPresentationScope(scope)) return;
      if (result.state === 'complete' && result.session !== undefined) {
        app.tasks.upsertSession(scope.deviceId, result.session);
        try {
          await this.getUIContext().getRouter().pushUrl({ url: 'pages/TaskPage', params: {
            deviceId: scope.deviceId, sessionId: result.session.id,
          } });
        } catch (error) {
          if (this.isCurrentPresentationScope(scope)) uiToast(this.getUIContext(), this.v12String('v142_fork_open_failed'));
        }
      } else if (result.state !== 'busy') {
        uiToast(this.getUIContext(), this.v12String(result.state === 'failed' || result.state === 'not-sent'
          ? 'v142_fork_failed' : 'v142_fork_pending'));
      }
    } catch (error) {
      if (this.isCurrentPresentationScope(scope)) uiToast(this.getUIContext(), this.v12String(forkFailureKey(error)));
    }
  }

  private async doRewind(
    clientId: string,
    draftText: string,
    lifecycleGeneration: number,
    deviceId: string,
    sessionId: string,
    options: Record<string, Object> | undefined = undefined,
  ): Promise<void> {
    if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
    try {
      const rewoundSession = await AppServices.instance.messages.rewindCommit(
        deviceId, sessionId, clientId, options);
      if (rewoundSession === null || rewoundSession.id.length === 0) {
        throw new Error('invalid rewind result');
      }
      AppServices.instance.tasks.upsertSession(deviceId, rewoundSession);
      await AppServices.instance.messages.reloadSession(deviceId, sessionId);
      if (!this.isCurrentPageLifecycle(lifecycleGeneration)) return;
      this.setComposerDocument(textComposerDocument(draftText));
      this.expandComposerForEditing(true);
      uiToast(this.getUIContext(), '已回退，可编辑原消息后重新发送');
    } catch (e) {
      if (this.isCurrentPageLifecycle(lifecycleGeneration)) {
        uiToast(this.getUIContext(), '回退失败');
      }
    }
  }
}

/** 独立详情路由入口；宽屏双栏直接使用上面的可嵌入内容组件。 */
@Entry
@Component
struct TaskPage {
  @State viewportWidth: number = 0;
  private readingVisit: number = nextTaskReadingVisit();
  @State routeDevice: string = '';
  @State private voicePageVisible: boolean = true;

  onPageShow(): void { this.voicePageVisible = true; }
  onPageHide(): void { this.voicePageVisible = false; }
  @State routeSession: string = '';
  @State routeMessage: string = '';
  private splitDetail?: OrcaTaskDetail;
  private collabBack: (() => boolean) | undefined = undefined;
  @State safeWindowWidth: number = 0;
  @State safeWindowHeight: number = 0;
  @State private folderBottomInset: number = 0;
  private windowStatusListening: boolean = false;
  /** 独立详情页的键盘高度；展开横屏转入 TaskListPage 后由右侧详情栏继续接管。 */
  @State keyboardHeight: number = 0;
  private splitNavigationPending: boolean = false;
  private splitNavigationAttempt: number = 0;
  private splitHandoffToken: string = '';
  private splitHandoffTimer: number = -1;
  private pageActive: boolean = false;
  private keyboardAvoidance: ManualKeyboardAvoidance = new ManualKeyboardAvoidance();
  private keyboardWindow: window.Window | null = null;
  private keyboardHeightListening: boolean = false;
  private avoidAreaListening: boolean = false;
  private keyboardHeightListener: (height: number) => void = (height: number): void => {
    this.keyboardHeight = Math.max(0, this.getUIContext().px2vp(height));
  };
  private windowStatusListener: (status: window.WindowStatusType) => void =
    (_status: window.WindowStatusType): void => {
      this.refreshSafeWindowMetrics();
      this.openSplitLayoutIfNeeded();
    };
  private avoidAreaListener: (options: window.AvoidAreaOptions) => void = (options: window.AvoidAreaOptions): void => {
    if (options.type === window.AvoidAreaType.TYPE_KEYBOARD) return;
    this.refreshSafeWindowMetrics();
    this.openSplitLayoutIfNeeded();
  };

  aboutToAppear(): void {
    this.pageActive = true;
    const params = recordOrEmpty(router.getParams());
    this.routeDevice = readStr(params, 'deviceId');
    this.routeSession = readStr(params, 'sessionId');
    this.routeMessage = readStr(params, 'message');
    this.splitNavigationPending = false;
    this.keyboardHeight = 0;
    // 单页详情显式缩小内容可用高度；不能依赖 HdsNavigation 内层对全局 OFFSET 的响应。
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
      this.refreshSafeWindowMetrics();
      this.openSplitLayoutIfNeeded();
    } catch (_err) {
      // 极少数设备不提供高度通知时，退回系统避让，仍优先保证输入区可见。
      if (this.pageActive) this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
    }
  }

  private stopKeyboardHeightObservation(): void {
    if (this.keyboardWindow === null) return;
    try {
      if (this.keyboardHeightListening) this.keyboardWindow.off('keyboardHeightChange', this.keyboardHeightListener);
      if (this.avoidAreaListening) this.keyboardWindow.off('avoidAreaChange', this.avoidAreaListener);
      if (this.windowStatusListening) this.keyboardWindow.off('windowStatusChange', this.windowStatusListener);
    } catch (_err) {
      // 页面退出时窗口可能已先被系统回收。
    }
    this.keyboardWindow = null;
    this.keyboardHeightListening = false;
    this.avoidAreaListening = false;
    this.windowStatusListening = false;
  }

  private refreshSafeWindowMetrics(): void {
    if (this.keyboardWindow === null) return;
    try {
      const metrics = readTaskWindowMetrics(this.keyboardWindow, (value: number): number =>
        this.getUIContext().px2vp(value));
      this.safeWindowWidth = metrics.safeWidth;
      this.safeWindowHeight = metrics.safeHeight;
      this.folderBottomInset = metrics.bottomInset;
    } catch (_error) {
      return;
    }
  }

  private auxSideBySide(): boolean {
    const safe = this.safeWindowSize();
    return taskPaneLayout({
      safeWidth: safe.width, safeHeight: safe.height, detailOpen: true, auxOpen: true, listCollapsed: true,
    }).allowSideBySide;
  }

  private safeWindowSize(): TaskSafeWindowSize {
    return effectiveTaskSafeWindow(this.viewportWidth, this.safeWindowWidth, this.safeWindowHeight);
  }

  private handleAreaChange(_oldArea: Area, newArea: Area): void {
    const width = typeof newArea.width === 'number' ? newArea.width : 0;
    const height = typeof newArea.height === 'number' ? newArea.height : 0;
    if (!Number.isFinite(width) || width <= 0 || !Number.isFinite(height) || height <= 0) return;
    this.viewportWidth = width;
    this.refreshSafeWindowMetrics();
    this.openSplitLayoutIfNeeded();
  }

  /** 独立详情满足双栏尺寸时，回到承载主从双栏的任务列表页。 */
  private openSplitLayoutIfNeeded(): void {
    const safe = this.safeWindowSize();
    if (!this.pageActive || this.splitNavigationPending || this.splitDetail === undefined ||
      !isWideTaskLayout(this.viewportWidth, safe.width, safe.height)) return;
    this.splitNavigationPending = true;
    void this.returnToSplitHome(this.splitDetail, ++this.splitNavigationAttempt);
  }

  private cancelSplitNavigation(attempt: number): void {
    if (attempt !== this.splitNavigationAttempt) return;
    this.splitNavigationAttempt += 1;
    if (this.splitHandoffTimer >= 0) clearTimeout(this.splitHandoffTimer);
    this.splitHandoffTimer = -1;
    if (this.splitHandoffToken.length > 0) cancelTaskSplitRouteSelection(this.splitHandoffToken);
    this.splitHandoffToken = '';
    this.splitNavigationPending = false;
  }

  private async returnToSplitHome(detail: OrcaTaskDetail, attempt: number): Promise<void> {
    const epoch = AppServices.instance.auth.sessionEpoch;
    let navigationStarted = false;
    let replacement: Promise<void> | undefined;
    const current = (): boolean => {
      const safe = this.safeWindowSize();
      return this.pageActive && this.splitNavigationAttempt === attempt && this.splitDetail === detail &&
        epoch === AppServices.instance.auth.sessionEpoch &&
        isWideTaskLayout(this.viewportWidth, safe.width, safe.height);
    };
    try {
      if (taskSplitPresentationFor(detail.captureSplitPresentation(), epoch, this.routeDevice, this.routeSession) === undefined) return;
      await flushStableSplitDrafts(
        (): string => detail.splitDraftRevision(),
        (): Promise<void> => detail.flushSplitDrafts(epoch),
        current,
        (): void => {
          // Read the focus, selection and message anchor only once the actual drafts are stable.
          const snapshot = detail.captureSplitPresentation();
          if (taskSplitPresentationFor(snapshot, epoch, this.routeDevice, this.routeSession) === undefined) return;
          const token = handoffTaskSplitRouteSelection(
            this.routeDevice, this.routeSession, snapshot.leadMessageClientId, snapshot, true);
          this.splitHandoffToken = token;
          const params: Record<string, string> = {};
          params[TASK_SPLIT_HANDOFF_PARAM] = token;
          const home = 'pages/TaskListPage';
          // Neither a void back nor a resolved replace acknowledges that Home claimed the token.
          // Don't revoke in aboutToDisappear: Home may not yet have received the route params.
          this.splitHandoffTimer = setTimeout(() => this.cancelSplitNavigation(attempt), TASK_SPLIT_HANDOFF_TTL_MS);
          if (router.getStateByUrl(home).length > 0) router.back({ url: home, params });
          else replacement = router.replaceUrl({ url: home, params });
          navigationStarted = true;
        },
      );
      await replacement;
    } catch (_error) {
      // Leave the existing detail and draft intact if persistence or navigation fails.
      this.cancelSplitNavigation(attempt);
    } finally {
      if (!navigationStarted) this.cancelSplitNavigation(attempt);
    }
  }

  onBackPress(): boolean {
    if (this.collabBack?.()) return true;
    this.cancelSplitNavigation(this.splitNavigationAttempt);
    return false;
  }

  build() {
    Column() {
      OrcaTaskDetail({
        paneMessageRevision: this.readingVisit, paneDeviceId: this.routeDevice, paneSessionId: this.routeSession, paneMessageClientId: this.routeMessage,
        paneActive: this.voicePageVisible,
        folderBottomInset: this.folderBottomInset,
        paneKeyboardInset: this.keyboardHeight, allowSideBySide: this.auxSideBySide(),
        onBack: (): void => {
          this.cancelSplitNavigation(this.splitNavigationAttempt);
          router.back();
        },
        registerBack: (handler: (() => boolean) | undefined): void => { this.collabBack = handler; },
        registerSplitDetail: (detail: OrcaTaskDetail | undefined): void => {
          this.splitDetail = detail;
          if (detail !== undefined) this.openSplitLayoutIfNeeded();
        },
      })
    }
    .width('100%')
    .height('100%')
    .onAreaChange((oldArea: Area, newArea: Area) => {
      this.handleAreaChange(oldArea, newArea);
    })
  }
}

@Component
struct PanelBody {
  @BuilderParam content: () => void = emptyCollabHeader;

  build() {
    Column() {
      this.content()
    }.width('100%').height('100%')
  }
}

class PanelEntry {
  kind: string;
  title: string;
  glyph: Resource;
  open: () => void;
  body?: () => void;
  detail: string;

  constructor(kind: string, title: string, glyph: Resource, open: () => void, body?: () => void, detail: string = '') {
    this.kind = kind;
    this.title = title;
    this.glyph = glyph;
    this.open = open;
    this.body = body;
    this.detail = detail;
  }
}

class FolderTarget {
  device: string;
  root: string;
  path: string;
  file: string;

  constructor(device: string = '', root: string = '', path: string = '', file: string = '') {
    this.device = device;
    this.root = root;
    this.path = path;
    this.file = file;
  }
}

class PartnerPresentation extends TaskSplitDetailPresentation {
  folder: FolderTarget = new FolderTarget();
  partnerKind: string = '';
  topicId: string = '';
  workspaceKey: string = '';
}

@Component
export struct OrcaTaskDetail {
  @Prop @Watch('taskChanged') paneDeviceId: string = '';
  @Prop @Watch('taskChanged') paneSessionId: string = '';
  @Prop paneMessageClientId: string = '';
  @Prop paneMessageRevision: number = 0;
  @Prop archiveSelected: boolean = true;
  @Prop archiveUndoInList: boolean = false;
  @Prop @Watch('activationChanged') paneActive: boolean = true;
  @Prop paneComposerBottomInset: number = 16;
  @Prop paneKeyboardInset: number = 0;
  @Prop @Watch('layoutChanged') allowSideBySide: boolean = false;
  onBack: (() => void) | undefined = undefined;
  onCompanionDeleted?: () => void;
  onAuxPaneChange?: (open: boolean, expanded: boolean) => void;
  registerBack: ((handler: (() => boolean) | undefined) => void) | undefined = undefined;
  @Prop @Watch('restoreSplitPresentation') initialPresentation?: TaskSplitDetailPresentation;
  registerSplitDetail?: (detail: OrcaTaskDetail | undefined) => void;
  onStartupPositioned?: () => void;
  @Prop passiveRestore: boolean = false;
  onReadingInteraction?: () => void;
  @Prop showListToggle: boolean = false;
  @State private folder: FolderTarget = new FolderTarget();
  @State private rootPath: string = '';
  @State private sideEligible: boolean = false;
  @State private panelMenuOpen: boolean = false;
  @State private sessionsMenuOpen: boolean = false;
  private leadContent?: TaskPageContent;
  @State private leadReady: boolean = false;
  private workerContent?: TaskPageContent;
  @StorageProp(PARTNER_PANEL_ROWS) @Watch('workspaceChanged') private partnerRows: PartnerPanelRow[] = [];
  @State private partnerOwner: string = '';
  @State private topics: CompanionTopic[] = [];
  @State private topicId: string = '';
  @State private workspaceKey: string = '';
  @State private topicTabs: PartnerPanelRow[] = [];
  private pendingPartner: string = '';
  private topicBot: string = '';
  private partnerRequest: number = 0;
  private releaseTopic?: () => void;
  private topicTabCache: Map<string, PartnerPanelRow> = new Map();
  private partnerContent?: TaskPageContent;
  @Prop folderBottomInset: number = 0;
  private folderBack?: () => void;
  private partnerComposerBack?: () => boolean;
  private sideContent?: TaskPageContent;
  private sideComposerBack?: () => boolean;
  @StorageProp(UI_COLOR_MODE_STORAGE_KEY) private systemBarColorMode: number = -1;
  @State private sideIds: string[] = [];
  @State private sideId: string = '';
  @State private sideRunning: boolean = false;
  @State private backgroundTasks: BackgroundTaskLists = new BackgroundTaskLists();
  @State private supportsChildId: boolean = false;
  @State private parentActive: boolean = false;
  @State private collaborationWorkerSheet: WorkerSheetBinding | undefined = undefined;
  private workerSheetSerial: number = 0;
  private adoptedPresentation?: TaskSplitDetailPresentation;
  private pendingWorkerId: string = '';
  private pendingModelWorker: string = '';
  @State private restoredPresentation: TaskSplitDetailPresentation | undefined = undefined;
  private leadComposerBack: (() => boolean) | undefined = undefined;
  private workerComposerBack: (() => boolean) | undefined = undefined;
  @State role: string = '';
  @State workers: OrcaWorker[] = [];
  @State selected: OrcaWorker[] = [];
  @State private aux: TaskAuxPaneState = new TaskAuxPaneState();
  @State loadState: string = '';
  @State leadPaneFraction: number = 0.5;
  @State private widthVp: number = ORCA_DETAIL_MIN_WIDTH;
  @State private dividerPreviewWidth: number = -1;
  @Prop compactDetail: boolean = false;
  onCompactBack?: () => void;
  private mounted: boolean = false;
  private epoch: number = -1;
  private readGeneration: number = 0;
  private workerReadActive: boolean = false;
  private workerReadQueued: boolean = false;
  @State private workersNeedingInteraction: string[] = [];
  @State private workerRunning: boolean = false;
  private detachTasks: (() => void) | undefined = undefined;
  private detachWorkers: (() => void) | undefined = undefined;
  private detachStatus: (() => void) | undefined = undefined;
  private detachAuth: (() => void) | undefined = undefined;

  aboutToAppear(): void {
    this.mounted = true;
    const services = AppServices.instance;
    this.epoch = services.auth.sessionEpoch;
    this.detachTasks = services.tasks.onChanged((snapshotChanged: boolean) => {
      this.updateRole();
      this.syncWorkerActivity();
      if (snapshotChanged) this.syncSideMembership();
      this.syncSideActivity();
    });
    this.detachAuth = services.auth.onChanged(() => this.updateRole());
    this.detachWorkers = services.orca.onChanged((device: string, lead: string): void => {
      if (device === this.paneDeviceId && lead === this.paneSessionId) {
        void this.refreshWorkers();
      }
    });
    this.detachStatus = services.onStatus((status: string): void => {
      if (status === 'online') void this.refreshWorkers();
      else if (status === 'stopped') this.updateRole();
    });
    this.registerBack?.((): boolean => this.closeCollaborationWorkerSheet()
      || (this.workerVisible() && !!this.workerComposerBack?.())
      || (!!this.partnerKind() && !!this.partnerComposerBack?.())
      || (this.aux.content === 'side' && !!this.sideComposerBack?.())
      || ((this.leadVisible() || this.aux.content === 'composer') && !!this.leadComposerBack?.())
      || this.handleFolderBack() || this.returnToLead());
    this.syncSideActivity();
    this.updateRole();
    this.syncWorkerActivity();
    this.restoreSplitPresentation();
    this.registerSplitDetail?.(this);
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.releaseTopic?.();
    this.readGeneration += 1;
    this.detachTasks?.();
    this.detachWorkers?.();
    this.detachStatus?.();
    this.detachAuth?.();
    this.registerBack?.(undefined);
    this.registerSplitDetail?.(undefined);
  }

  captureSplitPresentation(): TaskSplitDetailPresentation {
    const snapshot = new PartnerPresentation();
    snapshot.readingVisit = this.paneMessageRevision;
    snapshot.panel = this.aux.content;
    snapshot.folder = this.folder;
    snapshot.partnerKind = this.partnerKind();
    snapshot.topicId = this.topicId;
    snapshot.workspaceKey = this.workspaceKey;
    snapshot.sideId = this.sideId;
    snapshot.sideIds = this.sideIds.slice();
    snapshot.sideOpen = this.aux.content === 'side';
    snapshot.sideMessage = this.sideContent?.splitReadingMessage() ?? '';
    snapshot.supportsChildId = this.supportsChildId;
    snapshot.accountEpoch = this.epoch;
    snapshot.deviceId = this.paneDeviceId;
    snapshot.sessionId = this.paneSessionId;
    snapshot.workerId = this.selected[0]?.id ?? '';
    snapshot.workerPaneOpen = this.workerVisible();
    snapshot.workerExpanded = this.workerVisible() && this.aux.expanded;
    snapshot.leadPaneFraction = this.leadPaneFraction;
    snapshot.leadMessageClientId = this.leadContent?.splitReadingMessage() ?? this.paneMessageClientId;
    snapshot.workerMessageClientId = this.workerContent?.splitReadingMessage() ?? '';
    if (this.leadVisible()) this.leadContent?.captureSplitFocus(snapshot, 'lead-composer');
    if (this.workerVisible()) this.workerContent?.captureSplitFocus(snapshot, 'worker-composer');
    return snapshot;
  }

  splitDraftRevision(): string {
    return JSON.stringify([this.leadContent?.splitDraftRevision(), this.selected[0]?.id,
      this.workerContent?.splitDraftRevision(), this.sideId, this.sideContent?.splitDraftRevision(),
      this.topicId, this.workspaceKey, this.partnerContent?.splitDraftRevision()]);
  }

  async flushSplitDrafts(epoch: number): Promise<void> {
    await Promise.all([this.leadContent?.flushDraftForSplit(epoch), this.workerContent?.flushDraftForSplit(epoch),
      this.sideContent?.flushDraftForSplit(epoch), this.partnerContent?.flushDraftForSplit(epoch)]);
  }

  private takeSplitMessage(pane: string, id: string): string {
    const snapshot = this.initialPresentation;
    if (!snapshot || snapshot.readingVisit !== this.paneMessageRevision) return '';
    if (pane === 'side' && snapshot.sideId === id) return snapshot.sideMessage;
    if (pane === 'worker' && snapshot.workerId === id) return snapshot.workerMessageClientId;
    return pane === 'lead' ? snapshot.leadMessageClientId : '';
  }

  private restoreSplitPresentation(): void {
    const snapshot = taskSplitPresentationFor(this.initialPresentation, AppServices.instance.auth.sessionEpoch,
      this.paneDeviceId, this.paneSessionId);
    if (!this.mounted || !this.paneActive || snapshot === undefined || snapshot === this.adoptedPresentation ||
      this.epoch !== snapshot.accountEpoch) return;
    if ((snapshot.workerPaneOpen || snapshot.workerId.length > 0) && this.role !== 'lead') return;
    this.adoptedPresentation = snapshot;
    const partner = snapshot as PartnerPresentation;
    this.folder = partner.folder;
    this.topicId = partner.topicId;
    this.workspaceKey = partner.workspaceKey;
    this.sideId = snapshot.sideId;
    this.sideIds = snapshot.sideIds.slice();
    this.supportsChildId = snapshot.supportsChildId;
    this.setAux(snapshot.sideOpen ? new TaskAuxPaneState('side')
      : snapshot.workerPaneOpen ? new TaskAuxPaneState('workers', snapshot.workerExpanded && this.allowSideBySide)
      : new TaskAuxPaneState(snapshot.panel), false);
    this.syncSideActivity();
    this.restoredPresentation = snapshot;
    this.pendingPartner = partner.partnerKind;
    if (this.pendingPartner === 'topics' ? !!this.topicBot : this.pendingPartner === 'workspace' && !!this.partnerOwner) {
      this.restorePartner();
    }
    this.leadPaneFraction = Number.isFinite(snapshot.leadPaneFraction)
      ? Math.max(0, Math.min(1, snapshot.leadPaneFraction)) : 0.5;
    if (this.role === 'lead') {
      this.pendingWorkerId = snapshot.workerId;
      if (this.loadState === 'ready') this.reconcileWorkerSelection(this.workers);
    }
  }

  private applyWorkerPaneIntentChange(change: WorkerPaneIntentChange): void {
    this.closeCollaborationWorkerSheet();
    const intent = workerPaneIntentAfterChange(change, this.workerVisible(), this.aux.expanded);
    if (change === 'task' || (this.workerVisible() && !intent.open)) this.setAux(new TaskAuxPaneState(), false);
  }

  private taskChanged(): void {
    this.backgroundTasks = new BackgroundTaskLists();
    this.restoredPresentation = undefined;
    this.pendingWorkerId = '';
    this.applyWorkerPaneIntentChange('task');
    this.partnerRequest++;
    this.pendingPartner = '';
    this.partnerOwner = '';
    this.topicBot = '';
    this.topics = [];
    this.topicTabs = [];
    this.topicTabCache.clear();
    this.topicId = '';
    this.workspaceKey = '';
    this.sideId = '';
    this.sideIds = [];
    this.supportsChildId = false;
    this.syncSideActivity();
    this.readGeneration += 1;
    this.workers = [];
    this.workerRunning = false;
    this.selected = [];
    this.loadState = '';
    if (this.mounted && !this.updateRole()) void this.refreshWorkers();
  }

  private activationChanged(): void {
    if (!this.mounted) return;
    if (!this.paneActive) {
      this.partnerRequest++;
      if (this.aux.content === 'topics') {
        this.releaseTopic?.();
        this.pendingPartner = 'topics';
        this.topicTabs = [];
      }
      this.readGeneration += 1;
      this.applyWorkerPaneIntentChange('inactive');
    } else {
      if (!this.updateRole()) void this.refreshWorkers();
      this.restoreSplitPresentation();
      if (this.pendingPartner === 'topics' && this.topicBot) this.restorePartner();
      this.onAuxPaneChange?.(!!this.aux.content, this.aux.expanded);
    }
  }

  private updateRole(): boolean {
    const services = AppServices.instance;
    const current = this.epoch === services.auth.sessionEpoch
      ? services.tasks.getSessions(this.paneDeviceId).find((s: RemoteSession) => s.id === this.paneSessionId)
      : undefined;
    const nextRole = current?.orcaRole ?? '';
    if (nextRole === this.role) return false;
    this.role = nextRole;
    this.applyWorkerPaneIntentChange('role');
    this.readGeneration += 1;
    this.workers = [];
    this.loadState = '';
    this.selected = [];
    if (nextRole === 'lead') {
      this.restoreSplitPresentation();
      void this.refreshWorkers();
    }
    return true;
  }

  private async refreshWorkers(): Promise<void> {
    if (!this.mounted || !this.paneActive || this.role !== 'lead') return;
    if (this.workerReadActive) {
      this.workerReadQueued = true;
      return;
    }
    this.workerReadActive = true;
    const generation = ++this.readGeneration;
    this.loadState = 'loading';
    const services = AppServices.instance;
    try {
      const workers = await services.orca.list(this.paneDeviceId, this.paneSessionId, this.epoch);
      if (generation !== this.readGeneration || this.epoch !== services.auth.sessionEpoch) return;
      this.workers = workers;
      this.syncWorkerActivity();
      this.loadState = 'ready';
      this.reconcileWorkerSelection(workers);
    } catch (_error) {
      if (generation === this.readGeneration && this.epoch === services.auth.sessionEpoch) this.loadState = 'error';
    } finally {
      this.workerReadActive = false;
      if (this.workerReadQueued) {
        this.workerReadQueued = false;
        void this.refreshWorkers();
      }
    }
  }

  private reconcileWorkerSelection(workers: OrcaWorker[]): void {
    const orca = AppServices.instance.orca;
    const current = this.selected[0];
    const remembered = orca.selection(this.paneDeviceId, this.paneSessionId);
    const preferred = this.pendingWorkerId;
    this.pendingWorkerId = '';
    const retained = workers.find((w: OrcaWorker) => w.id === preferred)
      ?? workers.find((w: OrcaWorker) => w.id === current?.id)
      ?? workers.find((w: OrcaWorker) => w.id === remembered?.id);
    // 预读不替尚未打开的面板选默认项。面板真正显示时才按最新列表选择。
    const worker = retained ?? (this.workerVisible()
      ? workers.find((w: OrcaWorker) => w.status === 'running') ?? workers[0]
      : undefined);
    this.selected = worker ? [worker] : [];
    orca.select(this.paneDeviceId, this.paneSessionId, worker);
  }

  private syncVisibleWorkerSelection(): void {
    if (this.workerVisible() && this.selected.length === 0 && this.workers.length > 0) {
      this.reconcileWorkerSelection(this.workers);
    }
  }

  private layoutChanged(): void {
    if (!this.allowSideBySide && this.aux.expanded) this.setAux(this.aux.back());
    this.syncVisibleWorkerSelection();
  }

  private sideBySide(): boolean {
    return !!this.aux.content && this.allowSideBySide && !this.aux.expanded;
  }

  private auxPaneSurface(): Resource {
    return this.sideBySide()
      ? $r('app.color.task_worker_surface') : $r('app.color.task_detail_surface');
  }

  private workerVisible(): boolean {
    return this.aux.content === 'workers';
  }

  private leadVisible(): boolean {
    return !this.aux.content || (this.allowSideBySide && !this.aux.expanded);
  }

  private setAux(next: TaskAuxPaneState, userAction: boolean = true): void {
    if (userAction && next.content !== this.aux.content && this.leadContent &&
      (this.aux.content === 'composer' || next.content === 'composer')) {
      const previous = this.aux;
      this.leadContent.prepareComposerMove(previous.content, next.content, (): void => {
        if (this.paneActive && this.aux === previous) this.setAux(next, false);
      });
      return;
    }
    if (this.aux.content === next.content && this.aux.expanded === next.expanded) return;
    this.closeCollaborationWorkerSheet();
    if (this.aux.content !== 'composer' || next.content !== 'composer') this.getUIContext().getFocusController().clearFocus();
    if (this.aux.content !== next.content) {
      if (this.aux.content === 'topics') this.releaseTopic?.();
      if (next.content === 'background') void this.leadContent?.loadBackgroundTasks();
      if (rememberTaskPanel(next.content)) {
        lastTaskPanels.set(JSON.stringify([this.epoch, this.paneDeviceId, this.paneSessionId]), next.content);
      }
      this.panelMenuOpen = false;
      this.sessionsMenuOpen = false;
      this.pendingPartner = '';
      this.partnerRequest++;
    }
    this.aux = next;
    this.onAuxPaneChange?.(!!next.content, next.expanded);
  }

  private expandAux(): void {
    uiAnimateState(this.getUIContext(), () => this.setAux(new TaskAuxPaneState(this.aux.content, true)));
  }

  private handleFolderBack(): boolean {
    if (this.aux.content !== 'folder') return false;
    if (this.panelMenuOpen) this.panelMenuOpen = false;
    else this.folderBack?.();
    return true;
  }

  private returnToLead(): boolean {
    if (!this.aux.content) return false;
    this.setAux(this.aux.back());
    return true;
  }

  private selectWorker(workerId: string): void {
    const worker = this.workers.find((w: OrcaWorker) => w.id === workerId);
    if (!worker || this.selected[0]?.id === worker.id) return;
    this.getUIContext().getFocusController().clearFocus();
    this.selected = [worker];
    AppServices.instance.orca.select(this.paneDeviceId, this.paneSessionId, worker);
  }

  private openDispatchedWorker(id: string): void {
    if (this.role !== 'lead') return;
    this.setAux(new TaskAuxPaneState('workers'));
    this.selectWorker(id);
  }

  private teamWorkerListed(target: OrcaWorker): boolean {
    if (this.role === 'lead' && orcaListedMember(this.workers, target) !== undefined) return true;
    void this.refreshWorkers();
    uiToast(this.getUIContext(), this.label('v160_task_removed'));
    return false;
  }

  private openTeamWorker(target: OrcaWorker, model: boolean): boolean {
    if (!this.teamWorkerListed(target)) return false;
    const open = (): void => {
      this.openDispatchedWorker(target.id);
      if (!model) return;
      this.pendingModelWorker = this.workerKey(target.deviceId, target.sessionId);
      this.showPendingWorkerModel();
    };
    if (this.aux.content !== 'composer') {
      open();
      return true;
    }
    this.leadContent?.prepareComposerMove('composer', 'workers', (): void => {
      if (this.aux.content !== 'composer' || !this.paneActive || !this.teamWorkerListed(target)) return;
      this.setAux(new TaskAuxPaneState('workers'), false);
      open();
    });
    return true;
  }

  private workerKey(device: string, session: string): string {
    return JSON.stringify([device, session]);
  }

  private showPendingWorkerModel(): void {
    const content = this.workerContent;
    if (content === undefined || !this.pendingModelWorker
      || this.workerKey(content.paneDeviceId, content.paneSessionId) !== this.pendingModelWorker) return;
    this.pendingModelWorker = '';
    content.requestModelPicker();
  }

  private openWorkers(): void {
    if (this.role !== 'lead') return;
    this.setAux(this.aux.toggle('workers'));
    if (!this.workerVisible()) return;
    if (!this.allowSideBySide && this.loadState !== 'loading') void this.refreshWorkers();
    this.syncVisibleWorkerSelection();
  }

  private label(name: string, ...args: Array<string | number>): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name, ...args);
  }

  private summary(): string {
    if (this.loadState === 'loading' && this.workers.length === 0) return this.label('v138_workers_loading');
    if (this.loadState === 'error' && this.workers.length === 0) return this.label('v138_workers_error');
    const running = this.workers.filter((worker: OrcaWorker) => worker.status === 'running').length;
    return this.label('v138_workers_summary', this.workers.length, running);
  }

  private partnerKind(): string {
    return this.aux.content === 'topics' || this.aux.content === 'workspace' ? this.aux.content : '';
  }

  private collaborationRows(): PartnerPanelRow[] {
    return this.partnerOwner ? this.partnerRows.filter((row: PartnerPanelRow): boolean => row.owner === this.partnerOwner) : [];
  }

  private workspaceChanged(): void {
    if (this.aux.content === 'workspace' && !this.pendingPartner && !this.collaborationRows().length) this.setAux(new TaskAuxPaneState());
  }

  private restorePartner(): void {
    const kind = this.pendingPartner;
    this.pendingPartner = '';
    void this.selectPartner(kind, undefined, true);
  }

  private partnerAvailable(kind: string): boolean {
    return kind === 'topics' ? this.topics.length > 0 : this.collaborationRows().length > 0;
  }

  private async syncPartnerScope(owner: string, bot: string): Promise<void> {
    if (this.partnerOwner === owner && this.topicBot === bot) return;
    this.partnerOwner = owner;
    this.topicBot = bot;
    this.workspaceChanged();
    this.topics = [];
    if (this.pendingPartner === 'workspace' && owner) this.restorePartner();
    if (!bot) {
      if (this.aux.content === 'topics' && !this.pendingPartner) this.setAux(new TaskAuxPaneState());
      return;
    }
    if (this.pendingPartner === 'topics' && this.paneActive) {
      this.restorePartner();
      return;
    }
    try {
      const topics = await AppServices.instance.teammateRoster.topicIndex(this.paneDeviceId, bot, this.paneSessionId);
      if (!this.mounted || this.topicBot !== bot || this.partnerOwner !== owner) return;
      this.topics = topics ?? [];
    } catch (_) {
      if (this.topicBot === bot && this.mounted) this.topics = [];
    }
  }

  private partnerTabs(): PartnerPanelRow[] {
    return this.aux.content === 'topics' ? this.topicTabs : this.collaborationRows();
  }

  private partnerSelection(): PartnerPanelRow[] {
    const rows = this.partnerTabs();
    if (!rows.length) return [];
    const selected = rows.find((row: PartnerPanelRow): boolean => this.aux.content === 'topics'
      ? row.sessionId === this.topicId : JSON.stringify([row.deviceId, row.sessionId]) === this.workspaceKey);
    return [selected ?? rows[0]];
  }

  private async selectPartner(kind: string, row?: PartnerPanelRow, restoring: boolean = false): Promise<void> {
    if (!restoring && !row && this.aux.content === kind) {
      this.setAux(this.aux.toggle(kind));
      return;
    }
    const request = ++this.partnerRequest;
    if (kind === 'topics') {
      const device = this.paneDeviceId;
      const app = AppServices.instance;
      const bot = this.topicBot;
      const current = (): boolean => this.mounted && this.paneActive && this.epoch === app.auth.sessionEpoch &&
        this.partnerRequest === request && this.topicBot === bot;
      if (row && row.sessionId === this.topicId) return;
      let topics = this.topics;
      try {
        if (!row) {
          topics = await app.teammateRoster.topicIndex(device, bot, this.paneSessionId) ?? [];
          if (!current()) return;
          this.topics = topics;
        }
        const topic = topics.find((item: CompanionTopic): boolean => item.sessionId === (row?.sessionId ?? this.topicId)) ?? topics[0];
        if (!topic) {
          if (restoring) this.setAux(new TaskAuxPaneState());
          return;
        }
        await app.teammateRoster.verifyTopic(device, topic);
        if (!current()) return;
        this.releaseTopic?.();
        app.teammateRoster.enterTopic(device, topic);
        this.releaseTopic = (): void => {
          if (app.teammateRoster.topic(device, topic.sessionId) === topic) {
            app.teammateRoster.leaveTopic(device, topic.sessionId);
          }
          this.releaseTopic = undefined;
        };
        this.topicId = topic.sessionId;
      } catch (_) {
        if (current()) {
          uiToast(this.getUIContext(), this.label('link162_openFailed'));
          if (restoring) this.setAux(new TaskAuxPaneState());
        }
        return;
      }
      if (!row) {
        this.topicTabs = topics.map((item: CompanionTopic): PartnerPanelRow => {
          const cached = this.topicTabCache.get(item.sessionId);
          if (cached) return cached;
          const tab = new PartnerPanelRow();
          tab.deviceId = device;
          tab.sessionId = item.sessionId;
          tab.title = app.tasks.findSessionById(item.sessionId, device)?.title ?? '';
          this.topicTabCache.set(item.sessionId, tab);
          if (!tab.title) void this.loadTopicTitle(tab);
          return tab;
        });
      }
    } else {
      const rows = this.collaborationRows();
      const selected = row ?? rows.find((item: PartnerPanelRow): boolean =>
        JSON.stringify([item.deviceId, item.sessionId]) === this.workspaceKey) ?? rows[0];
      if (!selected) {
        if (restoring) this.setAux(new TaskAuxPaneState());
        return;
      }
      this.workspaceKey = JSON.stringify([selected.deviceId, selected.sessionId]);
    }
    if (this.aux.content !== kind) this.setAux(new TaskAuxPaneState(kind));
  }

  private async loadTopicTitle(tab: PartnerPanelRow): Promise<void> {
    let session: RemoteSession | undefined;
    try {
      session = await AppServices.instance.tasks.loadSession(tab.deviceId, tab.sessionId, 'bot');
    } catch (_) {
      return;
    }
    if (!this.mounted || session?.status !== 'active') return;
    tab.title = session.title;
    if (this.topicTabs.includes(tab)) this.topicTabs = this.topicTabs.slice();
  }

  private syncSideMembership(): void {
    const tasks = AppServices.instance.tasks;
    const ids = this.sideIds.filter((id: string): boolean => {
      const row = tasks.findSessionById(id, this.paneDeviceId);
      return row?.source === 'side-chat' && row.parentSessionId === this.paneSessionId
        && row.status === 'active';
    });
    if (ids.length === this.sideIds.length) return;
    this.sideIds = ids;
    if (!ids.includes(this.sideId)) {
      this.sideId = ids[0] ?? '';
      if (this.aux.content === 'side') this.setAux(new TaskAuxPaneState());
    }
  }

  private syncSideActivity(): void {
    const tasks = AppServices.instance.tasks;
    const parent = tasks.findSessionById(this.paneSessionId, this.paneDeviceId);
    this.rootPath = parent?.workingDir ?? '';
    this.sideEligible = !!parent && canUseSideChats(parent, this.paneDeviceId) && parent.source !== 'side-chat';
    this.parentActive = parent?.status === 'active';
    this.sideRunning = this.sideIds.some((id: string): boolean =>
      tasks.getLiveActivity(id, this.paneDeviceId)?.phase === 'running');
  }

  private receiveSideChats(rows: RemoteSession[], supportsId: boolean): void {
    this.supportsChildId = supportsId;
    this.sideIds = mergeVisibleSideChats(rows, AppServices.instance.tasks.getSessions(this.paneDeviceId),
      this.paneSessionId).map((row: RemoteSession): string => row.id);
    if (!this.sideIds.includes(this.sideId)) {
      this.sideId = this.sideIds[0] ?? '';
    }
    this.syncSideActivity();
  }

  private showSideChat(id: string, supportsId?: boolean): void {
    if (supportsId !== undefined) this.supportsChildId = supportsId;
    if (!id) {
      this.sideId = this.sideId || this.sideIds[0];
      this.setAux(this.aux.toggle('side'));
      return;
    }
    if (!this.sideIds.includes(id)) this.sideIds = this.sideIds.concat([id]);
    if (id !== this.sideId) this.getUIContext().getFocusController().clearFocus();
    this.sideId = id;
    if (this.aux.content !== 'side') this.setAux(new TaskAuxPaneState('side'));
    this.syncSideActivity();
  }

  private sideClosed(id: string): void {
    this.sideIds = this.sideIds.filter((other: string): boolean => other !== id);
    this.sideId = this.sideIds[0] ?? '';
    this.setAux(new TaskAuxPaneState());
    this.syncSideActivity();
  }

  private syncWorkerActivity(): void {
    const services = AppServices.instance;
    const lead = services.tasks.findSessionById(this.paneSessionId, this.paneDeviceId);
    this.workerRunning = this.epoch === services.auth.sessionEpoch && lead !== undefined
      && services.tasks.isOrcaLeadRunning(lead, this.paneDeviceId, services.tasks.orcaRunningLeadKeys());
    const pending = this.workers.filter((worker: OrcaWorker) =>
      AppServices.instance.tasks.getLiveActivity(worker.sessionId, worker.deviceId)?.phase === 'needs-interaction')
      .map((worker: OrcaWorker) => worker.id);
    if (pending.length !== this.workersNeedingInteraction.length
      || pending.some((id: string, index: number) => id !== this.workersNeedingInteraction[index])) {
      this.workersNeedingInteraction = pending;
    }
  }

  private workerStatus(worker: OrcaWorker): string {
    return this.label(orcaWorkerStatusKey(worker, this.workersNeedingInteraction.includes(worker.id)));
  }

  private workerPanelName(worker: OrcaWorker): string {
    return worker.displayName.trim() || worker.name.trim() || this.label('v138_worker');
  }

  private createWorkerFromPanel(): void {
    const lead = this.leadContent;
    if (lead === undefined || workerSheetTarget(true, this.paneActive && this.workerVisible() && lead.canOpenWorkerSheet()) !== 'worker') return;
    if (this.collaborationWorkerSheet !== undefined) return;
    lead.settleShownCreations();
    const serial = ++this.workerSheetSerial;
    this.collaborationWorkerSheet = this.collaborationWorkerBinding(lead, serial);
  }

  private collaborationWorkerBinding(lead: TaskPageContent, serial: number): WorkerSheetBinding {
    return lead.workerSheetBinding((): void => {
      if (serial === this.workerSheetSerial) this.closeCollaborationWorkerSheet();
    }, (): boolean => serial === this.workerSheetSerial && this.paneActive && this.workerVisible());
  }

  private refreshCollaborationWorkerSheet(): void {
    if (this.collaborationWorkerSheet !== undefined && this.leadContent !== undefined) {
      this.collaborationWorkerSheet = this.collaborationWorkerBinding(this.leadContent, this.workerSheetSerial);
    }
  }

  private closeCollaborationWorkerSheet(): boolean {
    if (this.collaborationWorkerSheet === undefined) return false;
    this.workerSheetSerial += 1;
    this.collaborationWorkerSheet = undefined;
    return true;
  }

  private workspaceRunning(): boolean {
    return this.collaborationRows().some((row: PartnerPanelRow): boolean => row.status === 'running');
  }

  private panelEntries(): PanelEntry[] {
    const entries: PanelEntry[] = [];
    if (this.role === 'lead') entries.push(new PanelEntry('workers', this.label('v138_collaboration_mode'),
      $r('sys.symbol.person_line_turn_down_right_person'), (): void => this.openWorkers()));
    if (this.sideIds.length || (this.parentActive && this.sideEligible)) entries.push(new PanelEntry('side',
      this.label('v142_side_title'), $r('sys.symbol.ellipsis_message'), (): void => {
        if (this.sideIds.length) this.showSideChat('');
        else this.setAux(new TaskAuxPaneState('side'));
      }));
    if (this.aux.content === 'folder' || AppServices.instance.canReadWorkdir(this.paneDeviceId, this.rootPath)) entries.push(new PanelEntry('folder',
      this.label('task_detail_folder'), $r('sys.symbol.folder'), (): void => this.leadContent?.showProjectActions()));
    entries.push(new PanelEntry('background', this.label('v163_bg_task'), $r('sys.symbol.clock_arrow_2_circlepath'),
      (): void => this.setAux(new TaskAuxPaneState('background')), (): void => this.backgroundPanel()));
    entries.push(new PanelEntry('composer', this.label('v163_composer_fullscreen'), $r('sys.symbol.square_and_pencil'),
      (): void => this.setAux(new TaskAuxPaneState('composer')), this.leadReady ? this.leadContent?.fullScreenEditor : undefined));
    if (this.partnerAvailable('workspace')) entries.push(new PanelEntry('workspace', this.label('v151_partner_task_workspace'),
      $r('sys.symbol.person_2'), (): void => { void this.selectPartner('workspace'); }));
    if (this.partnerAvailable('topics')) entries.push(new PanelEntry('topics', this.label('link162_indexTitle'),
      $r('sys.symbol.list_bullet'), (): void => { void this.selectPartner('topics'); }));
    return entries;
  }

  private togglePanel(): void {
    if (this.aux.content) {
      this.setAux(new TaskAuxPaneState());
      return;
    }
    const entries = this.panelEntries();
    const kind = defaultTaskPanel({
      previous: lastTaskPanels.get(JSON.stringify([this.epoch, this.paneDeviceId, this.paneSessionId])) ?? '',
      available: entries.filter((item: PanelEntry): boolean => (item.kind !== 'workers' || this.workerRunning || !!this.workers.length)
        && (item.kind !== 'side' || !!this.sideIds.length)).map((item: PanelEntry): string => item.kind),
      team: this.partnerOwner ? 'workspace' : 'workers',
      teamRunning: this.partnerOwner ? this.workspaceRunning() : this.workerRunning,
      sideRunning: this.sideRunning, backgroundRunning: hasRunningBackgroundTasks(this.backgroundTasks),
    });
    const entry = entries.find((item: PanelEntry): boolean => item.kind === kind);
    if (entry) entry.open();
    else this.setAux(new TaskAuxPaneState('features'));
  }

  private openFolder(device: string, root: string, path: string, file: string): void {
    this.folder = new FolderTarget(device || this.paneDeviceId, root, path, file);
    this.setAux(new TaskAuxPaneState('folder'));
  }

  private panelSessions(): PanelEntry[] {
    if (this.workerVisible()) return this.workers.map((worker: OrcaWorker): PanelEntry =>
      new PanelEntry(worker.id, this.workerPanelName(worker), $r('sys.symbol.person_2'),
        (): void => this.selectWorker(worker.id), undefined, this.workerStatus(worker)));
    if (this.aux.content === 'side') return this.sideIds.map((id: string, index: number): PanelEntry =>
      new PanelEntry(id, this.sideIds.length === 1 ? this.label('v142_side_title') :
        this.label('v163_side_item', index + 1), $r('sys.symbol.ellipsis_message'), (): void => this.showSideChat(id)));
    if (this.partnerKind()) return this.partnerTabs().map((row: PartnerPanelRow): PanelEntry =>
      new PanelEntry(JSON.stringify([row.deviceId, row.sessionId]), row.title || this.label('link162_indexTitle'),
        $r('sys.symbol.person_2'), (): void => { void this.selectPartner(this.partnerKind(), row); }));
    return [];
  }

  private activeSessionKey(): string {
    if (this.workerVisible()) return this.selected[0]?.id ?? '';
    if (this.aux.content === 'side') return this.sideId;
    if (!this.partnerKind()) return '';
    const row = this.partnerSelection()[0];
    return JSON.stringify([row?.deviceId, row?.sessionId]);
  }

  private currentPanel(): PanelEntry | undefined {
    return this.panelEntries().find((entry: PanelEntry): boolean => entry.kind === this.aux.content);
  }

  private panelTitle(): string {
    const key = this.activeSessionKey();
    return this.panelSessions().find((entry: PanelEntry): boolean => entry.kind === key)?.title
      || this.currentPanel()?.title || this.label('v163_panel');
  }

  @Builder
  sessionChoices() {
    Menu() {
      ForEach(this.panelSessions(), (entry: PanelEntry) => {
        MenuItem({ symbolStartIcon: new SymbolGlyphModifier(entry.glyph), content: entry.title,
          labelInfo: entry.detail || undefined })
          .selectIcon(true).selected(entry.kind === this.activeSessionKey())
          .onClick(() => { this.sessionsMenuOpen = false; entry.open(); })
      }, (entry: PanelEntry): string => JSON.stringify([entry.kind, entry.title, entry.detail, this.activeSessionKey()]))
    }
  }

  @Builder
  panelChoices() {
    Menu() {
      MenuItemGroup() {
        ForEach(this.panelEntries(), (entry: PanelEntry) => {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier(entry.glyph), content: entry.title })
            .selectIcon(true).selected(entry.kind === this.aux.content)
            .onClick(() => {
              this.panelMenuOpen = false;
              if (entry.kind === this.aux.content) return;
              if (this.aux.content === 'composer') {
                this.leadContent?.prepareComposerMove('composer', entry.kind, (): void => {
                  if (this.aux.content !== 'composer' || !this.paneActive) return;
                  this.setAux(new TaskAuxPaneState('features'), false);
                  entry.open();
                });
              } else entry.open();
            })
        }, (entry: PanelEntry): string => JSON.stringify([entry.kind, this.aux.content]))
      }
      if (this.workerVisible()) {
        MenuItemGroup() {
          MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.plus')),
            content: $r('app.string.v143_ui_worker_create_title') }).selectIcon(true).selected(false)
            .onClick(() => { this.panelMenuOpen = false; this.createWorkerFromPanel(); })
        }
      } else if (this.aux.content === 'side') {
        MenuItemGroup() {
          if (this.parentActive) {
            MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.plus')),
              content: $r('app.string.v142_side_create') }).selectIcon(true).selected(false)
              .onClick(() => { this.panelMenuOpen = false; this.newPanelSide(); })
          }
          if (this.sideId) {
            MenuItem({ symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.xmark')),
              content: $r('app.string.v142_side_close') }).selectIcon(true).selected(false)
              .onClick(() => { this.panelMenuOpen = false; this.sideContent?.closePanelSide(); })
          }
        }
      }
    }
  }

  private newPanelSide(): void {
    void (this.sideId ? this.sideContent : this.leadContent)?.createSideChat();
  }

  @Builder
  panelSwitch() {
    UiIconButton({ glyph: $r('sys.symbol.arrow_left_arrow_right'), label: this.label('v163_switch_panel'),
      floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, onAction: (): void => { this.panelMenuOpen = true; } })
      .bindMenu(this.panelMenuOpen, this.panelChoices, uiMenuOptions(() => { this.panelMenuOpen = false; }))
  }

  @Builder
  panelHeaderLeading() {
    if (!this.sideBySide()) {
      UiIconButton({ glyph: $r('sys.symbol.chevron_left'), label: this.label('vh_back'),
        floating: true, glassUnderlay: FLOATING_GLASS_LEVEL, onAction: (): void => { this.returnToLead(); } })
    }
  }

  @Builder
  panelHeaderTrailing() {
    if (this.panelSessions().length > 1) {
      UiActionButton({ label: panelExtraLabel(this.panelSessions().length), compact: true,
        onAction: (): void => { this.sessionsMenuOpen = true; } })
        .bindMenu(this.sessionsMenuOpen, this.sessionChoices, uiMenuOptions(() => { this.sessionsMenuOpen = false; }))
    }
    this.panelSwitch()
  }

  @Builder
  panelConversationTitle() {
    Row({ space: UI_SPACE_INLINE }) {
      TaskAuxTypeMark({ glyph: this.currentPanel()?.glyph ?? $r('sys.symbol.open_sidebar') })
      Text(this.panelTitle()).flexShrink(1).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }
  }

  @Builder
  panelConversationHeader() {
    TaskCenteredHeader({
      gap: UI_SPACE_INLINE,
      leading: (): void => this.panelHeaderLeading(),
      title: (): void => this.panelConversationTitle(),
      trailing: (): void => this.panelHeaderTrailing(),
    }).width('100%').clip(false)
  }

  @Builder
  panelHeader() {
    Row({ space: UI_SPACE_INLINE }) {
      this.panelHeaderLeading()
      TaskAuxTypeMark({ glyph: this.currentPanel()?.glyph ?? $r('sys.symbol.open_sidebar') })
      Text(this.panelTitle()).layoutWeight(1).fontSize(UI_FONT_TITLE_S).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      this.panelHeaderTrailing()
    }.width('100%').padding({ left: UI_SPACE_INLINE, right: UI_SPACE_INLINE })
  }

  @Builder
  backgroundPanel() {
    BackgroundTasksPanel({ lists: this.backgroundTasks })
  }

  @Builder
  folderMark() {
    TaskAuxTypeMark({ glyph: $r('sys.symbol.folder') })
  }

  @Builder
  folderPanel() {
    ForEach([this.folder], (target: FolderTarget) => {
      WorkdirBrowser({
        paneGlass: true, panelEmbedded: true, device: target.device, workdir: target.root,
        showPanelBack: !this.sideBySide(),
        registerBack: (handler): void => { this.folderBack = handler; },
        bottomInset: this.paneKeyboardInset > 0 ? 0 : this.folderBottomInset,
        panelMark: (): void => this.folderMark(),
        panelSwitch: (): void => this.panelSwitch(),
        leavePanel: (): void => { this.returnToLead(); },
        initialPath: target.path, initialFile: target.file,
        close: (): void => this.setAux(new TaskAuxPaneState()),
        annotate: (bytes: ArrayBuffer): boolean => {
          const added = target.device === this.paneDeviceId && !!this.leadContent?.attachWorkdirAnnotation(bytes, target.root);
          if (added && !this.allowSideBySide) this.setAux(new TaskAuxPaneState());
          return added;
        },
        reference: (path: string, folder: boolean): void => {
          if (target.device !== this.paneDeviceId) return;
          this.leadContent?.referenceWorkdirItem(path, folder, target.root);
          if (!this.allowSideBySide) this.setAux(new TaskAuxPaneState());
        },
      })
    }, (target: FolderTarget): string => JSON.stringify(target))
  }

  private panelSystemBarStyle(): window.SystemBarStyle {
    return { statusBarContentColor: statusBarForeground(this.systemBarColorMode) };
  }

  @Builder
  standalonePanel() {
    // 有会话时 TaskPageContent 的 HDS 标题栏会直接绑定该 Worker 的消息 Scroller。
    HdsNavigation() {
      Column() {
        if (this.aux.content === 'features') {
          Scroll() {
            Column() {
              ForEach(this.panelEntries(), (entry: PanelEntry) => {
                UiListRow({ label: entry.title, showChevron: true, onRowClick: entry.open })
              }, (entry: PanelEntry): string => entry.kind)
            }.width('100%').padding(UI_SPACE_PAGE)
          }.width('100%').height('100%').align(Alignment.Top)
        } else if (this.currentPanel()?.body) {
          ForEach([this.aux.content], (kind: string) => {
            PanelBody({ content: this.currentPanel()?.body })
          }, (kind: string): string => kind)
        } else if (this.aux.content === 'side') {
          UiActionButton({ label: $r('app.string.v142_side_create'), kind: UiActionKind.Primary,
            onAction: (): void => this.newPanelSide() })
        } else if (this.loadState === 'loading' && this.workers.length === 0) {
          Text(this.summary()).fontSize(UI_FONT_SECONDARY).fontColor($r('app.color.text_secondary'))
        } else if (this.loadState === 'error' && this.workers.length === 0) {
          UiInlineError({ message: this.summary(), actionLabel: this.label('v138_workers_retry'),
            onAction: (): void => { void this.refreshWorkers(); } })
        } else if (this.role === 'lead' && this.workers.length === 0 && this.loadState !== 'loading') {
          UiActionButton({ label: this.label('v143_ui_worker_create_title'), kind: UiActionKind.Primary,
            onAction: (): void => this.createWorkerFromPanel() })
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .titleBar({
      enableComponentSafeArea: true,
      style: {
        scrollEffectOpts: {
          // 多栏并排时始终保持玻璃态：滚动前透明会透出页面白底，与已滚动的相邻栏产生色差。
          enableScrollEffect: false,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(20),
        },
        blurStrategy: BlurStrategy.ADAPTIVE,
        thermoCtrl: true,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE,
        },
      },
      content: {
        title: { mainTitle: '' },
        stackBuilder: (): void => this.panelHeader(),
      },
    })
    .hideBackButton(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .systemBarStyle(this.panelSystemBarStyle(), this.panelSystemBarStyle())
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  primaryContent() {
    TaskPageContent({
      paneDeviceId: this.paneDeviceId, paneSessionId: this.paneSessionId,
      paneMessageClientId: this.paneMessageClientId, paneMessageRevision: this.paneMessageRevision,
      takeSplitMessage: (): string => this.takeSplitMessage('lead', this.paneSessionId),
      archiveSelected: this.archiveSelected, archiveUndoInList: this.archiveUndoInList,
      paneActive: this.paneActive && (this.leadVisible() || this.aux.content === 'composer' || this.aux.content === 'background'
        || this.collaborationWorkerSheet !== undefined || (this.aux.content === 'side' && !this.sideId)),
      onWorkerSheetCatalogChanged: (): void => this.refreshCollaborationWorkerSheet(),
      standaloneDetail: this.onBack !== undefined && !this.sideBySide(),
      splitConversationPane: this.sideBySide(),
      compactDetail: this.compactDetail,
      onDetailBack: this.onBack ?? this.onCompactBack,
      onCompanionDeleted: this.onCompanionDeleted,
      panelOpen: !!this.aux.content, panelRunning: this.workerRunning || this.sideRunning || hasRunningBackgroundTasks(this.backgroundTasks) || this.workspaceRunning(),
      onBackgroundTasks: (lists: BackgroundTaskLists): void => { this.backgroundTasks = lists; },
      fullScreenInput: this.aux.content === 'composer',
      onOpenFullScreen: (): void => this.setAux(new TaskAuxPaneState('composer')),
      onFullScreenSent: (): void => this.setAux(new TaskAuxPaneState(), false),
      onStartupPositioned: this.onStartupPositioned,
      passiveRestore: this.passiveRestore, onReadingInteraction: this.onReadingInteraction,
      showListToggle: this.showListToggle, onPanel: (): void => this.togglePanel(),
      onFolder: (device: string, root: string, path: string, file: string): void => this.openFolder(device, root, path, file),
      onPartnerScope: (owner: string, bot: string): void => { void this.syncPartnerScope(owner, bot); },
      sideChatIds: this.sideIds,
      onSideList: (rows: RemoteSession[], supportsId: boolean): void => this.receiveSideChats(rows, supportsId),
      onShowSide: (id: string, supportsId?: boolean): void => this.showSideChat(id, supportsId),
      registerComposerBack: (handler): void => { this.leadComposerBack = handler; },
      registerSplitContent: (content: TaskPageContent | undefined): void => {
        this.leadContent = content;
        this.leadReady = content !== undefined;
      },
      splitFocus: this.restoredPresentation?.focus === 'lead-composer' && this.leadVisible()
        ? this.restoredPresentation : undefined,
      paneComposerBottomInset: this.paneComposerBottomInset, paneKeyboardInset: this.paneKeyboardInset,
      dispatchWorkers: this.workers,
      onOpenDispatchWorker: (id: string): void => this.openDispatchedWorker(id),
      workerLoadState: this.loadState,
      onReloadWorkers: (): void => { void this.refreshWorkers(); },
      onOpenTeamWorker: (worker: OrcaWorker, model: boolean): boolean => this.openTeamWorker(worker, model),
      resolveSourceTask: (target: TaskSourceTarget): TaskSourceTarget =>
        resolveWorkerTaskSource(target, this.paneDeviceId, this.workers),
    })
      .width('100%').height('100%')
  }

  @Builder
  auxiliaryContent() {
    Stack() {
      if (this.aux.content === 'folder') {
        this.folderPanel()
      } else if (this.aux.content === 'features' || !!this.currentPanel()?.body || (this.aux.content === 'side' && !this.sideId)) {
        this.standalonePanel()
      }
      if (this.partnerKind()) {
        ForEach(this.partnerSelection(), (row: PartnerPanelRow) => {
          TaskPageContent({
            paneDeviceId: row.deviceId, paneSessionId: row.sessionId,
            paneMessageRevision: this.paneMessageRevision, readingPane: 'partner',
            onFolder: (device: string, root: string, path: string, file: string): void => this.openFolder(device, root, path, file),
            paneActive: this.paneActive, standaloneDetail: !this.sideBySide(), splitConversationPane: this.sideBySide(),
            archiveUndoInList: true, archiveSelected: false, paneSurface: this.auxPaneSurface(),
            collabEmbedded: true, collabHeader: (): void => this.panelConversationHeader(),
            onDetailBack: (): void => { this.returnToLead(); },
            registerComposerBack: (handler): void => { this.partnerComposerBack = handler; },
            registerSplitContent: (content: TaskPageContent | undefined): void => { this.partnerContent = content; },
            paneComposerBottomInset: this.paneComposerBottomInset, paneKeyboardInset: this.paneKeyboardInset,
          }).width('100%').height('100%')
        }, (row: PartnerPanelRow): string => JSON.stringify([this.aux.content, row.deviceId, row.sessionId]))
      }
      if (this.aux.content === 'side' && this.sideId) {
        ForEach([this.sideId], (id: string) => {
          TaskPageContent({
            paneDeviceId: this.paneDeviceId, paneSessionId: id,
            paneMessageRevision: this.paneMessageRevision, readingPane: 'side',
            onFolder: (device: string, root: string, path: string, file: string): void => this.openFolder(device, root, path, file),
            paneActive: this.paneActive, standaloneDetail: !this.sideBySide(), splitConversationPane: this.sideBySide(),
            archiveUndoInList: true, archiveSelected: false,
            paneSurface: this.auxPaneSurface(),
            sideParentId: this.paneSessionId, collabEmbedded: true, collabHeader: (): void => this.panelConversationHeader(),
            sideParentSupportsChildId: this.supportsChildId, sideChatIds: this.sideIds,
            onShowSide: (next: string): void => this.showSideChat(next),
            onCloseSide: (closed: string): void => this.sideClosed(closed),
            onDetailBack: (): void => { this.returnToLead(); },
            registerComposerBack: (handler): void => { this.sideComposerBack = handler; },
            registerSplitContent: (content: TaskPageContent | undefined): void => { this.sideContent = content; },
            takeSplitMessage: (): string => this.takeSplitMessage('side', id),
            paneComposerBottomInset: this.paneComposerBottomInset, paneKeyboardInset: this.paneKeyboardInset,
          }).width('100%').height('100%')
        }, (id: string): string => JSON.stringify([this.paneDeviceId, id]))
      }
      if (this.workerVisible() || (this.allowSideBySide && this.selected.length > 0)) {
        Stack() {
        Column() {
          if (this.selected.length === 0) {
            this.standalonePanel()
          }
          ForEach(this.selected, (worker: OrcaWorker) => {
            TaskPageContent({
              paneDeviceId: worker.deviceId, paneSessionId: worker.sessionId,
              paneMessageRevision: this.paneMessageRevision, readingPane: 'worker',
              archiveUndoInList: true, archiveSelected: false,
              paneActive: this.paneActive && this.workerVisible(),
              standaloneDetail: !this.sideBySide(), splitConversationPane: this.sideBySide(),
              onFolder: (device: string, root: string, path: string, file: string): void => this.openFolder(device, root, path, file),
              collabEmbedded: true,
              paneSurface: this.auxPaneSurface(),
              registerComposerBack: (handler): void => { this.workerComposerBack = handler; },
              registerSplitContent: (content: TaskPageContent | undefined): void => {
                this.workerContent = content;
                this.showPendingWorkerModel();
              },
              takeSplitMessage: (): string => this.takeSplitMessage('worker', worker.id),
              splitFocus: this.restoredPresentation?.focus === 'worker-composer' &&
                this.restoredPresentation?.workerId === worker.id && this.workerVisible()
                ? this.restoredPresentation : undefined,
              collabHeader: (): void => this.panelConversationHeader(),
              paneComposerBottomInset: this.paneComposerBottomInset, paneKeyboardInset: this.paneKeyboardInset,
              resolveSourceTask: (target: TaskSourceTarget): TaskSourceTarget =>
                resolveWorkerTaskSource(target, this.paneDeviceId, this.workers),
              onDetailBack: (): void => { this.returnToLead(); },
            }).width('100%').layoutWeight(1)
          }, (worker: OrcaWorker) => JSON.stringify([worker.deviceId, worker.sessionId]))
        }
        .width('100%').height('100%')
        .accessibilityLevel(this.collaborationWorkerSheet === undefined ? 'auto' : 'no-hide-descendants')
        if (this.collaborationWorkerSheet !== undefined && this.workerVisible()) {
          Column() {
            BoundWorkerSheet({ binding: this.collaborationWorkerSheet, keyboardInset: this.paneKeyboardInset })
          }
          .width('100%').height('100%').padding({ bottom: this.paneKeyboardInset })
          .onAppear((): void => { this.leadContent?.prepareWorkerSheetCatalog(); })
        }
        }
        .width('100%').height('100%')
        .visibility(this.workerVisible() ? Visibility.Visible : Visibility.None)
      }
    }.width('100%').height('100%')
  }

  private primaryWidth(): number {
    return this.dividerPreviewWidth >= 0 ? this.dividerPreviewWidth : orcaLeadPaneWidth(this.widthVp, this.leadPaneFraction);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        Column() {
          this.primaryContent()
        }
        .width(this.sideBySide() ? this.primaryWidth() : '100%').height('100%')
        .visibility(this.leadVisible() ? Visibility.Visible : Visibility.None)
        Stack() {
          this.auxiliaryContent()
        }
        .width(this.sideBySide() ? this.widthVp - this.primaryWidth() : '100%').height('100%')
        .visibility(this.aux.content ? Visibility.Visible : Visibility.None)
        .background(this.auxPaneSurface(), { ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM] })
      }
      .width('100%').height('100%')
      TaskAuxDivider({
        shown: this.sideBySide(), widthVp: this.widthVp, leadPaneFraction: $leadPaneFraction,
        dividerPreviewWidth: $dividerPreviewWidth,
        onExpand: (): void => this.expandAux(), onClose: (): void => { this.returnToLead(); },
      })
    }
    .width('100%').height('100%')
    .onAreaChange((_old: Area, area: Area) => { this.widthVp = Number(area.width); })
  }
}

@Component
struct TaskAuxTypeMark {
  @Require @Prop glyph: Resource;

  build() {
    SymbolGlyph(this.glyph)
      .fontSize(UI_ICON_SIZE_COMPACT)
      .fontColor([$r('app.color.text_secondary')])
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
  }
}

@Component
struct TaskAuxDivider {
  @Prop @Watch('resetDivider') shown: boolean = false;
  @Prop widthVp: number = 0;
  @Link leadPaneFraction: number;
  @Link dividerPreviewWidth: number;
  onExpand: () => void = () => {};
  onClose: () => void = () => {};
  private dividerStartWidth: number = 0;
  private dividerDragging: boolean = false;
  @State private dividerOverrun: number = 0;

  private label(name: string): string {
    return harmonyV12String(this.getUIContext().getHostContext(), name);
  }

  private leadPaneWidth(): number {
    return this.dividerPreviewWidth >= 0 ? this.dividerPreviewWidth : orcaLeadPaneWidth(this.widthVp, this.leadPaneFraction);
  }

  private resetDivider(): void {
    this.dividerDragging = false;
    this.dividerOverrun = 0;
    this.dividerPreviewWidth = -1;
  }

  private commitWidth(width: number): void {
    if (!this.shown || this.widthVp <= 0) return;
    this.leadPaneFraction = orcaLeadPaneWidth(this.widthVp, width / this.widthVp) / this.widthVp;
  }

  private dragDivider(offset: number, ended: boolean): void {
    if (!this.dividerDragging || !this.shown) return;
    const requested = this.dividerStartWidth + offset;
    const clamped = orcaLeadPaneWidth(this.widthVp, requested / this.widthVp);
    const overrun = requested - clamped;
    if (!ended) {
      this.dividerPreviewWidth = clamped;
      this.dividerOverrun = overrun;
      return;
    }
    this.resetDivider();
    if (overrun <= -SPLIT_HANDLE_THRESHOLD_VP) this.onExpand();
    else if (overrun >= SPLIT_HANDLE_THRESHOLD_VP) this.onClose();
    else this.commitWidth(clamped);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shown) {
        Column() {
          UiSplitHandle({
            label: this.label('v163_aux_resize'),
            narrowLabel: $r('app.string.v163_aux_widen'),
            widenLabel: $r('app.string.v163_aux_narrow'),
            paneStartActionLabel: this.label('v163_aux_expand'),
            paneEndActionLabel: this.label('v163_aux_collapse'),
            leadingWidthVp: this.leadPaneWidth(),
            minWidthVp: orcaLeadPaneWidth(this.widthVp, 0),
            maxWidthVp: orcaLeadPaneWidth(this.widthVp, 1),
            overrun: this.dividerOverrun,
            onWidthChange: (width: number): void => this.commitWidth(width),
            onPaneStartAction: (): void => this.onExpand(),
            onPaneEndAction: (): void => { this.onClose(); },
          })
        }.width(UI_TOUCH_TARGET_MIN).height('100%').justifyContent(FlexAlign.Center)
          .responseRegion([
            { x: (UI_TOUCH_TARGET_MIN - SPLIT_HANDLE_HIT_WIDTH) / 2, y: 0,
              width: SPLIT_HANDLE_HIT_WIDTH, height: '100%' },
            { x: 0, y: 'calc(50% - 22vp)', width: UI_TOUCH_TARGET_MIN, height: UI_TOUCH_TARGET_MIN },
          ])
          .position({ x: this.leadPaneWidth() - UI_TOUCH_TARGET_MIN / 2, y: 0 })
          .onTouch((event: TouchEvent) => DrawerGesture.reserve(event))
          .priorityGesture(PanGesture({ direction: PanDirection.Horizontal, distance: 6 })
            .onActionStart(() => {
              this.dividerStartWidth = this.leadPaneWidth();
              this.dividerDragging = true;
            })
            .onActionUpdate((event: GestureEvent) => this.dragDivider(event.offsetX, false))
            .onActionEnd((event: GestureEvent) => this.dragDivider(event.offsetX, true))
            .onActionCancel(() => this.resetDivider()))
      }
    }
    .width('100%').height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
