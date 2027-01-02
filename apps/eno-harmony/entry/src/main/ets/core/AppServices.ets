import { QuickActions, quickRequest } from './shortcuts/QuickAction';
import { AuthorizationWindow } from './plugin-view/AuthorizationWindow';
import { PendingHostReads } from './chat/ChatResourceStore';
import { ChatResourceAdapter } from './chat/ChatResourceAdapter';
import { Subscription as LanSubscription } from './device-link/portable/discovery';
import { knownDeviceName } from './tasks/DeviceDisplayName';
import { preferences } from '@kit.ArkData';
import { harmonyV12String } from './HarmonyStrings';
import { HOME_GROUP_CACHE_FILE, HomeGroupSnapshot } from './chat/HomeGroupSnapshot';
import { VoiceCallController } from './voice-call/VoiceCallController';
import { ComposerDraftSync, DRAFT_CHANGED, DRAFT_GET, DRAFT_MUTATE } from './messages/ComposerDraftSync';
import { MinuteClock } from './messages/MinuteClock';
import { CreationAttachmentFiles } from './attachments/CreationAttachmentFiles';
import { bindDurableCreation } from './tasks/NewSessionCreationBindings';
import { SideChatStore } from './tasks/SideChatStore';
import { ComposerAttachmentDraft } from './attachments/ComposerAttachmentDraftStore';
import { TaskForkStore } from './tasks/TaskFork';
import { ReadingAppearance } from './settings/ReadingAppearance';
import { ModelDisplayNameCache } from './tasks/ModelDisplayNameCache';
import { VoiceInputPreferences } from './voice/VoiceInputPreferences';
import { getVoiceHistoryStore } from './voice/VoiceHistoryStore';
import { ComposerAttachmentDraftStore } from './attachments/ComposerAttachmentDraftStore';
import { NEW_SESSION_WORKTREE_CHANNELS, NewSessionWorktreeInvoke } from './tasks/NewSessionWorktree';
import { isWorkdirRead, safeWorkdirRelative, WorkdirRequest, WorkdirWatchListener } from './files/WorkdirFiles';
import { PluginEngineStore } from './plugin-engines/PluginEngineStore';
import { ProviderShareLinkIntent } from './provider-share/ProviderShareLinkIntent';
import { parseOfficialSharedTaskInvitation } from './shared-tasks/SharedTaskInvitation';
import { externalChatInvite } from './chat/ChatInviteLink';
import { pruneQueuePresence, queuePresenceTransition } from './device-link/ReadPresence';
import { recordSharedOwnerPresence } from './shared-tasks/SharedCooldown';
import { SharedTaskRuntime, parseSharedTaskLink } from './SharedTaskRuntime';
import { SharedTasksStore } from './shared-tasks/SharedTasksStore';
import { SharedTaskDetail, SharedTaskSessionTarget } from './shared-tasks/SharedTaskModels';
import { SharedTaskReadyTransport } from './shared-tasks/SharedTaskGuestClient';
import { parseSession } from './tasks/TaskModels';
import { IncomingComposerDraftBridge } from './incoming-share/IncomingComposerDraftBridge';
import { createHarmonyIncomingComposerBridge } from './incoming-share/HarmonyIncomingComposer';
import { CompanionReplyTargetPreference } from './messages/CompanionReplyTargetPreference';
import { PromptRecommendationPreference } from './messages/PromptRecommendationPreference';
import { parseRelayJoinLink } from './device-link/RelayJoinLink';
import { AgentNetLan } from './device-link/AgentNetLan';
import { AgentNetSocket } from './device-link/AgentNetSocket';
import { PeerSnapshot } from './device-link/portable/index';
import { RelayRoute } from './device-link/RelayRoute';
import { LegacyRelaySocket } from './device-link/LegacyRelaySocket';
import { presignGet, deleteUpload } from './attachments/AttachmentUpload';
import { OwnedHostMedia } from './attachments/OwnedHostMedia';
import { OrcaCollaboration } from './tasks/OrcaCollaboration';
import { util } from '@kit.ArkTS';
import { TeammateDisplayCache } from './tasks/TeammateDisplayCache';
import { TeammateRoster } from './tasks/TeammateRoster';
import { LocalAttachmentPreviews } from './attachments/LocalAttachmentPreviews';
/**
 * 应用服务组装（单例）。
 *
 * 把 AuthStore / DlClient / TaskStore / MessageStore 接成一条管线：
 * - DlClient 每次连接前经 AuthStore 取新鲜 access token；
 * - presence-changed → TaskStore（设备列表）；
 * - push → 按 channel 分发到 TaskStore（sessions 列表）/ MessageStore（单会话流）；
 * - 连接状态 → UI 订阅（首页连接 banner）。
 *
 * 页面（EntryAbility onCreate）先调 init(context) 再使用。
 */

import { bundleManager, common, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Directory } from './management/Directory';
import { PluginDisplayCache } from './management/PluginDisplayCache';
import { PluginWorkspace, PluginWorkspacePorts } from './management/PluginWorkspace';
import { AppConfig } from '../AppConfig';
import { HarmonyWsAdapter } from '../network/HarmonyWsAdapter';
import { decodeInlineFile } from './files/InlineFile';
import { HarmonyHttp, HttpResponseData } from '../network/HarmonyHttp';
import { AuthStore } from './auth/AuthStore';
import { DlClient, DlClientOptions, DlEvents, DlInvokeOptions, DlOpenLinkOptions } from './device-link/DlClient';
import {
  HelloPayload, HelloAckPayload, PresenceSnapshot, DlChannels, SESSIONS_TOPIC,
  OWNER_CONTROLLER_CAPABILITIES, UNSENT_INPUTS_CAPABILITY, ORCA_WORKER_ACTIVITY_CAPABILITY, MAKER_EVENT_BATCH_CHANNEL, expandMakerEventBatchPayload,
} from './device-link/DlProtocol';
import { taskMissingFromActiveSnapshot, taskReadSnapshotDecision, taskReadFailure } from './tasks/TaskReadState';
import { SessionLiveActivity, SessionMetaPatch, TaskStore, unwrapInvokeResult } from './tasks/TaskStore';
import { TaskSearchStore } from './tasks/TaskSearchStore';
import { TaskProjectOrderStore } from './tasks/TaskProjectOrderStore';
import { TaskAccountTransition } from './tasks/ResidentTaskPanes';
import { PROJECT_ALIASES_CHANGED, TaskProjectAliasStore } from './tasks/TaskProjectAliasStore';
import { RemoteAgentCatalogStore } from './tasks/RemoteAgentCatalogs';
import { snapshotDevices, TaskListSnapshotStore } from './tasks/TaskListSnapshotStore';
import { deviceDirectoryCoverage, DeviceView, RemoteSession, parseDeviceView, readStr, readObj, recordOrEmpty, safeErrorMessage } from './tasks/TaskModels';
import { MessageStore } from './messages/MessageStore';
import { InteractionStore } from './interactions/InteractionStore';
import { GoalStore } from './goals/GoalStore';
import { SecurityObservabilityAdapter } from './observability/SecurityObservabilityAdapter';
import { InputQueueStore, isTerminalMakerInputEvent } from './messages/InputQueueStore';
import { RichInteractionMemory, RichSubmissionController, SecureStoreRichStateStorage } from './messages/RichInteractionMemory';
import { ComposerDraftStore } from './messages/ComposerDraftStore';
import { TaskListPreferenceStore } from './tasks/TaskListPreferenceStore';
import { NewSessionPreferenceStore } from './tasks/NewSessionPreferenceStore';
import { RemoteModelPreferenceStore } from './tasks/RemoteModelPreferenceStore';
import { NewSessionCreationParams, NewSessionCreationStore } from './tasks/NewSessionCreationStore';
import { SessionDeepLinkIntent, parseSessionDeepLink } from './navigation/SessionDeepLink';
import { HostGroupPushRoute } from './notifications/TaskCompletionPushModels';
import { PushRelay } from './notifications/PushRegistration';
import { TaskCompletionPushPreferenceStore } from './notifications/TaskCompletionPushPreferenceStore';
import { TaskCompletionPushService } from './notifications/TaskCompletionPushService';
import { VoiceDictionaryStore, parseVoiceDictionarySnapshot } from './messages/VoiceDictionaryStore';
import { SecureStore } from './storage/SecureStore';
import { OnboardingStore } from './onboarding/OnboardingStore';
import { ModelRoutingPort, ModelRoutingStore } from './model-routing/ModelRoutingStore';
import { CloudChatRuntime } from './CloudChatRuntime';
import { WorkdirSystemDownload } from './files/WorkdirSystemDownload';
import { ChatHistoryFiles } from './chat/ChatHistoryFiles';
import { createHarmonyUsageCardStore } from './usage-card/HarmonyUsageCards';
import { scheduleUsageRefresh, refreshUsageCards } from './usage-card/UsageRefresh';
import { UsageCardStore } from './usage-card/UsageCardStore';
import { UsageComputerState } from './usage/AllComputersUsage';
import { invokePhysicalPeerId } from './device-link/InvokeScheduler';
import { IncomingShareStore } from './incoming-share/IncomingShareStore';
import { HarmonyIncomingShareStorage, HarmonyIncomingShareStaging, HarmonyIncomingShareReceiver, isIncomingShareWant } from './incoming-share/HarmonyIncomingShare';

export class AppModuleInvitation {
  kind: string = '';
  invitation: string = '';
  group?: HostGroupPushRoute;
}

const DOMAIN = 0x0000;
const TAG = 'CindyApp';
const KEY_SELF_DEVICE_NAME = 'settings.selfDeviceName';
const RETIRED_CHAT_HISTORY_KEYS = ['chat.history.v1:', 'chat.history-index.v1:'];

class AppModelRoutingPort implements ModelRoutingPort {
  invoke: (deviceId: string, channel: string, args: Object[]) => Promise<Object | undefined> =
    async (): Promise<Object | undefined> => undefined;
  isOwner: (deviceId: string) => boolean = (): boolean => false;
}

export class UsageCardTarget {
  formId: string = '';
  deviceId: string = '';
}

/** 简单延时。 */
function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => {
    setTimeout(resolve, ms);
  });
}

class TaskReadReceipt {
  epoch: number = -1;
  activity: SessionLiveActivity | undefined = undefined;
  marker: string = '';
  connection: string = '';
  needsSnapshot: boolean = false;
  confirmed: boolean = false;
}

export class AppServices {
  readonly localAttachmentPreviews: LocalAttachmentPreviews = new LocalAttachmentPreviews();
  static readonly instance: AppServices = new AppServices();

  readonly auth: AuthStore = new AuthStore();
  readonly tasks: TaskStore = new TaskStore();
  readonly taskAccountTransition: TaskAccountTransition = new TaskAccountTransition();
  readonly taskSearch: TaskSearchStore = new TaskSearchStore();
  readonly taskProjectOrder: TaskProjectOrderStore = new TaskProjectOrderStore();
  readonly taskProjectAliases: TaskProjectAliasStore = new TaskProjectAliasStore();
  /** 同账号其他电脑上开放远程调用的模型目录（远程 Agent，v1.3.5 D2）。 */
  readonly remoteAgentCatalogs: RemoteAgentCatalogStore = new RemoteAgentCatalogStore();
  private unarchiveRuns: Map<string, Promise<void>> = new Map();
  readonly messages: MessageStore = new MessageStore();
  readonly inputQueue: InputQueueStore = new InputQueueStore();
  readonly composerAttachmentDrafts: ComposerAttachmentDraftStore = new ComposerAttachmentDraftStore();
  private draftAccount: string = '';
  private localDrafts: ComposerDraftStore = new ComposerDraftStore();

  get composerDrafts(): ComposerDraftStore {
    const account = this.usageCardOwner;
    if (account !== this.draftAccount) {
      this.localDrafts = this.localDrafts.forOwner(account);
      this.draftAccount = account;
    }
    return this.localDrafts;
  }
  readonly composerDraftSync: ComposerDraftSync = new ComposerDraftSync();
  private readonly richAnswerStorage: SecureStoreRichStateStorage = new SecureStoreRichStateStorage();
  /** 富组件回答的本机视图值；键已包含账号，退出登录无需清理。 */
  readonly richAnswerMemory: RichInteractionMemory = new RichInteractionMemory(this.richAnswerStorage);
  readonly richAnswerSubmissions: RichSubmissionController = new RichSubmissionController(this.richAnswerMemory);
  readonly taskListPreferences: TaskListPreferenceStore = new TaskListPreferenceStore();
  readonly companionReplyTargetPreference: CompanionReplyTargetPreference = new CompanionReplyTargetPreference();
  readonly promptRecommendationPreference: PromptRecommendationPreference = new PromptRecommendationPreference();
  readonly sideChats: SideChatStore;
  readonly taskForks: TaskForkStore = new TaskForkStore();
  readonly newSessionPreferences: NewSessionPreferenceStore = new NewSessionPreferenceStore();
  readonly modelDisplayNames: ModelDisplayNameCache = new ModelDisplayNameCache();
  readonly remoteModelPreferences: RemoteModelPreferenceStore = new RemoteModelPreferenceStore();
  readonly homeGroupSnapshot: HomeGroupSnapshot = new HomeGroupSnapshot();
  readonly taskListSnapshot: TaskListSnapshotStore = new TaskListSnapshotStore();
  readonly taskCompletionPushPreference: TaskCompletionPushPreferenceStore =
    new TaskCompletionPushPreferenceStore();
  readonly taskCompletionPush: TaskCompletionPushService =
    new TaskCompletionPushService(this.taskCompletionPushPreference);
  /** Mobile 设置页的语音词典只读投影；正本与合并逻辑在桌面端。 */
  readonly voiceDictionary: VoiceDictionaryStore = new VoiceDictionaryStore();
  readonly interactions: InteractionStore = new InteractionStore();
  readonly goals: GoalStore = new GoalStore();
  /**
   * 可选安全观测身份。默认 no-op：Harmony 侧真实 SDK 未提供，接入前需完成
   * 隐私 / 区域 / 签名 / 冷启动评审（阶段 6 外部依赖）。缺 SDK 不影响登录与退出。
   */
  readonly securityObservability: SecurityObservabilityAdapter =
    new SecurityObservabilityAdapter();
  /** 退后台需要释放的前台重资源回调（当前只有会话分享）。 */
  private backgroundReleaseHandlers: Array<() => void> = [];
  readonly newSessionCreations: NewSessionCreationStore = new NewSessionCreationStore();
  readonly client: DlClient;
  readonly voiceCall: VoiceCallController;
  readonly voicePreview: VoiceCallController;
  /** Mobile's parallel Device Link connection while Agent-Net is on; only carries the Agent-Net link-open statement. */
  private readonly parallelLegacy: DlClient;
  /** Peers already told "Agent-Net on" over parallelLegacy in this link generation. */
  private agentNetAnnounced: Set<string> = new Set();
  private agentNetAnnouncedGeneration: number = -1;
  readonly pluginEngines: PluginEngineStore;
  skipLastViewRestore: boolean = false;
  appInForeground: boolean = true;
  private lastForegroundAt: number = -1;
  readonly minuteClock: MinuteClock = new MinuteClock();
  private readonly routingStore: ModelRoutingStore;
  readonly orca: OrcaCollaboration;
  readonly teammateRoster: TeammateRoster;
  private readonly teammateDisplayCache: TeammateDisplayCache = new TeammateDisplayCache(
    (device: string, reference: string): Promise<string> => this.readTeammateAvatar(device, reference,
      this.auth.sessionEpoch, RelayRoute.instance.generation));
  private teammateDisplayEpoch: number = -1;

  teammateDisplay(): TeammateDisplayCache | undefined {
    return this.auth.isLoggedIn && this.teammateDisplayEpoch === this.auth.sessionEpoch
      ? this.teammateDisplayCache : undefined;
  }

  private scopeTeammateDisplay(scope: string): void {
    this.teammateDisplayEpoch = scope ? this.auth.sessionEpoch : -1;
    this.teammateDisplayCache.setScope(scope);
  }
  private readonly http: HarmonyHttp = new HarmonyHttp();
  readonly voiceInputPreferences: VoiceInputPreferences =
    new VoiceInputPreferences((key: string, value: boolean): void => {
      AppStorage.setOrCreate<boolean>(key, value);
    });
  readonly readingAppearance: ReadingAppearance = new ReadingAppearance();
  private readonly settingsStore: SecureStore = new SecureStore();
  readonly pendingHostReads: PendingHostReads = new PendingHostReads(this.settingsStore);
  private readonly pluginDisplay = new PluginDisplayCache();
  private plugins?: PluginWorkspace;

  async pluginWorkspace(): Promise<PluginWorkspace | undefined> {
    if (this.plugins?.current()) return this.plugins;
    const account = this.auth.cacheAccountId;
    const epoch = this.auth.sessionEpoch;
    if (!account || !this.auth.isLoggedIn || this.auth.endingSession) return undefined;
    try { await RelayRoute.instance.prepare(account); }
    catch (_) { return undefined; }
    if (epoch !== this.auth.sessionEpoch || this.auth.endingSession) return undefined;
    if (this.plugins?.current()) return this.plugins;
    this.plugins?.dispose();
    const owner = this.catalogOwnerScope;
    const scope = RelayRoute.instance.cacheScope(account);
    const ports: PluginWorkspacePorts = {
      current: (): boolean => !this.auth.endingSession && this.catalogOwnerScope === owner,
      online: (): boolean => this.client.getStatus() === 'online',
      foreground: (): boolean => this.appInForeground,
      uuid: (): string => util.generateRandomUUID(),
      changedPlugins: (device: string): void => this.pluginEngines.invalidate(device),
      cacheFailure: (): void => this.logPluginCacheFailure()
    };
    this.plugins = new PluginWorkspace(this.pluginDisplay, new Directory(), scope, account, ports);
    return this.plugins;
  }

  private pluginCacheWarningAt: number = Number.NEGATIVE_INFINITY;

  private logPluginCacheFailure(): void {
    const now = Date.now();
    if (now - this.pluginCacheWarningAt < 30000) return;
    this.pluginCacheWarningAt = now;
    hilog.warn(DOMAIN, TAG, 'plugin display cache unavailable');
  }
  readonly onboarding: OnboardingStore = new OnboardingStore(this.settingsStore);
  private readonly chatHistoryFiles: ChatHistoryFiles = new ChatHistoryFiles();
  readonly cloudChat: CloudChatRuntime = new CloudChatRuntime(this.auth, this.settingsStore, this.chatHistoryFiles,
    (): string => harmonyV12String(this.sharedContext ?? undefined, 'v165_group_untitled_attachment') || 'Attachment');
  usageCards: UsageCardStore | null = null;
  private usageInterval: number = -1;
  incomingShare: IncomingShareStore | null = null;
  incomingComposer: IncomingComposerDraftBridge | null = null;
  incomingShareError: boolean = false;
  private incomingReceiver: HarmonyIncomingShareReceiver | null = null;
  private incomingReady: Promise<void> | null = null;
  private accountClientsRestored: boolean = false;
  visibleUsageSettings?: (formId: string) => void;
  private pendingUsageCard: string = '';
  private selfDeviceName: string = '';
  private sharedPresenceScope: string = '';
  private sharedRemoteControl: Map<string, boolean> = new Map();
  private sharedRuntime: SharedTaskRuntime | null = null;
  private sharedPreparing: Promise<SharedTasksStore> | null = null;
  private sharedContext: common.UIAbilityContext | null = null;
  private pendingSharedOpen: SharedTaskSessionTarget | null = null;
  private pendingSharedInvitation: string = '';
  private pendingModuleInvitation: AppModuleInvitation | null = null;
  private moduleInvitationOwner: string = '';
  private moduleInvitationExpires: number = 0;
  private statusListeners: Array<(status: string) => void> = [];
  private workdirWatchListeners: Set<WorkdirWatchListener> = new Set();
  private modulePushListeners: Set<(device: string, channel: string, payload: Object | undefined) => void> = new Set();
  private deepLinkListeners: Array<() => void> = [];
  private pendingDeepLink: SessionDeepLinkIntent | null = null;
  /** 已建立控制链路的设备（openLink 幂等去重）。 */
  private linkedDevices: Set<string> = new Set();
  /** 应用级 sessions topic 订阅；不能绑在任务列表页面，否则离开页面就漏实时更新。 */
  private sessionSubscribedDevices: Set<string> = new Set();
  private sessionSubscriptionOperations: Map<string, number> = new Map();
  private sessionSubscriptionRetryCounts: Map<string, number> = new Map();
  private sessionSubscriptionRetryTimers: Map<string, number> = new Map();
  private sessionSnapshotRetryCounts: Map<string, number> = new Map();
  private sessionSnapshotRetryTimers: Map<string, number> = new Map();
  private sessionSubscriptionGeneration: number = 0;
  /** 同一设备的 link-open 只允许一个在途请求；订阅、历史和发送共享它。 */
  private linkOperations: Map<string, Promise<void>> = new Map();
  /** 连接或账号切换后，旧 link-open 回包不得复活已建立标记。 */
  private linkGeneration: number = 0;
  private queuePresence: Map<string, string> = new Map();
  /** REST 设备快照 single-flight；重连、页面刷新和账号恢复不能叠加请求。 */
  private deviceLoadInFlight: Promise<boolean> | undefined = undefined;
  /** 账号切换后不能让新账号加入旧账号的设备快照请求。 */
  private deviceLoadInFlightEpoch: number = -1;

  private encryptedSocket: AgentNetSocket | undefined;
  localNetworkUnavailable: boolean = false;

  private constructor() {
    const opts = new DlClientOptions();
    opts.getWsUrl = () => RelayRoute.instance.wsUrl;
    opts.getToken = async (): Promise<string | null> => {
      await RelayRoute.instance.prepare(this.auth.cacheAccountId);
      return RelayRoute.instance.custom ? 'relay' : this.auth.getAccessToken();
    };
    opts.getHello = () => this.buildHello();
    opts.transportAttestation = (peer: string, requestId: string): Record<string, Object> | undefined =>
      RelayRoute.instance.transportProof(peer, requestId);
    opts.createWs = () => {
      const route = RelayRoute.instance;
      const membership = route.legacy;
      const generation = route.generation;
      const epoch = this.auth.sessionEpoch;
      const guard = (): void => {
        route.assertGeneration(generation);
        if (epoch !== this.auth.sessionEpoch) throw new Error('RELAY_ACCOUNT_CHANGED');
      };
      const encrypted = route.agentNet;
      if (encrypted) {
        const socket = new AgentNetSocket(encrypted, guard, (unavailable: boolean): void => {
          this.onLocalNetworkChanged(unavailable);
        }, (reason: string): void => route.noteAgentNetIdentity(socket, generation, reason),
        (): number => this.lastForegroundAt);
        const context = this.sharedContext;
        if (context) socket.createLan = (): AgentNetLan => new AgentNetLan(context, (): boolean => this.appInForeground,
          (listener: (active: boolean) => void): LanSubscription => {
            const remove = this.onModulePush((_device: string, channel: string, payload: Object | undefined): void => {
              if (channel === 'app-foreground') listener(payload === true);
            });
            return { remove: remove };
          });
        socket.invokeFile = async (device: string, request: Record<string, Object>, check: () => void): Promise<Object | undefined> => {
          const options = new DlInvokeOptions();
          options.channel = 'device-link:file-peer';
          options.args = [request];
          options.timeoutMs = typeof request['timeoutMs'] === 'number' ? request['timeoutMs'] as number : 15000;
          options.preSend = (): void => {
            guard();
            if (route.socket !== socket) throw new Error('ACCESS_REVOKED');
            check();
          };
          return unwrapInvokeResult(await this.client.invoke(device, options));
        };
        socket.reachabilityChanged = (): void => {
          if (this.encryptedSocket === socket) this.reachabilityListeners.forEach((listener: () => void): void => listener());
        };
        this.encryptedSocket = socket;
        route.socket = socket;
        return socket;
      }
      this.encryptedSocket = undefined;
      if (this.localNetworkUnavailable) {
        this.onLocalNetworkChanged(false);
      }
      return membership ? new LegacyRelaySocket(membership, guard) : new HarmonyWsAdapter();
    };
    opts.remoteControlDecisionFor = (peer: string): boolean | undefined => this.tasks.remoteControlDecisionFor(peer);
    opts.events = this.buildEvents();
    this.client = new DlClient(opts);
    const voiceRpc = async (device: string, request: Record<string, Object>,
      timeout: number): Promise<Record<string, Object>> => {
      const epoch = this.auth.sessionEpoch;
      const revision = RelayRoute.instance.generation;
      if (request['op'] === 'probe' || request['op'] === 'start' || request['op'] === 'open-reply') await this.openLink(device);
      const options = new DlInvokeOptions();
      options.channel = 'device-link:voice:call';
      options.args = [request];
      options.timeoutMs = timeout;
      options.preSend = (): void => {
        if (epoch !== this.auth.sessionEpoch || revision !== RelayRoute.instance.generation) throw new Error('VOICE_OWNER_CHANGED');
        if (request['op'] === 'preview-voice' && !this.voicePreview.ownsPreview(request['callId'] as string)) {
          throw new Error('CANCELLED');
        }
      };
      return recordOrEmpty(unwrapInvokeResult(await this.client.invoke(device, options)));
    };
    this.voiceCall = new VoiceCallController(voiceRpc);
    this.voicePreview = new VoiceCallController(voiceRpc);
    const parallel = new DlClientOptions();
    parallel.getWsUrl = () => (RelayRoute.instance.parallelLegacy?.baseUrl ?? '').replace(/^http/, 'ws') + '/api/device-link/ws';
    parallel.getToken = async (): Promise<string | null> => RelayRoute.instance.parallelLegacy ? 'relay' : null;
    parallel.getHello = () => this.buildHello();
    parallel.transportAttestation = opts.transportAttestation;
    parallel.createWs = () => {
      const route = RelayRoute.instance;
      const membership = route.parallelLegacy;
      if (!membership) throw new Error('RELAY_ROUTE_CHANGED');
      const generation = route.generation;
      const epoch = this.auth.sessionEpoch;
      return new LegacyRelaySocket(membership, (): void => {
        route.assertGeneration(generation);
        if (epoch !== this.auth.sessionEpoch) throw new Error('RELAY_ACCOUNT_CHANGED');
      });
    };
    this.parallelLegacy = new DlClient(parallel);
    this.inputQueue.setUnsentScope((deviceId: string): boolean =>
      OWNER_CONTROLLER_CAPABILITIES.includes(UNSENT_INPUTS_CAPABILITY) &&
      this.auth.isLoggedIn && !!this.auth.cacheAccountId && !this.isSharedTaskPeer(deviceId) &&
      this.tasks.deviceList.some((row: PresenceSnapshot): boolean =>
        row.deviceId === deviceId && row.online && row.remoteControlEnabled));
    this.pluginEngines = new PluginEngineStore(
      (): string => this.auth.isLoggedIn && !this.taskAccountTransition.active
        ? JSON.stringify([this.auth.sessionEpoch, RelayRoute.instance.generation, this.linkGeneration]) : '',
      async (deviceId: string, channel: string, args: Object[], current: () => boolean): Promise<Object | undefined> => {
        const options = new DlInvokeOptions();
        options.channel = channel;
        options.args = args;
        if (channel === 'maker:list-plugin-engines') options.timeoutMs = 6000;
        const preSend = (): void => {
          if (!current() || !this.appInForeground || this.client.getStatus() !== 'online'
            || !this.tasks.deviceList.some((device: PresenceSnapshot): boolean =>
              device.deviceId === deviceId && device.online && device.remoteControlEnabled)) {
            throw new Error('PLUGIN_ENGINE_READ_NOT_CURRENT');
          }
        };
        options.preSend = preSend;
        preSend();
        // A read sent before this computer's link opens is cancelled by that link's accept (DlClient.invalidatePeer).
        await this.openLink(deviceId);
        return unwrapInvokeResult(await this.client.invoke(deviceId, options));
      });
    const routingPort = new AppModelRoutingPort();
    routingPort.invoke = async (deviceId: string, channel: string, args: Object[]): Promise<Object | undefined> => {
        const epoch = this.auth.sessionEpoch;
        const route = RelayRoute.instance.generation;
        const link = this.linkGeneration;
        await this.openLink(deviceId);
        if (epoch !== this.auth.sessionEpoch || route !== RelayRoute.instance.generation
          || link !== this.linkGeneration) {
          throw new Error('MODEL_ROUTING_STALE');
        }
        const invoke = new DlInvokeOptions();
        invoke.channel = channel;
        invoke.args = args;
        const result = await this.client.invoke(deviceId, invoke);
        if (epoch !== this.auth.sessionEpoch || route !== RelayRoute.instance.generation
          || link !== this.linkGeneration) {
          throw new Error('MODEL_ROUTING_STALE');
        }
        return unwrapInvokeResult(result);
      };
    routingPort.isOwner = (deviceId: string): boolean => this.auth.isLoggedIn
        && this.tasks.deviceList.some((device: PresenceSnapshot): boolean =>
          device.deviceId === deviceId && device.remoteControlEnabled);
    this.routingStore = new ModelRoutingStore(routingPort);
    let voiceEpoch = this.auth.sessionEpoch;
    this.auth.onChanged((): void => {
      if (voiceEpoch !== this.auth.sessionEpoch) {
        voiceEpoch = this.auth.sessionEpoch;
        this.voiceCall.reset();
        this.voicePreview.reset();
      }
      this.cloudChat.syncIdentity();
      this.providerShareLinks.updateOwner(this.providerShareOwner);
      if (this.moduleInvitationOwner && this.moduleInvitationOwner !== this.usageCardOwner) this.pendingModuleInvitation = null;
      else if (this.pendingModuleInvitation && this.usageCardOwner) this.moduleInvitationOwner = this.usageCardOwner;
      if (this.sharedRuntime && !this.sharedRuntime.current()) {
        this.sharedRuntime.dispose(); this.sharedRuntime = null; this.sharedPreparing = null;
        this.pendingSharedOpen = null; this.pendingSharedInvitation = '';
      }
      if (this.auth.isLoggedIn) this.accountClientsRestored = true;
      if (this.accountClientsRestored) {
        void this.syncUsageCardOwner().catch((): void => {});
        void this.incomingShare?.setOwner(this.usageCardOwner).catch((): void => { this.incomingShareError = true; });
        void this.incomingComposer?.setOwner(this.usageCardOwner, this.auth.sessionEpoch).catch((): void => { this.incomingShareError = true; });
      }
    });
    this.orca = new OrcaCollaboration(this.client, (device: string): Promise<void> => this.openLink(device), routingPort.isOwner,
      (device: string, lead: string, running: boolean): void => {
        if (!this.tasks.deviceList.some((row: PresenceSnapshot): boolean =>
          row.deviceId === device && row.online && row.remoteControlEnabled)) return;
        const session = this.tasks.findSessionById(lead, device);
        if (session?.orcaRole === 'lead' && session.status === 'active') this.tasks.noteOrcaTeamActivity(device, lead, running);
      });
    this.tasks.onOrcaLeadSnapshot = (device: string, leads: string[]): void => {
      if (this.sessionSubscribedDevices.has(device)) this.orca.seedActivity(device, leads, this.auth.sessionEpoch);
    };
    this.teammateRoster = new TeammateRoster(this.client, (device: string): Promise<void> => this.openLink(device),
      new PendingHostReads(this.settingsStore, 'companion.read.', 200),
      (): string => this.auth.isLoggedIn ? RelayRoute.instance.cacheScope(this.auth.cacheAccountId) : '');
    this.tasks.reconcileReadAttention = (deviceId, sessionId, phase, attention, token, marker): boolean =>
      this.reconcileTaskReadSnapshot(deviceId, sessionId, phase, attention, token, marker);
    this.tasks.needsReadAttentionMarker = (deviceId: string, sessionId: string): boolean => {
      const receipt = this.pendingTaskReads.get(deviceId)?.get(sessionId);
      return !!receipt?.activity && !receipt.confirmed && !!receipt.marker
        && this.taskReadNeedsSnapshot(deviceId, receipt);
    };
    this.tasks.onReadAttentionSnapshot = (deviceId: string, running: Map<string, boolean>, complete: boolean,
      events: Set<string>): void => {
      const pending = this.pendingTaskReads.get(deviceId);
      pending?.forEach((_receipt: TaskReadReceipt, sessionId: string): void => {
        if (taskMissingFromActiveSnapshot(complete, running.has(sessionId), events.has(sessionId))) pending.delete(sessionId);
      });
      if (pending?.size === 0) this.pendingTaskReads.delete(deviceId);
      this.flushTaskReads(deviceId);
    };
    this.tasks.attach(this.client);
    this.tasks.isRuntimeRunning = (sessionId: string, deviceId: string): boolean =>
      this.messages.isSessionRunning(sessionId, deviceId);
    this.tasks.captureActiveSnapshot = (device: string) => this.messages.captureDeviceActiveSnapshot(device);
    this.taskSearch.attach(this.client, this.tasks, (deviceId: string) => this.openLink(deviceId));
    this.taskProjectOrder.attach(
      this.client,
      (deviceId: string) => this.openLink(deviceId),
      (): string => this.auth.cacheAccountId,
    );
    this.taskProjectAliases.attach(this.client, (deviceId: string) => this.openLink(deviceId),
      (): string => JSON.stringify([this.auth.sessionEpoch, this.auth.cacheAccountId]));
    this.remoteAgentCatalogs.attach(this.client, (deviceId: string) => this.openLink(deviceId),
      (): string => this.catalogOwnerScope);
    this.tasks.accountOwner = (): string => this.auth.cacheAccountId;
    this.tasks.onSessionUnavailable = (device: string, session: string): void => {
      const owner = this.auth.cacheAccountId;
      const last = this.taskListPreferences.read().lastViewed.get(owner);
      if (last && last[0] === device && last[1] === session) this.taskListPreferences.rememberView(owner, '', '');
    };
    this.tasks.flushArchivedSnapshot = (): Promise<void> => this.taskListSnapshot.flush();
    this.tasks.onChanged((snapshotChanged: boolean) => {
      this.syncSessionSubscriptions();
      if (!snapshotChanged) return;
      this.taskListSnapshot.save(() => snapshotDevices(
        this.tasks.deviceList,
        (deviceId: string) => this.tasks.getSessions(deviceId),
      ));
    });
    this.auth.setResumeAccount(async (): Promise<void> => {
      const epoch = this.auth.sessionEpoch;
      await this.accountClientsReady();
      await this.restoreTaskListSnapshot();
      if (epoch === this.auth.sessionEpoch && this.auth.isLoggedIn && !this.auth.endingSession) this.client.start();
    });
    let downloadOwner = '';
    let departingOwner = '';
    let departingDrafts = this.localDrafts;
    let departingAccountId = '';
    this.auth.beforeSessionEnd = async (): Promise<void> => {
      departingOwner = this.usageCardOwner;
      if (this.sharedContext) downloadOwner = RelayRoute.instance.cacheScope(departingOwner);
      departingAccountId = this.auth.cacheAccountId;
      departingDrafts = this.composerDrafts;
      await Promise.all([departingDrafts.flushAll().catch((): void => {}),
        this.composerDraftSync.flushOwner(departingOwner).catch((): void => {}),
        this.taskCompletionPush.bridge.leave()]);
    };
    this.auth.setLogoutCleanup(async (switching: boolean): Promise<void> => {
      this.providerShareLinks.clear();
      this.plugins?.dispose();
      this.plugins = undefined;
      const pluginDisplayCleared = switching ? Promise.resolve() : this.pluginDisplay.clear().catch((): void => this.logPluginCacheFailure());
      this.client.stop();
      if (this.localDrafts === departingDrafts) {
        this.localDrafts = departingDrafts.forOwner('');
        this.draftAccount = '';
      }
      let cleanupFailed = false;
      if (this.sharedContext && downloadOwner) {
        try { new WorkdirSystemDownload(this.sharedContext).removeOwner(downloadOwner); }
        catch (_) { cleanupFailed = true; }
      }
      if (switching && departingOwner) await departingDrafts.claimExisting().catch((): void => {});
      if (!switching) {
        const failed = (): void => { cleanupFailed = true; };
        await departingDrafts.clearExisting().catch(failed);
        if (departingOwner) {
          await Promise.all([departingDrafts.clearOwner().catch(failed),
            this.composerDraftSync.clearOwner(departingOwner).catch(failed),
            this.composerAttachmentDrafts.clearOwner(departingOwner).catch(failed),
            this.voiceDictionary.clear(departingAccountId).catch(failed)]);
        }
      }
      this.accountClientsRestored = true;
      this.teammateDisplayEpoch = -1;
      const teammateDisplayCleared = this.teammateDisplayCache.clear();
      this.sharedRuntime?.dispose(); this.sharedRuntime = null; this.sharedPreparing = null;
      this.pendingSharedOpen = null; this.pendingSharedInvitation = ''; this.pendingModuleInvitation = null;
      this.client.clearScopedPeers();
      await this.cloudChat.shutdown();
      let historyFailed = false;
      if (!switching) {
        try { await this.chatHistoryFiles.clear(); } catch (_) { historyFailed = true; }
      }
      await this.usageCards?.setOwner('', this.auth.sessionEpoch);
      if (this.usageCards) void scheduleUsageRefresh(this.usageCards).catch((): void => {});
      await this.incomingShare?.setOwner('');
      await this.incomingComposer?.setOwner('', this.auth.sessionEpoch);
      const accountEpoch = this.auth.sessionEpoch;
      this.taskAccountTransition.begin(accountEpoch);
      this.routingStore.setScope('', accountEpoch);
      this.resetSessionSubscriptions();
      this.pendingTaskReads.clear();
      this.tasks.clearAll();
      // 登出**开始**即清空观测身份，避免强杀 / 崩溃上报误归到上一个账号。
      this.securityObservability.clearUser();
      await this.newSessionPreferences.setAccountScope('');
      await this.remoteModelPreferences.setAccountScope('');
      await this.modelDisplayNames.setAccountScope('');
      RelayRoute.instance.reset();
      this.loginUri = '';
      this.giftUri = '';
      this.pendingRelayLink = '';
      // 这次是账号级清理；旧账号临时 topic 的补偿退订不能跨过
      // stop/新账号复用同一 deviceId，避免误伤新账号的同名会话。
      this.orca.clear();
      this.orca.forgetUnconfirmed();
      this.teammateRoster.clear();
      this.newSessionCreations.clearAll(false);
      this.localAttachmentPreviews.clear();
      this.inputQueue.clearAll();
      if (switching) this.inputQueue.setAccountScope('');
      else {
        this.clearCreationAssets();
        this.inputQueue.clearPersistent();
      }
      this.interactions.clearAll();
      await this.messages.clearAllCachedSessions();
      await this.taskListSnapshot.clear();
      await this.homeGroupSnapshot.clear();
      await teammateDisplayCleared;
      await pluginDisplayCleared;
      this.taskProjectOrder.clearAll();
      this.taskProjectAliases.clearAll();
      this.remoteAgentCatalogs.clearAll();
      this.goals.clearAll();
      this.selfDeviceName = '';
      await getVoiceHistoryStore().clear();
      if (this.taskAccountTransition.complete(accountEpoch)) this.tasks.clearAll();
      if (historyFailed) throw new Error('CHAT_HISTORY_CLEAR_FAILED');
      if (cleanupFailed) throw new Error('ACCOUNT_CLEANUP_FAILED');
    });
    this.messages.attach(this.client);
    this.inputQueue.attach(this.client);
    this.inputQueue.refreshSettlingHistory = (device: string, session: string): Promise<boolean> =>
      this.messages.refreshHistoryView(device, session, this.messages.historyReadLease(device, session));
    this.messages.onSessionRunStarted = (device: string, session: string): void =>
      this.inputQueue.refreshQueuedAtRunStart(device, session);
    this.interactions.attach(this.client);
    this.tasks.onPendingSignalChanged = (deviceId: string, sessionId: string): void => {
      this.interactions.invalidateEmptyPending(sessionId, deviceId);
    };
    this.goals.attach(this.client);
    this.messages.setLinkOpener((deviceId: string) => this.openLink(deviceId));
    // 消息驻留分类只认任务快照的权威 `source` 字段，不用标题猜测 scheduler。
    this.messages.setSessionSnapshotResolver(
      (sessionId: string, deviceId: string) => this.tasks.findSessionById(sessionId, deviceId));
    this.inputQueue.referenceDevice = (id: string): string | undefined =>
      this.tasks.deviceList.find((device: PresenceSnapshot): boolean =>
        this.tasks.findSessionById(id, device.deviceId) !== undefined)?.deviceId;
    this.inputQueue.setLinkOpener((deviceId: string) => this.openLink(deviceId));
    this.inputQueue.setTopicBinding((device, session) => this.teammateRoster.topic(device, session),
      (device, topic) => this.teammateRoster.verifyTopic(device, topic));
    this.inputQueue.setTaskMoveBlocked((deviceId: string, sessionId: string): boolean =>
      this.tasks.findSessionById(sessionId, deviceId)?.taskMove !== undefined);
    this.messages.refreshInputProjection = (deviceId: string, sessionId: string): void => {
      void this.inputQueue.refresh(deviceId, sessionId);
      void this.interactions.refreshPending(deviceId, sessionId);
    };
    this.inputQueue.onInputAccepted((deviceId: string, sessionId: string, clientId: string): void => {
      this.messages.inputAccepted(deviceId, sessionId);
      this.unarchiveAfterSend(deviceId, sessionId);
      this.newSessionCreations.noteInputAccepted(deviceId, sessionId, clientId);
    });
    this.interactions.setLinkOpener((deviceId: string) => this.openLink(deviceId));
    this.goals.setLinkOpener((deviceId: string) => this.openLink(deviceId));
    this.inputQueue.attachmentAccess = this.newSessionCreations.attachmentAccess;
    this.newSessionCreations.attachmentAccess.token = (): Promise<string | null> => this.auth.getAccessToken();
    this.newSessionCreations.attachmentAccess.rememberImage = (deviceId: string, url: string, uri: string): void =>
      this.localAttachmentPreviews.remember(deviceId, url, uri);
    this.newSessionCreations.attach(
      this.client,
      this.tasks,
      this.inputQueue,
      this.messages,
      (deviceId: string) => this.openLink(deviceId),
      (deviceId: string): boolean => this.client.getStatus() === 'online'
        && this.tasks.deviceList.some((device: PresenceSnapshot): boolean =>
          device.deviceId === deviceId && device.online && device.remoteControlEnabled),
    );
    this.sideChats = new SideChatStore(this.client, this.tasks, (): string => this.moduleScope,
      (): string => RelayRoute.instance.cacheScope(this.auth.cacheAccountId),
      (device: string): Promise<void> => this.openLink(device),
      async (device: string, child: string): Promise<void> => {
        this.composerDrafts.clear(child, device);
        this.inputQueue.clearSession(child, device);
        const owner = this.usageCardOwner ? JSON.stringify([this.usageCardOwner,
          RelayRoute.instance.cacheScope(this.auth.cacheAccountId)]) : '';
        await this.composerAttachmentDrafts.save(owner, device, child, new ComposerAttachmentDraft());
      });
  }

  private pendingRelayLink: string = '';
  hasPendingRelayLink(): boolean { return this.pendingRelayLink.length > 0; }
  takePendingRelayLink(): string {
    const link = this.pendingRelayLink;
    this.pendingRelayLink = '';
    return link;
  }

  private loginUri: string = '';
  private loginExpiry: number = 0;
  private giftUri: string = '';

  takeLoginUri(): string {
    const value = this.loginUri;
    this.loginUri = '';
    return Date.now() < this.loginExpiry ? value : '';
  }

  readonly providerShareLinks: ProviderShareLinkIntent = new ProviderShareLinkIntent();

  get providerShareOwner(): string {
    return this.usageCardOwner && !this.auth.endingSession ? JSON.stringify([this.usageCardOwner, this.auth.sessionEpoch]) : '';
  }

  acceptProviderShareUri(uri: string): boolean {
    return this.providerShareLinks.receive(uri, this.providerShareOwner,
      this.auth.accountSwitchInProgress || this.auth.endingSession || this.taskAccountTransition.active);
  }

  async landingPage(): Promise<string> {
    const invited = this.pendingRelayLink.length > 0 || this.pendingModuleInvitation?.kind === 'shared'
      || this.providerShareLinks.link !== null;
    return !invited && await this.onboarding.eligible(this.auth.activeMembership) ? 'pages/OnboardingPage' : 'pages/TaskListPage';
  }

  hasGiftUri(): boolean { return !!this.giftUri; }

  takeGiftUri(): string {
    const value = this.giftUri;
    this.giftUri = '';
    return value;
  }

  announceTarget(): void {
    this.deepLinkListeners.forEach((listener: () => void): void => listener());
  }

  private dropPendingTargets(): void {
    QuickActions.take();
    this.pendingDeepLink = null;
    this.pendingModuleInvitation = null;
    this.pendingSharedOpen = null;
    this.pendingUsageCard = '';
    this.giftUri = '';
  }

  acceptQuickAction(action: Object | undefined, form: Object | undefined): boolean {
    if (!quickRequest(action, form)) return false;
    this.dropPendingTargets();
    return QuickActions.accept(action, form);
  }

  acceptDeepLinkUri(uri: string, deferChatInvitation: boolean = false): boolean {
    if (this.acceptProviderShareUri(uri)) return true;
    if (/^cindy(?:cn|dev)?:\/\/(app\/login|qr-login|download)\/?\?/i.test(uri) && uri.includes('cindy_login=')) {
      this.loginUri = uri;
      this.loginExpiry = Date.now() + 120000;
      this.deepLinkListeners.forEach((listener: () => void) => listener());
      return true;
    }
    if (/^cindy(?:cn|dev)?:\/\/gift[\/#]/i.test(uri)) {
      this.dropPendingTargets();
      this.giftUri = uri;
      this.deepLinkListeners.forEach((listener: () => void) => listener());
      return true;
    }
    if (parseRelayJoinLink(uri)) {
      this.pendingRelayLink = uri;
      this.deepLinkListeners.forEach((listener: () => void) => listener());
      return true;
    }
    if (this.acceptModuleInvitation(uri, deferChatInvitation)) return true;
    const intent = parseSessionDeepLink(uri);
    if (intent === null) return false;
    this.dropPendingTargets();
    this.pendingDeepLink = intent;
    for (let i = 0; i < this.deepLinkListeners.length; i++) this.deepLinkListeners[i]();
    return true;
  }

  moduleInvitationKind(text: string): string {
    if (externalChatInvite(text)) return 'chat';
    return this.sharedInvitationKind(text);
  }
  private sharedInvitationKind(text: string): string {
    try {
      if (parseSharedTaskLink(text)) return 'shared';
      if (parseOfficialSharedTaskInvitation(text, AppConfig.deviceLinkApiBaseUrl)) return 'shared';
    } catch (_error) {}
    return '';
  }
  private acceptModuleInvitation(text: string, deferChatInvitation: boolean): boolean {
    const chat = externalChatInvite(text);
    const kind = chat ? 'chat' : this.sharedInvitationKind(text);
    if (!kind) return false;
    const intent = new AppModuleInvitation(); intent.kind = kind; intent.invitation = chat || text;
    this.dropPendingTargets();
    this.pendingModuleInvitation = intent; this.moduleInvitationOwner = this.usageCardOwner;
    this.moduleInvitationExpires = Date.now() + 15 * 60000;
    if (!chat || !deferChatInvitation) this.deepLinkListeners.forEach((listener: () => void): void => listener());
    return true;
  }
  openSharedManagement(): void {
    if (!this.auth.isLoggedIn) return;
    const intent = new AppModuleInvitation(); intent.kind = 'shared';
    this.pendingModuleInvitation = intent; this.moduleInvitationOwner = this.usageCardOwner;
    this.moduleInvitationExpires = Date.now() + 15 * 60000;
    this.deepLinkListeners.forEach((listener: () => void): void => listener());
  }

  queueGroupPush(group: HostGroupPushRoute): void {
    const intent = new AppModuleInvitation();
    intent.kind = group.kind;
    intent.group = group;
    this.dropPendingTargets();
    this.pendingModuleInvitation = intent;
    this.moduleInvitationOwner = this.usageCardOwner;
    this.moduleInvitationExpires = Date.now() + 15 * 60000;
  }

  consumeModuleInvitation(): AppModuleInvitation | null {
    const intent = this.pendingModuleInvitation;
    if (!intent || !this.usageCardOwner) return null;
    const group = intent.group;
    if (group && (this.client.getStatus() !== 'online'
      || !this.tasks.deviceList.some((row): boolean => row.deviceId === group.deviceId))) return null;
    this.pendingModuleInvitation = null;
    return this.moduleInvitationExpires > Date.now() && (!this.moduleInvitationOwner || this.moduleInvitationOwner === this.usageCardOwner) ? intent : null;
  }

  peekPendingDeepLink(): SessionDeepLinkIntent | null {
    return this.pendingDeepLink;
  }

  consumePendingDeepLink(): SessionDeepLinkIntent | null {
    const intent = this.pendingDeepLink;
    this.pendingDeepLink = null;
    return intent;
  }

  onDeepLink(listener: () => void): () => void {
    this.deepLinkListeners.push(listener);
    return () => {
      const index = this.deepLinkListeners.indexOf(listener);
      if (index >= 0) this.deepLinkListeners.splice(index, 1);
    };
  }

  /**
   * 建立控制链路（link-open → link-accept），幂等：同一设备已建立则跳过。
   * 所有跨设备 invoke（订阅 / 历史 / 发送 / 交互）都依赖它。
   * 连接未就绪时先等待（最多 5s）；link-accept 8s 超时不阻塞后续（失败走重试）。
   */
  /**
   * 与桌面 / Mobile 一致：电脑接收了已归档任务里的消息，任务自动取消归档。属于任务本身而不是页面，
   * 用户离开页面也照做；同一任务按顺序执行，后一笔在前一笔结束后按当时状态重新判断。
   * 失败不影响已送达的消息，任务保持已归档、不弹错误（对齐 Mobile unarchiveAfterSend）。
   */
  private unarchiveAfterSend(deviceId: string, sessionId: string): void {
    if (this.isSharedTaskPeer(deviceId)) return;
    const key = `${deviceId}:${sessionId}`;
    const run = (this.unarchiveRuns.get(key) ?? Promise.resolve()).then(async (): Promise<void> => {
      const session = this.tasks.findSessionById(sessionId, deviceId);
      if (session === undefined || session.status !== 'archived' || session.orcaRole === 'worker') return;
      const patch = new SessionMetaPatch();
      patch.status = 'active';
      await this.tasks.patchSession(deviceId, sessionId, patch);
    }).catch((): void => {});
    this.unarchiveRuns.set(key, run);
    void run.finally((): void => {
      if (this.unarchiveRuns.get(key) === run) this.unarchiveRuns.delete(key);
    });
  }

  private teammateAvatarFailure(reason: string): string {
    hilog.debug(0, 'CindyCompanionPerf', 'avatar_failure reason=%{public}s', reason);
    return '';
  }

  private async readTeammateAvatar(deviceId: string, value: string, epoch: number,
    routeGeneration: number): Promise<string> {
    const current = (): boolean => epoch === this.auth.sessionEpoch && routeGeneration === RelayRoute.instance.generation;
    let stage = 'link_failed';
    try {
      await this.openLink(deviceId);
      if (!current() || !this.hasDeviceLink(deviceId)) return '';
      stage = 'media_fetch_failed';
      const media = await this.messages.fetchRemoteMedia(deviceId, value, true);
      if (!current()) return '';
      if (!/^image\/(?:png|jpeg|webp)$/.test(media.mimeType)) return this.teammateAvatarFailure('unsupported_mime');
      if (media.inlineBase64) return 'data:' + media.mimeType + ';base64,' + media.inlineBase64;
      stage = 'auth_failed';
      const token = await this.auth.getAccessToken();
      if (!current()) return '';
      if (!token || !media.ossKey) return this.teammateAvatarFailure('missing_media_or_auth');
      stage = 'presign_failed';
      const source = await presignGet(media.ossKey, token);
      if (!current()) return '';
      // Fetch the same image GET that ArkUI previously issued so only image bytes, not the presign, are saved.
      stage = 'avatar_download_failed';
      const bytes = decodeInlineFile(source) ?? await this.http.downloadBytes(source, 15000);
      if (!current()) return '';
      return 'data:' + media.mimeType + ';base64,' + new util.Base64Helper().encodeToStringSync(new Uint8Array(bytes));
    } catch (_error) {
      return current() ? this.teammateAvatarFailure(stage) : '';
    }
  }

  private pendingTaskReads: Map<string, Map<string, TaskReadReceipt>> = new Map();
  private taskReadsInFlight: Set<string> = new Set();

  markTaskRead(deviceId: string, sessionId: string): void {
    if (!this.auth.isLoggedIn || this.isSharedTaskPeer(deviceId) || this.client.hasScopedPeer(deviceId)
      || this.tasks.remoteControlDecisionFor(deviceId) === false) return;
    const pending = this.pendingTaskReads.get(deviceId) ?? new Map<string, TaskReadReceipt>();
    const previous = pending.get(sessionId);
    const connection = this.client.connectionIdentity(deviceId);
    if (!previous || (previous.confirmed && previous.connection !== connection)) {
      const receipt = new TaskReadReceipt();
      receipt.epoch = this.auth.sessionEpoch;
      receipt.marker = this.tasks.readActivityMarker(this.tasks.findSessionById(sessionId, deviceId));
      receipt.connection = connection;
      receipt.needsSnapshot = !this.linkedDevices.has(deviceId) || this.localNetworkUnavailable;
      pending.set(sessionId, receipt);
      this.pendingTaskReads.set(deviceId, pending);
      receipt.activity = this.tasks.clearReadAttention(deviceId, sessionId);
    }
    this.flushTaskReads(deviceId);
  }

  private flushTaskReads(deviceId: string): void {
    const pending = this.pendingTaskReads.get(deviceId);
    if (!pending || !this.appInForeground || !this.linkedDevices.has(deviceId)
      || this.localNetworkUnavailable || this.client.getStatus() !== 'online') return;
    const epoch = this.auth.sessionEpoch;
    pending.forEach((receipt: TaskReadReceipt, sessionId: string): void => {
      if (receipt.epoch !== epoch || !this.auth.isLoggedIn) { pending.delete(sessionId); return; }
      if (receipt.confirmed || this.taskReadNeedsSnapshot(deviceId, receipt)) return;
      const key = JSON.stringify([deviceId, sessionId, epoch]);
      if (this.taskReadsInFlight.has(key)) return;
      this.taskReadsInFlight.add(key);
      const generation = this.linkGeneration;
      const connection = receipt.connection;
      const options = new DlInvokeOptions();
      options.channel = 'notification:clear-session-attention';
      options.args = [sessionId, 'explicit'];
      options.preSend = (): void => {
        if (epoch !== this.auth.sessionEpoch || generation !== this.linkGeneration
          || connection !== this.client.connectionIdentity(deviceId) || receipt.needsSnapshot
          || this.pendingTaskReads.get(deviceId) !== pending || pending.get(sessionId) !== receipt) throw new Error('TASK_READ_SUPERSEDED');
      };
      void this.client.invoke(deviceId, options).then((reply): void => {
        unwrapInvokeResult(reply);
        if (connection === this.client.connectionIdentity(deviceId) && pending.get(sessionId) === receipt) {
          this.confirmTaskRead(pending, sessionId, receipt);
        }
      }).catch((error: Error): void => {
        if (this.pendingTaskReads.get(deviceId) !== pending || pending.get(sessionId) !== receipt) return;
        if (epoch !== this.auth.sessionEpoch || connection !== this.client.connectionIdentity(deviceId)) return;
        const failure = taskReadFailure(error);
        if (failure === 'replay') {
          receipt.needsSnapshot = true;
          return;
        }
        if (failure === 'confirm') {
          this.confirmTaskRead(pending, sessionId, receipt);
          return;
        }
        pending.delete(sessionId);
        this.tasks.restoreReadAttention(deviceId, sessionId, receipt.activity);
      }).finally((): void => {
        this.taskReadsInFlight.delete(key);
        const current = this.pendingTaskReads.get(deviceId);
        if (current?.size === 0) this.pendingTaskReads.delete(deviceId);
        const next = current?.get(sessionId);
        if (generation !== this.linkGeneration || (next !== undefined && (next !== receipt || next.connection !== connection))) {
          this.flushTaskReads(deviceId);
        }
      });
    });
  }

  private confirmTaskRead(pending: Map<string, TaskReadReceipt>, sessionId: string, receipt: TaskReadReceipt): void {
    if (receipt.activity) receipt.confirmed = true;
    else pending.delete(sessionId);
  }

  private taskReadNeedsSnapshot(deviceId: string, receipt: TaskReadReceipt): boolean {
    return receipt.needsSnapshot || receipt.connection !== this.client.connectionIdentity(deviceId);
  }

  private reconcileTaskReadSnapshot(deviceId: string, sessionId: string, phase: string, attention: boolean,
    token: string, marker: string): boolean {
    const pending = this.pendingTaskReads.get(deviceId);
    const receipt = pending?.get(sessionId);
    if (!receipt || !pending) return false;
    const previous = receipt.activity;
    if (attention && previous) {
      const decision = taskReadSnapshotDecision(previous.phase, phase, previous.completionToken, token,
        receipt.confirmed ? '' : receipt.marker, marker, this.taskReadNeedsSnapshot(deviceId, receipt), receipt.confirmed);
      if (decision === 'hold') return true;
      if (decision === 'verified') {
        if (!receipt.confirmed) {
          receipt.connection = this.client.connectionIdentity(deviceId);
          receipt.needsSnapshot = false;
        }
        return true;
      }
    }
    pending.delete(sessionId);
    if (!pending.size) this.pendingTaskReads.delete(deviceId);
    return false;
  }

  private acceptTaskReadActivity(deviceId: string, payload: Object | undefined): boolean {
    const activity = recordOrEmpty(payload);
    const sessionId = readStr(activity, 'sessionId');
    const pending = this.pendingTaskReads.get(deviceId);
    const receipt = pending?.get(sessionId);
    if (!receipt || !pending) return true;
    const phase = readStr(activity, 'phase');
    const token = readStr(activity, 'completionToken');
    const previous = receipt.activity;
    const detail = readStr(activity, 'compactDetail');
    if (activity['attention'] === true && previous && previous.phase === phase &&
      (previous.completionToken || token ? previous.completionToken === token : previous.compactDetail === detail)) return false;
    pending.delete(sessionId);
    if (!pending.size) this.pendingTaskReads.delete(deviceId);
    return true;
  }

  get composerDraftOwner(): string {
    return this.usageCardOwner ? JSON.stringify([this.usageCardOwner,
      RelayRoute.instance.cacheScope(this.auth.cacheAccountId)]) : '';
  }

  composerDraftConnection(device: string): string {
    const peer = this.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === device);
    return !device || this.taskAccountTransition.active || this.isSharedTaskPeer(device) || !this.composerDraftOwner
      || this.client.getStatus() !== 'online' || peer?.online !== true || !peer.remoteControlEnabled
      ? '' : JSON.stringify([this.moduleScope, this.client.connectionIdentity(device)]);
  }

  private async invokeComposerDraft(device: string, channel: string, args: Object[]): Promise<Object | undefined> {
    const scope = this.moduleScope;
    if (!this.composerDraftConnection(device) || (channel !== DRAFT_GET && channel !== DRAFT_MUTATE)) {
      throw new Error('REMOTE_DISABLED');
    }
    await this.openLink(device);
    const identity = this.composerDraftConnection(device);
    const verify = (): void => {
      if (!identity || !this.linkedDevices.has(device) || scope !== this.moduleScope
        || identity !== this.composerDraftConnection(device)) throw new Error('OWNER_CHANGED');
    };
    verify();
    const opts = new DlInvokeOptions();
    opts.channel = channel;
    opts.args = args;
    opts.preSend = verify;
    if (channel === DRAFT_MUTATE) opts.timeoutMs = 30000;
    const result = await this.client.invoke(device, opts);
    verify();
    return unwrapInvokeResult(result);
  }

  async readComposerDraftImage(device: string, reference: string, current: () => boolean): Promise<string> {
    const identity = this.composerDraftConnection(device);
    const verify = (): void => {
      if (!identity || !current() || identity !== this.composerDraftConnection(device)) throw new Error('OWNER_CHANGED');
    };
    const media = await this.messages.fetchRemoteMedia(device, reference, true, false, verify, false);
    if (media.inlineBase64 && /^image\/[a-z0-9.+-]+$/i.test(media.mimeType)) {
      return `data:${media.mimeType};base64,${media.inlineBase64}`;
    }
    if (!media.ossKey) return '';
    const token = await this.auth.getAccessToken();
    verify();
    return token ? presignGet(media.ossKey, token) : '';
  }

  modelRouteDeviceName(host: string, deviceId: string, text: (key: string, args: string[]) => string): string {
    const owner = this.remoteAgentCatalogs.receivedShareOwner(host, deviceId);
    if (owner) return text('v142_share_picker_name', [owner]);
    const presence = this.tasks.deviceList.find((row: PresenceSnapshot): boolean => row.deviceId === deviceId);
    return knownDeviceName(deviceId, presence?.deviceName ?? '', [this.tasks.messageSourceDeviceNames])
      || text('v143_other_computer', []);
  }

  async openLink(deviceId: string): Promise<void> {
    if (deviceId.length > 128) {
      if (!this.client.hasScopedPeer(deviceId) || this.client.getStatus(deviceId) !== 'online') {
        throw new Error('ACCESS_REVOKED');
      }
      return;
    }
    if (this.linkedDevices.has(deviceId)) {
      return;
    }
    const existing = this.linkOperations.get(deviceId);
    if (existing !== undefined) {
      await existing;
      return;
    }
    const operation = this.openLinkOnce(deviceId);
    this.linkOperations.set(deviceId, operation);
    try {
      await operation;
    } finally {
      if (this.linkOperations.get(deviceId) === operation) {
        this.linkOperations.delete(deviceId);
      }
    }
  }

  private replayHostReads(device: string): void {
    if (this.appInForeground) void this.teammateRoster.replayReads(device).catch((): void => {});
    const owner = this.cloudChat.ownerKey();
    if (!owner || !this.appInForeground) return;
    const epoch = this.auth.sessionEpoch;
    const adapter = new ChatResourceAdapter((target: string, channel: string, args: Object[]): Promise<Object | undefined> =>
      this.invokeOwnedModule(target, channel, args, undefined, (): boolean =>
        this.appInForeground && epoch === this.auth.sessionEpoch && owner === this.cloudChat.ownerKey()), device, AppConfig.locale);
    void this.pendingHostReads.replay(owner, device, (group: string, input: Record<string, Object>): Promise<Object | undefined> =>
      adapter.replayRead(group, input)).catch((): void => {});
  }

  private recoverPeerReads(deviceId: string, linkOpened: boolean = false): void {
    if (!this.appInForeground) return;
    this.messages.recoverPeerReads(deviceId, linkOpened);
    this.interactions.recoverPeerReads(deviceId);
  }

  private async openLinkOnce(deviceId: string): Promise<void> {
    const authEpoch = this.auth.sessionEpoch;
    const scope = this.client.linkScope(deviceId);
    await this.client.waitUntilOnline(5000);
    const linkGeneration = this.linkGeneration;
    const opts = new DlOpenLinkOptions();
    opts.current = (): boolean => authEpoch === this.auth.sessionEpoch && scope() && this.auth.isLoggedIn;
    opts.controllerName = 'Cindy Harmony';
    opts.appVersion = AppConfig.appVersion;
    opts.capabilities = OWNER_CONTROLLER_CAPABILITIES.slice();
    try {
      if (RelayRoute.instance.parallelLegacy) {
        await this.announceAgentNet(deviceId, opts);
        if (linkGeneration !== this.linkGeneration || authEpoch !== this.auth.sessionEpoch) return;
      }
      await Promise.race([
        this.client.openLink(deviceId, opts),
        delay(8000).then(() => {
          throw new Error('Device Link open-link timeout');
        }),
      ]);
      // 只有真实 link-accept 才标记；超时必须允许下一次调用重试。
      if (linkGeneration !== this.linkGeneration
        || authEpoch !== this.auth.sessionEpoch
        || this.client.getStatus() !== 'online'
        || !this.auth.isLoggedIn) return;
      this.linkedDevices.add(deviceId);
      this.recoverPeerReads(deviceId, true);
      if (this.appInForeground) this.restoreDeviceSubscription(deviceId);
      this.teammateDisplay()?.linkOpened(deviceId);
      this.modulePushListeners.forEach((listener): void => listener(deviceId, 'link-opened', undefined));
      this.tasks.setOrcaWorkerActivityHost(deviceId, this.client.hasPeerCapability(deviceId, ORCA_WORKER_ACTIVITY_CAPABILITY));
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'openLink failed: %{public}s', safeErrorMessage(e));
    }
  }

  /**
   * Mobile routedClient's legacy probe: a computer that saw this device on Device Link keeps answering there until a
   * link-open on Device Link states Agent-Net "on". The probe link is closed before opening on Agent-Net, as Mobile does.
   * The computer may not be on Device Link at all (Agent-Net only), so a failed probe does not stop the Agent-Net link.
   */
  private async announceAgentNet(deviceId: string, opts: DlOpenLinkOptions): Promise<void> {
    if (this.agentNetAnnouncedGeneration !== this.linkGeneration) {
      this.agentNetAnnounced.clear();
      this.agentNetAnnouncedGeneration = this.linkGeneration;
    }
    if (this.agentNetAnnounced.has(deviceId)) return;
    this.agentNetAnnounced.add(deviceId);
    if (!await this.parallelLegacy.waitUntilOnline(5000)) return;
    try {
      await this.parallelLegacy.openLink(deviceId, opts, 8000);
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'agent-net probe failed: %{public}s', safeErrorMessage(e));
    } finally {
      // Also after a timeout: a late link-accept must not leave the probe link open on the computer.
      this.parallelLegacy.closeLink(deviceId, 'user');
    }
  }

  async init(context: common.Context): Promise<void> {
    this.sharedContext = context as common.UIAbilityContext;
    if (this.usageCards === null) this.usageCards = createHarmonyUsageCardStore(context);
    await this.ensureIncomingShare(context);
    this.inputQueue.initPersistence(context);
    this.composerDraftSync.invoke = (device: string, channel: string, args: Object[]): Promise<Object | undefined> =>
      this.invokeComposerDraft(device, channel, args);
    await Promise.all([
      this.auth.init(context),
      this.localDrafts.init(context),
      this.composerDraftSync.init(context),
      this.composerAttachmentDrafts.init(context),
      this.richAnswerStorage.init(context),
      this.taskListPreferences.init(context),
      this.newSessionPreferences.init(context),
      this.taskForks.init(context),
      this.sideChats.init(context),
      this.promptRecommendationPreference.init(context),
      this.companionReplyTargetPreference.init(context),
      this.remoteModelPreferences.init(context),
      this.modelDisplayNames.init(context),
      this.taskListSnapshot.init(context),
      this.teammateDisplayCache.init(context),
      this.pluginDisplay.init(context).catch((): void => this.logPluginCacheFailure()),
      this.taskCompletionPushPreference.init(context),
      this.voiceDictionary.init(context),
      getVoiceHistoryStore().init(context),
      this.voiceInputPreferences.init(context),
      this.readingAppearance.init(context),
      Promise.resolve().then((): void => this.chatHistoryFiles.init(context.filesDir)).catch((): void => {}),
      this.settingsStore.init(context).then(async (): Promise<void> => {
        try {
          const cache = await preferences.getPreferences(context, { name: HOME_GROUP_CACHE_FILE });
          await this.homeGroupSnapshot.init(cache, this.settingsStore);
        } catch (_) {}
        try {
          for (const prefix of RETIRED_CHAT_HISTORY_KEYS) await this.settingsStore.removeKeysWithPrefix(prefix);
        } catch (_) {}
      }),
      this.messages.initCache(context),
    ]);
    this.selfDeviceName = (await this.settingsStore.get(KEY_SELF_DEVICE_NAME, '')).trim();
    await this.newSessionPreferences.setAccountScope(this.auth.cacheAccountId);
    await this.remoteModelPreferences.setAccountScope(this.auth.cacheAccountId);
    await this.modelDisplayNames.setAccountScope(this.auth.cacheAccountId);
    await this.taskCompletionPush.init(context);
  }

  private clearCreationAssets(): void {
    const context = this.sharedContext;
    if (context === null) return;
    try { new CreationAttachmentFiles(context).clear(); } catch (_) {}
  }

  private restoreDurableCreations(): void {
    const context = this.sharedContext;
    if (context === null || !this.auth.isLoggedIn) return;
    this.newSessionCreations.restoreDurableCreations((params: NewSessionCreationParams): void =>
      bindDurableCreation(params, context, this));
  }

  /** 登录态确认后、网络握手前恢复可丢弃的任务列表首屏快照。 */
  taskListSnapshotReady: Promise<void> = Promise.resolve();

  restoreTaskListSnapshot(): Promise<void> {
    this.taskListSnapshotReady = this.hydrateTaskListSnapshot();
    return this.taskListSnapshotReady;
  }

  private async hydrateTaskListSnapshot(): Promise<void> {
    const epoch = this.auth.sessionEpoch;
    const accountId = this.auth.cacheAccountId;
    // A stored custom route that cannot be read must still allow Settings to open; never connect officially.
    try { await RelayRoute.instance.prepare(accountId); } catch (_error) { return; }
    if (epoch !== this.auth.sessionEpoch) return;
    void this.newSessionPreferences.setAccountScope(accountId);
    void this.remoteModelPreferences.setAccountScope(accountId);
    void this.modelDisplayNames.setAccountScope(accountId);
    const routeScope = RelayRoute.instance.cacheScope(accountId);
    this.taskListSnapshot.setAccountScope(routeScope);
    this.scopeTeammateDisplay(routeScope);
    this.messages.setCacheAccountScope(routeScope);
    this.inputQueue.setAccountScope(routeScope, this.usageCardOwner);
    this.voiceDictionary.setAccountScope(accountId);
    this.tasks.hydrateTaskListSnapshot(this.taskListSnapshot.restore());
    this.restoreDurableCreations();
  }

  async activateRelay(expectCustom: boolean = false): Promise<void> {
    if (expectCustom) await this.taskCompletionPush.bridge.leave();
    const epoch = this.auth.sessionEpoch;
    this.client.stop();
    this.routingStore.setScope('', this.auth.sessionEpoch);
    this.deviceLoadInFlight = undefined;
    RelayRoute.instance.reset();
    this.taskListSnapshot.setAccountScope('');
    this.scopeTeammateDisplay('');
    this.tasks.clearAll();
    this.orca.clear();
    this.teammateRoster.clear();
    this.taskProjectOrder.clearAll();
    this.taskProjectAliases.clearAll();
    this.remoteAgentCatalogs.clearAll();
    await this.messages.clearAllCachedSessions();
    if (epoch !== this.auth.sessionEpoch || !this.auth.isLoggedIn) return;
    await RelayRoute.instance.prepare(this.auth.cacheAccountId);
    if (epoch !== this.auth.sessionEpoch) return;
    if (expectCustom && !RelayRoute.instance.custom) throw new Error('RELAY_ACTIVATION_FAILED');
    const scope = RelayRoute.instance.cacheScope(this.auth.cacheAccountId);
    this.taskListSnapshot.setAccountScope(scope);
    this.scopeTeammateDisplay(scope);
    this.messages.setCacheAccountScope(scope);
    this.inputQueue.setAccountScope(scope, this.usageCardOwner);
    if (this.sharedRuntime?.current()) {
      const access = this.sharedRuntime.store.access;
      const guest = access ? this.sharedRuntime.guest(access.target.peer) : null;
      if (guest) {
        this.tasks.upsertSession(guest.target.peer, parseSession(recordOrEmpty(guest.session)));
        for (const owner of this.interactions.sessionOwners(guest.target.peer, guest.target.sessionId)) {
          void this.messages.openSession(guest.target.peer, guest.target.sessionId, owner);
        }
      }
    }
    this.client.start();
  }

  async useOfficialRelay(): Promise<void> {
    await this.taskCompletionPush.bridge.leave();
    // Both connections stop before the route forgets the membership they connect with.
    this.client.stop();
    await RelayRoute.instance.official(this.auth.cacheAccountId);
    await this.activateRelay();
  }

  /** Scope is refreshed before every public access; no page owns a parallel routing client. */
  get modelRouting(): ModelRoutingStore {
    this.routingStore.setScope(JSON.stringify([
      RelayRoute.instance.cacheScope(this.auth.cacheAccountId), this.auth.sessionEpoch]), this.linkGeneration);
    return this.routingStore;
  }

  // A transient link generation fences RPCs, but does not renew or revoke a display lease.
  get catalogOwnerScope(): string {
    return this.auth.isLoggedIn ? JSON.stringify([RelayRoute.instance.cacheScope(this.auth.cacheAccountId),
      RelayRoute.instance.generation, this.auth.sessionEpoch]) : '';
  }

  get moduleScope(): string {
    return this.auth.isLoggedIn ? JSON.stringify([RelayRoute.instance.cacheScope(this.auth.cacheAccountId),
      this.auth.sessionEpoch, this.linkGeneration]) : '';
  }

  isSharedTaskPeer(deviceId: string): boolean { return invokePhysicalPeerId(deviceId) !== deviceId; }

  get usageCardOwner(): string {
    return this.auth.isLoggedIn && this.auth.cacheAccountId
      ? JSON.stringify([AppConfig.region, this.auth.cacheAccountId]) : '';
  }

  private ensureIncomingShare(context: common.Context): Promise<void> {
    if (this.incomingReady !== null) return this.incomingReady;
    const inbox = new IncomingShareStore(new HarmonyIncomingShareStorage(context), new HarmonyIncomingShareStaging(context));
    this.incomingShare = inbox;
    this.incomingComposer = createHarmonyIncomingComposerBridge(context);
    this.incomingReceiver = new HarmonyIncomingShareReceiver(inbox);
    // Do not bind the empty pre-restore identity: it would discard valid pending
    // shares from the account whose credentials Index restores next.
    this.incomingReady = inbox.expire();
    return this.incomingReady;
  }

  async accountClientsReady(): Promise<void> {
    this.accountClientsRestored = true;
    await this.syncUsageCardOwner();
    await this.incomingShare?.setOwner(this.usageCardOwner);
    await this.incomingComposer?.setOwner(this.usageCardOwner, this.auth.sessionEpoch);
  }

  async receiveIncomingShare(context: common.Context, want: Want): Promise<boolean> {
    if (!isIncomingShareWant(want)) return false;
    try {
      await this.ensureIncomingShare(context);
      const ownBundle = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).name;
      const received = await this.incomingReceiver?.receive(want, ownBundle) ?? false;
      this.incomingShareError = false;
      this.deepLinkListeners.forEach((listener: () => void): void => listener());
      return received;
    } catch (_error) {
      this.incomingShareError = true;
      this.deepLinkListeners.forEach((listener: () => void): void => listener());
      return false;
    }
  }

  private async syncUsageCardOwner(): Promise<void> {
    await this.usageCards?.setOwner(this.usageCardOwner, this.auth.sessionEpoch);
    if (this.usageCards) void scheduleUsageRefresh(this.usageCards).catch((): void => {});
    this.startUsageRefresh();
  }

  private invalidateUsageDevice(id: string): void {
    void this.usageCards?.invalidateDevice(id).catch((): void => {
      hilog.warn(DOMAIN, TAG, 'usage card invalidation failed');
    });
  }

  private startUsageRefresh(): void {
    clearInterval(this.usageInterval);
    if (!this.appInForeground || !this.usageCardOwner) return;
    this.usageInterval = setInterval(() => this.refreshCards(), 5 * 60 * 1000);
  }

  private refreshCards(): void {
    if (!this.usageCards || this.client.getStatus() !== 'online' || !this.appInForeground) return;
    const epoch = this.auth.sessionEpoch;
    const revision = RelayRoute.instance.generation;
    void refreshUsageCards(this.usageCards, this.client, this.tasks.deviceList, this.usageCardOwner, epoch,
      (): boolean => this.appInForeground && epoch === this.auth.sessionEpoch && revision === RelayRoute.instance.generation,
      (device: string): Promise<void> => this.openLink(device))
      .catch((): void => {});
  }

  async syncUsageCards(results: Map<string, UsageComputerState>, epoch: number, started: number): Promise<void> {
    if (epoch !== this.auth.sessionEpoch || !this.usageCardOwner || !results.size) return;
    await this.usageCards?.syncComputers(this.usageCardOwner, epoch, results, started);
  }

  acceptUsageCard(formId: string): boolean {
    if (!formId || formId.length > 128 || /[\u0000-\u001f]/.test(formId)) return false;
    this.dropPendingTargets();
    this.pendingUsageCard = formId;
    return true;
  }

  consumeUsageCardTarget(): UsageCardTarget | null {
    if (!this.pendingUsageCard || !this.usageCards || !this.usageCardOwner) return null;
    const id = this.pendingUsageCard;
    this.pendingUsageCard = '';
    const device = this.usageCards.target(id, this.usageCardOwner);
    if (device === null) return null;
    const target = new UsageCardTarget(); target.formId = id; target.deviceId = device;
    return target;
  }

  onModulePush(listener: (device: string, channel: string, payload: Object | undefined) => void): () => void {
    this.modulePushListeners.add(listener);
    return (): void => { this.modulePushListeners.delete(listener); };
  }

  canReadWorkdir(device: string, workdir: string): boolean {
    return !!this.moduleScope && !!workdir && !this.isSharedTaskPeer(device) &&
      this.tasks.deviceList.some((row: PresenceSnapshot): boolean =>
        row.deviceId === device && row.remoteControlEnabled);
  }

  async invokeOwnedWorkdir(device: string, request: WorkdirRequest, current: () => boolean): Promise<Object | undefined> {
    const scope = this.moduleScope;
    const allowed = (): boolean => current() && scope === this.moduleScope &&
      this.canReadWorkdir(device, request.workdir);
    if (!allowed() || !isWorkdirRead(request.op) || !safeWorkdirRelative(request.relPath ?? '')) {
      throw new Error('REMOTE_DISABLED');
    }
    await this.openLink(device);
    const requireOwner = (): void => { if (!allowed()) throw new Error('OWNER_CHANGED'); };
    requireOwner();
    const options = new DlInvokeOptions();
    options.channel = 'file-browser:remote-op';
    options.args = [request];
    options.timeoutMs = 30000;
    options.preSend = requireOwner;
    const reply = await this.client.invoke(device, options);
    requireOwner();
    return unwrapInvokeResult(reply);
  }

  onWorkdirChanged(device: string, workdir: string, current: () => boolean, callback: () => void): () => void {
    const listener = new WorkdirWatchListener(device, workdir, callback, current);
    this.workdirWatchListeners.add(listener);
    return (): void => { this.workdirWatchListeners.delete(listener); };
  }

  async subscribeWorkdir(device: string, workdir: string, current: () => boolean): Promise<void> {
    const scope = this.moduleScope;
    const allowed = (): boolean => current() && scope === this.moduleScope &&
      this.canReadWorkdir(device, workdir) && this.appInForeground;
    if (!allowed()) throw new Error('REMOTE_DISABLED');
    await this.openLink(device);
    if (!allowed()) throw new Error('OWNER_CHANGED');
    await this.client.subscribe(device, ['fs-watch:' + workdir]);
    if (!allowed()) throw new Error('OWNER_CHANGED');
  }

  async releaseWorkdir(device: string, workdir: string, scope: string): Promise<void> {
    if (scope !== this.moduleScope || !this.canReadWorkdir(device, workdir) ||
      this.client.getStatus() !== 'online') return;
    await this.client.unsubscribe(device, ['fs-watch:' + workdir]);
  }

  async modelPickerFavorites(device: string, channel: 'maker:model-favorites:get' | 'maker:model-favorites:apply',
    args: Object[], current: () => boolean): Promise<Object | undefined> {
    const scope = this.moduleScope;
    const check = (): void => {
      if (!scope || scope !== this.moduleScope || !current() || this.isSharedTaskPeer(device)
        || !this.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === device && row.remoteControlEnabled)) {
        throw new Error('REMOTE_DISABLED');
      }
    };
    if (channel !== 'maker:model-favorites:get' && channel !== 'maker:model-favorites:apply') throw new Error('REMOTE_DISABLED');
    check();
    await this.openLink(device);
    check();
    const request = new DlInvokeOptions();
    request.channel = channel;
    request.args = args;
    request.preSend = check;
    const result = unwrapInvokeResult(await this.client.invoke(device, request));
    check();
    return result;
  }

  newSessionWorktreeLedgerKey(device: string): string {
    return JSON.stringify([this.usageCardOwner, RelayRoute.instance.cacheScope(this.auth.cacheAccountId), device]);
  }

  newSessionWorktree(device: string, current: () => boolean): NewSessionWorktreeInvoke {
    const scope = this.moduleScope;
    const owned = (): boolean => current() && scope.length > 0 && scope === this.moduleScope
      && !this.isSharedTaskPeer(device) && this.tasks.deviceList.some((row: PresenceSnapshot): boolean =>
        row.deviceId === device && row.remoteControlEnabled);
    return async (channel, args): Promise<Object | undefined> => {
      if (!NEW_SESSION_WORKTREE_CHANNELS.includes(channel) || !owned()) throw new Error('REMOTE_DISABLED');
      await this.openLink(device);
      const requireOwner = (): void => { if (!owned()) throw new Error('OWNER_CHANGED'); };
      requireOwner();
      const options = new DlInvokeOptions();
      options.channel = channel;
      options.args = args;
      options.timeoutMs = channel === 'worktree:create' || channel === 'worktree:restore-for-session' ? 300000
        : channel === 'worktree:cancel-precreated' || channel === 'worktree:discard-precreated' ? 60000 : 10000;
      options.preSend = requireOwner;
      const reply = await this.client.invoke(device, options);
      requireOwner();
      return unwrapInvokeResult(reply);
    };
  }

  async invokeOwnedModule(device: string, channel: string, args: Object[], timeoutMs?: number, current?: () => boolean): Promise<Object | undefined> {
    const allowed = ['git-context:pr-refs:list', 'git-context:pr-refs:manage', 'git-context:pr-status', 'git-context:mr-status',
      'local-db:orca-workflows:list-workers-by-lead', 'local-db:sessions:project-archive', 'local-db:recent-workdirs:remove',
      'local-db:task-tags:execute', 'local-db:bots:dm-thread:list', 'local-db:sessions:get', 'local-db:sessions:patch-meta',
      'maker:session-background-tasks:list', 'maker:schedule:list-sidebar-index-runs', 'notification:clear-session-attention', 'notification:mark-session-unread', 'worktree:removal-preview',
      'sidebar-settings:get-project-aliases', 'sidebar-settings:set-project-info',
      'sidebar-settings:get-project-icon-image', 'sidebar-settings:get-project-auto-icon',
      'device-link:remote-desktop:v1', 'device-link:remote-terminal:v1', 'maker:machine:status', 'device-link:peer-app-update:v1',
      'maker:remote-resources:manifest', 'maker:remote-resources:list',
      'maker:remote-resources:get', 'maker:remote-resources:invoke', 'fs:list-dir', 'maker:shared-task',
      'local-db:subagent-runs:detail', 'local-db:subagent-runs:transcript', 'maker:pi-subagent:control',
      'maker:schedule:list', 'maker:schedule:get', 'maker:schedule:list-runs',
      'maker:schedule:mark-run-read', 'maker:schedule:mark-schedule-runs-read', 'maker:schedule:delete-run',
      'maker:schedule:create', 'maker:schedule:update', 'maker:schedule:get-inflight-count',
      'maker:schedule:pause', 'maker:schedule:resume', 'maker:schedule:run-now', 'maker:schedule:delete',
      'maker:project-automation:remove-schedule', 'maker:usage:codex-rate-limits',
      'maker:usage:codex-rate-limit-reset', 'maker:usage:codex-reset-auto-use',
      'maker:provider:list', 'provider-group:remote', 'maker:bot-delegations:list', 'local-db:recent-workdirs:list'];
    const scope = this.moduleScope;
    const ownsDevice = (): boolean => scope.length > 0 && this.moduleScope === scope
      && this.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === device && row.remoteControlEnabled);
    const authorized = (): boolean => ownsDevice() && (current === undefined || current());
    if (allowed.indexOf(channel) < 0 || !authorized()) throw new Error('REMOTE_DISABLED');
    await this.openLink(device);
    if (!authorized()) throw new Error('OWNER_CHANGED');
    const options = new DlInvokeOptions();
    options.channel = channel; options.args = args; options.timeoutMs = timeoutMs;
    options.preSend = (): void => { if (!authorized()) throw new Error('OWNER_CHANGED'); };
    const response = await this.client.invoke(device, options);
    const desktopStart = channel === 'device-link:remote-desktop:v1' && recordOrEmpty(args[0])['op'] === 'start';
    if (!(desktopStart ? ownsDevice() : authorized())) throw new Error('OWNER_CHANGED');
    return unwrapInvokeResult(response);
  }

  createOwnedHostMedia(): OwnedHostMedia {
    const scope = this.moduleScope;
    const current = (device: string): boolean => !!scope && scope === this.moduleScope && device.length <= 128
      && this.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === device && row.remoteControlEnabled);
    return new OwnedHostMedia({ current,
      fetch: async (device, reference, thumbnail, guard, skipCache) => {
        guard(); await this.openLink(device); guard();
        return this.messages.fetchRemoteMedia(device, reference, thumbnail, skipCache, guard);
      },
      presign: async (key: string): Promise<string> => {
        const token = await this.auth.getAccessToken();
        if (!token || scope !== this.moduleScope) throw new Error('OWNER_CHANGED');
        const value = await presignGet(key, token);
        if (scope !== this.moduleScope) throw new Error('OWNER_CHANGED'); return value;
      },
      remove: async (key: string): Promise<void> => {
        const token = await this.auth.getAccessToken();
        if (token && scope === this.moduleScope) await deleteUpload(key, token);
      },
    });
  }

  get sharedTasks(): SharedTasksStore | null { return this.sharedRuntime?.store ?? null; }
  sharedGuest(peer: string): SharedTaskReadyTransport | null { return this.sharedRuntime?.guest(peer) ?? null; }

  prepareSharedTasks(): Promise<SharedTasksStore> {
    if (this.sharedRuntime?.current()) return Promise.resolve(this.sharedRuntime.store);
    if (this.sharedPreparing) return this.sharedPreparing;
    const epoch = this.auth.sessionEpoch;
    const run = this.createSharedTasks(epoch).finally((): void => { if (this.sharedPreparing === run) this.sharedPreparing = null; });
    this.sharedPreparing = run; return run;
  }
  private async createSharedTasks(epoch: number): Promise<SharedTasksStore> {
    const device = await this.auth.ensureDeviceId();
    if (epoch !== this.auth.sessionEpoch || !this.auth.isLoggedIn || !this.sharedContext) throw new Error('OWNER_CHANGED');
    this.sharedRuntime?.dispose();
    const runtime = new SharedTaskRuntime({ auth: this.auth, storage: this.settingsStore, client: this.client,
      context: this.sharedContext, getHello: (): HelloPayload => this.buildHello(),
      ownerInvoke: (peer: string, channel: string, args: Object[]): Promise<Object | undefined> => this.invokeOwnedModule(peer, channel, args),
      openOwner: async (detail: SharedTaskDetail): Promise<void> => {
        if (!this.tasks.deviceList.some((row: PresenceSnapshot): boolean => row.deviceId === detail.hostDeviceId && row.remoteControlEnabled)) throw new Error('REMOTE_DISABLED');
        const target: SharedTaskSessionTarget = { sharedTaskId: detail.sharedTaskId, peer: detail.hostDeviceId, sessionId: detail.sessionId,
          hostDeviceId: detail.hostDeviceId, ownerAccountId: detail.ownerAccountId, title: detail.title, guest: false, transport: 'owner' };
        this.pendingSharedOpen = target; this.deepLinkListeners.forEach((listener: () => void): void => listener());
      },
      ready: (guest: SharedTaskReadyTransport): void => {
        this.tasks.upsertSession(guest.target.peer, parseSession(recordOrEmpty(guest.session)));
        const off = guest.subscribe((channel: string, payload: Object): void => {
          if (this.client.hasScopedPeer(guest.target.peer)) this.dispatchPush(guest.target.peer, channel, payload);
        });
        const statusOff = guest.routing.onStatus((): void => {
          if (!this.client.hasScopedPeer(guest.target.peer)) return;
          this.statusListeners.forEach((listener: (status: string) => void): void => listener(this.client.getStatus()));
          if (guest.routing.getStatus() === 'online') {
            void this.interactions.refreshPending(guest.target.peer, guest.target.sessionId);
            void this.inputQueue.resyncDevice(guest.target.peer);
            this.messages.resubscribePeer(guest.target.peer);
          } else {
            this.messages.invalidatePeerLiveTailTrust(guest.target.peer);
            this.inputQueue.invalidateAuthority(guest.target.sessionId, guest.target.peer);
          }
        });
        guest.onClosed((): void => { off(); statusOff(); });
        void this.interactions.refreshPending(guest.target.peer, guest.target.sessionId);
      },
      closed: (target: SharedTaskSessionTarget): void => {
        this.inputQueue.invalidateDevice(target.peer);
        this.interactions.invalidateSession(target.peer, target.sessionId);
        this.tasks.forgetScopedSession(target.peer, target.sessionId);
        this.messages.forgetScopedSession(target.peer, target.sessionId);
        this.modulePushListeners.forEach((listener): void => listener(target.peer, 'link-closed', 'ACCESS_REVOKED'));
      },
    }, device);
    if (epoch !== this.auth.sessionEpoch) { runtime.dispose(); throw new Error('OWNER_CHANGED'); }
    this.sharedRuntime = runtime; return runtime.store;
  }
  openSharedTask(target: SharedTaskSessionTarget): boolean {
    if (target.guest && !this.client.hasScopedPeer(target.peer)) return false;
    this.pendingSharedOpen = target; this.deepLinkListeners.forEach((listener: () => void): void => listener());
    return true;
  }
  consumeSharedTaskOpen(): SharedTaskSessionTarget | null {
    const target = this.pendingSharedOpen; this.pendingSharedOpen = null;
    return target && (!target.guest || this.client.hasScopedPeer(target.peer)) ? target : null;
  }

  get homeGroupCacheScope(): string {
    return this.auth.isLoggedIn ? RelayRoute.instance.cacheScope(this.auth.cacheAccountId) : '';
  }

  get privateClientStorage(): SecureStore { return this.settingsStore; }

  getSelfDeviceName(): string {
    return this.selfDeviceName;
  }

  /**
   * 更新本机在桌面授权列表里的显示名。服务端成功后才更新本地 hello 名称，
   * 避免网络失败时下次重连把未保存的草稿广播出去。
   */
  async renameSelfDevice(rawName: string): Promise<string> {
    const route = RelayRoute.instance;
    const generation = route.generation;
    const epoch = this.auth.sessionEpoch;
    const guard = (): void => {
      route.assertGeneration(generation);
      if (epoch !== this.auth.sessionEpoch) throw new Error('RELAY_ACCOUNT_CHANGED');
    };
    const baseUrl = route.apiBase;
    const custom = route.custom;
    const name = rawName.trim();
    if (name.length > 64) throw new Error('设备名称不能超过 64 个字符');
    const deviceId = await this.auth.ensureDeviceId();
    guard();
    if (route.agentNet && this.encryptedSocket) {
      await this.encryptedSocket.apiRequest('PATCH', '/devices/' + encodeURIComponent(deviceId), JSON.stringify({ name: name || null }));
      guard();
      this.selfDeviceName = name;
      await this.settingsStore.set(KEY_SELF_DEVICE_NAME, name);
      return name;
    }
    const token = await this.auth.getAccessToken();
    if (token === null || token.length === 0) throw new Error('登录状态已失效');
    guard();
    const headers: Record<string, string> = {};
    headers['Authorization'] = RelayRoute.instance.authorization(token);
    const body = JSON.stringify({ name: name.length > 0 ? name : null });
    let responseBody = '';
    const res = await this.http.requestJson(
      `${baseUrl}/api/device-link/devices/${encodeURIComponent(deviceId)}`,
      'PATCH',
      headers,
      body,
      12000, RelayRoute.instance.legacy !== undefined,
    );
    guard();
    responseBody = res.body;
    if (res.statusCode === 401 && !custom) {
      const refreshed = await this.auth.forceRefreshToken();
      guard();
      if (refreshed !== null && refreshed.length > 0) {
        headers['Authorization'] = `Bearer ${refreshed}`;
        const retry = await this.http.requestJson(
          `${baseUrl}/api/device-link/devices/${encodeURIComponent(deviceId)}`,
          'PATCH',
          headers,
          body,
          12000,
        );
        guard();
        if (retry.statusCode < 200 || retry.statusCode >= 300) {
          throw new Error(`设备名称保存失败（HTTP ${retry.statusCode}）`);
        }
        responseBody = retry.body;
      } else {
        throw new Error('登录状态已失效');
      }
    } else if (res.statusCode < 200 || res.statusCode >= 300) {
      throw new Error(`设备名称保存失败（HTTP ${res.statusCode}）`);
    }
    let savedName = name;
    try {
      const raw = JSON.parse(responseBody) as Record<string, Object>;
      if (typeof raw['name'] === 'string') savedName = (raw['name'] as string).trim();
    } catch (_) {
      // 服务端旧版本可能只返回状态码；本地采用已提交的规范化名称。
    }
    this.selfDeviceName = savedName;
    if (savedName.length > 0) await this.settingsStore.set(KEY_SELF_DEVICE_NAME, savedName);
    else await this.settingsStore.remove(KEY_SELF_DEVICE_NAME);
    return savedName;
  }

  /** 读取一台在线桌面的只读语音词典快照；失败由设置页保留离线缓存。 */
  async fetchVoiceDictionary(deviceId: string, current: () => boolean = (): boolean => true): Promise<boolean> {
    const scope = this.moduleScope;
    const active = (): boolean => scope === this.moduleScope && current();
    if (!active()) return false;
    await this.openLink(deviceId);
    if (!active()) return false;
    const options = new DlInvokeOptions();
    options.channel = DlChannels.VOICE_DICTIONARY_GET;
    options.args = [];
    options.preSend = (): void => { if (!active()) throw new Error('VOICE_OWNER_CHANGED'); };
    const result = parseVoiceDictionarySnapshot(
      unwrapInvokeResult(await this.client.invoke(deviceId, options)),
    );
    if (!active() || result === null) return false;
    return await this.voiceDictionary.accept(deviceId, result);
  }

  /** 连接状态订阅（登录后调用 start）；返回退订函数。 */
  private catalogRevocations: Array<(device: string) => void> = [];

  onCatalogRevoked(listener: (device: string) => void): () => void {
    this.catalogRevocations.push(listener);
    return (): void => { this.catalogRevocations = this.catalogRevocations.filter((item) => item !== listener); };
  }

  private revokeCatalogAccess(device: string): void {
    this.pluginEngines.invalidate(device);
    this.remoteAgentCatalogs.revoke(device);
    this.catalogRevocations.forEach((listener) => listener(device));
  }

  hasDeviceLink(deviceId: string): boolean {
    return this.linkedDevices.has(deviceId);
  }

  onStatus(listener: (status: string) => void): () => void {
    this.statusListeners.push(listener);
    return () => {
      const idx = this.statusListeners.indexOf(listener);
      if (idx >= 0) {
        this.statusListeners.splice(idx, 1);
      }
    };
  }

  get isLoggedIn(): boolean {
    return this.auth.isLoggedIn;
  }

  /** App 回到前台：已登录才立即重连（未登录不启动网络重试循环）。 */
  onAppForeground(): void {
    this.authorizationWindow.foreground();
    this.lastForegroundAt = Date.now();
    const resumed = !this.appInForeground;
    this.appInForeground = true;
    this.plugins?.refreshChanged();
    if (this.auth.isLoggedIn) {
      this.client.connectNow('foreground', true, true);
      if (this.parallelLegacy.getStatus() !== 'stopped') this.parallelLegacy.connectNow('foreground', true, true);
    }
    this.newSessionCreations.setForeground(true);
    this.messages.setForeground(true);
    if (resumed) {
      void this.interactions.resyncActiveSessions();
      for (const peer of this.tasks.deviceList) if (peer.online && peer.remoteControlEnabled) this.replayHostReads(peer.deviceId);
    }
    this.minuteClock.setForeground(true);
    this.startUsageRefresh();
    if (resumed && this.taskCompletionPushPreference.pendingUnregister) void this.taskCompletionPush.bridge.recover();
    if (resumed) this.refreshCards();
    this.sharedRuntime?.setForeground(true);
    this.cloudChat.setForeground(true);
    void this.usageCards?.publishAll().catch((): void => {});
    void this.incomingShare?.expire().catch((): void => { this.incomingShareError = true; });
    this.modulePushListeners.forEach((listener): void => listener('', 'app-foreground', true));
    if (this.auth.isLoggedIn) {
      this.sessionSubscribedDevices.forEach((deviceId: string): void => this.taskProjectAliases.refresh(deviceId));
      if (resumed && this.client.getStatus() === 'online') {
        this.syncSessionSubscriptions();
        const generation = this.sessionSubscriptionGeneration;
        void this.tasks.resumeSessionSnapshots(this.sessionSubscribedDevices,
          (deviceId: string): Promise<void> => this.retrySessionSnapshot(deviceId, generation));
      }
    }
  }

  /**
   * App 退到后台：释放只在前台有意义的重资源。
   *
   * 目前只有会话分享：截图位图与临时文件可能占用数十 MB，退后台后不该继续持有；
   * 由页面注册回调，避免 core 反向依赖页面。
   */
  onAppBackground(sendHoldUntil: number): void {
    sendHoldUntil = this.authorizationWindow.background(sendHoldUntil);
    this.appInForeground = false;
    this.linkOperations.clear();
    this.newSessionCreations.setForeground(false);
    this.messages.setForeground(false);
    this.voiceCall.background();
    this.voicePreview.background();
    this.client.enterBackground(sendHoldUntil);
    this.parallelLegacy.enterBackground(sendHoldUntil);
    clearInterval(this.usageInterval);
    this.composerDraftSync.flushAll();
    this.minuteClock.setForeground(false);
    this.sharedRuntime?.setForeground(false);
    this.cloudChat.setForeground(false);
    this.modulePushListeners.forEach((listener): void => listener('', 'app-foreground', false));
    for (let i = 0; i < this.backgroundReleaseHandlers.length; i++) {
      this.backgroundReleaseHandlers[i]();
    }
  }

  readonly authorizationWindow: AuthorizationWindow = new AuthorizationWindow((): void => {
    this.client.releaseBackgroundSend();
    this.parallelLegacy.releaseBackgroundSend();
  });

  releaseBackgroundSend(): void {
    this.authorizationWindow.sendFinished();
  }

  /** 注册退后台释放回调；返回反注册函数。 */
  registerBackgroundRelease(handler: () => void): () => void {
    this.backgroundReleaseHandlers.push(handler);
    return (): void => {
      const index = this.backgroundReleaseHandlers.indexOf(handler);
      if (index >= 0) this.backgroundReleaseHandlers.splice(index, 1);
    };
  }

  /**
   * 让所有可控桌面保持 sessions 列表订阅和权威快照同步。
   *
   * 这是应用级同步，不依赖 TaskListPage 的生命周期：用户切到会话详情、后台再回前台，
   * 或者桌面端在列表页之外创建任务，都不会丢掉 sessions:created push。
   */
  syncSessionSubscriptions(): void {
    if (this.taskAccountTransition.active || this.client.getStatus() !== 'online') return;

    const desiredDeviceIds: Set<string> = new Set();
    const devices = this.tasks.deviceList;
    for (let i = 0; i < devices.length; i++) {
      if (devices[i].online && devices[i].remoteControlEnabled) {
        desiredDeviceIds.add(devices[i].deviceId);
      }
    }

    const staleDeviceIds: string[] = [];
    this.sessionSubscribedDevices.forEach((deviceId: string) => {
      if (!desiredDeviceIds.has(deviceId)) staleDeviceIds.push(deviceId);
    });
    for (let i = 0; i < staleDeviceIds.length; i++) {
      const deviceId = staleDeviceIds[i];
      this.sessionSubscribedDevices.delete(deviceId);
      this.clearSessionRetries(deviceId);
      void this.unsubscribeSessions(deviceId);
    }

    for (let i = 0; i < devices.length; i++) {
      const deviceId = devices[i].deviceId;
      if (desiredDeviceIds.has(deviceId)) this.ensureSessionSubscription(deviceId);
    }
  }

  private restoreDeviceSubscription(deviceId: string): void {
    if (!this.taskAccountTransition.active && this.sessionSubscriptionStillNeeded(deviceId, this.sessionSubscriptionGeneration)) {
      this.ensureSessionSubscription(deviceId);
    }
  }

  private ensureSessionSubscription(deviceId: string): void {
    if (this.sessionSubscribedDevices.has(deviceId) || this.sessionSubscriptionOperations.has(deviceId)
      || this.sessionSubscriptionRetryTimers.has(deviceId)) return;
    const generation = this.sessionSubscriptionGeneration;
    this.sessionSubscriptionOperations.set(deviceId, generation);
    void this.subscribeSessions(deviceId, generation);
  }

  // ─── 内部 ───────────────────────────────────────────────────────────────────

  private buildHello(): HelloPayload {
    const hello = new HelloPayload();
    hello.deviceName = this.selfDeviceName.length > 0 ? this.selfDeviceName : 'Cindy Harmony';
    hello.platform = AppConfig.deviceLinkPlatform;
    hello.appVersion = AppConfig.appVersion;
    // 鸿蒙端是控制端，不接受被远程控制。
    hello.remoteControlEnabled = false;
    hello.busy = false;
    hello.capabilities = [ORCA_WORKER_ACTIVITY_CAPABILITY, 'shared-task-v2', 'shared-task-extended-guests-v1'];
    return hello;
  }

  private connectPushBridge(): void {
    const config = RelayRoute.instance.agentNet;
    const socket = this.encryptedSocket;
    if (!config || !socket) return;
    const relay = new PushRelay((input: string): string => socket.command(input),
      (method: string, body: string): Promise<string> => socket.apiRequest(method, '/push-token', body));
    relay.networkId = config.certificate['networkId'] as string;
    relay.deviceId = config.deviceId;
    relay.variant = AppConfig.region;
    relay.scope = JSON.stringify([config.accountId, config.baseUrl, config.rootPublicKey, relay.networkId, relay.deviceId,
      config.certificate['signingKey']]);
    void this.taskCompletionPush.connectBridge(relay);
  }

  private onLocalNetworkChanged(unavailable: boolean): void {
    if (!unavailable && this.localNetworkUnavailable) this.tasks.clearConnectionDeviceEvidence();
    this.localNetworkUnavailable = unavailable;
    if (unavailable) this.pendingTaskReads.forEach((rows: Map<string, TaskReadReceipt>): void => {
      rows.forEach((receipt: TaskReadReceipt): void => { receipt.needsSnapshot = true; });
    });
    this.modulePushListeners.forEach((listener): void => listener('', 'app-network-unavailable', unavailable));
  }

  private buildEvents(): DlEvents {
    const events = new DlEvents();
    events.onConnectionAttemptFailed = (): void => this.messages.failSessionsAwaitingOwnerConnection();
    events.onStatus = (status: string) => {
      if (status === 'online') this.connectPushBridge();
      else this.taskCompletionPush.bridge.offline();
      if (status !== 'online') { this.voiceCall.disconnected(); this.voicePreview.disconnected(); }
      hilog.info(DOMAIN, TAG, 'device-link status=%{public}s', status);
      // The parallel Device Link connection follows the primary one on the same prepared route.
      if (status === 'online' && RelayRoute.instance.parallelLegacy) this.parallelLegacy.start();
      if (status === 'stopped') this.parallelLegacy.stop();
      if (status === 'online') {
        // 重连成功：重新订阅已打开会话并 gap healing，刷新设备快照。
        this.restoreDurableCreations();
        this.newSessionCreations.onRelayOnline();
        this.messages.resubscribeAll(true);
        void this.inputQueue.resyncActiveSessions(true);
        void this.interactions.resyncActiveSessions(true);
        void this.loadDevices().then((loaded: boolean): void => { if (loaded) this.refreshCards(); });
      } else {
        // relay 重连后旧 topic registry 已失效；让下一次 online 重新订阅。
        // link-open 也是连接级状态，不能沿用旧 socket 上的已建立标记。
        this.linkGeneration += 1;
        void this.plugins?.linkClosed();
        this.tasks.clearConnectionDeviceEvidence();
        this.tasks.clearOrcaWorkerActivityHosts();
        this.tasks.clearOrcaTeamActivity();
        this.orca.clearActivity();
        this.queuePresence.clear();
        this.routingStore.setScope('', this.linkGeneration);
        this.linkOperations.clear();
        this.linkedDevices.clear();
        this.teammateDisplayCache.linkClosed();
        this.taskProjectOrder.resetConnectionFence();
        this.taskProjectAliases.resetConnection();
        this.remoteAgentCatalogs.resetConnection();
        this.resetSessionSubscriptions();
        this.messages.invalidateOwnerLiveTailTrust();
        if (status === 'stopped') this.messages.failSessionsAwaitingOwnerConnection();
        if (status === 'stopped' && !this.client.hasScopedPeers()) {
          this.orca.clear();
          this.teammateRoster.clear();
          this.newSessionCreations.clearAll(false);
          this.localAttachmentPreviews.clear();
          this.inputQueue.clearAll();
          this.interactions.clearAll();
          this.goals.clearAll();
        } else if (status === 'stopped') {
          this.newSessionCreations.clearAll(false);
          this.inputQueue.invalidateOwnerDevices();
          this.interactions.invalidateOwnerSessions();
        } else {
          this.inputQueue.invalidateActiveAuthorities();
        }
      }
      if (status === 'online') void this.plugins?.linkOnline();
      for (const l of this.statusListeners) {
        l(status);
      }
    };
    events.onLinkClosed = (deviceId: string, reason: string) => {
      this.voiceCall.disconnected(deviceId);
      this.voicePreview.disconnected(deviceId);
      this.pluginEngines.invalidate(deviceId);
      this.linkOperations.delete(deviceId);
      this.linkedDevices.delete(deviceId);
      this.teammateDisplayCache.linkClosed(deviceId);
      void this.plugins?.linkClosed(deviceId, reason);
      this.tasks.setOrcaWorkerActivityHost(deviceId, false);
      this.tasks.clearOrcaTeamActivity(deviceId);
      this.queuePresence.delete(deviceId);
      this.routingStore.invalidateDevice(deviceId);
      if (reason === 'revoked') {
        this.pendingTaskReads.delete(deviceId);
        this.messages.invalidatePeerLiveTailTrust(deviceId);
        this.invalidateUsageDevice(deviceId);
        hilog.warn(DOMAIN, TAG, 'access revoked by device %{public}s', deviceId.slice(0, 8));
        this.inputQueue.invalidateDevice(deviceId);
      } else {
        this.sessionSubscribedDevices.delete(deviceId);
        this.messages.interruptPeerSubscriptions(deviceId);
        if (reason === 'transport-timeout' && this.appInForeground) this.restoreDeviceSubscription(deviceId);
      }
      this.modulePushListeners.forEach((listener): void => listener(deviceId, 'link-closed', reason));
    };
    events.onHelloAck = (ack: HelloAckPayload) => {
      // Custom relays can use a relay-local subject. It is not an official login/account transition.
      // Replacing the account here would orphan its encrypted membership and select the official route.
      if (RelayRoute.instance.custom) {
        this.tasks.setSelfDeviceId(ack.deviceId);
        return;
      }
      // setStatus('online') 已在同一 hello-ack 处理链中触发 loadDevices；这里只记录
      // 本机身份，避免冷启动对设备 REST 发出两份完全相同的并发请求。
      const previousAccountId = this.auth.cacheAccountId;
      if (previousAccountId.length > 0 && previousAccountId !== ack.userId) {
        // 本机名称由服务端按账号保存；换号后不能把上个账号的名称带进新账号。
        this.selfDeviceName = '';
        void this.settingsStore.remove(KEY_SELF_DEVICE_NAME);
      }
      if (this.auth.rememberRelayUserId(ack.userId)) {
        void this.switchTaskListAccountScope(previousAccountId, ack.userId);
      }
      this.tasks.setSelfDeviceId(ack.deviceId);
    };
    events.onAuthFailed = () => {
      if (RelayRoute.instance.custom) return;
      // 握手被 401 拒：强制刷新 token 后立即重连。
      void this.recoverAuthAndReconnect();
    };
    events.onPresence = (snap: PresenceSnapshot) => {
      const reported = snap.remoteControlKnown;
      const decision = this.tasks.handlePresence(snap);
      this.plugins?.presence(snap);
      if (!snap.online || decision !== true) this.tasks.clearOrcaTeamActivity(snap.deviceId);
      if (decision === false) {
        this.invalidateUsageDevice(snap.deviceId);
        this.pendingTaskReads.delete(snap.deviceId);
        this.revokeCatalogAccess(snap.deviceId);
      }
      else if (!snap.online) {
        this.pluginEngines.invalidate(snap.deviceId);
        this.remoteAgentCatalogs.markStale(snap.deviceId);
      }
      const runtime = this.sharedRuntime;
      const scope = runtime?.scope() ?? '';
      if (scope !== this.sharedPresenceScope) {
        this.sharedPresenceScope = scope;
        this.sharedRemoteControl.clear();
      }
      if (runtime && runtime.current() &&
        this.tasks.deviceList.some((row: PresenceSnapshot): boolean => row === snap) &&
        recordSharedOwnerPresence(this.sharedRemoteControl, snap.deviceId, snap.online,
          reported, snap.remoteControlEnabled)) {
        runtime.noteOwnerPresence(snap.deviceId, snap.online, snap.remoteControlEnabled);
      }
      if (!queuePresenceTransition(this.queuePresence, snap.deviceId,
        snap.online, decision, this.linkGeneration)) return;
      if (decision === false) {
        this.inputQueue.invalidateDevice(snap.deviceId);
      } else if (!snap.online || decision === undefined) {
        this.inputQueue.pauseDevice(snap.deviceId);
      } else {
        this.replayHostReads(snap.deviceId);
        this.recoverPeerReads(snap.deviceId);
        this.newSessionCreations.onCreationTargetReady(snap.deviceId);
        void this.inputQueue.resyncDevice(snap.deviceId);
      }
    };
    events.onPush = (
      deviceId: string,
      channel: string,
      payload: Object | undefined,
      ownerStamp: Object | undefined,
    ) => {
      this.dispatchPush(deviceId, channel, payload, ownerStamp);
    };
    return events;
  }

  /** 401 后恢复：刷新 token → 重连；refresh 也失败则保持退避（不误登出）。 */
  private async recoverAuthAndReconnect(): Promise<void> {
    const token = await this.auth.forceRefreshToken();
    if (token !== null && token.length > 0) {
      this.client.connectNow('auth-refresh');
    } else {
      hilog.warn(DOMAIN, TAG, 'auth refresh failed after 401, keep backoff');
    }
  }

  /** 拉取全量设备快照（REST 管理面），presence 补丁保留在线状态不回退。 */
  async encryptedDirectoryRequest(method: string, path: string, body: string): Promise<string> {
    if (!this.encryptedSocket) throw new Error('AGENT_NET_NOT_CONNECTED');
    return method === 'GET' ? this.encryptedSocket.directory() : this.encryptedSocket.apiRequest(method, path, body);
  }

  private reachabilityListeners: Set<() => void> = new Set();

  onReachability(listener: () => void): () => void {
    this.reachabilityListeners.add(listener);
    return (): void => { this.reachabilityListeners.delete(listener); };
  }

  isDeviceSlow(device: string): boolean {
    return this.encryptedSocket?.isSlow(device) === true;
  }

  devicePeerSnapshot(deviceId: string): PeerSnapshot | null {
    return this.encryptedSocket?.peerSnapshot(deviceId) ?? null;
  }

  async loadDevices(): Promise<boolean> {
    if (this.taskAccountTransition.active) return false;
    const epoch = this.auth.sessionEpoch;
    const existing = this.deviceLoadInFlight;
    if (existing !== undefined && this.deviceLoadInFlightEpoch === epoch) {
      return await existing;
    }
    const operation = this.loadDevicesOnce();
    this.deviceLoadInFlight = operation;
    this.deviceLoadInFlightEpoch = epoch;
    try {
      return await operation;
    } finally {
      if (this.deviceLoadInFlight === operation) {
        this.deviceLoadInFlight = undefined;
        this.deviceLoadInFlightEpoch = -1;
      }
    }
  }

  private async loadDevicesOnce(): Promise<boolean> {
    const authEpoch = this.auth.sessionEpoch;
    let retried = false;
    try {
      await RelayRoute.instance.prepare(this.auth.cacheAccountId);
      const routeGeneration = RelayRoute.instance.generation;
      const deviceConnection = this.linkGeneration;
      const deviceConnectionOnline = this.client.getStatus() === 'online';
      for (;;) {
        const token = RelayRoute.instance.custom ? 'relay' : await this.auth.getAccessToken();
        RelayRoute.instance.assertGeneration(routeGeneration);
        if (authEpoch !== this.auth.sessionEpoch) return false;
        if (token === null || token.length === 0) {
          return false;
        }
        let responseBody: string;
        let responseStatus: number;
        if (RelayRoute.instance.agentNet) {
          if (!this.encryptedSocket) return false;
          const directory = JSON.parse(await this.encryptedSocket.directory()) as Object[];
          const devices: Record<string, Object>[] = [];
          for (const item of directory) {
            const view = recordOrEmpty(item);
            const cert = readObj(view, 'certificate');
            const projected: Record<string, Object> = {
              'deviceId': readStr(cert, 'deviceId'), 'name': readStr(view, 'name'),
              'selfName': readStr(view, 'selfName'),
              'platform': readStr(view, 'platform'), 'appVersion': readStr(view, 'appVersion'),
              'online': view['online'] === true, 'busy': view['busy'] === true,

              'isSelf': cert['deviceId'] === RelayRoute.instance.agentNet?.deviceId,
            };
            if (typeof view['remoteControlEnabled'] === 'boolean') projected['remoteControlEnabled'] = view['remoteControlEnabled'];
            devices.push(projected);
          }
          responseBody = JSON.stringify(devices);
          responseStatus = 200;
        } else {
          const headers: Record<string, string> = {};
          headers['Authorization'] = RelayRoute.instance.authorization(token);
          const response = await this.http.requestJson(RelayRoute.instance.apiBase + '/api/device-link/devices',
            'GET', headers, undefined, 15000, RelayRoute.instance.custom);
          responseBody = response.body;
          responseStatus = response.statusCode;
        }
        const res: HttpResponseData = { statusCode: responseStatus, body: responseBody };
        RelayRoute.instance.assertGeneration(routeGeneration);
        if (res.statusCode === 401 && !retried && !RelayRoute.instance.custom) {
          // access token 过期：强制刷新后重试一次。
          retried = true;
          const refreshed = await this.auth.forceRefreshToken();
          if (refreshed !== null && refreshed.length > 0) {
            continue;
          }
          return false;
        }
        if (res.statusCode >= 300) {
          hilog.warn(DOMAIN, TAG, 'load devices status=%{public}d', res.statusCode);
          return false;
        }
        const views: DeviceView[] = [];
        let parsed: Object;
        try {
          parsed = JSON.parse(res.body) as Object;
        } catch (e) {
          hilog.warn(DOMAIN, TAG, 'load devices: response is not json');
          return false;
        }
        // 兼容两种响应形态：直接数组，或 { devices: [...] }。
        let rawList: Object[] = [];
        if (Array.isArray(parsed)) {
          rawList = parsed as Object[];
        } else if (parsed !== undefined && typeof parsed === 'object' && !Array.isArray(parsed)) {
          const obj = parsed as Record<string, Object>;
          const inner = obj['devices'];
          if (Array.isArray(inner)) {
            rawList = inner as Object[];
          }
        }
        for (let i = 0; i < rawList.length; i++) {
          const raw = rawList[i];
          if (raw !== undefined && typeof raw === 'object' && !Array.isArray(raw)) {
            views.push(parseDeviceView(raw as Record<string, Object>));
          }
        }
        if (authEpoch !== this.auth.sessionEpoch || !this.auth.isLoggedIn) return false;
        hilog.info(DOMAIN, TAG, 'load devices ok count=%{public}d', views.length);
        const ownDeviceId = await this.auth.ensureDeviceId();
        if (authEpoch !== this.auth.sessionEpoch || !this.auth.isLoggedIn) return false;
        for (let i = 0; i < views.length; i++) {
          if (views[i].isSelf || views[i].deviceId === ownDeviceId) {
            const serverName = views[i].name.trim();
            this.selfDeviceName = serverName;
            if (serverName.length > 0) void this.settingsStore.set(KEY_SELF_DEVICE_NAME, serverName);
            else void this.settingsStore.remove(KEY_SELF_DEVICE_NAME);
            break;
          }
        }
        const previousDevices = this.tasks.deviceList;
        const seenDeviceIds = new Set<string>();
        for (let i = 0; i < views.length; i++) seenDeviceIds.add(views[i].deviceId);
        const coverage = deviceDirectoryCoverage(parsed, views, RelayRoute.instance.custom,
          deviceConnection === this.linkGeneration);
        const decisions = this.tasks.mergeServerDevices(views, deviceConnectionOnline && deviceConnection === this.linkGeneration
          && this.client.getStatus() === 'online', coverage.route, coverage.account);
        if (coverage.account && this.usageCards) {
          const allowed = new Set<string>(views.filter((row: DeviceView): boolean => decisions.get(row.deviceId) !== false)
            .map((row: DeviceView): string => row.deviceId));
          void this.usageCards.reconcileDirectory(this.usageCardOwner, authEpoch, allowed).catch((): void => {
            hilog.warn(DOMAIN, TAG, 'usage card directory sync failed');
          });
        }
        if (coverage.route) {
          for (const previous of previousDevices) {
            if (!seenDeviceIds.has(previous.deviceId)) this.revokeCatalogAccess(previous.deviceId);
          }
        }
        const availableDeviceIds = new Set<string>();
        const onlineDeviceIds = new Set<string>();
        for (const device of this.tasks.deviceList) {
          if (device.online) onlineDeviceIds.add(device.deviceId);
          if (device.online && device.remoteControlEnabled) availableDeviceIds.add(device.deviceId);
        }
        for (const view of views) {
          if (decisions.get(view.deviceId) === false) this.revokeCatalogAccess(view.deviceId);
          else if (!view.online && !onlineDeviceIds.has(view.deviceId)) {
            this.pluginEngines.invalidate(view.deviceId);
            this.remoteAgentCatalogs.markStale(view.deviceId);
          }
        }
        pruneQueuePresence(this.queuePresence, availableDeviceIds);
        const offline = new Set<string>(views.filter((view: DeviceView): boolean =>
          !availableDeviceIds.has(view.deviceId) && decisions.get(view.deviceId) !== false)
          .map((view: DeviceView): string => view.deviceId));
        this.inputQueue.reconcileDeviceSnapshot(seenDeviceIds, availableDeviceIds, offline);
        this.syncSessionSubscriptions();
        for (let i = 0; i < views.length; i++) {
          if (views[i].online && availableDeviceIds.has(views[i].deviceId)) {
            this.newSessionCreations.onCreationTargetReady(views[i].deviceId);
          }
        }
        return true;
      }
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'load devices failed: %{public}s', safeErrorMessage(e));
      return false;
    }
  }

  private async switchTaskListAccountScope(previousAccountId: string, accountId: string): Promise<void> {
    const accountEpoch = this.auth.sessionEpoch;
    const switchingAccount = previousAccountId.length > 0 && previousAccountId !== accountId;
    if (switchingAccount) {
      this.plugins?.dispose();
      this.plugins = undefined;
      this.taskAccountTransition.begin(accountEpoch);
      this.teammateDisplayEpoch = -1;
      // hello-ack 发现账号变化时未必经过 SettingsPage.logout；清理所有带
      // 账号语义的运行投影和应用级 sessions 订阅，不能只清任务/消息列表。
      this.linkGeneration += 1;
      this.queuePresence.clear();
      this.linkedDevices.clear();
      this.resetSessionSubscriptions();
      this.pendingTaskReads.clear();
      this.tasks.clearAll();
    }
    const preferencesReady = this.newSessionPreferences.setAccountScope(accountId);
    const remotePreferencesReady = this.remoteModelPreferences.setAccountScope(accountId);
    const modelNamesReady = this.modelDisplayNames.setAccountScope(accountId);
    if (switchingAccount) {
      // hello-ack 发现账号变化时同样丢弃旧账号 topic lease；当前连接可能已
      // 属于新账号，不能把旧账号的 pending unsubscribe 发到新账号。
      this.orca.clear();
      this.orca.forgetUnconfirmed();
      this.teammateRoster.clear();
      this.newSessionCreations.clearAll(false);
      this.localAttachmentPreviews.clear();
      this.inputQueue.clearAll();
      this.clearCreationAssets();
      this.inputQueue.clearPersistent();
      this.interactions.clearAll();
      const teammateDisplayCleared = this.teammateDisplayCache.clear();
      await this.messages.clearAllCachedSessions();
      await this.taskListSnapshot.clear();
      await this.homeGroupSnapshot.clear();
      await teammateDisplayCleared;
      this.taskProjectOrder.clearAll();
      this.taskProjectAliases.clearAll();
      this.remoteAgentCatalogs.clearAll();
      this.goals.clearAll();
    }
    if (accountEpoch !== this.auth.sessionEpoch) {
      if (switchingAccount) this.taskAccountTransition.complete(accountEpoch);
      return;
    }
    const routeScope = RelayRoute.instance.cacheScope(accountId);
    this.taskListSnapshot.setAccountScope(routeScope);
    this.scopeTeammateDisplay(routeScope);
    this.messages.setCacheAccountScope(routeScope);
    this.inputQueue.setAccountScope(routeScope, this.usageCardOwner);
    this.voiceDictionary.setAccountScope(accountId);
    this.restoreDurableCreations();
    // 换号后立即重绑观测身份，避免后续崩溃上报归到上一个账号。
    this.securityObservability.bindUser(accountId);
    await preferencesReady;
    await remotePreferencesReady;
    await modelNamesReady;
    if (accountEpoch !== this.auth.sessionEpoch) {
      if (switchingAccount) this.taskAccountTransition.complete(accountEpoch);
      return;
    }
    if (switchingAccount && this.taskAccountTransition.complete(accountEpoch)) this.tasks.clearAll();
    void this.loadDevices();
  }

  private dispatchPush(
    deviceId: string,
    channel: string,
    payload: Object | undefined,
    ownerStamp: Object | undefined = undefined,
  ): void {
    if (channel === 'device-link:voice:call:event') {
      this.voiceCall.receive(deviceId, recordOrEmpty(payload));
      this.voicePreview.receive(deviceId, recordOrEmpty(payload));
      return;
    }
    if (channel === 'maker:file-browser:event') {
      const workdir = readStr(recordOrEmpty(payload), 'workdir');
      if (workdir && this.canReadWorkdir(deviceId, workdir)) {
        this.workdirWatchListeners.forEach((item: WorkdirWatchListener): void => {
          item.dispatch(deviceId, workdir);
        });
      }
      return;
    }
    if (channel === 'maker:session-credential-switch-failed') {
      const value = recordOrEmpty(payload);
      const sessionId = readStr(value, 'sessionId');
      const reason = readStr(value, 'reason');
      if (!deviceId || !sessionId || (reason !== 'apply-failed' && reason !== 'rollback-failed')) return;
      // Match Mobile: forward only display-safe outcome fields, never host error details.
      const outcome: Record<string, Object> = {};
      outcome['sessionId'] = sessionId;
      outcome['reason'] = reason;
      if (reason === 'apply-failed' && value['previousSettingsRetained'] === true) {
        outcome['previousSettingsRetained'] = true;
      }
      this.modulePushListeners.forEach((listener): void => listener(deviceId, channel, outcome));
      return;
    }
    if (channel === 'maker:model-catalog:changed') this.remoteAgentCatalogs.invalidateReceived(deviceId);
    if (channel === 'maker:turn-change-set:updated' || channel === 'git-context:pr-refs-changed' || channel === 'git-context:pr-status-changed'
      || channel === 'device-link:remote-terminal:event' || channel === 'local-db:task-tags:changed' || channel === 'maker:schedule:event' || channel === 'maker:remote-resources:changed'
      || channel === 'maker:bot-delegation:changed' || channel === PROJECT_ALIASES_CHANGED
      || channel === 'maker:new-maker-draft:changed' || channel === 'maker:new-maker-worktree-branch:changed'
      || channel === 'maker:model-favorites:changed' || channel === 'maker:provider:changed'
      || channel === 'maker:model-catalog:changed') {
      this.modulePushListeners.forEach((listener): void => listener(deviceId, channel, payload));
    }
    const pushedSession = readStr(recordOrEmpty(payload), 'sessionId');
    if (pushedSession && (this.isSharedTaskPeer(deviceId) || channel === 'maker:event'
      || channel === 'maker:status-changed' || channel === 'maker:input:projection'
      || channel === 'maker:interaction-request' || channel === 'maker:interaction-dismissed'
      || channel === 'maker:history-work-patch' || channel === 'maker:history-view-changed'
      || channel === 'maker:goal:status-changed')) {
      this.messages.noteSessionPush(deviceId, pushedSession);
    }
    switch (channel) {
      case DRAFT_CHANGED:
        if (this.composerDraftConnection(deviceId)) this.composerDraftSync.receive(deviceId, payload);
        break;
      case 'maker:orca:worker-changed': {
        const lead = readStr(recordOrEmpty(payload), 'leadSessionId');
        if (this.sessionSubscribedDevices.has(deviceId) && this.tasks.getSessions(deviceId)
          .some((session: RemoteSession): boolean => session.id === lead && session.status === 'active' && session.orcaRole === 'lead')) {
          this.orca.refreshActivity(deviceId, lead, this.auth.sessionEpoch);
        }
        this.orca.changed(deviceId, payload);
        break;
      }
      case 'maker:remote-resources:changed':
        this.teammateRoster.changed(deviceId, payload);
        this.plugins?.resourceChanged(deviceId, payload);
        break;
      case PROJECT_ALIASES_CHANGED:
        this.taskProjectAliases.refresh(deviceId);
        break;
      case 'sidebar-settings:project-order-changed':
        this.taskProjectOrder.handlePush(deviceId, payload, ownerStamp);
        break;
      case DlChannels.SESSIONS_CREATED:
      case DlChannels.SESSIONS_PATCHED:
      case DlChannels.SESSION_ACTIVITY:
      case DlChannels.SESSION_ERROR_PERSISTED:
        if (channel !== DlChannels.SESSION_ACTIVITY || this.acceptTaskReadActivity(deviceId, payload)) {
          this.tasks.handleSessionsPush(deviceId, channel, payload);
        }
        if (channel === DlChannels.SESSION_ACTIVITY) {
          this.messages.handleSessionActivity(payload, deviceId);
        } else if (channel === DlChannels.SESSIONS_PATCHED) {
          const sessionPatch = recordOrEmpty(payload);
          if (readStr(readObj(sessionPatch, 'patch'), 'status') === 'deleted') {
            this.messages.forgetHostTurn(deviceId, readStr(sessionPatch, 'sessionId'));
          }
        } else if (channel === DlChannels.SESSION_ERROR_PERSISTED) {
          this.messages.handleSessionPush(deviceId, channel, payload);
        }
        break;
      case 'local-db:messages:created':
      case 'local-db:messages:deleted':
        this.messages.handleSessionPush(deviceId, channel, payload);
        break;
      case 'maker:history-work-patch':
      case 'maker:history-view-changed': {
        const historyPayload = recordOrEmpty(payload);
        const sessionId = readStr(historyPayload, 'sessionId');
        const lease = this.messages.historyReadLease(deviceId, sessionId);
        if (!lease) break;
        if (channel === 'maker:history-view-changed'
          || !this.messages.handleHistoryWorkPatch(deviceId, historyPayload, lease)) {
          void this.messages.refreshHistoryView(deviceId, sessionId, lease);
        }
        break;
      }
      case 'maker:event': {
        this.dispatchMakerEventPayload(payload, deviceId);
        break;
      }
      case MAKER_EVENT_BATCH_CHANNEL: {
        const events = expandMakerEventBatchPayload(payload);
        for (let i = 0; i < events.length; i++) {
          this.messages.noteSessionPush(deviceId, readStr(recordOrEmpty(events[i]), 'sessionId'));
          this.dispatchMakerEventPayload(events[i], deviceId);
        }
        break;
      }
      case 'maker:status-changed':
        this.messages.handleMakerStatusChanged(payload, deviceId);
        this.settleRunningStart(deviceId, readStr(recordOrEmpty(payload), 'sessionId'));
        if (payload !== undefined && typeof payload === 'object' && !Array.isArray(payload)) {
          const statusPayload = payload as Record<string, Object>;
          if (readStr(statusPayload, 'status') === 'closed') {
            const sessionId = readStr(statusPayload, 'sessionId');
            this.tasks.noteSessionTurnEnded(deviceId, sessionId);
            this.inputQueue.noteTurnTerminal(sessionId, deviceId);
          }
        }
        break;
      case 'maker:interaction-request':
        this.interactions.handleInteractionRequest(payload, deviceId);
        break;
      case 'maker:interaction-dismissed':
        this.interactions.handleInteractionDismissed(payload, deviceId);
        break;
      case 'maker:input:projection':
        this.inputQueue.handleProjectionPush(payload, deviceId);
        break;
      case 'maker:goal:status-changed':
        this.goals.handleStatusChanged(payload, deviceId);
        break;
      case DlChannels.VOICE_DICTIONARY_SNAPSHOT: {
        const snapshot = parseVoiceDictionarySnapshot(payload);
        if (snapshot !== null) void this.voiceDictionary.accept(deviceId, snapshot);
        break;
      }
      default:
        // 未识别的 push channel 忽略（切片 2+ 逐步接入）。
        break;
    }
  }

  private settleRunningStart(deviceId: string, sessionId: string): void {
    if (this.messages.isSessionRunning(sessionId, deviceId)) this.tasks.noteSessionRunning(deviceId, sessionId);
  }

  /** 单条与微批展开后的事件共用唯一处理路径，保证状态/终态顺序完全一致。 */
  private dispatchMakerEventPayload(payload: Object | undefined, deviceId: string = ''): void {
    if (payload === undefined || payload === null || typeof payload !== 'object'
      || Array.isArray(payload)) return;
    const record = payload as Record<string, Object>;
    const sessionId = readStr(record, 'sessionId');
    if (sessionId.length === 0) return;
    const currentTurn = this.messages.handleMakerEvent(
      sessionId, record['event'], readStr(record, 'persistId'), deviceId);
    this.settleRunningStart(deviceId, sessionId);
    if (currentTurn && isTerminalMakerInputEvent(record['event'])) {
      if (readStr(recordOrEmpty(record['event']), 'turnScope') !== 'background') {
        this.tasks.noteSessionTurnEnded(deviceId, sessionId);
      }
      this.inputQueue.noteTurnTerminal(sessionId, deviceId);
    }
  }

  private async subscribeSessions(deviceId: string, generation: number): Promise<void> {
    try {
      await this.openLink(deviceId);
      if (!this.sessionSubscriptionStillNeeded(deviceId, generation)) return;
      if (!this.linkedDevices.has(deviceId)) {
        this.scheduleSessionSubscriptionRetry(deviceId, generation);
        return;
      }
      this.taskProjectAliases.refresh(deviceId);
      await this.client.subscribe(deviceId, [SESSIONS_TOPIC]);
      if (!this.sessionSubscriptionStillNeeded(deviceId, generation)) {
        if (generation === this.sessionSubscriptionGeneration) await this.unsubscribeSessions(deviceId);
        return;
      }
      this.sessionSubscribedDevices.add(deviceId);
      this.taskProjectAliases.refresh(deviceId);
      this.clearSessionSubscriptionRetry(deviceId);
      await this.retrySessionSnapshot(deviceId, generation);
    } catch (e) {
      if (this.sessionSubscriptionStillNeeded(deviceId, generation)) {
        this.scheduleSessionSubscriptionRetry(deviceId, generation);
      }
    } finally {
      if (this.sessionSubscriptionOperations.get(deviceId) === generation) {
        this.sessionSubscriptionOperations.delete(deviceId);
        this.syncSessionSubscriptions();
      }
    }
  }

  private sessionSubscriptionStillNeeded(deviceId: string, generation: number): boolean {
    if (generation !== this.sessionSubscriptionGeneration || this.client.getStatus() !== 'online') {
      return false;
    }
    const devices = this.tasks.deviceList;
    for (let i = 0; i < devices.length; i++) {
      if (devices[i].deviceId === deviceId) {
        return devices[i].online && devices[i].remoteControlEnabled;
      }
    }
    return false;
  }

  private scheduleSessionSubscriptionRetry(deviceId: string, generation: number): void {
    if (this.sessionSubscriptionRetryTimers.has(deviceId)) return;
    const retryCount = this.sessionSubscriptionRetryCounts.get(deviceId) ?? 0;
    this.sessionSubscriptionRetryCounts.set(deviceId, retryCount + 1);
    const timer = setTimeout(() => {
      this.sessionSubscriptionRetryTimers.delete(deviceId);
      if (this.sessionSubscriptionStillNeeded(deviceId, generation)) {
        this.syncSessionSubscriptions();
      }
    }, this.sessionRetryDelay(retryCount));
    this.sessionSubscriptionRetryTimers.set(deviceId, timer);
  }

  private scheduleSessionSnapshotRetry(deviceId: string, generation: number): void {
    if (this.sessionSnapshotRetryTimers.has(deviceId)) return;
    const retryCount = this.sessionSnapshotRetryCounts.get(deviceId) ?? 0;
    this.sessionSnapshotRetryCounts.set(deviceId, retryCount + 1);
    const timer = setTimeout(() => {
      this.sessionSnapshotRetryTimers.delete(deviceId);
      if (this.sessionSubscriptionStillNeeded(deviceId, generation)
        && this.sessionSubscribedDevices.has(deviceId)) {
        void this.retrySessionSnapshot(deviceId, generation);
      }
    }, this.sessionRetryDelay(retryCount));
    this.sessionSnapshotRetryTimers.set(deviceId, timer);
  }

  private async retrySessionSnapshot(deviceId: string, generation: number): Promise<void> {
    if (!this.sessionSubscriptionStillNeeded(deviceId, generation) || !this.sessionSubscribedDevices.has(deviceId)) return;
    const loaded = await this.tasks.loadSessions(deviceId);
    if (!this.sessionSubscriptionStillNeeded(deviceId, generation) || !this.sessionSubscribedDevices.has(deviceId)) return;
    if (loaded) {
      this.clearSessionSnapshotRetry(deviceId);
    } else if (this.sessionSubscriptionStillNeeded(deviceId, generation)) {
      this.scheduleSessionSnapshotRetry(deviceId, generation);
    }
  }

  private sessionRetryDelay(retryCount: number): number {
    return Math.min(30_000, 2_000 * Math.pow(2, Math.min(retryCount, 4)));
  }

  private async unsubscribeSessions(deviceId: string): Promise<void> {
    try {
      await this.client.unsubscribe(deviceId, [SESSIONS_TOPIC]);
    } catch (e) {
      // 设备离线或链路已失效时退订只是 best-effort。
    }
  }

  private clearSessionSubscriptionRetry(deviceId: string): void {
    const timer = this.sessionSubscriptionRetryTimers.get(deviceId);
    if (timer !== undefined) clearTimeout(timer);
    this.sessionSubscriptionRetryTimers.delete(deviceId);
    this.sessionSubscriptionRetryCounts.delete(deviceId);
  }

  private clearSessionSnapshotRetry(deviceId: string): void {
    const timer = this.sessionSnapshotRetryTimers.get(deviceId);
    if (timer !== undefined) clearTimeout(timer);
    this.sessionSnapshotRetryTimers.delete(deviceId);
    this.sessionSnapshotRetryCounts.delete(deviceId);
  }

  private clearSessionRetries(deviceId: string): void {
    this.clearSessionSubscriptionRetry(deviceId);
    this.clearSessionSnapshotRetry(deviceId);
  }

  private resetSessionSubscriptions(): void {
    this.sessionSubscriptionGeneration += 1;
    this.sessionSubscriptionOperations.clear();
    this.tasks.resetSessionReads();
    this.sessionSubscribedDevices.clear();
    this.sessionSubscriptionRetryTimers.forEach((timer: number) => clearTimeout(timer));
    this.sessionSnapshotRetryTimers.forEach((timer: number) => clearTimeout(timer));
    this.sessionSubscriptionRetryTimers.clear();
    this.sessionSubscriptionRetryCounts.clear();
    this.sessionSnapshotRetryTimers.clear();
    this.sessionSnapshotRetryCounts.clear();
  }
}
